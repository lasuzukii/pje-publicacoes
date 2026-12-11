"""Dependências compartilhadas pelas rotas (conexão, autenticação, erros)."""
from __future__ import annotations

import hmac
import sqlite3
from collections.abc import Iterator

from fastapi import Depends, HTTPException, Request
from fastapi.security import APIKeyHeader

from . import repositories as repo
from .db import conectar

_chave = APIKeyHeader(name="X-API-Key", auto_error=False)


def erro(status: int, codigo: str, mensagem: str) -> HTTPException:
    return HTTPException(status_code=status, detail={"codigo": codigo, "mensagem": mensagem})


def nao_encontrado(oque: str = "Registro") -> HTTPException:
    return erro(404, "nao_encontrado", f"{oque} não encontrado.")


def invalido(mensagem: str) -> HTTPException:
    return erro(422, "parametros_invalidos", mensagem)


def exigir_chave(request: Request, chave: str | None = Depends(_chave)) -> None:
    esperada = request.app.state.config.api_key
    if not chave or not hmac.compare_digest(chave.encode(), esperada.encode()):
        raise erro(401, "chave_invalida", "Chave de acesso incorreta.")


def get_conn(request: Request) -> Iterator[sqlite3.Connection]:
    conn = conectar(request.app.state.config.db_path)
    try:
        yield conn
    finally:
        conn.close()


def get_estado(request: Request):
    return request.app.state


def ler_categorias(valor: str) -> list[str]:
    """"intimacao,citacao" -> ["intimacao", "citacao"]; id desconhecido -> 422."""
    from .services.estagiarios import CATEGORIAS

    ids = [c.strip() for c in valor.split(",") if c.strip()]
    ruins = [c for c in ids if c not in CATEGORIAS]
    if ruins:
        raise invalido(f"Categoria desconhecida: {', '.join(ruins)}. Use: {', '.join(CATEGORIAS)}.")
    return ids


def perfil_ou_404(conn: sqlite3.Connection, perfil_id: int) -> dict:
    p = repo.obter_perfil(conn, perfil_id)
    if p is None:
        raise nao_encontrado("Perfil")
    return p


def publicacao_ou_404(conn: sqlite3.Connection, perfil_id: int, pub_id: int) -> dict:
    perfil_ou_404(conn, perfil_id)
    pub = repo.obter_publicacao(conn, perfil_id, pub_id)
    if pub is None:
        raise nao_encontrado("Publicação")
    return pub
