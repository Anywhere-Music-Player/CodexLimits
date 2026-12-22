import Foundation

struct DailyBudgetSettings: Codable, Equatable {
    static let range = 1...100
    var enabled = true
    var percent = 13

    init() {}

    // Older versions stored work hours instead of a configurable allowance.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decode(Bool.self, forKey: .enabled)
        if let value = try values.decodeIfPresent(Int.self, forKey: .percent), Self.range.contains(value) {
            percent = value
        }
    }
}

final class DailyHistory {
    private static let settingsKey = "daily_schedule_v1"
    private static let historyKey = "daily_samples_v1"
    private let defaults: UserDefaults
    private struct Sample: Codable {
        let date: Date
        let used: Double
        let reset: Date?
        var refill: Date?

        func crossedReset(since prior: Sample) -> Bool {
            if used == 0 && prior.used > 0 { return true }
            guard let deadline = prior.reset, let reset else { return false }
            return prior.date < deadline && deadline <= date && reset > deadline
        }
    }
    private var samples: [Sample]
    var settings: DailyBudgetSettings {
        didSet { defaults.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = defaults.data(forKey: Self.settingsKey).flatMap {
            try? JSONDecoder().decode(DailyBudgetSettings.self, from: $0)
        } ?? DailyBudgetSettings()
        samples = defaults.data(forKey: Self.historyKey).flatMap {
            try? JSONDecoder().decode([Sample].self, from: $0)
        } ?? []
    }

    func clear() {
        samples.removeAll()
        defaults.removeObject(forKey: Self.historyKey)
    }

    func record(_ snapshot: UsageSnapshot) {
        guard settings.enabled, let window = snapshot.secondaryWindow,
              abs(window.limitWindowSeconds - 604800) <= 1,
              (0...100).contains(window.usedPercent),
              snapshot.fetchedAt > (samples.last?.date ?? .distantPast) else { return }
        let date = snapshot.fetchedAt
        var sample = Sample(date: date, used: window.usedPercent, reset: window.resetAt)
        if let previous = samples.last {
            sample.refill = previous.refill
            if sample.crossedReset(since: previous) {
                if let deadline = previous.reset, previous.date < deadline, deadline <= date {
                    sample.refill = deadline
                } else {
                    sample.refill = date
                }
            }
        }
        samples.removeAll { date.timeIntervalSince($0.date) > 50 * 3600 }
        samples.append(sample)
        defaults.set(try? JSONEncoder().encode(samples), forKey: Self.historyKey)
    }

    func budget(at now: Date, calendar: Calendar = .current, lastRefill: Date? = nil) -> DailyBudget? {
        guard settings.enabled, let last = samples.last, last.date <= now,
              now.timeIntervalSince(last.date) < 600,
              let interval = calendar.dateInterval(of: .day, for: now),
              let index = samples.firstIndex(where: { $0.date >= interval.start }) else { return nil }
        let first = samples[index]
        let prior = samples[..<index].last
        var points: [DailyBudget.Point] = []
        var spent = 0.0
        // A gap spanning midnight cannot be attributed to one day if usage changed.
        if first.date == interval.start {
            points.append(.init(date: interval.start, spent: 0))
        } else if let prior, !first.crossedReset(since: prior),
                  prior.used == first.used || first.date.timeIntervalSince(prior.date) <= 360 {
            points.append(.init(date: interval.start, spent: 0))
            spent = max(0, first.used - prior.used)
        } else if let prior, first.crossedReset(since: prior), prior.reset == interval.start {
            points.append(.init(date: interval.start, spent: 0))
            spent = first.used
        }
        if first.date > interval.start { points.append(.init(date: first.date, spent: spent)) }
        let day = samples[index...]
        for (previous, sample) in zip(day, day.dropFirst()) {
            spent += sample.crossedReset(since: previous) ? sample.used : max(0, sample.used - previous.used)
            points.append(.init(date: sample.date, spent: spent))
        }
        let refillDate = [last.refill, lastRefill].compactMap { $0 }.max()
        let cycleDay = refillDate.flatMap { refill -> Int? in
            guard refill <= last.date, now.timeIntervalSince(refill) < 7 * 86400,
                  let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: refill),
                                                     to: interval.start).day else { return nil }
            return days + 1
        }
        return DailyBudget(interval: interval, points: points, now: now,
                           allowance: Double(settings.percent), cycleDay: cycleDay,
                           noon: calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? interval.start,
                           weekly: WeeklyOutlook(now: now, measured: last.date, reset: last.reset,
                                                 refill: refillDate, used: last.used, spent: spent,
                                                 partial: points[0].date > interval.start,
                                                 target: Double(settings.percent), calendar: calendar))
    }
}

struct DailyBudget {
    struct Point {
        let date: Date
        let spent: Double
    }
    let interval: DateInterval
    let points: [Point]
    let now: Date
    let allowance: Double
    let cycleDay: Int?
    let noon: Date
    let weekly: WeeklyOutlook?

    var partial: Bool { points[0].date > interval.start }
    var spent: Double { points.last!.spent }
    var remaining: Double { max(0, allowance - spent) }
    var chartLabel: String {
        (partial ? "≤ " : "") + UsagePercentFormatter.format(remaining / allowance * 100)
    }
    var target: Double? {
        guard now < interval.end else { return nil }
        return remaining * 3600 / interval.end.timeIntervalSince(now)
    }

    // Average over at most one hour. Avoid extrapolating a single brief burst.
    var pace: Double? {
        let last = points.last!
        let cutoff = max(interval.start, last.date.addingTimeInterval(-3600))
        guard let first = points.first(where: { $0.date >= cutoff }),
              last.date.timeIntervalSince(first.date) >= 600 else { return nil }
        return (last.spent - first.spent) * 3600 / last.date.timeIntervalSince(first.date)
    }

    var depletion: Date? {
        guard remaining > 0, let pace, pace > 0 else { return nil }
        let estimate = now.addingTimeInterval(remaining * 3600 / pace)
        return Date(timeIntervalSinceReferenceDate: (estimate.timeIntervalSinceReferenceDate / 60).rounded() * 60)
    }

    var paceTooFast: Bool {
        guard remaining > 0, let depletion else { return false }
        return depletion < interval.end
    }

    // Use the same noon anchor as the dashed plan on 23- and 25-hour days.
    private func dayFraction(at date: Date) -> Double {
        date < noon
            ? 0.5 * date.timeIntervalSince(interval.start) / noon.timeIntervalSince(interval.start)
            : 0.5 + 0.5 * date.timeIntervalSince(noon) / interval.end.timeIntervalSince(noon)
    }

    enum PlanStatus { case wellBelow, onTrack, above, warning, slowDown }

    var planDeviation: Double {
        spent / allowance - dayFraction(at: points.last!.date)
    }

    var planStatus: PlanStatus {
        if remaining == 0 { return .slowDown }
        // The recent hourly pace can warn before spending crosses the dashed line.
        if let depletion {
            let shortfall = interval.end.timeIntervalSince(depletion)
            if shortfall > 3 * 3600 { return .slowDown }
            if shortfall > 2 * 3600 { return .warning }
            if shortfall > 0 { return .above }
        }
        switch planDeviation {
        case ..<(-0.20): return .wellBelow
        case ...0.05: return .onTrack
        case ...0.20: return .above
        default: return .slowDown
        }
    }

    func chartPoints() -> [CGPoint] {
        points.map {
            let fraction = min(1, $0.spent / allowance)
            return CGPoint(x: dayFraction(at: $0.date), y: 1 - fraction)
        }
    }
}

// Keep the user's daily target separate from the sustainable weekly pace.
struct WeeklyOutlook {
    let reset: Date
    let available: Double
    let needed: Double
    let perDay: Double
    let today: Double
    let estimated: Bool
    let exhaustion: Date?

    var balance: Double { available - needed }

    init?(now: Date, measured: Date, reset: Date?, refill: Date?, used: Double,
          spent: Double, partial: Bool, target: Double, calendar: Calendar) {
        guard let reset, reset > now, reset.timeIntervalSince(measured) <= 604801,
              let day = calendar.dateInterval(of: .day, for: now),
              let finalDay = calendar.dateInterval(of: .day, for: reset) else { return nil }
        self.reset = reset
        available = 100 - used

        // Full days have equal weight, including 23- and 25-hour calendar days.
        // Without a midnight baseline, distribute only the quota left from now on.
        estimated = partial
        let start = partial ? now : day.start
        let todayWeight = min(day.end, reset).timeIntervalSince(start) / day.duration
        let fullDays = calendar.dateComponents([.day], from: day.end, to: finalDay.start).day ?? 0
        let futureWeight = reset <= day.end ? 0 :
            Double(fullDays) + reset.timeIntervalSince(finalDay.start) / finalDay.duration
        let counted = partial ? 0 : spent
        needed = max(0, todayWeight * target - counted) + futureWeight * target
        let pace = (available + counted) / (todayWeight + futureWeight)
        today = max(0, min(available, pace * todayWeight - counted))
        // If today's share has already been spent, redistribute only what remains.
        perDay = min(100, futureWeight > 0 ? min(pace, available / futureWeight) : pace)

        let startOfWindow = reset.addingTimeInterval(-604800)
        let cycleStart = max(startOfWindow, refill.flatMap { $0 <= measured ? $0 : nil } ?? startOfWindow)
        let elapsed = measured.timeIntervalSince(cycleStart)
        if available == 0 {
            exhaustion = now
        } else if used > 0, elapsed >= 600 {
            exhaustion = measured.addingTimeInterval(available * elapsed / used)
        } else {
            exhaustion = nil
        }
    }
}
