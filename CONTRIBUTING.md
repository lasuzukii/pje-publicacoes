# Como contribuir

Padrões de nomes para commits, branches e releases do Digníssimo Estagiário.
Vale para pessoas e para agentes.

## Commits e títulos de PR

Seguimos o [Conventional Commits](https://www.conventionalcommits.org/pt-br/v1.0.0/):
`tipo(área opcional): descrição curta`, com a descrição em português e em minúsculas.

| Tipo       | Quando usar                                   | Exemplo                                          |
|------------|-----------------------------------------------|--------------------------------------------------|
| `feat`     | funcionalidade nova                           | `feat: aba de anotações`                         |
| `fix`      | correção de bug                               | `fix(app): prazo errado em feriado`              |
| `docs`     | só documentação                               | `docs: explica o backup no S3`                   |
| `refactor` | muda o código sem mudar o comportamento       | `refactor(backend): separa o cliente do PJe`     |
| `perf`     | deixa mais rápido                             | `perf(app): lista carrega por páginas`           |
| `test`     | só testes                                     | `test: cobre o cálculo de dias úteis`            |
| `style`    | aparência do código (formatação), sem lógica  | `style: formata com ruff`                        |
| `build`    | dependências, versão do app, empacotamento    | `build: versão 1.3.1`                            |
| `ci`       | GitHub Actions                                | `ci: publica o .apk no release`                  |
| `chore`    | manutenção que não entra em nenhum dos outros | `chore: limpa arquivos antigos de design`        |
| `revert`   | desfaz um commit anterior                     | `revert: feat: aba de anotações`                 |

Áreas comuns: `app`, `backend`, `deploy`, `email`, `design`.
Mudança que quebra compatibilidade (por exemplo, no contrato de `docs/API.md`) leva `!`: `feat(backend)!: ...`.

Os PRs entram na `main` por *squash*, então **o título do PR vira a mensagem do commit**.
O GitHub Actions confere o título de todo PR (`.github/workflows/titulo-pr.yml`).

## Branches

`tipo/descricao-curta`, com os mesmos tipos dos commits:
`feat/anotacoes`, `fix/prazo-feriado`, `docs/backup-s3`.

Branches criados pelo Claude Code começam com `claude/` (o nome é escolhido pela ferramenta).
Branches especiais: `main` (versão oficial) e `web-build` (gerado pelo GitHub Actions; não mexer).

## Versões e releases

- Versão no formato `MAJOR.MINOR.PATCH` (ex.: `1.3.1`): PATCH para correções, MINOR para funcionalidades novas, MAJOR para mudanças grandes que quebram compatibilidade.
- Tag anotada `vX.Y.Z` cuja mensagem é o resumo curto do release:

  ```sh
  git tag -a v1.3.1 -m "Últimas 24h, documento original e estagiário com nome fixo"
  git push origin v1.3.1
  ```

- O GitHub Actions gera o `.apk` e o `.exe`, cria o release com a lista de PRs e dá o título
  **`v1.3.1 — Últimas 24h, documento original e estagiário com nome fixo`**.
- Releases de teste (pré-lançamento) são automáticos: `Prévia da PR #14 — build 104` e `Prévia da main — build 94`.
