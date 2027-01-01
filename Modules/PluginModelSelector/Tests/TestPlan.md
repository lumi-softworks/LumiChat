# TestPlan — PluginModelSelector

## 包概述

PluginModelSelector Model Selector 插件（KernelCore 体系），由旧版 `Plugins/ModelSelectorPlugin` （KernelLumi / LumiPlugin 架构）完美复刻而来。

平台: macOS 14+, iOS 17+
测试文件: 14 个，用例总数: 70

核心组件（源码目录）:
- `Capabilities/`
- `Observers/`
- `ViewModels/`
- `Views/`

## 公开 API

包内主要类型（按声明顺序抽取，供定位被测对象）:

- `ModelSelectorPlugin`
- `ProviderUsageRecord`
- `ModelSelectionCapability`
- `LLMProviderManagerBox`
- `ModelSelectorViewModel`
- `ActionBarButton`
- `ModelListItem`
- `ModelCategory`
- `PopoverContent`
- `ProviderListItem`
- `ProviderScope`

## 关键行为契约（实现约定，非协议要求）

按测试模块归纳，改动对应模块时须保持既有断言成立:

- **ModelListViewRender**（3 条）：由 `visibleModelsFollowSnapshot`、`remoteModelsCarryMetadata`、`fallsBackToStaticCatalog` 等用例锁定；改动该模块时优先跑对应测试文件。
- **TimelineMessage**（6 条）：由 `insertsTimelineMessageOnSwitch`、`timelineMessageDoesNotLeakIntoLLMContext`、`sameModelProducesNoTimelineMessage` 等用例锁定；改动该模块时优先跑对应测试文件。
- **综合**（13 条）：由 `classifiesViaMetadata`、`classifiesViaHeuristics`、`missingMetadataFallsBackToLanguage`、`languageCategoryExcludesVisionModels` 等用例锁定；改动该模块时优先跑对应测试文件。
- **独立搜索状态**（3 条）：由 `providerSearchDoesNotFilterModels`、`modelSearchDoesNotFilterProviders`、`clearingOneSearchKeepsTheOther` 锁定——左右两栏各自持有搜索词，任一栏的输入不得过滤另一栏（**#1030**）。
- **本地化**（4 条）：中转站分组标题必须经 `ProviderListLocalization` 解析（`Relay` 词条，**#906**）；模型切换摘要必须经注入的解析器取词，`Switched to %@` / `Switched from %@ to %@` / `Unknown model` 需覆盖 5 种语言（**#905**）。
- **轻量模型标记**（4 条）：由 `declaredUtilityModelIsRecognized`、`providerWithoutUtilityModelHasNoMarker`、`unknownProviderHasNoMarker`、`utilityModelRemainsFullyUsable` 锁定；轻量任务模型只做视觉标记，不改变选择、筛选或搜索行为。
- **选中态推导**（3 条）：由 `selectionMatchesOnlyTheActiveModel`、`selectionCheckDoesNotRescanProviderPool`、`highlightFollowsSelectionChange` 锁定——选中态必须从 VM 快照推导，每行渲染不得回查管理器重扫动态模型池（**#1255**）。

- **ModelDownloadStatusTests**（7 条）：由 `downloadingOnlyAppliesToActiveModel`、`pausedOnlyAppliesToActiveModel`、`failedOnlyAppliesToActiveModel` 等用例锁定；改动该模块时优先跑对应测试文件。
- **Pending download selection**（11 条）：由 `undownloadedModelRequestsConfirmation`、`failedModelRequestsConfirmation`、`downloadedModelSelectsImmediately` 等用例锁定；改动该模块时优先跑对应测试文件。
- **模型速度统计**（3 条）：由 `loadsAndLooksUpSpeedStats`、`missingMessageManagerYieldsEmptyStats`、`speedWindowIsThirtyDays` 锁定——查询窗口固定为最近 30 天，按 `(providerID, modelName)` 精确匹配返回 token 加权平均速度供模型列表展示；未命中样本或未注入 `MessageManaging` 时快照为空且查询返回 `nil`，不显示速度标签也不崩溃。

## 测试用例清单

| ID | 类别 | 描述 | 前置条件 | 操作步骤 | 预期结果 | 优先级 | 状态 | 测试方法 |
|----|------|------|----------|----------|----------|------|------|----------|
| 1 | ModelListViewRender | 刷新后 box 快照与渲染管线同步更新，无需重开 popover | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `visibleModelsFollowSnapshot` |
| 2 | ModelListViewRender | 远程新增模型带元数据进入 UI，不被分类筛选误过滤 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `remoteModelsCarryMetadata` |
| 3 | ModelListViewRender | 静态清单兜底：远程为空时仍为 6 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `fallsBackToStaticCatalog` |
| 4 | 综合 | Classifies language, vision and tool models via metadata | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `classifiesViaMetadata` |
| 5 | 综合 | Classifies audio and image models via id heuristics | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `classifiesViaHeuristics` |
| 6 | 综合 | Missing metadata falls back to id-only classification | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `missingMetadataFallsBackToLanguage` |
| 7 | 综合 | Cloud and local scopes use provider metadata | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `filtersUsingIsLocal` |
| 8 | 综合 | Persists approximate provider usage and ranks by count | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `persistsAndRanksUsage` |
| 9 | 综合 | Hides search bar while the selected provider has few models | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `hidesSearchBarForFewModels` |
| 10 | 综合 | Shows search bar once models exceed the threshold | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `showsSearchBarForManyModels` |
| 11 | 综合 | No provider selected means no search bar | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `noProviderHidesSearchBar` |
| 12 | 综合 | Keeps legacy plugin id, order and policy | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `identityAndPolicy` |
| 13 | 综合 | 选中对话时写入对话模型，不覆盖全局模型 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `selectionWithConversationUpdatesConversation` |
| 14 | 综合 | 没有选中对话时写入全局模型 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `selectionWithoutConversationUpdatesGlobal` |
| 15 | 综合 | Refreshes its snapshot through typed events | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `refreshesSnapshotThroughTypedEvents` |
| 16 | TimelineMessage | 切换模型后向会话插入一条时间线消息，含旧/新供应商与模型 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `insertsTimelineMessageOnSwitch` |
| 17 | TimelineMessage | 模型切换消息是时间线事件，不回流 LLM 上下文 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `timelineMessageDoesNotLeakIntoLLMContext` |
| 18 | TimelineMessage | 切到同一个模型不产生时间线消息 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `sameModelProducesNoTimelineMessage` |
| 19 | TimelineMessage | 没有选中会话时不产生时间线消息（只改全局默认） | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `noConversationProducesNoTimelineMessage` |
| 20 | TimelineMessage | 切换未真正生效时不产生时间线消息（不写误导性的已切换） | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `ineffectiveSwitchProducesNoTimelineMessage` |
| 21 | TimelineMessage | 摘要文案区分「首次选定」与「从 A 切到 B」 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `summaryTextDistinguishesFirstSelection` |
| 22 | ModelSelectionCapabilityAdapter | 有选中会话：模型必须钉到会话上 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `pinsModelToSelectedConversation` |
| 23 | ModelSelectionCapabilityAdapter | 无选中会话：模型落到全局选中态 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `fallsBackToGlobalSelectionWithoutConversation` |
| 24 | ModelSelectionCapabilityAdapter | 会话不在缓存数组里：钉选必须仍然生效，不能凭空消失 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `selectionIsNotSilentlyDroppedWhenConversationMissingFromCache` |
| 25 | ModelSelectorAlignment | 供应商栏与模型栏的分隔线对齐 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `dividersAreAligned` |
| 26 | ModelSelectorAlignment | 无搜索框时分隔线仍然对齐 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `dividersAlignedWithoutSearchBar` |
| 27 | ModelSelectorAlignment | 分隔线位置符合布局常量 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `dividerPositionMatchesLayoutConstants` |
| 28 | 生产路径 | 远程模型列表在生产路径下正确选中 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `productionPathSelection` |
| 29 | 生产路径 | 退役模型带退役标记 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `retiredModelCarriesFlag` |
| 30 | 生产路径 | 退役模型仍然可见 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `retiredModelRemainsVisible` |
| 31 | 生产路径 | 退役模型可被搜索到 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `retiredModelIsSearchable` |
| 32 | 生产路径 | 退役模型遵循分类筛选规则 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `retiredModelFollowsCategoryRules` |
| 33 | ModelSelectorViewModel | capability 丢弃选择时不记用量、不提示成功（**回归 #880**） | 选择 capability 忽略写入 | 调用 `select` | `select` 被调用但用量为 0、无 Toast | P0 | ✅ 已覆盖 | `droppedSelectionProducesNoSuccessFeedback` |
| 34 | ModelSelectorViewModel | 选择真正生效后记录用量并提示成功 | 选择 capability 接受写入 | 调用 `select` | 用量 +1、收到一条 Toast | P1 | ✅ 已覆盖 | `appliedSelectionProducesSuccessFeedback` |
| 35 | 独立搜索状态 | 搜索供应商不得把右栏模型筛空（**#1030**） | HyperAPI 有 11 个 `gpt-*` 模型 | 设置 `providerSearchText = "HyperAPI"` | 模型列表仍返回全部 11 个 | P0 | ✅ 已覆盖 | `providerSearchDoesNotFilterModels` |
| 36 | 独立搜索状态 | 搜索模型不得过滤左栏供应商 | 已加载 HyperAPI | 设置 `modelSearchText = "gpt-9"` | 供应商列表仍包含 HyperAPI | P1 | ✅ 已覆盖 | `modelSearchDoesNotFilterProviders` |
| 37 | 独立搜索状态 | 清空一侧搜索词不影响另一侧 | 两栏均有搜索词 | 清空 `providerSearchText` | `modelSearchText` 保持，模型仍按它过滤 | P1 | ✅ 已覆盖 | `clearingOneSearchKeepsTheOther` |
| 38 | 本地化 | 中转站分组标题经过注入的本地化解析（回归 #906） | — | 注入 resolver 调用 `relaySectionTitle(resolve:)` | 返回 `localized:Relay` | P1 | ✅ 已覆盖 | `relaySectionTitleUsesInjectedLocalization` |
| 39 | 本地化 | 中转站分组标题词条在 5 种语言下都有译文（回归 #906） | — | 读取编译后 `.lproj/Localizable.strings` | 每种语言译文符合预期 | P1 | ✅ 已覆盖 | `relaySectionTitleHasTranslationsInCompiledBundle` |
| 40 | 本地化 | 摘要文案经过注入的本地化解析（回归 #905） | — | 用 `[key]` 标记解析器调用 `summaryText` | 前缀与未知模型兜底均带标记 | P1 | ✅ 已覆盖 | `summaryTextUsesInjectedLocalization` |
| 41 | 本地化 | 模型切换摘要词条在所有规范语言下都有译文（回归 #905） | — | 读取编译后 `.lproj/Localizable.strings` | 3 个词条在 5 种语言下均符合预期 | P1 | ✅ 已覆盖 | `summaryTextHasTranslationsInCompiledBundle` |
| 42 | 综合 | 语言模型分类排除视觉模型（**#415**） | 模型 `supportsVision = true` | 调用 `ModelCategory.language.includes` | 返回 false，仅落入 Vision；纯语言/缺失元数据仍归 Language | P1 | ✅ 已覆盖 | `languageCategoryExcludesVisionModels` |
| 43 | 轻量模型标记 | 供应商声明的轻量模型被正确识别 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `declaredUtilityModelIsRecognized` |
| 44 | 轻量模型标记 | 供应商未声明轻量模型时不做任何标记 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `providerWithoutUtilityModelHasNoMarker` |
| 45 | 轻量模型标记 | 未注册供应商不会误判为轻量模型 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `unknownProviderHasNoMarker` |
| 46 | 轻量模型标记 | 轻量模型仍可被正常选中，且不被筛选或搜索排除 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `utilityModelRemainsFullyUsable` |
| 47 | 选中态推导 | 选中态命中且仅命中当前生效模型（**#1255**） | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `selectionMatchesOnlyTheActiveModel` |
| 48 | 选中态推导 | 选中态推导不得回查供应商模型池（**回归 #1255**） | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `selectionCheckDoesNotRescanProviderPool` |
| 49 | 选中态推导 | 切换选中后高亮随之移动（**#1255**） | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `highlightFollowsSelectionChange` |
| 50 | ModelDownloadStatusTests | 下载中只归属当前模型，其余模型按已落盘集合判断 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `downloadingOnlyAppliesToActiveModel` |
| 51 | ModelDownloadStatusTests | 暂停只标记当前模型，其他模型不受影响 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `pausedOnlyAppliesToActiveModel` |
| 52 | ModelDownloadStatusTests | 失败只标记当前模型，已下载模型保持已下载 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `failedOnlyAppliesToActiveModel` |
| 53 | ModelDownloadStatusTests | 异常进度被限制在 0...1 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `progressIsClamped` |
| 54 | ModelDownloadStatusTests | 未下载模型没有百分比文案 | — | 执行该用例 | 断言成立 | P2 | ✅ 已覆盖 | `nonProgressStatesHaveNoPercent` |
| 55 | ModelDownloadStatusTests | 选择器订阅下载器，状态变化立即反映到模型列表 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `viewModelTracksDownloaderState` |
| 56 | ModelDownloadStatusTests | 不支持下载的供应商不展示下载角标 | — | 执行该用例 | 断言成立 | P2 | ✅ 已覆盖 | `providerWithoutDownloadingHasNoBadge` |
| 57 | Pending download selection | 未下载模型挂起确认，不写入选择也不开始下载 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `undownloadedModelRequestsConfirmation` |
| 58 | Pending download selection | 下载失败的模型重新确认（需要重试下载） | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `failedModelRequestsConfirmation` |
| 59 | Pending download selection | 已下载模型直接切换，不弹确认 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `downloadedModelSelectsImmediately` |
| 60 | Pending download selection | 下载中的模型直接切换（已在拉取，不再重复确认） | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `downloadingModelSelectsImmediately` |
| 61 | Pending download selection | 暂停中的模型直接切换（续传由下载器负责） | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `pausedModelSelectsImmediately` |
| 62 | Pending download selection | 远程供应商没有下载概念，直接切换 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `remoteProviderSelectsImmediately` |
| 63 | Pending download selection | 确认后先切换再开始下载，并清空待确认项 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `confirmSwitchesAndStartsDownload` |
| 64 | Pending download selection | 取消后既不切换也不下载 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `cancelKeepsSelectionAndSkipsDownload` |
| 65 | Pending download selection | 没有待确认项时确认是空操作 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `confirmWithoutPendingDoesNothing` |
| 66 | Pending download selection | 确认文案带体积，缺体积时退回无体积版本 | — | 执行该用例 | 断言成立 | P2 | ✅ 已覆盖 | `pendingMessageReflectsKnownSize` |
| 67 | Pending download selection | 下载确认相关词条在编译产物里都有译文 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `downloadConfirmationKeysAreTranslated` |
| 68 | 模型速度统计 | 加载后按供应商与模型查询速度统计 | Stub 返回 alpha-model 的速度统计 | 调用 `loadModelSpeedStats` 后查询 `speedStat` | 命中项返回 42.5 tok/s 与 3 个样本，未命中项返回 nil | P1 | ✅ 已覆盖 | `loadsAndLooksUpSpeedStats` |
| 69 | 模型速度统计 | messages 缺失时速度不可用且不崩溃 | 不注入 `MessageManaging` | 调用 `loadModelSpeedStats` 与 `speedStat` | 快照为空，查询返回 nil | P0 | ✅ 已覆盖 | `missingMessageManagerYieldsEmptyStats` |
| 70 | 模型速度统计 | 速度查询窗口为最近 30 天 | — | 读取 `speedWindow` | 等于 30 天的秒数 | P1 | ✅ 已覆盖 | `speedWindowIsThirtyDays` |

> 说明：全部 **70 条场景**已在本包 `swift test` 中实跑通过。
> 用例名与描述取自 `Tests/` 下的真实 `@Test` 声明，改动测试时须同步本表。

## 覆盖率统计

- P0: 已覆盖 9 / 9
- P1: 已覆盖 58 / 58
- P2: 已覆盖 3 / 3
- **合计: 70 / 70**（仅表示清单场景，非源码覆盖率）

## 优先级说明

- **P0**: 描述/名称含崩溃、泄漏、截断、丢失、竞态、超时、必须、不得、重试等失效类信号的用例（9 条）
- **P1**: 其余功能性用例（58 条）
- **P2**: 稳定常量、占位、文案、空集合等边界用例（3 条）

## 跨平台说明

- Package 声明: macOS 14+, iOS 17+
- 70 条用例位于 `Tests/`，需在目标平台执行 `swift test`
- 本地化用例依赖 SwiftBuild 编译出的 `.xcstrings`，需确认 `en` 与四种中文变体 `.lproj` 均已产出

## 测试执行

```bash
cd Packages/PluginModelSelector
swift test
```

## 维护规则

1. **新增公开 API** → 先在 TestPlan 登记测试用例，再写实现
2. **Bug 修复** → 追加回归用例，标注触发条件
3. **删除用例** → 在 commit message 说明理由
4. **状态同步** → 实现后更新 TestPlan，标记 ✅ 并填写测试方法名
5. **改名同步** → 重命名 `@Test` 函数后必须同步本表，否则 `Scripts/verify-testplan.py` 会报「登记方法在源码不存在」
