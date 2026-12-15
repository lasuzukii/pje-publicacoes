# Backend (`backend/app/`, FastAPI + SQLite/FTS5)

- Rotas: `routers/` (um arquivo por assunto: perfis, publicacoes, pastas, anexos, anotacoes, busca, email, conta, sistema). SQL: `repositories/` (mesmos nomes + contas, notificacoes, resumos).
- PJe: `pje_client.py` é o único ponto que fala com o PJe (só aceita IP do Brasil; 429 = esperar e tentar de novo).
- Sincronizar perfil: `services/sync.py`. Busca ao vivo: `services/busca.py`. Busca no histórico: FTS5 (`unicode61 remove_diacritics`).
- Prazos e audiências no texto: `services/estagiarios.py` (regra em `regras.md`).
- E-mail: envio `services/email.py`; resumo diário `services/resumo.py` + `scheduler.py`; moldura HTML `services/layout_email.py`; encaminhar `services/encaminhar.py`; rota `routers/email.py`.
- Login/escritórios: `auth.py` (Cognito, ver `docs/LOGIN-AWS.md`), `routers/conta.py`, `repositories/contas.py`.
- Tabelas e migrações: `db.py`. Config/.env: `config.py`.
- Testes: `backend/tests/` (`test_api.py` é o maior; respostas do PJe simuladas em `tests/fixtures/`, usadas também por `PJE_FONTE=fixtures`).
