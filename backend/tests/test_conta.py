"""Login por pessoa (token do Cognito), escritório, convites e isolamento dos dados."""
from fastapi.testclient import TestClient

from tests.conftest import CHAVE, token

MARIA = token("sub-maria", "maria@ex.com", "Maria Souza")
JOAO = token("sub-joao", "joao@ex.com", "Joao Lima")
ANA = token("sub-ana", "ana@ex.com", "Ana Reis")


def _perfil(c, h, nome, oab):
    r = c.post("/api/perfis", json={"nome": nome, "oab_numero": oab, "oab_uf": "SP"}, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def test_token_invalido_e_sem_login(app_factory):
    with TestClient(app_factory()) as c:
        r = c.get("/api/conta", headers={"Authorization": "Bearer lixo"})
        assert r.status_code == 401 and r.json()["detail"]["codigo"] == "sessao_expirada"
        r = c.get("/api/conta", headers={"X-API-Key": CHAVE})
        assert r.status_code == 401 and r.json()["detail"]["codigo"] == "login_necessario"
        assert c.get("/api/saude").json()["login"] is None


def test_saude_mostra_login_configurado(app_factory):
    cfg = dict(cognito_regiao="sa-east-1", cognito_pool_id="sa-east-1_X", cognito_cliente_id="abc",
               cognito_dominio="dig.auth.sa-east-1.amazoncognito.com")
    with TestClient(app_factory(**cfg)) as c:
        assert c.get("/api/saude").json()["login"] == {
            "regiao": "sa-east-1", "dominio": "dig.auth.sa-east-1.amazoncognito.com", "cliente_id": "abc",
            "servidor": None}
    with TestClient(app_factory(**cfg, app_url="https://52-67-160-198.sslip.io")) as c:
        assert c.get("/api/saude").json()["login"]["servidor"] == "https://52-67-160-198.sslip.io"


def test_primeiro_login_cria_conta_individual_e_isola_perfis(app_factory):
    with TestClient(app_factory()) as c:
        conta = c.get("/api/conta", headers=MARIA).json()
        assert conta["nome"] == "Maria Souza" and conta["papel"] == "dono" and conta["perfil_id"] is None
        assert conta["escritorio"]["tipo"] == "individual" and len(conta["escritorio"]["membros"]) == 1
        pm = _perfil(c, MARIA, "Maria Souza", "123456")
        assert c.get("/api/conta", headers=MARIA).json()["perfil_id"] == pm["id"]  # 1º perfil vira a OAB dela
        pj = _perfil(c, JOAO, "João Lima", "654321")
        assert [p["id"] for p in c.get("/api/perfis", headers=MARIA).json()] == [pm["id"]]
        assert [p["id"] for p in c.get("/api/perfis", headers=JOAO).json()] == [pj["id"]]
        # perfil de outra conta não existe para ela (nem pela busca, nem pelas rotas do perfil)
        assert c.get(f"/api/perfis/{pj['id']}", headers=MARIA).status_code == 404
        assert c.get(f"/api/perfis/{pj['id']}/publicacoes", headers=MARIA).status_code == 404
        assert c.get("/api/busca", params={"perfil_id": pj["id"]}, headers=MARIA).status_code == 404
        # a chave de administração enxerga tudo
        assert len(c.get("/api/perfis", headers={"X-API-Key": CHAVE}).json()) == 2


def test_importar_perfis_antigos_exige_chave(app_factory):
    with TestClient(app_factory()) as c:
        antigo = _perfil(c, {"X-API-Key": CHAVE}, "Laura Antiga", "111111")
        assert c.get("/api/perfis", headers=MARIA).json() == []
        r = c.post("/api/conta/importar", headers=MARIA)
        assert r.status_code == 401
        r = c.post("/api/conta/importar", headers={**MARIA, "X-API-Key": CHAVE})
        assert r.json() == {"importados": 1}
        assert [p["id"] for p in c.get("/api/perfis", headers=MARIA).json()] == [antigo["id"]]
        assert c.post("/api/conta/importar", headers={**JOAO, "X-API-Key": CHAVE}).json() == {"importados": 0}


def test_escritorio_convite_anotacao_com_autor(app_factory, emails):
    with TestClient(app_factory()) as c:
        pm = _perfil(c, MARIA, "Maria Souza", "123456")
        pj = _perfil(c, JOAO, "João Lima", "654321")  # João tinha uma conta individual com o perfil dele
        r = c.put("/api/conta/escritorio", json={"nome": "Souza & Lima"}, headers=MARIA)
        assert r.json()["escritorio"]["nome"] == "Souza & Lima"
        r = c.post("/api/conta/convites", json={"email": "JOAO@ex.com"}, headers=MARIA)
        assert r.status_code == 201
        codigo = r.json()["codigo"]
        assert len(codigo) == 8 and r.json()["email_enviado"] is False
        assert c.get("/api/conta/convites", headers=MARIA).json()[0]["codigo"] == codigo
        # o convite aparece para o João e não serve para a Ana
        assert c.get("/api/conta", headers=JOAO).json()["convites_recebidos"][0]["escritorio"] == "Souza & Lima"
        assert c.post("/api/conta/convites/aceitar", json={"codigo": codigo}, headers=ANA).status_code == 404
        # membro não convida
        r = c.post("/api/conta/convites/aceitar", json={"codigo": codigo.lower()}, headers=JOAO)
        assert r.status_code == 200, r.text
        conta = r.json()
        assert conta["papel"] == "membro" and conta["escritorio"]["tipo"] == "escritorio"
        assert {m["nome"] for m in conta["escritorio"]["membros"]} == {"Maria Souza", "Joao Lima"}
        assert conta["perfil_id"] == pj["id"]
        assert c.post("/api/conta/convites", json={"email": "ana@ex.com"}, headers=JOAO).status_code == 403
        # os dois veem os dois perfis
        ids = {pm["id"], pj["id"]}
        assert {p["id"] for p in c.get("/api/perfis", headers=MARIA).json()} == ids
        assert {p["id"] for p in c.get("/api/perfis", headers=JOAO).json()} == ids
        # anotação leva o autor; filtro por autor
        pub = c.get(f"/api/perfis/{pm['id']}/publicacoes", headers=JOAO).json()["itens"][0]["id"]
        r = c.post(f"/api/perfis/{pm['id']}/publicacoes/{pub}/anotacoes", json={"texto": "Ligar"}, headers=JOAO)
        autor = r.json()["autor"]
        assert autor == {"id": conta["id"], "nome": "Joao Lima"}
        r = c.get(f"/api/perfis/{pm['id']}/publicacoes", params={"autor_id": autor["id"]}, headers=MARIA)
        assert [i["id"] for i in r.json()["itens"]] == [pub]
        # João sai do escritório: volta para uma conta individual vazia
        assert c.delete(f"/api/conta/membros/{conta['id']}", headers=JOAO).status_code == 204
        assert c.get("/api/perfis", headers=JOAO).json() == []
        assert c.get("/api/conta", headers=JOAO).json()["papel"] == "dono"
        # a dona não pode sair
        dona = c.get("/api/conta", headers=MARIA).json()["id"]
        assert c.delete(f"/api/conta/membros/{dona}", headers=MARIA).status_code == 422


def test_convite_envia_email_quando_configurado(app_factory, emails):
    with TestClient(app_factory(smtp_host="smtp.ex", smtp_remetente="robo@ex.com", app_url="https://app.ex")) as c:
        c.get("/api/conta", headers=MARIA)
        r = c.post("/api/conta/convites", json={"email": "ana@ex.com"}, headers=MARIA)
        assert r.json()["email_enviado"] is True
        para, assunto, texto, html, _ = emails[-1]
        assert para == "ana@ex.com" and r.json()["codigo"] in texto and "https://app.ex/#/convite/" in html


def test_vincular_perfil_da_conta(app_factory):
    with TestClient(app_factory()) as c:
        pj = _perfil(c, JOAO, "João Lima", "654321")
        p2 = _perfil(c, MARIA, "Maria Souza", "123456")
        assert c.put("/api/conta", json={"perfil_id": pj["id"]}, headers=MARIA).status_code == 404
        r = c.put("/api/conta", json={"perfil_id": None, "nome": "Dra.  Maria"}, headers=MARIA)
        assert r.json()["perfil_id"] is None and r.json()["nome"] == "Dra. Maria"
        assert c.put("/api/conta", json={"perfil_id": p2["id"]}, headers=MARIA).json()["perfil_id"] == p2["id"]


def test_verificador_cognito_confere_assinatura_publico_e_tipo(monkeypatch):
    import time

    import jwt
    import pytest
    from cryptography.hazmat.primitives.asymmetric import rsa

    from app.auth import TokenInvalido, criar_verificador_cognito

    chave = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    outra = rsa.generate_private_key(public_exponent=65537, key_size=2048)

    class Jwk:
        key = chave.public_key()

    monkeypatch.setattr(jwt.PyJWKClient, "get_signing_key_from_jwt", lambda self, t: Jwk())
    verificar = criar_verificador_cognito("sa-east-1", "sa-east-1_X", "cliente")
    emissor = "https://cognito-idp.sa-east-1.amazonaws.com/sa-east-1_X"
    base = {"sub": "s1", "aud": "cliente", "iss": emissor, "exp": int(time.time()) + 600, "token_use": "id",
            "email": "m@ex.com"}

    def assinar(claims, k=chave):
        return jwt.encode(claims, k, algorithm="RS256")

    assert verificar(assinar(base))["email"] == "m@ex.com"
    for ruim in ({**base, "aud": "outro"}, {**base, "iss": "https://x"}, {**base, "exp": int(time.time()) - 600},
                 {**base, "token_use": "access"}):
        with pytest.raises(TokenInvalido):
            verificar(assinar(ruim))
    with pytest.raises(TokenInvalido):
        verificar(assinar(base, outra))
