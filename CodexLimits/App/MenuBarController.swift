import AppKit
import Combine

extension NSMenuItem {
    @MainActor
    func setMenuSymbol(_ name: String) {
        image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        // Automatic visibility can suppress images even in status item menus.
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) {
            preferredImageVisibility = .visible
        }
        #endif
    }
}

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let state: AppState
    private let statusItem: NSStatusItem
    private let publicResetMenu: PublicResetMenu
    private var cancellables: Set<AnyCancellable> = []

    init(state: AppState) {
        self.state = state
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.publicResetMenu = state.publicResetMenu
        super.init()
        statusItem.isVisible = state.isMenuBarItemVisible
        configureMenu()
        updateTitle(state.snapshot)

        NotificationCenter.default.publisher(for: .usageColorSettingsDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateTitle(self.state.snapshot)
            }
            .store(in: &cancellables)

        publicResetMenu.$countdown.combineLatest(state.resetExpiry.$warning, publicResetMenu.$plan)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateTitle(self.state.snapshot)
            }
            .store(in: &cancellables)

        state.$usageStatus.combineLatest(state.$dailySettings)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateTitle(self.state.snapshot)
            }
            .store(in: &cancellables)

        state.$showsProgressInMenuBar
            .dropFirst()
            .sink { [weak self] value in
                guard let self else { return }
                self.updateTitle(self.state.snapshot, showsProgress: value)
            }
            .store(in: &cancellables)

        Publishers.CombineLatest4(
            state.$snapshot,
            state.$isMenuBarItemVisible,
            state.$showsPercentagesInMenuBar,
            state.$menuBarTextSize
        )
            .receive(on: RunLoop.main)
            .sink { [weak self] values in
                self?.statusItem.isVisible = values.1
                self?.updateTitle(values.0)
            }
            .store(in: &cancellables)
    }

    private func configureMenu() {
        let menu = NSMenu()
        // The interactive budget view has no menu action. AppKit would disable it during validation.
        menu.autoenablesItems = false
        menu.delegate = self
        populateMenu(menu)
        statusItem.menu = menu
    }

    private func populateMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        if let daily = state.dailyBudget {
            let budget = DailyBudgetMenu(state: state, initial: daily)
            menu.addItem(budget.menuItem())
            menu.addItem(budget.detailsItem())
            menu.addItem(.separator())
        }
        MenuBarPresentation.resetCreditsSection(
            resetCredits: state.snapshot?.resetCredits,
            usageStatus: state.usageStatus,
            date: Date(),
            showExpiryWarnings: state.resetExpiry.isEnabled
        ).forEach { menu.addItem($0) }
        menu.addItem(publicResetMenu.historyItem)
        menu.addItem(.separator())
        Self.commands(target: self, refreshing: state.isRefreshing, signingIn: state.isSigningIn)
            .forEach { menu.addItem($0) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // Recalculate on every opening, including credits that expired between refreshes.
        populateMenu(menu)
    }

    static func commands(target: AnyObject, refreshing: Bool, signingIn: Bool) -> [NSMenuItem] {
        func command(_ title: String, _ symbol: String, _ key: String, _ action: Selector) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = target
            item.setMenuSymbol(symbol)
            return item
        }
        let refresh = command(refreshing ? String(localized: "Refreshing…") : String(localized: "content.refreshNow"),
                              refreshing ? "hourglass" : "arrow.clockwise", "r", #selector(refreshNow))
        refresh.isEnabled = !refreshing && !signingIn
        return [
            refresh,
            command(String(localized: "menu.openSettings"), "gearshape", ",", #selector(openSettings)),
            .separator(),
            command(String(localized: "menu.quit"), "power", "q", #selector(quit))
        ]
    }

    private func updateTitle(_ snapshot: UsageSnapshot?, showsProgress: Bool? = nil) {
        guard let button = statusItem.button else { return }
        let countdown = publicResetMenu.countdown
        let expiry = state.resetExpiry.warning
        let daily = state.dailyBudget
        publicResetMenu.recordPresentation(visible: statusItem.isVisible)
        BudgetDiagnostics.record(daily, visible: statusItem.isVisible)
        let details = [expiry?.detail, countdown?.detail, daily?.accessibilityLabel].compactMap { $0 }
        let help = details + [state.usageStatus.message].compactMap { $0 }
        button.toolTip = help.isEmpty ? nil : help.joined(separator: "\n")
        let progress = showsProgress ?? state.showsProgressInMenuBar
        guard state.showsPercentagesInMenuBar || progress, let snapshot else {
            showIcon(in: button)
            return
        }

        let windows = [snapshot.primaryWindow, snapshot.secondaryWindow].compactMap { $0 }
        guard !windows.isEmpty else {
            showIcon(in: button)
            return
        }

        button.contentTintColor = nil
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.title = ""
        button.attributedTitle = NSAttributedString(string: "")
        let updatedLabel = String(localized: "usage.updated")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let updatedTime = snapshot.fetchedAt.formatted(date: .omitted, time: .shortened)
        var attributes = MenuBarPresentation.captionAttributes()
        if state.usageStatus.needsAttention {
            attributes[.foregroundColor] = NSColor.systemRed
        }
        let updatedTitle = NSAttributedString(
            string: state.usageStatus.message.map { "! \($0)" }
                ?? "\(updatedLabel) \(updatedTime)",
            attributes: attributes
        )
        let usage = MenuBarPresentation.usageImage(
            windows: windows, showsPercentages: state.showsPercentagesInMenuBar,
            showsProgress: progress, textSize: state.menuBarTextSize, subtitle: updatedTitle,
            dimsTitle: state.usageStatus.needsAttention, daily: daily
        )
        let image = MenuBarPresentation.withResetNotices(beside: usage, upcoming: countdown,
            expiring: expiry, textSize: state.menuBarTextSize) ?? usage
        button.image = image
        statusItem.length = image.size.width + 12
        let percentages = MenuBarPresentation.title(
            windows: windows, showsPercentages: true, showsProgress: false,
            textSize: state.menuBarTextSize
        ).string
        let label = (details + [percentages, updatedTitle.string]).joined(separator: ", ")
        button.setAccessibilityLabel(label)
    }

    private func showIcon(in button: NSButton) {
        let daily = state.dailyBudget?.statusImage(beside: nil, textSize: state.menuBarTextSize)
        if let image = MenuBarPresentation.withResetNotices(beside: daily, upcoming: publicResetMenu.countdown,
            expiring: state.resetExpiry.warning, textSize: state.menuBarTextSize) {
            button.contentTintColor = nil
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.image = image
            statusItem.length = image.size.width + 12
            button.setAccessibilityLabel(button.toolTip)
            return
        }
        button.setAccessibilityLabel(state.usageStatus.message ?? "CodexLimits")
        statusItem.length = NSStatusItem.squareLength
        if state.usageStatus.needsAttention {
            button.image = NSImage(systemSymbolName: "exclamationmark.circle.fill",
                                   accessibilityDescription: state.usageStatus.message)
            button.contentTintColor = .systemRed
            button.imagePosition = .imageOnly
            button.title = ""
            button.attributedTitle = NSAttributedString(string: "")
            return
        }
        button.contentTintColor = nil
        let image = NSImage(named: "MenuBarIcon")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageOnly
        button.title = ""
        button.attributedTitle = NSAttributedString(string: "")
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func refreshNow() {
        Task { await state.refresh() }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// Shared with the settings preview so its spacing matches the status item.
enum MenuBarPresentation {
    // Render all notices into the same status item as the two usage windows.
    static func withResetNotices(beside usage: NSImage?, upcoming: PublicResetCountdown?,
                                 expiring: ResetExpiry?, textSize: MenuBarTextSize) -> NSImage? {
        let right = upcoming?.image(beside: usage, textSize: textSize) ?? usage
        guard let expiring else { return right }
        let amber = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? .systemOrange
                : NSColor(srgbRed: 0.70, green: 0.30, blue: 0, alpha: 1)
        }
        return notice(title: expiring.title, subtitle: expiring.subtitle, color: amber,
                      beside: right, textSize: textSize)
    }

    static func notice(title: String, subtitle: String, color: NSColor,
                       beside usage: NSImage?, textSize: MenuBarTextSize) -> NSImage {
        let headline = NSAttributedString(string: title, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: CGFloat(textSize.pointSize), weight: .semibold),
            .foregroundColor: color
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

    static func statusImage(
        title: NSAttributedString,
        subtitle: NSAttributedString,
        dimsTitle: Bool,
        titleOffset: CGFloat? = nil
    ) -> NSImage {
        let titleSize = title.size()
        let subtitleSize = subtitle.size()
        let titleY = titleOffset ?? (ceil(subtitleSize.height) + 1)
        let size = NSSize(width: ceil(max(titleSize.width, subtitleSize.width)),
                          height: ceil(titleSize.height) + titleY)
        // Subviews with Auto Layout inside NSStatusBarButton can repeatedly invalidate
        // AppKit's menu-bar replicant snapshots. Draw both lines as a single cached image.
        // The drawing representation remains sharp at each display's backing scale.
        return NSImage(size: size, flipped: false) { _ in
            NSGraphicsContext.saveGraphicsState()
            if dimsTitle {
                NSGraphicsContext.current?.cgContext.setAlpha(0.5)
                NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            title.draw(at: NSPoint(x: (size.width - titleSize.width) / 2, y: titleY))
            if dimsTitle {
                NSGraphicsContext.current?.cgContext.endTransparencyLayer()
            }
            NSGraphicsContext.restoreGraphicsState()
            subtitle.draw(at: NSPoint(x: (size.width - subtitleSize.width) / 2, y: 0))
            return true
        }
    }

    @MainActor
    static func resetCreditsSection(
        resetCredits: UsageResetCredits?,
        usageStatus: UsageStatus,
        date: Date,
        showExpiryWarnings: Bool = true,
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> [NSMenuItem] {
        let item = NSMenuItem(title: String(localized: "Usage limit resets"), action: nil, keyEquivalent: "")
        item.setMenuSymbol("arrow.counterclockwise.circle")
        item.isEnabled = false
        var items = [item]

        func addDetail(_ title: String, toolTip: String? = nil, symbol: String = "questionmark.circle") {
            let detail = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            detail.isEnabled = false
            detail.toolTip = toolTip
            detail.setMenuSymbol(symbol)
            items.append(detail)
        }

        guard usageStatus != .signedOut else {
            addDetail(String(localized: "Sign in to fetch usage"), symbol: "person.crop.circle")
            return items + [.separator()]
        }
        guard let resetCredits else {
            addDetail(String(localized: "Reset information is unavailable. Try refreshing."))
            return items + [.separator()]
        }

        let count = resetCredits.availableCount(at: date)
        item.title = String(
            format: String(localized: "Available resets: %@"),
            count.formatted(.number.locale(locale))
        )

        if usageStatus == .failed {
            addDetail(String(localized: "Refresh failed"), symbol: "exclamationmark.triangle")
        }

        let credits = resetCredits.availableCredits(at: date)
        for credit in credits {
            if let expiresAt = credit.expiresAt {
                let local = ResetExpiration.shortText(for: expiresAt, locale: locale, timeZone: timeZone)
                let full = ResetExpiration.text(for: expiresAt, locale: locale, timeZone: timeZone)
                if showExpiryWarnings, count > 0,
                   let warning = ResetExpiry(expiresAt: expiresAt, now: date, locale: locale, timeZone: timeZone) {
                    addDetail("\(local) · \(warning.title)", toolTip: full, symbol: "hourglass")
                } else {
                    addDetail(local, toolTip: full, symbol: "calendar")
                }
            } else {
                addDetail(String(localized: "Expiration not provided"))
            }
        }
        if count > credits.count {
            addDetail(String(localized: "Some expiration dates are unavailable. Try refreshing."))
        }
        return items + [.separator()]
    }

    static func captionAttributes(color: NSColor = .secondaryLabelColor) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 7, weight: .regular),
            .foregroundColor: color
        ]
    }

    static func usageImage(windows: [UsageWindow], showsPercentages: Bool, showsProgress: Bool,
                           textSize: MenuBarTextSize, subtitle: NSAttributedString, dimsTitle: Bool,
                           daily: DailyBudget?) -> NSImage {
        let headline = title(windows: windows, showsPercentages: showsPercentages,
                             showsProgress: showsProgress, textSize: textSize,
                             minimumWidth: daily?.statusWidth ?? 0)
        let base = statusImage(title: headline, subtitle: subtitle, dimsTitle: dimsTitle)
        return daily?.statusImage(beside: base, textSize: textSize) ?? base
    }

    static func meter(width: CGFloat, fraction: CGFloat, color: NSColor, font: NSFont,
                      marker: CGFloat? = nil, planWidth: CGFloat = 1, overrun: CGFloat? = nil) -> NSAttributedString {
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: NSSize(width: width, height: 5), flipped: false) { rect in
            NSColor.labelColor.withAlphaComponent(0.18).setFill()
            let track = NSBezierPath(roundedRect: rect, xRadius: 2.5, yRadius: 2.5)
            track.fill()
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            track.addClip()
            if let overrun {
                // Mirror the chart's step below zero without another number.
                let availableWidth = width * planWidth
                let x = max(0, availableWidth - max(5, availableWidth * overrun))
                NSColor.secondaryLabelColor.setFill()
                NSBezierPath(roundedRect: NSRect(x: 0, y: 3, width: x, height: 2),
                             xRadius: 1, yRadius: 1).fill()
                color.setStroke()
                let step = NSBezierPath()
                step.move(to: NSPoint(x: x, y: 4))
                step.line(to: NSPoint(x: x, y: 1))
                step.line(to: NSPoint(x: max(0, availableWidth - 1), y: 1))
                step.lineWidth = 2
                step.lineJoinStyle = .round
                step.lineCapStyle = .round
                step.stroke()
            } else if fraction > 0 {
                color.setFill()
                NSBezierPath(rect: NSRect(
                    x: rect.minX, y: rect.minY,
                    width: rect.width * fraction, height: rect.height
                )).fill()
            }
            if planWidth < 1 {
                NSGraphicsContext.saveGraphicsState()
                let start = rect.minX + rect.width * planWidth
                NSBezierPath(rect: NSRect(x: start, y: rect.minY, width: rect.maxX - start,
                                          height: rect.height)).addClip()
                let stripes = NSBezierPath()
                for x in stride(from: start - rect.height, to: rect.maxX, by: 3.5) {
                    stripes.move(to: NSPoint(x: x, y: rect.minY))
                    stripes.line(to: NSPoint(x: x + rect.height, y: rect.maxY))
                }
                stripes.lineWidth = 1
                NSColor.labelColor.withAlphaComponent(0.42).setStroke()
                stripes.stroke()
                NSGraphicsContext.restoreGraphicsState()
            }
            if let marker {
                let x = min(rect.maxX - 1, max(rect.minX, rect.minX + rect.width * marker - 0.5))
                NSColor.labelColor.setFill()
                NSRect(x: x, y: rect.minY, width: 1, height: rect.height).fill()
            }
            return true
        }
        attachment.bounds = NSRect(x: 0, y: (font.capHeight - 5) / 2, width: width, height: 5)
        let meter = NSMutableAttributedString(attachment: attachment)
        meter.addAttribute(.font, value: font, range: NSRange(location: 0, length: meter.length))
        return meter
    }

    static func title(
        windows: [UsageWindow],
        showsPercentages: Bool,
        showsProgress: Bool,
        textSize: MenuBarTextSize,
        minimumWidth: CGFloat = 0
    ) -> NSAttributedString {
        let title = NSMutableAttributedString()
        guard showsPercentages || showsProgress else { return title }
        let font = NSFont.monospacedDigitSystemFont(ofSize: CGFloat(textSize.pointSize), weight: .semibold)
        for (index, window) in windows.enumerated() {
            if index > 0 {
                title.append(NSAttributedString(string: " / ", attributes: [
                    .font: font, .foregroundColor: NSColor.secondaryLabelColor
                ]))
            }
            let color = metricColor(.resolve(window.remainingPercent))
            let amount = NSAttributedString(
                string: showsPercentages ? (showsProgress ? " " : "") + UsagePercentFormatter.format(window.remainingPercent) : "",
                attributes: [.font: font, .foregroundColor: color])
            if showsProgress {
                let width: CGFloat = windows.count == 1 ? max(32, minimumWidth - amount.size().width) : 16
                title.append(meter(width: width, fraction: window.remainingPercent / 100,
                                   color: color, font: font))
            }
            title.append(amount)
        }
        return title
    }

    static func metricColor(_ level: UsageLevel) -> NSColor {
        let settings = UsageColorSettingsStore.current
        return NSColor(name: nil) { appearance in
            let paletteAppearance: UsagePaletteAppearance =
                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
            let value = settings.resolvedColor(for: level, appearance: paletteAppearance)
            return NSColor(calibratedHue: value.hue, saturation: value.saturation,
                           brightness: value.brightness, alpha: 1)
        }
    }
}

// Save only the last budget presentation. Never serialize the account or the raw snapshot.
enum BudgetDiagnostics {
    static let key = "lastBudgetPresentation_v1"

    static func record(_ budget: DailyBudget?, visible: Bool, defaults: UserDefaults = .standard) {
        guard let budget else {
            defaults.removeObject(forKey: key)
            return
        }
        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        var report: [String: Any] = [
            "pid": ProcessInfo.processInfo.processIdentifier, "visible": visible,
            "renderedAt": iso.string(from: budget.now),
            "measuredAt": iso.string(from: budget.points.last!.date),
            "available": budget.advice, "usage": budget.usageLabel, "spent": budget.spent,
            "dailyPlan": budget.allowance, "preferred": budget.preferred,
            "guidance": budget.guidance, "signal": budget.signal.rawValue,
            "markerVisible": budget.planMarker != nil, "hatched": budget.adjusted,
            "color": budget.signal.color, "planDelta": budget.planDelta,
            "rawPaceTooFast": budget.paceTooFast, "partial": budget.partial,
            "history": budget.usage.map { day -> [String: Any] in
                var row: [String: Any] = ["date": iso.string(from: day.date), "partial": day.partial]
                row["spent"] = day.amount
                row["openingRemaining"] = day.openingRemaining
                row["plan"] = day.plan
                if let split = day.split {
                    row["reset"] = iso.string(from: split.reset)
                    row["beforeReset"] = split.before
                    row["afterReset"] = split.after
                    row["upperLabel"] = day.historyLabel
                    row["lowerLabel"] = day.beforeResetLabel
                }
                return row
            }
        ]
        report["globalPlanDeadline"] = budget.globalPlan.map { iso.string(from: $0.deadline) }
        report["caption"] = budget.statusCaption.string
        report["availableNow"] = budget.availableNow
        report["pacePerHour"] = budget.pace
        report["targetPerHour"] = budget.target
        report["refillToday"] = budget.reset.map(iso.string)
        report["nextReset"] = budget.weekly.map { iso.string(from: $0.reset) }
        report["weeklyRemaining"] = budget.weekly?.available
        defaults.set(try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), forKey: key)
    }

    static func printLatest() {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            print("{}")
            return
        }
        print(String(decoding: data, as: UTF8.self))
    }
}
