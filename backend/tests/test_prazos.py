"""Contagem do prazo por tipo de processo (docs/API.md, "Contagem do prazo")."""
from datetime import date

from app.services.estagiarios import prazo_info
from app.services.prazos import tipo_do_processo


def _data(texto: str, disp: str, **pub) -> str:
    return prazo_info(texto, disp, pub)["data"]


def test_civel_dias_uteis_com_recesso():
    # disponibilizado seg 14/12 -> publicação 15/12 -> 16, 17, 18 + (recesso) 21/01... -> 05/02/2027
    p = prazo_info("Manifeste-se em 15 dias.", "2026-12-14", {"tribunal": "TJSP", "classe": "Procedimento Comum Cível"})
    assert p["data"] == "2027-02-05" and not p["em_dobro"]
    assert p["regra"].startswith("Cível: dias úteis (CPC art. 219)") and "de SP" in p["regra"]


def test_criminal_dias_corridos():
    pub = {"tribunal": "TJSP", "classe": "Ação Penal - Procedimento Ordinário", "orgao": "1ª Vara Criminal"}
    # 16, 17, 18, 19/12 (4) + 21/01 a 26/01 (6) = 10 dias corridos
    p = prazo_info("Apresente resposta à acusação no prazo de 10 dias.", "2026-12-14", pub)
    assert p["data"] == "2027-01-26" and p["regra"].startswith("Criminal: dias corridos (CPP art. 798)")
    # fora do recesso: disponibilizado seg 01/03/2027 -> publicação 02/03 -> 03/03 + 4 = 07/03 (domingo) -> 08/03
    assert _data("prazo de 5 dias", "2027-03-01", **pub) == "2027-03-08"
    # órgão criminal com classe genérica também é criminal
    assert tipo_do_processo({"orgao": "2ª Vara Criminal", "classe": "Petição"}).ramo == "criminal"
    # vara cumulativa com classe cível continua cível
    assert tipo_do_processo({"orgao": "Vara Cível e Criminal", "classe": "Procedimento Comum Cível"}).ramo == "civel"
    # se o texto diz "úteis", vale o texto
    assert _data("prazo de 5 dias úteis", "2027-03-01", **pub) == "2027-03-09"


def test_criminal_reu_preso_e_maria_da_penha_correm_no_recesso():
    pub = {"tribunal": "TJSP", "classe": "Ação Penal - Procedimento Ordinário"}
    # 16..20/12 -> 20/12 é domingo -> segunda 21/12
    assert _data("Réu preso. Prazo de 5 dias.", "2026-12-14", **pub) == "2026-12-21"
    mp = {"tribunal": "TJRJ", "classe": "Medidas Protetivas de Urgência (Lei Maria da Penha) Criminal"}
    p = prazo_info("prazo de 5 dias", "2026-12-14", mp)
    assert p["data"] == "2026-12-21" and "réu preso ou Maria da Penha" in p["regra"]


def test_trabalhista_dias_uteis_pelo_numero_cnj():
    pub = {"numero_processo": "10009876520265020003", "classe": "Ação Trabalhista - Rito Ordinário"}
    # 16, 17, 18/12 + 21, 22, 25, 26, 27/01 = 8 dias úteis
    p = prazo_info("Prazo de 8 dias para recurso.", "2026-12-14", pub)
    assert p["data"] == "2027-01-27" and p["regra"].startswith("Trabalhista: dias úteis (CLT art. 775)")


def test_em_dobro_fazenda_mp_defensoria():
    fazenda = {"tribunal": "TJSP", "destinatarios": [{"nome": "MUNICÍPIO DE SÃO PAULO", "polo": "P"}]}
    p = prazo_info("Manifeste-se em 15 dias.", "2026-12-14", fazenda)
    assert p["em_dobro"] and p["data"] == "2027-03-02" and "Fazenda Pública (CPC art. 183)" in p["regra"]
    mp = {"tribunal": "TJSP", "destinatarios": [{"nome": "Ministério Público do Estado de São Paulo"}]}
    assert prazo_info("em 15 dias", "2026-12-14", mp)["em_dobro"]
    # Defensoria no criminal: em dobro e corridos (20 dias a partir de 03/03 -> 22/03)
    defensoria = {"tribunal": "TJSP", "classe": "Ação Penal", "destinatarios": [{"nome": "José"}],
                  "advogados": [{"nome": "DEFENSORIA PÚBLICA DO ESTADO DE SÃO PAULO"}]}
    assert _data("prazo de 10 dias", "2027-03-01", **defensoria) == "2027-03-22"
    # MP no criminal não tem prazo em dobro
    assert not prazo_info("prazo de 10 dias", "2027-03-01",
                          {"classe": "Ação Penal", "destinatarios": [{"nome": "Ministério Público"}]})["em_dobro"]
    # partes dos dois lados (ente público e particular): sem dobro
    misto = {"destinatarios": [{"nome": "União"}, {"nome": "João da Silva"}]}
    assert not prazo_info("em 15 dias", "2026-12-14", misto)["em_dobro"]
    # empresa pública comum não tem dobro
    assert not prazo_info("em 15 dias", "2026-12-14", {"destinatarios": [{"nome": "Caixa Econômica Federal"}]})["em_dobro"]


def test_em_dobro_pelo_texto():
    assert prazo_info("no prazo de 15 (quinze) dias em dobro", "2026-12-14")["em_dobro"]
    assert not prazo_info("condeno à restituição em dobro; prazo de 15 dias", "2026-12-14")["em_dobro"]


def test_juizados():
    jef = {"tribunal": "TRF3", "numero_processo": "50011112220264036100", "orgao": "1º Juizado Especial Federal Cível",
           "destinatarios": [{"nome": "Instituto Nacional do Seguro Social - INSS"}]}
    p = prazo_info("Manifeste-se em 15 dias.", "2026-12-14", jef)
    assert not p["em_dobro"] and p["data"] == "2027-02-05"  # Lei 10.259, art. 9º: sem prazo diferenciado
    assert p["regra"].startswith("Juizado Especial Federal: dias úteis (Lei 9.099 art. 12-A)")
    jefp = {"tribunal": "TJSP", "classe": "Procedimento do Juizado Especial da Fazenda Pública",
            "destinatarios": [{"nome": "Fazenda Pública do Estado de São Paulo"}]}
    assert not prazo_info("em 15 dias", "2026-12-14", jefp)["em_dobro"]  # Lei 12.153, art. 7º
    jec = {"tribunal": "TJSP", "classe": "Procedimento do Juizado Especial Cível"}
    assert tipo_do_processo(jec).juizado == "civel"
    jecrim = {"tribunal": "TJSP", "orgao": "Juizado Especial Criminal", "classe": "Termo Circunstanciado"}
    t = tipo_do_processo(jecrim)
    assert t.ramo == "criminal" and t.juizado == "criminal" and t.corridos


def test_eleitoral_dias_corridos():
    pub = {"tribunal": "TRE-SP", "classe": "Recurso Eleitoral"}
    # fora do período eleitoral: disponibilizado sex 05/03/2027 -> publicação seg 08/03 -> 09, 10, 11
    assert _data("prazo de 3 dias", "2027-03-05", **pub) == "2027-03-11"
    # período eleitoral: contínuo, pode vencer no domingo (publicação qui 10/09/2026 -> 13/09)
    p = prazo_info("prazo de 3 dias", "2026-09-09", pub)
    assert p["data"] == "2026-09-13" and "período eleitoral" in p["regra"]


def test_feriados_estaduais_e_da_justica_federal():
    # 09/07 (SP): disponibilizado seg 05/07/2027 -> publicação 06/07 -> 07, 08, 12, 13, 14
    assert _data("prazo de 5 dias", "2027-07-05", tribunal="TJSP") == "2027-07-14"
    assert _data("prazo de 5 dias", "2027-07-05", tribunal="TJMG") == "2027-07-13"
    # TRT2 é de SP
    assert _data("prazo de 5 dias", "2027-07-05", tribunal="TRT2") == "2027-07-14"
    # 11/08 na Justiça Federal (Lei 5.010/66): publicação seg 09/08/2027 -> 10, 12, 13
    assert _data("prazo de 3 dias", "2027-08-06", tribunal="TRF1") == "2027-08-13"
    assert _data("prazo de 3 dias", "2027-08-06", tribunal="TJGO") == "2027-08-12"


def test_prazo_em_horas():
    p = prazo_info("Cumpra-se em 48 horas.", "2027-03-01", {"tribunal": "TJSP"})
    assert p["rotulo"] == "Prazo: 48 horas" and p["data"] == "2027-03-04"  # 03 e 04/03
    assert "horas" in p["regra"]


def test_sem_dados_do_processo_continua_civel():
    assert tipo_do_processo(None).ramo == "civel"
    assert date.fromisoformat(_data("em 15 dias", "2026-12-14")) == date(2027, 2, 5)


def test_justica_militar():
    assert tipo_do_processo({"tribunal": "TJMMG"}).ramo == "militar"
    assert tipo_do_processo({"tribunal": "TJMG"}).ramo == "civel"
    assert tipo_do_processo({"tribunal": "TJMS"}).uf == "MS"
    assert tipo_do_processo({"tribunal": "STM"}).corridos
