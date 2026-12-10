# To-dos & birthdays

Local to-do list and birthday calendar with macOS notification reminders.

## Where it lives in DSH

**Settings → To-dos & birthdays** (设置 → 待办与生日提醒). Add a to-do with an optional date and time. Each row carries its exact date underneath and the gap on the right (overdue by 1 day, today, tomorrow, in 18 days), switching to a plain date past two months; rows are ordered by deadline inside every group, completed ones newest first. A done to-do stays in the completed list until you delete it. Add a birthday on either the solar or the Chinese lunar calendar, plus an optional birth year for the age. The **Anniversaries** tab takes one date and a set of **reminder nodes**: 30 / 60 / 100 / 520 / 1000 / 1314 days, plus **每年** for calendar anniversaries. A row shows the nearest node's countdown on the right and the elapsed days plus that node's name on the left, and each node fires one notification on its day. There is no separate single/yearly switch — 「每年」 is just the yearly node — and 365 days is not offered, because it lands on the same day as the 1-year mark (and drifts by a day across leap years).

## Desktop widget

The **Notifications** tab has **Open widget**. It opens a small standalone page in its own window: today's date with the lunar date, the open to-do list (check items off directly), the next birthdays, and a quick-add field. It uses the same local data and refreshes every 30 seconds. The gear next to the date opens **display settings**: what each birthday shows on the right (days left, days elapsed, the date itself, or date plus both counters), whether hovering a row pops a detail card (lunar date, last and next occurrence, age, elapsed days), and whether the to-do and anniversary sections are shown at all. Anniversaries always count up from their original date ("已过 N 天") next to the countdown, and repeating ones also show the year count. To-dos are grouped into overdue, today, later, and undated; the **⋯** button snoozes one by an hour, a day, or a week; **编** edits a to-do, birthday, or anniversary in place: the row switches to **取消**, the section form fills in and its button turns into **保存**, A to-do can repeat weekly or monthly and rolls forward when completed, **搜** filters every list, and the add field understands phrasing like "明天 9 点 交周报". Deleting asks for confirmation, and **清除已完成** removes every ticked to-do at once. Keep the window beside your work, or in Safari use **File → Add to Dock** to keep it as a web app. The page is also reachable directly at `/todo-birthday-reminders/widget` on the DSH origin.

## Menu bar app

**Settings → Notifications → Menu bar app → Install / update** compiles and launches a tiny native helper from the bundled Swift source. It puts a calendar icon in the menu bar, lists open to-dos (click one to complete it), the next birthdays, and anniversary counters (each showing both the countdown and how many days have passed). Hovering any row shows a detail card with the exact deadline and overdue days, the solar and lunar date with age and elapsed days, or the anniversary's start date and next occurrence, and can open an always-on-top floating window with the same widget. Its **登录时启动（菜单栏 + DSH）** menu item registers LaunchAgents so the icon and DSH both return after login. Quit it from its own menu; the helper reads and writes the same data file as DSH, so reminders and toggles work even when DSH is not running.

The helper is a local, ad-hoc-signed build under `~/Applications/TodoBirthday.app`; sources live in `standalone/` and can be rebuilt with `bash standalone/build.sh`. The old `native/build.sh` remains as a compatibility wrapper so an older install path cannot downgrade the app. Its Dock/Finder icon is `standalone/AppIcon.icns` and the plugin entry in the DSH app list uses `icon.svg`, drawn from the same palette (a cream calendar card with a terracotta header), and the menu bar glyph is drawn in code as a template image so it follows the menu bar tint.

## Data

Entries are stored as JSON in your DSH home:

```
~/.dsh/todo-birthday-reminders/data.json
```

Nothing is uploaded. The first write of each day also drops a copy in `backups/` (14 kept), and the floating panel can export or import JSON (it backs up before importing). The DSH plugin and the menu-bar app both write this file; each checks its size and modification time before writing, so an edit made in one place is not overwritten by a stale copy in the other. Deleting the file resets the plugin to an empty list; an unreadable file is kept beside the new one and the panel shows a notice.

## Reminders

A Host timer looks for due items every 30 seconds and runs `osascript -e 'display notification …'`. The menu-bar app asks for notification permission on first launch; once granted, banners carry its own name and clicking one opens the floating panel on that entry. Without permission it falls back to **Script Editor** banners, which cannot open the panel. DSH must be running; reminders missed within the last 24 hours are delivered once when it starts. Reopening a completed to-do earns a fresh reminder for the same due value. Lunar birthdays are converted with the platform ICU Chinese calendar, no table is bundled; leap months are supported and fall back to the regular month only in years without that leap month.

The panel and the Host service talk over a loopback-only route (`/todo-birthday-reminders/api`) with no cross-origin grant. If the page was opened through `file://`, the panel cannot reach it and says so; use the DSH app window instead.

## Agent tools

- `reminders_list` with `includeDone`
- `reminders_add` with `kind` (`todo` / `birthday`), `title`, and `due` or `calendar` + `month` + `day` + `year`
- `reminders_complete` with `id` and `done`
- `reminders_remove` with `kind` and `id`

They call the same operations as the panel, so both views agree.

## Limitations

- Notification banners are written in Chinese only; the panel itself follows the DSH language.
- The menu bar helper is compiled locally and ad-hoc signed; if Gatekeeper blocks it, run `~/Applications/TodoBirthday.app/Contents/MacOS/TodoBirthday` once from Terminal.
- Reminders need the DSH process running.
- The widget is a normal browser window; the browser cannot force it always-on-top. Use a small window or Safari's Add to Dock.
- Lunar leap months are matched to the regular month of the same number.
- The data file is a single JSON document, not a synced calendar; there is no iCloud or Apple Calendar integration.

---

# 待办与生日提醒

在这台 Mac 上保存私人的待办清单和生日日历，到点用 macOS 系统通知提醒。

## 在哪里打开

**设置 → 待办与生日提醒**。待办可以只填日期，也可以再选具体时间。每条标题下面写具体日期（12 月 22 日 09:00），右侧写还差多久（逾期 1 天 / 今天 / 明天 / 后天 / 18 天后），超过两个月换成日期。分组内按到期时间排序，已完成的按完成时间倒序；勾选完成后条目会留在「已完成」里，只有手动删除才会消失。生日可以选公历或农历（农历可勾「闰月」），再填月、日，年份可选，只用于显示年龄。「纪念日」页签只需要一个日期，其余都是「提醒节点」：表单下面一排 30 / 60 / 100 / 520 / 1000 / 1314 天，外加一个「每年」，都可以多选。列表右侧只显示最近那个节点的倒计时，左侧写已过多少天和那个节点的名字；节点当天单独提醒一次。不再有「单次 / 每年」下拉——「每年」就是按年的那个节点，而 365 天也不再单独列，因为它和 1 周年是同一天（跨闰年还会差一天），勾「每年」就够了。「通知设置」里可以开关通知、调整待办提前量、全天事项的默认提醒时间和生日提前天数，也可以发送测试通知。没完成的待办逾期后，每天会在那个时间汇总提醒一次（例如「交周报（逾期 2 天）、买牛奶（逾期 1 天）」），勾掉或延后就从里面消失；不想要可以在悬浮窗设置里关掉「逾期每天提醒」。桌面组件和悬浮窗还提供导出/导入 JSON、本周完成与新增统计。

## 菜单栏应用

「通知设置 → 菜单栏应用 → 安装 / 更新」会编译并启动一个很小的原生菜单栏程序（源码在 `standalone/`，装到 `~/Applications/TodoBirthday.app`）。菜单栏是一个描边日历小图标（随系统深浅色自动变色），点开可以看到未完成待办（点一下即完成）、近期生日和纪念日计数（同时显示还有多少天和已经过了多少天）；鼠标停在任意一条上会弹出细节（待办的确切截止时间和逾期天数、生日的公历农历和年龄、纪念日的起始日期和下次日期）。生日和纪念日点开会打开悬浮窗，并能打开置顶悬浮窗。菜单里的「登录时启动（菜单栏 + DSH）」会注册两个 LaunchAgent，重启登录后菜单栏图标和 DSH 都会自动启动；退出用菜单里的「退出菜单栏图标」。这个程序和 DSH 读写同一份数据文件，所以即使 DSH 没在运行，提醒和勾选也能工作。

## 桌面组件

「通知设置 → 打开桌面组件」会在独立窗口里打开一个小页面：今天日期和农历、待办清单（可以直接勾选完成）、最近三个生日，还有快速添加输入框。它读的是同一份本地数据，每 30 秒刷新。日期右边的齿轮是**显示设置**：可以选生日右侧显示「还有多少天 / 已经过了多少天 / 哪一天 / 日期加两个天数」，可以开关「鼠标悬停显示细节」（农历、上次和下次、年龄、已过天数），也可以隐藏待办或纪念日整块。纪念日固定显示「已过 N 天」，每年重复的还会带上周年数。待办按「逾期 / 今天 / 以后 / 没日期」分组，逾期标红；每条右侧的「⋯」能一键延后（1 小时后 / 明天 / 下周），「编」可以直接改已提交的内容：该行按钮变成「取消」，上面表单自动填入原值、按钮变成「保存」；待办可以设成每周或每月重复，勾完会自动生成下一次；顶部「搜」按关键字过滤全部条目；输入框支持「明天 9 点 交周报」「周五下午 3 点 开会」这种说法，日期时间会自动填好。删除会先弹确认框，勾完的待办底部会出现「清除已完成」。可以一直摆在桌面旁边，也可以在 Safari 里用「文件 → 添加到程序坞」当成网页 App。也可以直接访问 DSH 地址下的 `/todo-birthday-reminders/widget`。

## 数据

数据以 JSON 存放在：

```
~/.dsh/todo-birthday-reminders/data.json
```

不会上传。每天第一次写入时会在同目录的 `backups/` 里留一份当天副本，保留最近 14 份；也可以在悬浮窗里手动导出/导入 JSON（导入前会自动备份）。DSH 插件和菜单栏应用都会写这份文件；写之前双方都会比一下文件的大小和修改时间，所以一边刚改的内容不会被另一边的旧副本盖掉。删除该文件即可清空列表；文件损坏时会保留原文件并在面板里提示。

## 提醒

Host 每 30 秒检查一次到期事项，并用 `osascript -e 'display notification …'` 弹出系统通知。新版菜单栏应用会先请求系统通知权限，允许后通知以「TodoBirthday」名义弹出，点一下就能打开悬浮窗并高亮对应条目；没有授权时退回「脚本编辑器」的通知（那种通知点了不会跳转）。DSH 需要保持运行；关闭期间 24 小时内错过的提醒会在启动后补发一次。已完成的待办重新打开后，同一个截止时间会重新提醒。农历生日用系统 ICU 中国历换算，不内置年份表；支持闰月，遇到没有该闰月的年份才回退到同名平月。

面板和 Host 之间只通过本机回环地址上的 `todo-birthday-reminders/api` 通信，不开放跨域访问。如果页面是用 `file://` 打开的，面板会提示无法连接，请使用 DSH 应用窗口。

## 助手工具

- `reminders_list`（`includeDone`）
- `reminders_add`（`kind` 为 `todo` / `birthday`，以及 `title`、`due` 或 `calendar` + `month` + `day` + `year`）
- `reminders_complete`（`id`、`done`）
- `reminders_remove`（`kind`、`id`）

工具和面板走同一套操作，两边保持一致。

## 限制

- 通知文案目前只有中文；面板文案跟随 DSH 语言。
- 菜单栏程序是本机编译的 ad-hoc 签名版本；若被 Gatekeeper 拦截，可在终端运行一次 `~/Applications/TodoBirthday.app/Contents/MacOS/TodoBirthday`。
- 提醒依赖 DSH 进程运行。
- 桌面组件是普通浏览器窗口，浏览器不允许强制置顶；建议开小窗口或用 Safari 添加到程序坞。
- 农历闰月已支持；只有当年没有该闰月时才按同名平月处理。
- 数据是本地 JSON，不同步 iCloud，也不写入 macOS 日历。
