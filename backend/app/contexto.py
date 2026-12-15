"""Dados da requisição que o SQL precisa sem passar por todas as funções."""
from __future__ import annotations

from contextvars import ContextVar

# escritório aberto de quem chamou (None: chave de administração, agendador ou testes diretos no banco).
# Decide quais perfis dividem anotações e entram na pesquisa do escritório.
escritorio_aberto: ContextVar[int | None] = ContextVar("escritorio_aberto", default=None)
