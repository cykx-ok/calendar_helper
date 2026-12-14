# 更新记录 · Changelog

版本号三端统一：Android `versionName` / `versionCode`（3.0 / 30）、macOS `CFBundleShortVersionString`、iOS `MARKETING_VERSION` 都是 3.0（build 30）。

## 3.0 · 2026-12-14

三端一起发版：macOS 出 DMG，Android 出 APK，iOS 首次上线出 IPA。

**中文**

- 更名为「菜鱼日历小助手」，保留原有应用标识和数据位置。
- 新增深海、晴海主题与减少动态效果支持；周历和月历可切换，选择日期后新建待办会自动填入日期。
- 新增组件预览、月历、独立配色、材质、内容开关和隐私模式。
- macOS 可拖动、吸附、锁定多张卡片，宽卡可直接完成待办；Android 系统组件可单独切换配色。
- **新增 iOS 端**：`ios/` 是一个完整的 Xcode 工程，复用同一份 `ui.html` / `ocean.css` / `Fish.svg`，Swift 侧实现数据、提醒、日期时间滚轮和 JSON 导入导出。
- iOS 提醒按「未来 45 天排队」实现：数据一变就重排 `UNUserNotificationCenter`，逾期每日汇总用重复通知；点通知会高亮对应条目。
- iOS 首版没有主屏组件，设置里的「桌面组件」整组隐藏；未签名 IPA 需要自签安装。
- `ui.html` 增加 iOS 分支：沿用手机排版和 38px 触控高度，收起安卓专属设置项（浮窗、壁纸卡片、精准闹钟），日期时间改用原生滚轮。
- 新增 `macos-src/make-dmg.sh`、`ios/build.sh`；版本号从脚本参数读取，不用再改两处。
- README 全文中英双语，下载表覆盖三端。

**English**

- Renamed to **Caiyu Calendar Helper**; the bundle identifier and data location are unchanged.
- New deep-sea and daylight themes with Reduce Motion support; week and month views, and a new task inherits the selected day.
- Card preview, month widget, per-widget colour schemes, materials, content switches and privacy mode.
- macOS cards can be dragged, snapped, locked and stacked; a wide card completes tasks directly. Android widgets can switch their own colour scheme.
- **New iOS app**: `ios/` is a full Xcode project that reuses the same `ui.html` / `ocean.css` / `Fish.svg`, with Swift handling storage, reminders, the date/time wheels and JSON import/export.
- iOS reminders are queued 45 days ahead into `UNUserNotificationCenter` whenever the data changes; the overdue daily summary is a repeating notification, and tapping one highlights the matching row.
- The first iOS release has no home screen widget, so the whole desktop-card group is hidden in Settings. The IPA is unsigned and needs self-signing.
- `ui.html` gained an iOS branch: phone layout and 38px touch targets are kept, Android-only settings (floating card, wallpaper card, exact alarms) are hidden, and dates use the native wheels.
- New scripts `macos-src/make-dmg.sh` and `ios/build.sh`; the version now comes from script arguments.
- README is fully bilingual, and the download table covers all three platforms.

## 2.5 · 2026-12-10

卡片放哪一层，由用户选：

- `OverlayService` 增加 `KEY_SCOPE`（`SCOPE_TOP` 默认 / `SCOPE_DESKTOP`），设置页「桌面」组多两个 chip：**总在最前 / 总在最后**。
- 「总在最后」用 `UsageStatsManager.queryEvents` 取最近 15 秒的前台包名，`resolveActivity(CATEGORY_HOME)` 取真正选中的 launcher（缓存 60 秒），前台不是自己也不是 launcher 就立刻收起，回桌面 1 秒内再出现。
- 首次切到「总在最后」会引导去开**使用情况访问**权限（`Settings.ACTION_USAGE_ACCESS_SETTINGS`）；manifest 补 `<queries>` 声明 HOME intent（Android 11+ 包可见性，不加查不到 launcher）。
- macOS 菜单把原来的「卡片总在最前」拆成 **卡片总在最前 / 卡片总在最后**（后者走 `desktopLevel + 1`，贴桌面、被窗口盖住）。
- 修一个关键误判：最初用 `queryIntentActivities(CATEGORY_HOME)` 查 launcher，把系统设置里的 `FallbackHome` 也查出来了，导致「打开设置」被当成在桌面、卡片不收起；改用 `resolveActivity(MATCH_DEFAULT_ONLY)` 后正常。
- 版本 2.5（versionCode 25）。

## 2.4 · 2026-12-10（可选功能）

桌面卡片改成「画进壁纸」：

- 新增 `CardWallpaperService`（`WallpaperService`）+ `CardPainter`，`res/xml/wallpaper_card.xml`，manifest 注册 `BIND_WALLPAPER` 与 `uses-feature live_wallpaper`。
- 把「当前壁纸 + 卡片」一起画到桌面最底层，图标浮在它上面，翻页也在原位；小卡 160 × 126 dp、宽卡 322 dp，宽卡高度随待办条数变化，横线只画到竖线为止。
- 壁纸读得到就按居中裁切原样铺，读不到退成深色渐变；接管壁纸渲染，所以做成设置里可开关的选项，默认关闭。
- 真机没验完（USB 中途掉线），渲染与两档尺寸均在模拟器（Android 14 · 1080×2400）验证。

## 2.3 · 2026-12-10

真机（realme RMX3800 · Android 16）把「桌面卡片」这条链路追到底：

- `requestPinAppWidget` 返回 `true`，系统也确实启动了 `CONFIRM_PIN_APPWIDGET` → launcher 的 `AddItemActivity`，但该 Activity 在 15 ms 内自己 `finish()`，屏幕上什么都不显示，成功回调也不触发；桌面「卡片」中心（`com.coloros.assistantscreen`）从「小布建议」滚到「附近共享骑行」没有任何第三方卡片；长按 app 图标也没有「小部件」入口。结论：widget 代码没问题，是 ROM 白名单。
- 因此新增 `OverlayService` 浮窗卡片：可拖动并记住坐标、点击进 app、右上角圆形 × 关闭、数据实时联动、app 前台自动隐藏、开机与回桌面自动恢复。
- 常驻通知上加一键开关：`ReminderReceiver.ACTION_OVERLAY_TOGGLE` + `Reminders.overlayAction()`，有待办与只剩生日倒计时两个分支都挂了该 action；没权限时跳到 app 开权限。
- 引导页不再写不成立的步骤（realme 的「长按桌面空白 → 卡片」进去没有本应用），改成三句真话；`pin()` 先把引导页退到后台，让系统的添加对话框有机会浮出来，2.6 秒后核对 `getAppWidgetIds` 再说结果。
- macOS：放弃 WidgetKit extension（本机 0 个代码签名证书，appex 不被 pkd 注册），改为无边框 `NSPanel` 桌面卡片（`desktopcard.swift`），小卡 172 × 176 / 宽卡 356 × 176，位置可拖并 clamp 进 `visibleFrame`。

## 2.2 · 2026-12-10（真机实测）

- 真机首屏被状态栏压住：Android 15+ 强制 edge-to-edge，WebView 的 `setPadding` 不挪内容。改为 WebView 套 `FrameLayout` 容器，按 systemBars + displayCutout + ime 的 inset 给容器留白（`MainActivity.applyInsetPadding`），布局完成与回前台各重算一次。
- 新增 `WidgetGuideActivity`：点尺寸先进引导页，用同一份 RemoteViews 真实渲染 2×2 / 4×2 / 4×4，配三步手动添加说明与「一键放进桌面」。
- 窄屏（360 dp）排版：生日数字框带「月 / 日 / 年」后缀，新增 `@media (max-width:380px)` 收紧留白。
- 2×2 小卡内容溢出修复：字号与行距重排，月份只显示「12 月 · 星期四」；4×2 同样去掉年份。

## 2.1 · 2026-12-10

- 常驻提醒条：通知栏长期挂着「还有几件事 / 几件逾期」，静音；待办清空后换成 30 天内最近的生日 / 纪念日倒计时，都没有就撤掉。设置里可开关（默认开）。
- 加组件变傻瓜：入口提到设置页最上面「桌面」组，按钮改名 2×2 小卡 / 4×2 横条 / 4×4 大板；`previewLayout` 让系统弹窗显示真实内容缩略图。
- 修 WebView 里 `alert()` / `confirm()` 静默（没实现 `onJsAlert` / `onJsConfirm`），改为页面内 toast + 原生对话框，pin 失败也会给出提示。
- 常驻条在 `onCreate` / `onResume` 都会刷新（此前只在动作后刷新，冷启动会缺）。
- 小组件默认隐藏多余行，`<View>` 位置的可见性改挂到行容器上。

## 2.0 · 2026-12-10

- 提醒模型重写：待办「提前量 + 到点 + 逾期后每 N 天一直提醒（上限 30 次，直到打勾）」；生日多档提前 + 当天；纪念日多档提前 + 当天 + 之后第 N 天。
- 设置页按「提醒 / 显示 / 数据」分组：通知总开关、待办到点、提前量单选、逾期间隔（1 / 2 / 3 / 7 天）、生日提前多选、纪念日提前与之后多选、每天几点（原生 TimePicker）。
- 纪念日：每年 / 仅一次 + 里程碑任意天数自定义；生日与纪念日去重。
- 桌面小组件 2×2 / 4×2 / 4×4：`CalendarWidget.kt` + 三套 layout，衬线数字 + 陶土线，深色自适应，桌面勾完成 / ＋ 快速记录，设置里一键 pin。
- 提醒流水：`Store.log`（保留 200 条）+ 应用内「提醒记录」页 + logcat 同步。
- 性能：数据版本号 `revision` + 排程快速跳过 + 提醒点 / 农历两级缓存 + 800 ms debounce；实测改一条待办界面 160 ms、重排 159 个闹钟 265 ms。
- 修首屏空白（页面未加载完时状态被丢弃）、设置页点击失效、小组件 `<View>` 不被 RemoteViews 支持、行容器可见性。
- 删除 DSH 插件（`index.js` / `client.js` / `cordis.patch.yml` / `native` / `locale`），macOS 数据目录迁出 `~/.dsh`。

## 1.0 · 2026-12-10

- 安卓版从零搭起：Kotlin 壳 + WebView 复用 `macos-src/standalone/ui.html`（唯一 UI 源）。
- 通知：精确闹钟排未来 60 天、三动作（完成 / 推迟 10 分钟 / 推迟 1 小时）、点通知定位高亮、开机补发。
- 提醒逻辑修两处：`catchUp` 不再把「提前量已过但事情没到」的提醒当漏发；`points()` 把这种情况夹到 `now + 10s`，避免永不响。
- 原生日期 / 时间选择器（安卓 WebView 的 `<input type=date>` 点开是空白，不可用）。
- 深色模式跟随系统，状态栏 / 导航栏同步。
- 设置页安卓化：无悬停项隐藏、数据位置文案、版本号。
- 全局 `[hidden] { display:none !important }`，修掉条件行藏不住的样式冲突。
- 模拟器（Pixel 6 / Android 14）验证：闹钟偏差 10~13 ms、通知 `actions=2`、点完成写回 `data.json` 并重排。

## 路线

- [x] 安卓版：全量 UI、通知、精确闹钟、开机补发
- [x] 通知上的完成 / 推迟
- [x] 原生日期时间选择器（chip 触发系统 DatePicker / TimePicker）
- [x] 深色模式（含状态栏、导航栏底色）
- [x] 设置页安卓适配（隐藏悬停项、数据文案、版本号）
- [x] 长期提醒（逾期每 N 天一直提醒，直到打勾）
- [x] 纪念日自由新增 + 任意天数里程碑
- [x] 桌面小组件 2×2 / 4×2 / 4×4
- [x] 浮窗卡片（总在最前 / 总在最后）+ 常驻通知上一键开关
- [x] 壁纸卡片（可选）
- [x] macOS 桌面卡片（NSPanel，小卡 / 宽卡）
- [ ] 接系统日历（EventKit / CalendarContract）双向同步
- [ ] 重复规则补全（每天 / 工作日 / 每 N 周）
- [ ] 两端共用一份提醒引擎（现在各写一遍）
