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
| `app/db.py` | Conexão SQLite, criação das tabelas e do índice de busca FTS5. |
| `app/pje_client.py` | Único ponto que fala com a API do PJe: paginação, re-tentativa em erro 429/5xx, normalização dos itens. |
| `app/repositories/` | SQL separado por assunto: `perfis`, `publicacoes` (e índice de busca), `pastas`, `anexos`, `resumos`. |
| `app/services/sync.py` | Sincroniza um perfil: busca por OAB **e** por nome, junta sem duplicar, grava. |
| `app/services/busca.py` | Busca ao vivo no PJe (filtros + filtro de texto) e busca no histórico salvo. |
| `app/services/resumo.py` | Monta o resumo do dia e envia por e-mail. |
| `app/services/email.py` | Envio SMTP (desligado se não configurado). |
| `app/services/encaminhar.py` | Monta o e-mail de uma publicação encaminhada, na voz do estagiário. |
| `app/services/layout_email.py` | HTML comum aos e-mails (cabeçalho com a foto do estagiário, moldura, selo de prazo). |
| `app/services/estagiarios.py` | Nome, ícone e cor do estagiário; destaque e cálculo de prazos no texto. |
| `app/scheduler.py` | Tarefa em segundo plano que dispara o resumo todo dia na hora configurada (fuso America/Sao_Paulo). |
| `app/routers/*` | Endpoints REST, um arquivo por assunto: `perfis`, `publicacoes`, `pastas`, `anexos`, `busca`, `email`, `sistema`. |
| `app/deps.py` | Conexão por requisição, chave de acesso, erros padronizados e `perfil_ou_404`/`publicacao_ou_404`. |
| `app/main.py` | Monta o FastAPI, CORS, autenticação por chave, inicia o agendador. |

### 3.2 App Flutter (`frontend/`)

Organização por camadas e por funcionalidade:

```
lib/
  main.dart                 # inicia o app
  app.dart                  # MaterialApp, tema, rotas, decide 1ª tela
  core/                     # configuração, cliente HTTP, erros, formatação
  data/models/              # Perfil, Publicacao, Resumo, Pagina
  data/repositories/        # PjeRepository (interface) + implementação HTTP
  features/
    configuracao/           # tela de servidor + chave
    perfil/                 # criar/escolher perfil
    resumo/                 # resumo do dia (tela inicial)
    publicacoes/            # histórico salvo com busca e filtros + detalhe
    busca/                  # busca ao vivo no PJe
    shell/                  # navegação (barra inferior no celular, lateral no PC)
  shared/widgets/           # cartões, estados vazio/erro/carregando
test/                       # testes de unidade e de widget (repositório falso)
```

Regras do app:
- Toda chamada HTTP passa por `core/api_client.dart` (põe `X-API-Key`, converte erros do contrato em `ApiException(codigo, mensagem)`).
- As telas só conhecem `PjeRepository`; `HttpPjeRepository` implementa, `FakePjeRepository` (em `test/` e também usado no modo demonstração) simula.
- Layout responsivo: largura < 700 px → `NavigationBar` inferior; ≥ 700 px → `NavigationRail` lateral.
- Textos da interface em português, sem jargão ("Publicações", "Buscar no PJe", "Resumo de hoje").
- Padrão do servidor: `http://52.67.160.198` (editável na tela de Configuração).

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
perfil_publicacao(perfil_id, publicacao_id, lida, favorita, nota, encontrada_em)
resumos(id, perfil_id, data, total, novas, enviado_email_em, criado_em)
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
1. Tela **Publicações** → campo de busca + período (De/Até) + tribunal + "só não lidas".
2. Backend usa FTS5 (`q`) — acha palavras do texto, número do processo (com ou sem pontuação), órgão e classe. Sem `q`, lista por data.
3. Resultado paginado, mais recentes primeiro; tocar abre o **Detalhe** (texto limpo, marcar lida, favoritar, nota, abrir no PJe, copiar nº do processo).
✔ Verificado: período inválido (De > Até) é bloqueado no app; busca vazia lista tudo; termos com acento funcionam (FTS5 `unicode61 remove_diacritics`).

### F4. Busca ao vivo no PJe (a "busca do site")
1. Tela **Buscar no PJe**: nome do advogado, OAB/UF, nº do processo, tribunal, período, texto.
2. Backend chama a API do PJe com esses filtros (exige pelo menos um filtro de pessoa/processo **ou** período de no máximo 31 dias, para não sobrecarregar).
3. Filtro de texto aplicado no servidor sobre o conteúdo devolvido (a API pública não tem busca por palavra).
4. Cada resultado pode ser **salvo no perfil**.
✔ Verificado: erro 429 (muitas consultas) → backend espera e tenta de novo; se continuar, o app mostra "O PJe pediu para esperar, tente em instantes". Sem IP brasileiro → mensagem clara.

### F5. Sincronizar manualmente
Botão "Atualizar" no Resumo/Publicações → `POST /sincronizar` → mostra "X novas publicações".

## 6.1 Divisão do trabalho

- `backend/` + `deploy/` + `.github/workflows/`: backend, servidor EC2, CI e .exe.
- `frontend/`: app Flutter.
- O contrato `docs/API.md` não muda sem combinar dos dois lados. Para testar o app sem PJe, rode o backend com `PJE_FONTE=fixtures` (usa `backend/tests/fixtures/`).

## 6.2 Onde ficam os dados e o que funciona sem internet
- **Servidor (fonte da verdade):** SQLite em `/var/lib/pje-app/pje.db` no EC2. Backup diário às 03:30 (Brasília) em
  `/var/lib/pje-app/backups/` (últimos 14 dias, `deploy/backup.sh`, timer `pje-backup.timer`).
- **Aparelho:** endereço do servidor, chave e uma cópia local (cache) do perfil, do último resumo e das publicações dos últimos 90 dias (as mais antigas saem do aparelho, mas continuam no servidor).
- **Retenção no servidor:** publicações salvas no perfil ficam para sempre (é o histórico do advogado). Resultados da busca ao vivo que não foram salvos são apagados após 30 dias (na rotina das 07:00).
- **Precisa de internet:** sincronizar com o PJe, busca ao vivo, receber resumo/e-mail (o servidor faz sozinho às 07:00).
- **Funciona offline:** ver e buscar nas publicações já baixadas, ler, gerar PDF, marcar lida/favorita/nota (fila enviada quando a conexão volta).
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
- App: testes de widget simulando o uso real (primeiro acesso, criar perfil, buscar por texto, filtrar por data, marcar lida, busca ao vivo, mensagens de erro), em tamanho de celular e de PC.
- Validação real: `deploy/validar.sh` roda no servidor e confere a busca de verdade no PJe.
