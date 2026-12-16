"""Cliente da API Pública do DataJud (CNJ): metadados do processo pelo número CNJ.

É o único módulo que fala com o DataJud. Descobre o tribunal pelo número (segmentos J e TR),
consulta `api_publica_<tribunal>/_search` e converte a resposta no objeto `ProcessoDatajud`
(ver docs/API.md, "DataJud").

Testado em 16/12/2026 (TRF1): a resposta traz `dataAjuizamento`, `classe`, `assuntos`,
`orgaoJulgador`, `grau`, `nivelSigilo`, `sistema`, `formato`, `dataHoraUltimaAtualizacao` e
`movimentos`. Uma consulta levou 40 s, por isso o servidor guarda o resultado (ver services/datajud.py).
"""
from __future__ import annotations

import json
import logging
import re
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from typing import Any
from zoneinfo import ZoneInfo

import httpx

from .texto import so_digitos

log = logging.getLogger(__name__)

URL_PADRAO = "https://api-publica.datajud.cnj.jus.br"
# Chave pública divulgada pelo CNJ em https://datajud-wiki.cnj.jus.br/api-publica/acesso (pode mudar; o
# cliente relê a página quando a chave é recusada). Pode ser trocada no .env com DATAJUD_API_KEY.
CHAVE_PUBLICA = "TXpyMllLSUJIOW84aDU4bldtY2M6ZnQxaTN0WkxRcENaanQzWU9aRGw2dw=="
PAGINA_DA_CHAVE = "https://datajud-wiki.cnj.jus.br/api-publica/acesso"
MAX_MOVIMENTOS = 300
_BRASILIA = ZoneInfo("America/Sao_Paulo")

# ordem oficial das UFs no segmento TR da Justiça Estadual e Eleitoral (Res. CNJ 65/2008)
UFS = ["ac", "al", "ap", "am", "ba", "ce", "df", "es", "go", "ma", "mt", "ms", "mg", "pa", "pb", "pr", "pe", "pi",
       "rj", "rn", "rs", "ro", "rr", "sc", "se", "sp", "to"]

GRAUS = {
    "G1": "1º grau", "G2": "2º grau", "JE": "Juizado Especial", "TR": "Turma Recursal",
    "TRU": "Turma Regional de Uniformização", "TNU": "Turma Nacional de Uniformização",
    "SUP": "Tribunal Superior", "TS": "Tribunal Superior", "CJ": "Conselho da Justiça",
}


class DatajudErro(Exception):
    """DataJud fora do ar, lento ou recusando a consulta."""


@dataclass
class Instancia:
    """Um registro do DataJud: o mesmo processo aparece uma vez em cada grau (ex.: JE e TR)."""

    dados: dict[str, Any]


def alias_do_tribunal(numero: str) -> str | None:
    """Índice do DataJud pelo número CNJ (NNNNNNN-DD.AAAA.J.TR.OOOO). None se não houver."""
    d = so_digitos(numero)
    if len(d) != 20:
        return None
    j, tr = d[13], int(d[14:16])
    if j == "8":  # Justiça Estadual
        if 1 <= tr <= 27:
            return "tjdft" if UFS[tr - 1] == "df" else f"tj{UFS[tr - 1]}"
    elif j == "4":  # Justiça Federal
        if 1 <= tr <= 6:
            return f"trf{tr}"
    elif j == "5":  # Justiça do Trabalho
        if tr == 0:
            return "tst"
        if 1 <= tr <= 24:
            return f"trt{tr}"
    elif j == "6":  # Justiça Eleitoral
        if tr == 0:
            return "tse"
        if 1 <= tr <= 27:
            return f"tre-{UFS[tr - 1]}"
    elif j == "7":  # Justiça Militar da União
        return "stm"
    elif j == "9":  # Justiça Militar Estadual (MG, RS, SP)
        return {13: "tjmmg", 21: "tjmrs", 26: "tjmsp"}.get(tr)
    elif j == "3":
        return "stj"
    return None


@dataclass
class DatajudClient:
    base_url: str = URL_PADRAO
    chave: str = CHAVE_PUBLICA
    timeout: float = 90.0
    transport: httpx.BaseTransport | None = None
    _cliente: httpx.Client | None = field(default=None, init=False, repr=False)

    def _http(self) -> httpx.Client:
        if self._cliente is None:
            self._cliente = httpx.Client(
                timeout=self.timeout, transport=self.transport,
                headers={"Accept": "application/json", "User-Agent": "dignissimo-estagiario/1.6"},
            )
        return self._cliente

    def consultar(self, numero: str) -> list[dict[str, Any]]:
        """Registros (`_source`) do processo no DataJud; lista vazia = não encontrado.

        Levanta DatajudErro se o DataJud não respondeu."""
        alias = alias_do_tribunal(numero)
        if alias is None:
            return []
        corpo = {"query": {"match": {"numeroProcesso": so_digitos(numero)}}, "size": 10}
        r = self._post(alias, corpo)
        if r.status_code in (401, 403) and self._renovar_chave():
            r = self._post(alias, corpo)
        if r.status_code == 404:  # índice inexistente (tribunal fora do DataJud)
            return []
        if r.status_code != 200:
            raise DatajudErro(f"O DataJud recusou a consulta (HTTP {r.status_code}).")
        try:
            hits = r.json()["hits"]["hits"]
        except (ValueError, KeyError, TypeError) as e:
            raise DatajudErro("O DataJud respondeu em formato inesperado.") from e
        return [h.get("_source") or {} for h in hits]

    def _post(self, alias: str, corpo: dict) -> httpx.Response:
        url = f"{self.base_url.rstrip('/')}/api_publica_{alias}/_search"
        try:
            return self._http().post(url, json=corpo, headers={"Authorization": f"APIKey {self.chave}"})
        except httpx.TimeoutException as e:
            raise DatajudErro("O DataJud demorou demais para responder.") from e
        except httpx.HTTPError as e:
            raise DatajudErro(f"Não foi possível falar com o DataJud ({e.__class__.__name__}).") from e

    def _renovar_chave(self) -> bool:
        """O CNJ troca a chave pública de vez em quando: relê a chave vigente na wiki do DataJud."""
        try:
            pagina = self._http().get(PAGINA_DA_CHAVE, follow_redirects=True).text
        except httpx.HTTPError:
            return False
        m = re.search(r"APIKey\s+([A-Za-z0-9+/=_-]{20,})", pagina)
        if not m or m.group(1) == self.chave:
            return False
        log.warning("Chave do DataJud mudou; usando a chave publicada na wiki do CNJ.")
        self.chave = m.group(1)
        return True


class FixturesDatajud(DatajudClient):
    """Simula o DataJud com backend/tests/fixtures/datajud.json (PJE_FONTE=fixtures)."""

    def __init__(self, arquivo: Path | None = None):
        super().__init__(base_url="fixtures")
        arquivo = arquivo or Path(__file__).resolve().parent.parent / "tests" / "fixtures" / "datajud.json"
        self._dados = json.loads(arquivo.read_text(encoding="utf-8"))

    def consultar(self, numero: str) -> list[dict[str, Any]]:
        d = so_digitos(numero)
        if d == "00099999920268269999":  # 0009999-99.2026.8.26.9999: simula DataJud fora do ar
            raise DatajudErro("O DataJud está fora do ar no momento.")
        return [r for r in self._dados if r.get("numeroProcesso") == d]


def criar_datajud(fonte: str, base_url: str = URL_PADRAO, chave: str = "") -> DatajudClient:
    if fonte == "fixtures":
        return FixturesDatajud()
    return DatajudClient(base_url=base_url or URL_PADRAO, chave=chave or CHAVE_PUBLICA)


# ---------------------------------------------------------------- normalização


def _data(valor: Any) -> str | None:
    """`dataAjuizamento` vem como "20181029000000" ou ISO ("2018-10-29T00:00:00.000Z"): devolve AAAA-MM-DD."""
    v = str(valor or "")
    if re.fullmatch(r"\d{8}(\d{6})?", v):
        return f"{v[0:4]}-{v[4:6]}-{v[6:8]}"
    m = re.match(r"(\d{4}-\d{2}-\d{2})", v)
    return m.group(1) if m else None


def _data_hora(valor: Any) -> str | None:
    """Data/hora do DataJud (UTC) no horário de Brasília, ISO 8601."""
    v = str(valor or "")
    if not v:
        return None
    try:
        dt = datetime.fromisoformat(v.replace("Z", "+00:00"))
    except ValueError:
        d = _data(v)
        return d
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=UTC)
    return dt.astimezone(_BRASILIA).replace(microsecond=0).isoformat()


def _nome(obj: Any) -> str:
    return (obj or {}).get("nome") or "" if isinstance(obj, dict) else ""


def _sigilo(nivel: int) -> str:
    return "Público" if nivel <= 0 else f"Segredo de justiça (nível {nivel})"


def _complementos(mov: dict[str, Any]) -> list[str]:
    out = []
    for c in mov.get("complementosTabelados") or []:
        nome = (c or {}).get("nome")
        if nome:
            out.append(str(nome))
    return out


def _movimento(mov: dict[str, Any], grau: str) -> dict[str, Any]:
    complementos = _complementos(mov)
    nome = mov.get("nome") or ""
    return {
        "data_hora": _data_hora(mov.get("dataHora")),
        "codigo": mov.get("codigo"),
        "nome": nome,
        "complementos": complementos,
        "descricao": f"{nome} ({', '.join(complementos)})" if complementos else nome,
        "orgao_julgador": _nome(mov.get("orgaoJulgador")),
        "grau": grau,
    }


def _instancia(src: dict[str, Any]) -> dict[str, Any]:
    grau = src.get("grau") or ""
    nivel = int(src.get("nivelSigilo") or 0)
    return {
        "tribunal": src.get("tribunal") or "",
        "grau": grau,
        "grau_descricao": GRAUS.get(grau, grau),
        "data_ajuizamento": _data(src.get("dataAjuizamento")),
        "classe": _nome(src.get("classe")),
        "classe_codigo": (src.get("classe") or {}).get("codigo"),
        "assuntos": [a.get("nome") for a in _assuntos(src) if a.get("nome")],
        "orgao_julgador": _nome(src.get("orgaoJulgador")),
        "nivel_sigilo": nivel,
        "sistema": _nome(src.get("sistema")),
        "formato": _nome(src.get("formato")),
        "ultima_atualizacao": _data_hora(src.get("dataHoraUltimaAtualizacao")),
    }


def _assuntos(src: dict[str, Any]) -> list[dict[str, Any]]:
    """`assuntos` vem como lista de objetos, mas há tribunais que mandam lista de listas."""
    out: list[dict[str, Any]] = []
    for a in src.get("assuntos") or []:
        if isinstance(a, list):
            out.extend(x for x in a if isinstance(x, dict))
        elif isinstance(a, dict):
            out.append(a)
    return out


def montar_processo(numero: str, registros: list[dict[str, Any]]) -> dict[str, Any]:
    """Junta os registros (um por grau) num só objeto para a ficha do processo.

    Campos de cima: os do registro atualizado mais recentemente (onde o processo está agora), exceto
    `data_ajuizamento`, que é a mais antiga (a distribuição original)."""
    insts = [_instancia(r) for r in registros]
    ordem = sorted(range(len(insts)), key=lambda i: insts[i]["ultima_atualizacao"] or "", reverse=True)
    insts_ord = [insts[i] for i in ordem]
    atual = insts_ord[0]
    datas = [i["data_ajuizamento"] for i in insts if i["data_ajuizamento"]]
    assuntos: list[str] = []
    for i in insts_ord:
        for a in i["assuntos"]:
            if a not in assuntos:
                assuntos.append(a)
    movimentos = [_movimento(m, r.get("grau") or "") for r in registros for m in r.get("movimentos") or []]
    movimentos.sort(key=lambda m: m["data_hora"] or "", reverse=True)
    nivel = max(i["nivel_sigilo"] for i in insts)
    return {
        "numero_processo": so_digitos(numero),
        "tribunal": atual["tribunal"],
        "data_ajuizamento": min(datas) if datas else None,
        "classe": atual["classe"],
        "assuntos": assuntos,
        "orgao_julgador": atual["orgao_julgador"],
        "grau": atual["grau"],
        "grau_descricao": atual["grau_descricao"],
        "nivel_sigilo": nivel,
        "sigiloso": nivel > 0,
        "sigilo_descricao": _sigilo(nivel),
        "sistema": atual["sistema"],
        "formato": atual["formato"],
        "ultima_atualizacao_tribunal": atual["ultima_atualizacao"],
        "instancias": insts_ord,
        "total_movimentos": len(movimentos),
        "movimentos": movimentos[:MAX_MOVIMENTOS],
    }
