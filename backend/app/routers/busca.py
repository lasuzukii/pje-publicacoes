from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query

from .. import repositories as repo
from ..deps import get_conn, get_estado, invalido, ler_categorias, nao_encontrado
from ..services.busca import BuscaInvalida, buscar_ao_vivo

router = APIRouter(tags=["busca"])


@router.get("/busca")
def busca(
    perfil_id: int | None = None,
    nome: str = "",
    oab: str = "",
    uf: str = "",
    parte: str = "",
    processo: str = "",
    tribunal: str = "",
    inicio: date | None = None,
    fim: date | None = None,
    texto: str = "",
    pagina: int = Query(1, ge=1, le=50),
    ordem: Literal["data_desc", "data_asc", "prazo"] = "data_desc",
    categoria: str = "",
    conn=Depends(get_conn),
    estado=Depends(get_estado),
):
    if perfil_id is not None and repo.obter_perfil(conn, perfil_id) is None:
        raise nao_encontrado("Perfil")
    try:
        return buscar_ao_vivo(
            conn, estado.cliente, estado.relogio, perfil_id=perfil_id, nome=nome, oab=oab, uf=uf, parte=parte,
            processo=processo, tribunal=tribunal, inicio=inicio, fim=fim, texto=texto, pagina=pagina, ordem=ordem,
            categorias=ler_categorias(categoria),
        )
    except BuscaInvalida as e:
        raise invalido(str(e)) from e


def _achados(advogados: list[dict], oab: str, uf: str) -> list[tuple[str, str]]:
    """(nome, uf) dos advogados com esse número de OAB (e UF, se informada)."""
    achados = []
    for a in advogados:
        if str(a.get("numero_oab") or "").lstrip("0") != oab.lstrip("0") or not a.get("nome"):
            continue
        uf_a = (a.get("uf_oab") or "").upper()
        if uf and uf_a != uf:
            continue
        achados.append((a["nome"], uf_a))
    return achados


def _escolher(achados: list[tuple[str, str]]) -> dict | None:
    """Sem UF, só responde se o número aponta para uma pessoa só."""
    from ..texto import corrigir_caixa

    if not achados:
        return None
    ufs = {u for _, u in achados}
    if len(ufs) > 1:
        return None
    nome, uf = achados[0]
    return {"nome": corrigir_caixa(nome), "uf": uf or None, "fonte": "diario"}


@router.get("/advogados/nome")
def nome_pela_oab(oab: str = Query(..., min_length=1, max_length=12), uf: str = Query("", max_length=2),
                  conn=Depends(get_conn), estado=Depends(get_estado)):
    """Nome do advogado como aparece nas publicações do Diário (procura no que já foi lido e depois no PJe).
    Sem `uf`, só responde quando o número pertence a uma pessoa só (e devolve a UF achada).
    Não há consulta oficial ao cadastro da OAB; sem publicação no último ano, volta `null`."""
    import json
    from datetime import timedelta

    from ..pje_client import Filtros, PjeErro

    oab = "".join(c for c in oab if c.isdigit())
    uf = uf.strip().upper()
    if not oab:
        raise invalido("Informe o número da OAB.")
    vazio = {"nome": None, "uf": None, "fonte": None}
    achados: list[tuple[str, str]] = []
    for r in conn.execute("SELECT advogados_json FROM publicacoes WHERE advogados_json LIKE ? "
                          "ORDER BY data_disponibilizacao DESC LIMIT 200", (f"%{oab}%",)):
        achados += _achados(json.loads(r["advogados_json"] or "[]"), oab, uf)
    if achados:
        return _escolher(achados) or vazio
    hoje = estado.relogio.hoje()
    for dias in (90, 365):
        try:
            pg = estado.cliente.buscar_pagina(
                Filtros(numero_oab=oab, uf_oab=uf, inicio=hoje - timedelta(days=dias), fim=hoje), 1)
        except PjeErro:
            return vazio
        for item in pg.itens:
            achados += _achados(item.get("advogados") or [], oab, uf)
        if achados:
            return _escolher(achados) or vazio
    return vazio
