# iOS 端 · Caiyu Calendar Helper for iOS

iOS 版和 Android 一样是「网页界面 + 原生外壳」：`ui.html`、`ocean.css`、`Fish.svg` 直接引用 `macos-src/standalone/` 下的同一份文件，原生只负责数据、提醒和系统交互。

## 跑起来

```bash
# 模拟器：编译 + 安装 + 启动（默认 iPhone 17，可传别的机型名）
bash ios/build.sh --sim
bash ios/build.sh --sim "iPhone 18 Pro"

# 出未签名 IPA（dist/calendar-helper-ios-v3.0.ipa）
bash ios/build.sh
```

也可以直接 `open ios/CaiyuCalendar.xcodeproj`，选自己的 Team 真机运行。

## 关于签名

这台机器没有任何苹果开发者证书（`security find-identity` 为 0 identity），所以脚本产出的是**未签名 IPA**。装到手机上要先过一遍自签工具：AltStore / Sideloadly / TrollStore 都可以，用自己的 Apple ID 重签即可。模拟器与 Xcode 运行不受影响。

## 目录

| 文件 | 作用 |
|---|---|
| `CaiyuCalendar/App.swift` | 启动、通知权限 |
| `CaiyuCalendar/SceneDelegate.swift` | 窗口（iOS 13+ 必须有 scene） |
| `CaiyuCalendar/WebShell.swift` | WKWebView + 桥接、日期时间选择器、导入导出 |
| `CaiyuCalendar/Store.swift` | `Documents/data/data.json` 读写，schema 与两端一致 |
| `CaiyuCalendar/CalendarActions.swift` | 全部动作：待办 / 生日 / 纪念日 / 设置 |
| `CaiyuCalendar/CalendarLogic.swift` | 日期、农历、排序 |
| `CaiyuCalendar/Reminders.swift` | 本地提醒（提前排进系统通知队列） |

## 和另外两端的差别

- **没有主屏组件**：iOS 的 WidgetKit 需要 App 组和签名能力，首版先只做 App 内界面；设置里的「桌面组件」整组已隐藏，不会出现点不动的开关。
- **提醒靠系统排队**：iOS 不允许常驻后台轮询，所以数据一变就把未来 45 天该响的时刻排进 `UNUserNotificationCenter`；逾期每日汇总也排成重复通知。
- **数据在沙盒里**：`Documents/data/data.json`，开了「文件」App 共享，可以直接拷走，也可以在设置里导出 / 导入 JSON。
- **日期时间用系统滚轮**：点「日期」「时间」弹出底部滚轮，和安卓的原生选择器一致。

## 已知限制

- 未签名 IPA 不能直接双击安装。
- 首版没有 WidgetKit 小组件、没有 Live Activity。
- 应用在前台时通知也走横幅（`willPresent` 返回 `.banner`），和安卓的常驻提醒条不是一回事。