import Foundation
import ProviderLLMContext
import ProviderMessage
import Testing
@testable import PluginLLMContext

struct MicrocompactionTests {
    @Test("触发点取硬阈值九折与两千 token 缓冲中的较小值")
    func triggerLimitUsesRatioAndBufferMinimum() {
        #expect(Microcompaction.triggerLimit(hardLimit: 30_000) == 27_000)
        #expect(Microcompaction.triggerLimit(hardLimit: 10_000) == 8_000)
        #expect(Microcompaction.triggerLimit(hardLimit: 20_000) == 18_000)
        #expect(Microcompaction.triggerLimit(hardLimit: 1_000) == 0)
    }

    @Test("清理保留最近五个工具结果，配对关系与消息结构不变")
    func clearingKeepsLatestFiveToolResults() throws {
        let conversation = makeConversation(toolResultCount: 8, contentLength: 1_200)
        let now = Date()

        let outcome = try #require(Microcompaction.apply(
            to: conversation.messages,
            estimatedTokens: 10_000,
            hardLimit: 100_000,
            lastActivity: now.addingTimeInterval(-2 * 60 * 60),
            now: now
        ))

        #expect(outcome.clearedResultCount == 3)
        #expect(outcome.clearedTokensSaved >= Microcompaction.minimumSavedTokens)
        #expect(outcome.remainingEstimate < 10_000)

        let toolIndices = conversation.messages.indices.filter {
            conversation.messages[$0].role == .tool
        }
        for (offset, index) in toolIndices.enumerated() {
            let original = conversation.messages[index]
            let cleared = outcome.messages[index]
            #expect(cleared.id == original.id)
            #expect(cleared.toolCallID == original.toolCallID)
            if offset < 3 {
                #expect(cleared.content == Microcompaction.placeholder)
            } else {
                #expect(cleared.content == original.content)
            }
        }
        #expect(outcome.messages.count == conversation.messages.count)
    }

    @Test("用户与助手内容以及非白名单工具结果保持原样")
    func nonEligibleContentIsUntouched() throws {
        let now = Date()
        var messages: [Message] = [
            makeMessage(role: .user, content: "用户原文必须保留"),
            makeMessage(role: .assistant, content: "助手推理必须保留", reasoning: "内部推理"),
        ]
        // 一条较早的可清理结果，保证本次确实发生了清理。
        let eligibleCallID = "call-eligible"
        messages.append(makeMessage(
            role: .assistant,
            content: "",
            toolCalls: [MessageToolCall(id: eligibleCallID, name: "read_file", arguments: "{}")]
        ))
        messages.append(makeMessage(
            role: .tool,
            content: String(repeating: "a", count: 1_200),
            toolCallID: eligibleCallID
        ))
        // 一条较早但不在白名单的工具结果。
        let blockedCallID = "call-blocked"
        messages.append(makeMessage(
            role: .assistant,
            content: "",
            toolCalls: [MessageToolCall(id: blockedCallID, name: "stop_background_task", arguments: "{}")]
        ))
        let blockedContent = String(repeating: "b", count: 1_200)
        messages.append(makeMessage(role: .tool, content: blockedContent, toolCallID: blockedCallID))
        // 最近五个结果受保护。
        let recent = (0..<5).map { index -> (Message, Message) in
            let callID = "call-recent-\(index)"
            return (
                makeMessage(
                    role: .assistant,
                    content: "",
                    toolCalls: [MessageToolCall(id: callID, name: "read_file", arguments: "{}")]
                ),
                makeMessage(
                    role: .tool,
                    content: String(repeating: "c", count: 1_200),
                    toolCallID: callID
                )
            )
        }
        for pair in recent {
            messages.append(pair.0)
            messages.append(pair.1)
        }

        let outcome = try #require(Microcompaction.apply(
            to: messages,
            estimatedTokens: 10_000,
            hardLimit: 100_000,
            lastActivity: now.addingTimeInterval(-2 * 60 * 60),
            now: now
        ))

        #expect(outcome.clearedResultCount == 1)
        #expect(outcome.messages[0].content == "用户原文必须保留")
        #expect(outcome.messages[1].content == "助手推理必须保留")
        #expect(outcome.messages[1].reasoningContent == "内部推理")
        let blockedIndex = try #require(outcome.messages.firstIndex { $0.toolCallID == blockedCallID })
        #expect(outcome.messages[blockedIndex].content == blockedContent)
    }

    @Test("活跃会话未进入压缩临界区时不做清理")
    func activeWarmSessionBelowZoneDoesNothing() {
        let conversation = makeConversation(toolResultCount: 8, contentLength: 1_200)
        let now = Date()
        let hardLimit = 40_000

        let outcome = Microcompaction.apply(
            to: conversation.messages,
            estimatedTokens: Microcompaction.triggerLimit(hardLimit: hardLimit) - 1,
            hardLimit: hardLimit,
            lastActivity: now.addingTimeInterval(-5 * 60),
            now: now
        )

        #expect(outcome == nil)
    }

    @Test("闲置超过一小时的会话即使未到临界区也会清理")
    func idleSessionClearsBelowZone() {
        let conversation = makeConversation(toolResultCount: 8, contentLength: 1_200)
        let now = Date()

        let outcome = Microcompaction.apply(
            to: conversation.messages,
            estimatedTokens: 1_000,
            hardLimit: 100_000,
            lastActivity: now.addingTimeInterval(-61 * 60),
            now: now
        )

        #expect(outcome?.clearedResultCount == 3)
    }

    @Test("活跃会话进入压缩临界区时清理")
    func imminentCompactionZoneClearsActiveSession() {
        let conversation = makeConversation(toolResultCount: 8, contentLength: 1_200)
        let now = Date()
        let hardLimit = 40_000

        let outcome = Microcompaction.apply(
            to: conversation.messages,
            estimatedTokens: Microcompaction.triggerLimit(hardLimit: hardLimit),
            hardLimit: hardLimit,
            lastActivity: now.addingTimeInterval(-60),
            now: now
        )

        #expect(outcome?.clearedResultCount == 3)
    }

    @Test("清理收益低于最低阈值时放弃本次清理")
    func minimumSavingsGuardSkipsTinyWins() {
        let now = Date()
        // 六个工具结果：最旧一条可清理，但内容极短，清理收益远低于最小值。
        var messages: [Message] = []
        for index in 0..<6 {
            let callID = "call-small-\(index)"
            messages.append(makeMessage(role: .assistant, content: "", toolCalls: [
                MessageToolCall(id: callID, name: "read_file", arguments: "{}"),
            ]))
            messages.append(makeMessage(role: .tool, content: "ok", toolCallID: callID))
        }

        let outcome = Microcompaction.apply(
            to: messages,
            estimatedTokens: 100_000,
            hardLimit: 100_000,
            lastActivity: now.addingTimeInterval(-2 * 60 * 60),
            now: now
        )

        #expect(outcome == nil)
    }

    @Test("清理把上下文压回硬阈值以内时标记为避免了本轮压缩")
    func crossingHardLimitReportsAvoidedCompaction() throws {
        let conversation = makeConversation(toolResultCount: 10, contentLength: 1_400)
        let now = Date()
        let hardLimit = 10_000

        let outcome = try #require(Microcompaction.apply(
            to: conversation.messages,
            estimatedTokens: hardLimit,
            hardLimit: hardLimit,
            lastActivity: now.addingTimeInterval(-60),
            now: now
        ))

        #expect(outcome.remainingEstimate < hardLimit)
    }

    @Test("已清理的占位内容不会重复计数")
    func alreadyClearedContentIsNotRecounted() {
        let now = Date()
        let callID = "call-cleared"
        let messages: [Message] = [
            makeMessage(role: .assistant, content: "", toolCalls: [
                MessageToolCall(id: callID, name: "read_file", arguments: "{}"),
            ]),
            makeMessage(role: .tool, content: Microcompaction.placeholder, toolCallID: callID),
        ]

        let outcome = Microcompaction.apply(
            to: messages,
            estimatedTokens: 100_000,
            hardLimit: 100_000,
            lastActivity: now.addingTimeInterval(-2 * 60 * 60),
            now: now
        )

        #expect(outcome == nil)
    }

    @Test("账本记录携带清理量与避免压缩标记，且不计入花费")
    func ledgerEntryRecordsClearingFacts() {
        let conversationID = UUID()
        let sourceID = UUID()

        let entry = Microcompaction.ledgerEntry(
            conversationID: conversationID,
            providerID: "openai",
            modelName: "gpt-5",
            sourceLastMessageID: sourceID,
            clearedTokenCount: 4_200,
            avoidedCompaction: true
        )

        #expect(entry.purpose == .microcompaction)
        #expect(entry.clearedTokenCount == 4_200)
        #expect(entry.avoidedCompaction)
        #expect(entry.spentTokens == nil)
        #expect(entry.conversationID == conversationID)
        #expect(entry.sourceLastMessageID == sourceID)
    }
}

// MARK: - Helpers

private struct ConversationFixture {
    let messages: [Message]
}

private func makeConversation(
    toolResultCount: Int,
    contentLength: Int
) -> ConversationFixture {
    var messages: [Message] = [makeMessage(role: .user, content: "开始工作")]
    for index in 0..<toolResultCount {
        let callID = "call-\(index)"
        messages.append(makeMessage(
            role: .assistant,
            content: "",
            toolCalls: [MessageToolCall(id: callID, name: "read_file", arguments: "{\"path\":\"f\(index)\"}")]
        ))
        messages.append(makeMessage(
            role: .tool,
            content: String(repeating: "x", count: contentLength),
            toolCallID: callID
        ))
    }
    messages.append(makeMessage(role: .assistant, content: "完成"))
    return ConversationFixture(messages: messages)
}

private func makeMessage(
    role: ProviderMessage.MessageRole,
    content: String,
    reasoning: String? = nil,
    toolCalls: [MessageToolCall]? = nil,
    toolCallID: String? = nil
) -> Message {
    Message(
        conversationID: UUID(),
        role: role,
        content: content,
        toolCallID: toolCallID,
        reasoningContent: reasoning,
        toolCalls: toolCalls
    )
}
