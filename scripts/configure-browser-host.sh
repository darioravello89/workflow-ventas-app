#!/bin/bash
set -euo pipefail
APP="$HOME/Applications/Workflow Ventas.app"
MANIFEST="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.xsoft.workflow_ventas.json"
python3 - "$APP" "$MANIFEST" <<'PY'
import json,os,pathlib,sys
app,manifest=sys.argv[1:]
identifier=pathlib.Path(app,'Contents/Resources/BrowserExtension/extension-id.txt').read_text().strip()
if len(identifier)!=32 or not all('a'<=c<='p' for c in identifier):raise SystemExit('Identidad de extensión inválida')
pathlib.Path(manifest).parent.mkdir(parents=True,exist_ok=True)
pathlib.Path(manifest).write_text(json.dumps({'name':'com.xsoft.workflow_ventas','description':'Lectura local de WhatsApp Ventas','path':app+'/Contents/MacOS/WorkflowBrowserHost','type':'stdio','allowed_origins':['chrome-extension://'+identifier+'/']},indent=2)+'\n')
os.chmod(manifest,0o600)
PY
