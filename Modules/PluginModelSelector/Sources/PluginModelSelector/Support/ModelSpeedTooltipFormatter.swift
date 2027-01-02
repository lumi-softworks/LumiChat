import Foundation

/// 速度角标的悬浮说明文案构造器。
///
/// 本地化模板里的样本数占位符是 `%@`（对象占位符）。CoreFoundation 处理 `%@`
/// 时会把参数当作对象指针解释——直接传 `Int` 相当于把整数当指针解引用，
/// 在渲染模型列表（打开 LLM 供应商模型弹窗）时会触发 EXC_BAD_ACCESS 崩溃。
///
/// 这里改用文本替换而不是 `String(format:)`：既彻底消除「类型不匹配就崩」的崩溃面，
/// 也让翻译把占位符写成 `%d`/`%ld` 时同样能正常渲染。
enum ModelSpeedTooltipFormatter {
    /// 会被样本数替换的占位符（按长度从长到短，避免 `%ld` 被 `%d` 先截断）。
    private static let integerPlaceholders = ["%@", "%lld", "%ld", "%d"]

    /// 把本地化模板中的样本数占位符替换为实际样本数。
    ///
    /// - Parameters:
    ///   - template: 本地化后的悬浮说明模板。
    ///   - sampleCount: 参与统计的样本数。
    /// - Returns: 填充了样本数的可读说明文本。
    static func text(template: String, sampleCount: Int) -> String {
        let value = String(sampleCount)
        return integerPlaceholders.reduce(template) { text, placeholder in
            text.replacingOccurrences(of: placeholder, with: value)
        }
    }
}
