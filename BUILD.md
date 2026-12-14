# 编译与打包 · BUILD

三端都是「一条命令出包」：macOS、Android、iOS。这份文档记录环境版本、构建顺序，以及踩过的坑，省得下次再撞一遍。

## 环境

| 工具 | 版本 | 用途 |
|---|---|---|
| JDK | 17（本机在 `~/.workbuddy/jdk/jdk-17.0.21.1+2`） | Gradle / Kotlin 编译 |
| Android SDK | platform 35、build-tools 35 | `compileSdk = 35`、`targetSdk = 35`、`minSdk = 26` |
| Gradle | 9.5（wrapper 自带，见 `android/gradle/wrapper/gradle-wrapper.properties`） | `./gradlew assembleDebug` |
| Xcode 命令行工具 | macOS 14+ 的 `swiftc` | 编译 macOS 版（AppKit + WebKit） |
| Xcode | 16 以上（本机 27.2） | 编译 iOS 版；iOS SDK 27 |

`ANDROID_HOME` 默认读 `~/Library/Android/sdk`，`JAVA_HOME` 默认读上面那串路径，两个都能用环境变量覆盖。

## Android

```bash
bash android/build.sh
# → android/app/build/outputs/apk/debug/app-debug.apk
```

`build.sh` 把 `macos-src/standalone/` 中的 `ui.html`、`ocean.css`、`Fish.svg` 同步进 `app/src/main/assets/`，再运行 `./gradlew assembleDebug --no-daemon -q` 并打印产物路径。不要单独编辑 Android 副本。

装到手机：

```bash
adb install -r -d android/app/build/outputs/apk/debug/app-debug.apk
```

`-d` 允许降级安装，`-r` 覆盖并保留数据。版本号在 `android/app/build.gradle.kts`：`versionName = "3.0"`、`versionCode = 30`（每次发版 `versionCode` 必须 +1，否则安卓会拒绝覆盖）。

坑：

- **不设 `JAVA_HOME` 会 BUILD FAILED**，Gradle 找不到 17 就会去用系统里别的东西。
- Gradle 的 journal 锁（`~/.gradle/caches/journal-1`）偶发占死，删掉重来即可。
- 系统小组件的 `previewLayout` 要用真 RemoteViews 渲染，`<View>` 之类的占位控件 RemoteViews 不支持。

## macOS

```bash
bash macos-src/standalone/build.sh                 # → ~/Applications/菜鱼日历小助手.app
bash macos-src/standalone/build.sh /tmp/out.app    # 或指定目标路径
```

DMG 用 `bash macos-src/make-dmg.sh`（默认输出 `dist/calendar-helper-macos-v3.0.dmg`），会先编 `.app`，再连同「应用程序」快捷方式压成压缩镜像。版本号可用 `VERSION=3.1 BUILD=31` 覆盖。

脚本用 `swiftc -O` 编译 `main.swift` 和 `desktopcard.swift`，将 Mac 专属 `desktop.css`、`desktop.js` 的引用注入打包后的 `ui.html`，组装应用并做 ad-hoc 签名。脚本不会启动应用；用 `open /tmp/out.app --args --open-window` 打开主窗口。

数据固定在 `~/Library/Application Support/日历小帮手/data.json`，构建不碰它。

坑：

- **没有开发者证书时，WidgetKit extension 是不可用的**。写过完整的小 / 中 / 大三档 extension，编译、塞进 `Contents/PlugIns`、ad-hoc 签名都通过，但 `pluginkit` 永远不认，pkd 日志报 `-10814`（extension record not found）/ `-10811`（`kLSDataErr`）；补 `CFBundleSupportedPlatforms`、`DT*` 元数据、sandbox entitlement、搬到 `/Applications`、`killall pkd` / `chronod` 全无效。根因是 `security find-identity -v -p codesigning` 返回 0 个可用证书——pkd 只认带开发者团队标识的签名。所以桌面卡片改成无边框 `NSPanel` 自己画（`desktopcard.swift`）。**如果以后装了 Apple 开发者证书（哪怕是 Xcode 免费个人团队），WidgetKit 这条路可以恢复。**
- 卡片换尺寸（小卡 → 宽卡）时窗口原点要 `clamp` 进 `visibleFrame`，否则会有半个卡在屏幕外。
- 卡片背景 alpha 低于 0.95 在浅色壁纸上会糊；现在用不透明背景 + 1 px 描边。

## iOS

```bash
bash ios/build.sh --sim          # 编到模拟器并安装启动（默认 iPhone 17）
bash ios/build.sh                # → dist/calendar-helper-ios-v3.0.ipa（未签名）
```

工程是 `ios/CaiyuCalendar.xcodeproj`，直接引用 `macos-src/standalone/` 下的 `ui.html`、`ocean.css`、`Fish.svg`，不复制副本——改共享模板后 iOS 重新编译即可。

坑：

- **本机没有开发者证书**（`security find-identity` 为 0 identity），所以 `CODE_SIGNING_ALLOWED=NO` 出未签名 IPA，真机安装要用 AltStore / Sideloadly 自签。Xcode 里换成自己的 Team 可以直接真机跑。
- iOS 13 起必须有 scene，只用 AppDelegate 建 window 会在 iOS 26+ 直接 `EXC_BREAKPOINT`（`UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption`）。所以 `Info.plist` 里有 `UIApplicationSceneManifest`，配 `SceneDelegate`。
- `GENERATE_INFOPLIST_FILE` 生成的 plist 写不进 scene 配置，iOS 用实体 `ios/CaiyuCalendar/Info.plist`（不要加进 Resources，会重复打包）。
- 页面里 iOS 也带 `state.android`（为了沿用手机排版和 38px 触控高度），用 `android.platform === "ios"` 区分，安卓专属的设置项靠这个标记收起。

## UI 改动流程

1. 在 `macos-src/standalone/` 修改共享模板、样式和鱼图标。
2. `bash android/build.sh` 会把新版本同步进 assets 并出包。
3. Mac 专属外观和操作放在 `desktop.css`、`desktop.js`，用 `build.sh` 重新打包验证。Android 只加载共享模板。

页面里用 `state.android` 区分平台：Android 用原生日期 / 时间选择器、系统闹钟通知、桌面卡片；macOS 用轮询 + `osascript` 通知。

## 发版清单

1. 改 `android/app/build.gradle.kts`：`versionName` 与 `versionCode`。
2. 改 `ios/CaiyuCalendar.xcodeproj/project.pbxproj` 里的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`（或 `Infoplist` 里的 `CFBundleShortVersionString` 走变量，不用改）。
3. macOS 的版本由 `build.sh` 的 `VERSION` / `BUILD` 变量给（默认 3.0 / 30），需要时改默认值或命令行覆盖。
4. 更新 `docs/CHANGELOG.md` 与 `README.md` 的下载表。
5. 出三端产物：`bash macos-src/make-dmg.sh`、`bash android/build.sh && cp android/.../app-debug.apk dist/calendar-helper-android-v<版本>.apk`、`bash ios/build.sh`。
6. `git tag v<版本>` → 建 Release，资产命名 `calendar-helper-macos-v<版本>.dmg`、`calendar-helper-android-v<版本>.apk`、`calendar-helper-ios-v<版本>.ipa`。
