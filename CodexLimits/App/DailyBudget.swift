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
                           preferred: Double(settings.percent), cycleDay: cycleDay,
                           noon: calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? interval.start,
                           weekly: WeeklyOutlook(now: now, measured: last.date, reset: last.reset,
                                                 used: last.used, spent: spent,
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
    let preferred: Double
    let cycleDay: Int?
    let noon: Date
    let weekly: WeeklyOutlook?

    var partial: Bool { points[0].date > interval.start }
    var spent: Double { points.last!.spent }
    // Keep today's original share even after an overrun lowers tomorrow's share.
    var allowance: Double { weekly?.dailyPlan ?? preferred }
    var remaining: Double { max(0, allowance - spent) }
    var overrun: Double { max(0, spent - allowance) }

    // Keep the plan anchored at zero and make space below it for actual overspending.
    var chartScale: Double {
        guard spent >= allowance else { return allowance }
        return max(0.01, allowance + max(allowance * 0.25, overrun * 1.15))
    }

    var deadline: Date { min(interval.end, weekly?.reset ?? interval.end) }
    var paceRemaining: Double { weekly?.today ?? remaining }
    var spendingReserve: Bool { spent >= allowance && paceRemaining > 0 }

    var target: Double? {
        guard now < deadline else { return nil }
        return paceRemaining * 3600 / deadline.timeIntervalSince(now)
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
        guard paceRemaining > 0, let pace, pace > 0 else { return nil }
        return now.addingTimeInterval(paceRemaining * 3600 / pace)
    }

    var paceTooFast: Bool {
        guard let depletion else { return false }
        return depletion < deadline
    }

    // Use the same noon anchor as the dashed plan on 23- and 25-hour days.
    private func dayFraction(at date: Date) -> Double {
        date < noon
            ? 0.5 * date.timeIntervalSince(interval.start) / noon.timeIntervalSince(interval.start)
            : 0.5 + 0.5 * date.timeIntervalSince(noon) / interval.end.timeIntervalSince(noon)
    }

    var planEndX: Double { dayFraction(at: deadline) }
    var currentX: Double { dayFraction(at: now) }
    var planFraction: Double { currentX / planEndX }
    var planDelta: Double { allowance * planFraction - spent }

    enum PlanStatus { case ahead, onTrack, behind, exhausted }

    // Color follows the signed distance to the dashed line. An hourly burst
    // can change the pace advice, but cannot change the measured position.
    var planStatus: PlanStatus {
        if remaining < 1e-9 { return .exhausted }
        // The chart shows tenths of a percentage point.
        switch (planDelta * 10).rounded() {
        case 0: return .onTrack
        case let value where value > 0: return .ahead
        default: return .behind
        }
    }

    func chartPoints() -> [CGPoint] {
        let scale = chartScale
        return points.map {
            CGPoint(x: dayFraction(at: $0.date), y: 1 - $0.spent / scale)
        }
    }
}

struct WeeklyOutlook {
    struct Allocation: Identifiable {
        let date: Date
        let amount: Double
        let fraction: Double
        var id: Date { date }
    }

    let reset: Date
    let available: Double
    let balance: Double
    let today: Double
    let dailyPlan: Double
    let perDay: Double
    let futureWeight: Double
    private let preferred: Double
    let days: [Allocation]

    // This is a simulation only. It never changes the saved preference, the
    // daily history or the allocations displayed above the what-if slider.
    func projection(extra: Double) -> (borrowed: Double, perDay: Double, spare: Double) {
        let left = max(0, available - max(0, extra))
        let rate = futureWeight > 0 ? min(preferred, left / futureWeight) : 0
        return (max(0, perDay * futureWeight - left), rate, max(0, left - preferred * futureWeight))
    }

    init?(now: Date, measured: Date, reset: Date?, used: Double,
          spent: Double, target: Double, calendar: Calendar) {
        guard let reset, reset > now, reset.timeIntervalSince(measured) <= 604801,
              let day = calendar.dateInterval(of: .day, for: now) else { return nil }
        self.reset = reset
        preferred = target
        available = max(0, 100 - used)

        // Each local day is one share, even across clock changes. Only the
        // final future day can be fractional. A midnight reset adds no row.
        var future: [(date: Date, weight: Double)] = []
        var start = day.end
        while start < reset {
            guard let interval = calendar.dateInterval(of: .day, for: start),
                  interval.end > start else { return nil }
            future.append((start, min(1, reset.timeIntervalSince(start) / interval.duration)))
            start = interval.end
        }
        let weight = future.reduce(0) { $0 + $1.weight }
        futureWeight = weight
        let remaining = max(0, target - spent)
        let difference = available - remaining - target * weight
        balance = abs(difference) < 1e-9 ? 0 : difference

        // Today's charges are already deducted from the weekly reading.
        // Reconstruct the pool once, then keep the goal and spare separate.
        let share = min(target, (available + spent) / (1 + weight))
        dailyPlan = share
        let reserve = spent >= target && balance > 0
        let amount = reserve ? balance : max(0, min(available, share - spent))
        today = amount < 1e-9 ? 0 : amount
        perDay = weight > 0 ? (balance >= 0 ? target : (available - today) / weight) : 0

        // Round cumulative allocations so the displayed rows add up. Bars
        // always compare unrounded amounts with a full day's recommendation.
        let scale = weight > 0 ? perDay : share
        var total = 0.0
        func allocation(_ date: Date, _ value: Double) -> Allocation {
            let before = (100 * total).rounded()
            total += value
            let displayed = ((100 * total).rounded() - before) / 100
            return Allocation(date: date, amount: displayed,
                              fraction: scale > 0 ? min(1, value / scale) : 0)
        }
        var rows = [allocation(day.start, today)]
        for item in future {
            rows.append(allocation(item.date, item.weight * perDay))
        }
        days = rows
    }
}
