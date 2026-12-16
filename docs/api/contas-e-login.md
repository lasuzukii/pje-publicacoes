# API: contas, login e convites

> Conta, Convite, login (Cognito) e escritório. Índice: [API.md](../API.md).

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
