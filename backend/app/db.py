"""Banco SQLite: conexão e criação do esquema."""
from __future__ import annotations

import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

ESQUEMA = """
CREATE TABLE IF NOT EXISTS perfis (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    nome TEXT NOT NULL,
    oab_numero TEXT NOT NULL DEFAULT '',
    oab_uf TEXT NOT NULL DEFAULT '',
    email TEXT NOT NULL DEFAULT '',
    receber_email INTEGER NOT NULL DEFAULT 1,
    estagiario_nome TEXT NOT NULL DEFAULT 'Pedro',
    estagiario_icone TEXT NOT NULL DEFAULT 'penteado',
    estagiario_cor TEXT NOT NULL DEFAULT 'marinho',
    resumo_hora TEXT NOT NULL DEFAULT '07:00',
    ultimo_email_em TEXT,
    criado_em TEXT NOT NULL DEFAULT (datetime('now')),
    ultima_sincronizacao TEXT
);

CREATE TABLE IF NOT EXISTS publicacoes (
    id INTEGER PRIMARY KEY,               -- id da comunicação no PJe
    data_disponibilizacao TEXT NOT NULL,  -- AAAA-MM-DD
    tribunal TEXT NOT NULL DEFAULT '',
    tipo_comunicacao TEXT NOT NULL DEFAULT '',
    orgao TEXT NOT NULL DEFAULT '',
    numero_processo TEXT NOT NULL DEFAULT '',
    numero_processo_mascara TEXT NOT NULL DEFAULT '',
    classe TEXT NOT NULL DEFAULT '',
    tipo_documento TEXT NOT NULL DEFAULT '',
    link TEXT NOT NULL DEFAULT '',
    texto_html TEXT NOT NULL DEFAULT '',
    texto TEXT NOT NULL DEFAULT '',
    destinatarios_json TEXT NOT NULL DEFAULT '[]',
    advogados_json TEXT NOT NULL DEFAULT '[]',
    prazo_tipo TEXT,
    prazo_rotulo TEXT,
    prazo_data TEXT,
    prazo_estimada INTEGER,
    prazo_calculado INTEGER NOT NULL DEFAULT 0,
    hash TEXT NOT NULL DEFAULT '',
    criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_pub_data ON publicacoes(data_disponibilizacao);

CREATE VIRTUAL TABLE IF NOT EXISTS publicacoes_fts USING fts5(
    texto, numero_processo, orgao, classe, tribunal,
    content='', tokenize='unicode61 remove_diacritics 2'
);

CREATE TABLE IF NOT EXISTS perfil_publicacao (
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    publicacao_id INTEGER NOT NULL REFERENCES publicacoes(id) ON DELETE CASCADE,
    lida INTEGER NOT NULL DEFAULT 0,
    favorita INTEGER NOT NULL DEFAULT 0,
    nota TEXT NOT NULL DEFAULT '',
    encontrada_em TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (perfil_id, publicacao_id)
);

CREATE TABLE IF NOT EXISTS resumos (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    data TEXT NOT NULL,
    total INTEGER NOT NULL DEFAULT 0,
    novas INTEGER NOT NULL DEFAULT 0,
    ids_json TEXT NOT NULL DEFAULT '[]',
    enviado_email_em TEXT,
    criado_em TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (perfil_id, data)
);

CREATE TABLE IF NOT EXISTS pastas (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    nome TEXT NOT NULL,
    cor TEXT NOT NULL DEFAULT '',
    criado_em TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (perfil_id, nome COLLATE NOCASE)
);

CREATE TABLE IF NOT EXISTS pasta_publicacao (
    pasta_id INTEGER NOT NULL REFERENCES pastas(id) ON DELETE CASCADE,
    perfil_id INTEGER NOT NULL,
    publicacao_id INTEGER NOT NULL,
    adicionada_em TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (pasta_id, publicacao_id),
    FOREIGN KEY (perfil_id, publicacao_id) REFERENCES perfil_publicacao(perfil_id, publicacao_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS anexos (     -- fotos e documentos do comentário de uma publicação
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    perfil_id INTEGER NOT NULL,
    publicacao_id INTEGER NOT NULL,
    nome TEXT NOT NULL,
    tipo TEXT NOT NULL,
    tamanho INTEGER NOT NULL,
    arquivo TEXT NOT NULL,              -- nome do arquivo em disco (pasta de anexos)
    criado_em TEXT NOT NULL,
    FOREIGN KEY (perfil_id, publicacao_id) REFERENCES perfil_publicacao(perfil_id, publicacao_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_anexos_pub ON anexos(perfil_id, publicacao_id);

CREATE TABLE IF NOT EXISTS execucoes_perfil (   -- resumo automático já rodou para o perfil neste dia
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    data TEXT NOT NULL,
    concluida_em TEXT NOT NULL,
    PRIMARY KEY (perfil_id, data)
);

CREATE TABLE IF NOT EXISTS execucoes_resumo (   -- um registro por dia em que o resumo automático rodou
    data TEXT PRIMARY KEY,
    concluida_em TEXT NOT NULL
);
"""


def conectar(caminho: str) -> sqlite3.Connection:
    if caminho != ":memory:":
        Path(caminho).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(caminho, timeout=30, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.create_function("sem_acento", 1, _sem_acento, deterministic=True)
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA journal_mode = WAL")
    return conn


def iniciar_banco(caminho: str) -> None:
    with fechar_ao_fim(conectar(caminho)) as conn:
        conn.executescript(ESQUEMA)
        _migrar(conn)
        conn.commit()


def _migrar(conn: sqlite3.Connection) -> None:
    """Ajustes em bancos criados por versões anteriores."""
    colunas = {r["name"] for r in conn.execute("PRAGMA table_info(perfis)")}
    novas = {"estagiario_nome": "'Pedro'", "estagiario_icone": "'penteado'", "estagiario_cor": "'marinho'",
             "resumo_hora": "'07:00'"}
    for coluna, padrao in novas.items():
        if coluna not in colunas:
            conn.execute(f"ALTER TABLE perfis ADD COLUMN {coluna} TEXT NOT NULL DEFAULT {padrao}")
    if "ultimo_email_em" not in colunas:
        conn.execute("ALTER TABLE perfis ADD COLUMN ultimo_email_em TEXT")
    col_pub = {r["name"] for r in conn.execute("PRAGMA table_info(publicacoes)")}
    for coluna, tipo in (("prazo_tipo", "TEXT"), ("prazo_rotulo", "TEXT"), ("prazo_data", "TEXT"),
                         ("prazo_estimada", "INTEGER"), ("prazo_calculado", "INTEGER NOT NULL DEFAULT 0")):
        if coluna not in col_pub:
            conn.execute(f"ALTER TABLE publicacoes ADD COLUMN {coluna} {tipo}")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_pub_prazo ON publicacoes(prazo_data)")
    from .services.estagiarios import prazo_info

    for r in conn.execute(
        "SELECT id, texto, data_disponibilizacao FROM publicacoes WHERE prazo_calculado = 0"
    ).fetchall():
        info = prazo_info(r["texto"], r["data_disponibilizacao"])
        conn.execute(
            "UPDATE publicacoes SET prazo_tipo=?, prazo_rotulo=?, prazo_data=?, prazo_estimada=?, prazo_calculado=1"
            " WHERE id=?",
            (info and info["tipo"], info and info["rotulo"], info and info["data"],
             None if not info else int(info["estimada"]), r["id"]),
        )
    if "hash" not in col_pub:
        conn.execute("ALTER TABLE publicacoes ADD COLUMN hash TEXT NOT NULL DEFAULT ''")
    if "pastas_padrao" not in colunas:  # cria uma vez as pastas prontas; depois a pessoa pode apagar
        conn.execute("ALTER TABLE perfis ADD COLUMN pastas_padrao INTEGER NOT NULL DEFAULT 0")
    for r in conn.execute("SELECT id FROM perfis WHERE pastas_padrao = 0").fetchall():
        criar_pastas_padrao(conn, r["id"])
    if "estagiario" in colunas:  # versão com personagens fixos: converte e remove o campo antigo
        from .services.estagiarios import MIGRACAO

        for antigo, (nome, icone, cor) in MIGRACAO.items():
            conn.execute(
                "UPDATE perfis SET estagiario_nome=?, estagiario_icone=?, estagiario_cor=? WHERE estagiario=?",
                (nome, icone, cor, antigo),
            )
        conn.execute("ALTER TABLE perfis DROP COLUMN estagiario")


@contextmanager
def fechar_ao_fim(conn: sqlite3.Connection) -> Iterator[sqlite3.Connection]:
    try:
        yield conn
    finally:
        conn.close()


def _sem_acento(texto: str | None) -> str:
    """Minúsculas e sem acento, para comparar a anotação com o que foi digitado."""
    import unicodedata

    t = unicodedata.normalize("NFD", (texto or "").lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn")


PASTAS_PADRAO = [
    ("Audiência", "#E53935"), ("Citação", "#FB8C00"), ("Intimação", "#1E88E5"), ("Notificação", "#43A047"),
    ("Edital", "#8E24AA"), ("Sentença", "#6D4C41"), ("Decisão", "#FDD835"), ("Despacho", "#546E7A"),
]


def criar_pastas_padrao(conn: sqlite3.Connection, perfil_id: int) -> None:
    """Pastas prontas em Salvas (funcionam como etiquetas). Não cria nome repetido e não salva nada sozinho."""
    from datetime import datetime

    agora = datetime.now().astimezone().isoformat(timespec="seconds")
    existentes = {_sem_acento(r[0]) for r in conn.execute("SELECT nome FROM pastas WHERE perfil_id=?", (perfil_id,))}
    for nome, cor in PASTAS_PADRAO:
        if _sem_acento(nome) not in existentes:
            conn.execute("INSERT INTO pastas (perfil_id, nome, cor, criado_em) VALUES (?,?,?,?)",
                         (perfil_id, nome, cor, agora))
    conn.execute("UPDATE perfis SET pastas_padrao = 1 WHERE id = ?", (perfil_id,))
