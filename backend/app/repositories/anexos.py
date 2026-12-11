"""Anexos (fotos e documentos) do comentário."""
from __future__ import annotations

import sqlite3


def listar_anexos(conn: sqlite3.Connection, perfil_id: int, pub_id: int) -> list[sqlite3.Row]:
    return conn.execute(
        "SELECT * FROM anexos WHERE perfil_id=? AND publicacao_id=? ORDER BY id", (perfil_id, pub_id)
    ).fetchall()


def obter_anexo(conn: sqlite3.Connection, perfil_id: int, pub_id: int, anexo_id: int) -> sqlite3.Row | None:
    return conn.execute(
        "SELECT * FROM anexos WHERE id=? AND perfil_id=? AND publicacao_id=?", (anexo_id, perfil_id, pub_id)
    ).fetchone()


def criar_anexo(conn: sqlite3.Connection, perfil_id: int, pub_id: int, nome: str, tipo: str, tamanho: int,
                arquivo: str, agora: str, anotacao_id: int | None = None) -> int:
    cur = conn.execute(
        "INSERT INTO anexos (perfil_id, publicacao_id, nome, tipo, tamanho, arquivo, criado_em, anotacao_id)"
        " VALUES (?,?,?,?,?,?,?,?)",
        (perfil_id, pub_id, nome, tipo, tamanho, arquivo, agora, anotacao_id),
    )
    conn.commit()
    return int(cur.lastrowid)  # type: ignore[arg-type]


def apagar_anexo(conn: sqlite3.Connection, anexo_id: int) -> None:
    conn.execute("DELETE FROM anexos WHERE id=?", (anexo_id,))
    conn.commit()

