#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="dist/Workflow Ventas.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swift scripts/make-icon.swift Assets/xsoft-mark.png dist/XSoft.iconset
iconutil -c icns dist/XSoft.iconset -o "$APP/Contents/Resources/XSoft.icns"
cp Assets/xsoft-mark.png "$APP/Contents/Resources/xsoft-mark.png"
cp .build/release/WorkflowVentas "$APP/Contents/MacOS/WorkflowVentas"
cp .build/release/WorkflowBrowserHost "$APP/Contents/MacOS/WorkflowBrowserHost"
mkdir -p "$APP/Contents/Resources/BrowserExtension"
cp BrowserExtension/* "$APP/Contents/Resources/BrowserExtension/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Workflow Ventas</string>
<key>CFBundleDisplayName</key><string>Workflow Ventas</string>
<key>CFBundleIdentifier</key><string>com.xsoft.workflow-ventas</string>
<key>CFBundleExecutable</key><string>WorkflowVentas</string>
<key>CFBundleIconFile</key><string>XSoft.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.4.5</string>
<key>CFBundleVersion</key><string>11</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
# Local ad-hoc signing. Distribution to other Macs needs Developer ID + notarization.
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "App creada: $PWD/$APP"
