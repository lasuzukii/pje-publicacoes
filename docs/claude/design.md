# Design

- **Estagiários** (`API.md` › "Estagiários"): lista de desenhos (`estagiario_icone`), quais são femininos e as 8 cores (`estagiario_cor`, principal + fundo claro). Nome fixo: "seu Digníssimo Estagiário" / "sua Digníssima Estagiária"; trata o usuário por "chefe".
- Desenhos: estilo giz, fundo transparente. Gerador em `design/estagiarios/gerar.py` e `novos.py`; PNGs prontos em `backend/app/static/estagiarios/` (não abra). Código do app: `frontend/lib/core/estagiarios.dart`.
- Tema claro/escuro e cores de prazo: `frontend/lib/core/tema.dart`. Balões de fala usam a cor principal com texto branco (contraste ≥ 4,5:1).
- E-mail diário (`API.md`, logo após a tabela de cores): remetente, assunto, cabeçalho e destaques de prazo em âmbar. Código: `backend/app/services/layout_email.py`.
- Textos de ajuda: `frontend/lib/core/ajudas.dart`; formatação de texto: `core/texto.dart` e `core/texto_formatado.dart`.
