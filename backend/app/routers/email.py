from __future__ import annotations

from fastapi import APIRouter, Depends, Query

from ..auth import Ator, ator_atual
from ..deps import erro, get_estado, invalido
from ..services.email import EmailErro
from ..texto import email_valido

router = APIRouter(tags=["email"])


@router.post("/email/teste")
def email_teste(para: str = Query(..., max_length=200), estado=Depends(get_estado),
                ator: Ator = Depends(ator_atual)):
    cfg = estado.config
    if not cfg.smtp_ativo:
        raise invalido("O envio de e-mail não está configurado no servidor.")
    para = para.strip()
    if not email_valido(para):
        raise invalido("E-mail inválido.")
    # com login, o teste vai só para o e-mail da própria pessoa ou de um advogado dela
    if ator.usuario is not None and not _e_mail_da_pessoa(estado, ator, para):
        raise erro(403, "email_de_outra_pessoa", "O teste só vai para o seu e-mail ou o de um advogado seu.")
    try:
        estado.enviador(
            cfg, para, "Teste do Digníssimo Estagiário",
            "Se você recebeu esta mensagem, o envio do resumo diário está funcionando.",
            "<p>Se você recebeu esta mensagem, o envio do <b>resumo diário</b> está funcionando.</p>",
        )
    except EmailErro as e:
        raise erro(502, "email_falhou", str(e)) from e
    return {"enviado": True, "para": para}


def _e_mail_da_pessoa(estado, ator: Ator, para: str) -> bool:
    from ..db import conectar, fechar_ao_fim

    alvo = para.lower()
    if (ator.usuario.get("email") or "").lower() == alvo:  # type: ignore[union-attr]
        return True
    with fechar_ao_fim(conectar(estado.config.db_path)) as conn:
        return conn.execute("SELECT 1 FROM perfis WHERE usuario_id=? AND lower(email)=?",
                            (ator.usuario["id"], alvo)).fetchone() is not None  # type: ignore[index]
