import Combine
import Foundation
import KitLLM
import LumiUI
import ProviderConversation
import ProviderLLMManager
import Testing
@testable import PluginModelSelector

/// 选择未落盘的本地模型时必须先确认，而不是静默切换。
///
/// 切换本身不会下载：权重要等到下一次发送才在后台拉取，用户会在没有预期的情况下
/// 被占满带宽与磁盘。已下载 / 下载中 / 暂停中的模型直接切换；远程供应商没有下载
/// 这回事，同样直接切换。
@Suite("Pending download selection")
@MainActor
struct ModelSelectorPendingDownloadTests {

    // MARK: - 需要确认

    @Test("未下载模型挂起确认，不写入选择也不开始下载")
    func undownloadedModelRequestsConfirmation() throws {
        let provider = Self.makeProvider(state: Self.idleState)
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m2")

        let pending = try #require(viewModel.pendingDownloadSelection)
        #expect(pending.providerID == provider.providerID)
        #expect(pending.model == "m2")
        #expect(pending.displayName == "Model Two")
        #expect(pending.sizeBytes == 4 * Self.gigabyte)
        #expect(selection.selectCalls == 0)
        #expect(provider.requestedModelIDs.isEmpty)
    }

    @Test("下载失败的模型重新确认（需要重试下载）")
    func failedModelRequestsConfirmation() throws {
        let provider = Self.makeProvider(state: LLMModelDownloadState(
            status: .failed("网络中断"),
            modelID: "m2",
            downloadedModelIDs: ["m1"]
        ))
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m2")

        #expect(viewModel.pendingDownloadSelection?.model == "m2")
        #expect(selection.selectCalls == 0)
    }

    // MARK: - 直接切换

    @Test("已下载模型直接切换，不弹确认")
    func downloadedModelSelectsImmediately() throws {
        let provider = Self.makeProvider(state: Self.idleState)
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m1")

        #expect(viewModel.pendingDownloadSelection == nil)
        #expect(selection.selectCalls == 1)
        #expect(selection.selectedModel == "m1")
        #expect(provider.requestedModelIDs.isEmpty)
    }

    @Test("下载中的模型直接切换（已在拉取，不再重复确认）")
    func downloadingModelSelectsImmediately() throws {
        let provider = Self.makeProvider(state: LLMModelDownloadState(
            status: .downloading,
            modelID: "m2",
            progress: .init(fractionCompleted: 0.3),
            downloadedModelIDs: ["m1"]
        ))
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m2")

        #expect(viewModel.pendingDownloadSelection == nil)
        #expect(selection.selectCalls == 1)
        #expect(provider.requestedModelIDs.isEmpty)
    }

    @Test("暂停中的模型直接切换（续传由下载器负责）")
    func pausedModelSelectsImmediately() throws {
        let provider = Self.makeProvider(state: LLMModelDownloadState(
            status: .paused,
            modelID: "m2",
            progress: .init(fractionCompleted: 0.6),
            downloadedModelIDs: ["m1"]
        ))
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m2")

        #expect(viewModel.pendingDownloadSelection == nil)
        #expect(selection.selectCalls == 1)
        #expect(provider.requestedModelIDs.isEmpty)
    }

    @Test("远程供应商没有下载概念，直接切换")
    func remoteProviderSelectsImmediately() throws {
        let provider = PlainProvider()
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "remote-1")

        #expect(viewModel.pendingDownloadSelection == nil)
        #expect(selection.selectCalls == 1)
    }

    // MARK: - 确认 / 取消

    @Test("确认后先切换再开始下载，并清空待确认项")
    func confirmSwitchesAndStartsDownload() async throws {
        let provider = Self.makeProvider(state: Self.idleState)
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m2")
        viewModel.confirmPendingDownloadSelection()
        await Self.settle()

        #expect(viewModel.pendingDownloadSelection == nil)
        #expect(selection.selectCalls == 1)
        #expect(selection.selectedProviderID == provider.providerID)
        #expect(selection.selectedModel == "m2")
        #expect(provider.requestedModelIDs == ["m2"])
    }

    @Test("取消后既不切换也不下载")
    func cancelKeepsSelectionAndSkipsDownload() async throws {
        let provider = Self.makeProvider(state: Self.idleState)
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.requestSelection(providerID: provider.providerID, model: "m2")
        viewModel.cancelPendingDownloadSelection()
        await Self.settle()

        #expect(viewModel.pendingDownloadSelection == nil)
        #expect(selection.selectCalls == 0)
        #expect(provider.requestedModelIDs.isEmpty)
    }

    @Test("没有待确认项时确认是空操作")
    func confirmWithoutPendingDoesNothing() async throws {
        let provider = Self.makeProvider(state: Self.idleState)
        let selection = SpySelection()
        let viewModel = try Self.makeViewModel(provider: provider, selection: selection)

        viewModel.confirmPendingDownloadSelection()
        await Self.settle()

        #expect(selection.selectCalls == 0)
        #expect(provider.requestedModelIDs.isEmpty)
    }

    // MARK: - 确认文案

    @Test("确认文案带体积，缺体积时退回无体积版本")
    func pendingMessageReflectsKnownSize() throws {
        let withSize = ModelSelectorViewModel.PendingDownloadSelection(
            providerID: "p",
            model: "m2",
            displayName: "Model Two",
            sizeBytes: 4 * Self.gigabyte
        )
        let size = ByteCountFormatter.string(fromByteCount: 4 * Self.gigabyte, countStyle: .file)
        #expect(
            withSize.messageText == String(
                format: pluginLocalization.string("%@ isn't downloaded yet (about %@)."),
                "Model Two",
                size
            )
        )

        let unknownSize = ModelSelectorViewModel.PendingDownloadSelection(
            providerID: "p",
            model: "m2",
            displayName: "Model Two",
            sizeBytes: nil
        )
        #expect(
            unknownSize.messageText == String(
                format: pluginLocalization.string("%@ isn't downloaded yet."),
                "Model Two"
            )
        )

        let zeroSize = ModelSelectorViewModel.PendingDownloadSelection(
            providerID: "p",
            model: "m2",
            displayName: "Model Two",
            sizeBytes: 0
        )
        #expect(zeroSize.messageText == unknownSize.messageText)
    }

    // MARK: - 本地化

    @Test("下载确认相关词条在编译产物里都有译文")
    func downloadConfirmationKeysAreTranslated() throws {
        let keys = [
            "Download this model?",
            "Download and Switch",
            "%@ isn't downloaded yet.",
            "%@ isn't downloaded yet (about %@).",
            "About %@",
        ]

        for language in ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de", "fr", "es"] {
            let table = try Self.compiledStrings(language: language)
            for key in keys {
                #expect(table[key] != nil, "\(language) 缺少词条：\(key)")
            }
        }
    }

    // MARK: - Helpers

    private static let gigabyte: Int64 = 1_073_741_824

    /// 空闲态：m1 已落盘，m2 未下载。
    private static var idleState: LLMModelDownloadState {
        LLMModelDownloadState(status: .idle, downloadedModelIDs: ["m1"])
    }

    private static func makeProvider(state: LLMModelDownloadState) -> PendingDownloadProvider {
        PendingDownloadProvider(
            models: [
                LLMModelInfo(id: "m1", displayName: "Model One"),
                LLMModelInfo(
                    id: "m2",
                    displayName: "Model Two",
                    downloadSizeBytes: 4 * gigabyte
                ),
            ],
            state: state
        )
    }

    private static func makeViewModel(
        provider: ManagedLLMProvider,
        selection: SpySelection
    ) throws -> ModelSelectorViewModel {
        let manager = DefaultLLMManager()
        try manager.register(provider)
        let viewModel = ModelSelectorViewModel(
            box: LLMProviderManagerBox(manager: manager, selection: selection),
            usageStore: ProviderUsageStore(directory: nil),
            toastCapability: ModelSelectorToastCapabilityAdapter(toast: nil)
        )
        viewModel.selectedProviderID = provider.providerID
        return viewModel
    }

    /// 给 `Task { await downloader.download(modelID:) }` 一个执行窗口。
    private static func settle() async {
        try? await Task.sleep(nanoseconds: 50_000_000)
    }

    private static func compiledStrings(language: String) throws -> [String: String] {
        let bundle = pluginLocalization.bundle
        let lprojPath = try #require(bundle.path(forResource: language, ofType: "lproj"))
        let stringsPath = (lprojPath as NSString).appendingPathComponent("Localizable.strings")
        return try #require(NSDictionary(contentsOfFile: stringsPath) as? [String: String])
    }
}

/// 带下载能力的本地供应商替身，记录收到的下载请求。
@MainActor
private final class PendingDownloadProvider: ManagedLLMProvider, LLMModelDownloadProviding {
    let providerInfo: LLMProviderInfo
    private let subject: CurrentValueSubject<LLMModelDownloadState, Never>
    private(set) var requestedModelIDs: [String] = []

    init(models: [LLMModelInfo], state: LLMModelDownloadState) {
        providerInfo = LLMProviderInfo(
            id: "pending-download-provider",
            displayName: "Local",
            defaultModel: models[0].id,
            models: models,
            isLocal: true
        )
        subject = CurrentValueSubject(state)
    }

    var providerID: String { providerInfo.id }

    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        LLMResponse(content: "ok", model: request.model)
    }

    // MARK: LLMModelDownloadProviding

    var downloadState: LLMModelDownloadState { subject.value }
    var downloadStatePublisher: AnyPublisher<LLMModelDownloadState, Never> {
        subject.eraseToAnyPublisher()
    }
    var modelCacheDirectoryURL: URL {
        URL(fileURLWithPath: "/tmp/lumi-pending-download-test", isDirectory: true)
    }

    func download(modelID: String) async {
        requestedModelIDs.append(modelID)
    }

    func pauseDownload() {}
    func resumeDownload() async {}
    func cancelDownload() {}
    func deleteDownloadedModel(modelID: String) throws {}
    func setDownloadSpeedLimit(bytesPerSecond: Int?) {}
    func refreshDownloadState() {}
}

/// 不支持下载的远程供应商替身。
@MainActor
private final class PlainProvider: ManagedLLMProvider {
    let providerInfo = LLMProviderInfo(
        id: "plain-pending-provider",
        displayName: "Plain",
        defaultModel: "remote-1",
        models: [LLMModelInfo(id: "remote-1")]
    )

    var providerID: String { providerInfo.id }

    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        LLMResponse(content: "ok", model: request.model)
    }
}

@MainActor
private final class SpySelection: ModelSelectionCapability {
    var selectedConversationID: UUID?
    var selectedProviderID: String?
    var selectedModel: String?
    private(set) var selectCalls = 0
    private var observers: [(ConversationEvent) -> Void] = []

    func select(providerID: String, model: String?) {
        selectCalls += 1
        selectedProviderID = providerID
        selectedModel = model
        // 真实 adapter 写入后会同步广播，box 据此刷新快照。
        observers.forEach { $0(.providerChanged(UUID())) }
    }

    func addConversationObserver(
        _ callback: @escaping (ConversationEvent) -> Void
    ) -> any ConversationObserverHandle {
        observers.append(callback)
        return SpyConversationObserverHandle()
    }
}

@MainActor
private final class SpyConversationObserverHandle: ConversationObserverHandle {
    func cancel() {}
}
