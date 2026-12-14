#!/usr/bin/env bash
# Instala/atualiza o backend do Digníssimo Estagiário no servidor (Ubuntu 24.04).
# Uso: sudo bash /opt/pje-app/src/deploy/instalar.sh
# É seguro rodar de novo: só atualiza o que mudou e mantém dados e chave.
set -euo pipefail

RAIZ=/opt/pje-app
SRC=$RAIZ/src
VENV=$RAIZ/venv
DADOS=/var/lib/pje-app
ENV_FILE=$RAIZ/.env
WEB=$RAIZ/web
USUARIO=pje

[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo."; exit 1; }
passo() { echo; echo "==> $*"; }

passo "1/7 Pacotes do sistema"
export DEBIAN_FRONTEND=noninteractive
if ! command -v nginx >/dev/null || ! python3 -m venv --help >/dev/null 2>&1; then
  apt-get update -qq
  apt-get install -y -qq python3-venv python3-pip nginx git curl >/dev/null
fi

passo "2/7 Usuário e pastas"
id "$USUARIO" >/dev/null 2>&1 || useradd --system --home "$RAIZ" --shell /usr/sbin/nologin "$USUARIO"
mkdir -p "$DADOS" "$WEB"
chown -R "$USUARIO:$USUARIO" "$DADOS"

# o servidor baixa o código com a chave de leitura criada na instalação
[ -f /root/.ssh/pje_deploy ] && git -C "$SRC" config core.sshCommand "ssh -i /root/.ssh/pje_deploy -o StrictHostKeyChecking=accept-new" || true

passo "3/7 Ambiente Python"
[ -d "$VENV" ] || python3 -m venv "$VENV"
"$VENV/bin/pip" install -q --upgrade pip
"$VENV/bin/pip" install -q -r "$SRC/backend/requirements.txt"

passo "4/7 Configuração (.env)"
if [ ! -f "$ENV_FILE" ]; then
  CHAVE=$(python3 -c "import secrets;print(secrets.token_urlsafe(24))")
  cat > "$ENV_FILE" <<CONF
APP_API_KEY=$CHAVE
DB_PATH=$DADOS/pje.db
RESUMO_HORA=07:00
FUSO=America/Sao_Paulo
PJE_BASE_URL=https://comunicaapi.pje.jus.br/api/v1/comunicacao
PJE_FONTE=api
SMTP_HOST=
SMTP_PORT=587
SMTP_USUARIO=
SMTP_SENHA=
SMTP_REMETENTE=
CONF
  echo "Criada nova chave de acesso."
fi
if ! grep -q '^APP_URL=' "$ENV_FILE"; then  # botão "Abrir no app" do e-mail aponta para a versão web
  IP_PUB=$(curl -s -m 5 https://checkip.amazonaws.com || true)
  [ -n "$IP_PUB" ] && echo "APP_URL=http://$IP_PUB" >> "$ENV_FILE"
fi
chown root:"$USUARIO" "$ENV_FILE"; chmod 640 "$ENV_FILE"

passo "5/7 Serviço do backend (systemd)"
cat > /etc/systemd/system/pje-backend.service <<UNIT
[Unit]
Description=Digníssimo Estagiário - backend
After=network-online.target
Wants=network-online.target

[Service]
User=$USUARIO
Group=$USUARIO
WorkingDirectory=$SRC/backend
Environment=ENV_FILE=$ENV_FILE
ExecStart=$VENV/bin/uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1
Restart=always
RestartSec=3
NoNewPrivileges=true
ProtectSystem=full
ProtectHome=true
PrivateTmp=true
ReadWritePaths=$DADOS

[Install]
WantedBy=multi-user.target
UNIT
cat > /etc/systemd/system/pje-backup.service <<UNIT
[Unit]
Description=Digníssimo Estagiário - cópia de segurança do banco

[Service]
Type=oneshot
User=$USUARIO
ExecStart=/bin/bash $SRC/deploy/backup.sh
UNIT
cat > /etc/systemd/system/pje-backup.timer <<UNIT
[Unit]
Description=Backup diário do Digníssimo Estagiário (03:30)

[Timer]
OnCalendar=*-*-* 06:30:00 UTC
Persistent=true

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable -q pje-backend
systemctl enable -q --now pje-backup.timer
systemctl restart pje-backend

passo "6/7 Nginx (porta 80 e, com domínio, HTTPS na 443)"
[ -f "$WEB/index.html" ] || cat > "$WEB/index.html" <<HTML
<!doctype html><meta charset="utf-8"><title>Digníssimo Estagiário</title>
<p style="font-family:sans-serif">Servidor do Digníssimo Estagiário no ar. A API está em <a href="/api/saude">/api/saude</a>.</p>
HTML
mkdir -p /var/www/acme  # validação do certificado (Let's Encrypt)
DOMINIO=$(grep '^DOMINIO=' "$ENV_FILE" | cut -d= -f2- || true)
CERT=/etc/letsencrypt/live/$DOMINIO
API=$(cat <<'LOC'
    client_max_body_size 12m;
    server_tokens off;
    add_header X-Content-Type-Options nosniff always;
    add_header Referrer-Policy same-origin always;

    location /api/ {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_read_timeout 300s;
    }
LOC
)
SITE=$(cat <<'LOC'
    # arquivos que dizem ao navegador qual versão do app usar: sempre confere com o servidor,
    # para a atualização aparecer sem precisar limpar o cache
    location ~* ^/(index\.html|auth\.html|flutter_service_worker\.js|flutter_bootstrap\.js|flutter\.js|main\.dart\.js|version\.json|manifest\.json)$ {
        root /opt/pje-app/web;
        add_header Cache-Control "no-cache" always;
        add_header X-Content-Type-Options nosniff always;
        add_header Referrer-Policy same-origin always;
    }

    # leitor de PDF (pdf.js) servido pelo próprio site; .mjs precisa ir como JavaScript
    location /pdfjs/ {
        root /opt/pje-app/web;
        types { text/javascript mjs; application/octet-stream bcmap; text/plain txt; }
        add_header Cache-Control "public, max-age=604800" always;
    }

    location / {
        root /opt/pje-app/web;
        try_files $uri $uri/ /index.html;
    }
LOC
)
ACME='    location /.well-known/acme-challenge/ { root /var/www/acme; }'
if [ -n "$DOMINIO" ] && [ -f "$CERT/fullchain.pem" ]; then
  # HTTPS: o app e o login usam https://DOMINIO. A API no IP antigo (http) continua funcionando
  # para os apps já instalados (eles passam sozinhos para o HTTPS); a versão web vai para o HTTPS.
  cat > /etc/nginx/sites-available/pje-app <<NGINX
server {
    listen 80 default_server;
    server_name _;
$ACME
$API
    location / { return 301 https://$DOMINIO\$request_uri; }
}
server {
    listen 80;
    server_name $DOMINIO;
$ACME
    location / { return 301 https://\$host\$request_uri; }
}
server {
    listen 443 ssl http2;
    server_name $DOMINIO;
    ssl_certificate $CERT/fullchain.pem;
    ssl_certificate_key $CERT/privkey.pem;
    add_header Strict-Transport-Security "max-age=31536000" always;
$API
$SITE
}
NGINX
  sed -i "s#^APP_URL=.*#APP_URL=https://$DOMINIO#" "$ENV_FILE"
else
  cat > /etc/nginx/sites-available/pje-app <<NGINX
server {
    listen 80 default_server;
    server_name _;
$ACME
$API
$SITE
}
NGINX
fi
ln -sf /etc/nginx/sites-available/pje-app /etc/nginx/sites-enabled/pje-app
rm -f /etc/nginx/sites-enabled/default
nginx -t -q && systemctl reload nginx

passo "7/7 Verificando"
for _ in $(seq 1 20); do
  curl -sf http://127.0.0.1/api/saude >/dev/null && break
  sleep 1
done
curl -s "http://127.0.0.1/api/saude?verificar_pje=1"; echo
CHAVE=$(grep '^APP_API_KEY=' "$ENV_FILE" | cut -d= -f2-)
IP=$(curl -s -m 5 https://checkip.amazonaws.com || echo "IP-DO-SERVIDOR")
echo
echo "==============================================================="
echo " Pronto! Dados para o app:"
echo "   Servidor: http://$IP"
echo "   Chave de acesso: $CHAVE"
echo "==============================================================="
