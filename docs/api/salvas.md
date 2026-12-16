# API: Salvas em Pastas, Processos e Clientes (v1.7)

> ProcessoAcompanhado e ClienteAcompanhado. Índice: [API.md](../API.md).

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
