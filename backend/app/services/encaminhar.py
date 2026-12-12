"""Encaminhar uma publicação por e-mail, na voz do estagiário."""
from __future__ import annotations

import html
from datetime import date
from typing import Any

from . import estagiarios, layout_email


def montar_email(
    perfil: dict[str, Any], pub: dict[str, Any], mensagem: str, incluir_nota: bool
) -> tuple[str, str, str, str]:
    """Devolve (remetente, assunto, texto, html)."""
    e = estagiarios.do_perfil(perfil)
    esc = html.escape
    data_br = date.fromisoformat(pub["data_disponibilizacao"]).strftime("%d/%m/%Y")
    proc = pub["numero_processo_mascara"] or pub["numero_processo"]
    assunto = f"Publicação do processo {proc} ({pub['tribunal']}, {data_br})"
    papel = f"assistente virtual de {perfil['nome']}"
    remetente = f"{e.nome}, {papel}"
    abertura = f"Olá! Sou {e.artigo} {e.nome}, {papel}, que pediu para lhe encaminhar esta publicação."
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
    texto += [""]  # só o cabeçalho: o corpo do texto não vai (pedido da Laura)
    if incluir_nota and pub.get("nota"):
        texto += [f"Anotação: {pub['nota']}", ""]
    if pub.get("link"):
        texto += [f"Ver no PJe: {pub['link']}", ""]
    texto += [f"Respeitosamente, {e.nome}", papel.capitalize(), "Fonte: Comunica PJe / DJEN."]

    tabela = "".join(
        f"<tr><td style='padding:3px 10px 3px 0;color:#666;vertical-align:top;white-space:nowrap'>{esc(k)}</td>"
        f"<td style='padding:3px 0'>{esc(v)}</td></tr>"
        for k, v in linhas_info if v
    )
    selo = layout_email.selo_prazo(prazo["rotulo"], "10px 0 0") if prazo else ""
    corpo = layout_email.moldura(e, (
        layout_email.cabecalho(e, papel.capitalize(), "Publicação encaminhada")
        + f"<div style='padding:16px'><p style='margin:0 0 12px'>{esc(abertura)}</p>"
        + (f"<p style='margin:0 0 12px;padding:10px;border-left:3px solid {e.cor};background:#fff'>"
           f"{esc(mensagem.strip())}</p>" if mensagem.strip() else "")
        + f"<div style='{layout_email.CARTAO}'>"
        f"<table role='presentation' style='font-size:14px'>{tabela}</table>{selo}"
        "<div style='height:8px'></div>"
        + (f"<p style='margin:0 0 8px;color:#444'><b>Anotação:</b> {esc(pub['nota'])}</p>"
           if incluir_nota and pub.get("nota") else "")
        + (f"<a href='{esc(pub['link'])}' style='color:{e.cor}'>Ver no PJe</a>" if pub.get("link") else "")
        + "</div>"
        f"<p style='margin:16px 0 0'>Respeitosamente,<br><b>{esc(e.nome)}</b><br>"
        f"<small style='color:#666'>{esc(papel.capitalize())}</small></p>"
        "<p style='color:#777;font-size:12px;margin-top:16px'>Fonte: Comunica PJe / DJEN. Prazos encontrados "
        "automaticamente no texto; confira a publicação original.</p></div>"
    ))
    return remetente, assunto, "\n".join(texto), corpo
