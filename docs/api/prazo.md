# API: contagem do prazo (v1.8 e v1.9)

> Prazo por tipo de processo, definido no calendário e confirmado. Índice: [API.md](../API.md).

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
