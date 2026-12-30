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

struct DailyUsage: Codable, Identifiable {
    let date: Date
    let amount: Double?
    var partial: Bool
    var plan: Double? = nil
    struct Split: Codable {
        let reset: Date
        let before: Double
        let after: Double
    }
    var split: Split?
    var openingRemaining: Double?
    var id: Date { date }

    enum Status { case under, met, over, unknown }

    var activeAmount: Double? { split?.after ?? amount }

    // Compare only the current cycle at display precision. Old archives may lack a plan.
    private var difference: Double? {
        guard let activeAmount, let plan else { return nil }
        return ((activeAmount * 100).rounded() - (plan * 100).rounded()) / 100
    }

    var overBudget: Double? {
        guard let difference, difference > 0 else { return nil }
        return difference
    }

    var status: Status {
        guard let difference else { return .unknown }
        if difference > 0 { return .over }
        if partial && split == nil { return .unknown }
        return difference == 0 ? .met : .under
    }
}

// Freeze the opening pool and time axis for one announcement, including across midnight.
struct GlobalBudgetPlan: Equatable {
    let id: String
    let start: Date
    let deadline: Date
    let opening: Double

    init?(id: String, deadline: Date, budget: DailyBudget) {
        guard let week = budget.weekly, budget.now < deadline, deadline < week.reset,
              week.available > 0, let first = budget.points.first else { return nil }
        self.id = id
        self.start = first.date
        self.deadline = deadline
        self.opening = min(100, week.available + budget.spent)
    }
}

final class DailyHistory {
    static let historyDays = 30
    private static let totalsKey = "daily_totals_v1"
    private var totals: [DailyUsage]
    private static let settingsKey = "daily_schedule_v1"
    private static let historyKey = "daily_samples_v1"
    private let defaults: UserDefaults
    private struct Sample: Codable {
        let date: Date
        let used: Double
        let reset: Date?
        var refill: Date?
        var preferred: Int?

        func crossedReset(since prior: Sample) -> Bool {
            if used == 0 && prior.used > 0 { return true }
            guard let deadline = prior.reset, let reset else { return false }
            return prior.date < deadline && deadline <= date && reset > deadline
        }
    }
    private var samples: [Sample] = []
    private var retiredDeadlines = Set<Date>()
    // Allow for a few seconds of clock drift between requests for the same window.
    private static let deadlineTolerance: TimeInterval = 60

    // A late response from the previous weekly window can arrive after a full refill.
    // Match the old deadline, not the amount spent. Heavy usage in the new window is valid.
    private func isRetired(_ deadline: Date?) -> Bool {
        guard let deadline else { return false }
        return retiredDeadlines.contains { abs($0.timeIntervalSince(deadline)) <= Self.deadlineTolerance }
    }

    func isStaleWeeklyReading(_ snapshot: UsageSnapshot) -> Bool {
        guard let window = snapshot.secondaryWindow,
              abs(window.limitWindowSeconds - 604800) <= 1 else { return false }
        return isRetired(window.resetAt)
    }

    private func applyTransition(to sample: inout Sample) {
        guard let prior = samples.last else { return }
        sample.refill = prior.refill
        guard sample.crossedReset(since: prior) else { return }
        if let old = prior.reset, let new = sample.reset, new.timeIntervalSince(old) > Self.deadlineTolerance {
            retiredDeadlines.insert(old)
        }
        if let deadline = prior.reset, prior.date < deadline, deadline <= sample.date {
            sample.refill = deadline
        } else {
            sample.refill = sample.date
        }
    }

    // Inspect recent transitions without opening the live history or writing preferences.
    static func recentReadings(defaults: UserDefaults = .standard) -> String {
        guard let data = defaults.data(forKey: historyKey),
              let rows = try? JSONDecoder().decode([Sample].self, from: data) else { return "[]" }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let result = try? encoder.encode(rows.suffix(20)) else { return "[]" }
        return String(decoding: result, as: UTF8.self)
    }

    var settings: DailyBudgetSettings {
        didSet {
            defaults.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey)
            if oldValue.percent != settings.percent, let last = samples.last,
               Calendar.current.isDateInToday(last.date) {
                samples[samples.count - 1].preferred = settings.percent
                defaults.set(try? JSONEncoder().encode(samples), forKey: Self.historyKey)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = defaults.data(forKey: Self.settingsKey).flatMap {
            try? JSONDecoder().decode(DailyBudgetSettings.self, from: $0)
        } ?? DailyBudgetSettings()
        totals = defaults.data(forKey: Self.totalsKey).flatMap {
            try? JSONDecoder().decode([DailyUsage].self, from: $0)
        } ?? []
        let stored: [Sample] = defaults.data(forKey: Self.historyKey).flatMap {
            try? JSONDecoder().decode([Sample].self, from: $0)
        } ?? []
        // Replay the short sample buffer to repair late readings recorded by older builds.
        // Preserve the first sample's refill if the preceding window has already aged out.
        let calendar = Calendar.current
        var repairedDays = Set<Date>()
        for var sample in stored {
            if isRetired(sample.reset) {
                repairedDays.insert(calendar.startOfDay(for: sample.date))
                continue
            }
            let originalRefill = sample.refill
            applyTransition(to: &sample)
            if sample.refill != originalRefill {
                repairedDays.insert(calendar.startOfDay(for: sample.date))
            }
            samples.append(sample)
        }
        if !repairedDays.isEmpty {
            totals.removeAll { repairedDays.contains($0.date) }
            defaults.set(try? JSONEncoder().encode(samples), forKey: Self.historyKey)
        }
        // Recover completed days still present in the pre-upgrade sample buffer.
        if let last = samples.last { archive(before: last, calendar: .current) }
    }

    func clear() {
        totals.removeAll()
        defaults.removeObject(forKey: Self.totalsKey)
        samples.removeAll()
        retiredDeadlines.removeAll()
        defaults.removeObject(forKey: Self.historyKey)
    }

    func record(_ snapshot: UsageSnapshot) {
        guard settings.enabled, !isStaleWeeklyReading(snapshot), let window = snapshot.secondaryWindow,
              abs(window.limitWindowSeconds - 604800) <= 1,
              (0...100).contains(window.usedPercent),
              snapshot.fetchedAt > (samples.last?.date ?? .distantPast) else { return }
        let date = snapshot.fetchedAt
        var sample = Sample(date: date, used: window.usedPercent, reset: window.resetAt, preferred: settings.percent)
        retiredDeadlines = retiredDeadlines.filter { $0 > date.addingTimeInterval(-50 * 3600) }
        applyTransition(to: &sample)
        if let previous = samples.last, !Calendar.current.isDate(previous.date, inSameDayAs: date) {
            archive(before: sample, calendar: .current)
        }
        samples.removeAll { date.timeIntervalSince($0.date) > 50 * 3600 }
        samples.append(sample)
        defaults.set(try? JSONEncoder().encode(samples), forKey: Self.historyKey)
    }

    // Close each day on the next reading, even if the Mac slept through midnight.
    private func archive(before next: Sample, calendar: Calendar) {
        let today = calendar.startOfDay(for: next.date)
        guard let cutoff = calendar.date(byAdding: .day, value: 1 - Self.historyDays, to: today) else { return }
        totals.removeAll { $0.date < cutoff || $0.date >= today }
        var start = samples.startIndex
        while start < samples.endIndex, samples[start].date < today,
              let interval = calendar.dateInterval(of: .day, for: samples[start].date) {
            let end = samples[start...].firstIndex { $0.date >= interval.end } ?? samples.endIndex
            defer { start = end }
            guard interval.start >= cutoff else { continue }
            let opening = openingRemaining(samples[start..<end], interval: interval)
            if let index = totals.firstIndex(where: { $0.date == interval.start }) {
                // Upgrade archived days only when the original baseline is still available.
                if totals[index].openingRemaining == nil {
                    totals[index].openingRemaining = opening
                }
                continue
            }
            let points = readings(samples[start..<end], interval: interval)
            let last = samples[end - 1]
            let after = end < samples.endIndex ? samples[end] : next
            let reset = after.crossedReset(since: last)
            let gap = after.date.timeIntervalSince(last.date) > 360
            let unknownEnd = gap && (reset || after.used != last.used)
            // An exact midnight reading is the baseline for the new day.
            let extra = after.date == interval.end && !gap && !reset ? max(0, after.used - last.used) : 0
            let split = usageSplit(points, last: last, interval: interval, extra: extra)
            let plan = last.preferred.map { preferred in
                WeeklyOutlook(now: last.date, measured: last.date, reset: last.reset,
                              used: last.used, spent: split?.after ?? points.last!.spent,
                              target: Double(preferred), calendar: calendar)?.dailyPlan ?? Double(preferred)
            }
            totals.append(DailyUsage(date: interval.start, amount: points.last!.spent + extra,
                                     partial: points[0].date > interval.start || unknownEnd, plan: plan, split: split,
                                     openingRemaining: opening))
        }
        defaults.set(try? JSONEncoder().encode(totals), forKey: Self.totalsKey)
    }

    // Use the same midnight boundary as readings. A refill starts a new cycle at 100%.
    private func openingRemaining(_ day: ArraySlice<Sample>, interval: DateInterval) -> Double? {
        guard let first = day.first else { return nil }
        if let reset = day.last?.refill, reset >= interval.start { return 100 }
        if first.date == interval.start { return 100 - first.used }
        guard let prior = samples[..<day.startIndex].last, !first.crossedReset(since: prior),
              prior.used == first.used || first.date.timeIntervalSince(prior.date) <= 360 else { return nil }
        return 100 - prior.used
    }

    // Split at the last refill, matching the active budget even across restarts.
    private func usageSplit(_ points: [DailyBudget.Point], last: Sample, interval: DateInterval,
                            extra: Double = 0) -> DailyUsage.Split? {
        guard let reset = last.refill, reset > interval.start, reset <= last.date,
              let total = points.last?.spent else { return nil }
        let before = points.last(where: { $0.date < reset })?.spent ?? 0
        return .init(reset: reset, before: before, after: max(0, total - before) + extra)
    }

    private func readings(_ day: ArraySlice<Sample>, interval: DateInterval) -> [DailyBudget.Point] {
        let first = day[day.startIndex]
        let prior = samples[..<day.startIndex].last
        var points: [DailyBudget.Point] = []
        var spent = 0.0
        // A gap spanning midnight cannot be attributed to one day if usage changed.
        if first.date == interval.start {
            points.append(.init(date: interval.start, spent: 0))
        } else if let prior, !first.crossedReset(since: prior),
                  prior.used == first.used || first.date.timeIntervalSince(prior.date) <= 360 {
            points.append(.init(date: interval.start, spent: 0))
            spent = max(0, first.used - prior.used)
        } else if let reset = first.refill, reset >= interval.start, reset <= first.date {
            points.append(.init(date: reset, spent: 0))
            spent = first.used
        }
        if first.date > interval.start { points.append(.init(date: first.date, spent: spent)) }
        for (previous, sample) in zip(day, day.dropFirst()) {
            spent += sample.crossedReset(since: previous) ? sample.used : max(0, sample.used - previous.used)
            points.append(.init(date: sample.date, spent: spent))
        }
        return points
    }

    // The latest recorded day may still be open while tracking is paused or offline.
    func monthlyUsage(at now: Date, calendar: Calendar = .current) -> [DailyUsage] {
        let today = calendar.startOfDay(for: now)
        var latest: DailyUsage?
        if let last = samples.last, last.date <= now {
            latest = makeBudget(at: last.date, calendar: calendar, lastRefill: nil)?.usage.last
            if !calendar.isDate(last.date, inSameDayAs: today) || now.timeIntervalSince(last.date) >= 600 {
                latest?.partial = true
            }
        }
        return ((1 - Self.historyDays)...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            if let latest, latest.date == date { return latest }
            return totals.first { $0.date == date } ?? DailyUsage(date: date, amount: nil, partial: false)
        }
    }

    func budget(at now: Date, calendar: Calendar = .current, lastRefill: Date? = nil,
                plan: GlobalBudgetPlan? = nil) -> DailyBudget? {
        guard settings.enabled, let daily = makeBudget(at: now, calendar: calendar, lastRefill: lastRefill) else { return nil }
        guard let plan, let week = daily.weekly, plan.start <= now, now < plan.deadline,
              plan.deadline < week.reset, plan.opening > 0, week.available <= plan.opening,
              (samples.last?.refill ?? .distantPast) <= plan.start else { return daily }
        let interval = DateInterval(start: plan.start, end: plan.deadline)
        var points = [DailyBudget.Point(date: plan.start, spent: 0)]
        for sample in samples where sample.date >= plan.start {
            let spent = max(0, plan.opening - (100 - sample.used))
            if sample.date > plan.start || spent > 0 {
                points.append(.init(date: sample.date, spent: spent))
            }
        }
        return DailyBudget(interval: interval, points: points, usage: daily.usage, reset: daily.reset,
                           now: now, preferred: daily.preferred, cycleDay: daily.cycleDay,
                           noon: plan.start.addingTimeInterval(interval.duration / 2), weekly: week, globalPlan: plan)
    }

    private func makeBudget(at now: Date, calendar: Calendar, lastRefill: Date?) -> DailyBudget? {
        guard let last = samples.last, last.date <= now,
              now.timeIntervalSince(last.date) < 600,
              let interval = calendar.dateInterval(of: .day, for: now),
              let index = samples.firstIndex(where: { $0.date >= interval.start }) else { return nil }
        let day = samples[index...]
        let dailyPoints = readings(day, interval: interval)
        // Only a reset observed in weekly samples restarts the active budget.
        // Keep calendar totals intact for the seven-day history and its archive.
        let reset = last.refill.flatMap { $0 >= interval.start && $0 <= last.date ? $0 : nil }
        var points = dailyPoints
        if let reset, let first = day.firstIndex(where: { $0.date >= reset }) {
            points = [.init(date: reset, spent: 0)]
            var used = 0.0
            var previous = 0.0
            for sample in day[first...] {
                used += max(0, sample.used - previous)
                previous = sample.used
                if sample.date != reset || used > 0 {
                    points.append(.init(date: sample.date, spent: used))
                }
            }
        }
        let spent = points.last!.spent
        let weekly = WeeklyOutlook(now: now, measured: last.date, reset: last.reset,
                                   used: last.used, spent: spent, target: Double(settings.percent), calendar: calendar)
        let usage = (-6...0).compactMap { offset -> DailyUsage? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: interval.start) else { return nil }
            if offset == 0 {
                return DailyUsage(date: date, amount: dailyPoints.last!.spent, partial: dailyPoints[0].date > interval.start,
                                  plan: weekly?.dailyPlan ?? Double(settings.percent),
                                  split: usageSplit(dailyPoints, last: last, interval: interval),
                                  openingRemaining: openingRemaining(day, interval: interval))
            }
            return totals.first { calendar.isDate($0.date, inSameDayAs: date) }
                ?? DailyUsage(date: date, amount: nil, partial: false)
        }
        let refillDate = [last.refill, lastRefill].compactMap { $0 }.max()
        let cycleDay = refillDate.flatMap { refill -> Int? in
            guard refill <= last.date, now.timeIntervalSince(refill) < 7 * 86400,
                  let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: refill),
                                                     to: interval.start).day else { return nil }
            return days + 1
        }
        return DailyBudget(interval: interval, points: points, usage: usage, reset: reset, now: now,
                           preferred: Double(settings.percent), cycleDay: cycleDay,
                           noon: calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? interval.start,
                           weekly: weekly)
    }
}

struct DailyBudget {
    struct Point {
        let date: Date
        let spent: Double
    }
    let interval: DateInterval
    let points: [Point]
    let usage: [DailyUsage]
    let reset: Date?
    let now: Date
    let preferred: Double
    let cycleDay: Int?
    let noon: Date
    let weekly: WeeklyOutlook?
    var globalPlan: GlobalBudgetPlan? = nil

    var partial: Bool { reset == nil && points[0].date > interval.start }
    var spent: Double { points.last!.spent }
    // Keep today's original share even after an overrun lowers tomorrow's share.
    var allowance: Double { globalPlan?.opening ?? weekly?.dailyPlan ?? preferred }
    var remaining: Double { max(0, allowance - spent) }
    var overrun: Double { max(0, spent - allowance) }
    var reduction: Double {
        guard globalPlan == nil else { return 0 }
        return max(0, preferred - (allowance * 100).rounded() / 100)
    }
    var adjusted: Bool { reduction > 0 }

    // Keep the plan anchored at zero and make space below it for actual overspending.
    var chartScale: Double {
        guard spent >= allowance else { return allowance }
        return max(0.01, allowance + max(allowance * 0.25, overrun * 1.15))
    }

    var deadline: Date { min(interval.end, weekly?.reset ?? interval.end) }
    var paceRemaining: Double { globalPlan == nil ? (weekly?.today ?? remaining) : remaining }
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

    var originalPace: Double? {
        guard globalPlan != nil, interval.duration > 0 else { return nil }
        return allowance * 3600 / interval.duration
    }

    enum ResetForecast: Equatable {
        case measuring, exhausted, onTarget
        case runsOut(Date)
        case unused(Double)
    }

    // Compare the recent rate with the remaining pool and time, independently
    // of how much was saved earlier. Match the precision of the two visible rates.
    var resetForecast: ResetForecast? {
        guard globalPlan != nil else { return nil }
        guard remaining > 0 else { return .exhausted }
        guard let pace, let target else { return .measuring }
        if paceNumber(pace) == paceNumber(target) { return .onTarget }
        if pace > target, let depletion { return .runsOut(depletion) }
        return .unused(remaining - pace * deadline.timeIntervalSince(now) / 3600)
    }

    // Use the same noon anchor as the dashed plan on 23- and 25-hour days.
    private func dayFraction(at date: Date) -> Double {
        date < noon
            ? 0.5 * date.timeIntervalSince(interval.start) / noon.timeIntervalSince(interval.start)
            : 0.5 + 0.5 * date.timeIntervalSince(noon) / interval.end.timeIntervalSince(noon)
    }

    var planStartX: Double { globalPlan == nil ? (reset.map(dayFraction(at:)) ?? 0) : 0 }
    var planEndX: Double { dayFraction(at: deadline) }
    var currentX: Double { dayFraction(at: now) }
    var planFraction: Double { (currentX - planStartX) / (planEndX - planStartX) }
    var planDelta: Double { allowance * planFraction - spent }

    enum PlanStatus { case ahead, onTrack, behind, exhausted }

    // Keep measured chart position independent of warning thresholds.
    var planStatus: PlanStatus {
        if remaining < 1e-9 { return .exhausted }
        // The chart shows tenths of a percentage point.
        switch (planDelta * 10).rounded() {
        case 0: return .onTrack
        case let value where value > 0: return .ahead
        default: return .behind
        }
    }

    enum BudgetSignal: String {
        case belowPlan, onTrack, starting, reduced, abovePlan, highRisk, slowDown, exhausted, speedUp, measuring

        var color: String {
            switch self {
            case .belowPlan, .onTrack, .starting: return "green"
            case .reduced, .abovePlan: return "yellow"
            case .highRisk: return "orange"
            case .slowDown, .speedUp, .exhausted: return "red"
            case .measuring: return "neutral"
            }
        }
    }

    var signal: BudgetSignal {
        let pace = paceSignal
        if adjusted && (pace == .starting || pace == .onTrack || pace == .belowPlan) { return .reduced }
        return pace
    }

    var paceSignal: BudgetSignal {
        if let resetForecast {
            switch resetForecast {
            case .measuring: return .measuring
            case .exhausted: return .exhausted
            case .onTarget: return .onTrack
            case .runsOut: return .slowDown
            case .unused: return .speedUp
            }
        }
        if planStatus == .exhausted { return .exhausted }
        // A single small charge just after midnight or a refill is a poor forecast.
        if spent * 5 < allowance { return .starting }
        if paceTooFast && spent >= allowance * 0.75 { return .slowDown }
        if planStatus == .ahead { return .belowPlan }
        if planStatus == .onTrack { return .onTrack }
        if paceTooFast && spent >= allowance * 0.25 { return .highRisk }
        return .abovePlan
    }

    func chartPoints() -> [CGPoint] {
        let scale = chartScale
        return points.map {
            CGPoint(x: dayFraction(at: $0.date), y: 1 - $0.spent / scale)
        }
    }
}

func paceNumber(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(2)))
}

struct WeeklyOutlook {
    struct Allocation: Identifiable {
        let date: Date
        let amount: Double
        let fraction: Double
        let weight: Double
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

    var dailyIfStopped: Double? {
        guard futureWeight >= 1 else { return nil }
        return (available / futureWeight * 100).rounded() / 100
    }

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
        func allocation(_ date: Date, _ value: Double, weight: Double) -> Allocation {
            let before = (100 * total).rounded()
            total += value
            let displayed = ((100 * total).rounded() - before) / 100
            return Allocation(date: date, amount: displayed,
                              fraction: scale > 0 ? min(1, value / scale) : 0, weight: weight)
        }
        var rows = [allocation(day.start, today, weight: 1)]
        for item in future {
            rows.append(allocation(item.date, item.weight * perDay, weight: item.weight))
        }
        days = rows
    }
}
