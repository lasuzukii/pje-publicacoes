from __future__ import annotations

from fastapi import APIRouter, Depends

from ..config import VERSAO
from ..deps import get_estado
from ..pje_client import Filtros, PjeErro

router = APIRouter(tags=["sistema"])


@router.get("/saude")
def saude(verificar_pje: bool = False, estado=Depends(get_estado)):
    cfg = estado.config
    pje = None
    if verificar_pje:
        hoje = estado.relogio.hoje()
        try:
            estado.cliente.buscar_pagina(Filtros(inicio=hoje, fim=hoje), 1)  # 5 itens: consulta leve
            pje = {"alcancavel": True, "mensagem": "OK"}
        except PjeErro as e:
            pje = {"alcancavel": False, "mensagem": e.mensagem}
    return {
        "status": "ok",
        "versao": VERSAO,
        "hora_servidor": estado.relogio.agora_iso(),
        "fuso": cfg.fuso,
        "resumo_hora": cfg.resumo_hora,
        "email_ativo": cfg.smtp_ativo,
        "pje": pje,
        # o app usa isto para abrir a tela de entrada do Cognito (null = servidor só com chave de acesso)
        "login": {
            "regiao": cfg.cognito_regiao,
            "dominio": cfg.cognito_dominio,
            "cliente_id": cfg.cognito_cliente_id,
            # endereço HTTPS do servidor: o app troca o http://IP por ele antes de entrar
            "servidor": cfg.app_url if cfg.app_url.startswith("https://") else None,
        } if cfg.login_ativo and cfg.cognito_dominio else None,
    }
