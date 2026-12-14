# 菜鱼日历小助手 · macOS 版

菜单栏小工具：今天的日期与农历、待办、农历/公历生日、纪念日计数，到点发 macOS 通知。
共用表单和数据逻辑在 `standalone/ui.html`。打包时仅 Mac 会加载 `standalone/desktop.css` 和 `standalone/desktop.js`；窗口、通知和桌面组件由 Swift 实现。

## 跑起来

```
bash standalone/build.sh
open ~/Applications/菜鱼日历小助手.app --args --open-window
```

升级前先退出旧版，两个版本共用同一份数据。点顶栏太阳或月亮切换深海与晴海。点周历或月历中的日期筛选当天待办，再点同一天取消筛选。按 `⌘N` 新建待办，`⌘F` 搜索，`Esc` 逐层返回。

## 桌面组件

在设置中预览小号、中号或月历，无需先开启组件。组件配色独立于主窗口，可跟随系统。材质支持实色、玻璃、磨砂；Android 用透明度模拟。农历、待办、生日、纪念日可分别开关。隐私模式作用于所有卡片，不影响通知。

点「添加当前款式」摆放独立组件，右键可改配色、选择生日或纪念日倒计时、移除单张卡。中号卡片点待办前的圆圈即可完成。

点主窗口右上方的组件图标，开启「显示组件」。默认贴在桌面，也可置顶。按住卡片任意位置拖动，靠近屏幕边缘松手自动吸附；按住 `Option` 松开可跳过吸附。单击打开主窗口，右键可切换尺寸、移到四角、锁定位置或隐藏。位置按屏幕可用区域保存。它是 AppKit 面板，不需要从系统组件库添加。

## 数据

```
~/Library/Application Support/日历小帮手/data.json
```

第一次启动时如果发现旧路径 `~/.dsh/todo-birthday-reminders/data.json` 还在，会自动复制一份过来，之后只读写新路径。
每天第一次写入会在 `backups/` 里留一份，保留 14 天；面板里可以导出/导入 JSON。

## 和 Android 版的关系

- `bash ../android/build.sh` 会同步 `ui.html`、`ocean.css` 和 `Fish.svg` 到 `android/app/src/main/assets/`。不要直接改安卓副本。验证 Mac 界面请打开构建产物，不要直接打开共享模板。
- 2.0 起不再提供 DSH 插件（`index.js` / `client.js` / `cordis.patch.yml` 已删除），只保留这个独立 app。

## 提醒逻辑

Mac 在运行时每 20 秒检查一次，优先使用系统通知。可设置待办提前量、每日逾期汇总、生日与周年提前天数，以及未指定具体时间时的提醒时刻。
