import Combine
import Foundation
import KitLLM

/// 单个供应商详情唯一的数据来源与交互入口。
///
/// API Key 读写、选中模型、自定义供应商编辑/删除与下载能力全部收敛到这里；
/// View 不再直接持有 `LLMManaging`、`SuperLLMProvider` 或 Store，
/// 也不再对外部 Provider 做 downcast。
@MainActor
final class ProviderDetailViewModel: ObservableObject {
    @Published var apiKey = ""
    @Published private(set) var savedAPIKey = ""
    @Published private(set) var apiKeySaveError: String?
    /// API Key 是否以明文展示。
    ///
    /// 属于当前供应商：ViewModel 按供应商缓存，切换供应商会拿到另一份
    /// 实例，明文状态因此不会传播到另一个凭据（issue #942）。
    @Published var isAPIKeyRevealed = false
    @Published private(set) var isCustomProvider = false
    @Published private(set) var providerID: String
    @Published private(set) var displayName: String
    @Published private(set) var providerDescription: String
    @Published private(set) var websiteURL: URL?
    @Published private(set) var isLocal: Bool
    @Published private(set) var models: [LLMModelInfo] = []
    /// 用户自定义模型的 id 集合：决定哪一行可以删除、以及是否显示「自定义」标记。
    @Published private(set) var userDefinedModelIDs: Set<String> = []
    /// 最近一次模型写操作失败的原因（成功后清空）。
    @Published private(set) var modelEditError: String?
    @Published private(set) var selectedModelID: String?
    @Published private(set) var downloadCapability: (any ModelDownloadCapability)?
    @Published private(set) var downloadViewModel: ProviderModelDownloadViewModel?
    /// 远程模型列表是否正在刷新（刷新期间禁用刷新入口）。
    @Published private(set) var isRefreshingModels = false
    /// 最近一次刷新失败的原因（成功后清空）。
    @Published private(set) var modelRefreshError: String?
    /// 删除自定义供应商失败的原因（成功后清空）。
    @Published private(set) var customProviderRemoveError: String?

    private let capability: any ProviderSettingsCapability
    private var customCancellable: AnyCancellable?
    private var modelsCancellable: AnyCancellable?
    private var selectionCancellable: AnyCancellable?

    init(
        capability: any ProviderSettingsCapability,
        providerID: String,
        downloadViewModel: ProviderModelDownloadViewModel?
    ) {
        self.capability = capability
        self.providerID = providerID
        self.downloadViewModel = downloadViewModel
        let info = capability.provider(id: providerID)?.providerInfo
        displayName = info?.displayName ?? providerID
        providerDescription = info?.description ?? ""
        websiteURL = info?.websiteURL
        isLocal = info?.isLocal ?? false
        // 优先读取动态模型池（远程型：availableModels；静态型：providerInfo.models）
        models = capability.availableModels(for: providerID)
        userDefinedModelIDs = capability.userModelsEditor(for: providerID)?.userDefinedModelIDs ?? []
        selectedModelID = capability.selectedModelID
        downloadCapability = capability.makeModelDownloadCapability(for: providerID)
        isCustomProvider = capability.isCustomProvider(id: providerID)
        loadAPIKey()
        customCancellable = capability.customProviderConfigurationsPublisher.sink { [weak self] configurations in
            guard let self else { return }
            // 保存/删除自定义供应商会替换同 ID 的 Provider 并广播配置变化；详情按 ID
            // 永久缓存，必须重读名称/描述/站点/模型，否则永久停在初始化快照（#335）。
            let info = self.capability.provider(id: self.providerID)?.providerInfo
            self.displayName = info?.displayName ?? self.providerID
            self.providerDescription = info?.description ?? ""
            self.websiteURL = info?.websiteURL
            self.isLocal = info?.isLocal ?? false
            self.models = self.capability.availableModels(for: self.providerID)
            self.userDefinedModelIDs = self.capability.userModelsEditor(for: self.providerID)?.userDefinedModelIDs ?? []
            // @Published 在 willSet 广播，此刻 store.configurations 仍是旧值；
            // 自定义身份要用广播带来的新配置判断，否则删除后仍标记为自定义。
            self.isCustomProvider = configurations.contains { $0.id == self.providerID }
        }
        // 订阅远程模型刷新事件：当前 provider 刷新成功后刷新 models。
        modelsCancellable = capability.modelsUpdatedPublisher
            .filter { $0 == providerID }
            .sink { [weak self] _ in
                guard let self else { return }
                self.models = self.capability.availableModels(for: providerID)
                self.userDefinedModelIDs = self.capability.userModelsEditor(for: providerID)?.userDefinedModelIDs ?? []
            }
        // 全局选中可能在别处变化（其他供应商、模型选择器、会话联动），
        // 「当前」标记必须跟着全局值走，不能停在初始化时的快照（issue #940）。
        selectionCancellable = capability.selectionChangedPublisher
            .sink { [weak self] in
                guard let self else { return }
                self.selectedModelID = self.capability.selectedModelID
            }
    }

    // MARK: - Derived

    var canEditCustomProvider: Bool {
        isCustomProvider
    }

    /// 当前供应商是否有远程模型源（决定是否展示刷新入口）。
    var canRefreshModels: Bool {
        capability.usesRemoteModelList(providerID: providerID)
    }

    // MARK: - 用户意图

    func select(modelID: String) {
        guard let globalModelID = capability.modelID(providerID: providerID, model: modelID) else { return }
        capability.select(modelID: globalModelID)
        selectedModelID = capability.selectedModelID
    }

    func isModelSelected(_ modelID: String) -> Bool {
        capability.modelID(providerID: providerID, model: modelID) == selectedModelID
    }

    /// 刷新当前供应商的远程模型列表。
    ///
    /// 成功后由 `modelsUpdatedPublisher` 驱动 `models` 同步更新；
    /// 失败时保留旧模型池，并把错误原因留在 `modelRefreshError` 供界面展示。
    func refreshModels() async {
        guard canRefreshModels, !isRefreshingModels else { return }
        isRefreshingModels = true
        modelRefreshError = nil
        defer { isRefreshingModels = false }
        do {
            try await capability.refreshModels(providerID: providerID)
        } catch {
            modelRefreshError = error.localizedDescription
        }
    }

    /// 保存 API Key。
    ///
    /// 写入接口不抛错，所以保存后回读校验：读到旧值说明凭据没有落盘，
    /// 把错误留在 `apiKeySaveError`，并保持「已保存」与输入框原样，
    /// 不能向用户展示成功（#563）。
    func saveAPIKey() {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        capability.setAPIKey(trimmed, for: providerID)
        let stored = capability.apiKey(for: providerID)
        if stored == trimmed {
            savedAPIKey = trimmed
            apiKey = trimmed
            apiKeySaveError = nil
        } else {
            apiKeySaveError = String(
                localized: "Failed to save the API key. Check that the app can write to your keychain and try again.",
                defaultValue: "API Key 保存失败：无法写入钥匙串，请检查权限后重试。",
                bundle: .module
            )
        }
    }

    /// 删除 API Key。
    ///
    /// 删除后回读校验：仍能读到旧值说明删除失败，把错误留在
    /// `apiKeySaveError`，界面与缓存保持原样，避免旧 Key 在重启后又
    /// 出现、表现成「删了又回来」（#563）。
    func removeAPIKey() {
        capability.removeAPIKey(for: providerID)
        let stored = capability.apiKey(for: providerID)
        if stored.isEmpty {
            savedAPIKey = ""
            apiKey = ""
            apiKeySaveError = nil
        } else {
            apiKeySaveError = String(
                localized: "Failed to remove the API key. It was kept in the keychain.",
                defaultValue: "API Key 删除失败：钥匙串中仍保留原值。",
                bundle: .module
            )
        }
    }

    /// 删除当前自定义供应商。
    ///
    /// 落盘失败时 Store 会保留原配置，这里把错误留在
    /// `customProviderRemoveError`，避免界面表现为「删了但还在」。
    func removeCustomProvider() {
        customProviderRemoveError = nil
        do {
            try capability.removeCustomProvider(id: providerID)
        } catch {
            customProviderRemoveError = error.localizedDescription
        }
    }

    func makeCustomProviderEditor() -> CustomCloudProviderEditor? {
        capability.makeCustomProviderEditor(
            configuration: capability.customProviderConfiguration(id: providerID)
        )
    }

    // MARK: - 用户模型

    /// 供应商是否开放用户自定义模型列表编辑。
    ///
    /// 只有遵守 `UserModelListProviding` 的供应商才有写入口；本地模型走下载流程，
    /// 不在此列。
    var canEditModels: Bool {
        capability.userModelsEditor(for: providerID) != nil
    }

    func isUserDefinedModel(_ modelID: String) -> Bool {
        userDefinedModelIDs.contains(modelID)
    }

    /// 新增模型，或按同 id 覆盖已有模型（含内置模型）。
    ///
    /// 成功后重读动态模型池并广播，模型选择器与设置页同步；失败时保留
    /// `modelEditError` 并返回 `false`，调用方据此保持表单打开。
    @discardableResult
    func saveModel(_ model: LLMModelInfo) -> Bool {
        guard let editor = capability.userModelsEditor(for: providerID) else { return false }
        modelEditError = nil
        do {
            try editor.addUserModel(model)
            didChangeUserModels()
            return true
        } catch {
            modelEditError = error.localizedDescription
            return false
        }
    }

    /// 删除一个用户模型。
    ///
    /// 内置模型没有删除语义，只能编辑覆盖；调用方应先判断 `isUserDefinedModel`。
    func removeModel(id modelID: String) {
        guard let editor = capability.userModelsEditor(for: providerID),
              userDefinedModelIDs.contains(modelID)
        else {
            return
        }
        modelEditError = nil
        do {
            try editor.removeUserModel(id: modelID)
            didChangeUserModels()
        } catch {
            modelEditError = error.localizedDescription
        }
    }

    /// 清空用户模型，回到供应商内置清单。
    func resetModels() {
        guard let editor = capability.userModelsEditor(for: providerID) else { return }
        modelEditError = nil
        do {
            try editor.resetUserModels()
            didChangeUserModels()
        } catch {
            modelEditError = error.localizedDescription
        }
    }

    /// 写操作后同步本地快照，并广播给其他界面（模型选择器等）。
    private func didChangeUserModels() {
        userDefinedModelIDs = capability.userModelsEditor(for: providerID)?.userDefinedModelIDs ?? []
        models = capability.availableModels(for: providerID)
        capability.notifyModelsChanged(providerID: providerID)
    }

    // MARK: - Private

    private func loadAPIKey() {
        savedAPIKey = capability.apiKey(for: providerID)
        apiKey = savedAPIKey
        apiKeySaveError = nil
    }
}
