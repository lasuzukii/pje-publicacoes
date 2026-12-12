"""Resumo diário: publicações do dia + as encontradas desde o último resumo."""
from __future__ import annotations

import html
import json
import logging
import sqlite3
from collections.abc import Callable
from datetime import date, timedelta
from typing import Any

from .. import repositories as repo
from ..config import Config
from ..pje_client import PjeClient
from ..relogio import Relogio
from . import estagiarios, layout_email
from .sync import sincronizar_perfil

log = logging.getLogger(__name__)
DIAS_SINCRONIZACAO_DIARIA = 3
DIAS_GUARDAR_BUSCAS = 30  # resultados de busca ao vivo não salvos em perfil são apagados depois disso

Enviador = Callable[..., None]  # (cfg, para, assunto, texto, html, remetente=...)


def gerar_resumo(conn: sqlite3.Connection, relogio: Relogio, perfil_id: int, data: date,
                 desde: str | None = None) -> dict[str, Any]:
    """Publicações do dia + as encontradas depois de `desde` (padrão: o resumo anterior)."""
    d = data.isoformat()
    if desde is None:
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


def ultimas_24h(conn: sqlite3.Connection, relogio: Relogio, perfil_id: int) -> dict[str, Any]:
    """Resumo das últimas 24 horas, calculado na hora (não fica gravado): o que saiu ontem e hoje e o que foi
    encontrado nas últimas 24 horas (com data dos últimos 7 dias)."""
    agora = relogio.agora()
    hoje = agora.date()
    ids = repo.ids_ultimas_24h(
        conn, perfil_id,
        (hoje - timedelta(days=1)).isoformat(),
        (agora - timedelta(hours=24)).isoformat(),
        (hoje - timedelta(days=7)).isoformat(),
    )
    pubs = repo.publicacoes_por_ids(conn, perfil_id, ids)
    return {
        "perfil_id": perfil_id,
        "data": hoje.isoformat(),
        "total": len(pubs),
        "novas": sum(1 for p in pubs if not p["lida"]),
        "gerado_em": agora.isoformat(),
        "enviado_email_em": None,
        "ultimas_24h": True,
        "publicacoes": pubs,
    }


def assunto_email(n: int, m: int) -> str:
    if n == 0:
        return "Chefe, nada novo hoje"
    base = f"Chefe, {n} publicaç{'ão' if n == 1 else 'ões'} hoje"
    return base + (f" ({m} com prazo ou audiência)" if m else "")


def _prazo(p: dict[str, Any]) -> dict | None:
    if "prazo" in p:
        return p["prazo"]
    return estagiarios.prazo_info(p.get("texto", ""), p.get("data_disponibilizacao", "2000-01-01"))


def texto_prazo(pr: dict) -> str:
    """"Prazo: 15 dias · até 28/12/2026 (aprox.)" ou "Audiência: 20/01/2027 às 14h"."""
    if pr["tipo"] == "prazo" and pr.get("data"):
        data = "/".join(reversed(pr["data"].split("-")))
        return f"{pr['rotulo']} · até {data}" + (" (aprox.)" if pr.get("estimada") else "")
    return pr["rotulo"]


def corpo_email(perfil: dict[str, Any], resumo: dict[str, Any], app_url: str = "") -> tuple[str, str, str, str]:
    """Devolve (remetente, assunto, texto, html) na voz do estagiário escolhido."""
    e = estagiarios.do_perfil(perfil)
    esc = html.escape
    data_br = "/".join(reversed(resumo["data"].split("-")))
    pubs = resumo["publicacoes"]
    prazos = [_prazo(p) for p in pubs]
    n, m = len(pubs), sum(1 for pr in prazos if pr)
    assunto = assunto_email(n, m)
    nome = estagiarios.primeiro_nome(perfil.get("nome", ""))
    tratamento = "doutora" if perfil.get("tratamento") == "doutora" else "doutor"
    ola = f"Olá, {tratamento} {nome}!" if nome else f"Olá, {tratamento}!"
    if n == 0:
        abertura = f"{ola} Conferi o Diário de hoje ({data_br}) e não saiu nada novo para o senhor(a)."
    else:
        abertura = (f"{ola} Separei {n} publicaç{'ão' if n == 1 else 'ões'} de hoje ({data_br})"
                    + (f", {m} com prazo ou audiência." if m else "."))
    linhas = [abertura, ""]
    blocos = []
    for p, pr in zip(pubs, prazos, strict=True):
        # só título, prazo, classe e os links (sem trecho do texto, pedido da Laura)
        cat = estagiarios.CATEGORIAS[p.get("categoria") or estagiarios.categoria(p.get("tipo_comunicacao", ""))]
        titulo = f"{cat} · {p['tribunal']} · Processo {p['numero_processo_mascara']}"
        prazo_txt = texto_prazo(pr) if pr else ""
        classe = p.get("classe") or ""
        app = f"{app_url.rstrip('/')}/#/publicacao/{p['id']}" if app_url and p.get("id") else ""
        linhas += [titulo] + ([prazo_txt] if pr else []) + ([f"Classe: {classe}"] if classe else [])
        linhas += ([f"Abrir no site: {p['link']}"] if p.get("link") else []) + ([f"Abrir no app: {app}"] if app else [])
        linhas += [""]
        botoes = " ".join(
            f"<a href='{esc(url)}' style='display:inline-block;margin:8px 8px 0 0;padding:6px 12px;border-radius:8px;"
            f"border:1px solid {e.cor};color:{e.cor};text-decoration:none;font-size:13px'>{rotulo}</a>"
            for rotulo, url in (("Abrir no site", p.get("link") or ""), ("Abrir no app", app)) if url
        )
        blocos.append(
            f"<div style='margin:0 0 12px;{layout_email.CARTAO}'>"
            f"<b style='color:{e.cor}'>{esc(titulo)}</b>"
            + (f"<br>{layout_email.selo_prazo_texto(prazo_txt)}" if pr else "")
            + (f"<div style='color:#555;font-size:13px;margin-top:6px'>{esc(classe)}</div>" if classe else "")
            + (f"<div>{botoes}</div>" if botoes else "")
            + "</div>"
        )
    linhas += [f"Respeitosamente, {e.nome}", "",
               "Os prazos e audiências são encontrados automaticamente no texto; confira a publicação original.",
               "Fonte: Comunica PJe / DJEN."]
    data_extenso = estagiarios.data_por_extenso(date.fromisoformat(resumo["data"]))
    corpo_html = layout_email.moldura(e, (
        layout_email.cabecalho(e, e.titulo, f"Resumo de {data_extenso}")
        + "<div style='padding:16px'>"
        f"<p style='margin:0 0 6px;font-size:17px;font-weight:bold;color:{e.cor}'>{esc(assunto)}</p>"
        f"<p style='margin:0 0 14px'>{esc(abertura)}</p>{''.join(blocos)}"
        f"<p style='margin:18px 0 0'>Respeitosamente,<br><b>{esc(e.nome)}</b><br>"
        f"<small style='color:#666'>{esc(e.titulo)}</small></p>"
        "<p style='color:#777;font-size:12px;margin-top:18px'>Os prazos e audiências são encontrados automaticamente "
        "no texto; confira a publicação original. Fonte: Comunica PJe / DJEN.</p></div>"
    ))
    return e.remetente, assunto, "\n".join(linhas), corpo_html


def imagens_email(perfil: dict[str, Any]) -> dict[str, bytes]:
    foto = estagiarios.do_perfil(perfil).foto_png()
    return {estagiarios.CID_FOTO: foto} if foto else {}


def enviar_resumo(
    conn: sqlite3.Connection, cfg: Config, relogio: Relogio, perfil: dict[str, Any], resumo: dict[str, Any],
    enviador: Enviador,
) -> bool:
    if not (cfg.smtp_ativo and perfil["email"] and perfil["receber_email"]):
        return False
    remetente, assunto, texto, corpo_html = corpo_email(perfil, resumo, cfg.app_url)
    enviador(cfg, perfil["email"], assunto, texto, corpo_html, remetente=remetente, imagens=imagens_email(perfil))
    agora = relogio.agora_iso()
    repo.marcar_resumo_enviado(conn, perfil["id"], resumo["data"], agora)
    repo.marcar_email_enviado(conn, perfil["id"], agora)
    return True


def hora_do_perfil(perfil: dict[str, Any]) -> tuple[int, int]:
    try:
        h, m = (perfil.get("resumo_hora") or "07:00").split(":")
        return int(h), int(m)
    except ValueError:
        return 7, 0


def perfis_pendentes(conn: sqlite3.Connection, relogio: Relogio) -> list[dict[str, Any]]:
    """Perfis cujo horário do resumo já passou hoje e que ainda não receberam o resumo automático do dia."""
    agora = relogio.agora()
    hoje = agora.date().isoformat()
    return [
        p for p in repo.listar_perfis(conn)
        if (agora.hour, agora.minute) >= hora_do_perfil(p) and not repo.execucao_perfil_feita(conn, p["id"], hoje)
    ]


def rodar_resumo_perfil(
    conn: sqlite3.Connection, cfg: Config, cliente: PjeClient, relogio: Relogio, enviador: Enviador,
    perfil: dict[str, Any],
) -> str:
    """Sincroniza, gera o resumo (tudo desde o último e-mail) e envia. Devolve o status."""
    hoje = relogio.hoje()
    sincronizar_perfil(conn, cliente, relogio, perfil, DIAS_SINCRONIZACAO_DIARIA)
    perfil = repo.obter_perfil(conn, perfil["id"]) or perfil
    resumo = gerar_resumo(conn, relogio, perfil["id"], hoje, desde=perfil.get("ultimo_email_em"))
    status = "ok"
    if resumo["enviado_email_em"] is None:
        try:
            if enviar_resumo(conn, cfg, relogio, perfil, resumo, enviador):
                status = "ok_email"
        except Exception:  # noqa: BLE001
            log.exception("Falha ao enviar e-mail do perfil %s", perfil["id"])
            status = "ok_sem_email"
    repo.registrar_execucao_perfil(conn, perfil["id"], hoje.isoformat(), relogio.agora_iso())
    return status


def limpeza_diaria(conn: sqlite3.Connection, relogio: Relogio) -> None:
    hoje = relogio.hoje().isoformat()
    if repo.execucao_feita(conn, hoje):
        return
    try:
        limite = (relogio.agora() - timedelta(days=DIAS_GUARDAR_BUSCAS)).strftime("%Y-%m-%d %H:%M:%S")
        apagadas = repo.limpar_buscas_antigas(conn, limite)
        log.info("Limpeza: %s resultados antigos de busca apagados", apagadas)
        repo.registrar_execucao(conn, hoje, relogio.agora_iso())
    except Exception:  # noqa: BLE001
        log.exception("Falha na limpeza de buscas antigas")


def rodar_resumo_diario(
    conn: sqlite3.Connection, cfg: Config, cliente: PjeClient, relogio: Relogio, enviador: Enviador
) -> dict[int, str]:
    """Roda o resumo dos perfis pendentes (cada um no seu horário). Falha de um não impede os outros."""
    resultado: dict[int, str] = {}
    for perfil in perfis_pendentes(conn, relogio):
        try:
            resultado[perfil["id"]] = rodar_resumo_perfil(conn, cfg, cliente, relogio, enviador, perfil)
        except Exception as e:  # noqa: BLE001
            log.exception("Falha no resumo do perfil %s", perfil["id"])
            resultado[perfil["id"]] = f"erro: {e}"
    limpeza_diaria(conn, relogio)
    return resultado
