import Foundation
import LumiUI
import KitLLM
import SwiftUI

/// 单个供应商的详情视图（API Key 段 + 模型段）。
///
/// - 云端供应商：API Key 读写/删除 + 模型列表（点击切换选中模型）；
/// - 本地供应商：仅模型列表（无需 API Key）。
///
/// View 只依赖 `ProviderDetailViewModel`，不再直接持有 manager / Provider / Store，
/// 也不对外部 Provider 做 downcast（下载能力由 ViewModel 解析）。
@MainActor
public struct ProviderDetailView: View {
    @LumiTheme private var theme

    @ObservedObject private var viewModel: ProviderDetailViewModel
    @State private var isEditorPresented = false
    @State private var isDeleteConfirmationPresented = false
    /// 正在新增 / 编辑的模型；`nil` 时不展示表单。
    @State private var modelEditorTarget: ModelEditorTarget?
    @State private var isModelResetConfirmationPresented = false
    /// 复制 API Key 后短暂显示「已复制」反馈。
    @State private var isAPIKeyCopied = false

    init(viewModel: ProviderDetailViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            if !viewModel.isLocal {
                apiKeySection
            }
            if let downloadViewModel = viewModel.downloadViewModel,
               let capability = viewModel.downloadCapability {
                ProviderModelDownloadView(
                    models: viewModel.models,
                    capability: capability,
                    viewModel: downloadViewModel,
                    onSelectModel: { modelID in
                        viewModel.select(modelID: modelID)
                    },
                    isModelSelected: { modelID in
                        viewModel.isModelSelected(modelID)
                    }
                )
            } else {
                modelSection
            }
            if let modelRefreshError = viewModel.modelRefreshError {
                AppErrorBanner(message: LocalizedStringKey(modelRefreshError))
            }
            if let customProviderRemoveError = viewModel.customProviderRemoveError {
                AppErrorBanner(message: LocalizedStringKey(customProviderRemoveError))
            }
            if let modelEditError = viewModel.modelEditError {
                AppErrorBanner(message: LocalizedStringKey(modelEditError))
            }
        }
        .sheet(item: $modelEditorTarget) { target in
            UserModelEditorSheet(original: target.model) { model in
                viewModel.saveModel(model)
                    ? nil
                    : (viewModel.modelEditError ?? pluginLocalization.string("错误"))
            }
        }
        .confirmationDialog(
            pluginLocalization.string("恢复默认"),
            isPresented: $isModelResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(pluginLocalization.string("恢复默认"), role: .destructive) {
                viewModel.resetModels()
            }
            Button(pluginLocalization.string("取消"), role: .cancel) {}
        } message: {
            Text(pluginLocalization.string("恢复默认会移除所有自定义模型，恢复到供应商内置清单。"))
        }
        .sheet(isPresented: $isEditorPresented) {
            if let editor = viewModel.makeCustomProviderEditor() {
                editor
                    .frame(width: 580, height: 640)
            }
        }
        .confirmationDialog(
            pluginLocalization.string("删除自定义供应商？"),
            isPresented: $isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(pluginLocalization.string("删除"), role: .destructive) {
                viewModel.removeCustomProvider()
            }
            Button(pluginLocalization.string("取消"), role: .cancel) {}
        } message: {
            Text(pluginLocalization.string("这会移除供应商配置和对应的 API Key。"))
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: viewModel.isLocal ? "cpu" : "cloud.fill")
                    .font(.title3)
                    .foregroundStyle(theme.primary)
                Text(viewModel.displayName)
                    .font(.appTitle)
                Spacer()
                if let url = viewModel.websiteURL {
                    Link(destination: url) {
                        AppTag(pluginLocalization.string("访问官网"), systemImage: "arrow.up.right.square", style: .accent)
                    }
                    .buttonStyle(.plain)
                }
                if viewModel.canEditCustomProvider {
                    AppButton(pluginLocalization.string("编辑"), systemImage: "pencil", style: .secondary, size: .small) {
                        isEditorPresented = true
                    }
                    .accessibilityIdentifier(ProviderSettingsAccessibility.editProviderButton)
                    AppButton(pluginLocalization.string("删除"), systemImage: "trash", style: .destructive, size: .small) {
                        isDeleteConfirmationPresented = true
                    }
                }
                if viewModel.canRefreshModels {
                    AppButton(
                        pluginLocalization.string(
                            viewModel.isRefreshingModels ? "刷新中…" : "刷新模型列表"
                        ),
                        systemImage: "arrow.clockwise",
                        style: .secondary,
                        size: .small
                    ) {
                        Task { await viewModel.refreshModels() }
                    }
                    .disabled(viewModel.isRefreshingModels)
                    .help(pluginLocalization.string("从供应商拉取最新的模型列表"))
                    .accessibilityIdentifier(ProviderSettingsAccessibility.refreshModelsButton)
                }
            }
            if !viewModel.providerDescription.isEmpty {
                Text(viewModel.providerDescription)
                    .font(.appCaption)
                    .foregroundStyle(theme.textSecondary)
            }
            Text(viewModel.providerID)
                .font(.appMicro)
                .foregroundStyle(theme.textTertiary)
                .textSelection(.enabled)
        }
    }

    // MARK: - API Key Section

    private var apiKeySection: some View {
        AppSettingSection(title: pluginLocalization.string("API 密钥")) {
            VStack(spacing: 0) {
                ProviderDetailSettingRow(
                    title: "API Key",
                    description: pluginLocalization.string("配置访问凭证"),
                    icon: "key"
                ) {
                    HStack(spacing: 6) {
                        Group {
                            if viewModel.isAPIKeyRevealed {
                                TextField(pluginLocalization.string("输入 API Key"), text: $viewModel.apiKey)
                            } else {
                                SecureField(pluginLocalization.string("输入 API Key"), text: $viewModel.apiKey)
                            }
                        }
                        .textFieldStyle(.plain)
                        .font(.appBody)
                        .frame(width: 260)
                    }
                }

                Divider()
                    .padding(.vertical, 8)

                ProviderDetailSettingRow(
                    title: pluginLocalization.string("操作"),
                    description: pluginLocalization.string(
                        viewModel.savedAPIKey.isEmpty ? "尚未保存 API Key" : "已保存 API Key"
                    )
                ) {
                    HStack(spacing: 8) {
                        if !viewModel.savedAPIKey.isEmpty {
                            AppIconButton(
                                systemImage: viewModel.isAPIKeyRevealed ? "eye.slash" : "eye"
                            ) {
                                viewModel.isAPIKeyRevealed.toggle()
                            }
                            .help(pluginLocalization.string(viewModel.isAPIKeyRevealed ? "隐藏 API Key" : "显示 API Key"))
                        }

                        if !copyableAPIKey.isEmpty {
                            AppIconButton(
                                systemImage: isAPIKeyCopied ? "checkmark" : "doc.on.doc",
                                tint: isAPIKeyCopied ? theme.success : nil
                            ) {
                                copyAPIKey()
                            }
                            .help(pluginLocalization.string(isAPIKeyCopied ? "已复制" : "复制 API Key"))
                            .accessibilityIdentifier(ProviderSettingsAccessibility.copyAPIKeyButton)
                        }

                        AppButton(pluginLocalization.string("保存"), systemImage: "checkmark", style: .primary, size: .small) {
                            viewModel.saveAPIKey()
                        }
                        .disabled(
                            viewModel.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || viewModel.apiKey == viewModel.savedAPIKey
                        )

                        if !viewModel.savedAPIKey.isEmpty {
                            AppButton(pluginLocalization.string("删除"), systemImage: "trash", style: .destructive, size: .small) {
                                viewModel.removeAPIKey()
                            }
                        }

                        if !viewModel.savedAPIKey.isEmpty, viewModel.apiKey == viewModel.savedAPIKey {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(theme.success)
                                    .font(.appCaption)
                                Text(pluginLocalization.string("已保存"))
                                    .font(.appCaption)
                                    .foregroundColor(theme.success)
                            }
                        }
                    }
                }

                if let apiKeySaveError = viewModel.apiKeySaveError {
                    Divider()
                        .padding(.vertical, 8)

                    AppSettingRow(
                        title: pluginLocalization.string("错误"),
                        description: apiKeySaveError
                    ) {
                        EmptyView()
                    }
                    .foregroundColor(theme.error)
                }
            }
        }
    }

    // MARK: - Model Section

    private var modelSection: some View {
        AppSettingSection(title: pluginLocalization.string("可用模型")) {
            VStack(spacing: 0) {
                if canEditModels {
                    modelActions
                }
                ForEach(viewModel.models.enumerated().map({ $0 }), id: \.element.id) { index, model in
                    if index > 0 {
                        Divider()
                            .padding(.vertical, 4)
                    }
                    modelRow(model)
                }
            }
        }
    }

    /// 模型是否可在设置页编辑：只有开放用户模型列表的云端供应商才有入口。
    private var canEditModels: Bool {
        !viewModel.isLocal && viewModel.canEditModels
    }

    private var modelActions: some View {
        HStack(spacing: 8) {
            AppButton(pluginLocalization.string("添加模型"), systemImage: "plus", style: .secondary, size: .small) {
                modelEditorTarget = ModelEditorTarget(model: nil)
            }
            if !viewModel.userDefinedModelIDs.isEmpty {
                AppButton(pluginLocalization.string("恢复默认"), systemImage: "arrow.counterclockwise", style: .secondary, size: .small) {
                    isModelResetConfirmationPresented = true
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 8)
    }

    private func modelRow(_ model: LLMModelInfo) -> some View {
        let isSelected = viewModel.isModelSelected(model.id)
        let isCustom = viewModel.isUserDefinedModel(model.id)
        return AppSettingRow(
            title: model.displayName,
            description: model.contextWindowSize.map {
                String(format: pluginLocalization.string("上下文 %@"), Self.formatted($0))
            },
            icon: isSelected ? "checkmark.circle.fill" : (model.supportsVision ? "eye" : "cpu")
        ) {
            HStack(spacing: 6) {
                if isCustom {
                    AppTag(pluginLocalization.string("自定义"), systemImage: "person.crop.circle", style: .subtle)
                }
                if model.supportsVision {
                    AppTag(pluginLocalization.string("视觉"), systemImage: "eye", style: .accent)
                }
                if isSelected {
                    AppTag(pluginLocalization.string("当前"), systemImage: "checkmark", style: .accent)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.select(modelID: model.id)
        }
        .contextMenu {
            if canEditModels {
                Button {
                    modelEditorTarget = ModelEditorTarget(model: model)
                } label: {
                    Label(pluginLocalization.string("编辑模型"), systemImage: "pencil")
                }
                // 内置模型只能编辑覆盖，删除只对用户自定义项开放。
                if isCustom {
                    Button(role: .destructive) {
                        viewModel.removeModel(id: model.id)
                    } label: {
                        Label(pluginLocalization.string("删除模型"), systemImage: "trash")
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    /// 可复制的 API Key：优先已保存的值，无已保存值时复制输入框里的当前内容。
    private var copyableAPIKey: String {
        let saved = viewModel.savedAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty {
            return saved
        }
        return viewModel.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func copyAPIKey() {
        let value = copyableAPIKey
        guard !value.isEmpty else { return }
        LumiPasteboard.copyString(value)
        isAPIKeyCopied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            isAPIKeyCopied = false
        }
    }

    private static func formatted(_ tokens: Int) -> String {
        if tokens >= 1_000_000 {
            let m = Double(tokens) / 1_000_000
            return String(format: "%.1fM", m)
        }
        if tokens >= 1_000 {
            return "\(tokens / 1_000)K"
        }
        return "\(tokens)"
    }
}

@MainActor
private struct ProviderDetailSettingRow<Content: View>: View {
    let title: String
    let description: String?
    let icon: String?
    let content: Content
    @State private var availableWidth: CGFloat = 0

    init(
        title: String,
        description: String? = nil,
        icon: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.description = description
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        Group {
            if availableWidth < 520 {
                compactRow
            } else {
                AppSettingRow(title: title, description: description, icon: icon) {
                    content
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { availableWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, newWidth in
                        availableWidth = newWidth
                    }
            }
        }
    }

    private var compactRow: some View {
        // 960pt 设置窗口容纳不下完整横排时，把行尾控件移到说明文字下方。
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body)
                    if let description {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            content
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
    }
}

/// 模型表单的目标：`model == nil` 表示新增，否则编辑该模型。
private struct ModelEditorTarget: Identifiable {
    let model: LLMModelInfo?

    var id: String { model?.id ?? "new" }
}
