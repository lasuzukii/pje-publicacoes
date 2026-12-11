"""Acesso ao banco (SQL). Funções recebem a conexão e devolvem dicts no formato de docs/API.md."""
from __future__ import annotations

import json
import re
import sqlite3
from typing import Any, Iterable

from .pje_client import so_digitos
from .services.estagiarios import prazo_info

# ------------------------------------------------------------------- perfis

_PERFIL_SQL = """
SELECT p.*,
  (SELECT COUNT(*) FROM perfil_publicacao pp WHERE pp.perfil_id = p.id) AS total,
  (SELECT COUNT(*) FROM perfil_publicacao pp WHERE pp.perfil_id = p.id AND pp.lida = 0) AS nao_lidas
FROM perfis p
"""


def _perfil(row: sqlite3.Row | None) -> dict[str, Any] | None:
    if row is None:
        return None
    d = dict(row)
    d["receber_email"] = bool(d["receber_email"])
    return d


def marcar_email_enviado(conn: sqlite3.Connection, perfil_id: int, agora: str) -> None:
    conn.execute("UPDATE perfis SET ultimo_email_em=? WHERE id=?", (agora, perfil_id))
    conn.commit()


def execucao_perfil_feita(conn: sqlite3.Connection, perfil_id: int, data: str) -> bool:
    return conn.execute(
        "SELECT 1 FROM execucoes_perfil WHERE perfil_id=? AND data=?", (perfil_id, data)
    ).fetchone() is not None


def registrar_execucao_perfil(conn: sqlite3.Connection, perfil_id: int, data: str, agora: str) -> None:
    conn.execute("INSERT OR REPLACE INTO execucoes_perfil (perfil_id, data, concluida_em) VALUES (?,?,?)",
                 (perfil_id, data, agora))
    conn.commit()


def listar_perfis(conn: sqlite3.Connection) -> list[dict[str, Any]]:
    return [_perfil(r) for r in conn.execute(_PERFIL_SQL + " ORDER BY p.nome COLLATE NOCASE")]  # type: ignore[misc]


def obter_perfil(conn: sqlite3.Connection, perfil_id: int) -> dict[str, Any] | None:
    return _perfil(conn.execute(_PERFIL_SQL + " WHERE p.id = ?", (perfil_id,)).fetchone())


def criar_perfil(conn: sqlite3.Connection, dados: dict[str, Any], agora: str) -> int:
    cur = conn.execute(
        "INSERT INTO perfis (nome, oab_numero, oab_uf, email, receber_email, estagiario_nome, estagiario_icone,"
        " estagiario_cor, resumo_hora, criado_em) VALUES (?,?,?,?,?,?,?,?,?,?)",
        (dados["nome"], dados["oab_numero"], dados["oab_uf"], dados["email"], int(dados["receber_email"]),
         dados.get("estagiario_nome") or "Pedro", dados.get("estagiario_icone") or "penteado",
         dados.get("estagiario_cor") or "marinho", dados.get("resumo_hora") or "07:00", agora),
    )
    conn.commit()
    return int(cur.lastrowid)  # type: ignore[arg-type]


def atualizar_perfil(conn: sqlite3.Connection, perfil_id: int, dados: dict[str, Any]) -> None:
    conn.execute(
        "UPDATE perfis SET nome=?, oab_numero=?, oab_uf=?, email=?, receber_email=?,"
        " estagiario_nome=COALESCE(?, estagiario_nome), estagiario_icone=COALESCE(?, estagiario_icone),"
        " estagiario_cor=COALESCE(?, estagiario_cor), resumo_hora=COALESCE(?, resumo_hora) WHERE id=?",
        (dados["nome"], dados["oab_numero"], dados["oab_uf"], dados["email"], int(dados["receber_email"]),
         dados.get("estagiario_nome"), dados.get("estagiario_icone"), dados.get("estagiario_cor"),
         dados.get("resumo_hora"), perfil_id),
    )
    conn.commit()


def apagar_perfil(conn: sqlite3.Connection, perfil_id: int) -> None:
    conn.execute("DELETE FROM perfis WHERE id=?", (perfil_id,))
    conn.commit()


def marcar_sincronizado(conn: sqlite3.Connection, perfil_id: int, agora: str) -> None:
    conn.execute("UPDATE perfis SET ultima_sincronizacao=? WHERE id=?", (agora, perfil_id))
    conn.commit()


# -------------------------------------------------------------- publicações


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
        info = prazo_info(p["texto"], p["data_disponibilizacao"])
        conn.execute(
            """INSERT INTO publicacoes (id, data_disponibilizacao, tribunal, tipo_comunicacao, orgao, numero_processo,
                 numero_processo_mascara, classe, tipo_documento, link, texto_html, texto, destinatarios_json, advogados_json,
                 prazo_tipo, prazo_rotulo, prazo_data, prazo_estimada, prazo_calculado)
               VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,1)
               ON CONFLICT(id) DO UPDATE SET data_disponibilizacao=excluded.data_disponibilizacao,
                 tribunal=excluded.tribunal, tipo_comunicacao=excluded.tipo_comunicacao, orgao=excluded.orgao,
                 numero_processo=excluded.numero_processo, numero_processo_mascara=excluded.numero_processo_mascara,
                 classe=excluded.classe, tipo_documento=excluded.tipo_documento, link=excluded.link,
                 texto_html=excluded.texto_html, texto=excluded.texto,
                 destinatarios_json=excluded.destinatarios_json, advogados_json=excluded.advogados_json,
                 prazo_tipo=excluded.prazo_tipo, prazo_rotulo=excluded.prazo_rotulo, prazo_data=excluded.prazo_data,
                 prazo_estimada=excluded.prazo_estimada, prazo_calculado=1""",
            (p["id"], p["data_disponibilizacao"], p["tribunal"], p["tipo_comunicacao"], p["orgao"], p["numero_processo"],
             p["numero_processo_mascara"], p["classe"], p["tipo_documento"], p["link"], p["texto_html"], p["texto"],
             json.dumps(p["destinatarios"], ensure_ascii=False), json.dumps(p["advogados"], ensure_ascii=False),
             info and info["tipo"], info and info["rotulo"], info and info["data"],
             None if not info else int(info["estimada"])),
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
       (SELECT group_concat(pasta_id) FROM (SELECT pasta_id FROM pasta_publicacao x
          WHERE x.publicacao_id = pub.id AND x.perfil_id = :perfil ORDER BY pasta_id)) AS pastas_csv
FROM publicacoes pub
LEFT JOIN perfil_publicacao pp ON pp.publicacao_id = pub.id AND pp.perfil_id = :perfil
"""


def _pub(row: sqlite3.Row) -> dict[str, Any]:
    d = dict(row)
    pastas = d.get("pastas_csv")
    return {
        "id": d["id"],
        "data_disponibilizacao": d["data_disponibilizacao"],
        "tribunal": d["tribunal"],
        "tipo_comunicacao": d["tipo_comunicacao"],
        "orgao": d["orgao"],
        "numero_processo": d["numero_processo"],
        "numero_processo_mascara": d["numero_processo_mascara"],
        "classe": d["classe"],
        "tipo_documento": d["tipo_documento"],
        "link": d["link"],
        "texto": d["texto"],
        "texto_html": d["texto_html"],
        "destinatarios": json.loads(d["destinatarios_json"] or "[]"),
        "advogados": json.loads(d["advogados_json"] or "[]"),
        "lida": bool(d["lida"]),
        "favorita": bool(d["favorita"]),
        "nota": d["nota"] or "",
        "salva": bool(d["salva"]),
        "pastas": [int(x) for x in pastas.split(",")] if pastas else [],
        "anexos": [],
        "prazo": None if not d.get("prazo_tipo") else {
            "tipo": d["prazo_tipo"], "rotulo": d["prazo_rotulo"], "data": d["prazo_data"],
            "estimada": bool(d["prazo_estimada"]),
        },
    }


def obter_publicacao(conn: sqlite3.Connection, perfil_id: int, pub_id: int) -> dict[str, Any] | None:
    row = conn.execute(_PUB_SQL + " WHERE pub.id = :id", {"perfil": perfil_id, "id": pub_id}).fetchone()
    return _com_anexos(conn, perfil_id, [_pub(row)])[0] if row else None


def _com_anexos(conn: sqlite3.Connection, perfil_id: int, itens: list[dict[str, Any]]) -> list[dict[str, Any]]:
    if not itens:
        return itens
    marcas = ",".join("?" * len(itens))
    por_pub: dict[int, list[dict[str, Any]]] = {}
    for r in conn.execute(
        f"SELECT id, publicacao_id, nome, tipo, tamanho, criado_em FROM anexos WHERE perfil_id=?"
        f" AND publicacao_id IN ({marcas}) ORDER BY id",
        (perfil_id, *[i["id"] for i in itens]),
    ):
        d = dict(r)
        por_pub.setdefault(d.pop("publicacao_id"), []).append(d)
    for i in itens:
        i["anexos"] = por_pub.get(i["id"], [])
    return itens


def listar_anexos(conn: sqlite3.Connection, perfil_id: int, pub_id: int) -> list[sqlite3.Row]:
    return conn.execute(
        "SELECT * FROM anexos WHERE perfil_id=? AND publicacao_id=? ORDER BY id", (perfil_id, pub_id)
    ).fetchall()


def obter_anexo(conn: sqlite3.Connection, perfil_id: int, pub_id: int, anexo_id: int) -> sqlite3.Row | None:
    return conn.execute(
        "SELECT * FROM anexos WHERE id=? AND perfil_id=? AND publicacao_id=?", (anexo_id, perfil_id, pub_id)
    ).fetchone()


def criar_anexo(conn: sqlite3.Connection, perfil_id: int, pub_id: int, nome: str, tipo: str, tamanho: int,
                arquivo: str, agora: str) -> int:
    cur = conn.execute(
        "INSERT INTO anexos (perfil_id, publicacao_id, nome, tipo, tamanho, arquivo, criado_em) VALUES (?,?,?,?,?,?,?)",
        (perfil_id, pub_id, nome, tipo, tamanho, arquivo, agora),
    )
    conn.commit()
    return int(cur.lastrowid)  # type: ignore[arg-type]


def apagar_anexo(conn: sqlite3.Connection, anexo_id: int) -> None:
    conn.execute("DELETE FROM anexos WHERE id=?", (anexo_id,))
    conn.commit()


def anotar_salvas(conn: sqlite3.Connection, perfil_id: int | None, itens: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Completa itens vindos do PJe com lida/favorita/nota/salva do perfil."""
    estados: dict[int, sqlite3.Row] = {}
    if perfil_id is not None and itens:
        ids = [i["id"] for i in itens]
        marcas = ",".join("?" * len(ids))
        for r in conn.execute(
            f"SELECT * FROM perfil_publicacao WHERE perfil_id=? AND publicacao_id IN ({marcas})", (perfil_id, *ids)
        ):
            estados[r["publicacao_id"]] = r
    saida = []
    for i in itens:
        e = estados.get(i["id"])
        pastas = [r[0] for r in conn.execute(
            "SELECT pasta_id FROM pasta_publicacao WHERE perfil_id=? AND publicacao_id=? ORDER BY pasta_id",
            (perfil_id, i["id"]))] if e is not None else []
        saida.append({**i, "lida": bool(e and e["lida"]), "favorita": bool(e and e["favorita"]),
                      "nota": (e["nota"] if e else "") or "", "salva": e is not None, "pastas": pastas, "anexos": [],
                      "prazo": prazo_info(i["texto"], i["data_disponibilizacao"])})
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
    ordem: str = "data_desc",
    hoje: str | None = None,
    pagina: int = 1,
    itens_por_pagina: int = 20,
) -> dict[str, Any]:
    where = ["pp.perfil_id = :perfil"]
    args: dict[str, Any] = {"perfil": perfil_id}
    consulta = montar_consulta_fts(q)
    if consulta:
        where.append("pub.rowid IN (SELECT rowid FROM publicacoes_fts WHERE publicacoes_fts MATCH :q)")
        args["q"] = consulta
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
        where.append("pp.lida = 0")
    if somente_favoritas:
        where.append("pp.favorita = 1")
    if pasta_id is not None:
        where.append("pub.id IN (SELECT publicacao_id FROM pasta_publicacao WHERE pasta_id = :pasta AND perfil_id = :perfil)")
        args["pasta"] = pasta_id
    if sem_pasta:
        where.append("pp.favorita = 1 AND pub.id NOT IN (SELECT publicacao_id FROM pasta_publicacao WHERE perfil_id = :perfil)")
    if ordem == "prazo":
        where.append("pub.prazo_data >= :hoje")
        args["hoje"] = hoje
    ordenacao = {
        "data_asc": "pub.data_disponibilizacao ASC, pub.id ASC",
        "prazo": "pub.prazo_data ASC, pub.data_disponibilizacao DESC, pub.id DESC",
    }.get(ordem, "pub.data_disponibilizacao DESC, pub.id DESC")
    base = _PUB_SQL.replace("LEFT JOIN", "JOIN") + " WHERE " + " AND ".join(where)
    total = conn.execute(f"SELECT COUNT(*) FROM ({base})", args).fetchone()[0]
    args["lim"] = itens_por_pagina
    args["off"] = (pagina - 1) * itens_por_pagina
    rows = conn.execute(base + f" ORDER BY {ordenacao} LIMIT :lim OFFSET :off", args)
    itens = _com_anexos(conn, perfil_id, [_pub(r) for r in rows])
    return {"itens": itens, "pagina": pagina, "itens_por_pagina": itens_por_pagina, "total": total,
            "tem_mais": pagina * itens_por_pagina < total}


def atualizar_marcas(conn: sqlite3.Connection, perfil_id: int, pub_id: int, mudancas: dict[str, Any]) -> bool:
    campos = {k: v for k, v in mudancas.items() if k in ("lida", "favorita", "nota") and v is not None}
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
    if campos.get("favorita") is False:  # deixou de ser "Salva": sai de todas as pastas
        conn.execute("DELETE FROM pasta_publicacao WHERE perfil_id=? AND publicacao_id=?", (perfil_id, pub_id))
    conn.commit()
    return cur.rowcount > 0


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


# ------------------------------------------------------------------- resumos


def obter_resumo(conn: sqlite3.Connection, perfil_id: int, data: str) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM resumos WHERE perfil_id=? AND data=?", (perfil_id, data)).fetchone()


def ultimo_resumo_antes(conn: sqlite3.Connection, perfil_id: int, data: str) -> sqlite3.Row | None:
    return conn.execute(
        "SELECT * FROM resumos WHERE perfil_id=? AND data<? ORDER BY data DESC LIMIT 1", (perfil_id, data)
    ).fetchone()


def ids_para_resumo(conn: sqlite3.Connection, perfil_id: int, data: str, desde: str | None) -> list[int]:
    """Publicações do dia `data` + as encontradas depois do último resumo (`desde`)."""
    sql = """SELECT pub.id FROM publicacoes pub JOIN perfil_publicacao pp
               ON pp.publicacao_id = pub.id AND pp.perfil_id = ?
             WHERE pub.data_disponibilizacao = ?"""
    args: list[Any] = [perfil_id, data]
    if desde:
        sql += " OR (pp.perfil_id = ? AND pp.encontrada_em > ? AND pub.data_disponibilizacao <= ?)"
        args += [perfil_id, desde, data]
    sql += " ORDER BY pub.data_disponibilizacao DESC, pub.id DESC"
    return [r[0] for r in conn.execute(sql, args)]


def gravar_resumo(conn: sqlite3.Connection, perfil_id: int, data: str, ids: list[int], novas: int, agora: str) -> None:
    conn.execute(
        """INSERT INTO resumos (perfil_id, data, total, novas, ids_json, criado_em) VALUES (?,?,?,?,?,?)
           ON CONFLICT(perfil_id, data) DO UPDATE SET total=excluded.total, novas=excluded.novas,
             ids_json=excluded.ids_json, criado_em=excluded.criado_em""",
        (perfil_id, data, len(ids), novas, json.dumps(ids), agora),
    )
    conn.commit()


def marcar_resumo_enviado(conn: sqlite3.Connection, perfil_id: int, data: str, agora: str) -> None:
    conn.execute("UPDATE resumos SET enviado_email_em=? WHERE perfil_id=? AND data=?", (agora, perfil_id, data))
    conn.commit()


def execucao_feita(conn: sqlite3.Connection, data: str) -> bool:
    return conn.execute("SELECT 1 FROM execucoes_resumo WHERE data=?", (data,)).fetchone() is not None


def registrar_execucao(conn: sqlite3.Connection, data: str, agora: str) -> None:
    conn.execute("INSERT OR REPLACE INTO execucoes_resumo (data, concluida_em) VALUES (?,?)", (data, agora))
    conn.commit()


def limpar_buscas_antigas(conn: sqlite3.Connection, antes_de: str) -> int:
    """Apaga publicações que vieram só da busca ao vivo (não salvas em nenhum perfil) e já são antigas.

    `antes_de` é uma data/hora ISO comparada com `criado_em` (quando entrou no servidor)."""
    linhas = conn.execute(
        """SELECT id, texto, numero_processo, orgao, classe, tribunal FROM publicacoes
           WHERE criado_em < ? AND id NOT IN (SELECT publicacao_id FROM perfil_publicacao)
             AND id NOT IN (SELECT value FROM resumos, json_each(resumos.ids_json))""",
        (antes_de,),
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


# -------------------------------------------------------------------- pastas


def listar_pastas(conn: sqlite3.Connection, perfil_id: int) -> list[dict[str, Any]]:
    rows = conn.execute(
        """SELECT p.id, p.nome, p.cor, p.criado_em,
                  (SELECT COUNT(*) FROM pasta_publicacao x WHERE x.pasta_id = p.id) AS total
           FROM pastas p WHERE p.perfil_id=? ORDER BY p.nome COLLATE NOCASE""",
        (perfil_id,),
    )
    return [dict(r) for r in rows]


def obter_pasta(conn: sqlite3.Connection, perfil_id: int, pasta_id: int) -> dict[str, Any] | None:
    return next((p for p in listar_pastas(conn, perfil_id) if p["id"] == pasta_id), None)


def nome_pasta_em_uso(conn: sqlite3.Connection, perfil_id: int, nome: str, exceto: int | None = None) -> bool:
    r = conn.execute(
        "SELECT id FROM pastas WHERE perfil_id=? AND nome=? COLLATE NOCASE AND id IS NOT ?", (perfil_id, nome, exceto)
    ).fetchone()
    return r is not None


def criar_pasta(conn: sqlite3.Connection, perfil_id: int, nome: str, cor: str, agora: str) -> int:
    cur = conn.execute(
        "INSERT INTO pastas (perfil_id, nome, cor, criado_em) VALUES (?,?,?,?)", (perfil_id, nome, cor, agora)
    )
    conn.commit()
    return int(cur.lastrowid)  # type: ignore[arg-type]


def atualizar_pasta(conn: sqlite3.Connection, pasta_id: int, nome: str, cor: str) -> None:
    conn.execute("UPDATE pastas SET nome=?, cor=? WHERE id=?", (nome, cor, pasta_id))
    conn.commit()


def apagar_pasta(conn: sqlite3.Connection, pasta_id: int) -> None:
    conn.execute("DELETE FROM pastas WHERE id=?", (pasta_id,))
    conn.commit()


def definir_pastas(conn: sqlite3.Connection, perfil_id: int, pub_id: int, pastas: list[int], agora: str) -> None:
    """Define exatamente em quais pastas a publicação está. Estar em alguma pasta = estar "Salva"."""
    atuais = {r[0] for r in conn.execute(
        "SELECT pasta_id FROM pasta_publicacao WHERE perfil_id=? AND publicacao_id=?", (perfil_id, pub_id))}
    novas = set(pastas)
    for pid in atuais - novas:
        conn.execute("DELETE FROM pasta_publicacao WHERE pasta_id=? AND publicacao_id=?", (pid, pub_id))
    for pid in novas - atuais:
        conn.execute(
            "INSERT INTO pasta_publicacao (pasta_id, perfil_id, publicacao_id, adicionada_em) VALUES (?,?,?,?)",
            (pid, perfil_id, pub_id, agora),
        )
    if novas:
        conn.execute("UPDATE perfil_publicacao SET favorita=1 WHERE perfil_id=? AND publicacao_id=?", (perfil_id, pub_id))
    conn.commit()
