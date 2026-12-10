# 日历小帮手 / 待办与生日

一个只存本地的待办 + 生日（农历）+ 纪念日小工具。同一份数据、同一套 UI，跑在 macOS 菜单栏和 Android 上。

## 目录

```
calendar_helper/
├── macos-src/              原始 macOS 版（Swift 菜单栏 app + DSH 插件 + 共用 ui.html）
│   ├── standalone/main.swift  菜单栏程序、提醒轮询、悬浮窗
│   ├── standalone/ui.html     唯一的 UI（也被 Android 复用）
│   ├── standalone/build.sh    编译成 ~/Applications/日历小帮手.app
│   ├── index.js / client.js   DSH 插件（面板 + 助手工具）
│   └── README.md              macOS 版功能说明
└── android/                Android 版（Kotlin + WebView，1MB 安装包）
    ├── app/src/main/assets/ui.html     从 macos-src 同步过来，勿单独改
    ├── app/src/main/java/com/local/todobirthday/
    │   ├── MainActivity.kt   WebView 外壳 + JS 桥 + 导入导出
    │   ├── Actions.kt        和 macOS main.swift 的 apply() 一一对应的动作
    │   ├── Logic.kt          日期/文案/state 组装
    │   ├── Lunar.kt          农历（系统 ICU 中国历）
    │   ├── Reminders.kt      闹钟排程 + 通知
    │   ├── ReminderReceiver.kt  到点、完成、推迟、开机补发
    │   └── Store.kt          JSON 存储 + 每日备份
    └── build.sh              一行出包（含 UI 同步）
```

## 为什么 Android 是 WebView 而不是原生 UI

UI 有一千行 CSS + JS，重写成 Compose 等于维护第三份界面（macOS 的 ui.html 一份、DSH 插件里还嵌着一份）。
现在 Android 只做一层薄壳：`ui.html` 原样加载，`webkit.messageHandlers.api` 用一个 10 行的 shim 接上原生桥，
页面完全不知道自己在 Mac 还是 Android 上。结果是两端像素级一致，改 UI 只改一个文件。

原生层负责网页干不了的事：通知、精确闹钟、开机自启、系统文件选择器。

## 数据

两端 schema 完全相同（`todos / birthdays / events / settings / fired`，version 2）：

- macOS：`~/.dsh/todo-birthday-reminders/data.json`
- Android：应用私有目录 `files/data/data.json`（卸载即清）

Android 版设置里有「导出 / 导入」，导出的 JSON 可以直接导进另一台设备。

## 编译

```bash
# Android
bash android/build.sh          # 产物：android/app/build/outputs/apk/debug/app-debug.apk

# macOS
bash macos-src/standalone/build.sh
```

## 已知差异

| | macOS | Android |
|---|---|---|
| 提醒机制 | 进程内 20 秒轮询（进程不在会漏） | AlarmManager 精确闹钟，提前排 60 天 |
| 开机自启 | LaunchAgent | BootReceiver 重排 + 补发 24 小时 |
| 通知按钮 | 点一下打开窗口 | 「完成 / 推迟 1 小时」直接在通知上操作 |
| 农历 | Swift `Calendar(.chinese)` | `android.icu.util.ChineseCalendar` |
| 数据位置 | `~/.dsh/...` | 应用私有目录，可导入导出 |

## 路线

- [x] 安卓版：全量 UI、通知、精确闹钟、开机补发
- [x] 通知上的完成 / 推迟
- [x] 原生日期时间选择器（chip 触发系统 DatePicker / TimePicker）
- [x] 深色模式（含状态栏、导航栏底色）
- [x] 设置页安卓适配（隐藏悬停项、数据文案、版本号）
- [x] 修复 `[hidden]` 被 `.field{display:flex}` 顶掉导致权限行藏不住
- [ ] 接系统日历（EventKit / CalendarContract）双向同步
- [ ] 重复规则补全（每天 / 工作日 / 每 N 周）
- [ ] 两端共用一份提醒引擎（现在各写一遍）

## 迭代记录

### 1.0 · 2026-12-10

- 安卓版从零搭起：Kotlin 壳 + WebView 复用 `macos-src/standalone/ui.html`（唯一 UI 源）
- 通知：精确闹钟排未来 60 天、三动作（完成 / 推迟 10 分钟 / 推迟 1 小时）、点通知定位高亮、开机补发
- 提醒逻辑修两处：`catchUp` 不再把「提前量已过但事情没到」的提醒当漏发；`points()` 把这种情况夹到 now+10s，避免永不响
- 原生日期 / 时间选择器（安卓 WebView 的 `<input type=date>` 点开是空白，不可用）
- 深色模式跟随系统，状态栏 / 导航栏同步
- 设置页安卓化：无悬停项隐藏、数据位置文案、版本号
- 全局 `[hidden] { display:none !important }`，修掉条件行藏不住的样式冲突
- 模拟器（Pixel 6 / Android 14）验证：闹钟偏差 10~13ms、通知 actions=2、点完成写回 data.json 并重排
