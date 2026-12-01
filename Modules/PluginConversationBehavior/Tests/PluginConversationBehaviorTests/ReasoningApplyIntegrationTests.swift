import Foundation
import ProviderConversation
import ProviderMessage
import Testing
@testable import PluginConversationBehavior

/// 档位按钮 `apply(_:)` 与会话时间线的联动（#1325）。
///
/// 单元级用例已经钉住 recorder 的边界；这里从**真实按钮入口**出发，
/// 验证「写下偏好」与「写时间线」两步在那个入口上确实串起来了：
/// 1. 会话中途调档，恰好写一条事件，from/to 来自切换前后的真实值；
/// 2. New Chat（无选中会话）只改全局默认，没有时间线可写；
/// 3. 在 fork 出来的子会话里调档，只写进子会话，父会话不受影响。
@MainActor
@Suite(.serialized)
struct ReasoningApplyIntegrationTests {

    /// 记录插入消息、并可预置历史消息的替身。
    private final class RecordingMessageManager: MessageManaging {
        var stored: [UUID: [Message]] = [:]
        private(set) var inserted: [(message: Message, conversationID: UUID)] = []

        func messages(for conversationID: UUID) -> [Message] {
            stored[conversationID] ?? []
        }
        func messagesSnapshot(in conversationID: UUID) async -> [Message] {
            messages(for: conversationID)
        }
        func firstUserMessage(in conversationID: UUID) async -> Message? {
            messages(for: conversationID).first { $0.role == .user }
        }
        func messagesForLLM(in conversationID: UUID) async -> [Message] { [] }
        func messagePage(
            for conversationID: UUID,
            limit: Int,
            beforeMessageID: UUID?,
            includesToolMessages: Bool
        ) -> [Message] { [] }
        func messagePageAsync(
            for conversationID: UUID,
            limit: Int,
            beforeMessageID: UUID?,
            includesToolMessages: Bool
        ) async -> [Message] { [] }
        func hasEarlierMessages(
            for conversationID: UUID,
            beforeMessageID: UUID?,
            includesToolMessages: Bool
        ) -> Bool { false }
        func hasEarlierMessagesAsync(
            for conversationID: UUID,
            beforeMessageID: UUID?,
            includesToolMessages: Bool
        ) async -> Bool { false }
        func message(id: UUID, in conversationID: UUID) -> Message? { nil }
        func lastMessage(in conversationID: UUID) -> Message? {
            messages(for: conversationID).last
        }
        func messageCount(for conversationID: UUID) -> Int {
            messages(for: conversationID).count
        }
        func dailyMessageCounts(since: Date) -> [Date: Int] { [:] }
        func dailyMessageCountsAsync(since: Date) async -> [Date: Int] { [:] }
        func dailyTokenCounts(since: Date) -> [Date: Int] { [:] }
        func dailyTokenCountsAsync(since: Date) async -> [Date: Int] { [:] }
        func insertMessage(_ message: Message, to conversationID: UUID) {
            inserted.append((message, conversationID))
        }
        func updateMessage(id: UUID, in conversationID: UUID, content: String) {}
        func deleteMessage(id: UUID, in conversationID: UUID) {}
        func clearMessages(in conversationID: UUID) {}
        func updateToolCallResult(
            _ result: MessageToolResult,
            toolCallID: String,
            assistantMessageID: UUID,
            in conversationID: UUID,
            authorizationState: String?
        ) {}
    }

    private func makeButton(
        conversations: any ConversationManaging,
        messages: RecordingMessageManager
    ) -> ReasoningActionBarButton {
        ReasoningActionBarButton(
            conversations: conversations,
            toast: nil,
            llm: nil,
            recorder: ReasoningEffortTimelineRecorder(messages: messages)
        )
    }

    private func seedConversation(
        in conversations: DefaultConversationManager
    ) throws -> UUID {
        let id = try conversations.createConversation(
            title: nil,
            projectPath: nil,
            providerID: nil,
            modelName: nil
        )
        conversations.selectConversation(id: id)
        return id
    }

    @Test("会话中途调档：恰好写一条事件，from/to 取自切换前后")
    func midConversationChangeWritesExactlyOneEvent() throws {
        let conversations = DefaultConversationManager()
        let conversationID = try seedConversation(in: conversations)
        conversations.setReasoningEffort(.high, for: conversationID)

        let messages = RecordingMessageManager()
        messages.stored[conversationID] = [
            Message(conversationID: conversationID, role: .user, content: "你好"),
        ]
        makeButton(conversations: conversations, messages: messages).apply(.effort(.max))

        #expect(messages.inserted.count == 1, "一次调档只应写一条时间线事件")
        let entry = try #require(messages.inserted.first)
        #expect(entry.conversationID == conversationID)
        #expect(entry.message.metadata[MessageTimelineEvent.metadataKey] == MessageTimelineEvent.reasoningEffortChanged)
        #expect(entry.message.metadata[MessageTimelineEvent.reasoningEffortFromKey] == "high")
        #expect(entry.message.metadata[MessageTimelineEvent.reasoningEffortToKey] == "max")
        #expect(
            entry.message.content == ReasoningEffortTimeline.summaryText(from: .high, to: .max),
            "正文必须是写入时本地化的真实摘要"
        )
        #expect(MessageTimelineEvent.isTimelineEvent(entry.message), "事件不得回流 LLM 上下文")
        #expect(conversations.reasoningEffortOptional(for: conversationID) == .max)
    }

    @Test("New Chat 调档只改全局默认，不写时间线")
    func newChatChangeWritesNothing() {
        let conversations = DefaultConversationManager()
        let messages = RecordingMessageManager()
        makeButton(conversations: conversations, messages: messages).apply(.effort(.medium))

        #expect(messages.inserted.isEmpty, "没有选中会话就没有时间线可落")
        #expect(conversations.globalReasoningEffort == .medium)
    }

    @Test("重选同档位不写事件")
    func unchangedSelectionWritesNothing() throws {
        let conversations = DefaultConversationManager()
        let conversationID = try seedConversation(in: conversations)
        conversations.setReasoningEffort(.high, for: conversationID)

        let messages = RecordingMessageManager()
        messages.stored[conversationID] = [
            Message(conversationID: conversationID, role: .user, content: "你好"),
        ]
        makeButton(conversations: conversations, messages: messages).apply(.effort(.high))

        #expect(messages.inserted.isEmpty)
    }

    @Test("fork 出的新会话调档只写进新会话，源会话不受影响")
    func forkedConversationChangeStaysInFork() throws {
        let conversations = DefaultConversationManager()
        let sourceID = try seedConversation(in: conversations)
        conversations.setReasoningEffort(.high, for: sourceID)

        // 与 ConversationForkCoordinator 一致：fork 是顶层新会话，
        // 沿用源会话的档位，然后选中新会话。
        let forkID = try conversations.createConversation(
            title: "fork",
            projectPath: nil,
            providerID: nil,
            modelName: nil
        )
        conversations.setReasoningEffort(.high, for: forkID)
        conversations.selectConversation(id: forkID)

        let messages = RecordingMessageManager()
        messages.stored[forkID] = [
            Message(conversationID: forkID, role: .user, content: "从 fork 继续"),
        ]
        makeButton(conversations: conversations, messages: messages).apply(.effort(.low))

        #expect(messages.inserted.count == 1)
        #expect(messages.inserted.allSatisfy { $0.conversationID == forkID })
        #expect(conversations.reasoningEffortOptional(for: forkID) == .low)
        #expect(
            conversations.reasoningEffortOptional(for: sourceID) == .high,
            "源会话的档位不应被 fork 新会话的调档改写"
        )
    }
}
