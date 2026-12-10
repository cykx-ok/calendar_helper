# 日历小帮手 / 待办与生日

一个只存本地的待办 + 生日（农历）+ 纪念日小工具。同一份数据、同一套 UI，跑在 macOS 菜单栏和 Android 上。

## 目录

```
calendar_helper/
├── macos-src/              macOS 版（Swift 菜单栏 app + 共用 ui.html）
│   ├── standalone/main.swift  菜单栏程序、提醒轮询、悬浮窗
│   ├── standalone/ui.html     唯一的 UI（也被 Android 复用）
│   ├── standalone/build.sh    编译成 ~/Applications/日历小帮手.app
│   └── README.md              macOS 版功能说明
└── android/                Android 版（Kotlin + WebView，1MB 安装包）
    ├── app/src/main/assets/ui.html     从 macos-src 同步过来，勿单独改
    ├── app/src/main/java/com/local/todobirthday/
    │   ├── MainActivity.kt   WebView 外壳 + JS 桥 + 导入导出
    │   ├── Actions.kt        和 macOS main.swift 的 apply() 一一对应的动作
    │   ├── Logic.kt          日期/文案/state 组装
    │   ├── Lunar.kt          农历（系统 ICU 中国历）
    │   ├── Reminders.kt      提醒点展开（提前/到点/逾期一直提醒）+ 闹钟排程 + 通知
    │   ├── ReminderReceiver.kt  到点、完成、推迟、开机补发
    │   ├── CalendarWidget.kt   桌面小组件 2×2 / 4×2 / 4×4
    │   └── Store.kt          JSON 存储 + 每日备份 + 去重 + 提醒流水
    └── build.sh              一行出包（含 UI 同步）
```

## 为什么 Android 是 WebView 而不是原生 UI

UI 有一千行 CSS + JS，重写成 Compose 等于维护第三份界面（macOS 的 ui.html 一份、DSH 插件里还嵌着一份）。
现在 Android 只做一层薄壳：`ui.html` 原样加载，`webkit.messageHandlers.api` 用一个 10 行的 shim 接上原生桥，
页面完全不知道自己在 Mac 还是 Android 上。结果是两端像素级一致，改 UI 只改一个文件。

原生层负责网页干不了的事：通知、精确闹钟、开机自启、系统文件选择器。

## 数据

两端 schema 完全相同（`todos / birthdays / events / settings / fired / log`，version 3）：

- macOS：`~/Library/Application Support/日历小帮手/data.json`（旧 `~/.dsh/...` 首次启动自动迁移）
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
| 数据位置 | `~/Library/Application Support/日历小帮手` | 应用私有目录，可导入导出 |
| 桌面组件 | 菜单栏图标 | 2×2 / 4×2 / 4×4 三种小组件 |

## 路线

- [x] 安卓版：全量 UI、通知、精确闹钟、开机补发
- [x] 通知上的完成 / 推迟
- [x] 原生日期时间选择器（chip 触发系统 DatePicker / TimePicker）
- [x] 深色模式（含状态栏、导航栏底色）
- [x] 设置页安卓适配（隐藏悬停项、数据文案、版本号）
- [x] 修复 `[hidden]` 被 `.field{display:flex}` 顶掉导致权限行藏不住
- [x] 长期提醒（逾期每 N 天一直提醒，直到打勾）
- [x] 纪念日自由新增 + 任意天数里程碑
- [x] 桌面小组件 2×2 / 4×2 / 4×4（深色自适应、桌面勾完成）
- [x] 提醒流水（应用内 + logcat）
- [x] 去重 + 排程缓存（新增/删除不再卡）
- [x] 删除 DSH 插件及失效软链
- [ ] 接系统日历（EventKit / CalendarContract）双向同步
- [ ] 重复规则补全（每天 / 工作日 / 每 N 周）
- [ ] 两端共用一份提醒引擎（现在各写一遍）

## 迭代记录

### 2.2 · 2026-12-10（真机实测）

- 真机（realme RMX3800 / Android 16）首屏被状态栏压住：Android 15+ 强制 edge-to-edge，WebView 自身 setPadding 不挪内容。改为 WebView 套 `FrameLayout` 容器，按 systemBars + displayCutout + ime 的 inset 给容器留白（`MainActivity.applyInsetPadding`），布局完成与回前台都重量一次
- 新增 `WidgetGuideActivity`：点尺寸先进引导页，用同一份 RemoteViews 真实渲染 2×2 / 4×2 / 4×4，配三步手动添加说明与「一键放进桌面」；realme 会吞掉 `requestPinAppWidget`（返回 true 但无弹窗），2.6s 后核对 `getAppWidgetIds` 自动识别并提示手动三步
- 窄屏（360dp）排版：生日数字框带「月 / 日 / 年」后缀、新增 `@media (max-width:380px)` 收紧留白
- 2×2 小卡内容溢出修复：字号与行距重排，月份只显示「12 月 · 星期四」；4×2 同样去掉年份
- 版本 2.2

### 2.1 · 2026-12-10

- 常驻提醒条：通知栏长期挂着「还有几件事 / 几件逾期」，静音；待办清空后换成 30 天内最近的生日/纪念日倒计时，都没有就撤掉。设置里可开关（默认开）
- 加组件变傻瓜：入口提到设置页最上面「桌面」组，按钮改名 2×2 小卡 / 4×2 横条 / 4×4 大板；`previewLayout` 让系统弹窗显示真实内容缩略图
- 修 WebView 里 `alert()` / `confirm()` 静默（没实现 `onJsAlert/onJsConfirm`），改为页面内 toast + 原生对话框，pin 失败也会给出提示
- 常驻条在 `onCreate` / `onResume` 都会刷新（此前只在动作后刷新，冷启动会缺）
- 小组件默认隐藏多余行，`<View>` 位置的可见性改挂到行容器上
- 版本 2.1

### 2.0 · 2026-12-10

- 提醒模型重写：待办「提前量 + 到点 + 逾期后每 N 天一直提醒（上限 30 次，直到打勾）」；生日多档提前 + 当天；纪念日多档提前 + 当天 + 之后第 N 天
- 设置页按「提醒 / 显示 / 数据」分组：通知总开关、待办到点、提前量单选、逾期间隔（1/2/3/7 天）、生日提前多选、纪念日提前与之后多选、每天几点（原生 TimePicker）
- 纪念日：每年/仅一次 + 里程碑任意天数自定义；生日与纪念日去重
- 桌面小组件 2×2 / 4×2 / 4×4：`CalendarWidget.kt` + 三套 layout，衬线数字 + 陶土线，深色自适应，桌面勾完成 / ＋ 快速记录，设置里一键 pin
- 提醒流水：`Store.log`（保留 200 条）+ 应用内「提醒记录」页 + logcat 同步
- 性能：数据版本号 `revision` + 排程快速跳过 + 提醒点/农历两级缓存 + 800ms debounce；实测改一条待办界面 160ms、重排 159 个闹钟 265ms
- 修首屏空白（页面未加载完时状态被丢弃）、设置页点击失效、小组件 `<View>` 不被 RemoteViews 支持、行容器可见性
- 删除 DSH 插件（index.js / client.js / cordis.patch.yml / native / locale），macOS 数据目录迁出 `~/.dsh`

### 1.0 · 2026-12-10

- 安卓版从零搭起：Kotlin 壳 + WebView 复用 `macos-src/standalone/ui.html`（唯一 UI 源）
- 通知：精确闹钟排未来 60 天、三动作（完成 / 推迟 10 分钟 / 推迟 1 小时）、点通知定位高亮、开机补发
- 提醒逻辑修两处：`catchUp` 不再把「提前量已过但事情没到」的提醒当漏发；`points()` 把这种情况夹到 now+10s，避免永不响
- 原生日期 / 时间选择器（安卓 WebView 的 `<input type=date>` 点开是空白，不可用）
- 深色模式跟随系统，状态栏 / 导航栏同步
- 设置页安卓化：无悬停项隐藏、数据位置文案、版本号
- 全局 `[hidden] { display:none !important }`，修掉条件行藏不住的样式冲突
- 模拟器（Pixel 6 / Android 14）验证：闹钟偏差 10~13ms、通知 actions=2、点完成写回 data.json 并重排

## 2.3（2026-12-10）

真机（realme RMX3800 / Android 16）上把「桌面卡片」这条链路追到底：`requestPinAppWidget` 返回 true，系统也启动了 launcher 的 `AddItemActivity`（CONFIRM_PIN_APPWIDGET），但该 Activity 在 15ms 内 `finish()`，屏幕上什么都不显示，成功回调也不触发；桌面「卡片」中心不收录任何第三方卡片，长按图标也没有「小部件」入口。结论是这台机器的桌面只认白名单，widget 代码本身没问题。

于是加了一个不依赖桌面白名单的形态：`OverlayService`（悬浮窗卡片）——可拖动并记住坐标、点击进 app、右上角 × 关闭、数据实时联动、app 前台自动隐藏、开机/回桌面自动恢复。设置页「桌面」组新增「浮窗卡片」开关；引导页三步文案改成真话，底部右侧按钮改为「浮窗卡片」；`pin()` 时先把引导页退到后台，让系统的添加对话框有机会浮出来。三星尺寸预览、常驻条、提醒逻辑保持不变。

已知限制：浮窗卡片需要 SYSTEM_ALERT_WINDOW，浮在所有应用之上，不是桌面原生格子。
