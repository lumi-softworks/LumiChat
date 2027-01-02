import Foundation
import Testing
@testable import PluginModelSelector

/// 速度角标悬浮文案：样本数占位符的填充方式。
///
/// 回归背景：旧实现在 `String(format:)` 的 `%@` 占位符位置传 `Int`，
/// CoreFoundation 把它当对象指针解引用，打开模型弹窗即崩溃（EXC_BAD_ACCESS）。
@Suite("速度角标悬浮文案")
struct ModelSpeedTooltipFormatterTests {
    @Test("样本数被填入 %@ 占位符")
    func fillsObjectPlaceholder() {
        let text = ModelSpeedTooltipFormatter.text(
            template: "Average generation speed over the last 30 days (token-weighted, %@ samples)",
            sampleCount: 92
        )
        #expect(text == "Average generation speed over the last 30 days (token-weighted, 92 samples)")
    }

    @Test("整数占位符同样能填充")
    func fillsIntegerPlaceholders() {
        #expect(
            ModelSpeedTooltipFormatter.text(template: "%d samples", sampleCount: 223)
                == "223 samples"
        )
        #expect(
            ModelSpeedTooltipFormatter.text(template: "%ld samples", sampleCount: 223)
                == "223 samples"
        )
        #expect(
            ModelSpeedTooltipFormatter.text(template: "%lld samples", sampleCount: 223)
                == "223 samples"
        )
    }

    @Test("零样本与无占位符模板都安全")
    func handlesEdgeCases() {
        #expect(ModelSpeedTooltipFormatter.text(template: "%@ samples", sampleCount: 0) == "0 samples")
        #expect(ModelSpeedTooltipFormatter.text(template: "no placeholder", sampleCount: 7) == "no placeholder")
    }
}
