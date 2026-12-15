# Instruções para agentes

Este arquivo é o mapa do projeto. Use-o para ir direto ao arquivo certo, sem varrer o repositório.

## Regras
- Produto: **Digníssimo Estagiário** (arquivos sem acento: `DignissimoEstagiario`). "PJe" só como fonte dos dados (Comunica PJe/DJEN). Repositório, pacote `pje_publicacoes` e caminhos do servidor ficam como estão.
- Português do Brasil em campos JSON, textos de interface e mensagens de commit.
- `docs/API.md` é o contrato backend ↔ app: mudou um lado, mude o outro e o documento.
- Não leia `docs/API.md` (37 KB) nem `docs/ARQUITETURA.md` (20 KB) inteiros. Use `grep -n '^#' docs/API.md` e leia só a seção do assunto.
- Telas do app dependem só de `PjeRepository`.
- Versão em 4 lugares (mude juntos): `backend/app/config.py` (`VERSAO`), `frontend/pubspec.yaml`, `frontend/lib/core/constantes.dart` (`versaoApp`), `frontend/lib/data/repositories/fake_pje_repository.dart`.

## Comandos
- Backend: `cd backend && pip install -q -r requirements-dev.txt && pytest -q` (lint: `ruff check app tests`). Sem PJe: `PJE_FONTE=fixtures` (o PJe só aceita IP do Brasil).
- Rode só o teste afetado: `pytest -q tests/test_api.py -k nome`.
- App: o container não tem Flutter. Não instale; o GitHub Actions (`.github/workflows/build.yml`) roda `flutter analyze`, `flutter test` e gera APK, .exe e web em cada PR. Veja o resultado com `gh api repos/lasuzukii/pje-publicacoes/commits/<sha>/check-runs`.
- Deploy (produção, EC2 sa-east-1, IP 52.67.160.198): só a partir de `main`. A dona cola no servidor `sudo bash /opt/pje-app/src/deploy/atualizar.sh` (puxa `main` e o branch `web-build`, depois roda `deploy/instalar.sh`). Agentes não têm SSH.

## Branches e PR
- Trabalhe no branch `claude/...` indicado pela sessão; PR para `main`; mensagens de commit em português.
- O CI publica APK/.exe de teste como Release `teste-pr-<n>`.

## Onde fica cada coisa
Backend `backend/app/` (FastAPI + SQLite/FTS5):
- Rotas: `routers/` (um arquivo por assunto: perfis, publicacoes, pastas, anexos, anotacoes, busca, email, conta, sistema). SQL: `repositories/` (mesmos nomes + contas, notificacoes, resumos).
- PJe: `pje_client.py` (único ponto que fala com o PJe); sincronizar perfil: `services/sync.py`; busca: `services/busca.py`.
- Prazos e audiências (destaque e cálculo no texto): `services/estagiarios.py`; no app: `frontend/lib/core/prazos.dart`.
- E-mail: envio `services/email.py`; resumo diário `services/resumo.py` + `scheduler.py` (07:00 Brasília); moldura HTML `services/layout_email.py`; encaminhar `services/encaminhar.py`; rota `routers/email.py`.
- Login/escritórios: `auth.py` (Cognito), `routers/conta.py`, `repositories/contas.py`. Tabelas: `db.py`. Config/.env: `config.py`.
- Testes: `backend/tests/` (`test_api.py` é o maior; fixtures em `tests/fixtures/`).

App `frontend/lib/`:
- Telas: `features/<assunto>/` (publicacoes e detalhe, busca, resumo, salvas = aba Salvas com pastas, perfil, escritorio, notificacoes, conta/login, configuracao, exportar = PDF e downloads, shell = navegação).
- Estado global: `features/sessao/sessao_controller.dart`.
- Dados: `data/repositories/` (`pje_repository.dart` interface; `http_` real; `cache_` offline; `fake_` + `dados_demo.dart` demonstração e testes); modelos em `data/models/`.
- Comum: `core/` (api_client, tema, textos, estagiarios, voz, login); widgets em `shared/widgets/`.
- Testes: `frontend/test/{core,data,features}`; `test/integracao` precisa de backend rodando.

Outros: `deploy/` (scripts do servidor, instalador Windows `deploy/windows/instalador.iss`), `docs/LOGIN-AWS.md` (Cognito/S3), `design/` (gerador dos estagiários).

## Não leia (gasta tokens sem ajudar)
- Gerados ou binários: `frontend/build/`, `frontend/.dart_tool/`, `pubspec.lock`, `frontend/ios/`, `frontend/android/` e `frontend/windows/` (só se a tarefa for da plataforma), `frontend/web/icons/`.
- Imagens e fontes: `backend/app/static/estagiarios/*.png` (80 fotos), `frontend/assets/`, `*.ttf`, `*.ico`, `deploy/android/debug.keystore`.
- Histórico do git inteiro: use `git log --oneline -10` e `git show --stat`.
- Prefira `grep -n` e leituras com intervalo de linhas a abrir arquivos grandes inteiros (`fake_pje_repository.dart`, `sessao_controller.dart`, `cache_pje_repository.dart` passam de 800 linhas).
