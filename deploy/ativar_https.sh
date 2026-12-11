#!/usr/bin/env bash
# Liga o HTTPS (cadeado) no servidor, exigido pelo login com Google.
# Uso: sudo bash /opt/pje-app/src/deploy/ativar_https.sh [dominio]
# Sem domínio próprio, usa o endereço gratuito <ip-com-tracos>.sslip.io, que aponta para este servidor.
# Antes: libere as portas 80 e 443 no "grupo de segurança" da instância EC2.
set -euo pipefail
ENV_FILE=/opt/pje-app/.env
[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo."; exit 1; }

DOMINIO=${1:-}
if [ -z "$DOMINIO" ]; then
  IP=$(curl -s -m 5 https://checkip.amazonaws.com)
  DOMINIO="${IP//./-}.sslip.io"
fi
echo "Endereço: https://$DOMINIO"

export DEBIAN_FRONTEND=noninteractive
command -v certbot >/dev/null || { apt-get update -qq; apt-get install -y -qq certbot >/dev/null; }
mkdir -p /var/www/acme

# grava o domínio e reinstala o nginx com a pasta de validação
if grep -q '^DOMINIO=' "$ENV_FILE"; then
  sed -i "s#^DOMINIO=.*#DOMINIO=$DOMINIO#" "$ENV_FILE"
else
  echo "DOMINIO=$DOMINIO" >> "$ENV_FILE"
fi
bash /opt/pje-app/src/deploy/instalar.sh >/dev/null

# certificado gratuito do Let's Encrypt; renova sozinho (timer do certbot) e recarrega o nginx
certbot certonly --webroot -w /var/www/acme -d "$DOMINIO" --non-interactive --agree-tos \
  --register-unsafely-without-email --keep-until-expiring --deploy-hook "systemctl reload nginx"

bash /opt/pje-app/src/deploy/instalar.sh >/dev/null
curl -sf "https://$DOMINIO/api/saude" >/dev/null && echo "HTTPS ligado: https://$DOMINIO" \
  || echo "O certificado foi criado, mas https://$DOMINIO não respondeu. Confira a porta 443 no grupo de segurança."
