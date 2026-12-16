"""Salvas > Processos e Clientes: acompanhar processo e cliente."""
import json
from datetime import datetime

from app.db import conectar
from app.repositories import limpar_buscas_antigas

PROC = "0001234-56.2026.8.26.0100"
PROC_D = "00012345620268260100"


def test_acompanhar_processo(client, perfil):
    pid = perfil["id"]
    assert client.get(f"/api/perfis/{pid}/processos").json() == []
    r = client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": PROC})
    assert r.status_code == 201, r.text
    p = r.json()
    assert p["numero_processo"] == PROC_D and p["numero_processo_mascara"] == PROC
    assert p["total"] == 2 and p["ultima_data"] == "2026-12-10" and p["tribunal"] == "TJSP"
    assert p["partes"] == ["João da Silva"] or p["partes"][0].upper() == "JOÃO DA SILVA"
    # repetir não duplica
    assert client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": PROC_D}).status_code == 201
    assert len(client.get(f"/api/perfis/{pid}/processos").json()) == 1
    r = client.get(f"/api/perfis/{pid}/publicacoes", params={"processo": PROC})
    assert [i["id"] for i in r.json()["itens"]] == [900001, 900005]
    assert client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": "123"}).status_code == 422
    assert client.get(f"/api/perfis/{pid}/publicacoes", params={"processo": "abc"}).status_code == 422
    assert client.delete(f"/api/perfis/{pid}/processos/{PROC_D}").status_code == 204
    assert client.delete(f"/api/perfis/{pid}/processos/{PROC_D}").status_code == 404
    assert client.get(f"/api/perfis/{pid}/processos").json() == []


def test_processo_de_outro_advogado_vem_do_diario(client, perfil):
    """Processo que não é do advogado: o servidor lê no Diário e mostra, sem pôr no perfil."""
    pid = perfil["id"]
    r = client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": "08001231220268190001"})
    assert r.json()["total"] == 1
    itens = client.get(f"/api/perfis/{pid}/publicacoes", params={"processo": "08001231220268190001"}).json()["itens"]
    assert [i["id"] for i in itens] == [900006] and itens[0]["salva"] is False
    # não entra na lista do advogado
    todas = client.get(f"/api/perfis/{pid}/publicacoes").json()["itens"]
    assert 900006 not in [i["id"] for i in todas]


def test_acompanhar_cliente(client, perfil):
    pid = perfil["id"]
    r = client.post(f"/api/perfis/{pid}/clientes", json={"nome": "  joao da   silva "})
    assert r.status_code == 201, r.text
    c = r.json()
    assert c["nome"] == "joao da silva" and c["total"] == 2
    assert [p["numero_processo"] for p in c["processos"]] == [PROC_D]
    assert c["processos"][0]["total"] == 2 and c["processos"][0]["acompanhado"] is False
    # sem diferenciar acento e maiúsculas: o mesmo cliente
    assert client.post(f"/api/perfis/{pid}/clientes", json={"nome": "JOÃO DA SILVA"}).json()["id"] == c["id"]
    client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": PROC})
    lista = client.get(f"/api/perfis/{pid}/clientes").json()
    assert len(lista) == 1 and lista[0]["processos"][0]["acompanhado"] is True
    itens = client.get(f"/api/perfis/{pid}/publicacoes", params={"cliente_id": c["id"]}).json()["itens"]
    assert {i["id"] for i in itens} == {900001, 900005}
    assert client.get(f"/api/perfis/{pid}/publicacoes", params={"cliente_id": 999}).status_code == 404
    assert client.post(f"/api/perfis/{pid}/clientes", json={"nome": "a"}).status_code == 422
    assert client.delete(f"/api/perfis/{pid}/clientes/{c['id']}").status_code == 204
    assert client.get(f"/api/perfis/{pid}/clientes").json() == []


def test_cliente_so_nos_processos_do_advogado(client, perfil):
    """Cliente acompanhado: só os processos e publicações em que o advogado do perfil atua."""
    pid = perfil["id"]
    c = client.post(f"/api/perfis/{pid}/clientes", json={"nome": "Empresa XYZ"}).json()
    # 900006 é da Empresa XYZ, mas com outro advogado: não entra
    assert c["total"] == 0 and c["processos"] == [] and c["ultima_data"] is None
    itens = client.get(f"/api/perfis/{pid}/publicacoes", params={"cliente_id": c["id"]}).json()["itens"]
    assert itens == []
    # o processo continua aparecendo se for acompanhado pelo número (Salvas > Processos)
    client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": "08001231220268190001"})
    assert client.get(f"/api/perfis/{pid}/processos").json()[0]["total"] == 1


def test_cliente_com_o_advogado_pela_oab_sem_estar_no_perfil(client, perfil, tmp_path):
    """Publicação achada pela parte (não está no perfil), mas com a OAB do advogado: o processo entra."""
    pid = perfil["id"]
    c = client.post(f"/api/perfis/{pid}/clientes", json={"nome": "Empresa XYZ"}).json()
    assert c["total"] == 0
    conn = conectar(str(tmp_path / "t.db"))
    oab, uf = conn.execute("SELECT oab_numero, oab_uf FROM perfis WHERE id=?", (pid,)).fetchone()
    conn.execute("UPDATE publicacoes SET advogados_json=? WHERE id=900006",
                 (json.dumps([{"nome": "Outro Nome", "numero_oab": "0" + oab, "uf_oab": uf.lower()}]),))
    conn.commit()
    c = client.get(f"/api/perfis/{pid}/clientes").json()[0]
    assert c["total"] == 1 and c["processos"][0]["numero_processo"] == "08001231220268190001"
    itens = client.get(f"/api/perfis/{pid}/publicacoes", params={"cliente_id": c["id"]}).json()["itens"]
    assert [i["id"] for i in itens] == [900006] and itens[0]["salva"] is False


def test_limpeza_mantem_acompanhados(client, perfil, tmp_path):
    pid = perfil["id"]
    client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": "08001231220268190001"})
    conn = conectar(str(tmp_path / "t.db"))
    assert limpar_buscas_antigas(conn, datetime(2100, 1, 1).isoformat()) == 0
    conn.execute("DELETE FROM processos_acompanhados")
    conn.commit()
    client.post(f"/api/perfis/{pid}/clientes", json={"nome": "Empresa XYZ Ltda"})
    assert limpar_buscas_antigas(conn, datetime(2100, 1, 1).isoformat()) == 0
    conn.execute("DELETE FROM clientes")
    conn.commit()
    assert limpar_buscas_antigas(conn, datetime(2100, 1, 1).isoformat()) == 1


def test_sincronizar_le_acompanhados(client, perfil):
    pid = perfil["id"]
    client.post(f"/api/perfis/{pid}/processos", json={"numero_processo": "08001231220268190001"})
    assert client.post(f"/api/perfis/{pid}/sincronizar", params={"dias": 30}).status_code == 200
    assert client.get(f"/api/perfis/{pid}/processos").json()[0]["total"] == 1


def test_situacao_do_processo(client, perfil):
    """Ficha do processo: status, fase, decisão e encerramento definidos pela pessoa."""
    pid = perfil["id"]
    url = f"/api/perfis/{pid}/processos/{PROC}/situacao"
    vazia = client.get(url).json()
    assert vazia == {"numero_processo": PROC_D, "status": "", "fase": "", "decisao": "", "encerramento": None,
                     "definido_por": None, "definido_em": None}
    r = client.put(url, json={"status": "Ativo", "fase": "  Aguardando   citação ", "decisao": "Nenhuma",
                              "encerramento": None})
    assert r.status_code == 200, r.text
    s = r.json()
    assert s["status"] == "Ativo" and s["fase"] == "Aguardando citação" and s["decisao"] == "Nenhuma"
    assert s["definido_em"] and s["definido_por"] is None  # chave de administração: sem pessoa
    assert client.get(f"/api/perfis/{pid}/processos/{PROC_D}/situacao").json()["fase"] == "Aguardando citação"
    s = client.put(url, json={"status": "Encerrado", "encerramento": "2026-12-20"}).json()
    assert s["encerramento"] == "2026-12-20" and s["fase"] == ""
    # tudo vazio apaga
    assert client.put(url, json={}).json()["definido_em"] is None
    assert client.get(f"/api/perfis/{pid}/processos/123/situacao").status_code == 422
    assert client.put(url, json={"status": "x" * 61}).status_code == 422
    assert client.get(f"/api/perfis/999/processos/{PROC}/situacao").status_code == 404
