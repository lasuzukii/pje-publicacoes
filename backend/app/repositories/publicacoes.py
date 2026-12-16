"""Publicações, índice de busca e vínculo com o perfil."""
from __future__ import annotations

import json
import re
import sqlite3
from collections.abc import Iterable
from typing import Any

from ..db import VERSAO_PRAZO
from ..services.estagiarios import categoria, prazo_info
from ..texto import corrigir_caixa, sem_acento, so_digitos
from .acompanhamento import SQL_PROCESSOS_DO_ADVOGADO, args_do_advogado
from .anotacoes import anotacoes_de, perfis_do_escritorio


def salvar_publicacoes(conn: sqlite3.Connection, itens: Iterable[dict[str, Any]]) -> None:
    """Insere ou atualiza publicações e mantém o índice de busca (rowid do FTS = id da publicação)."""
    for p in itens:
        antigo = conn.execute(
            "SELECT texto, numero_processo, orgao, classe, tribunal FROM publicacoes WHERE id=?", (p["id"],)
        ).fetchone()
        if antigo is not None:
            conn.execute(
                "INSERT INTO publicacoes_fts(publicacoes_fts, rowid, texto, numero_processo, orgao, classe, tribunal)"
                " VALUES('delete', ?, ?, ?, ?, ?, ?)",
                (p["id"], antigo["texto"], _proc_fts(antigo["numero_processo"]), antigo["orgao"],
                 antigo["classe"], antigo["tribunal"]),
            )
        info = prazo_info(p["texto"], p["data_disponibilizacao"], p)
        conn.execute(
            """INSERT INTO publicacoes (id, data_disponibilizacao, tribunal, tipo_comunicacao, orgao, numero_processo,
                 numero_processo_mascara, classe, tipo_documento, link, texto_html, texto, destinatarios_json,
                 advogados_json,
                 prazo_tipo, prazo_rotulo, prazo_data, prazo_estimada, prazo_calculado, hash, categoria,
                 prazo_regra, prazo_em_dobro)
               VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
               ON CONFLICT(id) DO UPDATE SET data_disponibilizacao=excluded.data_disponibilizacao,
                 tribunal=excluded.tribunal, tipo_comunicacao=excluded.tipo_comunicacao, orgao=excluded.orgao,
                 numero_processo=excluded.numero_processo, numero_processo_mascara=excluded.numero_processo_mascara,
                 classe=excluded.classe, tipo_documento=excluded.tipo_documento, link=excluded.link,
                 texto_html=excluded.texto_html, texto=excluded.texto,
                 destinatarios_json=excluded.destinatarios_json, advogados_json=excluded.advogados_json,
                 prazo_tipo=excluded.prazo_tipo, prazo_rotulo=excluded.prazo_rotulo, prazo_data=excluded.prazo_data,
                 prazo_estimada=excluded.prazo_estimada, prazo_calculado=excluded.prazo_calculado,
                 prazo_regra=excluded.prazo_regra, prazo_em_dobro=excluded.prazo_em_dobro,
                 categoria=excluded.categoria,
                 hash=CASE WHEN excluded.hash != '' THEN excluded.hash ELSE publicacoes.hash END""",
            (p["id"], p["data_disponibilizacao"], p["tribunal"], p["tipo_comunicacao"], p["orgao"],
             p["numero_processo"],
             p["numero_processo_mascara"], p["classe"], p["tipo_documento"], p["link"], p["texto_html"], p["texto"],
             json.dumps(p["destinatarios"], ensure_ascii=False), json.dumps(p["advogados"], ensure_ascii=False),
             info and info["tipo"], info and info["rotulo"], info and info["data"],
             None if not info else int(info["estimada"]), VERSAO_PRAZO, p.get("hash") or "",
             categoria(p["tipo_comunicacao"]), info and info.get("regra"),
             int(bool(info and info.get("em_dobro")))),
        )
        conn.execute(
            "INSERT INTO publicacoes_fts(rowid, texto, numero_processo, orgao, classe, tribunal) VALUES (?,?,?,?,?,?)",
            (p["id"], p["texto"], _proc_fts(p["numero_processo"]), p["orgao"], p["classe"], p["tribunal"]),
        )
    conn.commit()


def _proc_fts(numero: str) -> str:
    """Indexa o número do processo inteiro e também os 7 primeiros dígitos (busca parcial comum)."""
    d = so_digitos(numero)
    return f"{d} {d[:7]}" if d else ""


def vincular(conn: sqlite3.Connection, perfil_id: int, ids: Iterable[int], agora: str) -> int:
    """Liga publicações ao perfil. Devolve quantas eram novas para o perfil."""
    novas = 0
    for pub_id in ids:
        cur = conn.execute(
            "INSERT OR IGNORE INTO perfil_publicacao (perfil_id, publicacao_id, encontrada_em) VALUES (?,?,?)",
            (perfil_id, pub_id, agora),
        )
        novas += cur.rowcount
    conn.commit()
    return novas


_PUB_SQL = """
SELECT pub.*, COALESCE(pp.lida, 0) AS lida, COALESCE(pp.favorita, 0) AS favorita, COALESCE(pp.nota, '') AS nota,
       CASE WHEN pp.perfil_id IS NULL THEN 0 ELSE 1 END AS salva, pp.encontrada_em,
       pp.prazo_data_editada, pp.prazo_definido_por, pp.prazo_definido_nome, pp.prazo_definido_em,
       pp.prazo_confirmado_data,
       pp.prazo_confirmado_por, pp.prazo_confirmado_nome, pp.prazo_confirmado_em,
       (SELECT group_concat(pasta_id) FROM (SELECT pasta_id FROM pasta_publicacao x
          WHERE x.publicacao_id = pub.id AND x.perfil_id = :perfil ORDER BY pasta_id)) AS pastas_csv
FROM publicacoes pub
LEFT JOIN perfil_publicacao pp ON pp.publicacao_id = pub.id AND pp.perfil_id = :perfil
"""


def _nomes_corrigidos(dados_json: str | None) -> list[dict[str, Any]]:
    return [{**x, "nome": corrigir_caixa(x.get("nome"))} for x in json.loads(dados_json or "[]")]


def _pub(row: sqlite3.Row) -> dict[str, Any]:
    d = dict(row)
    pastas = d.get("pastas_csv")
    return {
        "id": d["id"],
        "data_disponibilizacao": d["data_disponibilizacao"],
        "tribunal": d["tribunal"],
        "tipo_comunicacao": d["tipo_comunicacao"],
        "orgao": corrigir_caixa(d["orgao"]),
        "numero_processo": d["numero_processo"],
        "numero_processo_mascara": d["numero_processo_mascara"],
        "classe": corrigir_caixa(d["classe"]),
        "tipo_documento": corrigir_caixa(d["tipo_documento"]),
        "link": d["link"],
        "texto": d["texto"],
        "texto_html": d["texto_html"],
        "destinatarios": _nomes_corrigidos(d["destinatarios_json"]),
        "advogados": _nomes_corrigidos(d["advogados_json"]),
        "lida": bool(d["lida"]),
        "favorita": bool(d["favorita"]),
        "nota": d["nota"] or "",
        "salva": bool(d["salva"]),
        "pastas": [int(x) for x in pastas.split(",")] if pastas else [],
        "anexos": [],
        "categoria": d.get("categoria") or categoria(d["tipo_comunicacao"]),
        "prazo": None if not d.get("prazo_tipo") else {
            # a pessoa pode corrigir a data final (feriado etc.); o prazo em dias continua o do texto
            "tipo": d["prazo_tipo"], "rotulo": d["prazo_rotulo"],
            "data": d.get("prazo_data_editada") or d["prazo_data"],
            "estimada": bool(d["prazo_estimada"]) and not d.get("prazo_data_editada"),
            "data_calculada": d["prazo_data"], "editada": bool(d.get("prazo_data_editada")),
            **_quem_definiu_e_confirmou(d),
            **({"regra": d.get("prazo_regra") or "", "em_dobro": bool(d.get("prazo_em_dobro"))}
               if d["prazo_tipo"] == "prazo" else {}),
        },
    }


def _pessoa(pid: str | None, nome: str | None) -> dict[str, str] | None:
    return {"id": pid or "", "nome": nome or ""} if (pid or nome) else None


def _quem_definiu_e_confirmou(d: dict[str, Any]) -> dict[str, Any]:
    """Quem definiu a data final e se o prazo foi confirmado (vale só para a data confirmada)."""
    data = d.get("prazo_data_editada") or d["prazo_data"]
    editada = bool(d.get("prazo_data_editada"))
    confirmado = bool(data) and d.get("prazo_confirmado_data") == data
    return {
        "definido_por": _pessoa(d.get("prazo_definido_por"), d.get("prazo_definido_nome")) if editada else None,
        "definido_em": d.get("prazo_definido_em") if editada else None,
        "confirmado": confirmado,
        "confirmado_por": _pessoa(d.get("prazo_confirmado_por"), d.get("prazo_confirmado_nome"))
        if confirmado else None,
        "confirmado_em": d.get("prazo_confirmado_em") if confirmado else None,
    }


def obter_publicacao(conn: sqlite3.Connection, perfil_id: int, pub_id: int) -> dict[str, Any] | None:
    row = conn.execute(_PUB_SQL + " WHERE pub.id = :id", {"perfil": perfil_id, "id": pub_id}).fetchone()
    return _com_anexos(conn, perfil_id, [_pub(row)])[0] if row else None


def _com_anexos(conn: sqlite3.Connection, perfil_id: int, itens: list[dict[str, Any]],
                extra: list[int] | None = None) -> list[dict[str, Any]]:
    """Completa com anotações e anexos de todos os perfis do escritório (as anotações são compartilhadas) e com
    `perfis_escritorio` (quais perfis do escritório têm a publicação)."""
    if not itens:
        return itens
    perfis = list(dict.fromkeys([*perfis_do_escritorio(conn, perfil_id), *(extra or [])]))
    marcas_perfis = ",".join("?" * len(perfis))
    marcas = ",".join("?" * len(itens))
    ids = [i["id"] for i in itens]
    por_pub: dict[int, list[dict[str, Any]]] = {}
    for r in conn.execute(
        f"SELECT id, publicacao_id, anotacao_id, perfil_id, nome, tipo, tamanho, criado_em FROM anexos"
        f" WHERE perfil_id IN ({marcas_perfis}) AND publicacao_id IN ({marcas}) ORDER BY id",
        (*perfis, *ids),
    ):
        d = dict(r)
        por_pub.setdefault(d.pop("publicacao_id"), []).append(d)
    donos: dict[int, list[int]] = {}
    for r in conn.execute(
        f"SELECT publicacao_id, perfil_id FROM perfil_publicacao WHERE perfil_id IN ({marcas_perfis})"
        f" AND publicacao_id IN ({marcas}) ORDER BY perfil_id",
        (*perfis, *ids),
    ):
        donos.setdefault(r[0], []).append(r[1])
    anotacoes = anotacoes_de(conn, perfis, ids)
    compartilhado = _prazo_do_escritorio(conn, perfil_id, [i["id"] for i in itens if i.get("prazo")], perfis)
    for i in itens:
        if (pr := i.get("prazo")) and (estado := compartilhado.get(i["id"])) is not None:
            _aplicar_prazo(pr, estado)
        i["anexos"] = por_pub.get(i["id"], [])
        i["anotacoes"] = anotacoes.get(i["id"], [])
        i["perfis_escritorio"] = donos.get(i["id"], [])
    return itens


_COLUNAS_PRAZO = ("prazo_data_editada", "prazo_definido_por", "prazo_definido_nome", "prazo_definido_em",
                  "prazo_confirmado_data", "prazo_confirmado_por", "prazo_confirmado_nome", "prazo_confirmado_em")


def _prazo_do_escritorio(conn: sqlite3.Connection, perfil_id: int, pub_ids: list[int],
                         perfis: list[int] | None = None) -> dict[int, dict[str, Any]]:
    """Prazo definido/confirmado de cada publicação, o mesmo para todo o escritório: a ação mais recente de
    qualquer advogado dele (a própria linha primeiro no empate)."""
    if not pub_ids:
        return {}
    perfis = perfis or perfis_do_escritorio(conn, perfil_id)
    ordem = {p: n for n, p in enumerate(perfis)}
    melhor: dict[int, tuple[tuple[str, int], dict[str, Any]]] = {}
    for r in conn.execute(
        f"SELECT publicacao_id, perfil_id, {', '.join(_COLUNAS_PRAZO)} FROM perfil_publicacao"
        f" WHERE perfil_id IN ({','.join('?' * len(perfis))}) AND publicacao_id IN ({','.join('?' * len(pub_ids))})",
        (*perfis, *pub_ids),
    ):
        d = dict(r)
        quando = max(d["prazo_definido_em"] or "", d["prazo_confirmado_em"] or "")
        chave = (quando, -ordem.get(d["perfil_id"], 99))
        if d["publicacao_id"] not in melhor or chave > melhor[d["publicacao_id"]][0]:
            melhor[d["publicacao_id"]] = (chave, d)
    return {pub: d for pub, (_, d) in melhor.items()}


def _aplicar_prazo(pr: dict[str, Any], estado: dict[str, Any]) -> None:
    """Põe no `prazo` já montado a data definida e a confirmação compartilhadas no escritório."""
    if pr.get("tipo") != "prazo":
        return
    calculada = pr.get("data_calculada")
    editada = estado.get("prazo_data_editada")
    pr["data"] = editada or calculada
    pr["editada"] = bool(editada)
    if editada:
        pr["estimada"] = False
    pr.update(_quem_definiu_e_confirmou({**estado, "prazo_data": calculada}))


def anotar_salvas(conn: sqlite3.Connection, perfil_id: int | None, itens: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Completa itens vindos do PJe com lida/favorita/nota/salva do perfil."""
    estados: dict[int, sqlite3.Row] = {}
    pastas_por_pub: dict[int, list[int]] = {}
    if perfil_id is not None and itens:
        ids = [i["id"] for i in itens]
        marcas = ",".join("?" * len(ids))
        for r in conn.execute(
            f"SELECT * FROM perfil_publicacao WHERE perfil_id=? AND publicacao_id IN ({marcas})", (perfil_id, *ids)
        ):
            estados[r["publicacao_id"]] = r
        for r in conn.execute(
            f"SELECT publicacao_id, pasta_id FROM pasta_publicacao WHERE perfil_id=? AND publicacao_id IN ({marcas})"
            " ORDER BY pasta_id",
            (perfil_id, *ids),
        ):
            pastas_por_pub.setdefault(r[0], []).append(r[1])
    saida = []
    for i in itens:
        e = estados.get(i["id"])
        pastas = pastas_por_pub.get(i["id"], []) if e is not None else []
        saida.append({**i, "lida": bool(e and e["lida"]), "favorita": bool(e and e["favorita"]),
                      "nota": (e["nota"] if e else "") or "", "salva": e is not None, "pastas": pastas,
                      "anexos": [], "anotacoes": [], "perfis_escritorio": [],
                      "prazo": prazo_info(i["texto"], i["data_disponibilizacao"], i),
                      "categoria": categoria(i["tipo_comunicacao"])})
    return saida


def montar_consulta_fts(q: str) -> str:
    """Transforma o texto digitado numa consulta FTS5 segura (todas as palavras, frases entre aspas)."""
    q = q.strip()
    if not q:
        return ""
    termos: list[str] = []
    for frase in re.findall(r'"([^"]+)"', q):
        palavras = re.findall(r"\w+", frase)
        if palavras:
            termos.append('"' + " ".join(palavras) + '"')
    resto = re.sub(r'"[^"]*"', " ", q)
    # número de processo com pontuação vira só dígitos
    for proc in re.findall(r"\d[\d.\-/]{6,}\d", resto):
        termos.append('"' + so_digitos(proc) + '"')
        resto = resto.replace(proc, " ")
    for palavra in re.findall(r"\w+", resto):
        termos.append('"' + palavra + '"*' if len(palavra) >= 3 else '"' + palavra + '"')
    return " AND ".join(termos)


def buscar_publicacoes(
    conn: sqlite3.Connection,
    perfil_id: int,
    *,
    q: str = "",
    inicio: str | None = None,
    fim: str | None = None,
    tribunal: str = "",
    somente_nao_lidas: bool = False,
    somente_favoritas: bool = False,
    pasta_id: int | None = None,
    sem_pasta: bool = False,
    categorias: list[str] | None = None,
    autor_id: str | None = None,
    escritorio: bool = False,
    advogados: list[int] | None = None,
    meus: list[int] | None = None,
    processo: str = "",
    cliente: str = "",
    ordem: str = "data_desc",
    hoje: str | None = None,
    pagina: int = 1,
    itens_por_pagina: int = 20,
) -> dict[str, Any]:
    """Publicações do perfil. Com [escritorio], as de todos os perfis do escritório (ou só dos [advogados]),
    com lida/salva/pastas do perfil [perfil_id] (de quem está olhando).

    Com [processo] (só dígitos) ou [cliente] (nome de busca, ver `nome_de_busca`), todas as publicações que o
    servidor conhece daquele processo ou com aquela parte, estejam ou não no perfil (acompanhamento). Com
    [cliente], só nos processos em que o advogado do perfil atua."""
    amplo = bool(processo or cliente)
    if amplo:
        escritorio, advogados, meus = False, None, None
    args: dict[str, Any] = {"perfil": perfil_id}
    todos = perfis_do_escritorio(conn, perfil_id)
    if meus:  # "Advogado: Todos": os advogados da pessoa, cada item com as marcas do advogado dele
        todos = list(dict.fromkeys([*todos, *meus]))
    anot_perfis = ",".join(f":e{n}" for n in range(len(todos)))
    args.update({f"e{n}": v for n, v in enumerate(todos)})
    if meus and not (escritorio or advogados):
        args.update({f"a{n}": v for n, v in enumerate(meus)})
        where = ["pp.perfil_id IS NOT NULL"]
    elif escritorio or advogados:
        alvo = [a for a in (advogados or todos) if a in todos] or [-1]
        args.update({f"a{n}": v for n, v in enumerate(alvo)})
        where = ["EXISTS (SELECT 1 FROM perfil_publicacao px WHERE px.publicacao_id = pub.id AND px.perfil_id IN ("
                 + ",".join(f":a{n}" for n in range(len(alvo))) + "))"]
    elif amplo:
        where = ["1=1"]
    else:
        where = ["pp.perfil_id = :perfil"]
    if processo:
        where.append("pub.numero_processo = :processo")
        args["processo"] = so_digitos(processo)
    if cliente:
        # só os processos do cliente em que o advogado do perfil atua
        where.append("sem_acento(pub.destinatarios_json) LIKE :cliente")
        where.append(f"pub.numero_processo IN ({SQL_PROCESSOS_DO_ADVOGADO})")
        args["cliente"] = f"%{cliente}%"
        args.update(args_do_advogado(conn, perfil_id))
    consulta = montar_consulta_fts(q)
    if consulta:
        # acha no texto da publicação (índice FTS) ou nas anotações do escritório (todas as palavras)
        palavras = re.findall(r"\w+", sem_acento(q))
        na_nota = " AND ".join(f"sem_acento(COALESCE(pp.nota, '')) LIKE :nota{i}"
                               for i in range(len(palavras))) or "0"
        na_anot = " AND ".join(f"sem_acento(an.texto) LIKE :nota{i}" for i in range(len(palavras))) or "0"
        # nome da parte (destinatários): "Banco Exemplo", "maria santos"...
        na_parte = " AND ".join(f"sem_acento(COALESCE(pub.destinatarios_json, '')) LIKE :nota{i}"
                                for i in range(len(palavras))) or "0"
        where.append(
            f"(pub.rowid IN (SELECT rowid FROM publicacoes_fts WHERE publicacoes_fts MATCH :q) OR ({na_nota})"
            f" OR ({na_parte})"
            f" OR EXISTS (SELECT 1 FROM anotacoes an WHERE an.perfil_id IN ({anot_perfis})"
            f" AND an.publicacao_id = pub.id AND {na_anot}))"
        )
        args["q"] = consulta
        args.update({f"nota{i}": f"%{p}%" for i, p in enumerate(palavras)})
    if inicio:
        where.append("pub.data_disponibilizacao >= :inicio")
        args["inicio"] = inicio
    if fim:
        where.append("pub.data_disponibilizacao <= :fim")
        args["fim"] = fim
    if tribunal:
        where.append("pub.tribunal = :tribunal")
        args["tribunal"] = tribunal.upper()
    if somente_nao_lidas:
        where.append("COALESCE(pp.lida, 0) = 0")
    if somente_favoritas:
        where.append("pp.favorita = 1")
    if pasta_id is not None:
        where.append(
            "pub.id IN (SELECT publicacao_id FROM pasta_publicacao WHERE pasta_id = :pasta AND perfil_id = :perfil)"
        )
        args["pasta"] = pasta_id
    if sem_pasta:
        where.append(
            "pp.favorita = 1 AND pub.id NOT IN (SELECT publicacao_id FROM pasta_publicacao WHERE perfil_id = :perfil)"
        )
    if autor_id is not None:
        where.append(
            f"EXISTS (SELECT 1 FROM anotacoes au WHERE au.perfil_id IN ({anot_perfis}) AND au.publicacao_id = pub.id"
            " AND au.autor_id = :autor)"
        )
        args["autor"] = autor_id
    if categorias:
        nomes = [f":cat{i}" for i in range(len(categorias))]
        where.append(f"pub.categoria IN ({','.join(nomes)})")
        args.update({f"cat{i}": c for i, c in enumerate(categorias)})
    if ordem == "prazo":
        where.append("COALESCE(pp.prazo_data_editada, pub.prazo_data) >= :hoje")
        args["hoje"] = hoje
    ordenacao = {
        "data_asc": "pub.data_disponibilizacao ASC, pub.id ASC",
        "prazo": "COALESCE(pp.prazo_data_editada, pub.prazo_data) ASC, pub.data_disponibilizacao DESC, pub.id DESC",
    }.get(ordem, "pub.data_disponibilizacao DESC, pub.id DESC")
    if meus and not (escritorio or advogados):
        escolha = ("(SELECT x.perfil_id FROM perfil_publicacao x WHERE x.publicacao_id = pub.id AND x.perfil_id IN ("
                   + ",".join(f":a{n}" for n in range(len(meus))) + ") ORDER BY x.perfil_id = :perfil DESC,"
                   " x.perfil_id LIMIT 1)")
        sql = _PUB_SQL.replace("AND pp.perfil_id = :perfil", f"AND pp.perfil_id = {escolha}") \
            .replace("x.perfil_id = :perfil ORDER BY pasta_id", "x.perfil_id = pp.perfil_id ORDER BY pasta_id")
        base = sql.replace("SELECT pub.*,", "SELECT pub.*, pp.perfil_id AS dono_perfil,", 1) \
            + " WHERE " + " AND ".join(where).replace(":perfil", "pp.perfil_id")
    else:
        base = (_PUB_SQL if escritorio or advogados or amplo else _PUB_SQL.replace("LEFT JOIN", "JOIN")) \
            + " WHERE " + " AND ".join(where)
    total = conn.execute(f"SELECT COUNT(*) FROM ({base})", args).fetchone()[0]
    args["lim"] = itens_por_pagina
    args["off"] = (pagina - 1) * itens_por_pagina
    rows = conn.execute(base + f" ORDER BY {ordenacao} LIMIT :lim OFFSET :off", args).fetchall()
    itens = _com_anexos(conn, perfil_id, [_pub(r) for r in rows], extra=meus)
    if meus and not (escritorio or advogados):
        for i, r in zip(itens, rows, strict=True):
            i["perfil_id"] = r["dono_perfil"]
    return {"itens": itens, "pagina": pagina, "itens_por_pagina": itens_por_pagina, "total": total,
            "tem_mais": pagina * itens_por_pagina < total}


def atualizar_marcas(conn: sqlite3.Connection, perfil_id: int, pub_id: int, mudancas: dict[str, Any]) -> bool:
    campos = {k: v for k, v in mudancas.items() if k in ("lida", "favorita", "nota") and v is not None}
    quem = mudancas.get("quem") or {}
    if "prazo_data" in mudancas:  # "" ou None volta para a data calculada
        nova = mudancas["prazo_data"] or None
        campos["prazo_data_editada"] = nova
        campos["prazo_definido_por"] = quem.get("id") if nova else None
        campos["prazo_definido_nome"] = quem.get("nome") if nova else None
        campos["prazo_definido_em"] = mudancas.get("agora") if nova else None
        if "prazo_confirmado" not in mudancas:  # data nova: a confirmação anterior não vale mais
            mudancas = {**mudancas, "prazo_confirmado": False}
    if "prazo_confirmado" in mudancas:
        data = None
        if mudancas["prazo_confirmado"]:
            if "prazo_data_editada" in campos:
                data = campos["prazo_data_editada"]
            else:
                data = _prazo_do_escritorio(conn, perfil_id, [pub_id]).get(pub_id, {}).get("prazo_data_editada")
            if not data:
                row = conn.execute("SELECT prazo_data FROM publicacoes WHERE id=?", (pub_id,)).fetchone()
                data = row["prazo_data"] if row else None
        campos["prazo_confirmado_data"] = data
        campos["prazo_confirmado_por"] = quem.get("id") if data else None
        campos["prazo_confirmado_nome"] = quem.get("nome") if data else None
        campos["prazo_confirmado_em"] = mudancas.get("agora") if data else None
    if not campos:
        return conn.execute(
            "SELECT 1 FROM perfil_publicacao WHERE perfil_id=? AND publicacao_id=?", (perfil_id, pub_id)
        ).fetchone() is not None
    sets = ", ".join(f"{k}=:{k}" for k in campos)
    valores = {k: (int(v) if isinstance(v, bool) else v) for k, v in campos.items()}
    cur = conn.execute(
        f"UPDATE perfil_publicacao SET {sets} WHERE perfil_id=:perfil AND publicacao_id=:pub",
        {**valores, "perfil": perfil_id, "pub": pub_id},
    )
    mudou = cur.rowcount > 0
    prazo = {k: v for k, v in valores.items() if k.startswith("prazo_")}
    if prazo:  # prazo definido/confirmado vale para todo o escritório (também pela publicação da colega)
        colegas = [x for x in perfis_do_escritorio(conn, perfil_id) if x != perfil_id]
        if colegas:
            sets_prazo = ", ".join(f"{k}=:{k}" for k in prazo)
            mudou = conn.execute(
                f"UPDATE perfil_publicacao SET {sets_prazo} WHERE publicacao_id=:pub"
                f" AND perfil_id IN ({','.join(str(int(x)) for x in colegas)})",
                {**prazo, "pub": pub_id},
            ).rowcount > 0 or mudou
    if campos.get("favorita") is False:  # deixou de ser "Salva": sai de todas as pastas
        conn.execute("DELETE FROM pasta_publicacao WHERE perfil_id=? AND publicacao_id=?", (perfil_id, pub_id))
    conn.commit()
    return mudou


def marcar_todas_lidas(conn: sqlite3.Connection, perfil_id: int, data: str | None) -> int:
    sql = "UPDATE perfil_publicacao SET lida=1 WHERE perfil_id=? AND lida=0"
    args: list[Any] = [perfil_id]
    if data:
        sql += " AND publicacao_id IN (SELECT id FROM publicacoes WHERE data_disponibilizacao=?)"
        args.append(data)
    cur = conn.execute(sql, args)
    conn.commit()
    return cur.rowcount


def publicacoes_por_ids(conn: sqlite3.Connection, perfil_id: int, ids: list[int]) -> list[dict[str, Any]]:
    if not ids:
        return []
    marcas = ",".join(f":i{n}" for n in range(len(ids)))
    args: dict[str, Any] = {"perfil": perfil_id, **{f"i{n}": v for n, v in enumerate(ids)}}
    sql = _PUB_SQL + f" WHERE pub.id IN ({marcas}) ORDER BY pub.data_disponibilizacao DESC, pub.id DESC"
    return _com_anexos(conn, perfil_id, [_pub(r) for r in conn.execute(sql, args)])


def soltar_antigas_do_perfil(conn: sqlite3.Connection, antes_de: str) -> int:
    """Tira do perfil as publicações com `data_disponibilizacao` anterior a `antes_de` (AAAA-MM-DD) que o advogado
    não guardou: fora de Salvas (favorita), sem nota, anotação nem anexo. Pastas só têm salvas, então não contam.
    Devolve quantos vínculos saíram; a publicação em si sai depois em `limpar_buscas_antigas`."""
    cur = conn.execute(
        """DELETE FROM perfil_publicacao
           WHERE favorita = 0 AND nota = ''
             AND publicacao_id IN (SELECT id FROM publicacoes WHERE data_disponibilizacao < ?)
             AND NOT EXISTS (SELECT 1 FROM anotacoes a WHERE a.perfil_id = perfil_publicacao.perfil_id
                             AND a.publicacao_id = perfil_publicacao.publicacao_id)
             AND NOT EXISTS (SELECT 1 FROM anexos x WHERE x.perfil_id = perfil_publicacao.perfil_id
                             AND x.publicacao_id = perfil_publicacao.publicacao_id)
             AND NOT EXISTS (SELECT 1 FROM pasta_publicacao pp WHERE pp.perfil_id = perfil_publicacao.perfil_id
                             AND pp.publicacao_id = perfil_publicacao.publicacao_id)""",
        (antes_de,),
    )
    conn.commit()
    return cur.rowcount


def limpar_buscas_antigas(conn: sqlite3.Connection, antes_de: str) -> int:
    """Apaga publicações que não estão em nenhum perfil e já são antigas: entraram no servidor (`criado_em`) antes
    de `antes_de` (data/hora ISO). Ficam as de processos e clientes acompanhados por alguém e as de resumos
    gerados a partir da data de `antes_de` (resumo mais antigo mostra só o que sobrou)."""
    linhas = conn.execute(
        """SELECT id, texto, numero_processo, orgao, classe, tribunal FROM publicacoes
           WHERE criado_em < ? AND id NOT IN (SELECT publicacao_id FROM perfil_publicacao)
             AND id NOT IN (SELECT value FROM resumos, json_each(resumos.ids_json)
                            WHERE resumos.data >= substr(?, 1, 10))
             AND numero_processo NOT IN (SELECT numero_processo FROM processos_acompanhados)
             AND NOT EXISTS (SELECT 1 FROM clientes c
                             WHERE sem_acento(publicacoes.destinatarios_json) LIKE '%' || c.nome_busca || '%')""",
        (antes_de, antes_de),
    ).fetchall()
    for r in linhas:
        conn.execute(
            "INSERT INTO publicacoes_fts(publicacoes_fts, rowid, texto, numero_processo, orgao, classe, tribunal)"
            " VALUES('delete', ?, ?, ?, ?, ?, ?)",
            (r["id"], r["texto"], _proc_fts(r["numero_processo"]), r["orgao"], r["classe"], r["tribunal"]),
        )
        conn.execute("DELETE FROM publicacoes WHERE id=?", (r["id"],))
    conn.commit()
    return len(linhas)


def origem_documento(conn: sqlite3.Connection, pub_id: int) -> tuple[str, str] | None:
    """(hash, link) guardados da comunicação, para baixar o documento original."""
    r = conn.execute("SELECT hash, link FROM publicacoes WHERE id=?", (pub_id,)).fetchone()
    return (r["hash"] or "", r["link"] or "") if r else None
