"""Pedaços de HTML comuns aos e-mails (resumo diário e encaminhar).

E-mail não aceita CSS externo: tudo vai inline e em tabelas, para abrir bem no celular e no PC.
"""
from __future__ import annotations

from html import escape as esc

from . import estagiarios
from .estagiarios import Estagiario

# Uma fonte só em tudo (app, PDF e e-mail): Nunito. Apple Mail/iOS carregam a fonte da web; o Gmail cai no Arial.
FONTE = "'Nunito','Segoe UI',Arial,Helvetica,sans-serif"
FONTE_URL = "https://fonts.googleapis.com/css2?family=Nunito:wght@400;600;700&display=swap"

_FOTO = (
    f"<img src='cid:{estagiarios.CID_FOTO}' width='40' height='40' alt='' "
    "style='display:block;width:40px;height:40px;max-width:40px;border-radius:50%;border:2px solid #fff'>"
)


# Rodapé com o logo do app, centralizado e discreto.
_ASSINATURA = (
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0'><tr>"
    "<td align='center' style='padding:6px 16px 16px'>"
    f"<img src='cid:{estagiarios.CID_LOGO}' width='24' height='24' alt='' "
    "style='display:inline-block;width:24px;height:24px;vertical-align:middle;border:0'>"
    "<span style='font-size:12px;color:#777;vertical-align:middle;padding-left:6px'>Digníssimo Estagiário</span>"
    "</td></tr></table>"
)


def cabecalho(e: Estagiario, titulo: str, legenda: str) -> str:
    """Faixa compacta: foto de 40px à esquerda, nome e título à direita."""
    return (
        "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' "
        f"style='background:{e.cor};color:#fff'><tr>"
        f"<td width='44' style='width:44px;padding:12px 0 12px 16px;vertical-align:middle'>{_FOTO}</td>"
        "<td style='padding:12px 16px 12px 10px;vertical-align:middle'>"
        f"<div style='font-size:15px;line-height:1.3'><b>{esc(titulo)}</b></div>"
        f"<div style='font-size:11px;opacity:.75;line-height:1.3'>{esc(legenda)}</div>"
        "</td></tr></table>"
    )


def moldura(e: Estagiario, conteudo: str) -> str:
    """Caixa externa do e-mail, na cor de fundo do estagiário."""
    return (
        "<!DOCTYPE html><html lang='pt-BR'><head><meta charset='utf-8'>"
        "<meta name='viewport' content='width=device-width, initial-scale=1'>"
        f"<link rel='stylesheet' href='{FONTE_URL}'></head><body style='margin:0;padding:0'>"
        f"<div style='font-family:{FONTE};max-width:640px;margin:0 auto;"
        f"background:{e.fundo};border-radius:12px;overflow:hidden'>{conteudo}{_ASSINATURA}</div></body></html>"
    )


def selo_prazo(rotulo: str, margem: str = "6px 0") -> str:
    """Etiqueta âmbar com o prazo ou a audiência encontrada no texto."""
    return (
        f"<div style='display:inline-block;margin:{margem};padding:3px 8px;border-radius:6px;"
        f"background:{estagiarios.AMBAR_FUNDO};color:{estagiarios.AMBAR_TEXTO};font-size:13px'>"
        f"<b>{esc(rotulo)}</b> · confira no texto</div>"
    )


def selo_prazo_texto(texto: str) -> str:
    """Etiqueta âmbar com o texto do prazo já pronto (com data)."""
    return (
        "<div style='display:inline-block;margin:6px 0 0;padding:3px 8px;border-radius:6px;"
        f"background:{estagiarios.AMBAR_FUNDO};color:{estagiarios.AMBAR_TEXTO};font-size:13px'>"
        f"<b>{esc(texto)}</b></div>"
    )


CARTAO = "padding:12px 14px;border:1px solid #E2E2E2;border-radius:10px;background:#fff"
