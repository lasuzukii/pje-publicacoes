"""Dados do processo vindos do DataJud, com cache no banco e consulta em segundo plano.

O DataJud pode levar dezenas de segundos para responder. Por isso:
- o resultado fica guardado na tabela `datajud_cache` e vale por um tempo (VALIDADE);
- quando precisa consultar, a consulta roda numa thread; a rota espera alguns segundos e, se não terminou,
  responde `situacao = "buscando"` (com os dados antigos, se houver). O app pergunta de novo depois;
- DataJud fora do ar não derruba nada: responde `indisponivel` e mantém os dados antigos, se houver.
"""
from __future__ import annotations

import json
import logging
import threading
from concurrent.futures import Future, ThreadPoolExecutor
from concurrent.futures import TimeoutError as EsperaEsgotada
from datetime import datetime, timedelta
from typing import Any

from ..datajud_client import DatajudClient, DatajudErro, alias_do_tribunal, montar_processo
from ..db import conectar
from ..relogio import Relogio
from ..texto import so_digitos

log = logging.getLogger(__name__)

VALIDADE = {
    "ok": timedelta(hours=12),
    "nao_encontrado": timedelta(hours=6),
    "indisponivel": timedelta(minutes=10),
}
INTERVALO_MINIMO = timedelta(minutes=1)  # "atualizar=true" não consulta de novo antes disso
ESPERA_PADRAO = 8.0  # segundos que a rota espera pela consulta antes de responder "buscando"

CAMPOS = ("tribunal", "data_ajuizamento", "classe", "assuntos", "orgao_julgador", "grau", "grau_descricao",
          "nivel_sigilo", "sigiloso", "sigilo_descricao", "sistema", "formato", "ultima_atualizacao_tribunal",
          "instancias", "total_movimentos", "movimentos")
_VAZIO: dict[str, Any] = {c: None for c in CAMPOS} | {"assuntos": [], "instancias": [], "movimentos": [],
                                                       "total_movimentos": 0}

MENSAGENS = {
    "ok": "",
    "buscando": "Consultando o DataJud. Pode levar até um minuto.",
    "nao_encontrado": "O DataJud não tem este processo (pode ser sigiloso, muito recente ou de tribunal fora do "
                      "DataJud).",
    "indisponivel": "O DataJud não respondeu agora. Tente mais tarde.",
}


class ServicoDatajud:
    def __init__(self, db_path: str, cliente: DatajudClient, relogio: Relogio, espera: float = ESPERA_PADRAO,
                 ativo: bool = True):
        self.db_path = db_path
        self.cliente = cliente
        self.relogio = relogio
        self.espera = espera
        self.ativo = ativo
        self._executor = ThreadPoolExecutor(max_workers=2, thread_name_prefix="datajud")
        self._em_andamento: dict[str, Future] = {}
        self._trava = threading.Lock()

    def parar(self) -> None:
        self._executor.shutdown(wait=False, cancel_futures=True)

    # ------------------------------------------------------------ consulta

    def obter(self, numero: str, atualizar: bool = False) -> dict[str, Any]:
        numero = so_digitos(numero)
        if not self.ativo:
            return self._resposta(numero, None, "indisponivel", "A consulta ao DataJud está desligada no servidor.")
        if alias_do_tribunal(numero) is None:
            return self._resposta(numero, None, "nao_encontrado",
                                  "Este tribunal não está no DataJud (pelo número do processo).")
        cache = self._ler(numero)
        if cache and not self._precisa_consultar(cache, atualizar):
            return self._resposta(numero, cache, cache["situacao"])
        fut = self._disparar(numero)
        try:
            fut.result(timeout=self.espera)
        except EsperaEsgotada:
            return self._resposta(numero, cache, "buscando", atualizando=True)
        except Exception:  # noqa: BLE001 - erro já registrado em _buscar
            pass
        cache = self._ler(numero)
        return self._resposta(numero, cache, cache["situacao"] if cache else "indisponivel")

    def _precisa_consultar(self, cache: dict, atualizar: bool) -> bool:
        agora = self.relogio.agora()
        tentado = datetime.fromisoformat(cache["tentado_em"])
        if atualizar:
            return agora - tentado >= INTERVALO_MINIMO
        situacao = "indisponivel" if cache.get("erro") else cache["situacao"]  # última tentativa falhou
        return agora - tentado >= VALIDADE.get(situacao, VALIDADE["indisponivel"])

    def _disparar(self, numero: str) -> Future:
        with self._trava:
            fut = self._em_andamento.get(numero)
            if fut is None or fut.done():
                fut = self._executor.submit(self._buscar, numero)
                self._em_andamento[numero] = fut
            return fut

    def _buscar(self, numero: str) -> None:
        agora = self.relogio.agora_iso()
        try:
            registros = self.cliente.consultar(numero)
        except DatajudErro as e:
            log.warning("DataJud indisponível para %s: %s", numero, e)
            self._gravar(numero, "indisponivel", None, agora, str(e))
            return
        except Exception as e:  # noqa: BLE001 - nada do DataJud pode derrubar o servidor
            log.exception("Erro inesperado ao consultar o DataJud (%s)", numero)
            self._gravar(numero, "indisponivel", None, agora, f"Erro inesperado ({e.__class__.__name__}).")
            return
        if not registros:
            self._gravar(numero, "nao_encontrado", None, agora, "")
            return
        self._gravar(numero, "ok", montar_processo(numero, registros), agora, "")

    # ------------------------------------------------------------ banco

    def _ler(self, numero: str) -> dict[str, Any] | None:
        conn = conectar(self.db_path)
        try:
            r = conn.execute("SELECT * FROM datajud_cache WHERE numero_processo = ?", (numero,)).fetchone()
            return dict(r) if r else None
        finally:
            conn.close()

    def _gravar(self, numero: str, situacao: str, dados: dict | None, agora: str, erro: str) -> None:
        conn = conectar(self.db_path)
        try:
            if situacao == "indisponivel":
                # falha passageira: guarda quando tentou, sem apagar o que já se sabia
                conn.execute(
                    "INSERT INTO datajud_cache (numero_processo, situacao, dados_json, consultado_em, tentado_em, erro)"
                    " VALUES (?, 'indisponivel', NULL, NULL, ?, ?)"
                    " ON CONFLICT(numero_processo) DO UPDATE SET tentado_em = excluded.tentado_em,"
                    " erro = excluded.erro,"
                    " situacao = CASE WHEN datajud_cache.dados_json IS NULL AND datajud_cache.situacao != "
                    "'nao_encontrado' THEN 'indisponivel' ELSE datajud_cache.situacao END",
                    (numero, agora, erro),
                )
            else:
                conn.execute(
                    "INSERT INTO datajud_cache (numero_processo, situacao, dados_json, consultado_em, tentado_em, erro)"
                    " VALUES (?, ?, ?, ?, ?, '') ON CONFLICT(numero_processo) DO UPDATE SET"
                    " situacao = excluded.situacao, dados_json = excluded.dados_json,"
                    " consultado_em = excluded.consultado_em, tentado_em = excluded.tentado_em, erro = ''",
                    (numero, situacao, json.dumps(dados, ensure_ascii=False) if dados else None, agora, agora),
                )
            conn.commit()
        finally:
            conn.close()

    # ------------------------------------------------------------ resposta

    def _resposta(self, numero: str, cache: dict | None, situacao: str, mensagem: str | None = None,
                  atualizando: bool = False) -> dict[str, Any]:
        dados = json.loads(cache["dados_json"]) if cache and cache.get("dados_json") else None
        if cache and cache.get("erro") and situacao in ("ok", "nao_encontrado") and not atualizando:
            # a última tentativa falhou, mas há um resultado anterior: mostra o anterior e avisa
            mensagem = mensagem or "O DataJud não respondeu agora; mostrando a última consulta."
        if situacao == "buscando" and dados:
            situacao = "ok"  # tem dados antigos: mostra e avisa que está atualizando
            mensagem = mensagem or "Atualizando com o DataJud."
        resposta: dict[str, Any] = {
            "numero_processo": numero,
            "situacao": situacao,
            "mensagem": MENSAGENS.get(situacao, "") if mensagem is None else mensagem,
            "atualizando": atualizando,
            "consultado_em": cache.get("consultado_em") if cache else None,
        }
        resposta.update(_VAZIO)
        if dados:
            resposta.update({c: dados.get(c, _VAZIO[c]) for c in CAMPOS})
        return resposta
