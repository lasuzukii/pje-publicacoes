"""Estagiários (personagens) e destaques de prazo/audiência. Regras em docs/API.md."""
from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass
from datetime import date, timedelta
from pathlib import Path

FOTOS = Path(__file__).resolve().parent.parent / "static" / "estagiarios"
CID_FOTO = "foto-estagiario"


@dataclass(frozen=True)
class Cor:
    nome: str
    cor: str
    fundo: str


ICONES: dict[str, bool] = {  # id -> feminino ("Sua estagiária")
    "penteado": False,
    "coque": True,
    "cachos": False,
    "chanel": True,
    "careca": False,
}
CORES: dict[str, Cor] = {
    "marinho": Cor("Marinho", "#1E3A6E", "#E3E9F5"),
    "vinho": Cor("Vinho", "#7A2340", "#F6E4EA"),
    "verde": Cor("Verde", "#2E6B4F", "#E2F0E8"),
    "petroleo": Cor("Petróleo", "#0F6670", "#DDF0F1"),
    "ameixa": Cor("Ameixa", "#5B3F8C", "#ECE6F5"),
    "grafite": Cor("Grafite", "#3F4654", "#E8EAEE"),
    "terracota": Cor("Terracota", "#9A3F1F", "#F7E5DD"),
    "oliva": Cor("Oliva", "#545A1C", "#EEEFDC"),
}
NOME_PADRAO, ICONE_PADRAO, COR_PADRAO = "Pedro", "penteado", "marinho"
# perfis da versão com personagens fixos (campo antigo `estagiario`)
MIGRACAO = {
    "otavio": ("Otávio", "penteado", "marinho"),
    "beatriz": ("Beatriz", "coque", "vinho"),
    "caio": ("Caio", "cachos", "verde"),
    "helena": ("Helena", "chanel", "petroleo"),
    "joaquim": ("Joaquim", "careca", "ameixa"),
}
AMBAR_TEXTO = "#8A5A00"
AMBAR_FUNDO = "#FFF4DC"


@dataclass(frozen=True)
class Estagiario:
    nome: str
    icone: str
    cor_id: str

    @property
    def cor(self) -> str:
        return CORES[self.cor_id].cor

    @property
    def fundo(self) -> str:
        return CORES[self.cor_id].fundo

    @property
    def feminino(self) -> bool:
        return ICONES[self.icone]

    @property
    def titulo(self) -> str:
        return "Sua estagiária" if self.feminino else "Seu estagiário"

    @property
    def remetente(self) -> str:
        return f"{self.nome}, {self.titulo.lower()}"

    def foto_png(self) -> bytes | None:
        arq = FOTOS / f"{self.icone}-{self.cor_id}.png"
        return arq.read_bytes() if arq.exists() else None


def do_perfil(perfil: dict) -> Estagiario:
    """Estagiário montado no perfil, com padrões para valores ausentes ou desconhecidos."""
    nome = (perfil.get("estagiario_nome") or "").strip() or NOME_PADRAO
    icone = perfil.get("estagiario_icone") if perfil.get("estagiario_icone") in ICONES else ICONE_PADRAO
    cor = perfil.get("estagiario_cor") if perfil.get("estagiario_cor") in CORES else COR_PADRAO
    return Estagiario(nome, icone, cor)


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


# ------------------------------------------------- rótulos da publicação

ROTULOS: dict[str, str] = {
    "audiencia": "Audiência", "citacao": "Citação", "intimacao": "Intimação", "notificacao": "Notificação",
    "edital": "Edital", "sentenca": "Sentença", "decisao": "Decisão", "despacho": "Despacho",
}


def rotulos(tipo_comunicacao: str, tipo_documento: str, texto: str) -> list[str]:
    """Ids dos rótulos da publicação, cada um no máximo uma vez, na ordem de ROTULOS (regra em docs/API.md)."""
    com, doc, t = normalizar(tipo_comunicacao or ""), normalizar(tipo_documento or ""), normalizar(texto or "")
    tem = {
        "audiencia": bool(_AUDIENCIA.search(t)),
        "citacao": "citac" in com or "cite-se" in t,
        "intimacao": "intimac" in com,
        "notificacao": "notific" in com,
        "edital": "edital" in com or "edital" in doc,
        "sentenca": "sentenc" in doc,
        "decisao": "decis" in doc,
        "despacho": "despach" in doc,
    }
    return [r for r in ROTULOS if tem[r]]


def primeiro_nome(nome: str) -> str:
    """Primeiro nome do advogado, sem "Dr."/"Dra." na frente."""
    partes = [p for p in (nome or "").split() if normalizar(p).rstrip(".") not in {"dr", "dra", "doutor", "doutora"}]
    return partes[0] if partes else ""


# ------------------------------------------------- data estimada do prazo


def _dia_util(d: date) -> bool:
    return d.weekday() < 5  # sem feriados (estimativa)


def _proximo_dia_util(d: date) -> date:
    d += timedelta(days=1)
    while not _dia_util(d):
        d += timedelta(days=1)
    return d


def data_final_estimada(disponibilizacao: date, dias: int, uteis: bool) -> date:
    """Estimativa no padrão do CPC, sem feriados: publicação = 1º dia útil após a disponibilização;
    a contagem começa no dia útil seguinte à publicação; fim em dia não útil passa para o próximo útil."""
    publicacao = _proximo_dia_util(disponibilizacao)
    if uteis:
        d = publicacao
        for _ in range(dias):
            d = _proximo_dia_util(d)
        return d
    fim = publicacao + timedelta(days=dias)
    while not _dia_util(fim):
        fim += timedelta(days=1)
    return fim


def prazo_info(texto: str, disponibilizacao: str) -> dict | None:
    """{"tipo","rotulo","data","estimada"} para a interface e a ordenação, ou None."""
    t = normalizar(texto or "")
    m = _AUDIENCIA.search(t)
    if m:
        tipo, rotulo = destaque(texto)  # type: ignore[misc]
        dia, mes, ano = int(m.group(1)), int(m.group(2)), m.group(3)
        ano_i = int("20" + ano) if len(ano) == 2 else int(ano)
        try:
            data = date(ano_i, mes, dia).isoformat()
        except ValueError:
            data = None
        return {"tipo": tipo, "rotulo": rotulo, "data": data, "estimada": False}
    d = destaque(texto)
    if not d:
        return None
    m2 = re.search(r"(\d+) dias?( úteis)?", d[1])
    try:
        base = date.fromisoformat(disponibilizacao)
    except ValueError:
        return {"tipo": d[0], "rotulo": d[1], "data": None, "estimada": True}
    n, uteis = int(m2.group(1)), bool(m2.group(2))
    return {"tipo": d[0], "rotulo": d[1], "data": data_final_estimada(base, n, uteis).isoformat(), "estimada": True}
