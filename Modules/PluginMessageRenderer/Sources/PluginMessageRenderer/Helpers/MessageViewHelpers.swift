import KitAgentTool
import KernelCore
import LumiLocalizationKit
import LumiUI
import KitMarkdown
import ProviderConversation
import ProviderMessage
import ProviderMessageRendering
import ProviderMessageSender
import ProviderToolManager
import AppKit
import LumiUI

enum MessageViewHelpers {
    static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    static func formatTimestamp(_ date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    /// Human-readable tool-call duration.
    ///
    /// Three tiers: <1s → milliseconds, <60s → one-decimal seconds, else "Xm Ys".
    /// Centralized here (was duplicated privately in two views).
    static func formatDuration(_ duration: TimeInterval) -> String {
        if duration < 1 {
            return "\(Int(duration * 1000))ms"
        }
        if duration < 60 {
            return String(format: "%.1fs", duration)
        }
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return "\(minutes)m \(seconds)s"
    }

    /// Format a duration given in milliseconds (e.g. `latencyMs`) into a
    /// human-readable string. Delegates to `formatDuration` on seconds.
    static func formatMilliseconds(_ ms: Double) -> String {
        formatDuration(ms / 1000.0)
    }

    /// Pretty-print a tool-call's JSON argument string.
    ///
    /// Returns `nil` for empty / `"{}"`; otherwise a sorted,
    /// pretty-printed representation. Invalid but non-empty payloads are
    /// returned verbatim so the user can still inspect malformed/legacy calls.
    static func formatToolCallArguments(_ arguments: String) -> String? {
        var trimmed = arguments.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "{}" else {
            return nil
        }

        // 兼容旧版本流式累积产生的 `{}{...}`：前面的 `{}` 只是“尚无参数”
        // 占位符，不能作为真实调用参数的一部分展示。
        if trimmed.hasPrefix("{}") {
            let remainder = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if remainder.first == "{" || remainder.first == "[" {
                trimmed = remainder
            }
        }

        guard let data = trimmed.data(using: .utf8),
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return trimmed
        }
        if let prettyData = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.prettyPrinted, .sortedKeys]),
           let prettyString = String(data: prettyData, encoding: .utf8) {
            return prettyString
        }
        return trimmed
    }

    static func metadataItems(for message: Message) -> [String] {
        var items: [String] = []
        if let providerID = message.providerID, !providerID.isEmpty {
            items.append(providerID)
        }
        if let cacheHitRate = cacheHitRateItem(for: message) {
            items.append(cacheHitRate)
        }
        return items
    }

    static func cacheHitRateItem(for message: Message) -> String? {
        guard let cached = intMetadata(message, MessageTokenMetadata.cachedInputKey),
              cached > 0
        else {
            return nil
        }

        let total = intMetadata(message, MessageTokenMetadata.cacheTotalInputKey)
            ?? intMetadata(message, MessageTokenMetadata.inputKey)
            ?? 0
        guard total > 0 else { return nil }

        let percentage = min(100.0, max(0.0, (Double(cached) / Double(total)) * 100.0))
        return "cache \(String(format: "%.0f", percentage))%"
    }

    private static func intMetadata(_ message: Message, _ key: String) -> Int? {
        guard let raw = message.metadata[key] else { return nil }
        return Int(raw)
    }

    /// 进程级缓存:`NSFullUserName()` 走目录服务查询,历史上每次 body 求值
    /// (每个用户行、每次滚动重物化)都重跑一次;用户名在进程生命周期内不变。
    private static let cachedUserDisplayName: String = {
        let fullName = NSFullUserName()
        return fullName.isEmpty ? NSUserName() : fullName
    }()

    static func userDisplayName() -> String {
        cachedUserDisplayName
    }

    static func avatarKind(for role: MessageRole) -> ChatAvatarKind {
        switch role {
        case .user: .user
        case .assistant: .assistant
        case .tool: .tool
        case .system: .system
        case .error: .error
        case .status: .status
        }
    }

    static func headerTitle(for message: Message) -> String {
        switch message.role {
        case .user: return userDisplayName()
        case .assistant:
            if let modelName = message.modelName, !modelName.isEmpty {
                // - Important: 模型 id 必须**逐字**展示，不做任何改写（去日期后缀、
                //   缩写、大小写归一化等）。消息头与模型选择框是用户用来相互比对
                //   的两个面：一旦这里改写，`deepseek-v4.1-flash-1017` 会被显示成
                //   `deepseek-v4.1-flash`——而后者在同一个供应商里往往是另一个真实
                //   模型，用户看到的就是「我明明选的是 A，消息头却写着 B」。
                //   模型 id 的字符串空间不属于我们，任何启发式都可能撞上合法 id。
                return modelName
            }
            return "Lumi"
        case .tool: return "Tool"
        case .system: return "System"
        case .error: return "Error"
        case .status: return "Status"
        }
    }

    static func copyContent(for message: Message) -> String {
        if message.content.isEmpty {
            rawDescription(for: message)
        } else {
            message.content
        }
    }

    static func rawDescription(for message: Message) -> String {
        [
            "id: \(message.id.uuidString)",
            "role: \(message.role.rawValue)",
            "provider: \(message.providerID ?? "-")",
            "model: \(message.modelName ?? "-")",
            "renderKind: \(message.renderKind ?? "-")",
            "toolCallID: \(message.toolCallID ?? "-")",
            "rawError: \(message.rawErrorDetail ?? "-")",
            "metadata: \(message.metadata)",
        ].joined(separator: "\n")
    }
}
