# 日历与桌面组件竞品复盘

调研日期：2026-12-16。仅引用产品官方帮助、产品页和应用商店说明；功能与套餐可能继续变化，最终以各产品页面为准。

截至调研日核对到的近期待更新：Todoist Calendar layout 于 2026-11-30 更新；Morgen 4.5 入门指南发表于 2026-11-30；NotePlan 3.22.1（Beta）于 2026-12-02 更新；Fantastical 4.2.5 于 2026-11-30 发布。TickTick 官方组件文档当前列出任务、日历、习惯、番茄钟、倒计时及 Mac 桌面交互组件。Calendar 366 与 BusyCal 的当前官方产品说明也列出 Mac/iOS 交互组件、日程和待办的统一视图、自然语言录入与筛选能力。

## 核心观察

| 产品 | 当前值得关注的模式 | 对本项目的启发 |
| --- | --- | --- |
| Apple Reminders / macOS Widgets | 提醒事项组件可直接勾选完成；可添加多张组件并分别选择尺寸与列表。系统组件能放桌面和通知中心。 | 桌面卡必须能直接操作、快速分组；不能只做静态宣传图。菜鱼的原生卡片已支持待办勾选、翻页、日期点击与固定事项，继续把入口做易发现。 |
| Todoist Calendar | 官方帮助页（2026-11-30 更新）说明日历有周、三日、月布局；可点选日期创建任务、拖动无日期任务排期。Calendar layout 属 Pro / Business。 | 优先减少“先选方案、再找保存”的流程。本轮增加模板快速添加和按尺寸/内容筛选；后续可研究轻量周视图和拖拽排期，但不应把尚不存在的能力包装成已支持。 |
| BusyCal | 当前 Mac 产品说明强调任务整合到日历、自然语言输入、多日/周/月/年视图、智能过滤、菜单栏快速入口，以及生日/周年和日程模板。 | 菜鱼的快捷录入和菜单栏是核心优势；组件配置应保持可搜索、可筛选，未来可按日期视图与“未排期”扩展，但先保持清楚的数据边界。 |
| Calendar 366 | 当前商店说明列出 13 种视图、20 款不同尺寸交互组件、日历/待办统一筛选，以及联系人生日和周年。 | 证明组件数量和尺寸本身不是差异。菜鱼更应强调生日、农历和周年这一组独特内容，并提供开箱即用的合理组合。 |
| TickTick | 官方组件文档按任务、日/周/月日历、习惯、番茄钟、倒计时等不同任务意图分类，并说明 macOS 14+ 桌面组件可交互。 | 不同尺寸应对应不同意图，而非同一内容简单缩放；菜鱼小卡聚焦近期待办，宽卡负责操作，月卡负责浏览。 |
| Structured | 官方组件支持 Timeline、Inbox、Single Task、Subtasks 等类别；组件可查看任务、勾选 Inbox 任务、从组件添加任务。 | 将“快速收集”和“逐步整理”分开；让组件库先提供清晰可读的成品方案，再进入编辑。当前本轮交付内容感知推荐、12 个预设与一键添加。 |
| NotePlan | 官方 changelog 最新桌面/时间线版本记录为 3.22.1（2026-12-02），新增 Timeline 与 Mac Widgets；将当天/次日日历内容、时间块与 Apple Reminders 放进组件。 | 时间线适合“今天该做什么”；菜鱼尚无带时长的事件模型，不应只为模仿时间轴而伪造排期精度。 |
| Morgen | 4.5 指南（2026-11-30）明确区分截止日期与实际 time-block；可从任务列表拖到日历、设置时长并调整工作区块，Planner 也能推荐排期。手动 time-block 作为 Premium 功能。 | 菜鱼先明确待办截止日与实际占用时段的模型区别，再设计周视图；仅有截止时间不能当作任务时长。 |
| Fantastical | 最新 Mac 发布记录为 4.2.5（2026-11-30）；官方帮助列出 17 款、4 种尺寸的桌面组件，可配置外观、快捷操作与日历集。4.2.0 引入 Siri AI；4.2.2 改进菜单栏的图片/文档事件识别；4.2.5 修正周/月视图、VoiceOver 与同步细节。 | 卡片应明确“看什么、适合多大、点了能做什么”；用真实可用配置预览，而非只给装饰性缩略图。生日、纪念日和待办混排是菜鱼应坚持的差异点。 |

## 竞争位置与约束

- 系统级组件的发现和摆放入口具有天然优势。本项目 macOS 当前使用原生 `NSPanel` 绘制可交互桌面卡片，不是 WidgetKit 扩展，因此不出现在系统组件图库中；现有构建使用 ad-hoc 签名，不能把 WidgetKit 注册能力当作本轮可直接交付的改造。
- 菜鱼已有原生卡片的待办勾选、月份切换、日期点击、行固定、独立卡片和本地数据。体验差距主要在“发现与起步”而不是缺少装饰：用户要先理解组件管理，再选布局、内容、材质和范围。
- 本轮在保留预览/微调路径的同时增加快速添加；模板由 8 个增加到 12 个，并可按用途、类型和尺寸过滤。推荐只用本地类别数量、完成状态与截止日判断，不查看标题。此为低风险、可本地验证的改进。
- 现有组件数量增长后，侧栏也容易变成队列。本轮加入名称/布局搜索、显示/隐藏分组和状态计数；不重排用户卡片或修改窗口位置。

## 后续迭代队列

1. 研究日/周日程视图：先定义日期轴、全天事项和有时长事项的区别，再决定是否纳入卡片。
2. 评估系统组件正式签名与分发链路，明确 Apple Developer 签名、公证、CI secrets 和迁移成本后再立项 WidgetKit。
3. 为每张卡提供桌面可见性/窗口层级状态和更清楚的摆放引导，降低“已添加但找不到”的风险。
4. 增加真实交互回归：快速添加、无数据/隐私态、取消编辑、筛选零结果、键盘 Esc 与 VoiceOver 标签。

## 官方资料

- Apple Reminders widgets on Mac: https://support.apple.com/guide/reminders/use-reminders-widgets-remn83e1a96e/mac
- Apple add and customize widgets on Mac: https://support.apple.com/guide/mac-help/add-and-customize-widgets-mchl52be5da5/mac
- Todoist calendar layout, last updated 2026-11-30: https://www.todoist.com/help/todoist/features/use-the-calendar-layout-in-todoist-lPHRQTu0o
- Todoist calendar integration: https://www.todoist.com/help/todoist/integrations/use-the-calendar-integration-rCqwLCt3G
- BusyCal Mac feature overview: https://www.busymac.com/docs/busycal/70585-getting-started-with-busycal/
- Calendar 366 current feature listing: https://apps.apple.com/us/app/calendar-366-events-tasks/id6502818600?platform=mac
- Calendar 366 official documentation: https://calendar366.com/help/index.html
- TickTick Mac product overview: https://ticktick.com/mac?language=en_us
- TickTick widgets: https://help.ticktick.com/articles/7055780404896202752
- Structured widgets, edited 2026-09-25: https://help.structured.app/en/articles/330498
- NotePlan changelog (latest widget entry reviewed: 2026-12-02): https://noteplan.co/changelog
- Morgen manual time blocking: https://www.morgen.so/guides/manually-time-block-in-morgen
- Fantastical release notes: https://flexibits.com/fantastical/releasenotes
- Morgen v4 getting-started guide: https://www.morgen.so/guides/get-started-with-morgen-v4
- Fantastical widgets help: https://flexibits.com/fantastical/help/widgets-and-extensions
- Flexibits product update, 2026-09: https://flexibits.com/blog/2026/09/apples-latest-dropped-and-so-did-fantastical-4-2-cardhop-2-5/
