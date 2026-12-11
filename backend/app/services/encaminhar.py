"""Encaminhar uma publicação por e-mail, na voz do estagiário."""
from __future__ import annotations

import html
from datetime import date
from typing import Any

from . import estagiarios


def montar_email(perfil: dict[str, Any], pub: dict[str, Any], mensagem: str, incluir_nota: bool) -> tuple[str, str, str, str]:
    """Devolve (remetente, assunto, texto, html)."""
    e = estagiarios.do_perfil(perfil)
    esc = html.escape
    data_br = date.fromisoformat(pub["data_disponibilizacao"]).strftime("%d/%m/%Y")
    proc = pub["numero_processo_mascara"] or pub["numero_processo"]
    assunto = f"Publicação do processo {proc} ({pub['tribunal']}, {data_br})"
    remetente = f"{perfil['nome']} via Digníssimo Estagiário"
    abertura = f"Olá! A pedido de {perfil['nome']}, encaminho a publicação abaixo."
    partes = ", ".join(d["nome"] for d in pub["destinatarios"] if d.get("nome")) or "—"
    advs = ", ".join(
        f"{a['nome']} (OAB {a['numero_oab']}/{a['uf_oab']})" if a.get("numero_oab") else a["nome"]
        for a in pub["advogados"]
    ) or "—"
    prazo = pub.get("prazo")
    linhas_info = [
        ("Processo", proc), ("Tribunal", pub["tribunal"]), ("Órgão", pub["orgao"]),
        ("Tipo", " · ".join(x for x in (pub["tipo_comunicacao"], pub["tipo_documento"]) if x)),
        ("Classe", pub["classe"]), ("Disponibilizada em", data_br), ("Partes", partes), ("Advogados", advs),
    ]
    texto = [abertura, ""]
    if mensagem.strip():
        texto += [f"Mensagem: {mensagem.strip()}", ""]
    texto += [f"{k}: {v}" for k, v in linhas_info if v]
    if prazo:
        texto += [f"{prazo['rotulo']} (confira no texto)"]
    texto += ["", pub["texto"], ""]
    if incluir_nota and pub.get("nota"):
        texto += [f"Anotação: {pub['nota']}", ""]
    if pub.get("link"):
        texto += [f"Ver no PJe: {pub['link']}", ""]
    texto += [f"Respeitosamente, {e.nome}", f"{e.titulo} de {perfil['nome']}", "Fonte: Comunica PJe / DJEN."]

    tabela = "".join(
        f"<tr><td style='padding:3px 10px 3px 0;color:#666;vertical-align:top;white-space:nowrap'>{esc(k)}</td>"
        f"<td style='padding:3px 0'>{esc(v)}</td></tr>"
        for k, v in linhas_info if v
    )
    selo = (f"<div style='display:inline-block;margin:10px 0 0;padding:3px 8px;border-radius:6px;"
            f"background:{estagiarios.AMBAR_FUNDO};color:{estagiarios.AMBAR_TEXTO};font-size:13px'>"
            f"<b>{esc(prazo['rotulo'])}</b> · confira no texto</div>") if prazo else ""
    corpo = (
        f"<div style='font-family:Arial,Helvetica,sans-serif;max-width:640px;margin:0 auto;background:{e.fundo};"
        "border-radius:12px;overflow:hidden'>"
        f"<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='background:{e.cor};color:#fff'>"
        "<tr><td width='44' style='width:44px;padding:12px 0 12px 16px;vertical-align:middle'>"
        f"<img src='cid:{estagiarios.CID_FOTO}' width='40' height='40' alt='' style='display:block;width:40px;"
        "height:40px;max-width:40px;border-radius:50%;border:2px solid #fff'></td>"
        f"<td style='padding:12px 16px 12px 10px;vertical-align:middle'><div style='font-size:15px'><b>{esc(e.nome)}</b>"
        f"<span style='opacity:.85'> · {esc(e.titulo)} de {esc(perfil['nome'])}</span></div>"
        "<div style='font-size:11px;opacity:.75'>Digníssimo Estagiário · Publicação encaminhada</div></td></tr></table>"
        f"<div style='padding:16px'><p style='margin:0 0 12px'>{esc(abertura)}</p>"
        + (f"<p style='margin:0 0 12px;padding:10px;border-left:3px solid {e.cor};background:#fff'>"
           f"{esc(mensagem.strip())}</p>" if mensagem.strip() else "")
        + "<div style='padding:12px 14px;border:1px solid #E2E2E2;border-radius:10px;background:#fff'>"
        f"<table role='presentation' style='font-size:14px'>{tabela}</table>{selo}"
        f"<p style='white-space:pre-wrap;margin:12px 0'>{esc(pub['texto'])}</p>"
        + (f"<p style='margin:0 0 8px;color:#444'><b>Anotação:</b> {esc(pub['nota'])}</p>"
           if incluir_nota and pub.get("nota") else "")
        + (f"<a href='{esc(pub['link'])}' style='color:{e.cor}'>Ver no PJe</a>" if pub.get("link") else "")
        + "</div>"
        f"<p style='margin:16px 0 0'>Respeitosamente,<br><b>{esc(e.nome)}</b><br>"
        f"<small style='color:#666'>{esc(e.titulo)} de {esc(perfil['nome'])}</small></p>"
        "<p style='color:#777;font-size:12px;margin-top:16px'>Fonte: Comunica PJe / DJEN. Prazos encontrados "
        "automaticamente no texto; confira a publicação original.</p></div></div>"
    )
    return remetente, assunto, "\n".join(texto), corpo
