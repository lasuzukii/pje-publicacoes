#!/usr/bin/env bash
# Configura o e-mail que envia o resumo diário e manda um e-mail de teste.
# Uso: sudo bash /opt/pje-app/src/deploy/configurar_email.sh
# A senha é digitada aqui no servidor (não aparece na tela) e fica só no arquivo /opt/pje-app/.env.
set -euo pipefail
ENV_FILE=/opt/pje-app/.env
[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo."; exit 1; }

echo "Configuração do e-mail do resumo diário"
echo "1) Gmail (recomendado: precisa de uma 'senha de app')"
echo "2) Outro provedor (Outlook, Hostinger, Locaweb...)"
read -rp "Escolha 1 ou 2: " OPC
if [ "$OPC" = "1" ]; then
  HOST=smtp.gmail.com; PORTA=587
else
  read -rp "Servidor SMTP (ex.: smtp.office365.com): " HOST
  read -rp "Porta (587 ou 465): " PORTA
fi
read -rp "E-mail que vai ENVIAR (ex.: seuescritorio@gmail.com): " USUARIO
read -rsp "Senha (no Gmail, a senha de app de 16 letras; não aparece ao digitar): " SENHA; echo
SENHA=${SENHA// /}
read -rp "Enviar o e-mail de teste para: " PARA

# a senha vai por variável de ambiente (não aparece na lista de processos, como apareceria num argumento)
SMTP_SENHA_NOVA="$SENHA" python3 - "$ENV_FILE" "$HOST" "$PORTA" "$USUARIO" <<'PY'
import os, sys
arq, host, porta, usuario = sys.argv[1:]
senha = os.environ["SMTP_SENHA_NOVA"]
novos = {"SMTP_HOST": host, "SMTP_PORT": porta, "SMTP_USUARIO": usuario, "SMTP_SENHA": senha, "SMTP_REMETENTE": usuario}
linhas = open(arq, encoding="utf-8").read().splitlines()
saida, vistos = [], set()
for l in linhas:
    k = l.split("=", 1)[0].strip()
    if k in novos:
        saida.append(f"{k}={novos[k]}"); vistos.add(k)
    else:
        saida.append(l)
saida += [f"{k}={v}" for k, v in novos.items() if k not in vistos]
open(arq, "w", encoding="utf-8").write("\n".join(saida) + "\n")
PY
systemctl restart pje-backend
for _ in $(seq 1 20); do curl -sf http://127.0.0.1/api/saude >/dev/null && break; sleep 1; done
CHAVE=$(grep '^APP_API_KEY=' "$ENV_FILE" | cut -d= -f2-)
echo "Enviando e-mail de teste..."
curl -s -X POST -G -H "X-API-Key: $CHAVE" --data-urlencode "para=$PARA" http://127.0.0.1/api/email/teste; echo
echo "Se apareceu \"enviado\":true, confira a caixa de entrada (e o spam) de $PARA."
