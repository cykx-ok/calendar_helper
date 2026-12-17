# 更新记录 · Changelog

## 3.16.0 · 2026-12-17 · macOS

- 桌面卡片改为「单击先看轻预览、双击打开详情」：行项、月历日期、月历标题、空白处和大数字节点都会弹出贴合卡片配色的非激活浮层（不抢焦点、约 5 秒自动收起、可再次单击收起）；待办圆圈、+、换月、翻页和大数字「换一个」仍是单击立即生效，`⌥` 点击日期仍快速添加。
- 浮层给出具体日期、星期、农历、倒数、重复说明；月历日期列出当天全部安排（最多 4 条并提示剩余数量），空白处给出今日三类计数与最近三条，月历标题给出「N 天有安排 · 共 M 项」与前 3 天；隐私模式只保留日期与农历，遵循「减少动态效果」。
- 轻预览交互参考 Itsycal 的详情 popover、WallCal 的点击小面板与 seam 的悬浮预览设计；导览增至 27 项并补充单击预览 GIF 与截图。
- Desktop cards now separate a single-click preview from a double-click open. Rows, calendar dates, the month header, empty space and the Big Number node show a non-activating, palette-matched popover that auto-dismisses after ~5 s; todo circles, +, month arrows, paging and “换一个” still act on one click, and `⌥`-click still quick-adds.
- Previews include exact dates, weekdays, lunar days, countdowns and recurrence; calendar dates list every item that day (up to four with a remainder note), empty space summarises today's counts and top three items, and the month header reports days/items plus the first three days. Privacy mode keeps only the date and lunar day; Reduce Motion is honoured.

## 3.15.0 · 2026-12-17 · macOS

- 大数字卡点「换一个」切换节点时，数字、标题和日期以 0.26 秒缓动淡入上移；系统开启「减少动态效果」时直接切换。
- 「设置 → 数据 → 关于」读取应用包真实版本号（此前写死为 v3.3）。
- 重制三端主视觉（1800 × 1000，系统要求统一为 macOS 13+）、博客项目封面与产品体验截图；模板库截图更新为 14 款并展示「大数字」筛选与照片背景大数字卡。
- Cycling Big Number nodes now fades and rises the number, title and date over 0.26 s, honouring Reduce Motion; Settings → Data → About shows the real app version instead of a hard-coded v3.3.
- Refreshed the three-platform hero, project cover and product-tour screenshots (14 templates, Big Number filter and photo-background card).

## 3.14.0 · 2026-12-17 · macOS / Android

- macOS 新增「大数字」桌面卡片（300 × 300）：只放大最近一个生日、纪念日或待办，显示具体日期、星期与倒数；底部「换一个」循环切换节点，右键可指定显示哪个节点、固定它，或选一张照片做背景。
- macOS 列表卡点击整行会打开面板并高亮对应记录；勾选待办会先画勾并划掉标题，再写回数据；圆角、描边、hover/press 底色收进同一套视觉 token，四端卡片不再各画各的。
- 模板库新增「大数字倒计时」「生日大数字」两款方案，共 14 款，可按「大数字」筛选。
- Android 3.5.0 新增「大数字卡」桌面组件（4×4）：显示最近节点的大数字、具体日期与倒数，点「换一个」循环切换；即将上架的安装包同步包含 3.4 的组件翻页与月历选日。
- The macOS app adds a 300 × 300 Big Number desktop card for the nearest birthday, anniversary or todo with its full date, weekday and countdown; cycle nodes with “换一个”, pick or pin a node and choose a background photo from the right-click menu.
- Clicking a list row opens the panel on that exact item, completing a todo shows a check-and-strike transition, and shared visual tokens unify corners, hairlines and hover/press states across cards.
- Android 3.5.0 adds a 4×4 Big Number widget with a “换一个” cycle control; two new Big Number templates bring the macOS template gallery to 14.

## 3.13.0 · 2026-12-16 · macOS

- 探索模板在工作台原位展开，12 款方案直接展示本机日程的原生卡片预览。添加不切换页面，不丢弃编辑草稿。

## 3.12.0 · 2026-12-16 · macOS

- 菜单栏快速新增可勾选「指定时间」，保存为精确到分钟的截止时刻；默认关闭仍按全天日期处理。
- 时间和日期分开选择，连续新增时沿用日期、具体时间开关/时刻与重复周期。
- Menu-bar Quick Add can now save a due time to the minute. The optional time control is off by default, preserving all-day due dates.

## 3.11.0 · 2026-12-16 · macOS

- 菜单栏「快速添加待办」新增「添加并继续」；成功后清空标题继续捕获下一项，并保留日期与重复设置。普通「添加」仍保存并关闭。
- 校验失败或保存失败时保留当前输入；Escape 仍取消并关闭。
- Menu-bar Quick Add now offers “Add and Continue”: after a successful save, the title clears while date and recurrence settings stay in place. The regular Add action still closes the dialog.

## 3.10.0 · 2026-12-16 · macOS

- 月历组件支持触控板横向轻扫切换月份；斜向/纵向滚动和惯性阶段不会重复翻月，原有月份箭头继续可用；悬停提示说明手势。
- The month card now changes months with a horizontal trackpad swipe. Diagonal/vertical scrolling and momentum do not trigger duplicate page changes; the month arrows remain available.
- Added a 1440 × 900 promo GIF rendered from the native AppKit calendar card.

## 3.9.3 · 2026-12-16 · macOS

- 组件模板库支持 `⌘F` 快速打开并聚焦搜索；搜索框显示快捷键提示，Escape 仍可先清除筛选、再返回工作台。
- The card gallery now supports `⌘F` to open and focus template search; Escape still clears filters first and then returns to the workspace.

## 3.9.2 · 2026-12-16 · macOS

- 模板库零结果提示和「我的组件」显示状态/匹配计数增加辅助技术播报；每个预览与快速添加按钮均提供唯一易懂的可访问名称。
- Screen readers now receive live template, result and visibility updates; preview and Quick Add controls each have a unique accessible name.

## 3.9.1 · 2026-12-16 · macOS

- 修正模板推荐的逾期判断：今天已过的指定时刻也会推荐「逾期清单」，未来时刻与当天日期任务不会被误判；已完成任务不参与逾期推荐。
- Aligned smart recommendations with task timing: a timed task whose deadline has passed today now suggests the overdue preset, while future times and completed tasks do not.

## 3.9.0 · 2026-12-16 · macOS

- 组件模板库从 8 款扩充到 12 款，新增宽屏待办、家庭总览、生日与纪念日、重要日历等组合方案。
- 每张模板增加「快速添加」入口，不必先进入编辑器再点保存；点击模板主体仍可预览并微调，添加结果在模板库内即时反馈。
- 模板库根据本机未完成待办、逾期待办、生日和纪念日数量给出「为你推荐」，仅用类别计数，不读取或展示标题。
- 模板可按推荐、待办类型、生日、纪念日及小卡/宽卡/月历筛选；搜索提示更明确，结果计数同时展示命中数和总数。
- 独立组件列表支持按名称/布局搜索和按显示状态过滤，并常驻显示已显示/已隐藏数量；没有匹配时给出明确空态。
- 竞品复盘覆盖 Apple Reminders、Todoist、TickTick、Structured、NotePlan、Morgen 和 Fantastical；本轮优先吸收模板快捷添加、可筛组件库与按本机内容推荐，不复制并不适合当前数据模型的时长排期。
- Expanded the macOS gallery from eight to twelve practical presets. Add a preset directly or open it for preview and editing. Content-aware recommendations use local category counts only; filters cover content and card size, with matching-result counts.

## 3.8.0 · 2026-12-15 · macOS

- 待办输入增加周末、N 天后和本月/下月日期识别，并提供可点选的自然语言示例；日期识别后标题为空时明确提示，不会保存空任务。
- 月历模板按当前实际月份、星期起始、天数与当天绘制；生日和重要日子标记示意。
- 月循环待办始终锚定原定日号。遇到短月落在当月末，之后月份恢复原定日号；iOS、Android 与 macOS 同步这一规则。
- Add weekend, relative-day and month-day parsing with tappable examples. Prevent date-only phrases from creating empty-title tasks. Month-end recurrence keeps its original day anchor across all three platforms.

## 3.7.0 · 2026-12-15 · macOS

- 设置改为分段导航。探索模板时收起组件列表和编辑器，八款模板展示虚构日程示例。可按内容筛选、搜索布局、清空条件，再用自己的日程预览。
- Browse eight illustrated presets without the editor or inventory competing for space. Filter by content, search by layout, and press Esc to clear filters or return to the draft.

## 3.6.0 · 2026-12-15 · macOS

- 「设置 → 卡片」改为组件工作台：主组件和独立组件统一管理，支持原生预览、保存、取消、改名、复制、隐藏和单独移除。
- 提供八款模板、三种布局；新增仅逾期待办筛选与生日月历模板。每张卡可单独调整主题、材质、层级与位置。
- 主窗口和设置改为边框清晰的面板结构，保留深海、薄荷与晴海外观；更新日历主题图标与三条 1440 × 900 演示。
- iOS 和 Android 源码更新品牌图标；两端公开安装包不变。

- The macOS card workspace adds per-card preview and editing, eight presets, an overdue-only filter, and a birthday month calendar preset. The refreshed interface retains the ocean palette and introduces a calendar-led icon family. Mobile sources include the new icon; mobile installers are unchanged.

## 3.5.0 · 2026-12-15 · macOS

- 小卡每页三项，字号和点击区域更大；宽卡留出更多标题空间，悬停可看全，翻到末页不重复。
- 月历显示每日农历及有安排的天数；按 `Option` 点击日期即可为当天新增待办。
- 菜单栏新增今日待办入口和快速新增；新增支持日期与重复周期，清除已完成前会确认。
- 主窗口新增「只看今天」、箭头键日历导航、搜索结果计数和宽屏双栏；设置可从预览直接显示主卡并调整宽卡行数。
- 补齐三段 1280 × 760 的产品动图。iOS 与 Android 公开安装包不变。

- Small cards show three rows per page with more readable text and larger click targets. Wide cards give task titles more room, and the last page no longer repeats items.
- The month card shows daily lunar dates; Option-click a date to add a task. The menu bar can open today's tasks or add a dated, repeating task without the main window.
- The main window adds a today filter, keyboard calendar navigation, search counts and a two-column layout at wider sizes. Card settings can launch the selected size and set the wide-card row count.
- Three 1280 × 760 product GIFs accompany the release. The iOS and Android downloads remain unchanged.

## 3.4.0 · 2026-12-15

- macOS：重做小卡、宽卡和月历，支持双向翻页、翻月、一键回到本月、按日期查看和新增；修复滚动后勾到错误待办的问题。
- Android 源码：双向翻页、桌面月历选日、跨月和回到今天；系统添加预览不展示私人日程。公开 APK 暂留 v3.3，以保留原安装签名。
- 三端源码版本统一为 3.4.0（macOS / Android 构建号 34，iOS 52）；iOS 仍为未签名 IPA，无主屏组件。

- macOS: refreshed small, wide and month cards; page in both directions, browse months, jump to the current month, and open or add tasks by date. Fixed toggling the wrong task after scrolling.
- Android source: two-way paging, interactive month dates and a picker preview without personal schedules. Public APK stays on v3.3 for compatible upgrades.
- Source versions are all 3.4.0 (macOS / Android build 34, iOS 52). The iOS IPA remains unsigned and does not include a home screen widget.

## 3.3 · 2026-12-15

主题：安卓卡片把「日期 + 天数 + 全部内容」补齐，组件从 4 张扩到 8 张。

**中文**

- 安卓卡片每行右侧改成**两行**：上面是具体日期（今年 `12/22`，跨年 `2027/5/5`），下面是「7 天后 / 今天 / 明天 / 逾期 1 天」。日期和天数一起出现，不用再猜。
- 删掉「还有 N 个」这种把内容藏起来的写法：一页放不下就在底部翻页，`1–3 / 7 · 点这翻下一页`，最后一页写「点这回到第一页」，循环翻，每一条都能看到。
- 组件列表从 4 张扩到 **8 张**：汇总 / 待办 / 生日 / 纪念日四张整卡可以直接加，不用先选内容；小卡 2×2、横条 4×2、概览 4×4、月历 4×4 四种尺寸仍然可选内容，加完长按还能重新配置。
- 修掉日期差一天算成负数（「-7 天后」）的问题；小卡两行改用单行 `12/15 · 今天`，标题不再被挤掉；概览卡五行重新排版，行距更紧，第五条不再被裁；卡片预览改成先画位图再缩放，文档截图不会再缺一截。

**English**

- Android rows now carry **two lines on the right**: the actual date on top (`12/22`, or `2027/5/5` outside this year) and "7 天后 / 今天 / 明天 / 逾期 1 天" below, so the date and the countdown appear together.
- The "还有 N 个" fold is gone. When a page is full the footer becomes a pager — `1–3 / 7 · 点这翻下一页`, and the last page says "点这回到第一页" — so every row is reachable.
- The picker grew from 4 to **8 widgets**: overview, todos, birthdays and anniversaries as ready-made cards, plus small 2×2, wide 4×2, large 4×4 and month 4×4 with selectable content; the size cards can be reconfigured with a long-press after adding.
- Fixed the date math that produced "-7 天后"; the small card joins date and countdown into one line (`12/15 · 今天`) so titles survive; the large card got tighter rows so the fifth item is no longer clipped; previews are rendered to a bitmap before scaling so documentation screenshots keep the whole card.

## 3.2 · 2026-12-15

主题：把「一张卡讲什么」交给你选。

**中文**

- 组件拆成四种内容：**汇总 / 待办 / 生日 / 纪念日**，每个组件实例自己记一种，桌面上可以同时放几张、各看各的。待办再也不会被生日挤掉：以前混排时生日一多，待办直接被推出卡片，现在它有自己的卡。
- 添加组件时先翻页挑内容：每一页都是真卡片预览（和桌面上同一份布局），左右滑或点两侧箭头，选好再放进桌面；桌面上的组件右键 →「显示内容」随时改。
- 版式重排成「一行标签 + 两列行」：顶部小字说明这张卡在讲什么（「待办 · 5 项 · 逾期 1」「生日 · 4 位」「纪念日 · 3 个」「生日 4 · 纪念日 3 · 待办 5」），每行左边标记（生日实心 ●、纪念日空心 ◦、待办 ○）、中间标题、右边右对齐的天数；底部只放一句统计，且没内容时整行隐藏。
- 四种尺寸重画：小卡 2×2、横条 4×2、概览 4×4、月历 4×4，小卡从「一行挤」改成两行完整显示。
- 修掉三处细节：逾期天数算成负数（显示「逾期 -2 天」）、纪念日超过三个月只写「N 个月后」、月历卡底部一行被裁。
- macOS 卡片这一轮继续打磨：每行右侧补上**具体日期**（12/14，跨年写 2027/12/14）和还有多少天；条目不再折成「还有 N 个」，超出高度直接**滚轮 / 两指翻页**，右下角标「2–6 / 6」；右键「显示行数」可选 5–8 行，卡片跟着变高；右键某一条可以**固定**在最上面（左边一道竖线），再点一次取消。
- macOS 设置页**分成四类**（卡片 / 提醒 / 显示 / 数据），带二级小标题「预览与尺寸 / 配色与材质 / 内容与隐私」，切过之后下次打开还停在那一页；删掉已经失效的「生日与纪念日 1/2/3/全部」，补上「数据文件夹」和「关于（版本 · 源码）」两行，应用外观归到「显示」。
- macOS 卡片同步：右键「显示内容」改成**逐项勾选**（待办 / 生日 / 纪念日），三项全勾就是一张看全部的汇总卡，只勾一项就是专用卡，另有「只看待办 / 只看生日 / 只看纪念日」直选；「新增组件」直接给待办卡、生日卡、纪念日卡、月历卡，桌面上能摆一排各看各的。版式改成和 Android 一致的一行一件事：左边标记、中间标题、右边天数右对齐，逾期待办标红。修掉四个问题：主卡没有内容菜单、单内容卡「还有 N 个」压住第三行、宽卡只显示 3 条（现在 5 条）、玻璃材质透出背后窗口文字。

**English**

- Widgets now come in four contents — **overview, todos, birthdays, anniversaries** — stored per widget instance, so a desktop can hold several cards that each show one thing. Todos can no longer be pushed out by birthdays: in the old mixed layout a busy birthday list simply displaced them, and now they have their own card.
- Adding a widget pages through the contents first: every page is a real card preview (the same layout the desktop gets), swipe sideways or tap the arrows, then place it. Later, right-click a widget → "显示内容" to change it.
- The layout is rebuilt as "one label line + two-column rows": a small label states what the card is about ("待办 · 5 项 · 逾期 1", "生日 · 4 位", "纪念日 · 3 个"), each row has a marker (filled dot for birthdays, hollow ring for anniversaries, open circle for todos), a title and a right-aligned day count. The footer only carries one summary line and disappears when there is nothing to say.
- All four sizes redrawn — small 2×2, wide 4×2, large 4×4, month 4×4 — and the small card now shows two complete rows instead of one cramped line.
- Three fixes: overdue days were computed with the wrong sign ("逾期 -2 天"), anniversaries beyond a quarter only said "N 个月后", and the month card lost its last row.
- More macOS card polish: every row now carries the **actual date** (12/14, or 2027/12/14 across years) next to the day count; nothing is folded into "还有 N 个" any more — a card that does not fit scrolls with the wheel or two fingers and shows "2–6 / 6" in the corner. Right-click "显示行数" sets 5–8 rows and the card grows with it, and right-click on a row **pins** it to the top (marked by a small bar) until you unpin it.
- The macOS settings page is **split into four tabs** (卡片 / 提醒 / 显示 / 数据) with second-level headings, remembers the last tab, drops the dead "生日与纪念日 1/2/3/全部" control, and adds "数据文件夹" plus an About row with version and repo; app appearance moved under 显示.
- macOS now uses **per-item checkboxes** in the right-click "显示内容" menu (todos / birthdays / anniversaries): tick all three for one overview card, tick one for a focused card, or use the "只看…" shortcuts. "Add widget" drops a todo, birthday, anniversary or month card, so several cards can line up on the desktop. The layout matches Android — one item per row, marker on the left, day count right-aligned, overdue todos in red. Fixed four issues: the main card had no content menu, the "还有 N 个" line overlapped the third row, wide cards only fit three items (now five), and glass material let the window behind show through.

## 3.1 · 2026-12-14

主题只有一个：把桌面卡片做全。

**中文**

- 生日和纪念日不再各占一栏，合并成「特殊节点」：按距离今天的天数升序，今天到期的排最上面；今天正好是纪念日当天，就算下一个周年还远，也提到第一行。
- 设置 → 桌面组件新增「生日与纪念日」：1 个 / 2 个（默认）/ 3 个 / 全部。放不下的折成一行「共 N 个 · 还有 M 个」，点这行进应用看全部。
- 小卡显示最近的生日或纪念日，两天内的事会盖过待办先露脸；宽卡三行内混排特殊节点与待办；大卡五行混排，空位用待办补上。
- 月历组件改为三色圆点：待办薄荷、生日朱砂、纪念日陶土，同一天可以并排打点。
- 特殊节点用实心圆点（生日）和空心圆圈（纪念日）区分，不再画勾选圈，避免误点完成。
- 顺带修掉两处老问题：引导页在部分机型打开即崩（状态栏着色早于窗口挂载），大卡内容只有一两行时上边挤、下边空。

**English**

- Birthdays and anniversaries no longer sit in separate columns. They merge into one "special dates" list sorted by days from today, with anything landing today on top — an anniversary whose date is today jumps ahead even if the next round is a year away.
- Settings → Desktop card gained **Birthdays & anniversaries**: 1, 2 (default), 3 or all. Leftovers fold into one line, "共 N 个 · 还有 M 个", which opens the full list in the app.
- The small card shows the nearest special date, and anything within two days outranks todos. The wide card mixes special dates and todos across three rows; the large card uses five rows and fills the rest with todos.
- The month widget now draws three dot colours — mint for todos, terracotta for birthdays, clay for anniversaries — side by side when a day has several.
- Special dates use a filled dot for birthdays and a hollow ring for anniversaries instead of the completion circle, so they cannot be completed by accident.
- Two long-standing bugs fixed: the widget guide crashed on some devices because the status bar was tinted before the window attached, and the large card hugged the top when it only had one or two rows.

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

**English** — you decide which layer the card lives on:

- `OverlayService` gained `KEY_SCOPE` (`SCOPE_TOP` by default, `SCOPE_DESKTOP`), and the “Desktop” group in Settings gained two chips: **always on top / always at the bottom**.
- “Always at the bottom” reads the foreground package from `UsageStatsManager.queryEvents` over the last 15 seconds and resolves the real launcher with `resolveActivity(CATEGORY_HOME)` (cached for 60 seconds); the card hides the moment the foreground app is neither the app nor the launcher, and comes back within a second of returning home.
- The first switch to “always at the bottom” asks for **Usage Access** (`Settings.ACTION_USAGE_ACCESS_SETTINGS`); the manifest now declares the HOME intent in `<queries>` (Android 11+ package visibility, otherwise the launcher cannot be found).
- The macOS menu split “card always on top” into **card always on top / card always at the bottom**, the latter using `desktopLevel + 1` so it sticks to the desktop and sits under windows.
- Fixed a real misdetection: the first version used `queryIntentActivities(CATEGORY_HOME)`, which also returned the system Settings `FallbackHome` and made “open Settings” look like the home screen, so the card never collapsed. `resolveActivity(MATCH_DEFAULT_ONLY)` fixed it.
- Version 2.5 (versionCode 25).

## 2.4 · 2026-12-10（可选功能 / optional feature）

桌面卡片改成「画进壁纸」：

- 新增 `CardWallpaperService`（`WallpaperService`）+ `CardPainter`，`res/xml/wallpaper_card.xml`，manifest 注册 `BIND_WALLPAPER` 与 `uses-feature live_wallpaper`。
- 把「当前壁纸 + 卡片」一起画到桌面最底层，图标浮在它上面，翻页也在原位；小卡 160 × 126 dp、宽卡 322 dp，宽卡高度随待办条数变化，横线只画到竖线为止。
- 壁纸读得到就按居中裁切原样铺，读不到退成深色渐变；接管壁纸渲染，所以做成设置里可开关的选项，默认关闭。
- 真机没验完（USB 中途掉线），渲染与两档尺寸均在模拟器（Android 14 · 1080×2400）验证。

**English** — the desktop card can now be painted into the wallpaper:

- New `CardWallpaperService` (a `WallpaperService`) plus `CardPainter`, `res/xml/wallpaper_card.xml`, and `BIND_WALLPAPER` / `uses-feature live_wallpaper` in the manifest.
- The current wallpaper and the card are drawn together at the bottom layer of the home screen, icons float above them and paging keeps the card in place. The small card is 160 × 126 dp and the wide card 322 dp wide; the wide card grows with the number of todos and its rules stop at the divider.
- If the wallpaper can be read it is centre-cropped as-is, otherwise it falls back to a dark gradient. Because it takes over wallpaper rendering it is an opt-in switch in Settings, off by default.
- Not fully verified on a physical device (USB dropped mid-test); rendering and both sizes were checked in the emulator (Android 14, 1080×2400).

## 2.3 · 2026-12-10

真机（realme RMX3800 · Android 16）把「桌面卡片」这条链路追到底：

- `requestPinAppWidget` 返回 `true`，系统也确实启动了 `CONFIRM_PIN_APPWIDGET` → launcher 的 `AddItemActivity`，但该 Activity 在 15 ms 内自己 `finish()`，屏幕上什么都不显示，成功回调也不触发；桌面「卡片」中心（`com.coloros.assistantscreen`）从「小布建议」滚到「附近共享骑行」没有任何第三方卡片；长按 app 图标也没有「小部件」入口。结论：widget 代码没问题，是 ROM 白名单。
- 因此新增 `OverlayService` 浮窗卡片：可拖动并记住坐标、点击进 app、右上角圆形 × 关闭、数据实时联动、app 前台自动隐藏、开机与回桌面自动恢复。
- 常驻通知上加一键开关：`ReminderReceiver.ACTION_OVERLAY_TOGGLE` + `Reminders.overlayAction()`，有待办与只剩生日倒计时两个分支都挂了该 action；没权限时跳到 app 开权限。
- 引导页不再写不成立的步骤（realme 的「长按桌面空白 → 卡片」进去没有本应用），改成三句真话；`pin()` 先把引导页退到后台，让系统的添加对话框有机会浮出来，2.6 秒后核对 `getAppWidgetIds` 再说结果。
- macOS：放弃 WidgetKit extension（本机 0 个代码签名证书，appex 不被 pkd 注册），改为无边框 `NSPanel` 桌面卡片（`desktopcard.swift`），小卡 172 × 176 / 宽卡 356 × 176，位置可拖并 clamp 进 `visibleFrame`。

**English** — chased the whole desktop-card chain on a physical device (realme RMX3800, Android 16):

- `requestPinAppWidget` returned `true` and the system did launch `CONFIRM_PIN_APPWIDGET` → the launcher's `AddItemActivity`, but that activity finished itself within 15 ms, nothing appeared on screen and the success callback never fired. The desktop “cards” hub (`com.coloros.assistantscreen`) listed no third-party card from “小布建议” down to “附近共享骑行”, and long-pressing the app icon offered no widget entry. Conclusion: the widget code is fine, the ROM whitelist is not.
- So `OverlayService` adds a floating card: draggable with a remembered position, tap to open the app, round × at the top right to close, live data, auto-hidden while the app is in front, restored on boot and on returning to the home screen.
- The persistent notification gained a one-tap switch: `ReminderReceiver.ACTION_OVERLAY_TOGGLE` with `Reminders.overlayAction()`, attached to both the “todos left” and the “birthday countdown only” variants; without permission it opens the app to grant it.
- The guide no longer describes steps that do not exist (realme's “long-press empty home screen → cards” does not list this app) and now says three true things. `pin()` sends the guide to the background first so the system dialog has a chance to appear, then checks `getAppWidgetIds` after 2.6 seconds before reporting a result.
- macOS: dropped the WidgetKit extension (no code signing certificate on this machine, so pkd never registers the appex) in favour of a borderless `NSPanel` card (`desktopcard.swift`), 172 × 176 for the small card and 356 × 176 for the wide one, draggable and clamped into `visibleFrame`.

## 2.2 · 2026-12-10（真机实测 / on-device test）

- 真机首屏被状态栏压住：Android 15+ 强制 edge-to-edge，WebView 的 `setPadding` 不挪内容。改为 WebView 套 `FrameLayout` 容器，按 systemBars + displayCutout + ime 的 inset 给容器留白（`MainActivity.applyInsetPadding`），布局完成与回前台各重算一次。
- 新增 `WidgetGuideActivity`：点尺寸先进引导页，用同一份 RemoteViews 真实渲染 2×2 / 4×2 / 4×4，配三步手动添加说明与「一键放进桌面」。
- 窄屏（360 dp）排版：生日数字框带「月 / 日 / 年」后缀，新增 `@media (max-width:380px)` 收紧留白。
- 2×2 小卡内容溢出修复：字号与行距重排，月份只显示「12 月 · 星期四」；4×2 同样去掉年份。

**English**

- The first screen was pushed under the status bar on a real device: Android 15+ enforces edge-to-edge and WebView's `setPadding` does not move content. The WebView now sits in a `FrameLayout` whose padding comes from the systemBars + displayCutout + ime insets (`MainActivity.applyInsetPadding`), recomputed after layout and on returning to the foreground.
- New `WidgetGuideActivity`: tapping a size opens a guide that renders the real 2×2 / 4×2 / 4×4 with the same RemoteViews, plus three manual steps and a “pin it for me” button.
- Narrow-screen (360 dp) layout: the birthday fields carry month / day / year suffixes, and a new `@media (max-width:380px)` tightens the spacing.
- Fixed the 2×2 content overflow: type size and line height adjusted, the month line reads “12 月 · 星期四” only; the 4×2 drops the year too.

## 2.1 · 2026-12-10

- 常驻提醒条：通知栏长期挂着「还有几件事 / 几件逾期」，静音；待办清空后换成 30 天内最近的生日 / 纪念日倒计时，都没有就撤掉。设置里可开关（默认开）。
- 加组件变傻瓜：入口提到设置页最上面「桌面」组，按钮改名 2×2 小卡 / 4×2 横条 / 4×4 大板；`previewLayout` 让系统弹窗显示真实内容缩略图。
- 修 WebView 里 `alert()` / `confirm()` 静默（没实现 `onJsAlert` / `onJsConfirm`），改为页面内 toast + 原生对话框，pin 失败也会给出提示。
- 常驻条在 `onCreate` / `onResume` 都会刷新（此前只在动作后刷新，冷启动会缺）。
- 小组件默认隐藏多余行，`<View>` 位置的可见性改挂到行容器上。

**English**

- Persistent reminder: the notification shade keeps “how many todos are left / how many are overdue”, silent. Once todos are cleared it switches to the nearest birthday or anniversary within 30 days, and disappears if there is none. Toggleable in Settings, on by default.
- Adding a widget got simple: the entry moved to the top “Desktop” group in Settings, the buttons are named 2×2 small / 4×2 wide / 4×4 board, and `previewLayout` makes the system dialog show a real thumbnail.
- Fixed silent `alert()` / `confirm()` in the WebView (no `onJsAlert` / `onJsConfirm` were implemented); they now become in-page toasts and native dialogs, including pin failures.
- The persistent notification refreshes in `onCreate` and `onResume` as well (it used to refresh only after an action, so a cold start missed it).
- Widgets hide redundant rows by default, and visibility moved from the `<View>` spacer to the row container.

## 2.0 · 2026-12-10

- 提醒模型重写：待办「提前量 + 到点 + 逾期后每 N 天一直提醒（上限 30 次，直到打勾）」；生日多档提前 + 当天；纪念日多档提前 + 当天 + 之后第 N 天。
- 设置页按「提醒 / 显示 / 数据」分组：通知总开关、待办到点、提前量单选、逾期间隔（1 / 2 / 3 / 7 天）、生日提前多选、纪念日提前与之后多选、每天几点（原生 TimePicker）。
- 纪念日：每年 / 仅一次 + 里程碑任意天数自定义；生日与纪念日去重。
- 桌面小组件 2×2 / 4×2 / 4×4：`CalendarWidget.kt` + 三套 layout，衬线数字 + 陶土线，深色自适应，桌面勾完成 / ＋ 快速记录，设置里一键 pin。
- 提醒流水：`Store.log`（保留 200 条）+ 应用内「提醒记录」页 + logcat 同步。
- 性能：数据版本号 `revision` + 排程快速跳过 + 提醒点 / 农历两级缓存 + 800 ms debounce；实测改一条待办界面 160 ms、重排 159 个闹钟 265 ms。
- 修首屏空白（页面未加载完时状态被丢弃）、设置页点击失效、小组件 `<View>` 不被 RemoteViews 支持、行容器可见性。
- 删除 DSH 插件（`index.js` / `client.js` / `cordis.patch.yml` / `native` / `locale`），macOS 数据目录迁出 `~/.dsh`。

**English**

- Reminder model rewritten: todos get lead time + due time + “keep reminding every N days while overdue, up to 30 times, until ticked”; birthdays get several lead steps plus the day itself; anniversaries get lead steps, the day itself and the Nth day after.
- Settings are grouped into Reminders / Display / Data: master notification switch, todo due time, lead-time radio, overdue interval (1 / 2 / 3 / 7 days), birthday lead multi-select, anniversary lead and after multi-select, and the daily hour (native TimePicker).
- Anniversaries: yearly or once-only, with milestones on any day; birthdays and anniversaries are de-duplicated.
- Desktop widgets 2×2 / 4×2 / 4×4: `CalendarWidget.kt` plus three layouts, serif numerals with clay rules, dark-mode aware, tick a todo or add one from the home screen, one-tap pin in Settings.
- Reminder log: `Store.log` (last 200 entries) with an in-app log page and logcat mirroring.
- Performance: data `revision` counter, fast-skip scheduling, two-level caches for reminder points and the lunar calendar, and 800 ms debounce; measured 160 ms from editing a todo to the updated UI and 265 ms to reschedule 159 alarms.
- Fixed the blank first screen (state dropped before the page finished loading), dead taps in Settings, RemoteViews rejecting `<View>` in widgets, and row visibility.
- Removed the DSH plugin (`index.js` / `client.js` / `cordis.patch.yml` / `native` / `locale`) and moved the macOS data directory out of `~/.dsh`.

## 1.0 · 2026-12-10

- 安卓版从零搭起：Kotlin 壳 + WebView 复用 `macos-src/standalone/ui.html`（唯一 UI 源）。
- 通知：精确闹钟排未来 60 天、三动作（完成 / 推迟 10 分钟 / 推迟 1 小时）、点通知定位高亮、开机补发。
- 提醒逻辑修两处：`catchUp` 不再把「提前量已过但事情没到」的提醒当漏发；`points()` 把这种情况夹到 `now + 10s`，避免永不响。
- 原生日期 / 时间选择器（安卓 WebView 的 `<input type=date>` 点开是空白，不可用）。
- 深色模式跟随系统，状态栏 / 导航栏同步。
- 设置页安卓化：无悬停项隐藏、数据位置文案、版本号。
- 全局 `[hidden] { display:none !important }`，修掉条件行藏不住的样式冲突。
- 模拟器（Pixel 6 / Android 14）验证：闹钟偏差 10~13 ms、通知 `actions=2`、点完成写回 `data.json` 并重排。

**English**

- The Android app was built from scratch: a Kotlin shell plus a WebView reusing `macos-src/standalone/ui.html` as the single UI source.
- Notifications: exact alarms for the next 60 days, three actions (complete / snooze 10 minutes / snooze 1 hour), tapping one highlights the matching row, and everything is re-armed after a reboot.
- Two reminder-logic fixes: `catchUp` no longer treats “lead time passed but the event has not arrived” as a missed reminder, and `points()` clamps that case to `now + 10s` so it can never stay silent forever.
- Native date and time pickers (Android WebView's `<input type=date>` opens blank and is unusable).
- Dark mode follows the system, including the status and navigation bars.
- Settings adapted to Android: hover-only rows hidden, data location text, version number.
- Global `[hidden] { display:none !important }` to stop conditional rows from showing when they should not.
- Verified in the emulator (Pixel 6, Android 14): alarm drift 10–13 ms, notifications carry `actions=2`, completing one writes back to `data.json` and reschedules.

## 路线 / Roadmap

- [x] 安卓版：全量 UI、通知、精确闹钟、开机补发 / Android app: full UI, notifications, exact alarms, reboot re-arm
- [x] 通知上的完成 / 推迟 / complete and snooze from the notification
- [x] 原生日期时间选择器（chip 触发系统 DatePicker / TimePicker）/ native date and time pickers driven by the chips
- [x] 深色模式（含状态栏、导航栏底色）/ dark mode including the bars
- [x] 设置页安卓适配（隐藏悬停项、数据文案、版本号）/ Android-specific Settings
- [x] 长期提醒（逾期每 N 天一直提醒，直到打勾）/ long-running reminders until ticked
- [x] 纪念日自由新增 + 任意天数里程碑 / anniversaries with milestones on any day
- [x] 桌面小组件 2×2 / 4×2 / 4×4 / home screen widgets
- [x] 浮窗卡片（总在最前 / 总在最后）+ 常驻通知上一键开关 / floating card with layering and a one-tap switch
- [x] 壁纸卡片（可选）/ wallpaper card (optional)
- [x] macOS 桌面卡片（NSPanel，小卡 / 宽卡）/ macOS desktop card
- [x] iOS 端（网页界面 + Swift 外壳，未签名 IPA）/ iOS app
- [ ] 接系统日历（EventKit / CalendarContract）双向同步 / two-way system calendar sync
- [ ] 重复规则补全（每天 / 工作日 / 每 N 周）/ more repeat rules
- [ ] 三端共用一份提醒引擎（现在各写一遍）/ one shared reminder engine instead of three
