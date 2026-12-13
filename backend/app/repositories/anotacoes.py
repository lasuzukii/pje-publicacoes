"""Anotações do advogado numa publicação (várias por publicação, cada uma com seus anexos)."""
from __future__ import annotations

import sqlite3
from typing import Any

from ..contexto import escritorio_aberto


def _anexo(r: sqlite3.Row) -> dict[str, Any]:
    return {"id": r["id"], "nome": r["nome"], "tipo": r["tipo"], "tamanho": r["tamanho"], "criado_em": r["criado_em"],
            "anotacao_id": r["anotacao_id"], "perfil_id": r["perfil_id"]}


def perfis_do_escritorio(conn: sqlite3.Connection, perfil_id: int) -> list[int]:
    """Perfis que dividem anotações com este (ele primeiro): os advogados ligados ao escritório aberto de quem
    pergunta, se este estiver nele. Sem escritório aberto (administração), os de todos os escritórios dele."""
    esc = escritorio_aberto.get()
    if esc is not None:
        if conn.execute("SELECT 1 FROM escritorio_perfis WHERE escritorio_id=? AND perfil_id=?",
                        (esc, perfil_id)).fetchone() is None:
            return [perfil_id]
        linhas = conn.execute("SELECT perfil_id FROM escritorio_perfis WHERE escritorio_id=? AND perfil_id<>?"
                              " ORDER BY perfil_id", (esc, perfil_id))
    else:
        linhas = conn.execute(
            "SELECT DISTINCT b.perfil_id FROM escritorio_perfis a JOIN escritorio_perfis b"
            " ON b.escritorio_id = a.escritorio_id WHERE a.perfil_id=? AND b.perfil_id<>? ORDER BY b.perfil_id",
            (perfil_id, perfil_id))
    return [perfil_id, *(r[0] for r in linhas)]


def anotacoes_de(conn: sqlite3.Connection, perfil_ids: int | list[int], pub_ids: list[int]
                 ) -> dict[int, list[dict[str, Any]]]:
    """{publicacao_id: [Anotacao]} de todos os [perfil_ids], da mais nova para a mais antiga."""
    if not pub_ids:
        return {}
    perfis = [perfil_ids] if isinstance(perfil_ids, int) else perfil_ids
    marcas = ",".join("?" * len(pub_ids))
    linhas = conn.execute(
        f"SELECT * FROM anotacoes WHERE perfil_id IN ({','.join('?' * len(perfis))})"
        f" AND publicacao_id IN ({marcas}) ORDER BY criado_em DESC, id DESC",
        (*perfis, *pub_ids),
    ).fetchall()
    anexos: dict[int, list[dict[str, Any]]] = {}
    if linhas:
        ids = [r["id"] for r in linhas]
        for a in conn.execute(
            f"SELECT * FROM anexos WHERE anotacao_id IN ({','.join('?' * len(ids))}) ORDER BY id", ids
        ):
            anexos.setdefault(a["anotacao_id"], []).append(_anexo(a))
    saida: dict[int, list[dict[str, Any]]] = {}
    for r in linhas:
        saida.setdefault(r["publicacao_id"], []).append(_anotacao(r, anexos.get(r["id"], [])))
    return saida


def _anotacao(r: sqlite3.Row, anexos: list[dict[str, Any]]) -> dict[str, Any]:
    autor = {"id": r["autor_id"], "nome": r["autor_nome"] or ""} if r["autor_id"] is not None else None
    return {"id": r["id"], "texto": r["texto"], "autor": autor, "criado_em": r["criado_em"],
            "editado_em": r["editado_em"], "anexos": anexos, "perfil_id": r["perfil_id"]}


def obter_anotacao(conn: sqlite3.Connection, perfil_id: int, pub_id: int, anot_id: int,
                   escritorio: bool = False) -> dict[str, Any] | None:
    """Anotação desta publicação no perfil (com [escritorio], em qualquer perfil do mesmo escritório)."""
    perfis = perfis_do_escritorio(conn, perfil_id) if escritorio else [perfil_id]
    r = conn.execute(
        f"SELECT * FROM anotacoes WHERE id=? AND publicacao_id=? AND perfil_id IN ({','.join('?' * len(perfis))})",
        (anot_id, pub_id, *perfis),
    ).fetchone()
    if r is None:
        return None
    anexos = [_anexo(a) for a in conn.execute("SELECT * FROM anexos WHERE anotacao_id=? ORDER BY id", (anot_id,))]
    return _anotacao(r, anexos)


def criar_anotacao(conn: sqlite3.Connection, perfil_id: int, pub_id: int, texto: str, agora: str,
                   autor: dict[str, Any] | None = None) -> int:
    cur = conn.execute(
        "INSERT INTO anotacoes (perfil_id, publicacao_id, texto, autor_id, autor_nome, criado_em) VALUES (?,?,?,?,?,?)",
        (perfil_id, pub_id, texto, autor and autor["id"], autor and autor["nome"], agora),
    )
    conn.commit()
    return int(cur.lastrowid)  # type: ignore[arg-type]


def editar_anotacao(conn: sqlite3.Connection, anot_id: int, texto: str, agora: str) -> None:
    conn.execute("UPDATE anotacoes SET texto=?, editado_em=? WHERE id=?", (texto, agora, anot_id))
    conn.commit()


def sincronizar_nota(conn: sqlite3.Connection, perfil_id: int, pub_id: int) -> None:
    """Mantém o campo antigo `nota` = textos das anotações, da mais antiga para a mais nova (compatibilidade)."""
    textos = [r[0] for r in conn.execute(
        "SELECT texto FROM anotacoes WHERE perfil_id=? AND publicacao_id=? AND texto != '' ORDER BY criado_em, id",
        (perfil_id, pub_id))]
    conn.execute("UPDATE perfil_publicacao SET nota=? WHERE perfil_id=? AND publicacao_id=?",
                 ("\n\n".join(textos), perfil_id, pub_id))
    conn.commit()


def apagar_anotacao(conn: sqlite3.Connection, anot_id: int) -> list[sqlite3.Row]:
    """Apaga a anotação e devolve os anexos dela (para apagar os arquivos do disco)."""
    anexos = conn.execute("SELECT * FROM anexos WHERE anotacao_id=?", (anot_id,)).fetchall()
    conn.execute("DELETE FROM anexos WHERE anotacao_id=?", (anot_id,))
    conn.execute("DELETE FROM anotacoes WHERE id=?", (anot_id,))
    conn.commit()
    return anexos
