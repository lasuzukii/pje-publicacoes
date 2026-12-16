"""Banco SQLite: conexão e criação do esquema."""
from __future__ import annotations

import json
import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

from .services.estagiarios import MIGRACAO, categoria, prazo_info
from .texto import sem_acento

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
    tratamento TEXT NOT NULL DEFAULT 'doutor',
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
    prazo_regra TEXT,
    prazo_em_dobro INTEGER NOT NULL DEFAULT 0,
    hash TEXT NOT NULL DEFAULT '',
    categoria TEXT,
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

CREATE TABLE IF NOT EXISTS anotacoes (   -- anotações do advogado numa publicação (várias, cada uma com anexos)
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    perfil_id INTEGER NOT NULL,
    publicacao_id INTEGER NOT NULL,
    texto TEXT NOT NULL DEFAULT '',
    autor_id TEXT,                      -- id da conta que anotou, ex. "u_12" (null até existir login)
    autor_nome TEXT,
    criado_em TEXT NOT NULL,
    editado_em TEXT,
    FOREIGN KEY (perfil_id, publicacao_id) REFERENCES perfil_publicacao(perfil_id, publicacao_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_anotacoes_pub ON anotacoes(perfil_id, publicacao_id);

CREATE TABLE IF NOT EXISTS escritorios (   -- conta individual ou escritório: agrupa perfis e pessoas
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    nome TEXT NOT NULL,
    tipo TEXT NOT NULL DEFAULT 'individual',   -- 'individual' | 'escritorio'
    criado_em TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS usuarios (      -- pessoa que entra no app (login pelo Cognito: Google ou e-mail/senha)
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sub TEXT NOT NULL UNIQUE,              -- id da pessoa no Cognito
    email TEXT NOT NULL DEFAULT '',
    nome TEXT NOT NULL DEFAULT '',
    foto_url TEXT,
    escritorio_id INTEGER NOT NULL REFERENCES escritorios(id),
    papel TEXT NOT NULL DEFAULT 'dono',    -- 'dono' | 'membro'
    perfil_id INTEGER REFERENCES perfis(id) ON DELETE SET NULL,   -- a OAB desta pessoa (resumo do dia)
    criado_em TEXT NOT NULL,
    ultimo_acesso TEXT
);
CREATE INDEX IF NOT EXISTS idx_usuarios_escritorio ON usuarios(escritorio_id);

CREATE TABLE IF NOT EXISTS participacoes (   -- escritórios de cada pessoa (v1.4: pode estar em mais de um);
    -- usuarios.escritorio_id/papel/perfil_id guardam o escritório aberto agora, copiado daqui
    usuario_id INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    escritorio_id INTEGER NOT NULL REFERENCES escritorios(id) ON DELETE CASCADE,
    papel TEXT NOT NULL DEFAULT 'membro',
    perfil_id INTEGER REFERENCES perfis(id) ON DELETE SET NULL,
    PRIMARY KEY (usuario_id, escritorio_id)
);
CREATE INDEX IF NOT EXISTS idx_participacoes_escritorio ON participacoes(escritorio_id);

CREATE TABLE IF NOT EXISTS convites (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    escritorio_id INTEGER NOT NULL REFERENCES escritorios(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    codigo TEXT NOT NULL UNIQUE,
    criado_por INTEGER REFERENCES usuarios(id) ON DELETE SET NULL,
    criado_em TEXT NOT NULL,
    aceito_em TEXT
);

CREATE TABLE IF NOT EXISTS notificacoes (   -- avisos para a pessoa: hoje, menção com @ numa anotação
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    usuario_id INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,   -- quem recebe
    tipo TEXT NOT NULL DEFAULT 'mencao',
    autor_id TEXT,                         -- quem mencionou, ex. "u_12"
    autor_nome TEXT NOT NULL DEFAULT '',
    perfil_id INTEGER,                     -- perfil onde está a anotação
    publicacao_id INTEGER NOT NULL,
    anotacao_id INTEGER REFERENCES anotacoes(id) ON DELETE CASCADE,
    trecho TEXT NOT NULL DEFAULT '',
    criada_em TEXT NOT NULL,
    lida_em TEXT,
    UNIQUE (usuario_id, anotacao_id)
);
CREATE INDEX IF NOT EXISTS idx_notificacoes_usuario ON notificacoes(usuario_id, lida_em);

CREATE TABLE IF NOT EXISTS escritorio_perfis (   -- v1.5: advogados (perfis) que a pessoa pôs num escritório
    escritorio_id INTEGER NOT NULL REFERENCES escritorios(id) ON DELETE CASCADE,
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    adicionado_por INTEGER REFERENCES usuarios(id) ON DELETE SET NULL,
    adicionado_em TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (escritorio_id, perfil_id)
);
CREATE INDEX IF NOT EXISTS idx_escritorio_perfis_perfil ON escritorio_perfis(perfil_id);

CREATE TABLE IF NOT EXISTS processos_acompanhados (   -- "Acompanhar processo" (aba Salvas > Processos)
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    numero_processo TEXT NOT NULL,   -- só dígitos
    criado_em TEXT NOT NULL,
    PRIMARY KEY (perfil_id, numero_processo)
);
CREATE INDEX IF NOT EXISTS idx_processos_acompanhados_numero ON processos_acompanhados(numero_processo);

CREATE TABLE IF NOT EXISTS situacoes_processo (   -- "Situação" da ficha do processo; vale para o escritório
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    numero_processo TEXT NOT NULL,   -- só dígitos
    status TEXT NOT NULL DEFAULT '',
    fase TEXT NOT NULL DEFAULT '',
    decisao TEXT NOT NULL DEFAULT '',
    encerramento TEXT,               -- AAAA-MM-DD
    definido_por TEXT,
    definido_nome TEXT,
    definido_em TEXT NOT NULL,
    PRIMARY KEY (perfil_id, numero_processo)
);

CREATE TABLE IF NOT EXISTS clientes (   -- clientes acompanhados (aba Salvas > Clientes): todos os processos da parte
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    perfil_id INTEGER NOT NULL REFERENCES perfis(id) ON DELETE CASCADE,
    nome TEXT NOT NULL,
    nome_busca TEXT NOT NULL,        -- sem acento, minúsculo, espaços simples: compara com os destinatários
    criado_em TEXT NOT NULL,
    UNIQUE (perfil_id, nome_busca)
);

CREATE TABLE IF NOT EXISTS datajud_cache (   -- v1.11: dados do processo no DataJud (CNJ), guardados por um tempo
    numero_processo TEXT PRIMARY KEY,           -- 20 dígitos
    situacao TEXT NOT NULL,                     -- ok | nao_encontrado | indisponivel
    dados_json TEXT,                            -- ProcessoDatajud (só os campos do DataJud)
    consultado_em TEXT,                         -- última resposta do DataJud (ok ou não encontrado)
    tentado_em TEXT NOT NULL,                   -- última tentativa, mesmo com falha
    erro TEXT NOT NULL DEFAULT ''               -- mensagem da última falha ('' = última tentativa deu certo)
);

CREATE TABLE IF NOT EXISTS migracoes (nome TEXT PRIMARY KEY, feita_em TEXT NOT NULL);  -- passos que rodam uma vez só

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


# sobe quando a regra do prazo muda: a migração recalcula as publicações guardadas
VERSAO_PRAZO = 3  # 3: regra por tipo de processo (criminal, trabalhista, juizados, em dobro...)

def conectar(caminho: str) -> sqlite3.Connection:
    if caminho != ":memory:":
        Path(caminho).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(caminho, timeout=30, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.create_function("sem_acento", 1, sem_acento, deterministic=True)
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
    if "numero_processo" in {r["name"] for r in conn.execute("PRAGMA table_info(publicacoes)")}:
        conn.execute("CREATE INDEX IF NOT EXISTS idx_publicacoes_processo ON publicacoes(numero_processo)")
    colunas = {r["name"] for r in conn.execute("PRAGMA table_info(perfis)")}
    novas = {"estagiario_nome": "'Pedro'", "estagiario_icone": "'penteado'", "estagiario_cor": "'marinho'",
             "resumo_hora": "'07:00'", "tratamento": "'doutor'"}
    for coluna, padrao in novas.items():
        if coluna not in colunas:
            conn.execute(f"ALTER TABLE perfis ADD COLUMN {coluna} TEXT NOT NULL DEFAULT {padrao}")
    if "ultimo_email_em" not in colunas:
        conn.execute("ALTER TABLE perfis ADD COLUMN ultimo_email_em TEXT")
    col_pub = {r["name"] for r in conn.execute("PRAGMA table_info(publicacoes)")}
    for coluna, tipo in (("prazo_tipo", "TEXT"), ("prazo_rotulo", "TEXT"), ("prazo_data", "TEXT"),
                         ("prazo_estimada", "INTEGER"), ("prazo_calculado", "INTEGER NOT NULL DEFAULT 0"),
                         ("prazo_regra", "TEXT"), ("prazo_em_dobro", "INTEGER NOT NULL DEFAULT 0")):
        if coluna not in col_pub:
            conn.execute(f"ALTER TABLE publicacoes ADD COLUMN {coluna} {tipo}")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_pub_prazo ON publicacoes(prazo_data)")
    # dados do processo usados no tipo do prazo (bancos antigos podem não ter alguma coluna)
    extras = ", ".join(c if c in col_pub else f"'' AS {c}" for c in (
        "tribunal", "numero_processo", "orgao", "classe", "destinatarios_json", "advogados_json"))
    for r in conn.execute(
        f"SELECT id, texto, data_disponibilizacao, {extras} FROM publicacoes WHERE prazo_calculado < ?",
        (VERSAO_PRAZO,),
    ).fetchall():
        d = dict(r)
        pub = {**d, "destinatarios": json.loads(d.get("destinatarios_json") or "[]"),
               "advogados": json.loads(d.get("advogados_json") or "[]")}
        info = prazo_info(r["texto"], r["data_disponibilizacao"], pub)
        conn.execute(
            "UPDATE publicacoes SET prazo_tipo=?, prazo_rotulo=?, prazo_data=?, prazo_estimada=?, prazo_calculado=?,"
            " prazo_regra=?, prazo_em_dobro=? WHERE id=?",
            (info and info["tipo"], info and info["rotulo"], info and info["data"],
             None if not info else int(info["estimada"]), VERSAO_PRAZO, info and info.get("regra"),
             int(bool(info and info.get("em_dobro"))), r["id"]),
        )
    if "hash" not in col_pub:
        conn.execute("ALTER TABLE publicacoes ADD COLUMN hash TEXT NOT NULL DEFAULT ''")
    if "categoria" not in col_pub:
        conn.execute("ALTER TABLE publicacoes ADD COLUMN categoria TEXT")
    tipo_com = "tipo_comunicacao" if "tipo_comunicacao" in col_pub else "''"
    for r in conn.execute(f"SELECT id, {tipo_com} AS com FROM publicacoes WHERE categoria IS NULL").fetchall():
        conn.execute("UPDATE publicacoes SET categoria=? WHERE id=?", (categoria(r["com"]), r["id"]))
    conn.execute("CREATE INDEX IF NOT EXISTS idx_pub_categoria ON publicacoes(categoria)")
    if "pastas_padrao" in colunas:  # pastas prontas da versão anterior viraram categorias: remove as que
        # continuam com o nome original (as publicações continuam salvas, só saem da pasta)
        nomes = tuple(n for n, _ in PASTAS_PADRAO)
        marcas = ",".join("?" * len(nomes))
        conn.execute(
            f"DELETE FROM pasta_publicacao WHERE pasta_id IN (SELECT id FROM pastas WHERE nome IN ({marcas})"
            " AND perfil_id IN (SELECT id FROM perfis WHERE pastas_padrao = 1))", nomes)
        conn.execute(
            f"DELETE FROM pastas WHERE nome IN ({marcas})"
            " AND perfil_id IN (SELECT id FROM perfis WHERE pastas_padrao = 1)", nomes)
        conn.execute("UPDATE perfis SET pastas_padrao = 2 WHERE pastas_padrao = 1")
    if "escritorio_id" not in colunas:  # perfis antigos ficam sem dono até alguém importar com a chave
        conn.execute("ALTER TABLE perfis ADD COLUMN escritorio_id INTEGER REFERENCES escritorios(id)")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_perfis_escritorio ON perfis(escritorio_id)")
    col_anexos = {r["name"] for r in conn.execute("PRAGMA table_info(anexos)")}
    if "anotacao_id" not in col_anexos:
        conn.execute("ALTER TABLE anexos ADD COLUMN anotacao_id INTEGER REFERENCES anotacoes(id) ON DELETE CASCADE")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_anexos_anotacao ON anexos(anotacao_id)")
    _uma_vez(conn, "nota_vira_anotacao", _nota_vira_anotacao)
    conn.execute(  # v1.4: cada pessoa passa a ter a lista dos seus escritórios
        "INSERT OR IGNORE INTO participacoes (usuario_id, escritorio_id, papel, perfil_id)"
        " SELECT id, escritorio_id, papel, perfil_id FROM usuarios")
    # v1.5: cada advogado monitorado é de uma pessoa (perfis.usuario_id) e entra nos escritórios pela
    # tabela escritorio_perfis; o escritório ganha um código de convite (quem tiver o código entra)
    if "usuario_id" not in colunas:
        conn.execute("ALTER TABLE perfis ADD COLUMN usuario_id INTEGER REFERENCES usuarios(id) ON DELETE SET NULL")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_perfis_usuario ON perfis(usuario_id)")
    col_esc = {r["name"] for r in conn.execute("PRAGMA table_info(escritorios)")}
    if "codigo" not in col_esc:
        conn.execute("ALTER TABLE escritorios ADD COLUMN codigo TEXT")
    conn.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_escritorios_codigo ON escritorios(codigo)"
                 " WHERE codigo IS NOT NULL")
    _uma_vez(conn, "advogados_da_conta", _advogados_da_conta)
    # v1.6: estagiário, cor e doutor/doutora passam a ser da conta; notificações separadas por escritório
    col_usu = {r["name"] for r in conn.execute("PRAGMA table_info(usuarios)")}
    for coluna in ("estagiario_nome", "estagiario_icone", "estagiario_cor", "tratamento"):
        if coluna not in col_usu:
            conn.execute(f"ALTER TABLE usuarios ADD COLUMN {coluna} TEXT")
    if "foto" not in {r["name"] for r in conn.execute("PRAGMA table_info(perfis)")}:
        conn.execute("ALTER TABLE perfis ADD COLUMN foto TEXT")  # foto do advogado (data: URL ou https)
    col_pp = {r["name"] for r in conn.execute("PRAGMA table_info(perfil_publicacao)")}
    if "prazo_data_editada" not in col_pp:  # data final do prazo corrigida pela pessoa (feriado etc.)
        conn.execute("ALTER TABLE perfil_publicacao ADD COLUMN prazo_data_editada TEXT")
    # v1.9: quem definiu a data final e confirmação de que o prazo está certo
    for coluna in ("prazo_definido_por", "prazo_definido_nome", "prazo_definido_em", "prazo_confirmado_data",
                   "prazo_confirmado_por", "prazo_confirmado_nome", "prazo_confirmado_em"):
        if coluna not in col_pp:
            conn.execute(f"ALTER TABLE perfil_publicacao ADD COLUMN {coluna} TEXT")
    col_not = {r["name"] for r in conn.execute("PRAGMA table_info(notificacoes)")}
    if "escritorio_id" not in col_not:  # avisos antigos ficam sem escritório e aparecem em todos
        conn.execute("ALTER TABLE notificacoes ADD COLUMN escritorio_id INTEGER")
    if "estagiario" in colunas:  # versão com personagens fixos: converte e remove o campo antigo
        for antigo, (nome, icone, cor) in MIGRACAO.items():
            conn.execute(
                "UPDATE perfis SET estagiario_nome=?, estagiario_icone=?, estagiario_cor=? WHERE estagiario=?",
                (nome, icone, cor, antigo),
            )
        conn.execute("ALTER TABLE perfis DROP COLUMN estagiario")


def _uma_vez(conn: sqlite3.Connection, nome: str, passo) -> None:
    if conn.execute("SELECT 1 FROM migracoes WHERE nome=?", (nome,)).fetchone():
        return
    passo(conn)
    conn.execute("INSERT INTO migracoes (nome, feita_em) VALUES (?, datetime('now'))", (nome,))


def _advogados_da_conta(conn: sqlite3.Connection) -> None:
    """Dono de cada perfil: quem disse "sou eu" nele; senão, quem administra o escritório do perfil. Perfis de
    escritórios de verdade (não individuais) ficam ligados a eles. Perfis sem escritório (criados com a chave)
    continuam sem dono."""
    conn.execute(
        "UPDATE perfis SET usuario_id = COALESCE("
        " (SELECT pa.usuario_id FROM participacoes pa WHERE pa.perfil_id = perfis.id ORDER BY pa.papel = 'membro'"
        "  LIMIT 1),"
        " (SELECT u.id FROM usuarios u WHERE u.perfil_id = perfis.id LIMIT 1),"
        " (SELECT pa.usuario_id FROM participacoes pa WHERE pa.escritorio_id = perfis.escritorio_id"
        "  AND pa.papel = 'dono' ORDER BY pa.usuario_id LIMIT 1))"
        " WHERE usuario_id IS NULL AND escritorio_id IS NOT NULL")
    conn.execute(
        "INSERT OR IGNORE INTO escritorio_perfis (escritorio_id, perfil_id, adicionado_por)"
        " SELECT p.escritorio_id, p.id, p.usuario_id FROM perfis p JOIN escritorios e ON e.id = p.escritorio_id"
        " WHERE e.tipo = 'escritorio'")


def _nota_vira_anotacao(conn: sqlite3.Connection) -> None:
    """A nota única de antes vira a 1ª anotação (sem autor), levando os anexos que a publicação já tinha."""
    pares = conn.execute(
        "SELECT perfil_id, publicacao_id, nota, COALESCE(encontrada_em, datetime('now')) AS quando"
        " FROM perfil_publicacao WHERE COALESCE(nota, '') != ''"
        " UNION SELECT DISTINCT a.perfil_id, a.publicacao_id, '', MIN(a.criado_em) FROM anexos a"
        " WHERE a.anotacao_id IS NULL AND NOT EXISTS (SELECT 1 FROM perfil_publicacao pp WHERE pp.perfil_id=a.perfil_id"
        " AND pp.publicacao_id=a.publicacao_id AND COALESCE(pp.nota, '') != '') GROUP BY a.perfil_id, a.publicacao_id"
    ).fetchall()
    for r in pares:
        cur = conn.execute(
            "INSERT INTO anotacoes (perfil_id, publicacao_id, texto, criado_em) VALUES (?,?,?,?)",
            (r["perfil_id"], r["publicacao_id"], r["nota"], r["quando"]),
        )
        conn.execute(
            "UPDATE anexos SET anotacao_id=? WHERE perfil_id=? AND publicacao_id=? AND anotacao_id IS NULL",
            (cur.lastrowid, r["perfil_id"], r["publicacao_id"]),
        )


@contextmanager
def fechar_ao_fim(conn: sqlite3.Connection) -> Iterator[sqlite3.Connection]:
    try:
        yield conn
    finally:
        conn.close()


# nomes das pastas que a versão anterior criava sozinha (só para a migração removê-las)
PASTAS_PADRAO = [
    ("Audiência", "#E53935"), ("Citação", "#FB8C00"), ("Intimação", "#1E88E5"), ("Notificação", "#43A047"),
    ("Edital", "#8E24AA"), ("Sentença", "#6D4C41"), ("Decisão", "#FDD835"), ("Despacho", "#546E7A"),
]

