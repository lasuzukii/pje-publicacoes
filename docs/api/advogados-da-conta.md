# API: advogados da conta, código do escritório e Configurações (v1.5 e v1.6)

> Conta com vários advogados, prazo editável, notificações por escritório. Índice: [API.md](../API.md).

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
