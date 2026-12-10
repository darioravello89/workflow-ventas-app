#!/bin/bash
set -euo pipefail
TARGET="$HOME/Applications/Workflow Ventas.app"
EXECUTABLE="$TARGET/Contents/MacOS/WorkflowVentas"
LABEL="com.xsoft.workflow-ventas.login"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
SESSION="gui/$(id -u)"
[[ -x "$EXECUTABLE" ]] || { echo 'Primero instalá Workflow Ventas.' >&2; exit 1; }
mkdir -p "$HOME/Library/LaunchAgents"
/usr/bin/python3 - "$AGENT" "$EXECUTABLE" "$LABEL" <<'PY'
import os, plistlib, sys, tempfile
path, executable, label = sys.argv[1:]
value = {'Label': label, 'ProgramArguments': [executable], 'RunAtLoad': True,
         'KeepAlive': {'SuccessfulExit': False}, 'ThrottleInterval': 10,
         'LimitLoadToSessionType': 'Aqua', 'ProcessType': 'Interactive',
         'StandardOutPath': '/dev/null', 'StandardErrorPath': '/dev/null'}
fd, temporary = tempfile.mkstemp(dir=os.path.dirname(path))
with os.fdopen(fd, 'wb') as f: plistlib.dump(value, f)
os.chmod(temporary, 0o600)
os.replace(temporary, path)
PY
plutil -lint "$AGENT"
launchctl enable "$SESSION/$LABEL"
if launchctl print "$SESSION/$LABEL" >/dev/null 2>&1; then
    echo 'Inicio automático ya registrado. Configuración guardada para el próximo inicio de sesión.'
else
    launchctl bootstrap "$SESSION" "$AGENT"
fi
launchctl print "$SESSION/$LABEL"
