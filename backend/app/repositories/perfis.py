"""Perfis (advogados acompanhados)."""
from __future__ import annotations

import sqlite3
from typing import Any

from ..texto import sem_acento

_PERFIL_SQL = """
SELECT p.*,
  (SELECT COUNT(*) FROM perfil_publicacao pp WHERE pp.perfil_id = p.id) AS total,
  (SELECT COUNT(*) FROM perfil_publicacao pp WHERE pp.perfil_id = p.id AND pp.lida = 0) AS nao_lidas,
  (SELECT COUNT(*) FROM perfil_publicacao pp WHERE pp.perfil_id = p.id AND pp.favorita = 1) AS salvas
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


_TODOS = object()


def listar_perfis(conn: sqlite3.Connection, escritorio_id: Any = _TODOS) -> list[dict[str, Any]]:
    """Todos os perfis (agendador, administração) ou só os de um escritório."""
    if escritorio_id is _TODOS:
        linhas = conn.execute(_PERFIL_SQL + " ORDER BY p.nome COLLATE NOCASE")
    else:
        linhas = conn.execute(_PERFIL_SQL + " WHERE p.escritorio_id = ? ORDER BY p.nome COLLATE NOCASE",
                              (escritorio_id,))
    return [_perfil(r) for r in linhas]  # type: ignore[misc]


def perfis_da_pessoa(conn: sqlite3.Connection, usuario_id: int, escritorio_id: int | None
                     ) -> list[dict[str, Any]]:
    """Os advogados que a pessoa monitora (`meu`: true) e os que os colegas puseram no escritório aberto."""
    linhas = conn.execute(
        _PERFIL_SQL + " WHERE p.usuario_id = :u OR p.id IN (SELECT perfil_id FROM escritorio_perfis"
        " WHERE escritorio_id = :e) OR (p.usuario_id IS NULL AND p.escritorio_id = :e)"
        " ORDER BY p.nome COLLATE NOCASE", {"u": usuario_id, "e": escritorio_id})
    saida = []
    for r in linhas:
        d = _perfil(r)
        d["meu"] = d["usuario_id"] == usuario_id  # type: ignore[index]
        saida.append(d)
    return saida  # type: ignore[return-value]


def ids_dos_meus_perfis(conn: sqlite3.Connection, usuario: dict[str, Any] | None, perfil_id: int) -> list[int]:
    """"Advogado: Todos": os advogados da pessoa (sem login, só o perfil pedido e os sem escritório)."""
    if usuario is None:
        ids = [r[0] for r in conn.execute("SELECT id FROM perfis WHERE escritorio_id IS NULL ORDER BY id")]
    else:
        ids = [r[0] for r in conn.execute("SELECT id FROM perfis WHERE usuario_id=? ORDER BY id", (usuario["id"],))]
    return list(dict.fromkeys([perfil_id, *ids]))


def perfil_repetido(conn: sqlite3.Connection, usuario_id: int, nome: str, oab_numero: str, oab_uf: str,
                    ignorar: int | None = None) -> dict[str, Any] | None:
    """Outro advogado que a pessoa já monitora com a mesma OAB (número e UF) ou o mesmo nome."""
    alvo = " ".join(sem_acento(nome).lower().split())
    for r in conn.execute("SELECT id, nome, oab_numero, oab_uf FROM perfis WHERE usuario_id=? AND id<>?",
                          (usuario_id, ignorar or -1)):
        mesma_oab = oab_numero and r["oab_numero"] == oab_numero and r["oab_uf"].upper() == oab_uf.upper()
        if mesma_oab or " ".join(sem_acento(r["nome"]).lower().split()) == alvo:
            return dict(r)
    return None


def obter_perfil(conn: sqlite3.Connection, perfil_id: int) -> dict[str, Any] | None:
    return _perfil(conn.execute(_PERFIL_SQL + " WHERE p.id = ?", (perfil_id,)).fetchone())


def criar_perfil(conn: sqlite3.Connection, dados: dict[str, Any], agora: str) -> int:
    cur = conn.execute(
        "INSERT INTO perfis (nome, oab_numero, oab_uf, email, receber_email, estagiario_nome, estagiario_icone,"
        " estagiario_cor, resumo_hora, tratamento, criado_em) VALUES (?,?,?,?,?,?,?,?,?,?,?)",
        (dados["nome"], dados["oab_numero"], dados["oab_uf"], dados["email"], int(dados["receber_email"]),
         dados.get("estagiario_nome") or "Pedro", dados.get("estagiario_icone") or "penteado",
         dados.get("estagiario_cor") or "marinho", dados.get("resumo_hora") or "07:00",
         dados.get("tratamento") or "doutor", agora),
    )
    conn.commit()
    return int(cur.lastrowid)  # type: ignore[arg-type]


def atualizar_perfil(conn: sqlite3.Connection, perfil_id: int, dados: dict[str, Any]) -> None:
    conn.execute(
        "UPDATE perfis SET nome=?, oab_numero=?, oab_uf=?, email=?, receber_email=?,"
        " estagiario_nome=COALESCE(?, estagiario_nome), estagiario_icone=COALESCE(?, estagiario_icone),"
        " estagiario_cor=COALESCE(?, estagiario_cor), resumo_hora=COALESCE(?, resumo_hora),"
        " tratamento=COALESCE(?, tratamento) WHERE id=?",
        (dados["nome"], dados["oab_numero"], dados["oab_uf"], dados["email"], int(dados["receber_email"]),
         dados.get("estagiario_nome"), dados.get("estagiario_icone"), dados.get("estagiario_cor"),
         dados.get("resumo_hora"), dados.get("tratamento"), perfil_id),
    )
    conn.commit()


def apagar_perfil(conn: sqlite3.Connection, perfil_id: int) -> None:
    conn.execute("DELETE FROM perfis WHERE id=?", (perfil_id,))
    conn.commit()


def marcar_sincronizado(conn: sqlite3.Connection, perfil_id: int, agora: str) -> None:
    conn.execute("UPDATE perfis SET ultima_sincronizacao=? WHERE id=?", (agora, perfil_id))
    conn.commit()

