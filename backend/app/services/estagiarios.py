"""Estagiários (personagens) e destaques de prazo/audiência. Regras em docs/API.md."""
from __future__ import annotations

import re
from dataclasses import dataclass
from datetime import date, timedelta
from pathlib import Path

from ..texto import sem_acento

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
    "trancas": True,
    "grisalha": True,
    "veu": True,
    "barbudo": False,
    "topete": False,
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
        """"Seu Digníssimo Estagiário" / "Sua Digníssima Estagiária" (o nome do app; não se escolhe nome)."""
        return f"{'Sua' if self.feminino else 'Seu'} {self.nome}"

    @property
    def seu_estagiario(self) -> str:
        """"seu Digníssimo Estagiário" (no meio da frase)."""
        return self.titulo[0].lower() + self.titulo[1:]

    @property
    def artigo(self) -> str:
        return "a" if self.feminino else "o"

    @property
    def remetente(self) -> str:
        return self.titulo

    def foto_png(self) -> bytes | None:
        arq = FOTOS / f"{self.icone}-{self.cor_id}.png"
        return arq.read_bytes() if arq.exists() else None


def nome_do_estagiario(icone: str) -> str:
    """Todos se chamam como o app: "Digníssimo Estagiário" ou "Digníssima Estagiária" (pelo desenho)."""
    return "Digníssima Estagiária" if ICONES.get(icone) else "Digníssimo Estagiário"


def do_perfil(perfil: dict) -> Estagiario:
    """Estagiário montado no perfil, com padrões para valores ausentes ou desconhecidos. O nome guardado
    (`estagiario_nome`, de versões antigas) não é mais usado."""
    icone = perfil.get("estagiario_icone") if perfil.get("estagiario_icone") in ICONES else ICONE_PADRAO
    nome = nome_do_estagiario(icone)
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
    + r"\s*(?:\([^)]{1,20}\)\s*)?dias?(\s+(?:uteis|corridos))?"
)


normalizar = sem_acento  # nome usado nas regras de destaque e categoria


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
            sufixo = {" uteis": " úteis", " corridos": " corridos"}.get(" " + uteis.split()[-1] if uteis else "", "")
            return "prazo", f"Prazo: {n} dia{'s' if n > 1 else ''}" + sufixo
    return None


# ------------------------------------------------- categoria (obrigatória, vem do tipo do PJe)

CATEGORIAS: dict[str, str] = {
    "intimacao": "Intimação", "citacao": "Citação", "notificacao": "Notificação", "edital": "Edital",
    "lista_distribuicao": "Lista de distribuição", "pauta": "Pauta de julgamento", "outros": "Outros",
}
_CATEGORIA_POR_TRECHO = [
    ("intimac", "intimacao"), ("citac", "citacao"), ("notific", "notificacao"), ("edital", "edital"),
    ("distribui", "lista_distribuicao"), ("pauta", "pauta"),
]


def categoria(tipo_comunicacao: str) -> str:
    """Id da categoria a partir do tipoComunicacao do PJe; "outros" quando vazio ou desconhecido."""
    t = normalizar(tipo_comunicacao or "")
    return next((c for trecho, c in _CATEGORIA_POR_TRECHO if trecho in t), "outros")


# ------------------------------------------------- saudação

def primeiro_nome(nome: str) -> str:
    """Primeiro nome do advogado, sem "Dr."/"Dra." na frente."""
    partes = [p for p in (nome or "").split() if normalizar(p).rstrip(".") not in {"dr", "dra", "doutor", "doutora"}]
    return partes[0] if partes else ""


# ------------------------------------------------- data estimada do prazo


def _pascoa(ano: int) -> date:
    """Domingo de Páscoa (algoritmo de Meeus/Butcher)."""
    a, b, c = ano % 19, ano // 100, ano % 100
    d, e = b // 4, b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    m = (32 + 2 * e + 2 * i - h - k) % 7
    n = (a + 11 * h + 22 * m) // 451
    mes, dia = divmod(h + m - 7 * n + 114, 31)
    return date(ano, mes, dia + 1)


def feriados_nacionais(ano: int) -> set[date]:
    """Feriados nacionais e dias sem expediente forense em todo o país (sem os estaduais e municipais)."""
    p = _pascoa(ano)
    fixos = [(1, 1), (4, 21), (5, 1), (9, 7), (10, 12), (11, 2), (11, 15), (11, 20), (12, 25)]
    moveis = [p - timedelta(days=48), p - timedelta(days=47), p - timedelta(days=2), p + timedelta(days=60)]
    return {date(ano, m, d) for m, d in fixos} | set(moveis)  # carnaval (seg/ter), sexta santa, Corpus Christi


def em_recesso(d: date) -> bool:
    """Suspensão dos prazos de 20/12 a 20/01, inclusive (CPC art. 220)."""
    return (d.month == 12 and d.day >= 20) or (d.month == 1 and d.day <= 20)


def _dia_util(d: date) -> bool:
    return d.weekday() < 5 and d not in feriados_nacionais(d.year)


def _conta(d: date) -> bool:
    """Dia que conta no prazo: útil e fora do recesso."""
    return _dia_util(d) and not em_recesso(d)


def _proximo(d: date, ok=_dia_util) -> date:
    d += timedelta(days=1)
    while not ok(d):
        d += timedelta(days=1)
    return d


def data_final_estimada(disponibilizacao: date, dias: int, uteis: bool = True) -> date:
    """Estimativa no padrão do CPC (feriados estaduais/municipais e suspensões locais não entram):
    publicação = 1º dia útil após a disponibilização; a contagem começa no 1º dia útil seguinte;
    dias úteis por padrão (art. 219), corridos só quando o texto disser; o recesso de 20/12 a 20/01
    suspende a contagem (art. 220); fim em dia não útil ou no recesso passa para o próximo dia que conta."""
    publicacao = _proximo(disponibilizacao)
    if uteis:
        d = publicacao
        for _ in range(dias):
            d = _proximo(d, _conta)
        return d
    d, contados = publicacao, 0
    while contados < dias:
        d += timedelta(days=1)
        if not em_recesso(d) and (contados or _dia_util(d)):  # começa no 1º dia útil
            contados += 1
    return d if _conta(d) else _proximo(d, _conta)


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
    m2 = re.search(r"(\d+) dias?( corridos)?", d[1])
    try:
        base = date.fromisoformat(disponibilizacao)
    except ValueError:
        return {"tipo": d[0], "rotulo": d[1], "data": None, "estimada": True}
    n, uteis = int(m2.group(1)), not m2.group(2)
    return {"tipo": d[0], "rotulo": d[1], "data": data_final_estimada(base, n, uteis).isoformat(), "estimada": True}
