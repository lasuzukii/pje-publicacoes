# App (`frontend/lib/`, Flutter)

- Telas dependem só de `PjeRepository` (`data/repositories/pje_repository.dart`). Implementações: `http_` (real), `cache_` (offline), `fake_` + `dados_demo.dart` (demonstração e testes). Modelos: `data/models/`.
- Telas: `features/<assunto>/` (publicacoes e detalhe, busca, resumo, salvas = aba Salvas com pastas, perfil, escritorio, notificacoes, conta/login, configuracao, exportar = PDF e downloads, shell = navegação).
- Estado global: `features/sessao/sessao_controller.dart`.
- Comum: `core/` (api_client, tema, texto, estagiarios, prazos, categorias, voz, login); widgets em `shared/widgets/`.
- Offline: fila de alterações enviada quando a conexão volta; erro 4xx tira da fila e avisa, 5xx fica para a próxima tentativa. Anexar arquivo precisa de internet.
- Testes: `frontend/test/{core,data,features}`; `test/integracao/` precisa de backend rodando. Os testes cobrem telas de 320 a 1366 px, texto ampliado e acessibilidade (alvos de toque, rótulos, contraste).
- Plataformas: Android, Windows (.exe, instalador `deploy/windows/instalador.iss`) e Web, todos gerados pelo CI (`.github/workflows/build.yml`).
