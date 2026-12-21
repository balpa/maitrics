import SwiftUI
import MaitricsCore

struct UsageLimitsView: View {
    let usage: UsageData?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let usage {
                ForEach(limits(usage)) { LimitCard(limit: $0) }
                if let extra = usage.extraUsage, extra.isEnabled { extraCredits(extra) }
            } else {
                Text("Limits are not available. Check the connection in Settings.")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
            }
        }
        .padding(20)
    }

    private func limits(_ usage: UsageData) -> [Limit] {
        var limits = [
            Limit(name: "Session", window: "5-hour window", used: usage.fiveHour.utilization,
                  resetsAt: usage.fiveHour.resetsAt, length: UsagePace.sessionWindow),
            Limit(name: "Weekly", window: "7-day window", used: usage.sevenDay.utilization,
                  resetsAt: usage.sevenDay.resetsAt, length: UsagePace.weeklyWindow),
        ]
        if !usage.modelLimits.isEmpty {
            limits += usage.modelLimits.map { weekly($0.modelName, $0.utilization, $0.resetsAt) }
        } else {
            // Older API responses have one field for each model.
            if let opus = usage.sevenDayOpus { limits.append(weekly("Opus", opus.utilization, opus.resetsAt)) }
            if let sonnet = usage.sevenDaySonnet { limits.append(weekly("Sonnet", sonnet.utilization, sonnet.resetsAt)) }
        }
        return limits
    }

    private func weekly(_ model: String, _ used: Double, _ resetsAt: Date?) -> Limit {
        Limit(name: model, window: "7-day window", used: used, resetsAt: resetsAt, length: UsagePace.weeklyWindow,
              color: Theme.family(Formatting.shortModelName(model)))
    }

    @ViewBuilder
    private func extraCredits(_ extra: ExtraUsage) -> some View {
        if let used = extra.usedCredits, let cap = extra.monthlyLimit {
            LimitCard(limit: Limit(name: "Extra credits",
                                   window: String(format: "$%.2f of $%.2f", used, cap),
                                   used: extra.utilization ?? (cap > 0 ? used / cap * 100 : 0),
                                   resetsAt: nil, length: 0))
        }
    }
}

private struct Limit: Identifiable {
    var id: String { name }
    let name: String
    let window: String
    let used: Double
    let resetsAt: Date?
    let length: TimeInterval
    var color = Theme.claude

    var pace: UsagePace? { UsagePace.compute(utilization: used, resetsAt: resetsAt, window: length) }
}

private struct LimitCard: View {
    let limit: Limit

    var body: some View {
        let pace = limit.pace
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text(limit.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.foreground)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.0f%%", limit.used))
                        .font(.system(size: 28, weight: .semibold).monospacedDigit())
                        .foregroundColor(Theme.foreground)
                    Text("used")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.muted)
                }
                Text(limit.window)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(Theme.muted)
            }
            .frame(width: 150, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                bar(pace)
                HStack {
                    if let pace {
                        Text(pace.summary)
                            .foregroundColor(pace.runsOutIn != nil ? Theme.warning : Theme.muted)
                    }
                    Spacer()
                    if let resetsAt = limit.resetsAt {
                        Text("resets in \(Formatting.timeUntil(resetsAt))").foregroundColor(Theme.muted)
                    }
                }
                .font(.system(size: 11).monospacedDigit())
            }
        }
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border))
        .accessibilityElement(children: .combine)
    }

    private func bar(_ pace: UsagePace?) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track).frame(height: 12)
                Capsule()
                    .fill(limit.used >= 90 ? Theme.danger : limit.color)
                    .frame(width: limit.used > 0 ? max(12, geo.size.width * min(limit.used / 100, 1)) : 0, height: 12)
                if let pace {
                    Capsule()
                        .fill(Theme.foreground)
                        .frame(width: 2, height: 18)
                        .offset(x: geo.size.width * min(pace.expectedPercent / 100, 1) - 1)
                        .help("The line is where even usage would be.")
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 20)
    }
}
