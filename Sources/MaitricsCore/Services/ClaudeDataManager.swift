import Foundation

@Observable
public final class ClaudeDataManager {
    public private(set) var statsCache: StatsCache?
    public private(set) var recentSessions: [RecentSession] = []
    public private(set) var sessionUsage: [SessionUsage] = []
    public private(set) var lastSessionActivity: Date?
    public private(set) var usageData: UsageData?
    public private(set) var profileData: ProfileData?
    public private(set) var lastRefresh: Date?
    public private(set) var isLoading = false
    public private(set) var error: String?
    public var hasToken: Bool { UsageAPIClient.hasToken }
    public private(set) var apiError: UsageAPIClient.APIError?

    private let settings: AppSettings
    private let usageIndex: JSONLUsageIndex

    /// Guards against stacking refreshes: the file watcher, the popover and the
    /// initial load can all fire at once, and each refresh walks the session
    /// transcripts. Overlapping runs would multiply that work for nothing — but a
    /// request that arrives mid-run must not be *lost* either, or the newest
    /// stats-cache contents stay hidden until some later unrelated write, so one
    /// follow-up run is remembered and issued when the current one finishes.
    private let refreshLock = NSLock()
    private var isRefreshing = false
    private var refreshPending = false

    public init(settings: AppSettings = AppSettings(), usageIndex: JSONLUsageIndex = JSONLUsageIndex()) {
        self.settings = settings
        self.usageIndex = usageIndex
        PricingUpdater.loadCachedPricing()
    }

    public func usageReport(_ period: UsagePeriod) -> UsageReport {
        UsageReport(sessions: sessionUsage, period: period, includeCache: settings.includeCacheInCost) {
            CostCalculator.pricing(for: $0, customPricing: settings.customPricing)
        }
    }

    /// `days: 7` gives 7 days, today included.
    static func startOfRange(days: Int) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: today) ?? today
    }

    // MARK: - Refresh

    public func refresh() {
        refreshLock.lock()
        if isRefreshing {
            refreshPending = true
            refreshLock.unlock()
            return
        }
        isRefreshing = true
        refreshPending = false
        refreshLock.unlock()

        isLoading = true
        error = nil

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            defer {
                self.refreshLock.lock()
                self.isRefreshing = false
                let hadPending = self.refreshPending
                self.refreshPending = false
                self.refreshLock.unlock()
                // Back to the main actor: refresh() writes the @Observable
                // isLoading/error that SwiftUI reads on main, and this is the
                // only call site that would otherwise re-enter off-main.
                if hadPending {
                    Task { @MainActor in self.refresh() }
                }
            }
            let settings = self.settings

            // Parse stats cache
            var newStatsCache: StatsCache?
            var newError: String?
            do {
                newStatsCache = try StatsCacheParser.parse(fileURL: settings.statsCachePath)
            } catch {
                if FileManager.default.fileExists(atPath: settings.statsCachePath.path) {
                    newError = "Failed to parse stats: \(error.localizedDescription)"
                }
            }

            // One directory walk feeds both the usage report and the recent list
            let discovered = (try? SessionDiscovery.discoverSessions(claudeProjectsDir: settings.projectsPath)) ?? []
            let newSessionUsage = self.computeSessionUsage(sessions: discovered)

            let newSessions: [RecentSession] = discovered.prefix(5).map { session in
                let tokenUsage = SessionTokenUsage.merged(session.usagePaths.compactMap { self.usageIndex.tokenUsage(forPath: $0) })
                let cost = tokenUsage.map { CostCalculator.cost(for: $0, customPricing: settings.customPricing, includeCache: settings.includeCacheInCost) } ?? 0
                let totalTokens = tokenUsage?.totalTokens ?? 0
                return RecentSession(
                    sessionId: session.sessionId,
                    firstPrompt: session.firstPrompt,
                    projectName: session.projectName,
                    gitBranch: session.gitBranch,
                    modified: session.modified,
                    totalTokens: totalTokens,
                    estimatedCost: cost
                )
            }

            // An empty discovery means the projects directory was unreadable, not
            // that every session vanished — pruning on that would wipe the index.
            if !discovered.isEmpty {
                self.usageIndex.prune(keeping: Set(discovered.flatMap(\.usagePaths)))
            }
            self.usageIndex.save()

            // Fetch API data + check pricing updates (pricing runs unawaited so
            // a slow ~1.7MB price download never blocks the dashboard refresh)
            let usageFetch = await UsageAPIClient.fetchUsage()
            let newProfileData = await UsageAPIClient.fetchProfile()
            Task { await PricingUpdater.checkForUpdates(settings: settings) }

            let finalStats = newStatsCache
            let finalSessions = newSessions
            let finalError = newError
            let finalUsage = usageFetch.usage
            let finalAPIError = usageFetch.error
            let finalProfile = newProfileData
            let finalSessionUsage = newSessionUsage
            let finalLastActivity = discovered.first?.modified
            await MainActor.run {
                self.statsCache = finalStats
                self.recentSessions = finalSessions
                self.sessionUsage = finalSessionUsage
                self.lastSessionActivity = finalLastActivity
                if let finalUsage { self.usageData = finalUsage }
                self.apiError = finalAPIError
                if let finalProfile { self.profileData = finalProfile }
                if let finalError { self.error = finalError }
                self.lastRefresh = Date()
                self.isLoading = false
            }
        }
    }

    // MARK: - Session usage from JSONL

    private func computeSessionUsage(sessions: [DiscoveredSession]) -> [SessionUsage] {
        let cutoff = Self.startOfRange(days: UsagePeriod.quarter.rawValue)
        return sessions.filter { $0.modified >= cutoff }.compactMap { session in
            let files = session.usagePaths.compactMap { usageIndex.fileUsage(forPath: $0) }
            guard !files.isEmpty else { return nil }
            return SessionUsage(sessionId: session.sessionId, projectName: session.projectName,
                                byDay: ModelTokens.merged(files.map(\.byDay)),
                                byHour: ModelTokens.merged(files.map(\.byHour)))
        }
    }
}

public struct SessionUsage: Sendable {
    public let sessionId: String
    public let projectName: String
    public let byDay: [String: [String: ModelTokens]]
    public let byHour: [String: [String: ModelTokens]]
}

public struct RecentSession: Identifiable, Sendable {
    public var id: String { sessionId }
    public let sessionId: String
    public let firstPrompt: String
    public let projectName: String
    public let gitBranch: String?
    public let modified: Date
    public let totalTokens: Int
    public let estimatedCost: Double
}
