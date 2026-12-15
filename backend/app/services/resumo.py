"""Resumo diário: publicações do dia + as encontradas desde o último resumo."""
from __future__ import annotations

import html
import json
import logging
import sqlite3
from collections.abc import Callable
from datetime import date, datetime, timedelta
from typing import Any

from .. import repositories as repo
from ..config import Config
from ..pje_client import PjeClient
from ..relogio import Relogio
from . import estagiarios, layout_email
from .sync import sincronizar_perfil

log = logging.getLogger(__name__)
DIAS_SINCRONIZACAO_DIARIA = 3
DIAS_GUARDAR = 60  # publicações fora de Salvas (do advogado ou da busca ao vivo) são apagadas depois disso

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


def ultimo_aviso(perfil: dict[str, Any], relogio: Relogio) -> datetime:
    """Quando saiu o último aviso diário do perfil: o último e-mail enviado ou, sem e-mail recente (não recebe,
    ou o de hoje ainda não saiu há mais de um dia), o último horário do resumo que já passou."""
    agora = relogio.agora()
    h, m = hora_do_perfil(perfil)
    previsto = agora.replace(hour=h, minute=m, second=0, microsecond=0)
    if previsto > agora:
        previsto -= timedelta(days=1)
    enviado = perfil.get("ultimo_email_em")
    if enviado:
        try:
            e = datetime.fromisoformat(enviado)
            e = e if e.tzinfo else e.replace(tzinfo=relogio.tz)
        except ValueError:
            return previsto
        if previsto - timedelta(days=2) < e <= agora:
            return e.astimezone(relogio.tz)
    return previsto


def dias_desde_aviso(aviso: datetime, relogio: Relogio) -> int:
    """Quantos dias ler no Diário para cobrir tudo desde o último aviso, sem buraco: o Diário é consultado por
    data, então lê desde a véspera do aviso (publicação com data do dia anterior que apareceu depois dele)."""
    dias = (relogio.hoje() - aviso.date()).days + 2
    return max(2, min(dias, 31))


def ultimas_24h(conn: sqlite3.Connection, relogio: Relogio, perfil_id: int) -> dict[str, Any]:
    """Resumo das últimas 24 horas, calculado na hora (não fica gravado): o que saiu ontem e hoje e o que foi
    encontrado nas últimas 24 horas ou desde o último aviso, o que for mais longe (com data dos últimos 7 dias)."""
    agora = relogio.agora()
    hoje = agora.date()
    perfil = repo.obter_perfil(conn, perfil_id) or {}
    aviso = ultimo_aviso(perfil, relogio)
    desde = min(agora - timedelta(hours=24), aviso)
    ids = repo.ids_ultimas_24h(
        conn, perfil_id,
        min(hoje - timedelta(days=1), desde.date()).isoformat(),
        desde.isoformat(),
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
        "atualizado_em": perfil.get("ultima_sincronizacao"),
        "ultimo_aviso": aviso.isoformat(),
        "publicacoes": pubs,
    }


def desde_ultimo_aviso(conn: sqlite3.Connection, relogio: Relogio, perfil_id: int) -> dict[str, Any]:
    """O que chegou desde o último aviso diário até a última atualização (a mesma janela do botão Atualizar):
    as publicações encontradas depois do aviso, com data dos últimos 7 dias (o 1º sync de 30 dias não entra)."""
    agora = relogio.agora()
    perfil = repo.obter_perfil(conn, perfil_id) or {}
    aviso = ultimo_aviso(perfil, relogio)
    ids = repo.ids_encontradas_desde(conn, perfil_id, aviso.isoformat(),
                                     (agora.date() - timedelta(days=7)).isoformat())
    pubs = repo.publicacoes_por_ids(conn, perfil_id, ids)
    return {
        "perfil_id": perfil_id,
        "data": agora.date().isoformat(),
        "total": len(pubs),
        "novas": sum(1 for p in pubs if not p["lida"]),
        "gerado_em": agora.isoformat(),
        "enviado_email_em": None,
        "desde_aviso": True,
        "atualizado_em": perfil.get("ultima_sincronizacao"),
        "ultimo_aviso": aviso.isoformat(),
        "publicacoes": pubs,
    }


def ultimas_24h_de_varios(conn: sqlite3.Connection, relogio: Relogio, perfis: list[int]) -> dict[str, Any]:
    """Últimas 24h de vários advogados juntas (o primeiro manda quando a publicação é de mais de um)."""
    vistos: dict[int, dict[str, Any]] = {}
    atualizados: list[str] = []
    avisos: list[str] = []
    for pid in perfis:
        r = ultimas_24h(conn, relogio, pid)
        if r["atualizado_em"]:
            atualizados.append(r["atualizado_em"])
        avisos.append(r["ultimo_aviso"])
        for p in r["publicacoes"]:
            if p["id"] not in vistos:
                vistos[p["id"]] = {**p, "perfil_id": pid}
    pubs = sorted(vistos.values(), key=lambda p: (p["data_disponibilizacao"], p["id"]), reverse=True)
    return {
        "perfil_id": perfis[0],
        "data": relogio.agora().date().isoformat(),
        "total": len(pubs),
        "novas": sum(1 for p in pubs if not p["lida"]),
        "gerado_em": relogio.agora().isoformat(),
        "enviado_email_em": None,
        "ultimas_24h": True,
        # a leitura mais antiga entre os advogados (quem estiver mais atrasado manda)
        "atualizado_em": min(atualizados, key=datetime.fromisoformat) if len(atualizados) == len(perfis) else None,
        "ultimo_aviso": min(avisos, key=datetime.fromisoformat) if avisos else None,
        "todos_meus": True,
        "publicacoes": pubs,
    }


def _quando(aviso: str) -> str:
    """'10/12 às 07:00' a partir do horário ISO do último aviso."""
    d = datetime.fromisoformat(aviso)
    return f"{d:%d/%m} às {d:%H:%M}"


def assunto_email(n: int, m: int, desde_aviso: bool = False) -> str:
    quando = "desde o último resumo" if desde_aviso else "hoje"
    if n == 0:
        return f"Chefe, nada novo {quando}"
    base = f"Chefe, {n} publicaç{'ão' if n == 1 else 'ões'} {quando}"
    return base + (f" ({m} com prazo ou audiência)" if m else "")


def _prazo(p: dict[str, Any]) -> dict | None:
    if "prazo" in p:
        return p["prazo"]
    return estagiarios.prazo_info(p.get("texto", ""), p.get("data_disponibilizacao", "2000-01-01"), p)


def texto_prazo(pr: dict) -> str:
    """"Prazo: 15 dias · até 28/12/2026 (aprox.)" ou "Audiência: 20/01/2027 às 14h"."""
    if pr["tipo"] == "prazo" and pr.get("data"):
        data = "/".join(reversed(pr["data"].split("-")))
        dobro = " em dobro" if pr.get("em_dobro") else ""
        return f"{pr['rotulo']}{dobro} · até {data}" + (" (aprox.)" if pr.get("estimada") else "") \
            + (" · ✓ confirmado" if pr.get("confirmado") else "")
    return pr["rotulo"]


AVISO_24H = ("Aqui estão as publicações que chegaram nas 24 horas antes deste aviso, "
             "contadas a partir do horário em que ele foi enviado.")
RODAPE = "Os prazos e audiências são encontrados automaticamente no texto; confira a publicação original."


def _itens(e: Any, pubs: list[dict[str, Any]], app_url: str) -> tuple[list[str], list[str], int]:
    """Linhas de texto, blocos HTML e quantas têm prazo ou audiência."""
    esc = html.escape
    prazos = [_prazo(p) for p in pubs]
    linhas: list[str] = []
    blocos: list[str] = []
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
    return linhas, blocos, sum(1 for pr in prazos if pr)


def _ola(perfil: dict[str, Any]) -> str:
    """O estagiário chama a pessoa de "chefe" (pedido da Laura: nada de doutor)."""
    return "Chefe,"


def _montar(e: Any, assunto: str, abertura: str, data: str, linhas: list[str], miolo: str) -> tuple[str, str, str, str]:
    esc = html.escape
    linhas = [abertura, AVISO_24H, ""] + linhas + [
        f"Respeitosamente, {e.seu_estagiario}", "", RODAPE, "Fonte: Comunica PJe / DJEN."]
    data_extenso = estagiarios.data_por_extenso(date.fromisoformat(data))
    corpo_html = layout_email.moldura(e, (
        layout_email.cabecalho(e, e.titulo, f"Resumo de {data_extenso}")
        + "<div style='padding:16px'>"
        f"<p style='margin:0 0 6px;font-size:17px;font-weight:bold;color:{e.cor}'>{esc(assunto)}</p>"
        f"<p style='margin:0 0 6px'>{esc(abertura)}</p>"
        f"<p style='margin:0 0 14px;color:#555;font-size:13px'>{esc(AVISO_24H)}</p>{miolo}"
        f"<p style='margin:18px 0 0'>Respeitosamente,<br><b>{esc(e.titulo)}</b></p>"
        f"<p style='color:#777;font-size:12px;margin-top:18px'>{esc(RODAPE)} Fonte: Comunica PJe / DJEN.</p></div>"
    ))
    return e.remetente, assunto, "\n".join(linhas), corpo_html


def corpo_email(perfil: dict[str, Any], resumo: dict[str, Any], app_url: str = "") -> tuple[str, str, str, str]:
    """Devolve (remetente, assunto, texto, html) na voz do estagiário escolhido."""
    e = estagiarios.do_perfil(perfil)
    data_br = "/".join(reversed(resumo["data"].split("-")))
    pubs = resumo["publicacoes"]
    linhas, blocos, m = _itens(e, pubs, app_url)
    n = len(pubs)
    aviso = resumo.get("ultimo_aviso") if resumo.get("desde_aviso") else None
    assunto = assunto_email(n, m, bool(aviso))
    ola = _ola(perfil)
    if aviso:
        quando = f"desde o último resumo ({_quando(aviso)})"
        abertura = (f"{ola} conferi o Diário {quando} e não saiu nada novo." if n == 0 else
                    f"{ola} separei {n} publicaç{'ão' if n == 1 else 'ões'} que chegaram {quando}"
                    + (f", {m} com prazo ou audiência." if m else "."))
    elif n == 0:
        abertura = f"{ola} conferi o Diário de hoje ({data_br}) e não saiu nada novo."
    else:
        abertura = (f"{ola} separei {n} publicaç{'ão' if n == 1 else 'ões'} de hoje ({data_br})"
                    + (f", {m} com prazo ou audiência." if m else "."))
    return _montar(e, assunto, abertura, resumo["data"], linhas, "".join(blocos))


def corpo_email_conta(itens: list[tuple[dict[str, Any], dict[str, Any]]], app_url: str = ""
                      ) -> tuple[str, str, str, str]:
    """Um e-mail só para a conta que monitora vários advogados, com o resumo de cada um."""
    esc = html.escape
    dono = itens[0][0]
    e = estagiarios.do_perfil(dono)
    data = itens[0][1]["data"]
    data_br = "/".join(reversed(data.split("-")))
    linhas: list[str] = []
    miolo: list[str] = []
    n_total = m_total = 0
    for perfil, resumo in itens:
        pubs = resumo["publicacoes"]
        lin, b, m = _itens(e, pubs, app_url)
        n_total += len(pubs)
        m_total += m
        oab = f" · OAB {perfil['oab_numero']}/{perfil['oab_uf']}" if perfil.get("oab_numero") else ""
        cab = f"{perfil.get('nome', '')}{oab}"
        qtd = "nada novo"
        if pubs:
            qtd = f"{len(pubs)} publicaç{'ão' if len(pubs) == 1 else 'ões'}"
            qtd += f", {m} com prazo ou audiência" if m else ""
        linhas += [f"== {cab}: {qtd} ==", ""] + lin
        miolo.append(
            f"<h3 style='margin:18px 0 8px;font-size:15px;color:{e.cor};"
            "border-bottom:1px solid #ddd;padding-bottom:4px'>"
            f"⚖ {esc(cab)} <span style='color:#777;font-weight:normal;font-size:13px'>· {esc(qtd)}</span></h3>"
            + ("".join(b) if b else "<p style='color:#777;margin:0 0 12px'>Nada novo para este advogado.</p>")
        )
    aviso = itens[0][1].get("ultimo_aviso") if itens[0][1].get("desde_aviso") else None
    assunto = assunto_email(n_total, m_total, bool(aviso))
    quando = f"desde o último resumo ({_quando(aviso)})" if aviso else f"de hoje ({data_br})"
    abertura = (f"{_ola(dono)} conferi o Diário {quando} para os {len(itens)} advogados que você "
                f"acompanha. Separei o resumo de cada um abaixo.")
    return _montar(e, assunto, abertura, data, linhas, "".join(miolo))


def imagens_email(perfil: dict[str, Any]) -> dict[str, bytes]:
    imagens: dict[str, bytes] = {}
    foto = estagiarios.do_perfil(perfil).foto_png()
    if foto:
        imagens[estagiarios.CID_FOTO] = foto
    if estagiarios.LOGO.exists():
        imagens[estagiarios.CID_LOGO] = estagiarios.LOGO.read_bytes()
    return imagens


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


def enviar_desde_aviso(
    conn: sqlite3.Connection, cfg: Config, relogio: Relogio, perfil: dict[str, Any], perfis: list[int],
    enviador: Enviador,
) -> dict[str, Any]:
    """Botão "Enviar resumo por e-mail" da tela de novidades: manda o que chegou desde o último aviso diário.
    É uma cópia avulsa: não conta como aviso diário (o próximo e-mail automático sai normalmente)."""
    itens = [(repo.obter_perfil(conn, pid) or perfil, desde_ultimo_aviso(conn, relogio, pid)) for pid in perfis]
    if len(itens) == 1:
        remetente, assunto, texto, corpo_html = corpo_email(perfil, itens[0][1], cfg.app_url)
    else:
        remetente, assunto, texto, corpo_html = corpo_email_conta(itens, cfg.app_url)
    enviador(cfg, perfil["email"], assunto, texto, corpo_html, remetente=remetente, imagens=imagens_email(perfil))
    r = itens[0][1]
    if len(itens) > 1:
        vistos: dict[int, dict[str, Any]] = {}
        for pid, (_, ri) in zip(perfis, itens, strict=True):
            for p in ri["publicacoes"]:
                vistos.setdefault(p["id"], {**p, "perfil_id": pid})
        pubs = sorted(vistos.values(), key=lambda p: (p["data_disponibilizacao"], p["id"]), reverse=True)
        r = {**r, "publicacoes": pubs, "total": len(pubs), "novas": sum(1 for p in pubs if not p["lida"]),
             "ultimo_aviso": min((ri["ultimo_aviso"] for _, ri in itens), key=datetime.fromisoformat),
             "todos_meus": True}
    return {**r, "enviado_email_em": relogio.agora_iso()}


def preparar_resumo_perfil(
    conn: sqlite3.Connection, cliente: PjeClient, relogio: Relogio, perfil: dict[str, Any],
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Sincroniza e gera o resumo (tudo desde o último e-mail), sem enviar."""
    hoje = relogio.hoje()
    sincronizar_perfil(conn, cliente, relogio, perfil, DIAS_SINCRONIZACAO_DIARIA)
    perfil = repo.obter_perfil(conn, perfil["id"]) or perfil
    return perfil, gerar_resumo(conn, relogio, perfil["id"], hoje, desde=perfil.get("ultimo_email_em"))


def rodar_resumo_perfil(
    conn: sqlite3.Connection, cfg: Config, cliente: PjeClient, relogio: Relogio, enviador: Enviador,
    perfil: dict[str, Any],
) -> str:
    """Sincroniza, gera o resumo (tudo desde o último e-mail) e envia. Devolve o status."""
    perfil, resumo = preparar_resumo_perfil(conn, cliente, relogio, perfil)
    status = "ok"
    if resumo["enviado_email_em"] is None:
        try:
            if enviar_resumo(conn, cfg, relogio, perfil, resumo, enviador):
                status = "ok_email"
        except Exception:  # noqa: BLE001
            log.exception("Falha ao enviar e-mail do perfil %s", perfil["id"])
            status = "ok_sem_email"
    repo.registrar_execucao_perfil(conn, perfil["id"], relogio.hoje().isoformat(), relogio.agora_iso())
    return status


def rodar_resumo_conta(
    conn: sqlite3.Connection, cfg: Config, cliente: PjeClient, relogio: Relogio, enviador: Enviador,
    perfis: list[dict[str, Any]],
) -> dict[int, str]:
    """Vários advogados da mesma conta e do mesmo e-mail: um e-mail só, com o resumo de cada um."""
    resultado: dict[int, str] = {}
    itens: list[tuple[dict[str, Any], dict[str, Any]]] = []
    hoje = relogio.hoje().isoformat()
    for perfil in perfis:
        try:
            p, r = preparar_resumo_perfil(conn, cliente, relogio, perfil)
            itens.append((p, r))
            resultado[perfil["id"]] = "ok"
        except Exception as e:  # noqa: BLE001
            log.exception("Falha no resumo do perfil %s", perfil["id"])
            resultado[perfil["id"]] = f"erro: {e}"
    pendentes = [(p, r) for p, r in itens if r["enviado_email_em"] is None]
    if pendentes and cfg.smtp_ativo:
        try:
            remetente, assunto, texto, corpo_html = corpo_email_conta(pendentes, cfg.app_url)
            enviador(cfg, pendentes[0][0]["email"], assunto, texto, corpo_html, remetente=remetente,
                     imagens=imagens_email(pendentes[0][0]))
            agora = relogio.agora_iso()
            for p, r in pendentes:
                repo.marcar_resumo_enviado(conn, p["id"], r["data"], agora)
                repo.marcar_email_enviado(conn, p["id"], agora)
                resultado[p["id"]] = "ok_email"
        except Exception:  # noqa: BLE001
            log.exception("Falha ao enviar o e-mail da conta")
            for p, _ in pendentes:
                resultado[p["id"]] = "ok_sem_email"
    for p, _ in itens:
        repo.registrar_execucao_perfil(conn, p["id"], hoje, relogio.agora_iso())
    return resultado


def _grupos_por_conta(perfis: list[dict[str, Any]]) -> list[list[dict[str, Any]]]:
    """Junta os advogados da mesma conta que recebem e-mail no mesmo endereço."""
    grupos: dict[Any, list[dict[str, Any]]] = {}
    for p in perfis:
        if p.get("usuario_id") and p.get("receber_email") and p.get("email"):
            chave: Any = (p["usuario_id"], p["email"].strip().lower())
        else:
            chave = ("só", p["id"])
        grupos.setdefault(chave, []).append(p)
    return list(grupos.values())


def limpeza_diaria(conn: sqlite3.Connection, relogio: Relogio) -> None:
    hoje = relogio.hoje().isoformat()
    if repo.execucao_feita(conn, hoje):
        return
    try:
        limite = (relogio.agora() - timedelta(days=DIAS_GUARDAR)).strftime("%Y-%m-%d %H:%M:%S")
        soltas = repo.soltar_antigas_do_perfil(conn, limite[:10])
        apagadas = repo.limpar_buscas_antigas(conn, limite)
        log.info("Limpeza: %s publicações antigas fora de Salvas saíram dos perfis; %s apagadas", soltas, apagadas)
        repo.registrar_execucao(conn, hoje, relogio.agora_iso())
    except Exception:  # noqa: BLE001
        log.exception("Falha na limpeza de buscas antigas")


def rodar_resumo_diario(
    conn: sqlite3.Connection, cfg: Config, cliente: PjeClient, relogio: Relogio, enviador: Enviador
) -> dict[int, str]:
    """Roda o resumo dos perfis pendentes (cada um no seu horário). Falha de um não impede os outros."""
    resultado: dict[int, str] = {}
    agora = relogio.agora()
    hoje = agora.date().isoformat()
    a_fazer = [p for p in repo.listar_perfis(conn) if not repo.execucao_perfil_feita(conn, p["id"], hoje)]
    for grupo in _grupos_por_conta(a_fazer):
        # a conta recebe tudo junto no horário do primeiro advogado dela
        if not any((agora.hour, agora.minute) >= hora_do_perfil(p) for p in grupo):
            continue
        if len(grupo) > 1:
            resultado.update(rodar_resumo_conta(conn, cfg, cliente, relogio, enviador, grupo))
            continue
        perfil = grupo[0]
        try:
            resultado[perfil["id"]] = rodar_resumo_perfil(conn, cfg, cliente, relogio, enviador, perfil)
        except Exception as e:  # noqa: BLE001
            log.exception("Falha no resumo do perfil %s", perfil["id"])
            resultado[perfil["id"]] = f"erro: {e}"
    limpeza_diaria(conn, relogio)
    return resultado
