import Foundation
import LumiLocalizationKit
import ProviderMessage

// MARK: - Message Speed Extension

extension Message {
    /// 生成速度的可信上限（tokens/s）。
    ///
    /// 用 `outputTokenCount / streamingDurationMs` 反推的速度超过这个数量级，
    /// 只能说明 `streamingDurationMs` 没有覆盖真实的生成区间：服务端把整段
    /// SSE 缓冲后一次性下发，首字到达时刻被推迟到了结束前，量到的只是投递
    /// 耗时。这种样本的生成速度不可观测，既不能展示也不能进入统计。
    /// 数值按当前推理服务的输出速度量级留足余量，未来模型普遍更快时应随数据上调。
    static let maxPlausibleGenerationTokensPerSecond: Double = 1000

    /// 用于速度计算的有效时长（毫秒）。
    ///
    /// 优先用 `streamingDurationMs`（从第一个 token 到结束的生成时长）作为分母，
    /// TPS 只衡量生成速度，不含排队/预填充（TTFT）。仅当 streaming 缺失或为零
    /// 时，才回退到 `latencyMs`（完整请求延迟）。
    ///
    /// 注意：有些服务端虽然走 SSE，却把整段响应缓冲到结束才一次性下发。
    /// 此时 `streamingDurationMs` 存在但只量到投递耗时，由
    /// `speedTokensPerSecond` 的可信度判断剔除。
    var speedDurationMs: Double? {
        // 旧版把计时写进 metadata，没有强类型列。强类型优先、metadata 兜底，
        // 否则升级后历史响应的样本会被整体丢弃（#1029）。
        let streaming = streamingDurationMs ?? legacyTimingMs("streamingDurationMs")
        let latency = latencyMs ?? legacyTimingMs("latencyMs")

        // latency = TTFT + streaming，取 max 会让完整延迟恒胜，把预填充时间
        // 算进生成时长，系统性低估 TPS（#237）。streaming 有效时直接用它。
        switch (streaming, latency) {
        case let (s?, _) where s > 0:
            return s
        case let (_, l?) where l > 0:
            return l
        default:
            return nil
        }
    }

    /// 输出速度（tokens/s）；时长没有覆盖生成区间（一次性下发）时返回 nil。
    var speedTokensPerSecond: Double? {
        guard let outputTokens = outputTokenCount,
              let durationMs = speedDurationMs,
              durationMs > 0 else {
            return nil
        }
        let tokensPerSecond = Double(outputTokens) / (durationMs / 1000.0)
        guard tokensPerSecond <= Self.maxPlausibleGenerationTokensPerSecond else {
            return nil
        }
        return tokensPerSecond
    }

    /// 首 token 延迟（毫秒）；强类型字段缺失时回退到旧版 metadata。
    var speedTimeToFirstTokenMs: Double? {
        timeToFirstTokenMs ?? legacyTimingMs("timeToFirstTokenMs")
    }

    private func legacyTimingMs(_ key: String) -> Double? {
        metadata[key].flatMap(Double.init)
    }
}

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
