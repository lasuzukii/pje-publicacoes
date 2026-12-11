"""Funções de texto usadas em vários módulos (acentos, dígitos, e-mail)."""
from __future__ import annotations

import re
import unicodedata

_EMAIL = re.compile(r"[^@\s]+@[^@\s]+\.[^@\s]+")


def sem_acento(texto: str | None) -> str:
    """Minúsculas e sem acento, para comparar o que foi digitado com o texto guardado."""
    t = unicodedata.normalize("NFD", (texto or "").lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn")


def so_digitos(valor: str | None) -> str:
    return re.sub(r"\D", "", valor or "")


def email_valido(valor: str) -> bool:
    return _EMAIL.fullmatch(valor) is not None
