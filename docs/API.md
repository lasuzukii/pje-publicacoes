# Contrato da API REST (backend ↔ app) — v1

Este arquivo é **a fonte da verdade** entre o backend (`backend/`) e o app
Flutter (`frontend/`). Qualquer mudança aqui precisa ser feita nos dois lados.

- Base: `http://<servidor>/api` (no EC2: `http://52.67.160.198/api`; local: `http://localhost:8000/api`).
- Formato: JSON UTF-8. Datas: `AAAA-MM-DD`. Data/hora: ISO 8601 (`2026-12-10T07:00:03-03:00`).
- Autenticação, em todas as rotas **exceto** `GET /api/saude` (ver "Contas, login e escritório"):
  - `Authorization: Bearer <id_token>` do Amazon Cognito (login com Google ou e-mail/senha): a pessoa só vê os perfis do seu escritório;
  - ou `X-API-Key: <chave>` (administração da dona do servidor; vê tudo).
- Nomes de campos em `snake_case`, em português.

## Erros

Todo erro devolve status HTTP ≠ 2xx e o corpo:

```json
{ "detail": { "codigo": "chave_invalida", "mensagem": "Chave de acesso incorreta." } }
```

| HTTP | `codigo` | Quando | O que o app mostra |
|---|---|---|---|
| 401 | `chave_invalida` | Falta/errada `X-API-Key` (e sem token) | "Chave de acesso incorreta" + botão para Configuração |
| 401 | `sessao_expirada` | Token do login vencido/inválido | o app renova o token uma vez; se falhar, volta à tela de entrada |
| 401 | `login_necessario` | Rota de `/api/conta` chamada só com a chave | "Entre com sua conta" |
| 403 | `somente_dono` | Membro tentou convidar, remover ou renomear o escritório | a `mensagem` do servidor |
| 404 | `nao_encontrado` | Perfil/publicação não existe | "Não encontrado" |
| 422 | `parametros_invalidos` | Filtro inválido (ex.: `inicio` > `fim`, busca sem filtro) | a `mensagem` do servidor |
| 503 | `pje_limite` | PJe devolveu 429 mesmo após novas tentativas | "O PJe pediu para esperar. Tente em instantes." |
| 502 | `email_falhou` | SMTP recusou (senha errada, servidor fora) | a `mensagem` do servidor |
| 502 | `pje_indisponivel` | PJe fora do ar / tempo esgotado / bloqueio de IP | a `mensagem` do servidor |

Todo 422 (inclusive validação automática de campos) vem nesse mesmo formato, com uma `mensagem` legível.

## Objetos

### Perfil
```json
{
  "id": 1,
  "nome": "Maria Souza",
  "oab_numero": "123456",
  "oab_uf": "SP",
  "email": "maria@exemplo.com",
  "receber_email": true,
  "estagiario_nome": "Digníssimo Estagiário",
  "estagiario_icone": "penteado",
  "estagiario_cor": "marinho",
  "criado_em": "2026-12-10T20:01:00-03:00",
  "ultima_sincronizacao": "2026-12-10T20:01:09-03:00",
  "total": 42,
  "nao_lidas": 5
}
```
`ultima_sincronizacao` pode ser `null`. `email` pode ser `""`.
`estagiario_icone` e `estagiario_cor` = o estagiário que o usuário escolheu (desenho e cor principal do app e do e-mail;
ver "Estagiários" abaixo). `estagiario_nome` continua no JSON por compatibilidade, mas desde a v1.3.1 o nome é fixo e
ninguém o usa: o app e os e-mails sempre dizem "Digníssimo Estagiário" ou "Digníssima Estagiária" (conforme o desenho).
Servidor antigo sem esses campos: o app usa `penteado`, `marinho`.

### PerfilEntrada (corpo de POST/PUT)
```json
{ "nome": "Maria Souza", "oab_numero": "123456", "oab_uf": "SP", "email": "", "receber_email": true,
  "estagiario_nome": "Digníssimo Estagiário", "estagiario_icone": "penteado", "estagiario_cor": "marinho" }
```
Regras dos campos `estagiario_*`: todos opcionais; ausente = mantém o atual (no POST, o padrão: Pedro, `penteado`, `marinho`).
`estagiario_nome` sem espaços nas pontas, até 30 caracteres; é guardado mas ignorado (o app v1.3.1 manda o nome fixo). `estagiario_icone` e `estagiario_cor` só
os ids das tabelas abaixo. Fora disso → 422 `parametros_invalidos`. O campo antigo `estagiario` deixa de existir: perfis
que tinham `estagiario` viram nome/ícone/cor equivalentes (`otavio` → Otávio, `penteado`, `marinho`; `beatriz` → Beatriz,
`coque`, `vinho`; `caio` → Caio, `cachos`, `verde`; `helena` → Helena, `chanel`, `petroleo`; `joaquim` → Joaquim, `careca`, `ameixa`). `nome` obrigatório (mín. 3 letras). `oab_numero` só dígitos (pode ser vazio se só quiser acompanhar pelo nome). `oab_uf` 2 letras maiúsculas, obrigatório se houver `oab_numero`.

### Publicacao
```json
{
  "id": 456789012,
  "data_disponibilizacao": "2026-12-09",
  "tribunal": "TJSP",
  "tipo_comunicacao": "Intimação",
  "orgao": "1ª Vara Cível do Foro Central",
  "numero_processo": "00012345620268260100",
  "numero_processo_mascara": "0001234-56.2026.8.26.0100",
  "classe": "PROCEDIMENTO COMUM CÍVEL",
  "tipo_documento": "Despacho",
  "link": "https://comunica.pje.jus.br/...",
  "texto": "Texto limpo, sem HTML...",
  "texto_html": "<p>Texto original...</p>",
  "destinatarios": [ { "nome": "JOÃO DA SILVA", "polo": "A" } ],
  "advogados": [ { "nome": "MARIA SOUZA", "numero_oab": "123456", "uf_oab": "SP" } ],
  "lida": false,
  "favorita": false,
  "nota": "",
  "salva": true,
  "pastas": [3, 7]
}
```
- `lida`, `favorita`, `nota` são do perfil. Na busca ao vivo sem `perfil_id` vêm `false/false/""`.
- `salva` = a publicação já está guardada no histórico do perfil (técnico; não é o "Salvas" da interface).
- `favorita` = aparece na interface como **"Salva"** (estrela/marcador). Estar em qualquer pasta implica `favorita = true`;
  `favorita = false` tira a publicação de todas as pastas.
- `pastas` = ids das pastas onde a publicação está (pode ser vazia).
- `polo`: `"A"` ativo, `"P"` passivo (ou vazio).

### Pasta
```json
{ "id": 3, "nome": "Prazos urgentes", "cor": "#E53935", "total": 12, "criado_em": "2026-12-11T00:10:00-03:00" }
```
Nome único por perfil (sem diferenciar maiúsculas). `cor` opcional (`""` ou `#RRGGBB`).

### Estagiários

O usuário escolhe o desenho e a cor principal do estagiário ("Escolha seu estagiário") e pode mudar depois no
Perfil. O nome não se edita (v1.3.1): todos são **"Digníssimo Estagiário"** ou **"Digníssima Estagiária"**,
conforme o desenho, para reforçar o nome do app. O estagiário fala com o usuário como "chefe" no app e no e-mail; o
remetente do resumo é "Digníssimo Estagiário" / "Digníssima Estagiária" (sem "seu/sua" no e-mail) e o da publicação encaminhada é
"Digníssimo Estagiário, assistente virtual de <nome>". Padrão: `penteado`, `marinho`. Os balões de fala do app
(inclusive o quadro de prazo no detalhe) usam a cor principal com texto branco.

Desenhos (estilo giz, fundo transparente, roupa em grafite neutro; o círculo de fundo é pintado na cor "fundo
claro" escolhida). Arquivos `estagiario-<icone>.png` (256 px) em `/mnt/project-files/design/estagiarios/`.
"Feminino" decide "Digníssima Estagiária" em vez de "Digníssimo Estagiário".

| `estagiario_icone` | Desenho | Feminino |
| --- | --- | --- |
| `penteado` | Cabelo penteado de lado e óculos quadrados | não |
| `coque` | Coque e óculos redondos | sim |
| `cachos` | Cabelo cacheado e crachá | não |
| `chanel` | Cabelo chanel ruivo e sardas | sim |
| `careca` | Careca com barba grisalha e gravata-borboleta | não |
| `trancas` | Trança longa e brincos (v1.3.1) | sim |
| `grisalha` | Cabelo grisalho curto, óculos gatinho e colar de pérolas (v1.3.1) | sim |
| `veu` | Véu azul e alfinete dourado (v1.3.1) | sim |
| `barbudo` | Barba cheia e laterais raspadas (v1.3.1) | não |
| `topete` | Topete preto e óculos retangulares (v1.3.1) | não |

Cores (texto branco sobre a cor principal passa de 4,5:1):

| `estagiario_cor` | Nome | Cor principal | Fundo claro |
| --- | --- | --- | --- |
| `marinho` | Marinho | `#1E3A6E` | `#E3E9F5` |
| `vinho` | Vinho | `#7A2340` | `#F6E4EA` |
| `verde` | Verde | `#2E6B4F` | `#E2F0E8` |
| `petroleo` | Petróleo | `#0F6670` | `#DDF0F1` |
| `ameixa` | Ameixa | `#5B3F8C` | `#ECE6F5` |
| `grafite` | Grafite | `#3F4654` | `#E8EAEE` |
| `terracota` | Terracota | `#9A3F1F` | `#F7E5DD` |
| `oliva` | Oliva | `#545A1C` | `#EEEFDC` |

E-mail diário: remetente "Digníssimo Estagiário" (ou "Digníssima Estagiária"), sem "seu/sua"; assunto "Chefe, N publicações hoje (M com prazo ou audiência)"
(sem a parte entre parênteses quando M = 0; "Chefe, nada novo hoje" quando N = 0); cabeçalho na cor principal
com o "perfil" do estagiário: foto à esquerda (PNG redondo de 40 px, anexo inline `cid:`: o desenho sobre um círculo
no fundo claro da cor escolhida; e-mail não mostra SVG) e, à direita, o nome em destaque,
"Digníssimo Estagiário" ("Digníssima Estagiária" nos desenhos femininos); embaixo, menor, "Resumo de <data>";
fecho "Respeitosamente, Digníssimo Estagiário" (ou "Digníssima Estagiária"). Destaques de prazo/audiência em âmbar (`#8A5A00` sobre `#FFF4DC`), sempre com
"confira no texto". Rodapé: os prazos são encontrados automaticamente no texto; confira a publicação original.

### Destaques de prazo e audiência

Regra comum ao app (`frontend/lib/core/prazos.dart`) e ao servidor (contagem do assunto do e-mail). Aplicada ao
`texto` sem acentos e em minúsculas; audiência tem prioridade; vale a primeira ocorrência.

- Audiência: `audiencia[^.;]{0,120}?(\d{1,2})/(\d{1,2})/(\d{2,4})(?:[^.;\d]{0,25}?(\d{1,2})\s*(?:h|:)\s*(\d{2})?)?`
  → "Audiência: 20/01/2027 às 14h".
- Prazo: `(?:prazo\s+(?:legal\s+)?(?:de\s+)?|no\s+prazo\s+de\s+|em\s+|dentro\s+de\s+)(N)\s*(?:\([^)]{1,20}\)\s*)?(?:dias?(\s+(?:uteis|corridos))?|(horas))`,
  onde N = 1 a 3 dígitos ou por extenso (um, dois, tres, quatro, cinco, seis, sete, oito, dez, doze, quinze, vinte,
  trinta, quarenta, sessenta, noventa); dias de 1 a 365, horas de 1 a 240 → "Prazo: 15 dias" / "Prazo: 5 dias úteis" /
  "Prazo: 48 horas".
- A data final é sempre estimada (ver "v1.8: contagem do prazo por tipo de processo").

### Pagina (lista paginada)
```json
{ "itens": [ /* Publicacao */ ], "pagina": 1, "itens_por_pagina": 20, "total": 57, "tem_mais": true }
```

### Resumo
```json
{
  "perfil_id": 1,
  "data": "2026-12-10",
  "total": 3,
  "novas": 2,
  "gerado_em": "2026-12-10T07:00:12-03:00",
  "enviado_email_em": null,
  "publicacoes": [ /* Publicacao */ ]
}
```
`total` = publicações do resumo; `novas` = quantas ainda não lidas.

### Sincronizacao
```json
{ "encontradas": 12, "novas": 3, "inicio": "2026-11-10", "fim": "2026-12-10" }
```

### Saude
```json
{ "status": "ok", "versao": "1.0.0", "hora_servidor": "2026-12-10T20:00:00-03:00", "fuso": "America/Sao_Paulo",
  "resumo_hora": "07:00", "email_ativo": false, "pje": null,
  "login": { "regiao": "sa-east-1", "dominio": "dignissimo-estagiario.auth.sa-east-1.amazoncognito.com",
             "cliente_id": "abc123" } }
```
`login` é `null` quando o servidor não tem login configurado (só chave de acesso).
`pje` é `null`, ou com `?verificar_pje=1`: `{ "alcancavel": true, "mensagem": "OK" }`.

## Rotas

| Método | Rota | Corpo / parâmetros | Resposta |
|---|---|---|---|
| GET | `/api/saude` | `verificar_pje=1` opcional | `Saude` |
| GET | `/api/perfis` | — | `[Perfil]` |
| POST | `/api/perfis` | `PerfilEntrada`; `sincronizar=true` (padrão) faz a 1ª sincronização de 30 dias | `201 Perfil` |
| GET | `/api/perfis/{id}` | — | `Perfil` |
| PUT | `/api/perfis/{id}` | `PerfilEntrada` | `Perfil` |
| DELETE | `/api/perfis/{id}` | — | `204` |
| POST | `/api/perfis/{id}/sincronizar` | `dias` (1–90, padrão 30; o app oferece até 60, porque a limpeza diária tira do perfil o que tem mais de 60 dias e não está em Salvas) | `Sincronizacao` |
| GET | `/api/perfis/{id}/publicacoes` | `q`, `inicio`, `fim`, `tribunal`, `somente_nao_lidas`, `somente_favoritas` (= "Salvas"), `pasta_id`, `sem_pasta` (salvas fora de qualquer pasta), `pagina` (1..), `itens_por_pagina` (1–100, padrão 20) | `Pagina` |
| GET | `/api/perfis/{id}/publicacoes/{pub_id}` | — | `Publicacao` |
| PATCH | `/api/perfis/{id}/publicacoes/{pub_id}` | `{ "lida"?: bool, "favorita"?: bool, "nota"?: str }` | `Publicacao` |
| POST | `/api/perfis/{id}/publicacoes/{pub_id}/salvar` | — (a publicação precisa ter vindo de uma busca ao vivo recente) | `Publicacao` |
| PUT | `/api/perfis/{id}/publicacoes/{pub_id}/pastas` | `{ "pastas": [3, 7] }` (lista completa; `[]` tira de todas). Funciona também com item da busca ao vivo (guarda no perfil). | `Publicacao` |
| GET | `/api/perfis/{id}/pastas` | — | `[Pasta]` (ordem alfabética) |
| POST | `/api/perfis/{id}/pastas` | `{ "nome": "...", "cor": "#RRGGBB" }` | `201 Pasta` (422 se o nome já existe) |
| PUT | `/api/perfis/{id}/pastas/{pasta_id}` | `{ "nome": "...", "cor": "..." }` | `Pasta` |
| DELETE | `/api/perfis/{id}/pastas/{pasta_id}` | — (as publicações continuam salvas) | `204` |
| POST | `/api/perfis/{id}/publicacoes/marcar-todas-lidas` | `data` opcional | `{ "atualizadas": n }` |
| GET | `/api/perfis/{id}/resumo` | `data` (padrão hoje no fuso do servidor) ou `ultimas_24h=true` (v1.3.1, só sem `data`) | `Resumo` (com `ultimas_24h=true`: as publicações com data de ontem ou hoje, ou encontradas nas últimas 24 h com data dos últimos 7 dias; vem `"ultimas_24h": true`) |
| POST | `/api/perfis/{id}/resumo/enviar` | `data` opcional; ou `desde_aviso=true` (só sem `data`, + `todos_meus=true` opcional) | `Resumo` (com `desde_aviso=true`: só o que foi encontrado desde o último aviso diário até agora, a mesma janela do Atualizar; é uma cópia avulsa e não conta como aviso diário; vem `"desde_aviso": true` e `ultimo_aviso`) |
| POST | `/api/email/teste` | `para` (e-mail) | `{ "enviado": true, "para": "..." }` |
| GET | `/api/busca` | `perfil_id`, `nome`, `oab`, `uf`, `parte`, `processo`, `tribunal`, `inicio`, `fim`, `texto`, `pagina` | `Pagina` |

### Detalhes da busca no histórico (`/publicacoes`)
- `q`: palavras (todas precisam aparecer, sem diferenciar acento/maiúscula), ou número de processo com ou sem pontuação. Aspas para frase exata: `"tutela de urgência"`. Também acha o nome das partes (`destinatarios`).
- Ordem: `data_disponibilizacao` desc, depois `id` desc.

### Detalhes da busca ao vivo (`/busca`)
Regras confirmadas na API real do PJe (10/12/2026):
- Filtros que o PJe aceita sozinhos: `nome`, `oab` (+`uf`), `parte`, `processo` (com ou sem máscara), `tribunal`, `texto`.
  `texto` é busca do próprio PJe no conteúdo da publicação.
- Sem nenhum deles, só período: o PJe devolve **no máximo 5 itens por página** (`itens_por_pagina` = 5) e o
  período precisa ter no máximo 31 dias (senão 422). Com algum filtro, `itens_por_pagina` = 100.
- Sem `inicio`/`fim`: últimos 30 dias.
- `total` é aproximado: o PJe limita a contagem em 10.000 e, filtrando só por tribunal, informa o tamanho da página.
  Use `tem_mais` para decidir se mostra "Carregar mais".
- Cada item retornado fica guardado no servidor, para que `.../salvar` funcione depois. O que não for salvo em nenhum perfil é apagado 60 dias depois (rotina das 07:00).

## v1.1 (servidor já implementado; combinar no app)

### Perfil
- `resumo_hora`: `"HH:MM"` (padrão `"07:00"`, horário de Brasília). Opcional no POST/PUT; ausente = mantém; formato inválido → 422.
- O e-mail diário de cada perfil sai no seu `resumo_hora` e traz **tudo o que foi encontrado desde o último e-mail enviado**
  (mais as publicações do dia). Se o servidor estiver fora no horário, envia assim que voltar.
- `tratamento`: `"doutor"` (padrão) ou `"doutora"`; usado na saudação do e-mail ("Olá, doutora Maria!"). Opcional no
  POST/PUT; ausente = mantém; outro valor → 422.
- `salvas` (só leitura): quantas publicações o perfil tem em Salvas (`favorita = true`). `total` continua sendo todas as
  publicações guardadas no perfil (as encontradas pela sincronização também), então o app deve usar `salvas` para
  "N publicações salvas".
- Campos do estagiário: ver "Estagiários" (`estagiario_nome`, `estagiario_icone`, `estagiario_cor`).

### Publicacao: campos novos
```json
"prazo": { "tipo": "prazo", "rotulo": "Prazo: 15 dias", "data": "2026-12-28", "estimada": true },
"anexos": [ { "id": 7, "nome": "foto.jpg", "tipo": "image/jpeg", "tamanho": 183422, "criado_em": "2026-12-11T01:02:03-03:00" } ]
```
- `prazo` é `null` quando o texto não tem prazo/audiência. Audiência: `data` = a do texto, `estimada = false`
  (`data` pode ser `null` se a data do texto for inválida). Prazo em dias: `data` estimada pelo CPC
  (publicação = 1º dia útil após a disponibilização; contagem a partir do 1º dia útil seguinte; **dias úteis por padrão**
  (art. 219), corridos só quando o texto diz "corridos"; dia útil = segunda a sexta fora dos feriados nacionais (1/1,
  carnaval seg/ter, sexta-feira santa, 21/4, 1/5, Corpus Christi, 7/9, 12/10, 2/11, 15/11, 20/11, 25/12); o **recesso de
  20/12 a 20/01** não conta (art. 220); fim em dia que não conta vai para o próximo que conta; feriados estaduais,
  municipais e suspensões locais não entram), `estimada = true`. Rótulo: "Prazo: 15 dias", "Prazo: 5 dias úteis" ou
  "Prazo: 10 dias corridos", como o texto diz. Exemplo: disponibilizado em 11/12/2026, "15 dias" → 04/02/2027.
  O servidor recalcula as publicações guardadas quando a regra muda (`prazo_calculado` = versão da regra, hoje 3).
  **Desde a v1.8 a contagem depende do tipo de processo** (ver "v1.8: contagem do prazo por tipo de processo").
  O app mostra "aprox." quando `estimada` e mantém "confira no texto".
- Na busca ao vivo, `anexos` vem sempre `[]`.

### Ordenação
`GET /api/perfis/{id}/publicacoes` e `GET /api/busca` aceitam `ordem`:
- `data_desc` (padrão): disponibilização mais recente primeiro;
- `data_asc`: mais antiga primeiro;
- `prazo`: só itens com `prazo.data` de hoje em diante, do mais próximo ao mais distante.
Na busca ao vivo a ordenação vale para a página buscada (o app reordena ao carregar mais páginas). Valor inválido → 422.

### Categoria (obrigatória)
Toda `Publicacao` tem `"categoria"`: id estável calculado do `tipo_comunicacao` do PJe (sem acento/minúsculo, por trecho):

| id | Nome na tela | quando `tipo_comunicacao` contém |
|---|---|---|
| `intimacao` | Intimação | "intimac" |
| `citacao` | Citação | "citac" |
| `notificacao` | Notificação | "notific" |
| `edital` | Edital | "edital" |
| `lista_distribuicao` | Lista de distribuição | "distribui" |
| `pauta` | Pauta de julgamento | "pauta" |
| `outros` | Outros | vazio ou qualquer outro valor |

`GET /api/perfis/{id}/publicacoes` e `GET /api/busca` aceitam `categoria=intimacao,citacao` (uma ou várias, OU).
Id desconhecido → 422. Na busca ao vivo o filtro vale para a página buscada. O app calcula igual no modo offline.

### Pastas
Perfil novo nasce **sem pastas**: Salvas tem só as pastas que a pessoa cria. A migração remove as 8 pastas que a versão
anterior criava sozinha (Audiência, Citação, Intimação, Notificação, Edital, Sentença, Decisão, Despacho) quando ainda têm
o nome original; as publicações que estavam nelas continuam salvas. Nada é salvo automaticamente.

### E-mail diário
Por publicação, só: título (`<Categoria> · <tribunal> · Processo <número>`), prazo com data
("Prazo: 15 dias · até 28/12/2026 (aprox.)" ou "Audiência: 20/01/2027 às 14h"), classe processual e os botões
"Abrir no site" (`link`) e "Abrir no app" (`<APP_URL>/#/publicacao/<id>`; `APP_URL` no `.env` do servidor, preenchido
pelo instalador com `http://<IP>`; sem `APP_URL`, o botão não aparece). Sem trecho do texto.

### Documento original
`GET /api/perfis/{id}/publicacoes/{pub_id}/original` (exige `X-API-Key`) devolve o PDF oficial da comunicação, com
`Content-Disposition` `publicacao-<processo>-<data>.pdf`. O servidor tenta, nesta ordem: a certidão do Comunica PJe pelo
`hash` da comunicação e o `link`, só se ele responder um PDF direto (páginas de consulta com captcha/login não servem).
Fica guardado no servidor depois da 1ª vez. Quando não der: `404` com `codigo` `original_indisponivel` (o app usa só o
PDF que ele mesmo gera). Funciona só pelo servidor (o PJe só atende IP brasileiro).

### Anotações (várias por publicação)
`Publicacao` ganha `anotacoes`, da mais nova para a mais antiga:
```json
"anotacoes": [ { "id": 3, "texto": "Ligar para o cliente", "autor": { "id": "u_12", "nome": "Dra. Maria" },
                 "criado_em": "2026-12-11T15:02:03-03:00", "editado_em": null,
                 "anexos": [ { "id": 7, "nome": "foto.jpg", "tipo": "image/jpeg", "tamanho": 183422,
                               "criado_em": "...", "anotacao_id": 3 } ] } ]
```
- `autor` é `null` até existir login (o id da conta é texto, ex. `"u_12"`).
- `Publicacao.anexos` continua com **todos** os anexos (para ZIP e PDF); cada `Anexo` traz `anotacao_id` (ou `null`).
- `nota` continua, só para compatibilidade: é o texto das anotações juntas (mais antiga → mais nova, separadas por
  linha em branco), atualizado pelo servidor a cada mudança.
- Migração (uma vez): a nota antiga vira a 1ª anotação, sem autor, com os anexos que a publicação já tinha; publicação
  com anexos e sem nota ganha uma anotação vazia com esses anexos.
- Na busca ao vivo, `anotacoes` vem `[]`.

| Método | Rota | Corpo | Resposta |
|---|---|---|---|
| POST | `/api/perfis/{id}/publicacoes/{pub_id}/anotacoes` | `{ "texto": "até 10000" }` (pode ser vazio) | `201 Anotacao` (guarda a publicação no perfil se veio da busca ao vivo) |
| PATCH | `/api/perfis/{id}/publicacoes/{pub_id}/anotacoes/{anot_id}` | `{ "texto": "..." }` | `Anotacao` (preenche `editado_em`) |
| DELETE | `/api/perfis/{id}/publicacoes/{pub_id}/anotacoes/{anot_id}` | — | `204` (apaga os anexos dela) |

Anexos de uma anotação: as mesmas rotas de anexos, com o campo opcional `anotacao_id` no multipart do POST
(anotação de outra publicação ou inexistente → 404). `GET /api/perfis/{id}/publicacoes` aceita `autor_id`
(só publicações com alguma anotação dessa conta) e `q` também acha o texto de qualquer anotação.

### Busca na anotação
Em `GET /api/perfis/{id}/publicacoes`, `q` também acha a anotação (`nota`) do perfil: o item entra se o texto da
publicação bate (como antes) **ou** se a nota tem todas as palavras digitadas (sem diferenciar acento e maiúsculas).
O modo offline do app faz igual.

### Saudação do e-mail diário
Começa com "Olá, doutor `<primeiro nome do perfil>`!" (sem "Bom dia"; "Dr."/"Dra." no cadastro são ignorados).

### Anexos do comentário
| Método | Rota | Corpo | Resposta |
|---|---|---|---|
| POST | `/api/perfis/{id}/publicacoes/{pub_id}/anexos` | multipart, campo `arquivo` (até 10 MB; jpg, jpeg, png, gif, webp, heic, pdf, doc, docx, xls, xlsx, odt, ods, txt, rtf, csv; até 30 por publicação) | `201 Anexo` (413 `arquivo_grande`; 422 tipo/vazio/limite) |
| GET | `/api/perfis/{id}/publicacoes/{pub_id}/anexos/{anexo_id}` | — (exige `X-API-Key`) | o arquivo |
| DELETE | `/api/perfis/{id}/publicacoes/{pub_id}/anexos/{anexo_id}` | — | `204` |
Anexar a um resultado da busca ao vivo guarda a publicação no perfil.

### Encaminhar por e-mail
`POST /api/perfis/{id}/publicacoes/{pub_id}/encaminhar`
```json
{ "para": ["cliente@x.com"], "mensagem": "opcional, até 2000", "incluir_nota": false, "incluir_anexos": true }
```
`para` aceita lista (até 10) ou texto separado por vírgula/ponto e vírgula. Resposta `{ "enviado": true, "para": [...], "anexos": n }`.
Remetente "`<estagiário>`, assistente virtual de `<nome do advogado>`", "Responder para" = e-mail do perfil; começa com
"Olá! Sou `<estagiário>`, assistente virtual de `<advogado>`, que pediu para lhe encaminhar esta publicação.", seguido do cabeçalho
(processo, tribunal, órgão, tipo, partes, advogados, prazo e link; **sem o corpo do texto**)
e (opcional) a anotação e os anexos (máx. 20 MB juntos). O app atual compartilha PDF/link pelo próprio aparelho e não usa esta rota.
Erros: 422 (e-mail não configurado, destinatário inválido, anexos grandes demais), 502 `email_falhou`.

### No app (sem rota nova)
- **Detalhe da publicação** (v1.4): duas abas, como no Escritório. **Publicação**: título, as etiquetas logo abaixo,
  o prazo, o número do processo (copiável), os itens que abrem (partes, advogados, mais detalhes) e o texto.
  **Documento original**: o original desenhado página por página (fica montado ao trocar de aba). Sem perfil, só a
  primeira. O app lembra a última aba aberta.
- **Para quem é o prazo** (v1.5, revisto em v1.5.1; `frontend/lib/core/prazo_para.dart`, sem campo novo; só aparece quando a publicação tem prazo ou audiência, no cartão e no detalhe): com o
  `texto`, os `destinatarios` e os `advogados` da publicação. O Diário costuma intimar todas as partes, mesmo quando o
  ato manda só uma agir, então os destinatários sozinhos não dizem de quem é o prazo. Regra, nesta ordem:
  1. o texto cita uma parte pelo nome logo depois de "intime-se", "manifeste-se", "diga", "cite-se", "providencie",
     "fica intimado" etc. (até 12 palavras depois): o prazo é dela;
  2. o texto cita um papel ("a ré", "a parte autora", "o exequente", "ao autor para réplica", "o réu deverá"): o prazo
     é das partes intimadas daquele polo ("o autor e o réu" conta os dois). "Pela ré", "contra o réu" não contam.
     Em classes de recurso (apelação, agravo, recurso, embargos, remessa), "autor"/"réu" não dizem o polo e são
     ignorados; valem apelante/apelado etc. Um papel ou nome citado vale mais que "as partes" genérico;
  3. o texto chama "as partes"/"ambas as partes"/"litigantes" ou termina em "Intimem-se." ou "P.R.I.": as duas partes
     (prazo comum);
  4. o texto não diz, mas o Diário só intimou um lado: esse lado;
  5. senão, **não dá para saber**: o cartão diz "Para: o texto não diz qual parte deve agir" com "ver as N intimadas",
     e o detalhe diz o mesmo e lista as intimadas.
  Se o texto cita um lado que não está entre os intimados, vale o passo 4 ou 5. Cabeçalhos como "AUTOR: ..." não
  contam (não têm verbo de ordem). Cada parte ganha o papel pelo `polo` e pela `classe` (Autor/Réu;
  Reclamante/Reclamado na Justiça do Trabalho; Apelante, Agravante, Embargante, Recorrente, Exequente, Impetrante e os
  opostos). Se um advogado acompanhado (perfis da sessão, por OAB ou, sem OAB, pelo nome) está entre os intimados e as
  partes intimadas estão todas no mesmo polo, elas aparecem como **"Provável cliente"**; com partes dos dois polos,
  ninguém é marcado e o app avisa. O Diário não liga advogado a parte, então é uma suposição para conferir. Detalhe:
  quadro "Para quem é" logo depois do prazo, com uma linha dizendo de onde saiu ("Pelo texto: “manifeste-se a ré”.",
  "o texto intima as duas partes", "o Diário intimou só esta parte" ou "não dá para saber"). Cartão com
  prazo/audiência: linha "Para: <parte> (<papel>)" (o provável cliente primeiro, até 3 e "+N" para abrir o resto).
- **Perfil** (v1.4): três abas. **Conta**: o advogado aberto, reler o Diário, a conta (e-mail) com "Adicionar conta"
  e a troca entre as contas deste aparelho, sair. **Monitorar advogados**: os advogados desta conta (tocar troca) e
  "Monitorar mais um advogado". **Personalização**: desenho e cor do estagiário (só aqui) e aparência.
- **Foto do estagiário** (menu lateral e Últimas 24h, v1.4): tocar mostra a foto grande com "Digníssimo Estagiário"
  ou "Digníssima Estagiária"; não edita.
- **Últimas 24h** (v1.3.1): a aba "Hoje" virou "Últimas 24h" (`GET .../resumo?ultimas_24h=true`). Não há mais botões
  de atualizar: o app lê o Diário sozinho (`POST /sincronizar`, 3 dias) ao abrir, ao trocar de perfil e ao voltar para
  o app, no máximo a cada 30 minutos por perfil; recarregar a página no navegador faz o mesmo. Arrastar para baixo
  continua funcionando.
- **Vários advogados e várias contas** (v1.3.1), tudo junto, sem escolher um modo: um e-mail pode monitorar vários
  perfis ("Monitorar mais um advogado" e "Trocar de perfil" no Perfil); duas pessoas no mesmo computador entram cada
  uma com sua conta e trocam pelo Perfil ou pelo Escritório ("Entrar com outra conta" pede ao Cognito outra conta,
  `prompt=select_account`/`login`; o app guarda as contas em `login_outras_contas`); e cada um pode usar o seu
  computador. "Sair" volta para outra conta guardada, se houver. O próprio advogado nunca aparece de novo pelo nome
  ("você"), mesmo se houver perfil repetido com a mesma OAB ou o mesmo nome.
WhatsApp (compartilhar/wa.me), abrir no site (`link`), PDF da publicação e **zip da pasta** (PDFs + anexos baixados)
são feitos no próprio app. O perfil do estagiário é editado tocando na foto dele.

## Contas, login e escritório

**Login.** O app abre a tela de entrada do Cognito (`https://<login.dominio>/oauth2/authorize`, OAuth 2 com PKCE,
`lang=pt-BR`; com `identity_provider=Google` para ir direto ao Google), troca o código por tokens em
`/oauth2/token` e manda o `id_token` em `Authorization: Bearer`. O servidor confere assinatura, `aud` (= `cliente_id`),
`iss` e `token_use = "id"`. Endereços de volta: `dignissimo://login` (Android/iPhone), `http://localhost:43823/`
(Windows) e `https://<endereço web>/auth.html` (navegador).

**Primeiro login** cria a pessoa e uma conta **individual** com ela como `dono`. O 1º perfil que ela cria vira a
OAB dela (`perfil_id`). Perfis criados com login pertencem ao escritório de quem criou; com a chave, ficam sem
escritório até alguém importar.

**Escritório (v1.3).** Cada pessoa tem **o próprio perfil** (`Conta.perfil_id`, a OAB dela) e o app fica sempre
nele: não há troca de perfil com login. Sem `perfil_id` (ou com um perfil que não está na lista), o app pede para
cadastrar a OAB ou escolher, entre os perfis do escritório que não são de ninguém, qual é o dela ("Sou eu" →
`PUT /api/conta {perfil_id}`; perfil que já é de outra pessoa → `422`). As publicações e anotações dos colegas
aparecem na aba **Buscar** (`escritorio=true` e `advogados` em `GET /api/perfis/{id}/publicacoes`, ver "Escritório:
pesquisa e anotações" abaixo). Cada anotação guarda o autor (`autor.id` = `Conta.id`). Perfil de outro escritório →
`404 nao_encontrado` (também em `GET /api/busca?perfil_id=`). "Criar escritório" no app = `PUT /api/conta/escritorio`
com `nome` e `tipo: "escritorio"`; depois o dono convida pelo e-mail de cada advogado.

### Conta
```json
{ "id": "u_12", "nome": "Maria Souza", "email": "maria@ex.com", "foto_url": "https://...", "papel": "dono",
  "perfil_id": 3, "notificacoes_nao_lidas": 2,
  "escritorio": { "id": 5, "nome": "Souza & Lima", "tipo": "escritorio",
                  "membros": [ { "id": "u_12", "nome": "Maria Souza", "email": "maria@ex.com", "foto_url": null,
                                 "papel": "dono", "perfil_id": 3 } ] },
  "escritorios": [ { "id": 5, "nome": "Souza & Lima", "tipo": "escritorio", "papel": "dono", "aberto": true },
                   { "id": 9, "nome": "Lima Advogados", "tipo": "escritorio", "papel": "membro", "aberto": false } ],
  "convites_recebidos": [ { "id": 7, "email": "maria@ex.com", "codigo": "K7M2QX9P", "criado_em": "...",
                            "escritorio": "Outro Escritório" } ] }
```
`papel`: `dono` (administra) ou `membro`. `tipo`: `individual` ou `escritorio` (vira `escritorio` no 1º convite).

**Vários escritórios (v1.4).** A pessoa pode estar em mais de um escritório. `escritorios` lista todos (o aberto
com `aberto: true`); `escritorio`, `papel` e `perfil_id` são os do escritório **aberto**, e tudo que depende do
escritório (perfis, colegas, convites, menções) usa o aberto. Cada escritório guarda a OAB (`perfil_id`) e o papel
da pessoa nele. `membros` traz todas as pessoas do escritório, mesmo quem está com outro aberto. Aceitar um convite
abre o escritório novo e mantém os outros; se o aberto era uma conta individual só da pessoa, ela some e os perfis
vão junto (como antes). Sair do escritório aberto abre outro dos dela; sem nenhum, volta para uma conta individual
nova.

### Convite
```json
{ "id": 7, "email": "joao@ex.com", "codigo": "K7M2QX9P", "criado_em": "2026-12-11T15:00:00-03:00", "email_enviado": true }
```
Código de 8 letras/números (sem 0/O/1/I). Só vale para quem entrar com o **mesmo e-mail** do convite.
Com SMTP configurado, o servidor manda o convite por e-mail (link `<APP_URL>/#/convite/<codigo>`).

| Método | Rota | Corpo | Resposta |
|---|---|---|---|
| GET | `/api/conta` | — | `Conta` (cria a pessoa no 1º acesso) |
| PUT | `/api/conta` | `{ "nome"?: str, "perfil_id"?: int \| null }` (`perfil_id` precisa ser do escritório e não ser de outra pessoa → 422) | `Conta` |
| PUT | `/api/conta/escritorio` | `{ "nome"?: str, "tipo"?: "individual" \| "escritorio" }` (só dono) | `Conta` |
| POST | `/api/conta/escritorios` | `{ "nome": str }` (v1.4) — cria um escritório com a pessoa como dona e abre. Se o aberto é uma conta individual só dela, ela vira o escritório (com os perfis); senão, é um escritório novo, vazio. | `Conta` |
| PUT | `/api/conta/escritorio-aberto` | `{ "id": int }` (v1.4) — abre outro escritório da pessoa (`404` se não for dela) | `Conta` |
| DELETE | `/api/conta/escritorios/{id}` | — só quem criou (`403 somente_dono`; conta individual → `422`; escritório que não é da pessoa → `404`). Todos saem dele (quem estava com ele aberto abre outro dos seus ou ganha uma conta individual nova); os advogados continuam de quem os monitora, com publicações, anotações e anexos; somem a ligação dos advogados, os convites, o código e os avisos dele. No app: "Excluir escritório", com confirmação. | `Conta` |
| GET | `/api/conta/convites` | — (só dono) | `[Convite]` pendentes |
| POST | `/api/conta/convites` | `{ "email": "..." }` (só dono; repetir devolve o mesmo convite) | `201 Convite` |
| DELETE | `/api/conta/convites/{id}` | — (só dono) | `204` |
| POST | `/api/conta/convites/aceitar` | `{ "codigo": "..." }` | `Conta` (agora no escritório; `404 convite_invalido` se não for do seu e-mail) |
| DELETE | `/api/conta/membros/{id}` | — dono remove alguém do escritório aberto, ou a pessoa sai dele (`id` = o dela). O dono não sai. | `204` |
| POST | `/api/conta/importar` | — exige token **e** `X-API-Key` (só dono) | `{ "importados": n }` |

Ao aceitar um convite, quem era o único numa conta individual leva os perfis dela para o escritório; quem sai ou
é removido volta para uma conta individual nova e vazia (a OAB fica no escritório).

## v1.3: escritório, menções e notificações

### Escritório: pesquisa e anotações
`GET /api/perfis/{id}/publicacoes` ganha:
- `escritorio=true`: publicações de **todos os perfis do escritório** do perfil `{id}` (o de quem pesquisa). `lida`,
  `favorita`, `salva` e `pastas` continuam sendo as do perfil `{id}` (publicação só de um colega vem com
  `salva=false`, `lida=false`); `somente_nao_lidas`/`somente_favoritas`/`pasta_id` valem para o perfil `{id}`.
- `advogados=3,7`: só publicações destes perfis do escritório (implica a pesquisa no escritório). Id de fora do
  escritório é ignorado (nada vem); valor que não é número → 422.
- `q` e `autor_id` olham as anotações de todo o escritório.

Toda `Publicacao` de perfil ganha `"perfis_escritorio": [3, 7]`: ids dos perfis do escritório que têm a publicação
(o app mostra "De João Lima" no cartão). Na busca ao vivo vem `[]`.

**Anotações são do escritório:** `anotacoes` (e `anexos`) de uma publicação trazem as de todos os perfis do
escritório que a têm; cada `Anotacao` e cada `Anexo` ganham `perfil_id` (onde estão guardados).
`GET /api/perfis/{id}/publicacoes/{pub_id}` funciona para publicação de colega (com `salva=false`). O app sempre usa
o **próprio** `{id}` nas rotas; o servidor resolve:
- `POST .../anotacoes`: se a publicação está no perfil `{id}`, grava nele; se está só no de um colega, grava no do
  colega (a publicação **não** entra na lista de quem anotou); se não está em nenhum (busca ao vivo), guarda no `{id}`.
- `PATCH`/`DELETE .../anotacoes/{anot_id}` e anexos (`GET`/`DELETE .../anexos/{anexo_id}`, `POST .../anexos` com
  `anotacao_id`): acham a anotação/anexo em qualquer perfil do escritório.

### Menções com @
`AnotacaoEntrada` (POST/PATCH de anotação) aceita `"mencoes": ["u_12", ...]` (até 30): ids de `Conta` dos colegas
citados. O texto leva "@Nome Completo" (o app também reconhece "@PrimeiroNome" quando só um colega tem esse nome e
manda os ids). O servidor cria uma notificação para cada colega **do mesmo escritório** (ignora o próprio autor e
ids de fora) e **uma só por anotação** (editar mantendo a menção não avisa de novo). Apagar a anotação apaga os avisos.

### Notificacao
```json
{ "id": 4, "tipo": "mencao", "criada_em": "2026-12-11T15:02:03-03:00", "lida": false,
  "autor": { "id": "u_12", "nome": "Joao Lima" }, "perfil_id": 3, "publicacao_id": 456789012, "anotacao_id": 9,
  "texto": "@Maria Souza confere o prazo?", "titulo": "Intimação · TJSP · Processo 0001234-56.2026.8.26.0100" }
```
`texto` = trecho da anotação (até 200 caracteres).

| Método | Rota | Corpo / parâmetros | Resposta |
|---|---|---|---|
| GET | `/api/conta/notificacoes` | `pagina` (1..), `itens_por_pagina` (1–100, padrão 30) | `{ "itens": [Notificacao], "pagina", "itens_por_pagina", "total", "tem_mais", "nao_lidas" }` (mais novas primeiro) |
| POST | `/api/conta/notificacoes/{id}/lida` | — | `{ "atualizadas": 1 }` (404 se não for da pessoa) |
| POST | `/api/conta/notificacoes/lidas` | — | `{ "atualizadas": n }` |

No app (v1.4): aba **Escritório** na barra (só com login), com selo de não lidas, e duas abas dentro:
**Advogados** e **Notificações**. Em Advogados ficam só os escritórios: "Criar escritório", "Entrar em escritório"
(código de convite) e, no escritório escolhido, a lista de advogados e "Convidar advogados". Com um escritório, a
lista aparece direto; com mais de um, um cartão por escritório (tocar abre o escritório e mostra a lista). Na aba
Buscar, Filtrar ganha "Escritório" para quem está em mais de um (escolher troca o escritório aberto). Monitorar mais
advogados e trocar de conta ficam no Perfil. Em **Notificações** (confere ao trocar de aba e ao voltar para o app). Tocar numa notificação abre a publicação com as
anotações abertas e rola até o comentário, que aparece destacado; marca como lida.

### No app (sem rota nova)
- **Últimas 24h** (v1.3.1): a aba "Hoje" virou "Últimas 24h" (`GET .../resumo?ultimas_24h=true`). Não há mais botões
  de atualizar: o app lê o Diário sozinho (`POST /sincronizar`, 3 dias) ao abrir, ao trocar de perfil e ao voltar para
  o app, no máximo a cada 30 minutos por perfil; recarregar a página no navegador faz o mesmo. Arrastar para baixo
  continua funcionando.
- **Vários advogados e várias contas** (v1.3.1), tudo junto, sem escolher um modo: um e-mail pode monitorar vários
  perfis ("Monitorar mais um advogado" e "Trocar de perfil" no Perfil); duas pessoas no mesmo computador entram cada
  uma com sua conta e trocam pelo Perfil ou pelo Escritório ("Entrar com outra conta" pede ao Cognito outra conta,
  `prompt=select_account`/`login`; o app guarda as contas em `login_outras_contas`); e cada um pode usar o seu
  computador. "Sair" volta para outra conta guardada, se houver. O próprio advogado nunca aparece de novo pelo nome
  ("você"), mesmo se houver perfil repetido com a mesma OAB ou o mesmo nome.
- **Detalhe da publicação** (v1.3.1, trocado na v1.4 pelas abas acima): o original (`GET .../original`) é desenhado
  página por página (`printing`); busca uma vez por publicação; sem original, mostra o aviso, "Tentar de novo" e o
  texto.
- **PDF da publicação e PDF resumo/lista** (v1.3.1): para cada publicação, os dados e depois as páginas do documento
  original (como imagem); sem original, o texto. Várias publicações vão uma depois da outra, separadas por uma barra.
  Rodapé só com "Feito com o app Digníssimo Estagiário · página X de Y" (sem foto nem fala do estagiário).
- **Baixar documento original / Baixar PDF / ZIP**: baixa direto para o aparelho, sem a aba de compartilhar (Android:
  pasta Downloads pela MediaStore, com "Abrir"; Windows: "Salvar como"; navegador: download; iPhone: "Salvar em
  Arquivos" do sistema, que não tem pasta Downloads). O original se chama `<título> - <processo>.pdf`.
- **ZIP** (pasta, seleção): só os documentos originais, cada um `<título> - <processo>.pdf` (repetido ganha " (2)");
  o ZIP se chama com a data e o horário em que foi gerado (`11-12-2026 20h13.zip`). Original indisponível fica de fora
  e é avisado.
- **Compartilhar link**: opções próprias, sem a aba do sistema: WhatsApp (`https://wa.me/?text=...`, abre o app ou o
  WhatsApp Web), e-mail (`mailto:?subject=...&body=...`) e "Copiar texto" (1 toque). O convite do escritório usa as
  mesmas opções.
- Link do convite na versão web (`<APP_URL>/#/convite/<codigo>`) abre o "Código de convite" já preenchido.
- **Abrir no site do tribunal** (detalhe, no topo, ao lado de "Acompanhar processo" e "Adicionar ao Google Agenda"; `core/consulta_processo.dart`, sem rota nova):
  copia o número e abre a consulta pública. O sistema sai da sigla do tribunal ou do host do `link` (testado em
  dez/2026, IP brasileiro):
  - Abre já no processo: TRTs (`pje.trtN.jus.br/consultaprocessual/detalhe-processo/<número>`), TST
    (`consultaTstNumUnica.do`), STJ (`processo/pesquisa/?termo=`), e-SAJ 1º grau (`/cpopg/search.do`, host do link:
    TJSP, TJAL, TJCE, TJMS, TJAC) e o sistema antigo do TJMG (o próprio `link`).
  - Número já preenchido, falta clicar em Consultar (captcha): TJSP eproc ou sem link (consulta unificada eproc+SAJ,
    `num_processo=`) e TRF4 (`consulta.trf4.jus.br`, `txtValor=`).
  - Só a página, para colar o número: eproc dos demais (`externo_controlador.php?acao=processo_consulta_publica`),
    PJe (`.../ConsultaPublica/listView.seam`) e e-SAJ 2º grau (`/cposg/open.do`). O PJe e o eproc ignoram o número
    no endereço.
  - Sem botão: Projudi, link ausente (fora TJSP) ou endereço interno.

## v1.5: advogados da conta, código do escritório e Configurações

**Modelo (como a pessoa entende):** a **conta** é você (o e-mail com que entra). Nela ficam os **advogados que você
monitora**. Um **escritório** é um grupo de pessoas que juntam alguns desses advogados para ver as publicações e
anotações umas das outras. Outra pessoa no mesmo aparelho entra com a própria conta (Configurações > Conta).

**Servidor:**
- `perfis.usuario_id` = quem monitora o advogado; nova tabela `escritorio_perfis(escritorio_id, perfil_id,
  adicionado_por, adicionado_em)`. Migração `advogados_da_conta` (uma vez): dono = quem tinha o perfil como OAB, senão
  quem administra o escritório do perfil; perfis de escritórios (tipo `escritorio`) ficam ligados a eles.
- `GET /api/perfis` (com login): os advogados da pessoa (`"meu": true`) e os que os colegas puseram no escritório
  aberto (`"meu": false`). Todo `Perfil` traz `usuario_id` (ou `null`).
- `POST/PUT /api/perfis`: `409 perfil_repetido` se a pessoa já monitora alguém com a mesma OAB (número e UF) ou o
  mesmo nome (sem acento/maiúsculas). `PUT`/`DELETE` de advogado de outra pessoa → `403 somente_dono`.
- Acesso a um perfil: é da pessoa, está num escritório dela, ou é um perfil antigo sem dono do escritório aberto.
- Anotações compartilhadas e `escritorio=true` usam os advogados do **escritório aberto** de quem pergunta.
- Criar escritório cria sempre um novo, vazio (a conta individual não vira escritório nem some). Entrar num escritório
  não leva os advogados: a pessoa escolhe. Sair de um escritório tira de lá os advogados dela.
- `Escritorio` (em `Conta`) ganha `advogados: [{ "perfil_id", "nome", "oab_numero", "oab_uf",
  "monitorado_por": {"id": "u_12", "nome": "..."} | null }]` e `codigo` (8 letras/números; `null` na conta individual).

| Método | Rota | Corpo | Resposta |
|---|---|---|---|
| POST | `/api/conta/convites/aceitar` | `{ "codigo": "K7M2QX9P" }` — aceita o **código do escritório** (qualquer pessoa; hífen e espaços são ignorados) ou um convite antigo por e-mail | `Conta` (`404 convite_invalido`; `422` se já está nele) |
| POST | `/api/conta/escritorio/codigo` | — (só dono) troca o código; o antigo deixa de valer | `Conta` |
| POST | `/api/conta/escritorio/advogados` | `{ "perfis": [3, 7] }` — só advogados da pessoa (outro → 404) | `Conta` |
| DELETE | `/api/conta/escritorio/advogados/{perfil_id}` | — quem administra ou quem monitora o advogado | `204` |

**App:**
- Aba **Configurações** (engrenagem) no lugar de Perfil: **Advogados** (o aberto, editar, reler o Diário, parar de
  monitorar, os outros advogados, "Monitorar advogado"), **Conta** (a pessoa, outras pessoas neste aparelho, sair) e
  **Estagiário e aparência**.
- Seletor no topo de Últimas 24h, Buscar e Salvas: "⚖ Nome · OAB ▾" troca de advogado (balança = advogado; foto e
  e-mail = pessoa).
- Parar de monitorar abre outro advogado da conta; sem nenhum, "Monitorar advogado". O app recusa advogado repetido.
- Escritório: com um, abre direto; com vários, cartões e depois o escritório (com voltar). Dentro: Pessoas,
  Advogados e **Adicionar** (Convidar pessoas: código copiável; Adicionar meus advogados). Telas largas (≥ 900 px):
  escritório e Notificações lado a lado. Depois de entrar com código, o app pergunta quais advogados pôr lá.
- Selo do cartão: "Você e +2" (ou "Ana Reis e +1"); ao passar o mouse, os nomes, um por linha.
- Detalhe da publicação: "Marcar como não lida" à esquerda e **Anotações** na ponta direita.

## v1.6: conta com vários advogados, prazo editável e notificações por escritório

- **Estagiário e doutor/doutora da conta; cor por advogado.** `Conta` ganha `estagiario_nome`, `estagiario_icone` e `tratamento` (sem escolha ainda: os do 1º advogado da conta). `PUT /api/conta` aceita esses campos e copia para todos os advogados da conta; advogado novo já nasce com eles. A cor (`estagiario_cor`) fica em cada advogado: advogado novo da conta ganha a primeira cor que nenhum outro dela usa.
- **"Advogado: Todos".** `GET /api/perfis/{id}/publicacoes?todos_meus=true` (com `advogados=1,2`: só esses advogados da conta) e `GET /api/perfis/{id}/resumo?ultimas_24h=true&todos_meus=true` trazem as publicações de todos os advogados da conta. Cada item vem com `perfil_id` (o advogado dele); as ações no item usam esse perfil.
- **Data final do prazo editável.** `PATCH /api/perfis/{id}/publicacoes/{pub}` aceita `prazo_data` (`AAAA-MM-DD`; `null` volta para a calculada; ausente mantém). O `prazo` da publicação ganha `editada` (bool) e `data_calculada`; com data editada, `data` é a da pessoa e `estimada` é `false`. O prazo em dias (`rotulo`) continua o do texto. A ordem por prazo e os e-mails usam a data editada.
- **Foto do advogado.** `Perfil.foto`: `data:image/png|jpeg|webp;base64,...` (até ~400 KB) ou `https://...` (a foto da conta Google). `PUT /api/perfis/{id}/foto {"foto": str|null}`; só quem monitora o advogado (403 `somente_dono`).
- **Notificações por escritório.** `Notificacao.escritorio_id`. `GET /api/conta/notificacoes` e `POST /api/conta/notificacoes/lidas` aceitam `escritorio_id` (padrão: o aberto; 404 se a pessoa não estiver nele). Avisos antigos, sem escritório, aparecem em todos. `Conta.notificacoes_nao_lidas` conta só o escritório aberto e cada item de `Conta.escritorios` traz `notificacoes_nao_lidas`.
- **Quem pode o quê no escritório.** Só quem criou o escritório (papel `dono` na participação do escritório aberto) tira pessoas, troca o código e renomeia. O app não mostra mais "administra".
- **E-mail diário por conta.** Advogados da mesma conta com o mesmo e-mail recebem um e-mail só, no horário do primeiro deles, com uma seção por advogado. Todo resumo diz que traz as publicações das 24 horas antes do aviso.
- **Segurança.** `POST /api/email/teste` com login só envia para o e-mail da pessoa ou de um advogado dela (403 `email_de_outra_pessoa`). `GET /api/saude?verificar_pje=1` consulta o PJe no máximo uma vez por minuto. Só o autor edita ou apaga a própria anotação ou anexo (403 `somente_autor`). Convite por e-mail exige e-mail confirmado (403 `email_nao_confirmado`).
- **Nome pela OAB.** `GET /api/advogados/nome?oab=123456&uf=SP` → `{ "nome": str|null, "uf": str|null, "fonte": "diario"|null }`. `uf` é opcional: sem ela, só responde quando o número aparece com uma UF só, e devolve essa UF. `oab` aceita pontos. Procura nas publicações já lidas e, se não achar, no Comunica PJe dos últimos 90 dias e depois do último ano. Não existe consulta oficial ao cadastro da OAB (o CNA exige captcha); o app usa essa resposta para conferir a OAB e pede confirmação quando ela não aparece no Diário.
- **Advogado novo no escritório.** Com um escritório aberto, `POST /api/perfis` já põe o advogado nele. `AdvogadoDoEscritorio` ganha `foto`.
- **"Chefe".** O e-mail e o app chamam a pessoa de "chefe"; `tratamento` continua no contrato, mas o app não pede mais.

## v1.7: Salvas em Pastas, Processos e Clientes

A aba **Salvas** do app ganha três abas: **Pastas** (o que já existia: todas as salvas, sem pasta e as pastas),
**Processos** (processos acompanhados) e **Clientes** (clientes acompanhados). Tudo é de cada advogado (perfil).

**Acompanhar processo** junta todas as publicações daquele processo que o servidor conhece, sejam ou não do advogado.
Ao começar, o servidor lê o Diário do processo no último ano (em janelas de 31 dias); depois, cada leitura do advogado
(`POST /sincronizar` e a rotina diária) lê também os processos e clientes acompanhados, no mesmo período. Essas
publicações ficam guardadas no servidor, mas **não entram** na lista do advogado (Últimas 24h, Buscar), só nas abas
Processos e Clientes (vêm com `salva=false` se não forem do perfil). A limpeza dos 60 dias não apaga publicações de
processos ou clientes acompanhados por alguém. Falha do PJe ao acompanhar não impede: o processo fica acompanhado e o
servidor tenta de novo na próxima leitura.

**Acompanhar cliente** guarda o nome de uma parte. O servidor acha as publicações em que o nome aparece entre os
`destinatarios` (sem diferenciar acento e maiúsculas, contém o nome) e agrupa por processo. Ao começar, lê o Diário pela
parte (`nomeParte`) nos últimos 90 dias. Desde a v1.12 entram só os processos em que o **advogado do perfil atua** (ver
"v1.12: cliente só com o advogado").

### ProcessoAcompanhado
```json
{ "numero_processo": "00012345620268260100", "numero_processo_mascara": "0001234-56.2026.8.26.0100",
  "tribunal": "TJSP", "classe": "Procedimento Comum Cível", "orgao": "1ª Vara Cível", "partes": ["João da Silva"],
  "total": 2, "ultima_data": "2026-12-10", "criado_em": "2026-12-14T17:00:00-03:00" }
```
Dados da publicação mais recente do processo (`partes` = até 6 destinatários dela). `total` = publicações conhecidas do
processo; `ultima_data` pode ser `null` (nada encontrado ainda). Lista em ordem de `ultima_data`, mais recente primeiro.

### ClienteAcompanhado
```json
{ "id": 4, "nome": "João da Silva", "total": 2, "ultima_data": "2026-12-10", "criado_em": "...",
  "processos": [ { "numero_processo": "...", "numero_processo_mascara": "...", "tribunal": "TJSP", "classe": "...",
                   "total": 2, "ultima_data": "2026-12-10", "acompanhado": true } ] }
```
`processos`: os processos em que o cliente aparece, do mais recente para o mais antigo; `acompanhado` = já está em
Processos. Lista de clientes em ordem alfabética. Nome único por perfil sem diferenciar acento/maiúsculas.

| Método | Rota | Corpo / parâmetros | Resposta |
|---|---|---|---|
| GET | `/api/perfis/{id}/processos` | — | `[ProcessoAcompanhado]` |
| POST | `/api/perfis/{id}/processos` | `{ "numero_processo": "0001234-56.2026.8.26.0100" }` (com ou sem pontuação; 20 dígitos, senão 422). Repetir não duplica. | `201 ProcessoAcompanhado` |
| DELETE | `/api/perfis/{id}/processos/{numero}` | — (`404` se não estava acompanhado) | `204` |
| GET | `/api/perfis/{id}/clientes` | — | `[ClienteAcompanhado]` |
| POST | `/api/perfis/{id}/clientes` | `{ "nome": "João da Silva" }` (pelo menos 3 letras, senão 422). Nome repetido devolve o mesmo cliente. | `201 ClienteAcompanhado` |
| DELETE | `/api/perfis/{id}/clientes/{cliente_id}` | — (`404` se não existe) | `204` |

`GET /api/perfis/{id}/publicacoes` ganha:
- `processo=<número>`: todas as publicações conhecidas do processo (do perfil ou não); valor sem dígitos → 422.
- `cliente_id=<id>`: todas as publicações conhecidas em que o cliente aparece (`404` se o cliente não é do perfil).
Com eles, `escritorio`, `advogados` e `todos_meus` são ignorados; os outros filtros e a ordem continuam valendo.

**No app:**
- Detalhe da publicação: no quadro "Processo", além de copiar, **"Acompanhar processo"** (vira "Acompanhando · em
  Salvas > Processos"; tocar de novo para de acompanhar). Nova seção que abre e fecha **"Cliente"** (depois de
  Advogados): mostra os clientes acompanhados que aparecem na publicação (tocar abre as publicações deles), e cada parte
  com o botão "Acompanhar", mais "Outro nome" para digitar o cliente.
- Salvas > Processos: número, classe, tribunal, partes e contagem; tocar abre todas as publicações do processo (com
  PDF e seleção, como uma pasta); menu: copiar número, baixar ZIP, deixar de acompanhar. Botão "Acompanhar processo".
- Salvas > Clientes: cartão que abre com "Todas as publicações do cliente" e os processos dele (com "Acompanhar
  processo" em cada um); "Deixar de acompanhar". Botão "Acompanhar cliente".
- Sem internet: as listas guardadas aparecem; acompanhar e deixar de acompanhar precisam de internet.
- Vários advogados na conta: Salvas abre só com o advogado aberto na sessão ("Advogado: Nome"); o filtro troca para
  outros ou "Todos". Com mais de um advogado na tela, cada processo (pelo número) e cada cliente (pelo nome, sem acento
  nem maiúsculas) aparece uma vez só, com "Nome e +N" (o aberto primeiro); passar o mouse ou tocar mostra todos, um por
  linha. "Deixar de acompanhar" pergunta de qual advogado (ou de todos). Tudo no app: o contrato não muda.

## v1.8: contagem do prazo por tipo de processo

Regra comum ao servidor (`backend/app/services/prazos.py`) e ao app (`frontend/lib/core/contagem_prazo.dart`; o app só
calcula quando o servidor não mandou `prazo`). Usa só o que o Diário traz: `texto`, `tribunal`, `numero_processo`
(segmento J do número CNJ), `orgao`, `classe`, `destinatarios` e `advogados`. Versão da regra: `prazo_calculado = 3`.

`prazo` (tipo "prazo") ganha:
```json
"prazo": { "tipo": "prazo", "rotulo": "Prazo: 15 dias", "data": "2027-03-02", "estimada": true,
           "regra": "Cível: dias úteis (CPC art. 219); em dobro: Fazenda Pública (CPC art. 183); sem contar 20/12 a 20/01; feriados nacionais e de SP",
           "em_dobro": true }
```
- `regra`: como a data foi contada, para mostrar ao advogado. `em_dobro`: a quantidade de dias do texto foi dobrada.
  O `rotulo` continua o do texto. Audiência não tem esses campos. O e-mail mostra "Prazo: 15 dias em dobro · até …".

**Início (todos os tipos).** Disponibilizado no DJEN → publicação no 1º dia útil seguinte (Lei 11.419/2006, art. 4º,
§3º; Res. CNJ 455/2022) → a contagem começa no 1º dia útil depois da publicação (§4º; CPC art. 224, §3º; Súmula 310
do STF). Comunicações pelo Domicílio Judicial Eletrônico (citação, intimação pessoal, ciência em 10 dias) não chegam
pelo DJEN e não são calculadas.

**Tipo do processo.**
- Trabalhista: tribunal TRT/TST ou J = 5. Dias úteis (CLT art. 775).
- Eleitoral: TRE/TSE ou J = 6. Dias corridos (Res. TSE 23.478/2016, art. 7º); em ano par, de 15/08 a 19/12, contínuos e
  sem prorrogação (podem vencer no sábado, domingo ou feriado).
- Militar: STM, TJMSP, TJMMG, TJMRS ou J = 7/9. Dias corridos (CPPM).
- Criminal: classe com "penal", "criminal", "crime", "habeas corpus", "inquérito", "flagrante", "júri", "prisão",
  "termo circunstanciado", "Maria da Penha", "violência doméstica", "medidas protetivas"… ou órgão assim sem "cível"
  no órgão nem na classe. Dias corridos (CPP art. 798): o 1º dia é útil e o fim em dia não útil vai para o próximo útil.
- Cível (o resto): dias úteis (CPC art. 219).
- Juizado: "juizado" na classe ou no órgão, ou "turma recursal" no órgão. Cível, Federal (J = 4 ou TRF) e da Fazenda
  Pública ("fazenda" na classe/órgão): dias úteis (Lei 9.099, art. 12-A). Juizado Criminal: regra criminal.
- Se o texto diz "úteis" ou "corridos", vale o texto. Prazo em horas: horas/24 arredondado para cima, em dias corridos.

**Recesso.** 20/12 a 20/01 não conta em nenhum tipo (CPC art. 220; CLT art. 775-A; CPP art. 798-A; Res. TSE 23.478,
art. 10), salvo no criminal/militar com réu preso (texto diz "réu preso", "preso preventivamente"…) ou Maria da Penha
(classe/órgão), em que corre (CPP art. 798-A, I e II).

**Em dobro** (`em_dobro`), só quando todos os destinatários são do mesmo grupo:
- Fazenda Pública (União, estado, município, DF, autarquias como INSS/IBAMA/DNIT/DETRAN, universidades federais,
  Correios): CPC art. 183; na Justiça do Trabalho, Decreto-Lei 779/1969. Não vale nos Juizados Federal e da Fazenda
  Pública (Lei 10.259, art. 9º; Lei 12.153, art. 7º), nem no criminal/eleitoral/militar.
- Ministério Público: CPC art. 180, só no cível e trabalhista (no criminal o MP não tem prazo em dobro).
- Defensoria Pública (destinatário ou advogado com "Defensoria Pública"): CPC art. 186 e LC 80/1994, também no
  criminal; não vale no Juizado Federal (Enunciado 53 do FONAJEF).
- O texto diz "N dias em dobro" ou "prazo em dobro".
- Litisconsortes com advogados de escritórios diferentes (CPC art. 229) não entram: só vale em autos físicos e o Diário
  não diz isso.

**Dias que não contam.** Sábado, domingo, feriados nacionais (1/1, carnaval seg/ter, sexta-feira santa, 21/4, 1/5,
Corpus Christi, 7/9, 12/10, 2/11, 15/11, 20/11, 25/12); na Justiça Federal e tribunais superiores (J = 1, 3, 4; TRF,
STJ, STF, TST, TSE, STM) também quarta a sexta da Semana Santa, 11/8, 1/11 e 8/12 (Lei 5.010/1966, art. 62); feriados
estaduais da UF do tribunal (TJxx, TRExx, TRTs de um estado só, ou TR do número CNJ): AC 20/1, 25/1, 15/6, 6/8, 5/9,
17/11; AL 24/6, 29/6, 16/9; AP 19/3, 25/7; AM 5/9; BA 2/7; CE 19/3, 25/3; DF 30/11; ES segunda-feira 8 dias após a
Páscoa; MA 28/7; MS 11/10; PA 15/8; PB 5/8; PE 6/3, 24/6; PI 13/3, 19/10; RJ 23/4; RN 3/10; RS 20/9; RO 4/1, 18/6;
RR 5/10; SE 8/7; SP 9/7; TO 8/9, 5/10. Feriados municipais, pontos facultativos e suspensões do tribunal não entram:
a pessoa corrige a data final (v1.6).

## v1.9: prazo definido no calendário e prazo confirmado

`PATCH /api/perfis/{id}/publicacoes/{pub}` aceita também `prazo_confirmado` (bool): `true` marca que o prazo que está
valendo (a data definida pela pessoa ou, sem ela, a calculada) foi conferido e está certo; `false` desfaz. Ausente
mantém. Mudar `prazo_data` tira a confirmação, a não ser que `prazo_confirmado: true` venha no mesmo pedido (aí vale
para a data nova). A confirmação guarda a data confirmada: se o servidor recalcular o prazo e a data mudar, ela deixa
de valer sozinha. **O prazo definido e a confirmação valem para todo o escritório**: o servidor grava em todas as
`perfil_publicacao` da publicação dos advogados do escritório (os mesmos perfis das anotações, `perfis_do_escritorio`),
e funciona também pela publicação de um colega aberta no próprio perfil (sem linha própria). Na leitura, vale a ação
mais recente de qualquer advogado do escritório.

O `prazo` (tipo "prazo") ganha:
```json
"prazo": { "tipo": "prazo", "rotulo": "Prazo: 15 dias", "data": "2027-02-05", "estimada": false,
           "editada": true, "data_calculada": "2027-02-04",
           "definido_por": { "id": "u_3", "nome": "Ana Lima" }, "definido_em": "2026-12-15T01:00:00-03:00",
           "confirmado": true, "confirmado_por": { "id": "u_3", "nome": "Ana Lima" },
           "confirmado_em": "2026-12-15T01:02:03-03:00" }
```
- `definido_por` e `definido_em`: quem definiu a data e quando (só com `editada`); `definido_por` é `null` com a chave
  de administração (sem login).
- `confirmado_por` e `confirmado_em`: `null` quando `confirmado` é `false`. `id` é o mesmo de `Conta.eu.id` e do autor
  das anotações.
- O e-mail diário mostra "· ✓ confirmado" no selo do prazo.

**No app:**
- Sai o botão "Editar data final" do detalhe. Tudo é no calendário "Como contei" (agora aparece também com data
  definida): tocar num dia mostra o que ele é e "Definir dd/mm como prazo"; com data definida, "Voltar para a
  calculada". A data definida aparece no calendário como "prazo" e o vencimento calculado como "calc.".
- O detalhe diz "Vence em dd/mm/aaaa (definido por você)" (ou pelo primeiro nome de quem definiu, no escritório).
- Botão de check "Confirmar prazo" no detalhe e no calendário; confirmado, vira "Prazo confirmado · desfazer".
- Prazo confirmado ganha uma **bolinha verde** onde o prazo aparece: selo do cartão (Últimas 24h, Buscar, Salvas,
  Processos, Clientes, Geral), detalhe, calendário e PDF; o "(aprox.)" some.
- Passar o mouse (ou segurar o dedo) no prazo do detalhe, no calendário ou na bolinha mostra "Prazo definido por Ana
  Lima em 15/12/2026 às 01:00" e "Confirmado por …".
- Definir e confirmar valem para publicação do perfil (`salva`) ou de um colega do escritório, e precisam de internet.

## Atualizar desde o último aviso

- `POST /api/perfis/{id}/sincronizar?desde_aviso=true`: lê no Diário tudo o que saiu desde o último aviso diário até
  agora, sem buraco entre os dois (ignora `dias`). Último aviso = o último e-mail enviado (`ultimo_email_em`) ou, se não
  houver um dos últimos dois dias, o último `resumo_hora` que já passou. Como o Diário é consultado por data, lê desde
  a véspera do aviso até hoje (2 a 31 dias). A resposta traz também `desde_aviso` (o aviso usado) e `atualizado_em`
  (a hora desta leitura, igual a `Perfil.ultima_sincronizacao`).
- `GET .../resumo?ultimas_24h=true` ganha `atualizado_em` (última leitura do Diário; com `todos_meus`, a mais antiga
  entre os advogados, ou `null` se algum nunca foi lido) e `ultimo_aviso`. A lista passa a incluir também o que foi
  encontrado desde o último aviso quando ele foi há mais de 24 horas.
- No app, Novidades (Últimas 24h) tem o botão "Atualizar" ao lado da data e a linha "Atualizado às HH:MM. Atualizar lê
  o Diário desde o último aviso (ontem às 07:00)." O botão e arrastar para baixo usam `desde_aviso=true` (com
  "Todos", para cada advogado). A leitura automática ao abrir o app continua com 3 dias.


## v1.10: ficha do processo

O detalhe da publicação ganha a **ficha do processo**, sempre aberta logo abaixo do prazo, no lugar do quadro "Processo"
e da seção "Mais detalhes". Faixas: **Identificação** (nº CNJ, tribunal), **Classificação** (ação judicial = `classe`,
natureza jurídica, rito), **Onde está** (fórum, vara ou órgão julgador, instância) e **Situação** (status, fase
processual, decisão, encerramento). Campos em colunas (3 no computador, 2 no celular), rótulo pequeno em cima; só
aparece o que tem valor.

**Calculado no app** (`frontend/lib/core/ficha_processo.dart`, sem rota nova), com a etiqueta "estimado":
- Natureza: o ramo da contagem de prazo (Cível, Trabalhista, Criminal, Eleitoral, Militar; "Cível · Justiça Federal").
- Rito pela `classe`: Comum, Ordinário, Sumário, Sumaríssimo, Juizado Especial, Execução, Cumprimento de sentença,
  Especial; vazio em recursos ou classe desconhecida.
- Instância pelo `orgao` e `tribunal`: 1º grau, 2º grau, Turma Recursal, Tribunal superior.
- Fórum e vara: o `orgao` separado em "Foro …", "Fórum …", "Comarca de …", "(Sub)Seção Judiciária …" ou
  "Circunscrição …" (no fim ou no começo do nome). Sem isso, o órgão inteiro fica em Vara (ou "Órgão julgador" fora do
  1º grau).

**Situação do processo**: digitada pela pessoa, vale para todas as publicações do processo e para todo o escritório
(grava em todos os perfis de `perfis_do_escritorio`; na leitura vale a mais recente), como o prazo definido (v1.9).

### SituacaoProcesso
```json
{ "numero_processo": "00012345620268260100", "status": "Ativo", "fase": "Aguardando citação", "decisao": "Nenhuma",
  "encerramento": null, "definido_por": { "id": "u_3", "nome": "Ana Lima" },
  "definido_em": "2026-12-15T23:50:00-03:00" }
```
- Textos livres de até 60 caracteres (o servidor junta espaços); vazio = não definido. O app sugere: status Ativo,
  Suspenso, Arquivado, Encerrado; fase Aguardando citação, Conhecimento, Instrução, Sentença, Recurso, Cumprimento de
  sentença, Execução; decisão Nenhuma, Procedente, Parcialmente procedente, Improcedente, Acordo, Extinto sem mérito;
  e "Outra" para digitar.
- `encerramento`: `AAAA-MM-DD` ou `null`. `definido_por` é `null` com a chave de administração; sem situação
  definida, `definido_por` e `definido_em` vêm `null` e os textos vazios.

| Método | Rota | Corpo | Resposta |
|---|---|---|---|
| GET | `/api/perfis/{id}/processos/{numero}/situacao` | — (número com ou sem pontuação; sem 20 dígitos → 422) | `SituacaoProcesso` |
| PUT | `/api/perfis/{id}/processos/{numero}/situacao` | `{ "status", "fase", "decisao", "encerramento" }` (ausente = vazio; tudo vazio apaga) | `SituacaoProcesso` |

Não precisa acompanhar o processo. **No app:** botão "Editar situação" na faixa da ficha abre a janela "Situação do
processo" (opções em botões, "Outra", data de encerramento); o que falta aparece como "+ Definir". Rodapé: "Situação
definida por Ana Lima em 15/12/2026". Sem internet, a ficha mostra a última situação guardada e não edita. Servidor
antigo (sem a rota): a faixa Situação não aparece. Segurança, data de distribuição e assunto ficam para a integração
com o DataJud.

## v1.11: DataJud (dados do processo que não vêm do Diário)

O Diário (DJEN) não traz data de distribuição, assunto, sigilo nem andamentos. Esses dados vêm da **API Pública do
DataJud** (CNJ, `api-publica.datajud.cnj.jus.br`), consultada pelo servidor (`backend/app/datajud_client.py` e
`services/datajud.py`). O tribunal sai do número CNJ (segmentos J e TR: `8.26` → TJSP, `4.01` → TRF1, `5.02` → TRT2,
`6.26` → TRE-SP...). STF e números fora do padrão não estão no DataJud.

O DataJud é lento (uma consulta real levou 40 s), por isso:
- o servidor guarda o resultado (tabela `datajud_cache`): vale 12 h (encontrado), 6 h (não encontrado) e 10 min
  depois de uma falha;
- a rota espera até 8 s; se a consulta não terminou, responde `situacao = "buscando"` e continua consultando em
  segundo plano. O app pergunta de novo (sugestão: a cada 5 s, até 2 min) e mostra "Consultando o DataJud...";
- se o DataJud falhar, a rota responde 200 com `situacao = "indisponivel"` (nunca 5xx), ou com os dados da última
  consulta que deu certo (`situacao = "ok"` e `mensagem` avisando).

| Método | Rota | Parâmetros | Resposta |
|---|---|---|---|
| GET | `/api/processos/{numero}/datajud` | `numero` com ou sem pontuação (20 dígitos, senão 422); `atualizar=true` força nova consulta (no máximo 1 por minuto por processo) | `ProcessoDatajud` |

### ProcessoDatajud
```json
{ "numero_processo": "00012345620268260100",
  "situacao": "ok", "mensagem": "", "atualizando": false, "consultado_em": "2026-12-10T09:00:00-03:00",
  "tribunal": "TJSP", "data_ajuizamento": "2026-02-03",
  "classe": "Apelação Cível", "assuntos": ["Indenização por Dano Moral", "Indenização por Dano Material"],
  "orgao_julgador": "5ª Câmara de Direito Privado", "grau": "G2", "grau_descricao": "2º grau",
  "nivel_sigilo": 0, "sigiloso": false, "sigilo_descricao": "Público",
  "sistema": "SAJ", "formato": "Eletrônico", "ultima_atualizacao_tribunal": "2026-12-01T09:00:00-03:00",
  "instancias": [ { "tribunal": "TJSP", "grau": "G2", "grau_descricao": "2º grau", "data_ajuizamento": "2026-08-21",
                    "classe": "Apelação Cível", "classe_codigo": 198, "assuntos": ["..."],
                    "orgao_julgador": "5ª Câmara de Direito Privado", "nivel_sigilo": 0, "sistema": "SAJ",
                    "formato": "Eletrônico", "ultima_atualizacao": "2026-12-01T09:00:00-03:00" } ],
  "total_movimentos": 4,
  "movimentos": [ { "data_hora": "2026-11-30T14:00:00-03:00", "codigo": 51, "nome": "Conclusão",
                    "complementos": ["para julgamento"], "descricao": "Conclusão (para julgamento)",
                    "orgao_julgador": "5ª Câmara de Direito Privado", "grau": "G2" } ] }
```
- `situacao`: `ok` (achou), `buscando` (consultando, ainda sem dados), `nao_encontrado` (o DataJud não tem: processo
  sigiloso, muito recente ou tribunal fora do DataJud) ou `indisponivel` (DataJud fora do ar ou desligado no servidor).
  Fora de `ok`, os campos do processo vêm `null` e as listas vazias. `mensagem`: texto pronto para mostrar (`""` se
  não há o que dizer). `atualizando`: há uma consulta em andamento. `consultado_em`: quando o DataJud respondeu
  pela última vez.
- O mesmo processo aparece uma vez por grau (ex.: G1 e G2, JE e TR): `instancias` lista todas, a mais atualizada
  primeiro. Os campos de cima são da instância mais atualizada (onde o processo está agora), exceto
  `data_ajuizamento`, que é a mais antiga (a distribuição original). `assuntos` junta os de todas, sem repetir.
- `grau`: `G1`, `G2`, `JE` (Juizado Especial), `TR` (Turma Recursal), `TRU`, `TNU`, `SUP` (Tribunal Superior)...
- `nivel_sigilo`: 0 = público; 1 a 5 = segredo de justiça (o DataJud público costuma não devolver sigilosos, que
  então vêm como `nao_encontrado`). `sigilo_descricao`: "Público" ou "Segredo de justiça (nível N)".
- `movimentos`: andamentos de todas as instâncias, do mais recente para o mais antigo, no horário de Brasília; até
  300 (`total_movimentos` diz quantos há). Os nomes seguem a Tabela Processual Unificada do CNJ.
- Servidor: `DATAJUD_ATIVO=0` no `.env` desliga; `DATAJUD_API_KEY` troca a chave (vazia = chave pública do CNJ; se o
  DataJud recusar a chave, o servidor relê a chave vigente em `datajud-wiki.cnj.jus.br/api-publica/acesso`).
  Com `PJE_FONTE=fixtures`, usa `backend/tests/fixtures/datajud.json` (o número `0009999-99.2026.8.26.9999`
  simula o DataJud fora do ar).

**No app (ficha do processo):** Distribuição = `data_ajuizamento`; Assunto = `assuntos`; Segurança = `sigilo_descricao`;
Grau/Órgão julgador = `grau_descricao` e `orgao_julgador`. Com `buscando`, mostrar "Consultando o DataJud..." e
perguntar de novo; com `nao_encontrado` ou `indisponivel`, esconder esses campos (ou mostrar a `mensagem` discreta).
Falha do DataJud nunca impede a ficha de abrir.


## v1.12: DataJud na ficha e cliente só com o advogado

**Ficha do processo com o DataJud.** O detalhe pede `GET /api/processos/{numero}/datajud` em segundo plano, depois de
abrir a tela (nunca segura a ficha). Com `situacao = "buscando"`, pergunta de novo a cada 5 s, por até 2 minutos, e
mostra embaixo das faixas "Consultando o DataJud... pode levar até 1 minuto". Só a resposta `ok` muda a ficha;
`nao_encontrado`, `indisponivel`, erro ou falta de internet deixam a ficha como era, sem aviso. O app guarda a última
resposta `ok` de cada processo e a usa sem internet. Com `ok`:
- Identificação: **Distribuição** (`data_ajuizamento`), **Segurança** (`sigilo_descricao`, com cadeado; em destaque
  quando sigiloso) e **Sistema** (`sistema · formato`).
- Classificação: **Ação judicial** (do Diário; do DataJud se o Diário não trouxe) e **Assunto(s)** (`assuntos`).
- Onde está: **Instância** = `grau_descricao` (sem a etiqueta "estimado"); **Órgão julgador atual** = `orgao_julgador`
  quando é diferente do órgão da publicação (o processo mudou de grau ou de vara).
- Nova faixa **Últimos andamentos**: os 4 `movimentos` mais recentes (data e `descricao`); "Ver todos os andamentos (N)"
  abre a lista inteira com o órgão de cada um.
- Rodapé: "... DataJud (CNJ), consultado em dd/mm/aaaa às hh:mm" (`consultado_em`).

**Cliente só com o advogado.** Em `ClienteAcompanhado` (`processos`, `total`, `ultima_data`) e em
`GET /api/perfis/{id}/publicacoes?cliente_id=` entram só os processos do cliente em que o advogado do perfil atua: o
processo tem alguma publicação no perfil (achada pela OAB ou pelo nome dele) ou alguma publicação com ele em
`advogados` (mesmo número de OAB, sem zeros à esquerda, e mesma UF; sem OAB no perfil, mesmo nome sem acento). Processos
da mesma parte com outros advogados não aparecem mais. Dentro desses processos continuam valendo as publicações em que o
cliente aparece entre os `destinatarios`. A busca no Diário pelo nome da parte não muda (é ela que acha publicações
novas). Para ver um processo de outro advogado, acompanhe pelo número (Salvas > Processos).

