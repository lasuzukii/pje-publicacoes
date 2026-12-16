# API: atualizar desde o último aviso

> Tela Novidades e janela de busca. Índice: [API.md](../API.md).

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
