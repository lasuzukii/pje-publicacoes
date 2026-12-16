# Contrato da API REST (backend ↔ app) — v1

Este arquivo é **a fonte da verdade** entre o backend (`backend/`) e o app
Flutter (`frontend/`). Qualquer mudança aqui precisa ser feita nos dois lados.

- Base: `http://<servidor>/api` (no EC2: `http://52.67.160.198/api`; local: `http://localhost:8000/api`).
- Formato: JSON UTF-8. Datas: `AAAA-MM-DD`. Data/hora: ISO 8601 (`2026-12-10T07:00:03-03:00`).
- Autenticação, em todas as rotas **exceto** `GET /api/saude` (ver "Contas, login e escritório"):
  - `Authorization: Bearer <id_token>` do Amazon Cognito (login com Google ou e-mail/senha): a pessoa só vê os perfis do seu escritório;
  - ou `X-API-Key: <chave>` (administração da dona do servidor; vê tudo).
- Nomes de campos em `snake_case`, em português.

## Onde achar cada assunto (leia só o arquivo do assunto)

| Assunto | Arquivo |
|---|---|
| Erros padrão e objetos (Perfil, Publicacao, Pasta, Estagiários, Destaques, Pagina, Resumo, Sincronizacao, Saude). | [api/erros-e-objetos.md](api/erros-e-objetos.md) |
| Tabela de rotas de perfis, publicações, pastas, resumo e busca ao vivo. | [api/rotas-base.md](api/rotas-base.md) |
| Perfil e Publicacao: campos novos, ordenação, categoria, pastas, e-mail diário, documento original, anotações, anexos, encaminhar. | [api/publicacoes-v1.1.md](api/publicacoes-v1.1.md) |
| Conta, Convite, login (Cognito) e escritório. | [api/contas-e-login.md](api/contas-e-login.md) |
| Pesquisa e anotações do escritório, menções com @, Notificacao. | [api/escritorio-mencoes-notificacoes.md](api/escritorio-mencoes-notificacoes.md) |
| Conta com vários advogados, prazo editável, notificações por escritório. | [api/advogados-da-conta.md](api/advogados-da-conta.md) |
| ProcessoAcompanhado e ClienteAcompanhado. | [api/salvas.md](api/salvas.md) |
| Prazo por tipo de processo, definido no calendário e confirmado. | [api/prazo.md](api/prazo.md) |
| Tela Novidades e janela de busca. | [api/novidades.md](api/novidades.md) |
| SituacaoProcesso, ProcessoDatajud e cliente só com o advogado. | [api/ficha-processo-datajud.md](api/ficha-processo-datajud.md) |

Os títulos que o código cita continuam iguais, dentro desses arquivos (por exemplo "Contagem do prazo" em `api/prazo.md`, "DataJud" em `api/ficha-processo-datajud.md`).
Mudou uma rota ou objeto: edite o arquivo do assunto, nos dois lados (backend e app).
