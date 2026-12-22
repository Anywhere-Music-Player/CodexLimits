import SwiftUI

enum DailyBudgetChecks {
    @MainActor
    static func run() throws {
        let domain = "DailyBudgetChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let history = DailyHistory(defaults: defaults)
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1800000000))
        func time(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3600) }
        func record(_ hour: Double, _ used: Double, reset: Double = 120, duration: Double = 604800) {
            let weekly = UsageWindow(kind: .secondary, usedPercent: used, resetAt: time(reset),
                                     limitWindowSeconds: duration)
            history.record(UsageSnapshot(fetchedAt: time(hour), primaryWindow: nil, secondaryWindow: weekly))
        }
        func read(_ hour: Double) -> DailyBudget? { history.budget(at: time(hour), calendar: calendar) }
        func expected(_ spent: Int, allowance: Int = 13) -> String {
            String(format: String(localized: "%@ of %@"), (Double(spent) / 100).formatted(.percent),
                   (Double(allowance) / 100).formatted(.percent))
        }
        precondition(history.settings.enabled, "Daily budget must be enabled on first launch")
        precondition(history.settings.percent == 13)
        for (hour, used, status) in [(14, 2, DailyBudget.PlanStatus.wellBelow), (14, 7, .onTrack),
                                     (14, 9, .above), (14, 12, .slowDown), (22, 9, .wellBelow),
                                     (23, 13, .slowDown)] {
            history.clear()
            record(0, 0)
            record(Double(hour), Double(used))
            let sample = read(Double(hour))!
            precondition(sample.planStatus == status && !sample.planLabel.isEmpty)
        }
        history.clear()
        let old = try JSONDecoder().decode(DailyBudgetSettings.self, from: Data(#"{"enabled":false,"start":540,"end":1140}"#.utf8))
        precondition(!old.enabled && old.percent == 13)
        history.settings.enabled = false
        precondition(!DailyHistory(defaults: defaults).settings.enabled, "Keep an explicit opt-out")
        record(8, 1)
        precondition(read(8) == nil)
        history.settings.enabled = true
        record(8, 2, duration: 86400)
        precondition(read(8) == nil)
        record(0, 20)
        precondition(read(0)?.summary == expected(0) && read(0)?.meterFraction == 0)
        record(9, 20)
        precondition(read(9)?.chartLabel == "100%" && read(9)?.pace == nil)
        record(10, 22)
        record(11, 22.5)
        record(12, 25)
        record(13, 26.4)
        record(13.5, 27)
        record(14, 28)
        record(14, 47)
        let budget = read(14)!
        precondition(budget.chartLabel == "38%" && abs(budget.pace! - 1.6) < 0.001)
        precondition(abs(budget.target! - 0.5) < 0.0001)
        precondition(abs(budget.depletion!.timeIntervalSince(time(17 + 7.5 / 60))) < 60)
        precondition(budget.chartPoints().last!.x == 14.0 / 24)
        precondition(budget.summary == expected(8))
        precondition(read(14.5) == nil)
        let restored = DailyHistory(defaults: defaults)
        precondition(restored.budget(at: time(14), calendar: calendar)?.chartLabel == "38%")
        let slider = DailyBudgetView(budget: budget, percent: Binding(
            get: { history.settings.percent }, set: { history.settings.percent = $0 }
        )).sliderValue
        slider.wrappedValue = 12.6
        precondition(slider.wrappedValue == 13)
        slider.wrappedValue = 12.4
        precondition(slider.wrappedValue == 12)
        for value in [1, 5, 14, 100, 13] {
            slider.wrappedValue = Double(value)
            let changed = read(14)!
            precondition(changed.allowance == Double(value) && changed.spent == 8)
            precondition(changed.summary == expected(8, allowance: value))
            precondition(changed.weekly!.needed == Double(max(0, value - 8) + 4 * value))
            precondition(DailyHistory(defaults: defaults).settings.percent == value)
        }
        let item = DailyBudgetMenu(state: AppState(startsServices: false), initial: budget).menuItem()
        let view = item.view!
        precondition(view.frame.width >= 278 && view.frame.height >= 180)
        let usage = MenuBarPresentation.statusImage(
            title: MenuBarPresentation.title(windows: [
                UsageWindow(kind: .primary, usedPercent: 14, resetAt: nil, limitWindowSeconds: 18000),
                UsageWindow(kind: .secondary, usedPercent: 46, resetAt: nil, limitWindowSeconds: 604800)
            ], showsPercentages: true, showsProgress: true, textSize: .medium),
            subtitle: NSAttributedString(string: "Updated: 2:21", attributes: MenuBarPresentation.captionAttributes()),
            dimsTitle: false
        )
        let image = budget.statusImage(beside: usage, textSize: .medium)
        precondition(image.size.height == usage.size.height)
        precondition(image.size.width > usage.size.width && image.tiffRepresentation != nil)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let root = URL(fileURLWithPath: output)
            try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
                .write(to: root.appendingPathComponent("combined.png"))
            let indicator = budget.statusImage(beside: nil, textSize: .medium)
            try NSBitmapImageRep(data: indicator.tiffRepresentation!)!.representation(using: .png, properties: [:])!
                .write(to: root.appendingPathComponent("indicator.png"))
            let renderer = ImageRenderer(content: DailyBudgetView(budget: budget)
                .background(Color(nsColor: .windowBackgroundColor)))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: root.appendingPathComponent("daily.png"))
        }
        record(15, 28)
        precondition(read(15)?.pace == 0 && read(15)?.depletion == nil)
        record(16, 36)
        precondition(read(16)?.remaining == 0 && read(16)?.depletion == nil)
        precondition(read(16)?.meterFraction == 1 && read(16)?.summary == expected(16), "Keep over-budget usage visible")
        record(20, 38)
        precondition(read(20)?.target == 0)
        record(25, 42)
        precondition(read(25)!.partial && read(25)!.chartLabel != "100%")
        history.clear()
        precondition(read(25) == nil)
        record(1, 28)
        record(1.5, 29)
        let one = read(1.5)!
        precondition(one.summary == expected(1) && one.meterFraction == 1.0 / 13)
        for size in MenuBarTextSize.allCases {
            let meter = one.statusImage(beside: nil, textSize: size)
            let reference = MenuBarPresentation.statusImage(
                title: MenuBarPresentation.title(windows: [
                    UsageWindow(kind: .secondary, usedPercent: 33, resetAt: nil, limitWindowSeconds: 604800)
                ], showsPercentages: true, showsProgress: true, textSize: size),
                subtitle: NSAttributedString(string: "Updated: 2:21", attributes: MenuBarPresentation.captionAttributes()),
                dimsTitle: false)
            precondition(meter.size.height == reference.size.height && meter.size.width >= 32,
                         "Daily and usage rows must align at every text size")
            if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
                let pair = one.statusImage(beside: reference, textSize: size)
                let renderer = ImageRenderer(content: Image(nsImage: pair)
                    .padding(6).background(Color(white: 0.13)).environment(\.colorScheme, .dark))
                renderer.scale = 2
                try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent("pair-\(size.rawValue).png"))
            }
        }
        record(2, 30)
        let partial = read(2)!
        precondition(partial.planStatus == .slowDown && !partial.planLabel.isEmpty)
        precondition(partial.summary == expected(2))
        precondition(partial.partial && partial.spent == 2 && partial.pace == 2)
        precondition(partial.target == 0.5 && partial.depletion == time(7.5))
        precondition(partial.chartPoints().first!.x == 1.0 / 24)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: DailyBudgetView(budget: partial)
                .background(Color(nsColor: .windowBackgroundColor)))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("partial.png"))
        }
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            history.clear()
            for (hour, used) in [(1.52, 32.0), (2.1, 32), (2.15, 33), (2.6, 33), (2.7, 34), (2.9, 34),
                                 (23.9, 34)] {
                record(hour, used)
                guard hour == 2.9 || hour == 23.9 else { continue }
                let renderer = ImageRenderer(content: DailyBudgetView(budget: read(hour)!)
                    .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
                renderer.scale = 2
                try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent("axis-\(Int(hour)).png"))
            }
        }
        history.clear()
        record(1 + 31.0 / 60, 32)
        let afternoon = 16 + 20.0 / 60
        record(afternoon, 38)
        let observed = read(afternoon)!
        precondition(observed.partial && observed.spent == 6 && observed.planStatus == .wellBelow)
        precondition(observed.chartLabel == "≤ 54%" && observed.target != nil && observed.depletion == nil)
        precondition(observed.planColor() != NSColor.systemBlue)
        record(17, 45)
        precondition(read(17)?.planStatus == .slowDown)
        history.clear()
        // A late start must still warn even when the daily total is close to plan.
        let evening = 19 + 20.0 / 60
        record(1 + 31.0 / 60, 32)
        record(evening - 59.0 / 60, 41)
        record(evening, 43)
        let fast = read(evening)!
        precondition(fast.partial && fast.remaining == 2 && fast.planStatus == .slowDown)
        precondition(abs(fast.target! - 3.0 / 7) < 0.001 && fast.depletion == time(20 + 19.0 / 60))
        precondition(fast.forecast.hasPrefix("≈ ") && fast.paceTooFast)
        history.clear()
        let sampleTime = 19 + 37.0 / 60
        record(1 + 31.0 / 60, 32)
        record(sampleTime - 1, 41)
        // Four days and 4 h 21 min until reset, rounded to 4d 4h in the menu.
        record(sampleTime, 43, reset: 120 - 2.0 / 60)
        let example = read(sampleTime)!
        precondition(example.paceTooFast && example.planStatus == .slowDown)
        precondition(example.depletion == time(sampleTime + 1))
        let week = example.weekly!
        precondition(abs(week.balance - 2.64375) < 0.0001)
        precondition(week.reserveLabel.contains("+"))
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: DailyBudgetView(budget: example)
                .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("reserve.png"))
        }
        for (hours, status) in [(4.0, DailyBudget.PlanStatus.onTrack), (2.0, .above),
                                (1.5, .warning), (1.0, .warning), (0.9, .slowDown)] {
            history.clear()
            record(0, 10)
            record(19, 21 - 2 / hours)
            record(20, 21)
            precondition(read(20)!.planStatus == status && read(20)!.paceTooFast == (hours < 4))
        }
        history.clear()
        record(-0.025, 40)
        record(0.025, 41)
        record(1, 42, reset: 2)
        record(2.05, 1)
        let full = history.budget(at: time(2.05), calendar: calendar, lastRefill: time(-25))!
        precondition(full.interval.start == day && full.interval.end == time(24))
        precondition(full.spent == 3 && full.remaining == 10)
        history.settings.percent = 12
        precondition(read(2.05)!.remaining == 9 && DailyHistory(defaults: defaults).settings.percent == 12)
        precondition(read(2.05)?.summary == expected(3, allowance: 12))
        record(3, 0)
        record(4, 1)
        precondition(read(4)!.spent == 4)
        record(23.98, 2, reset: 24)
        record(24.02, 1)
        precondition(read(24.02)!.spent == 1 && !read(24.02)!.partial)
        precondition(read(24.02)!.cycleDay == 1)
        record(25, 2)
        record(48, 2)
        precondition(read(48)!.cycleDay == 2)
        precondition(DailyHistory(defaults: defaults).settings == history.settings)
        var local = Calendar(identifier: .gregorian)
        local.timeZone = TimeZone(identifier: "Europe/Kyiv")!
        for (month, date, hours) in [(3, 30, 23), (10, 26, 25)] {
            history.clear()
            let midnight = local.date(from: DateComponents(year: 2025, month: month, day: date))!
            history.record(UsageSnapshot(fetchedAt: midnight, primaryWindow: nil,
                secondaryWindow: UsageWindow(kind: .secondary, usedPercent: 20, resetAt: nil, limitWindowSeconds: 604800)))
            precondition(history.budget(at: midnight, calendar: local)!.interval.duration == Double(hours * 3600))
        }
        history.settings.enabled = false
        precondition(read(25) == nil)
        history.settings = DailyBudgetSettings()
        for (used, daily, extra, delta) in [(47.0, 15.0, 8.0, 8.0), (67.0, 10.0, 3.0, -12.0)] {
            history.clear()
            record(0, used - 7, reset: 96)
            record(3, used - 5, reset: 96)
            record(9, used - 4, reset: 96)
            record(11, used - 1, reset: 96)
            record(12, used, reset: 96)
            let example = history.budget(at: time(12), calendar: calendar, lastRefill: time(-72))!
            let value = example.weekly!
            precondition(example.noon == time(12) && example.chartPoints().last!.x == 0.5)
            precondition(value.needed == 45 && value.balance == delta && !value.estimated)
            precondition(value.perDay == daily && value.today == extra && history.settings.percent == 13)
            precondition((value.exhaustion! >= value.reset) == (delta >= 0))
            if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
                let renderer = ImageRenderer(content: DailyBudgetView(budget: example)
                    .background(Color(white: 0.14)).environment(\.colorScheme, .dark))
                renderer.scale = 2
                try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent("week-\(Int(used)).png"))
            }
        }
        func outlook(_ reset: Double?, used: Double = 57, spent: Double = 7,
                     partial: Bool = false) -> WeeklyOutlook? {
            WeeklyOutlook(now: time(12), measured: time(12), reset: reset.map(time), refill: nil,
                          used: used, spent: spent, partial: partial, target: 13, calendar: calendar)
        }
        precondition(outlook(nil) == nil && outlook(12) == nil && outlook(200) == nil)
        let noonReset = outlook(60)!
        precondition(noonReset.perDay == 20 && noonReset.needed == 25.5 && noonReset.today == 13)
        let shortDay = outlook(18)!
        precondition(shortDay.today == 43 && shortDay.needed == 2.75)
        let unknown = outlook(96, used: 65, partial: true)!
        precondition(unknown.estimated && unknown.perDay == 10 && unknown.today == 5 && unknown.needed == 45.5)
        let excess = outlook(96, used: 70, spent: 17)!
        precondition(excess.today == 0 && excess.perDay == 10 && excess.needed == 39)
        precondition(outlook(96, used: 100)!.today == 0)
        precondition(outlook(96, used: 0, spent: 0)!.exhaustion == nil)
        print("Passed weekly outlook and daily budget checks")
    }
}
