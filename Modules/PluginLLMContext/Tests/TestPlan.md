# TestPlan — PluginLLMContext

## 包概述

PluginLLMContext 是 LumiChat 的上下文插件（压缩、微压缩、上下文弹窗与账本）。
当前测试只覆盖微压缩及其 provider 接线与账本持久化，共 15 条用例；压缩主链路仍由集成使用验证。

平台: macOS 14+, iOS 17+
测试文件: 3 个，用例总数: 15

## 关键行为契约（实现约定，非协议要求）

- **Microcompaction**（10 条）：零成本清理只作用于白名单工具结果，保留最近 5 条，
  仅在闲置 ≥ 60 分钟或压缩临界区触发，收益不足 256 token 时放弃。
- **LLMContextProvider 微压缩接线**（4 条）：空闲会话清理后返回清理结果；活跃会话
  不改写；账本按源历史去重且只记清理量；预热模式不记账。
- **AuxiliaryUsageStore**（1 条）：微压缩账本的清理量与避免压缩标记可持久化读回。

## 测试用例清单

| ID | 类别 | 描述 | 前置条件 | 操作步骤 | 预期结果 | 优先级 | 状态 | 测试方法 |
|----|------|------|----------|----------|----------|------|------|----------|
| 1 | Microcompaction | 触发点取硬阈值九折与两千 token 缓冲中的较小值 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `triggerLimitUsesRatioAndBufferMinimum` |
| 2 | Microcompaction | 清理保留最近五个工具结果，配对关系与消息结构不变 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `clearingKeepsLatestFiveToolResults` |
| 3 | Microcompaction | 用户与助手内容以及非白名单工具结果保持原样 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `nonEligibleContentIsUntouched` |
| 4 | Microcompaction | 活跃会话未进入压缩临界区时不做清理 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `activeWarmSessionBelowZoneDoesNothing` |
| 5 | Microcompaction | 闲置超过一小时的会话即使未到临界区也会清理 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `idleSessionClearsBelowZone` |
| 6 | Microcompaction | 活跃会话进入压缩临界区时清理 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `imminentCompactionZoneClearsActiveSession` |
| 7 | Microcompaction | 清理收益低于最低阈值时放弃本次清理 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `minimumSavingsGuardSkipsTinyWins` |
| 8 | Microcompaction | 清理把上下文压回硬阈值以内时标记为避免了本轮压缩 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `crossingHardLimitReportsAvoidedCompaction` |
| 9 | Microcompaction | 已清理的占位内容不会重复计数 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `alreadyClearedContentIsNotRecounted` |
| 10 | Microcompaction | 账本记录携带清理量与避免压缩标记，且不计入花费 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `ledgerEntryRecordsClearingFacts` |
| 11 | AuxiliaryUsageStore | 微压缩账本字段可持久化并读回 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `microcompactionFieldsRoundTrip` |
| 12 | LLMContextProvider | 空闲会话的 prepareContext 返回已清理的工具结果 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `prepareContextAppliesMicrocompactionToIdleHistory` |
| 13 | LLMContextProvider | 活跃会话的 prepareContext 不改写历史也不记账 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `prepareContextLeavesWarmSessionUntouched` |
| 14 | LLMContextProvider | 微压缩账本按源历史去重，只记一次并携带避免压缩标记 | — | 执行该用例 | 断言成立 | P0 | ✅ 已覆盖 | `microcompactionLedgerIsRecordedOnce` |
| 15 | LLMContextProvider | 预热模式的 prepareContext 不写微压缩账本 | — | 执行该用例 | 断言成立 | P1 | ✅ 已覆盖 | `prewarmDoesNotRecordMicrocompactionLedger` |

> 说明：全部 **15 条场景**已在本包 `swift test --filter PluginLLMContextTests` 中实跑通过。
> 用例名与描述取自 `Tests/` 下的真实 `@Test` 声明，改动测试时须同步本表。

## 覆盖率统计

- P0: 已覆盖 8 / 8
- P1: 已覆盖 7 / 7
- P2: 已覆盖 0 / 0
- **合计: 15 / 15**（仅表示清单场景，非源码覆盖率）

## 测试执行

```bash
cd Modules/PluginLLMContext && swift test
```
