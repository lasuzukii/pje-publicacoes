# Instruções para agentes

- Nome do produto: **Digníssimo Estagiário** (arquivos sem acento: `DignissimoEstagiario`). "PJe" só como fonte dos dados (Comunica PJe/DJEN). Repositório, pacote `pje_publicacoes` e caminhos do servidor ficam como estão.

- Antes de mudar código, leia só a seção relevante de `docs/ARQUITETURA.md` e `docs/API.md`, sob demanda (procure pelo assunto; não leia os documentos inteiros). `docs/API.md` é o contrato entre backend e app: mudou um lado, mude o outro e o documento.
- Idioma do produto, nomes de campos JSON, textos de interface e mensagens de commit: português do Brasil.
- Commits e títulos de PR no padrão Conventional Commits, com descrição em português: `feat: aba de anotações`, `fix(app): prazo errado em feriado`. O título do PR vira o commit na `main` (squash) e o CI confere. Releases: tag anotada `vX.Y.Z` com o resumo na mensagem (`git tag -a v1.3.1 -m "resumo"`), o título fica `v1.3.1 — resumo`. Detalhes em `CONTRIBUTING.md`.
- Backend: `backend/` (FastAPI). Testes: `cd backend && pytest`. Use `PJE_FONTE=fixtures` para rodar sem acesso ao PJe (o PJe só aceita IPs brasileiros).
- App: `frontend/` (Flutter, pacote `pje_publicacoes`). Testes: `cd frontend && flutter test`. Telas dependem só de `PjeRepository`.
- Servidor de produção: EC2 sa-east-1, IP 52.67.160.198, instalado por `deploy/instalar.sh`. Não há acesso SSH a partir dos agentes; a dona do projeto cola os comandos.

## Mapa rápido
- `backend/app/` (`routers/` um por assunto, `repositories/` SQL, `services/` regras como `prazos.py`), `backend/tests/` (fixtures em `tests/fixtures/`).
- `frontend/lib/`: `core/` (regras: prazos, tema, login), `data/` (modelos e repositórios), `features/` (uma pasta por tela), `shared/` (widgets). Testes em `frontend/test/`.
- `deploy/` (scripts do servidor), `design/` (geradores dos desenhos; PNG/SVG só aqui), `docs/`. Sem acento nos nomes de arquivos de entrega.
- Não leia `frontend/web/pdfjs/`, `frontend/assets/`, `pubspec.lock` nem binários (ver `.claudeignore`).

## Deploy (a dona cola os comandos no servidor)
- Atualizar: `sudo bash /opt/pje-app/src/deploy/atualizar.sh [ramo]` (baixa o ramo, instala a versão web do branch `web-build` e roda `instalar.sh`; sem ramo = `main`).
- Conferir busca real no PJe: `sudo bash /opt/pje-app/src/deploy/validar.sh [NOME] [OAB] [UF]`. Também: `backup.sh`, `restaurar_backup.sh`, `sondar.sh`, `configurar_email.sh`, `configurar_login.sh`, `ativar_https.sh`.
- CI (`.github/workflows/build.yml`): ruff + pytest, `flutter analyze` + `flutter test`, build Windows (.exe) e Android (.apk, chave fixa em `deploy/android/`).

## Regras do app já decididas
- Tamanho da letra: 3 opções, escolhidas no Perfil (`SessaoController.tamanhoLetra`, aplicado em `app.dart`).
- Listas: 10 itens por página, com busca. Temas: claro, escuro e do sistema.
- Prazo: data final calculada por tipo de processo (`backend/app/services/prazos.py` e `frontend/lib/core/contagem_prazo.dart` devem dar o mesmo resultado); a pessoa corrige e confirma no calendário "Como contei".
- DataJud: dados da ficha do processo vêm do servidor (em andamento no PR 48; confira `docs/API.md`).
- Mudou UI/API: atualize `docs/API.md`/`docs/ARQUITETURA.md` no mesmo PR.

## Branches e PRs (um PR sai da main e volta para a main)
- Toda branch nasce da `main` atualizada e o PR tem base `main`. Nunca abra PR sobre a branch de outro PR (pilha): em 13 a 15/12 uma cadeia de 24 PRs ficou 3 dias sem entrar na main e virou um PR gigante (#41).
- Se um pedido depende de outro ainda aberto, ponha os dois no mesmo PR, ou espere o primeiro ser mesclado e só então abra o segundo. PR só para "juntar" outros PRs é sinal de que a regra foi quebrada.
- Um assunto ou tela por PR, pequeno, mesclado no mesmo dia ou no seguinte. Versão (tag `vX.Y.Z`) é marcada no merge.
- PR fechado sem merge: confirme que o conteúdo entrou por outro PR; depois apague a branch.

## Economia de tokens
- Pedido só para **testar o site**: não gere APK, instalador, release nem prints extras; rode só o necessário (`flutter test` do arquivo afetado, `pytest -k`).
- Ajuste visual pequeno: modelo menor. Pedidos da mesma tela entram juntos em um PR.
- Sem Flutter instalado no ambiente, rode só o backend e diga que o app foi validado pelo CI.
