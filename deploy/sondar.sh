#!/usr/bin/env bash
# Sonda o comportamento da API do PJe (limites e filtros). Uso: sudo bash /opt/pje-app/src/deploy/sondar.sh
set -u
B="https://comunicaapi.pje.jus.br/api/v1/comunicacao"
ONTEM=$(TZ=America/Sao_Paulo date -d yesterday +%F)
H30=$(TZ=America/Sao_Paulo date -d "29 days ago" +%F)
H60=$(TZ=America/Sao_Paulo date -d "59 days ago" +%F)
HOJE=$(TZ=America/Sao_Paulo date +%F)
t() {
  local nome="$1"; shift
  local out code
  out=$(curl -s -m 40 -G -w '\n%{http_code}' "$B" "$@")
  code=$(echo "$out" | tail -1)
  echo "$out" | sed '$d' | python3 -c '
import json,sys
nome,code=sys.argv[1],sys.argv[2]
raw=sys.stdin.read()
try:
    d=json.loads(raw)
except Exception:
    print(f"{nome:42} HTTP {code} | {raw[:150]!r}"); sys.exit()
if isinstance(d,dict) and "items" in d:
    its=d["items"] or []
    ids=[i.get("id") for i in its[:2]]
    c=d.get("count")
    print(f"{nome:42} HTTP {code} | count={c} itens={len(its)} ids={ids}")
else:
    print(f"{nome:42} HTTP {code} | {json.dumps(d,ensure_ascii=False)[:200]}")
' "$nome" "$code"
  sleep 1.5
}
D=(--data-urlencode "dataDisponibilizacaoInicio=$ONTEM" --data-urlencode "dataDisponibilizacaoFim=$ONTEM")
echo "ontem=$ONTEM"
t "periodo itens=1"            "${D[@]}" -d itensPorPagina=1 -d pagina=1
t "periodo itens=5"            "${D[@]}" -d itensPorPagina=5 -d pagina=1
t "periodo itens=50"           "${D[@]}" -d itensPorPagina=50 -d pagina=1
t "periodo itens=100"          "${D[@]}" -d itensPorPagina=100 -d pagina=1
t "periodo itens=5 pagina=2"   "${D[@]}" -d itensPorPagina=5 -d pagina=2
t "periodo itens=5 pagina=200" "${D[@]}" -d itensPorPagina=5 -d pagina=200
t "TJSP itens=100 p1"          "${D[@]}" -d siglaTribunal=TJSP -d itensPorPagina=100 -d pagina=1
t "TJSP itens=100 p2"          "${D[@]}" -d siglaTribunal=TJSP -d itensPorPagina=100 -d pagina=2
t "TJSP itens=101"             "${D[@]}" -d siglaTribunal=TJSP -d itensPorPagina=101 -d pagina=1
t "nome sem datas"             --data-urlencode "nomeAdvogado=ANA MARIA TERRA PERES" -d itensPorPagina=100 -d pagina=1
t "nome 30 dias"               --data-urlencode "nomeAdvogado=ANA MARIA TERRA PERES" -d dataDisponibilizacaoInicio=$H30 -d dataDisponibilizacaoFim=$HOJE -d itensPorPagina=100 -d pagina=1
t "nome 60 dias"               --data-urlencode "nomeAdvogado=ANA MARIA TERRA PERES" -d dataDisponibilizacaoInicio=$H60 -d dataDisponibilizacaoFim=$HOJE -d itensPorPagina=100 -d pagina=1
t "oab 35074 RS sem datas"     -d numeroOab=35074 -d ufOab=RS -d itensPorPagina=100 -d pagina=1
t "oab 35074 RS 30 dias"       -d numeroOab=35074 -d ufOab=RS -d dataDisponibilizacaoInicio=$H30 -d dataDisponibilizacaoFim=$HOJE -d itensPorPagina=100 -d pagina=1
t "oab 35074 sem uf"           -d numeroOab=35074 -d itensPorPagina=100 -d pagina=1
t "processo so digitos"        -d numeroProcesso=50007253120228210111 -d itensPorPagina=100 -d pagina=1
t "processo com mascara"       --data-urlencode "numeroProcesso=5000725-31.2022.8.21.0111" -d itensPorPagina=100 -d pagina=1
t "nomeParte"                  --data-urlencode "nomeParte=SIGILO" "${D[@]}" -d siglaTribunal=TJRS -d itensPorPagina=5 -d pagina=1
t "param texto (existe?)"      --data-urlencode "texto=curatela" "${D[@]}" -d siglaTribunal=TJRS -d itensPorPagina=5 -d pagina=1
t "TJRS sem texto (comparar)"  "${D[@]}" -d siglaTribunal=TJRS -d itensPorPagina=5 -d pagina=1
echo "== fim"
