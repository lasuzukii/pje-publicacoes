"""Hora oficial do app (fuso configurado). Centralizado para facilitar testes."""
from __future__ import annotations

from datetime import date, datetime
from zoneinfo import ZoneInfo


class Relogio:
    def __init__(self, fuso: str):
        self.tz = ZoneInfo(fuso)

    def agora(self) -> datetime:
        return datetime.now(self.tz).replace(microsecond=0)

    def hoje(self) -> date:
        return self.agora().date()

    def agora_iso(self) -> str:
        return self.agora().isoformat()


class RelogioFixo(Relogio):
    """Relógio parado (para testes)."""

    def __init__(self, fuso: str, momento: datetime):
        super().__init__(fuso)
        self.momento = momento.replace(tzinfo=self.tz) if momento.tzinfo is None else momento

    def agora(self) -> datetime:
        return self.momento
