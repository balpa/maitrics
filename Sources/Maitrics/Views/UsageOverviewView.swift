import SwiftUI
import MaitricsCore

/// The Cost and Tokens tabs.
struct UsageOverviewView: View {
    let report: UsageReport
    let period: UsagePeriod
    let metric: UsageMetric
    let includesCache: Bool
    let recentSessions: [RecentSession]

    private var families: [UsageReport.Row] { metric.ranked(report.families) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 28) {
                summary.frame(width: 176)
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(text: chartTitle)
                    UsageChartView(buckets: report.buckets, families: families.map(\.name),
                                   metric: metric, isHourly: period.isHourly)
                }
            }
            totals
            if metric.value(report.total) > 0 { typeBreakdown }
            UsageBreakdownView(report: report, period: period, metric: metric, recentSessions: recentSessions)
        }
        .padding(20)
    }

    private var chartTitle: String {
        switch (period.isHourly, metric) {
        case (true, .tokens): return "Hourly processed tokens"
        case (true, _): return "Hourly cost"
        case (false, .tokens): return "Daily processed tokens"
        case (false, _): return "Daily cost"
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(metric.text(report.total))
                    .font(.system(size: 34, weight: .semibold).monospacedDigit())
                    .foregroundColor(Theme.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(summaryCaption)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted)
            }
            ForEach(families) { family in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Circle().fill(Theme.family(family.name)).frame(width: 8, height: 8)
                        Text(family.name)
                            .font(.system(size: 13))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(metric.text(family.amount))
                            .font(.system(size: 13, weight: .medium).monospacedDigit())
                    }
                    .foregroundColor(Theme.foreground)
                    Text(familyCaption(family))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var summaryCaption: String {
        let sessions = "\(report.sessions) session\(report.sessions == 1 ? "" : "s")"
        guard metric == .cost else { return sessions }
        return sessions + (includesCache ? " · API estimate" : " · excludes cache")
    }

    private func familyCaption(_ family: UsageReport.Row) -> String {
        let share = metric.share(family.amount, of: report.total)
        return metric == .tokens
            ? "\(share) of tokens · \(Formatting.cost(family.amount.cost))"
            : "\(share) of cost · \(Formatting.tokens(family.amount.tokens)) tokens"
    }

    private var totals: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Totals")
            HStack(alignment: .top, spacing: 12) {
                total("Processed tokens", Formatting.tokens(report.total.tokens))
                total("Cached input", Formatting.tokens(report.tokens.cacheReadInputTokens))
                total("Uncached input", Formatting.tokens(report.tokens.inputTokens + report.tokens.cacheCreationInputTokens))
                total("Output", Formatting.tokens(report.tokens.outputTokens))
                total("Cache savings", Formatting.cost(report.cacheSavings))
            }
        }
    }

    private func total(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Theme.muted)
            Text(value)
                .font(.system(size: 15, weight: .medium).monospacedDigit())
                .foregroundColor(Theme.foreground)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var typeBreakdown: some View {
        let segments = metric == .tokens
            ? [
                TypeSegment(label: "Input", value: Double(report.tokens.inputTokens), color: Theme.typeInput),
                TypeSegment(label: "Cache read", value: Double(report.tokens.cacheReadInputTokens), color: Theme.typeCacheRead),
                TypeSegment(label: "Cache write", value: Double(report.tokens.cacheCreationInputTokens), color: Theme.typeCacheWrite),
                TypeSegment(label: "Output", value: Double(report.tokens.outputTokens), color: Theme.typeOutput),
            ]
            : [
                TypeSegment(label: "Input", value: report.cost.input, color: Theme.typeInput),
                TypeSegment(label: "Cache read", value: report.cost.cacheRead, color: Theme.typeCacheRead),
                TypeSegment(label: "Cache write", value: report.cost.cacheWrite, color: Theme.typeCacheWrite),
                TypeSegment(label: "Output", value: report.cost.output, color: Theme.typeOutput),
            ]
        return VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: metric == .tokens ? "Tokens by type" : "Cost by type")
            TypeBar(segments: segments.filter { $0.value > 0 }, format: metric.text(_:))
        }
    }
}

struct TypeSegment: Identifiable {
    var id: String { label }
    let label: String
    let value: Double
    let color: Color
}

private struct TypeBar: View {
    let segments: [TypeSegment]
    let format: (Double) -> String

    private let gap: CGFloat = 2
    private let minimumWidth: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                let widths = widths(in: geo.size.width)
                HStack(spacing: gap) {
                    ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                        segment.color
                            .frame(width: widths[index])
                            .help("\(segment.label) · \(format(segment.value))")
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            HStack(spacing: 16) {
                ForEach(segments) { segment in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(segment.color).frame(width: 8, height: 8)
                        Text(segment.label).foregroundColor(Theme.muted)
                        Text(format(segment.value)).foregroundColor(Theme.foreground)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.system(size: 11).monospacedDigit())
        }
    }

    /// Small segments keep a visible width. The other segments share the rest.
    private func widths(in width: CGFloat) -> [CGFloat] {
        let total = segments.reduce(0) { $0 + $1.value }
        let available = max(width - gap * CGFloat(max(segments.count - 1, 0)), 0)
        let raw = segments.map { max(available * CGFloat($0.value / total), minimumWidth) }
        let factor = available / max(raw.reduce(0, +), 1)
        return raw.map { $0 * factor }
    }
}

extension UsageMetric {
    func ranked(_ rows: [UsageReport.Row]) -> [UsageReport.Row] {
        self == .tokens ? rows.sorted { $0.amount.tokens > $1.amount.tokens } : rows
    }

    func share(_ amount: UsageReport.Amount, of total: UsageReport.Amount) -> String {
        let whole = value(total)
        guard whole > 0 else { return "0%" }
        let percent = value(amount) / whole * 100
        return percent > 0 && percent < 1 ? "<1%" : String(format: "%.0f%%", percent)
    }
}
