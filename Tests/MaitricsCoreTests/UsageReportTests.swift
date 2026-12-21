import XCTest
@testable import MaitricsCore

final class UsageReportTests: XCTestCase {
    private let tier = PricingTier(inputPer1M: 10, outputPer1M: 50, cacheReadPer1M: 1, cacheWritePer1M: 12.5)
    private let million = ModelTokens(inputTokens: 1_000_000, outputTokens: 1_000_000,
                                      cacheReadInputTokens: 1_000_000, cacheCreationInputTokens: 1_000_000)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    }

    private func session(_ id: String, project: String = "app",
                         byDay: [String: [String: ModelTokens]] = [:],
                         byHour: [String: [String: ModelTokens]] = [:]) -> SessionUsage {
        SessionUsage(sessionId: id, projectName: project, byDay: byDay, byHour: byHour)
    }

    private func report(_ sessions: [SessionUsage], period: UsagePeriod = .week, includeCache: Bool = true) -> UsageReport {
        UsageReport(sessions: sessions, period: period, includeCache: includeCache,
                    now: date(20), calendar: calendar, pricing: { _ in self.tier })
    }

    func testWeekKeepsIdleDaysAndDropsOlderDays() {
        let result = report([session("a", byDay: [
            "2026-03-13": ["claude-opus-5": million],
            "2026-03-14": ["claude-opus-5": million],
            "2026-03-20": ["claude-opus-5": million],
        ])])
        XCTAssertEqual(result.buckets.count, 7)
        XCTAssertEqual(result.buckets.map(\.total.tokens), [4_000_000, 0, 0, 0, 0, 0, 4_000_000])
        XCTAssertEqual(result.total.tokens, 8_000_000)
        XCTAssertEqual(result.sessions, 1)
    }

    func testCostByTypeAndCacheSavings() {
        let result = report([session("a", byDay: ["2026-03-20": ["claude-opus-5": million]])])
        XCTAssertEqual(result.cost, UsageReport.CostByType(input: 10, output: 50, cacheRead: 1, cacheWrite: 12.5))
        XCTAssertEqual(result.total.cost, 73.5, accuracy: 0.0001)
        XCTAssertEqual(result.cacheSavings, 9, accuracy: 0.0001)
    }

    func testCacheCanBeLeftOutOfCostButNotOutOfTokens() {
        let result = report([session("a", byDay: ["2026-03-20": ["claude-opus-5": million]])], includeCache: false)
        XCTAssertEqual(result.total.cost, 60, accuracy: 0.0001)
        XCTAssertEqual(result.total.tokens, 4_000_000)
    }

    func testRowsAreRankedAndCountEachSessionOnce() {
        let small = ModelTokens(inputTokens: 100, outputTokens: 0, cacheReadInputTokens: 0, cacheCreationInputTokens: 0)
        let result = report([
            session("a", project: "one", byDay: ["2026-03-19": ["claude-opus-5": million], "2026-03-20": ["claude-opus-4-8": million]]),
            session("b", project: "two", byDay: ["2026-03-20": ["claude-sonnet-5": small, "<synthetic>": small]]),
        ])
        XCTAssertEqual(result.families.map(\.name), ["Opus", "Sonnet"])
        XCTAssertEqual(result.families.map(\.sessions), [1, 1])
        XCTAssertEqual(result.models.map(\.name), ["claude-opus-4-8", "claude-opus-5", "claude-sonnet-5"])
        XCTAssertEqual(result.projects.map(\.name), ["one", "two"])
        XCTAssertEqual(result.sessions, 2)
        XCTAssertEqual(result.total.tokens, 8_000_100)
    }

    func testDayPeriodUsesTheLast24Hours() {
        let result = report([session("a", byHour: [
            "2026-03-19 12": ["claude-opus-5": million],
            "2026-03-19 13": ["claude-opus-5": million],
            "2026-03-20 12": ["claude-opus-5": million],
        ])], period: .day)
        XCTAssertEqual(result.buckets.count, 24)
        XCTAssertEqual(result.buckets.first?.total.tokens, 4_000_000)
        XCTAssertEqual(result.buckets.last?.total.tokens, 4_000_000)
        XCTAssertEqual(result.total.tokens, 8_000_000)
    }

    func testRepeatedHourAtEndOfDaylightSavingCountsOnce() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = berlin.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12))!
        let result = UsageReport(sessions: [session("a", byHour: ["2026-10-25 02": ["claude-opus-5": million]])],
                                 period: .day, includeCache: true, now: now, calendar: berlin, pricing: { _ in self.tier })
        XCTAssertEqual(result.buckets.reduce(0) { $0 + $1.total.tokens }, 4_000_000)
    }

    func testScaleUsesRoundSteps() {
        XCTAssertEqual(ChartScale(peak: 73, minimumStep: 0.01).ticks, [0, 20, 40, 60, 80])
        XCTAssertEqual(ChartScale(peak: 2, minimumStep: 1).ticks, [0, 1, 2])
        XCTAssertEqual(ChartScale(peak: 0, minimumStep: 1).ticks, [0, 1])
    }
}
