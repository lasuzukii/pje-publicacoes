"""Pessoas com login, escritórios (ou contas individuais) e convites."""
from __future__ import annotations

import secrets
import sqlite3
from typing import Any

from .notificacoes import contar_nao_lidas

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
        _guardar_participacao(conn, int(cur.lastrowid))  # type: ignore[arg-type]
        conn.commit()
        return obter_usuario(conn, int(cur.lastrowid))  # type: ignore[arg-type,return-value]
    conn.execute(
        "UPDATE usuarios SET email=COALESCE(NULLIF(?, ''), email), nome=COALESCE(NULLIF(?, ''), nome),"
        " foto_url=COALESCE(?, foto_url), ultimo_acesso=? WHERE id=?",
        (email, nome, foto_url, agora, r["id"]),
    )
    conn.commit()
    return obter_usuario(conn, r["id"])  # type: ignore[return-value]


def _guardar_participacao(conn: sqlite3.Connection, usuario_id: int) -> None:
    """Copia o escritório aberto agora (usuarios) para a lista de escritórios da pessoa."""
    conn.execute(
        "INSERT INTO participacoes (usuario_id, escritorio_id, papel, perfil_id)"
        " SELECT id, escritorio_id, papel, perfil_id FROM usuarios WHERE id=?"
        " ON CONFLICT (usuario_id, escritorio_id) DO UPDATE SET papel=excluded.papel, perfil_id=excluded.perfil_id",
        (usuario_id,))


def participa(conn: sqlite3.Connection, usuario_id: int, escritorio_id: int) -> bool:
    return conn.execute("SELECT 1 FROM participacoes WHERE usuario_id=? AND escritorio_id=?",
                        (usuario_id, escritorio_id)).fetchone() is not None


def abrir_escritorio(conn: sqlite3.Connection, usuario_id: int, escritorio_id: int, guardar: bool = True) -> None:
    """Passa a pessoa para outro dos escritórios dela (o app mostra os perfis e colegas de lá)."""
    if guardar:
        _guardar_participacao(conn, usuario_id)
    r = conn.execute("SELECT * FROM participacoes WHERE usuario_id=? AND escritorio_id=?",
                     (usuario_id, escritorio_id)).fetchone()
    conn.execute("UPDATE usuarios SET escritorio_id=?, papel=?, perfil_id=? WHERE id=?",
                 (escritorio_id, r["papel"], r["perfil_id"], usuario_id))
    conn.commit()


def criar_escritorio(conn: sqlite3.Connection, usuario_id: int, nome: str, agora: str) -> None:
    """Escritório novo, vazio, com a pessoa como dona, e abre ele. Os advogados que ela monitora continuam dela;
    ela escolhe quais pôr no escritório."""
    novo = _novo_escritorio(conn, nome, agora, "escritorio")
    _guardar_participacao(conn, usuario_id)
    conn.execute("UPDATE usuarios SET escritorio_id=?, papel='dono' WHERE id=?", (novo, usuario_id))
    _guardar_participacao(conn, usuario_id)
    conn.commit()


def perfil_do_escritorio(conn: sqlite3.Connection, perfil_id: int, escritorio_id: int | None) -> bool:
    return conn.execute(
        "SELECT 1 FROM perfis WHERE id=? AND escritorio_id=?", (perfil_id, escritorio_id)
    ).fetchone() is not None


def pode_ver_perfil(conn: sqlite3.Connection, perfil_id: int, usuario: dict[str, Any]) -> bool:
    """O advogado é da pessoa, está num escritório dela ou é um perfil antigo sem dono do escritório aberto."""
    return conn.execute(
        "SELECT 1 FROM perfis p WHERE p.id=:p AND (p.usuario_id=:u"
        " OR EXISTS (SELECT 1 FROM escritorio_perfis ep JOIN participacoes pa ON pa.escritorio_id = ep.escritorio_id"
        "  WHERE ep.perfil_id = p.id AND pa.usuario_id = :u)"
        " OR (p.usuario_id IS NULL AND p.escritorio_id = :e))",
        {"p": perfil_id, "u": usuario["id"], "e": usuario["escritorio_id"]}).fetchone() is not None


def perfil_da_pessoa(conn: sqlite3.Connection, perfil_id: int, usuario_id: int) -> bool:
    return conn.execute("SELECT 1 FROM perfis WHERE id=? AND usuario_id=?", (perfil_id, usuario_id)
                        ).fetchone() is not None


def definir_dono_do_perfil(conn: sqlite3.Connection, perfil_id: int, usuario_id: int) -> None:
    """O advogado passa a ser da conta e ganha o estagiário que a conta já escolheu."""
    u = conn.execute("SELECT estagiario_nome, estagiario_icone, estagiario_cor, tratamento FROM usuarios"
                     " WHERE id=?", (usuario_id,)).fetchone()
    conn.execute("UPDATE perfis SET usuario_id=? WHERE id=?", (usuario_id, perfil_id))
    if u is not None:
        valores = {c: u[c] for c in PADRAO_APARENCIA if u[c]}
        if valores:
            conn.execute(f"UPDATE perfis SET {', '.join(f'{c}=?' for c in valores)} WHERE id=?",
                         [*valores.values(), perfil_id])
    conn.commit()


def adicionar_perfis_ao_escritorio(conn: sqlite3.Connection, escritorio_id: int, perfis: list[int],
                                   usuario_id: int, agora: str) -> None:
    for pid in perfis:
        conn.execute("INSERT OR IGNORE INTO escritorio_perfis (escritorio_id, perfil_id, adicionado_por,"
                     " adicionado_em) VALUES (?,?,?,?)", (escritorio_id, pid, usuario_id, agora))
    conn.execute("UPDATE escritorios SET tipo='escritorio' WHERE id=?", (escritorio_id,))
    conn.commit()


def tirar_perfil_do_escritorio(conn: sqlite3.Connection, escritorio_id: int, perfil_id: int) -> bool:
    cur = conn.execute("DELETE FROM escritorio_perfis WHERE escritorio_id=? AND perfil_id=?",
                       (escritorio_id, perfil_id))
    conn.commit()
    return cur.rowcount > 0


def advogados_do_escritorio(conn: sqlite3.Connection, escritorio_id: int) -> list[dict[str, Any]]:
    """Advogados (perfis) do escritório, com quem monitora cada um."""
    return [
        {"perfil_id": r["id"], "nome": r["nome"], "oab_numero": r["oab_numero"], "oab_uf": r["oab_uf"],
         "foto": r["foto"],
         "monitorado_por": {"id": f"u_{r['uid']}", "nome": r["unome"] or r["uemail"]} if r["uid"] else None}
        for r in conn.execute(
            "SELECT p.id, p.nome, p.oab_numero, p.oab_uf, p.foto, u.id AS uid, u.nome AS unome, u.email AS uemail"
            " FROM escritorio_perfis ep JOIN perfis p ON p.id = ep.perfil_id"
            " LEFT JOIN usuarios u ON u.id = p.usuario_id WHERE ep.escritorio_id=?"
            " ORDER BY p.nome COLLATE NOCASE", (escritorio_id,))]


def codigo_do_escritorio(conn: sqlite3.Connection, escritorio_id: int, novo: bool = False) -> str:
    """Código de convite do escritório (criado na 1ª vez; [novo] troca e o antigo deixa de valer)."""
    atual = conn.execute("SELECT codigo FROM escritorios WHERE id=?", (escritorio_id,)).fetchone()
    if atual and atual[0] and not novo:
        return atual[0]
    while True:
        codigo = "".join(secrets.choice(_ALFABETO) for _ in range(8))
        livre = conn.execute("SELECT 1 FROM escritorios WHERE codigo=? UNION SELECT 1 FROM convites WHERE codigo=?",
                             (codigo, codigo)).fetchone() is None
        if livre:
            break
    conn.execute("UPDATE escritorios SET codigo=? WHERE id=?", (codigo, escritorio_id))
    conn.commit()
    return codigo


def escritorio_pelo_codigo(conn: sqlite3.Connection, codigo: str) -> int | None:
    r = conn.execute("SELECT id FROM escritorios WHERE codigo=? AND tipo='escritorio'",
                     ("".join(codigo.split()).replace("-", "").upper(),)).fetchone()
    return r[0] if r else None


def definir_escritorio_do_perfil(conn: sqlite3.Connection, perfil_id: int, escritorio_id: int | None) -> None:
    conn.execute("UPDATE perfis SET escritorio_id=? WHERE id=?", (escritorio_id, perfil_id))
    conn.commit()


def _membro(r: sqlite3.Row) -> dict[str, Any]:
    return {"id": f"u_{r['id']}", "nome": r["nome"] or r["email"], "email": r["email"], "foto_url": r["foto_url"],
            "papel": r["papel"], "perfil_id": r["perfil_id"]}


def membros_do_escritorio(conn: sqlite3.Connection, escritorio_id: int) -> list[dict[str, Any]]:
    """Todas as pessoas do escritório, com o papel e a OAB que têm nele (mesmo quem está com outro aberto)."""
    return [_membro(r) for r in conn.execute(
        "SELECT u.id, u.nome, u.email, u.foto_url, p.papel, p.perfil_id FROM participacoes p"
        " JOIN usuarios u ON u.id = p.usuario_id WHERE p.escritorio_id=?"
        " ORDER BY p.papel = 'membro', u.nome COLLATE NOCASE", (escritorio_id,))]


def montar_conta(conn: sqlite3.Connection, usuario: dict[str, Any]) -> dict[str, Any]:
    """Objeto `Conta` de docs/API.md."""
    _guardar_participacao(conn, usuario["id"])
    conn.commit()
    esc = conn.execute("SELECT * FROM escritorios WHERE id=?", (usuario["escritorio_id"],)).fetchone()
    escritorios = [
        {"id": r["id"], "nome": r["nome"], "tipo": r["tipo"], "papel": r["papel"],
         "aberto": r["id"] == usuario["escritorio_id"],
         "notificacoes_nao_lidas": contar_nao_lidas(conn, usuario["id"], r["id"])}
        for r in conn.execute(
            "SELECT e.id, e.nome, e.tipo, p.papel FROM participacoes p JOIN escritorios e ON e.id = p.escritorio_id"
            " WHERE p.usuario_id=? ORDER BY e.tipo = 'individual', e.nome COLLATE NOCASE", (usuario["id"],))]
    return {
        **_membro(conn.execute("SELECT * FROM usuarios WHERE id=?", (usuario["id"],)).fetchone()),
        "escritorio": {"id": esc["id"], "nome": esc["nome"], "tipo": esc["tipo"],
                       "membros": membros_do_escritorio(conn, esc["id"]),
                       "advogados": advogados_do_escritorio(conn, esc["id"]),
                       "codigo": codigo_do_escritorio(conn, esc["id"]) if esc["tipo"] == "escritorio" else None},
        "escritorios": escritorios,
        **aparencia_da_conta(conn, usuario["id"]),
    }


# a cor fica em cada advogado (cada um com a sua, para ver que trocou)
PADRAO_APARENCIA = {"estagiario_nome": "Pedro", "estagiario_icone": "penteado", "tratamento": "doutor"}


def aparencia_da_conta(conn: sqlite3.Connection, usuario_id: int) -> dict[str, Any]:
    """Estagiário, cor e doutor/doutora da conta. Sem escolha ainda: os do 1º advogado dela."""
    u = conn.execute("SELECT estagiario_nome, estagiario_icone, estagiario_cor, tratamento FROM usuarios"
                     " WHERE id=?", (usuario_id,)).fetchone()
    p = conn.execute("SELECT estagiario_nome, estagiario_icone, estagiario_cor, tratamento FROM perfis"
                     " WHERE usuario_id=? ORDER BY id LIMIT 1", (usuario_id,)).fetchone()
    return {c: (u and u[c]) or (p and p[c]) or padrao for c, padrao in PADRAO_APARENCIA.items()}


def mudar_aparencia_da_conta(conn: sqlite3.Connection, usuario_id: int, valores: dict[str, Any]) -> None:
    """Grava na conta e copia para todos os advogados dela (os e-mails saem com o mesmo estagiário)."""
    valores = {c: v for c, v in valores.items() if c in PADRAO_APARENCIA and v is not None}
    if not valores:
        return
    sets = ", ".join(f"{c}=?" for c in valores)
    conn.execute(f"UPDATE usuarios SET {sets} WHERE id=?", [*valores.values(), usuario_id])
    conn.execute(f"UPDATE perfis SET {sets} WHERE usuario_id=?", [*valores.values(), usuario_id])
    conn.commit()


def atualizar_usuario(conn: sqlite3.Connection, usuario_id: int, *, nome: str | None, perfil_id: int | None,
                      mudar_perfil: bool) -> None:
    if nome is not None:
        conn.execute("UPDATE usuarios SET nome=? WHERE id=?", (nome, usuario_id))
    if mudar_perfil:
        conn.execute("UPDATE usuarios SET perfil_id=? WHERE id=?", (perfil_id, usuario_id))
        _guardar_participacao(conn, usuario_id)
    conn.commit()


def atualizar_escritorio(conn: sqlite3.Connection, escritorio_id: int, nome: str | None, tipo: str | None) -> None:
    conn.execute("UPDATE escritorios SET nome=COALESCE(?, nome), tipo=COALESCE(?, tipo) WHERE id=?",
                 (nome, tipo, escritorio_id))
    if tipo == "escritorio":  # a conta individual virou escritório: os advogados que já estavam nela entram nele
        conn.execute("INSERT OR IGNORE INTO escritorio_perfis (escritorio_id, perfil_id, adicionado_por)"
                     " SELECT escritorio_id, id, usuario_id FROM perfis WHERE escritorio_id=?", (escritorio_id,))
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
    """Põe a pessoa em mais um escritório e abre esse. Os advogados dela continuam dela (v1.5): ela escolhe
    quais pôr no escritório."""
    _guardar_participacao(conn, usuario_id)
    conn.execute("INSERT OR IGNORE INTO participacoes (usuario_id, escritorio_id, papel, perfil_id)"
                 " SELECT id, ?, ?, perfil_id FROM usuarios WHERE id=?", (escritorio_id, papel, usuario_id))
    abrir_escritorio(conn, usuario_id, escritorio_id, guardar=False)


def entrar_pelo_codigo(conn: sqlite3.Connection, escritorio_id: int, usuario_id: int) -> None:
    mudar_de_escritorio(conn, usuario_id, escritorio_id, "membro")


def aceitar_convite(conn: sqlite3.Connection, convite_id: int, usuario_id: int, agora: str) -> None:
    c = conn.execute("SELECT * FROM convites WHERE id=?", (convite_id,)).fetchone()
    mudar_de_escritorio(conn, usuario_id, c["escritorio_id"], "membro")
    conn.execute("UPDATE convites SET aceito_em=? WHERE id=?", (agora, convite_id))
    conn.commit()


def remover_membro(conn: sqlite3.Connection, usuario_id: int, escritorio_id: int, agora: str) -> None:
    """Tira a pessoa de um escritório (os perfis ficam lá). Se era o aberto, abre outro dos dela; sem nenhum,
    ela volta para uma conta individual nova."""
    u = obter_usuario(conn, usuario_id)
    assert u is not None
    _guardar_participacao(conn, usuario_id)
    conn.execute("DELETE FROM participacoes WHERE usuario_id=? AND escritorio_id=?", (usuario_id, escritorio_id))
    conn.execute("DELETE FROM escritorio_perfis WHERE escritorio_id=? AND perfil_id IN"
                 " (SELECT id FROM perfis WHERE usuario_id=?)", (escritorio_id, usuario_id))
    if u["escritorio_id"] == escritorio_id:
        outro = conn.execute(
            "SELECT p.escritorio_id FROM participacoes p JOIN escritorios e ON e.id = p.escritorio_id"
            " WHERE p.usuario_id=? ORDER BY e.tipo = 'individual', p.escritorio_id", (usuario_id,)).fetchone()
        if outro is not None:
            abrir_escritorio(conn, usuario_id, outro["escritorio_id"], guardar=False)
            return
        esc = _novo_escritorio(conn, u["nome"] or u["email"] or "Minha conta", agora)
        conn.execute("UPDATE usuarios SET escritorio_id=?, papel='dono', perfil_id=NULL WHERE id=?",
                     (esc, usuario_id))
        _guardar_participacao(conn, usuario_id)
    conn.commit()


def excluir_escritorio(conn: sqlite3.Connection, escritorio_id: int, dono_id: int, agora: str) -> None:
    """Apaga o escritório. Todas as pessoas saem dele (quem estava com ele aberto abre outro dos seus ou ganha
    uma conta individual nova); os advogados continuam de quem os monitora, com publicações, anotações e anexos.
    Somem a ligação dos advogados com o escritório, os convites, o código e os avisos deste escritório."""
    pessoas = [r[0] for r in conn.execute("SELECT usuario_id FROM participacoes WHERE escritorio_id=?"
                                          " ORDER BY usuario_id = ?", (escritorio_id, dono_id))]
    for uid in pessoas:
        remover_membro(conn, uid, escritorio_id, agora)
    # perfis antigos ainda presos ao escritório (coluna perfis.escritorio_id): sem dono, passam a ser de quem
    # exclui; todos vão para o escritório que ficou aberto para quem monitora (ou para o de quem exclui)
    conn.execute("UPDATE perfis SET usuario_id=? WHERE escritorio_id=? AND usuario_id IS NULL",
                 (dono_id, escritorio_id))
    conn.execute(
        "UPDATE perfis SET escritorio_id=COALESCE((SELECT u.escritorio_id FROM usuarios u"
        " WHERE u.id = perfis.usuario_id), (SELECT escritorio_id FROM usuarios WHERE id=?)) WHERE escritorio_id=?",
        (dono_id, escritorio_id))
    conn.execute("DELETE FROM notificacoes WHERE escritorio_id=?", (escritorio_id,))
    conn.execute("DELETE FROM escritorios WHERE id=?", (escritorio_id,))  # convites, participações e ligações vão junto
    conn.commit()
