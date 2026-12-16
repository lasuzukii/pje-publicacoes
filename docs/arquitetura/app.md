# Arquitetura: app Flutter

> Seção 3.2 (frontend/). Índice: [API.md](../API.md).

### 3.2 App Flutter (`frontend/`)

Organização por camadas e por funcionalidade:

```
lib/
  main.dart                     # inicia o app (formatos pt_BR, preferências, sessão)
  app.dart                      # MaterialApp, tema, idioma, decide a 1ª tela pela etapa da sessão
  core/
    api_client.dart             # ÚNICO ponto de HTTP: X-API-Key, URL, erros → ApiException
    erros.dart                  # ApiException, códigos e mensagens do contrato
    config_store.dart           # servidor, chave, perfil escolhido, modo demonstração (no aparelho)
    constantes.dart             # nome do app, servidor padrão, UFs, tribunais, larguras de layout
    armazenamento_local.dart    # chave/valor no aparelho (Hive); em memória nos testes
    formatos.dart  texto.dart   # datas em português, acentos, máscara CNJ
    prazo_para.dart             # para quem é o prazo: quem o texto manda agir, papel da parte, provável cliente
    contagem_prazo.dart         # data final do prazo pelo tipo de processo (mesma regra de app/services/prazos.py)
    ficha_processo.dart         # ficha do detalhe: natureza, rito, instância, fórum e vara tirados da publicação
    tema.dart                   # Material 3, claro e escuro; 3 tamanhos de fonte (TamanhoFonte: título 20, corpo 15, apoio 12). Telas usam o TextTheme, sem fontSize solto
  data/
    models/                     # Perfil, Publicacao, Pasta, Pagina, Resumo, Sincronizacao, Saude, filtros
    filtro_local.dart           # busca/filtro/ordem/paginação local (usado pelo fake e pelo cache)
    repositories/
      pje_repository.dart       # interface usada pelas telas
      http_pje_repository.dart  # implementação real (docs/API.md)
      cache_pje_repository.dart # modo offline: guarda no aparelho, fila de alterações, 60 dias + salvas
      alteracao_pendente.dart   # item da fila offline (lida, salva, nota, pastas)
      fake_pje_repository.dart  # simulação em memória: modo demonstração e testes
      dados_demo.dart           # dados fictícios do modo demonstração
  features/
    sessao/                     # SessaoController: etapa de entrada, perfis, perfil atual
    configuracao/               # servidor + chave, "Testar e conectar", modo demonstração
    perfil/                     # criar/editar/trocar/excluir perfil, sincronizar
    resumo/                     # "Resumo de hoje" (tela inicial)
    publicacoes/                # histórico salvo com busca e filtros + detalhe (detalhe_widgets, anexos)
    busca/                      # aba "Geral" (busca ao vivo no Diário)
    salvas/                     # Salvas em 3 abas: Pastas, Processos e Clientes acompanhados (acompanhamento.dart: ações comuns)
    escritorio/                 # aba Escritório: Advogados + Notificações
    notificacoes/               # lista de menções com @ (dentro do Escritório)
    exportar/                   # PDF gerado no app (fonte Nunito embutida, a mesma do app)
    shell/                      # navegação (barra inferior no celular, lateral no PC) + faixa offline
  shared/
    lista_paginada.dart         # estado de lista com "Carregar mais"
    widgets/lista_com_busca.dart  # listas longas: 10 por vez, rolagem própria e busca a cada letra (também nas listas internas, como os processos de um cliente)
    recarregar_ao_mudar.dart    # recarrega telas quando os dados mudam (sincronizar, trocar perfil)
    widgets/                    # cartão de publicação, estados vazio/erro/carregando, seletores, salvar em pastas
test/
  core/  data/                  # unidade: cliente HTTP, rotas do contrato, modelos, regras
  features/fluxos_test.dart     # widget: fluxos F1–F5 de ponta a ponta
  features/usabilidade_test.dart# widget: 4 tamanhos de tela, texto grande, estados, acessibilidade
  features/pdf_test.dart  offline_salvas_test.dart  # PDF, modo offline, fila, pastas
  core/agenda_test.dart  core/acao_prazo_test.dart  features/agenda_botao_test.dart  # link do Google Agenda
  integracao/                   # contra o backend real (só com PJE_API_URL)
```

Regras do app:
- Toda chamada HTTP passa por `core/api_client.dart` (põe o token do login ou a `X-API-Key`, renova o token uma vez depois de um 401, converte erros do contrato em `ApiException(codigo, mensagem)`).
- Login: `core/login.dart` (`ServicoLogin`; `LoginCognito` usa `flutter_web_auth_2` com PKCE no navegador do sistema). Tokens e a última conta ficam no aparelho (`ConfigStore`). As rotas `/api/conta` ficam em `data/repositories/conta_repository.dart` (`ContaRepository`), separadas de `PjeRepository` porque só existem com login. Telas: `features/conta/` (entrada e Minha conta). A cópia offline é separada por pessoa (`<servidor>#<conta>`).
- As telas só conhecem `PjeRepository` (via `SessaoController.repo`); `HttpPjeRepository` implementa, `FakePjeRepository` (em `lib/`, usado no modo demonstração e nos testes) simula com as mesmas regras e erros do servidor.
- Layout responsivo: largura < 700 px → `NavigationBar` inferior; ≥ 700 px → `MenuLateral` (lista estreita de 184 px com ícone e nome, no estilo do Claude). Conteúdo limitado a 960 px de largura. Na busca ao vivo, ≥ 1000 px mostra formulário e resultados lado a lado; no celular o formulário recolhe depois de buscar.
- Textos da interface em português, sem jargão ("Últimas 24h", "Buscar", "Salvas", "Geral", "Escritório", "Perfil").
- Padrão do servidor: `http://52.67.160.198` (editável na tela de Configuração; na versão web publicada no servidor, usa o próprio endereço da página). Pode ser trocado na compilação com `--dart-define=PJE_SERVIDOR=...`; `--dart-define=PJE_CHAVE=...` pré-preenche a chave.
- Prazo: o calendário "Como contei" (`features/publicacoes/calendario_prazo.dart`) é onde a pessoa define a data do prazo (toca no dia; com mouse, o motivo de cada dia aparece ao passar por cima) e confirma que está certo; prazo confirmado mostra a bolinha verde (`BolinhaConfirmado`) em todo lugar onde o prazo aparece (ver `docs/API.md`, v1.9).
- Google Agenda: no detalhe, o quadro do prazo/audiência tem "Adicionar ao Google Agenda" (`core/agenda.dart`). É só um link de modelo de evento (`calendar.google.com/calendar/render?action=TEMPLATE`), aberto no navegador ou no app do Google Agenda: não usa a API nem pede permissão de agenda no login, e a pessoa confere e salva o evento na conta dela. Prazo vira evento de dia inteiro na data final (a corrigida pela pessoa, se houver); audiência com horário vira 1 hora no horário de Brasília. O título é a ação e quem deve agir, ex.: "Contestar – Réu Banco Exemplo S.A. (proc. …)": a ação sai do texto do ato (`core/acao_prazo.dart`: contestar, réplica, contrarrazões, recorrer, pagar, cumprir, manifestar-se…; sem verbo, "Prazo de N dias") e quem deve agir sai do mesmo "Para quem é" do detalhe (`paraQuemEhOPrazo`; sem saber quem, fica só a ação). O evento leva processo, tipo, partes, quem deve agir e de onde o app tirou isso, tribunal e o link do PJe.
- Abertura: ao carregar, o app toca uma animação Lottie (`assets/abertura/abertura.json`, pacote `lottie`) por cima da primeira tela (`shared/widgets/abertura_animada.dart`, ligada só em `main.dart`). Toca uma vez; tocar, clicar, Esc, Enter ou espaço pulam; com "reduzir animações" do aparelho não se move: mostra só o desenho final por 1,5 s (antes nem aparecia, e parecia que a abertura tinha quebrado). O fundo é o do tema salvo no aparelho: claro/escuro de `tema` (ou o do sistema) e a cor do último estagiário aberto, que a sessão guarda em `abertura_fundo_claro`/`abertura_fundo_escuro` ("#RRGGBB"). No escuro, as letras e traços escuros do desenho são clareados ao carregar. No site, `web/index.html` lê as mesmas chaves do localStorage (`flutter.<chave>`) antes de pintar, para o fundo não piscar outra cor.
- Abrir uma publicação a marca como lida. Lista, resumo e selo de não lidas se atualizam sozinhos.
- Modo offline: `CachePjeRepository` envolve o repositório HTTP. Guarda perfil, último resumo e publicações (últimos 60 dias por `data_disponibilizacao` + salvas de qualquer data; o resto é apagado a cada atualização). Sem internet mostra a faixa "Sem conexão, mostrando dados salvos em <data>", busca e lê localmente, gera PDF, e põe lida/salva/nota/pastas numa fila enviada quando a conexão volta. Busca ao vivo e Atualizar ficam desligadas com explicação.
- PDF é gerado no próprio app (publicação, resumo do dia, lista filtrada ou pasta): dados de cada publicação seguidos das páginas do documento original (rasterizadas com `printing`, `exportar/rasterizar_pdf.dart`; sem original, o texto). "Compartilhar PDF" usa a aba do sistema; "Baixar" (PDF, documento original e ZIP) grava direto: Android na pasta Downloads (canal `dignissimo/downloads` em `MainActivity.kt`, MediaStore), Windows com "Salvar como", web como download.
- Escritório (com login): cada pessoa fica sempre no próprio perfil; a janela Filtrar da aba Buscar tem "Advogado" com Todos, o próprio nome "(eu)" e o nome de cada colega, e pesquisa no escritório (`escritorio`/`advogados`); quem está em mais de um escritório escolhe também o "Escritório" (troca o aberto). Anotações são do escritório e aceitam menções com @ (`features/publicacoes/mencoes.dart`), que viram notificações.

Estado com `provider` + `ChangeNotifier` (simples e testável). A interface
depende só da interface `PjeRepository`, então os testes usam um repositório
falso e não precisam de rede.
