import AppKit
import Combine

struct ResetExpiry: Equatable {
    static let warningInterval: TimeInterval = 24 * 3600
    let title: String
    let subtitle: String
    let detail: String
    let nextChange: Date

    init?(expiresAt: Date, now: Date, locale: Locale = .autoupdatingCurrent,
          timeZone: TimeZone = .autoupdatingCurrent) {
        let remaining = expiresAt.timeIntervalSince(now)
        guard remaining > 0, remaining <= Self.warningInterval else { return nil }

        // Round to the nearest hour, then count down in minutes for the final hour.
        let hours = remaining > 3600
        let amount = hours ? ceil(remaining / 3600 - 0.5) : ceil(remaining / 60)
        let nextRemaining = hours ? max(3600, (amount - 0.5) * 3600) : (amount - 1) * 60
        nextChange = expiresAt.addingTimeInterval(-nextRemaining)

        let duration = DateComponentsFormatter()
        var calendar = Calendar.autoupdatingCurrent
        calendar.locale = locale
        duration.calendar = calendar
        duration.allowedUnits = hours ? .hour : .minute
        duration.unitsStyle = .abbreviated
        let prefix = hours ? "~" : (remaining < 60 ? "<" : "")
        let timeLeft = duration.string(from: amount * (hours ? 3600 : 60)) ?? amount.formatted(.number.locale(locale))
        title = String(format: String(localized: "Reset expires in %@"), prefix + timeLeft)

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("ddMMjmm")
        subtitle = formatter.string(from: expiresAt)
        detail = "\(title) · \(ResetExpiration.text(for: expiresAt, locale: locale, timeZone: timeZone))"
    }
}

@MainActor
final class ResetExpiryReminder: ObservableObject {
    private static let visibilityKey = "menu_bar_shows_expiring_resets"
    private let defaults: UserDefaults?
    private let now: () -> Date
    private var credits: UsageResetCredits?
    private var observers = Set<AnyCancellable>()
    private var tick: AnyCancellable?

    @Published private(set) var warning: ResetExpiry?
    @Published var isEnabled: Bool {
        didSet {
            defaults?.set(isEnabled, forKey: Self.visibilityKey)
            recalculate()
        }
    }

    init(defaults: UserDefaults?, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        isEnabled = defaults?.object(forKey: Self.visibilityKey) as? Bool ?? true
        let changes = [NSNotification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange,
                       NSLocale.currentLocaleDidChangeNotification].map {
            NotificationCenter.default.publisher(for: $0)
        }
        let wake = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
        Publishers.MergeMany(changes + [wake])
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recalculate() }
            .store(in: &observers)
    }

    func update(_ credits: UsageResetCredits?, status: UsageStatus) {
        self.credits = status == .signedOut ? nil : credits
        recalculate()
    }

    private func recalculate() {
        tick = nil
        let date = now()
        guard isEnabled, let credits, credits.availableCount(at: date) > 0,
              let expiry = credits.availableCredits(at: date).first?.expiresAt else {
            if warning != nil { warning = nil }
            return
        }
        let current = ResetExpiry(expiresAt: expiry, now: date)
        if current != warning { warning = current }
        // A credit outside the warning window needs just one wake-up at the 24-hour mark.
        let next = current?.nextChange ?? expiry.addingTimeInterval(-ResetExpiry.warningInterval)
        tick = Just(())
            .delay(for: .seconds(max(0.05, next.timeIntervalSince(date))), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.recalculate() }
    }
}
