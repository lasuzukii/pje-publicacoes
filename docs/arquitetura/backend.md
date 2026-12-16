# Arquitetura: backend

> Seção 3.1 (backend/). Índice: [API.md](../API.md).

### 3.1 Backend (`backend/`)

| Módulo | Responsabilidade |
|---|---|
| `app/config.py` | Lê variáveis do `.env` (chave da API, caminho do banco, hora do resumo, SMTP). |
| `app/texto.py` | Funções de texto comuns: `sem_acento`, `so_digitos`, `email_valido`. |
| `app/db.py` | Conexão SQLite, criação das tabelas e do índice de busca FTS5. |
| `app/pje_client.py` | Único ponto que fala com a API do PJe: paginação, re-tentativa em erro 429/5xx, normalização dos itens. |
| `app/datajud_client.py` | Único ponto que fala com o DataJud (CNJ): tribunal pelo número CNJ, consulta `api_publica_<tribunal>/_search`, junta os graus num `ProcessoDatajud`. |
| `app/services/datajud.py` | Cache do DataJud (`datajud_cache`), consulta em segundo plano e respostas `buscando`/`indisponivel` sem derrubar nada. |
| `app/repositories/` | SQL separado por assunto: `perfis`, `publicacoes` (e índice de busca), `pastas`, `acompanhamento` (processos e clientes acompanhados), `anexos`, `resumos`. |
| `app/services/sync.py` | Sincroniza um perfil: busca por OAB **e** por nome, junta sem duplicar, grava; depois lê os processos e clientes acompanhados (guardados no servidor, fora da lista do perfil). |
| `app/services/busca.py` | Busca ao vivo no PJe (filtros + filtro de texto) e busca no histórico salvo. |
| `app/services/resumo.py` | Monta o resumo do dia e envia por e-mail. |
| `app/services/email.py` | Envio SMTP (desligado se não configurado). |
| `app/services/encaminhar.py` | Monta o e-mail de uma publicação encaminhada, na voz do estagiário. |
| `app/services/layout_email.py` | HTML comum aos e-mails (cabeçalho com a foto do estagiário, moldura, selo de prazo). |
| `app/services/estagiarios.py` | Nome, ícone e cor do estagiário; destaque de prazo/audiência no texto. |
| `app/services/prazos.py` | Data final do prazo pelo tipo de processo (cível, trabalhista, criminal, juizados, eleitoral, em dobro, recesso, feriados). |
| `app/scheduler.py` | Tarefa em segundo plano que dispara o resumo todo dia na hora configurada (fuso America/Sao_Paulo). |
| `app/routers/*` | Endpoints REST, um arquivo por assunto: `perfis`, `publicacoes`, `pastas`, `acompanhamento`, `anexos`, `busca`, `email`, `sistema`. |
| `app/deps.py` | Conexão por requisição, erros padronizados e `perfil_ou_404`/`publicacao_ou_404`. |
| `app/auth.py` | Quem chama: token do Cognito (`Authorization: Bearer`, confere com as chaves públicas do Cognito) ou a chave de administração; bloqueia perfil de outro escritório. |
| `app/repositories/contas.py` + `app/routers/conta.py` | Pessoas, escritórios (ou conta individual; a pessoa pode estar em vários, tabela `participacoes`, um aberto por vez), convites e importação dos perfis antigos. |
| `app/repositories/notificacoes.py` | Notificações de menção com @ nas anotações (aba Notificações do app). |
| `app/main.py` | Monta o FastAPI, CORS, autenticação por chave, inicia o agendador. |
