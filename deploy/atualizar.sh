#!/usr/bin/env bash
# Baixa a versão mais nova do GitHub e reinstala. Uso: sudo bash /opt/pje-app/src/deploy/atualizar.sh
# Para testar um branch (PR) no servidor antes de juntar: sudo bash .../atualizar.sh <branch>
# (volta para o main rodando de novo sem o branch)
set -euo pipefail
SRC=/opt/pje-app/src
RAMO=${1:-main}
git -C "$SRC" fetch -q origin "$RAMO"
git -C "$SRC" reset -q --hard FETCH_HEAD
echo "Código do servidor: $RAMO ($(git -C "$SRC" log -1 --format=%h FETCH_HEAD))"
# versão web do app (gerada pelo GitHub Actions no branch web-build)
if git -C "$SRC" ls-remote --exit-code -q origin web-build >/dev/null 2>&1; then
  rm -rf /tmp/pje-web && git -C "$SRC" worktree prune
  git -C "$SRC" fetch -q --depth 1 origin web-build
  mkdir -p /tmp/pje-web && git -C "$SRC" archive FETCH_HEAD | tar -x -C /tmp/pje-web
  rm -rf /opt/pje-app/web && mv /tmp/pje-web /opt/pje-app/web
  echo "Versão web atualizada: $(git -C "$SRC" log -1 --format=%s FETCH_HEAD)"
fi
exec bash "$SRC/deploy/instalar.sh"
