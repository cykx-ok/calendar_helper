#!/bin/bash
# iOS 打包：默认出未签名 IPA（本机没有开发者证书，装到手机需要用 AltStore / Sideloadly 自签）。
#   bash ios/build.sh          打包 IPA 到 dist/
#   bash ios/build.sh --sim    编译到模拟器并安装启动，方便看界面
# iOS packaging: produces an unsigned IPA by default (no developer certificate here; self-sign with
# AltStore / Sideloadly before installing on a phone).
#   bash ios/build.sh          build the IPA into dist/
#   bash ios/build.sh --sim    build, install and launch in the simulator to check the UI
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
project="$here/CaiyuCalendar.xcodeproj"
scheme="CaiyuCalendar"
derived="$here/build"

if [ "${1:-}" = "--sim" ]; then
  device="${2:-iPhone 17}"
  xcodebuild -project "$project" -scheme "$scheme" -sdk iphonesimulator -configuration Debug \
    -destination "platform=iOS Simulator,name=$device" -derivedDataPath "$derived" \
    CODE_SIGNING_ALLOWED=NO build >/dev/null
  app="$derived/Build/Products/Debug-iphonesimulator/菜鱼日历小助手.app"
  sim=$(xcrun simctl list devices available | grep -m1 "$device (" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
  xcrun simctl boot "$sim" 2>/dev/null || true
  open -a Simulator
  xcrun simctl install "$sim" "$app"
  xcrun simctl launch "$sim" com.local.todobirthday.ios >/dev/null
  echo "$app"
  exit 0
fi

xcodebuild -project "$project" -scheme "$scheme" -sdk iphoneos -configuration Release \
  -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" build >/dev/null
app="$derived/Build/Products/Release-iphoneos/菜鱼日历小助手.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")

work="$(mktemp -d)"
mkdir -p "$work/Payload"
ditto "$app" "$work/Payload/菜鱼日历小助手.app"
mkdir -p "$root/dist"
out="$root/dist/calendar-helper-ios-v$version.ipa"
rm -f "$out"
(cd "$work" && zip -qry "$out" Payload)
rm -rf "$work"
echo "$out"
