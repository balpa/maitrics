import SwiftUI
import Charts
import MaitricsCore

struct UsageChartView: View {
    let buckets: [UsageReport.Bucket]
    let families: [String]
    let metric: UsageMetric
    let isHourly: Bool
    @State private var hover: CGPoint?

    private let plotHeight: CGFloat = 190
    private let axisWidth: CGFloat = 46
    private let tooltipWidth: CGFloat = 164

    private struct Point: Identifiable {
        var id: String { "\(family)-\(index)" }
        let index: Int
        let family: String
        let value: Double
    }

    private var points: [Point] {
        families.flatMap { family in
            buckets.enumerated().map { index, bucket in
                Point(index: index, family: family, value: value(bucket, family))
            }
        }
    }

    private func value(_ bucket: UsageReport.Bucket, _ family: String) -> Double {
        metric.value(bucket.byFamily[family] ?? UsageReport.Amount())
    }

    var body: some View {
        let points = points
        let scale = ChartScale(peak: points.map(\.value).max() ?? 0, minimumStep: metric == .tokens ? 1 : 0.01)

        VStack(spacing: 6) {
            HStack(spacing: 8) {
                axisLabels(scale)
                GeometryReader { geo in
                    let hovered = hoveredIndex(width: geo.size.width)
                    ZStack(alignment: .topLeading) {
                        plot(points, scale: scale)
                        if let hovered {
                            Theme.muted
                                .frame(width: 1)
                                .offset(x: xPosition(hovered, width: geo.size.width))
                                .allowsHitTesting(false)
                        }
                        Color.clear
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                if case .active(let location) = phase { hover = location } else { hover = nil }
                            }
                        if let hovered, let hover {
                            tooltip(buckets[hovered])
                                .offset(tooltipOffset(hover, in: geo.size))
                                .allowsHitTesting(false)
                        }
                    }
                }
            }
            .frame(height: plotHeight)
            timeLabels
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(isHourly ? "Hourly" : "Daily") \(metric == .tokens ? "tokens" : "cost") by model")
        .accessibilityValue("Peak \(metric.text(buckets.map { metric.value($0.total) }.max() ?? 0))")
    }

    private func plot(_ points: [Point], scale: ChartScale) -> some View {
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Time", point.index),
                         yStart: .value("Base", 0),
                         yEnd: .value(metric.rawValue, point.value),
                         series: .value("Model", point.family))
                    .foregroundStyle(Theme.family(point.family).opacity(0.12))
                    .interpolationMethod(.monotone)
            }
            ForEach(points) { point in
                LineMark(x: .value("Time", point.index),
                         y: .value(metric.rawValue, point.value),
                         series: .value("Model", point.family))
                    .foregroundStyle(Theme.family(point.family))
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
            }
        }
        .chartXScale(domain: 0...max(buckets.count - 1, 1))
        .chartYScale(domain: 0...scale.max)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: scale.ticks) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Theme.border)
            }
        }
        .chartLegend(.hidden)
    }

    private func axisLabels(_ scale: ChartScale) -> some View {
        ZStack(alignment: .topTrailing) {
            Color.clear
            ForEach(scale.ticks, id: \.self) { tick in
                Text(tickText(tick))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(Theme.muted)
                    .frame(height: 12)
                    .offset(y: plotHeight * (1 - tick / scale.max) - 6)
            }
        }
        .frame(width: axisWidth)
    }

    private func tickText(_ tick: Double) -> String {
        if tick == 0 { return "0" }
        if metric == .cost, tick == tick.rounded() { return "$\(Int(tick).formatted(.number.locale(Locale(identifier: "en_US"))))" }
        return metric.text(tick)
    }

    private var timeLabels: some View {
        HStack {
            if let first = buckets.first, let last = buckets.last {
                Text(shortLabel(first.date))
                Spacer()
                Text(shortLabel(buckets[buckets.count / 2].date))
                Spacer()
                Text(shortLabel(last.date))
            }
        }
        .font(.system(size: 10))
        .foregroundColor(Theme.muted)
        .padding(.leading, axisWidth + 8)
    }

    private func shortLabel(_ date: Date) -> String {
        isHourly ? UsageDateText.hour(date) : UsageDateText.day(date)
    }

    private func hoveredIndex(width: CGFloat) -> Int? {
        guard let hover, width > 0, buckets.count > 1 else { return nil }
        let fraction = min(max(hover.x / width, 0), 1)
        return Int((fraction * CGFloat(buckets.count - 1)).rounded())
    }

    private func xPosition(_ index: Int, width: CGFloat) -> CGFloat {
        width * CGFloat(index) / CGFloat(max(buckets.count - 1, 1))
    }

    private func tooltipOffset(_ hover: CGPoint, in size: CGSize) -> CGSize {
        let height = CGFloat(58 + families.count * 18)
        let x = hover.x + 12 + tooltipWidth <= size.width ? hover.x + 12 : hover.x - 12 - tooltipWidth
        let y = min(max(hover.y + 12, 0), max(size.height - height, 0))
        return CGSize(width: max(x, 0), height: y)
    }

    private func tooltip(_ bucket: UsageReport.Bucket) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isHourly ? "\(UsageDateText.day(bucket.date)), \(UsageDateText.hour(bucket.date))" : UsageDateText.day(bucket.date))
                .foregroundColor(Theme.muted)
            ForEach(families, id: \.self) { family in
                HStack(spacing: 6) {
                    Circle().fill(Theme.family(family)).frame(width: 7, height: 7)
                    Text(family).foregroundColor(Theme.muted).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(metric.text(value(bucket, family))).foregroundColor(Theme.foreground)
                }
            }
            Separator()
            HStack {
                Text("Total").foregroundColor(Theme.muted)
                Spacer()
                Text(metric.text(bucket.total)).foregroundColor(Theme.foreground)
            }
        }
        .font(.system(size: 11).monospacedDigit())
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: tooltipWidth)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.11)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

enum UsageDateText {
    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    static func hour(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute())
    }
}
