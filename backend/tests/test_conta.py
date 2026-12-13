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
        assert conta["escritorio"]["advogados"][0]["perfil_id"] == pm["id"]
        assert c.post("/api/conta/convites", json={"email": "ana@ex.com"}, headers=JOAO).status_code == 403
        # v1.5: entrar não leva os advogados dele; ele escolhe quais pôr no escritório
        assert {p["id"] for p in c.get("/api/perfis", headers=MARIA).json()} == {pm["id"]}
        r = c.post("/api/conta/escritorio/advogados", json={"perfis": [pj["id"]]}, headers=JOAO)
        assert r.status_code == 200, r.text
        assert {a["perfil_id"] for a in r.json()["escritorio"]["advogados"]} == {pm["id"], pj["id"]}
        assert c.post("/api/conta/escritorio/advogados", json={"perfis": [pm["id"]]}, headers=JOAO).status_code == 404
        # os dois veem os dois perfis; cada um sabe quais são seus
        ids = {pm["id"], pj["id"]}
        assert {p["id"]: p["meu"] for p in c.get("/api/perfis", headers=MARIA).json()} == \
            {pm["id"]: True, pj["id"]: False}
        assert {p["id"] for p in c.get("/api/perfis", headers=JOAO).json()} == ids
        # só quem monitora muda ou exclui o advogado
        assert c.delete(f"/api/perfis/{pm['id']}", headers=JOAO).status_code == 403
        # anotação leva o autor; filtro por autor
        pub = c.get(f"/api/perfis/{pm['id']}/publicacoes", headers=JOAO).json()["itens"][0]["id"]
        r = c.post(f"/api/perfis/{pm['id']}/publicacoes/{pub}/anotacoes", json={"texto": "Ligar"}, headers=JOAO)
        autor = r.json()["autor"]
        assert autor == {"id": conta["id"], "nome": "Joao Lima"}
        r = c.get(f"/api/perfis/{pm['id']}/publicacoes", params={"autor_id": autor["id"]}, headers=MARIA)
        assert [i["id"] for i in r.json()["itens"]] == [pub]
        # João sai do escritório: o advogado dele continua com ele, e sai da lista da Maria
        assert c.delete(f"/api/conta/membros/{conta['id']}", headers=JOAO).status_code == 204
        assert [p["id"] for p in c.get("/api/perfis", headers=JOAO).json()] == [pj["id"]]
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


def _escritorio_maria_joao(c):
    """Maria (dona, com publicações) e João (membro, perfil sem publicações) no mesmo escritório."""
    pm = _perfil(c, MARIA, "Maria Souza", "123456")
    r = c.post("/api/perfis", params={"sincronizar": "false"},
               json={"nome": "João Lima", "oab_numero": "654321", "oab_uf": "SP"}, headers=JOAO)
    pj = r.json()
    codigo = c.post("/api/conta/convites", json={"email": "joao@ex.com"}, headers=MARIA).json()["codigo"]
    c.post("/api/conta/convites/aceitar", json={"codigo": codigo}, headers=JOAO)
    joao = c.post("/api/conta/escritorio/advogados", json={"perfis": [pj["id"]]}, headers=JOAO).json()
    maria = c.get("/api/conta", headers=MARIA).json()
    return pm, pj, maria, joao


def test_pesquisar_no_escritorio_filtra_por_advogado(app_factory):
    with TestClient(app_factory()) as c:
        pm, pj, maria, joao = _escritorio_maria_joao(c)
        base = f"/api/perfis/{pj['id']}/publicacoes"
        assert c.get(base, headers=JOAO).json()["total"] == 0  # o perfil dele continua só dele
        total_maria = c.get(f"/api/perfis/{pm['id']}/publicacoes", headers=MARIA).json()["total"]
        assert total_maria > 0
        todas = c.get(base, params={"escritorio": "true", "itens_por_pagina": 100}, headers=JOAO).json()
        assert todas["total"] == total_maria
        item = todas["itens"][0]
        assert item["perfis_escritorio"] == [pm["id"]] and item["salva"] is False and item["lida"] is False
        assert c.get(base, params={"advogados": str(pj["id"])}, headers=JOAO).json()["total"] == 0
        assert c.get(base, params={"advogados": str(pm["id"])}, headers=JOAO).json()["total"] == total_maria
        # perfil de fora do escritório no filtro não traz nada
        fora = _perfil(c, ANA, "Ana Reis", "777777")
        assert c.get(base, params={"advogados": str(fora["id"])}, headers=JOAO).json()["total"] == 0
        assert c.get(base, params={"advogados": "x"}, headers=JOAO).status_code == 422
        # a publicação da colega abre pelo perfil dele (só leitura das marcas)
        r = c.get(f"{base}/{item['id']}", headers=JOAO)
        assert r.status_code == 200 and r.json()["perfis_escritorio"] == [pm["id"]]
        # a OAB da colega não pode virar a dele
        r = c.put("/api/conta", json={"perfil_id": pm["id"]}, headers=JOAO)
        assert r.status_code == 422


def test_anotacao_com_mencao_vai_para_o_perfil_da_colega_e_notifica(app_factory):
    with TestClient(app_factory()) as c:
        pm, pj, maria, joao = _escritorio_maria_joao(c)
        pub = c.get(f"/api/perfis/{pm['id']}/publicacoes", headers=MARIA).json()["itens"][0]["id"]
        assert c.get("/api/conta", headers=MARIA).json()["notificacoes_nao_lidas"] == 0
        r = c.post(f"/api/perfis/{pj['id']}/publicacoes/{pub}/anotacoes",
                   json={"texto": "@Maria Souza confere o prazo?", "mencoes": [maria["id"], joao["id"], "u_999"]},
                   headers=JOAO)
        assert r.status_code == 201, r.text
        anot = r.json()
        assert anot["perfil_id"] == pm["id"] and anot["autor"]["id"] == joao["id"]
        # não entrou na lista do João; a Maria vê a anotação na publicação dela
        assert c.get(f"/api/perfis/{pj['id']}/publicacoes", headers=JOAO).json()["total"] == 0
        d = c.get(f"/api/perfis/{pm['id']}/publicacoes/{pub}", headers=MARIA).json()
        assert [a["id"] for a in d["anotacoes"]] == [anot["id"]]
        # e o João vê pela publicação aberta do perfil dele
        d = c.get(f"/api/perfis/{pj['id']}/publicacoes/{pub}", headers=JOAO).json()
        assert [a["id"] for a in d["anotacoes"]] == [anot["id"]]
        # busca por texto da anotação no escritório
        r = c.get(f"/api/perfis/{pj['id']}/publicacoes", params={"escritorio": "true", "q": "confere prazo"},
                  headers=JOAO)
        assert [i["id"] for i in r.json()["itens"]] == [pub]
        # notificação só para a Maria (o próprio autor e ids de fora são ignorados)
        assert c.get("/api/conta", headers=JOAO).json()["notificacoes_nao_lidas"] == 0
        n = c.get("/api/conta/notificacoes", headers=MARIA).json()
        assert n["nao_lidas"] == 1 and n["total"] == 1
        aviso = n["itens"][0]
        assert aviso["tipo"] == "mencao" and aviso["autor"]["nome"] == "Joao Lima" and aviso["lida"] is False
        assert aviso["publicacao_id"] == pub and aviso["perfil_id"] == pm["id"] and "confere" in aviso["texto"]
        assert aviso["titulo"]
        # editar mantendo a menção não avisa de novo
        r = c.patch(f"/api/perfis/{pj['id']}/publicacoes/{pub}/anotacoes/{anot['id']}",
                    json={"texto": "@Maria Souza confere o prazo, por favor?", "mencoes": [maria["id"]]},
                    headers=JOAO)
        assert r.status_code == 200 and r.json()["perfil_id"] == pm["id"]
        assert c.get("/api/conta/notificacoes", headers=MARIA).json()["total"] == 1
        # anexo na anotação da colega fica no perfil dela e baixa pelos dois
        r = c.post(f"/api/perfis/{pj['id']}/publicacoes/{pub}/anexos", data={"anotacao_id": str(anot["id"])},
                   files={"arquivo": ("nota.txt", b"oi", "text/plain")}, headers=JOAO)
        assert r.status_code == 201, r.text
        anexo = r.json()
        assert anexo["perfil_id"] == pm["id"]
        assert c.get(f"/api/perfis/{pj['id']}/publicacoes/{pub}/anexos/{anexo['id']}", headers=JOAO).content == b"oi"
        assert c.get(f"/api/perfis/{pm['id']}/publicacoes/{pub}/anexos/{anexo['id']}", headers=MARIA).content == b"oi"
        # marcar como lida
        assert c.post(f"/api/conta/notificacoes/{aviso['id']}/lida", headers=JOAO).status_code == 404
        assert c.post(f"/api/conta/notificacoes/{aviso['id']}/lida", headers=MARIA).status_code == 200
        assert c.get("/api/conta", headers=MARIA).json()["notificacoes_nao_lidas"] == 0
        assert c.post("/api/conta/notificacoes/lidas", headers=MARIA).json() == {"atualizadas": 0}
        # apagar a anotação apaga o aviso
        assert c.delete(f"/api/perfis/{pj['id']}/publicacoes/{pub}/anotacoes/{anot['id']}",
                        headers=JOAO).status_code == 204
        assert c.get("/api/conta/notificacoes", headers=MARIA).json()["total"] == 0


def test_pessoa_em_mais_de_um_escritorio(app_factory):
    with TestClient(app_factory()) as c:
        pm, pj, maria, joao = _escritorio_maria_joao(c)
        esc1 = maria["escritorio"]["id"]
        # a Ana cria o escritório dela (novo, vazio: os advogados dela continuam dela) e põe o dela nele
        pa = _perfil(c, ANA, "Ana Reis", "777777")
        r = c.post("/api/conta/escritorios", json={"nome": "Reis Advocacia"}, headers=ANA)
        assert r.status_code == 200 and r.json()["escritorio"]["tipo"] == "escritorio"
        assert r.json()["escritorio"]["advogados"] == []
        esc2 = r.json()["escritorio"]["id"]
        assert [e["nome"] for e in r.json()["escritorios"]][0] == "Reis Advocacia"
        assert [p["id"] for p in c.get("/api/perfis", headers=ANA).json()] == [pa["id"]]
        c.post("/api/conta/escritorio/advogados", json={"perfis": [pa["id"]]}, headers=ANA)
        # o João entra com o código do escritório (sem convite por e-mail)
        codigo = r.json()["escritorio"]["codigo"]
        assert len(codigo) == 8
        conta = c.post("/api/conta/convites/aceitar", json={"codigo": codigo.lower()}, headers=JOAO).json()
        # o João continua no primeiro e abre o segundo
        assert conta["escritorio"]["id"] == esc2 and conta["papel"] == "membro" and conta["perfil_id"] == pj["id"]
        assert {(e["id"], e["papel"], e["aberto"]) for e in conta["escritorios"] if e["tipo"] == "escritorio"} == {
            (esc1, "membro", False), (esc2, "membro", True)}
        assert {p["id"] for p in c.get("/api/perfis", headers=JOAO).json()} == {pa["id"], pj["id"]}
        assert c.post("/api/conta/convites/aceitar", json={"codigo": codigo}, headers=JOAO).status_code == 422
        # código novo: o antigo deixa de valer
        assert c.post("/api/conta/escritorio/codigo", headers=JOAO).status_code == 403
        novo = c.post("/api/conta/escritorio/codigo", headers=ANA).json()["escritorio"]["codigo"]
        assert novo != codigo
        assert c.post("/api/conta/convites/aceitar", json={"codigo": codigo}, headers=MARIA).status_code == 404
        # o primeiro escritório ainda mostra o João como membro, com a OAB dele
        membros = c.get("/api/conta", headers=MARIA).json()["escritorio"]["membros"]
        assert {m["perfil_id"] for m in membros} == {pm["id"], pj["id"]}
        # trocar de escritório volta a OAB e os perfis de lá
        r = c.put("/api/conta/escritorio-aberto", json={"id": esc1}, headers=JOAO)
        assert r.json()["perfil_id"] == pj["id"]
        assert {p["id"] for p in c.get("/api/perfis", headers=JOAO).json()} == {pm["id"], pj["id"]}
        assert c.put("/api/conta/escritorio-aberto", json={"id": 999}, headers=JOAO).status_code == 404
        # sair do aberto abre o outro, sem perder a lista; o advogado dele sai do escritório que ele deixou
        assert c.delete(f"/api/conta/membros/{joao['id']}", headers=JOAO).status_code == 204
        assert {p["id"] for p in c.get("/api/perfis", headers=MARIA).json()} == {pm["id"]}
        conta = c.get("/api/conta", headers=JOAO).json()
        assert conta["escritorio"]["id"] == esc2
        assert [e["id"] for e in conta["escritorios"] if e["tipo"] == "escritorio"] == [esc2]
        # quem já tem escritório e cria outro ganha um escritório novo, vazio, como dono
        r = c.post("/api/conta/escritorios", json={"nome": "Lima Consultoria"}, headers=JOAO)
        novos = [e for e in r.json()["escritorios"] if e["tipo"] == "escritorio"]
        assert r.json()["papel"] == "dono" and len(novos) == 2
        assert [p["id"] for p in c.get("/api/perfis", headers=JOAO).json()] == [pj["id"]]


def test_nao_monitora_o_mesmo_advogado_duas_vezes(app_factory):
    with TestClient(app_factory()) as c:
        p = _perfil(c, MARIA, "Maria Souza", "123456")
        for corpo in ({"nome": "Outra Pessoa", "oab_numero": "123456", "oab_uf": "sp"},
                      {"nome": "maria  SOUZA", "oab_numero": "", "oab_uf": ""}):
            r = c.post("/api/perfis", json=corpo, headers=MARIA)
            assert r.status_code == 409 and r.json()["detail"]["codigo"] == "perfil_repetido", r.text
        # mesma OAB em outra UF é outro advogado; outra pessoa pode monitorar o mesmo advogado
        assert c.post("/api/perfis", json={"nome": "Carlos Lima", "oab_numero": "123456", "oab_uf": "RJ"},
                      headers=MARIA).status_code == 201
        assert c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP"},
                      headers=JOAO).status_code == 201
        # editar para ficar igual a outro também é recusado
        r = c.put(f"/api/perfis/{p['id']}", json={"nome": "Carlos Lima", "oab_numero": "123456", "oab_uf": "RJ",
                                                   "email": "", "receber_email": False}, headers=MARIA)
        assert r.status_code == 409


def test_criar_escritorio_nao_leva_os_advogados_e_tirar_advogado(app_factory):
    with TestClient(app_factory()) as c:
        pm = _perfil(c, MARIA, "Maria Souza", "123456")
        p2 = _perfil(c, MARIA, "Carlos Lima", "222222")
        conta = c.post("/api/conta/escritorios", json={"nome": "Souza"}, headers=MARIA).json()
        assert conta["escritorio"]["advogados"] == [] and conta["perfil_id"] == pm["id"]
        # os advogados dela continuam dela, com o escritório aberto
        assert {p["id"]: p["meu"] for p in c.get("/api/perfis", headers=MARIA).json()} == {pm["id"]: True,
                                                                                         p2["id"]: True}
        c.post("/api/conta/escritorio/advogados", json={"perfis": [p2["id"]]}, headers=MARIA)
        conta = c.get("/api/conta", headers=MARIA).json()
        assert conta["escritorio"]["advogados"] == [{
            "perfil_id": p2["id"], "nome": "Carlos Lima", "oab_numero": "222222", "oab_uf": "SP",
            "monitorado_por": {"id": conta["id"], "nome": "Maria Souza"}}]
        codigo = conta["escritorio"]["codigo"]
        c.post("/api/conta/convites/aceitar", json={"codigo": codigo}, headers=JOAO)
        # membro não tira advogado de outra pessoa; a dona tira
        assert c.delete(f"/api/conta/escritorio/advogados/{p2['id']}", headers=JOAO).status_code == 403
        assert c.delete(f"/api/conta/escritorio/advogados/{p2['id']}", headers=MARIA).status_code == 204
        assert c.get("/api/conta", headers=MARIA).json()["escritorio"]["advogados"] == []
        assert c.get(f"/api/perfis/{p2['id']}", headers=JOAO).status_code == 404
        assert c.get(f"/api/perfis/{p2['id']}", headers=MARIA).status_code == 200


def test_migracao_da_dono_aos_advogados_e_liga_aos_escritorios(tmp_path):
    from app.db import conectar, fechar_ao_fim, iniciar_banco

    caminho = str(tmp_path / "pje.db")
    iniciar_banco(caminho)
    with fechar_ao_fim(conectar(caminho)) as conn:
        conn.execute("INSERT INTO escritorios (id, nome, tipo, criado_em) VALUES (1,'Esc','escritorio','x'),"
                     " (2,'Ind','individual','x')")
        for pid, esc in ((1, 1), (2, 1), (3, 2), (4, None)):
            conn.execute("INSERT INTO perfis (id, nome, escritorio_id) VALUES (?,?,?)", (pid, f"P{pid}", esc))
        conn.execute("INSERT INTO usuarios (id, sub, escritorio_id, papel, perfil_id, criado_em) VALUES"
                     " (10,'a',1,'dono',1,'x'), (11,'b',1,'membro',2,'x'), (12,'c',2,'dono',NULL,'x')")
        conn.execute("INSERT INTO participacoes (usuario_id, escritorio_id, papel, perfil_id) VALUES"
                     " (10,1,'dono',1), (11,1,'membro',2), (12,2,'dono',NULL)")
        conn.execute("UPDATE perfis SET usuario_id = NULL")
        conn.execute("DELETE FROM escritorio_perfis")
        conn.execute("DELETE FROM migracoes WHERE nome='advogados_da_conta'")
        conn.commit()
    iniciar_banco(caminho)
    with fechar_ao_fim(conectar(caminho)) as conn:
        donos = dict(conn.execute("SELECT id, usuario_id FROM perfis").fetchall())
        assert donos == {1: 10, 2: 11, 3: 12, 4: None}
        assert sorted(tuple(r) for r in conn.execute("SELECT escritorio_id, perfil_id FROM escritorio_perfis")) \
            == [(1, 1), (1, 2)]


def test_anotacoes_e_pesquisa_usam_o_escritorio_aberto(app_factory, monkeypatch):
    from app.contexto import escritorio_aberto
    from app.repositories import publicacoes

    vistos = []
    original = publicacoes.perfis_do_escritorio

    def espiar(conn, perfil_id):
        vistos.append(escritorio_aberto.get())
        return original(conn, perfil_id)

    monkeypatch.setattr(publicacoes, "perfis_do_escritorio", espiar)
    with TestClient(app_factory()) as c:
        pm = _perfil(c, MARIA, "Maria Souza", "123456")
        esc = c.post("/api/conta/escritorios", json={"nome": "Souza"}, headers=MARIA).json()["escritorio"]["id"]
        c.get(f"/api/perfis/{pm['id']}/publicacoes", headers=MARIA)
        c.get(f"/api/perfis/{pm['id']}/publicacoes", headers={"X-API-Key": CHAVE})
    assert set(vistos[: len(vistos) // 2]) == {esc} and set(vistos[len(vistos) // 2 :]) == {None}
