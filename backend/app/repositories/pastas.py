"""Pastas das publicações salvas."""
from __future__ import annotations

import sqlite3
from typing import Any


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
        conn.execute(
            "UPDATE perfil_publicacao SET favorita=1 WHERE perfil_id=? AND publicacao_id=?", (perfil_id, pub_id)
        )
    conn.commit()

