import AppKit
import Combine

@MainActor
final class PublicResetMenu: NSObject, ObservableObject, NSMenuDelegate {
    private static let visibilityKey = "menu_bar_shows_upcoming_reset"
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

    init(resets: PublicResets, defaults: UserDefaults? = AppGroupDefaults.shared) {
        self.defaults = defaults
        self.showsUpcomingReset = defaults?.object(forKey: Self.visibilityKey) as? Bool ?? true
        self.resets = resets
        super.init()
        historyItem.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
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

    func menuNeedsUpdate(_ menu: NSMenu) {
        resets.loadHistory()
    }

    private func updateCountdown(_ event: PublicReset?) {
        tick = nil
        countdown = showsUpcomingReset ? event.flatMap { PublicResetCountdown(event: $0, now: Date()) } : nil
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
            historyMenu.addItem(link(countdown.detail, url))
            historyMenu.addItem(.separator())
        }
        switch history {
        case .idle, .loading:
            historyMenu.addItem(detail(String(localized: "Loading resets…")))
        case .failed:
            historyMenu.addItem(detail(String(localized: "Refresh failed")))
        case .ready(let events):
            historyMenu.addItem(detail(events.isEmpty
                ? String(localized: "No recent global resets")
                : String(localized: "Public report times")))
            for event in events {
                let title = event.announcedAt.formatted(date: .abbreviated, time: .shortened)
                let item = event.postURL.map { link(title, $0) } ?? detail(title)
                historyMenu.addItem(item)
            }
        }
        addCredit(to: historyMenu)
    }

    private func addCredit(to menu: NSMenu) {
        menu.addItem(.separator())
        menu.addItem(link(String(localized: "Data from Codex Resets"), PublicResetAPI.website))
    }

    private func detail(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func link(_ title: String, _ url: URL) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(openLink), keyEquivalent: "")
        item.representedObject = url
        item.target = self
        item.image = NSImage(systemSymbolName: "arrow.up.right", accessibilityDescription: nil)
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

    // Render into the existing status item so macOS cannot separate the two blocks.
    func image(beside usage: NSImage?, textSize: MenuBarTextSize) -> NSImage {
        let headline = NSAttributedString(string: title, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: CGFloat(textSize.pointSize), weight: .semibold),
            .foregroundColor: NSColor.systemRed
        ])
        let date = NSAttributedString(string: subtitle, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium),
            .foregroundColor: NSColor.labelColor
        ])
        // Use the space between the rows to enlarge the date without moving the usage block.
        let reset = MenuBarPresentation.statusImage(title: headline, subtitle: date, dimsTitle: false,
                                                     titleOffset: 10)
        guard let usage else { return reset }
        let gap: CGFloat = 10
        let size = NSSize(width: reset.size.width + gap + usage.size.width,
                          height: max(reset.size.height, usage.size.height))
        return NSImage(size: size, flipped: false) { _ in
            reset.draw(at: NSPoint(x: 0, y: floor((size.height - reset.size.height) / 2)),
                       from: .zero, operation: .sourceOver, fraction: 1)
            usage.draw(at: NSPoint(x: reset.size.width + gap, y: floor((size.height - usage.size.height) / 2)),
                       from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }
}
