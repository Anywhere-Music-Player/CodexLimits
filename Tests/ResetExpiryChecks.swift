import AppKit

@MainActor
enum ResetExpiryChecks {
    static func run(upcoming: PublicResetCountdown) throws {
        var count = 0
        func check(_ condition: Bool, _ description: String) {
            precondition(condition, description)
            count += 1
        }
        let now = try Date.ISO8601FormatStyle().parse("2026-12-19T13:20:00Z")
        let start = now.timeIntervalSince1970
        let snapshot = try CodexAppServerUsage.decode([
            "rateLimits": [:],
            "rateLimitResetCredits": ["availableCount": 4, "credits": [
                ["id": "used", "resetType": "codexRateLimits", "status": "redeemed", "expiresAt": start + 10],
                ["id": "other", "resetType": "unknown", "status": "available", "expiresAt": start + 30],
                ["id": "later", "resetType": "codexRateLimits", "status": "available", "expiresAt": start + 90000],
                ["id": "second", "resetType": "codexRateLimits", "status": "available", "expiresAt": start + 43200],
                ["id": "first", "resetType": "codexRateLimits", "status": "available", "expiresAt": start + 21600],
                ["id": "undated", "resetType": "codexRateLimits", "status": "available"]
            ]]
        ], fetchedAt: now)
        let credits = snapshot.resetCredits!
        let expiry = now.addingTimeInterval(21600)
        let local = TimeZone(identifier: "Europe/Kyiv")!
        func preview(_ seconds: Double) -> ResetExpiry? {
            ResetExpiry(expiresAt: expiry, now: expiry.addingTimeInterval(-seconds),
                        locale: Locale(identifier: "en_GB"), timeZone: local)
        }
        check(preview(86401) == nil && preview(86400) != nil, "Start exactly 24 hours before expiry")
        check(preview(21600)!.subtitle.contains("21:20"), "Show the local expiration clock")
        check(preview(21600)!.title.contains("~6") && preview(18000)!.title.contains("~5"),
              "The displayed hour must decrease")
        check(preview(18000)!.nextChange.timeIntervalSince(preview(21600)!.nextChange) == 3600,
              "Hourly changes must be anchored to the credit")
        check(preview(3600)!.title.contains("60") && preview(3599)!.nextChange == expiry.addingTimeInterval(-3540),
              "Use minutes in the final hour")
        check(preview(12)!.title.contains("<1") && preview(12)!.nextChange == expiry &&
              preview(0) == nil && preview(-1) == nil, "Never show zero or an expired credit")
        var remaining: Double = 86400
        while let step = preview(remaining) {
            let next = expiry.timeIntervalSince(step.nextChange)
            precondition(next >= 0 && next < remaining && remaining - next <= 3600)
            remaining = next
        }
        check(remaining == 0, "A full day must reach expiry without gaps or a timer loop")

        let suite = "ExpiryChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var clock = now
        let model = ResetExpiryReminder(defaults: defaults, now: { clock })
        check(model.isEnabled && model.warning == nil, "Enable by default without inventing credits")
        for unavailable in [nil, UsageResetCredits(availableCount: 5, credits: nil),
                            UsageResetCredits(availableCount: 0, credits: credits.credits),
                            UsageResetCredits(availableCount: 1, credits: [.init(id: "undated", expiresAt: nil)])] {
            model.update(unavailable, status: .ready)
            check(model.warning == nil, "A warning needs both an available credit and an expiration")
        }
        model.update(credits, status: .signedOut)
        check(model.warning == nil, "Never expose a signed-out account")
        model.update(credits, status: .ready)
        check(model.warning == ResetExpiry(expiresAt: expiry, now: clock), "Pick the nearest eligible credit")
        let items = MenuBarPresentation.resetCreditsSection(resetCredits: credits, usageStatus: .ready, date: clock)
        let hourglass = NSImage(systemSymbolName: "hourglass", accessibilityDescription: nil)!.tiffRepresentation!
        check(items.filter { !$0.isSeparatorItem }.allSatisfy { $0.image != nil }, "All credit rows have symbols")
        check(items.dropFirst().filter { $0.image?.tiffRepresentation == hourglass }.count == 2, "Mark both expiring credits, once each")
        let plain = MenuBarPresentation.resetCreditsSection(resetCredits: credits, usageStatus: .ready,
                                                           date: clock, showExpiryWarnings: false)
        check(plain.count == items.count && plain.dropFirst().allSatisfy { $0.image?.tiffRepresentation != hourglass },
              "The opt-out keeps ordinary expiration dates")
        let both = MenuBarPresentation.withResetNotices(beside: nil, upcoming: upcoming,
                                                       expiring: model.warning, textSize: .large)!
        let personal = MenuBarPresentation.withResetNotices(beside: nil, upcoming: nil,
                                                           expiring: model.warning, textSize: .large)!
        let global = upcoming.image(beside: nil, textSize: .large)
        let gap = MenuBarPresentation.sectionGap(for: 2)
        check(both.size.width == personal.size.width + gap + global.size.width, "Keep both notices in icon mode")
        let usage = NSImage(size: NSSize(width: 100, height: 26))
        let complete = MenuBarPresentation.withResetNotices(beside: usage, upcoming: upcoming,
                                                           expiring: model.warning, textSize: .large)!
        check(complete.size.width == both.size.width + gap + usage.size.width &&
              complete.size.height == max(both.size.height, usage.size.height), "Retain the full usage block")
        check(MenuBarPresentation.withResetNotices(beside: usage, upcoming: nil, expiring: nil,
                                                   textSize: .large) === usage, "No layout change without a warning")
        model.isEnabled = false
        check(model.warning == nil && !ResetExpiryReminder(defaults: defaults).isEnabled, "Persist the opt-out")
        model.isEnabled = true
        check(model.warning != nil, "Re-enable without waiting for a fetch")
        let second = now.addingTimeInterval(43200)
        let used = UsageResetCredits(availableCount: 3, credits: credits.credits?.filter { $0.id != "first" })
        model.update(used, status: .ready)
        check(model.warning == ResetExpiry(expiresAt: second, now: clock), "Redemption advances the reminder")
        clock = expiry
        model.update(credits, status: .ready)
        check(model.warning == ResetExpiry(expiresAt: second, now: clock), "Expiration advances the reminder")
        model.update(nil, status: .ready)
        check(model.warning == nil, "Clear the previous account when a snapshot is removed")

        let live = ResetExpiryReminder(defaults: nil)
        func waitFor(_ condition: () -> Bool) {
            let end = Date().addingTimeInterval(3)
            while !condition(), Date() < end {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            check(condition(), "The reminder must transition without a snapshot refresh")
        }
        func schedule(_ seconds: Double) {
            live.update(.init(availableCount: 1, credits: [
                .init(id: "timer", expiresAt: Date().addingTimeInterval(seconds))
            ]), status: .ready)
        }
        schedule(86400.4)
        check(live.warning == nil, "Wait outside the 24-hour window")
        waitFor { live.warning != nil }
        schedule(0.4)
        check(live.warning != nil, "Show the final minute")
        waitFor { live.warning == nil }
        print("Passed \(count) reset expiry checks")
    }
}
