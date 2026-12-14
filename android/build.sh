#!/bin/bash
# 一行出安卓包：同步共用 UI → Gradle 构建 → 打印产物路径
# One command for the Android build: sync the shared UI → Gradle → print the artifact path.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"

cp "$root/macos-src/standalone/"{ui.html,Fish.svg,ocean.css} "$here/app/src/main/assets/"

export JAVA_HOME="${JAVA_HOME:-$HOME/.workbuddy/jdk/jdk-17.0.21.1+2/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"

cd "$here"
./gradlew assembleDebug --no-daemon -q
ls -la app/build/outputs/apk/debug/app-debug.apk
