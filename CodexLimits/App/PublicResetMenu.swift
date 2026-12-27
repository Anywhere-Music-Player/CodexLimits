import AppKit
import Combine

@MainActor
final class PublicResetMenu: NSObject, ObservableObject, NSMenuDelegate {
    private static let visibilityKey = "menu_bar_shows_upcoming_reset"
    // A schedule can disappear during a failed refresh and return in the same launch.
    private var skippedAnnouncements = Set<String>()
    private var sessionPlan: GlobalBudgetPlan?
    private let dailyBudget: () -> DailyBudget?
    @Published private(set) var plan: GlobalBudgetPlan?
    private let defaults: UserDefaults?
    @Published var showsUpcomingReset: Bool {
        didSet {
            defaults?.set(showsUpcomingReset, forKey: Self.visibilityKey)
            updateCountdown(resets.upcoming)
        }
    }
    private let resets: PublicResets
    @Published private(set) var countdown: PublicResetCountdown?
    private let historyMenu = NSMenu()
    let historyItem = NSMenuItem(title: String(localized: "Global resets"), action: nil, keyEquivalent: "")
    private var cancellables = Set<AnyCancellable>()
    private var tick: AnyCancellable?

    init(resets: PublicResets, defaults: UserDefaults?, dailyBudget: @escaping () -> DailyBudget? = { nil }) {
        self.dailyBudget = dailyBudget
        self.defaults = defaults
        self.showsUpcomingReset = defaults?.object(forKey: Self.visibilityKey) as? Bool ?? true
        self.resets = resets
        super.init()
        // Discard the plan persisted by earlier versions, including its opening balance.
        defaults?.removeObject(forKey: "global_budget_plan_v1")
        historyItem.setMenuSymbol("globe")
        historyItem.submenu = historyMenu
        historyMenu.delegate = self

        resets.$upcoming
            .removeDuplicates()
            .sink { [weak self] event in
                self?.updateCountdown(event)
            }.store(in: &cancellables)
        resets.$history.sink { [weak self] history in
            self?.populateHistory(history)
        }.store(in: &cancellables)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                updateCountdown(resets.upcoming)
            }.store(in: &cancellables)
        for name in [NSNotification.Name.NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification,
                     NSNotification.Name.NSSystemClockDidChange] {
            NotificationCenter.default.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    updateCountdown(resets.upcoming)
                }.store(in: &cancellables)
        }
    }

    // Record only public schedule metadata and the last status item presentation.
    func recordPresentation(visible: Bool, defaults: UserDefaults = .standard) {
        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        var report: [String: Any] = [
            "pid": ProcessInfo.processInfo.processIdentifier,
            "renderedAt": iso.string(from: Date()),
            "decision": resets.decision, "enabled": showsUpcomingReset,
            "visible": visible && countdown != nil
        ]
        report["checkedAt"] = resets.checkedAt.map(iso.string)
        report["scheduledFor"] = resets.received?.scheduledFor.map(iso.string)
        report["announcement"] = resets.received?.postURL?.absoluteString
        report["title"] = countdown?.title
        report["subtitle"] = countdown?.subtitle
        defaults.set(report, forKey: "lastResetPresentation_v1")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        resets.loadHistory()
        populateHistory(resets.history)
    }

    func resetPlanSession() {
        skippedAnnouncements.removeAll()
        sessionPlan = nil
        if plan != nil { plan = nil }
    }

    private func eligiblePlan() -> GlobalBudgetPlan? {
        guard let event = countdown?.event, let deadline = event.scheduledFor,
              deadline > Date(), let budget = dailyBudget(),
              let candidate = GlobalBudgetPlan(id: event.id, deadline: deadline, budget: budget) else { return nil }
        // Keep the original time axis when a refresh crosses midnight.
        if let sessionPlan, sessionPlan.id == event.id, sessionPlan.deadline == deadline {
            return sessionPlan
        }
        return candidate
    }

    func budgetDidChange() {
        guard countdown != nil else { return }
        let previous = plan
        updatePlan()
        if previous != plan { populateHistory(resets.history) }
    }

    private func updatePlan() {
        let candidate = eligiblePlan()
        if let candidate { sessionPlan = candidate }
        let selected = candidate.flatMap { skippedAnnouncements.contains($0.id) ? nil : $0 }
        if selected != plan { plan = selected }
    }

    @objc private func togglePlan() {
        guard let event = countdown?.event, event == resets.upcoming else { return }
        if plan != nil {
            skippedAnnouncements.insert(event.id)
        } else {
            skippedAnnouncements.remove(event.id)
        }
        updatePlan()
        populateHistory(resets.history)
    }

    private func updateCountdown(_ event: PublicReset?) {
        tick = nil
        if resets.decision == "refilled" { sessionPlan = nil }
        countdown = showsUpcomingReset ? event.flatMap { PublicResetCountdown(event: $0, now: Date()) } : nil
        updatePlan()
        populateHistory(resets.history)
        guard let event, let next = countdown?.nextChange else { return }
        // Wake only when the displayed duration changes.
        tick = Just(event)
            .delay(for: .seconds(max(0.05, next.timeIntervalSinceNow)), scheduler: DispatchQueue.main)
            .sink { [weak self] event in self?.updateCountdown(event) }
    }

    private func populateHistory(_ history: PublicResets.History) {
        historyMenu.removeAllItems()
        if let countdown, let url = countdown.event.postURL {
            historyMenu.addItem(link(countdown.detail, url, symbol: "clock.badge.checkmark"))
            if countdown.event.scheduledFor != nil {
                let toggle = NSMenuItem(title: String(localized: "Plan until this reset"), action: nil, keyEquivalent: "")
                if plan != nil || eligiblePlan() != nil {
                    toggle.target = self
                    toggle.action = #selector(togglePlan)
                }
                toggle.setMenuSymbol("scope")
                toggle.state = plan == nil ? .off : .on
                toggle.toolTip = String(localized: "Plan to use the remaining weekly limit by the announced time. The reset may change.")
                historyMenu.addItem(toggle)
            }
            historyMenu.addItem(.separator())
        }
        switch history {
        case .idle, .loading:
            historyMenu.addItem(detail(String(localized: "Loading resets…"), symbol: "hourglass"))
        case .failed:
            historyMenu.addItem(detail(String(localized: "Refresh failed"), symbol: "exclamationmark.triangle"))
        case .ready(let events):
            historyMenu.addItem(detail(events.isEmpty
                ? String(localized: "No recent global resets")
                : String(localized: "Public report times")))
            for event in events {
                let title = event.announcedAt.formatted(date: .abbreviated, time: .shortened)
                let item = event.postURL.map { link(title, $0, symbol: "calendar") } ?? detail(title, symbol: "calendar")
                historyMenu.addItem(item)
            }
        }
        addCredit(to: historyMenu)
    }

    private func addCredit(to menu: NSMenu) {
        menu.addItem(.separator())
        menu.addItem(link(String(localized: "Data from Codex Resets"), PublicResetAPI.website))
    }

    private func detail(_ title: String, symbol: String = "clock.arrow.circlepath") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.setMenuSymbol(symbol)
        item.isEnabled = false
        return item
    }

    private func link(_ title: String, _ url: URL, symbol: String = "arrow.up.right.square") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(openLink), keyEquivalent: "")
        item.representedObject = url
        item.target = self
        item.setMenuSymbol(symbol)
        item.toolTip = url.absoluteString
        return item
    }

    @objc private func openLink(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL { NSWorkspace.shared.open(url) }
    }
}

struct PublicResetCountdown {
    let event: PublicReset
    let title: String
    let subtitle: String
    let detail: String
    let nextChange: Date?

    // Round long waits to the nearest hour. In the last two hours round up
    // so the label never reaches zero before the announced time.
    static func timing(remaining: TimeInterval) -> (minutes: Int, nextRemaining: TimeInterval) {
        let minutes = remaining / 60
        if minutes > 120 {
            let hours = Int(ceil(minutes / 60 - 0.5))
            let nextMinutes = hours == 2 ? 105 : hours * 60 - 30
            return (hours * 60, Double(nextMinutes) * 60)
        }
        let step = minutes > 60 ? 15 : minutes > 10 ? 5 : 1
        let rounded = Int(ceil(minutes / Double(step))) * step
        return (rounded, Double(rounded - step) * 60)
    }

    init?(event: PublicReset, now: Date, locale: Locale = .autoupdatingCurrent,
          timeZone: TimeZone = .autoupdatingCurrent) {
        self.event = event
        let label = String(localized: "reset.countdown", defaultValue: "Reset")
        guard let target = event.scheduledFor else {
            title = label
            subtitle = String(localized: "Time unknown")
            detail = "\(label) · \(subtitle)"
            nextChange = nil
            return
        }
        let remaining = target.timeIntervalSince(now)
        guard remaining > 0, target > event.announcedAt else { return nil }
        let timing = Self.timing(remaining: remaining)
        nextChange = target.addingTimeInterval(-timing.nextRemaining)

        let duration = DateComponentsFormatter()
        var calendar = Calendar.autoupdatingCurrent
        calendar.locale = locale
        duration.calendar = calendar
        duration.allowedUnits = [.hour, .minute]
        duration.unitsStyle = .abbreviated
        duration.zeroFormattingBehavior = .dropAll
        let prefix = remaining > 600 ? "~" : ""
        let timeLeft = duration.string(from: Double(timing.minutes) * 60).map { prefix + $0 } ?? ""
        title = timeLeft.isEmpty ? label : String(format: String(localized: "Reset in %@"), timeLeft)

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("ddMMjmm")
        let local = formatter.string(from: target)
        subtitle = event.isDeadline ? local : "≈ \(local)"
        let schedule = event.isDeadline ? String(format: String(localized: "By %@"), local) : subtitle
        detail = "\(String(localized: "Scheduled reset")) · \(schedule) · \(timeLeft)"
    }

    func image(beside usage: NSImage?, textSize: MenuBarTextSize, displayScale: CGFloat = 2) -> NSImage {
        MenuBarPresentation.notice(title: title, subtitle: subtitle, color: .systemRed,
                                   beside: usage, textSize: textSize, displayScale: displayScale)
    }
}
