"""Data final estimada do prazo, conforme o tipo de processo. Regras em docs/API.md ("Contagem do prazo").

Tudo é estimativa a partir do que o Diário (DJEN) traz: texto, tribunal, número CNJ, órgão, classe e
destinatários. A pessoa pode corrigir a data final no app.
"""
from __future__ import annotations

import re
from dataclasses import dataclass, replace
from datetime import date, timedelta
from functools import lru_cache
from typing import Any

from ..texto import sem_acento, so_digitos

# ------------------------------------------------------------------ calendário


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


@lru_cache(maxsize=64)
def feriados_nacionais(ano: int) -> frozenset[date]:
    """Feriados nacionais e dias sem expediente forense em todo o país: 1/1, carnaval (seg/ter), sexta-feira
    santa, 21/4, 1/5, Corpus Christi, 7/9, 12/10, 2/11, 15/11, 20/11 (Lei 14.759/2023) e 25/12."""
    p = _pascoa(ano)
    fixos = [(1, 1), (4, 21), (5, 1), (9, 7), (10, 12), (11, 2), (11, 15), (11, 20), (12, 25)]
    moveis = [p - timedelta(days=48), p - timedelta(days=47), p - timedelta(days=2), p + timedelta(days=60)]
    return frozenset({date(ano, m, d) for m, d in fixos} | set(moveis))


@lru_cache(maxsize=64)
def feriados_justica_federal(ano: int) -> frozenset[date]:
    """Lei 5.010/1966, art. 62 (Justiça Federal e tribunais superiores): quarta a sexta da Semana Santa,
    11/8, 1/11, 2/11 e 8/12 (carnaval e 20/12 a 6/1 já são tratados à parte)."""
    p = _pascoa(ano)
    return frozenset({p - timedelta(days=4), p - timedelta(days=3), p - timedelta(days=2),
                      date(ano, 8, 11), date(ano, 11, 1), date(ano, 11, 2), date(ano, 12, 8)})


# Feriados estaduais por lei (sem os municipais e sem os que a lei transfere para domingo).
_ESTADUAIS: dict[str, list[tuple[int, int]]] = {
    "AC": [(1, 20), (1, 25), (6, 15), (8, 6), (9, 5), (11, 17)],
    "AL": [(6, 24), (6, 29), (9, 16)],
    "AP": [(3, 19), (7, 25)],
    "AM": [(9, 5)],
    "BA": [(7, 2)],
    "CE": [(3, 19), (3, 25)],
    "DF": [(11, 30)],
    "MA": [(7, 28)],
    "MS": [(10, 11)],
    "PA": [(8, 15)],
    "PB": [(8, 5)],
    "PE": [(3, 6), (6, 24)],
    "PI": [(3, 13), (10, 19)],
    "RJ": [(4, 23)],
    "RN": [(10, 3)],
    "RS": [(9, 20)],
    "RO": [(1, 4), (6, 18)],
    "RR": [(10, 5)],
    "SE": [(7, 8)],
    "SP": [(7, 9)],
    "TO": [(9, 8), (10, 5)],
}


@lru_cache(maxsize=256)
def feriados_estaduais(uf: str, ano: int) -> frozenset[date]:
    dias = {date(ano, m, d) for m, d in _ESTADUAIS.get(uf, [])}
    if uf == "ES":  # Nossa Senhora da Penha: segunda-feira, 8 dias depois da Páscoa
        dias.add(_pascoa(ano) + timedelta(days=8))
    return frozenset(dias)


def em_recesso(d: date) -> bool:
    """Suspensão dos prazos de 20/12 a 20/01, inclusive (CPC art. 220; CLT art. 775-A; CPP art. 798-A)."""
    return (d.month == 12 and d.day >= 20) or (d.month == 1 and d.day <= 20)


# ------------------------------------------------------------------ tipo de processo

# Código do tribunal (TR do número CNJ) na Justiça Estadual e Eleitoral -> UF.
_UF_POR_TR = {
    1: "AC", 2: "AL", 3: "AP", 4: "AM", 5: "BA", 6: "CE", 7: "DF", 8: "ES", 9: "GO", 10: "MA", 11: "MT", 12: "MS",
    13: "MG", 14: "PA", 15: "PB", 16: "PR", 17: "PE", 18: "PI", 19: "RJ", 20: "RN", 21: "RS", 22: "RO", 23: "RR",
    24: "SC", 25: "SE", 26: "SP", 27: "TO",
}
# TRTs de um estado só (os de mais de um estado ficam sem feriado estadual).
_UF_POR_TRT = {
    1: "RJ", 2: "SP", 3: "MG", 4: "RS", 5: "BA", 6: "PE", 7: "CE", 9: "PR", 12: "SC", 13: "PB", 15: "SP", 16: "MA",
    17: "ES", 18: "GO", 19: "AL", 20: "SE", 21: "RN", 22: "PI", 23: "MT", 24: "MS",
}
_UFS = set(_UF_POR_TR.values())

_CRIMINAL = re.compile(
    r"criminal|penal|crime|habeas corpus|inquerito|flagrante|juri\b|prisao|liberdade provisoria|"
    r"termo circunstanciado|maria da penha|violencia domestica|carta testemunhavel|medidas protetivas|"
    r"representacao criminal|queixa"
)
_MARIA_DA_PENHA = re.compile(r"maria da penha|violencia domestica|medidas protetivas")
_REU_PRESO = re.compile(r"reu preso|reus presos|acusado preso|preso preventivamente|custodiado|encarcerado")

_FAZENDA = re.compile(
    r"^(a |o )?(uniao( federal)?|fazenda (nacional|publica|do estado|estadual|municipal)|estado d[aeo] |"
    r"municipio d|prefeitura (municipal )?d|distrito federal\b|camara municipal|"
    r"instituto nacional do seguro social|inss\b|instituto brasileiro do meio ambiente|ibama\b|incra\b|"
    r"instituto nacional de colonizacao|agencia nacional|anatel\b|anvisa\b|aneel\b|banco central do brasil|"
    r"departamento nacional de infraestrutura|dnit\b|departamento (estadual )?de transito|detran|"
    r"departamento de estradas|universidade federal|instituto federal|fundacao nacional|funai\b|"
    r"empresa brasileira de correios|ect\b|autarquia|instituto de previdencia|"
    r"procuradoria|advocacia[- ]geral|fundo nacional de desenvolvimento da educacao|fnde\b|"
    r"comissao de valores mobiliarios|conselho administrativo de defesa economica|cade\b)"
)
_MP = re.compile(r"^(o )?ministerio publico")
_DEFENSORIA = re.compile(r"defensoria publica")
# "15 dias em dobro", "prazo em dobro" (não pega "restituição em dobro" e afins)
_EM_DOBRO = re.compile(
    r"\d+\s*(?:\([^)]{1,20}\)\s*)?dias?(?: uteis| corridos)?,?\s*(?:contados\s*)?em dobro|prazo (?:legal )?em dobro"
)


@dataclass(frozen=True)
class Tipo:
    """Como contar o prazo deste processo."""

    ramo: str = "civel"  # civel | trabalhista | criminal | eleitoral | militar
    juizado: str = ""  # "" | civel | federal | fazenda | criminal
    uf: str = ""
    justica_federal: bool = False  # Lei 5.010/66, art. 62
    sem_recesso: bool = False  # réu preso / Maria da Penha (CPP art. 798-A)
    em_dobro: str = ""  # motivo do prazo em dobro, vazio quando simples

    @property
    def corridos(self) -> bool:
        """Dias corridos por lei: criminal (CPP art. 798), militar (CPPM) e eleitoral (Res. TSE 23.478, art. 7)."""
        return self.ramo in ("criminal", "militar", "eleitoral")


def _segmento(numero: str) -> tuple[int, int] | None:
    """(J, TR) do número CNJ (NNNNNNN-DD.AAAA.J.TR.OOOO), ou None."""
    d = so_digitos(numero)
    if len(d) != 20:
        return None
    return int(d[13]), int(d[14:16])


def _uf(tribunal: str, seg: tuple[int, int] | None) -> str:
    t = tribunal.upper().replace("-", "").replace(" ", "")
    if re.fullmatch(r"TJM(SP|MG|RS)", t):  # Justiça Militar estadual (TJMG e TJMS são da Justiça comum)
        return t[3:]
    if t == "TJDFT":
        return "DF"
    if t.startswith("TJ") and t[2:] in _UFS:
        return t[2:]
    if t.startswith("TRE") and t[3:] in _UFS:
        return t[3:]
    if m := re.fullmatch(r"TRT(\d{1,2})", t):
        return _UF_POR_TRT.get(int(m.group(1)), "")
    if seg:
        j, tr = seg
        if j in (6, 8, 9):
            return _UF_POR_TR.get(tr, "")
        if j == 5:
            return _UF_POR_TRT.get(tr, "")
    return ""


def _nome(n: Any) -> str:
    return sem_acento(str(n or "")).strip()


def tipo_do_processo(pub: dict[str, Any] | None, texto: str = "") -> Tipo:
    """Ramo, juizado, UF e prazo em dobro a partir dos dados da publicação."""
    pub = pub or {}
    tribunal = str(pub.get("tribunal") or "").upper()
    seg = _segmento(str(pub.get("numero_processo") or pub.get("numero_processo_mascara") or ""))
    classe = _nome(pub.get("classe"))
    orgao = _nome(pub.get("orgao"))
    t = sem_acento(texto or "")
    j = seg[0] if seg else 0

    if tribunal.startswith(("TRT", "TST")) or j == 5:
        ramo = "trabalhista"
    elif tribunal.startswith(("TRE", "TSE")) or j == 6:
        ramo = "eleitoral"
    elif tribunal.startswith("STM") or re.fullmatch(r"TJM-?(SP|MG|RS)", tribunal) or j in (7, 9):
        ramo = "militar"
    elif _CRIMINAL.search(classe) or (_CRIMINAL.search(orgao) and "civel" not in orgao and "civel" not in classe):
        ramo = "criminal"
    else:
        ramo = "civel"

    juizado = ""
    if ramo in ("civel", "criminal") and ("juizado" in classe or "juizado" in orgao or "turma recursal" in orgao):
        if ramo == "criminal":
            juizado = "criminal"
        elif "fazenda" in classe or "fazenda" in orgao:
            juizado = "fazenda"
        elif j == 4 or tribunal.startswith("TRF"):
            juizado = "federal"
        else:
            juizado = "civel"

    justica_federal = j in (1, 3, 4) or tribunal.startswith(("TRF", "STJ", "STF", "TST", "TSE", "STM"))
    sem_recesso = ramo in ("criminal", "militar") and bool(
        _MARIA_DA_PENHA.search(classe) or _MARIA_DA_PENHA.search(orgao) or _REU_PRESO.search(t)
    )

    nomes = [_nome(d.get("nome")) for d in pub.get("destinatarios") or [] if _nome(d.get("nome"))]
    advogados = [_nome(a.get("nome")) for a in pub.get("advogados") or []]
    em_dobro = ""
    if nomes and all(_FAZENDA.search(n) for n in nomes):
        if juizado not in ("federal", "fazenda") and ramo not in ("criminal", "eleitoral", "militar"):
            em_dobro = (
                "Fazenda Pública (Decreto-Lei 779/1969 e CPC art. 183)" if ramo == "trabalhista"
                else "Fazenda Pública (CPC art. 183)"
            )
    elif nomes and all(_MP.search(n) for n in nomes):
        if ramo in ("civel", "trabalhista") and juizado not in ("federal", "fazenda"):
            em_dobro = "Ministério Público (CPC art. 180)"
    elif any(_DEFENSORIA.search(n) for n in nomes + advogados):
        if juizado != "federal" and ramo != "eleitoral":
            em_dobro = "Defensoria Pública (CPC art. 186; LC 80/1994)"
    return Tipo(ramo=ramo, juizado=juizado, uf=_uf(tribunal, seg), justica_federal=justica_federal,
                sem_recesso=sem_recesso, em_dobro=em_dobro)


# ------------------------------------------------------------------ contagem

_NOME_RAMO = {
    "civel": "Cível", "trabalhista": "Trabalhista", "criminal": "Criminal", "eleitoral": "Eleitoral",
    "militar": "Militar",
}
_NOME_JUIZADO = {
    "civel": "Juizado Especial Cível", "federal": "Juizado Especial Federal",
    "fazenda": "Juizado Especial da Fazenda Pública", "criminal": "Juizado Especial Criminal",
}


def _periodo_eleitoral(d: date) -> bool:
    """Período eleitoral aproximado (anos pares, 15/8 a 19/12): prazos contínuos, sem prorrogação."""
    return d.year % 2 == 0 and date(d.year, 8, 15) <= d <= date(d.year, 12, 19)


class Calendario:
    def __init__(self, tipo: Tipo):
        self.tipo = tipo

    def dia_util(self, d: date) -> bool:
        if d.weekday() >= 5 or d in feriados_nacionais(d.year):
            return False
        if self.tipo.justica_federal and d in feriados_justica_federal(d.year):
            return False
        return not (self.tipo.uf and d in feriados_estaduais(self.tipo.uf, d.year))

    def suspenso(self, d: date) -> bool:
        return em_recesso(d) and not self.tipo.sem_recesso

    def conta(self, d: date) -> bool:
        """Dia em que o prazo pode começar ou vencer: útil e fora do recesso."""
        return self.dia_util(d) and not self.suspenso(d)

    def proximo(self, d: date, ok) -> date:
        d += timedelta(days=1)
        while not ok(d):
            d += timedelta(days=1)
        return d


def data_final(disponibilizacao: date, dias: int, *, corridos: bool, tipo: Tipo | None = None) -> date:
    """Disponibilizado no DJEN -> publicação no 1º dia útil seguinte (Lei 11.419, art. 4º, §3º); a contagem
    começa no 1º dia útil depois da publicação (§4º; CPC art. 224, §3º). Dias úteis (CPC art. 219) ou corridos;
    os dias de 20/12 a 20/01 não contam; fim em dia que não conta vai para o próximo que conta."""
    cal = Calendario(tipo or Tipo())
    publicacao = cal.proximo(disponibilizacao, cal.dia_util)
    if cal.tipo.ramo == "eleitoral" and _periodo_eleitoral(publicacao):
        return publicacao + timedelta(days=dias)  # contínuos, podem vencer em sábado, domingo ou feriado
    if not corridos:
        d = publicacao
        for _ in range(dias):
            d = cal.proximo(d, cal.conta)
        return d
    d = cal.proximo(publicacao, cal.conta)  # 1º dia: útil (Súmula 310 do STF)
    contados = 1
    while contados < dias:
        d += timedelta(days=1)
        if not cal.suspenso(d):
            contados += 1
    return d if cal.conta(d) else cal.proximo(d, cal.conta)


def regra(tipo: Tipo, corridos: bool, *, eleitoral_continuo: bool = False, horas: bool = False) -> str:
    """Explicação curta da regra usada, para mostrar ao advogado.
    Ex.: "Cível: dias úteis (CPC art. 219); sem contar 20/12 a 20/01; feriados nacionais e de SP"."""
    nome = _NOME_JUIZADO.get(tipo.juizado) or _NOME_RAMO[tipo.ramo]
    if eleitoral_continuo:
        partes = ["dias corridos, contínuos no período eleitoral"]
    elif horas:
        partes = ["prazo em horas, arredondado para dias corridos"]
    elif corridos:
        lei = {"criminal": "CPP art. 798", "militar": "CPPM", "eleitoral": "Res. TSE 23.478"}.get(tipo.ramo)
        partes = [f"dias corridos ({lei})" if lei else "dias corridos, como diz o texto"]
    else:
        lei = "CLT art. 775" if tipo.ramo == "trabalhista" else (
            "Lei 9.099 art. 12-A" if tipo.juizado else "CPC art. 219")
        partes = [f"dias úteis ({lei})"]
    if tipo.em_dobro:
        partes.append(f"em dobro: {tipo.em_dobro}")
    if not eleitoral_continuo:
        partes.append("conta de 20/12 a 20/01 (réu preso ou Maria da Penha)" if tipo.sem_recesso
                      else "sem contar 20/12 a 20/01")
    partes.append("feriados nacionais" + (f" e de {tipo.uf}" if tipo.uf else "")
                  + (" e da Justiça Federal" if tipo.justica_federal else ""))
    return f"{nome}: " + "; ".join(partes)


@dataclass(frozen=True)
class Estimativa:
    data: date
    regra: str
    em_dobro: bool
    dias_contados: int


def estimar(disponibilizacao: date, dias: int, unidade: str, pub: dict[str, Any] | None, texto: str) -> Estimativa:
    """[unidade]: "" (como manda a lei do processo), "uteis", "corridos" ou "horas" (como o texto diz)."""
    tipo = tipo_do_processo(pub, texto)
    t = sem_acento(texto or "")
    if not tipo.em_dobro and _EM_DOBRO.search(t):
        tipo = replace(tipo, em_dobro="o texto diz em dobro")
    if unidade == "horas":
        dias, corridos = max(1, -(-dias // 24)), True
    else:
        corridos = unidade == "corridos" or (unidade != "uteis" and tipo.corridos)
    n = dias * 2 if tipo.em_dobro else dias
    data = data_final(disponibilizacao, n, corridos=corridos, tipo=tipo)
    cal = Calendario(tipo)
    publicacao = cal.proximo(disponibilizacao, cal.dia_util)
    continuo = tipo.ramo == "eleitoral" and _periodo_eleitoral(publicacao)
    texto_regra = regra(tipo, corridos, eleitoral_continuo=continuo, horas=unidade == "horas")
    return Estimativa(data, texto_regra, bool(tipo.em_dobro), n)
