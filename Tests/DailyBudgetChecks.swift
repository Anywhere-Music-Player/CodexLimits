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
        for (hour, used, status) in [(14, 2, DailyBudget.PlanStatus.ahead), (14, 7, .ahead),
                                     (14, 9, .behind), (14, 12, .behind), (22, 9, .ahead),
                                     (23, 13, .exhausted)] {
            history.clear()
            record(0, 0)
            record(Double(hour), Double(used))
            let sample = read(Double(hour))!
            precondition(sample.planStatus == status && !sample.advice.isEmpty)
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
        precondition(read(0)?.summary == expected(0) && read(0)?.meterFraction == 1)
        record(9, 20)
        precondition(read(9)?.planDelta == 4.875 && read(9)?.pace == nil)
        record(10, 22)
        record(11, 22.5)
        record(12, 25)
        record(13, 26.4)
        record(13.5, 27)
        record(14, 28)
        record(14, 47)
        let budget = read(14)!
        precondition(budget.planStatus == .behind && abs(budget.pace! - 1.6) < 0.001)
        precondition(abs(budget.target! - 0.5) < 0.0001)
        precondition(abs(budget.depletion!.timeIntervalSince(time(17 + 7.5 / 60))) < 60)
        precondition(budget.chartPoints().last!.x == 14.0 / 24)
        precondition(budget.summary == expected(8))
        precondition(read(14.5) == nil)
        let restored = DailyHistory(defaults: defaults)
        precondition(restored.budget(at: time(14), calendar: calendar)?.chartLabel == budget.chartLabel)
        let slider = BudgetDetails(budget: budget, percent: Binding(
            get: { history.settings.percent }, set: { history.settings.percent = $0 }
        )).sliderValue
        slider.wrappedValue = 12.6
        precondition(slider.wrappedValue == 13)
        slider.wrappedValue = 12.4
        precondition(slider.wrappedValue == 12)
        for value in [1, 5, 14, 100, 13] {
            slider.wrappedValue = Double(value)
            let changed = read(14)!
            precondition(changed.preferred == Double(value) && changed.spent == 8)
            precondition(changed.summary == expected(8, allowance: min(value, 16)))
            precondition(changed.weekly!.balance == 72 - Double(max(0, value - 8) + 4 * value))
            precondition(DailyHistory(defaults: defaults).settings.percent == value)
        }
        let budgetMenu = DailyBudgetMenu(state: AppState(startsServices: false), initial: budget)
        var toggles = 0
        func makeMenu() -> NSMenu {
            let menu = NSMenu()
            menu.autoenablesItems = false
            menu.addItem(budgetMenu.menuItem(defaults: UserDefaults(suiteName: domain)!) { toggles += 1 })
            menu.addItem(withTitle: "Refresh", action: nil, keyEquivalent: "")
            return menu
        }
        let menu = makeMenu()
        let item = menu.items[0]
        let disclosure = item.view as! BudgetDisclosureView
        disclosure.layoutSubtreeIfNeeded()
        let fullSize = menu.size
        let left = disclosure.summary.frame
        precondition(disclosure.expanded && disclosure.frame.width == 596 && disclosure.button.image != nil)
        precondition(disclosure.content.frame.minX == left.maxX && disclosure.content.frame.maxX == 596)
        disclosure.button.performClick(nil)
        precondition(toggles == 1 && !disclosure.expanded && disclosure.content.isHidden)
        let compactMenu = makeMenu()
        let compactSize = compactMenu.size
        let collapsed = compactMenu.items[0].view as! BudgetDisclosureView
        collapsed.layoutSubtreeIfNeeded()
        precondition(!collapsed.expanded && collapsed.frame.width == 306 && collapsed.summary.frame == left)
        precondition(fullSize.width > compactSize.width && fullSize.height == compactSize.height)
        collapsed.button.performClick(nil)
        let restoredMenu = makeMenu()
        let reopened = restoredMenu.items[0].view as! BudgetDisclosureView
        precondition(toggles == 2 && reopened.expanded && restoredMenu.size == fullSize)
        precondition(!reopened.previewExpanded)
        reopened.previewButton.performClick(nil)
        let withPreview = makeMenu()
        let openedPreview = withPreview.items[0].view as! BudgetDisclosureView
        openedPreview.layoutSubtreeIfNeeded()
        precondition(openedPreview.expanded && openedPreview.previewExpanded)
        precondition(withPreview.size.width == fullSize.width && withPreview.size.height > fullSize.height)
        precondition(openedPreview.previewButton.frame.minY == openedPreview.content.frame.maxY)
        openedPreview.button.performClick(nil)
        let narrow = makeMenu()
        let narrowPreview = narrow.items[0].view as! BudgetDisclosureView
        narrowPreview.layoutSubtreeIfNeeded()
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let rep = narrowPreview.bitmapImageRepForCachingDisplay(in: narrowPreview.bounds)!
            narrowPreview.cacheDisplay(in: narrowPreview.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("narrow-preview.png"))
        }
        precondition(!narrowPreview.expanded && narrowPreview.previewExpanded && narrow.size.width == compactSize.width)
        narrowPreview.previewButton.performClick(nil)
        precondition(makeMenu().size == compactSize)
        narrowPreview.button.performClick(nil)
        precondition(makeMenu().size == fullSize)
        print("Budget details menu: \(compactSize) to \(fullSize)")
        let spare = BudgetForecast(budget: budget)!
        precondition(spare.runsOut == nil && spare.preferred.last?.remaining == spare.balance)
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
        precondition(read(16)?.remaining == 0 && read(16)?.spendingReserve == true)
        precondition(read(16)?.meterFraction == 0 && read(16)?.summary == expected(16), "Keep over-budget usage visible")
        record(20, 38)
        precondition(read(20)?.target == 2.5)
        record(25, 42)
        precondition(read(25)!.partial && read(25)!.chartLabel.hasPrefix("≤ "))
        history.clear()
        precondition(read(25) == nil)
        record(1, 28)
        record(1.5, 29)
        let one = read(1.5)!
        precondition(one.summary == expected(1) && one.meterFraction == 12.0 / 13)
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
        precondition(partial.planStatus == .behind && !partial.advice.isEmpty)
        precondition(partial.summary == expected(2))
        precondition(partial.partial && partial.spent == 2 && partial.pace == 2)
        precondition(partial.target == 0.5 && partial.depletion == time(7.5))
        precondition(partial.dailySavingsRow?.value.hasPrefix("≥ ") == true)
        precondition(partial.statusCaption.string == partial.advice + " (≤ −" + budgetPercent(0.9) + ")")
        precondition(partial.paceAction.title == "↓ Slow down")
        precondition(partial.paceRates.string == paceNumber(2) + " / ≤ " + paceNumber(0.5))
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
        precondition(observed.partial && observed.spent == 6 && observed.planStatus == .ahead)
        precondition(observed.chartLabel.hasPrefix("≤ +") && observed.target != nil && observed.depletion == nil)
        precondition(observed.dailySavingsRow?.value.hasPrefix("≤ ") == true)
        precondition(observed.statusCaption.string.hasPrefix(observed.advice + " (≤ +"))
        precondition(observed.planColor() != NSColor.systemBlue)
        record(17, 45)
        precondition(read(17)?.spendingReserve == true && read(17)?.planStatus == .exhausted)
        history.clear()
        // A late start must still warn even when the daily total is close to plan.
        let evening = 19 + 20.0 / 60
        record(1 + 31.0 / 60, 32)
        record(evening - 59.0 / 60, 41)
        record(evening, 43)
        let fast = read(evening)!
        precondition(fast.partial && fast.remaining == 2 && fast.planStatus == .behind)
        precondition(abs(fast.target! - 3.0 / 7) < 0.001 && fast.depletion == time(20 + 19.0 / 60))
        precondition(fast.paceTooFast && fast.accessibilityLabel.contains(String(localized: "Slow down")))
        history.clear()
        let sampleTime = 19 + 37.0 / 60
        record(1 + 31.0 / 60, 32)
        record(sampleTime - 1, 41)
        // Four days and 4 h 21 min until reset, rounded to 4d 4h in the menu.
        record(sampleTime, 43, reset: 120 - 2.0 / 60)
        let example = read(sampleTime)!
        precondition(example.paceTooFast && example.planStatus == .behind)
        precondition(example.depletion == time(sampleTime + 1))
        let week = example.weekly!
        precondition(abs(week.balance - 3.01805556) < 0.0001)
        precondition(week.today == 2)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: DailyBudgetView(budget: example)
                .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("reserve.png"))
        }
        // The measured position stays fixed as the last hour changes.
        for hours in [4.0, 2.0, 1.5, 1.0, 0.9] {
            history.clear()
            record(0, 10)
            record(19, 21 - 2 / hours)
            record(20, 21)
            precondition(read(20)!.planStatus == .behind && read(20)!.paceTooFast == (hours < 4))
        }
        history.clear()
        // A full refill was followed by two late responses from the previous weekly window.
        do {
            let domain = "WeeklyTransition." + UUID().uuidString
            let store = UserDefaults(suiteName: domain)!
            defer { store.removePersistentDomain(forName: domain) }
            let live = DailyHistory(defaults: store)
            live.settings.percent = 14
            let old = 144.8
            let new = 168.475
            func reading(_ hour: Double, _ used: Double, _ deadline: Double) -> UsageSnapshot {
                UsageSnapshot(fetchedAt: time(hour), primaryWindow: nil,
                              secondaryWindow: UsageWindow(kind: .secondary, usedPercent: used,
                                                           resetAt: time(deadline), limitWindowSeconds: 604800))
            }
            let stale = reading(0.52, 73, old)
            live.record(reading(0, 72, old))
            live.record(reading(0.45, 73, old))
            let plan = GlobalBudgetPlan(id: "before", deadline: time(2), budget: live.budget(at: time(0.45))!)!
            live.record(reading(0.5, 0, new))
            precondition(live.isStaleWeeklyReading(stale))
            live.record(stale)
            live.record(reading(0.54, 73, old + 3 / 3600.0))
            let clean = live.budget(at: time(0.54), plan: plan)!
            precondition(clean.globalPlan == nil && clean.weekly?.available == 100 && clean.remaining == 14)
            precondition(clean.spent == 0 && clean.usage.last?.amount == 1 && clean.signal.color == "green")
            live.record(reading(0.55, 0, new))
            precondition(live.budget(at: time(0.55))?.reset == time(0.5))

            // Recreate the on-disk history of the previous build, including the false second refill.
            let key = "daily_samples_v1"
            var rows = try JSONSerialization.jsonObject(with: store.data(forKey: key)!) as! [[String: Any]]
            precondition(rows.count == 4)
            rows[3]["refill"] = time(0.55).timeIntervalSinceReferenceDate
            for hour in [0.52, 0.53] {
                var late = rows[1]
                late["date"] = time(hour).timeIntervalSinceReferenceDate
                late["refill"] = time(0.5).timeIntervalSinceReferenceDate
                rows.insert(late, at: rows.count - 1)
            }
            store.set(try JSONSerialization.data(withJSONObject: rows), forKey: key)
            let repaired = DailyHistory(defaults: store)
            let dayAfterRepair = repaired.budget(at: time(0.55))!
            precondition(dayAfterRepair.reset == time(0.5) && dayAfterRepair.spent == 0)
            precondition(dayAfterRepair.usage.last?.split?.before == 1 && dayAfterRepair.usage.last?.split?.after == 0)
            precondition(repaired.monthlyUsage(at: time(0.55)).last?.amount == 1)
            let reopened = DailyHistory(defaults: store)
            precondition(reopened.isStaleWeeklyReading(stale))
            reopened.record(reading(0.6, 1, new))
            precondition(reopened.budget(at: time(0.6))?.remaining == 13)
            reopened.record(reading(0.7, 73, new))
            precondition(reopened.budget(at: time(0.7))?.spent == 73)
            reopened.record(reading(24, 73, new))
            let archived = reopened.monthlyUsage(at: time(24))[28]
            precondition(archived.amount == 74 && archived.split?.before == 1 && archived.split?.after == 73)
            reopened.clear()
            precondition(!reopened.isStaleWeeklyReading(stale))
        }

        // An early full refill restores the budget without rewriting the calendar day.
        let refill = 49.0 / 60
        record(0, 92, reset: 24)
        record(0.5, 94, reset: 24)
        record(refill, 0, reset: refill + 168)
        let freshDay = read(refill)!
        precondition(freshDay.spent == 0 && freshDay.paceRemaining == 13 && freshDay.pace == nil)
        precondition(freshDay.pausedBalance == nil)
        precondition(freshDay.paceAction == .waiting && freshDay.paceCaption == "…")
        precondition(freshDay.planFraction == 0 && freshDay.planMarker == nil && !freshDay.partial)
        precondition(freshDay.usage.last?.amount == 2 && freshDay.usageLabel == "Used since reset")
        precondition(abs(freshDay.weekly!.balance - 8.56) < 0.005)
        record(65.0 / 60, 0, reset: refill + 168)
        let after = DailyHistory(defaults: defaults).budget(at: time(65.0 / 60), calendar: calendar)!
        precondition(after.pace == 0 && !after.paceTooFast && after.remaining == 13)
        precondition(after.paceAction == .onPace && after.paceCaption != "…")
        precondition(abs(after.planFraction - 16.0 / (1440 - 49)) < 1e-9)
        record(refill + 1, 1, reset: refill + 168)
        let resumed = read(refill + 1)!
        precondition(resumed.spent == 1 && resumed.remaining == 12 && resumed.usage.last?.amount == 3)
        var splitDay = resumed.usage.last!
        precondition(splitDay.split?.reset == time(refill) && splitDay.historyLabel == "1%" && splitDay.beforeResetLabel == "2%")
        precondition(splitDay.historyHelp.contains("Before reset") && splitDay.historyHelp.contains("3%"))
        precondition(splitDay.openingLabel == "100%")
        splitDay.plan = 2
        precondition(splitDay.status == .under)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: VStack(spacing: 0) {
                DailyBudgetView(budget: resumed)
                BudgetDetails(budget: resumed)
            }.frame(width: 306)
                .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("split.png"))
        }
        precondition(resumed.pace == 1)
        precondition(resumed.signal == .starting && resumed.guidance == "On track")
        precondition(resumed.paceTooFast && resumed.signal.color == "green")
        BudgetDiagnostics.record(resumed, visible: true, defaults: defaults)
        let report = try JSONSerialization.jsonObject(with: defaults.data(forKey: BudgetDiagnostics.key)!) as! [String: Any]
        precondition(report["markerVisible"] as? Bool == false && report["color"] as? String == "green" && report["spent"] as? Double == 1)
        BudgetDiagnostics.record(nil, visible: false, defaults: defaults)
        precondition(defaults.data(forKey: BudgetDiagnostics.key) == nil)
        precondition(example.signal == .slowDown && example.signal.color == "red")
        record(24, 1, reset: refill + 168)
        let next = DailyHistory(defaults: defaults).budget(at: time(24), calendar: calendar)!
        precondition(next.usage[5].openingRemaining == 100 && next.usage.last?.openingRemaining == 99)
        precondition(next.usage[5].historyLabel == "1%" && next.usage[5].beforeResetLabel == "2%" && next.usage.last?.split == nil)
        precondition(next.spent == 0 && next.usage[5].amount == 3 && next.usageLabel == "Used today")
        history.clear()
        record(-0.025, 40)
        record(0.025, 41)
        record(1, 42, reset: 2)
        record(2.05, 1)
        let full = history.budget(at: time(2.05), calendar: calendar, lastRefill: time(-25))!
        precondition(full.interval.start == day && full.interval.end == time(24))
        precondition(full.spent == 1 && full.remaining == 12 && full.usage.last?.amount == 3)
        history.settings.percent = 12
        precondition(read(2.05)!.remaining == 11 && DailyHistory(defaults: defaults).settings.percent == 12)
        precondition(read(2.05)?.summary == expected(1, allowance: 12))
        record(3, 0)
        record(4, 1)
        precondition(read(4)!.spent == 1 && read(4)!.usage.last?.amount == 4)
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
        for (used, extra, delta) in [(47.0, 6.0, 8.0), (67.0, 3.0, -12.0)] {
            history.clear()
            record(0, used - 7, reset: 96)
            record(3, used - 5, reset: 96)
            record(9, used - 4, reset: 96)
            record(11, used - 1, reset: 96)
            record(12, used, reset: 96)
            let example = history.budget(at: time(12), calendar: calendar, lastRefill: time(-72))!
            let value = example.weekly!
            precondition(example.noon == time(12) && example.chartPoints().last!.x == 0.5)
            precondition(value.available - value.balance == 45 && value.balance == delta)
            precondition(value.today == extra && history.settings.percent == 13)
            precondition(value.days.count == 4 && value.days.first!.amount == extra)
            precondition(value.days.dropFirst().allSatisfy { $0.fraction == 1 })
            if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
                let renderer = ImageRenderer(content: DailyBudgetView(budget: example)
                    .background(Color(white: 0.14)).environment(\.colorScheme, .dark))
                renderer.scale = 2
                try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent("week-\(Int(used)).png"))
            }
        }
        // A negative weekly balance reduces the recommendation, never the saved goal.
        history.clear()
        let deadline = 96 - 2.0 / 60
        record(0, 56, reset: deadline)
        let reduction = read(0)!
        precondition(reduction.planStatus == .onTrack && reduction.preferred == 13)
        precondition(abs(reduction.paceRemaining - 11) < 0.005)
        precondition(abs(reduction.target! - 0.46) < 0.005)
        history.settings.percent = 11
        precondition(read(0)!.planStatus == .onTrack)
        history.settings.percent = 13
        record(0.6, 57, reset: deadline)
        let critical = read(0.6)!
        precondition(critical.planStatus == .behind && critical.weekly!.balance < 0)
        precondition(critical.planMarker == nil && critical.paceSignal == .starting && critical.signal == .reduced)
        precondition(abs(critical.weekly!.today - 10) < 0.005)
        precondition(abs(critical.depletion!.timeIntervalSince(time(6.6))) < 10)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                let yellow = reduction.planColor().usingColorSpace(.sRGB)!
                precondition(yellow.redComponent > yellow.greenComponent && yellow.greenComponent > yellow.blueComponent)
                let caption = critical.statusCaption.attribute(.foregroundColor, at: 0, effectiveRange: nil) as! NSColor
                let chart = critical.planColor(text: true).usingColorSpace(.sRGB)!
                precondition(caption.usingColorSpace(.sRGB) == chart)
                precondition(chart.redComponent > chart.greenComponent)
            }
        }
        record(2, 57, reset: deadline)
        record(3, 57, reset: deadline)
        precondition(read(3)!.planStatus == .ahead && read(3)!.pace == 0)
        record(4, 63, reset: deadline)
        precondition(read(4)!.planStatus == .behind)
        record(5, 68, reset: deadline)
        precondition(read(5)!.planStatus == .exhausted && read(5)!.remaining == 0)
        // The same weekly pool at two different times must not shrink with the clock.
        history.clear()
        let almostThreeDays = 72 - 2.0 / 60
        record(0, 72, reset: almostThreeDays)
        record(1.5, 73, reset: almostThreeDays)
        record(2.3, 74, reset: almostThreeDays)
        record(12.5, 74, reset: almostThreeDays)
        for hour in [13 + 26.0 / 60, 16 + 46.0 / 60, 17.0] {
            record(hour, 74, reset: almostThreeDays)
            let current = read(hour)!
            let outlook = current.weekly!
            precondition(current.planStatus == .ahead && current.preferred == 13)
            precondition(current.remaining == current.paceRemaining && abs(current.paceRemaining - 7.33766) < 0.00001)
            precondition(outlook.days.map(\.amount) == [7.34, 9.34, 9.32])
            precondition(abs(current.meterFraction - current.remaining / 13) < 1e-9)
            precondition(outlook.days[1].fraction == 1 && outlook.days[2].fraction < 1)
            let label = 0.0734.formatted(.percent.precision(.fractionLength(2)))
            precondition(current.advice == label && current.statusCaption.string == label + " (+" + current.dailySavingsRow!.value + ")")
            precondition(current.availableNow! <= current.planDelta && current.availableNow! <= current.remaining)
            precondition(current.planMarker == nil && current.adjusted)
            precondition(abs(current.allowance - 9.33766) < 0.00001)
            precondition(abs(current.chartPoints().last!.y * current.planWidth - current.meterFraction) < 1e-9)
            if hour > 16 && hour < 17 {
                precondition(abs(current.planDelta - 4.52) < 0.01)
                precondition(current.chartLabel.hasPrefix("+4"))
                let preview = outlook.projection(extra: 11)
                precondition(abs(preview.borrowed - 3.66) < 0.005 && abs(preview.perDay - 7.505) < 0.001)
                precondition(outlook.projection(extra: 0).borrowed == 0)
                precondition(outlook.projection(extra: outlook.available).perDay == 0)
                precondition(history.settings.percent == 13 && read(hour)!.advice == label)
                precondition(current.signal == .reduced && current.paceSignal == .belowPlan)
            }
        }
        record(17 + 41.0 / 60, 75, reset: almostThreeDays)
        let burst = read(17 + 41.0 / 60)!
        precondition(burst.planStatus == .ahead && burst.guidance == "Reduced by " + budgetPercent(3.66))
        precondition(burst.usage.last?.plan == burst.allowance)
        precondition(burst.spent == 3 && abs(burst.paceRemaining - 6.34) < 0.005)
        precondition(burst.dailySavingsRow?.label == "Saved so far" && burst.dailySavingsRow?.value == budgetPercent(3.9))
        precondition(burst.statusCaption.string == burst.advice + " (+" + budgetPercent(3.9) + ")")
        func checkDeltaColor(_ sample: DailyBudget, _ expected: NSColor) {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                    let caption = sample.statusCaption
                    let color = caption.attribute(.foregroundColor, at: caption.length - 1, effectiveRange: nil) as! NSColor
                    precondition(color.usingColorSpace(.sRGB)! == expected.usingColorSpace(.sRGB)!)
                }
            }
        }
        checkDeltaColor(burst, MenuBarPresentation.metricColor(.normal))
        checkDeltaColor(observed, .secondaryLabelColor)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: DailyBudgetView(budget: burst)
                .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("burst.png"))
        }
        record(18, 76, reset: almostThreeDays)
        precondition(abs(read(18)!.paceRemaining - 5.33766) < 0.00001)
        record(19.15, 76, reset: almostThreeDays)
        let adjusted = read(19.15)!
        precondition(adjusted.adjusted && abs(adjusted.planWidth * 13 - 9.34) < 0.005)
        precondition(abs(adjusted.meterFraction * 13 - 5.34) < 0.005)
        precondition(abs((adjusted.planWidth - adjusted.meterFraction) * 13 - 4) < 1e-9)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            for dark in [true, false] {
                NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                    let pair = MenuBarPresentation.usageImage(windows: [
                        UsageWindow(kind: .secondary, usedPercent: 76, resetAt: time(almostThreeDays),
                                    limitWindowSeconds: 604800)
                    ], showsPercentages: true, showsProgress: true, textSize: .small,
                       subtitle: NSAttributedString(string: "Updated: 19:09", attributes: MenuBarPresentation.captionAttributes()),
                       dimsTitle: false, daily: adjusted)
                    let renderer = ImageRenderer(content: VStack {
                        Image(nsImage: pair)
                        DailyBudgetView(budget: adjusted)
                    }.padding(8).background(Color(white: dark ? 0.11 : 0.98))
                        .environment(\.colorScheme, dark ? .dark : .light))
                    renderer.scale = 2
                    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: output).appendingPathComponent("adjusted-\(dark).png"))
                }
            }
        }
        history.clear()
        record(0, 72, reset: almostThreeDays)
        record(3, 74, reset: almostThreeDays)
        record(4, 74, reset: almostThreeDays)
        let warning = read(4)!
        precondition(warning.guidance == "Spent more" && warning.guidanceStyle.symbol == "exclamationmark.circle")
        precondition(warning.signal == .abovePlan && warning.adjusted)
        precondition(warning.dailySavingsRow?.label == "Spent above plan" && warning.dailySavingsRow?.value == budgetPercent(0.4))
        precondition(warning.statusCaption.string == warning.advice + " (−" + budgetPercent(0.4) + ")")
        checkDeltaColor(warning, .systemRed)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: DailyBudgetView(budget: warning)
                .background(Color.white).environment(\.colorScheme, .light))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("above-plan.png"))
        }
        precondition(abs(warning.planMarker! - (1 - 4.0 / 24) * warning.planWidth) < 1e-9)
        record(5, 76, reset: almostThreeDays)
        let risk = read(5)!
        precondition(risk.guidance == "Too fast" && risk.guidanceStyle.symbol == "arrow.down")
        precondition(risk.signal == .highRisk && risk.planMarker != nil)
        record(6, 83, reset: almostThreeDays)
        let over = read(6)!
        precondition(over.overrun > 0 && over.adjusted && over.planMarker != nil)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            for dark in [true, false] {
                NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                    let panel = VStack(spacing: 6) {
                        ForEach([freshDay, resumed, adjusted, warning, risk, over], id: \.now) { sample in
                            Image(nsImage: sample.statusImage(beside: nil, textSize: .small))
                        }
                    }.padding(8).background(Color(white: dark ? 0.11 : 0.98))
                        .environment(\.colorScheme, dark ? .dark : .light)
                    let renderer = ImageRenderer(content: panel)
                    renderer.scale = 4
                    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: output).appendingPathComponent("markers-\(dark).png"))
                }
            }
        }
        // A refill at 03:38 gives a 13.98% share. Only spending since the refill counts.
        history.clear()
        history.settings.percent = 14
        let resetHour = 3 + 38.0 / 60 + 38.0 / 3600
        record(0, 39, reset: 120)
        record(3, 69, reset: 120)
        record(resetHour, 0, reset: resetHour + 168)
        record(22.9, 14, reset: resetHour + 168)
        let paused = read(22.9)!
        precondition(paused.spent == 14 && paused.adjusted && paused.advice == "Pause today")
        precondition(paused.pausedBalance == "−" + budgetPercent(0.02))
        precondition(paused.usage.last?.overBudgetLabels?.excess == "+" + budgetPercent(0.02))
        BudgetDiagnostics.record(paused, visible: true, defaults: defaults)
        let pausedReport = try JSONSerialization.jsonObject(with: defaults.data(forKey: BudgetDiagnostics.key)!) as! [String: Any]
        precondition(pausedReport["pausedBalance"] as? String == paused.pausedBalance)
        precondition(pausedReport["markerVisible"] as? Bool == false && pausedReport["hatched"] as? Bool == false)
        // The new balance already includes yesterday's overspending. Do not subtract it again.
        record(23.98, 17, reset: resetHour + 168)
        record(24.03, 17, reset: resetHour + 168)
        let rollover = DailyHistory(defaults: defaults).budget(at: time(24.03), calendar: calendar)!
        let yesterday = rollover.usage[5]
        precondition(yesterday.amount == 47 && yesterday.split?.before == 30 && yesterday.activeAmount == 17)
        precondition(yesterday.overBudget == 3.02 && yesterday.historyHelp.contains(budgetPercent(3.02)))
        precondition(yesterday.overBudgetLabels?.within == "14%" && yesterday.overBudgetLabels?.excess == "+3%")
        precondition(rollover.signal == .reduced && rollover.spent == 0 && rollover.weekly?.available == 83)
        precondition(rollover.advice == budgetPercent(13.49) && rollover.guidance == "Reduced by " + budgetPercent(0.51))
        precondition(rollover.statusCaption.string == budgetPercent(13.49))
        precondition(abs(rollover.weekly!.days.map(\.amount).reduce(0, +) - 83) < 0.0001)
        precondition(rollover.weekly?.dailyIfStopped == 16.11)
        let preview = GlobalBudgetPlan(id: "midnight", deadline: time(29), budget: rollover)!
        let temporary = history.budget(at: time(24.03), calendar: calendar, plan: preview)!
        precondition(!temporary.adjusted && temporary.signal != .reduced && temporary.statusCaption.string == "83%")
        precondition(BudgetForecast(budget: temporary) == nil && temporary.previewWeek == nil)
        let forecast = BudgetForecast(budget: rollover)!
        precondition(forecast.recorded.first?.remaining == 100 && forecast.recorded.last?.remaining == 83)
        precondition(abs(forecast.balance + 3.12560185) < 0.00001)
        precondition(abs(forecast.runsOut!.timeIntervalSince(time(144 + 24 * 13.0 / 14))) < 1)
        precondition(forecast.early == "5h 21m" && forecast.planned.last?.date == time(resetHour + 168))
        precondition(forecast.planned.last!.remaining < 0.00001 && rollover.weekly?.days.last?.amount == 2.05)
        // Render both columns from the same fixture, independent of live settings.
        func checkColumns(_ budget: DailyBudget, _ layout: BudgetMenuLayout, name: String) throws {
            let summary = NSHostingView(rootView: DailyBudgetView(budget: budget, openHistory: {}, layout: layout))
            let details = NSHostingView(rootView: BudgetDetails(budget: budget, layout: layout))
            summary.sizingOptions = []
            details.sizingOptions = []
            let preview = budget.previewWeek.map { NSHostingView(rootView: BudgetPreview(budget: budget, week: $0)) }
            preview?.sizingOptions = []
            let panel = BudgetDisclosureView(summary: summary, content: details, preview: preview, defaults: defaults, layout: layout)
            panel.layoutSubtreeIfNeeded()
            let footer = preview == nil ? 0 : BudgetDisclosureView.footerHeight(in: defaults)
            precondition(panel.frame.size == NSSize(width: 596, height: layout.height + footer))
            if let preview {
                precondition(preview.isHidden != panel.previewExpanded)
                if panel.previewExpanded {
                    precondition(preview.frame.minY == panel.previewButton.frame.maxY && preview.frame.maxY == panel.bounds.maxY)
                }
            }
            precondition(summary.frame.minY == details.frame.minY && summary.frame.maxY == panel.button.frame.minY)
            precondition(panel.button.frame.maxY == details.frame.maxY && details.frame.maxY == layout.height)
            precondition(summary.fittingSize.height <= summary.bounds.height)
            guard let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] else { return }
            let background = NSBox(frame: panel.bounds)
            background.boxType = .custom
            background.borderWidth = 0
            background.fillColor = NSColor(white: 0.11, alpha: 1)
            background.contentViewMargins = .zero
            background.appearance = NSAppearance(named: .darkAqua)
            background.addSubview(panel)
            background.layoutSubtreeIfNeeded()
            let rep = background.bitmapImageRepForCachingDisplay(in: background.bounds)!
            background.cacheDisplay(in: background.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent(name + ".png"))
        }
        let tallLayout = BudgetMenuLayout(visibleHeight: 1000)
        let small = BudgetMenuLayout(visibleHeight: 682, extraRows: 2)
        func checkGlobalMenu(_ layout: BudgetMenuLayout, detailsOpen: Bool) throws {
            let globalMenu = DailyBudgetMenu(state: budgetMenu.state, initial: temporary, layout: layout)
            let item = globalMenu.menuItem(defaults: defaults)
            let summary = item.view as! NSHostingView<DailyBudgetMenu>
            summary.layoutSubtreeIfNeeded()
            precondition(summary.frame.size == NSSize(width: 306, height: layout.height - layout.buttonHeight))
            precondition(summary.rootView.openHistory != nil)
            let sample = NSHostingView(rootView: DailyBudgetView(budget: temporary, openHistory: {}, layout: layout))
            sample.sizingOptions = []
            sample.frame = summary.bounds
            sample.layoutSubtreeIfNeeded()
            precondition(sample.fittingSize.height <= sample.bounds.height)
            if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"], layout.height == small.height {
                let rep = sample.bitmapImageRepForCachingDisplay(in: sample.bounds)!
                sample.cacheDisplay(in: sample.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])!
                    .write(to: URL(fileURLWithPath: output).appendingPathComponent("global-short.png"))
            }
            BudgetDiagnostics.record(temporary, visible: true, defaults: defaults)
            let report = try JSONSerialization.jsonObject(with: defaults.data(forKey: BudgetDiagnostics.key)!) as! [String: Any]
            precondition(report["detailsAvailable"] as? Bool == false && report["detailsExpanded"] as? Bool == false)
            precondition(report["previewExpanded"] as? Bool == false)
            let daily = makeMenu().items[0].view as! BudgetDisclosureView
            precondition(daily.expanded == detailsOpen && daily.previewExpanded)
            precondition(daily.frame.width == (detailsOpen ? 596 : 306))
        }
        precondition(tallLayout.height == 600 && small.height == 440)
        precondition(BudgetMenuLayout(visibleHeight: 750).height == 560)
        try checkColumns(rollover, tallLayout, name: "rollover")
        let footerMenu = makeMenu()
        let footerView = footerMenu.items[0].view as! BudgetDisclosureView
        footerView.previewButton.performClick(nil)
        try checkGlobalMenu(tallLayout, detailsOpen: true)
        footerView.button.performClick(nil)
        try checkGlobalMenu(small, detailsOpen: false)
        footerView.button.performClick(nil)
        let footer = BudgetDisclosureView.footerHeight(in: defaults)
        precondition(footer > 30)
        let adaptive = BudgetMenuLayout(visibleHeight: 800).reserving(footer)
        precondition(adaptive.height + footer + 190 == 800)
        try checkColumns(rollover, tallLayout, name: "preview-open")
        try checkColumns(rollover, small, name: "short-screen")
        try checkColumns(paused, small, name: "short-eight")
        footerView.previewButton.performClick(nil)
        try checkColumns(paused, tallLayout, name: "eight-days")
        try checkColumns(budget, tallLayout, name: "reserve-tall")
        record(25, 18, reset: resetHour + 168)
        precondition(read(25)!.advice == budgetPercent(12.49) && read(25)!.reduction == rollover.reduction)
        history.settings.percent = 13
        precondition(!read(25)!.adjusted && read(25)!.usage[5].overBudget == 3.02)
        // At 01:14 the weekly adjustment is 0.51, but spending is 2.3 above the dashed line.
        history.settings.percent = 14
        let at0114 = 25 + 14.0 / 60
        record(at0114, 20, reset: resetHour + 168)
        let behind = read(at0114)!
        precondition(behind.reduction == rollover.reduction && behind.dailySavingsRow?.value == budgetPercent(2.3))
        precondition(behind.statusCaption.string == budgetPercent(10.49) + " (−" + budgetPercent(2.3) + ")")
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let bar = behind.statusImage(beside: nil, textSize: .small)
            try NSBitmapImageRep(data: bar.tiffRepresentation!)!.representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("pace-caption.png"))
        }
        history.settings.percent = 13
        record(26, 0, reset: 194)
        precondition(read(26)!.signal == .starting && read(26)!.reduction == 0 && read(26)!.spent == 0)
        history.clear()
        history.settings.percent = 13
        record(0, 35)
        record(18, 48)
        let exact = read(18)!
        precondition(exact.pausedBalance == budgetPercent(0) && exact.advice == "Pause today")
        for size in MenuBarTextSize.allCases {
            let normal = freshDay.statusImage(beside: nil, textSize: size)
            precondition(paused.statusImage(beside: nil, textSize: size).size == normal.size)
            precondition(exact.statusImage(beside: nil, textSize: size).size == normal.size)
        }
        // Both halves keep their width when the reserve starts filling.
        history.clear()
        record(0, 32)
        record(18.5, 42.5)
        for (hour, spent) in [(19.5, 11), (21.0, 15), (22.0, 16), (23.0, 17)] {
            record(hour, Double(32 + spent))
            let day = read(hour)!
            let label = [11: "2%", 15: "1% spare", 16: "Pause today", 17: "Pause today"][spent]!
            let deviation = spent == 11 ? " (−" + budgetPercent(0.4) + ")" : ""
            precondition(day.statusCaption.string == label + deviation && label == day.advice)
            precondition(day.pausedBalance == (spent >= 16 ? "−" + budgetPercent(Double(spent - 13)) : nil))
            precondition(abs(day.planMarker! - (1 - hour / 24)) < 1e-9)
            precondition(day.meterFraction == max(0, 13 - Double(spent)) / 13)
            precondition(day.statusWidth == 54 && !day.adjusted && day.planWidth == 1)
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
                    let standalone = day.statusImage(beside: nil, textSize: .small)
                    precondition(standalone.size.width <= 126 && pair.size.width > standalone.size.width)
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
        // Once the goal is exceeded, spare capacity depends on the live balance.
        for start in [0.0, 1 + 31.0 / 60] {
            history.clear()
            record(start, 32)
            record(18, 41)
            record(19, 43)
            record(20, 45)
            record(20.5, 45)
            for (hour, spent, left) in [(20.5, 13, 3), (21.0, 15, 1), (22, 16, 0), (23, 17, 0)] {
                record(hour, 32 + Double(spent))
                let day = read(hour)!
                let week = day.weekly!
                precondition(day.planStatus == .exhausted && week.today == Double(left))
                precondition(week.balance == Double(16 - spent))
                let path = BudgetForecast(budget: day)!
                precondition((path.early != nil) == (spent > 16))
                precondition(path.preferred.last?.remaining == max(0, week.balance))
                if spent == 16 { precondition(path.runsOut == week.reset) }
                precondition(day.chartScale > day.spent)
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
        history.clear()
        record(0, 40, reset: 18)
        record(9, 46.5, reset: 18)
        precondition(read(9)!.previewWeek == nil)
        precondition(read(9)!.planEndX == 0.75 && read(9)!.planStatus == .onTrack)
        precondition(read(9)!.dailySavingsRow?.value == budgetPercent(0))
        precondition(read(9)!.planMarker == nil)
        history.clear()
        record(0, 100, reset: 48)
        precondition(BudgetForecast(budget: read(0)!)?.runsOut == time(0) && read(0)!.previewWeek == nil)
        precondition(read(0)!.planStatus == .exhausted && read(0)!.chartPoints()[0].y.isFinite)
        history.clear()
        record(0, 20, reset: 200)
        precondition(BudgetForecast(budget: read(0)!) == nil)
        precondition(read(0)!.weekly == nil && read(0)!.allowance == 13)
        precondition(BudgetDetails(budget: read(0)!).sliderValue.wrappedValue == 13)
        func outlook(_ reset: Double?, used: Double = 57, spent: Double = 7) -> WeeklyOutlook? {
            WeeklyOutlook(now: time(12), measured: time(12), reset: reset.map(time),
                          used: used, spent: spent, target: 13, calendar: calendar)
        }
        precondition(outlook(nil) == nil && outlook(12) == nil && outlook(200) == nil)
        let noonReset = outlook(60)!
        let estimate = WeeklyOutlook(now: time(19.7), measured: time(19.7), reset: time(181.85),
                                     used: 3, spent: 3, target: 14, calendar: calendar)!
        let bonus = estimate.preferenceChange(from: 14)!
        precondition(bonus.label == "(+" + budgetPercent(0.75) + ")" && bonus.color == .green)
        precondition(bonus.help.contains(budgetPercent(14.75)) && bonus.help.contains("from tomorrow"))
        let deficit = estimate.preferenceChange(from: 15)!
        precondition(deficit.label == "(−" + budgetPercent(0.25) + ")" && deficit.color == .red)
        precondition(deficit.help == bonus.help)
        precondition(outlook(48, used: 86)!.preferenceChange(from: 14) == nil)
        precondition(outlook(36)!.preferenceChange(from: 14) == nil)
        precondition(outlook(24)!.preferenceChange(from: 14) == nil)
        let proposed = noonReset.projection(extra: noonReset.today)
        precondition(proposed.spare == 17.5 && proposed.borrowed == 0 && proposed.perDay == 13)
        precondition(noonReset.projection(extra: 24.5).borrowed == 1)
        precondition(noonReset.days.map(\.amount) == [6, 13, 6.5])
        precondition(noonReset.days.last!.fraction == 0.5 && noonReset.balance == 17.5)
        let sameDay = outlook(18)!
        precondition(sameDay.days.count == 1 && sameDay.today == 6 && sameDay.balance == 37)
        precondition(outlook(24)!.days.count == 1)
        precondition(outlook(96, used: 58)!.today == 5.25)
        precondition(outlook(96, used: 70, spent: 17)!.perDay == 10)
        precondition(outlook(96, used: 100)!.days.allSatisfy { $0.amount == 0 && $0.fraction == 0 })
        for used in [71.0, 78.0] {
            history.clear()
            record(0, used - 15, reset: almostThreeDays)
            record(18, used, reset: almostThreeDays)
            record(19, used, reset: almostThreeDays)
            let over = read(19)!
            precondition(over.planStatus == .exhausted && over.chartLabel.hasPrefix("−2"))
            precondition(over.weekly!.days[0].amount == (used == 71 ? 3.02 : 0))
            precondition(abs(over.weekly!.balance - (used == 71 ? 3.02 : -3.98)) < 0.005)
        }
        for reset in [18.0, 24, 36, 48, 60, almostThreeDays, 96, 168] {
            for left in [0.0, 0.01, 1, 13, 26, 33, 44, 65, 99] {
                for spent in [0.0, 2, 7, 13, 15, 25] {
                    let plan = outlook(reset, used: 100 - left, spent: spent)!
                    let unallocated = spent < 13 ? max(0, plan.balance) : 0
                    let sum = plan.days.reduce(0) { $0 + $1.amount }
                    precondition(abs(sum + unallocated - left) <= 0.00501)
                    precondition(plan.days.allSatisfy { (0...1).contains($0.fraction) && $0.amount >= 0 })
                }
            }
        }
        history.clear()
        for index in 0...7 {
            history.settings.percent = index == 7 ? 10 : 5
            let hour = Double(index * 24)
            let base = Double(index * (index + 1) / 2)
            record(hour, base, reset: 240)
            record(hour + 23.95, base + Double(index + 1), reset: 240)
        }
        let past = DailyHistory(defaults: defaults).budget(at: time(191.95), calendar: calendar)!
        precondition(past.usage.compactMap(\.amount) == [2, 3, 4, 5, 6, 7, 8])
        precondition(past.usage.compactMap(\.openingRemaining) == [99, 97, 94, 90, 85, 79, 72])
        precondition(past.usage.allSatisfy { !$0.partial })
        precondition(past.accessibilityLabel.contains("Used today"))
        precondition(past.usage.map(\.status) == [.under, .under, .under, .met, .over, .over, .under])
        precondition(past.usage[4].plan == 5 && past.usage.last?.plan == 10)
        precondition(DailyUsage(date: day, amount: 4, partial: true, plan: 5).status == .unknown)
        precondition(DailyUsage(date: day, amount: 6, partial: true, plan: 5).status == .over)
        precondition(DailyUsage(date: day, amount: 6, partial: true, plan: 5).overBudgetLabels?.excess == "≥1%")
        precondition(DailyUsage(date: day, amount: 6, partial: false).overBudget == nil)
        precondition(DailyUsage(date: day, amount: 5, partial: false, plan: 5).overBudgetLabels == nil)
        precondition(DailyUsage(date: day, amount: 6, partial: false).status == .unknown)
        history.settings.percent = 13
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let renderer = ImageRenderer(content: DailyBudgetView(budget: past)
                .background(Color(white: 0.11)).environment(\.colorScheme, .dark))
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("seven-days.png"))
        }
        history.clear()
        record(5, 90, reset: 12)
        record(11, 95, reset: 12)
        record(13, 2, reset: 180)
        record(48, 10, reset: 180)
        let gap = read(48)!.usage
        precondition(gap[5].openingRemaining == nil && gap[4].openingRemaining == 100)
        precondition(gap[4].amount == 7 && gap[4].partial)
        precondition(gap[5].amount == nil && gap[6].amount == 0)
        history.clear()
        record(48, 10, reset: 180)
        precondition(read(48)!.usage.dropLast().allSatisfy { $0.amount == nil })
        history.clear()
        for index in 0...32 {
            let hour = Double(index * 24)
            let base = Double(index % 7) * 10
            let reset = Double((index / 7 + 1) * 168)
            record(hour, base, reset: reset)
            record(hour + 23.95, base + 10, reset: reset)
        }
        let now = time(32 * 24 + 23.95)
        let monthHistory = DailyHistory(defaults: defaults)
        let month = monthHistory.monthlyUsage(at: now, calendar: calendar)
        precondition(month.count == 30 && month.first?.date == time(72))
        precondition(month.compactMap(\.amount) == Array(repeating: 10.0, count: 30))
        precondition(monthHistory.budget(at: now, calendar: calendar)?.usage.count == 7)
        monthHistory.settings.enabled = false
        precondition(monthHistory.monthlyUsage(at: now, calendar: calendar).last?.amount == 10)
        let offline = monthHistory.monthlyUsage(at: time(34 * 24), calendar: calendar)
        precondition(offline.suffix(2).allSatisfy { $0.amount == nil } && offline[27].partial)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            var preview = month
            preview[29] = DailyUsage(date: month[29].date, amount: 3, partial: false, plan: 13, split: .init(reset: time(768 + refill), before: 2, after: 1), openingRemaining: 100)
            let panel = MonthlyUsageView(days: preview, tracking: true)
                .padding(20).frame(width: 610).background(Color(white: 0.11)).environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: panel)
            renderer.scale = 1
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("month.png"))
        }
        monthHistory.clear()
        precondition(monthHistory.monthlyUsage(at: now, calendar: calendar).allSatisfy { $0.amount == nil })
        history.clear()
        history.settings.enabled = true
        history.settings.percent = 14
        record(0, 92, reset: 24)
        record(refill, 0, reset: refill + 168)
        let earlyHour = 2 + 19.0 / 60
        record(earlyHour, 2, reset: refill + 168)
        let early = read(earlyHour)!
        precondition(early.remaining == 12 && early.planStatus == .behind)
        precondition(early.guidance == "On track" && early.guidanceStyle.symbol == "checkmark")
        precondition(early.signal.color == "green" && early.planMarker == nil)
        record(2.4, 2.79, reset: refill + 168)
        precondition(read(2.4)!.signal == .starting)
        record(2.5, 2.8, reset: refill + 168)
        precondition(read(2.5)!.signal == .abovePlan && read(2.5)!.planMarker != nil)
        for sample in [early, burst, warning, risk, fast, over] {
            precondition(NSImage(systemSymbolName: sample.guidanceStyle.symbol, accessibilityDescription: nil) != nil)
        }
        history.clear()
        record(0, 92, reset: 24)
        record(refill, 0, reset: refill + 168)
        record(13.25, 1, reset: refill + 168)
        record(14.25, 2, reset: refill + 168)
        let ahead = read(14.25)!
        precondition(ahead.paceAction == .onPace && ahead.pace == 1)
        let global = GlobalBudgetPlan(id: "42", deadline: time(26), budget: ahead)!
        let planned = history.budget(at: time(14.25), calendar: calendar, plan: global)!
        precondition(planned.paceAction == .speedUp && planned.paceAction.title == "↑ Speed up")
        precondition(planned.paceAction.color == .systemRed && planned.accessibilityLabel.contains("Speed up"))
        precondition(planned.pace == ahead.pace && planned.target! > ahead.target!)
        precondition(ahead.availableNow == 6.1 && ahead.statusCaption.string == "12% (+" + budgetPercent(6.1) + ")")
        precondition(planned.signal == .speedUp && planned.guidance == "Speed up")
        precondition(planned.resetForecast == .unused(86.25) && planned.forecastRow?.label == "Unused at reset")
        precondition(early.availableNow == nil && observed.availableNow == nil && over.availableNow == nil)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            for dark in [true, false] {
                NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                    let pair = MenuBarPresentation.usageImage(windows: [
                        UsageWindow(kind: .secondary, usedPercent: 2, resetAt: nil, limitWindowSeconds: 604800)
                    ], showsPercentages: true, showsProgress: true, textSize: .small,
                       subtitle: NSAttributedString(string: "Updated: 14:15", attributes: MenuBarPresentation.captionAttributes()),
                       dimsTitle: false, daily: planned)
                    let image = MenuBarPresentation.notice(title: "Reset in ~12h", subtitle: "27/12 02:00",
                                                           color: .systemRed, beside: pair, textSize: .small)
                    let renderer = ImageRenderer(content: Image(nsImage: image).padding(6)
                        .background(Color(white: dark ? 0.13 : 0.95)).environment(\.colorScheme, dark ? .dark : .light))
                    renderer.scale = 3
                    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: output).appendingPathComponent(dark ? "notice-dark.png" : "notice-light.png"))
                }
            }
        }
        precondition(planned.globalPlan != nil && planned.deadline == time(26))
        precondition(planned.dailySavingsRow == nil)
        precondition(planned.remaining == 98 && planned.allowance == 100 && !planned.adjusted)
        precondition(planned.usage.last?.plan == 14 && planned.preferred == 14)
        precondition(abs(planned.target! - 98 / 11.75) < 1e-8)
        precondition(planned.availableNow == 51.3 && planned.planEndX == 1)
        precondition(GlobalBudgetPlan(id: "42", deadline: time(180), budget: ahead) == nil)
        precondition(GlobalBudgetPlan(id: "42", deadline: time(14), budget: ahead) == nil)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            let panel = DailyBudgetView(budget: planned, openHistory: {})
                .frame(width: 306).background(Color(white: 0.11)).environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: panel)
            renderer.scale = 2
            try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: output).appendingPathComponent("global.png"))
        }
        record(15.25, 80, reset: refill + 168)
        let tooFast = history.budget(at: time(15.25), calendar: calendar, plan: global)!
        precondition(tooFast.signal == .slowDown && tooFast.availableNow == nil)
        precondition(tooFast.paceAction == .slowDown && tooFast.paceAction.title == "↓ Slow down")
        precondition(tooFast.planDelta < 0 && tooFast.depletion! < tooFast.deadline)
        record(23.99, 85, reset: refill + 168)
        record(24, 85, reset: refill + 168)
        record(25, 90, reset: refill + 168)
        let afterMidnight = history.budget(at: time(25), calendar: calendar, plan: global)!
        precondition(afterMidnight.remaining == 10 && afterMidnight.target == 10 && afterMidnight.spent == 90)
        precondition(afterMidnight.usage.last?.amount == 5 && read(25)!.spent == 5)
        record(26, 90, reset: refill + 168)
        precondition(history.budget(at: time(26), calendar: calendar, plan: global)?.globalPlan == nil)

        // Saving earlier and spending too quickly now can happen at the same time.
        history.clear()
        record(0.5, 0, reset: 168.5)
        let start = read(0.5)!
        let resetPlan = GlobalBudgetPlan(id: "pace", deadline: time(26), budget: start)!
        let measuring = history.budget(at: time(0.5), calendar: calendar, plan: resetPlan)!
        precondition(measuring.resetForecast == .measuring && measuring.paceAction == .waiting)
        precondition(measuring.forecastRow == nil && measuring.signal == .measuring)
        record(6, 2, reset: 168.5)
        record(13, 4, reset: 168.5)
        record(15.8, 15.97, reset: 168.5)
        record(16.8, 25, reset: 168.5)
        let saved = history.budget(at: time(16.8), calendar: calendar, plan: resetPlan)!
        precondition(saved.availableNow == 38.9 && saved.statusCaption.string == "75%")
        precondition(saved.planStatus == .ahead && saved.signal == .slowDown && saved.planMarker == nil)
        precondition(saved.paceAction.title == "↓ Slow down" && saved.guidance == "Slow down")
        precondition(saved.resetForecast == .runsOut(saved.depletion!) && saved.depletion! < time(26))
        precondition(saved.forecastRow?.label == "Runs out at this pace" && saved.savingsSummary?.contains("Includes") == true)
        precondition(abs(saved.originalPace! - 100 / 25.5) < 1e-8 && abs(saved.target! - 75 / 9.2) < 1e-8)
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            for dark in [true, false] {
                NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                    let panel = DailyBudgetView(budget: saved, openHistory: {})
                        .frame(width: 306).background(Color(white: dark ? 0.11 : 0.98))
                        .environment(\.colorScheme, dark ? .dark : .light)
                    let renderer = ImageRenderer(content: panel)
                    renderer.scale = 2
                    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: output).appendingPathComponent("saved-\(dark).png"))
                }
            }
        }
        record(17.8, 25 + saved.target!, reset: 168.5)
        let matched = history.budget(at: time(17.8), calendar: calendar, plan: resetPlan)!
        precondition(matched.resetForecast == .onTarget && matched.paceAction == .onPace && matched.signal == .onTrack)
        precondition(matched.availableNow! < saved.availableNow! && matched.guidance == "On target")
        record(18.8, 100, reset: 168.5)
        let empty = history.budget(at: time(18.8), calendar: calendar, plan: resetPlan)!
        precondition(empty.resetForecast == .exhausted && empty.advice == "0%" && empty.forecastRow == nil)
        precondition(empty.pausedBalance == nil)
        precondition(empty.paceAction.title == "Used up")
        precondition(measuring.paceAction.title == "Measuring" && measuring.paceRates.string.hasPrefix("… / "))
        precondition(matched.paceAction.title == "✓ On target")
        for sample in [planned, saved, matched, measuring, empty, partial] {
            let rates = sample.paceRates
            let current = sample.pace.map(paceNumber) ?? "…"
            precondition(rates.string == current + " / " + sample.targetCaption)
            let size = sample.paceImage(height: 21).size
            precondition(size.width == max(59, ceil(rates.size().width)) && size.height == 21)
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                    let expected = sample.paceAction.color.usingColorSpace(.sRGB)!
                    let neutral = NSColor.labelColor.usingColorSpace(.sRGB)!
                    precondition(expected != neutral)
                    for index in 0..<rates.length {
                        let color = rates.attribute(.foregroundColor, at: index, effectiveRange: nil) as! NSColor
                        precondition(color.usingColorSpace(.sRGB)! == (index < current.utf16.count ? expected : neutral))
                    }
                }
            }
        }

        for speed in [2.0, saved.target!] {
            history.clear()
            record(0.5, 0, reset: 168.5)
            record(15.8, 25 - speed, reset: 168.5)
            record(16.8, 25, reset: 168.5)
            let samePool = history.budget(at: time(16.8), calendar: calendar, plan: resetPlan)!
            precondition(samePool.remaining == saved.remaining && samePool.savingsSummary == saved.savingsSummary)
            precondition(samePool.target == saved.target && samePool.forecastRow?.label == "Unused at reset")
            if speed == 2 {
                precondition(samePool.paceAction == .speedUp && samePool.guidance == "Speed up")
                precondition(samePool.forecastRow?.value == "≈ " + budgetPercent(56.6))
            } else {
                precondition(samePool.resetForecast == .onTarget && samePool.paceAction == .onPace)
            }
        }

        // Measure a full status item with a countdown, reserve and pace arrow.
        history.clear()
        let sampleHour = 14.8875
        record(0.502, 0, reset: 168.502)
        record(sampleHour - 5 / 5.07, 5, reset: 168.502)
        record(sampleHour, 10, reset: 168.502)
        let active = GlobalBudgetPlan(id: "compact", deadline: time(26), budget: read(sampleHour)!)!
        let sample = history.budget(at: time(sampleHour), calendar: calendar, plan: active)!
        func resetBar(_ kind: UsageWindowKind, percentages: Bool = true) -> NSImage {
            MenuBarPresentation.usageImage(
                windows: [UsageWindow(kind: kind, usedPercent: 10, resetAt: nil,
                                      limitWindowSeconds: kind == .secondary ? 604800 : 18000)],
                showsPercentages: percentages, showsProgress: true, textSize: .small,
                subtitle: NSAttributedString(string: "Updated: 14:52", attributes: MenuBarPresentation.captionAttributes()),
                dimsTitle: false, daily: sample)
        }
        let bar = resetBar(.secondary)
        let meterWidth = sample.statusWidth + MenuBarPresentation.sectionGap(for: 2)
        precondition(resetBar(.primary).size.width == bar.size.width + meterWidth)
        precondition(resetBar(.secondary, percentages: false).size.width >= bar.size.width + meterWidth)
        let fullBar = MenuBarPresentation.notice(title: "Reset in ~11h", subtitle: "28/12, 02:00",
                                                 color: .systemRed, beside: bar, textSize: .small)
        let length = MenuBarPresentation.itemLength(for: fullBar)
        precondition(sample.paceAction == .speedUp && sample.availableNow == 46.4)
        precondition(length <= 205 && fullBar.size.height == bar.size.height,
                     "Keep the full status item compact at small text size: \(length)")
        print("Status item with countdown and pace: \(length) × \(fullBar.size.height) pt")
        if let output = ProcessInfo.processInfo.environment["DAILY_RENDER_DIR"] {
            for dark in [false, true] {
                NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                    let renderer = ImageRenderer(content: Image(nsImage: fullBar)
                        .frame(width: length, height: 24)
                        .background(Color(white: dark ? 0.13 : 0.76))
                        .environment(\.colorScheme, dark ? .dark : .light))
                    renderer.scale = 2
                    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                        .write(to: URL(fileURLWithPath: output).appendingPathComponent("full-\(dark).png"))
                }
            }
        }
        print("Passed weekly outlook and daily budget checks")
    }
}
