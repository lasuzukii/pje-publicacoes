#!/usr/bin/env bash
# Cópia de segurança do banco (roda todo dia pelo systemd; guarda os últimos 14 dias).
set -euo pipefail
DB=/var/lib/pje-app/pje.db
DEST=/var/lib/pje-app/backups
mkdir -p "$DEST"
ARQ="$DEST/pje-$(TZ=America/Sao_Paulo date +%F).db"
python3 -c "import sqlite3,sys; a=sqlite3.connect(sys.argv[1]); b=sqlite3.connect(sys.argv[2]); a.backup(b); b.close(); a.close()" "$DB" "$ARQ"
gzip -f "$ARQ"
ls -1t "$DEST"/pje-*.db.gz | tail -n +15 | xargs -r rm -f
echo "Backup: $ARQ.gz"
