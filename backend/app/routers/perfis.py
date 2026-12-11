from __future__ import annotations

import sqlite3
from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query, Response

from .. import repositories as repo
from ..deps import erro, get_conn, get_estado, invalido, nao_encontrado
from ..schemas import MarcasEntrada, PastaEntrada, PastasDaPublicacao, PerfilEntrada
from ..services import resumo as resumo_srv
from ..services.email import EmailErro
from ..services.sync import sincronizar_perfil

router = APIRouter(prefix="/perfis", tags=["perfis"])


def _perfil_ou_404(conn: sqlite3.Connection, perfil_id: int) -> dict:
    p = repo.obter_perfil(conn, perfil_id)
    if p is None:
        raise nao_encontrado("Perfil")
    return p


@router.get("")
def listar(conn=Depends(get_conn)):
    return repo.listar_perfis(conn)


@router.post("", status_code=201)
def criar(dados: PerfilEntrada, sincronizar: bool = True, conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil_id = repo.criar_perfil(conn, dados.model_dump(), estado.relogio.agora_iso())
    if sincronizar:
        # a 1ª sincronização não pode impedir a criação do perfil
        try:
            sincronizar_perfil(conn, estado.cliente, estado.relogio, _perfil_ou_404(conn, perfil_id), 30)
        except Exception:  # noqa: BLE001
            pass
    return _perfil_ou_404(conn, perfil_id)


@router.get("/{perfil_id}")
def obter(perfil_id: int, conn=Depends(get_conn)):
    return _perfil_ou_404(conn, perfil_id)


@router.put("/{perfil_id}")
def atualizar(perfil_id: int, dados: PerfilEntrada, conn=Depends(get_conn)):
    _perfil_ou_404(conn, perfil_id)
    repo.atualizar_perfil(conn, perfil_id, dados.model_dump())
    return _perfil_ou_404(conn, perfil_id)


@router.delete("/{perfil_id}", status_code=204)
def apagar(perfil_id: int, conn=Depends(get_conn)):
    _perfil_ou_404(conn, perfil_id)
    repo.apagar_perfil(conn, perfil_id)
    return Response(status_code=204)


@router.post("/{perfil_id}/sincronizar")
def sincronizar(perfil_id: int, dias: int = Query(30, ge=1, le=90), conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil = _perfil_ou_404(conn, perfil_id)
    return sincronizar_perfil(conn, estado.cliente, estado.relogio, perfil, dias)


@router.get("/{perfil_id}/publicacoes")
def publicacoes(
    perfil_id: int,
    q: str = "",
    inicio: date | None = None,
    fim: date | None = None,
    tribunal: str = "",
    somente_nao_lidas: bool = False,
    somente_favoritas: bool = False,
    pasta_id: int | None = None,
    sem_pasta: bool = False,
    ordem: Literal["data_desc", "data_asc", "prazo"] = "data_desc",
    pagina: int = Query(1, ge=1),
    itens_por_pagina: int = Query(20, ge=1, le=100),
    conn=Depends(get_conn),
    estado=Depends(get_estado),
):
    _perfil_ou_404(conn, perfil_id)
    if inicio and fim and inicio > fim:
        raise invalido("A data inicial é depois da data final.")
    return repo.buscar_publicacoes(
        conn, perfil_id, q=q, inicio=inicio.isoformat() if inicio else None, fim=fim.isoformat() if fim else None,
        tribunal=tribunal, somente_nao_lidas=somente_nao_lidas, somente_favoritas=somente_favoritas,
        pasta_id=pasta_id, sem_pasta=sem_pasta, ordem=ordem, hoje=estado.relogio.hoje().isoformat(), pagina=pagina, itens_por_pagina=itens_por_pagina,
    )


@router.post("/{perfil_id}/publicacoes/marcar-todas-lidas")
def marcar_todas_lidas(perfil_id: int, data: date | None = None, conn=Depends(get_conn)):
    _perfil_ou_404(conn, perfil_id)
    return {"atualizadas": repo.marcar_todas_lidas(conn, perfil_id, data.isoformat() if data else None)}


@router.get("/{perfil_id}/publicacoes/{pub_id}")
def publicacao(perfil_id: int, pub_id: int, conn=Depends(get_conn)):
    _perfil_ou_404(conn, perfil_id)
    p = repo.obter_publicacao(conn, perfil_id, pub_id)
    if p is None:
        raise nao_encontrado("Publicação")
    return p


@router.patch("/{perfil_id}/publicacoes/{pub_id}")
def marcar(perfil_id: int, pub_id: int, dados: MarcasEntrada, conn=Depends(get_conn)):
    _perfil_ou_404(conn, perfil_id)
    if not repo.atualizar_marcas(conn, perfil_id, pub_id, dados.model_dump()):
        raise nao_encontrado("Publicação")
    return repo.obter_publicacao(conn, perfil_id, pub_id)


@router.post("/{perfil_id}/publicacoes/{pub_id}/salvar")
def salvar(perfil_id: int, pub_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    _perfil_ou_404(conn, perfil_id)
    if repo.obter_publicacao(conn, perfil_id, pub_id) is None:
        raise nao_encontrado("Publicação")
    repo.vincular(conn, perfil_id, [pub_id], estado.relogio.agora_iso())
    return repo.obter_publicacao(conn, perfil_id, pub_id)


@router.get("/{perfil_id}/resumo")
def resumo(perfil_id: int, data: date | None = None, conn=Depends(get_conn), estado=Depends(get_estado)):
    _perfil_ou_404(conn, perfil_id)
    return resumo_srv.obter_ou_gerar(conn, estado.relogio, perfil_id, data or estado.relogio.hoje())


@router.post("/{perfil_id}/resumo/enviar")
def enviar_resumo(perfil_id: int, data: date | None = None, conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil = _perfil_ou_404(conn, perfil_id)
    if not estado.config.smtp_ativo:
        raise invalido("O envio de e-mail não está configurado no servidor.")
    if not perfil["email"]:
        raise invalido("Cadastre um e-mail no perfil.")
    r = resumo_srv.gerar_resumo(conn, estado.relogio, perfil_id, data or estado.relogio.hoje())
    try:
        resumo_srv.enviar_resumo(conn, estado.config, estado.relogio, {**perfil, "receber_email": True}, r, estado.enviador)
    except EmailErro as e:
        raise erro(502, "email_falhou", str(e)) from e
    return resumo_srv.montar_resposta(conn, perfil_id, r["data"])


# -------------------------------------------------------------------- pastas


def _pasta_ou_404(conn, perfil_id: int, pasta_id: int) -> dict:
    p = repo.obter_pasta(conn, perfil_id, pasta_id)
    if p is None:
        raise nao_encontrado("Pasta")
    return p


@router.get("/{perfil_id}/pastas")
def listar_pastas(perfil_id: int, conn=Depends(get_conn)):
    _perfil_ou_404(conn, perfil_id)
    return repo.listar_pastas(conn, perfil_id)


@router.post("/{perfil_id}/pastas", status_code=201)
def criar_pasta(perfil_id: int, dados: PastaEntrada, conn=Depends(get_conn), estado=Depends(get_estado)):
    _perfil_ou_404(conn, perfil_id)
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


@router.put("/{perfil_id}/publicacoes/{pub_id}/pastas")
def definir_pastas(perfil_id: int, pub_id: int, dados: PastasDaPublicacao, conn=Depends(get_conn),
                   estado=Depends(get_estado)):
    _perfil_ou_404(conn, perfil_id)
    pub = repo.obter_publicacao(conn, perfil_id, pub_id)
    if pub is None:
        raise nao_encontrado("Publicação")
    validas = {p["id"] for p in repo.listar_pastas(conn, perfil_id)}
    if any(p not in validas for p in dados.pastas):
        raise nao_encontrado("Pasta")
    agora = estado.relogio.agora_iso()
    if not pub["salva"]:  # veio da busca ao vivo: guarda no perfil primeiro
        repo.vincular(conn, perfil_id, [pub_id], agora)
    repo.definir_pastas(conn, perfil_id, pub_id, sorted(set(dados.pastas)), agora)
    return repo.obter_publicacao(conn, perfil_id, pub_id)
