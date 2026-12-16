# API: publicações, anotações e e-mail (v1.1)

> Perfil e Publicacao: campos novos, ordenação, categoria, pastas, e-mail diário, documento original, anotações, anexos, encaminhar. Índice: [API.md](../API.md).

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
