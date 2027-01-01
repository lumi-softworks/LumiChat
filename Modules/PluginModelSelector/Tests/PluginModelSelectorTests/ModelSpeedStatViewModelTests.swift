import Foundation
import KitLLM
import ProviderLLMManager
import ProviderMessage
import Testing
@testable import PluginModelSelector

/// 模型速度快照：弹窗打开时的加载路径与查询口径。
@MainActor
struct ModelSpeedStatViewModelTests {
    private static func makeViewModel(
        messages: (any MessageManaging)? = nil
    ) -> ModelSelectorViewModel {
        let manager = DefaultLLMManager()
        let provider = StubSpeedProvider()
        try? manager.register(provider)
        let box = LLMProviderManagerBox(manager: manager)
        return ModelSelectorViewModel(
            box: box,
            usageStore: ProviderUsageStore(directory: nil),
            toastCapability: ModelSelectorToastCapabilityAdapter(toast: nil),
            messages: messages
        )
    }

    @Test("加载后按供应商与模型查询速度统计")
    func loadsAndLooksUpSpeedStats() async throws {
        let messages = StubMessageManager()
        messages.stubbedStats = [
            ModelSpeedStat(
                providerID: "speed-provider",
                modelName: "alpha-model",
                averageTokensPerSecond: 42.5,
                sampleCount: 3,
                lastUsedAt: Date(timeIntervalSince1970: 100),
                totalOutputTokens: 425,
                totalDurationMs: 10_000
            ),
        ]
        let viewModel = Self.makeViewModel(messages: messages)
        #expect(viewModel.modelSpeedStats.isEmpty, "加载前快照为空")

        viewModel.loadModelSpeedStats()
        // 异步加载完成后写回快照。
        try await waitForCondition { !viewModel.modelSpeedStats.isEmpty }

        let stat = viewModel.speedStat(providerID: "speed-provider", model: "alpha-model")
        #expect(stat?.averageTokensPerSecond == 42.5)
        #expect(stat?.sampleCount == 3)

        // 无样本 / 不匹配的查询返回 nil（UI 不显示速度标签）。
        #expect(viewModel.speedStat(providerID: "speed-provider", model: "beta-model") == nil)
        #expect(viewModel.speedStat(providerID: "other-provider", model: "alpha-model") == nil)
    }

    @Test("messages 缺失时速度不可用且不崩溃")
    func missingMessageManagerYieldsEmptyStats() {
        let viewModel = Self.makeViewModel(messages: nil)
        viewModel.loadModelSpeedStats()
        #expect(viewModel.modelSpeedStats.isEmpty)
        #expect(viewModel.speedStat(providerID: "speed-provider", model: "alpha-model") == nil)
    }

    @Test("速度查询窗口为最近 30 天")
    func speedWindowIsThirtyDays() {
        let day: TimeInterval = 24 * 60 * 60
        #expect(ModelSelectorViewModel.speedWindow == 30 * day)
    }

    /// 轮询等待异步写回（加载在后台 Task 完成，无法同步等待）。
    private func waitForCondition(
        timeout: TimeInterval = 2,
        _ condition: @escaping () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("等待条件超时")
    }
}

/// 消息管理替身：返回固定的速度统计。
@MainActor
private final class StubMessageManager: MessageManaging {
    var stubbedStats: [ModelSpeedStat] = []

    func messages(for conversationID: UUID) -> [Message] { [] }
    func message(id: UUID, in conversationID: UUID) -> Message? { nil }
    func lastMessage(in conversationID: UUID) -> Message? { nil }
    func messageCount(for conversationID: UUID) -> Int { 0 }
    func messagePage(
        for conversationID: UUID,
        limit: Int,
        beforeMessageID: UUID?,
        includesToolMessages: Bool
    ) -> [Message] { [] }
    func hasEarlierMessages(
        for conversationID: UUID,
        beforeMessageID: UUID?,
        includesToolMessages: Bool
    ) -> Bool { false }
    func modelSpeedStats(since: Date) async -> [ModelSpeedStat] { stubbedStats }
    func insertMessage(_ message: Message, to conversationID: UUID) {}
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

@MainActor
private final class StubSpeedProvider: ManagedLLMProvider {
    let providerInfo = LLMProviderInfo(
        id: "speed-provider",
        displayName: "Speed",
        defaultModel: "alpha-model",
        models: [
            LLMModelInfo(id: "alpha-model", contextWindowSize: 128_000),
            LLMModelInfo(id: "beta-model", contextWindowSize: 128_000),
        ]
    )

    var providerID: String { providerInfo.id }

    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        LLMResponse(content: "ok", model: request.model)
    }
}
