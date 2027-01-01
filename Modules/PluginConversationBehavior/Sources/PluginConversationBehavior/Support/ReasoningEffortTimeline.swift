import Foundation
import ProviderConversation
import ProviderMessage

/// 构造「用户中途调整推理强度」时间线消息的辅助工具（#1325）。
///
/// 消息带时间线事件元数据，由 `core-reasoning-effort-changed` 渲染器展示，
/// 且不进入 LLM 上下文（`MessageTimelineEvent.isTimelineEvent` 会过滤它）。
///
/// 正文给出一句可读摘要，结构化数据（旧/新档位原始码）放在 metadata 里，
/// 「关闭」用显式 `off` 哨兵表达，这样 off 与 off 之间的语义也可区分。
enum ReasoningEffortTimeline {
    /// 渲染器 ID，与渲染插件注册的 `MessageRendererItem.id` 保持一致。
    static let rendererID = "core-reasoning-effort-changed"

    /// 档位原始码；`nil`（关闭）写成显式 `off` 哨兵。
    static func code(for effort: ReasoningEffort?) -> String {
        effort?.rawValue ?? MessageTimelineEvent.reasoningEffortOff
    }

    /// 构造一条推理强度变更时间线消息。
    static func message(
        conversationID: UUID,
        from: ReasoningEffort?,
        to: ReasoningEffort?,
        resolve: (String) -> String = { pluginLocalization.string($0) }
    ) -> Message {
        Message(
            conversationID: conversationID,
            role: .system,
            content: summaryText(from: from, to: to, resolve: resolve),
            metadata: [
                MessageTimelineEvent.metadataKey: MessageTimelineEvent.reasoningEffortChanged,
                MessageTimelineEvent.reasoningEffortFromKey: code(for: from),
                MessageTimelineEvent.reasoningEffortToKey: code(for: to),
            ],
            renderKind: MessageTimelineEvent.reasoningEffortChangedRenderKind,
            preferredRendererID: rendererID
        )
    }

    /// 消息正文的可读摘要。
    ///
    /// 档位名称复用弹层的本地化标签（#918）；文案随写入时界面语言本地化
    /// （#905），消息正文会持久化，因此只在写入时解析一次。
    static func summaryText(
        from: ReasoningEffort?,
        to: ReasoningEffort?,
        resolve: (String) -> String = { pluginLocalization.string($0) }
    ) -> String {
        guard let to else {
            return resolve("Reasoning effort turned off")
        }
        let source = from?.localizedDisplayName(resolve: resolve) ?? resolve("Off")
        return String(format: resolve("Reasoning effort: %@ → %@"), source, to.localizedDisplayName(resolve: resolve))
    }
}

/// 把「用户中途调整推理强度」写进当前会话的时间线。
///
/// ## 触发时机
///
/// 由推理按钮在**偏好真正写入之后**调用，与模型切换记录器同构；
/// fork 继承直接调用 `ConversationManaging` 的 setter，不经过这里，
/// 因此不会为继承产生时间线噪音。
///
/// ## 边界
///
/// - 没有选中会话（New Chat 全局默认）不插入；
/// - 前后值相同（含 off→off）不插入；
/// - 会话还没有用户消息不插入：对话开始前 chip + toast 已经足够；
/// - 插入失败只记日志——`MessageManaging.insertMessage` 不抛错，
///   记录器保持不抛，绝不影响偏好写入本身。
@MainActor
final class ReasoningEffortTimelineRecorder {
    private let messages: (any MessageManaging)?

    init(messages: (any MessageManaging)?) {
        self.messages = messages
    }

    /// 记录一次推理强度变更。
    ///
    /// - Parameters:
    ///   - conversationID: 目标会话；`nil` 表示 New Chat 的全局默认变更。
    ///   - from: 变更前的档位（`nil` 为关闭）。
    ///   - to: 变更后的档位（`nil` 为关闭）。
    func record(conversationID: UUID?, from: ReasoningEffort?, to: ReasoningEffort?) {
        guard let conversationID, let messages else { return }
        guard ReasoningEffortTimeline.code(for: from) != ReasoningEffortTimeline.code(for: to) else {
            return
        }
        guard messages.messages(for: conversationID).contains(where: { $0.role == .user }) else {
            return
        }

        messages.insertMessage(
            ReasoningEffortTimeline.message(conversationID: conversationID, from: from, to: to),
            to: conversationID
        )
    }
}
