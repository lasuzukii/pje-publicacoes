#!/usr/bin/env bash
# Cópia de segurança do banco e dos anexos (roda todo dia pelo systemd; guarda os últimos 14 dias).
set -euo pipefail
DADOS=/var/lib/pje-app
DB=$DADOS/pje.db
DEST=$DADOS/backups
mkdir -p "$DEST"
DIA=$(TZ=America/Sao_Paulo date +%F)
ARQ="$DEST/pje-$DIA.db"
python3 -c "import sqlite3,sys; a=sqlite3.connect(sys.argv[1]); b=sqlite3.connect(sys.argv[2]); a.backup(b); b.close(); a.close()" "$DB" "$ARQ"
gzip -f "$ARQ"
echo "Backup: $ARQ.gz"
# fotos e documentos anexados pelos usuários (a pasta "originais" é só cache de PDFs do PJe e fica de fora)
if [ -d "$DADOS/anexos" ]; then
  tar -czf "$DEST/anexos-$DIA.tar.gz" -C "$DADOS" --exclude=anexos/originais anexos
  echo "Backup: $DEST/anexos-$DIA.tar.gz"
fi
# cópia fora do servidor (S3), se configurada: protege contra perder a máquina inteira
ENVIAR=("$ARQ.gz")
[ -f "$DEST/anexos-$DIA.tar.gz" ] && ENVIAR+=("$DEST/anexos-$DIA.tar.gz")
/opt/pje-app/venv/bin/python /opt/pje-app/src/deploy/enviar_backup_s3.py "${ENVIAR[@]}" \
  || echo "Aviso: não consegui enviar o backup para o S3 (a cópia local foi feita)."
# (sem anexos ainda, o ls não acha nada: isso não é erro)
ls -1t "$DEST"/pje-*.db.gz | tail -n +15 | xargs -r rm -f
{ ls -1t "$DEST"/anexos-*.tar.gz 2>/dev/null || true; } | tail -n +15 | xargs -r rm -f
