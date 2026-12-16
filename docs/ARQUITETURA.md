# Arquitetura — Digníssimo Estagiário (v1.0)

> Nome do app: **Digníssimo Estagiário**. "PJe" se refere só à fonte dos dados (Comunica PJe / DJEN, do CNJ).

## 1. Objetivo

Ajudar advogados a acompanhar as comunicações processuais publicadas no
Comunica PJe / DJEN (https://comunica.pje.jus.br/), com:

1. **Resumo diário pela manhã** com as publicações destinadas ao advogado.
2. **Busca por datas** e **por texto/título** (número do processo, nome da parte, palavra do texto).
3. **Perfil** que guarda automaticamente tudo que sai com o nome/OAB do advogado.
4. Extras sugeridos: marcar como lida, favoritar, anotações, filtro por tribunal,
   link para a publicação original e contagem de "novas".

## 2. Visão geral

```
 ┌──────────────────────────────┐        HTTPS/HTTP + X-API-Key        ┌──────────────────────────────────────┐
 │  App Flutter (um só código)  │ ───────────────────────────────────▶ │  Backend FastAPI (EC2 sa-east-1, BR)  │
 │  Windows .exe · Web ·        │ ◀─────────────────────────────────── │  - API REST /api/...                  │
 │  Android · iOS               │               JSON                   │  - SQLite + busca FTS5                │
 └──────────────────────────────┘                                      │  - Agendador do resumo diário (07:00) │
                                                                       │  - E-mail (SMTP, opcional)            │
                                                                       └──────────────┬───────────────────────┘
                                                                                      │ HTTPS (só aceita IP do Brasil)
                                                                                      ▼
                                                                       comunicaapi.pje.jus.br/api/v1/comunicacao
                                                         (e api-publica.datajud.cnj.jus.br: dados do processo, v1.11)
```

**Por que um backend no meio?** A API do PJe só responde a IPs brasileiros. O
servidor em São Paulo (sa-east-1) faz as consultas, guarda o histórico de cada
perfil e roda o resumo da manhã mesmo com o app fechado. Assim o app funciona
igual em qualquer lugar e em qualquer aparelho.

**Por que Flutter?** Um único código gera Web, Android, iOS e Windows (.exe).

## 3. Componentes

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

## 4. Modelo de dados (SQLite)

```
perfis(id, nome, oab_numero, oab_uf, email, receber_email, criado_em, ultima_sincronizacao)
publicacoes(id [id do PJe], data_disponibilizacao, tribunal, tipo_comunicacao, orgao,
            numero_processo, numero_processo_mascara, classe, tipo_documento, link,
            texto_html, texto, destinatarios_json, advogados_json, criado_em)
publicacoes_fts(texto, numero_processo, orgao, classe, tribunal)   -- índice de busca
perfil_publicacao(perfil_id, publicacao_id, lida, favorita, nota, encontrada_em, prazo_data_editada,
                  prazo_definido_por/nome/em, prazo_confirmado_data/por/nome/em)  -- prazo: igual no escritório
escritorios(id, nome, tipo ['individual'|'escritorio'], criado_em)       -- perfis.escritorio_id aponta para cá
usuarios(id, sub [Cognito], email, nome, foto_url, escritorio_id, papel ['dono'|'membro'], perfil_id, ...)
convites(id, escritorio_id, email, codigo, criado_por, criado_em, aceito_em)
notificacoes(id, usuario_id, tipo ['mencao'], autor_id, autor_nome, perfil_id, publicacao_id, anotacao_id,
             trecho, criada_em, lida_em)   -- uma por (usuario, anotacao)
resumos(id, perfil_id, data, total, novas, enviado_email_em, criado_em)
processos_acompanhados(perfil_id, numero_processo, criado_em)              -- Salvas > Processos
clientes(id, perfil_id, nome, nome_busca [sem acento], criado_em)          -- Salvas > Clientes (só processos do advogado, v1.12)
situacoes_processo(perfil_id, numero_processo, status, fase, decisao, encerramento,
                   definido_por, definido_nome, definido_em)              -- ficha do processo (vale no escritório)
datajud_cache(numero_processo, situacao, dados_json, consultado_em, tentado_em, erro)  -- DataJud (v1.11)
```

Uma publicação pode ser de vários advogados; por isso o vínculo fica em
`perfil_publicacao`, com os campos pessoais (lida, favorita, nota).

## 5. API REST do backend

O contrato completo (rotas, objetos JSON, erros) está em **[API.md](API.md)** — é a fonte da verdade entre backend e app.

## 6. Fluxos (verificados)

### F1. Primeiro acesso
1. App abre → não há servidor salvo → tela **Configuração** (URL já preenchida com o servidor, campo da chave).
2. "Testar conexão" chama `/api/saude` e depois `/api/perfis` (valida a chave).
   - Erro de rede → mensagem "Servidor fora do ar ou endereço errado".
   - 401 → "Chave de acesso incorreta".
3. Sem perfis → tela **Novo perfil** (nome, OAB, UF, e-mail opcional).
4. Ao salvar, backend cria o perfil e já roda a 1ª sincronização (últimos 30 dias).
5. App vai para **Resumo de hoje**.
✔ Verificado: cada passo tem estado de carregando, erro com "tentar de novo", e não há beco sem saída (sempre dá para voltar à Configuração).

### F2. Resumo diário (automático, 07:00 Brasília)
1. Agendador acorda às 07:00 (America/Sao_Paulo).
2. Para cada perfil: sincroniza os últimos 3 dias (pega publicações que entraram atrasadas).
3. Monta o resumo: publicações com data de hoje + as "novas" achadas desde o último resumo.
4. Grava em `resumos`; se o perfil tem e-mail e SMTP está configurado, envia o e-mail.
5. No app, a tela inicial mostra o resumo e um selo com o número de não lidas.
✔ Verificado: se o servidor reiniciar depois das 07:00, ao subir ele roda o resumo atrasado do dia (não perde o dia). Falha de um perfil não impede os outros. Rodar duas vezes no mesmo dia não duplica (resumo é único por perfil+data).

### F3. Busca no histórico (por data e por texto)
1. Aba **Buscar** (no que já foi separado) → campo de busca + período (De/Até) + tribunal + "só não lidas".
2. Backend usa FTS5 (`q`) — acha palavras do texto, número do processo (com ou sem pontuação), órgão e classe. Sem `q`, lista por data.
3. Resultado paginado, mais recentes primeiro; tocar abre o **Detalhe** (texto limpo, marcar lida, favoritar, nota, abrir no PJe, copiar nº do processo).
✔ Verificado: período inválido (De > Até) é bloqueado no app; busca vazia lista tudo; termos com acento funcionam (FTS5 `unicode61 remove_diacritics`).

### F4. Busca ao vivo no PJe (a "busca do site")
1. Aba **Geral** (todo o Diário, ao vivo): nome do advogado, OAB/UF, nº do processo, tribunal, período, texto.
2. Backend chama a API do PJe com esses filtros (exige pelo menos um filtro de pessoa/processo **ou** período de no máximo 31 dias, para não sobrecarregar).
3. Filtro de texto aplicado no servidor sobre o conteúdo devolvido (a API pública não tem busca por palavra).
4. Cada resultado pode ser **salvo no perfil**.
✔ Verificado: erro 429 (muitas consultas) → backend espera e tenta de novo; se continuar, o app mostra "O PJe pediu para esperar, tente em instantes". Sem IP brasileiro → mensagem clara.

### F5. Sincronizar manualmente
O app lê o Diário sozinho (ao abrir, trocar de perfil ou voltar para o app; no máximo a cada 30 min por perfil), sem
botão de atualizar. Arrastar a lista para baixo em Últimas 24h/Buscar → `POST /sincronizar` → mostra "X novas publicações".

## 6.1 Divisão do trabalho

- `backend/` + `deploy/` + `.github/workflows/`: backend, servidor EC2, CI e .exe.
- `frontend/`: app Flutter.
- O contrato `docs/API.md` não muda sem combinar dos dois lados. Para testar o app sem PJe, rode o backend com `PJE_FONTE=fixtures` (usa `backend/tests/fixtures/`).

## 6.2 Onde ficam os dados e o que funciona sem internet
- **Servidor (fonte da verdade):** SQLite em `/var/lib/pje-app/pje.db` no EC2. Backup diário às 03:30 (Brasília) do banco e
  dos anexos (`/var/lib/pje-app/anexos`, sem o cache de PDFs originais) em `/var/lib/pje-app/backups/` (últimos 14 dias, `deploy/backup.sh`, timer `pje-backup.timer`).
- **Aparelho:** endereço do servidor, chave e uma cópia local (cache) do perfil, do último resumo, das publicações dos últimos 60 dias (até 1.000, as mais recentes; as mais antigas saem do aparelho, mas continuam no servidor) e de todas as salvas, de qualquer data.
- **Retenção no servidor:** o que está em **Salvas** fica para sempre, e também o que tem nota, anotação ou anexo e as publicações de processos e clientes acompanhados. O resto sai depois de 60 dias (na rotina das 07:00): publicações do advogado com `data_disponibilizacao` de mais de 60 dias saem da lista dele, e resultados da busca ao vivo que não estão em nenhum perfil são apagados 60 dias depois de entrar no servidor.
- **Precisa de internet:** sincronizar com o PJe, dados do DataJud na ficha do processo, busca ao vivo, receber resumo/e-mail (o servidor faz sozinho às 07:00).
- **Funciona offline:** ver e buscar nas publicações já baixadas, ler, gerar PDF, marcar lida/favorita/nota (fila enviada quando a conexão volta; depois o app relê contadores e listas). Se o servidor recusar uma alteração da fila (publicação apagada, dado inválido), ela sai da fila e o app avisa; erro do servidor (5xx) fica na fila para a próxima tentativa. Anexar arquivo precisa de internet.
- **E-mail:** configurado no servidor com `sudo bash /opt/pje-app/src/deploy/configurar_email.sh` (SMTP; Gmail com senha de app).

## 7. Segurança e privacidade (protótipo)
- Chave única `APP_API_KEY` no `.env` do servidor; o app guarda a chave no aparelho.
- O servidor só guarda dados públicos do DJEN + perfis criados pelo usuário.
- v1.0 usa HTTP no IP do servidor. **Próximo passo recomendado:** domínio + HTTPS (Let's Encrypt) e login por usuário.

## 8. Implantação
- `deploy/instalar.sh`: instala Python, cria usuário de serviço, ambiente virtual, `.env`, serviço `systemd` (`pje-backend`) e `nginx` na porta 80 repassando `/api` para o backend.
- Atualizações: o mesmo script, que é idempotente.
- `.exe`: GitHub Actions (máquina Windows) compila `flutter build windows` e publica um `.zip` com o `.exe` e as DLLs.

## 9. Testes
- Backend: `pytest` com respostas reais simuladas (fixtures JSON no formato do PJe) — cliente, sincronização, deduplicação, busca FTS, resumo, agendador, autenticação.
- App: testes de widget simulando o uso real (primeiro acesso, criar perfil, buscar por texto, filtrar por data, marcar lida, busca ao vivo, mensagens de erro), testes de usabilidade em 4 tamanhos de tela (320 px a 1366 px), texto ampliado, estados de carregando/vazio/erro e diretrizes de acessibilidade (alvos de toque, rótulos, contraste). `test/integracao/` roda o fluxo completo contra o backend real (`PJE_FONTE=fixtures`).
- Validação real: `deploy/validar.sh` roda no servidor e confere a busca de verdade no PJe.

## Login e cópia de segurança na AWS

```
 App ──(1) tela de entrada (Google ou e-mail)──▶ Amazon Cognito (sa-east-1, grátis até 10 mil pessoas/mês)
  │  ◀──(2) id_token (1 h) + refresh_token (90 dias)─┘
  └──(3) Authorization: Bearer id_token ──▶ Backend (EC2) ── confere a assinatura com as chaves do Cognito
                                              │
                                              └── todo dia 03:30: backup do banco + anexos ──▶ S3 (60 dias)
```
Os dados continuam no servidor (SQLite); o Cognito só cuida de quem é a pessoa. Tudo é criado pela pilha
`deploy/aws/dignissimo.yaml`; o passo a passo para a dona do projeto está em `docs/LOGIN-AWS.md`.
