import Foundation
import KitLLM
import Testing
@testable import PluginLLMProviderSettings

/// 下载面板的排队、取消与删除行为。
///
/// ## 为什么要有这些测试
///
/// 下载器一次只跑一个模型：用户在模型 A 下载途中点模型 B，B 会排队等待。
/// 若界面不显示排队状态，用户点击后看不到任何反馈，会以为点击没生效；
/// 若失败原因按「谁点的」归因，A 的失败会被记到 B 头上，用户看到的是
/// 错误的模型在报错。
@MainActor
@Suite("模型下载排队与删除")
struct ProviderModelDownloadQueueTests {

    /// 可编程状态的下载能力替身。
    @MainActor
    private final class StubDownloadCapability: ModelDownloadCapability {
        var modelCacheDirectoryURL: URL { URL(fileURLWithPath: "/tmp") }
        var state: LLMModelDownloadState
        /// `download(modelID:)` 期间同步执行，用来观察排队中途的状态。
        var onDownload: ((String) -> Void)?
        /// `download(modelID:)` 返回前写入的状态。
        var stateAfterDownload: LLMModelDownloadState?
        var deleteError: Error?
        private(set) var downloadCalls: [String] = []
        private(set) var cancelCallCount = 0
        private(set) var refreshCallCount = 0

        init(state: LLMModelDownloadState = .init()) {
            self.state = state
        }

        var downloadState: LLMModelDownloadState { state }

        func refreshDownloadState() { refreshCallCount += 1 }
        func setDownloadSpeedLimit(bytesPerSecond: Int?) {}

        func download(modelID: String) async {
            downloadCalls.append(modelID)
            onDownload?(modelID)
            if let stateAfterDownload { state = stateAfterDownload }
        }

        func pauseDownload() {}

        func resumeDownload() async {}

        func cancelDownload() {
            cancelCallCount += 1
            state = LLMModelDownloadState(status: .idle)
        }

        func deleteDownloadedModel(modelID: String) throws {
            if let deleteError { throw deleteError }
        }
    }

    private struct DeleteBlocked: LocalizedError {
        var errorDescription: String? { "模型正在使用中" }
    }

    @Test("别的模型正在下载时点击下载会进入排队，结束后移出队列")
    func enqueuesWhileAnotherModelIsActive() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        let viewModel = ProviderModelDownloadViewModel()
        var queuedDuringDownload: [String] = []
        capability.onDownload = { _ in queuedDuringDownload = viewModel.queuedModelIDs }

        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(queuedDuringDownload == ["model-b"], "排队中的模型必须可见")
        #expect(viewModel.queuedModelIDs.isEmpty, "自己的下载结束后应移出队列")
    }

    @Test("空闲时点击下载不进入排队")
    func doesNotEnqueueWhenIdle() async {
        let capability = StubDownloadCapability(state: LLMModelDownloadState(status: .idle))
        let viewModel = ProviderModelDownloadViewModel()
        var queuedDuringDownload: [String] = []
        capability.onDownload = { _ in queuedDuringDownload = viewModel.queuedModelIDs }

        await viewModel.startDownload(modelID: "model-a", capability: capability)

        #expect(queuedDuringDownload.isEmpty)
    }

    @Test("同一个模型重复点击不会重复入队")
    func repeatedClicksDoNotDuplicateQueueEntry() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        let viewModel = ProviderModelDownloadViewModel()
        var queuedDuringDownload: [String] = []
        capability.onDownload = { _ in queuedDuringDownload = viewModel.queuedModelIDs }

        await viewModel.startDownload(modelID: "model-b", capability: capability)
        capability.state = LLMModelDownloadState(status: .downloading, modelID: "model-a")
        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(queuedDuringDownload == ["model-b"])
    }

    @Test("排队的模型轮到自己时移出队列")
    func dequeuedWhenItBecomesActive() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        let viewModel = ProviderModelDownloadViewModel()
        var queuedBeforeActivation: [String] = []
        var queuedAfterActivation: [String] = []
        capability.onDownload = { _ in
            queuedBeforeActivation = viewModel.queuedModelIDs
            capability.state = LLMModelDownloadState(status: .downloading, modelID: "model-b")
            viewModel.apply(capability.state)
            queuedAfterActivation = viewModel.queuedModelIDs
        }

        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(queuedBeforeActivation == ["model-b"])
        #expect(queuedAfterActivation.isEmpty, "轮到自己时应移出队列")
    }

    @Test("下载器回到空闲时清空队列")
    func idleStateClearsQueue() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        let viewModel = ProviderModelDownloadViewModel()
        var queuedAfterIdle: [String] = []
        capability.onDownload = { _ in
            capability.state = LLMModelDownloadState(status: .idle)
            viewModel.apply(capability.state)
            queuedAfterIdle = viewModel.queuedModelIDs
        }

        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(queuedAfterIdle.isEmpty)
    }

    @Test("取消下载会清空排队中的模型")
    func cancelClearsQueue() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        let viewModel = ProviderModelDownloadViewModel()
        var queuedBeforeCancel: [String] = []
        capability.onDownload = { _ in
            queuedBeforeCancel = viewModel.queuedModelIDs
            viewModel.cancelDownload(capability: capability)
        }

        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(queuedBeforeCancel == ["model-b"])
        #expect(capability.cancelCallCount == 1)
        #expect(viewModel.queuedModelIDs.isEmpty)
    }

    @Test("失败属于别的模型时不把错误记到本次模型上")
    func failureOfAnotherModelIsNotAttributed() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        capability.stateAfterDownload = LLMModelDownloadState(
            status: .failed("网络不可用"),
            modelID: "model-a"
        )
        let viewModel = ProviderModelDownloadViewModel()

        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(viewModel.errorModelID == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("失败属于本次模型时记录到对应模型")
    func failureOfOwnModelIsAttributed() async {
        let capability = StubDownloadCapability(
            state: LLMModelDownloadState(status: .downloading, modelID: "model-a")
        )
        capability.stateAfterDownload = LLMModelDownloadState(
            status: .failed("磁盘空间不足"),
            modelID: "model-b"
        )
        let viewModel = ProviderModelDownloadViewModel()

        await viewModel.startDownload(modelID: "model-b", capability: capability)

        #expect(viewModel.errorModelID == "model-b")
        #expect(viewModel.errorMessage == "磁盘空间不足")
    }

    @Test("删除失败时把原因挂到该模型上")
    func deleteFailureIsReported() {
        let capability = StubDownloadCapability()
        capability.deleteError = DeleteBlocked()
        let viewModel = ProviderModelDownloadViewModel()

        viewModel.deleteModel(modelID: "model-a", capability: capability)

        #expect(viewModel.errorModelID == "model-a")
        #expect(viewModel.errorMessage == "模型正在使用中")
    }

    @Test("删除成功后刷新状态且不留错误")
    func deleteSuccessRefreshesState() {
        let capability = StubDownloadCapability()
        let viewModel = ProviderModelDownloadViewModel()

        viewModel.deleteModel(modelID: "model-a", capability: capability)

        #expect(viewModel.errorModelID == nil)
        #expect(capability.refreshCallCount == 1)
    }

    @Test("删除前先清掉上一次操作的错误")
    func deleteClearsPreviousError() {
        let capability = StubDownloadCapability()
        capability.deleteError = DeleteBlocked()
        let viewModel = ProviderModelDownloadViewModel()
        viewModel.deleteModel(modelID: "model-a", capability: capability)
        #expect(viewModel.errorModelID == "model-a")

        capability.deleteError = nil
        viewModel.deleteModel(modelID: "model-a", capability: capability)

        #expect(viewModel.errorModelID == nil)
        #expect(viewModel.errorMessage == nil)
    }
}
