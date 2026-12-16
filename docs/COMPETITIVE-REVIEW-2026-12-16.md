# 日历与桌面组件竞品复盘

调研日期：2026-12-16。仅引用产品官方帮助、产品页和应用商店说明；功能与套餐可能继续变化，最终以各产品页面为准。

截至调研日核对到的近期待更新：Todoist 2026 changelog 更新至 2026-12-11；12-03 加入日历拖拽到边缘翻页时的方向箭头与进度环，11-25 加入可调整宽度、可拖动且主窗口置后仍保持打开的 Quick Add 浮条。10-15 加入从图片或文件提取任务的 AI 能力。Todoist Calendar layout 于 11-30 更新；同日更新的快捷键文档列有全局 Quick Add（⌥Space）和应用内快捷键。Todoist 2026 更新还将个人与团队模板纳入模板库搜索。Morgen 4.5 入门指南发表于 2026-11-30；NotePlan 3.22.1 Beta 于 2026-12-02 更新；Fantastical 4.2.5 于 2026-11-30 发布。Structured 5.0 于 2026-12-01 推出时间线/任务协作，5.0.1 于 12-04 更新；该协作仍在候补名单分批开放，官方目标为 2027 年 1 月全面开放。Structured MCP Server 属其 AI 功能之一，不将其误标为 12 月新发布。BusyCal 官方 App Store 当前最新列出 2026.4.8（约 12-11），加入子任务与父任务协作并强化拖拽整理/同步。TickTick 官方组件文档当前列出任务、日历、习惯、番茄钟、倒计时及 Mac 桌面交互组件。Calendar 366 与 BusyCal 的当前官方产品说明也列出 Mac/iOS 交互组件、日程和待办的统一视图、自然语言录入与筛选能力。

## 核心观察

| 产品 | 当前值得关注的模式 | 对本项目的启发 |
| --- | --- | --- |
| Apple Reminders / macOS Widgets | 提醒事项组件可直接勾选完成；可添加多张组件并分别选择尺寸与列表。系统组件能放桌面和通知中心。 | 桌面卡必须能直接操作、快速分组；不能只做静态宣传图。菜鱼的原生卡片已支持待办勾选、翻页、日期点击与固定事项，继续把入口做易发现。 |
| Todoist Calendar / 快速捕获 | 官方 changelog 于 2026-12-11 更新。日历支持周、三日、月布局、拖动无日期任务排期；拖到边缘翻页时给出方向箭头和进度环。Quick Add 浮条可调宽度、拖动，并在主窗口置后时继续打开；全局快捷键为 ⌥Space。另有图片/文件提取任务的 AI 功能和个人/团队模板搜索。Calendar layout 属 Pro / Business。 | 本轮把“拖动卡片”类操作用于月卡触控板横扫翻月，同时保留箭头。并吸收连续捕获思路，为菜单 Quick Add 增加「添加并继续」，保留日期与重复设置，只清空标题；此为可逐条确认保存的本地流程。后续 Quick Add 应做成可拖动、独立存在的轻量捕获面板，保留菜单栏入口；全局热键需可配置和报告冲突。文件/图片提取若研究，应先评估本地 OCR 与隐私边界，不能默认上传私人日历内容。 |
| BusyCal | 最新 2026.4.8 将任务子项跨 iCloud、CalDAV、Google Tasks、Todoist 等同步；拖拽排序/缩进分组，完成父项可同时完成开放子项。此前版本已支持任务时长、自然语言录入、历史项目模板和按截止/优先级/时长的 Smart Filter；保存失败时 Quick Entry 保留输入。 | 这是与菜鱼更接近的 Mac 竞品。可借鉴子任务层级和失败恢复；任务时长与截止时间应分开建模。本轮不改现有数据结构，避免把复杂任务拆解或时间块错误混进简单待办。 |
| Calendar 366 | 当前商店说明列出 13 种视图、20 款不同尺寸交互组件、日历/待办统一筛选，以及联系人生日和周年。 | 证明组件数量和尺寸本身不是差异。菜鱼更应强调生日、农历和周年这一组独特内容，并提供开箱即用的合理组合。 |
| TickTick | 官方组件文档按任务、日/周/月日历、习惯、番茄钟、倒计时等不同任务意图分类，并说明 macOS 14+ 桌面组件可交互。 | 不同尺寸应对应不同意图，而非同一内容简单缩放；菜鱼小卡聚焦近期待办，宽卡负责操作，月卡负责浏览。 |
| Structured | 官方组件支持 Timeline、Inbox、Single Task、Subtasks 等类别；组件可查看任务、勾选 Inbox 任务、从组件添加任务。5.0 加入共享时间线/任务，正在候补分批开放；另有 MCP Server 能力。 | 将“快速收集”和“逐步整理”分开；让组件库先提供清晰可读的成品方案，再进入编辑。当前本轮交付内容感知推荐、12 个预设与一键添加。家庭共享是生日/纪念日场景的潜在差异化机会，但应另行设计权限与冲突策略。 |
| NotePlan | 官方 changelog 最新桌面/时间线版本记录为 3.22.1 Beta（2026-12-02），新增 Timeline 与 Mac Widgets；将当天/次日日历内容、时间块与 Apple Reminders 放进组件。 | 时间线适合“今天该做什么”；菜鱼尚无带时长的事件模型，不应只为模仿时间轴而伪造排期精度。 |
| Morgen | 4.5 指南（2026-11-30）明确区分截止日期与实际 time-block；可从任务列表拖到日历、设置时长并调整工作区块，Planner 也能推荐排期。手动 time-block 作为 Premium 功能。 | 菜鱼先明确待办截止日与实际占用时段的模型区别，再设计周视图；仅有截止时间不能当作任务时长。 |
| Fantastical | 最新 Mac 发布记录为 4.2.5（2026-11-30）；官方帮助列出 17 款、4 种尺寸的桌面组件，可配置外观、快捷操作与日历集。4.2.0 引入 Siri AI；4.2.2 改进菜单栏的图片/文档事件识别；4.2.5 修正周/月视图、VoiceOver 与同步细节。 | 卡片应明确“看什么、适合多大、点了能做什么”；用真实可用配置预览，而非只给装饰性缩略图。生日、纪念日和待办混排是菜鱼应坚持的差异点。 |

## 竞争位置与约束

- 系统级组件的发现和摆放入口具有天然优势。本项目 macOS 当前使用原生 `NSPanel` 绘制可交互桌面卡片，不是 WidgetKit 扩展，因此不出现在系统组件图库中；现有构建使用 ad-hoc 签名，不能把 WidgetKit 注册能力当作本轮可直接交付的改造。
- 菜鱼已有原生卡片的待办勾选、月份切换、日期点击、行固定、独立卡片和本地数据。体验差距主要在“发现与起步”而不是缺少装饰：用户要先理解组件管理，再选布局、内容、材质和范围。
- 本轮在保留预览/微调路径的同时增加快速添加；模板由 8 个增加到 12 个，并可按用途、类型和尺寸过滤。推荐只用本地类别数量、完成状态与截止日判断，不查看标题。此为低风险、可本地验证的改进。
- 现有组件数量增长后，侧栏也容易变成队列。本轮加入名称/布局搜索、显示/隐藏分组和状态计数；不重排用户卡片或修改窗口位置。

## 本轮体验交付清单

1. 模板总数从 8 款扩到 12 款，覆盖小卡、宽卡与月历。
2. 新增宽屏待办，描述与真实筛选能力保持一致。
3. 新增家庭总览，将待办、生日和纪念日并列。
4. 新增生日与纪念日组合卡。
5. 新增生日/周年月历卡。
6. 模板卡片分成「预览并编辑」和「快速添加」两个清晰入口。
7. 快速添加后留在模板库，不强迫用户再次保存。
8. 添加成功/失败在当前模板页可见。
9. 使用未完成待办数量推荐任务布局。
10. 过期日期与已过的指定时间都可触发逾期推荐。
11. 已完成待办不会造成错误的逾期推荐。
12. 生日与纪念日分别触发相关模板建议。
13. 多类别家庭日程可推荐组合总览。
14. 推荐逻辑只访问类别、完成状态和截止时间，不读取标题。
15. 模板可按待办筛选。
16. 模板可按生日/纪念日筛选。
17. 模板可按小卡/宽卡/月历筛选。
18. 模板搜索支持用途词并明确展示命中数/总数。
19. 零结果提示可操作；Esc 先清筛选，再次 Esc 才退出。
20. 我的组件可按名称/布局搜索、按显示/隐藏筛选，并播报计数和筛选外的当前选择；预览/添加操作有唯一辅助技术名称。
21. 菜单栏快速新增新增「添加并继续」，成功后只清空标题，保留日期/重复周期供下一条沿用。
22. 连续新增依然逐条验证和写入；失败时保留当前标题，普通「添加」保持单条完成即关闭。

## 后续迭代队列

1. 研究日/周日程视图：先定义日期轴、全天事项和有时长事项的区别，再决定是否纳入卡片。
2. 评估系统组件正式签名与分发链路，明确 Apple Developer 签名、公证、CI secrets 和迁移成本后再立项 WidgetKit。
3. 为每张卡提供桌面可见性/窗口层级状态和更清楚的摆放引导，降低“已添加但找不到”的风险。
4. 增加真实交互回归：快速添加、无数据/隐私态、取消编辑、筛选零结果、键盘 Esc 与 VoiceOver 标签。
5. 调研家庭共享模式：列清拥有者/成员权限、只读/可编辑边界、离线冲突与本地优先同步，再决定生日和纪念日是否需要共享空间。
6. 评估子任务与父项完成语义：先定义循环父项、提醒、排序和导入导出规则，再设计 UI；不可只添加缩进外观。
7. 评估全局 Quick Add：竞品已能在应用最小化时用全局快捷键捕获任务；优先验证 RegisterEventHotKey，不以需辅助功能授权的 NSEvent 全局键盘监视器作为默认方案。先做快捷键配置、冲突检测和系统兼容性原型，再决定是否启用，维持本地数据处理。

## 本轮迭代：菜单栏快速新增的截止时刻

竞品对照后，选择一个边界清晰且能融入现有数据模型的增量：菜单栏快速新增增加可选的“指定时间”，默认仍按全天日期保存；启用后按本机时区写入 `yyyy-MM-dd'T'HH:mm`，与现有日历/通知解析约定一致。连续添加会沿用日期、时刻和重复规则，标题清空；普通“添加”保存后关闭。合并日期与时刻时校验组件回读值，避免 DST 跳时日把不存在的本地时间静默改成别的时间。

这不是自然语言 Quick Add，也不代表引入任务时长、时区独立性或日历时间块。Todoist 的自然语言捕获、Quick Add 浮条和全局快捷键，以及 BusyCal 的独立时长模型仍是后续差距；真正支持时长/跨时区前需先升级数据模型及导入导出、重复事项和提醒策略。本轮继续保持默认全天语义，并不悄悄推断结束时间。

## 探索模板 · 3.13.0

参考 Apple 组件图库的分类浏览和直接添加。此前示意图无法判断自己月历的标记密度、长标题截断或空清单效果。现在同一份配置用于原生 PNG 与实际添加；图库内只保留一个添加动作，已有组件编辑留在下方。图片使用本机数据，沿用隐私规则。

## 官方资料

- Apple Reminders widgets on Mac: https://support.apple.com/guide/reminders/use-reminders-widgets-remn83e1a96e/mac
- Apple add and customize widgets on Mac: https://support.apple.com/guide/mac-help/add-and-customize-widgets-mchl52be5da5/mac
- Todoist calendar layout, last updated 2026-11-30: https://www.todoist.com/help/todoist/features/use-the-calendar-layout-in-todoist-lPHRQTu0o
- Todoist calendar integration: https://www.todoist.com/help/todoist/integrations/use-the-calendar-integration-rCqwLCt3G
- Todoist keyboard shortcuts and global Quick Add, last updated 2026-11-30: https://www.todoist.com/help/todoist/features/use-keyboard-shortcuts-in-todoist-Wyovn2
- Todoist 2026 product changelog (template gallery search): https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd
- Todoist Quick Add draggable bar / edge paging / AI task extraction: https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd
- Apple NSEvent global-monitor authorization requirements: https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents%28matching%3Ahandler%3A%29
- Apple Developer Forums: RegisterEventHotKey modifier behavior on macOS Sequoia: https://developer.apple.com/forums/thread/763878
- BusyCal task dates, times and duration: https://busymac.com/docs/busycal/70594-tasks/
- BusyCal smart filters and duration: https://busymac.com/docs/busycal/70612-smart-filters/
- BusyCal event suggestions as reusable templates: https://busymac.com/docs/busycal/event-suggestions/
- BusyCal Menu App: https://busymac.com/docs/busycal/70606-busycal-menu/
- BusyCal current release notes and version history: https://apps.apple.com/us/app/busycal-calendar-reminders/id1173663647?mt=12
- Calendar 366 current feature listing: https://apps.apple.com/us/app/calendar-366-events-tasks/id6502818600?platform=mac
- Calendar 366 official documentation: https://calendar366.com/help/index.html
- TickTick Mac product overview: https://ticktick.com/mac?language=en_us
- TickTick widgets: https://help.ticktick.com/articles/7055780404896202752
- Structured widgets, edited 2026-09-25: https://help.structured.app/en/articles/330498
- Structured version history and sharing rollout: https://apps.apple.com/us/app/structured-daily-planner-todo/id1499198946
- Structured MCP/AI feature index: https://help.structured.app/en/categories/2075458
- NotePlan changelog (latest widget entry reviewed: 2026-12-02): https://noteplan.co/changelog
- Morgen manual time blocking: https://www.morgen.so/guides/manually-time-block-in-morgen
- Fantastical release notes: https://flexibits.com/fantastical/releasenotes
- Morgen v4 getting-started guide: https://www.morgen.so/guides/get-started-with-morgen-v4
- Fantastical widgets help: https://flexibits.com/fantastical/help/widgets-and-extensions
- Flexibits product update, 2026-09: https://flexibits.com/blog/2026/09/apples-latest-dropped-and-so-did-fantastical-4-2-cardhop-2-5/
