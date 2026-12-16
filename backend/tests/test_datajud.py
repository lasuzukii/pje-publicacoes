"""DataJud: número → tribunal, montagem da ficha, cache e falhas."""
from __future__ import annotations

import threading
from datetime import timedelta

import httpx
import pytest
from fastapi.testclient import TestClient

from app.datajud_client import DatajudClient, DatajudErro, FixturesDatajud, alias_do_tribunal, montar_processo
from app.main import criar_app
from app.pje_client import FixturesClient

from .conftest import CHAVE, make_config, verificador_teste


@pytest.mark.parametrize("numero,alias", [
    ("0001234-56.2026.8.26.0100", "tjsp"),
    ("0001234-56.2026.8.07.0001", "tjdft"),
    ("0000832-35.2018.4.01.3202", "trf1"),
    ("1000987-65.2026.5.02.0003", "trt2"),
    ("1000987-65.2026.5.00.0003", "tst"),
    ("0600001-00.2026.6.26.0001", "tre-sp"),
    ("0001234-56.2026.9.26.0001", "tjmsp"),
    ("0001234-56.2026.1.00.0000", None),
    ("123", None),
])
def test_alias_do_tribunal(numero, alias):
    assert alias_do_tribunal(numero) == alias


def test_montar_processo_junta_graus():
    regs = FixturesDatajud().consultar("00012345620268260100")
    p = montar_processo("0001234-56.2026.8.26.0100", regs)
    assert p["data_ajuizamento"] == "2026-02-03"  # a mais antiga: distribuição original
    assert p["grau"] == "G2" and p["grau_descricao"] == "2º grau"  # onde está agora
    assert p["classe"] == "Apelação Cível"
    assert p["orgao_julgador"] == "5ª Câmara de Direito Privado"
    assert p["assuntos"] == ["Indenização por Dano Moral", "Indenização por Dano Material"]
    assert p["sistema"] == "SAJ" and p["sigiloso"] is False and p["sigilo_descricao"] == "Público"
    assert [i["grau"] for i in p["instancias"]] == ["G2", "G1"]
    assert p["movimentos"][0]["descricao"] == "Conclusão (para julgamento)"
    assert p["movimentos"][0]["data_hora"] == "2026-11-30T14:00:00-03:00"  # horário de Brasília
    assert p["total_movimentos"] == 4


def _resposta_datajud(status=200, hits=None):
    return httpx.Response(status, json={"hits": {"total": {"value": len(hits or [])}, "hits": [
        {"_source": h} for h in (hits or [])]}})


def test_cliente_monta_consulta_e_renova_chave():
    pedidos = []
    reg = FixturesDatajud().consultar("00008323520184013202")[0]

    def tratar(req: httpx.Request):
        pedidos.append(req)
        if req.url.host == "datajud-wiki.cnj.jus.br":
            return httpx.Response(200, text="APIKey atual: Authorization: APIKey Q2hhdmVOb3ZhRGVUZXN0ZTEyMzQ1Ng==")
        if req.headers["Authorization"] != "APIKey Q2hhdmVOb3ZhRGVUZXN0ZTEyMzQ1Ng==":
            return httpx.Response(401, json={"error": "unauthorized"})
        return _resposta_datajud(hits=[reg])

    c = DatajudClient(base_url="https://dj.teste", chave="velha", transport=httpx.MockTransport(tratar))
    regs = c.consultar("0000832-35.2018.4.01.3202")
    assert regs[0]["grau"] == "JE"
    assert str(pedidos[0].url) == "https://dj.teste/api_publica_trf1/_search"
    assert b'"numeroProcesso":"00008323520184013202"' in pedidos[0].content.replace(b" ", b"")
    assert c.chave == "Q2hhdmVOb3ZhRGVUZXN0ZTEyMzQ1Ng=="


def test_cliente_erros():
    c = DatajudClient(base_url="https://dj.teste", transport=httpx.MockTransport(lambda r: httpx.Response(504)))
    with pytest.raises(DatajudErro):
        c.consultar("0000832-35.2018.4.01.3202")

    def lento(r):
        raise httpx.ReadTimeout("lento", request=r)

    c = DatajudClient(base_url="https://dj.teste", transport=httpx.MockTransport(lento))
    with pytest.raises(DatajudErro, match="demorou"):
        c.consultar("0000832-35.2018.4.01.3202")
    c = DatajudClient(base_url="https://dj.teste", transport=httpx.MockTransport(lambda r: httpx.Response(404)))
    assert c.consultar("0000832-35.2018.4.01.3202") == []


def test_rota_datajud(client):
    r = client.get("/api/processos/0001234-56.2026.8.26.0100/datajud")
    assert r.status_code == 200, r.text
    j = r.json()
    assert j["situacao"] == "ok" and j["mensagem"] == ""
    assert j["numero_processo"] == "00012345620268260100"
    assert j["data_ajuizamento"] == "2026-02-03" and j["classe"] == "Apelação Cível"
    assert j["consultado_em"] == "2026-12-10T09:00:00-03:00"

    sig = client.get("/api/processos/00045678920268260002/datajud").json()
    assert sig["sigiloso"] is True and sig["nivel_sigilo"] == 1
    assert sig["sigilo_descricao"] == "Segredo de justiça (nível 1)"

    nao = client.get("/api/processos/0007777-11.2026.8.26.0100/datajud").json()
    assert nao["situacao"] == "nao_encontrado" and nao["assuntos"] == [] and nao["data_ajuizamento"] is None

    fora = client.get("/api/processos/0009999-99.2026.8.26.9999/datajud").json()
    assert fora["situacao"] == "indisponivel" and fora["movimentos"] == []

    stf = client.get("/api/processos/0001234-56.2026.1.00.0000/datajud").json()
    assert stf["situacao"] == "nao_encontrado" and "tribunal" in stf["mensagem"]

    assert client.get("/api/processos/123/datajud").status_code == 422
    assert client.get("/api/processos/0001234-56.2026.8.26.0100/datajud",
                      headers={"X-API-Key": "errada"}).status_code == 401


class _Contador(FixturesDatajud):
    def __init__(self):
        super().__init__()
        self.chamadas = 0
        self.falhar = False
        self.liberar = threading.Event()
        self.liberar.set()

    def consultar(self, numero):
        self.chamadas += 1
        self.liberar.wait(5)
        if self.falhar:
            raise DatajudErro("fora do ar")
        return super().consultar(numero)


@pytest.fixture
def dj_app(tmp_path, relogio):
    dj = _Contador()
    app = criar_app(make_config(tmp_path), FixturesClient(), relogio, lambda *a, **k: None,
                    verificador=verificador_teste, datajud=dj)
    with TestClient(app, headers={"X-API-Key": CHAVE}) as c:
        yield c, dj, app


def test_cache_validade_e_falha_mantem_dados(dj_app, relogio):
    c, dj, _ = dj_app
    url = "/api/processos/00012345620268260100/datajud"
    assert c.get(url).json()["situacao"] == "ok"
    assert c.get(url).json()["situacao"] == "ok"
    assert dj.chamadas == 1  # segunda vez veio do cache

    c.get(url, params={"atualizar": "true"})
    assert dj.chamadas == 1  # menos de 1 minuto: não consulta de novo

    relogio.momento += timedelta(hours=13)
    dj.falhar = True
    j = c.get(url).json()
    assert dj.chamadas == 2
    assert j["situacao"] == "ok" and j["classe"] == "Apelação Cível"  # manteve os dados antigos
    assert "última consulta" in j["mensagem"]
    assert j["consultado_em"] == "2026-12-10T09:00:00-03:00"

    relogio.momento += timedelta(minutes=11)  # depois de falhar, tenta de novo em 10 min
    dj.falhar = False
    j = c.get(url).json()
    assert dj.chamadas == 3 and j["mensagem"] == "" and j["consultado_em"] == "2026-12-10T22:11:00-03:00"


def test_consulta_lenta_responde_buscando(dj_app):
    c, dj, app = dj_app
    app.state.datajud.espera = 0.05
    dj.liberar.clear()
    j = c.get("/api/processos/00008323520184013202/datajud").json()
    assert j["situacao"] == "buscando" and j["atualizando"] is True and j["classe"] is None
    j2 = c.get("/api/processos/00008323520184013202/datajud").json()
    assert j2["situacao"] == "buscando"
    dj.liberar.set()
    app.state.datajud._em_andamento["00008323520184013202"].result(timeout=5)
    assert dj.chamadas == 1  # a segunda pergunta não abriu outra consulta
    j3 = c.get("/api/processos/00008323520184013202/datajud").json()
    assert j3["situacao"] == "ok" and j3["grau"] == "JE" and j3["orgao_julgador"] == "Tefé"
    assert j3["data_ajuizamento"] == "2018-10-29"


def test_datajud_desligado(tmp_path, relogio):
    app = criar_app(make_config(tmp_path, datajud_ativo=False), FixturesClient(), relogio, lambda *a, **k: None,
                    verificador=verificador_teste)
    with TestClient(app, headers={"X-API-Key": CHAVE}) as c:
        j = c.get("/api/processos/00012345620268260100/datajud").json()
    assert j["situacao"] == "indisponivel" and "desligada" in j["mensagem"]
