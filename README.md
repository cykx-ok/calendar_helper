<div align="center">

<img src="macos-src/standalone/Fish.svg" width="100" alt="薄荷色小鱼与星光">

# 菜鱼日历小助手

**macOS 原生菜单栏日历 · Android 桌面小组件**

待办、农历生日和纪念日，保存在本机，无需账号。

[下载稳定版](#下载) · [桌面组件](#桌面组件) · [从源码运行](#从源码运行) · [English](#english)

### 不用打开主窗口，点一下菜单栏里的日历图标

查看今天的日期、农历和待办，点待办就能标记完成。<br>
还可以直接显示或隐藏桌面组件、切换组件样式，或开启登录时启动。

<img src="screenshots/mac-menubar.svg" width="336" alt="macOS 菜单栏示意图：点顶部日历图标查看农历、待办和桌面组件菜单">

<sub>macOS 原生菜单栏 · 示意图</sub>

### 从周历到月历，从深海到晴海

<img src="screenshots/caiyu.gif" width="540" alt="深海主题下小鱼轻游、星光闪烁，展开月历后切换至晴海，再返回周历">

<sub>深海 → 展开月历 → 晴海 → 返回周历　·　<a href="screenshots/mac-ocean.png">查看静态图</a></sub>

</div>

> **截图展示的是 `main` 开发版**，使用示例日程。当前下载版仍是「日历小帮手」v2.5，尚不包含新主题和月历组件。

## 一眼看清今天

点月份展开整月，点某一天只看当天待办。新建时会带入选中的日期，再点一次就回到全部待办。顶栏的太阳和月亮可以切换外观；系统开启「减少动态效果」时，鱼、星光和水纹会静止。

| 深海 · 今日安排 | 晴海 · 整月概览 |
|:---:|:---:|
| ![深海周历、待办和生日倒计时](screenshots/mac-ocean.png) | ![晴海月历，不同颜色标记待办、生日和纪念日](screenshots/mac-month.png) |

- **待办**：支持单次、每周、每月。没做完的事可以按间隔继续提醒，逾期事项单独列出。
- **生日**：可按公历或农历录入，查看下一次生日和剩余天数。农历换算使用系统中国历。
- **纪念日**：记周年，也记第 100 天、第 520 天，或自己指定的里程碑。

## 桌面组件

<p align="center"><img src="screenshots/mac-wide.png" width="356" alt="晴海宽卡：日期、农历和两项可直接勾选的待办"></p>

打开 **设置 → 桌面组件**，先看预览再摆上桌面。组件和应用可以用不同颜色；纯色、通透、磨砂三种材质可选，Android 通过透明度模拟玻璃效果。

| macOS · 组件预览 | Android · 晴海首页 |
|:---:|:---:|
| <img src="screenshots/mac-studio.png" width="432" alt="月历组件预览、七种配色、材质和隐私模式"> | <img src="screenshots/android-day.png" width="312" alt="安卓窄屏周历、快速新增待办和生日表单"> |

<sub>页面截图来自两端的界面模板，使用模拟数据桥；桌面卡片由 macOS 原生绘制。Android 图是窄屏预览，并非真机截图。</sub>

**macOS**　按住卡片拖动，松手时靠近屏幕边缘会吸附，按住 `Option` 松开可跳过。右键锁定位置或移到四角。用「添加当前款式」再放一张卡，单独换色或专门显示生日、纪念日倒计时。宽卡上点圆圈即可完成待办。卡片由 AppKit 绘制，不在 WidgetKit 组件库中。

**Android**　可选小卡、宽卡、大卡和月历。轻点组件上的小鱼或 `◐` 单独切换配色，循环后恢复全局设置。部分桌面不支持第三方组件，可改用浮窗或壁纸卡片。浮窗需要悬浮权限，「总在最后」还需要使用情况访问权限。

**共享屏幕时**　开启隐私模式，隐藏组件里的姓名、标题和日程标记。这个开关不隐藏主界面和系统通知。也可以单独关闭农历、待办、生日或纪念日。

## 下载

| 稳定版 v2.5 | 系统要求 |
|---|---|
| [下载 macOS ZIP](https://github.com/cykx-ok/calendar_helper/releases/download/v2.5/calendar-helper-macos-v2.5.zip) | macOS 14+ · Apple Silicon |
| [下载 Android APK](https://github.com/cykx-ok/calendar_helper/releases/download/v2.5/calendar-helper-android-v2.5.apk) | Android 8.0+ |

首次使用请允许通知。Android 还需检查准时提醒权限；部分设备会限制后台运行。Mac 版依赖菜单栏进程发送提醒，退出应用后不会提醒。

[全部版本](../../releases) · [v2.5 界面和使用说明](https://github.com/cykx-ok/calendar_helper/blob/v2.5/README.md) · [更新记录](docs/CHANGELOG.md)

## 数据放在哪

日程保存在设备上，不会自动跨设备同步。换机前在设置中导出 JSON，在另一台设备上导入；备份含有日程明文，请妥善保管。

| 平台 | 数据位置 |
|---|---|
| macOS | `~/Library/Application Support/日历小帮手/data.json`，更名后仍沿用旧目录 |
| Android | 应用私有目录 `files/data/data.json`，卸载前请先导出 |

## 从源码运行

Mac 需要 Xcode 命令行工具，Android 需要 JDK 17 和 Android SDK 35。按目标平台选择命令。Mac 上请先退出旧版，避免两个进程同时写入日程。

```bash
# macOS
bash macos-src/standalone/build.sh
open ~/Applications/菜鱼日历小助手.app --args --open-window

# Android
bash android/build.sh
```

两端共享 `macos-src/standalone/` 下的 `ui.html`、`ocean.css` 和 `Fish.svg`。Android 构建脚本会同步这三份资源。原生组件分别使用 Swift 和 Kotlin 实现。

[构建与签名](BUILD.md) · [Mac 快捷键与组件操作](macos-src/README.md) · [MIT 许可](LICENSE)

[项目文章：把农历生日和没做完的事放回桌面](https://cykx-ok.github.io/posts/5/) · [博客项目页](https://cykx-ok.github.io/#projects)

## English

**Caiyu Calendar Helper** lives in the native macOS menu bar. Click the calendar icon to check the lunar date, complete tasks or change desktop cards without opening the main window. Android users can add home screen widgets. No account or cloud sync. Move your data between macOS and Android using JSON export and import.

The demo shows the development branch with sample data. It includes Ocean and Day themes, week and month views, and customizable widgets. The [v2.5 downloads](../../releases/tag/v2.5) still use the previous design. On macOS, desktop cards use AppKit rather than WidgetKit.
