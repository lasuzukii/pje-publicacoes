"""Funções de texto usadas em vários módulos (acentos, dígitos, e-mail)."""
from __future__ import annotations

import re
import unicodedata

_EMAIL = re.compile(r"[^@\s]+@[^@\s]+\.[^@\s]+")


def sem_acento(texto: str | None) -> str:
    """Minúsculas e sem acento, para comparar o que foi digitado com o texto guardado."""
    t = unicodedata.normalize("NFD", (texto or "").lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn")


_PALAVRA = re.compile(r"\w+")


def corrigir_caixa(texto: str | None) -> str:
    """Conserta acento minúsculo em palavra toda em maiúsculas, erro comum nos dados dos tribunais:
    "AçãO TRABALHISTA - RITO ORDINáRIO" -> "AÇÃO TRABALHISTA - RITO ORDINÁRIO"."""

    def troca(m: re.Match[str]) -> str:
        p = m.group(0)
        sem = [c for c in p if c.isalpha() and unicodedata.normalize("NFD", c)[0] == c]  # letras sem acento
        if len(sem) >= 2 and all(c.isupper() for c in sem) and any(c.islower() for c in p):
            return p.upper()
        return p

    return _PALAVRA.sub(troca, texto or "")


def so_digitos(valor: str | None) -> str:
    return re.sub(r"\D", "", valor or "")


def email_valido(valor: str) -> bool:
    return _EMAIL.fullmatch(valor) is not None
