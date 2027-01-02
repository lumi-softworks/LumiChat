import Foundation
import LumiUI
import ProviderLLMManager
import ProviderMessage
import KitLLM
import SwiftUI

/// 模型列表中的单行视图（由旧版 ModelSelectorPlugin 复刻）。
///
/// 能力展示对齐新版 `LLMModelInfo` 元数据（Vision / Tools / 上下文窗口）；
/// 旧版 `LumiModelCapabilities` 的 TTS / 思考档位 / 参数规模字段在新版模型
/// 元数据中不存在，故不再展示。
///
/// 退役模型（`LLMModelInfo.isRetired`，即上游已不再提供）**仍可展示与选择**——
/// 保留它们是为了离线兜底底座的稳定性——但用次级文字色与「Retired」角标
/// 明确区分，避免用户选到调不通的模型。
struct ModelListItem: View {
    @LumiTheme private var theme

    let displayName: String
    let model: String
    let isSelected: Bool
    let modelInfo: LLMModelInfo?
    /// 该模型是否为供应商声明的轻量任务模型（对话标题、上下文摘要等幕后调用）。
    ///
    /// 只做视觉标记：轻量模型仍然可以被正常选中作为对话主模型。
    let isUtilityModel: Bool
    /// 本地模型的下载状态；远程供应商为 `.unavailable`（不展示角标）。
    let downloadStatus: ModelDownloadStatus
    /// 该模型的历史生成速度统计（跨会话 token 加权平均）。
    ///
    /// 弹窗打开时异步加载；无样本时为 `nil`，不显示速度标签。
    let speedStat: ModelSpeedStat?
    let onSelect: () -> Void

    init(
        displayName: String,
        model: String,
        isSelected: Bool,
        modelInfo: LLMModelInfo?,
        isUtilityModel: Bool = false,
        downloadStatus: ModelDownloadStatus = .unavailable,
        speedStat: ModelSpeedStat? = nil,
        onSelect: @escaping () -> Void
    ) {
        self.displayName = displayName
        self.model = model
        self.isSelected = isSelected
        self.modelInfo = modelInfo
        self.isUtilityModel = isUtilityModel
        self.downloadStatus = downloadStatus
        self.speedStat = speedStat
        self.onSelect = onSelect
    }

    /// 当前模型是否已被上游下线。
    private var isRetired: Bool { modelInfo?.isRetired == true }

    var body: some View {
        AppListRow(isSelected: isSelected, action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(.appCallout)
                            .foregroundColor(titleColor)
                            .strikethrough(isRetired, color: theme.textTertiary)

                        Text(model)
                            .font(.appMicro)
                            .foregroundColor(theme.textTertiary)
                    }

                    Spacer()

                    if let downloadTag {
                        AppTag(downloadTag.title, systemImage: downloadTag.icon)
                    }

                    if isUtilityModel {
                        AppTag(pluginLocalization.string("Lightweight"), systemImage: "bolt.fill")
                            .help(pluginLocalization.string("Used for background tasks such as conversation titles and context summaries"))
                    }

                    if isRetired {
                        AppTag(pluginLocalization.string("Retired"), systemImage: "clock.badge.xmark")
                            .help(pluginLocalization.string("This model is no longer offered by the provider"))
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(theme.primary)
                    }
                }

                if hasAnyCapability(modelInfo) || downloadSizeText != nil || speedStat != nil {
                    capabilityRow(modelInfo)
                }
            }
        }
        .accessibilityIdentifier("lumi.model-selector.model.\(model)")
    }

    // MARK: - Styling

    /// 下载角标；远程供应商为 `nil`，不占用模型行空间。
    private var downloadTag: (title: String, icon: String)? {
        switch downloadStatus {
        case .unavailable:
            return nil
        case .notDownloaded:
            return (pluginLocalization.string("Not downloaded"), "arrow.down.circle")
        case .downloaded:
            return (pluginLocalization.string("Downloaded"), "externaldrive.fill")
        case .downloading:
            return (withPercent(pluginLocalization.string("Downloading")), "arrow.down.circle")
        case .paused:
            return (withPercent(pluginLocalization.string("Paused")), "pause.circle")
        case .failed:
            return (pluginLocalization.string("Download failed"), "exclamationmark.triangle")
        }
    }

    private func withPercent(_ title: String) -> String {
        guard let percent = downloadStatus.percentText else { return title }
        return "\(title) \(percent)"
    }

    /// 标题颜色：退役模型退到次级色，仍保持与普通模型的层级差异。
    private var titleColor: Color {
        if isSelected { return theme.primary }
        return isRetired ? theme.textSecondary : theme.textPrimary
    }

    // MARK: - Capability Row

    /// 未下载模型的体积提示：点下去之前就能看到要占多少磁盘。
    ///
    /// 已下载 / 下载中的模型不重复展示：角标已经说明了状态。
    private var downloadSizeText: String? {
        guard let sizeBytes = modelInfo?.downloadSizeBytes, sizeBytes > 0 else { return nil }
        switch downloadStatus {
        case .notDownloaded, .failed:
            let size = ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
            return String(format: pluginLocalization.string("About %@"), size)
        case .unavailable, .downloading, .paused, .downloaded:
            return nil
        }
    }

    private func hasAnyCapability(_ info: LLMModelInfo?) -> Bool {
        info?.supportsVision == true || info?.supportsTools == true
    }

    @ViewBuilder
    private func capabilityRow(_ info: LLMModelInfo?) -> some View {
        HStack(spacing: 6) {
            if info?.supportsVision == true {
                AppTag("Vision", systemImage: "eye")
            }
            if info?.supportsTools == true {
                AppTag("Tools", systemImage: "wrench.and.screwdriver")
            }
            if let downloadSizeText {
                Text(downloadSizeText)
                    .font(.appMicroEmphasized)
                    .foregroundColor(theme.textTertiary)
            }

            if let speedStat {
                speedTag(speedStat)
            }

            Spacer()

            if let contextWindowSize = info?.contextWindowSize {
                Text(formatContextWindow(contextWindowSize))
                    .font(.appMicroEmphasized)
                    .foregroundColor(theme.textTertiary)
            }
        }
    }

    /// 历史平均生成速度：gauge 图标 + token 加权平均 tokens/s。
    ///
    /// 无样本时整行不显示（`nil` 的 `speedStat` 不渲染 capabilityRow 的这一段）。
    private func speedTag(_ stat: ModelSpeedStat) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "speedometer")
                .font(.appMicroEmphasized)
            Text(formatTokensPerSecond(stat.averageTokensPerSecond))
                .font(.appMicroEmphasized)
                .contentTransition(.numericText())
        }
        .foregroundColor(theme.textTertiary)
        .help(speedTooltip(stat))
    }

    /// 速度数值格式：一位小数；≥100 时取整（宽度过高的精度没有意义）。
    private func formatTokensPerSecond(_ tps: Double) -> String {
        tps >= 100 ? String(format: "%.0f tok/s", tps) : String(format: "%.1f tok/s", tps)
    }

    /// 悬浮说明：解释统计口径，帮助用户理解「为什么是平均速度」。
    ///
    /// 样本数走占位符替换而不是 `String(format:)`：`%@` 会让 CoreFoundation
    /// 把参数当对象指针解释，直接传 `Int` 会在渲染模型列表时野指针崩溃。
    private func speedTooltip(_ stat: ModelSpeedStat) -> String {
        ModelSpeedTooltipFormatter.text(
            template: pluginLocalization.string("Average generation speed over the last 30 days (token-weighted, %@ samples)"),
            sampleCount: stat.sampleCount
        )
    }

    /// 上下文窗口按 K / M 缩写展示（与旧版一致）。
    func formatContextWindow(_ tokens: Int) -> String {
        if tokens >= 1_000_000 {
            let m = tokens / 1_000_000
            return tokens % 1_000_000 == 0 ? "\(m)M" : String(format: "%.1fM", Double(tokens) / 1_000_000.0)
        } else if tokens >= 1_000 {
            let k = tokens / 1_000
            return tokens % 1_000 == 0 ? "\(k)K" : String(format: "%.1fK", Double(tokens) / 1_000.0)
        }
        return "\(tokens)"
    }
}
