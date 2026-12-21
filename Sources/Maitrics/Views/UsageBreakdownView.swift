import SwiftUI
import MaitricsCore

struct UsageBreakdownView: View {
    let report: UsageReport
    let period: UsagePeriod
    let metric: UsageMetric
    let recentSessions: [RecentSession]
    @State private var grouping: Grouping = .model

    private let maxProjects = 10

    private enum Grouping: CaseIterable {
        case model, time, project, recent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(text: "Breakdown")
                Spacer()
                SegmentedControl(title: "Usage breakdown", options: Grouping.allCases, selection: $grouping, label: label)
            }
            VStack(spacing: 0) {
                switch grouping {
                case .model: modelTable
                case .time: timeTable
                case .project: projectTable
                case .recent: recentTable
                }
            }
        }
    }

    private func label(_ grouping: Grouping) -> String {
        switch grouping {
        case .model: return "Model"
        case .time: return period.isHourly ? "Hour" : "Day"
        case .project: return "Project"
        case .recent: return "Recent"
        }
    }

    // MARK: - Tables

    @ViewBuilder
    private var modelTable: some View {
        TableHeader(leading: "Model", columns: ["Cost", "Share", "Tokens"])
        rankedRows(metric.ranked(report.models), color: { Theme.family(Formatting.shortModelName($0.name)) })
    }

    @ViewBuilder
    private var projectTable: some View {
        let projects = metric.ranked(report.projects)
        TableHeader(leading: "Project", columns: ["Cost", "Share", "Tokens"])
        rankedRows(Array(projects.prefix(maxProjects)), color: { _ in Theme.claude })
        if projects.count > maxProjects {
            Text("\(projects.count - maxProjects) more project\(projects.count - maxProjects == 1 ? "" : "s")")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.top, 10)
        }
    }

    @ViewBuilder
    private func rankedRows(_ rows: [UsageReport.Row], color: @escaping (UsageReport.Row) -> Color) -> some View {
        let peak = rows.map { metric.value($0.amount) }.max() ?? 0
        if rows.isEmpty { EmptyRow(text: "No activity in this window.") }
        ForEach(rows) { row in
            TableRow(columns: [Formatting.cost(row.amount.cost),
                               metric.share(row.amount, of: report.total),
                               Formatting.tokens(row.amount.tokens)]) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(row.name).foregroundColor(Theme.foreground).truncationMode(.middle)
                        Text("\(row.sessions) session\(row.sessions == 1 ? "" : "s")")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.muted)
                    }
                    .lineLimit(1)
                    if peak > 0, metric.value(row.amount) > 0 {
                        Capsule()
                            .fill(color(row))
                            .frame(width: max(8, 190 * metric.value(row.amount) / peak), height: 2)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var timeTable: some View {
        let families = metric.ranked(report.families).map(\.name)
        let active = report.buckets.reversed().filter { $0.total.tokens > 0 }
        TableHeader(leading: period.isHourly ? "Hour" : "Day", columns: families + ["Total", "Tokens"])
        if active.isEmpty { EmptyRow(text: "No activity in this window.") }
        ForEach(active) { bucket in
            TableRow(columns: families.map { Formatting.cost(bucket.byFamily[$0]?.cost ?? 0) }
                     + [Formatting.cost(bucket.total.cost), Formatting.tokens(bucket.total.tokens)],
                     strongColumn: families.count) {
                Text(period.isHourly
                     ? "\(UsageDateText.day(bucket.date)), \(UsageDateText.hour(bucket.date))"
                     : UsageDateText.day(bucket.date))
                    .foregroundColor(Theme.foreground)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var recentTable: some View {
        TableHeader(leading: "Session", columns: ["Cost", "Tokens"])
        if recentSessions.isEmpty { EmptyRow(text: "No recent sessions.") }
        ForEach(recentSessions) { session in
            TableRow(columns: [Formatting.cost(session.estimatedCost), Formatting.tokens(session.totalTokens)]) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.firstPrompt)
                        .foregroundColor(Theme.foreground)
                    Text([session.projectName, session.gitBranch, Formatting.timeAgo(session.modified)]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.muted)
                }
                .lineLimit(1)
            }
        }
    }
}

private let tableColumnWidth: CGFloat = 68

private struct TableHeader: View {
    let leading: String
    let columns: [String]

    var body: some View {
        HStack(spacing: 0) {
            Text(leading)
            Spacer(minLength: 12)
            ForEach(columns, id: \.self) { Text($0).frame(width: tableColumnWidth, alignment: .trailing) }
        }
        .font(.system(size: 11))
        .foregroundColor(Theme.muted)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Separator() }
    }
}

private struct TableRow<Leading: View>: View {
    let columns: [String]
    var strongColumn = 0
    @ViewBuilder let leading: Leading
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 12)
            ForEach(Array(columns.enumerated()), id: \.offset) { index, text in
                Text(text)
                    .foregroundColor(index == strongColumn ? Theme.foreground : Theme.muted)
                    .lineLimit(1)
                    .frame(width: tableColumnWidth, alignment: .trailing)
            }
        }
        .font(.system(size: 13).monospacedDigit())
        .padding(.horizontal, 8)
        .padding(.vertical, 9)
        .background(hovering ? Theme.hover : .clear)
        .overlay(alignment: .bottom) { Separator().opacity(0.5) }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
    }
}

private struct EmptyRow: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
    }
}
