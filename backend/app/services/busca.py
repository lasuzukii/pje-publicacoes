"""Busca ao vivo no PJe (a "busca do site")."""
from __future__ import annotations

import sqlite3
import unicodedata
from datetime import date, timedelta
from typing import Any

from .. import repositories as repo
from ..pje_client import Filtros, PjeClient
from ..relogio import Relogio

PERIODO_MAX_SEM_FILTRO = 31
PERIODO_PADRAO = 30


class BuscaInvalida(ValueError):
    pass


def _sem_acento(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s.lower()) if unicodedata.category(c) != "Mn")


def contem_texto(item: dict[str, Any], texto: str) -> bool:
    """Todas as palavras de `texto` aparecem no conteúdo (sem diferenciar acento/maiúscula)."""
    alvo = _sem_acento(" ".join([
        item["texto"], item["numero_processo"], item["numero_processo_mascara"], item["orgao"], item["classe"],
        item["tipo_documento"], item["tipo_comunicacao"], " ".join(d["nome"] for d in item["destinatarios"]),
    ]))
    return all(p in alvo for p in _sem_acento(texto).split())


def buscar_ao_vivo(
    conn: sqlite3.Connection,
    cliente: PjeClient,
    relogio: Relogio,
    *,
    perfil_id: int | None,
    nome: str = "",
    oab: str = "",
    uf: str = "",
    parte: str = "",
    processo: str = "",
    tribunal: str = "",
    inicio: date | None = None,
    fim: date | None = None,
    texto: str = "",
    pagina: int = 1,
) -> dict[str, Any]:
    if inicio and fim and inicio > fim:
        raise BuscaInvalida("A data inicial é depois da data final.")
    if oab and not uf:
        raise BuscaInvalida("Informe a UF da OAB.")
    tem_pessoa = any(x.strip() for x in (nome, oab, parte, processo))
    if not inicio and not fim:
        fim = relogio.hoje()
        inicio = fim - timedelta(days=PERIODO_PADRAO - 1)
    elif inicio and not fim:
        fim = min(relogio.hoje(), inicio + timedelta(days=PERIODO_MAX_SEM_FILTRO - 1))
    elif fim and not inicio:
        inicio = fim - timedelta(days=PERIODO_PADRAO - 1)
    assert inicio and fim
    if not tem_pessoa and (fim - inicio).days + 1 > PERIODO_MAX_SEM_FILTRO:
        raise BuscaInvalida(
            "Para buscar sem nome, OAB, parte ou processo, use um período de até 31 dias."
        )
    filtros = Filtros(
        nome_advogado=nome.strip(), numero_oab=oab.strip(), uf_oab=uf.strip(), nome_parte=parte.strip(),
        numero_processo=processo.strip(), tribunal=tribunal.strip(), inicio=inicio, fim=fim,
    )
    pg = cliente.buscar_pagina(filtros, pagina)
    # guarda tudo o que veio para permitir "salvar no perfil" depois
    repo.salvar_publicacoes(conn, pg.itens)
    itens = [i for i in pg.itens if contem_texto(i, texto)] if texto.strip() else pg.itens
    itens = repo.anotar_salvas(conn, perfil_id, itens)
    total = len(itens) if texto.strip() else pg.total
    return {"itens": itens, "pagina": pagina, "itens_por_pagina": 100, "total": total, "tem_mais": pg.tem_mais}
