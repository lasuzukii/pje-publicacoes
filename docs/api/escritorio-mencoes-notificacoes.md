# API: escritório, menções e notificações (v1.3)

> Pesquisa e anotações do escritório, menções com @, Notificacao. Índice: [API.md](../API.md).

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
