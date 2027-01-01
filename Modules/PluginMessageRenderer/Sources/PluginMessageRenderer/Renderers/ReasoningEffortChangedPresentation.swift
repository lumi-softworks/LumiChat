import Foundation
import ProviderConversation
import ProviderMessage

/// 「用户中途调整推理强度」时间线事件（#1325）的呈现规格。
///
/// 图标按**目标档位**选择：用户在切换时看到什么档位，时间线上就显示
/// 什么图标。关闭推理没有档位可映射，用大脑轮廓表达「思考已关闭」。
enum ReasoningEffortChangedPresentation {
    /// 关闭推理/档位未知时的图标。
    static let offIconName = "brain.head.profile"

    /// 目标档位原始码；关闭态是显式哨兵 `off`。
    static func targetCode(for message: Message) -> String? {
        message.metadata[MessageTimelineEvent.reasoningEffortToKey]
    }

    /// 图标：按目标档位取 `ReasoningEffort.iconName`，关闭或脏数据回退到大脑轮廓。
    static func iconName(for message: Message) -> String {
        guard let code = targetCode(for: message),
              let effort = ReasoningEffort(rawValue: code)
        else { return offIconName }
        return effort.iconName
    }

    /// 主行文案：正文在写入时已本地化并持久化，直接展示。
    static func displayText(for message: Message) -> String {
        message.content
    }
}
