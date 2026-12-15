"""Conta da pessoa logada: dados, escritório, convites e importação dos perfis antigos."""
from __future__ import annotations

import logging
from typing import Literal

from fastapi import APIRouter, Depends, Query, Response
from pydantic import BaseModel, Field, field_validator

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import erro, get_conn, get_estado, invalido, nao_encontrado
from ..schemas import CorEstagiario, IconeEstagiario
from ..services.email import EmailErro
from ..texto import email_valido

router = APIRouter(prefix="/conta", tags=["conta"])
log = logging.getLogger(__name__)

_NAO_DEFINIDO = object()


def _pessoa(ator: Ator = Depends(ator_atual)) -> Ator:
    if ator.usuario is None:
        raise erro(401, "login_necessario", "Entre com sua conta para usar esta função.")
    return ator


def _administra(conn, ator: Ator) -> bool:
    """Quem criou o escritório aberto (o papel vem da participação, não do que ficou guardado na pessoa)."""
    r = conn.execute("SELECT papel FROM participacoes WHERE usuario_id=? AND escritorio_id=?",
                     (ator.usuario["id"], ator.escritorio_id)).fetchone()  # type: ignore[index]
    return r is not None and r["papel"] == "dono"


def _dono(ator: Ator = Depends(_pessoa), conn=Depends(get_conn)) -> Ator:
    if not _administra(conn, ator):
        raise erro(403, "somente_dono", "Só quem criou o escritório pode fazer isso.")
    return ator


def _email_confirmado(ator: Ator) -> bool:
    return bool((ator.usuario or {}).get("email_verificado", True))


class ContaEntrada(BaseModel):
    nome: str | None = Field(default=None, min_length=2, max_length=120)
    perfil_id: int | None = None  # a OAB desta pessoa; null desfaz o vínculo
    # estagiário, cor e doutor/doutora valem para a conta toda (todos os advogados dela)
    estagiario_nome: str | None = Field(default=None, min_length=1, max_length=60)
    estagiario_icone: IconeEstagiario | None = None
    estagiario_cor: CorEstagiario | None = None
    tratamento: Literal["doutor", "doutora"] | None = None


class EscritorioEntrada(BaseModel):
    nome: str | None = Field(default=None, min_length=2, max_length=120)
    tipo: Literal["individual", "escritorio"] | None = None


class NovoEscritorioEntrada(BaseModel):
    nome: str = Field(min_length=2, max_length=120)


class AbrirEntrada(BaseModel):
    id: int


class ConviteEntrada(BaseModel):
    email: str = Field(max_length=200)

    @field_validator("email")
    @classmethod
    def _email(cls, v: str) -> str:
        v = v.strip()
        if not email_valido(v):
            raise ValueError("E-mail inválido.")
        return v


class CodigoEntrada(BaseModel):
    codigo: str = Field(min_length=4, max_length=20)


class AdvogadosEntrada(BaseModel):
    perfis: list[int] = Field(min_length=1, max_length=50)


@router.get("")
def obter(ator: Ator = Depends(_pessoa), conn=Depends(get_conn)):
    conta = repo.montar_conta(conn, ator.usuario)  # type: ignore[arg-type]
    conta["notificacoes_nao_lidas"] = repo.contar_nao_lidas(  # do escritório aberto
        conn, ator.usuario["id"], ator.escritorio_id)  # type: ignore[index]
    conta["convites_recebidos"] = repo.convites_para_email(conn, ator.usuario["email"]) \
        if ator.usuario["email"] and _email_confirmado(ator) else []  # type: ignore[index]
    return conta


@router.put("")
def atualizar(dados: ContaEntrada, ator: Ator = Depends(_pessoa), conn=Depends(get_conn)):
    mudar_perfil = "perfil_id" in dados.model_fields_set
    if mudar_perfil and dados.perfil_id is not None and \
            not repo.pode_ver_perfil(conn, dados.perfil_id, ator.usuario):  # type: ignore[arg-type]
        raise nao_encontrado("Perfil")
    if mudar_perfil and dados.perfil_id is not None and conn.execute(
            "SELECT 1 FROM participacoes WHERE perfil_id=? AND usuario_id<>?",
            (dados.perfil_id, ator.usuario["id"])).fetchone():  # type: ignore[index]
        raise invalido("Esse perfil já é de outra pessoa do escritório.")
    nome = " ".join(dados.nome.split()) if dados.nome else None
    repo.atualizar_usuario(conn, ator.usuario["id"], nome=nome, perfil_id=dados.perfil_id,  # type: ignore[index]
                           mudar_perfil=mudar_perfil)
    est_nome = " ".join(dados.estagiario_nome.split()) if dados.estagiario_nome else None
    repo.mudar_aparencia_da_conta(conn, ator.usuario["id"], {  # type: ignore[index]
        "estagiario_nome": est_nome, "estagiario_icone": dados.estagiario_icone,
        "estagiario_cor": dados.estagiario_cor, "tratamento": dados.tratamento})
    return obter(Ator(repo.obter_usuario(conn, ator.usuario["id"])), conn)  # type: ignore[index]


@router.put("/escritorio")
def atualizar_escritorio(dados: EscritorioEntrada, ator: Ator = Depends(_dono), conn=Depends(get_conn)):
    nome = " ".join(dados.nome.split()) if dados.nome else None
    repo.atualizar_escritorio(conn, ator.escritorio_id, nome, dados.tipo)  # type: ignore[arg-type]
    return obter(ator, conn)


@router.post("/escritorios")
def criar_escritorio(dados: NovoEscritorioEntrada, ator: Ator = Depends(_pessoa), conn=Depends(get_conn),
                     estado=Depends(get_estado)):
    """Cria um escritório com a pessoa como dona e abre ele. A conta individual só dela vira o escritório."""
    repo.criar_escritorio(conn, ator.usuario["id"], " ".join(dados.nome.split()),  # type: ignore[index]
                          estado.relogio.agora_iso())
    return obter(Ator(repo.obter_usuario(conn, ator.usuario["id"])), conn)  # type: ignore[index]


@router.put("/escritorio-aberto")
def abrir_escritorio(dados: AbrirEntrada, ator: Ator = Depends(_pessoa), conn=Depends(get_conn)):
    """Troca o escritório aberto por outro em que a pessoa está."""
    if not repo.participa(conn, ator.usuario["id"], dados.id):  # type: ignore[index]
        raise nao_encontrado("Escritório")
    repo.abrir_escritorio(conn, ator.usuario["id"], dados.id)  # type: ignore[index]
    return obter(Ator(repo.obter_usuario(conn, ator.usuario["id"])), conn)  # type: ignore[index]


@router.delete("/escritorios/{escritorio_id}")
def excluir_escritorio(escritorio_id: int, ator: Ator = Depends(_pessoa), conn=Depends(get_conn),
                       estado=Depends(get_estado)):
    """Exclui um escritório (só quem o criou). Todos saem dele; os advogados continuam de quem os monitora."""
    uid = ator.usuario["id"]  # type: ignore[index]
    r = conn.execute("SELECT p.papel, e.tipo FROM participacoes p JOIN escritorios e ON e.id = p.escritorio_id"
                     " WHERE p.usuario_id=? AND p.escritorio_id=?", (uid, escritorio_id)).fetchone()
    if r is None:
        raise nao_encontrado("Escritório")
    if r["papel"] != "dono":
        raise erro(403, "somente_dono", "Só quem criou o escritório pode excluí-lo.")
    if r["tipo"] != "escritorio":
        raise invalido("A conta individual não é um escritório e não pode ser excluída.")
    repo.excluir_escritorio(conn, escritorio_id, uid, estado.relogio.agora_iso())
    log.info("escritório %s excluído pela pessoa %s", escritorio_id, uid)
    return obter(Ator(repo.obter_usuario(conn, uid)), conn)


@router.post("/importar")
def importar(ator: Ator = Depends(_dono), conn=Depends(get_conn)):
    """Traz para a conta os perfis criados antes do login. Exige também a chave de acesso antiga."""
    if not ator.chave_valida:
        raise erro(401, "chave_invalida", "Informe a chave de acesso antiga para importar os perfis.")
    n = repo.importar_perfis_antigos(conn, ator.escritorio_id)  # type: ignore[arg-type]
    return {"importados": n}


@router.get("/convites")
def convites(ator: Ator = Depends(_dono), conn=Depends(get_conn)):
    return repo.listar_convites(conn, ator.escritorio_id)  # type: ignore[arg-type]


@router.post("/convites", status_code=201)
def convidar(dados: ConviteEntrada, ator: Ator = Depends(_dono), conn=Depends(get_conn), estado=Depends(get_estado)):
    u = ator.usuario
    ja = conn.execute("SELECT 1 FROM participacoes p JOIN usuarios u ON u.id = p.usuario_id"
                      " WHERE p.escritorio_id=? AND lower(u.email)=lower(?)",
                      (u["escritorio_id"], dados.email)).fetchone()  # type: ignore[index]
    if ja:
        raise invalido("Essa pessoa já faz parte do escritório.")
    repo.atualizar_escritorio(conn, u["escritorio_id"], None, "escritorio")  # type: ignore[index]
    c = repo.criar_convite(conn, u["escritorio_id"], dados.email, u["id"], estado.relogio.agora_iso())  # type: ignore[index]
    c["email_enviado"] = _enviar_convite(estado, conn, ator, c)
    return c


def _enviar_convite(estado, conn, ator: Ator, c: dict) -> bool:
    cfg = estado.config
    if not cfg.smtp_ativo:
        return False
    esc = repo.montar_conta(conn, ator.usuario)["escritorio"]  # type: ignore[arg-type]
    quem = ator.usuario["nome"] or ator.usuario["email"]  # type: ignore[index]
    link = f"{cfg.app_url}/#/convite/{c['codigo']}" if cfg.app_url else ""
    texto = (f"{quem} convidou você para o escritório \"{esc['nome']}\" no Digníssimo Estagiário.\n\n"
             f"Entre no app com este e-mail ({c['email']}) e use o código {c['codigo']}.\n{link}")
    html = (f"<p>{quem} convidou você para o escritório <b>{esc['nome']}</b> no Digníssimo Estagiário.</p>"
            f"<p>Entre no app com este e-mail (<b>{c['email']}</b>) e use o código "
            f"<b style='font-size:18px;letter-spacing:2px'>{c['codigo']}</b>.</p>"
            + (f"<p><a href='{link}'>Abrir o app</a></p>" if link else ""))
    try:
        estado.enviador(cfg, c["email"], f"Convite para o escritório {esc['nome']}", texto, html)
        return True
    except EmailErro:
        log.warning("convite %s: e-mail não saiu", c["id"], exc_info=True)
        return False


@router.delete("/convites/{convite_id}", status_code=204)
def cancelar_convite(convite_id: int, ator: Ator = Depends(_dono), conn=Depends(get_conn)):
    if not repo.apagar_convite(conn, ator.escritorio_id, convite_id):  # type: ignore[arg-type]
        raise nao_encontrado("Convite")
    return Response(status_code=204)


@router.post("/convites/aceitar")
def aceitar(dados: CodigoEntrada, ator: Ator = Depends(_pessoa), conn=Depends(get_conn), estado=Depends(get_estado)):
    """Entra num escritório pelo código do escritório (v1.5, vale para qualquer pessoa) ou por um convite
    antigo, feito para o e-mail da pessoa."""
    u = ator.usuario
    esc = repo.escritorio_pelo_codigo(conn, dados.codigo)
    if esc is not None:
        if repo.participa(conn, u["id"], esc):  # type: ignore[index]
            raise invalido("Você já faz parte deste escritório.")
        repo.entrar_pelo_codigo(conn, esc, u["id"])  # type: ignore[index]
        return obter(Ator(repo.obter_usuario(conn, u["id"])), conn)  # type: ignore[index]
    c = repo.convite_pelo_codigo(conn, dados.codigo)
    if c is not None and not _email_confirmado(ator):
        raise erro(403, "email_nao_confirmado", "Confirme o seu e-mail para aceitar um convite enviado a ele.")
    if c is None or c["email"].lower() != (u["email"] or "").lower():  # type: ignore[index]
        raise erro(404, "convite_invalido", "Não achei um escritório com este código. Confira e tente de novo.")
    if repo.participa(conn, u["id"], c["escritorio_id"]):  # type: ignore[index]
        raise invalido("Você já faz parte deste escritório.")
    repo.aceitar_convite(conn, c["id"], u["id"], estado.relogio.agora_iso())  # type: ignore[index]
    return obter(Ator(repo.obter_usuario(conn, u["id"])), conn)  # type: ignore[index]


@router.post("/escritorio/codigo")
def novo_codigo(ator: Ator = Depends(_dono), conn=Depends(get_conn)):
    """Troca o código de convite do escritório aberto (o antigo deixa de valer)."""
    repo.atualizar_escritorio(conn, ator.escritorio_id, None, "escritorio")  # type: ignore[arg-type]
    repo.codigo_do_escritorio(conn, ator.escritorio_id, novo=True)  # type: ignore[arg-type]
    return obter(ator, conn)


@router.post("/escritorio/advogados")
def adicionar_advogados(dados: AdvogadosEntrada, ator: Ator = Depends(_pessoa), conn=Depends(get_conn),
                        estado=Depends(get_estado)):
    """Põe no escritório aberto advogados que a pessoa monitora."""
    uid = ator.usuario["id"]  # type: ignore[index]
    for pid in dados.perfis:
        if not repo.perfil_da_pessoa(conn, pid, uid):
            raise nao_encontrado("Perfil")
    repo.adicionar_perfis_ao_escritorio(conn, ator.escritorio_id, list(dict.fromkeys(dados.perfis)), uid,  # type: ignore[arg-type]
                                        estado.relogio.agora_iso())
    return obter(Ator(repo.obter_usuario(conn, uid)), conn)


@router.delete("/escritorio/advogados/{perfil_id}", status_code=204)
def tirar_advogado(perfil_id: int, ator: Ator = Depends(_pessoa), conn=Depends(get_conn)):
    """Tira um advogado do escritório aberto (ele continua monitorado por quem o cadastrou). Pode quem
    administra o escritório ou quem monitora o advogado."""
    u = ator.usuario
    if not _administra(conn, ator) and not repo.perfil_da_pessoa(conn, perfil_id, u["id"]):  # type: ignore[index]
        raise erro(403, "somente_dono", "Só quem administra o escritório ou monitora o advogado pode tirá-lo.")
    if not repo.tirar_perfil_do_escritorio(conn, ator.escritorio_id, perfil_id):  # type: ignore[arg-type]
        raise nao_encontrado("Advogado")
    return Response(status_code=204)


@router.delete("/membros/{membro_id}", status_code=204)
def remover(membro_id: str, ator: Ator = Depends(_pessoa), conn=Depends(get_conn), estado=Depends(get_estado)):
    """O dono remove alguém; qualquer membro pode remover a si mesmo (sair do escritório)."""
    uid = int(membro_id.removeprefix("u_")) if membro_id.removeprefix("u_").isdigit() else -1
    u = ator.usuario
    esc = u["escritorio_id"]  # type: ignore[index]
    alvo = conn.execute("SELECT * FROM participacoes WHERE usuario_id=? AND escritorio_id=?", (uid, esc)).fetchone()
    if alvo is None:
        raise nao_encontrado("Pessoa")
    if alvo["usuario_id"] != u["id"] and not _administra(conn, ator):  # type: ignore[index]
        raise erro(403, "somente_dono", "Só quem criou o escritório pode tirar alguém dele.")
    if alvo["papel"] == "dono":
        raise invalido("Quem administra o escritório não pode sair dele.")
    repo.remover_membro(conn, alvo["usuario_id"], esc, estado.relogio.agora_iso())
    return Response(status_code=204)


# ------------------------------------------------------------------ notificações (menções com @)

@router.get("/notificacoes")
def notificacoes(pagina: int = Query(1, ge=1), itens_por_pagina: int = Query(30, ge=1, le=100),
                 escritorio_id: int | None = Query(None), ator: Ator = Depends(_pessoa), conn=Depends(get_conn)):
    """Avisos de um escritório da pessoa (padrão: o aberto)."""
    esc = _escritorio_da_pessoa(conn, ator, escritorio_id)
    return repo.listar_notificacoes(conn, ator.usuario["id"], pagina, itens_por_pagina, esc)  # type: ignore[index]


def _escritorio_da_pessoa(conn, ator: Ator, escritorio_id: int | None) -> int | None:
    if escritorio_id is None:
        return ator.escritorio_id
    if conn.execute("SELECT 1 FROM participacoes WHERE usuario_id=? AND escritorio_id=?",
                    (ator.usuario["id"], escritorio_id)).fetchone() is None:  # type: ignore[index]
        raise nao_encontrado("Escritório")
    return escritorio_id


@router.post("/notificacoes/lidas")
def marcar_todas_lidas(escritorio_id: int | None = Query(None), ator: Ator = Depends(_pessoa),
                       conn=Depends(get_conn), estado=Depends(get_estado)):
    esc = _escritorio_da_pessoa(conn, ator, escritorio_id)
    n = repo.marcar_notificacoes_lidas(conn, ator.usuario["id"], estado.relogio.agora_iso(),  # type: ignore[index]
                                       escritorio_id=esc)
    return {"atualizadas": n}


@router.post("/notificacoes/{notificacao_id}/lida")
def marcar_lida(notificacao_id: int, ator: Ator = Depends(_pessoa), conn=Depends(get_conn),
                estado=Depends(get_estado)):
    uid = ator.usuario["id"]  # type: ignore[index]
    if not repo.notificacao_existe(conn, uid, notificacao_id):
        raise nao_encontrado("Notificação")
    repo.marcar_notificacoes_lidas(conn, uid, estado.relogio.agora_iso(), notificacao_id)
    return {"atualizadas": 1}
