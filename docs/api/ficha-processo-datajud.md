# API: ficha do processo e DataJud (v1.10 a v1.12)

> SituacaoProcesso, ProcessoDatajud e cliente só com o advogado. Índice: [API.md](../API.md).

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

## PDF e evento do Google Agenda (texto da ficha)

O PDF da publicação e a descrição do evento do Google Agenda repetem a ficha do detalhe, montada em
`frontend/lib/core/dossie_processo.dart` (`secoesDaFicha`, `comoContei`, `ExtrasProcesso`), sem rota nova:
- **PDF** (um só ou da lista): título "Tipo · nº do processo"; quadro do prazo (data final, situação, **Para quem é**
  e **Como contei**, só com prazo ou audiência); ficha em faixas (Identificação, Classificação, Onde está, Situação,
  Últimos andamentos); anotações; Cliente, partes e advogados; texto ou original. O tamanho da letra segue o do Perfil.
  Situação, DataJud e cliente só entram no PDF do detalhe (o da lista não os busca).
- **Evento**: título `Ação – quem (proc. nº)` como antes. Descrição em blocos: PRAZO (ou AUDIÊNCIA), PARA QUEM É,
  COMO CONTEI, PROCESSO (a ficha), ÚLTIMOS ANDAMENTOS (3), PARTES (cliente, partes, advogados) e o link do PJe.
