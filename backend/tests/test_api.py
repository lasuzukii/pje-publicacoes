from fastapi.testclient import TestClient

from app.config import VERSAO
from tests.conftest import CHAVE


def test_saude_sem_chave(app_factory):
    with TestClient(app_factory()) as c:
        r = c.get("/api/saude")
        assert r.status_code == 200 and r.json()["versao"] == VERSAO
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
    import pathlib
    import tempfile

    import httpx

    from app.main import criar_app
    from app.pje_client import PjeClient
    from app.relogio import Relogio
    from tests.conftest import make_config

    tmp = pathlib.Path(tempfile.mkdtemp())
    cli = PjeClient(base_url="http://x", transport=httpx.MockTransport(lambda r: httpx.Response(429)),
                    dormir=lambda s: None)
    app = criar_app(make_config(tmp), cli, Relogio("America/Sao_Paulo"))
    with TestClient(app, headers={"X-API-Key": CHAVE}) as c:
        r = c.get("/api/busca", params={"nome": "x"})
        assert r.status_code == 503 and r.json()["detail"]["codigo"] == "pje_limite"
        # criar perfil funciona mesmo com o PJe fora
        assert c.post("/api/perfis", json={"nome": "Maria Souza"}).status_code == 201


def test_pastas(client, perfil):
    base = f"/api/perfis/{perfil['id']}"
    r = client.post(f"{base}/pastas", json={"nome": "  Prazos  urgentes ", "cor": "#ff0000"})
    assert r.status_code == 201
    prazos = r.json()
    assert prazos["nome"] == "Prazos urgentes" and prazos["cor"] == "#FF0000" and prazos["total"] == 0
    assert client.post(f"{base}/pastas", json={"nome": "prazos URGENTES"}).status_code == 422
    assert client.post(f"{base}/pastas", json={"nome": "x", "cor": "vermelho"}).status_code == 422
    cliente_x = client.post(f"{base}/pastas", json={"nome": "Cliente X"}).json()

    # coloca em duas pastas -> vira "Salva" (favorita)
    r = client.put(f"{base}/publicacoes/900001/pastas", json={"pastas": [prazos["id"], cliente_x["id"]]})
    assert r.status_code == 200 and r.json()["favorita"] is True
    assert r.json()["pastas"] == sorted([prazos["id"], cliente_x["id"]])
    client.put(f"{base}/publicacoes/900003/pastas", json={"pastas": [cliente_x["id"]]})
    client.patch(f"{base}/publicacoes/900004", json={"favorita": True})  # salva sem pasta

    totais = {p["nome"]: p["total"] for p in client.get(f"{base}/pastas").json()}
    assert totais["Cliente X"] == 2 and totais["Prazos urgentes"] == 1
    assert client.get(f"{base}/publicacoes", params={"pasta_id": cliente_x["id"]}).json()["total"] == 2
    assert [i["id"] for i in client.get(f"{base}/publicacoes", params={"sem_pasta": True}).json()["itens"]] == [900004]
    assert client.get(f"{base}/publicacoes", params={"somente_favoritas": True}).json()["total"] == 3
    # busca por texto dentro da pasta
    assert client.get(f"{base}/publicacoes", params={"pasta_id": cliente_x["id"], "q": "audiencia"}).json()["total"] == 1

    # tira de uma pasta
    r = client.put(f"{base}/publicacoes/900001/pastas", json={"pastas": [prazos["id"]]})
    assert r.json()["pastas"] == [prazos["id"]]
    # deixar de salvar tira de todas as pastas
    r = client.patch(f"{base}/publicacoes/900001", json={"favorita": False})
    assert r.json()["pastas"] == [] and r.json()["favorita"] is False
    # renomear, pasta inexistente, apagar pasta mantém a publicação salva
    assert client.put(f"{base}/pastas/{prazos['id']}", json={"nome": "Cliente X"}).status_code == 422
    assert client.put(f"{base}/pastas/{prazos['id']}", json={"nome": "Prazos"}).json()["nome"] == "Prazos"
    assert client.put(f"{base}/publicacoes/900003/pastas", json={"pastas": [999]}).status_code == 404
    assert client.delete(f"{base}/pastas/{cliente_x['id']}").status_code == 204
    p = client.get(f"{base}/publicacoes/900003").json()
    assert p["pastas"] == [] and p["favorita"] is True


def test_pasta_com_resultado_da_busca_ao_vivo(client, perfil):
    base = f"/api/perfis/{perfil['id']}"
    pasta = client.post(f"{base}/pastas", json={"nome": "Outros"}).json()
    client.get("/api/busca", params={"nome": "pedro", "perfil_id": perfil["id"]})
    r = client.put(f"{base}/publicacoes/900006/pastas", json={"pastas": [pasta["id"]]})
    assert r.status_code == 200 and r.json()["salva"] is True and r.json()["pastas"] == [pasta["id"]]
    r = client.get("/api/busca", params={"nome": "pedro", "perfil_id": perfil["id"]}).json()
    assert r["itens"][0]["pastas"] == [pasta["id"]]


def test_estagiario_no_perfil(client):
    p = client.post("/api/perfis", json={"nome": "Maria Souza"}).json()
    assert (p["estagiario_nome"], p["estagiario_icone"], p["estagiario_cor"]) == ("Pedro", "penteado", "marinho")
    assert "estagiario" not in p
    url = f"/api/perfis/{p['id']}"
    r = client.put(url, json={"nome": "Maria Souza", "estagiario_nome": "  Ana   Clara ", "estagiario_icone": "coque",
                              "estagiario_cor": "terracota"}).json()
    assert (r["estagiario_nome"], r["estagiario_icone"], r["estagiario_cor"]) == ("Ana Clara", "coque", "terracota")
    r = client.put(url, json={"nome": "Maria Souza"}).json()  # ausente mantém
    assert r["estagiario_nome"] == "Ana Clara" and r["estagiario_cor"] == "terracota"
    assert client.put(url, json={"nome": "Maria Souza", "estagiario_nome": ""}).json()["estagiario_nome"] == "Pedro"
    for ruim in ({"estagiario_icone": "moicano"}, {"estagiario_cor": "rosa"}, {"estagiario_nome": "x" * 31}):
        r = client.put(url, json={"nome": "Maria Souza", **ruim})
        assert r.status_code == 422 and r.json()["detail"]["codigo"] == "parametros_invalidos"


def test_migracao_banco_antigo(tmp_path):
    import sqlite3

    from app.db import iniciar_banco

    db = str(tmp_path / "velho.db")
    c = sqlite3.connect(db)
    c.execute("CREATE TABLE perfis (id INTEGER PRIMARY KEY, nome TEXT NOT NULL, oab_numero TEXT NOT NULL DEFAULT '',"
              " oab_uf TEXT NOT NULL DEFAULT '', email TEXT NOT NULL DEFAULT '', receber_email INTEGER NOT NULL DEFAULT 1,"
              " estagiario TEXT NOT NULL DEFAULT 'otavio', criado_em TEXT, ultima_sincronizacao TEXT)")
    c.execute("INSERT INTO perfis (nome, estagiario) VALUES ('Antiga', 'helena')")
    c.execute("INSERT INTO perfis (nome) VALUES ('Antigo')")
    c.commit()
    c.close()
    iniciar_banco(db)
    iniciar_banco(db)  # rodar de novo não quebra
    c = sqlite3.connect(db)
    linhas = c.execute("SELECT estagiario_nome, estagiario_icone, estagiario_cor FROM perfis ORDER BY id").fetchall()
    assert linhas == [("Helena", "chanel", "petroleo"), ("Otávio", "penteado", "marinho")]
    assert "estagiario" not in [r[1] for r in c.execute("PRAGMA table_info(perfis)")]


def test_data_final_estimada_cpc():
    from datetime import date

    from app.services.estagiarios import data_final_estimada, prazo_info

    # disponibilizado qui 10/12/2026 -> publicação sex 11/12 -> conta a partir de seg 14/12
    assert data_final_estimada(date(2026, 12, 10), 5, uteis=True) == date(2026, 12, 18)  # 14..18
    assert data_final_estimada(date(2026, 12, 10), 1, uteis=True) == date(2026, 12, 14)
    # corridos: 14..19/12 = 6 dias, recesso 20/12-20/01 não conta, 21/01..29/01 = 9 dias -> 29/01
    assert data_final_estimada(date(2026, 12, 10), 15, uteis=False) == date(2027, 1, 29)
    # exemplo da revisão: despacho de 11/12 com 15 dias (úteis por padrão) -> 04/02/2027
    assert data_final_estimada(date(2026, 12, 11), 15) == date(2027, 2, 4)
    # carnaval 2027 (8 e 9/02): disponibilizado sex 05/02 -> publicação qua 10/02 -> 11, 12, 15
    assert data_final_estimada(date(2027, 2, 5), 3) == date(2027, 2, 15)
    # feriado nacional no meio (20/11/2026, sexta)
    assert data_final_estimada(date(2026, 11, 16), 5) == date(2026, 11, 25)
    # disponibilizado na sexta -> publicação segunda
    assert data_final_estimada(date(2026, 12, 11), 1, uteis=True) == date(2026, 12, 15)
    a = prazo_info("Designo audiência para 20/01/2027 às 14h.", "2026-12-09")
    assert a == {"tipo": "audiencia", "rotulo": "Audiência: 20/01/2027 às 14h", "data": "2027-01-20", "estimada": False}
    p = prazo_info("Intime-se para manifestação em 15 dias.", "2026-12-10")
    assert p["data"] == "2027-02-03" and p["estimada"] is True and p["rotulo"] == "Prazo: 15 dias"
    c = prazo_info("no prazo de 10 dias corridos.", "2026-11-02")
    assert c["rotulo"] == "Prazo: 10 dias corridos" and c["data"] == "2026-11-13"
    assert prazo_info("audiência em 31/02/2027", "2026-12-10")["data"] is None
    assert prazo_info("Penhora deferida", "2026-12-10") is None


def test_ordenacao(client, perfil):
    url = f"/api/perfis/{perfil['id']}/publicacoes"
    desc = [i["data_disponibilizacao"] for i in client.get(url).json()["itens"]]
    asc = [i["data_disponibilizacao"] for i in client.get(url, params={"ordem": "data_asc"}).json()["itens"]]
    assert asc == sorted(asc) and desc == sorted(desc, reverse=True) and asc == list(reversed(desc))
    r = client.get(url, params={"ordem": "prazo"}).json()
    # hoje = 10/12/2026: só prazos/audiências de hoje em diante, do mais próximo
    datas = [i["prazo"]["data"] for i in r["itens"]]
    assert datas == sorted(datas) and all(d >= "2026-12-10" for d in datas)
    ids = [i["id"] for i in r["itens"]]
    assert 900003 in ids and 900001 in ids  # audiência 20/01/2027 e prazo de 15 dias
    assert 900005 not in ids  # prazo de 5 dias de 28/11 já passou
    assert client.get(url, params={"ordem": "aleatoria"}).status_code == 422
    item = client.get(f"{url}/900003").json()
    assert item["prazo"]["tipo"] == "audiencia" and item["prazo"]["estimada"] is False
    # busca ao vivo também ordena
    r = client.get("/api/busca", params={"oab": "123456", "uf": "SP", "ordem": "prazo"}).json()
    assert [i["prazo"]["data"] for i in r["itens"]] == sorted(i["prazo"]["data"] for i in r["itens"])
    r = client.get("/api/busca", params={"oab": "123456", "uf": "SP", "ordem": "data_asc"}).json()
    assert [i["data_disponibilizacao"] for i in r["itens"]] == sorted(i["data_disponibilizacao"] for i in r["itens"])


def test_migracao_calcula_prazo_de_publicacoes_antigas(tmp_path):
    import sqlite3

    from app.db import VERSAO_PRAZO, iniciar_banco

    db = str(tmp_path / "v.db")
    c = sqlite3.connect(db)
    c.execute("CREATE TABLE publicacoes (id INTEGER PRIMARY KEY, data_disponibilizacao TEXT NOT NULL, texto TEXT NOT NULL"
              " DEFAULT '', criado_em TEXT)")
    c.execute("INSERT INTO publicacoes (id, data_disponibilizacao, texto) VALUES (1, '2026-12-10', 'prazo de 5 dias')")
    c.commit()
    c.close()
    iniciar_banco(db)
    c = sqlite3.connect(db)
    assert c.execute("SELECT prazo_rotulo, prazo_calculado FROM publicacoes").fetchone() == ("Prazo: 5 dias", VERSAO_PRAZO)


def test_anexos(client, perfil):
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    r = client.post(f"{base}/900001/anexos", files={"arquivo": ("foto do despacho.jpg", b"\xff\xd8\xffJPEG", "image/jpeg")})
    assert r.status_code == 201, r.text
    a = r.json()
    assert a["nome"] == "foto do despacho.jpg" and a["tipo"] == "image/jpeg" and a["tamanho"] == 7
    client.post(f"{base}/900001/anexos", files={"arquivo": ("../../peticao.pdf", b"%PDF-1.4", "application/pdf")})
    pub = client.get(f"{base}/900001").json()
    assert [x["nome"] for x in pub["anexos"]] == ["foto do despacho.jpg", "peticao.pdf"]
    assert client.get(base).json()["itens"][-1]["anexos"] is not None
    r = client.get(f"{base}/900001/anexos/{a['id']}")
    assert r.status_code == 200 and r.content == b"\xff\xd8\xffJPEG" and "foto" in r.headers["content-disposition"]
    assert client.post(f"{base}/900001/anexos", files={"arquivo": ("virus.exe", b"MZ", "x")}).status_code == 422
    assert client.post(f"{base}/900001/anexos", files={"arquivo": ("vazio.txt", b"", "text/plain")}).status_code == 422
    grande = b"0" * (10 * 1024 * 1024 + 1)
    r = client.post(f"{base}/900001/anexos", files={"arquivo": ("grande.pdf", grande, "application/pdf")})
    assert r.status_code == 413 and r.json()["detail"]["codigo"] == "arquivo_grande"
    assert client.delete(f"{base}/900001/anexos/{a['id']}").status_code == 204
    assert client.get(f"{base}/900001/anexos/{a['id']}").status_code == 404
    assert len(client.get(f"{base}/900001").json()["anexos"]) == 1
    # anexar em resultado da busca ao vivo guarda no perfil
    client.get("/api/busca", params={"nome": "pedro"})
    r = client.post(f"{base}/900006/anexos", files={"arquivo": ("nota.txt", b"oi", "text/plain")})
    assert r.status_code == 201 and client.get(f"{base}/900006").json()["salva"] is True
    # sem chave não baixa
    from fastapi.testclient import TestClient
    assert TestClient(client.app).get(f"{base}/900001/anexos/1").status_code == 401




def test_categoria_obrigatoria_e_filtro(client, perfil):
    base = f"/api/perfis/{perfil['id']}"
    assert client.get(f"{base}/pastas").json() == []  # perfil novo nasce sem pastas
    itens = client.get(f"{base}/publicacoes", params={"itens_por_pagina": 100}).json()["itens"]
    assert {i["categoria"] for i in itens} == {"intimacao", "citacao"}
    cit = client.get(f"{base}/publicacoes", params={"categoria": "citacao"}).json()["itens"]
    assert cit and all(i["categoria"] == "citacao" for i in cit)
    ambos = client.get(f"{base}/publicacoes", params={"categoria": "citacao,intimacao"}).json()["total"]
    assert ambos == len(itens)
    assert client.get(f"{base}/publicacoes", params={"categoria": "xyz"}).status_code == 422
    vivo = client.get("/api/busca", params={"nome": "Maria", "categoria": "intimacao"}).json()["itens"]
    assert vivo and all(i["categoria"] == "intimacao" for i in vivo)


def test_regra_da_categoria():
    from app.services.estagiarios import categoria

    assert categoria("Intimação") == "intimacao" and categoria("CITAÇÃO") == "citacao"
    assert categoria("Edital") == "edital" and categoria("Lista de Distribuição") == "lista_distribuicao"
    assert categoria("") == "outros" and categoria("Comunicado") == "outros"


def test_migracao_remove_pastas_prontas(client, perfil):
    import sqlite3

    from app.db import iniciar_banco

    db = client.app.state.config.db_path
    base = f"/api/perfis/{perfil['id']}"
    cit = client.post(f"{base}/pastas", json={"nome": "Citação"}).json()
    meu = client.post(f"{base}/pastas", json={"nome": "Cliente X"}).json()
    client.put(f"{base}/publicacoes/900001/pastas", json={"pastas": [cit["id"], meu["id"]]})
    c = sqlite3.connect(db)
    c.execute("ALTER TABLE perfis ADD COLUMN pastas_padrao INTEGER NOT NULL DEFAULT 1")
    c.commit()
    c.close()
    iniciar_banco(db)
    assert [p["nome"] for p in client.get(f"{base}/pastas").json()] == ["Cliente X"]
    pub = client.get(f"{base}/publicacoes/900001").json()
    assert pub["favorita"] and pub["pastas"] == [meu["id"]]


def test_saudacao_primeiro_nome():
    from app.services.estagiarios import primeiro_nome

    assert primeiro_nome("Dra. Maria Souza") == "Maria" and primeiro_nome("") == ""


def test_busca_encontra_anotacao(client, perfil):
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    assert client.get(base, params={"q": "ligar cliente João"}).json()["total"] == 0
    client.patch(f"{base}/900002", json={"nota": "Ligar para o cliente JOAO amanhã"})
    r = client.get(base, params={"q": "ligar cliente joão"}).json()
    assert [i["id"] for i in r["itens"]] == [900002]
    assert client.get(base, params={"q": "ligar inexistente"}).json()["total"] == 0


def test_documento_original(client, perfil, tmp_path):
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    r = client.get(f"{base}/900001/original")
    assert r.status_code == 200 and r.content.startswith(b"%PDF-")
    assert r.headers["content-type"] == "application/pdf" and "publicacao-" in r.headers["content-disposition"]
    assert client.get(f"{base}/900001/original").content == r.content  # do cache
    assert client.get(f"{base}/1/original").status_code == 404


def test_original_indisponivel_sem_hash(client, perfil):
    import sqlite3
    db = client.app.state.config.db_path
    c = sqlite3.connect(db)
    c.execute("UPDATE publicacoes SET hash='' WHERE id=900002")
    c.commit()
    c.close()
    r = client.get(f"/api/perfis/{perfil['id']}/publicacoes/900002/original")
    assert r.status_code == 404 and r.json()["detail"]["codigo"] == "original_indisponivel"


def test_apagar_perfil_apaga_arquivos_dos_anexos(client, perfil):
    from pathlib import Path

    base = f"/api/perfis/{perfil['id']}"
    r = client.post(f"{base}/publicacoes/900001/anexos", files={"arquivo": ("nota.txt", b"oi", "text/plain")})
    assert r.status_code == 201
    pasta = Path(client.app.state.config.anexos_dir) / str(perfil["id"])
    assert any(pasta.iterdir())
    assert client.delete(base).status_code == 204
    assert not pasta.exists()


def test_texto_comum():
    from app.texto import email_valido, sem_acento, so_digitos

    assert sem_acento("Intimação ÉDITAL") == "intimacao edital" and sem_acento(None) == ""
    assert so_digitos("5000725-31.2022.8.21.0111") == "50007253120228210111"
    assert email_valido("a@b.com") and not email_valido("a b@c.com") and not email_valido("a@b")


def test_anotacoes(client, perfil):
    base = f"/api/perfis/{perfil['id']}/publicacoes/900001"
    r = client.post(f"{base}/anotacoes", json={"texto": "  Ligar para o cliente  "})
    assert r.status_code == 201
    a1 = r.json()
    assert a1["texto"] == "Ligar para o cliente" and a1["autor"] is None and a1["editado_em"] is None
    a2 = client.post(f"{base}/anotacoes", json={"texto": "Protocolar petição"}).json()
    an = client.post(f"{base}/anexos", files={"arquivo": ("f.pdf", b"%PDF", "application/pdf")},
                     data={"anotacao_id": str(a2["id"])}).json()
    assert an["anotacao_id"] == a2["id"]
    pub = client.get(base).json()
    assert [a["id"] for a in pub["anotacoes"]] == [a2["id"], a1["id"]]  # mais nova primeiro
    assert pub["anotacoes"][0]["anexos"][0]["id"] == an["id"] and pub["anexos"][0]["id"] == an["id"]
    assert pub["nota"] == "Ligar para o cliente\n\nProtocolar petição"  # compatibilidade
    e = client.patch(f"{base}/anotacoes/{a1['id']}", json={"texto": "Ligar amanhã"}).json()
    assert e["texto"] == "Ligar amanhã" and e["editado_em"]
    lista = f"/api/perfis/{perfil['id']}/publicacoes"
    assert [i["id"] for i in client.get(lista, params={"q": "protocolar"}).json()["itens"]] == [900001]
    assert client.get(lista, params={"autor_id": "u_1"}).json()["total"] == 0
    assert client.delete(f"{base}/anotacoes/{a2['id']}").status_code == 204
    pub = client.get(base).json()
    assert [a["id"] for a in pub["anotacoes"]] == [a1["id"]] and pub["anexos"] == [] and pub["nota"] == "Ligar amanhã"
    assert client.patch(f"{base}/anotacoes/9999", json={"texto": "x"}).status_code == 404
    assert client.post(f"{base}/anexos", files={"arquivo": ("f.pdf", b"%PDF", "application/pdf")},
                       data={"anotacao_id": "9999"}).status_code == 404


def test_migracao_nota_vira_anotacao(client, perfil):
    import sqlite3

    from app.db import iniciar_banco

    db = client.app.state.config.db_path
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    client.patch(f"{base}/900001", json={"nota": "nota antiga"})
    client.post(f"{base}/900001/anexos", files={"arquivo": ("a.pdf", b"%PDF", "application/pdf")})
    client.post(f"{base}/900003/anexos", files={"arquivo": ("b.pdf", b"%PDF", "application/pdf")})
    c = sqlite3.connect(db)
    c.execute("DELETE FROM migracoes")
    c.commit()
    c.close()
    iniciar_banco(db)
    iniciar_banco(db)  # roda uma vez só
    p1 = client.get(f"{base}/900001").json()
    assert [(a["texto"], a["autor"], len(a["anexos"])) for a in p1["anotacoes"]] == [("nota antiga", None, 1)]
    p3 = client.get(f"{base}/900003").json()
    assert [(a["texto"], len(a["anexos"])) for a in p3["anotacoes"]] == [("", 1)]


def test_busca_pelo_nome_da_parte(client, perfil):
    import json

    from app.db import conectar

    base = f"/api/perfis/{perfil['id']}/publicacoes"
    item = client.get(base, params={"itens_por_pagina": 100}).json()["itens"][0]
    # parte com nome que não está no texto da publicação
    conn = conectar(client.app.state.config.db_path)
    conn.execute("UPDATE publicacoes SET destinatarios_json=? WHERE id=?",
                 (json.dumps([{"nome": "CONSTRUTORA ÁGUIA LTDA", "polo": "P"}], ensure_ascii=False), item["id"]))
    conn.commit()
    conn.close()
    r = client.get(base, params={"q": "construtora aguia"}).json()
    assert [i["id"] for i in r["itens"]] == [item["id"]]
