**[▶ 打开菜鱼日历小助手全屏导览 · 27 项功能](https://cykx-ok.github.io/?tour=calendar_helper#lab)**　无需安装，点击菜单即可切换画面。

[![菜鱼日历小助手功能预览，点击进入全屏导览](screenshots/github-tour.jpg)](https://cykx-ok.github.io/?tour=calendar_helper#lab)

<div align="center">

<img src="screenshots/app-icon.png" width="112" alt="菜鱼日历小助手 macOS 图标">

# 菜鱼日历小助手

**macOS 原生菜单栏日历 · Android 桌面小组件 · iPhone 应用**

**先记住生日与纪念日**：公历、农历生日倒数提醒；相遇、周年与自定义里程碑持续计时。<br>
再把待办放在 macOS 菜单栏与桌面卡片上。数据保存在本机，无需账号。

[![版本](https://img.shields.io/github/v/release/cykx-ok/calendar_helper?label=version&color=168078)](https://github.com/cykx-ok/calendar_helper/releases)
[![平台](https://img.shields.io/badge/macOS%20%C2%B7%20Android%20%C2%B7%20iOS-10334c)](#下载)
[![芯片](https://img.shields.io/badge/macOS-Apple%20%E8%8A%AF%E7%89%87%20%28M1%20%E5%8F%8A%E4%BB%A5%E5%90%8E%29-5b5bd6)](#下载)
[![许可](https://img.shields.io/github/license/cykx-ok/calendar_helper?color=168078)](LICENSE)

[下载](#下载) · [功能](#功能) · [截图](#截图) · [从源码构建](#从源码构建) · [隐私与数据](#隐私与数据) · [English](#english)

</div>

> v3.16.0 桌面卡片改为**单击先看轻预览、双击再打开**：点某一行、日期或空白处会弹出贴近卡片的小浮层（不抢焦点、约 5 秒自动收起），先看具体日期、星期、农历、倒数和重复方式；双击才打开面板并定位。待办圆圈、+、换月、翻页仍是单击立即生效。浮层贴合卡片主题配色并遵循「减少动态效果」。

## 下载

[macOS v3.16.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.16.0/calendar-helper-macos-v3.16.0.dmg) · [Android v3.5.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.5.0/calendar-helper-android-v3.5.0.apk) · [iOS v3.4.0（需自签）](https://github.com/cykx-ok/calendar_helper/releases/download/v3.4.0/calendar-helper-ios-v3.4.0.ipa)

| 平台 | 下载 | 系统要求 |
|---|---|---|
| macOS | [DMG · v3.16.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.16.0/calendar-helper-macos-v3.16.0.dmg) | macOS 13+ · Apple 芯片（M1 及以后） |
| Android | [APK · v3.5.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.5.0/calendar-helper-android-v3.5.0.apk) | Android 8.0+ |
| iOS | [IPA · v3.4.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.4.0/calendar-helper-ios-v3.4.0.ipa) | iOS 17+ |

macOS 请先退出旧版，再拖进「应用程序」；Android 保留兼容原签名的安装包；iOS 未签名，需 AltStore / Sideloadly 自签。

首次使用请允许通知。Android 还需检查准时提醒权限；部分设备会限制后台运行。Mac 版依赖菜单栏进程发送提醒，退出应用后不会提醒。iOS 版把未来 45 天的提醒提前排进系统通知队列。

[全部版本](../../releases) · [更新记录](docs/CHANGELOG.md) · [v2.5 界面说明](https://github.com/cykx-ok/calendar_helper/blob/v2.5/README.md)

## 功能

### 一眼看清今天

点月份展开整月，点某一天只看当天待办。新建时会带入选中的日期，再点一次就回到全部待办。顶栏的太阳和月亮可以切换外观；系统开启「减少动态效果」时，鱼、星光和水纹会静止。

| 深海 · 今日安排 | 晴海 · 整月概览 |
|:---:|:---:|
| ![深海周历、待办和生日倒计时](screenshots/mac-ocean.png) | ![晴海月历，不同颜色标记待办、生日和纪念日](screenshots/mac-month.png) |

- **待办**：支持单次、每周、每月。没做完的事可以按间隔继续提醒，逾期事项单独列出。
- **生日**：可按公历或农历录入，查看下一次生日和剩余天数。农历换算使用系统中国历。
- **纪念日**：记周年，也记第 100 天、第 520 天，或自己指定的里程碑。

### 桌面组件

**macOS v3.16.0**：桌面卡片改为**单击先看轻预览、双击再打开**。点任意一行、月历某一格或卡片空白处，会在卡片旁弹出与主题配色一致的小浮层，不抢焦点、约 5 秒自动收起：待办/生日/纪念日先给出具体日期、星期、倒数与重复说明；月历日期显示农历、当天全部安排（最多 4 条，更多显示「还有 N 项」）；空白处给出当日待办/生日/纪念日计数、农历与最近三条，月历标题给出本月「N 天有安排 · 共 M 项」与前 3 天；大数字卡显示当前节点日期与倒数。再点一次收起，点另一张卡切换，右键菜单或刷新自动收起；双击打开面板并定位该条记录或日期。待办圆圈、+、换月、翻页、大数字「换一个」仍单击立即生效；按住 `⌥` 点月历日期保持快速添加。开启隐私模式时浮层只显示日期与农历；系统开启「减少动态效果」时不做滑入动画。交互参考了 Itsycal 的详情 popover、WallCal 的点击小面板和 seam 的悬浮预览，把「看一点」与「进页面」拆成两级。

![宽卡单击生日行先看轻预览，再点空白处看今日速览；双击才打开面板](screenshots/mac-peek.gif)

| 宽卡 · 生日轻预览 | 月历 · 日期轻预览 |
|:---:|:---:|
| <img src="screenshots/mac-peek-birthday.png" width="360" alt="宽卡单击妈妈 58 岁后显示 12 月 20 日周日 3 天后"> | <img src="screenshots/mac-peek-date.png" width="330" alt="月历单击 12 月 20 日显示农历十一月十二与当天安排"> |

**macOS v3.15.0**：点「换一个」切换大数字节点时，数字、标题与日期以 0.26 秒缓动淡入上移；系统开启「减少动态效果」时直接切换。「设置 → 数据 → 关于」现在读取应用包里的真实版本号，不再写死旧版本。

**macOS v3.14.0**：新增 300 × 300「大数字」桌面卡片，只放大最近一个生日、纪念日或待办，直接写出具体日期、星期和剩余天数；底部「换一个」循环切换节点，右键可以指定节点、把它固定在最上面，或选一张照片做满版背景（自动压暗保证白字清晰）。列表卡点击任意一行会打开面板并定位、高亮那条记录；点待办圆圈先打勾并划掉标题，再写回数据。模板库同步加入「大数字倒计时」「生日大数字」，共 14 款方案，可按「大数字」筛选。

| 大数字卡 · 纯色 | 大数字卡 · 照片背景 |
|:---:|:---:|
| <img src="screenshots/mac-big-card.png" width="300" alt="大数字卡显示生日 3 天后，带 12 月 20 日与周日"> | <img src="screenshots/mac-big-card-photo.png" width="300" alt="大数字卡使用照片背景，白色大数字与日期"> |

**macOS v3.13.0**：菜单栏「快速添加待办」可选精确截止时刻；默认仍为全天日期。「添加并继续」连续录入时保留日期、时间与重复设置。月历卡支持触控板横向轻扫切换月份，箭头和「今」按钮仍可用。**设置 → 卡片**原位展开 12 款真实桌面预览，直接添加；按本地日程类型生成推荐，并按内容或布局筛选。`⌘F` 在工作台任意位置快速打开模板搜索，`Esc` 先清筛选、再返回。推荐只读取类别计数，不读取日程标题。「我的组件」支持按名称/布局搜索和按显示状态筛选；选中组件后可改名、换布局、调整内容与外观，预览后保存，也可复制、隐藏、快速摆放或移除；移除不会删除日程。

![1440 × 900 月历轻扫演示：真实 AppKit 月历卡在 2026 年 12 月和 2027 年 1 月间平滑切换](screenshots/mac-month-swipe.gif)

<sub>真实原生卡片渲染 · 示例日历数据 · GIF 1440 × 900</sub>

![组件工作台：选中一张组件，改名和换色后单独保存](screenshots/mac-workspace-edit.gif)

点击「探索模板」，按用途搜索，或按推荐、待办、生日、纪念日、小卡、宽卡、大数字、月历筛选。可在工作台任意位置按 `⌘F` 快速搜索；Esc 先清除筛选，再收起模板。推荐只参考本地日程类别和待办是否逾期，不读取标题。图片直接展示你的本机日程，沿用隐私设置。点「添加到桌面」不跳转，不覆盖下方的编辑草稿。14 款方案覆盖随身日程、任务清单、逾期清单、生日与周年、家庭总览、宽屏待办、多类型月历和大数字倒计时，可继续自定义。

![模板库：14 款可筛选方案，原生预览并原位添加](screenshots/mac-workspace-templates.gif)

<sub>虚构日程演示 · 按类型推荐 · 快速添加 · 搜索与显示状态过滤</sub>

新增自然日期快捷输入，支持周末、几天后和下个月日期；预览解析结果后再保存。

![自然日期输入：选择快捷示例并预览待办时间](screenshots/mac-natural-entry.gif)

[观看深海与晴海的新版主窗口](screenshots/mac-workspace-appearance.gif) · 新版演示均为 1440 × 900，使用虚构日程。

| macOS · 小卡 | macOS · 宽卡 | macOS · 月历 |
|:---:|:---:|:---:|
| <img src="screenshots/mac-widget-small.png" width="152" alt="新版小卡：农历、示例待办和翻页"> | <img src="screenshots/mac-widget-wide.png" width="280" alt="新版宽卡：日期、待办和完成按钮"> | <img src="screenshots/mac-widget-month.png" width="232" alt="新版月历：翻月、回到本月和日期标记"> |

**macOS v3.5.0**：小卡每页三项，翻到末页不重复；宽卡可直接勾选待办。月历显示每日农历和日程标记，点击日期查看，按住 `Option` 点击为当天添加待办。

<p align="center"><img src="screenshots/mac-promo-tasks.gif" width="850" alt="桌面演示：小卡依次翻到第二页和末页，在宽卡点圆圈完成待办"></p>

<p align="center"><img src="screenshots/mac-promo-month.gif" width="850" alt="月历演示：公历与农历同屏，点击箭头翻月，点今回到本月"></p>

**Android**：公开版 3.5.0 新增 4×4「大数字」小组件，点「换一个」循环切换节点，同时包含双向翻页、月历选日和无私人日程的添加预览；下方截图展示现有桌面小组件。

<p align="center"><img src="screenshots/android-cards-cycle.gif" width="300" alt="同一个组件在汇总、待办、生日、纪念日之间切换"></p>

**一张卡只讲一件事**。每个组件自己挑内容，桌面上可以同时摆几张，各看各的：

| 汇总 | 待办 | 生日 | 纪念日 |
|:---:|:---:|:---:|:---:|
| <img src="screenshots/android-cards-all.png" width="176" alt="汇总卡：生日、纪念日、待办混排，今天排最上面"> | <img src="screenshots/android-cards-todo.png" width="176" alt="待办卡：只有清单，逾期那行标红"> | <img src="screenshots/android-cards-birthday.png" width="176" alt="生日卡：姓名、岁数、剩余天数"> | <img src="screenshots/android-cards-event.png" width="176" alt="纪念日卡：已经多少天、还有多少天"> |

- **汇总 / 待办 / 生日 / 纪念日**　四张整卡可以直接加，不用先选内容；加完右键「显示内容」还能改。
- **一行三列**　左边标记、中间标题、右边**具体日期 + 还有几天**（「12/22 / 7 天后」「12/14 / 逾期 1 天」），跨年日期自动写成「2027/5/5」。
- **不再折成「还有 N 个」**　一页放不下就在底部翻页：`1–3 / 7 · 点这翻下一页`，翻到最后一页再点回到第一页，每一条都看得到。
- **小卡**只有两行，日期和天数合成一行（`12/15 · 今天`），不挤掉标题。

尺寸卡在添加时先翻页挑内容——每页都是真卡片预览，左右滑或点两侧箭头，挑好再摆上桌面；加完长按组件可以重新配置。四张整卡不用挑，直接加就是对的。

| 第一页 | 点底部翻到第二页 |
|:---:|:---:|
| <img src="screenshots/android-cards-all.png" width="300" alt="横条第一页：三条内容，底部写 1–3 / 5 点这翻下一页"> | <img src="screenshots/android-cards-page2.png" width="300" alt="横条第二页：剩下两条待办，底部写 4–5 / 5 点这回到第一页"> |

组件列表里现在有九张：四张内容整卡，加小卡 2×2、横条 4×2、概览 4×4、月历 4×4 和大数字 4×4 五种尺寸。月历把待办、生日、纪念日画成三种颜色的小点，一眼看出这个月哪天有事；大数字卡只放大最近一个节点，带具体日期和倒数。

| 概览 4×4 | 月历 4×4 |
|:---:|:---:|
| <img src="screenshots/android-cards-all.png" width="240" alt="概览卡：日期、标签、五行内容、底部统计"> | <img src="screenshots/android-cards-month.png" width="240" alt="月历卡：整月格子，三种颜色的小点"> |

组件和应用可以用不同颜色；纯色、通透、磨砂三种材质可选，Android 通过透明度模拟玻璃效果。打开 **设置 → 桌面组件** 可以先看预览再摆上桌面。

| macOS · 组件预览 | Android · 晴海首页 |
|:---:|:---:|
| <img src="screenshots/mac-studio.png" width="432" alt="月历组件预览、七种配色、材质和隐私模式"> | <img src="screenshots/android-day.png" width="312" alt="安卓窄屏周历、快速新增待办和生日表单"> |

<sub>卡片截图来自真实运行的 Android 端，数据是演示数据；macOS 卡片由 AppKit 原生绘制。</sub>

**macOS**　按住卡片拖动，松手时靠近屏幕边缘会吸附，按住 `Option` 松开可跳过。右键 →「显示内容」里**逐项勾选**要显示的东西：待办、生日、纪念日都勾上就是一张看全部的汇总卡，只勾一项就是只讲一件事的专用卡；勾选随时改，同一张卡还能直接「只看待办 / 只看生日 / 只看纪念日」。「新增组件」可以再放一张待办卡、生日卡、纪念日卡或月历卡，各自挑内容和配色。

宽卡一行一件事：左边标记、中间标题、右边**具体日期 + 还有多少天**，逾期的待办标红；条目超过卡片高度就用滚轮（触控板两指）往下翻，右下角会写「1–5 / 6　滚动查看」；右键「显示行数」可以一次摆 5 到 8 行，卡片跟着变高。右键某一条可以把它**固定**在最上面，左边多一道竖线，取消同样在右键里。卡片由 AppKit 绘制，不在 WidgetKit 组件库中。

**Android**　可选小卡、宽卡、大卡、大数字和月历。大数字卡只显示最近一个节点，点「换一个」循环切换。轻点组件上的小鱼或 `◐` 单独切换配色，循环后恢复全局设置。部分桌面不支持第三方组件，可改用浮窗或壁纸卡片。浮窗需要悬浮权限，「总在最后」还需要使用情况访问权限。

**共享屏幕时**　开启隐私模式，隐藏组件里的姓名、标题和日程标记。这个开关不隐藏主界面和系统通知。也可以单独关闭农历、待办、生日或纪念日。

### iPhone 端

| 首页 | 日期滚轮 |
|:---:|:---:|
| <img src="screenshots/ios-home.png" width="300" alt="iPhone 首页：深海主题的周历、待办分组和生日表单"> | <img src="screenshots/ios-picker.png" width="300" alt="iPhone 底部日期滚轮，深色底、薄荷绿「完成」按钮"> |

iPhone 版和 Android 一样是「网页界面 + 原生外壳」，界面文件与 macOS 共用一份，所以三端的观感、文案和交互顺序一致。原生这一侧负责数据、提醒、日期时间滚轮和 JSON 导入导出。

- **提醒**：iOS 不允许常驻后台轮询，数据一变就把未来 45 天该响的时刻排进系统通知；逾期每日汇总排成重复通知。
- **日期**：点「日期」「时间」弹出系统滚轮，确认后直接填进待办。
- **数据**：存在沙盒 `Documents/data/data.json`，「文件」App 里能看到；也可以在设置里导出、导入。
- **暂缺**：首版没有主屏组件和灵动岛活动，设置里的「桌面组件」整组已隐藏，不会留下点不动的开关。

## 截图

### 生日、纪念日与待办，抬眼就看见

<img src="screenshots/mac-promo-menubar.gif" width="850" alt="macOS 菜单栏日历演示：3 个待办含 1 个逾期、2 个生日和 3 个纪念日">

<sub>macOS 原生菜单栏 · 3 项待办（含 1 项逾期）· 2 个生日 · 3 个纪念日 · 虚构示例数据</sub>

### 桌面卡片与月历，也一起看

小卡聚焦眼前，宽卡直接勾选，月历浏览农历和日程标记；不用在窗口间来回切换。

<img src="screenshots/mac-promo-overview.gif" width="850" alt="菜鱼日历 macOS：小卡显示三条日程，月历显示每日农历与日程标记">

<sub>macOS v3.5.0 · 原生桌面卡片 · 示例日程</sub>

### 从周历到月历，从深海到晴海

<img src="screenshots/caiyu.gif" width="540" alt="深海主题下小鱼轻游、星光闪烁，展开月历后切换至晴海，再返回周历">

<sub>深海 → 展开月历 → 晴海 → 返回周历　·　<a href="screenshots/mac-ocean.png">查看静态图</a></sub>

## 从源码构建

Mac 需要 Xcode 命令行工具，Android 需要 JDK 17 和 Android SDK 35，iOS 需要 Xcode 16 以上。按目标平台选择命令。Mac 上请先退出旧版，避免两个进程同时写入日程。

```bash
# macOS（默认装到 ~/Applications/菜鱼日历小助手.app）
bash macos-src/standalone/build.sh
open ~/Applications/菜鱼日历小助手.app --args --open-window

# macOS 安装包
bash macos-src/make-dmg.sh

# Android
bash android/build.sh

# iOS（模拟器 / 未签名 IPA）
bash ios/build.sh --sim
bash ios/build.sh
```

三端共享 `macos-src/standalone/` 下的 `ui.html`、`ocean.css` 和 `Fish.svg`。Android 构建脚本会把它们同步进 assets，iOS 工程直接引用同一份文件。原生部分分别是 Swift、Kotlin、Swift。

[构建与签名](BUILD.md) · [Mac 快捷键与组件操作](macos-src/README.md) · [iOS 端说明](ios/README.md) · [MIT 许可](LICENSE)

## 隐私与数据

日程保存在设备上，不会自动跨设备同步。换机前在设置中导出 JSON，在另一台设备上导入；备份含有日程明文，请妥善保管。

| 平台 | 数据位置 |
|---|---|
| macOS | `~/Library/Application Support/日历小帮手/data.json`，更名后仍沿用旧目录 |
| Android | 应用私有目录 `files/data/data.json`，卸载前请先导出 |
| iOS | 沙盒 `Documents/data/data.json`，可在「文件」App 中拷贝 |

[生日和纪念日，就该抬眼看见：菜鱼日历小助手](https://cykx-ok.github.io/posts/13/) · [博客项目页](https://cykx-ok.github.io/#project-calendar_helper)

---

## English

**Remember birthdays and anniversaries first.** Track solar and lunar birthday countdowns, yearly milestones and custom day counts; keep todos one glance away in the macOS menu bar and desktop cards. Data stays on-device — no account or cloud sync. Also available as Android home screen widgets and an iPhone app.

[![版本](https://img.shields.io/github/v/release/cykx-ok/calendar_helper?label=version&color=168078)](https://github.com/cykx-ok/calendar_helper/releases)
[![平台](https://img.shields.io/badge/macOS%20%C2%B7%20Android%20%C2%B7%20iOS-10334c)](#downloads)
[![芯片](https://img.shields.io/badge/macOS-Apple%20%E8%8A%AF%E7%89%87%20%28M1%20%E5%8F%8A%E4%BB%A5%E5%90%8E%29-5b5bd6)](#downloads)
[![许可](https://img.shields.io/github/license/cykx-ok/calendar_helper?color=168078)](LICENSE)

[Download](#downloads) · [Features](#features) · [Screenshots](#screenshots) · [Build from source](#build-from-source) · [Privacy and data](#privacy-and-data)

> v3.16.0 changes desktop cards to **single-click preview, double-click open**: clicking a row, date or empty area shows a lightweight popover next to the card (non-activating, auto-dismisses after ~5 s) with the exact date, weekday, lunar day, countdown and recurrence; double-click opens the panel on that item. Todo circles, +, month arrows and paging still act immediately on a single click. The popover matches the card palette and respects Reduce Motion.

### Downloads

[macOS v3.16.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.16.0/calendar-helper-macos-v3.16.0.dmg) · [Android v3.5.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.5.0/calendar-helper-android-v3.5.0.apk) · [iOS v3.4.0 (self-signing required)](https://github.com/cykx-ok/calendar_helper/releases/download/v3.4.0/calendar-helper-ios-v3.4.0.ipa)

| Platform | Download | Requirements |
|---|---|---|
| macOS | [DMG · v3.16.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.16.0/calendar-helper-macos-v3.16.0.dmg) | macOS 13+ · Apple Silicon (M1 or later) |
| Android | [APK · v3.5.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.5.0/calendar-helper-android-v3.5.0.apk) | Android 8.0+ |
| iOS | [IPA · v3.4.0](https://github.com/cykx-ok/calendar_helper/releases/download/v3.4.0/calendar-helper-ios-v3.4.0.ipa) | iOS 17+ |

Quit the old Mac app, then drag it into Applications; Android keeps the last APK compatible with the previous signature; iOS is unsigned — sign it with AltStore / Sideloadly.

Allow notifications on first launch. Android also needs exact-alarm permission, and some devices limit background work. The Mac build reminds you only while the menu bar app runs. The iOS build queues the next 45 days of reminders into the system notification centre.

[All releases](../../releases) · [Changelog](docs/CHANGELOG.md) · [v2.5 interface notes](https://github.com/cykx-ok/calendar_helper/blob/v2.5/README.md)

### Features

#### Today at a glance

Click the month title to expand the whole month; click a day to filter. A new task inherits the selected day, and clicking the title again returns to everything. The sun and moon in the header switch appearance; with Reduce Motion enabled, the fish, stars and waves hold still.

| Deep sea · today | Daylight · month |
|:---:|:---:|
| ![Week view with tasks and birthday countdown](screenshots/mac-ocean.png) | ![Month view with colour-coded tasks, birthdays and anniversaries](screenshots/mac-month.png) |

- **Todos** — one-off, weekly or monthly. Unfinished work can remind you again after an interval, and overdue items get their own group.
- **Birthdays** — enter a solar or lunar date and see the next birthday with the days left. Lunar conversion uses the system Chinese calendar.
- **Anniversaries** — yearly dates, plus day 100, day 520 or your own milestones.

#### Desktop widgets

**macOS v3.16.0:** Desktop cards now use **single-click preview, double-click open**. Click a row, a month-calendar cell or an empty area and a small popover in the card's theme palette appears beside it — non-activating, auto-dismissing after ~5 s. Todos, birthdays and anniversaries preview the exact date, weekday, countdown and recurrence; a calendar date shows the lunar day and all items that day (up to four, then “还有 N 项”); an empty area summarises today's todo/birthday/anniversary counts, lunar date and top three items; the month header shows “N days with plans · M items” plus the first three days; the Big Number card previews the current node. Click again to dismiss, click another card to switch; right-click or refresh closes it. Double-click opens the panel on that record or date. Todo circles, +, month arrows, paging and “换一个” still act immediately on one click; `⌥`-clicking a date still quick-adds. Privacy mode keeps only the date and lunar day in previews, and Reduce Motion skips the slide animation. The two-level interaction draws on Itsycal's detail popover, WallCal's small click panel and seam's hover preview, separating “a glance” from “open”.

![Wide card single-click birthday preview, then today's summary; double-click opens the panel](screenshots/mac-peek.gif)

| Wide card · birthday preview | Month calendar · date preview |
|:---:|:---:|
| <img src="screenshots/mac-peek-birthday.png" width="360" alt="Wide card previewing Mum's 58th birthday on 20 December, in 3 days"> | <img src="screenshots/mac-peek-date.png" width="330" alt="Month calendar previewing 20 December with lunar day and the day's items"> |

**macOS v3.15.0:** When you cycle Big Number nodes, the number, title and date fade and rise in over 0.26 s; with Reduce Motion enabled the swap is instant. Settings → Data → About now reads the real bundle version instead of a hard-coded old number.

**macOS v3.14.0:** A new 300 × 300 “Big Number” desktop card enlarges the nearest birthday, anniversary or todo with its full date, weekday and countdown. Tap “换一个” to cycle nodes; right-click to choose or pin a node, or pick a photo as a full-bleed background with a legibility gradient. Clicking any list row opens the panel on that exact item; completing a todo shows a check-and-strike transition before saving. Two new Big Number templates bring the gallery to 14, filterable by “大数字”.

| Big Number · solid | Big Number · photo background |
|:---:|:---:|
| <img src="screenshots/mac-big-card.png" width="300" alt="Big Number card showing a birthday in 3 days with date and weekday"> | <img src="screenshots/mac-big-card-photo.png" width="300" alt="Big Number card over a photo background with white text"> |

**macOS v3.13.0:** Menu-bar Quick Add supports an optional due time to the minute; by default, due dates remain all-day. “Add and Continue” retains date, time and recurrence between tasks. Swipe horizontally on a trackpad to change months on the month card; arrows and the Today button remain available. In Settings → Cards, expand twelve native previews with your own schedule and add in place without losing edits. Filter by content or card layout. Press `⌘F` anywhere in the workspace to open template search; press Esc to clear filters, then again to collapse previews. Edit any existing card with a native preview; duplicate, hide, reposition, or remove it without changing calendar data.

![1440 × 900 month-card swipe demo rendered with the native AppKit calendar card](screenshots/mac-month-swipe.gif)

[Natural task-entry demo](screenshots/mac-natural-entry.gif) shows the one-tap examples and parsed date preview.

| macOS · Small | macOS · Wide | macOS · Month |
|:---:|:---:|:---:|
| <img src="screenshots/mac-widget-small.png" width="152" alt="Small card with lunar date, sample tasks and pagination"> | <img src="screenshots/mac-widget-wide.png" width="280" alt="Wide card with date and checkable tasks"> | <img src="screenshots/mac-widget-month.png" width="232" alt="Month card with month navigation and date markers"> |

**macOS v3.5.0:** See three items per page on the small card and check off tasks from your desktop. The month card shows daily lunar dates and schedule markers. Click a date to open it, or Option-click to add a task for that day. See the [task demo](screenshots/mac-promo-tasks.gif) and [month demo](screenshots/mac-promo-month.gif).

The published Android 3.5.0 build adds a 4×4 Big Number widget with a “换一个” cycle control, alongside two-way paging, month-date selection and a privacy-safe picker preview; the screenshots below show the existing widgets.

<p align="center"><img src="screenshots/android-cards-cycle.gif" width="300" alt="One widget switching between overview, todos, birthdays and anniversaries"></p>

**One card, one job.** Each widget picks its own content, so a desktop can hold several cards side by side:

| Overview | Todos | Birthdays | Anniversaries |
|:---:|:---:|:---:|:---:|
| <img src="screenshots/android-cards-all.png" width="176" alt="Overview card mixing birthdays, anniversaries and tasks, today first"> | <img src="screenshots/android-cards-todo.png" width="176" alt="Todo card: a plain list, overdue row in red"> | <img src="screenshots/android-cards-birthday.png" width="176" alt="Birthday card with name, age and days left"> | <img src="screenshots/android-cards-event.png" width="176" alt="Anniversary card showing days passed and days left"> |

- **Overview / Todos / Birthdays / Anniversaries** — four ready-made cards you can add straight away; right-click → "显示内容" to change the content later.
- **Three columns per row** — marker, title, and on the right the **exact date plus days left** ("12/22 / 7 天后", "12/14 / 逾期 1 天"); dates outside this year become "2027/5/5".
- **No more "还有 N 个"** — when a page is full, the footer becomes a pager: `1–3 / 7 · 点这翻下一页`. The last page loops back to the first, so every row is reachable.
- **Small card** keeps two rows and joins the date and countdown into one line (`12/15 · 今天`) so titles stay readable.

Size cards page through the contents while you add them — every page is a real card preview, swipe sideways or tap the arrows — then drop it on the desktop; long-press a placed widget to reconfigure it. The four ready-made cards skip this step entirely.

| Page one | Tap the footer for page two |
|:---:|:---:|
| <img src="screenshots/android-cards-all.png" width="300" alt="Wide card page one: three rows and a 1–3 / 5 pager"> | <img src="screenshots/android-cards-page2.png" width="300" alt="Wide card page two: the remaining two todos and a 4–5 / 5 pager"> |

Nine widgets in the picker: four content cards plus five sizes (small 2×2, wide 4×2, large 4×4, month 4×4 and Big Number 4×4). The month card paints tasks, birthdays and anniversaries as three dot colours; the Big Number card enlarges the nearest node with its exact date and countdown.

| Large 4×4 | Month 4×4 |
|:---:|:---:|
| <img src="screenshots/android-cards-all.png" width="240" alt="Large card: date, label, five rows and a footer summary"> | <img src="screenshots/android-cards-month.png" width="240" alt="Month card with the whole grid and three dot colours"> |

The card and the app can use different colours, and solid, translucent or frosted materials are all available; Android simulates glass with opacity. Open **Settings → Desktop card** to preview a card before putting it on the desktop.

| macOS · card preview | Android · daylight home |
|:---:|:---:|
| <img src="screenshots/mac-studio.png" width="432" alt="Month widget preview, seven colour schemes, materials and privacy mode"> | <img src="screenshots/android-day.png" width="312" alt="Android narrow layout with week strip, quick add and birthday form"> |

<sub>Card screenshots come from the real Android build running on a device, with sample data; macOS cards are drawn natively with AppKit.</sub>

**macOS** — drag the card to move it; release near a screen edge to snap, or hold `Option` while releasing to skip the snap. Right-click → "显示内容" and tick what the card should show: tick todos, birthdays and anniversaries for one overview card, or just one of them for a focused card. You can switch at any time, or jump straight to "只看待办 / 只看生日 / 只看纪念日". "Add widget" drops an extra todo, birthday, anniversary or month card, each with its own content and colour. A wide card shows one item per row with the day count on the right, overdue tasks in red — tap the circle to complete one. Cards are drawn with AppKit and do not appear in the WidgetKit gallery.

**Android** — small, wide, large, Big Number and month widgets. The Big Number card shows the nearest node and cycles with “换一个”. Tap the fish or `◐` on a widget to cycle its own colour scheme, then fall back to the global setting. Some launchers refuse third-party widgets; the floating card or the wallpaper card are the fallbacks. The floating card needs the overlay permission, and "always at the back" also needs usage access.

**When sharing your screen** — turn on privacy mode to hide names, titles and schedule markers inside the widgets. It does not hide the main window or system notifications, and lunar date, todos, birthdays and anniversaries can each be turned off separately.

#### iPhone app

| Home | Date wheel |
|:---:|:---:|
| <img src="screenshots/ios-home.png" width="300" alt="iPhone home: deep sea week view, grouped tasks and birthday form"> | <img src="screenshots/ios-picker.png" width="300" alt="iPhone bottom date wheel in dark navy with a mint Done button"> |

The iPhone build uses the same "web UI + native shell" approach as Android, and shares the interface files with macOS, so wording, layout order and visual language stay identical across the three platforms. The native side owns storage, reminders, the date and time wheels, and JSON import/export.

- **Reminders** — iOS does not allow a background timer, so every time the data changes the next 45 days of reminder times are queued as local notifications; the overdue daily summary is a repeating notification.
- **Dates** — tapping "Date" or "Time" opens the system wheel and fills the value straight into the form.
- **Data** — `Documents/data/data.json` inside the app sandbox, visible in the Files app, and exportable/importable from Settings.
- **Not included yet** — no home screen widget or Dynamic Island activity in the first release; the whole "Desktop card" group is hidden in Settings instead of showing dead switches.

### Screenshots

#### Birthdays, anniversaries and todos at a glance

Three todos, one overdue; two birthdays, one solar and one lunar; three anniversaries. Click a todo to complete it, and keep the important dates visible without opening the main window.

<img src="screenshots/mac-promo-menubar.gif" width="850" alt="macOS menu bar calendar with three todos including one overdue, two birthdays and three anniversaries">

<sub>Native macOS menu bar · 3 todos · 2 birthdays · 3 anniversaries · fictional demo data</sub>

#### Desktop cards and calendar, together

The small card focuses on what is next; the wide card lets you check off tasks; the month card shows lunar dates and schedule markers.

<img src="screenshots/mac-promo-overview.gif" width="850" alt="Caiyu Calendar macOS desktop cards with three tasks and a lunar month calendar">

#### From week to month, from deep sea to daylight

<img src="screenshots/caiyu.gif" width="540" alt="Deep sea theme with a swimming fish and twinkling stars, expanding to the month view, then switching to daylight">

<sub>Deep sea → month view → daylight → back to the week　·　<a href="screenshots/mac-ocean.png">still image</a></sub>

### Build from source

macOS needs the Xcode command line tools, Android needs JDK 17 and Android SDK 35, iOS needs Xcode 16 or later. Quit the old Mac build first so two processes do not write the same file.

```bash
# macOS app (installs to ~/Applications/菜鱼日历小助手.app)
bash macos-src/standalone/build.sh
open ~/Applications/菜鱼日历小助手.app --args --open-window

# macOS disk image
bash macos-src/make-dmg.sh

# Android
bash android/build.sh

# iOS (simulator / unsigned IPA)
bash ios/build.sh --sim
bash ios/build.sh
```

All three platforms share `ui.html`, `ocean.css` and `Fish.svg` from `macos-src/standalone/`. The Android build copies them into assets; the iOS target references the same files directly. Native layers are Swift, Kotlin and Swift.

[Build and signing](BUILD.md) · [Mac shortcuts and card controls](macos-src/README.md) · [iOS notes](ios/README.md) · [MIT licence](LICENSE)

### Privacy and data

Schedules stay on each device and are not synced. Export JSON before switching devices and import it on the new one; backups contain plain-text schedules, so keep them safe.

| Platform | Location |
|---|---|
| macOS | `~/Library/Application Support/日历小帮手/data.json` (the old folder is kept after the rename) |
| Android | App-private `files/data/data.json` — export before uninstalling |
| iOS | Sandbox `Documents/data/data.json` — copy it from the Files app |

[Blog post (Chinese): putting lunar birthdays and unfinished tasks back on the desktop](https://cykx-ok.github.io/posts/13/) · [Project page](https://cykx-ok.github.io/#project-calendar_helper)

## MIT

本项目以 MIT 许可发布，全文见 [LICENSE](LICENSE)。

Released under the MIT licence — see [LICENSE](LICENSE).
