import Foundation
import LumiLocalizationKit
import ProviderMessage

// MARK: - Speed Sample

/// 一次带速度数据的消息样本。
struct SpeedSample: Identifiable, Equatable {
    let id: UUID
    let index: Int
    let createdAt: Date
    let tokensPerSecond: Double
    let message: Message

    static func samples(from messages: [Message]) -> [SpeedSample] {
        messages
            .filter { $0.role == .assistant }
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap { message -> (Date, Double, Message)? in
                guard let tps = message.speedTokensPerSecond else { return nil }
                return (message.createdAt, tps, message)
            }
            .enumerated()
            .map { offset, sample in
                SpeedSample(
                    id: sample.2.id,
                    index: offset,
                    createdAt: sample.0,
                    tokensPerSecond: sample.1,
                    message: sample.2
                )
            }
    }

    /// 平均速度（tokens/s）。
    ///
    /// 按 token 加权：`Σ tokens / Σ duration`，即速度的物理定义。逐条速度的
    /// 算术平均会让一条短分母样本（几百 tokens / 十几毫秒）把整体均值拉高
    /// 数倍，不能代表该对话的真实吞吐。
    static func averageTokensPerSecond(from samples: [SpeedSample]) -> Double? {
        var totalTokens = 0
        var totalDurationMs = 0.0
        for sample in samples {
            guard let tokens = sample.message.outputTokenCount,
                  let durationMs = sample.message.speedDurationMs,
                  durationMs > 0 else { continue }
            totalTokens += tokens
            totalDurationMs += durationMs
        }
        guard totalDurationMs > 0 else { return nil }
        return Double(totalTokens) / (totalDurationMs / 1000.0)
    }
}

// MARK: - Speed Unavailability

/// 流式速度不可用时的原因分类。
enum SpeedUnavailability: String, Equatable {
    case noConversationSelected
    case waitingForResponse
    case missingOutputTokens
    case missingDuration
    case missingOutputTokensAndDuration
    /// 服务端把响应缓冲后一次性下发，`streamingDurationMs` 只量到投递耗时，
    /// 生成速度不可观测。
    case bufferedResponse

    static func reason(for message: Message?) -> SpeedUnavailability {
        guard let message else { return .waitingForResponse }

        let outputTokens = message.outputTokenCount
        let duration = message.speedDurationMs

        switch (outputTokens, duration) {
        case (nil, nil):
            return .missingOutputTokensAndDuration
        case (nil, _):
            return .missingOutputTokens
        case (_, nil):
            return .missingDuration
        case (.some(_), .some(_)):
            // 有 tokens 也有时长；算不出速度说明时长没有覆盖真实的生成区间。
            return message.speedTokensPerSecond == nil ? .bufferedResponse : .waitingForResponse
        }
    }

    var localizedExplanation: String {
        switch self {
        case .noConversationSelected:
            return pluginLocalization.string("No conversation selected. Select a conversation to see streaming speed.")
        case .waitingForResponse:
            return pluginLocalization.string("Waiting for the first assistant response with speed data.")
        case .missingOutputTokens:
            return pluginLocalization.string("The provider did not report output token count.")
        case .missingDuration:
            return pluginLocalization.string("The provider did not report streaming duration.")
        case .missingOutputTokensAndDuration:
            return pluginLocalization.string("The provider did not report output tokens or streaming duration.")
        case .bufferedResponse:
            return pluginLocalization.string("The provider delivered this response in one burst, so generation speed can't be measured.")
        }
    }
}
