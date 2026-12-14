"""Acesso ao banco (SQL), separado por assunto. Funções recebem a conexão e devolvem dicts no formato de docs/API.md."""
from .acompanhamento import *  # noqa: F401,F403
from .anexos import *  # noqa: F401,F403
from .anotacoes import *  # noqa: F401,F403
from .contas import *  # noqa: F401,F403
from .notificacoes import *  # noqa: F401,F403
from .pastas import *  # noqa: F401,F403
from .perfis import *  # noqa: F401,F403
from .publicacoes import *  # noqa: F401,F403
from .publicacoes import _proc_fts  # noqa: F401  (usado na limpeza)
from .resumos import *  # noqa: F401,F403
