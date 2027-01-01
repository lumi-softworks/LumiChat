import Foundation
import ProviderConversation
import ProviderLLMContext
import ProviderLLMManager
import ProviderMessage
import Testing
@testable import PluginLLMContext

@MainActor
struct MicrocompactionIntegrationTests {
    @Test("空闲会话的 prepareContext 返回已清理的工具结果")
    func prepareContextAppliesMicrocompactionToIdleHistory() async {
        let container = makeContainer()
        let conversationID = UUID()
        let history = makeToolHeavyHistory(conversationID: conversationID, age: 2 * 60 * 60)
        container.messages.insertMessages(history, to: conversationID)

        let result = await container.provider.prepareContext(
            for: request(for: conversationID, mode: .beforeSend)
        )

        let toolMessages = result.messages.filter { $0.role == .tool }
        #expect(toolMessages.count == 8)
        #expect(toolMessages.prefix(3).allSatisfy { $0.content == Microcompaction.placeholder })
        #expect(toolMessages.suffix(5).allSatisfy { $0.content != Microcompaction.placeholder })
        #expect(result.estimatedInputTokens > 0)
        #expect(!result.didCompact)
        #expect(!result.didFallback)
    }

    @Test("活跃会话的 prepareContext 不改写历史也不记账")
    func prepareContextLeavesWarmSessionUntouched() async {
        let container = makeContainer()
        let conversationID = UUID()
        let history = makeToolHeavyHistory(conversationID: conversationID, age: 60)
        container.messages.insertMessages(history, to: conversationID)

        let result = await container.provider.prepareContext(
            for: request(for: conversationID, mode: .beforeSend)
        )

        let toolMessages = result.messages.filter { $0.role == .tool }
        #expect(toolMessages.allSatisfy { $0.content != Microcompaction.placeholder })
        let entries = await container.usage.entries(for: conversationID)
        #expect(entries.isEmpty)
    }

    @Test("微压缩账本按源历史去重，只记一次并携带避免压缩标记")
    func microcompactionLedgerIsRecordedOnce() async throws {
        let container = makeContainer()
        let conversationID = UUID()
        let history = makeToolHeavyHistory(conversationID: conversationID, age: 2 * 60 * 60)
        container.messages.insertMessages(history, to: conversationID)
        let request = request(for: conversationID, mode: .beforeSend)

        _ = await container.provider.prepareContext(for: request)
        _ = await container.provider.prepareContext(for: request)

        let entries = await container.usage.entries(for: conversationID)
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.purpose == .microcompaction)
        #expect((entry.clearedTokenCount ?? 0) > 0)
        #expect(entry.avoidedCompaction == false)
        #expect(entry.spentTokens == nil)
        #expect(entry.sourceLastMessageID == history.last?.id)
    }

    @Test("预热模式的 prepareContext 不写微压缩账本")
    func prewarmDoesNotRecordMicrocompactionLedger() async {
        let container = makeContainer()
        let conversationID = UUID()
        let history = makeToolHeavyHistory(conversationID: conversationID, age: 2 * 60 * 60)
        container.messages.insertMessages(history, to: conversationID)

        let result = await container.provider.prepareContext(
            for: request(for: conversationID, mode: .prewarm)
        )

        #expect(result.messages.contains { $0.content == Microcompaction.placeholder })
        let entries = await container.usage.entries(for: conversationID)
        #expect(entries.isEmpty)
    }

    // MARK: - Helpers

    private struct Container {
        let provider: LLMContextProvider
        let messages: DefaultMessageManager
        let usage: RecordingUsage
    }

    private func makeContainer() -> Container {
        let dataDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("microcompaction-tests-\(UUID().uuidString)")
        let messages = DefaultMessageManager()
        let usage = RecordingUsage()
        return Container(
            provider: LLMContextProvider(
                messages: messages,
                conversations: DefaultConversationManager(dataDirectory: dataDirectory),
                llmProvider: DefaultLLMManager(),
                auxiliaryUsage: usage
            ),
            messages: messages,
            usage: usage
        )
    }

    private func request(
        for conversationID: UUID,
        mode: LLMContextPreparationMode
    ) -> LLMContextPreparationRequest {
        LLMContextPreparationRequest(
            conversationID: conversationID,
            providerID: "test-provider",
            model: "test-model",
            budget: .conservative(contextWindowTokens: 200_000),
            mode: mode
        )
    }

    /// 一条用户消息 + 8 组工具回合 + 收尾助手消息，整体时间回拨 `age` 秒。
    private func makeToolHeavyHistory(
        conversationID: UUID,
        age: TimeInterval
    ) -> [Message] {
        let created = Date().addingTimeInterval(-age)
        var history: [Message] = [
            Message(
                conversationID: conversationID,
                role: .user,
                content: "帮我读取这几个文件",
                createdAt: created
            ),
        ]
        for index in 0..<8 {
            let callID = "call-\(index)"
            history.append(Message(
                conversationID: conversationID,
                role: .assistant,
                content: "",
                createdAt: created,
                toolCalls: [MessageToolCall(
                    id: callID,
                    name: "read_file",
                    arguments: "{\"path\":\"f\(index)\"}"
                )]
            ))
            history.append(Message(
                conversationID: conversationID,
                role: .tool,
                content: String(repeating: "x", count: 1_200),
                createdAt: created,
                toolCallID: callID
            ))
        }
        history.append(Message(
            conversationID: conversationID,
            role: .assistant,
            content: "都读完了",
            createdAt: created
        ))
        return history
    }
}

private final class RecordingUsage: LLMAuxiliaryUsageProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [UUID: [LLMAuxiliaryUsageEntry]] = [:]

    func record(_ entry: LLMAuxiliaryUsageEntry) async {
        withLock {
            storage[entry.conversationID, default: []].append(entry)
        }
    }

    func entries(for conversationID: UUID) async -> [LLMAuxiliaryUsageEntry] {
        withLock { storage[conversationID] ?? [] }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

private extension DefaultMessageManager {
    func insertMessages(_ messages: [Message], to conversationID: UUID) {
        for message in messages {
            insertMessage(message, to: conversationID)
        }
    }
}
