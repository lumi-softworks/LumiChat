import Foundation
import KitLLM
import KitUserModels
import ProviderLLMManager
import Testing
@testable import PluginLLMProviderSettings

/// 设置页「增删改模型」的行为。
///
/// 链路同样是三层：Capability（把 `UserModelListProviding` 暴露给设置页）→
/// ViewModel（写操作、错误与刷新）→ Provider（合并用户模型）。这里锁定的是
/// 用户能观察到的结果：列表变化、广播、以及失败时不静默成功。
@MainActor
struct ProviderDetailUserModelEditingTests {

    // MARK: - Test doubles

    /// 开放用户模型编辑的测试供应商：内置清单 + 用户模型（同 id 覆盖）。
    private final class MockUserModelProvider: ManagedLLMProvider, UserModelListProviding {
        let providerInfo: LLMProviderInfo
        private var userModels: [LLMModelInfo] = []
        /// 非 nil 时所有写操作抛错，用于验证失败路径。
        private let writeError: Error?

        init(
            id: String,
            models: [LLMModelInfo] = [
                LLMModelInfo(id: "builtin-a", displayName: "Builtin A", contextWindowSize: 128_000),
                LLMModelInfo(id: "builtin-b", displayName: "Builtin B"),
            ],
            writeError: Error? = nil
        ) {
            providerInfo = LLMProviderInfo(
                id: id,
                displayName: "云端供应商",
                defaultModel: models.first?.id ?? "",
                models: models,
                apiKeyStorageKey: "test.\(id)"
            )
            self.writeError = writeError
        }

        var providerID: String { providerInfo.id }

        var availableModels: [LLMModelInfo] {
            var merged = providerInfo.models
            for model in userModels {
                if let index = merged.firstIndex(where: { $0.id == model.id }) {
                    merged[index] = model
                } else {
                    merged.append(model)
                }
            }
            return merged
        }

        var userDefinedModelIDs: Set<String> { Set(userModels.map(\.id)) }

        var userDefinedModels: [LLMModelInfo] { userModels }

        func addUserModel(_ model: LLMModelInfo) throws {
            if let writeError { throw writeError }
            if let index = userModels.firstIndex(where: { $0.id == model.id }) {
                userModels[index] = model
            } else {
                userModels.append(model)
            }
        }

        func removeUserModel(id: String) throws {
            if let writeError { throw writeError }
            userModels.removeAll { $0.id == id }
        }

        func resetUserModels() throws {
            if let writeError { throw writeError }
            userModels = []
        }

        func complete(_ request: LLMRequest) async throws -> LLMResponse {
            LLMResponse(content: "mock", model: request.model)
        }
    }

    /// 不开放用户模型编辑的供应商。
    private final class MockReadOnlyProvider: ManagedLLMProvider {
        let providerInfo: LLMProviderInfo

        init(id: String) {
            providerInfo = LLMProviderInfo(
                id: id,
                displayName: "只读供应商",
                defaultModel: "builtin-a",
                models: [LLMModelInfo(id: "builtin-a")],
                apiKeyStorageKey: "test.\(id)"
            )
        }

        var providerID: String { providerInfo.id }

        func complete(_ request: LLMRequest) async throws -> LLMResponse {
            LLMResponse(content: "mock", model: request.model)
        }
    }

    private enum MockError: Error, LocalizedError {
        case diskFull

        var errorDescription: String? {
            switch self {
            case .diskFull: return "磁盘已满"
            }
        }
    }

    // MARK: - Helpers

    private func makeViewModel(
        provider: any ManagedLLMProvider
    ) throws -> (ProviderSettingsCapabilityAdapter, ProviderDetailViewModel) {
        let manager = DefaultLLMProviderManagerProviding()
        try manager.register(provider)
        let capability = ProviderSettingsCapabilityAdapter(manager: manager, customProviderStore: nil)
        let viewModel = ProviderDetailViewModel(
            capability: capability,
            providerID: provider.providerID,
            downloadViewModel: nil
        )
        return (capability, viewModel)
    }

    // MARK: - 入口可见性

    @Test("开放用户模型的供应商可以编辑，只读供应商没有编辑入口")
    func exposesEditingOnlyForUserModelProviders() throws {
        let editable = try makeViewModel(provider: MockUserModelProvider(id: "editable")).1
        let readOnly = try makeViewModel(provider: MockReadOnlyProvider(id: "readonly")).1

        #expect(editable.canEditModels)
        #expect(!readOnly.canEditModels)
    }

    // MARK: - 新增与覆盖

    @Test("新增模型后列表出现该模型，并标记为用户自定义")
    func addModelAppearsInList() throws {
        let (_, viewModel) = try makeViewModel(provider: MockUserModelProvider(id: "cloud"))
        #expect(viewModel.models.map(\.id) == ["builtin-a", "builtin-b"])

        let saved = viewModel.saveModel(
            LLMModelInfo(id: "my-model", displayName: "My Model", contextWindowSize: 200_000)
        )

        #expect(saved)
        #expect(viewModel.models.map(\.id) == ["builtin-a", "builtin-b", "my-model"])
        #expect(viewModel.userDefinedModelIDs == ["my-model"])
        #expect(viewModel.isUserDefinedModel("my-model"))
        #expect(!viewModel.isUserDefinedModel("builtin-a"))
        #expect(viewModel.modelEditError == nil)
    }

    @Test("同 id 保存视为覆盖内置模型，列表不出现重复项")
    func savingSameIDOverridesBuiltInModel() throws {
        let (_, viewModel) = try makeViewModel(provider: MockUserModelProvider(id: "cloud"))

        let saved = viewModel.saveModel(
            LLMModelInfo(id: "builtin-a", displayName: "Renamed A", contextWindowSize: 32_000)
        )

        #expect(saved)
        #expect(viewModel.models.filter { $0.id == "builtin-a" }.count == 1)
        #expect(viewModel.models.first?.displayName == "Renamed A")
        #expect(viewModel.models.first?.contextWindowSize == 32_000)
        #expect(viewModel.isUserDefinedModel("builtin-a"))
    }

    @Test("写操作成功后会广播 modelsRefreshed，模型选择器同步刷新")
    func successfulWriteBroadcastsEvent() throws {
        let manager = DefaultLLMProviderManagerProviding()
        try manager.register(MockUserModelProvider(id: "cloud"))
        let capability = ProviderSettingsCapabilityAdapter(manager: manager, customProviderStore: nil)
        let viewModel = ProviderDetailViewModel(
            capability: capability,
            providerID: "cloud",
            downloadViewModel: nil
        )

        var refreshedProviderIDs: [String] = []
        let handle = manager.addObserver { event in
            if case let .modelsRefreshed(providerID) = event {
                refreshedProviderIDs.append(providerID)
            }
        }
        defer { handle.cancel() }

        viewModel.saveModel(LLMModelInfo(id: "my-model"))

        #expect(refreshedProviderIDs == ["cloud"])
    }

    // MARK: - 删除与重置

    @Test("删除覆盖项后恢复供应商内置定义")
    func removingOverrideRestoresBuiltInModel() throws {
        let (_, viewModel) = try makeViewModel(provider: MockUserModelProvider(id: "cloud"))
        viewModel.saveModel(LLMModelInfo(id: "builtin-a", displayName: "Renamed A"))
        #expect(viewModel.models.first?.displayName == "Renamed A")

        viewModel.removeModel(id: "builtin-a")

        #expect(viewModel.models.first?.displayName == "Builtin A")
        #expect(viewModel.userDefinedModelIDs.isEmpty)
        #expect(!viewModel.isUserDefinedModel("builtin-a"))
        #expect(viewModel.modelEditError == nil)
    }

    @Test("内置模型没有删除语义，调用删除不会改变列表")
    func removingBuiltInModelIsIgnored() throws {
        let (_, viewModel) = try makeViewModel(provider: MockUserModelProvider(id: "cloud"))

        viewModel.removeModel(id: "builtin-a")

        #expect(viewModel.models.map(\.id) == ["builtin-a", "builtin-b"])
        #expect(viewModel.userDefinedModelIDs.isEmpty)
    }

    @Test("恢复默认清空全部用户模型")
    func resetClearsUserModels() throws {
        let (_, viewModel) = try makeViewModel(provider: MockUserModelProvider(id: "cloud"))
        viewModel.saveModel(LLMModelInfo(id: "my-model"))
        #expect(!viewModel.userDefinedModelIDs.isEmpty)

        viewModel.resetModels()

        #expect(viewModel.models.map(\.id) == ["builtin-a", "builtin-b"])
        #expect(viewModel.userDefinedModelIDs.isEmpty)
        #expect(viewModel.modelEditError == nil)
    }

    // MARK: - 失败路径

    @Test("写入失败时保留原列表并记录错误，不广播刷新")
    func writeFailureKeepsListAndReportsError() throws {
        let manager = DefaultLLMProviderManagerProviding()
        try manager.register(MockUserModelProvider(id: "cloud", writeError: MockError.diskFull))
        let capability = ProviderSettingsCapabilityAdapter(manager: manager, customProviderStore: nil)
        let viewModel = ProviderDetailViewModel(
            capability: capability,
            providerID: "cloud",
            downloadViewModel: nil
        )

        var refreshedProviderIDs: [String] = []
        let handle = manager.addObserver { event in
            if case let .modelsRefreshed(providerID) = event {
                refreshedProviderIDs.append(providerID)
            }
        }
        defer { handle.cancel() }

        let saved = viewModel.saveModel(LLMModelInfo(id: "my-model"))

        #expect(!saved)
        #expect(viewModel.models.map(\.id) == ["builtin-a", "builtin-b"])
        #expect(viewModel.userDefinedModelIDs.isEmpty)
        #expect(viewModel.modelEditError == "磁盘已满")
        #expect(refreshedProviderIDs.isEmpty)
    }
}