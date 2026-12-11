"""Fotos e documentos anexados ao comentário de uma publicação."""
from __future__ import annotations

import mimetypes
import re
import uuid
from pathlib import Path

from fastapi import APIRouter, Depends, File, Response, UploadFile
from fastapi.responses import FileResponse

from .. import repositories as repo
from ..deps import erro, get_conn, get_estado, invalido, nao_encontrado
from ..schemas import EncaminharEntrada
from ..services import encaminhar as encaminhar_srv
from ..services.email import EmailErro
from ..services.resumo import imagens_email

router = APIRouter(prefix="/perfis", tags=["anexos"])

TAMANHO_MAX = 10 * 1024 * 1024
EXTENSOES = {
    ".jpg", ".jpeg", ".png", ".gif", ".webp", ".heic", ".pdf", ".doc", ".docx", ".xls", ".xlsx", ".odt", ".ods",
    ".txt", ".rtf", ".csv",
}
MAX_POR_PUBLICACAO = 30


def _nome_seguro(nome: str) -> str:
    nome = Path(nome or "arquivo").name.strip() or "arquivo"
    nome = re.sub(r"[\x00-\x1f/\\\\]", "_", nome)
    return nome[:120]


def _publicacao(conn, perfil_id: int, pub_id: int) -> dict:
    if repo.obter_perfil(conn, perfil_id) is None:
        raise nao_encontrado("Perfil")
    pub = repo.obter_publicacao(conn, perfil_id, pub_id)
    if pub is None:
        raise nao_encontrado("Publicação")
    return pub


@router.post("/{perfil_id}/publicacoes/{pub_id}/anexos", status_code=201)
async def enviar_anexo(perfil_id: int, pub_id: int, arquivo: UploadFile = File(...), conn=Depends(get_conn),
                       estado=Depends(get_estado)):
    pub = _publicacao(conn, perfil_id, pub_id)
    nome = _nome_seguro(arquivo.filename or "")
    ext = Path(nome).suffix.lower()
    if ext not in EXTENSOES:
        raise invalido("Tipo de arquivo não aceito. Use foto, PDF, Word, Excel ou texto.")
    if len(repo.listar_anexos(conn, perfil_id, pub_id)) >= MAX_POR_PUBLICACAO:
        raise invalido(f"Limite de {MAX_POR_PUBLICACAO} anexos por publicação.")
    dados = await arquivo.read(TAMANHO_MAX + 1)
    if len(dados) > TAMANHO_MAX:
        raise erro(413, "arquivo_grande", "O arquivo passa de 10 MB.")
    if not dados:
        raise invalido("O arquivo está vazio.")
    agora = estado.relogio.agora_iso()
    if not pub["salva"]:
        repo.vincular(conn, perfil_id, [pub_id], agora)
    pasta = Path(estado.config.anexos_dir) / str(perfil_id)
    pasta.mkdir(parents=True, exist_ok=True)
    nome_disco = f"{uuid.uuid4().hex}{ext}"
    (pasta / nome_disco).write_bytes(dados)
    tipo = mimetypes.guess_type(nome)[0] or "application/octet-stream"
    anexo_id = repo.criar_anexo(conn, perfil_id, pub_id, nome, tipo, len(dados), nome_disco, agora)
    a = repo.obter_anexo(conn, perfil_id, pub_id, anexo_id)
    return {"id": a["id"], "nome": a["nome"], "tipo": a["tipo"], "tamanho": a["tamanho"], "criado_em": a["criado_em"]}


@router.get("/{perfil_id}/publicacoes/{pub_id}/anexos/{anexo_id}")
def baixar_anexo(perfil_id: int, pub_id: int, anexo_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    a = repo.obter_anexo(conn, perfil_id, pub_id, anexo_id)
    if a is None:
        raise nao_encontrado("Anexo")
    caminho = Path(estado.config.anexos_dir) / str(perfil_id) / a["arquivo"]
    if not caminho.exists():
        raise nao_encontrado("Arquivo do anexo")
    return FileResponse(caminho, media_type=a["tipo"], filename=a["nome"])


@router.delete("/{perfil_id}/publicacoes/{pub_id}/anexos/{anexo_id}", status_code=204)
def apagar_anexo(perfil_id: int, pub_id: int, anexo_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    a = repo.obter_anexo(conn, perfil_id, pub_id, anexo_id)
    if a is None:
        raise nao_encontrado("Anexo")
    repo.apagar_anexo(conn, anexo_id)
    (Path(estado.config.anexos_dir) / str(perfil_id) / a["arquivo"]).unlink(missing_ok=True)
    return Response(status_code=204)


def caminho_anexo(estado, anexo) -> Path:
    return Path(estado.config.anexos_dir) / str(anexo["perfil_id"]) / anexo["arquivo"]


LIMITE_ANEXOS_EMAIL = 20 * 1024 * 1024


@router.post("/{perfil_id}/publicacoes/{pub_id}/encaminhar")
def encaminhar(perfil_id: int, pub_id: int, dados: EncaminharEntrada, conn=Depends(get_conn), estado=Depends(get_estado)):
    cfg = estado.config
    pub = _publicacao(conn, perfil_id, pub_id)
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
