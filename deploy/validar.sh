#!/usr/bin/env bash
# Confere, de verdade, a busca no PJe a partir do servidor.
# Uso: sudo bash /opt/pje-app/src/deploy/validar.sh [NOME DO ADVOGADO] [OAB] [UF]
set -uo pipefail
NOME="${1:-}"; OAB="${2:-}"; UF="${3:-}"
CHAVE=$(grep '^APP_API_KEY=' /opt/pje-app/.env | cut -d= -f2-)
API="http://127.0.0.1/api"
H="X-API-Key: $CHAVE"
HOJE=$(TZ=America/Sao_Paulo date +%F)
ONTEM=$(TZ=America/Sao_Paulo date -d yesterday +%F)
resumir() { python3 -c '
import json,sys
d=json.load(sys.stdin)
if "itens" not in d: print("  ERRO:", d); sys.exit()
print("  total:", d["total"], "| nesta página:", len(d["itens"]), "| tem_mais:", d["tem_mais"])
for i in d["itens"][:3]:
    print("  -", i["data_disponibilizacao"], i["tribunal"], i["tipo_comunicacao"], i["numero_processo_mascara"], "|", i["texto"][:80].replace("\n"," "))
'; }

echo "== 1. Saúde e acesso ao PJe"
curl -s "$API/saude?verificar_pje=1"; echo

echo "== 2. Formato bruto da API do PJe (campos do 1º item)"
curl -s -m 30 "https://comunicaapi.pje.jus.br/api/v1/comunicacao?pagina=1&itensPorPagina=1&dataDisponibilizacaoInicio=$ONTEM&dataDisponibilizacaoFim=$ONTEM" \
 | python3 -c 'import json,sys;d=json.load(sys.stdin);print("  chaves resposta:",sorted(d));it=(d.get("items") or [{}])[0];print("  chaves item:",sorted(it));print("  destinatarios:",json.dumps(it.get("destinatarios",[])[:1],ensure_ascii=False)[:200]);print("  advogados:",json.dumps(it.get("destinatarioadvogados",[])[:1],ensure_ascii=False)[:300])'

echo "== 3. Busca ao vivo por período (ontem, sem filtro de pessoa)"
curl -s -H "$H" "$API/busca?inicio=$ONTEM&fim=$ONTEM" | resumir

echo "== 4. Busca ao vivo por período + texto 'intimação'"
curl -s -H "$H" "$API/busca?inicio=$ONTEM&fim=$ONTEM&texto=intima%C3%A7%C3%A3o" | resumir

echo "== 5. Busca por tribunal (TJSP, ontem)"
curl -s -H "$H" "$API/busca?inicio=$ONTEM&fim=$ONTEM&tribunal=TJSP" | resumir

if [ -n "$NOME" ]; then
  echo "== 6. Busca pelo nome: $NOME"
  curl -s -G -H "$H" "$API/busca" --data-urlencode "nome=$NOME" | resumir
fi
if [ -n "$OAB" ]; then
  echo "== 7. Busca pela OAB $OAB/$UF"
  curl -s -G -H "$H" "$API/busca" --data-urlencode "oab=$OAB" --data-urlencode "uf=$UF" | resumir
fi
echo "== 8. Processo do 1º resultado de ontem (testa filtro por número)"
PROC=$(curl -s -H "$H" "$API/busca?inicio=$ONTEM&fim=$ONTEM" | python3 -c 'import json,sys;d=json.load(sys.stdin);print((d.get("itens") or [{}])[0].get("numero_processo_mascara",""))')
[ -n "$PROC" ] && curl -s -G -H "$H" "$API/busca" --data-urlencode "processo=$PROC" | resumir
echo "== fim"
