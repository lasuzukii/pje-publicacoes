# Instruções para agentes

Leia só o arquivo da área da tarefa (tabela abaixo). Não varra o repositório.

## Regras gerais
- Produto: **Digníssimo Estagiário** (arquivos sem acento: `DignissimoEstagiario`). "PJe" só como fonte dos dados (Comunica PJe/DJEN). Repositório, pacote `pje_publicacoes` e caminhos do servidor ficam como estão.
- Português do Brasil em campos JSON, textos de interface e mensagens de commit.
- `docs/API.md` é o contrato backend ↔ app: mudou um lado, mude o outro e o documento. Não leia `docs/API.md` (37 KB) nem `docs/ARQUITETURA.md` (20 KB) inteiros: `grep -n '^#' <arquivo>` e leia só a seção.
- Versão em 4 lugares (mude juntos): `backend/app/config.py` (`VERSAO`), `frontend/pubspec.yaml`, `frontend/lib/core/constantes.dart` (`versaoApp`), `frontend/lib/data/repositories/fake_pje_repository.dart`.
- Trabalhe no branch `claude/...` da sessão; PR para `main`. O CI publica APK/.exe de teste como Release `teste-pr-<n>`.

## Comandos
- Backend: `cd backend && pip install -q -r requirements-dev.txt && pytest -q tests/test_x.py -k nome` (só o teste afetado; lint `ruff check app tests`). Sem PJe: `PJE_FONTE=fixtures`.
- App: o container não tem Flutter, não instale. O CI roda `flutter analyze` e `flutter test`; veja com `gh api repos/lasuzukii/pje-publicacoes/commits/<sha>/check-runs`.

## Qual arquivo ler
| Tarefa | Arquivo |
| --- | --- |
| Rota, SQL, sincronização, e-mail, login, testes do servidor | `docs/claude/backend.md` |
| Tela, estado, cache offline, widgets, testes do app | `docs/claude/frontend.md` |
| Visão geral, servidor, deploy, dados e backups | `docs/claude/arquitetura.md` |
| Prazos, audiências, categorias, Salvas, retenção, resumo diário | `docs/claude/regras.md` |
| Estagiários, cores, tema, visual do e-mail, textos de ajuda | `docs/claude/design.md` |

## Não leia (gasta tokens)
- `frontend/build/`, `frontend/.dart_tool/`, `pubspec.lock`, `frontend/{ios,android,windows}/` (só se a tarefa for da plataforma), `frontend/web/icons/`.
- Imagens e fontes: `backend/app/static/estagiarios/*.png`, `frontend/assets/`, `*.ttf`, `*.ico`, `*.keystore`.
- Histórico inteiro do git: use `git log --oneline -10` e `git show --stat`.
- Arquivos com mais de 800 linhas (`fake_pje_repository.dart`, `sessao_controller.dart`, `cache_pje_repository.dart`): use `grep -n` e leia por intervalo.
