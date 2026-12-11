"""Envio de e-mail via SMTP (desligado se SMTP_HOST/SMTP_REMETENTE não estiverem configurados)."""
from __future__ import annotations

import smtplib
from email.message import EmailMessage
from email.utils import formataddr

from ..config import Config


class EmailErro(Exception):
    pass


def enviar_email(cfg: Config, para: str, assunto: str, texto: str, html: str,
                 remetente: str = "Digníssimo Estagiário", imagens: dict[str, bytes] | None = None,
                 anexos: list[tuple[str, str, bytes]] | None = None, responder_para: str = "") -> None:
    """`imagens`: {cid: png} inline (no HTML use src="cid:<cid>"); `anexos`: [(nome, tipo, dados)]."""
    msg = EmailMessage()
    msg["From"] = formataddr((remetente, cfg.smtp_remetente))
    msg["To"] = para
    msg["Subject"] = assunto
    if responder_para:
        msg["Reply-To"] = responder_para
    msg.set_content(texto)
    msg.add_alternative(html, subtype="html")
    if imagens:
        parte_html = msg.get_payload()[1]
        for cid, dados in imagens.items():
            parte_html.add_related(dados, maintype="image", subtype="png", cid=f"<{cid}>", filename=f"{cid}.png")
    for nome, tipo, dados in anexos or []:
        principal, _, sub = (tipo or "application/octet-stream").partition("/")
        msg.add_attachment(dados, maintype=principal, subtype=sub or "octet-stream", filename=nome)
    try:
        if cfg.smtp_port == 465:
            s: smtplib.SMTP = smtplib.SMTP_SSL(cfg.smtp_host, cfg.smtp_port, timeout=30)
        else:
            s = smtplib.SMTP(cfg.smtp_host, cfg.smtp_port, timeout=30)
            s.starttls()
        with s:
            if cfg.smtp_usuario:
                s.login(cfg.smtp_usuario, cfg.smtp_senha)
            s.send_message(msg)
    except smtplib.SMTPAuthenticationError as e:
        raise EmailErro("O servidor de e-mail recusou o usuário ou a senha. No Gmail, use uma senha de app.") from e
    except (smtplib.SMTPException, OSError) as e:
        raise EmailErro(f"Não foi possível enviar o e-mail ({e.__class__.__name__}: {e}).") from e
