"""Estagiários (personagens) e destaques de prazo/audiência. Regras em docs/API.md."""
from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass
from datetime import date
from pathlib import Path

FOTOS = Path(__file__).resolve().parent.parent / "static" / "estagiarios"
CID_FOTO = "foto-estagiario"


@dataclass(frozen=True)
class Estagiario:
    id: str
    nome: str
    jeito: str
    cor: str
    fundo: str
    feminino: bool = False

    @property
    def titulo(self) -> str:
        return "Sua estagiária" if self.feminino else "Seu estagiário"

    @property
    def remetente(self) -> str:
        return f"{self.nome}, {self.titulo.lower()}"

    def foto_png(self) -> bytes | None:
        arq = FOTOS / f"{self.id}.png"
        return arq.read_bytes() if arq.exists() else None


ESTAGIARIOS: dict[str, Estagiario] = {
    e.id: e
    for e in (
        Estagiario("otavio", "Otávio", "o caprichoso", "#1E3A6E", "#E3E9F5"),
        Estagiario("beatriz", "Beatriz", "a meticulosa", "#7A2340", "#F6E4EA", feminino=True),
        Estagiario("caio", "Caio", "o esforçado", "#2E6B4F", "#E2F0E8"),
        Estagiario("helena", "Helena", "a ágil", "#0F6670", "#DDF0F1", feminino=True),
        Estagiario("joaquim", "Joaquim", "o veterano do 12º semestre", "#5B3F8C", "#ECE6F5"),
    )
}
PADRAO = "otavio"
AMBAR_TEXTO = "#8A5A00"
AMBAR_FUNDO = "#FFF4DC"


def obter(estagiario_id: str | None) -> Estagiario:
    return ESTAGIARIOS.get(estagiario_id or PADRAO, ESTAGIARIOS[PADRAO])


_DIAS = ["segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado", "domingo"]
_MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro",
          "novembro", "dezembro"]


def data_por_extenso(d: date) -> str:
    return f"{_DIAS[d.weekday()]}, {d.day} de {_MESES[d.month - 1]}"


# ------------------------------------------------------------------ destaques

_EXTENSO = {
    "um": 1, "dois": 2, "tres": 3, "quatro": 4, "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "dez": 10,
    "doze": 12, "quinze": 15, "vinte": 20, "trinta": 30, "quarenta": 40, "sessenta": 60, "noventa": 90,
}
_N = r"(\d{1,3}|" + "|".join(sorted(_EXTENSO, key=len, reverse=True)) + r")"
_AUDIENCIA = re.compile(
    r"audiencia[^.;]{0,120}?(\d{1,2})/(\d{1,2})/(\d{2,4})(?:[^.;\d]{0,25}?(\d{1,2})\s*(?:h|:)\s*(\d{2})?)?"
)
_PRAZO = re.compile(
    r"(?:prazo\s+(?:legal\s+)?(?:de\s+)?|no\s+prazo\s+de\s+|em\s+|dentro\s+de\s+)" + _N
    + r"\s*(?:\([^)]{1,20}\)\s*)?dias?(\s+uteis)?"
)


def normalizar(texto: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", texto.lower()) if unicodedata.category(c) != "Mn")


def destaque(texto: str) -> tuple[str, str] | None:
    """("audiencia"|"prazo", rótulo) da primeira ocorrência; audiência tem prioridade. Nunca calcula datas."""
    t = normalizar(texto or "")
    m = _AUDIENCIA.search(t)
    if m:
        dia, mes, ano, hora, minuto = m.groups()
        if len(ano) == 2:
            ano = "20" + ano
        rotulo = f"Audiência: {int(dia):02d}/{int(mes):02d}/{ano}"
        if hora:
            rotulo += f" às {int(hora)}h" + (minuto if minuto and minuto != "00" else "")
        return "audiencia", rotulo
    for m in _PRAZO.finditer(t):
        bruto, uteis = m.group(1), m.group(2)
        n = int(bruto) if bruto.isdigit() else _EXTENSO[bruto]
        if 1 <= n <= 365:
            return "prazo", f"Prazo: {n} dia{'s' if n > 1 else ''}" + (" úteis" if uteis else "")
    return None
