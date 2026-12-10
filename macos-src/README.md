# 日历小帮手 · macOS 版

菜单栏小工具：今天的日期与农历、待办、农历/公历生日、纪念日计数，到点发 macOS 通知。
界面就是 `standalone/ui.html`，和 Android 版共用同一份文件；这里只多了 `standalone/main.swift` 这层 Swift 外壳。

## 跑起来

```
bash standalone/build.sh      # 编译到 ~/Applications/日历小帮手.app 并启动
```

菜单栏出现日历图标，点它弹出面板；面板顶部的齿轮进设置。想常驻就看菜单里的「开机启动」。

## 数据

```
~/Library/Application Support/日历小帮手/data.json
```

第一次启动时如果发现旧路径 `~/.dsh/todo-birthday-reminders/data.json` 还在，会自动复制一份过来，之后只读写新路径。
每天第一次写入会在 `backups/` 里留一份，保留 14 天；面板里可以导出/导入 JSON。

## 和 Android 版的关系

- `standalone/ui.html` 是唯一的 UI 源码。改完执行 `bash ../android/build.sh` 会同步到 `android/app/src/main/assets/ui.html`。
- 两端差异都在 `ui.html` 里用 `state.android` 判断：Android 用原生日期/时间选择器、系统闹钟通知、桌面小组件；macOS 用轮询 + `osascript` 通知。
- 2.0 起不再提供 DSH 插件（`index.js` / `client.js` / `cordis.patch.yml` 已删除），只保留这个独立 app。

## 提醒逻辑

和 Android 版一致：待办提前量 + 到点 + 逾期后每 N 天一直提醒；生日多档提前 + 当天；纪念日多档提前 + 当天 + 之后第 N 天。
macOS 这一侧每 30 秒轮询一次，应用没运行时错过的提醒会在重新打开后补发一次。
