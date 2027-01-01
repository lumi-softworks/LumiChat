import Foundation
import ProviderMessage
import Testing
@testable import PluginMessageRenderer

/// 「用户中途调整推理强度」时间线事件（#1325）的呈现规格。
///
/// 图标按**目标档位**选择：调用方在切换时看到什么档位，时间线上就显示
/// 什么图标。关闭推理没有档位可映射，用大脑轮廓表达「思考已关闭」。
@Suite("推理强度切换时间线呈现")
struct ReasoningEffortChangedPresentationTests {

    private func message(
        content: String = "",
        to: String? = nil
    ) -> Message {
        var metadata: [String: String] = [
            MessageTimelineEvent.metadataKey: MessageTimelineEvent.reasoningEffortChanged,
        ]
        if let to {
            metadata[MessageTimelineEvent.reasoningEffortToKey] = to
        }
        return Message(
            conversationID: UUID(),
            role: .system,
            content: content,
            metadata: metadata,
            renderKind: MessageTimelineEvent.reasoningEffortChangedRenderKind
        )
    }

    @Test("图标按目标档位取 ReasoningEffort 的图标")
    func iconFollowsTargetEffort() {
        let cases: [(String, String)] = [
            ("low", "gauge.low"),
            ("medium", "gauge.with.needle"),
            ("high", "gauge.medium"),
            ("xhigh", "gauge.high"),
            ("max", "flame.fill"),
        ]
        for (code, expected) in cases {
            #expect(
                ReasoningEffortChangedPresentation.iconName(for: message(to: code)) == expected,
                "档位 \(code) 应使用 \(expected)"
            )
        }
    }

    @Test("关闭与未知档位回退到大脑轮廓")
    func offAndUnknownFallBackToBrain() {
        let off = message(to: MessageTimelineEvent.reasoningEffortOff)
        #expect(ReasoningEffortChangedPresentation.iconName(for: off) == "brain.head.profile")

        // 缺字段或脏数据时不猜测档位。
        #expect(ReasoningEffortChangedPresentation.iconName(for: message()) == "brain.head.profile")
        #expect(ReasoningEffortChangedPresentation.iconName(for: message(to: "bogus")) == "brain.head.profile")
    }

    @Test("正文使用写入时已本地化的摘要")
    func displayTextUsesPersistedSummary() {
        let switched = message(content: "推理强度：高 → 最高", to: "max")
        #expect(ReasoningEffortChangedPresentation.displayText(for: switched) == "推理强度：高 → 最高")
    }
}
