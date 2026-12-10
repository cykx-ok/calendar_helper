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
- [ ] 原生日期时间选择器（现在是网页的 input）
- [ ] 接系统日历（EventKit / CalendarContract）双向同步
- [ ] 重复规则补全（每天 / 工作日 / 每 N 周）
- [ ] 两端共用一份提醒引擎（现在各写一遍）
