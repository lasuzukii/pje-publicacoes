#!/usr/bin/env bash
# Volta o banco (e os anexos, se houver) para a cópia de um dia.
# Uso: sudo bash deploy/restaurar_backup.sh 2026-12-13
# Antes de trocar, guarda o banco atual em backups/antes-de-restaurar-<hora>.db.
set -euo pipefail
DIA=${1:?Informe o dia da cópia, ex.: 2026-12-13 (veja em /var/lib/pje-app/backups)}
DADOS=/var/lib/pje-app
DEST=$DADOS/backups
ARQ="$DEST/pje-$DIA.db.gz"
[ -f "$ARQ" ] || { echo "Não achei $ARQ"; ls -1 "$DEST"; exit 1; }
SERVICO=pje-backend
systemctl stop "$SERVICO"
HORA=$(date +%Y%m%d-%H%M%S)
cp "$DADOS/pje.db" "$DEST/antes-de-restaurar-$HORA.db"
gunzip -c "$ARQ" > "$DADOS/pje.db"
rm -f "$DADOS/pje.db-wal" "$DADOS/pje.db-shm"
if [ -f "$DEST/anexos-$DIA.tar.gz" ]; then
  [ -d "$DADOS/anexos" ] && mv "$DADOS/anexos" "$DEST/anexos-antes-de-restaurar-$HORA"
  tar -xzf "$DEST/anexos-$DIA.tar.gz" -C "$DADOS"
fi
chown -R "$(stat -c %U "$DEST")": "$DADOS/pje.db" "$DADOS/anexos" 2>/dev/null || true
systemctl start "$SERVICO"
echo "Restaurado o dia $DIA. O banco anterior ficou em $DEST/antes-de-restaurar-$HORA.db"
