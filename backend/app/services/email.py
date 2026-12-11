"""Envio de e-mail via SMTP (desligado se SMTP_HOST/SMTP_REMETENTE não estiverem configurados)."""
from __future__ import annotations

import smtplib
from email.message import EmailMessage

from ..config import Config


def enviar_email(cfg: Config, para: str, assunto: str, texto: str, html: str) -> None:
    msg = EmailMessage()
    msg["From"] = cfg.smtp_remetente
    msg["To"] = para
    msg["Subject"] = assunto
    msg.set_content(texto)
    msg.add_alternative(html, subtype="html")
    with smtplib.SMTP(cfg.smtp_host, cfg.smtp_port, timeout=30) as s:
        s.starttls()
        if cfg.smtp_usuario:
            s.login(cfg.smtp_usuario, cfg.smtp_senha)
        s.send_message(msg)
