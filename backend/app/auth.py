"""Quem está chamando a API: uma pessoa com login (token do Cognito) ou a chave de acesso antiga.

- `Authorization: Bearer <id_token>`: token de identidade emitido pelo Amazon Cognito (login com Google ou
  e-mail/senha). A pessoa só enxerga os perfis do seu escritório (ou conta individual).
- `X-API-Key: <chave>`: acesso de administração da dona do servidor; enxerga tudo. Continua valendo para
  quem ainda não migrou e para importar os perfis antigos para uma conta.
"""
from __future__ import annotations

import hmac
import logging
from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

from fastapi import Depends, Request
from fastapi.security import APIKeyHeader, HTTPAuthorizationCredentials, HTTPBearer

from . import repositories as repo
from .contexto import escritorio_aberto
from .db import conectar, fechar_ao_fim
from .deps import erro, nao_encontrado

log = logging.getLogger(__name__)

_chave = APIKeyHeader(name="X-API-Key", auto_error=False)
_bearer = HTTPBearer(auto_error=False)

# recebe o token e devolve as "claims" verificadas (sub, email, name, picture...) ou levanta TokenInvalido
Verificador = Callable[[str], dict[str, Any]]


class TokenInvalido(Exception):
    pass


@dataclass
class Ator:
    """Quem fez a requisição. `usuario` é None no acesso pela chave (administração)."""

    usuario: dict[str, Any] | None
    chave_valida: bool = False

    @property
    def admin(self) -> bool:
        return self.usuario is None and self.chave_valida

    @property
    def escritorio_id(self) -> int | None:
        return self.usuario["escritorio_id"] if self.usuario else None

    @property
    def autor(self) -> dict[str, Any] | None:
        """Como a pessoa aparece numa anotação."""
        if not self.usuario:
            return None
        return {"id": f"u_{self.usuario['id']}", "nome": self.usuario["nome"] or self.usuario["email"]}


def criar_verificador_cognito(regiao: str, pool_id: str, cliente_id: str) -> Verificador:
    """Confere a assinatura do token com as chaves públicas do Cognito (baixadas e guardadas em memória)."""
    import jwt  # PyJWT

    emissor = f"https://cognito-idp.{regiao}.amazonaws.com/{pool_id}"
    jwks = jwt.PyJWKClient(f"{emissor}/.well-known/jwks.json", cache_keys=True, lifespan=6 * 3600)

    def verificar(token: str) -> dict[str, Any]:
        try:
            chave = jwks.get_signing_key_from_jwt(token).key
            claims = jwt.decode(token, chave, algorithms=["RS256"], audience=cliente_id, issuer=emissor,
                                options={"require": ["exp", "sub", "aud", "iss"]}, leeway=60)
        except jwt.PyJWTError as e:
            raise TokenInvalido(str(e)) from e
        if claims.get("token_use") != "id":
            raise TokenInvalido("Use o token de identidade (id_token).")
        return claims

    return verificar


def _sem_login(_: str) -> dict[str, Any]:
    raise TokenInvalido("Login não configurado no servidor.")


def verificador_padrao(cfg) -> Verificador:
    if not cfg.login_ativo:
        return _sem_login
    return criar_verificador_cognito(cfg.cognito_regiao, cfg.cognito_pool_id, cfg.cognito_cliente_id)


def _chave_ok(request: Request, chave: str | None) -> bool:
    esperada = request.app.state.config.api_key
    return bool(chave) and hmac.compare_digest(chave.encode(), esperada.encode())  # type: ignore[union-attr]


def _usuario_do_token(request: Request, token: str) -> dict[str, Any]:
    try:
        claims = request.app.state.verificador(token)
    except TokenInvalido as e:
        log.info("token recusado: %s", e)
        raise erro(401, "sessao_expirada", "Sua sessão expirou. Entre de novo.") from e
    nome = claims.get("name") or " ".join(x for x in (claims.get("given_name"), claims.get("family_name")) if x)
    with fechar_ao_fim(conectar(request.app.state.config.db_path)) as conn:
        usuario = repo.entrar_usuario(
            conn, sub=str(claims["sub"]), email=str(claims.get("email") or ""), nome=nome or "",
            foto_url=claims.get("picture"), agora=request.app.state.relogio.agora_iso(),
        )
    # o Cognito diz se o e-mail foi confirmado (texto "false" ou False quando a pessoa trocou o e-mail e não
    # confirmou); sem a informação, vale como confirmado (login pelo Google)
    usuario["email_verificado"] = str(claims.get("email_verified", True)).lower() != "false"
    return usuario


def ator_atual(
    request: Request,
    chave: str | None = Depends(_chave),
    bearer: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> Ator:
    """Dependência de todas as rotas protegidas. Também confere se o perfil pedido é do escritório da pessoa."""
    ator = getattr(request.state, "ator", None)
    if ator is not None:
        return ator
    chave_ok = _chave_ok(request, chave)
    if bearer and bearer.scheme.lower() == "bearer" and bearer.credentials:
        ator = Ator(_usuario_do_token(request, bearer.credentials), chave_valida=chave_ok)
    elif chave_ok:
        ator = Ator(None, chave_valida=True)
    else:
        raise erro(401, "chave_invalida", "Chave de acesso incorreta.")
    perfil_id = request.path_params.get("perfil_id") or request.query_params.get("perfil_id")
    if perfil_id and str(perfil_id).isdigit() and ator.usuario is not None:
        with fechar_ao_fim(conectar(request.app.state.config.db_path)) as conn:
            if not repo.pode_ver_perfil(conn, int(perfil_id), ator.usuario):
                raise nao_encontrado("Perfil")
    request.state.ator = ator
    return ator


async def contexto_da_pessoa(ator: Ator = Depends(ator_atual)) -> Ator:
    """Guarda o escritório aberto para o SQL das anotações e da pesquisa no escritório. Assíncrona de
    propósito: roda na tarefa da requisição, e a rota (em outra thread) recebe uma cópia do contexto."""
    escritorio_aberto.set(ator.escritorio_id)
    return ator
