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


def _nome_na_lista(advogados: list[dict], oab: str, uf: str) -> str | None:
    for a in advogados:
        if str(a.get("numero_oab") or "").lstrip("0") == oab.lstrip("0") and (a.get("uf_oab") or "").upper() == uf:
            return a.get("nome") or None
    return None


@router.get("/advogados/nome")
def nome_pela_oab(oab: str = Query(..., min_length=1, max_length=10), uf: str = Query(..., min_length=2, max_length=2),
                  conn=Depends(get_conn), estado=Depends(get_estado)):
    """Nome do advogado como aparece nas publicações do Diário (procura no que já foi lido e depois no PJe).
    Não há consulta oficial ao cadastro da OAB; sem publicação recente, volta `null`."""
    import json
    from datetime import timedelta

    from ..pje_client import Filtros, PjeErro
    from ..texto import corrigir_caixa

    oab = "".join(c for c in oab if c.isdigit())
    uf = uf.upper()
    if not oab:
        raise invalido("Informe o número da OAB.")
    for r in conn.execute("SELECT advogados_json FROM publicacoes WHERE advogados_json LIKE ? LIMIT 50",
                          (f"%{oab}%",)):
        nome = _nome_na_lista(json.loads(r["advogados_json"] or "[]"), oab, uf)
        if nome:
            return {"nome": corrigir_caixa(nome), "fonte": "diario"}
    hoje = estado.relogio.hoje()
    try:
        pg = estado.cliente.buscar_pagina(
            Filtros(numero_oab=oab, uf_oab=uf, inicio=hoje - timedelta(days=90), fim=hoje), 1)
    except PjeErro:
        return {"nome": None, "fonte": None}
    for item in pg.itens:
        nome = _nome_na_lista(item.get("advogados") or [], oab, uf)
        if nome:
            return {"nome": nome, "fonte": "diario"}
    return {"nome": None, "fonte": None}
