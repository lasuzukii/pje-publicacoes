"""Processos e clientes acompanhados (aba Salvas > Processos e Clientes)."""
from __future__ import annotations

import json
import sqlite3
from typing import Any

from ..texto import corrigir_caixa, sem_acento, so_digitos


def nome_de_busca(nome: str) -> str:
    """Forma usada para achar o cliente entre os destinatários: sem acento, minúsculo, espaços simples."""
    return " ".join(sem_acento(nome).split())


def _resumo_processo(conn: sqlite3.Connection, numero: str) -> dict[str, Any]:
    """Dados do processo tirados da publicação mais recente que o servidor conhece."""
    r = conn.execute(
        """SELECT numero_processo_mascara, tribunal, classe, orgao, destinatarios_json, data_disponibilizacao,
                  (SELECT COUNT(*) FROM publicacoes x WHERE x.numero_processo = p.numero_processo) AS total
           FROM publicacoes p WHERE numero_processo=? ORDER BY data_disponibilizacao DESC, id DESC LIMIT 1""",
        (numero,),
    ).fetchone()
    if r is None:
        from ..pje_client import mascara_cnj

        return {"numero_processo": numero, "numero_processo_mascara": mascara_cnj(numero), "tribunal": "",
                "classe": "", "orgao": "", "partes": [], "total": 0, "ultima_data": None}
    partes = [corrigir_caixa(d.get("nome")) for d in json.loads(r["destinatarios_json"] or "[]")]
    return {"numero_processo": numero, "numero_processo_mascara": r["numero_processo_mascara"],
            "tribunal": r["tribunal"], "classe": corrigir_caixa(r["classe"]), "orgao": corrigir_caixa(r["orgao"]),
            "partes": [p for p in partes if p][:6], "total": r["total"], "ultima_data": r["data_disponibilizacao"]}


def listar_processos(conn: sqlite3.Connection, perfil_id: int) -> list[dict[str, Any]]:
    """Processos acompanhados, com a publicação mais recente primeiro."""
    saida = [
        {**_resumo_processo(conn, r["numero_processo"]), "criado_em": r["criado_em"]}
        for r in conn.execute(
            "SELECT numero_processo, criado_em FROM processos_acompanhados WHERE perfil_id=?", (perfil_id,)
        )
    ]
    return sorted(saida, key=lambda p: (p["ultima_data"] or "", p["criado_em"]), reverse=True)


def obter_processo(conn: sqlite3.Connection, perfil_id: int, numero: str) -> dict[str, Any] | None:
    return next((p for p in listar_processos(conn, perfil_id) if p["numero_processo"] == so_digitos(numero)), None)


def numeros_acompanhados(conn: sqlite3.Connection, perfil_id: int) -> list[str]:
    return [r[0] for r in conn.execute(
        "SELECT numero_processo FROM processos_acompanhados WHERE perfil_id=? ORDER BY criado_em", (perfil_id,))]


def acompanhar_processo(conn: sqlite3.Connection, perfil_id: int, numero: str, agora: str) -> None:
    conn.execute(
        "INSERT OR IGNORE INTO processos_acompanhados (perfil_id, numero_processo, criado_em) VALUES (?,?,?)",
        (perfil_id, so_digitos(numero), agora),
    )
    conn.commit()


def deixar_processo(conn: sqlite3.Connection, perfil_id: int, numero: str) -> bool:
    cur = conn.execute(
        "DELETE FROM processos_acompanhados WHERE perfil_id=? AND numero_processo=?", (perfil_id, so_digitos(numero))
    )
    conn.commit()
    return cur.rowcount > 0


# Processos em que o advogado do perfil atua: alguma publicação do processo está no perfil (achada pela OAB ou
# pelo nome dele) ou traz o advogado entre os `advogados` (mesma OAB, ou o mesmo nome quando o perfil não tem OAB).
# Parâmetros: :perfil, :adv_oab, :adv_uf, :adv_nome (ver `args_do_advogado`).
SQL_PROCESSOS_DO_ADVOGADO = """
    SELECT x.numero_processo FROM publicacoes x
    WHERE x.numero_processo != '' AND (
        EXISTS (SELECT 1 FROM perfil_publicacao px WHERE px.publicacao_id = x.id AND px.perfil_id = :perfil)
        OR EXISTS (SELECT 1 FROM json_each(x.advogados_json) a WHERE
            (:adv_oab != '' AND ltrim(json_extract(a.value, '$.numero_oab'), '0') = :adv_oab
                AND (:adv_uf = '' OR upper(COALESCE(json_extract(a.value, '$.uf_oab'), '')) = :adv_uf))
            OR (:adv_oab = '' AND :adv_nome != ''
                AND sem_acento(COALESCE(json_extract(a.value, '$.nome'), '')) = :adv_nome)))"""


def args_do_advogado(conn: sqlite3.Connection, perfil_id: int) -> dict[str, Any]:
    """Parâmetros de `SQL_PROCESSOS_DO_ADVOGADO` para o perfil."""
    r = conn.execute("SELECT nome, oab_numero, oab_uf FROM perfis WHERE id=?", (perfil_id,)).fetchone()
    oab = so_digitos(r["oab_numero"] if r else "").lstrip("0")
    return {"perfil": perfil_id, "adv_oab": oab, "adv_uf": (r["oab_uf"] if r else "").strip().upper(),
            "adv_nome": nome_de_busca(r["nome"] if r else "")}


def processos_do_cliente(conn: sqlite3.Connection, perfil_id: int, nome_busca: str) -> list[dict[str, Any]]:
    """Processos em que o cliente aparece como parte (destinatário) e o advogado do perfil atua, do mais recente
    para o mais antigo. Processos do cliente com outros advogados não entram."""
    acompanhados = set(numeros_acompanhados(conn, perfil_id))
    por_numero: dict[str, dict[str, Any]] = {}
    for r in conn.execute(
        f"""SELECT numero_processo, numero_processo_mascara, tribunal, classe, data_disponibilizacao FROM publicacoes
           WHERE numero_processo != '' AND sem_acento(destinatarios_json) LIKE :cliente
             AND numero_processo IN ({SQL_PROCESSOS_DO_ADVOGADO})
           ORDER BY data_disponibilizacao DESC, id DESC""",
        {"cliente": f"%{nome_busca}%", **args_do_advogado(conn, perfil_id)},
    ):
        p = por_numero.get(r["numero_processo"])
        if p is None:
            por_numero[r["numero_processo"]] = {
                "numero_processo": r["numero_processo"], "numero_processo_mascara": r["numero_processo_mascara"],
                "tribunal": r["tribunal"], "classe": corrigir_caixa(r["classe"]), "total": 1,
                "ultima_data": r["data_disponibilizacao"], "acompanhado": r["numero_processo"] in acompanhados,
            }
        else:
            p["total"] += 1
    return list(por_numero.values())


def _cliente(conn: sqlite3.Connection, perfil_id: int, r: sqlite3.Row) -> dict[str, Any]:
    processos = processos_do_cliente(conn, perfil_id, r["nome_busca"])
    return {"id": r["id"], "nome": r["nome"], "criado_em": r["criado_em"], "processos": processos,
            "total": sum(p["total"] for p in processos),
            "ultima_data": processos[0]["ultima_data"] if processos else None}


def listar_clientes(conn: sqlite3.Connection, perfil_id: int) -> list[dict[str, Any]]:
    """Clientes acompanhados, em ordem alfabética."""
    rows = conn.execute(
        "SELECT id, nome, nome_busca, criado_em FROM clientes WHERE perfil_id=? ORDER BY nome_busca", (perfil_id,)
    ).fetchall()
    return [_cliente(conn, perfil_id, r) for r in rows]


def obter_cliente(conn: sqlite3.Connection, perfil_id: int, cliente_id: int) -> dict[str, Any] | None:
    r = conn.execute(
        "SELECT id, nome, nome_busca, criado_em FROM clientes WHERE perfil_id=? AND id=?", (perfil_id, cliente_id)
    ).fetchone()
    return _cliente(conn, perfil_id, r) if r else None


def nome_busca_do_cliente(conn: sqlite3.Connection, perfil_id: int, cliente_id: int) -> str | None:
    r = conn.execute("SELECT nome_busca FROM clientes WHERE perfil_id=? AND id=?", (perfil_id, cliente_id)).fetchone()
    return r[0] if r else None


def nomes_de_clientes(conn: sqlite3.Connection, perfil_id: int) -> list[str]:
    return [r[0] for r in conn.execute("SELECT nome FROM clientes WHERE perfil_id=? ORDER BY id", (perfil_id,))]


def acompanhar_cliente(conn: sqlite3.Connection, perfil_id: int, nome: str, agora: str) -> int:
    """Cria (ou devolve o já existente, sem diferenciar acento/maiúsculas) e devolve o id."""
    chave = nome_de_busca(nome)
    conn.execute(
        "INSERT OR IGNORE INTO clientes (perfil_id, nome, nome_busca, criado_em) VALUES (?,?,?,?)",
        (perfil_id, nome, chave, agora),
    )
    conn.commit()
    return int(conn.execute(
        "SELECT id FROM clientes WHERE perfil_id=? AND nome_busca=?", (perfil_id, chave)).fetchone()[0])


def deixar_cliente(conn: sqlite3.Connection, perfil_id: int, cliente_id: int) -> bool:
    cur = conn.execute("DELETE FROM clientes WHERE perfil_id=? AND id=?", (perfil_id, cliente_id))
    conn.commit()
    return cur.rowcount > 0


# --- Situação do processo (ficha do processo no detalhe da publicação) ---

_CAMPOS_SITUACAO = ("status", "fase", "decisao", "encerramento")


def obter_situacao(conn: sqlite3.Connection, perfil_ids: list[int], numero: str) -> dict[str, Any]:
    """Situação do processo para o escritório: vale a definida mais recentemente por qualquer um dos [perfil_ids]."""
    numero = so_digitos(numero)
    marcas = ",".join("?" * len(perfil_ids))
    r = conn.execute(
        f"""SELECT status, fase, decisao, encerramento, definido_por, definido_nome, definido_em
            FROM situacoes_processo WHERE numero_processo=? AND perfil_id IN ({marcas})
            ORDER BY definido_em DESC LIMIT 1""",
        (numero, *perfil_ids),
    ).fetchone()
    if r is None:
        return {"numero_processo": numero, "status": "", "fase": "", "decisao": "", "encerramento": None,
                "definido_por": None, "definido_em": None}
    quem = {"id": r["definido_por"] or "", "nome": r["definido_nome"] or ""} \
        if (r["definido_por"] or r["definido_nome"]) else None
    return {"numero_processo": numero, "status": r["status"], "fase": r["fase"], "decisao": r["decisao"],
            "encerramento": r["encerramento"], "definido_por": quem, "definido_em": r["definido_em"]}


def definir_situacao(conn: sqlite3.Connection, perfil_ids: list[int], numero: str, dados: dict[str, Any],
                     quem: dict[str, str] | None, agora: str) -> None:
    """Grava a mesma situação para todos os [perfil_ids] (o escritório). Tudo vazio apaga."""
    numero = so_digitos(numero)
    vazio = not any(dados.get(c) for c in _CAMPOS_SITUACAO)
    for pid in perfil_ids:
        if vazio:
            conn.execute("DELETE FROM situacoes_processo WHERE perfil_id=? AND numero_processo=?", (pid, numero))
            continue
        conn.execute(
            """INSERT INTO situacoes_processo (perfil_id, numero_processo, status, fase, decisao, encerramento,
                                               definido_por, definido_nome, definido_em)
               VALUES (?,?,?,?,?,?,?,?,?)
               ON CONFLICT(perfil_id, numero_processo) DO UPDATE SET status=excluded.status, fase=excluded.fase,
                 decisao=excluded.decisao, encerramento=excluded.encerramento, definido_por=excluded.definido_por,
                 definido_nome=excluded.definido_nome, definido_em=excluded.definido_em""",
            (pid, numero, dados.get("status") or "", dados.get("fase") or "", dados.get("decisao") or "",
             dados.get("encerramento"), (quem or {}).get("id"), (quem or {}).get("nome"), agora),
        )
    conn.commit()
