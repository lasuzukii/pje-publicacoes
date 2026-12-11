"""Pessoas com login, escritórios (ou contas individuais) e convites."""
from __future__ import annotations

import secrets
import sqlite3
from typing import Any

_ALFABETO = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # sem 0/O e 1/I, para ditar o código sem confusão


def _usuario(r: sqlite3.Row | None) -> dict[str, Any] | None:
    return dict(r) if r is not None else None


def obter_usuario(conn: sqlite3.Connection, usuario_id: int) -> dict[str, Any] | None:
    return _usuario(conn.execute("SELECT * FROM usuarios WHERE id=?", (usuario_id,)).fetchone())


def _novo_escritorio(conn: sqlite3.Connection, nome: str, agora: str, tipo: str = "individual") -> int:
    cur = conn.execute("INSERT INTO escritorios (nome, tipo, criado_em) VALUES (?,?,?)", (nome, tipo, agora))
    return int(cur.lastrowid)  # type: ignore[arg-type]


def entrar_usuario(conn: sqlite3.Connection, *, sub: str, email: str, nome: str, foto_url: str | None,
                   agora: str) -> dict[str, Any]:
    """Acha a pessoa pelo `sub` do Cognito (ou cria, com uma conta individual) e atualiza nome/e-mail/foto."""
    r = conn.execute("SELECT * FROM usuarios WHERE sub=?", (sub,)).fetchone()
    if r is None:
        esc = _novo_escritorio(conn, nome or email or "Minha conta", agora)
        cur = conn.execute(
            "INSERT INTO usuarios (sub, email, nome, foto_url, escritorio_id, papel, criado_em, ultimo_acesso)"
            " VALUES (?,?,?,?,?, 'dono', ?, ?)",
            (sub, email, nome, foto_url, esc, agora, agora),
        )
        conn.commit()
        return obter_usuario(conn, int(cur.lastrowid))  # type: ignore[arg-type,return-value]
    conn.execute(
        "UPDATE usuarios SET email=COALESCE(NULLIF(?, ''), email), nome=COALESCE(NULLIF(?, ''), nome),"
        " foto_url=COALESCE(?, foto_url), ultimo_acesso=? WHERE id=?",
        (email, nome, foto_url, agora, r["id"]),
    )
    conn.commit()
    return obter_usuario(conn, r["id"])  # type: ignore[return-value]


def perfil_do_escritorio(conn: sqlite3.Connection, perfil_id: int, escritorio_id: int | None) -> bool:
    return conn.execute(
        "SELECT 1 FROM perfis WHERE id=? AND escritorio_id=?", (perfil_id, escritorio_id)
    ).fetchone() is not None


def definir_escritorio_do_perfil(conn: sqlite3.Connection, perfil_id: int, escritorio_id: int | None) -> None:
    conn.execute("UPDATE perfis SET escritorio_id=? WHERE id=?", (escritorio_id, perfil_id))
    conn.commit()


def _membro(r: sqlite3.Row) -> dict[str, Any]:
    return {"id": f"u_{r['id']}", "nome": r["nome"] or r["email"], "email": r["email"], "foto_url": r["foto_url"],
            "papel": r["papel"], "perfil_id": r["perfil_id"]}


def montar_conta(conn: sqlite3.Connection, usuario: dict[str, Any]) -> dict[str, Any]:
    """Objeto `Conta` de docs/API.md."""
    esc = conn.execute("SELECT * FROM escritorios WHERE id=?", (usuario["escritorio_id"],)).fetchone()
    membros = [_membro(r) for r in conn.execute(
        "SELECT * FROM usuarios WHERE escritorio_id=? ORDER BY papel = 'membro', nome COLLATE NOCASE",
        (usuario["escritorio_id"],))]
    return {
        **_membro(conn.execute("SELECT * FROM usuarios WHERE id=?", (usuario["id"],)).fetchone()),
        "escritorio": {"id": esc["id"], "nome": esc["nome"], "tipo": esc["tipo"], "membros": membros},
    }


def atualizar_usuario(conn: sqlite3.Connection, usuario_id: int, *, nome: str | None, perfil_id: int | None,
                      mudar_perfil: bool) -> None:
    if nome is not None:
        conn.execute("UPDATE usuarios SET nome=? WHERE id=?", (nome, usuario_id))
    if mudar_perfil:
        conn.execute("UPDATE usuarios SET perfil_id=? WHERE id=?", (perfil_id, usuario_id))
    conn.commit()


def atualizar_escritorio(conn: sqlite3.Connection, escritorio_id: int, nome: str | None, tipo: str | None) -> None:
    conn.execute("UPDATE escritorios SET nome=COALESCE(?, nome), tipo=COALESCE(?, tipo) WHERE id=?",
                 (nome, tipo, escritorio_id))
    conn.commit()


def importar_perfis_antigos(conn: sqlite3.Connection, escritorio_id: int) -> int:
    """Perfis criados antes do login (sem escritório) passam para este escritório."""
    cur = conn.execute("UPDATE perfis SET escritorio_id=? WHERE escritorio_id IS NULL", (escritorio_id,))
    conn.commit()
    return cur.rowcount


def _convite(r: sqlite3.Row) -> dict[str, Any]:
    return {"id": r["id"], "email": r["email"], "codigo": r["codigo"], "criado_em": r["criado_em"]}


def criar_convite(conn: sqlite3.Connection, escritorio_id: int, email: str, criado_por: int, agora: str
                  ) -> dict[str, Any]:
    existente = conn.execute(
        "SELECT * FROM convites WHERE escritorio_id=? AND lower(email)=lower(?) AND aceito_em IS NULL",
        (escritorio_id, email)).fetchone()
    if existente:
        return _convite(existente)
    codigo = "".join(secrets.choice(_ALFABETO) for _ in range(8))
    cur = conn.execute(
        "INSERT INTO convites (escritorio_id, email, codigo, criado_por, criado_em) VALUES (?,?,?,?,?)",
        (escritorio_id, email.strip(), codigo, criado_por, agora))
    conn.commit()
    return _convite(conn.execute("SELECT * FROM convites WHERE id=?", (cur.lastrowid,)).fetchone())


def listar_convites(conn: sqlite3.Connection, escritorio_id: int) -> list[dict[str, Any]]:
    return [_convite(r) for r in conn.execute(
        "SELECT * FROM convites WHERE escritorio_id=? AND aceito_em IS NULL ORDER BY id DESC", (escritorio_id,))]


def apagar_convite(conn: sqlite3.Connection, escritorio_id: int, convite_id: int) -> bool:
    cur = conn.execute("DELETE FROM convites WHERE id=? AND escritorio_id=? AND aceito_em IS NULL",
                       (convite_id, escritorio_id))
    conn.commit()
    return cur.rowcount > 0


def convite_pelo_codigo(conn: sqlite3.Connection, codigo: str) -> dict[str, Any] | None:
    r = conn.execute("SELECT * FROM convites WHERE codigo=? AND aceito_em IS NULL",
                     (codigo.strip().upper(),)).fetchone()
    return dict(r) if r else None


def convites_para_email(conn: sqlite3.Connection, email: str) -> list[dict[str, Any]]:
    """Convites pendentes para este e-mail (o app oferece "Entrar no escritório X")."""
    return [{**_convite(r), "escritorio": r["nome"]} for r in conn.execute(
        "SELECT c.*, e.nome FROM convites c JOIN escritorios e ON e.id = c.escritorio_id"
        " WHERE lower(c.email)=lower(?) AND c.aceito_em IS NULL ORDER BY c.id DESC", (email,))]


def mudar_de_escritorio(conn: sqlite3.Connection, usuario_id: int, escritorio_id: int, papel: str) -> None:
    """Leva a pessoa (e os perfis da conta individual de onde saiu, se ela era a única ali) para outro escritório."""
    u = obter_usuario(conn, usuario_id)
    assert u is not None
    antigo = u["escritorio_id"]
    conn.execute("UPDATE usuarios SET escritorio_id=?, papel=? WHERE id=?", (escritorio_id, papel, usuario_id))
    sobrou = conn.execute("SELECT COUNT(*) FROM usuarios WHERE escritorio_id=?", (antigo,)).fetchone()[0]
    if sobrou == 0:
        conn.execute("UPDATE perfis SET escritorio_id=? WHERE escritorio_id=?", (escritorio_id, antigo))
        conn.execute("DELETE FROM convites WHERE escritorio_id=?", (antigo,))
        conn.execute("DELETE FROM escritorios WHERE id=?", (antigo,))
    elif u["perfil_id"] is not None:  # a OAB da pessoa vai junto com ela
        conn.execute("UPDATE perfis SET escritorio_id=? WHERE id=?", (escritorio_id, u["perfil_id"]))
    conn.commit()


def aceitar_convite(conn: sqlite3.Connection, convite_id: int, usuario_id: int, agora: str) -> None:
    c = conn.execute("SELECT * FROM convites WHERE id=?", (convite_id,)).fetchone()
    mudar_de_escritorio(conn, usuario_id, c["escritorio_id"], "membro")
    conn.execute("UPDATE convites SET aceito_em=? WHERE id=?", (agora, convite_id))
    conn.commit()


def remover_membro(conn: sqlite3.Connection, usuario_id: int, agora: str) -> None:
    """Tira a pessoa do escritório: ela volta para uma conta individual nova (os perfis ficam no escritório)."""
    u = obter_usuario(conn, usuario_id)
    assert u is not None
    esc = _novo_escritorio(conn, u["nome"] or u["email"] or "Minha conta", agora)
    conn.execute("UPDATE usuarios SET escritorio_id=?, papel='dono', perfil_id=NULL WHERE id=?", (esc, usuario_id))
    conn.commit()
