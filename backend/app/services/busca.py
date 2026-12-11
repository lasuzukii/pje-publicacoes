"""Busca ao vivo no PJe (a "busca do site")."""
from __future__ import annotations

import sqlite3
from datetime import date, timedelta
from typing import Any

from .. import repositories as repo
from ..pje_client import Filtros, PjeClient
from ..relogio import Relogio

PERIODO_MAX_SEM_FILTRO = 31
PERIODO_PADRAO = 30


class BuscaInvalida(ValueError):
    pass


def ordenar(itens: list[dict[str, Any]], ordem: str, hoje: str) -> list[dict[str, Any]]:
    """Ordena a página buscada. "prazo" mantém só prazos/audiências de hoje em diante, do mais próximo."""
    if ordem == "data_asc":
        return sorted(itens, key=lambda i: (i["data_disponibilizacao"], i["id"]))
    if ordem == "prazo":
        futuros = [i for i in itens if i.get("prazo") and i["prazo"].get("data") and i["prazo"]["data"] >= hoje]
        return sorted(futuros, key=lambda i: (i["prazo"]["data"], i["id"]))
    return sorted(itens, key=lambda i: (i["data_disponibilizacao"], i["id"]), reverse=True)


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
    ordem: str = "data_desc",
    categorias: list[str] | None = None,
) -> dict[str, Any]:
    if inicio and fim and inicio > fim:
        raise BuscaInvalida("A data inicial é depois da data final.")
    if oab and not uf:
        raise BuscaInvalida("Informe a UF da OAB.")
    tem_pessoa = any(x.strip() for x in (nome, oab, parte, processo, texto, tribunal))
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
            "Para buscar sem nome, OAB, parte, processo, texto ou tribunal, use um período de até 31 dias."
        )
    filtros = Filtros(
        nome_advogado=nome.strip(), numero_oab=oab.strip(), uf_oab=uf.strip(), nome_parte=parte.strip(),
        numero_processo=processo.strip(), tribunal=tribunal.strip(), texto=texto.strip(), inicio=inicio, fim=fim,
    )
    pg = cliente.buscar_pagina(filtros, pagina)
    # guarda tudo o que veio para permitir "salvar no perfil" depois
    repo.salvar_publicacoes(conn, pg.itens)
    itens = ordenar(repo.anotar_salvas(conn, perfil_id, pg.itens), ordem, relogio.hoje().isoformat())
    if categorias:  # o PJe não filtra por categoria: vale para a página buscada
        itens = [i for i in itens if i["categoria"] in categorias]
    return {"itens": itens, "pagina": pagina, "itens_por_pagina": filtros.itens_por_pagina(), "total": pg.total,
            "tem_mais": pg.tem_mais}
