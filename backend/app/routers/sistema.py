from __future__ import annotations

import time

from fastapi import APIRouter, Depends

from ..config import VERSAO
from ..deps import get_estado
from ..pje_client import Filtros, PjeErro

router = APIRouter(tags=["sistema"])

# A verificação do PJe é pública (o app testa o servidor antes do login): no máximo uma consulta por minuto.
_ULTIMA_VERIFICACAO: dict[str, object] = {"ts": 0.0, "pje": None}


@router.get("/saude")
def saude(verificar_pje: bool = False, estado=Depends(get_estado)):
    cfg = estado.config
    pje = None
    if verificar_pje:
        agora = time.monotonic()
        if _ULTIMA_VERIFICACAO["pje"] is not None and agora - float(_ULTIMA_VERIFICACAO["ts"]) < 60:  # type: ignore[arg-type]
            pje = _ULTIMA_VERIFICACAO["pje"]
        else:
            hoje = estado.relogio.hoje()
            try:
                estado.cliente.buscar_pagina(Filtros(inicio=hoje, fim=hoje), 1)  # 5 itens: consulta leve
                pje = {"alcancavel": True, "mensagem": "OK"}
            except PjeErro as e:
                pje = {"alcancavel": False, "mensagem": e.mensagem}
            _ULTIMA_VERIFICACAO.update(ts=agora, pje=pje)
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
