"""Aplicação FastAPI: monta rotas, autenticação, erros e o agendador do resumo diário."""
from __future__ import annotations

import logging
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .config import VERSAO, Config, carregar_config
from .db import iniciar_banco
from .deps import exigir_chave
from .pje_client import PjeClient, PjeErro, criar_cliente
from .relogio import Relogio
from .routers import anexos, busca, email, perfis, sistema
from .scheduler import Agendador
from .services import resumo as resumo_srv
from .services.email import enviar_email

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")


def criar_app(
    config: Config | None = None,
    cliente: PjeClient | None = None,
    relogio: Relogio | None = None,
    enviador=None,
) -> FastAPI:
    cfg = config or carregar_config()
    rel = relogio or Relogio(cfg.fuso)
    cli = cliente or criar_cliente(cfg.pje_fonte, cfg.pje_base_url)
    env = enviador or enviar_email

    @asynccontextmanager
    async def ciclo(app: FastAPI):
        iniciar_banco(cfg.db_path)
        ag = None
        if cfg.agendador_ativo:
            ag = Agendador(cfg.db_path, rel, lambda conn: resumo_srv.rodar_resumo_diario(conn, cfg, cli, rel, env))
            ag.iniciar()
        yield
        if ag:
            ag.parar()

    app = FastAPI(title="Digníssimo Estagiário", version=VERSAO, lifespan=ciclo)
    app.state.config = cfg
    app.state.relogio = rel
    app.state.cliente = cli
    app.state.enviador = env

    app.add_middleware(
        CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"], expose_headers=["*"]
    )

    @app.exception_handler(PjeErro)
    async def _pje(_: Request, e: PjeErro):
        status = 503 if e.codigo == "pje_limite" else 502
        return JSONResponse(status_code=status, content={"detail": {"codigo": e.codigo, "mensagem": e.mensagem}})

    @app.exception_handler(RequestValidationError)
    async def _validacao(_: Request, e: RequestValidationError):
        msgs = []
        for err in e.errors():
            m = str(err.get("msg", "")).removeprefix("Value error, ")
            campo = ".".join(str(x) for x in err.get("loc", [])[1:])
            msgs.append(f"{campo}: {m}" if campo and not m.endswith(".") else m)
        return JSONResponse(
            status_code=422,
            content={"detail": {"codigo": "parametros_invalidos", "mensagem": "; ".join(msgs) or "Dados inválidos."}},
        )

    app.include_router(sistema.router, prefix="/api")
    protegido = [Depends(exigir_chave)]
    app.include_router(perfis.router, prefix="/api", dependencies=protegido)
    app.include_router(busca.router, prefix="/api", dependencies=protegido)
    app.include_router(email.router, prefix="/api", dependencies=protegido)
    app.include_router(anexos.router, prefix="/api", dependencies=protegido)
    return app


app = criar_app()
