from fastapi.testclient import TestClient

from tests.conftest import CHAVE


def test_saude_sem_chave(app_factory):
    with TestClient(app_factory()) as c:
        r = c.get("/api/saude")
        assert r.status_code == 200 and r.json()["versao"] == "1.0.0"
        r = c.get("/api/saude", params={"verificar_pje": 1})
        assert r.json()["pje"]["alcancavel"] is True


def test_chave_obrigatoria(app_factory):
    with TestClient(app_factory()) as c:
        r = c.get("/api/perfis")
        assert r.status_code == 401 and r.json()["detail"]["codigo"] == "chave_invalida"
        assert c.get("/api/perfis", headers={"X-API-Key": "errada"}).status_code == 401
        assert c.get("/api/perfis", headers={"X-API-Key": CHAVE}).status_code == 200


def test_criar_perfil_sincroniza_e_valida(client):
    r = client.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123.456", "oab_uf": "sp"})
    assert r.status_code == 201
    p = r.json()
    assert p["oab_numero"] == "123456" and p["oab_uf"] == "SP"
    assert p["total"] == 5 and p["nao_lidas"] == 5 and p["ultima_sincronizacao"]
    r = client.post("/api/perfis", json={"nome": "Jo", "oab_numero": "1"})
    assert r.status_code == 422 and r.json()["detail"]["codigo"] == "parametros_invalidos"
    r = client.post("/api/perfis", json={"nome": "José Silva", "oab_numero": "1"})
    assert r.status_code == 422 and "UF" in r.json()["detail"]["mensagem"]
    r = client.post("/api/perfis", json={"nome": "José Silva", "email": "nao-e-email"})
    assert r.status_code == 422


def test_crud_perfil(client, perfil):
    pid = perfil["id"]
    r = client.put(f"/api/perfis/{pid}", json={"nome": "Maria S. Souza", "oab_numero": "123456", "oab_uf": "SP",
                                                "email": "m@ex.com"})
    assert r.json()["email"] == "m@ex.com"
    assert len(client.get("/api/perfis").json()) == 1
    assert client.delete(f"/api/perfis/{pid}").status_code == 204
    assert client.get(f"/api/perfis/{pid}").status_code == 404


def test_sincronizar_nao_duplica(client, perfil):
    r = client.post(f"/api/perfis/{perfil['id']}/sincronizar", params={"dias": 30})
    assert r.json()["encontradas"] == 5 and r.json()["novas"] == 0
    assert client.post(f"/api/perfis/{perfil['id']}/sincronizar", params={"dias": 0}).status_code == 422


def test_busca_historico_texto_data_tribunal(client, perfil):
    url = f"/api/perfis/{perfil['id']}/publicacoes"
    todas = client.get(url).json()
    assert todas["total"] == 5
    datas = [i["data_disponibilizacao"] for i in todas["itens"]]
    assert datas == sorted(datas, reverse=True)
    # palavra sem acento acha texto com acento
    assert {i["id"] for i in client.get(url, params={"q": "urgencia"}).json()["itens"]} == {900001}
    # prefixo
    assert client.get(url, params={"q": "tutel"}).json()["total"] == 1
    # frase exata
    assert client.get(url, params={"q": '"laudo pericial"'}).json()["total"] == 1
    # número do processo com máscara e sem
    assert client.get(url, params={"q": "0001234-56.2026.8.26.0100"}).json()["total"] == 2
    assert client.get(url, params={"q": "00012345620268260100"}).json()["total"] == 2
    # órgão
    assert client.get(url, params={"q": "trabalho"}).json()["total"] == 1
    # período
    r = client.get(url, params={"inicio": "2026-12-09", "fim": "2026-12-10"}).json()
    assert r["total"] == 3
    assert client.get(url, params={"inicio": "2026-12-10", "fim": "2026-12-01"}).status_code == 422
    assert client.get(url, params={"tribunal": "trt2"}).json()["total"] == 1
    # caracteres especiais não quebram
    assert client.get(url, params={"q": 'a"b(c)*:-'}).status_code == 200
    # paginação
    p = client.get(url, params={"itens_por_pagina": 2, "pagina": 3}).json()
    assert len(p["itens"]) == 1 and p["tem_mais"] is False
    assert client.get(url, params={"itens_por_pagina": 2}).json()["tem_mais"] is True


def test_marcas_lida_favorita_nota(client, perfil):
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    r = client.patch(f"{base}/900001", json={"lida": True, "favorita": True, "nota": "prazo 15 dias"})
    assert r.status_code == 200 and r.json()["lida"] and r.json()["favorita"] and r.json()["nota"] == "prazo 15 dias"
    assert client.get(base, params={"somente_favoritas": True}).json()["total"] == 1
    assert client.get(base, params={"somente_nao_lidas": True}).json()["total"] == 4
    assert client.get(f"/api/perfis/{perfil['id']}").json()["nao_lidas"] == 4
    assert client.patch(f"{base}/999", json={"lida": True}).status_code == 404
    r = client.post(f"{base}/marcar-todas-lidas", params={"data": "2026-12-10"})
    assert r.json()["atualizadas"] == 1
    assert client.post(f"{base}/marcar-todas-lidas").json()["atualizadas"] == 3
    assert client.get(f"{base}/900003").json()["lida"] is True


def test_busca_ao_vivo(client, perfil):
    r = client.get("/api/busca", params={"nome": "pedro"})
    assert r.status_code == 200
    itens = r.json()["itens"]
    assert [i["id"] for i in itens] == [900006] and itens[0]["salva"] is False
    # filtro de texto + perfil marca as já salvas
    r = client.get("/api/busca", params={"oab": "123456", "uf": "SP", "texto": "audiencia", "perfil_id": perfil["id"]})
    itens = r.json()["itens"]
    assert [i["id"] for i in itens] == [900003] and itens[0]["salva"] is True
    # por processo com máscara
    r = client.get("/api/busca", params={"processo": "1000987-65.2026.5.02.0003"})
    assert r.json()["total"] == 1
    # por parte
    assert client.get("/api/busca", params={"parte": "empresa xyz"}).json()["total"] == 1
    # só período curto é aceito; longo sem filtro não
    r = client.get("/api/busca", params={"inicio": "2026-12-01", "fim": "2026-12-10"}).json()
    assert r["total"] == 5 and r["itens_por_pagina"] == 5
    # texto sozinho é um filtro aceito pelo PJe
    r = client.get("/api/busca", params={"texto": "penhora"}).json()
    assert [i["id"] for i in r["itens"]] == [900006] and r["itens_por_pagina"] == 100
    r = client.get("/api/busca", params={"inicio": "2026-01-01", "fim": "2026-12-10"})
    assert r.status_code == 422 and "31 dias" in r.json()["detail"]["mensagem"]
    assert client.get("/api/busca", params={"oab": "1"}).status_code == 422
    assert client.get("/api/busca", params={"nome": "x", "inicio": "2026-12-10", "fim": "2026-12-01"}).status_code == 422


def test_salvar_do_resultado_ao_vivo(client, perfil):
    client.get("/api/busca", params={"nome": "pedro"})
    r = client.post(f"/api/perfis/{perfil['id']}/publicacoes/900006/salvar")
    assert r.status_code == 200 and r.json()["salva"] is True
    assert client.get(f"/api/perfis/{perfil['id']}").json()["total"] == 6
    assert client.post(f"/api/perfis/{perfil['id']}/publicacoes/1/salvar").status_code == 404


def test_erros_do_pje_viram_codigos(app_factory):
    import httpx
    from app.pje_client import PjeClient
    from app.main import criar_app
    from tests.conftest import make_config
    from app.relogio import Relogio
    import tempfile, pathlib

    tmp = pathlib.Path(tempfile.mkdtemp())
    cli = PjeClient(base_url="http://x", transport=httpx.MockTransport(lambda r: httpx.Response(429)),
                    dormir=lambda s: None)
    app = criar_app(make_config(tmp), cli, Relogio("America/Sao_Paulo"))
    with TestClient(app, headers={"X-API-Key": CHAVE}) as c:
        r = c.get("/api/busca", params={"nome": "x"})
        assert r.status_code == 503 and r.json()["detail"]["codigo"] == "pje_limite"
        # criar perfil funciona mesmo com o PJe fora
        assert c.post("/api/perfis", json={"nome": "Maria Souza"}).status_code == 201
