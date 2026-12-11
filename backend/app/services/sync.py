"""Sincronização de um perfil com o PJe: busca por OAB e por nome, junta sem duplicar e grava."""
from __future__ import annotations

import sqlite3
from datetime import timedelta
from typing import Any

from .. import repositories as repo
from ..pje_client import Filtros, PjeClient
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


def sincronizar_perfil(
    conn: sqlite3.Connection, cliente: PjeClient, relogio: Relogio, perfil: dict[str, Any], dias: int
) -> dict[str, Any]:
    fim = relogio.hoje()
    inicio = fim - timedelta(days=dias - 1)
    encontrados: dict[int, dict[str, Any]] = {}
    for base in filtros_do_perfil(perfil):
        janela_ini = inicio
        while janela_ini <= fim:
            janela_fim = min(fim, janela_ini + timedelta(days=JANELA_MAX_DIAS - 1))
            base.inicio, base.fim = janela_ini, janela_fim
            for item in cliente.buscar_todas(base):
                encontrados[item["id"]] = item
            janela_ini = janela_fim + timedelta(days=1)
    itens = list(encontrados.values())
    repo.salvar_publicacoes(conn, itens)
    agora = relogio.agora_iso()
    novas = repo.vincular(conn, perfil["id"], [i["id"] for i in itens], agora)
    repo.marcar_sincronizado(conn, perfil["id"], agora)
    return {"encontradas": len(itens), "novas": novas, "inicio": inicio.isoformat(), "fim": fim.isoformat()}
