"""Agendador do resumo diário.

Acorda a cada minuto; se já passou da hora do resumo (fuso configurado) e o
resumo de hoje ainda não rodou, roda. Assim, se o servidor reiniciar depois das
07:00, o resumo do dia não se perde.
"""
from __future__ import annotations

import logging
import threading
from datetime import time as dtime
from typing import Callable

from . import repositories as repo
from .db import conectar, fechar_ao_fim

log = logging.getLogger(__name__)


def hora_resumo(texto: str) -> dtime:
    h, m = texto.split(":")
    return dtime(int(h), int(m))


def deve_rodar(conn, relogio, hora: dtime) -> bool:
    agora = relogio.agora()
    return agora.time() >= hora and not repo.execucao_feita(conn, agora.date().isoformat())


class Agendador:
    ESPERA_APOS_FALHA = 30 * 60  # segundos

    def __init__(self, db_path: str, relogio, hora: str, tarefa: Callable, intervalo: float = 60.0):
        self.db_path = db_path
        self.relogio = relogio
        self.hora = hora_resumo(hora)
        self.tarefa = tarefa  # recebe a conexão
        self.intervalo = intervalo
        self._parar = threading.Event()
        self._thread: threading.Thread | None = None
        self._nao_antes_de = 0.0  # timestamp: após falha, espera antes de tentar de novo

    def verificar(self) -> bool:
        agora_ts = self.relogio.agora().timestamp()
        if agora_ts < self._nao_antes_de:
            return False
        with fechar_ao_fim(conectar(self.db_path)) as conn:
            if not deve_rodar(conn, self.relogio, self.hora):
                return False
            log.info("Rodando resumo diário")
            resultado = self.tarefa(conn)
            log.info("Resumo diário: %s", resultado)
            if not repo.execucao_feita(conn, self.relogio.hoje().isoformat()):
                self._nao_antes_de = agora_ts + self.ESPERA_APOS_FALHA
            return True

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
