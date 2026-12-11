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
