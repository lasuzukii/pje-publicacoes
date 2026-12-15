"""Publicações do perfil: lista, marcas, salvar, pastas e encaminhar."""
from __future__ import annotations

import re
from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import (
    erro,
    get_conn,
    get_estado,
    invalido,
    ler_categorias,
    nao_encontrado,
    perfil_ou_404,
    publicacao_ou_404,
)
from ..schemas import EncaminharEntrada, MarcasEntrada, PastasDaPublicacao
from ..services import encaminhar as encaminhar_srv
from ..services.email import EmailErro
from ..services.resumo import imagens_email
from .anexos import caminho_anexo

router = APIRouter(prefix="/perfis", tags=["publicacoes"])

LIMITE_ANEXOS_EMAIL = 20 * 1024 * 1024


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
    categoria: str = "",
    autor_id: str | None = None,
    escritorio: bool = False,
    advogados: str = "",
    todos_meus: bool = False,
    processo: str = "",
    cliente_id: int | None = None,
    ordem: Literal["data_desc", "data_asc", "prazo"] = "data_desc",
    pagina: int = Query(1, ge=1),
    itens_por_pagina: int = Query(20, ge=1, le=100),
    conn=Depends(get_conn),
    estado=Depends(get_estado),
    ator: Ator = Depends(ator_atual),
):
    perfil_ou_404(conn, perfil_id)
    if inicio and fim and inicio > fim:
        raise invalido("A data inicial é depois da data final.")
    ids_adv = [x.strip() for x in advogados.split(",") if x.strip()]
    if any(not x.isdigit() for x in ids_adv):
        raise invalido("advogados: use ids de perfil separados por vírgula.")
    ids = [int(x) for x in ids_adv]
    if processo and not re.sub(r"\D", "", processo):
        raise invalido("processo: use o número do processo.")
    cliente = ""
    if cliente_id is not None:
        cliente = repo.nome_busca_do_cliente(conn, perfil_id, cliente_id) or ""
        if not cliente:
            raise nao_encontrado("Cliente")
    meus = repo.ids_dos_meus_perfis(conn, ator.usuario, perfil_id) if todos_meus else None
    if meus is not None and ids and not escritorio:  # só alguns dos meus advogados
        meus = [m for m in meus if m in ids] or [perfil_id]
        ids = []
    return repo.buscar_publicacoes(
        conn, perfil_id, q=q, inicio=inicio.isoformat() if inicio else None, fim=fim.isoformat() if fim else None,
        tribunal=tribunal, somente_nao_lidas=somente_nao_lidas, somente_favoritas=somente_favoritas,
        pasta_id=pasta_id, sem_pasta=sem_pasta, categorias=ler_categorias(categoria), autor_id=autor_id, ordem=ordem,
        escritorio=escritorio, advogados=ids or None, meus=meus, processo=processo, cliente=cliente,
        hoje=estado.relogio.hoje().isoformat(),
        pagina=pagina, itens_por_pagina=itens_por_pagina,
    )


@router.post("/{perfil_id}/publicacoes/marcar-todas-lidas")
def marcar_todas_lidas(perfil_id: int, data: date | None = None, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    return {"atualizadas": repo.marcar_todas_lidas(conn, perfil_id, data.isoformat() if data else None)}


@router.get("/{perfil_id}/publicacoes/{pub_id}")
def publicacao(perfil_id: int, pub_id: int, conn=Depends(get_conn)):
    return publicacao_ou_404(conn, perfil_id, pub_id)


@router.patch("/{perfil_id}/publicacoes/{pub_id}")
def marcar(perfil_id: int, pub_id: int, dados: MarcasEntrada, conn=Depends(get_conn),
           ator: Ator = Depends(ator_atual), estado=Depends(get_estado)):
    perfil_ou_404(conn, perfil_id)
    mudancas = dados.model_dump(exclude={"prazo_data", "prazo_confirmado"})
    if "prazo_data" in dados.model_fields_set:
        mudancas["prazo_data"] = dados.prazo_data.isoformat() if dados.prazo_data else None
    if dados.prazo_confirmado is not None:
        mudancas["prazo_confirmado"] = dados.prazo_confirmado
    if "prazo_data" in mudancas or "prazo_confirmado" in mudancas:
        mudancas["quem"] = ator.autor
        mudancas["agora"] = estado.relogio.agora_iso()
    if not repo.atualizar_marcas(conn, perfil_id, pub_id, mudancas):
        raise nao_encontrado("Publicação")
    return repo.obter_publicacao(conn, perfil_id, pub_id)


@router.post("/{perfil_id}/publicacoes/{pub_id}/salvar")
def salvar(perfil_id: int, pub_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    publicacao_ou_404(conn, perfil_id, pub_id)
    repo.vincular(conn, perfil_id, [pub_id], estado.relogio.agora_iso())
    return repo.obter_publicacao(conn, perfil_id, pub_id)


@router.put("/{perfil_id}/publicacoes/{pub_id}/pastas")
def definir_pastas(perfil_id: int, pub_id: int, dados: PastasDaPublicacao, conn=Depends(get_conn),
                   estado=Depends(get_estado)):
    pub = publicacao_ou_404(conn, perfil_id, pub_id)
    validas = {p["id"] for p in repo.listar_pastas(conn, perfil_id)}
    if any(p not in validas for p in dados.pastas):
        raise nao_encontrado("Pasta")
    agora = estado.relogio.agora_iso()
    if not pub["salva"]:  # veio da busca ao vivo: guarda no perfil primeiro
        repo.vincular(conn, perfil_id, [pub_id], agora)
    repo.definir_pastas(conn, perfil_id, pub_id, sorted(set(dados.pastas)), agora)
    return repo.obter_publicacao(conn, perfil_id, pub_id)


@router.post("/{perfil_id}/publicacoes/{pub_id}/encaminhar")
def encaminhar(
    perfil_id: int, pub_id: int, dados: EncaminharEntrada, conn=Depends(get_conn), estado=Depends(get_estado)
):
    cfg = estado.config
    pub = publicacao_ou_404(conn, perfil_id, pub_id)
    perfil = repo.obter_perfil(conn, perfil_id)
    if not cfg.smtp_ativo:
        raise invalido("O envio de e-mail não está configurado no servidor.")
    arquivos: list[tuple[str, str, bytes]] = []
    if dados.incluir_anexos:
        total = 0
        for a in repo.listar_anexos(conn, perfil_id, pub_id):
            caminho = caminho_anexo(estado, a)
            if caminho.exists():
                total += a["tamanho"]
                if total > LIMITE_ANEXOS_EMAIL:
                    raise invalido("Os anexos passam de 20 MB juntos. Desmarque os anexos ou apague alguns.")
                arquivos.append((a["nome"], a["tipo"], caminho.read_bytes()))
    remetente, assunto, texto, corpo = encaminhar_srv.montar_email(perfil, pub, dados.mensagem, dados.incluir_nota)
    try:
        for para in dados.para:
            estado.enviador(cfg, para, assunto, texto, corpo, remetente=remetente, imagens=imagens_email(perfil),
                            anexos=arquivos, responder_para=perfil["email"])
    except EmailErro as e:
        raise erro(502, "email_falhou", str(e)) from e
    return {"enviado": True, "para": dados.para, "anexos": len(arquivos)}
