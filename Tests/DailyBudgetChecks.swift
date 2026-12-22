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
                                     (23, 13, .reserveAvailable)] {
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
        precondition(read(9)?.chartLabel == "13%" && read(9)?.pace == nil)
        record(10, 22)
        record(11, 22.5)
        record(12, 25)
        record(13, 26.4)
        record(13.5, 27)
        record(14, 28)
        record(14, 47)
        let budget = read(14)!
        precondition(budget.chartLabel == "5%" && abs(budget.pace! - 1.6) < 0.001)
        precondition(abs(budget.target! - 0.5) < 0.0001)
        precondition(abs(budget.depletion!.timeIntervalSince(time(17 + 7.5 / 60))) < 60)
        precondition(budget.chartPoints().last!.x == 14.0 / 24)
        precondition(budget.summary == expected(8))
        precondition(read(14.5) == nil)
        let restored = DailyHistory(defaults: defaults)
        precondition(restored.budget(at: time(14), calendar: calendar)?.chartLabel == "5%")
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
        let budgetMenu = DailyBudgetMenu(state: AppState(startsServices: false), initial: budget)
        let item = budgetMenu.menuItem()
        let details = budgetMenu.detailsItem(defaults: defaults)
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item)
        menu.addItem(details)
        menu.addItem(withTitle: "Refresh", action: nil, keyEquivalent: "")
        let fullMenuHeight = menu.size.height
        precondition(details.submenu == nil)
        let disclosure = details.view as! BudgetDisclosureView
        disclosure.layoutSubtreeIfNeeded()
        let expandedHeight = disclosure.frame.height
        precondition(disclosure.expanded && expandedHeight > 100 && disclosure.button.image != nil)
        disclosure.button.performClick(nil)
        precondition(!disclosure.expanded && disclosure.frame.height < expandedHeight)
        let compactMenuHeight = menu.size.height
        precondition(fullMenuHeight > compactMenuHeight && menu.numberOfItems == 3)
        disclosure.button.performClick(nil)
        precondition(disclosure.expanded && menu.size.height == fullMenuHeight)
        disclosure.button.performClick(nil)
        print("Budget details menu height: \(compactMenuHeight) to \(fullMenuHeight)")

        let restoredDetails = budgetMenu.detailsItem(defaults: UserDefaults(suiteName: domain)!)
        let reopened = restoredDetails.view as! BudgetDisclosureView
        precondition(!reopened.expanded && reopened.frame.height == disclosure.frame.height)
        reopened.button.performClick(nil)
        precondition(reopened.expanded && reopened.frame.height == expandedHeight)
        let saved = budgetMenu.detailsItem(defaults: UserDefaults(suiteName: domain)!)
        precondition((saved.view as! BudgetDisclosureView).expanded)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            for (name, view) in [("collapsed", disclosure), ("expanded", reopened)] {
                view.layoutSubtreeIfNeeded()
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent(name + ".png"))
            }
        }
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
        precondition(read(16)?.meterFraction == 16.0 / 28 && read(16)?.summary == expected(16), "Keep over-budget usage visible")
        record(20, 38)
        precondition(read(20)?.target == 0)
        record(25, 42)
        precondition(read(25)!.partial && read(25)!.chartLabel.hasPrefix("≤ "))
        history.clear()
        precondition(read(25) == nil)
        record(1, 28)
        record(1.5, 29)
        let one = read(1.5)!
        precondition(one.summary == expected(1) && one.meterFraction == 1.0 / 20)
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
        precondition(observed.chartLabel == "≤ 7%" && observed.target != nil && observed.depletion == nil)
        precondition(observed.planColor() != NSColor.systemBlue)
        record(17, 45)
        precondition(read(17)?.planStatus == .reserveAvailable)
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
        precondition(abs(week.balance - 3.01805556) < 0.0001)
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
        for (used, extra, delta) in [(47.0, 14.0, 8.0), (67.0, 0.0, -12.0)] {
            history.clear()
            record(0, used - 7, reset: 96)
            record(3, used - 5, reset: 96)
            record(9, used - 4, reset: 96)
            record(11, used - 1, reset: 96)
            record(12, used, reset: 96)
            let example = history.budget(at: time(12), calendar: calendar, lastRefill: time(-72))!
            let value = example.weekly!
            precondition(example.noon == time(12) && example.chartPoints().last!.x == 0.5)
            precondition(value.needed == 45 && value.balance == delta)
            precondition(value.today == extra && history.settings.percent == 13)
            precondition((value.exhaustion! >= value.reset) == (delta >= 0))
            precondition(abs(value.projectedBalance! - (100 - used * 2)) < 0.001)
            if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
                let renderer = ImageRenderer(content: DailyBudgetView(budget: example)
                    .background(Color(white: 0.14)).environment(\.colorScheme, .dark))
                renderer.scale = 2
                try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent("week-\(Int(used)).png"))
            }
        }
        // Just after midnight, 44 points must cover today and nearly three more days.
        history.clear()
        let almostFourDays = 96 - 2.0 / 60
        record(0, 56, reset: almostFourDays)
        let constrained = read(0)!
        precondition(constrained.planStatus == .reduceBudget && constrained.remaining == 13)
        precondition(abs(constrained.weekly!.recommendedDaily - 11) < 0.005)
        precondition(abs(constrained.paceRemaining - 5.01) < 0.01)
        precondition(abs(constrained.target! - 0.21) < 0.005)
        history.settings.percent = 11
        precondition(read(0)!.planStatus == .onTrack)
        history.settings.percent = 13
        record(1, 57, reset: almostFourDays)
        let moving = read(1)!
        precondition(moving.depletion == time(5 + 1.0 / 60) && moving.paceTooFast)
        precondition(moving.weekly!.recommendedDaily == constrained.weekly!.recommendedDaily)
        record(2, 62, reset: almostFourDays)
        let exceeded = read(2)!
        precondition(exceeded.planStatus == .shortfall && exceeded.remaining == 7)
        precondition(exceeded.target == 0 && exceeded.depletion == nil)
        precondition(exceeded.forecast == time(2).formatted(date: .omitted, time: .shortened))
        // A negative reserve alone calls for orange. At 00:36, a point
        // already spent out of 5.01 means today's balance will run out early.
        history.clear()
        let deadline = 96 - 2.0 / 60
        record(0, 56, reset: deadline)
        let reduction = read(0)!
        precondition(reduction.colorStatus == .warning)
        record(0.6, 57, reset: deadline)
        let critical = read(0.6)!
        precondition(critical.colorStatus == .slowDown && critical.weekly!.balance < 0)
        precondition(abs(critical.weekly!.today - 4.01) < 0.01)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                let caption = critical.statusCaption.attribute(.foregroundColor, at: 0, effectiveRange: nil) as! NSColor
                let chart = critical.planColor().usingColorSpace(.sRGB)!
                precondition(caption.usingColorSpace(.sRGB) == chart)
                precondition(chart.redComponent > 0.7 && chart.greenComponent < 0.45)
            }
        }
        record(2, 57, reset: deadline)
        record(3, 57, reset: deadline)
        precondition(read(3)!.colorStatus == .warning)
        record(4, 63, reset: deadline)
        precondition(read(4)!.colorStatus == .shortfall)
        // Both halves keep their width when the reserve starts filling.
        history.clear()
        record(0, 32)
        record(18.5, 42.5)
        for (hour, spent) in [(19.5, 11), (21.0, 15), (22.0, 16), (23.0, 17)] {
            record(hour, Double(32 + spent))
            let day = read(hour)!
            let left = max(0, 16 - spent)
            let label = "\(spent)% / 16% (" + (left > 0 ? "+" : "") + "\(left)%)"
            precondition(day.statusCaption.string == label)
            precondition(day.planMarker == 13.0 / 16 && day.meterFraction == min(1, Double(spent) / 16))
            precondition(day.statusWidth == 66)
            for dark in [true, false] {
                let mode = dark ? "dark" : "light"
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                var png: Data?
                appearance.performAsCurrentDrawingAppearance {
                    let caption = NSAttributedString(string: "Updated: " + time(hour).formatted(date: .omitted, time: .shortened), attributes: MenuBarPresentation.captionAttributes())
                    let pair = MenuBarPresentation.usageImage(windows: [
                        UsageWindow(kind: .secondary, usedPercent: Double(32 + spent), resetAt: time(120),
                                    limitWindowSeconds: 604800)
                    ], showsPercentages: true, showsProgress: true, textSize: .small, subtitle: caption,
                       dimsTitle: false, daily: day)
                    precondition(pair.size.width == 144)
                    if ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] != nil {
                        let renderer = ImageRenderer(content: Image(nsImage: pair).padding(6)
                            .background(Color(white: dark ? 0.13 : 0.96)).environment(\.colorScheme, dark ? .dark : .light))
                        renderer.scale = 4
                        png = NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])
                    }
                }
                if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
                    try png!.write(to: URL(fileURLWithPath: output).appendingPathComponent("status-\(mode)-\(spent).png"))
                }
            }
        }
        // A late start changes how much we know about daily usage, never the amount
        // that can be spent without reducing the next four daily allowances.
        for start in [0.0, 1 + 31.0 / 60] {
            history.clear()
            record(start, 32)
            record(18, 41)
            record(19, 43)
            record(20, 45)
            record(20.5, 45)
            for (hour, spent, left, status) in [(20.5, 13, 3, DailyBudget.PlanStatus.reserveAvailable),
                                               (21.0, 15, 1, .usingReserve), (22, 16, 0, .slowDown),
                                               (23, 17, 0, .shortfall)] {
                record(hour, 32 + Double(spent))
                let day = read(hour)!
                let week = day.weekly!
                precondition(day.planStatus == status && week.today == Double(left))
                precondition(week.futureCost == 52 && week.balance == Double(16 - spent))
                precondition(day.reserveBoundary == 16 && day.chartScale > day.spent)
                precondition(day.chartPoints().allSatisfy { (0...1).contains($0.y) })
                if spent > 13 {
                    precondition(day.chartPoints().last!.y < 1 - day.allowance / day.chartScale)
                }
                if spent == 17 { precondition(week.perDay == 12.75) }
                if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"], start > 0 {
                    let renderer = ImageRenderer(content: DailyBudgetView(budget: day)
                        .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
                    renderer.scale = 2
                    try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: output).appendingPathComponent("spent-\(spent).png"))
                }
            }
        }
        func outlook(_ reset: Double?, used: Double = 57, spent: Double = 7) -> WeeklyOutlook? {
            WeeklyOutlook(now: time(12), measured: time(12), reset: reset.map(time), refill: nil,
                          used: used, spent: spent, target: 13, calendar: calendar)
        }
        precondition(outlook(nil) == nil && outlook(12) == nil && outlook(200) == nil)
        let noonReset = outlook(60)!
        precondition(noonReset.futureCost == 19.5 && noonReset.needed == 25.5 && noonReset.today == 23.5)
        let shortDay = outlook(18)!
        precondition(shortDay.today == 43 && shortDay.futureCost == 0)
        let tight = outlook(96, used: 58)!
        precondition(tight.balance == -3 && tight.today == 3)
        let excess = outlook(96, used: 70, spent: 17)!
        precondition(excess.today == 0 && excess.perDay == 10 && excess.needed == 39)
        precondition(outlook(96, used: 100)!.today == 0)
        precondition(outlook(96, used: 0, spent: 0)!.exhaustion == nil)
        precondition(outlook(96, used: 0, spent: 0)!.projectedBalance == 100)
        let fresh = WeeklyOutlook(now: time(12), measured: time(12), reset: time(96), refill: time(11.95),
                                  used: 1, spent: 1, target: 13, calendar: calendar)
        precondition(fresh?.projectedBalance == nil)
        print("Passed weekly outlook and daily budget checks")
    }
}
