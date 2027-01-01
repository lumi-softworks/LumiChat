import Foundation
import KitLLM
import PluginMessageSender
import ProviderConversation
import ProviderConversationInput
import ProviderConversationInputBlock
import ProviderConversationState
import ProviderLLMManager
import ProviderMessage
import ProviderMessageSender
import SwiftUI

/// 输入框插件所需的最小输入/发送能力。
///
/// 收敛 `ConversationInputProviding`、`MessageSendingProviding`、
/// `ConversationManaging` 与 `ConversationStateProviding` 的调用面，
/// ViewModel 与 Observer 只依赖本能力。
@MainActor
protocol ConversationInputCapability: AnyObject {
    // MARK: - Input

    var text: String { get set }
    var inputHeight: CGFloat { get set }
    var isInputFocused: Bool { get set }
    var inputCursorPosition: Int { get set }
    var errorMessage: String? { get set }
    /// 草稿里的折叠块区间（以草稿文本为基准）。
    ///
    /// 放在能力层而不是某一个 ViewModel，是因为**两条发送路径**都要用到它：
    /// 回车发送（`ConversationInputViewModel`）与发送按钮
    /// （`SendActionBarViewModel`）。折叠块与正文一样属于草稿状态，
    /// 能力层是它唯一的存放处，两个 ViewModel 都从这里读，天然一致。
    var collapsedBlocks: [CollapsedContentBlock] { get set }
    /// 草稿是否正在提交（附件编码窗口）。
    ///
    /// 两条发送入口共用：提交期间 `send()` 必须忽略重复触发，`canSend` 也应为
    /// false——正文此时还没清空，不挡的话同一条草稿会被当成新消息再提交一次。
    /// 范围只覆盖提交阶段，`startTurn` 之前必须复位。
    var isCommittingDraft: Bool { get set }
    func clearInput()

    // MARK: - Attachments

    var pendingImageAttachments: [UserImageAttachment] { get }
    var pendingFileAttachments: [UserFileAttachment] { get }
    func addImageAttachment(_ attachment: UserImageAttachment)
    func addFileAttachment(_ attachment: UserFileAttachment)
    func removeImageAttachment(id: UUID)
    func removeFileAttachment(id: UUID)
    func clearAttachments()

    // MARK: - Attachment reading

    /// 正在异步读取、尚未进入挂起池的附件数量。
    var pendingAttachmentReadCount: Int { get }
    func beginAttachmentRead()
    func endAttachmentRead()
    /// 标记当前读取窗口内有一次附件读取失败（#1174）。
    func recordAttachmentReadFailure()
    /// 等待全部在途附件读取结束；没有在途读取时立即返回。
    /// 返回 `false` 表示窗口内至少一次读取失败，发送入口应中止本次发送。
    func waitForAttachmentReads() async -> Bool

    // MARK: - Send

    func commitUserMessage(
        _ content: String,
        imageAttachments: [UserImageAttachment],
        fileAttachments: [UserFileAttachment],
        collapsedBlocks: [CollapsedContentBlock],
        conversationID: UUID?
    ) throws -> MessageSendCommit?

    func commitUserMessageInBackground(
        _ content: String,
        imageAttachments: [UserImageAttachment],
        fileAttachments: [UserFileAttachment],
        collapsedBlocks: [CollapsedContentBlock],
        conversationID: UUID?
    ) async throws -> MessageSendCommit?

    func startTurn(for commit: MessageSendCommit) async

    func cancelCurrentRequest()

    // MARK: - Editing

    /// 进行中的编辑会话。由输入框 ViewModel 维护；发送按钮据此改走编辑提交路径。
    var editSession: MessageEditSession? { get set }
    @discardableResult
    func addEditingObserver(
        _ callback: @escaping (MessageEditingEvent) -> Void
    ) -> any MessageEditingObserverHandle
    /// 截断被编辑的消息及其之后的全部消息，再把草稿作为新回合发出。
    func submitEdit(_ draft: MessageEditDraft) async throws -> MessageSendCommit
    /// 结束编辑会话，不改动时间线。
    func cancelEditing()

    // MARK: - Input history

    /// 当前会话已发送的用户消息正文，最新的在前。
    ///
    /// 上箭头历史导航的数据源；没有会话或没有历史时返回空数组。
    func userMessageHistory() -> [String]

    // MARK: - Conversation / sending state

    var selectedConversationID: UUID? { get }
    func isSending(for conversationID: UUID?) -> Bool

    /// 该会话是否还有未完成的回合（运行中，或挂在等用户授权/回答）。
    ///
    /// 停止按钮的可见性由它决定：只要还有活没干完，就给用户一个停止入口。
    func canStop(for conversationID: UUID?) -> Bool

    // MARK: - Local model memory confirmation

    /// 目标会话当前生效模型的大内存二次确认信息；无需确认时返回 `nil`。
    ///
    /// 两条发送入口在提交前都要过这道门：本地模型首次加载可能占用数 GB
    /// 内存并拖慢整机，确认发生在落库之前，用户取消时输入框草稿原样保留。
    func localModelMemoryWarning(for conversationID: UUID?) -> LocalModelMemoryWarning?

    // MARK: - Observation

    @discardableResult
    func addTextObserver(_ callback: @escaping (String) -> Void) -> any TextInputObserverHandle

    /// 注册折叠内容块观察者。生产方（如代码编辑器选区发送到对话）递交的块
    /// 由 ViewModel 转成待插入请求交给编辑器渲染。
    @discardableResult
    func addBlockObserver(
        _ callback: @escaping (ConversationInputBlockProvidingEvent) -> Void
    ) -> any ConversationInputBlockObserverHandle

    @discardableResult
    func addInputObserver(
        _ callback: @escaping (ConversationInputProvidingEvent) -> Void
    ) -> any ConversationInputProvidingObserverHandle

    @discardableResult
    func addMessageSenderObserver(
        _ callback: @escaping (MessageSenderEvent) -> Void
    ) -> any MessageSenderObserverHandle

    @discardableResult
    func addSelectedConversationObserver(
        _ callback: @escaping (UUID?) -> Void
    ) -> any SelectedConversationObserverHandle

    @discardableResult
    func addConversationStateObserver(
        _ callback: @escaping (ConversationStateEvent) -> Void
    ) -> any ConversationStateObserverHandle
}

extension ConversationInputCapability {
    /// 默认没有历史：未接线的实现（含既有测试替身）无需改动即可编译。
    func userMessageHistory() -> [String] { [] }

    /// 默认不做大模型确认：未接入 LLM 管理能力的实现（含既有测试替身）
    /// 无需改动即可编译，行为与接入前一致。
    func localModelMemoryWarning(for conversationID: UUID?) -> LocalModelMemoryWarning? {
        nil
    }
}

/// 将输入/发送相关 Provider 适配为插件能力。
@MainActor
final class ConversationInputCapabilityAdapter: ConversationInputCapability {
    private let input: (any ConversationInputProviding)?
    private let blocks: (any ConversationInputBlockProviding)?
    private let sender: (any MessageSendingProviding)?
    private let conversations: (any ConversationManaging)?
    private let conversationState: (any ConversationStateProviding)?
    private let editing: (any MessageEditingProviding)?
    /// LLM 管理能力。可选依赖：缺失时跳过大模型确认，发送照常。
    private let llmManager: (any LLMManaging)?
    /// 会话消息读取能力（上箭头历史导航的数据源）。可选依赖：缺失时没有历史。
    private let messages: (any MessageManaging)?
    /// 草稿里的折叠块区间。草稿级状态，随正文一起清空。
    private var storedCollapsedBlocks: [CollapsedContentBlock] = []
    /// 草稿提交中标记。两条发送入口共用，见协议声明。
    private var storedIsCommittingDraft = false
    private var storedEditSession: MessageEditSession?

    init(
        input: (any ConversationInputProviding)?,
        blocks: (any ConversationInputBlockProviding)? = nil,
        sender: (any MessageSendingProviding)?,
        conversations: (any ConversationManaging)?,
        conversationState: (any ConversationStateProviding)?,
        editing: (any MessageEditingProviding)? = nil,
        llmManager: (any LLMManaging)? = nil,
        messages: (any MessageManaging)? = nil
    ) {
        self.input = input
        self.blocks = blocks
        self.sender = sender
        self.conversations = conversations
        self.conversationState = conversationState
        self.editing = editing
        self.llmManager = llmManager
        self.messages = messages
    }

    // MARK: - Input

    var text: String {
        get { input?.text ?? "" }
        set { input?.text = newValue }
    }

    var inputHeight: CGFloat {
        get { input?.inputHeight ?? ChatInputEditorView.minHeight }
        set { input?.inputHeight = newValue }
    }

    var isInputFocused: Bool {
        get { input?.isInputFocused ?? false }
        set { input?.isInputFocused = newValue }
    }

    var inputCursorPosition: Int {
        get { input?.inputCursorPosition ?? 0 }
        set { input?.inputCursorPosition = newValue }
    }

    var errorMessage: String? {
        get { input?.errorMessage }
        set { input?.errorMessage = newValue }
    }

    var collapsedBlocks: [CollapsedContentBlock] {
        get { storedCollapsedBlocks }
        set { storedCollapsedBlocks = newValue }
    }

    var isCommittingDraft: Bool {
        get { storedIsCommittingDraft }
        set { storedIsCommittingDraft = newValue }
    }

    func clearInput() {
        storedCollapsedBlocks = []
        input?.clear()
    }

    // MARK: - Attachments

    var pendingImageAttachments: [UserImageAttachment] {
        sender?.pendingImageAttachments ?? []
    }

    var pendingFileAttachments: [UserFileAttachment] {
        sender?.pendingFileAttachments ?? []
    }

    func addImageAttachment(_ attachment: UserImageAttachment) {
        sender?.addImageAttachment(attachment)
    }

    func addFileAttachment(_ attachment: UserFileAttachment) {
        sender?.addFileAttachment(attachment)
    }

    // MARK: - Attachment reading

    var pendingAttachmentReadCount: Int {
        sender?.pendingAttachmentReadCount ?? 0
    }

    func beginAttachmentRead() {
        sender?.beginAttachmentRead()
    }

    func endAttachmentRead() {
        sender?.endAttachmentRead()
    }

    func recordAttachmentReadFailure() {
        sender?.recordAttachmentReadFailure()
    }

    func waitForAttachmentReads() async -> Bool {
        await sender?.waitForAttachmentReads() ?? true
    }

    func removeImageAttachment(id: UUID) {
        sender?.removeImageAttachment(id: id)
    }

    func removeFileAttachment(id: UUID) {
        sender?.removeFileAttachment(id: id)
    }

    func clearAttachments() {
        sender?.clearImageAttachments()
        sender?.clearFileAttachments()
    }

    // MARK: - Send

    func commitUserMessage(
        _ content: String,
        imageAttachments: [UserImageAttachment],
        fileAttachments: [UserFileAttachment],
        collapsedBlocks: [CollapsedContentBlock],
        conversationID: UUID?
    ) throws -> MessageSendCommit? {
        guard let sender else { return nil }
        return try sender.commitUserMessage(
            content,
            imageAttachments: imageAttachments,
            fileAttachments: fileAttachments,
            collapsedBlocks: collapsedBlocks,
            conversationID: conversationID
        )
    }

    func commitUserMessageInBackground(
        _ content: String,
        imageAttachments: [UserImageAttachment],
        fileAttachments: [UserFileAttachment],
        collapsedBlocks: [CollapsedContentBlock],
        conversationID: UUID?
    ) async throws -> MessageSendCommit? {
        guard let sender else { return nil }
        return try await sender.commitUserMessageInBackground(
            content,
            imageAttachments: imageAttachments,
            fileAttachments: fileAttachments,
            collapsedBlocks: collapsedBlocks,
            conversationID: conversationID
        )
    }

    func startTurn(for commit: MessageSendCommit) async {
        await sender?.startTurn(for: commit)
    }

    func cancelCurrentRequest() {
        sender?.cancelCurrentRequest()
    }

    // MARK: - Editing

    var editSession: MessageEditSession? {
        get { storedEditSession }
        set { storedEditSession = newValue }
    }

    func addEditingObserver(
        _ callback: @escaping (MessageEditingEvent) -> Void
    ) -> any MessageEditingObserverHandle {
        editing?.addObserver(callback) ?? NoopMessageEditingObserverHandle()
    }

    func submitEdit(_ draft: MessageEditDraft) async throws -> MessageSendCommit {
        guard let editing else { throw MessageEditError.noActiveEdit }
        return try await editing.submitEdit(draft)
    }

    func cancelEditing() {
        guard let session = storedEditSession else { return }
        editing?.cancelEditing(in: session.draft.conversationID)
    }

    // MARK: - Input history

    func userMessageHistory() -> [String] {
        guard let messages, let conversationID = selectedConversationID else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        // 最新在前；同一正文只保留最近一次，避免连发相同内容时反复出现。
        let ordered = messages.messages(for: conversationID)
            .sorted { $0.createdAt < $1.createdAt }
        for message in ordered.reversed() {
            guard message.role == .user else { continue }
            let content = message.content
            guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            guard seen.insert(content).inserted else { continue }
            result.append(content)
        }
        return result
    }

    // MARK: - Conversation / sending state

    var selectedConversationID: UUID? {
        conversations?.selectedConversationID
    }

    func isSending(for conversationID: UUID?) -> Bool {
        guard let conversationID else { return false }
        return conversationState?.state(for: conversationID).isSending ?? false
    }

    func canStop(for conversationID: UUID?) -> Bool {
        guard let conversationID else { return false }
        return conversationState?.state(for: conversationID).canStop ?? false
    }

    // MARK: - Local model memory confirmation

    func localModelMemoryWarning(for conversationID: UUID?) -> LocalModelMemoryWarning? {
        guard let llmManager,
              let modelID = effectiveModelID(for: conversationID),
              let route = llmManager.modelRoute(for: modelID) else {
            return nil
        }
        // 驻留状态由供应商自报：已驻留的模型不会再触发加载，不再打扰用户。
        let residency = llmManager.provider(id: route.providerID) as? any LLMModelResidencyProviding
        let isResident = residency?.isModelResident(modelID: route.modelInfo.id)
        return LocalModelMemoryWarning.warningIfHeavy(
            providerInfo: route.providerInfo,
            modelInfo: route.modelInfo,
            physicalMemoryBytes: Int64(ProcessInfo.processInfo.physicalMemory),
            isModelResident: isResident
        )
    }

    /// 目标会话的生效模型：会话级选择优先；未设置或已失效时回退全局选中。
    private func effectiveModelID(for conversationID: UUID?) -> LLMModelID? {
        if let conversationID,
           let raw = conversations?.modelID(for: conversationID),
           let parsed = LLMModelID(rawValue: raw),
           llmManager?.modelRoute(for: parsed) != nil {
            return parsed
        }
        return llmManager?.selectedModelID
    }

    // MARK: - Observation

    func addTextObserver(
        _ callback: @escaping (String) -> Void
    ) -> any TextInputObserverHandle {
        input?.addTextObserver(callback) ?? NoopTextInputObserverHandle()
    }

    func addBlockObserver(
        _ callback: @escaping (ConversationInputBlockProvidingEvent) -> Void
    ) -> any ConversationInputBlockObserverHandle {
        blocks?.addObserver(callback) ?? NoopConversationInputBlockObserverHandle()
    }

    func addInputObserver(
        _ callback: @escaping (ConversationInputProvidingEvent) -> Void
    ) -> any ConversationInputProvidingObserverHandle {
        input?.addObserver(callback) ?? NoopConversationInputProvidingObserverHandle()
    }

    func addMessageSenderObserver(
        _ callback: @escaping (MessageSenderEvent) -> Void
    ) -> any MessageSenderObserverHandle {
        sender?.addMessageSenderObserver(callback) ?? NoopMessageSenderObserverHandle()
    }

    func addSelectedConversationObserver(
        _ callback: @escaping (UUID?) -> Void
    ) -> any SelectedConversationObserverHandle {
        conversations?.addSelectedConversationObserver(callback) ?? NoopSelectedConversationObserverHandle()
    }

    func addConversationStateObserver(
        _ callback: @escaping (ConversationStateEvent) -> Void
    ) -> any ConversationStateObserverHandle {
        conversationState?.addConversationStateObserver(callback) ?? NoopConversationStateObserverHandle()
    }
}

// MARK: - Noop 句柄（Provider 缺失时的空实现）

private final class NoopTextInputObserverHandle: TextInputObserverHandle {
    func cancel() {}
}

private final class NoopMessageSenderObserverHandle: MessageSenderObserverHandle {
    func cancel() {}
}

private final class NoopMessageEditingObserverHandle: MessageEditingObserverHandle {
    func cancel() {}
}
