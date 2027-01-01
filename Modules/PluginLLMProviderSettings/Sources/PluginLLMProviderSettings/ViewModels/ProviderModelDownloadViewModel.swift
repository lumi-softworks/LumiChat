import Combine
import Foundation
import KitLLM

/// View state for a provider's model download panel.
@MainActor
public final class ProviderModelDownloadViewModel: ObservableObject {
    @Published public private(set) var downloadState: LLMModelDownloadState
    /// 最近一次下载/删除失败的模型 id（`nil` 表示无错误）。
    @Published public private(set) var errorModelID: String?
    /// 最近一次下载/删除失败的错误信息。
    @Published public private(set) var errorMessage: String?
    /// 已点下载、正在排队等待前一个模型完成的模型 id（按点击顺序）。
    ///
    /// 下载器一次只跑一个模型；排队中的模型若不显示出来，用户点击后看不到
    /// 任何反馈，会以为点击没生效而反复点。
    @Published public private(set) var queuedModelIDs: [String] = []

    public init(initialState: LLMModelDownloadState = .init()) {
        downloadState = initialState
    }

    func apply(_ state: LLMModelDownloadState) {
        // 排队列表必须每次都跟着状态走：状态与当前值相同时若直接早退，
        // 下载器回到空闲（队列已空）就永远清不掉残留的排队项。
        syncQueue(with: state)
        guard downloadState != state else { return }
        downloadState = state
    }

    /// 清除当前错误状态（开始新操作前调用）。
    func clearError() {
        errorModelID = nil
        errorMessage = nil
    }

    /// 记录一次下载/删除错误。
    func reportError(modelID: String, message: String) {
        errorModelID = modelID
        errorMessage = message
    }

    // MARK: - 下载操作

    /// 开始下载模型；结束后把失败原因记录到对应模型。
    ///
    /// 下载失败若不落到 `errorModelID` / `errorMessage`，界面就会把一次
    /// 失败静默呈现成「可重新下载」的普通状态，用户看不到任何原因。
    func startDownload(modelID: String, capability: any ModelDownloadCapability) async {
        clearError()
        markQueuedIfNeeded(modelID: modelID, state: capability.downloadState)
        await capability.download(modelID: modelID)
        capability.refreshDownloadState()
        apply(capability.downloadState)
        dequeue(modelID)
        reportFailureIfNeeded(modelID: modelID, capability: capability)
    }

    /// 继续下载模型；结束后把失败原因记录到对应模型。
    ///
    /// 与 ``startDownload(modelID:capability:)`` 走同一套失败处理：继续
    /// 下载同样可能失败（网络断开、文件校验不通过等），不能只恢复按钮而
    /// 不给用户任何提示。
    func resumeDownload(modelID: String, capability: any ModelDownloadCapability) async {
        clearError()
        await capability.resumeDownload()
        capability.refreshDownloadState()
        apply(capability.downloadState)
        reportFailureIfNeeded(modelID: modelID, capability: capability)
    }

    /// 取消下载：进行中的任务与排队中的模型一起清掉。
    func cancelDownload(capability: any ModelDownloadCapability) {
        clearError()
        queuedModelIDs.removeAll()
        capability.cancelDownload()
        capability.refreshDownloadState()
        apply(capability.downloadState)
    }

    /// 删除已下载的模型；删除失败（如模型仍在内存中）时把原因挂到该模型上。
    func deleteModel(modelID: String, capability: any ModelDownloadCapability) {
        clearError()
        do {
            try capability.deleteDownloadedModel(modelID: modelID)
            capability.refreshDownloadState()
            apply(capability.downloadState)
        } catch {
            reportError(modelID: modelID, message: error.localizedDescription)
        }
    }

    // MARK: - 排队状态

    /// 另一个模型正在下载或暂停时，本次点击进入排队。
    private func markQueuedIfNeeded(modelID: String, state: LLMModelDownloadState) {
        let isBusy = state.status == .downloading || state.status == .paused
        guard isBusy, state.modelID != modelID, !queuedModelIDs.contains(modelID) else { return }
        queuedModelIDs.append(modelID)
    }

    private func dequeue(_ modelID: String) {
        queuedModelIDs.removeAll { $0 == modelID }
    }

    /// 排队列表跟随下载器状态：轮到谁就移除谁，下载器回到空闲说明队列已空。
    private func syncQueue(with state: LLMModelDownloadState) {
        guard !queuedModelIDs.isEmpty else { return }
        if state.status == .idle {
            queuedModelIDs.removeAll()
            return
        }
        guard state.status == .downloading || state.status == .paused,
              let activeModelID = state.modelID else { return }
        dequeue(activeModelID)
    }

    /// 下载状态为 `.failed` 时把失败原因记录到对应模型。
    ///
    /// 状态取自 capability（下载器的权威快照），而不是 ViewModel 自己的
    /// 副本：副本靠 observer 异步同步，操作刚结束时可能还是旧值。
    private func reportFailureIfNeeded(modelID: String, capability: any ModelDownloadCapability) {
        let state = capability.downloadState
        guard case let .failed(message) = state.status else { return }
        // 供应商带出失败模型 id 时必须匹配才归因：排队下载时前一个模型的失败
        // 否则会被记到后一个模型头上。供应商未带 id 时只能按发起方归因。
        guard state.modelID == nil || state.modelID == modelID else { return }
        reportError(modelID: modelID, message: message)
    }
}
