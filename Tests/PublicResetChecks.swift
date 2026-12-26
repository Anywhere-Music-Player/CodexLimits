import AppKit
import Combine

@MainActor
enum PublicResetChecks {
    static func run() throws -> PublicResetCountdown {
        var checks = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            checks += 1
        }
        func waitFor(_ condition: () -> Bool) {
            let end = Date().addingTimeInterval(2)
            while !condition(), Date() < end {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            precondition(condition(), "Public reset task did not finish")
        }

        let now = Date()
        let posted = now.addingTimeInterval(-3600).ISO8601Format()
        let generated = now.ISO8601Format()
        let future = now.addingTimeInterval(3600).ISO8601Format()
        func post(_ id: String, type: String = "regular", timing: String = "") -> String {
            """
            {"id":"\(id)","reset_type":"\(type)","announced_at":"\(posted)","text":"Reset by 4pm PST",
            "source":{"type":"x_post","author":"thsottiaux","url":"https://x.com/thsottiaux/status/\(id)"}\(timing)}
            """
        }
        func scheduled(_ time: String) -> String {
            post("42", timing: ",\"status\":\"scheduled\",\"scheduled_for\":\(time)")
        }
        let alert = scheduled("\"\(future)\"")
        func status(_ event: String, latest: String = "41", at: String? = nil) -> Data {
            Data("""
            {"data":{"scheduled_reset":\(event),"latest_reset":\(post(latest)),"active_watch":\(alert)},
            "meta":{"generated_at":"\(at ?? generated)"}}
            """.utf8)
        }
        func history(_ id: String) -> Data {
            Data("""
            {"data":[\(post(id)),\(post("40", type: "banked")),\(post("39")),\(post("39")),
            \(post("38")),\(post("37"))],"meta":{"generated_at":"\(generated)"}}
            """.utf8)
        }
        func upcoming(_ data: Data) throws -> PublicReset? {
            try PublicResetAPI.status(data, now: now).upcoming(at: now)
        }

        for endpoint in [PublicResetAPI.Endpoint.status, .history] {
            let request = endpoint.request
            check(request.url?.host == "codex-resets.com" && request.httpMethod == "GET" &&
                  request.httpBody == nil && request.allHTTPHeaderFields?.keys.count == 2 &&
                  request.value(forHTTPHeaderField: "Authorization") == nil &&
                  request.value(forHTTPHeaderField: "ChatGPT-Account-Id") == nil, "Only public data may be requested")
        }
        check(PublicResetAPI.Endpoint.history.request.url?.query == "limit=10&order=desc", "Bound history reads")
        let active = try upcoming(status(alert))
        check(active?.id == "42" && active?.isDeadline == true, "Recognize an explicit deadline")
        check(try upcoming(status("null")) == nil, "Never use latest_reset or active_watch as a schedule")
        check(try upcoming(status(alert, latest: "42")) == active, "One post can also schedule a future reset")
        check(try upcoming(status(scheduled("null"), latest: "42")) == nil, "Do not repeat an undated completed post")
        check(try upcoming(status(scheduled("\"\(posted)\""), latest: "42")) == nil, "Do not repeat an elapsed deadline")
        check(try upcoming(status(scheduled("\"\(posted)\""))) == nil, "Hide overdue announcements")
        check(try upcoming(status(scheduled("\"\(generated)\""))) == nil, "Hide at the exact deadline")
        let approximate = try upcoming(status(alert.replacingOccurrences(of: "by 4pm", with: "around 4pm")))!
        check(PublicResetCountdown(event: approximate, now: now)!.subtitle.hasPrefix("≈"), "Do not present estimates as deadlines")
        check((try? PublicResetAPI.history(history("41"), latestID: "42", now: now)) == nil,
              "Do not cache a lagging history page as current")
        for (before, after) in [("regular", "banked"), ("scheduled\"", "cancelled\""),
                                ("thsottiaux", "another"), ("https://x.com", "https://other.example")] {
            check(try upcoming(status(alert.replacingOccurrences(of: before, with: after))) == nil,
                  "Reject invalid schedule field \(after)")
        }
        check((try? upcoming(status(alert, at: posted))) == nil, "Reject stale status")
        check((try? upcoming(status(scheduled("\"bad time\"")))) == nil, "Reject invalid dates")
        let unknown = try upcoming(status(scheduled("null")))!
        let undated = PublicResetCountdown(event: unknown, now: now)!
        check(undated.subtitle == String(localized: "Time unknown") &&
              undated.title == String(localized: "reset.countdown", defaultValue: "Reset") &&
              undated.nextChange == nil, "An undated reset must not invent a countdown")

        let reference = try Date.ISO8601FormatStyle().parse("2026-12-19T12:00:00Z")
        let event = try PublicResetAPI.status(Data("""
        {"data":{"scheduled_reset":{"id":"42","status":"scheduled","reset_type":"regular",
        "announced_at":"2026-12-19T05:41:43.000Z","scheduled_for":"2026-12-20T00:00:00.000Z",
        "text":"Reset landing tomorrow by 4pm PST.","source":{"type":"x_post","author":"thsottiaux",
        "url":"https://x.com/thsottiaux/status/42"}}},"meta":{"generated_at":"2026-12-19T12:00:00Z"}}
        """.utf8), now: reference).upcoming(at: reference)!
        let kyiv = PublicResetCountdown(event: event, now: reference, locale: Locale(identifier: "uk_UA"),
                                        timeZone: TimeZone(identifier: "Europe/Kyiv")!)!
        let pacific = PublicResetCountdown(event: event, now: reference, locale: Locale(identifier: "en_GB"),
                                           timeZone: TimeZone(identifier: "America/Los_Angeles")!)!
        check(kyiv.subtitle.contains("20.12") && kyiv.subtitle.contains("02:00"), "Kyiv must show the next day")
        check(pacific.subtitle.contains("19/12") && pacific.subtitle.contains("16:00"), "Pacific must show Dec 19")
        let target = event.scheduledFor!
        let pattern = String(localized: "Reset in %@")
        let expected = pattern.components(separatedBy: "%@")
        check(expected.count == 2 && pacific.title.hasPrefix(expected[0]) && pacific.title.hasSuffix(expected[1]),
              "Use the localized countdown phrase around the duration")
        let lastMinute = PublicResetCountdown(event: event, now: target.addingTimeInterval(-29))!
        check(lastMinute.title.contains("1") && lastMinute.nextChange == target &&
              PublicResetCountdown(event: event, now: target) == nil, "Show the final minute, then hide")
        check(kyiv.nextChange == reference.addingTimeInterval(1800) &&
              kyiv.title.contains("~12") && !lastMinute.title.contains("~"), "Mark only coarse times as estimates")
        for (minutes, shown, next) in [(638, 660, 630), (204, 180, 150), (150, 120, 105),
                                      (120, 120, 105), (105, 105, 90), (85, 90, 75), (61, 75, 60),
                                      (60, 60, 55), (42, 45, 40), (11, 15, 10), (10, 10, 9), (8, 8, 7)] {
            let seconds = Double(minutes * 60)
            let timing = PublicResetCountdown.timing(remaining: seconds)
            let display = PublicResetCountdown(event: event, now: target.addingTimeInterval(-seconds))!
            check(timing.minutes == shown && display.nextChange == target.addingTimeInterval(-Double(next * 60)),
                  "Wrong display or update boundary for \(minutes) minutes")
            check(display.title.contains("~") == (minutes > 10) && display.subtitle == lastMinute.subtitle,
                  "Keep the date exact at every countdown precision")
        }
        var seconds: Double = 12 * 3600
        var changes = 0
        while seconds > 0 {
            let step = PublicResetCountdown.timing(remaining: seconds)
            precondition(step.nextRemaining < seconds && step.nextRemaining >= 0 && step.minutes > 0)
            seconds = step.nextRemaining
            changes += 1
        }
        check(changes == 34, "A twelve-hour window should need 34 scheduled ticks including expiry")
        check(!kyiv.subtitle.contains("By") && !kyiv.detail.contains("@"), "Do not display the author or prefix the date")

        let suite = "PublicResetChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var response = status(alert)
        var page = history("41")
        var statusReads = 0
        var historyReads = 0
        let resets = PublicResets(defaults: defaults) { endpoint in
            switch endpoint {
            case .status:
                statusReads += 1
                return response
            case .history:
                historyReads += 1
                return page
            }
        }
        defer { resets.stop() }
        let menu = PublicResetMenu(resets: resets, defaults: defaults)
        check(menu.showsUpcomingReset, "Upcoming resets must be enabled on first launch")
        var publications = 0
        let subscription = menu.$countdown.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }
        resets.refresh()
        resets.refresh()
        waitFor { resets.upcoming != nil }
        check(statusReads == 1 && historyReads == 0, "Coalesce overlap and fetch history only on demand")
        check(menu.countdown?.event == active, "Deliver a countdown to the existing menu item")
        resets.refresh()
        waitFor { statusReads == 2 }
        check(publications == 1, "Unchanged status must not republish the countdown")
        menu.menuNeedsUpdate(menu.historyItem.submenu!)
        resets.loadHistory()
        waitFor { resets.history != .loading }
        guard case .ready(let list) = resets.history else { preconditionFailure("Expected history") }
        check(list.map(\.id) == ["41", "39", "38"], "Show three distinct regular resets in API order")
        let menuItems = menu.historyItem.submenu!.items
        check(menu.historyItem.image != nil && menuItems.allSatisfy { $0.isSeparatorItem || $0.image != nil },
              "All reset menu entries have icons")
        check(menuItems.count == 9 && (menuItems.last?.representedObject as? URL) == PublicResetAPI.website,
              "Show report times, three reports, and source credit")
        check((menuItems[4].representedObject as? URL) == list[0].postURL, "Link each report to the original")
        check((menuItems[0].representedObject as? URL) == active?.postURL &&
              !menuItems[0].title.contains("@"), "Keep a neutral announcement link in the existing submenu")
        menu.showsUpcomingReset = false
        check(menu.countdown == nil && menu.historyItem.submenu?.items.count == 6,
              "Hiding the announcement must leave all three history entries and the credit")
        let reopened = PublicResetMenu(resets: resets, defaults: defaults)
        check(!reopened.showsUpcomingReset && reopened.countdown == nil, "Respect opt-out after restart")
        menu.showsUpcomingReset = true
        check(menu.countdown?.event == active && historyReads == 1, "Show the current event without a second fetch")
        check(PublicResetMenu(resets: resets, defaults: defaults).showsUpcomingReset, "Persist re-enabling")
        response = status(scheduled("null"))
        resets.refresh()
        waitFor { statusReads == 3 }
        check(resets.upcoming == unknown && historyReads == 1, "Update schedule without reloading history")
        check(menu.countdown?.subtitle == String(localized: "Time unknown"),
              "Do not leave a previous date on screen when a schedule changes")
        response = status("null", latest: "42")
        page = history("42")
        resets.refresh()
        waitFor { historyReads == 2 }
        check(resets.upcoming == nil, "Remove alert when the schedule disappears")
        resets.loadHistory()
        response = status(alert)
        page = Data()
        resets.refresh()
        waitFor { resets.history == .failed }
        check(historyReads == 3 && resets.upcoming != nil, "History failure must not suppress the status")
        response = Data()
        resets.refresh()
        waitFor { resets.upcoming == nil }
        resets.loadHistory()
        check(historyReads == 3 && resets.history == .failed, "Back off after history errors")

        let soon = Date().addingTimeInterval(0.5).ISO8601Format(.init(includingFractionalSeconds: true))
        response = status(scheduled("\"\(soon)\""))
        resets.refresh()
        waitFor { resets.upcoming != nil }
        waitFor { resets.upcoming == nil }
        check(menu.countdown == nil && !menu.historyItem.submenu!.items.contains { ($0.representedObject as? URL) == active?.postURL },
              "Remove deadline and links without waiting for the next refresh")
        func usage(_ used: Double, seconds: Double = 0, due: Double = 600) -> UsageSnapshot {
            UsageSnapshot(fetchedAt: now.addingTimeInterval(seconds), primaryWindow: nil,
                          secondaryWindow: UsageWindow(kind: .secondary, usedPercent: used,
                              resetAt: now.addingTimeInterval(due), limitWindowSeconds: 604800))
        }
        response = status(alert)
        resets.refresh()
        waitFor { menu.countdown != nil }
        let full = usage(0)
        let prior = usage(78, seconds: -60)
        resets.observe(full, previous: usage(78, seconds: -60, due: -5))
        check(menu.countdown != nil, "A scheduled rollover is not an early reset")
        resets.observe(usage(0.1), previous: prior)
        check(menu.countdown != nil, "Rounded values must not dismiss an announcement")
        let partial = UsageSnapshot(fetchedAt: now,
            primaryWindow: UsageWindow(kind: .primary, usedPercent: 10, resetAt: nil, limitWindowSeconds: 18000),
            secondaryWindow: full.secondaryWindow)
        resets.observe(partial, previous: prior)
        check(menu.countdown != nil, "A partial refill is not a general reset")
        resets.observe(full, previous: prior)
        check(menu.countdown == nil && resets.upcoming == nil, "Hide immediately after an early refill")
        var reads = 0
        let restarted = PublicResets(defaults: defaults) { _ in reads += 1; return response }
        defer { restarted.stop() }
        restarted.observe(usage(3, seconds: 10), previous: nil)
        restarted.refresh()
        waitFor { reads == 1 }
        check(restarted.upcoming == nil, "A stale announcement must stay hidden after restart and usage")
        var announcement = alert
        var requests = 0
        let shared = PublicResets(defaults: defaults) { _ in
            requests += 1
            return status(announcement, latest: "42")
        }
        func refreshAnnouncement(_ next: String) {
            announcement = next
            let previous = requests
            shared.refresh()
            waitFor { requests > previous }
        }
        defer { shared.stop() }
        shared.observe(nil, previous: nil)
        let daily = DailyHistory(defaults: defaults)
        daily.record(usage(70, due: 86400))
        defaults.set(Data("legacy".utf8), forKey: "global_budget_plan_v1")
        var hasBudget = false
        let sharedMenu = PublicResetMenu(resets: shared, defaults: defaults) {
            hasBudget ? daily.budget(at: now) : nil
        }
        shared.refresh()
        waitFor { sharedMenu.countdown != nil }
        sharedMenu.recordPresentation(visible: true, defaults: defaults)
        let report = defaults.dictionary(forKey: "lastResetPresentation_v1")
        check(report?["visible"] as? Bool == true && report?["title"] as? String == sharedMenu.countdown?.title,
              "Report the countdown from a shared announcement")
        let submenu = sharedMenu.historyItem.submenu!
        check(defaults.object(forKey: "global_budget_plan_v1") == nil, "Discard previously saved plans")
        check(sharedMenu.plan == nil && submenu.items[1].action == nil, "Wait for the first usable balance")
        hasBudget = true
        sharedMenu.budgetDidChange()
        check(sharedMenu.plan?.opening == 30 && submenu.items[1].state == .on,
              "Automatically select the announcement when the balance arrives")
        sharedMenu.recordPresentation(visible: true, defaults: defaults)
        check(defaults.dictionary(forKey: "lastResetPresentation_v1")?["planSelected"] == nil,
              "Do not persist the checkbox in diagnostics")
        submenu.performActionForItem(at: 1)
        check(sharedMenu.plan == nil && submenu.items[1].state == .off, "Uncheck to restore regular budget")
        sharedMenu.budgetDidChange()
        refreshAnnouncement(alert)
        sharedMenu.showsUpcomingReset = false
        sharedMenu.showsUpcomingReset = true
        check(sharedMenu.plan == nil && submenu.items[1].state == .off, "Refresh and visibility preserve opt-out")
        refreshAnnouncement("null")
        refreshAnnouncement(alert)
        check(sharedMenu.plan == nil, "The same announcement must stay off when it returns")
        let restoredPlan = PublicResetMenu(resets: shared, defaults: defaults) { daily.budget(at: now) }
        check(restoredPlan.plan?.opening == 30, "A new session auto-selects even after manual opt-out")
        submenu.performActionForItem(at: 1)
        check(sharedMenu.plan?.opening == 30 && submenu.items[1].state == .on, "Allow manually re-enabling")
        check(defaults.object(forKey: "global_budget_plan_v1") == nil, "Manual actions must stay in memory")
        submenu.performActionForItem(at: 1)
        refreshAnnouncement(scheduled("null"))
        check(sharedMenu.plan == nil, "Unknown timing must not activate a plan")
        refreshAnnouncement(post("43", timing: ",\"status\":\"scheduled\",\"scheduled_for\":\"\(future)\""))
        check(sharedMenu.plan?.id == "43" && submenu.items[1].state == .on,
              "A different announcement starts checked in the same session")
        shared.observe(full, previous: prior)
        check(sharedMenu.plan == nil && restoredPlan.plan == nil, "An early refill ends the plan")
        check(sharedMenu.countdown == nil && shared.decision == "refilled", "Dismiss a shared announcement on refill")
        restarted.observe(nil, previous: nil)
        restarted.refresh()
        waitFor { reads == 2 }
        check(restarted.upcoming != nil, "A different account must not inherit a dismissal")
        restarted.observe(full, previous: nil)
        check(restarted.upcoming == nil, "An already full stored snapshot can precede the upgrade")
        response = status(alert.replacingOccurrences(of: posted, with: generated))
        restarted.observe(nil, previous: nil)
        restarted.observe(usage(0, seconds: -120), previous: nil)
        restarted.refresh()
        waitFor { reads == 3 }
        check(restarted.upcoming != nil, "A later announcement must still appear")
        print("Passed \(checks) public reset checks")
        return kyiv
    }
}
