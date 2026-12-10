#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh
mkdir -p "$HOME/Applications"
TARGET="$HOME/Applications/Workflow Ventas.app"
if [[ -e "$TARGET" ]]; then
  BACKUP="$HOME/Applications/Workflow Ventas anterior $(date +%Y%m%d-%H%M%S).app"
  mv "$TARGET" "$BACKUP"
fi
 ditto "dist/Workflow Ventas.app" "$TARGET"
codesign --verify --deep --strict "$TARGET"
open "$TARGET"
echo "Instalada en $TARGET"
