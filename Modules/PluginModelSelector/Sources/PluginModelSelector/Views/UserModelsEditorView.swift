import KitLLM
import LumiUI
import SwiftUI

/// 单个供应商的自定义模型列表编辑面板。
///
/// 只通过 `ModelSelectorViewModel` 读写，不直接碰 provider：
/// - 列表取动态模型池（内置 + 用户自定义）；
/// - 删除 / 重置仅作用于用户自定义项；
/// - 任何写操作后由 ViewModel 广播刷新，选择器与设置页同步更新。
struct UserModelsEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @LumiTheme private var theme

    @ObservedObject var viewModel: ModelSelectorViewModel
    let providerID: String

    @State private var modelID = ""
    @State private var displayName = ""
    @State private var contextWindow = ""
    @State private var supportsVision = false
    @State private var supportsTools = true
    @State private var showResetConfirmation = false

    private var providerName: String {
        viewModel.providerInfo(id: providerID)?.displayName ?? providerID
    }

    private var customModelIDs: Set<String> {
        viewModel.userDefinedModelIDs(for: providerID)
    }

    private var models: [LLMModelInfo] {
        viewModel.modelInfoMap(for: providerID).values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    private var canAdd: Bool {
        !modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pluginLocalization.string("Edit Models"))
                        .font(.appBodyEmphasized)
                    Text(providerName)
                        .font(.appCaption)
                        .foregroundColor(theme.textSecondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(pluginLocalization.string("Done"))
            }

            Divider()

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(models, id: \.id) { model in
                        modelRow(model)
                    }
                }
            }
            .frame(minHeight: 180)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text(pluginLocalization.string("Add Model"))
                    .font(.appCaptionEmphasized)

                HStack(spacing: 8) {
                    TextField(pluginLocalization.string("Model ID"), text: $modelID)
                    TextField(pluginLocalization.string("Display Name"), text: $displayName)
                }

                HStack(spacing: 8) {
                    TextField(pluginLocalization.string("Context Window"), text: $contextWindow)
                    Toggle(pluginLocalization.string("Supports Vision"), isOn: $supportsVision)
                    Toggle(pluginLocalization.string("Supports Tools"), isOn: $supportsTools)
                }

                HStack(spacing: 8) {
                    Button {
                        addModel()
                    } label: {
                        Text(pluginLocalization.string("Add Model"))
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canAdd)

                    Button(pluginLocalization.string("Reset to Default")) {
                        showResetConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    .disabled(customModelIDs.isEmpty)

                    Spacer()
                }
            }

            HStack {
                Spacer()
                Button(pluginLocalization.string("Done")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 480, height: 520)
        .background(theme.background)
        .confirmationDialog(
            pluginLocalization.string("Reset to Default"),
            isPresented: $showResetConfirmation
        ) {
            Button(pluginLocalization.string("Reset to Default"), role: .destructive) {
                viewModel.resetUserModels(providerID: providerID)
            }
            Button(pluginLocalization.string("Cancel"), role: .cancel) {}
        } message: {
            Text(pluginLocalization.string("Reset custom models to the built-in list?"))
        }
    }

    @ViewBuilder
    private func modelRow(_ model: LLMModelInfo) -> some View {
        let isCustom = customModelIDs.contains(model.id)
        HStack(spacing: 8) {
            Image(systemName: isCustom ? "person.crop.circle" : "shippingbox")
                .foregroundColor(isCustom ? theme.primary : theme.textTertiary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(model.displayName)
                    .font(.appCallout)
                Text(model.id)
                    .font(.appCaption)
                    .foregroundColor(theme.textTertiary)
            }

            Spacer()

            if let context = model.contextWindowSize {
                Text(formatContextWindow(context))
                    .font(.appCaption)
                    .foregroundColor(theme.textTertiary)
            }

            if isCustom {
                Button {
                    viewModel.removeUserModel(providerID: providerID, id: model.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(pluginLocalization.string("Delete Model"))
                .accessibilityLabel("\(pluginLocalization.string("Delete Model")) \(model.displayName)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(theme.surface)
        .cornerRadius(DesignTokens.Radius.sm)
    }

    private func addModel() {
        let id = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let window = Int(contextWindow.trimmingCharacters(in: .whitespacesAndNewlines))
        viewModel.addUserModel(
            providerID: providerID,
            model: LLMModelInfo(
                id: id,
                displayName: name.isEmpty ? nil : name,
                contextWindowSize: window,
                supportsVision: supportsVision,
                supportsTools: supportsTools
            )
        )
        modelID = ""
        displayName = ""
        contextWindow = ""
        supportsVision = false
        supportsTools = true
    }

    private func formatContextWindow(_ count: Int) -> String {
        count >= 1000 ? "\(count / 1000)K" : "\(count)"
    }
}
