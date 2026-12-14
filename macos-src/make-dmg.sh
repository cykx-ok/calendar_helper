#!/bin/bash
# 打 DMG：先编 .app，再把它和「应用程序」快捷方式一起塞进压缩镜像。
# 用法：bash macos-src/make-dmg.sh [输出 .dmg 路径]
# Build a DMG: compile the .app, then pack it into a compressed image together with an /Applications link.
# Usage: bash macos-src/make-dmg.sh [output .dmg path]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
version="${VERSION:-3.0}"
out="${1:-$root/dist/calendar-helper-macos-v$version.dmg}"
name="菜鱼日历小助手"

app="$(mktemp -d)/$name.app"
VERSION="$version" BUILD="${BUILD:-30}" bash "$here/standalone/build.sh" "$app" >/dev/null

stage="$(mktemp -d)"
ditto "$app" "$stage/$name.app"
ln -s /Applications "$stage/Applications"

mkdir -p "$(dirname "$out")"
rm -f "$out"
hdiutil create -quiet -volname "$name" -srcfolder "$stage" -fs HFS+ -format UDZO -imagekey zlib-level=9 "$out"
rm -rf "$stage" "$(dirname "$app")"
echo "$out"