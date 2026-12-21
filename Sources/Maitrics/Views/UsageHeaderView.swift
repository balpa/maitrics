import SwiftUI
import MaitricsCore

enum UsageMetric: String, CaseIterable {
    case cost = "Cost", tokens = "Tokens", limits = "Limits"

    func value(_ amount: UsageReport.Amount) -> Double {
        self == .tokens ? Double(amount.tokens) : amount.cost
    }

    func text(_ amount: UsageReport.Amount) -> String {
        self == .tokens ? Formatting.tokens(amount.tokens) : Formatting.cost(amount.cost)
    }

    func text(_ value: Double) -> String {
        self == .tokens ? Formatting.tokens(Int(value)) : Formatting.cost(value)
    }
}

struct UsageHeaderView: View {
    let plan: String?
    let isLoading: Bool
    @Binding var period: UsagePeriod
    @Binding var metric: UsageMetric
    @Binding var showSettings: Bool
    let onRefresh: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(showSettings ? "Settings" : "Usage")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.foreground)
            if let plan, !showSettings {
                Text("/").foregroundColor(Theme.muted.opacity(0.5))
                Text(plan).foregroundColor(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            if showSettings {
                IconButton(systemName: "xmark", label: "Close settings") { showSettings = false }
            } else {
                if metric != .limits {
                    SegmentedControl(title: "Usage period", options: UsagePeriod.allCases, selection: $period, label: \.label)
                }
                SegmentedControl(title: "Usage metric", options: UsageMetric.allCases, selection: $metric, label: \.rawValue)
                refreshButton
                IconButton(systemName: "gearshape", label: "Settings") { showSettings = true }
            }
        }
        .font(.system(size: 13))
        .padding(.leading, 20)
        .padding(.trailing, 12)
    }

    @ViewBuilder
    private var refreshButton: some View {
        if isLoading {
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.7)
                .frame(width: 26, height: 26)
                .accessibilityLabel("Refreshing")
        } else {
            IconButton(systemName: "arrow.clockwise", label: "Refresh", action: onRefresh)
        }
    }
}
