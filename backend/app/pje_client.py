"""Cliente da API pública do Comunica PJe (DJEN).

É o único módulo que fala com o PJe. Cuida de paginação, novas tentativas em
erro 429/5xx e converte cada item para o formato interno (ver docs/API.md).
"""
from __future__ import annotations

import html
import json
import re
import time
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any

import httpx

ITENS_POR_PAGINA = 100
# Regra do PJe (confirmada no servidor em 10/12/2026): sem nenhum destes filtros,
# a consulta só aceita até 5 itens por página.
ITENS_SEM_FILTRO = 5
FILTROS_FORTES = ("siglaTribunal", "texto", "nomeParte", "nomeAdvogado", "numeroOab", "numeroProcesso")
MAX_PAGINAS = 50  # trava de segurança: 5.000 itens por consulta


class PjeErro(Exception):
    """Erro ao consultar o PJe. `codigo` segue docs/API.md."""

    def __init__(self, codigo: str, mensagem: str):
        super().__init__(mensagem)
        self.codigo = codigo
        self.mensagem = mensagem


@dataclass
class Filtros:
    nome_advogado: str = ""
    numero_oab: str = ""
    uf_oab: str = ""
    nome_parte: str = ""
    numero_processo: str = ""
    tribunal: str = ""
    texto: str = ""
    inicio: date | None = None
    fim: date | None = None

    def params(self) -> dict[str, str]:
        p: dict[str, str] = {}
        if self.nome_advogado:
            p["nomeAdvogado"] = self.nome_advogado
        if self.numero_oab:
            p["numeroOab"] = self.numero_oab
        if self.uf_oab:
            p["ufOab"] = self.uf_oab.upper()
        if self.nome_parte:
            p["nomeParte"] = self.nome_parte
        if self.numero_processo:
            p["numeroProcesso"] = so_digitos(self.numero_processo)
        if self.tribunal:
            p["siglaTribunal"] = self.tribunal.upper()
        if self.texto:
            p["texto"] = self.texto
        if self.inicio:
            p["dataDisponibilizacaoInicio"] = self.inicio.isoformat()
        if self.fim:
            p["dataDisponibilizacaoFim"] = self.fim.isoformat()
        return p

    def itens_por_pagina(self) -> int:
        return ITENS_POR_PAGINA if any(k in FILTROS_FORTES for k in self.params()) else ITENS_SEM_FILTRO


@dataclass
class PaginaPje:
    itens: list[dict[str, Any]]
    total: int
    pagina: int
    tem_mais: bool


@dataclass
class PjeClient:
    base_url: str
    timeout: float = 30.0
    tentativas: int = 4
    espera_base: float = 2.0
    dormir: Callable[[float], None] = time.sleep
    transport: httpx.BaseTransport | None = None
    _cliente: httpx.Client | None = field(default=None, init=False, repr=False)

    def _http(self) -> httpx.Client:
        if self._cliente is None:
            self._cliente = httpx.Client(
                timeout=self.timeout,
                transport=self.transport,
                headers={"Accept": "application/json", "User-Agent": "dignissimo-estagiario/1.0"},
            )
        return self._cliente

    def buscar_pagina(self, filtros: Filtros, pagina: int = 1) -> PaginaPje:
        n = filtros.itens_por_pagina()
        params = {**filtros.params(), "pagina": str(pagina), "itensPorPagina": str(n)}
        dados = self._get(params)
        brutos = dados.get("items") or []
        itens = [normalizar_item(b) for b in brutos]
        # O "count" do PJe nem sempre é confiável (vem limitado a 10.000 e, filtrando
        # só por tribunal, vem igual ao tamanho da página). Por isso: página cheia = pode ter mais.
        anteriores = (pagina - 1) * n
        total = max(int(dados.get("count") or 0), anteriores + len(brutos))
        tem_mais = len(brutos) >= n or anteriores + len(brutos) < total
        if not brutos:
            tem_mais = False
        return PaginaPje(itens=itens, total=total, pagina=pagina, tem_mais=tem_mais)

    def buscar_todas(self, filtros: Filtros) -> list[dict[str, Any]]:
        todos: list[dict[str, Any]] = []
        for pagina in range(1, MAX_PAGINAS + 1):
            pg = self.buscar_pagina(filtros, pagina)
            todos.extend(pg.itens)
            if not pg.tem_mais:
                break
        return todos

    def original(self, hash_: str, link: str, nome_base: str) -> Original | None:
        return baixar_original(self, hash_, link, nome_base)

    def _get(self, params: dict[str, str]) -> dict[str, Any]:
        ultimo = ""
        for tentativa in range(self.tentativas):
            try:
                r = self._http().get(self.base_url, params=params)
            except httpx.TimeoutException:
                ultimo = "tempo"
            except httpx.HTTPError as e:
                raise PjeErro("pje_indisponivel", f"Não foi possível falar com o PJe ({e.__class__.__name__}).") from e
            else:
                if r.status_code == 200:
                    try:
                        return r.json()
                    except ValueError as e:
                        raise PjeErro("pje_indisponivel", "O PJe respondeu em formato inesperado.") from e
                if r.status_code == 429:
                    ultimo = "limite"
                elif r.status_code in (401, 403):
                    raise PjeErro(
                        "pje_indisponivel",
                        "O PJe recusou a consulta (acesso bloqueado). A API só aceita servidores no Brasil.",
                    )
                elif r.status_code >= 500:
                    ultimo = f"http{r.status_code}"
                else:
                    raise PjeErro("pje_indisponivel", f"O PJe recusou a consulta: {_mensagem(r)}")
            if tentativa < self.tentativas - 1:
                self.dormir(self.espera_base * (2**tentativa))
        if ultimo == "limite":
            raise PjeErro("pje_limite", "O PJe pediu para esperar. Tente em instantes.")
        if ultimo == "tempo":
            raise PjeErro("pje_indisponivel", "O PJe demorou demais para responder.")
        raise PjeErro("pje_indisponivel", "O PJe está fora do ar no momento.")


def _mensagem(r: httpx.Response) -> str:
    try:
        m = r.json().get("message")
    except (ValueError, AttributeError):
        m = None
    return m or f"HTTP {r.status_code}"


@dataclass
class Original:
    conteudo: bytes
    tipo: str
    nome: str


def _e_pdf(r: httpx.Response) -> bool:
    return r.status_code == 200 and (r.content[:5] == b"%PDF-" or "pdf" in r.headers.get("content-type", ""))


def baixar_original(cliente: PjeClient, hash_: str, link: str, nome_base: str) -> Original | None:
    """Documento oficial da comunicação, quando o PJe entrega sem login.

    1º a certidão da comunicação no Comunica PJe (pelo hash); 2º o `link`, só se ele responder um PDF direto.
    Páginas com captcha/login (comuns nos tribunais) não servem: devolve None.
    """
    tentativas = []
    if hash_:
        tentativas.append(f"{cliente.base_url.rstrip('/')}/{hash_}/certidao")
    if link.startswith("https://") or link.startswith("http://"):
        tentativas.append(link)
    for url in tentativas:
        try:
            r = cliente._http().get(url, follow_redirects=True, headers={"Accept": "application/pdf,*/*"})
        except httpx.HTTPError:
            continue
        if _e_pdf(r):
            return Original(r.content, "application/pdf", f"{nome_base}.pdf")
    return None


class FixturesClient(PjeClient):
    """Simula o PJe com os dados de backend/tests/fixtures (PJE_FONTE=fixtures)."""

    def __init__(self, arquivo: Path | None = None):
        super().__init__(base_url="fixtures")
        arquivo = arquivo or Path(__file__).resolve().parent.parent / "tests" / "fixtures" / "comunicacoes.json"
        self._dados = json.loads(arquivo.read_text(encoding="utf-8"))

    def _get(self, params: dict[str, str]) -> dict[str, Any]:
        # imita a regra real do PJe
        if not any(k in FILTROS_FORTES for k in params) and int(params.get("itensPorPagina", 5)) > ITENS_SEM_FILTRO:
            raise PjeErro("pje_indisponivel", "O PJe recusou a consulta: limite de 5 itensPorPagina sem filtro.")
        itens = [i for i in self._dados["items"] if _casa_fixture(i, params)]
        itens.sort(key=lambda i: (i["data_disponibilizacao"], i["id"]), reverse=True)
        pagina = int(params.get("pagina", 1))
        n = int(params.get("itensPorPagina", ITENS_POR_PAGINA))
        return {"status": "success", "count": len(itens), "items": itens[(pagina - 1) * n : pagina * n]}

    def original(self, hash_: str, link: str, nome_base: str) -> Original | None:
        if not hash_:
            return None
        return Original(b"%PDF-1.4\n% certidao de teste " + hash_.encode() + b"\n%%EOF\n", "application/pdf",
                        f"{nome_base}.pdf")


def _casa_fixture(item: dict[str, Any], p: dict[str, str]) -> bool:
    advs = [d.get("advogado") or {} for d in item.get("destinatarioadvogados") or []]
    if "numeroOab" in p and not any(a.get("numero_oab") == p["numeroOab"] for a in advs):
        return False
    if "ufOab" in p and not any(a.get("uf_oab") == p["ufOab"] for a in advs):
        return False
    if "nomeAdvogado" in p and not any(p["nomeAdvogado"].upper() in (a.get("nome") or "").upper() for a in advs):
        return False
    if "nomeParte" in p and not any(
        p["nomeParte"].upper() in (d.get("nome") or "").upper() for d in item.get("destinatarios") or []
    ):
        return False
    if "numeroProcesso" in p and p["numeroProcesso"] != item.get("numero_processo"):
        return False
    if "siglaTribunal" in p and p["siglaTribunal"] != item.get("siglaTribunal"):
        return False
    if "texto" in p and _sem_acento(p["texto"]) not in _sem_acento(html_para_texto(item.get("texto") or "")):
        return False
    d = item.get("data_disponibilizacao", "")
    if "dataDisponibilizacaoInicio" in p and d < p["dataDisponibilizacaoInicio"]:
        return False
    if "dataDisponibilizacaoFim" in p and d > p["dataDisponibilizacaoFim"]:
        return False
    return True


# ---------------------------------------------------------------- normalização


def _sem_acento(s: str) -> str:
    import unicodedata

    return "".join(c for c in unicodedata.normalize("NFD", s.lower()) if unicodedata.category(c) != "Mn")


_TAG = re.compile(r"<[^>]+>")
_BLOCOS_OCULTOS = re.compile(r"<\s*(style|script|head)\b[^>]*>.*?<\s*/\s*\1\s*>", re.I | re.S)
_QUEBRA = re.compile(r"<\s*(br|/p|/div|/li|/tr|/h\d)\s*/?>", re.I)
_ESPACOS = re.compile(r"[ \t\r\f\v]+")
_LINHAS = re.compile(r"\n\s*\n\s*\n+")


def html_para_texto(conteudo: str) -> str:
    if not conteudo:
        return ""
    t = _BLOCOS_OCULTOS.sub(" ", conteudo)
    t = _QUEBRA.sub("\n", t)
    t = _TAG.sub("", t)
    t = html.unescape(t).replace("\xa0", " ")
    t = _ESPACOS.sub(" ", t)
    t = "\n".join(linha.strip() for linha in t.split("\n"))
    return _LINHAS.sub("\n\n", t).strip()


def so_digitos(valor: str) -> str:
    return re.sub(r"\D", "", valor or "")


def mascara_cnj(numero: str) -> str:
    d = so_digitos(numero)
    if len(d) != 20:
        return numero or ""
    return f"{d[0:7]}-{d[7:9]}.{d[9:13]}.{d[13]}.{d[14:16]}.{d[16:20]}"


def _data_iso(item: dict[str, Any]) -> str:
    v = item.get("data_disponibilizacao") or ""
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}.*", v):
        return v[:10]
    v = item.get("datadisponibilizacao") or v
    m = re.fullmatch(r"(\d{2})/(\d{2})/(\d{4}).*", v)
    if m:
        return f"{m.group(3)}-{m.group(2)}-{m.group(1)}"
    return v[:10]


def normalizar_item(b: dict[str, Any]) -> dict[str, Any]:
    """Converte um item bruto do PJe no formato `Publicacao` (sem campos do perfil)."""
    numero = so_digitos(str(b.get("numero_processo") or b.get("numeroprocessocommascara") or ""))
    texto_html = b.get("texto") or ""
    advogados = []
    for d in b.get("destinatarioadvogados") or []:
        a = d.get("advogado") or {}
        advogados.append(
            {"nome": a.get("nome") or "", "numero_oab": str(a.get("numero_oab") or ""), "uf_oab": a.get("uf_oab") or ""}
        )
    destinatarios = [{"nome": d.get("nome") or "", "polo": d.get("polo") or ""} for d in b.get("destinatarios") or []]
    return {
        "id": int(b["id"]),
        "data_disponibilizacao": _data_iso(b),
        "tribunal": b.get("siglaTribunal") or "",
        "tipo_comunicacao": b.get("tipoComunicacao") or "",
        "orgao": b.get("nomeOrgao") or "",
        "numero_processo": numero,
        "numero_processo_mascara": b.get("numeroprocessocommascara") or mascara_cnj(numero),
        "classe": b.get("nomeClasse") or "",
        "tipo_documento": b.get("tipoDocumento") or "",
        "link": b.get("link") or "",
        "hash": b.get("hash") or "",
        "texto": html_para_texto(texto_html),
        "texto_html": texto_html,
        "destinatarios": destinatarios,
        "advogados": advogados,
    }


def criar_cliente(fonte: str, base_url: str) -> PjeClient:
    return FixturesClient() if fonte == "fixtures" else PjeClient(base_url=base_url)
