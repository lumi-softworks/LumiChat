import Foundation
import ProviderMessage
import Testing
@testable import PluginConversationSpeed

@Suite("SpeedModels")
struct SpeedModelsTests {
    private let conversationID = UUID()

    private func assistant(
        outputTokens: Int?,
        streamingDurationMs: Double? = nil,
        latencyMs: Double? = nil,
        createdAt: Date = Date(),
        metadata: [String: String] = [:]
    ) -> Message {
        Message(
            conversationID: conversationID,
            role: .assistant,
            content: "",
            createdAt: createdAt,
            metadata: metadata,
            outputTokenCount: outputTokens,
            latencyMs: latencyMs,
            streamingDurationMs: streamingDurationMs
        )
    }

    // MARK: - 单条速度

    @Test("按 streaming 时长计算生成速度")
    func computesGenerationSpeedFromStreamingDuration() throws {
        let message = assistant(outputTokens: 400, streamingDurationMs: 2000, latencyMs: 6000)
        let tps = try #require(message.speedTokensPerSecond)
        #expect(abs(tps - 200) < 0.0001)
    }

    @Test("streaming 缺失时回退到完整延迟")
    func fallsBackToLatency() throws {
        let message = assistant(outputTokens: 100, latencyMs: 1000)
        let tps = try #require(message.speedTokensPerSecond)
        #expect(abs(tps - 100) < 0.0001)
    }

    @Test("服务端一次性下发的响应不产生生成速度")
    func rejectsBurstFlushedResponse() {
        // 真实数据：556 tokens / 13.83ms = 40204.4 tokens/s。
        // 分母只量到了服务端 flush 的投递耗时，不是生成时长。
        let message = assistant(outputTokens: 556, streamingDurationMs: 13.83, latencyMs: 4555.6)
        #expect(message.speedTokensPerSecond == nil)
        #expect(SpeedUnavailability.reason(for: message) == .bufferedResponse)
    }

    @Test("旧版 metadata 计时仍可计算速度")
    func readsLegacyMetadataTiming() throws {
        let message = assistant(
            outputTokens: 200,
            metadata: ["streamingDurationMs": "1000", "latencyMs": "5000"]
        )
        #expect(message.speedDurationMs == 1000)
        let tps = try #require(message.speedTokensPerSecond)
        #expect(abs(tps - 200) < 0.0001)
        #expect(SpeedUnavailability.reason(for: message) == .waitingForResponse)
    }

    // MARK: - 统计

    @Test("一次性下发的样本不进入速度历史")
    func excludesBurstSamplesFromHistory() {
        let now = Date()
        let good = assistant(outputTokens: 200, streamingDurationMs: 1000, createdAt: now)
        let burst = assistant(
            outputTokens: 556,
            streamingDurationMs: 13.83,
            createdAt: now.addingTimeInterval(1)
        )

        let samples = SpeedSample.samples(from: [good, burst])
        #expect(samples.count == 1)
        #expect(samples.first?.id == good.id)
    }

    @Test("平均速度按 token 加权，而不是逐条速度的算术平均")
    func averageIsTokenWeighted() throws {
        let now = Date()
        // a: 50 tokens / 0.2s = 250 tps；b: 1000 tokens / 5s = 200 tps。
        // 算术平均 = 225；按 token 加权 = 1050 / 5.2 ≈ 201.9。
        let a = assistant(outputTokens: 50, streamingDurationMs: 200, createdAt: now)
        let b = assistant(
            outputTokens: 1000,
            streamingDurationMs: 5000,
            createdAt: now.addingTimeInterval(1)
        )

        let samples = SpeedSample.samples(from: [a, b])
        let average = try #require(SpeedSample.averageTokensPerSecond(from: samples))
        #expect(abs(average - (1050 / 5.2)) < 0.0001)
    }
}
