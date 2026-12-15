"""Resumos diários e controle das execuções automáticas."""
from __future__ import annotations

import json
import sqlite3
from typing import Any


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


def ids_ultimas_24h(conn: sqlite3.Connection, perfil_id: int, desde_data: str, desde_encontrada: str,
                    limite_data: str) -> list[int]:
    """Publicações disponibilizadas a partir de `desde_data` (ontem) ou encontradas depois de `desde_encontrada`
    (24 horas atrás) com data a partir de `limite_data` (para o 1º sync de 30 dias não entrar inteiro)."""
    sql = """SELECT pub.id FROM publicacoes pub JOIN perfil_publicacao pp
               ON pp.publicacao_id = pub.id AND pp.perfil_id = ?
             WHERE pub.data_disponibilizacao >= ?
                OR (pp.encontrada_em > ? AND pub.data_disponibilizacao >= ?)
             ORDER BY pub.data_disponibilizacao DESC, pub.id DESC"""
    return [r[0] for r in conn.execute(sql, (perfil_id, desde_data, desde_encontrada, limite_data))]


def ids_encontradas_desde(conn: sqlite3.Connection, perfil_id: int, desde: str, limite_data: str) -> list[int]:
    """Publicações encontradas depois de `desde` (o último aviso), com data a partir de `limite_data`."""
    sql = """SELECT pub.id FROM publicacoes pub JOIN perfil_publicacao pp
               ON pp.publicacao_id = pub.id AND pp.perfil_id = ?
             WHERE pp.encontrada_em > ? AND pub.data_disponibilizacao >= ?
             ORDER BY pub.data_disponibilizacao DESC, pub.id DESC"""
    return [r[0] for r in conn.execute(sql, (perfil_id, desde, limite_data))]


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

