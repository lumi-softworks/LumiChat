import AppKit
import Foundation
import ProviderMessageSender
import SwiftUI
import Testing
@testable import PluginConversationInput

/// 上 / 下箭头输入历史导航。
@MainActor
@Suite("ConversationInputViewModel 输入历史")
struct ConversationInputHistoryTests {

    /// 装配 ViewModel 与可配置历史的测试替身。
    private func makeViewModel(
        history: [String],
        draft: String = ""
    ) -> (ConversationInputViewModel, SendActionBarTestCapability) {
        let capability = SendActionBarTestCapability()
        capability.history = history
        capability.text = draft
        let viewModel = ConversationInputViewModel(capability: capability)
        return (viewModel, capability)
    }

    // MARK: - 上箭头

    @Test("上箭头从草稿调出最近一条已发送内容")
    func arrowUpRecallsLatestMessage() {
        let (viewModel, capability) = makeViewModel(history: ["最新", "前一条", "最早"])

        viewModel.recallPreviousInput()

        #expect(viewModel.text == "最新")
        #expect(capability.text == "最新")
        #expect(viewModel.canSend)
    }

    @Test("连续上箭头依次回溯更早的消息，到最早后保持不动")
    func arrowUpWalksFromLatestToOldest() {
        let (viewModel, _) = makeViewModel(history: ["最新", "前一条", "最早"])

        viewModel.recallPreviousInput()
        #expect(viewModel.text == "最新")

        viewModel.recallPreviousInput()
        #expect(viewModel.text == "前一条")

        viewModel.recallPreviousInput()
        #expect(viewModel.text == "最早")

        viewModel.recallPreviousInput()
        #expect(viewModel.text == "最早")
    }

    @Test("没有历史时上箭头保持当前草稿不变")
    func arrowUpWithoutHistoryKeepsDraft() {
        let (viewModel, _) = makeViewModel(history: [], draft: "写到一半")

        viewModel.recallPreviousInput()

        #expect(viewModel.text == "写到一半")
    }

    @Test("调出历史时光标移到末尾")
    func recallMovesCaretToEnd() {
        let (viewModel, capability) = makeViewModel(history: ["hello world"])

        viewModel.recallPreviousInput()

        #expect(viewModel.inputCursorPosition == "hello world".count)
        #expect(capability.inputCursorPosition == "hello world".count)
    }

    // MARK: - 下箭头

    @Test("下箭头回到更近一条，越过最新后恢复进入导航前的草稿")
    func arrowDownWalksBackAndRestoresDraft() {
        let (viewModel, _) = makeViewModel(history: ["最新", "前一条"], draft: "半截草稿")

        viewModel.recallPreviousInput()
        viewModel.recallPreviousInput()
        #expect(viewModel.text == "前一条")

        viewModel.recallNextInput()
        #expect(viewModel.text == "最新")

        viewModel.recallNextInput()
        #expect(viewModel.text == "半截草稿")
    }

    @Test("未进入历史导航时下箭头无效果")
    func arrowDownWithoutNavigationDoesNothing() {
        let (viewModel, _) = makeViewModel(history: ["最新"], draft: "草稿")

        viewModel.recallNextInput()

        #expect(viewModel.text == "草稿")
    }

    // MARK: - 退出导航

    @Test("手动编辑退出历史导航，再按上箭头从最新重新开始")
    func manualEditResetsNavigation() {
        let (viewModel, _) = makeViewModel(history: ["A", "B"])

        viewModel.recallPreviousInput()
        #expect(viewModel.text == "A")

        viewModel.setText("A 改")
        viewModel.recallPreviousInput()

        #expect(viewModel.text == "A")
    }

    @Test("发送成功后清空草稿与历史导航状态")
    func sendResetsHistoryNavigation() {
        let (viewModel, capability) = makeViewModel(history: ["A", "B"])
        capability.commit = MessageSendCommit(conversationID: UUID(), userMessageID: UUID())

        viewModel.recallPreviousInput()
        #expect(viewModel.text == "A")

        viewModel.send()

        #expect(capability.text.isEmpty)
        // 发送后重新从最新一条开始，而不是沿用旧下标。
        viewModel.recallPreviousInput()
        #expect(viewModel.text == "A")
    }

    @Test("切换会话后重置历史导航")
    func conversationSwitchResetsNavigation() async {
        let capability = SendActionBarTestCapability()
        capability.history = ["A", "B"]
        capability.selectedConversationID = UUID()
        let viewModel = ConversationInputViewModel(capability: capability)
        let observer = ActionBarConversationObserver(capability: capability, viewModel: viewModel)
        defer { observer.cancel() }

        viewModel.recallPreviousInput()
        viewModel.recallPreviousInput()
        #expect(viewModel.text == "B")

        capability.emitSelectedConversation(UUID())
        await awaitSettle()

        #expect(viewModel.text.isEmpty)
        // 新会话里第一次按上箭头从最新重新开始，而不是沿用旧下标。
        capability.history = ["新会话"]
        viewModel.recallPreviousInput()
        #expect(viewModel.text == "新会话")
    }

    // MARK: - 编辑器按键路由

    @Test("只有光标在首行时上箭头才触发历史，末行才触发下箭头")
    func editorRoutesArrowsToHistoryOnlyAtBoundaryLines() {
        var arrowUpCount = 0
        var arrowDownCount = 0
        var draft = "line1\nline2"
        var height: CGFloat = ChatInputEditorView.minHeight
        var focused = false
        var dragging = false
        var cursor = 0

        let view = ChatInputEditorView(
            text: Binding(get: { draft }, set: { draft = $0 }),
            height: Binding(get: { height }, set: { height = $0 }),
            onSubmit: {},
            onArrowUp: { arrowUpCount += 1 },
            onArrowDown: { arrowDownCount += 1 },
            isFocused: Binding(get: { focused }, set: { focused = $0 }),
            cursorPosition: Binding(get: { cursor }, set: { cursor = $0 }),
            isImageDragHovering: Binding(get: { dragging }, set: { dragging = $0 })
        )
        let coordinator = view.makeCoordinator()
        let textView = NSTextView(frame: .zero)
        coordinator.attach(to: textView)
        textView.string = "line1\nline2"

        // 光标在第二行：上箭头仍交给编辑器移动光标。
        textView.setSelectedRange(NSRange(location: 8, length: 0))
        let upOnSecondLine = coordinator.textView(textView, doCommandBy: #selector(NSResponder.moveUp(_:)))
        #expect(!upOnSecondLine)
        #expect(arrowUpCount == 0)

        // 光标在首行：上箭头交给历史导航。
        textView.setSelectedRange(NSRange(location: 2, length: 0))
        let upOnFirstLine = coordinator.textView(textView, doCommandBy: #selector(NSResponder.moveUp(_:)))
        #expect(upOnFirstLine)
        #expect(arrowUpCount == 1)

        // 光标在首行：下箭头仍交给编辑器移动光标。
        let downOnFirstLine = coordinator.textView(textView, doCommandBy: #selector(NSResponder.moveDown(_:)))
        #expect(!downOnFirstLine)
        #expect(arrowDownCount == 0)

        // 光标在末行：下箭头交给历史导航。
        textView.setSelectedRange(NSRange(location: 8, length: 0))
        let downOnLastLine = coordinator.textView(textView, doCommandBy: #selector(NSResponder.moveDown(_:)))
        #expect(downOnLastLine)
        #expect(arrowDownCount == 1)
    }
}
