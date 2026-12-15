# 菜鱼日历小助手 · macOS 版 / macOS build

菜单栏小工具：今天的日期与农历、待办、农历/公历生日、纪念日计数，到点发 macOS 通知。
共用表单和数据逻辑在 `standalone/ui.html`。打包时仅 Mac 会加载 `standalone/desktop.css` 和 `standalone/desktop.js`；窗口、通知和桌面组件由 Swift 实现。

A menu bar utility: today's date and lunar date, todos, lunar and Gregorian birthdays, anniversary counters, with macOS notifications when a reminder is due.
The shared form and data logic live in `standalone/ui.html`. Only the Mac build loads `standalone/desktop.css` and `standalone/desktop.js`; the window, notifications and desktop card are written in Swift.

## 跑起来 / Run it

```
bash standalone/build.sh
open ~/Applications/菜鱼日历小助手.app --args --open-window
```

升级前先退出旧版，两个版本共用同一份数据。点顶栏太阳或月亮切换深海与晴海。点周历或月历中的日期筛选当天待办，再点同一天取消筛选。按 `⌘N` 新建待办，`⌘F` 搜索，`Esc` 逐层返回。

Quit the old build before upgrading; both versions share one data file. Click the sun or moon in the title bar to switch between deep sea and daylight. Click a day in the week or month strip to filter that day's todos, then click the same day again to clear the filter. `⌘N` creates a todo, `⌘F` searches, `Esc` steps back one layer.

From the menu bar, choose “快速添加待办” (Quick Add). The optional “指定时间” control sets a due time to the minute; leave it off for an all-day due date. “添加并继续” (Add and Continue) clears the title after saving while keeping date, time and recurrence settings for the next task; “添加” saves and closes.

## 桌面组件 / Desktop card

在「设置 → 卡片」模板库中按 `⌘F` 可直接打开并聚焦模板搜索；按 `Esc` 先清除搜索/筛选，再按一次返回组件工作台。

在预览下点「显示小卡」「显示宽卡」或「显示月历」直接开启主组件。点卡片的 ＋ 可选日期和单次、每周或每月重复。主窗口点「只看今天」聚焦当天待办。

在设置中预览小号、中号或月历，无需先开启组件。组件配色独立于主窗口，可跟随系统。材质支持实色、玻璃、磨砂；Android 用透明度模拟。农历、待办、生日、纪念日可分别开关。隐私模式作用于所有卡片，不影响通知。

点菜单栏的「快速添加待办」可直接新增；勾选「指定时间」可精确到分钟，不勾选则保持全天截止。「添加并继续」清空标题并保留日期、时间与重复周期，适合连续录入。普通「添加」保存后关闭，校验失败会保留输入。

点「添加当前款式」摆放独立组件，右键可改配色、筛选内容、固定条目或移除单张卡。小卡现为 232 × 236，每页显示三条；小卡和宽卡都能点圆圈完成待办，内容超出时可点箭头翻页或用触控板滚动。月历可用箭头或触控板横向轻扫切换月份，点「今」回到本月；点日期在主窗口查看当天待办，右键日期直接新增。隐私模式同时隐藏日程标记和快速新增按钮。

点主窗口右上方的组件图标，开启「显示组件」。默认贴在桌面，也可置顶。拖动卡片空白区域，靠近屏幕边缘松手自动吸附；按住 `Option` 松开可跳过吸附。单击空白处打开主窗口，右键可切换尺寸、移到四角、锁定位置或隐藏。位置按屏幕可用区域保存。它是 AppKit 面板，不需要从系统组件库添加。

Preview the small, medium or month card in Settings without turning anything on. The card scheme is independent of the main window and can follow the system. Materials are solid, glass and frosted; Android simulates glass with opacity. Lunar date, todos, birthdays and anniversaries can be toggled one by one. Privacy mode applies to every card and never hides notifications.

Click “添加当前款式” (add current style) to place another card. Right-click to filter its entries, pin an entry, change its scheme or remove the card. Click a todo's circle to complete it on either list size; use the arrows or scroll to see more. Swipe horizontally on a trackpad to browse months, or use the arrows and Today button. Click a date to open it in the main window, or right-click it to add a todo for that day. Privacy mode also hides date markers and quick add.

Click the card icon at the top right of the main window to turn “显示组件” (show card) on. It sits on the desktop by default and can also float above windows. Drag the card background and release near a screen edge to snap; hold `Option` while releasing to skip snapping. A click on the background opens the main window; right-click changes the size, moves the card into a corner, locks its position or hides it. The position is saved relative to the screen's usable area. It is an AppKit panel, so it never shows up in the system widget gallery.

### macOS 体验更新一览

| 区域 | 改进 |
| --- | --- |
| 日程卡 | ① 小卡一页三条 ② 放大条目文字与行距 ③ 宽卡给标题留更多空间 ④ 悬停读取完整条目 ⑤ 扩大完成点击区 ⑥ 点击控件时不误拖卡片 |
| 翻页 | ⑦ 末页不重复补行 ⑧ 页码标明当前位置 ⑨ 滚动与箭头统一按页 ⑩ 忽略触控板惯性滚动 |
| 月历 | ⑪ 显示每日农历 ⑫ 汇总有安排的天数 ⑬ `Option` 点击为指定日新增 |
| 快速新增 | ⑭ 可改日期 ⑮ 可选重复周期 ⑯ 校验失败保留输入 ⑰ 菜单栏可直接新增 ⑱ 添加并继续、保留日期与重复设置 |
| 菜单栏 | ⑲ 直达今日待办 ⑳ 待办超过六项时提供查看全部入口 ㉑ 打开菜单时同步数据 ㉒ 清除已完成前确认 |
| 主窗口 | ㉓「只看今天」保留周历或月历布局 ㉔ 箭头键可跨周、跨月移动日期焦点 ㉕ 搜索显示结果数 ㉖ 宽窗口采用两栏布局 ㉗ `⌘,` 打开设置 ㉘ 关闭搜索或表单后恢复焦点 |
| 组件设置 | ㉙ 从预览直接显示主卡 ㉚ 显示桌面层级提示 ㉛ 可调整主宽卡的显示行数 |

## 数据 / Data

```
~/Library/Application Support/日历小帮手/data.json
```

第一次启动时如果发现旧路径 `~/.dsh/todo-birthday-reminders/data.json` 还在，会自动复制一份过来，之后只读写新路径。
每天第一次写入会在 `backups/` 里留一份，保留 14 天；面板里可以导出/导入 JSON。

On first launch, if the old path `~/.dsh/todo-birthday-reminders/data.json` still exists, it is copied over once; afterwards only the new path is read and written.
The first write of each day leaves a copy in `backups/`, kept for 14 days; JSON can be exported and imported from the panel.

## 和 Android 版的关系 / Relationship with Android

- `bash ../android/build.sh` 会同步 `ui.html`、`ocean.css` 和 `Fish.svg` 到 `android/app/src/main/assets/`。不要直接改安卓副本。验证 Mac 界面请打开构建产物，不要直接打开共享模板。
- 2.0 起不再提供 DSH 插件（`index.js` / `client.js` / `cordis.patch.yml` 已删除），只保留这个独立 app。

- `bash ../android/build.sh` copies `ui.html`, `ocean.css` and `Fish.svg` into `android/app/src/main/assets/`. Never edit the Android copies directly. To check the Mac UI, open the built app rather than the shared template.
- Since 2.0 the DSH plugin is gone (`index.js` / `client.js` / `cordis.patch.yml` were deleted); only this standalone app remains.

## 提醒逻辑 / Reminders

Mac 在运行时每 20 秒检查一次，优先使用系统通知。可设置待办提前量、每日逾期汇总、生日与周年提前天数，以及未指定具体时间时的提醒时刻。

While running, the Mac app checks every 20 seconds and prefers system notifications. You can set the todo lead time, the daily overdue summary, lead days for birthdays and anniversaries, and the hour used when a todo has no specific time.
