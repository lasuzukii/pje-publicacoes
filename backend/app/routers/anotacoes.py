"""Anotações numa publicação: criar, editar e apagar (os anexos ficam nas rotas de anexos).

As anotações são do escritório: quem abre a publicação vê as anotações de todos os perfis do escritório que a
têm. Anotar uma publicação que não está no seu perfil, mas está no de um colega, grava a anotação no perfil do
colega (a publicação não entra na sua lista). Menções com @ geram notificações para os colegas citados.
"""
from __future__ import annotations

from fastapi import APIRouter, Depends, Response

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import erro, get_conn, get_estado, nao_encontrado, publicacao_ou_404
from ..schemas import AnotacaoEntrada
from .anexos import caminho_anexo

router = APIRouter(prefix="/perfis", tags=["anotacoes"])


def _anotacao_ou_404(conn, perfil_id: int, pub_id: int, anot_id: int) -> dict:
    publicacao_ou_404(conn, perfil_id, pub_id)
    a = repo.obter_anotacao(conn, perfil_id, pub_id, anot_id, escritorio=True)
    if a is None:
        raise nao_encontrado("Anotação")
    return a


def _so_quem_escreveu(ator: Ator, a: dict) -> None:
    """Com login, só quem escreveu muda ou apaga a anotação (anotação antiga, sem autor: qualquer um)."""
    autor = (a.get("autor") or {}).get("id")
    if ator.usuario is not None and autor and autor != f"u_{ator.usuario['id']}":
        raise erro(403, "somente_autor", "Só quem escreveu pode mudar ou apagar esta anotação.")


def perfil_para_anotar(conn, perfil_id: int, pub: dict, agora: str) -> int:
    """Onde gravar uma anotação nova: no próprio perfil se a publicação está nele; senão no de um colega do
    escritório que a tem; senão (veio da busca ao vivo) guarda no próprio perfil primeiro."""
    if pub["salva"]:
        return perfil_id
    colegas = [p for p in pub.get("perfis_escritorio") or [] if p != perfil_id]
    if colegas:
        return colegas[0]
    repo.vincular(conn, perfil_id, [pub["id"]], agora)
    return perfil_id


def _avisar(conn, ator: Ator, dados: AnotacaoEntrada, anot: dict, pub_id: int, agora: str) -> None:
    if not dados.mencoes or ator.usuario is None:
        return
    repo.notificar_mencoes(conn, escritorio_id=ator.escritorio_id, autor=ator.autor, mencoes=dados.mencoes,
                           perfil_id=anot["perfil_id"], pub_id=pub_id, anotacao_id=anot["id"], texto=anot["texto"],
                           agora=agora)


@router.post("/{perfil_id}/publicacoes/{pub_id}/anotacoes", status_code=201)
def criar(perfil_id: int, pub_id: int, dados: AnotacaoEntrada, conn=Depends(get_conn), estado=Depends(get_estado),
          ator: Ator = Depends(ator_atual)):
    pub = publicacao_ou_404(conn, perfil_id, pub_id)
    agora = estado.relogio.agora_iso()
    alvo = perfil_para_anotar(conn, perfil_id, pub, agora)
    anot_id = repo.criar_anotacao(conn, alvo, pub_id, dados.texto, agora, autor=ator.autor)
    repo.sincronizar_nota(conn, alvo, pub_id)
    anot = repo.obter_anotacao(conn, alvo, pub_id, anot_id)
    _avisar(conn, ator, dados, anot, pub_id, agora)  # type: ignore[arg-type]
    return anot


@router.patch("/{perfil_id}/publicacoes/{pub_id}/anotacoes/{anot_id}")
def editar(perfil_id: int, pub_id: int, anot_id: int, dados: AnotacaoEntrada, conn=Depends(get_conn),
           estado=Depends(get_estado), ator: Ator = Depends(ator_atual)):
    a = _anotacao_ou_404(conn, perfil_id, pub_id, anot_id)
    _so_quem_escreveu(ator, a)
    agora = estado.relogio.agora_iso()
    repo.editar_anotacao(conn, anot_id, dados.texto, agora)
    repo.sincronizar_nota(conn, a["perfil_id"], pub_id)
    anot = repo.obter_anotacao(conn, a["perfil_id"], pub_id, anot_id)
    _avisar(conn, ator, dados, anot, pub_id, agora)  # type: ignore[arg-type]
    return anot


@router.delete("/{perfil_id}/publicacoes/{pub_id}/anotacoes/{anot_id}", status_code=204)
def apagar(perfil_id: int, pub_id: int, anot_id: int, conn=Depends(get_conn), estado=Depends(get_estado),
           ator: Ator = Depends(ator_atual)):
    a = _anotacao_ou_404(conn, perfil_id, pub_id, anot_id)
    _so_quem_escreveu(ator, a)
    for anexo in repo.apagar_anotacao(conn, anot_id):
        caminho_anexo(estado, anexo).unlink(missing_ok=True)
    repo.sincronizar_nota(conn, a["perfil_id"], pub_id)
    return Response(status_code=204)
