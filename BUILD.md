# 编译与打包 · Build & packaging

三端都是「一条命令出包」：macOS、Android、iOS。这份文档记录环境版本、构建顺序，以及踩过的坑，省得下次再撞一遍。

All three platforms build with one command: macOS, Android and iOS. This document records the environment versions, the build order and the traps already hit, so they are not hit twice.

## 环境 / Environment

| 工具 / Tool | 版本 / Version | 用途 / Purpose |
|---|---|---|
| JDK | 17（本机在 `~/.workbuddy/jdk/jdk-17.0.21.1+2`） | Gradle / Kotlin 编译 |
| Android SDK | platform 35、build-tools 35 | `compileSdk = 35`、`targetSdk = 35`、`minSdk = 26` |
| Gradle | 9.5（wrapper 自带，见 `android/gradle/wrapper/gradle-wrapper.properties`） | `./gradlew assembleDebug` |
| Xcode 命令行工具 / CLT | macOS 14+ 的 `swiftc` | 编译 macOS 版（AppKit + WebKit） |
| Xcode | 16 以上（本机 27.2） | 编译 iOS 版；iOS SDK 27 |

`ANDROID_HOME` 默认读 `~/Library/Android/sdk`，`JAVA_HOME` 默认读上面那串路径，两个都能用环境变量覆盖。

`ANDROID_HOME` defaults to `~/Library/Android/sdk` and `JAVA_HOME` to the path above; both can be overridden through environment variables.

## Android

```bash
bash android/build.sh
# → android/app/build/outputs/apk/debug/app-debug.apk
```

`build.sh` 把 `macos-src/standalone/` 中的 `ui.html`、`ocean.css`、`Fish.svg` 同步进 `app/src/main/assets/`，再运行 `./gradlew assembleDebug --no-daemon -q` 并打印产物路径。不要单独编辑 Android 副本。

`build.sh` copies `ui.html`, `ocean.css` and `Fish.svg` from `macos-src/standalone/` into `app/src/main/assets/`, runs `./gradlew assembleDebug --no-daemon -q` and prints the artifact path. Never edit the Android copies on their own.

装到手机：

```bash
adb install -r -d android/app/build/outputs/apk/debug/app-debug.apk
```

`-d` 仅供本地测试降级，`-r` 在签名一致时覆盖并保留数据。当前源码的 `android/app/build.gradle.kts` 为 `versionName = "3.4.0"`、`versionCode = 34`；公开 APK 仍为 v3.3。发布新版时须递增 `versionCode` 并沿用原签名。

`-d` is for local downgrade testing. `-r` keeps data when the signing key matches. The source sets `versionName = "3.4.0"` and `versionCode = 34` in `android/app/build.gradle.kts`; the public APK remains v3.3. Increment `versionCode` and keep the original signing key for subsequent APK updates.

坑 / Traps:

- **不设 `JAVA_HOME` 会 BUILD FAILED**，Gradle 找不到 17 就会去用系统里别的东西。
- Gradle 的 journal 锁（`~/.gradle/caches/journal-1`）偶发占死，删掉重来即可。
- 系统小组件的 `previewLayout` 要用真 RemoteViews 渲染，`<View>` 之类的占位控件 RemoteViews 不支持。

- **Leaving `JAVA_HOME` unset ends in BUILD FAILED**, because Gradle then picks whatever else it finds instead of 17.
- The Gradle journal lock (`~/.gradle/caches/journal-1`) occasionally gets stuck; delete it and rerun.
- A widget's `previewLayout` must be rendered with real RemoteViews, and RemoteViews does not support placeholder views such as `<View>`.

## macOS

```bash
bash macos-src/standalone/build.sh                 # → ~/Applications/菜鱼日历小助手.app
bash macos-src/standalone/build.sh /tmp/out.app    # 或指定目标路径 / or pick a target path
```

DMG 用 `bash macos-src/make-dmg.sh`（默认输出 `dist/calendar-helper-macos-v3.13.0.dmg`），会先编 `.app`，再连同「应用程序」快捷方式压成压缩镜像。可用 `VERSION` 和 `BUILD` 覆盖默认值。

The DMG comes from `bash macos-src/make-dmg.sh` (output `dist/calendar-helper-macos-v3.13.0.dmg` by default). It packs the app and a shortcut to Applications; `VERSION` and `BUILD` override the defaults.

月历宣传 GIF 由真实 `CardView.preview` 渲染：`DEVELOPER_DIR=/Library/Developer/CommandLineTools swiftc -framework AppKit -framework ImageIO macos-src/standalone/desktopcard.swift macos-src/tools/render-month-swipe-promo.swift -o /tmp/render-month-swipe-promo && /tmp/render-month-swipe-promo screenshots/mac-month-swipe.gif`。

The month-card promo GIF uses the native `CardView.preview` renderer. Compile and run `macos-src/tools/render-month-swipe-promo.swift` alongside `desktopcard.swift` to regenerate it.

脚本用 `swiftc -O` 编译 `main.swift` 和 `desktopcard.swift`，将 Mac 专属 `desktop.css`、`desktop.js` 的引用注入打包后的 `ui.html`，组装应用并做 ad-hoc 签名。脚本不会启动应用；用 `open /tmp/out.app --args --open-window` 打开主窗口。

The script compiles `main.swift` and `desktopcard.swift` with `swiftc -O`, injects the Mac-only `desktop.css` and `desktop.js` references into the bundled `ui.html`, assembles the app and signs it ad-hoc. It does not launch the app; use `open /tmp/out.app --args --open-window` to open the main window.

数据固定在 `~/Library/Application Support/日历小帮手/data.json`，构建不碰它。

Data stays at `~/Library/Application Support/日历小帮手/data.json`; the build never touches it.

坑 / Traps:

- **没有开发者证书时，WidgetKit extension 是不可用的**。写过完整的小 / 中 / 大三档 extension，编译、塞进 `Contents/PlugIns`、ad-hoc 签名都通过，但 `pluginkit` 永远不认，pkd 日志报 `-10814`（extension record not found）/ `-10811`（`kLSDataErr`）；补 `CFBundleSupportedPlatforms`、`DT*` 元数据、sandbox entitlement、搬到 `/Applications`、`killall pkd` / `chronod` 全无效。根因是 `security find-identity -v -p codesigning` 返回 0 个可用证书——pkd 只认带开发者团队标识的签名。所以桌面卡片改成无边框 `NSPanel` 自己画（`desktopcard.swift`）。**如果以后装了 Apple 开发者证书（哪怕是 Xcode 免费个人团队），WidgetKit 这条路可以恢复。**
- 卡片换尺寸（小卡 → 宽卡）时窗口原点要 `clamp` 进 `visibleFrame`，否则会有半个卡在屏幕外。
- 卡片背景 alpha 低于 0.95 在浅色壁纸上会糊；现在用不透明背景 + 1 px 描边。

- **Without a developer certificate, a WidgetKit extension cannot work.** A complete small / medium / large extension was written: it compiled, it went into `Contents/PlugIns`, ad-hoc signing passed, yet `pluginkit` never listed it and pkd logged `-10814` (extension record not found) / `-10811` (`kLSDataErr`). Adding `CFBundleSupportedPlatforms`, `DT*` metadata, sandbox entitlements, moving to `/Applications`, `killall pkd` / `chronod` — none helped. The root cause is `security find-identity -v -p codesigning` returning zero usable certificates: pkd only trusts signatures carrying a developer team identifier. That is why the card is drawn in a borderless `NSPanel` (`desktopcard.swift`). **If an Apple developer certificate is ever installed — even the free Xcode personal team — the WidgetKit route becomes viable again.**
- When the card changes size (small → wide) the window origin must be clamped into `visibleFrame`, otherwise half the card ends up off screen.
- A card background with alpha below 0.95 smears on light wallpapers; it now uses an opaque background with a 1 px border.

## iOS

```bash
bash ios/build.sh --sim          # 编到模拟器并安装启动（默认 iPhone 17）/ simulator only
bash ios/build.sh                # → dist/calendar-helper-ios-v3.4.0.ipa（未签名 / unsigned）
```

工程是 `ios/CaiyuCalendar.xcodeproj`，直接引用 `macos-src/standalone/` 下的 `ui.html`、`ocean.css`、`Fish.svg`，不复制副本——改共享模板后 iOS 重新编译即可。

The project is `ios/CaiyuCalendar.xcodeproj`; it references `ui.html`, `ocean.css` and `Fish.svg` straight from `macos-src/standalone/` with no copies, so a change to the shared template only needs a rebuild.

坑 / Traps:

- **本机没有开发者证书**（`security find-identity` 为 0 identity），所以 `CODE_SIGNING_ALLOWED=NO` 出未签名 IPA，真机安装要用 AltStore / Sideloadly 自签。Xcode 里换成自己的 Team 可以直接真机跑。
- iOS 13 起必须有 scene，只用 AppDelegate 建 window 会在 iOS 26+ 直接 `EXC_BREAKPOINT`（`UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption`）。所以 `Info.plist` 里有 `UIApplicationSceneManifest`，配 `SceneDelegate`。
- `GENERATE_INFOPLIST_FILE` 生成的 plist 写不进 scene 配置，iOS 用实体 `ios/CaiyuCalendar/Info.plist`（不要加进 Resources，会重复打包）。
- 页面里 iOS 也带 `state.android`（为了沿用手机排版和 38px 触控高度），用 `android.platform === "ios"` 区分，安卓专属的设置项靠这个标记收起。

- **No developer certificate here** (`security find-identity` reports 0 identities), so `CODE_SIGNING_ALLOWED=NO` yields an unsigned IPA and a physical device needs AltStore / Sideloadly to self-sign. Switching to your own Team inside Xcode runs on a device directly.
- Since iOS 13 a scene is mandatory; building the window from an AppDelegate alone crashes with `EXC_BREAKPOINT` on iOS 26+ (`UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption`). Hence `UIApplicationSceneManifest` in `Info.plist` plus a `SceneDelegate`.
- A plist generated by `GENERATE_INFOPLIST_FILE` cannot carry the scene configuration, so iOS uses a real `ios/CaiyuCalendar/Info.plist` (do not add it to Resources or it gets bundled twice).
- The page also carries `state.android` on iOS to keep the phone layout and 38px touch targets; `android.platform === "ios"` distinguishes the two and hides the Android-only settings.

## UI 改动流程 / Changing the UI

1. 在 `macos-src/standalone/` 修改共享模板、样式和鱼图标。
2. `bash android/build.sh` 会把新版本同步进 assets 并出包。
3. Mac 专属外观和操作放在 `desktop.css`、`desktop.js`，用 `build.sh` 重新打包验证。Android 只加载共享模板。

页面里用 `state.android` 区分平台：Android 用原生日期 / 时间选择器、系统闹钟通知、桌面卡片；macOS 用轮询 + `osascript` 通知。

1. Edit the shared template, styles and fish icon in `macos-src/standalone/`.
2. `bash android/build.sh` copies the new version into assets and builds the APK.
3. Mac-only appearance and behaviour live in `desktop.css` and `desktop.js`; rebuild with `build.sh` to check them. Android loads the shared template only.

The page distinguishes platforms through `state.android`: Android gets native date/time pickers, system alarm notifications and the desktop card; macOS polls and notifies through `osascript`.

## 发版清单 / Release checklist

发版一次交付齐全：推送对应源码和标签、更新 README 下载入口和更新记录、上传已验证的安装包。界面更新同时提供多段清晰的宣传 GIF，使用示例数据，发布后逐项核对公开链接。仅改动单端时，不给未改动平台强行升版。

Ship source and tag, the changelog and download links, and verified binaries as one release. For visible changes, include several legible product GIFs made with demo data. Verify all public links after publishing. Unchanged platforms keep their existing versions.

1. 改 `android/app/build.gradle.kts`：`versionName` 与 `versionCode`。
2. 改 `ios/CaiyuCalendar.xcodeproj/project.pbxproj` 里的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`。
3. macOS 的版本由 `build.sh` 的 `VERSION` / `BUILD` 变量给（默认 3.8.0 / 38），需要时改默认值或命令行覆盖。
4. 更新 `docs/CHANGELOG.md` 与 `README.md` 的下载表。
5. 出产物：`bash macos-src/make-dmg.sh`、`bash android/build.sh`、`bash ios/build.sh`（没有 Xcode 时，可手动运行 GitHub Actions 的 `Build unsigned iOS IPA`）。发布 APK 前，用 `apksigner verify --print-certs` 确认它与上一版公开 APK 的证书一致；没有原签名时，保留旧版下载，不用临时签名包替换。
6. `git tag v<版本>` → 建 Release，资产命名 `calendar-helper-macos-v<版本>.dmg`、`calendar-helper-android-v<版本>.apk`、`calendar-helper-ios-v<版本>.ipa`。

1. Update `versionName` and `versionCode` in `android/app/build.gradle.kts`.
2. Update `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `ios/CaiyuCalendar.xcodeproj/project.pbxproj`.
3. The macOS version comes from the `VERSION` / `BUILD` variables in `build.sh` (3.8.0 / 38 by default); change the defaults or pass them on the command line.
4. Refresh `docs/CHANGELOG.md` and the download table in `README.md`.
5. Produce packages with `bash macos-src/make-dmg.sh`, `bash android/build.sh`, and `bash ios/build.sh` (or dispatch `Build unsigned iOS IPA` when Xcode is unavailable). Use `apksigner verify --print-certs` to match the previous public APK's certificate before uploading; keep the previous download if the original signing key is unavailable.
6. `git tag v<version>`, then create a Release with assets named `calendar-helper-macos-v<version>.dmg`, `calendar-helper-android-v<version>.apk` and `calendar-helper-ios-v<version>.ipa`.

## 独立维护博客图文 / Maintain the blog article separately

博客只保留[日历图文](https://cykx-ok.github.io/posts/13/)。在博客仓库的 `content/site.json` 编辑文章 13，再运行 `npm run pages`，不要用 README 覆盖正文。

Edit article 13 in the blog repository’s `content/site.json`, then run `npm run pages`. Do not overwrite the article with the README.
