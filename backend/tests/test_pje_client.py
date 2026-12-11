from datetime import date

import httpx
import pytest

from app.pje_client import Filtros, PjeClient, PjeErro, html_para_texto, mascara_cnj, normalizar_item


def bruto(i=1, **kw):
    b = {"id": i, "data_disponibilizacao": "2026-12-09", "siglaTribunal": "TJSP", "tipoComunicacao": "Intimação",
         "nomeOrgao": "Vara", "texto": "<p>Olá&nbsp;<b>mundo</b></p><p>linha 2</p>", "numero_processo": "00012345620268260100",
         "destinatarios": [{"nome": "A", "polo": "A"}],
         "destinatarioadvogados": [{"advogado": {"nome": "M", "numero_oab": 123, "uf_oab": "SP"}}]}
    b.update(kw)
    return b


def test_normalizar_item():
    n = normalizar_item(bruto())
    assert n["texto"] == "Olá mundo\nlinha 2"
    assert n["numero_processo_mascara"] == "0001234-56.2026.8.26.0100"
    assert n["advogados"] == [{"nome": "M", "numero_oab": "123", "uf_oab": "SP"}]


def test_data_formato_brasileiro():
    n = normalizar_item(bruto(data_disponibilizacao=None, datadisponibilizacao="09/12/2026"))
    assert n["data_disponibilizacao"] == "2026-12-09"


def test_html_para_texto_vazio_e_entidades():
    assert html_para_texto("") == ""
    assert html_para_texto("a<br>b &amp; c") == "a\nb & c"
    assert mascara_cnj("123") == "123"
    sujo = "<html><head><title>x</title></head><style>body{ padding: 10px }</style><body><p>Intimação</p></body></html>"
    assert html_para_texto(sujo) == "Intimação"


def _cliente(handler, **kw):
    return PjeClient(base_url="http://pje.teste/api", transport=httpx.MockTransport(handler), dormir=lambda s: None, **kw)


def test_parametros_enviados_e_paginacao():
    chamadas = []

    def h(req: httpx.Request):
        chamadas.append(dict(req.url.params))
        pagina = int(req.url.params["pagina"])
        itens = [bruto(i) for i in range((pagina - 1) * 100, min(pagina * 100, 150))]
        return httpx.Response(200, json={"status": "success", "count": 150, "items": itens})

    c = _cliente(h)
    itens = c.buscar_todas(Filtros(numero_oab="123", uf_oab="sp", numero_processo="0001234-56.2026.8.26.0100",
                                   inicio=date(2026, 12, 1), fim=date(2026, 12, 9)))
    assert len(itens) == 150 and len(chamadas) == 2
    p = chamadas[0]
    assert p["numeroOab"] == "123" and p["ufOab"] == "SP" and p["numeroProcesso"] == "00012345620268260100"
    assert p["dataDisponibilizacaoInicio"] == "2026-12-01" and p["itensPorPagina"] == "100"


def test_429_tenta_de_novo_e_depois_funciona():
    respostas = [429, 429, 200]

    def h(req):
        s = respostas.pop(0)
        return httpx.Response(s, json={"count": 0, "items": []}) if s == 200 else httpx.Response(s)

    assert _cliente(h).buscar_pagina(Filtros()).total == 0


def test_429_persistente_vira_pje_limite():
    with pytest.raises(PjeErro) as e:
        _cliente(lambda r: httpx.Response(429)).buscar_pagina(Filtros())
    assert e.value.codigo == "pje_limite"


def test_403_ip_bloqueado():
    with pytest.raises(PjeErro) as e:
        _cliente(lambda r: httpx.Response(403)).buscar_pagina(Filtros())
    assert e.value.codigo == "pje_indisponivel" and "Brasil" in e.value.mensagem


def test_resposta_nao_json():
    with pytest.raises(PjeErro):
        _cliente(lambda r: httpx.Response(200, text="<html>")).buscar_pagina(Filtros())


def test_timeout():
    def h(req):
        raise httpx.ReadTimeout("x", request=req)

    with pytest.raises(PjeErro) as e:
        _cliente(h).buscar_pagina(Filtros())
    assert "demorou" in e.value.mensagem


def test_sem_filtro_forte_usa_5_itens_e_count_pouco_confiavel():
    vistos = []

    def h(req):
        vistos.append(dict(req.url.params))
        n = int(req.url.params["itensPorPagina"])
        # imita o PJe filtrando só por tribunal: count == tamanho da página
        return httpx.Response(200, json={"count": n, "items": [bruto(i) for i in range(n)]})

    pg = _cliente(h).buscar_pagina(Filtros(inicio=date(2026, 12, 9), fim=date(2026, 12, 9)))
    assert vistos[-1]["itensPorPagina"] == "5" and pg.tem_mais is True
    pg = _cliente(h).buscar_pagina(Filtros(tribunal="tjsp"), pagina=2)
    assert vistos[-1]["itensPorPagina"] == "100" and vistos[-1]["siglaTribunal"] == "TJSP"
    assert pg.tem_mais is True and pg.total == 200
    _cliente(h).buscar_pagina(Filtros(texto="curatela"))
    assert vistos[-1]["texto"] == "curatela" and vistos[-1]["itensPorPagina"] == "100"


def test_422_mostra_mensagem_do_pje():
    with pytest.raises(PjeErro) as e:
        _cliente(lambda r: httpx.Response(422, json={"status": "error", "message": "Filtro ruim"})).buscar_pagina(Filtros())
    assert "Filtro ruim" in e.value.mensagem


def test_baixar_original_certidao_e_link():
    from app.pje_client import baixar_original

    def h(r):
        if r.url.path.endswith("/abc/certidao"):
            return httpx.Response(200, content=b"%PDF-1.7 ok", headers={"content-type": "application/pdf"})
        if r.url.path.endswith("/certidao"):
            return httpx.Response(404)
        if "doc.pdf" in str(r.url):
            return httpx.Response(200, content=b"%PDF-1.4 link")
        return httpx.Response(200, content=b"<html>captcha</html>", headers={"content-type": "text/html"})

    c = _cliente(h)
    assert baixar_original(c, "abc", "", "x").conteudo == b"%PDF-1.7 ok"
    assert baixar_original(c, "zzz", "https://tj.jus.br/doc.pdf", "x").conteudo == b"%PDF-1.4 link"
    assert baixar_original(c, "zzz", "https://tj.jus.br/consulta", "x") is None


def test_corrigir_caixa_dos_tribunais():
    from app.texto import corrigir_caixa

    assert corrigir_caixa("AçãO TRABALHISTA - RITO ORDINáRIO") == "AÇÃO TRABALHISTA - RITO ORDINÁRIO"
    assert corrigir_caixa("Procedimento Comum Cível") == "Procedimento Comum Cível"
    assert corrigir_caixa("JOSÉ DA SILVA e é") == "JOSÉ DA SILVA e é"
    assert corrigir_caixa("") == ""
    assert normalizar_item(bruto(nomeClasse="EXECUçãO FISCAL"))["classe"] == "EXECUÇÃO FISCAL"
