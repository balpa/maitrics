import Foundation

public enum UsagePeriod: Int, CaseIterable, Sendable {
    case day = 1, week = 7, month = 30, quarter = 90

    public var label: String {
        switch self {
        case .day: return "24h"
        case .week: return "7 days"
        case .month: return "30 days"
        case .quarter: return "90 days"
        }
    }

    public var isHourly: Bool { self == .day }
}

/// Everything the usage dashboard shows for one period, computed from session transcripts.
public struct UsageReport: Sendable {
    public struct Amount: Sendable, Equatable {
        public var tokens: Int
        public var cost: Double

        public init(tokens: Int = 0, cost: Double = 0) {
            self.tokens = tokens
            self.cost = cost
        }
    }

    public struct CostByType: Sendable, Equatable {
        public var input = 0.0
        public var output = 0.0
        public var cacheRead = 0.0
        public var cacheWrite = 0.0

        public var total: Double { input + output + cacheRead + cacheWrite }
    }

    /// One hour or one day.
    public struct Bucket: Identifiable, Sendable {
        public var id: Date { date }
        public let date: Date
        public var total = Amount()
        public var byFamily: [String: Amount] = [:]
    }

    /// A model family, a model or a project.
    public struct Row: Identifiable, Sendable {
        public var id: String { name }
        public let name: String
        public var amount = Amount()
        public var sessions = 0
    }

    public private(set) var buckets: [Bucket]
    public private(set) var tokens = ModelTokens.zero
    public private(set) var cost = CostByType()
    /// The price difference between cache reads and the same tokens as normal input.
    public private(set) var cacheSavings = 0.0
    public private(set) var sessions = 0
    public private(set) var families: [Row] = []
    public private(set) var models: [Row] = []
    public private(set) var projects: [Row] = []

    /// `includeCache: false` keeps cache tokens out of the cost, but not out of the token counts.
    public init(
        sessions sessionUsage: [SessionUsage],
        period: UsagePeriod,
        includeCache: Bool,
        now: Date = Date(),
        calendar: Calendar = .current,
        pricing: (String) -> PricingTier
    ) {
        let dates = Self.bucketDates(period: period, now: now, calendar: calendar)
        let formatter = period.isHourly
            ? JSONLUsageIndex.makeHourFormatter(timeZone: calendar.timeZone)
            : JSONLUsageIndex.makeDayFormatter(timeZone: calendar.timeZone)
        // The hour that repeats at the end of daylight saving time has one key for two dates.
        let indexByKey = Dictionary(dates.enumerated().map { (formatter.string(from: $1), $0) }, uniquingKeysWith: { first, _ in first })
        buckets = dates.map { Bucket(date: $0) }

        var families: [String: Row] = [:]
        var models: [String: Row] = [:]
        var projects: [String: Row] = [:]
        var tiers: [String: PricingTier] = [:]

        for session in sessionUsage {
            var sessionFamilies: Set<String> = []
            var sessionModels: Set<String> = []
            for (key, usage) in period.isHourly ? session.byHour : session.byDay {
                guard let index = indexByKey[key] else { continue }
                for (model, modelTokens) in usage where modelTokens.totalTokens > 0 {
                    let family = Formatting.shortModelName(model)
                    guard !family.isEmpty else { continue }
                    let tier = tiers[model] ?? pricing(model)
                    tiers[model] = tier

                    let typeCost = Self.cost(of: modelTokens, tier: tier, includeCache: includeCache)
                    let amount = Amount(tokens: modelTokens.totalTokens, cost: typeCost.total)
                    tokens.add(modelTokens)
                    cost.input += typeCost.input
                    cost.output += typeCost.output
                    cost.cacheRead += typeCost.cacheRead
                    cost.cacheWrite += typeCost.cacheWrite
                    cacheSavings += Double(modelTokens.cacheReadInputTokens) / 1_000_000 * (tier.inputPer1M - tier.cacheReadPer1M)

                    buckets[index].total.add(amount)
                    buckets[index].byFamily[family, default: Amount()].add(amount)
                    families[family, default: Row(name: family)].amount.add(amount)
                    models[model, default: Row(name: model)].amount.add(amount)
                    projects[session.projectName, default: Row(name: session.projectName)].amount.add(amount)
                    sessionFamilies.insert(family)
                    sessionModels.insert(model)
                }
            }
            guard !sessionModels.isEmpty else { continue }
            sessions += 1
            projects[session.projectName]?.sessions += 1
            for family in sessionFamilies { families[family]?.sessions += 1 }
            for model in sessionModels { models[model]?.sessions += 1 }
        }

        self.families = Self.ranked(families)
        self.models = Self.ranked(models)
        self.projects = Self.ranked(projects)
    }

    public var total: Amount { Amount(tokens: tokens.totalTokens, cost: cost.total) }

    private static func ranked(_ rows: [String: Row]) -> [Row] {
        rows.values.sorted {
            ($0.amount.cost, $0.amount.tokens, $1.name) > ($1.amount.cost, $1.amount.tokens, $0.name)
        }
    }

    private static func cost(of tokens: ModelTokens, tier: PricingTier, includeCache: Bool) -> CostByType {
        let scale = 1_000_000.0
        var cost = CostByType(input: Double(tokens.inputTokens) / scale * tier.inputPer1M,
                              output: Double(tokens.outputTokens) / scale * tier.outputPer1M)
        if includeCache {
            cost.cacheRead = Double(tokens.cacheReadInputTokens) / scale * tier.cacheReadPer1M
            cost.cacheWrite = Double(tokens.cacheCreationInputTokens) / scale * tier.cacheWritePer1M
        }
        return cost
    }

    /// Oldest first. The last bucket is the current hour or day.
    private static func bucketDates(period: UsagePeriod, now: Date, calendar: Calendar) -> [Date] {
        let unit: Calendar.Component = period.isHourly ? .hour : .day
        let count = period.isHourly ? 24 : period.rawValue
        guard let current = calendar.dateInterval(of: unit, for: now)?.start else { return [] }
        return (0..<count).reversed().compactMap { calendar.date(byAdding: unit, value: -$0, to: current) }
    }
}

extension UsageReport.Amount {
    mutating func add(_ other: Self) {
        tokens += other.tokens
        cost += other.cost
    }
}

/// Axis ticks at round values (1, 2 or 5 times a power of ten).
public struct ChartScale: Sendable, Equatable {
    public let ticks: [Double]
    public var max: Double { ticks.last ?? 0 }

    public init(peak: Double, minimumStep: Double, targetTicks: Double = 4) {
        guard peak > 0 else {
            ticks = [0, minimumStep]
            return
        }
        let raw = peak / targetTicks
        let power = pow(10, floor(log10(raw)))
        let ratio = raw / power
        let step = Swift.max((ratio > 5 ? 10 : ratio > 2 ? 5 : ratio > 1 ? 2 : 1) * power, minimumStep)
        ticks = (0...Int((peak / step).rounded(.up))).map { Double($0) * step }
    }
}
