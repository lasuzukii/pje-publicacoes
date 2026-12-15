from datetime import datetime

from fastapi.testclient import TestClient

from app.db import conectar
from app.pje_client import FixturesClient
from app.scheduler import Agendador
from app.services import resumo as resumo_srv
from tests.conftest import CHAVE, token


def test_resumo_do_dia(client, perfil):
    r = client.get(f"/api/perfis/{perfil['id']}/resumo").json()
    assert r["data"] == "2026-12-10" and r["total"] == 2 and r["novas"] == 2
    assert [p["id"] for p in r["publicacoes"]] == [900002, 900001]
    r = client.get(f"/api/perfis/{perfil['id']}/resumo", params={"data": "2026-12-09"}).json()
    assert [p["id"] for p in r["publicacoes"]] == [900003]


def test_resumo_inclui_novas_desde_o_anterior(client, perfil, relogio):
    pid = perfil["id"]
    client.get(f"/api/perfis/{pid}/resumo", params={"data": "2026-12-09"})
    # publicação antiga encontrada só depois do resumo anterior (salva pela busca ao vivo)
    relogio.momento = relogio.momento.replace(hour=10)
    client.get("/api/busca", params={"nome": "pedro"})
    client.post(f"/api/perfis/{pid}/publicacoes/900006/salvar")
    r = client.get(f"/api/perfis/{pid}/resumo").json()
    assert {p["id"] for p in r["publicacoes"]} == {900001, 900002, 900006}


def test_ultimas_24h(client, perfil):
    pid = perfil["id"]
    r = client.get(f"/api/perfis/{pid}/resumo", params={"ultimas_24h": True}).json()
    assert r["ultimas_24h"] is True and r["data"] == "2026-12-10" and r["total"] == len(r["publicacoes"])
    datas = {p["id"]: p["data_disponibilizacao"] for p in r["publicacoes"]}
    # ontem (09/12) e hoje (10/12) sempre; as encontradas nas últimas 24h só se forem dos últimos 7 dias
    assert {900001, 900002, 900003} <= set(datas)
    assert all(d >= "2026-12-03" for d in datas.values())
    # com data, continua o resumo daquele dia
    r = client.get(f"/api/perfis/{pid}/resumo", params={"data": "2026-12-09", "ultimas_24h": True}).json()
    assert [p["id"] for p in r["publicacoes"]] == [900003] and "ultimas_24h" not in r


def test_envio_email_e_validacoes(app_factory, emails):
    with TestClient(app_factory(), headers={"X-API-Key": CHAVE}) as c:
        pid = c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP",
                                         "email": "m@ex.com"}).json()["id"]
        r = c.post(f"/api/perfis/{pid}/resumo/enviar")
        assert r.status_code == 422 and "e-mail" in r.json()["detail"]["mensagem"]
    with TestClient(app_factory(smtp_host="smtp.x", smtp_remetente="app@x.com"), headers={"X-API-Key": CHAVE}) as c:
        r = c.post(f"/api/perfis/{pid}/resumo/enviar")
        assert r.status_code == 200 and r.json()["enviado_email_em"]
    para, assunto, texto, html, kw = emails[0]
    assert para == "m@ex.com" and assunto == "Chefe, 2 publicações hoje (1 com prazo ou audiência)"
    assert kw["remetente"] == "Digníssimo Estagiário" and "Respeitosamente, Digníssimo Estagiário" in texto and "Seu " not in texto
    assert kw["imagens"]["foto-estagiario"][:4] == b"\x89PNG" and "cid:foto-estagiario" in html
    assert kw["imagens"]["logo-app"][:4] == b"\x89PNG" and "cid:logo-app" in html  # logo no rodapé
    assert "quinta-feira, 10 de dezembro" in html
    assert "tutela" not in texto.lower() and "tutela" not in html.lower() and "#1E3A6E" in html  # sem trecho
    assert "Prazo: 15 dias · até 03/02/2027 (aprox.)" in texto and "Abrir no site:" in texto


def test_resumo_diario_automatico(tmp_path, relogio, emails):
    from app.main import criar_app
    from tests.conftest import make_config

    cfg = make_config(tmp_path, smtp_host="smtp.x", smtp_remetente="app@x.com")
    env = lambda c, para, a, t, h, **kw: emails.append(para)  # noqa: E731
    app = criar_app(cfg, FixturesClient(), relogio, env)
    with TestClient(app, headers={"X-API-Key": CHAVE}) as c:
        c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP", "email": "m@ex.com"})
        c.post("/api/perfis", json={"nome": "Pedro Oliveira", "oab_numero": "654321", "oab_uf": "RJ",
                                    "email": "p@ex.com", "receber_email": False})
        c.post("/api/perfis", json={"nome": "Sem Email Nenhum"})
    tarefa = lambda conn: resumo_srv.rodar_resumo_diario(conn, cfg, FixturesClient(), relogio, env)  # noqa: E731

    relogio.momento = datetime(2026, 12, 10, 6, 59, tzinfo=relogio.tz)
    ag = Agendador(cfg.db_path, relogio, tarefa)
    assert ag.verificar() is False  # antes da hora
    relogio.momento = datetime(2026, 12, 10, 11, 30, tzinfo=relogio.tz)  # servidor voltou atrasado
    assert ag.verificar() is True
    assert emails == ["m@ex.com"]  # só quem tem e-mail e quer receber
    assert ag.verificar() is False  # não roda duas vezes no dia
    conn = conectar(cfg.db_path)
    assert conn.execute("SELECT COUNT(*) FROM resumos WHERE data='2026-12-10'").fetchone()[0] == 3
    relogio.momento = datetime(2026, 12, 11, 7, 0, tzinfo=relogio.tz)
    assert ag.verificar() is True  # dia seguinte


def test_falha_de_um_perfil_nao_para_os_outros(tmp_path, relogio, emails):
    from app.main import criar_app
    from tests.conftest import make_config

    cfg = make_config(tmp_path)
    with TestClient(criar_app(cfg, FixturesClient(), relogio, None), headers={"X-API-Key": CHAVE}) as c:
        c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP"})
        c.post("/api/perfis", json={"nome": "Pedro Oliveira", "oab_numero": "654321", "oab_uf": "RJ"})

    class Quebrado(FixturesClient):
        def _get(self, params):
            if params.get("numeroOab") == "123456":
                raise RuntimeError("boom")
            return super()._get(params)

    conn = conectar(cfg.db_path)
    res = resumo_srv.rodar_resumo_diario(conn, cfg, Quebrado(), relogio, lambda *a, **k: None)
    assert res[1].startswith("erro") and res[2] == "ok"
    # com erro, o perfil não é marcado como concluído (tenta de novo mais tarde)
    from app import repositories as repo
    assert repo.execucao_perfil_feita(conn, 1, "2026-12-10") is False
    assert repo.execucao_perfil_feita(conn, 2, "2026-12-10") is True


def test_email_teste(app_factory, emails):
    from app.services.email import EmailErro

    with TestClient(app_factory(), headers={"X-API-Key": CHAVE}) as c:
        assert c.post("/api/email/teste", params={"para": "a@b.com"}).status_code == 422
    with TestClient(app_factory(smtp_host="smtp.x", smtp_remetente="app@x.com"), headers={"X-API-Key": CHAVE}) as c:
        assert c.post("/api/email/teste", params={"para": "x"}).status_code == 422
        r = c.post("/api/email/teste", params={"para": "a@b.com"})
        assert r.status_code == 200 and emails[-1][0] == "a@b.com"
        def falha(*a, **k):
            raise EmailErro("senha errada")
        c.app.state.enviador = falha
        r = c.post("/api/email/teste", params={"para": "a@b.com"})
        assert r.status_code == 502 and r.json()["detail"]["codigo"] == "email_falhou"


def test_enviar_email_smtp_real_falha_de_conexao(tmp_path):
    import pytest

    from app.services.email import EmailErro, enviar_email
    from tests.conftest import make_config

    cfg = make_config(tmp_path, smtp_host="127.0.0.1", smtp_port=1, smtp_remetente="a@b.com")
    with pytest.raises(EmailErro):
        enviar_email(cfg, "x@y.com", "a", "b", "<p>c</p>")


def test_limpeza_apaga_so_buscas_nao_salvas(client, perfil):
    from app import repositories as repo
    from app.db import conectar

    client.get("/api/busca", params={"nome": "pedro"})  # 900006 entra só como resultado de busca
    conn = conectar(client.app.state.config.db_path)
    assert repo.limpar_buscas_antigas(conn, "2000-01-01 00:00:00") == 0
    assert repo.limpar_buscas_antigas(conn, "2999-01-01 00:00:00") == 1  # só a 900006
    assert conn.execute("SELECT COUNT(*) FROM publicacoes").fetchone()[0] == 5
    url = f"/api/perfis/{perfil['id']}/publicacoes"
    assert client.get(url, params={"q": "urgencia"}).json()["total"] == 1  # índice intacto


def test_assunto_e_voz_do_estagiario():
    from app.services.resumo import assunto_email, corpo_email

    assert assunto_email(0, 0) == "Chefe, nada novo hoje"
    assert assunto_email(1, 0) == "Chefe, 1 publicação hoje"
    assert assunto_email(3, 2) == "Chefe, 3 publicações hoje (2 com prazo ou audiência)"
    pub = {"tribunal": "TJSP", "tipo_comunicacao": "Intimação", "numero_processo_mascara": "1", "orgao": "Vara",
           "texto": "Designo audiência para 20/01/2027 às 14h.", "link": ""}
    remetente, assunto, texto, html = corpo_email({"nome": "M", "estagiario_nome": "Helena", "estagiario_icone": "chanel", "estagiario_cor": "petroleo"},
                                                  {"data": "2026-12-10", "publicacoes": [pub, {**pub, "texto": "Nada."}]})
    assert remetente == "Digníssima Estagiária" and "Digníssima Estagiária" in html and "Sua Dign" not in html and "Helena" not in html and assunto == "Chefe, 2 publicações hoje (1 com prazo ou audiência)"
    assert "Audiência: 20/01/2027 às 14h" in texto and "Designo" not in texto and "#0F6670" in html and "#FFF4DC" in html
    remetente, assunto, _, _ = corpo_email({"nome": "M", "estagiario_icone": "x"}, {"data": "2026-12-10", "publicacoes": []})
    assert remetente == "Digníssimo Estagiário" and assunto == "Chefe, nada novo hoje"


def test_todas_as_fotos_existem():
    from app.services.estagiarios import CORES, ICONES, Estagiario

    for icone in ICONES:
        for cor in CORES:
            foto = Estagiario("X", icone, cor).foto_png()
            assert foto and foto[:4] == b"\x89PNG", (icone, cor)


def test_destaques():
    from app.services.estagiarios import destaque

    assert destaque("Designo AUDIÊNCIA de conciliação para 20/01/2027 às 14h. Prazo de 5 dias.") == (
        "audiencia", "Audiência: 20/01/2027 às 14h")
    assert destaque("no prazo de 5 (cinco) dias úteis") == ("prazo", "Prazo: 5 dias úteis")
    assert destaque("prazo de quinze dias") == ("prazo", "Prazo: 15 dias")
    assert destaque("em 2026 dias") is None and destaque("Penhora deferida") is None


def test_mensagem_mime_com_foto_inline(tmp_path, monkeypatch):
    import smtplib

    from app.services import email as email_mod
    from tests.conftest import make_config

    enviadas = []

    class SMTPFalso:
        def __init__(self, *a, **k): pass
        def __enter__(self): return self
        def __exit__(self, *a): pass
        def starttls(self): pass
        def login(self, u, s): pass
        def send_message(self, msg): enviadas.append(msg)

    monkeypatch.setattr(smtplib, "SMTP", SMTPFalso)
    cfg = make_config(tmp_path, smtp_host="smtp.x", smtp_remetente="app@x.com")
    email_mod.enviar_email(cfg, "a@b.com", "Chefe", "texto", "<img src='cid:foto-estagiario'>",
                           remetente="Beatriz, sua estagiária", imagens={"foto-estagiario": b"\x89PNGxx"})
    msg = enviadas[0]
    assert "Beatriz, sua estagi" in str(msg["From"]) or "=?utf-8?" in str(msg["From"])
    partes = [p.get_content_type() for p in msg.walk()]
    assert "image/png" in partes and "text/html" in partes and "text/plain" in partes
    imagem = next(p for p in msg.walk() if p.get_content_type() == "image/png")
    assert imagem["Content-ID"] == "<foto-estagiario>"


def test_horario_por_perfil_e_tudo_desde_o_ultimo_email(tmp_path, relogio, emails):
    from app import repositories as repo
    from app.main import criar_app
    from tests.conftest import make_config

    cfg = make_config(tmp_path, smtp_host="smtp.x", smtp_remetente="app@x.com")
    relogio.momento = datetime(2026, 12, 10, 5, 0, tzinfo=relogio.tz)  # perfis criados antes dos horários
    env = lambda c, para, a, t, h, **kw: emails.append((para, a))  # noqa: E731
    app = criar_app(cfg, FixturesClient(), relogio, env)
    with TestClient(app, headers={"X-API-Key": CHAVE}) as c:
        pid = c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP",
                                          "email": "m@ex.com", "resumo_hora": "08:30"}).json()["id"]
        c.post("/api/perfis", json={"nome": "Pedro Oliveira", "oab_numero": "654321", "oab_uf": "RJ",
                                    "email": "p@ex.com", "resumo_hora": "06:00"})
        assert c.get(f"/api/perfis/{pid}").json()["resumo_hora"] == "08:30"
        assert c.put(f"/api/perfis/{pid}", json={"nome": "Maria Souza", "resumo_hora": "25:00"}).status_code == 422
    tarefa = lambda conn: resumo_srv.rodar_resumo_diario(conn, cfg, FixturesClient(), relogio, env)  # noqa: E731
    ag = Agendador(cfg.db_path, relogio, tarefa)
    relogio.momento = datetime(2026, 12, 10, 7, 0, tzinfo=relogio.tz)
    assert ag.verificar() is True and [e[0] for e in emails] == ["p@ex.com"]  # só quem é às 06:00
    relogio.momento = datetime(2026, 12, 10, 8, 29, tzinfo=relogio.tz)
    assert ag.verificar() is False
    relogio.momento = datetime(2026, 12, 10, 8, 30, tzinfo=relogio.tz)
    assert ag.verificar() is True and emails[-1][0] == "m@ex.com"
    conn = conectar(cfg.db_path)
    assert repo.obter_perfil(conn, pid)["ultimo_email_em"].startswith("2026-12-10T08:30")
    # no dia seguinte entra só o que foi encontrado depois do último e-mail (+ as do dia)
    relogio.momento = datetime(2026, 12, 11, 8, 30, tzinfo=relogio.tz)
    assert ag.verificar() is True
    assert ("m@ex.com", "Chefe, nada novo hoje") in emails[-2:]
    assert ("p@ex.com", "Chefe, nada novo hoje") in emails[-2:]


def test_encaminhar_publicacao(app_factory, emails):
    with TestClient(app_factory(), headers={"X-API-Key": CHAVE}) as c:
        pid = c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP"}).json()["id"]
        r = c.post(f"/api/perfis/{pid}/publicacoes/900001/encaminhar", json={"para": ["a@b.com"]})
        assert r.status_code == 422  # e-mail não configurado
    with TestClient(app_factory(smtp_host="smtp.x", smtp_remetente="app@x.com"), headers={"X-API-Key": CHAVE}) as c:
        base = f"/api/perfis/{pid}/publicacoes/900001"
        c.put(f"/api/perfis/{pid}", json={"nome": "Maria Souza", "email": "maria@ex.com", "estagiario_nome": "Bia",
                                         "estagiario_icone": "coque"})
        c.patch(base, json={"nota": "nota interna"})
        c.post(f"{base}/anexos", files={"arquivo": ("doc.pdf", b"%PDF", "application/pdf")})
        r = c.post(f"{base}/encaminhar", json={"para": "cliente@x.com; socio@y.com", "mensagem": "Veja o prazo."})
        assert r.status_code == 200 and r.json() == {"enviado": True, "para": ["cliente@x.com", "socio@y.com"], "anexos": 1}
        para, assunto, texto, html, kw = emails[-1]
        assert para == "socio@y.com" and assunto.startswith("Publicação do processo 0001234-56.2026.8.26.0100 (TJSP")
        assert kw["remetente"] == "Digníssima Estagiária, assistente virtual de Maria Souza" and kw["responder_para"] == "maria@ex.com"
        assert kw["anexos"][0][0] == "doc.pdf" and "Veja o prazo." in texto and "Prazo: 15 dias" in texto
        assert "nota interna" not in texto and texto.startswith("Olá! Sou a Digníssima Estagiária, assistente virtual de Maria Souza")
        assert "Bia" not in texto
        assert pub_texto_ausente(texto, html)
        r = c.post(f"{base}/encaminhar", json={"para": ["x@y.com"], "incluir_nota": True, "incluir_anexos": False})
        assert "nota interna" in emails[-1][2] and emails[-1][4]["anexos"] == []
        assert c.post(f"{base}/encaminhar", json={"para": ["nao-email"]}).status_code == 422
        assert c.post(f"{base}/encaminhar", json={"para": []}).status_code == 422
        assert c.post(f"/api/perfis/{pid}/publicacoes/1/encaminhar", json={"para": ["a@b.com"]}).status_code == 404


def test_saudacao_sem_bom_dia():
    from app.services.resumo import corpo_email

    _, _, texto, html = corpo_email({"nome": "Dr. Otávio Lima"}, {"data": "2026-12-10", "publicacoes": []})
    assert texto.startswith("Chefe, conferi") and "Bom dia" not in texto and "Bom dia" not in html


def pub_texto_ausente(texto: str, html: str) -> bool:
    """O encaminhamento leva só o cabeçalho, sem o corpo da publicação."""
    trecho = "Defiro a tutela"
    return trecho not in texto and trecho not in html


def test_email_com_botao_abrir_no_app():
    from app.services.resumo import corpo_email

    pub = {"id": 900001, "tribunal": "TJSP", "tipo_comunicacao": "Citação", "numero_processo_mascara": "1",
           "orgao": "Vara", "classe": "Procedimento Comum Cível", "texto": "Cite-se.", "link": "https://pje/x",
           "data_disponibilizacao": "2026-12-10"}
    _, _, texto, html = corpo_email({"nome": "M"}, {"data": "2026-12-10", "publicacoes": [pub]}, "http://1.2.3.4/")
    assert "Citação · TJSP · Processo 1" in texto and "Classe: Procedimento Comum Cível" in texto
    assert "Abrir no app: http://1.2.3.4/#/publicacao/900001" in texto and ">Abrir no app</a>" in html
    _, _, texto, _ = corpo_email({"nome": "M"}, {"data": "2026-12-10", "publicacoes": [pub]})
    assert "Abrir no app" not in texto


def test_saudacao_doutora_e_contagem_de_salvas(client, perfil):
    from app.services.resumo import corpo_email

    _, _, texto, _ = corpo_email({"nome": "Maria Souza", "tratamento": "doutora"}, {"data": "2026-12-10", "publicacoes": []})
    assert texto.startswith("Chefe,") and "doutor" not in texto
    base = f"/api/perfis/{perfil['id']}"
    assert perfil["tratamento"] == "doutor" and perfil["salvas"] == 0 and perfil["total"] > 0
    r = client.put(base, json={"nome": perfil["nome"], "tratamento": "doutora"}).json()
    assert r["tratamento"] == "doutora" and r["estagiario_nome"] == perfil["estagiario_nome"]
    assert client.put(base, json={"nome": perfil["nome"]}).json()["tratamento"] == "doutora"  # ausente = mantém
    assert client.put(base, json={"nome": perfil["nome"], "tratamento": "dr"}).status_code == 422
    client.patch(f"{base}/publicacoes/900001", json={"favorita": True})
    assert client.get(base).json()["salvas"] == 1


def test_conta_com_varios_advogados_recebe_um_email_so(tmp_path, relogio):
    from app.main import criar_app
    from tests.conftest import make_config, token, verificador_teste

    enviados = []
    cfg = make_config(tmp_path, smtp_host="smtp.x", smtp_remetente="app@x.com")
    env = lambda c, para, a, t, h, **kw: enviados.append((para, t, h))  # noqa: E731
    app = criar_app(cfg, FixturesClient(), relogio, env, verificador=verificador_teste)
    with TestClient(app, headers=token("s1", "ana@ex.com", "Ana")) as c:
        assert c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP",
                                           "email": "ana@ex.com"}).status_code == 201
        assert c.post("/api/perfis", json={"nome": "Pedro Oliveira", "oab_numero": "654321", "oab_uf": "RJ",
                                           "email": "ana@ex.com", "resumo_hora": "09:00"}).status_code == 201
    relogio.momento = datetime(2026, 12, 10, 7, 0, tzinfo=relogio.tz)
    conn = conectar(cfg.db_path)
    res = resumo_srv.rodar_resumo_diario(conn, cfg, FixturesClient(), relogio, env)
    assert len(res) == 2 and len(enviados) == 1  # os dois no horário do primeiro, num e-mail só
    _, texto, html = enviados[0]
    assert "Maria Souza" in texto and "Pedro Oliveira" in texto and "24 horas antes deste aviso" in texto
    assert "Pedro Oliveira" in html
    assert resumo_srv.rodar_resumo_diario(conn, cfg, FixturesClient(), relogio, env) == {}


def test_data_final_do_prazo_editavel(client, perfil):
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    itens = client.get(base, params={"itens_por_pagina": 100}).json()["itens"]
    pub = next(i for i in itens if i["prazo"] and i["prazo"]["tipo"] == "prazo")
    calculada = pub["prazo"]["data"]
    r = client.patch(f"{base}/{pub['id']}", json={"prazo_data": "2030-01-07"})
    assert r.status_code == 200
    pr = r.json()["prazo"]
    assert pr["data"] == "2030-01-07" and pr["editada"] and not pr["estimada"]
    assert pr["data_calculada"] == calculada and pr["rotulo"] == pub["prazo"]["rotulo"]
    # outras marcas não mexem na data
    assert client.patch(f"{base}/{pub['id']}", json={"lida": True}).json()["prazo"]["data"] == "2030-01-07"
    assert client.patch(f"{base}/{pub['id']}", json={"prazo_data": "x"}).status_code == 422
    r = client.patch(f"{base}/{pub['id']}", json={"prazo_data": None})
    assert r.json()["prazo"]["data"] == calculada and r.json()["prazo"]["editada"] is False


def test_confirmar_prazo_e_desfazer(client, perfil):
    base = f"/api/perfis/{perfil['id']}/publicacoes"
    itens = client.get(base, params={"itens_por_pagina": 100}).json()["itens"]
    pub = next(i for i in itens if i["prazo"] and i["prazo"]["tipo"] == "prazo")
    assert pub["prazo"]["confirmado"] is False and pub["prazo"]["definido_por"] is None
    pr = client.patch(f"{base}/{pub['id']}", json={"prazo_confirmado": True}).json()["prazo"]
    assert pr["confirmado"] and pr["confirmado_em"] and not pr["editada"]
    # aparece também na lista
    itens = client.get(base, params={"itens_por_pagina": 100}).json()["itens"]
    assert next(i for i in itens if i["id"] == pub["id"])["prazo"]["confirmado"] is True
    # mudar a data tira a confirmação; confirmar junto com a data nova vale para ela
    pr = client.patch(f"{base}/{pub['id']}", json={"prazo_data": "2030-01-07"}).json()["prazo"]
    assert pr["editada"] and pr["confirmado"] is False
    pr = client.patch(f"{base}/{pub['id']}", json={"prazo_data": "2030-01-08", "prazo_confirmado": True}).json()["prazo"]
    assert pr["data"] == "2030-01-08" and pr["confirmado"]
    # desfazer
    pr = client.patch(f"{base}/{pub['id']}", json={"prazo_confirmado": False}).json()["prazo"]
    assert pr["confirmado"] is False and pr["confirmado_por"] is None and pr["data"] == "2030-01-08"


def test_prazo_definido_e_confirmado_mostra_quem(app_factory):
    with TestClient(app_factory(), headers=token("s1", "ana@ex.com", "Ana Lima")) as c:
        perfil = c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP"}).json()
        base = f"/api/perfis/{perfil['id']}/publicacoes"
        itens = c.get(base, params={"itens_por_pagina": 100}).json()["itens"]
        pub = next(i for i in itens if i["prazo"] and i["prazo"]["tipo"] == "prazo")
        pr = c.patch(f"{base}/{pub['id']}", json={"prazo_data": "2030-01-07", "prazo_confirmado": True}).json()["prazo"]
        assert pr["definido_por"]["nome"] == "Ana Lima" and pr["definido_por"]["id"].startswith("u_")
        assert pr["confirmado_por"] == pr["definido_por"]
        pr = c.patch(f"{base}/{pub['id']}", json={"prazo_data": None}).json()["prazo"]
        assert pr["definido_por"] is None and pr["confirmado"] is False


def test_atualizar_le_desde_o_ultimo_aviso(client, perfil, relogio):
    pid = perfil["id"]
    # sem e-mail: o último aviso é o último horário do resumo que já passou (hoje, 07:00)
    r = client.post(f"/api/perfis/{pid}/sincronizar", params={"desde_aviso": True}).json()
    assert r["desde_aviso"] == "2026-12-10T07:00:00-03:00"
    assert r["inicio"] == "2026-12-09" and r["fim"] == "2026-12-10"  # desde a véspera do aviso: sem buraco
    assert r["atualizado_em"] == "2026-12-10T09:00:00-03:00"
    # antes do horário de hoje, com o e-mail de ontem enviado às 07:05: lê desde ele
    with conectar(client.app.state.config.db_path) as conn:
        conn.execute("UPDATE perfis SET ultimo_email_em=? WHERE id=?", ("2026-12-09T07:05:00-03:00", pid))
        conn.commit()
    relogio.momento = datetime(2026, 12, 10, 6, 30, tzinfo=relogio.tz)
    r = client.post(f"/api/perfis/{pid}/sincronizar", params={"desde_aviso": True}).json()
    assert r["desde_aviso"] == "2026-12-09T07:05:00-03:00" and r["inicio"] == "2026-12-08"
    res = client.get(f"/api/perfis/{pid}/resumo", params={"ultimas_24h": True}).json()
    assert res["atualizado_em"] == "2026-12-10T06:30:00-03:00"
    assert res["ultimo_aviso"] == "2026-12-09T07:05:00-03:00"


def test_novidades_vao_ate_o_ultimo_aviso(client, perfil, relogio):
    """Mais de 24 horas desde o aviso: o que foi encontrado logo depois dele continua em Novidades."""
    pid = perfil["id"]
    with conectar(client.app.state.config.db_path) as conn:
        conn.execute("UPDATE perfis SET ultimo_email_em=?, resumo_hora='07:00' WHERE id=?",
                     ("2026-12-09T07:00:00-03:00", pid))
        conn.execute("UPDATE perfil_publicacao SET encontrada_em=? WHERE perfil_id=? AND publicacao_id=900003",
                     ("2026-12-09T07:30:00-03:00", pid))
        conn.execute("UPDATE publicacoes SET data_disponibilizacao='2026-12-07' WHERE id=900003")
        conn.commit()
    relogio.momento = datetime(2026, 12, 10, 8, 0, tzinfo=relogio.tz)  # o aviso de hoje (07:00) não saiu ainda
    ids = [p["id"] for p in client.get(f"/api/perfis/{pid}/resumo", params={"ultimas_24h": True}).json()["publicacoes"]]
    assert 900003 in ids


def test_limpeza_diaria_guarda_60_dias(client, perfil):
    from datetime import datetime

    from app.db import conectar
    from app.relogio import RelogioFixo
    from app.services.resumo import DIAS_GUARDAR, limpeza_diaria

    assert DIAS_GUARDAR == 60
    client.get("/api/busca", params={"nome": "pedro"})  # 900006 entra só como resultado de busca
    conn = conectar(client.app.state.config.db_path)
    conn.execute("UPDATE publicacoes SET criado_em='2026-10-01 12:00:00'")
    conn.commit()
    total = conn.execute("SELECT COUNT(*) FROM publicacoes").fetchone()[0]
    limpeza_diaria(conn, RelogioFixo("America/Sao_Paulo", datetime(2026, 11, 29, 12, 0)))  # 59 dias: fica
    assert conn.execute("SELECT COUNT(*) FROM publicacoes").fetchone()[0] == total
    limpeza_diaria(conn, RelogioFixo("America/Sao_Paulo", datetime(2026, 12, 1, 12, 0)))  # 61 dias: sai
    assert conn.execute("SELECT COUNT(*) FROM publicacoes").fetchone()[0] == total - 1  # só a 900006


def test_limpeza_diaria_apaga_do_advogado_so_o_que_nao_foi_salvo(client, perfil):
    from datetime import datetime

    from app.db import conectar
    from app.relogio import RelogioFixo
    from app.services.resumo import limpeza_diaria

    pid = perfil["id"]
    conn = conectar(client.app.state.config.db_path)
    ids = sorted(r[0] for r in conn.execute("SELECT publicacao_id FROM perfil_publicacao WHERE perfil_id=?", (pid,)))
    assert ids == [900001, 900002, 900003, 900004, 900005]
    conn.execute("UPDATE perfil_publicacao SET favorita=1 WHERE publicacao_id=900001")  # em Salvas
    conn.execute("UPDATE perfil_publicacao SET nota='ver prazo' WHERE publicacao_id=900002")  # tem nota
    conn.commit()
    assert client.post(f"/api/perfis/{pid}/publicacoes/900003/anotacoes", json={"texto": "ligar"}).status_code == 201

    # 59 dias depois da mais antiga (28/11): nada sai.
    limpeza_diaria(conn, RelogioFixo("America/Sao_Paulo", datetime(2027, 1, 26, 12, 0)))
    assert client.get(f"/api/perfis/{pid}/publicacoes").json()["total"] == 5
    # Bem depois: saem só a 900004 e a 900005, que ninguém guardou.
    limpeza_diaria(conn, RelogioFixo("America/Sao_Paulo", datetime(2027, 6, 1, 12, 0)))
    itens = client.get(f"/api/perfis/{pid}/publicacoes").json()["itens"]
    assert sorted(p["id"] for p in itens) == [900001, 900002, 900003]
    assert conn.execute("SELECT COUNT(*) FROM publicacoes WHERE id IN (900004, 900005)").fetchone()[0] == 0
    assert client.get(f"/api/perfis/{pid}/publicacoes", params={"q": "urgencia"}).status_code == 200  # índice intacto


def test_enviar_novidades_so_desde_o_ultimo_aviso(app_factory, emails, relogio):
    """Botão da tela de novidades: manda só o que chegou desde o último aviso diário, não os 30 dias."""
    with TestClient(app_factory(smtp_host="smtp.x", smtp_remetente="app@x.com"), headers={"X-API-Key": CHAVE}) as c:
        pid = c.post("/api/perfis", json={"nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP",
                                         "email": "m@ex.com"}).json()["id"]
        db = c.app.state.config.db_path
        with conectar(db) as conn:  # o aviso de hoje saiu às 07:00 e já trazia tudo menos a 900002
            conn.execute("UPDATE perfis SET ultimo_email_em=? WHERE id=?", ("2026-12-10T07:00:00-03:00", pid))
            conn.execute("UPDATE perfil_publicacao SET encontrada_em=? WHERE perfil_id=?",
                         ("2026-12-10T06:00:00-03:00", pid))
            conn.execute("UPDATE perfil_publicacao SET encontrada_em=? WHERE perfil_id=? AND publicacao_id=900002",
                         ("2026-12-10T08:30:00-03:00", pid))
            conn.commit()
        r = c.post(f"/api/perfis/{pid}/resumo/enviar", params={"desde_aviso": True})
        assert r.status_code == 200, r.text
        j = r.json()
        assert [p["id"] for p in j["publicacoes"]] == [900002] and j["enviado_email_em"]
        para, assunto, texto, html, _ = emails[-1]
        assert para == "m@ex.com" and assunto.startswith("Chefe, 1 publicação desde o último resumo")
        assert "desde o último resumo (10/12 às 07:00)" in texto
        # cópia avulsa: não mexe no aviso diário
        with conectar(db) as conn:
            assert conn.execute("SELECT ultimo_email_em FROM perfis WHERE id=?", (pid,)).fetchone()[0] \
                == "2026-12-10T07:00:00-03:00"
