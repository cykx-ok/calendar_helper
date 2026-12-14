# 日历小帮手 · Calendar Helper

**桌面上想要一张日历卡，又不想为它装一整个云服务。**
待办、农历生日、纪念日，一份数据同时喂给 Android 和 macOS：不联网、不上传、不注册。

[![release](https://img.shields.io/github/v/release/cykx-ok/calendar_helper?label=release&color=c2410c)](../../releases)
[![downloads](https://img.shields.io/github/downloads/cykx-ok/calendar_helper/total?label=downloads&color=c2410c)](../../releases)
[![platform](https://img.shields.io/badge/platform-Android%20%7C%20macOS-c2410c)](../../releases)
[![license](https://img.shields.io/github/license/cykx-ok/calendar_helper?color=c2410c)](LICENSE)
[![local](https://img.shields.io/badge/100%25%20local-no%20upload-3fbf7f)](#数据放在哪)

![安卓桌面上的一张日历卡：周四 · 十一月初二 / 10 / 3 项待办 · 2 项逾期 / 交水电费 · 今天 09:00](screenshots/02-桌面卡片.jpg)

<sub>「浮窗卡片 → 总在最后」：卡片只在你回桌面时出现，一开别的应用就自动收起，回桌面又长出来。</sub>

## 下载

最新版本 **2.5** · 2026-12-10 · [全部版本与更新说明](../../releases)

| 平台 | 下载 | 大小 | 系统要求 |
|---|---|---|---|
| **Android** | [calendar-helper-android-v2.5.apk](https://github.com/cykx-ok/calendar_helper/releases/download/v2.5/calendar-helper-android-v2.5.apk) | 1.0 MB | Android 8.0+（minSdk 26，Kotlin 无原生库） |
| **macOS** | [calendar-helper-macos-v2.5.zip](https://github.com/cykx-ok/calendar_helper/releases/download/v2.5/calendar-helper-macos-v2.5.zip) | 382 KB | macOS 14+，Apple Silicon |

安装：

1. **Android** —— 手机上直接打开 apk，按提示允许「安装未知应用」；从旧版升级用 `adb install -r -d <apk>`（versionCode 25）。
2. **macOS** —— 解压后把「日历小帮手」拖进「应用程序」。安装包未签名，第一次启动被拦时在图标上**右键 → 打开**，之后正常双击。

首次打开请给通知权限；Android 12+ 还要在「设置 → 通知 / 准时提醒」里确认没被拦——精确闹钟被拦的话提醒会误差几分钟。

## English

A tiny local-first calendar companion for Android and macOS: todos with time-based reminders, **lunar (Chinese) birthdays**, and anniversaries with milestone reminders. It puts a real **calendar card on your desktop** — one shared HTML UI, one shared `data.json` schema, nothing leaves your device.

- **Desktop card, your choice of layer** — Android: a card with `always on top` or `desktop only` (auto-hides the moment another app comes forward), plus an optional live-wallpaper variant that paints the card into the wallpaper itself. macOS: an `NSPanel` card in small / wide sizes, same two layers.
- **Reminders that don't give up** — fire at the set time, then keep nagging at a chosen interval (1 / 2 / 3 / 7 days) until the task is checked; overdue items are listed separately. Notification actions: *Complete*, *+10 min*, *+1 h*.
- **A persistent notification with a one-tap card switch** — the bar reads “还有 N 件事没办” and carries a **浮窗卡片 / 收起卡片** toggle, so you don't have to open the app to show or hide the card.
- **Lunar birthdays & anniversaries** — solar / lunar input, leap-month fallback, age, “还有 5 天” / “已过 355 天”, arbitrary milestone days (type 45 and you get a 45-day chip).
- **Local by construction** — no account, no sync, no analytics. Data lives in one JSON file (Android private dir / `~/Library/Application Support/日历小帮手`), with daily backups and JSON export / import between the two platforms.

Downloads: [Android apk](https://github.com/cykx-ok/calendar_helper/releases/download/v2.5/calendar-helper-android-v2.5.apk) · [macOS zip](https://github.com/cykx-ok/calendar_helper/releases/download/v2.5/calendar-helper-macos-v2.5.zip)

Build from source: [BUILD.md](BUILD.md). Version history: [docs/CHANGELOG.md](docs/CHANGELOG.md).

## 三个最要命的问题

### 一、只想瞟一眼「今天几号、还差什么」，不想为这个开一次 app

待办类应用的通病：想看今天，就得解锁、找图标、等它启动。日历小帮手的答案是**把卡片放到桌面上**，而且放哪一层由你选：

| 位置 | 行为 | 适合 |
|---|---|---|
| 浮窗卡片 · **总在最前** | 一张可拖动的卡片浮在所有应用上面，点一下进 app，右上角 × 收起 | 就想随时瞄一眼 |
| 浮窗卡片 · **总在最后** | **只在桌面出现**；打开微信、浏览器、系统设置，卡片自动收起，回桌面又出现 | 不想被挡，但桌面要有卡 |
| 桌面壁纸卡片（可选） | 动态壁纸把「当前壁纸 + 卡片」一起画到桌面最底层，图标浮在它上面，翻到第几页都在 | 想要真正「长在桌面上」 |
| 系统小组件 2×2 / 4×2 / 4×4 | 标准 AppWidget，能被桌面网格吸附、长按编辑 | 桌面没被 ROM 锁死的机型 |

「总在最后」需要一次性授权**使用情况访问**（系统设置里找到日历小帮手打开）：系统只允许有这个权限的应用知道「现在前台是谁」，有了它才能在 1 秒内判断你回桌面了没有。

macOS 侧同理：菜单栏 → **卡片总在最前 / 卡片总在最后**，后者贴着桌面、被任何窗口压住，按 F11 或「显示桌面」就看见。它是**无边框 NSPanel 自己画的**，不是 WidgetKit 小组件——原因见 [已知限制](#已知限制)。

### 二、生日是农历的，提醒老是算错

公历、农历都能录，农历按系统 ICU 中国历算（闰月回退到同月的非闰月那天），顺手把「今年多大」算出来。首页说的不是冷冰冰的日期，而是「还有 5 天」「已过 355 天 · 1 周年」，纪念日还能自定义任意里程碑：想记第 45 天就敲 45 回车，多一个按钮，想删再点一下。

提醒也不是只在当天响一次：生日可以选 7 / 3 / 1 天前 + 当天，纪念日能选 100 / 30 / 7 / 3 / 1 天前 + 当天，还能在「之后第 1 / 7 / 30 / 100 / 365 天」再补一次。

### 三、通知响过就忘，事情还躺在那儿

大多数提醒的失败不是没响，是响了以后你按了「稍后」。这里的规则是**不勾就一直追**：到点响一次，之后按你选的间隔（每 1 / 2 / 3 / 7 天，在「每天几点」那一刻）继续提醒，直到打勾，默认最多追 30 次；逾期的单独归到「已逾期」并显示原定时间。

通知上直接能做决定：**完成**（不进 app 就勾掉）、**推迟 10 分钟**、**推迟 1 小时**。连通知都不想常看的话，通知栏还有一条常驻提醒条：「还有 N 件事没办 / 最近一件 + 时间」，全部做完自动换成最近的生日倒计时，都没有就撤掉；这条上还挂着**浮窗卡片 / 收起卡片**的一键开关。

## 怎么用

1. **打开就是今天**：大数字日期 + 农历 + 今天还有几件事，下面依次是待办、生日、纪念日。
2. **记一件事**：写「明天 9 点开会」也行，点日期 / 时间用系统原生选择器更准；选单次 / 每周 / 每月，点「添加」。
3. **放卡片**：齿轮 →「桌面」组。先试系统小组件（2×2 / 4×2 / 4×4，点进去先看真实预览再交给系统）；桌面不收就用浮窗卡片，位置选总在最前或总在最后。
4. **提醒怎么响**：设置 →「提醒」组，通知总开关、提前量（不提前 / 10 分钟 / 30 分钟 / 1 小时 / 3 小时 / 1 天）、逾期间隔、生日与纪念日的多档提前，全部单独可控。
5. **换设备**：设置 →「数据」组导出 JSON，另一台导入即可；两端 schema 完全相同（`todos / birthdays / events / settings / fired / log`，version 3）。

## 界面（Android）

| 首页 | 桌面卡片 | 设置 · 桌面组 |
|---|---|---|
| ![首页](screenshots/01-首页.jpg) | ![桌面卡片](screenshots/02-桌面卡片.jpg) | ![设置](screenshots/03-设置-桌面组.jpg) |

| 常驻提醒条 | 加卡片的引导页 | 壁纸卡片（可选） |
|---|---|---|
| ![常驻提醒条](screenshots/04-常驻提醒条.jpg) | ![卡片引导](screenshots/05-卡片引导.jpg) | ![壁纸卡片](screenshots/06-壁纸卡片-宽.jpg) |

> 截图来自 realme RMX3800（Android 16）与模拟器（Android 14 · 1080×2400）；待办是演示数据（买猫粮、交水电费、给妈妈打电话）。

## 界面（macOS）

小卡 176 × 176：星期 + 农历、大数字日期、待办条数（含逾期）、最近一件。

![macOS 小卡](screenshots/mac-01-桌面卡片-小.jpg)

宽卡 356 × 176：左边日期，右边竖线隔开的最近三件待办，逾期那条圆点与时间一起变陶土色；有几条待办就有多高，不会空着半张卡。

![macOS 宽卡](screenshots/mac-02-桌面卡片-宽.jpg)

整屏（卡片在「总在最后」时被窗口压住，这里把窗口挪开了）：

![macOS 整屏](screenshots/mac-03-整屏.jpg)

## 功能

| 功能 | 说明 |
|---|---|
| 待办 | 日期 / 时间可选、单次 / 每周 / 每月、已完成折叠、一键清除已完成 |
| 提醒 | 到点 + 提前量 + 逾期每 N 天一直追到打勾（默认上限 30 次）；每类单独开关 |
| 通知 | 完成 / 推迟 10 分钟 / 推迟 1 小时；同一条待办只留一条通知 |
| 常驻提醒条 | 通知栏长期显示剩余待办与最近一件，全做完换成生日倒计时；静音；带浮窗卡片一键开关 |
| 桌面卡片 | 浮窗卡片（总在最前 / 总在最后，可拖、记坐标、数据实时联动）+ 可选壁纸卡片 + 系统小组件三档 |
| 生日 | 公历 / 农历、闰月回退、岁数、多档提前提醒 |
| 纪念日 | 每年 / 仅一次、任意天里程碑、当天与之后第 N 天再提醒 |
| 数据 | 单一 JSON、每日备份保留 14 天、导出 / 导入跨设备 |
| 外观 | 深色 / 浅色跟随系统（含状态栏、导航栏）、衬线大数字 + 陶土细线 |
| Mac 菜单栏 | 面板、桌面卡片、卡片尺寸、卡片层级、开机启动、打开数据目录 |

## 和别的方案比

只比「有没有这个能力、要不要账号」，不比谁的 AI 更聪明。按各自公开文档整理（2025-12），有出入以官方为准。

| | 日历小帮手 | Apple 日历 | Google 日历 | 滴答清单 |
|---|---|---|---|---|
| 跑在哪 | 本机 App，**不需要服务器** | Apple 设备 | 云端 + 客户端 | 云端 + 客户端 |
| 桌面卡片 | 自己画，**总在最前 / 总在最后可选** | 系统小组件 | 系统小组件 | 系统小组件（会员） |
| 农历生日 | 原生支持，含闰月与岁数 | 需自建重复事件 | 需自建 | 不支持农历 |
| 逾期一直追 | 有（追到打勾为止） | 无 | 无 | 有（重复提醒） |
| 数据在哪 | 本机 JSON | iCloud 可选 | Google 服务器 | 厂商服务器 |
| 账号 / 会员 | 不需要 | iCloud 账号 | Google 账号 | 需要账号，部分功能会员 |
| 适合谁 | 想一眼看到今天、又不想把日程交给云的人 | 全家 Apple 设备 | 团队协作 | 重度 GTD 用户 |

**一句话**：别的方案是「把日程放进云里再同步下来」，这个是「一台手机或电脑就够，卡片直接画在桌面上」。

## 技术架构

```
calendar_helper/
├── macos-src/
│   ├── standalone/
│   │   ├── main.swift          菜单栏 + 面板 + 提醒轮询 + 菜单项
│   │   ├── desktopcard.swift   桌面卡片（NSPanel，小卡 / 宽卡，层级可切）
│   │   ├── ui.html             **唯一的 UI**（android 构建时同步进 assets）
│   │   └── build.sh            编译成 ~/Applications/日历小帮手.app
│   └── README.md               macOS 版说明
└── android/
    └── app/src/main/java/com/local/todobirthday/
        ├── MainActivity.kt       WebView 外壳 + JS 桥 + 权限 + 导入导出
        ├── OverlayService.kt     浮窗卡片（拖动、坐标、层级、前台判断）
        ├── CardPainter.kt        卡片绘制（浮窗与壁纸共用一份）
        ├── CardWallpaperService.kt  壁纸卡片（WallpaperService）
        ├── CalendarWidget.kt     系统小组件 2×2 / 4×2 / 4×4
        ├── Reminders.kt          提醒点展开 + 闹钟排程 + 通知（含常驻条）
        ├── ReminderReceiver.kt   到点、完成、推迟、开机补发
        ├── WidgetGuideActivity.kt  尺寸预览与「一键放进桌面」
        ├── Store.kt              JSON 存储 + 每日备份 + 去重 + 提醒流水
        └── Actions.kt / Logic.kt / Lunar.kt  动作、文案、农历
```

为什么 Android 是 WebView 而不是原生 UI：界面有一千多行 CSS + JS，重写成 Compose 等于维护第三份界面。安卓只做一层薄壳——`ui.html` 原样加载，`webkit.messageHandlers.api` 用十行 shim 接到原生桥，页面甚至不知道自己在 Mac 还是 Android 上。**两端像素级一致，改 UI 只改一个文件。**

| 能力 | macOS | Android |
|---|---|---|
| 提醒机制 | 进程内 20 秒轮询 | AlarmManager 精确闹钟，提前排 60 天 |
| 开机自启 | LaunchAgent | BootReceiver 重排并补发 24 小时 |
| 通知动作 | 点一下打开面板 | 完成 / 推迟 10 分钟 / 推迟 1 小时 |
| 桌面卡片 | NSPanel（总在最前 / 总在最后） | 浮窗卡片 + 壁纸卡片 + 系统小组件 |
| 农历 | Swift `Calendar(.chinese)` | `android.icu.util.ChineseCalendar` |

## 数据放在哪

| 内容 | 位置 |
|---|---|
| Android 数据 | 应用私有目录 `files/data/data.json`（卸载即清） |
| macOS 数据 | `~/Library/Application Support/日历小帮手/data.json` |
| 备份 | 同目录 `backups/`，每天一份，保留 14 天 |
| 提醒流水 | 应用内「提醒记录」页 + `adb logcat -s CalendarHelper:I` |

两端 schema 完全相同，导出的 JSON 可以直接导进另一台设备。**没有任何一步会把数据发到网络**：没有账号、没有同步、没有统计。

## 自己编译

环境、构建顺序、打包命令与踩过的坑都写在 [BUILD.md](BUILD.md)。最短版本：

```bash
# Android（JDK 17 + Android SDK 35）
bash android/build.sh                 # → android/app/build/outputs/apk/debug/app-debug.apk

# macOS（Xcode 命令行工具，macOS 14+）
bash macos-src/standalone/build.sh    # → ~/Applications/日历小帮手.app
```

## 文档

| 文档 | 内容 |
|---|---|
| [BUILD.md](BUILD.md) | 编译环境、两端构建、签名与踩坑记录 |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | 2.5 → 1.0 的完整迭代记录 |
| [macos-src/README.md](macos-src/README.md) | macOS 版数据、提醒与和 Android 的关系 |

## 实测数字

| 项目 | 结果 |
|---|---|
| 改一条待办 | 界面 160 ms 响应，后台重排 159 个闹钟 265 ms |
| 闹钟精度（Pixel 6 / Android 14） | 偏差 10–13 ms |
| 冷启动恢复 | 杀进程重开，排程与提醒流水都还在 |
| 「总在最后」切前台 | 回桌面 1 秒内出现；打开系统设置自动收起；再回桌面又出现 |
| 桌面卡片数据联动 | 勾一条待办，卡片立刻从 1 项变 2 项，不用等 30 秒刷新 |
| APK 体积 | 1.0 MB（无模型、无第三方 SDK） |

## 已知限制

- **国产 ROM 的系统小组件是死的**：realme / ColorOS 上 `requestPinAppWidget` 返回 true，系统也确实启动了桌面的 `AddItemActivity`，但它在 15 ms 内自己 `finish()`，pin 回调从不触发；桌面「卡片」中心不收录任何第三方卡片。widget 代码没问题，是桌面白名单。绕开方式就是浮窗卡片 / 壁纸卡片。
- **浮窗卡片需要「显示在其他应用上层」权限**，部分 ROM 会在几天后自动收回，收回后回 app 里重开一次开关；选「总在最后」还需要**使用情况访问**权限，同样可能被收回。
- **壁纸卡片会接管壁纸渲染**：原壁纸读得到就原样铺（居中裁切、不变形），读不到退成深色渐变，原来是动态壁纸的话就不再动。所以它是可选项，默认关闭。
- **macOS 不是系统小组件**：WidgetKit extension 需要带开发者团队标识的签名，这台机器 `security find-identity -v -p codesigning` 返回 0 个可用证书，ad-hoc 签的 appex 会被 pkd 静默丢掉（日志 `-10814` / `-10811`）。所以桌面卡片是窗口画的：能拖能点、能记住位置，但不在系统组件库里，也不会被桌面网格吸附。
- **通知的完成 / 推迟走广播**，ROM 杀掉后台可能点了没反应，把应用加进电池白名单即可。
- 系统小组件 30 分钟才会自动刷一次（应用一打开会立刻刷），这是系统限制。
- 农历按系统 ICU 中国历算，闰月回退到同月非闰月那天。
- Android 包沿用 debug 签名，适合自用分发；正式上架要换 release 签名。

## 许可

代码以 MIT 发布，见 [LICENSE](LICENSE)。

没有第三方模型、没有第三方 SDK：农历来自系统 ICU，UI 是自己写的一份 HTML。
