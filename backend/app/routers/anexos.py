"""Fotos e documentos anexados ao comentário de uma publicação."""
from __future__ import annotations

import mimetypes
import re
import uuid
from pathlib import Path

from fastapi import APIRouter, Depends, File, Form, Response, UploadFile
from fastapi.responses import FileResponse

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import erro, get_conn, get_estado, invalido, nao_encontrado, publicacao_ou_404
from ..texto import so_digitos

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


@router.post("/{perfil_id}/publicacoes/{pub_id}/anexos", status_code=201)
async def enviar_anexo(perfil_id: int, pub_id: int, arquivo: UploadFile = File(...),
                       anotacao_id: int | None = Form(None), conn=Depends(get_conn), estado=Depends(get_estado)):
    pub = publicacao_ou_404(conn, perfil_id, pub_id)
    anot = None
    if anotacao_id is not None:
        anot = repo.obter_anotacao(conn, perfil_id, pub_id, anotacao_id, escritorio=True)
        if anot is None:
            raise nao_encontrado("Anotação")
    # anexo de anotação fica no perfil da anotação (pode ser o de um colega do escritório)
    dono = anot["perfil_id"] if anot else perfil_id
    nome = _nome_seguro(arquivo.filename or "")
    ext = Path(nome).suffix.lower()
    if ext not in EXTENSOES:
        raise invalido("Tipo de arquivo não aceito. Use foto, PDF, Word, Excel ou texto.")
    if len(repo.listar_anexos(conn, dono, pub_id)) >= MAX_POR_PUBLICACAO:
        raise invalido(f"Limite de {MAX_POR_PUBLICACAO} anexos por publicação.")
    dados = await arquivo.read(TAMANHO_MAX + 1)
    if len(dados) > TAMANHO_MAX:
        raise erro(413, "arquivo_grande", "O arquivo passa de 10 MB.")
    if not dados:
        raise invalido("O arquivo está vazio.")
    agora = estado.relogio.agora_iso()
    if anot is None:
        from .anotacoes import perfil_para_anotar
        dono = perfil_para_anotar(conn, perfil_id, pub, agora)
    pasta = Path(estado.config.anexos_dir) / str(dono)
    pasta.mkdir(parents=True, exist_ok=True)
    nome_disco = f"{uuid.uuid4().hex}{ext}"
    arquivo_disco = pasta / nome_disco
    arquivo_disco.write_bytes(dados)
    tipo = mimetypes.guess_type(nome)[0] or "application/octet-stream"
    try:
        anexo_id = repo.criar_anexo(conn, dono, pub_id, nome, tipo, len(dados), nome_disco, agora,
                                    anotacao_id)
    except Exception:
        arquivo_disco.unlink(missing_ok=True)  # não deixa arquivo órfão se o banco falhar
        raise
    a = repo.obter_anexo(conn, perfil_id, pub_id, anexo_id)
    return {"id": a["id"], "nome": a["nome"], "tipo": a["tipo"], "tamanho": a["tamanho"], "criado_em": a["criado_em"],
            "anotacao_id": a["anotacao_id"], "perfil_id": a["perfil_id"]}


@router.get("/{perfil_id}/publicacoes/{pub_id}/anexos/{anexo_id}")
def baixar_anexo(perfil_id: int, pub_id: int, anexo_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    a = repo.obter_anexo(conn, perfil_id, pub_id, anexo_id)
    if a is None:
        raise nao_encontrado("Anexo")
    caminho = caminho_anexo(estado, a)
    if not caminho.exists():
        raise nao_encontrado("Arquivo do anexo")
    return FileResponse(caminho, media_type=a["tipo"], filename=a["nome"])


@router.delete("/{perfil_id}/publicacoes/{pub_id}/anexos/{anexo_id}", status_code=204)
def apagar_anexo(perfil_id: int, pub_id: int, anexo_id: int, conn=Depends(get_conn), estado=Depends(get_estado),
                 ator: Ator = Depends(ator_atual)):
    a = repo.obter_anexo(conn, perfil_id, pub_id, anexo_id)
    if a is None:
        raise nao_encontrado("Anexo")
    if a["anotacao_id"] and ator.usuario is not None:
        anot = conn.execute("SELECT autor_id FROM anotacoes WHERE id=?", (a["anotacao_id"],)).fetchone()
        if anot and anot[0] and anot[0] != f"u_{ator.usuario['id']}":
            raise erro(403, "somente_autor", "Só quem escreveu a anotação pode apagar o anexo.")
    repo.apagar_anexo(conn, anexo_id)
    caminho_anexo(estado, a).unlink(missing_ok=True)
    return Response(status_code=204)


def caminho_anexo(estado, anexo) -> Path:
    return Path(estado.config.anexos_dir) / str(anexo["perfil_id"]) / anexo["arquivo"]


@router.get("/{perfil_id}/publicacoes/{pub_id}/original")
def documento_original(perfil_id: int, pub_id: int, conn=Depends(get_conn), estado=Depends(get_estado)):
    """Documento oficial da comunicação (certidão do Comunica PJe), guardado no servidor depois da 1ª vez."""
    pub = publicacao_ou_404(conn, perfil_id, pub_id)
    proc = so_digitos(pub["numero_processo"]) or str(pub_id)
    nome = f"publicacao-{proc}-{pub['data_disponibilizacao']}.pdf"
    cache = Path(estado.config.anexos_dir) / "originais" / f"{pub_id}.pdf"
    if not cache.exists():
        hash_, link = repo.origem_documento(conn, pub_id) or ("", "")
        try:
            doc = estado.cliente.original(hash_, link, nome[:-4])
        except Exception:  # noqa: BLE001  (rede/PJe fora: trata como indisponível)
            doc = None
        if doc is None:
            raise erro(404, "original_indisponivel", "O PJe não entregou o documento original desta publicação.")
        cache.parent.mkdir(parents=True, exist_ok=True)
        # grava num temporário e renomeia: um pedido simultâneo nunca lê o PDF pela metade
        temp = cache.with_suffix(f".{uuid.uuid4().hex}.tmp")
        temp.write_bytes(doc.conteudo)
        temp.replace(cache)
    return FileResponse(cache, media_type="application/pdf", filename=nome)

