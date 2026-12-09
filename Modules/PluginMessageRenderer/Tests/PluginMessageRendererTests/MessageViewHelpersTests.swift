import Foundation
import ProviderMessage
import Testing
@testable import PluginMessageRenderer

/// 消息头标题里模型 id 的呈现规格。
///
/// 消息头与模型选择框是用户相互比对的两个面，模型 id 必须逐字一致：
/// 任何「美化」（去日期后缀、缩写）都会让同一个模型在两处显示成两个名字。
@Suite("消息头模型名展示")
struct MessageViewHelpersTests {

    private func assistant(modelName: String?) -> Message {
        Message(
            id: UUID(),
            conversationID: UUID(),
            role: .assistant,
            content: "hi",
            modelName: modelName
        )
    }

    @Test("带数字后缀的模型 id 逐字展示，不被当作日期剥掉")
    func keepsNumericSuffix() {
        // 供应商里 `deepseek-v4.1-flash` 与 `deepseek-v4.1-flash-1017` 是两个真实条目：
        // 剥掉后缀会让消息头显示成用户没选过的另一个模型。
        #expect(MessageViewHelpers.headerTitle(for: assistant(modelName: "deepseek-v4.1-flash-1017"))
            == "deepseek-v4.1-flash-1017")
    }

    @Test("带日期后缀的模型 id 同样逐字展示")
    func keepsDateSuffix() {
        #expect(MessageViewHelpers.headerTitle(for: assistant(modelName: "claude-sonnet-4-5-20250929"))
            == "claude-sonnet-4-5-20250929")
        #expect(MessageViewHelpers.headerTitle(for: assistant(modelName: "gpt-5-2025-08-07"))
            == "gpt-5-2025-08-07")
    }

    @Test("没有模型名时回落为 Lumi")
    func fallsBackToLumi() {
        #expect(MessageViewHelpers.headerTitle(for: assistant(modelName: nil)) == "Lumi")
        #expect(MessageViewHelpers.headerTitle(for: assistant(modelName: "")) == "Lumi")
    }
}