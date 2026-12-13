"""Notificações da pessoa: hoje, quando um colega a menciona com @ numa anotação."""
from __future__ import annotations

import re
import sqlite3
from typing import Any

from ..services.estagiarios import CATEGORIAS, categoria

TRECHO_MAX = 200


def _trecho(texto: str) -> str:
    t = re.sub(r"\s+", " ", texto).strip()
    return t if len(t) <= TRECHO_MAX else t[: TRECHO_MAX - 1].rstrip() + "…"


def notificar_mencoes(conn: sqlite3.Connection, *, escritorio_id: int | None, autor: dict[str, Any] | None,
                      mencoes: list[str], perfil_id: int, pub_id: int, anotacao_id: int, texto: str,
                      agora: str) -> list[int]:
    """Cria uma notificação para cada colega do escritório mencionado (uma só por anotação, mesmo editando).
    Ignora ids de fora do escritório e a própria pessoa. Devolve os ids dos usuários avisados."""
    if not mencoes or escritorio_id is None:
        return []
    autor_id = autor["id"] if autor else None
    avisados: list[int] = []
    for m in dict.fromkeys(mencoes):
        uid = m.removeprefix("u_")
        if not uid.isdigit() or m == autor_id:
            continue
        r = conn.execute("SELECT usuario_id AS id FROM participacoes WHERE usuario_id=? AND escritorio_id=?",
                         (int(uid), escritorio_id)).fetchone()
        if r is None:
            continue
        cur = conn.execute(
            "INSERT OR IGNORE INTO notificacoes (usuario_id, escritorio_id, tipo, autor_id, autor_nome,"
            " perfil_id,"
            " publicacao_id, anotacao_id, trecho, criada_em) VALUES (?, ?, 'mencao', ?, ?, ?, ?, ?, ?, ?)",
            (r["id"], escritorio_id, autor_id, (autor or {}).get("nome") or "", perfil_id, pub_id, anotacao_id,
             _trecho(texto), agora))
        if cur.rowcount:
            avisados.append(r["id"])
    conn.commit()
    return avisados


def _notificacao(r: sqlite3.Row) -> dict[str, Any]:
    cat = r["categoria"] or categoria(r["tipo_comunicacao"] or "")
    partes = [CATEGORIAS.get(cat, "Publicação")]
    if r["tribunal"]:
        partes.append(r["tribunal"])
    if r["numero_processo_mascara"] or r["numero_processo"]:
        partes.append(f"Processo {r['numero_processo_mascara'] or r['numero_processo']}")
    return {
        "id": r["id"], "tipo": r["tipo"], "criada_em": r["criada_em"], "lida": r["lida_em"] is not None,
        "autor": {"id": r["autor_id"], "nome": r["autor_nome"]} if r["autor_id"] else None,
        "perfil_id": r["perfil_id"], "publicacao_id": r["publicacao_id"], "anotacao_id": r["anotacao_id"],
        "texto": r["trecho"], "titulo": " · ".join(partes), "escritorio_id": r["escritorio_id"],
    }


def _do_escritorio(escritorio_id: int | None, prefixo: str = "") -> tuple[str, list[Any]]:
    """Só os avisos de um escritório (os antigos, sem escritório, aparecem em todos)."""
    if escritorio_id is None:
        return "", []
    return f" AND ({prefixo}escritorio_id=? OR {prefixo}escritorio_id IS NULL)", [escritorio_id]


def listar_notificacoes(conn: sqlite3.Connection, usuario_id: int, pagina: int, itens_por_pagina: int,
                        escritorio_id: int | None = None) -> dict[str, Any]:
    f, fa = _do_escritorio(escritorio_id)
    total = conn.execute("SELECT COUNT(*) FROM notificacoes WHERE usuario_id=?" + f,
                         [usuario_id, *fa]).fetchone()[0]
    f2, _ = _do_escritorio(escritorio_id, "n.")
    rows = conn.execute(
        "SELECT n.*, p.categoria, p.tipo_comunicacao, p.tribunal, p.numero_processo, p.numero_processo_mascara"
        " FROM notificacoes n LEFT JOIN publicacoes p ON p.id = n.publicacao_id"
        " WHERE n.usuario_id=?" + f2 + " ORDER BY n.criada_em DESC, n.id DESC LIMIT ? OFFSET ?",
        [usuario_id, *fa, itens_por_pagina, (pagina - 1) * itens_por_pagina]).fetchall()
    return {"itens": [_notificacao(r) for r in rows], "pagina": pagina, "itens_por_pagina": itens_por_pagina,
            "total": total, "tem_mais": pagina * itens_por_pagina < total,
            "nao_lidas": contar_nao_lidas(conn, usuario_id, escritorio_id)}


def contar_nao_lidas(conn: sqlite3.Connection, usuario_id: int, escritorio_id: int | None = None) -> int:
    f, fa = _do_escritorio(escritorio_id)
    return conn.execute("SELECT COUNT(*) FROM notificacoes WHERE usuario_id=? AND lida_em IS NULL" + f,
                        [usuario_id, *fa]).fetchone()[0]


def marcar_notificacoes_lidas(conn: sqlite3.Connection, usuario_id: int, agora: str,
                              notificacao_id: int | None = None, escritorio_id: int | None = None) -> int:
    f, fa = _do_escritorio(escritorio_id)
    sql = "UPDATE notificacoes SET lida_em=? WHERE usuario_id=? AND lida_em IS NULL" + f
    args: list[Any] = [agora, usuario_id, *fa]
    if notificacao_id is not None:
        sql += " AND id=?"
        args.append(notificacao_id)
    cur = conn.execute(sql, args)
    conn.commit()
    return cur.rowcount


def notificacao_existe(conn: sqlite3.Connection, usuario_id: int, notificacao_id: int) -> bool:
    return conn.execute("SELECT 1 FROM notificacoes WHERE id=? AND usuario_id=?",
                        (notificacao_id, usuario_id)).fetchone() is not None
