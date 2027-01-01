import Foundation
import KitLLM
import SwiftUI

/// 大内存本地模型的发送前二次确认信息。
///
/// 由发送链路在提交用户消息前判定；`nil` 表示无需确认，消息直接提交。
struct LocalModelMemoryWarning: Equatable, Sendable {
    /// 模型展示名。
    let modelName: String
    /// 加载该模型预计占用的内存（字节）。
    let estimatedMemoryBytes: Int64
}

extension LocalModelMemoryWarning {
    /// 触发确认的内存占比线：预计占用达到本机一半时提醒。
    ///
    /// KV 缓存、系统与其他 App 的占用意味着一旦越线，交换内存几乎不可避免，
    /// 表现就是用户感知到的「电脑卡到几乎不能操作」。
    static let physicalMemoryRatio: Double = 0.5

    /// 权重体积到运行时占用的放大系数。
    ///
    /// MLX 推理时权重会被完整换入内存，另需激活值与 KV 缓存；这里按权重
    /// 体积的 1.25 倍估算，长上下文会低估，但足以区分「游刃有余」与「必然换页」。
    static let runtimeOverheadFactor: Double = 1.25

    /// 估算模型加载后的内存占用。
    ///
    /// 优先用权重体积（`downloadSizeBytes`）——它是实际占用的一阶近似；
    /// `minimumMemoryBytes` 只是「能否加载」的粗粒度档位，直接拿来当占用会把
    /// 8 GB 档的模型在 16 GB 机器上全部误报成「要卡」。权重体积未知时才回退。
    static func estimatedMemoryBytes(for modelInfo: LLMModelInfo) -> Int64? {
        if let downloadBytes = modelInfo.downloadSizeBytes, downloadBytes > 0 {
            return Int64(Double(downloadBytes) * runtimeOverheadFactor)
        }
        guard let minimumBytes = modelInfo.minimumMemoryBytes, minimumBytes > 0 else { return nil }
        return minimumBytes
    }

    /// 纯判定：是否该在发送前弹二次确认。
    ///
    /// - Parameters:
    ///   - providerInfo: 模型所属供应商；云模型没有加载开销，直接放行。
    ///   - modelInfo: 模型元数据；体积与内存需求都未知时不提醒。
    ///   - physicalMemoryBytes: 本机物理内存。
    ///   - isModelResident: 模型是否已驻留内存；`true` 表示不会再触发加载，
    ///     不必重复打扰，`nil`（未知）按保守策略仍提醒。
    static func warningIfHeavy(
        providerInfo: LLMProviderInfo,
        modelInfo: LLMModelInfo,
        physicalMemoryBytes: Int64,
        isModelResident: Bool?
    ) -> LocalModelMemoryWarning? {
        guard providerInfo.isLocal,
              physicalMemoryBytes > 0,
              let estimatedBytes = estimatedMemoryBytes(for: modelInfo),
              Double(estimatedBytes) >= Double(physicalMemoryBytes) * physicalMemoryRatio,
              isModelResident != true
        else { return nil }
        return LocalModelMemoryWarning(
            modelName: modelInfo.displayName,
            estimatedMemoryBytes: estimatedBytes
        )
    }

    /// 确认弹窗标题。
    var titleText: String {
        pluginLocalization.string("This model may slow down your Mac")
    }

    /// 确认弹窗正文：模型名与内存需求插值后的本地化文案。
    var messageText: String {
        String(
            format: pluginLocalization.string(
                "Loading %@ takes about %@ of memory, which may make your Mac feel sluggish."
            ),
            modelName,
            ByteCountFormatter.string(fromByteCount: estimatedMemoryBytes, countStyle: .memory)
        )
    }
}

/// 大内存本地模型的发送确认弹窗，两条发送入口视图共用。
///
/// `warning` 绑定到所属 ViewModel 的告警状态；任何关闭路径（取消按钮、
/// Esc、点击弹窗外部）都转给 `onCancel`，由 ViewModel 清掉告警与发送
/// 快照——只把 `warning` 置空是不够的，快照还挂在 ViewModel 上。
private struct LocalModelMemoryWarningDialog: ViewModifier {
    @Binding var warning: LocalModelMemoryWarning?
    let onConfirm: () -> Void
    let onCancel: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            warning?.titleText ?? "",
            isPresented: Binding(
                get: { warning != nil },
                set: { if !$0 { onCancel() } }
            ),
            titleVisibility: .visible
        ) {
            Button(pluginLocalization.string("Send Anyway"), action: onConfirm)
                .accessibilityIdentifier(SendActionBarAccessibility.localModelConfirmButton)
            Button(pluginLocalization.string("Cancel"), role: .cancel, action: onCancel)
                .accessibilityIdentifier(SendActionBarAccessibility.localModelCancelButton)
        } message: {
            if let warning {
                Text(warning.messageText)
            }
        }
    }
}

extension View {
    /// 挂载发送前的大模型二次确认弹窗。
    func localModelMemoryWarningDialog(
        warning: Binding<LocalModelMemoryWarning?>,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        modifier(LocalModelMemoryWarningDialog(warning: warning, onConfirm: onConfirm, onCancel: onCancel))
    }
}
