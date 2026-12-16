# API: erros e objetos JSON

> Erros padrão e objetos (Perfil, Publicacao, Pasta, Estagiários, Destaques, Pagina, Resumo, Sincronizacao, Saude). Índice: [API.md](../API.md).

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
