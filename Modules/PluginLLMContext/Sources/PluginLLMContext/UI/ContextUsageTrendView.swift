import LumiUI
import SwiftUI

/// 上下文使用趋势：历史曲线 + 压缩标记 + 统计。
///
/// 作为 `ContextPopover` 的一段，展示当前会话每次请求的输入规模变化。
///
/// 曲线始终铺满图表宽度，不需要横向滚动。请求次数超过上限后按桶取每桶
/// 极值降采样：尖峰与压缩回落仍然保留，因此长会话也能一眼看全趋势。
struct ContextUsageTrendView: View {
    @LumiTheme private var theme

    let history: ContextUsageHistory

    /// 图表最多绘制的数据点数。
    ///
    /// 超过后降采样，曲线保持一屏可见；150 点在常见弹窗宽度下
    /// 相邻点左右间距约 2pt，趋势与压缩回落仍然清晰。
    private static let maximumVisiblePoints = 150

    private var chartPoints: [AppLineChartPoint] {
        history.samples.map { AppLineChartPoint(date: $0.date, value: Double($0.tokens)) }
    }

    /// 压缩标记：锚定在「压缩发生的那次请求」之后。
    private var guides: [AppLineChartGuide] {
        history.compactionMarkers.map { marker in
            AppLineChartGuide(
                id: marker.id.uuidString,
                afterPointIndex: marker.afterSampleIndex,
                style: .warning
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if history.samples.isEmpty {
                emptyState
            } else {
                AppLineChart(
                    points: chartPoints,
                    accessibilityLabel: String(
                        localized: "Context usage trend",
                        defaultValue: "上下文使用趋势",
                        bundle: .module
                    ),
                    valueLabel: { value in
                        Int(value).formattedContextSize
                    },
                    maximumVisiblePoints: Self.maximumVisiblePoints,
                    // 铺满宽度后点会变密，交给组件在重叠时自动隐藏圆点。
                    pointStyle: .automatic,
                    guides: guides,
                    // 横轴是请求序号而不是时间：同一天里的多次请求在日期标签下
                    // 完全无法区分，标成序号才与横轴的真实含义一致。
                    axisStyle: .index,
                    showsAxisTicks: true,
                    showsDateLabels: false
                )
                .frame(height: 118)

                statsRow
            }

            if history.hasEstimatedSamples {
                estimatedNote
            }
        }
    }
}

// MARK: - View

extension ContextUsageTrendView {
    private var header: some View {
        Text(String(localized: "Context usage trend", defaultValue: "上下文使用趋势", bundle: .module))
            .font(.subheadline.weight(.semibold))
    }

    private var emptyState: some View {
        Text(String(localized: "No usage history yet", defaultValue: "暂无使用历史", bundle: .module))
            .font(.caption)
            .foregroundStyle(theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }

    private var statsRow: some View {
        HStack {
            if let minimum = history.minimumTokens {
                statItem(
                    label: String(localized: "Min", defaultValue: "最小", bundle: .module),
                    value: minimum
                )
            }
            Spacer()
            if let peak = history.peakTokens {
                statItem(
                    label: String(localized: "Max", defaultValue: "最大", bundle: .module),
                    value: peak
                )
            }
        }
        .font(.caption)
    }

    private func statItem(label: String, value: Int) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .foregroundStyle(theme.textSecondary)
            Text(value.formattedContextSize)
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
        }
    }

    private var estimatedNote: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 10))
            Text(String(
                localized: "Some points are estimated locally because the provider did not report usage.",
                defaultValue: "部分点由本地估算，因为供应商未上报用量。",
                bundle: .module
            ))
        }
        .font(.caption)
        .foregroundStyle(theme.textSecondary)
    }
}

// MARK: - Preview

#if DEBUG && os(macOS)
#Preview("Context Usage Trend - Large") {
    ContextUsageTrendView(history: .preview)
        .padding()
        .frame(width: 340, height: 280)
}

#Preview("Context Usage Trend - Empty") {
    ContextUsageTrendView(history: .empty)
        .padding()
        .frame(width: 340, height: 200)
}
#endif
