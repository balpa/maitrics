import SwiftUI
import MaitricsCore

struct PopoverContentView: View {
    static let width: CGFloat = 660

    let dataManager: ClaudeDataManager
    let settings: AppSettings
    var onHeightChange: (CGFloat) -> Void = { _ in }
    @AppStorage("usagePeriod") private var period: UsagePeriod = .month
    @AppStorage("usageMetric") private var metric: UsageMetric = .cost
    @State private var showSettings = false
    @State private var contentHeight: CGFloat = 620

    private let headerHeight: CGFloat = 46
    private let footerHeight: CGFloat = 34
    private let settingsHeight: CGFloat = 600

    var body: some View {
        VStack(spacing: 0) {
            UsageHeaderView(
                plan: dataManager.profileData?.planDisplayName,
                isLoading: dataManager.isLoading,
                period: $period,
                metric: $metric,
                showSettings: $showSettings,
                onRefresh: { dataManager.refresh() }
            )
            .frame(height: headerHeight)
            Separator()
            if showSettings {
                SettingsView(settings: settings, apiError: dataManager.apiError, onCostModeChange: { dataManager.refresh() })
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    content.background(GeometryReader { geo in
                        Color.clear.preference(key: ContentHeightKey.self, value: geo.size.height)
                    })
                }
                .onPreferenceChange(ContentHeightKey.self) { contentHeight = $0 }
            }
            Separator()
            FooterView(lastRefresh: dataManager.lastRefresh, refreshMode: settings.refreshMode)
                .frame(height: footerHeight)
        }
        .frame(width: Self.width, height: popoverHeight)
        .background(Theme.background)
        .clipped()
        .focusable(false)
        .onChange(of: popoverHeight, initial: true) { _, height in onHeightChange(height) }
    }

    @ViewBuilder
    private var content: some View {
        if metric == .limits {
            UsageLimitsView(usage: dataManager.usageData)
        } else if dataManager.recentSessions.isEmpty {
            if dataManager.isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 320)
            } else {
                EmptyStateView().frame(minHeight: 320)
            }
        } else {
            UsageOverviewView(
                report: dataManager.usageReport(period),
                period: period,
                metric: metric,
                includesCache: settings.includeCacheInCost,
                recentSessions: dataManager.recentSessions
            )
        }
    }

    private var popoverHeight: CGFloat {
        let content = showSettings ? settingsHeight : contentHeight
        let screen = (NSScreen.main?.visibleFrame.height ?? 800) - 40
        return min(content + headerHeight + footerHeight + 2, screen)
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
