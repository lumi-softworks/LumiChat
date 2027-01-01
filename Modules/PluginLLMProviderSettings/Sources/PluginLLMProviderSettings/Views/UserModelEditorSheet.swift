import KitLLM
import LumiUI
import SwiftUI

/// 单个模型的编辑表单：设置页里「新增模型」与「编辑模型」共用。
///
/// 插件之间不能互相依赖，所以这里不复用模型选择器的同名界面；
/// 两个入口共享的是 `KitUserModels` 的能力契约与 `KitLLM` 的模型元数据。
struct UserModelEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @LumiTheme private var theme

    /// `nil` 表示新增；非 `nil` 表示编辑该模型（id 锁定，其余字段可改）。
    let original: LLMModelInfo?
    /// 保存回调：返回 `nil` 表示成功，返回错误文案时表单保持打开。
    let onSave: (LLMModelInfo) -> String?

    @State private var modelID: String
    @State private var displayName: String
    @State private var contextWindowStep: Double
    @State private var supportsVision: Bool
    @State private var supportsTools: Bool
    @State private var saveError: String?

    /// 上下文长度档位（token）：常用值 + 原模型的值。
    ///
    /// 把原值补进档位，编辑时滑条默认停在原值上，不会因为吸附而悄悄改掉
    /// 用户没打算改的上下文大小。
    private let contextWindowSteps: [Int]

    private static let defaultContextWindowSteps = [
        8_000, 16_000, 32_000, 64_000, 128_000, 200_000,
        256_000, 512_000, 1_000_000, 2_000_000,
    ]
    private static let defaultContextWindowSize = 128_000

    init(original: LLMModelInfo?, onSave: @escaping (LLMModelInfo) -> String?) {
        self.original = original
        self.onSave = onSave

        let baseSteps = Self.defaultContextWindowSteps
        if let size = original?.contextWindowSize, !baseSteps.contains(size) {
            contextWindowSteps = (baseSteps + [size]).sorted()
        } else {
            contextWindowSteps = baseSteps
        }

        _modelID = State(initialValue: original?.id ?? "")
        // `displayName` 缺省等于 id：编辑时留空，保存时继续回退到 id。
        let originalName = original?.displayName ?? ""
        _displayName = State(initialValue: originalName == (original?.id ?? "") ? "" : originalName)

        let initialSize = original?.contextWindowSize ?? Self.defaultContextWindowSize
        let initialIndex = contextWindowSteps.firstIndex(of: initialSize)
            ?? contextWindowSteps.firstIndex(of: Self.defaultContextWindowSize)
            ?? 0
        _contextWindowStep = State(initialValue: Double(initialIndex))
        _supportsVision = State(initialValue: original?.supportsVision ?? false)
        _supportsTools = State(initialValue: original?.supportsTools ?? true)
    }

    // MARK: - Derived

    private var isEditing: Bool { original != nil }

    private var selectedContextWindow: Int {
        let lastIndex = contextWindowSteps.count - 1
        let index = min(max(Int(contextWindowStep.rounded()), 0), lastIndex)
        return contextWindowSteps[index]
    }

    private var canSave: Bool {
        !modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider()
            form
            if let saveError {
                Text(saveError)
                    .font(.appCaption)
                    .foregroundColor(theme.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(20)
        .frame(width: 480)
        .background(theme.background)
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(pluginLocalization.string(isEditing ? "编辑模型" : "添加模型"))
                    .font(.appBodyEmphasized)
                if let original {
                    Text(original.id)
                        .font(.appCaption)
                        .foregroundColor(theme.textSecondary)
                        .textSelection(.enabled)
                }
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
            .accessibilityLabel(pluginLocalization.string("取消"))
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                fieldLabel(pluginLocalization.string("模型 ID"), isRequired: true)
                TextField(pluginLocalization.string("模型 ID"), text: $modelID)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isEditing)
            }

            VStack(alignment: .leading, spacing: 4) {
                fieldLabel(pluginLocalization.string("显示名称"))
                TextField(pluginLocalization.string("显示名称"), text: $displayName)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 10) {
                fieldLabel(pluginLocalization.string("上下文长度"))
                    .frame(width: 68, alignment: .leading)

                Slider(
                    value: $contextWindowStep,
                    in: 0...Double(contextWindowSteps.count - 1),
                    step: 1
                )
                .tint(theme.primary)
                .accessibilityLabel(pluginLocalization.string("上下文长度"))
                .accessibilityValue(formatted(selectedContextWindow))

                Text(formatted(selectedContextWindow))
                    .font(.appCaption)
                    .monospacedDigit()
                    .foregroundColor(theme.textSecondary)
                    .frame(width: 52, alignment: .trailing)
            }

            HStack(spacing: 16) {
                Toggle(pluginLocalization.string("支持视觉"), isOn: $supportsVision)
                Toggle(pluginLocalization.string("支持工具调用"), isOn: $supportsTools)
                Spacer(minLength: 0)
            }
        }
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(pluginLocalization.string("取消")) { dismiss() }
            Button(pluginLocalization.string("保存")) { save() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
        }
    }

    private func fieldLabel(_ title: String, isRequired: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.appCaption)
                .foregroundColor(theme.textSecondary)
            if isRequired {
                Text("*")
                    .font(.appCaption)
                    .foregroundColor(theme.error)
            }
        }
    }

    // MARK: - Action

    private func save() {
        let id = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        // 编辑内置模型会写入同 id 的用户模型（覆盖），因此要保留原模型
        // 未被表单暴露的字段，避免覆盖时丢能力声明。
        let model = LLMModelInfo(
            id: id,
            displayName: name.isEmpty ? nil : name,
            contextWindowSize: selectedContextWindow,
            minimumMemoryBytes: original?.minimumMemoryBytes,
            downloadSizeBytes: original?.downloadSizeBytes,
            supportsStreaming: original?.supportsStreaming ?? true,
            supportsVision: supportsVision,
            supportsTools: supportsTools,
            isRetired: original?.isRetired ?? false,
            reasoning: original?.reasoning
        )

        if let error = onSave(model) {
            saveError = error
        } else {
            saveError = nil
            dismiss()
        }
    }

    private func formatted(_ tokens: Int) -> String {
        if tokens >= 1_000_000 {
            let millions = Double(tokens) / 1_000_000
            return String(format: "%.1fM", millions)
        }
        if tokens >= 1_000 {
            return "\(tokens / 1_000)K"
        }
        return "\(tokens)"
    }
}