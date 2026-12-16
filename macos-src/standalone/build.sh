#!/bin/bash
# Standalone build: 菜鱼日历小助手.app (菜单栏 + 面板 + 通知 + 桌面小组件).
# 用法：bash build.sh [目标 .app 路径]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
target="${1:-$HOME/Applications/菜鱼日历小助手.app}"
staging="${target}.new"
name="菜鱼日历小助手"
bundle_id="com.local.todobirthday.app"
version="${VERSION:-3.14.0}"
build="${BUILD:-47}"

mkdir -p "$(dirname "$target")"
rm -rf "$staging"
mkdir -p "$staging/Contents/MacOS" "$staging/Contents/Resources"

# --- 主程序 ---------------------------------------------------------------
/usr/bin/swiftc -O -framework AppKit -framework WebKit "$here/main.swift" "$here/desktopcard.swift" \
  -o "$staging/Contents/MacOS/$name"
cp "$here/desktop.css" "$here/desktop.js" "$here/Fish.svg" "$here/ocean.css" "$staging/Contents/Resources/"
sed -e '/^<link rel="stylesheet" href="ocean.css">/a\
<link rel="stylesheet" href="desktop.css">\
<script src="desktop.js"></script>
' "$here/ui.html" > "$staging/Contents/Resources/ui.html"
cp "$here/AppIcon.icns" "$staging/Contents/Resources/AppIcon.icns"

cat > "$staging/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleIdentifier</key><string>$bundle_id</string>
  <key>CFBundleExecutable</key><string>$name</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${version}</string>
  <key>CFBundleVersion</key><string>${build}</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
PLIST

# 说明：这里曾经在 Contents/PlugIns 里放一个 WidgetKit .appex 想做系统「桌面小组件」，
# 但本机没有任何开发者签名证书（security find-identity 返回 0 valid identities），
# pkd 拒绝注册（-10814 / -10811），pluginkit 里始终看不到该项。所以改走 NSPanel 桌面卡片。
# 详细证据见 README 的「已知限制」与 BUILD.md。
# Note: a WidgetKit .appex used to live in Contents/PlugIns to get a system desktop widget, but this
# machine has no signing certificate (security find-identity returns 0 valid identities), pkd refuses to
# register it (-10814 / -10811) and pluginkit never lists it, so the card is drawn in an NSPanel instead.
# See “Known limits” in the README and BUILD.md for the details.

# ad-hoc 签名（本机无证书，只能用 -）/ ad-hoc signing (no certificate here, so "-" only)
/usr/bin/codesign --force --sign - --timestamp=none "$staging" >/dev/null 2>&1 || true

rm -rf "$target"
mv "$staging" "$target"

# 让 LaunchServices 立刻发现新版本 / let LaunchServices see the new build right away
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$target" >/dev/null 2>&1 || true

echo "$target"
