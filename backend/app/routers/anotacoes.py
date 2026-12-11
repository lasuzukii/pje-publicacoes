"""Anotações do advogado numa publicação: criar, editar e apagar (os anexos ficam nas rotas de anexos)."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Response

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import get_conn, get_estado, nao_encontrado, publicacao_ou_404
from ..schemas import AnotacaoEntrada
from .anexos import caminho_anexo

router = APIRouter(prefix="/perfis", tags=["anotacoes"])


def _anotacao_ou_404(conn, perfil_id: int, pub_id: int, anot_id: int) -> dict:
    publicacao_ou_404(conn, perfil_id, pub_id)
    a = repo.obter_anotacao(conn, perfil_id, pub_id, anot_id)
    if a is None:
        raise nao_encontrado("Anotação")
    return a


@router.post("/{perfil_id}/publicacoes/{pub_id}/anotacoes", status_code=201)
def criar(perfil_id: int, pub_id: int, dados: AnotacaoEntrada, conn=Depends(get_conn), estado=Depends(get_estado),
          ator: Ator = Depends(ator_atual)):
    pub = publicacao_ou_404(conn, perfil_id, pub_id)
    agora = estado.relogio.agora_iso()
    if not pub["salva"]:  # veio da busca ao vivo: guarda no perfil primeiro
        repo.vincular(conn, perfil_id, [pub_id], agora)
    anot_id = repo.criar_anotacao(conn, perfil_id, pub_id, dados.texto, agora, autor=ator.autor)
    repo.sincronizar_nota(conn, perfil_id, pub_id)
    return repo.obter_anotacao(conn, perfil_id, pub_id, anot_id)


@router.patch("/{perfil_id}/publicacoes/{pub_id}/anotacoes/{anot_id}")
def editar(perfil_id: int, pub_id: int, anot_id: int, dados: AnotacaoEntrada, conn=Depends(get_conn),
           estado=Depends(get_estado)):
    _anotacao_ou_404(conn, perfil_id, pub_id, anot_id)
    repo.editar_anotacao(conn, anot_id, dados.texto, estado.relogio.agora_iso())
    repo.sincronizar_nota(conn, perfil_id, pub_id)
    return repo.obter_anotacao(conn, perfil_id, pub_id, anot_id)


@router.delete("/{perfil_id}/publicacoes/{pub_id}/anotacoes/{anot_id}", status_code=204)
def apagar(perfil_id: int, pub_id: int, anot_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    _anotacao_ou_404(conn, perfil_id, pub_id, anot_id)
    for anexo in repo.apagar_anotacao(conn, anot_id):
        caminho_anexo(estado, anexo).unlink(missing_ok=True)
    repo.sincronizar_nota(conn, perfil_id, pub_id)
    return Response(status_code=204)
