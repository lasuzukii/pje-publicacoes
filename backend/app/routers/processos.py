"""Dados do processo que não vêm do Diário: DataJud (CNJ), pelo número do processo."""
from __future__ import annotations

from fastapi import APIRouter, Depends

from ..deps import get_estado, invalido
from ..texto import so_digitos

router = APIRouter(prefix="/processos", tags=["processos"])


@router.get("/{numero}/datajud")
def datajud(numero: str, atualizar: bool = False, estado=Depends(get_estado)):
    d = so_digitos(numero)
    if len(d) != 20:
        raise invalido("Número do processo inválido (são 20 dígitos, ex.: 0001234-56.2026.8.26.0100).")
    return estado.datajud.obter(d, atualizar=atualizar)
