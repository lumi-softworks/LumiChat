import Combine
import Foundation
import KitLLM
import KitUserModels
import ProviderLLMManager
import ProviderMessage

/// 模型选择器唯一的数据来源与交互入口。
///
/// 供应商/模型目录快照、选中态、用量、搜索与分类状态全部收敛到这里；
/// Provider/用量变化由本 VM 内部订阅（等价于插件层 Observer 的职责），
/// View 不再持有 `LLMProviderManagerBox` 的 ObserverHandle 或外部 ObservableObject。
@MainActor
final class ModelSelectorViewModel: ObservableObject {
    /// 等待用户确认「下载并切换」的本地模型。
    struct PendingDownloadSelection: Equatable {
        let providerID: String
        let model: String
        let displayName: String
        /// 下载体积（字节）；元数据未提供时为 `nil`。
        let sizeBytes: Int64?

        /// 确认弹窗正文：带上体积，用户能判断现在下载是否合适。
        var messageText: String {
            guard let sizeBytes, sizeBytes > 0 else {
                return String(format: pluginLocalization.string("%@ isn't downloaded yet."), displayName)
            }
            let size = ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
            return String(
                format: pluginLocalization.string("%@ isn't downloaded yet (about %@)."),
                displayName,
                size
            )
        }
    }

    @Published private(set) var revision = 0
    /// 浏览游标：用户当前点开的供应商，只决定右栏展示哪些模型，不写回内核。
    ///
    /// 与 `activeProviderID` 必须分开：前者是导航态，后者是真正生效的选择。
    @Published var selectedProviderID: String?
    /// 实际生效的供应商（已提交到会话/全局设置）。
    ///
    /// 供应商列表右侧的对号由它决定，与浏览高亮互不干扰。
    @Published private(set) var activeProviderID: String?
    @Published private(set) var selectedModel: String?
    @Published private(set) var selectedModelID: String?
    @Published private(set) var providerInfos: [LLMProviderInfo] = []
    @Published private(set) var modelIDs: [String: [String]] = [:]
    /// providerID -> 模型元数据（动态模型池）。
    ///
    /// 与 `modelIDs` 同源。远程刷新新增的模型只存在于动态池，
    /// 读取 `providerInfo.models` 会漏掉它们。
    @Published private(set) var modelInfos: [String: [LLMModelInfo]] = [:]
    @Published private(set) var usageRecords: [String: ProviderUsageRecord] = [:]
    /// 按模型聚合的历史生成速度统计（最近 30 天、跨会话 token 加权平均）。
    ///
    /// 弹窗打开时异步加载（见 ``loadModelSpeedStats()``）；无样本的模型
    /// 不出现在列表中，对应行不显示速度标签。
    @Published private(set) var modelSpeedStats: [ModelSpeedStat] = []
    /// providerID -> 下载器状态快照。
    ///
    /// 只有实现 `LLMModelDownloadProviding` 的供应商才会出现在这里；
    /// 视图据此判断某个模型是否已下载。
    @Published private(set) var downloadStates: [String: LLMModelDownloadState] = [:]
    /// 左栏供应商搜索词。
    ///
    /// 必须与 `modelSearchText` 分开：两栏同屏展示，共用同一个词会让
    /// 「搜供应商」顺带把右栏模型筛空（#1030）。
    @Published var providerSearchText = ""
    /// 右栏模型搜索词。
    @Published var modelSearchText = ""
    @Published var selectedScope = ProviderScope.cloud
    @Published var selectedCategory = ModelCategory.all
    /// 等待确认的「下载并切换」请求；`nil` 表示没有待确认的选择。
    @Published private(set) var pendingDownloadSelection: PendingDownloadSelection?

    /// 展示模型搜索框的模型数量下限。
    ///
    /// 模型不超过该数量时，列表一屏即可看全，搜索框只占空间不创造价值。
    static let modelSearchThreshold = 8

    private let box: LLMProviderManagerBox
    private let usageStore: ProviderUsageStore
    private let toastCapability: ModelSelectorToastCapability
    /// 消息存储；速度统计的唯一数据源。`nil`（测试或存储缺失）时速度不可用。
    private let messages: (any MessageManaging)?
    /// 进行中的速度统计加载任务；弹窗每次打开都重新加载（新一轮对话会改变速度）。
    private var speedStatsTask: Task<Void, Never>?
    private var boxObserverHandle: (any LLMProviderManagerBox.ObserverHandle)?
    private var usageCancellable: AnyCancellable?
    /// providerID -> 下载器状态订阅；供应商注销时一并取消。
    private var downloadCancellables: [String: AnyCancellable] = [:]

    init(
        box: LLMProviderManagerBox,
        usageStore: ProviderUsageStore,
        toastCapability: ModelSelectorToastCapability,
        messages: (any MessageManaging)? = nil
    ) {
        self.box = box
        self.usageStore = usageStore
        self.toastCapability = toastCapability
        self.messages = messages

        selectedProviderID = box.selectedProviderID ?? box.providerInfos.first?.id
        selectedModel = box.selectedModel
        refreshSnapshots()

        boxObserverHandle = box.addObserver { [weak self] _ in
            self?.refreshSnapshots()
        }
        usageCancellable = usageStore.$records.sink { [weak self] records in
            self?.usageRecords = records
        }
    }

    /// 插件卸载时调用，释放外部观察订阅。
    func cancel() {
        boxObserverHandle?.cancel()
        boxObserverHandle = nil
        usageCancellable?.cancel()
        usageCancellable = nil
        speedStatsTask?.cancel()
        speedStatsTask = nil
        downloadCancellables.removeAll()
        downloadStates.removeAll()
    }

    // MARK: - Derived

    var buttonLabel: String {
        guard let selectedModelID,
              let route = box.modelRoute(for: selectedModelID) else {
            return "Select Provider"
        }
        return "\(route.providerInfo.displayName) · \(route.modelInfo.displayName)"
    }

    func providerInfo(id: String) -> LLMProviderInfo? {
        providerInfos.first { $0.id == id }
    }

    /// 范围筛选 + 供应商搜索词过滤并排序后的供应商列表。
    ///
    /// 与 `visibleModels(for:)` 对称：过滤规则放在 ViewModel 里，
    /// 与模型搜索使用各自独立的查询词（#1030）。
    func visibleProviders(_ providers: [LLMProviderInfo]) -> [LLMProviderInfo] {
        let filtered = providers.filter(matchesActiveFilters)
        let sorted: [LLMProviderInfo]
        if selectedScope == .frequent {
            sorted = filtered.sorted {
                isMoreFrequentlyUsed($0.id, than: $1.id)
            }
        } else {
            sorted = filtered.sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
        }
        let query = providerSearchText
        guard !query.isEmpty else { return sorted }
        return sorted.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    func models(for providerID: String) -> [String] {
        modelIDs[providerID] ?? []
    }

    /// 指定供应商下某个模型的下载状态。
    ///
    /// 供应商不支持下载（未实现 `LLMModelDownloadProviding`）时返回 `.unavailable`，
    /// 视图据此隐藏下载角标。
    func downloadStatus(providerID: String, model: String) -> ModelDownloadStatus {
        guard let state = downloadStates[providerID] else { return .unavailable }
        return ModelDownloadStatus(state: state, modelID: model)
    }

    /// 指定供应商的模型元数据（动态模型池）。
    ///
    /// 远程刷新新增的模型不在 `providerInfo.models` 中，必须查这里。
    func modelInfoMap(for providerID: String) -> [String: LLMModelInfo] {
        guard let models = modelInfos[providerID] else { return [:] }
        return Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
    }

    /// 指定供应商声明的轻量任务模型 id（对话标题、上下文摘要等幕后调用）。
    ///
    /// 供应商未声明时返回 `nil`——此时这些幕后任务回退到对话主模型。
    /// 声明值若已被上游下线，也不会出现在模型列表里，因此这里不必再校验模型池。
    func utilityModelID(for providerID: String) -> String? {
        providerInfo(id: providerID)?.recommendedUtilityModel
    }

    /// 指定模型是否为该供应商声明的轻量任务模型。
    ///
    /// 仅用于 UI 标记，不影响选择、筛选或路由。
    func isUtilityModel(providerID: String, model: String) -> Bool {
        utilityModelID(for: providerID) == model
    }

    /// 类别筛选 + 搜索框文本过滤后的可见模型列表。
    ///
    /// 从 View 下沉到此处：渲染逻辑只依赖 ViewModel 快照，可被单元测试直接覆盖，
    /// 也避免 View 里重复实现同一套过滤规则。
    func visibleModels(for providerID: String) -> [String] {
        let models = models(for: providerID)
        let infos = modelInfoMap(for: providerID)
        let query = activeModelSearchText

        return models
            .filter { model in
                selectedCategory.includes(model: model, modelInfo: infos[model])
            }
            .sorted { lhs, rhs in
                let lhsName = infos[lhs]?.displayName ?? lhs
                let rhsName = infos[rhs]?.displayName ?? rhs
                return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
            }
            .filter { model in
                query.isEmpty
                    || model.localizedCaseInsensitiveContains(query)
                    || (infos[model]?.displayName ?? model).localizedCaseInsensitiveContains(query)
            }
    }

    /// 给定模型数量是否值得展示搜索框。
    func shouldShowSearchBar(modelCount: Int) -> Bool {
        modelCount > Self.modelSearchThreshold
    }

    /// 当前选中供应商的模型是否多到值得展示搜索框。
    var showsModelSearchBar: Bool {
        guard let selectedProviderID else { return false }
        return shouldShowSearchBar(modelCount: models(for: selectedProviderID).count)
    }

    /// 实际参与过滤的搜索文本；搜索框不可见时一律视为未搜索，
    /// 避免残留文本把模型从列表里悄悄筛掉。
    var activeModelSearchText: String {
        showsModelSearchBar ? modelSearchText : ""
    }

    /// 当前行是否为全局生效中的模型。
    ///
    /// `activeProviderID` 与 `selectedModel` 都是从 `selectedModelID` 解析出来的
    /// 同一份快照，因此这里的比对与「构造 `LLMModelID` 后比较 rawValue」等价，
    /// 但不再回查管理器：管理器侧会重新扫描整个动态模型池，远程供应商每次
    /// 读取还会重建合并列表；列表每行渲染都调一次会把选择器拖成 O(V×M)
    /// 的主线程开销（#1255）。
    func isSelected(providerID: String, model: String) -> Bool {
        providerID == activeProviderID && model == selectedModel
    }

    func usageCount(for providerID: String) -> Int {
        usageRecords[providerID]?.count ?? 0
    }

    func isMoreFrequentlyUsed(_ lhs: String, than rhs: String) -> Bool {
        usageStore.isMoreFrequentlyUsed(lhs, than: rhs)
    }

    // MARK: - Model Speed Stats

    /// 速度统计的查询窗口：最近 30 天（与 token 趋势图一致）。
    ///
    /// 窗口内的样本足够新鲜且查询量可控；太久的样本（换过网络环境、
    /// 供应商升级）参考价值低。
    static let speedWindow: TimeInterval = 30 * 24 * 60 * 60

    /// 指定模型的历史生成速度统计；无样本时返回 `nil`（不显示速度标签）。
    func speedStat(providerID: String, model: String) -> ModelSpeedStat? {
        modelSpeedStats.first {
            $0.providerID == providerID && $0.modelName == model
        }
    }

    /// 异步加载模型速度统计（弹窗每次打开时调用）。
    ///
    /// 每次都重新加载：上一轮对话的产出会改变模型的平均速度。
    /// 聚合在消息存储侧后台执行（SQLite 直读，不占主线程）。
    func loadModelSpeedStats() {
        guard let messages else {
            modelSpeedStats = []
            return
        }
        speedStatsTask?.cancel()
        speedStatsTask = Task { [weak self] in
            let since = Date().addingTimeInterval(-Self.speedWindow)
            let stats = await messages.modelSpeedStats(since: since)
            guard !Task.isCancelled else { return }
            self?.modelSpeedStats = stats
        }
    }

    // MARK: - User-defined model list

    /// 指定供应商是否开放用户自定义模型列表。
    func canEditModels(providerID: String) -> Bool {
        box.manager.provider(id: providerID) is any UserModelListProviding
    }

    /// 指定供应商的用户自定义模型 id 集合。
    func userDefinedModelIDs(for providerID: String) -> Set<String> {
        userModelEditor(for: providerID)?.userDefinedModelIDs ?? []
    }

    /// 指定供应商的用户自定义模型列表。
    func userDefinedModels(for providerID: String) -> [LLMModelInfo] {
        userModelEditor(for: providerID)?.userDefinedModels ?? []
    }

    /// 新增 / 覆盖一个用户模型并广播刷新，弹窗与设置页即时更新。
    func addUserModel(providerID: String, model: LLMModelInfo) {
        guard let editor = userModelEditor(for: providerID) else { return }
        do {
            try editor.addUserModel(model)
            notifyUserModelsChanged(providerID: providerID)
            toastCapability.notify(
                pluginLocalization.string("Model added"),
                detail: model.displayName,
                style: .success
            )
        } catch {
            toastCapability.notify(
                pluginLocalization.string("Edit failed"),
                detail: error.localizedDescription,
                style: .error
            )
        }
    }

    /// 删除一个用户模型并广播刷新。
    func removeUserModel(providerID: String, id: String) {
        guard let editor = userModelEditor(for: providerID) else { return }
        do {
            try editor.removeUserModel(id: id)
            notifyUserModelsChanged(providerID: providerID)
            toastCapability.notify(
                pluginLocalization.string("Model removed"),
                detail: id,
                style: .success
            )
        } catch {
            toastCapability.notify(
                pluginLocalization.string("Edit failed"),
                detail: error.localizedDescription,
                style: .error
            )
        }
    }

    /// 清空用户模型，回到供应商内置清单。
    func resetUserModels(providerID: String) {
        guard let editor = userModelEditor(for: providerID) else { return }
        do {
            try editor.resetUserModels()
            notifyUserModelsChanged(providerID: providerID)
            toastCapability.notify(
                pluginLocalization.string("Models reset"),
                detail: providerInfo(id: providerID)?.displayName ?? providerID,
                style: .success
            )
        } catch {
            toastCapability.notify(
                pluginLocalization.string("Edit failed"),
                detail: error.localizedDescription,
                style: .error
            )
        }
    }

    private func userModelEditor(for providerID: String) -> (any UserModelListProviding)? {
        box.manager.provider(id: providerID) as? any UserModelListProviding
    }

    private func notifyUserModelsChanged(providerID: String) {
        box.manager.notifyModelsRefreshed(providerID: providerID)
    }

    // MARK: - Remote model refresh

    /// 指定供应商是否支持远程模型列表刷新。
    func canRefreshModels(providerID: String) -> Bool {
        box.manager.provider(id: providerID)?.usesRemoteModelList ?? false
    }

    /// 刷新指定供应商的远程模型列表。
    ///
    /// 成功时通过 `notifyModelsRefreshed` 通知管理器广播事件，
    /// box 观察者会自动刷新快照，UI 随之更新。
    func refreshModels(providerID: String) async {
        guard let provider = box.manager.provider(id: providerID) else { return }
        do {
            try await provider.refreshModels()
            box.manager.notifyModelsRefreshed(providerID: providerID)
            toastCapability.notify(
                pluginLocalization.string("Models refreshed"),
                detail: provider.providerInfo.displayName,
                style: .success
            )
        } catch {
            toastCapability.notify(
                pluginLocalization.string("Refresh failed"),
                detail: error.localizedDescription,
                style: .error
            )
        }
    }

    /// 供应商是否命中当前筛选范围。
    func matchesActiveFilters(_ provider: LLMProviderInfo) -> Bool {
        selectedScope.includes(provider, usageCount: usageCount(for: provider.id))
    }

    // MARK: - Scope 联动（View 生命周期调用）

    /// 初始 scope：存在任意历史用量时默认「常用」，否则按选中供应商对齐。
    func prepareInitialScope() {
        let hasAvailableUsage = providerInfos.contains {
            usageCount(for: $0.id) > 0
        }
        if hasAvailableUsage {
            selectedScope = .frequent
        } else {
            synchronizeScopeWithSelection()
        }
    }

    /// 选中供应商变化时，把筛选范围对齐到本地/云端（「常用」除外）。
    func synchronizeScopeWithSelection() {
        guard selectedScope != .frequent else { return }
        guard
            let selectedProviderID,
            let selectedProvider = providerInfos.first(where: { $0.id == selectedProviderID })
        else { return }

        let scope: ProviderScope = selectedProvider.isLocal ? .local : .cloud
        if selectedScope != scope {
            selectedScope = scope
        }
    }

    /// 筛选范围变化时，若当前选中供应商不在范围内则选中范围内的第一个。
    func selectProviderInCurrentScopeIfNeeded() {
        let scopedProviders = providerInfos.filter(matchesActiveFilters)
        if scopedProviders.contains(where: { $0.id == selectedProviderID }) {
            return
        }
        let next = scopedProviders.first?.id
        if selectedProviderID != next {
            selectedProviderID = next
        }
    }

    // MARK: - 用户意图

    /// 用户点击模型行：本地模型尚未落盘时先挂起确认。
    ///
    /// 切换本身不会下载，权重要等到下一次发送才在后台拉取——用户在没有预期
    /// 的情况下被占满带宽与磁盘。已下载、下载中、暂停中的模型直接切换。
    func requestSelection(providerID: String, model: String) {
        guard needsDownload(providerID: providerID, model: model) else {
            select(providerID: providerID, model: model)
            return
        }
        let info = modelInfo(for: providerID, model: model)
        pendingDownloadSelection = PendingDownloadSelection(
            providerID: providerID,
            model: model,
            displayName: info?.displayName ?? model,
            sizeBytes: info?.downloadSizeBytes
        )
    }

    /// 确认「下载并切换」：先落选择，再开始下载。
    func confirmPendingDownloadSelection() {
        guard let pending = pendingDownloadSelection else { return }
        pendingDownloadSelection = nil
        select(providerID: pending.providerID, model: pending.model)
        startDownload(providerID: pending.providerID, model: pending.model)
    }

    /// 取消待确认的选择：什么都不改，模型仍保持未选中。
    func cancelPendingDownloadSelection() {
        pendingDownloadSelection = nil
    }

    /// 在当前上下文中选择供应商与模型（写入由 capability 路由）。
    func select(providerID: String, model: String?) {
        guard let model,
              let modelID = box.modelID(providerID: providerID, model: model) else { return }
        box.select(modelID: modelID)
        // box.select 会同步刷新快照；若选中态没有变成目标模型，说明写入被静默丢弃，
        // 不能记用量或提示「已切换」。
        guard box.selectedModelID == modelID else { return }

        usageStore.recordUse(providerID: providerID)

        let providerDisplayName = providerInfo(id: providerID)?.displayName ?? providerID
        let modelInfo = modelInfo(for: providerID, model: model)
        let modelDisplayName = modelInfo?.displayName ?? model
        toastCapability.notify(
            pluginLocalization.string("Switched to"),
            detail: "\(providerDisplayName) · \(modelDisplayName)",
            style: .success
        )
    }

    // MARK: - Private

    /// 该模型是否还需要先下载。
    ///
    /// 只有「未下载」与「失败」需要确认：下载中 / 暂停中的模型已经在拉取，
    /// 远程供应商（`.unavailable`）没有下载这回事。
    private func needsDownload(providerID: String, model: String) -> Bool {
        switch downloadStatus(providerID: providerID, model: model) {
        case .notDownloaded, .failed:
            return true
        case .unavailable, .downloading, .paused, .downloaded:
            return false
        }
    }

    private func startDownload(providerID: String, model: String) {
        guard let downloader = box.downloader(for: providerID) else { return }
        Task { await downloader.download(modelID: model) }
    }

    private func modelInfo(for providerID: String, model: String) -> LLMModelInfo? {
        modelInfos[providerID]?.first { $0.id == model }
    }

    private func refreshSnapshots() {
        // 浏览中的选中态不随外部事件回跳，仅刷新目录快照。
        selectedModel = box.selectedModel
        selectedModelID = box.selectedModelID
        // 生效中的供应商由已提交的 modelID 反推，不复用浏览游标，
        // 否则用户点开别的供应商时对号会跟着高亮跑，失去指示作用。
        activeProviderID = selectedModelID.flatMap { LLMModelID(rawValue: $0)?.providerID }
        providerInfos = box.providerInfos
        refreshDownloadObservers()
        modelIDs = box.modelIDs
        modelInfos = box.modelInfos
        usageRecords = usageStore.records
        revision &+= 1
    }

    /// 为支持下载的供应商建立状态订阅。
    ///
    /// 快照只在首次订阅时读取一次（部分下载器的 `downloadState` 会扫描磁盘），
    /// 之后完全由 `downloadStatePublisher` 驱动；供应商注销时取消订阅并清掉快照。
    private func refreshDownloadObservers() {
        let downloaderProviderIDs = Set(providerInfos.compactMap { info in
            box.downloader(for: info.id) == nil ? nil : info.id
        })

        for providerID in Array(downloadCancellables.keys)
        where !downloaderProviderIDs.contains(providerID) {
            downloadCancellables.removeValue(forKey: providerID)
            downloadStates.removeValue(forKey: providerID)
        }

        for providerID in downloaderProviderIDs where downloadCancellables[providerID] == nil {
            guard let downloader = box.downloader(for: providerID) else { continue }
            downloadStates[providerID] = downloader.downloadState
            downloadCancellables[providerID] = downloader.downloadStatePublisher
                .sink { [weak self] state in
                    self?.downloadStates[providerID] = state
                }
        }
    }
}
