"""Cadastro de perfis, sincronização e resumo do dia."""
from __future__ import annotations

import logging
import shutil
from datetime import date
from pathlib import Path
from typing import get_args

from fastapi import APIRouter, Depends, Query, Response
from pydantic import BaseModel, Field, field_validator

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import erro, get_conn, get_estado, invalido, perfil_ou_404
from ..schemas import CorEstagiario, PerfilEntrada
from ..services import resumo as resumo_srv
from ..services.email import EmailErro
from ..services.sync import sincronizar_perfil

router = APIRouter(prefix="/perfis", tags=["perfis"])
log = logging.getLogger(__name__)


@router.get("")
def listar(conn=Depends(get_conn), ator: Ator = Depends(ator_atual)):
    if ator.admin:
        return repo.listar_perfis(conn)
    return repo.perfis_da_pessoa(conn, ator.usuario["id"], ator.escritorio_id)  # type: ignore[index]


@router.post("", status_code=201)
def criar(dados: PerfilEntrada, sincronizar: bool = True, conn=Depends(get_conn), estado=Depends(get_estado),
          ator: Ator = Depends(ator_atual)):
    if ator.usuario is not None:
        igual = repo.perfil_repetido(conn, ator.usuario["id"], dados.nome, dados.oab_numero, dados.oab_uf)
        if igual is not None:
            raise erro(409, "perfil_repetido", f"Você já monitora {igual['nome']}.")
    valores = dados.model_dump()
    if ator.usuario is not None:
        # cada advogado da conta com uma cor: se a pedida já é de outro, pega a primeira livre
        usadas = {r["estagiario_cor"] for r in conn.execute(
            "SELECT estagiario_cor FROM perfis WHERE usuario_id=?", (ator.usuario["id"],))}
        if (valores.get("estagiario_cor") or "marinho") in usadas:
            livre = next((c for c in get_args(CorEstagiario) if c not in usadas), None)
            if livre:
                valores["estagiario_cor"] = livre
    perfil_id = repo.criar_perfil(conn, valores, estado.relogio.agora_iso())
    if ator.usuario is not None:
        repo.definir_escritorio_do_perfil(conn, perfil_id, ator.escritorio_id)
        repo.definir_dono_do_perfil(conn, perfil_id, ator.usuario["id"])
        esc = conn.execute("SELECT tipo FROM escritorios WHERE id=?", (ator.escritorio_id,)).fetchone()
        if esc is not None and esc["tipo"] == "escritorio":  # advogado novo entra no escritório aberto
            repo.adicionar_perfis_ao_escritorio(conn, ator.escritorio_id, [perfil_id], ator.usuario["id"],
                                                estado.relogio.agora_iso())
        if ator.usuario["perfil_id"] is None:  # o 1º perfil que a pessoa cria vira a OAB dela
            repo.atualizar_usuario(conn, ator.usuario["id"], nome=None, perfil_id=perfil_id, mudar_perfil=True)
    if sincronizar:
        # a 1ª sincronização não pode impedir a criação do perfil
        try:
            sincronizar_perfil(conn, estado.cliente, estado.relogio, perfil_ou_404(conn, perfil_id), 30)
        except Exception:  # noqa: BLE001
            log.warning("1ª sincronização do perfil %s falhou; o app pode sincronizar depois", perfil_id,
                        exc_info=True)
    return perfil_ou_404(conn, perfil_id)


@router.get("/{perfil_id}")
def obter(perfil_id: int, conn=Depends(get_conn)):
    return perfil_ou_404(conn, perfil_id)


@router.put("/{perfil_id}")
def atualizar(perfil_id: int, dados: PerfilEntrada, conn=Depends(get_conn), ator: Ator = Depends(ator_atual)):
    p = perfil_ou_404(conn, perfil_id)
    if ator.usuario is not None and p.get("usuario_id") not in (None, ator.usuario["id"]):
        raise erro(403, "somente_dono", "Só quem monitora este advogado pode mudar o cadastro dele.")
    if ator.usuario is not None:
        igual = repo.perfil_repetido(conn, ator.usuario["id"], dados.nome, dados.oab_numero, dados.oab_uf,
                                     ignorar=perfil_id)
        if igual is not None:
            raise erro(409, "perfil_repetido", f"Você já monitora {igual['nome']}.")
    repo.atualizar_perfil(conn, perfil_id, dados.model_dump())
    return perfil_ou_404(conn, perfil_id)


FOTO_MAX = 400_000  # caracteres do data: URL (a foto chega reduzida pelo app)


class FotoEntrada(BaseModel):
    # "data:image/png;base64,..." (enviada pela pessoa) ou "https://..." (a foto da conta Google); null tira
    foto: str | None = Field(default=None, max_length=FOTO_MAX)

    @field_validator("foto")
    @classmethod
    def _foto(cls, v: str | None) -> str | None:
        if not v:
            return None
        if v.startswith(("data:image/png;base64,", "data:image/jpeg;base64,", "data:image/webp;base64,")):
            return v
        if v.startswith("https://") and " " not in v and len(v) <= 2000:
            return v
        raise ValueError("Envie uma foto PNG, JPG ou WEBP.")


@router.put("/{perfil_id}/foto")
def mudar_foto(perfil_id: int, dados: FotoEntrada, conn=Depends(get_conn), ator: Ator = Depends(ator_atual)):
    """Foto do advogado monitorado: a pessoa envia uma ou usa a da conta Google."""
    p = perfil_ou_404(conn, perfil_id)
    if ator.usuario is not None and p.get("usuario_id") not in (None, ator.usuario["id"]):
        raise erro(403, "somente_dono", "Só quem monitora este advogado pode mudar a foto dele.")
    conn.execute("UPDATE perfis SET foto=? WHERE id=?", (dados.foto, perfil_id))
    conn.commit()
    return repo.obter_perfil(conn, perfil_id)


@router.delete("/{perfil_id}", status_code=204)
def apagar(perfil_id: int, conn=Depends(get_conn), estado=Depends(get_estado), ator: Ator = Depends(ator_atual)):
    p = perfil_ou_404(conn, perfil_id)
    if ator.usuario is not None and p.get("usuario_id") not in (None, ator.usuario["id"]):
        raise erro(403, "somente_dono", "Só quem monitora este advogado pode parar de monitorar.")
    repo.apagar_perfil(conn, perfil_id)
    # o banco apaga os registros dos anexos em cascata; os arquivos em disco saem aqui
    shutil.rmtree(Path(estado.config.anexos_dir) / str(perfil_id), ignore_errors=True)
    return Response(status_code=204)


@router.post("/{perfil_id}/sincronizar")
def sincronizar(perfil_id: int, dias: int = Query(30, ge=1, le=90), desde_aviso: bool = False,
                conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil = perfil_ou_404(conn, perfil_id)
    if not desde_aviso:
        return sincronizar_perfil(conn, estado.cliente, estado.relogio, perfil, dias)
    # botão de atualizar: lê tudo o que saiu desde o último aviso diário até agora (ignora `dias`)
    aviso = resumo_srv.ultimo_aviso(perfil, estado.relogio)
    r = sincronizar_perfil(conn, estado.cliente, estado.relogio, perfil,
                           resumo_srv.dias_desde_aviso(aviso, estado.relogio))
    atualizado = perfil_ou_404(conn, perfil_id)["ultima_sincronizacao"]
    return {**r, "desde_aviso": aviso.isoformat(), "atualizado_em": atualizado}


@router.get("/{perfil_id}/resumo")
def resumo(perfil_id: int, data: date | None = None, ultimas_24h: bool = False, todos_meus: bool = False,
           conn=Depends(get_conn), estado=Depends(get_estado), ator: Ator = Depends(ator_atual)):
    perfil_ou_404(conn, perfil_id)
    if ultimas_24h and data is None:
        if todos_meus:  # "Advogado: Todos": junta os advogados da pessoa; cada item diz de qual advogado é
            ids = repo.ids_dos_meus_perfis(conn, ator.usuario, perfil_id)
            return resumo_srv.ultimas_24h_de_varios(conn, estado.relogio, ids)
        return resumo_srv.ultimas_24h(conn, estado.relogio, perfil_id)
    return resumo_srv.obter_ou_gerar(conn, estado.relogio, perfil_id, data or estado.relogio.hoje())


@router.post("/{perfil_id}/resumo/enviar")
def enviar_resumo(perfil_id: int, data: date | None = None, desde_aviso: bool = False, todos_meus: bool = False,
                  conn=Depends(get_conn), estado=Depends(get_estado), ator: Ator = Depends(ator_atual)):
    perfil = perfil_ou_404(conn, perfil_id)
    if not estado.config.smtp_ativo:
        raise invalido("O envio de e-mail não está configurado no servidor.")
    if not perfil["email"]:
        raise invalido("Cadastre um e-mail no perfil.")
    if desde_aviso and data is None:  # tela de novidades: só o que chegou desde o último aviso diário
        ids = repo.ids_dos_meus_perfis(conn, ator.usuario, perfil_id) if todos_meus else [perfil_id]
        try:
            return resumo_srv.enviar_desde_aviso(conn, estado.config, estado.relogio, perfil, ids, estado.enviador)
        except EmailErro as e:
            raise erro(502, "email_falhou", str(e)) from e
    r = resumo_srv.gerar_resumo(conn, estado.relogio, perfil_id, data or estado.relogio.hoje())
    try:
        perfil_envio = {**perfil, "receber_email": True}
        resumo_srv.enviar_resumo(conn, estado.config, estado.relogio, perfil_envio, r, estado.enviador)
    except EmailErro as e:
        raise erro(502, "email_falhou", str(e)) from e
    return resumo_srv.montar_resposta(conn, perfil_id, r["data"])
