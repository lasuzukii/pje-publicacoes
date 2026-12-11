"""Resumo diário: publicações do dia + as encontradas desde o último resumo."""
from __future__ import annotations

from datetime import date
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
from . import estagiarios
from .sync import sincronizar_perfil

log = logging.getLogger(__name__)
DIAS_SINCRONIZACAO_DIARIA = 3
DIAS_GUARDAR_BUSCAS = 30  # resultados de busca ao vivo não salvos em perfil são apagados depois disso

Enviador = Callable[..., None]  # (cfg, para, assunto, texto, html, remetente=...)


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


def assunto_email(n: int, m: int) -> str:
    if n == 0:
        return "Chefe, nada novo hoje"
    base = f"Chefe, {n} publicaç{'ão' if n == 1 else 'ões'} hoje"
    return base + (f" ({m} com prazo ou audiência)" if m else "")


def corpo_email(perfil: dict[str, Any], resumo: dict[str, Any]) -> tuple[str, str, str, str]:
    """Devolve (remetente, assunto, texto, html) na voz do estagiário escolhido."""
    e = estagiarios.obter(perfil.get("estagiario"))
    esc = html.escape
    data_br = "/".join(reversed(resumo["data"].split("-")))
    pubs = resumo["publicacoes"]
    destaques = [estagiarios.destaque(p["texto"]) for p in pubs]
    n, m = len(pubs), sum(1 for d in destaques if d)
    assunto = assunto_email(n, m)
    if n == 0:
        abertura = f"Bom dia, chefe! Conferi o Diário de hoje ({data_br}) e não saiu nada novo para o senhor(a)."
    else:
        abertura = (f"Bom dia, chefe! Separei {n} publicaç{'ão' if n == 1 else 'ões'} de hoje ({data_br})"
                    + (f", {m} com prazo ou audiência." if m else "."))
    linhas = [abertura, ""]
    blocos = []
    for p, d in zip(pubs, destaques):
        cab = f"{p['tribunal']} · {p['tipo_comunicacao']} · Processo {p['numero_processo_mascara']}"
        trecho = (p["texto"][:400] + "…") if len(p["texto"]) > 400 else p["texto"]
        selo_txt = f"{d[1]} · confira no texto" if d else ""
        linhas += [cab, p["orgao"]] + ([f"[{selo_txt}]"] if d else []) + [trecho, p["link"], ""]
        selo = (f"<div style='display:inline-block;margin:6px 0;padding:3px 8px;border-radius:6px;"
                f"background:{estagiarios.AMBAR_FUNDO};color:{estagiarios.AMBAR_TEXTO};font-size:13px'>"
                f"<b>{esc(d[1])}</b> · confira no texto</div><br>") if d else ""
        blocos.append(
            "<div style='margin:0 0 14px;padding:12px 14px;border:1px solid #E2E2E2;border-radius:10px;background:#fff'>"
            f"<b style='color:{e.cor}'>{esc(cab)}</b><br><small style='color:#666'>{esc(p['orgao'])}</small><br>"
            f"{selo}<p style='white-space:pre-wrap;margin:8px 0'>{esc(trecho)}</p>"
            + (f"<a href='{esc(p['link'])}' style='color:{e.cor}'>Abrir no PJe</a>" if p["link"] else "")
            + "</div>"
        )
    linhas += [f"Respeitosamente, {e.nome}", "",
               "Os prazos e audiências são encontrados automaticamente no texto; confira a publicação original.",
               "Fonte: Comunica PJe / DJEN."]
    data_extenso = estagiarios.data_por_extenso(date.fromisoformat(resumo["data"]))
    foto = (f"<img src='cid:{estagiarios.CID_FOTO}' width='72' height='72' alt='{esc(e.nome)}' "
            "style='display:block;width:72px;height:72px;border-radius:50%;border:3px solid #fff;"
            f"background:{e.fundo}'>")
    cabecalho = (
        f"<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='background:{e.cor};color:#fff'>"
        "<tr><td style='padding:20px 0 20px 20px;width:78px;vertical-align:middle'>" + foto + "</td>"
        "<td style='padding:20px;vertical-align:middle'>"
        f"<div style='font-family:Georgia,\"Times New Roman\",serif;font-size:26px;font-weight:bold;line-height:1.1'>{esc(e.nome)}</div>"
        f"<div style='font-size:14px;margin-top:4px'>{esc(e.titulo)} · {esc(e.jeito[0].upper() + e.jeito[1:])}</div>"
        f"<div style='font-size:12px;opacity:.8;margin-top:6px'>Digníssimo Estagiário · Resumo de {esc(data_extenso)}</div>"
        "</td></tr></table>"
    )
    corpo_html = (
        f"<div style='font-family:Arial,Helvetica,sans-serif;max-width:640px;margin:0 auto;background:{e.fundo};"
        "border-radius:12px;overflow:hidden'>" + cabecalho +
        f"<div style='padding:18px 20px'><p style='margin:0 0 6px;font-size:17px;font-weight:bold;color:{e.cor}'>{esc(assunto)}</p>"
        f"<p style='margin:0 0 14px'>{esc(abertura)}</p>{''.join(blocos)}"
        f"<p style='margin:18px 0 0'>Respeitosamente,<br><b>{esc(e.nome)}</b><br>"
        f"<small style='color:#666'>{esc(e.nome)}, {esc(e.jeito)}, {esc(e.titulo.lower())}</small></p>"
        "<p style='color:#777;font-size:12px;margin-top:18px'>Os prazos e audiências são encontrados automaticamente "
        "no texto; confira a publicação original. Fonte: Comunica PJe / DJEN.</p></div></div>"
    )
    return e.remetente, assunto, "\n".join(linhas), corpo_html


def imagens_email(perfil: dict[str, Any]) -> dict[str, bytes]:
    foto = estagiarios.obter(perfil.get("estagiario")).foto_png()
    return {estagiarios.CID_FOTO: foto} if foto else {}


def enviar_resumo(
    conn: sqlite3.Connection, cfg: Config, relogio: Relogio, perfil: dict[str, Any], resumo: dict[str, Any],
    enviador: Enviador,
) -> bool:
    if not (cfg.smtp_ativo and perfil["email"] and perfil["receber_email"]):
        return False
    remetente, assunto, texto, corpo_html = corpo_email(perfil, resumo)
    enviador(cfg, perfil["email"], assunto, texto, corpo_html, remetente=remetente, imagens=imagens_email(perfil))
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
