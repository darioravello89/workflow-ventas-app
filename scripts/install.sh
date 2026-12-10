#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh
LABEL="com.xsoft.workflow-ventas.login"
SESSION="gui/$(id -u)"
if launchctl print "$SESSION/$LABEL" >/dev/null 2>&1; then
  launchctl bootout "$SESSION/$LABEL"
fi
if pgrep -x WorkflowVentas >/dev/null; then
  echo 'Cerrá Workflow Ventas con Salir antes de instalar la actualización.' >&2
  exit 1
fi
mkdir -p "$HOME/Applications"
TARGET="$HOME/Applications/Workflow Ventas.app"
if [[ -e "$TARGET" ]]; then
  BACKUP="$HOME/Applications/Workflow Ventas anterior $(date +%Y%m%d-%H%M%S).app"
  mv "$TARGET" "$BACKUP"
fi
 ditto "dist/Workflow Ventas.app" "$TARGET"
codesign --verify --deep --strict "$TARGET"
# Refresh this bundle only; do not reset LaunchServices or restart the Dock.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET"
./scripts/configure-browser-host.sh
./scripts/configure-login.sh
echo "Instalada en $TARGET"
