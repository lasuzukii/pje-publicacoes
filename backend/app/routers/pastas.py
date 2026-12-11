"""Pastas das publicações salvas."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Response

from .. import repositories as repo
from ..deps import get_conn, get_estado, invalido, nao_encontrado, perfil_ou_404
from ..schemas import PastaEntrada

router = APIRouter(prefix="/perfis", tags=["pastas"])


def _pasta_ou_404(conn, perfil_id: int, pasta_id: int) -> dict:
    p = repo.obter_pasta(conn, perfil_id, pasta_id)
    if p is None:
        raise nao_encontrado("Pasta")
    return p


@router.get("/{perfil_id}/pastas")
def listar_pastas(perfil_id: int, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    return repo.listar_pastas(conn, perfil_id)


@router.post("/{perfil_id}/pastas", status_code=201)
def criar_pasta(perfil_id: int, dados: PastaEntrada, conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil_ou_404(conn, perfil_id)
    if repo.nome_pasta_em_uso(conn, perfil_id, dados.nome):
        raise invalido("Já existe uma pasta com esse nome.")
    pid = repo.criar_pasta(conn, perfil_id, dados.nome, dados.cor, estado.relogio.agora_iso())
    return _pasta_ou_404(conn, perfil_id, pid)


@router.put("/{perfil_id}/pastas/{pasta_id}")
def atualizar_pasta(perfil_id: int, pasta_id: int, dados: PastaEntrada, conn=Depends(get_conn)):
    _pasta_ou_404(conn, perfil_id, pasta_id)
    if repo.nome_pasta_em_uso(conn, perfil_id, dados.nome, exceto=pasta_id):
        raise invalido("Já existe uma pasta com esse nome.")
    repo.atualizar_pasta(conn, pasta_id, dados.nome, dados.cor)
    return _pasta_ou_404(conn, perfil_id, pasta_id)


@router.delete("/{perfil_id}/pastas/{pasta_id}", status_code=204)
def apagar_pasta(perfil_id: int, pasta_id: int, conn=Depends(get_conn)):
    _pasta_ou_404(conn, perfil_id, pasta_id)
    repo.apagar_pasta(conn, pasta_id)
    return Response(status_code=204)
