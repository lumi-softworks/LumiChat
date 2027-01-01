# TestPlan — PluginSkill

## 包概述

PluginSkill 技能插件：负责技能管理 UI、Skill 工具与 `willSendToLLM` 技能列表注入。外部 Agent 托管模式下技能按钮隐藏且钩子跳过注入。

平台: macOS 14+, iOS 17+
测试文件: 1 个，用例总数: 2

## 测试用例清单

| ID | 类别 | 描述 | 前置条件 | 操作步骤 | 预期结果 | 优先级 | 状态 | 测试方法 |
|----|------|------|----------|----------|----------|------|------|----------|
| 1 | SkillInjectionHook | 外部 Agent 托管模式跳过 Skill 注入且不读取技能列表 | 注册 1 个技能贡献，请求 executionMode 为 externalAgent | 调用 SkillInjectionHook.apply | messages 原样返回且 allSkills 未被调用 | P1 | ✅ 已覆盖 | `externalAgentSkipsSkillInjection` |
| 2 | SkillInjectionHook | 原生模式仍正常注入 Skill 列表 | 注册 1 个技能贡献，请求 executionMode 为 native | 调用 SkillInjectionHook.apply | 消息首部新增一条 system 技能提示词且 allSkills 调用一次 | P1 | ✅ 已覆盖 | `nativeModeStillInjectsSkills` |

> 说明：全部 **2 条场景**已在本包 `swift test` 中实跑通过。
> 用例名与描述取自 `Tests/` 下的真实 `@Test` 声明，改动测试时须同步本表。

## 覆盖率统计

- P0: 已覆盖 0 / 0
- P1: 已覆盖 2 / 2
- P2: 已覆盖 0 / 0
- **合计: 2 / 2**（仅表示清单场景，非源码覆盖率）

## 优先级说明

- **P0**: 描述/名称含崩溃、泄漏、截断、丢失、竞态、超时、必须、不得、重试等失效类信号的用例（0 条）
- **P1**: 其余功能性用例（2 条）
- **P2**: 稳定常量、占位、文案、空集合等边界用例（0 条）

## 跨平台说明

- Package 声明: macOS 14+, iOS 17+
- 2 条用例位于 `Tests/`，需在目标平台执行 `swift test`

## 维护规则

1. **新增公开 API** → 先在 TestPlan 登记测试用例，再写实现
2. **Bug 修复** → 追加回归用例，标注触发条件
3. **删除用例** → 在 commit message 说明理由
4. **状态同步** → 实现后更新 TestPlan，标记 ✅ 并填写测试方法名
