import Foundation
import ProviderConversation
import ProviderMessage
import Testing
@testable import PluginConversationBehavior

/// 「用户中途调整推理强度 → 会话时间线插入一条时间线消息」的行为（#1325）。
///
/// 这组用例钉死三件事：
/// 1. 事件载荷可被时间线渲染器识别，且永不回流 LLM 上下文；
/// 2. 正文在写入时本地化并持久化，off 用显式哨兵表达；
/// 3. 边界正确：没有会话、值未变、首条用户消息之前都不写。
@MainActor
@Suite(.serialized)
struct ReasoningEffortTimelineTests {

    /// 记录插入消息、并可预置历史消息的替身。
    private final class StubMessageManager: MessageManaging {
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

    private func userMessage(in conversationID: UUID) -> Message {
        Message(conversationID: conversationID, role: .user, content: "你好")
    }

    // MARK: - Builder

    @Test("构建消息：结构化 from/to 原始码、渲染标识与渲染器 ID")
    func builderCarriesFromToCodes() {
        let conversationID = UUID()
        let message = ReasoningEffortTimeline.message(
            conversationID: conversationID,
            from: .high,
            to: .max,
            resolve: { $0 }
        )

        #expect(message.role == .system)
        #expect(message.metadata[MessageTimelineEvent.metadataKey] == MessageTimelineEvent.reasoningEffortChanged)
        #expect(message.metadata[MessageTimelineEvent.reasoningEffortFromKey] == "high")
        #expect(message.metadata[MessageTimelineEvent.reasoningEffortToKey] == "max")
        #expect(message.renderKind == MessageTimelineEvent.reasoningEffortChangedRenderKind)
        #expect(message.preferredRendererID == "core-reasoning-effort-changed")
        #expect(MessageTimelineEvent.isTimelineEvent(message))
    }

    @Test("关闭思考以 off 哨兵写入 from/to 原始码")
    func builderUsesOffSentinel() {
        let conversationID = UUID()
        let turnedOff = ReasoningEffortTimeline.message(
            conversationID: conversationID,
            from: .high,
            to: nil,
            resolve: { $0 }
        )
        let turnedOn = ReasoningEffortTimeline.message(
            conversationID: conversationID,
            from: nil,
            to: .low,
            resolve: { $0 }
        )

        #expect(turnedOff.metadata[MessageTimelineEvent.reasoningEffortFromKey] == "high")
        #expect(turnedOff.metadata[MessageTimelineEvent.reasoningEffortToKey] == "off")
        #expect(turnedOn.metadata[MessageTimelineEvent.reasoningEffortFromKey] == "off")
        #expect(turnedOn.metadata[MessageTimelineEvent.reasoningEffortToKey] == "low")
    }

    @Test("正文在写入时本地化：档位切换与关闭各有可读摘要")
    func summaryTextLocalizedAtWriteTime() {
        #expect(
            ReasoningEffortTimeline.summaryText(from: .high, to: .max, resolve: { $0 })
                == "Reasoning effort: High → Max"
        )
        #expect(
            ReasoningEffortTimeline.summaryText(from: .high, to: nil, resolve: { $0 })
                == "Reasoning effort turned off"
        )
        #expect(
            ReasoningEffortTimeline.summaryText(from: nil, to: .low, resolve: { $0 })
                == "Reasoning effort: Off → Low"
        )

        let chinese: (String) -> String = { key in
            switch key {
            case "Reasoning effort: %@ → %@": "推理强度：%@ → %@"
            case "Reasoning effort turned off": "已关闭推理强度"
            case "High": "高"
            case "Max": "最高"
            case "Off": "关闭"
            default: key
            }
        }
        #expect(
            ReasoningEffortTimeline.summaryText(from: .high, to: .max, resolve: chinese)
                == "推理强度：高 → 最高"
        )
    }

    // MARK: - Recorder guards

    @Test("会话中途切换：写入一条带 from/to 的时间线消息")
    func recorderRecordsMidConversationChange() throws {
        let conversationID = UUID()
        let messages = StubMessageManager()
        messages.stored[conversationID] = [userMessage(in: conversationID)]
        let recorder = ReasoningEffortTimelineRecorder(messages: messages)

        recorder.record(conversationID: conversationID, from: .high, to: .max)

        let inserted = try #require(messages.inserted.first)
        #expect(messages.inserted.count == 1)
        #expect(inserted.conversationID == conversationID)
        #expect(inserted.message.metadata[MessageTimelineEvent.reasoningEffortFromKey] == "high")
        #expect(inserted.message.metadata[MessageTimelineEvent.reasoningEffortToKey] == "max")
    }

    @Test("值未变时不写：同档位重选与 off→off")
    func recorderSkipsUnchangedValue() {
        let conversationID = UUID()
        let messages = StubMessageManager()
        messages.stored[conversationID] = [userMessage(in: conversationID)]
        let recorder = ReasoningEffortTimelineRecorder(messages: messages)

        recorder.record(conversationID: conversationID, from: .high, to: .high)
        recorder.record(conversationID: conversationID, from: nil, to: nil)

        #expect(messages.inserted.isEmpty)
    }

    @Test("没有选中会话（New Chat 全局默认）时不写")
    func recorderSkipsWithoutSelectedConversation() {
        let messages = StubMessageManager()
        let recorder = ReasoningEffortTimelineRecorder(messages: messages)

        recorder.record(conversationID: nil, from: .high, to: .max)

        #expect(messages.inserted.isEmpty)
    }

    @Test("首条用户消息之前不写：时间线提示留给真实对话")
    func recorderSkipsBeforeFirstUserMessage() {
        let conversationID = UUID()
        let messages = StubMessageManager()
        messages.stored[conversationID] = [
            Message(conversationID: conversationID, role: .system, content: "系统提示"),
        ]
        let recorder = ReasoningEffortTimelineRecorder(messages: messages)

        recorder.record(conversationID: conversationID, from: .high, to: .max)

        #expect(messages.inserted.isEmpty)
    }

    @Test("开启与关闭两个方向都记录")
    func recorderRecordsOffTransitions() {
        let conversationID = UUID()
        let messages = StubMessageManager()
        messages.stored[conversationID] = [userMessage(in: conversationID)]
        let recorder = ReasoningEffortTimelineRecorder(messages: messages)

        recorder.record(conversationID: conversationID, from: .high, to: nil)
        recorder.record(conversationID: conversationID, from: nil, to: .low)

        #expect(messages.inserted.count == 2)
        #expect(messages.inserted[0].message.metadata[MessageTimelineEvent.reasoningEffortToKey] == "off")
        #expect(messages.inserted[1].message.metadata[MessageTimelineEvent.reasoningEffortFromKey] == "off")
    }

    @Test("消息管理器缺席时静默跳过，不影响偏好写入")
    func recorderWithoutMessageManagerDoesNothing() {
        let recorder = ReasoningEffortTimelineRecorder(messages: nil)
        recorder.record(conversationID: UUID(), from: .high, to: .max)
    }
}
