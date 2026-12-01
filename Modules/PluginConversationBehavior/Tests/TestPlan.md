# TestPlan — PluginConversationBehavior

## 包概述

PluginConversationBehavior 提供 Chat 会话行为类插件：会话语言（Response Language）
与推理强度（Reasoning Effort）。本包只负责把用户的偏好写入会话/全局存储，
并在合适的时机向会话时间线追加只读的界面事件。

平台: macOS 14+, iOS 17+
测试文件: 2 个，用例总数: 13

核心组件（源码目录）:
- `ConversationLanguagePlugin` / `ConversationReasoningPlugin`
- `Support/ReasoningEffortTimeline`（时间线消息构造）
- `Support/ReasoningEffortTimelineRecorder`（时间线写入边界）
- `Support/ReasoningMenuOptions` / `Support/ReasoningEffortLocalization`

## 公开 API

包内主要类型（按声明顺序抽取，供定位被测对象）:

- `ConversationLanguagePlugin` / `ConversationReasoningPlugin`
- `ReasoningOption`
- `ReasoningEffortTimeline`
- `ReasoningEffortTimelineRecorder`

## 关键行为契约（实现约定，非协议要求）

按测试模块归纳，改动对应模块时须保持既有断言成立:

- **Builder**（3 条）：由 `builderCarriesFromToCodes`、`builderUsesOffSentinel`、
  `summaryTextLocalizedAtWriteTime` 锁定——事件载荷必须带 `from`/`to` 原始码
  （关闭用显式 `off` 哨兵），正文在写入时本地化（**#905**），且
  `MessageTimelineEvent.isTimelineEvent` 必须识别它、永不回流 LLM 上下文（**#1325**）。
- **Recorder guards**（6 条）：由 `recorderRecordsMidConversationChange`、
  `recorderSkipsUnchangedValue`、`recorderSkipsWithoutSelectedConversation`、
  `recorderSkipsBeforeFirstUserMessage`、`recorderRecordsOffTransitions`、
  `recorderWithoutMessageManagerDoesNothing` 锁定——
  只有「真实会话 + 首个用户消息之后 + 值确实变化」才写一条事件。
- **Apply integration**（4 条）：由 `midConversationChangeWritesExactlyOneEvent`、
  `newChatChangeWritesNothing`、`unchangedSelectionWritesNothing`、
  `forkedConversationChangeStaysInFork` 锁定——从真实按钮入口 `apply(_:)` 出发，
  写偏好与写时间线两步必须串起来：一次调档恰好一条事件且 from/to 是真实前后值，
  New Chat 只有全局默认没有时间线，fork 新会话调档不污染源会话。

## 测试用例清单

| ID | 类别 | 描述 | 前置条件 | 操作步骤 | 预期结果 | 优先级 | 状态 | 测试方法 |
|----|------|------|----------|----------|----------|------|------|----------|
| 1 | Builder | 构建消息：结构化 from/to 原始码、渲染标识与渲染器 ID | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `builderCarriesFromToCodes` |
| 2 | Builder | 关闭思考以 off 哨兵写入 from/to 原始码 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `builderUsesOffSentinel` |
| 3 | Builder | 正文在写入时本地化：档位切换与关闭各有可读摘要 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `summaryTextLocalizedAtWriteTime` |
| 4 | Recorder guards | 会话中途切换：写入一条带 from/to 的时间线消息 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `recorderRecordsMidConversationChange` |
| 5 | Recorder guards | 值未变时不写：同档位重选与 off→off | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `recorderSkipsUnchangedValue` |
| 6 | Recorder guards | 没有选中会话（New Chat 全局默认）时不写 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `recorderSkipsWithoutSelectedConversation` |
| 7 | Recorder guards | 首条用户消息之前不写：时间线提示留给真实对话 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `recorderSkipsBeforeFirstUserMessage` |
| 8 | Recorder guards | 开启与关闭两个方向都记录 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `recorderRecordsOffTransitions` |
| 9 | Recorder guards | 消息管理器缺席时静默跳过，不影响偏好写入 | — | 执行该用例 | 断言成立 | P2 | ✅ 已覆盖 | `recorderWithoutMessageManagerDoesNothing` |

| 10 | Apply integration | 会话中途调档：恰好写一条事件，from/to 取自切换前后 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `midConversationChangeWritesExactlyOneEvent` |
| 11 | Apply integration | New Chat 调档只改全局默认，不写时间线 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `newChatChangeWritesNothing` |
| 12 | Apply integration | 重选同档位不写事件 | — | 执行该用例 | 断言成立 | P2 | ✅ 已覆盖 | `unchangedSelectionWritesNothing` |
| 13 | Apply integration | fork 出的新会话调档只写进新会话，源会话不受影响 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `forkedConversationChangeStaysInFork` |

> 说明：全部 **13 条场景**已在本包 `swift test` 中实跑通过。
> 用例名与描述取自 `Tests/` 下的真实 `@Test` 声明，改动测试时须同步本表。

## 覆盖率统计

- P0: 已覆盖 1 / 1
- P1: 已覆盖 10 / 10
- P2: 已覆盖 2 / 2
- **合计: 13 / 13**（仅表示清单场景，非源码覆盖率）

## 优先级说明

- **P0**: 描述/名称含崩溃、泄漏、截断、丢失、竞态、超时、必须、不得、重试等失效类信号的用例（1 条）
- **P1**: 其余功能性用例（10 条）
- **P2**: 稳定常量、占位、文案、空集合等边界用例（2 条）

## 跨平台说明

- Package 声明: macOS 14+, iOS 17+
- 13 条用例位于 `Tests/PluginConversationBehaviorTests/`，需在目标平台执行 `swift test`
- 本地化用例通过注入的 `resolve` 闭包验证，不依赖编译产物中的 `.lproj`

## 测试执行

```bash
cd Modules/PluginConversationBehavior
swift test
```

## 维护规则

1. **新增公开 API** → 先在 TestPlan 登记测试用例，再写实现
2. **Bug 修复** → 追加回归用例，标注触发条件
3. **删除用例** → 在 commit message 说明理由
4. **状态同步** → 实现后更新 TestPlan，标记 ✅ 并填写测试方法名
5. **改名同步** → 重命名 `@Test` 函数后必须同步本表，否则 `Scripts/verify-testplan.py` 会报「登记方法在源码不存在」
