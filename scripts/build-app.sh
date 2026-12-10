#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="dist/Workflow Ventas.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/WorkflowVentas "$APP/Contents/MacOS/WorkflowVentas"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Workflow Ventas</string>
<key>CFBundleDisplayName</key><string>Workflow Ventas</string>
<key>CFBundleIdentifier</key><string>com.xsoft.workflow-ventas</string>
<key>CFBundleExecutable</key><string>WorkflowVentas</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
# Local ad-hoc signing. Distribution to other Macs needs Developer ID + notarization.
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "App creada: $PWD/$APP"
