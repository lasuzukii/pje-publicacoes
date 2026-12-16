# API: rotas básicas (v1)

> Tabela de rotas de perfis, publicações, pastas, resumo e busca ao vivo. Índice: [API.md](../API.md).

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
