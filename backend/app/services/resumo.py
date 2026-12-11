"""Resumo diário: publicações do dia + as encontradas desde o último resumo."""
from __future__ import annotations

import html
import json
import logging
import sqlite3
from datetime import date
from typing import Any, Callable

from .. import repositories as repo
from ..config import Config
from ..pje_client import PjeClient
from ..relogio import Relogio
from .sync import sincronizar_perfil

log = logging.getLogger(__name__)
DIAS_SINCRONIZACAO_DIARIA = 3
DIAS_GUARDAR_BUSCAS = 30  # resultados de busca ao vivo não salvos em perfil são apagados depois disso

Enviador = Callable[[Config, str, str, str, str], None]


def gerar_resumo(conn: sqlite3.Connection, relogio: Relogio, perfil_id: int, data: date) -> dict[str, Any]:
    d = data.isoformat()
    anterior = repo.ultimo_resumo_antes(conn, perfil_id, d)
    desde = anterior["criado_em"] if anterior else None
    ids = repo.ids_para_resumo(conn, perfil_id, d, desde)
    pubs = repo.publicacoes_por_ids(conn, perfil_id, ids)
    novas = sum(1 for p in pubs if not p["lida"])
    repo.gravar_resumo(conn, perfil_id, d, ids, novas, relogio.agora_iso())
    return montar_resposta(conn, perfil_id, d)


def montar_resposta(conn: sqlite3.Connection, perfil_id: int, data: str) -> dict[str, Any]:
    r = repo.obter_resumo(conn, perfil_id, data)
    assert r is not None

    pubs = repo.publicacoes_por_ids(conn, perfil_id, json.loads(r["ids_json"]))
    return {
        "perfil_id": perfil_id,
        "data": data,
        "total": len(pubs),
        "novas": sum(1 for p in pubs if not p["lida"]),
        "gerado_em": r["criado_em"],
        "enviado_email_em": r["enviado_email_em"],
        "publicacoes": pubs,
    }


def obter_ou_gerar(conn: sqlite3.Connection, relogio: Relogio, perfil_id: int, data: date) -> dict[str, Any]:
    if repo.obter_resumo(conn, perfil_id, data.isoformat()) is None:
        return gerar_resumo(conn, relogio, perfil_id, data)
    return montar_resposta(conn, perfil_id, data.isoformat())


def corpo_email(perfil: dict[str, Any], resumo: dict[str, Any]) -> tuple[str, str, str]:
    data_br = "/".join(reversed(resumo["data"].split("-")))
    n = resumo["total"]
    assunto = f"Digníssimo Estagiário: resumo de {data_br}, {n} publicaç{'ão' if n == 1 else 'ões'}"
    linhas = [f"Bom dia, {perfil['nome']}!", "", f"Publicações para você em {data_br}: {n}", ""]
    blocos = []
    for p in resumo["publicacoes"]:
        cab = f"{p['tribunal']} · {p['tipo_comunicacao']} · Processo {p['numero_processo_mascara']}"
        trecho = (p["texto"][:400] + "…") if len(p["texto"]) > 400 else p["texto"]
        linhas += [cab, p["orgao"], trecho, p["link"], ""]
        blocos.append(
            f"<div style='margin:0 0 16px;padding:12px;border:1px solid #ddd;border-radius:8px'>"
            f"<b>{html.escape(cab)}</b><br><small>{html.escape(p['orgao'])}</small>"
            f"<p style='white-space:pre-wrap'>{html.escape(trecho)}</p>"
            + (f"<a href='{html.escape(p['link'])}'>Abrir no PJe</a>" if p["link"] else "")
            + "</div>"
        )
    if not resumo["publicacoes"]:
        linhas.append("Nenhuma publicação nova hoje.")
        blocos.append("<p>Nenhuma publicação nova hoje.</p>")
    corpo_html = (
        f"<div style='font-family:Arial,sans-serif;max-width:640px'><h2>Bom dia, {html.escape(perfil['nome'])}!</h2>"
        f"<p>Publicações para você em <b>{data_br}</b>: <b>{n}</b></p>{''.join(blocos)}"
        "<p style='color:#888;font-size:12px'>Enviado pelo Digníssimo Estagiário. Fonte: Comunica PJe / DJEN.</p></div>"
    )
    return assunto, "\n".join(linhas), corpo_html


def enviar_resumo(
    conn: sqlite3.Connection, cfg: Config, relogio: Relogio, perfil: dict[str, Any], resumo: dict[str, Any],
    enviador: Enviador,
) -> bool:
    if not (cfg.smtp_ativo and perfil["email"] and perfil["receber_email"]):
        return False
    assunto, texto, corpo_html = corpo_email(perfil, resumo)
    enviador(cfg, perfil["email"], assunto, texto, corpo_html)
    repo.marcar_resumo_enviado(conn, perfil["id"], resumo["data"], relogio.agora_iso())
    return True


def rodar_resumo_diario(
    conn: sqlite3.Connection, cfg: Config, cliente: PjeClient, relogio: Relogio, enviador: Enviador
) -> dict[int, str]:
    """Roda para todos os perfis. A falha de um perfil não impede os outros."""
    resultado: dict[int, str] = {}
    hoje = relogio.hoje()
    for perfil in repo.listar_perfis(conn):
        try:
            sincronizar_perfil(conn, cliente, relogio, perfil, DIAS_SINCRONIZACAO_DIARIA)
            resumo = gerar_resumo(conn, relogio, perfil["id"], hoje)
            status = "ok"
            if resumo["enviado_email_em"] is None:
                try:
                    if enviar_resumo(conn, cfg, relogio, perfil, resumo, enviador):
                        status = "ok_email"
                except Exception:  # noqa: BLE001
                    log.exception("Falha ao enviar e-mail do perfil %s", perfil["id"])
                    status = "ok_sem_email"
            resultado[perfil["id"]] = status
        except Exception as e:  # noqa: BLE001
            log.exception("Falha no resumo do perfil %s", perfil["id"])
            resultado[perfil["id"]] = f"erro: {e}"
    try:
        from datetime import timedelta

        limite = (relogio.agora() - timedelta(days=DIAS_GUARDAR_BUSCAS)).strftime("%Y-%m-%d %H:%M:%S")
        apagadas = repo.limpar_buscas_antigas(conn, limite)
        log.info("Limpeza: %s resultados antigos de busca apagados", apagadas)
    except Exception:  # noqa: BLE001
        log.exception("Falha na limpeza de buscas antigas")
    if not any(v.startswith("erro") for v in resultado.values()):
        repo.registrar_execucao(conn, hoje.isoformat(), relogio.agora_iso())
    return resultado
