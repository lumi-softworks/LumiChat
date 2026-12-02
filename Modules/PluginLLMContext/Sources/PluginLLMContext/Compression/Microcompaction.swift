import Foundation
import ProviderLLMContext
import ProviderMessage

/// 零 LLM 成本的微压缩：把过期工具输出替换成固定占位符。
///
/// 工具输出是上下文膨胀的首要来源，而它们大多在几步之后就不再被引用。在
/// 合适的时机原地清理，可以推迟甚至免除一次真正的 LLM 压缩调用。
///
/// 原地改写历史会让供应商前缀缓存失效（#1160 / #1319），因此只在缓存已经
/// 冷却或压缩即将发生时执行：会话闲置超过一小时，或用量进入硬阈值前的
/// 临界区。活跃会话的普通回合不做任何改写。
enum Microcompaction {
    /// 保留最近 5 个工具结果原样（对齐 ZCode 的 microcompact）。
    nonisolated static let preservedToolResultCount = 5
    /// 会话闲置超过该时长视为缓存已冷却，可安全改写前缀。
    nonisolated static let idleInterval: TimeInterval = 60 * 60
    /// 清理收益低于该 token 数时不值得改写前缀。
    nonisolated static let minimumSavedTokens = 256
    /// 过期工具输出的固定占位正文。
    nonisolated static let placeholder = "[Old tool result content cleared]"

    /// 允许清理的工具：只读查询与编辑/写入确认，输出可丢弃且不会破坏当前推理。
    ///
    /// 未知工具（包括第三方 MCP 工具）一律不碰：无法判断其输出是否仍被依赖。
    nonisolated static let eligibleToolNames: Set<String> = [
        "read_file",
        "read_image",
        "ls",
        "glob",
        "run_command",
        "web_fetch",
        "web_search",
        "edit_file",
        "write_file",
        "search_context",
        "context_status",
        "decompress_context",
    ]

    /// 微压缩的触发点（token）。取硬阈值的九折与「硬阈值前 2000 token」
    /// 中的较小值：既留出比例空间，也保证小窗口下至少有一圈缓冲。
    nonisolated static func triggerLimit(hardLimit: Int) -> Int {
        max(min(Int(Double(hardLimit) * 0.9), hardLimit - 2_000), 0)
    }

    /// 一次微压缩的结果。
    struct Outcome: Equatable {
        /// 清理后的消息（结构、ID 与配对关系不变，只有工具结果正文被替换）。
        let messages: [Message]
        /// 被清理的工具结果条数。
        let clearedResultCount: Int
        /// 估算节省的 token 数。
        let clearedTokensSaved: Int
        /// 清理后的估算 token 数。
        let remainingEstimate: Int
    }

    /// 判断是否触发微压缩，并在触发时返回清理后的消息。
    ///
    /// - Parameters:
    ///   - history: 可发送给模型的完整历史。
    ///   - estimatedTokens: 当前（含校准倍率的）估算用量，用于判断临界区。
    ///   - hardLimit: 硬阈值 token 数。
    ///   - lastActivity: 会话最后一次活动时间；`nil` 视为缓存已冷却。
    ///   - now: 当前时间，注入以便测试。
    nonisolated static func apply(
        to history: [Message],
        estimatedTokens: Int,
        hardLimit: Int,
        lastActivity: Date?,
        now: Date
    ) -> Outcome? {
        let isIdle = lastActivity.map { now.timeIntervalSince($0) >= idleInterval } ?? true
        let isImminent = estimatedTokens >= triggerLimit(hardLimit: hardLimit)
        guard isIdle || isImminent else { return nil }

        let namesByCallID = toolNames(byCallID: history)
        let toolIndices = history.indices.filter { history[$0].role == .tool }
        let protectedIndices = Set(toolIndices.suffix(preservedToolResultCount))

        var cleared = history
        var clearedResultCount = 0
        for index in toolIndices where !protectedIndices.contains(index) {
            let message = history[index]
            guard message.content != placeholder,
                  !message.content.isEmpty,
                  let callID = message.toolCallID,
                  let toolName = namesByCallID[callID],
                  eligibleToolNames.contains(toolName) else {
                continue
            }
            cleared[index].content = placeholder
            clearedResultCount += 1
        }

        guard clearedResultCount > 0 else { return nil }

        let remainingEstimate = LLMContextTokenEstimator.estimate(messages: cleared)
        let saved = LLMContextTokenEstimator.estimate(messages: history) - remainingEstimate
        guard saved >= minimumSavedTokens else { return nil }

        return Outcome(
            messages: cleared,
            clearedResultCount: clearedResultCount,
            clearedTokensSaved: saved,
            remainingEstimate: remainingEstimate
        )
    }

    /// 构造一条微压缩账本记录：只记录清理量与是否避免压缩，不记花费。
    nonisolated static func ledgerEntry(
        conversationID: UUID,
        providerID: String?,
        modelName: String?,
        sourceLastMessageID: UUID?,
        clearedTokenCount: Int,
        avoidedCompaction: Bool,
        date: Date = Date()
    ) -> LLMAuxiliaryUsageEntry {
        LLMAuxiliaryUsageEntry(
            conversationID: conversationID,
            purpose: .microcompaction,
            providerID: providerID,
            modelName: modelName,
            inputTokenCount: nil,
            outputTokenCount: nil,
            isEstimated: false,
            date: date,
            sourceLastMessageID: sourceLastMessageID,
            clearedTokenCount: clearedTokenCount,
            avoidedCompaction: avoidedCompaction
        )
    }

    /// 工具调用 ID → 工具名。工具结果消息自身不带名字，只能沿助手声明回查。
    nonisolated private static func toolNames(byCallID history: [Message]) -> [String: String] {
        var names: [String: String] = [:]
        for message in history where message.role == .assistant {
            for call in message.toolCalls ?? [] {
                names[call.id] = call.name
            }
        }
        return names
    }
}
