from __future__ import annotations

import re

from fastapi import APIRouter, Depends, Query

from ..deps import erro, get_estado, invalido
from ..services.email import EmailErro

router = APIRouter(tags=["email"])


@router.post("/email/teste")
def email_teste(para: str = Query(..., max_length=200), estado=Depends(get_estado)):
    cfg = estado.config
    if not cfg.smtp_ativo:
        raise invalido("O envio de e-mail não está configurado no servidor.")
    if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", para.strip()):
        raise invalido("E-mail inválido.")
    try:
        estado.enviador(
            cfg, para.strip(), "Teste do Digníssimo Estagiário",
            "Se você recebeu esta mensagem, o envio do resumo diário está funcionando.",
            "<p>Se você recebeu esta mensagem, o envio do <b>resumo diário</b> está funcionando.</p>",
        )
    except EmailErro as e:
        raise erro(502, "email_falhou", str(e)) from e
    return {"enviado": True, "para": para.strip()}
