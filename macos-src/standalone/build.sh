#!/bin/bash
# Standalone build: TodoBirthday.app (menu bar + floating window + reminders).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
target="${1:-$HOME/Applications/TodoBirthday.app}"
staging="${target}.new"
mkdir -p "$(dirname "$target")"
rm -rf "$staging"
mkdir -p "$staging/Contents/MacOS" "$staging/Contents/Resources"
/usr/bin/swiftc -O -framework AppKit -framework WebKit "$here/main.swift" -o "$staging/Contents/MacOS/TodoBirthday"
cp "$here/ui.html" "$staging/Contents/Resources/ui.html"
cp "$here/AppIcon.icns" "$staging/Contents/Resources/AppIcon.icns"
cat > "$staging/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>TodoBirthday</string>
  <key>CFBundleDisplayName</key><string>待办与生日</string>
  <key>CFBundleIdentifier</key><string>com.local.todobirthday.app</string>
  <key>CFBundleExecutable</key><string>TodoBirthday</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>2.8</string>
  <key>CFBundleVersion</key><string>10</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
PLIST
/usr/bin/codesign --force --deep --sign - "$staging" >/dev/null 2>&1 || true
rm -rf "$target"
mv "$staging" "$target"
echo "$target"
