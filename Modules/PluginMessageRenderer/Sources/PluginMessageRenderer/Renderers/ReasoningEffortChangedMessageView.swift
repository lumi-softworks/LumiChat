import LumiUI
import ProviderMessage
import SwiftUI

/// 「用户中途调整推理强度」时间线标记。
///
/// 与模型切换标记同一形态：用分隔线把这条记录嵌进对话流，
/// 让用户回看历史时知道「这一段回答换过推理强度」。
/// 文案是写入时持久化的本地化摘要，因此这里不再重新拼装。
struct ReasoningEffortChangedMessageView: View {
    @LumiTheme private var theme

    let message: Message

    /// 时间线横线的固定高度选 1pt，与其它时间线标记保持一致。
    private let dividerHeight: CGFloat = 1

    var body: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(theme.divider.opacity(0.7))
                .frame(height: dividerHeight)
                .frame(maxWidth: .infinity)

            Image(systemName: ReasoningEffortChangedPresentation.iconName(for: message))
                .font(.system(size: 11, weight: .medium))

            Text(ReasoningEffortChangedPresentation.displayText(for: message))
                .font(.appCaption)
                .lineLimit(1)

            Text(MessageViewHelpers.formatTimestamp(message.createdAt))
                .font(.system(size: 10))
                .lineLimit(1)

            Rectangle()
                .fill(theme.divider.opacity(0.7))
                .frame(height: dividerHeight)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(theme.textSecondary)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(ReasoningEffortChangedPresentation.displayText(for: message))
    }
}
