"""Sincronização de um perfil com o PJe: busca por OAB e por nome, junta sem duplicar e grava."""
from __future__ import annotations

import sqlite3
from datetime import timedelta
from typing import Any

from .. import repositories as repo
from ..pje_client import Filtros, PjeClient, PjeErro
from ..relogio import Relogio

JANELA_MAX_DIAS = 31  # consultas longas são quebradas em janelas para não sobrecarregar o PJe


def filtros_do_perfil(perfil: dict[str, Any]) -> list[Filtros]:
    """Uma consulta por OAB (mais precisa) e outra pelo nome (pega publicações sem OAB cadastrada)."""
    filtros = []
    if perfil["oab_numero"]:
        filtros.append(Filtros(numero_oab=perfil["oab_numero"], uf_oab=perfil["oab_uf"]))
    if perfil["nome"]:
        filtros.append(Filtros(nome_advogado=perfil["nome"]))
    return filtros


def _buscar_em_janelas(cliente: PjeClient, base: Filtros, inicio, fim) -> dict[int, dict[str, Any]]:
    encontrados: dict[int, dict[str, Any]] = {}
    janela_ini = inicio
    while janela_ini <= fim:
        janela_fim = min(fim, janela_ini + timedelta(days=JANELA_MAX_DIAS - 1))
        base.inicio, base.fim = janela_ini, janela_fim
        for item in cliente.buscar_todas(base):
            encontrados[item["id"]] = item
        janela_ini = janela_fim + timedelta(days=1)
    return encontrados


def buscar_acompanhamento(
    conn: sqlite3.Connection, cliente: PjeClient, relogio: Relogio, *, processo: str = "", parte: str = "",
    dias: int,
) -> int | None:
    """Lê no Diário as publicações de um processo ou de uma parte acompanhados e guarda no servidor (sem pôr no
    perfil: elas aparecem nas abas Processos e Clientes). Devolve quantas achou, ou None se o PJe falhou."""
    fim = relogio.hoje()
    inicio = fim - timedelta(days=dias - 1)
    try:
        itens = _buscar_em_janelas(cliente, Filtros(numero_processo=processo, nome_parte=parte), inicio, fim)
    except PjeErro:
        return None
    repo.salvar_publicacoes(conn, itens.values())
    return len(itens)


def sincronizar_acompanhados(
    conn: sqlite3.Connection, cliente: PjeClient, relogio: Relogio, perfil_id: int, dias: int
) -> None:
    """Processos e clientes acompanhados do perfil. Falha do PJe num deles não atrapalha os outros."""
    for numero in repo.numeros_acompanhados(conn, perfil_id):
        buscar_acompanhamento(conn, cliente, relogio, processo=numero, dias=dias)
    for nome in repo.nomes_de_clientes(conn, perfil_id):
        buscar_acompanhamento(conn, cliente, relogio, parte=nome, dias=dias)


def sincronizar_perfil(
    conn: sqlite3.Connection, cliente: PjeClient, relogio: Relogio, perfil: dict[str, Any], dias: int
) -> dict[str, Any]:
    fim = relogio.hoje()
    inicio = fim - timedelta(days=dias - 1)
    encontrados: dict[int, dict[str, Any]] = {}
    for base in filtros_do_perfil(perfil):
        encontrados.update(_buscar_em_janelas(cliente, base, inicio, fim))
    itens = list(encontrados.values())
    repo.salvar_publicacoes(conn, itens)
    agora = relogio.agora_iso()
    novas = repo.vincular(conn, perfil["id"], [i["id"] for i in itens], agora)
    repo.marcar_sincronizado(conn, perfil["id"], agora)
    sincronizar_acompanhados(conn, cliente, relogio, perfil["id"], dias)
    return {"encontradas": len(itens), "novas": novas, "inicio": inicio.isoformat(), "fim": fim.isoformat()}
