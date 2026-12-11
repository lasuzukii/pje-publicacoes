# Instruções para agentes

- Nome do produto: **Digníssimo Estagiário** (arquivos sem acento: `DignissimoEstagiario`). "PJe" só como fonte dos dados (Comunica PJe/DJEN). Repositório, pacote `pje_publicacoes` e caminhos do servidor ficam como estão.

- Leia `docs/ARQUITETURA.md` e `docs/API.md` antes de mudar código. `docs/API.md` é o contrato entre backend e app: mudou um lado, mude o outro e o documento.
- Idioma do produto, nomes de campos JSON, textos de interface e mensagens de commit: português do Brasil.
- Backend: `backend/` (FastAPI). Testes: `cd backend && pytest`. Use `PJE_FONTE=fixtures` para rodar sem acesso ao PJe (o PJe só aceita IPs brasileiros).
- App: `frontend/` (Flutter, pacote `pje_publicacoes`). Testes: `cd frontend && flutter test`. Telas dependem só de `PjeRepository`.
- Servidor de produção: EC2 sa-east-1, IP 52.67.160.198, instalado por `deploy/instalar.sh`. Não há acesso SSH a partir dos agentes; a dona do projeto cola os comandos.
