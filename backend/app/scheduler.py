"""Agendador do resumo diário.

Acorda a cada minuto e roda o resumo dos perfis cujo horário (resumo_hora, fuso configurado)
já passou e que ainda não receberam o resumo do dia. Se o servidor reiniciar depois do
horário, o resumo do dia não se perde. Depois de uma falha, espera 30 minutos.
"""
from __future__ import annotations

import logging
import threading
from collections.abc import Callable

from .db import conectar, fechar_ao_fim

log = logging.getLogger(__name__)


class Agendador:
    ESPERA_APOS_FALHA = 30 * 60  # segundos

    def __init__(self, db_path: str, relogio, tarefa: Callable, intervalo: float = 60.0):
        self.db_path = db_path
        self.relogio = relogio
        self.tarefa = tarefa  # recebe a conexão e devolve {perfil_id: status}
        self.intervalo = intervalo
        self._parar = threading.Event()
        self._thread: threading.Thread | None = None
        self._nao_antes_de = 0.0

    def verificar(self) -> bool:
        """Roda os pendentes. Devolve True se algum perfil foi processado."""
        agora_ts = self.relogio.agora().timestamp()
        if agora_ts < self._nao_antes_de:
            return False
        with fechar_ao_fim(conectar(self.db_path)) as conn:
            resultado = self.tarefa(conn)
        if resultado:
            log.info("Resumo diário: %s", resultado)
        if resultado and all(str(v).startswith("erro") for v in resultado.values()):
            self._nao_antes_de = agora_ts + self.ESPERA_APOS_FALHA
        return bool(resultado)

    def _laco(self) -> None:
        while not self._parar.is_set():
            try:
                self.verificar()
            except Exception:  # noqa: BLE001
                log.exception("Erro no agendador")
            self._parar.wait(self.intervalo)

    def iniciar(self) -> None:
        self._thread = threading.Thread(target=self._laco, name="agendador-resumo", daemon=True)
        self._thread.start()

    def parar(self) -> None:
        self._parar.set()
