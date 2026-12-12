# Instruções para agentes

- Nome do produto: **Digníssimo Estagiário** (arquivos sem acento: `DignissimoEstagiario`). "PJe" só como fonte dos dados (Comunica PJe/DJEN). Repositório, pacote `pje_publicacoes` e caminhos do servidor ficam como estão.

- Leia `docs/ARQUITETURA.md` e `docs/API.md` antes de mudar código. `docs/API.md` é o contrato entre backend e app: mudou um lado, mude o outro e o documento.
- Idioma do produto, nomes de campos JSON, textos de interface e mensagens de commit: português do Brasil.
- Commits e títulos de PR no padrão Conventional Commits, com descrição em português: `feat: aba de anotações`, `fix(app): prazo errado em feriado`. O título do PR vira o commit na `main` (squash) e o CI confere. Releases: tag anotada `vX.Y.Z` com o resumo na mensagem (`git tag -a v1.3.1 -m "resumo"`), o título fica `v1.3.1 — resumo`. Detalhes em `CONTRIBUTING.md`.
- Backend: `backend/` (FastAPI). Testes: `cd backend && pytest`. Use `PJE_FONTE=fixtures` para rodar sem acesso ao PJe (o PJe só aceita IPs brasileiros).
- App: `frontend/` (Flutter, pacote `pje_publicacoes`). Testes: `cd frontend && flutter test`. Telas dependem só de `PjeRepository`.
- Servidor de produção: EC2 sa-east-1, IP 52.67.160.198, instalado por `deploy/instalar.sh`. Não há acesso SSH a partir dos agentes; a dona do projeto cola os comandos.
