from __future__ import annotations

from datetime import datetime

import pytest
from fastapi.testclient import TestClient

from app.config import Config
from app.main import criar_app
from app.pje_client import FixturesClient
from app.relogio import RelogioFixo

CHAVE = "chave-teste"


def make_config(tmp_path, **extra) -> Config:
    base = dict(
        api_key=CHAVE, db_path=str(tmp_path / "t.db"), resumo_hora="07:00", fuso="America/Sao_Paulo",
        pje_base_url="http://pje.teste/api", smtp_host="", smtp_port=587, smtp_usuario="", smtp_senha="",
        smtp_remetente="", agendador_ativo=False, pje_fonte="fixtures",
    )
    base.update(extra)
    return Config(**base)


@pytest.fixture
def relogio():
    return RelogioFixo("America/Sao_Paulo", datetime(2026, 12, 10, 9, 0, 0))


@pytest.fixture
def emails():
    return []


def verificador_teste(token: str) -> dict:
    """Token falso dos testes: "ok|<sub>|<email>|<nome>" (com "|nao" no fim: e-mail não confirmado)."""
    from app.auth import TokenInvalido

    partes = token.split("|")
    if len(partes) not in (4, 5) or partes[0] != "ok":
        raise TokenInvalido("token de teste inválido")
    claims = {"sub": partes[1], "email": partes[2], "name": partes[3], "token_use": "id"}
    if len(partes) == 5:
        claims["email_verified"] = "false"
    return claims


def token(sub: str, email: str, nome: str) -> dict:
    return {"Authorization": f"Bearer ok|{sub}|{email}|{nome}"}


@pytest.fixture
def app_factory(tmp_path, relogio, emails):
    def fabrica(**extra):
        cfg = make_config(tmp_path, **extra)
        app = criar_app(cfg, FixturesClient(), relogio, lambda c, para, a, t, h, **kw: emails.append((para, a, t, h, kw)),
                        verificador=verificador_teste)
        return app

    return fabrica


@pytest.fixture
def client(app_factory):
    with TestClient(app_factory(), headers={"X-API-Key": CHAVE}) as c:
        yield c


@pytest.fixture
def perfil(client):
    r = client.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "sp"})
    assert r.status_code == 201, r.text
    return r.json()
