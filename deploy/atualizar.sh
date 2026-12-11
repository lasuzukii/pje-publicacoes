#!/usr/bin/env bash
# Baixa a versão mais nova do GitHub e reinstala. Uso: sudo bash /opt/pje-app/src/deploy/atualizar.sh
set -euo pipefail
SRC=/opt/pje-app/src
git -C "$SRC" fetch -q origin main
git -C "$SRC" reset -q --hard origin/main
# versão web do app (gerada pelo GitHub Actions no branch web-build)
if git -C "$SRC" ls-remote --exit-code -q origin web-build >/dev/null 2>&1; then
  rm -rf /tmp/pje-web && git -C "$SRC" worktree prune
  git -C "$SRC" fetch -q --depth 1 origin web-build
  mkdir -p /tmp/pje-web && git -C "$SRC" archive FETCH_HEAD | tar -x -C /tmp/pje-web
  rm -rf /opt/pje-app/web && mv /tmp/pje-web /opt/pje-app/web
  echo "Versão web atualizada: $(git -C "$SRC" log -1 --format=%s FETCH_HEAD)"
fi
exec bash "$SRC/deploy/instalar.sh"
