import SwiftUI

extension DailyBudget {
    private var roundedPlanDelta: Double { (planDelta * 10).rounded() / 10 }

    var dailySavingsRow: (label: String, value: String, color: Color)? {
        guard globalPlan == nil, allowance > 0 else { return nil }
        let delta = roundedPlanDelta
        let amount = budgetPercent(abs(delta))
        if delta < 0 {
            return (String(localized: "Spent above plan"), (partial ? "≥ " : "") + amount, .red)
        }
        // Missing readings may include spending that we cannot attribute to today.
        return (String(localized: "Saved so far"), (partial ? "≤ " : "") + amount,
                delta > 0 && !partial ? .green : .secondary)
    }

    var chartLabel: String {
        if globalPlan != nil { return now.formatted(date: .omitted, time: .shortened) }
        let bound = partial ? "≤ " : ""
        if overrun > 0 {
            return bound + String(format: String(localized: "%@ pp today"), signedPoints(-overrun))
        }
        if planStatus == .exhausted { return budgetPercent(0) }
        let delta = roundedPlanDelta
        return bound + String(format: String(localized: "%@ pp"), signedPoints(delta == 0 ? 0 : delta))
    }

    var advice: String {
        if globalPlan != nil { return budgetPercent(remaining) }
        guard paceRemaining > 0 else { return String(localized: "Pause today") }
        let value = paceRemaining < 0.005 ? "<" + budgetPercent(0.01) : budgetPercent(paceRemaining)
        if spendingReserve { return String(format: String(localized: "%@ spare"), value) }
        return (partial ? "≤ " : "") + value
    }

    var guidance: String { guidanceStyle.title }

    var guidanceStyle: (title: String, symbol: String) {
        if globalPlan != nil {
            switch signal {
            case .exhausted: return (String(localized: "Used up"), "stop.circle")
            case .slowDown: return (String(localized: "Slow down"), "arrow.down")
            case .onTrack: return (String(localized: "On target"), "checkmark")
            default: break
            }
        }
        if spendingReserve { return (String(localized: "Using reserve"), "minus.circle") }
        if remaining == 0 && overrun == 0 { return (String(localized: "Pause today"), "pause.circle") }
        switch signal {
        case .measuring: return (String(localized: "Measuring"), "clock")
        case .reduced: return (String(format: String(localized: "Reduced by %@"), budgetPercent(reduction)), "arrow.down.circle")
        case .speedUp: return (String(localized: "Speed up"), "arrow.up")
        case .belowPlan: return (String(localized: "Spent less"), "checkmark")
        case .onTrack, .starting: return (String(localized: "On track"), "checkmark")
        case .abovePlan: return (String(localized: "Spent more"), "exclamationmark.circle")
        case .highRisk: return (String(localized: "Too fast"), "arrow.down")
        case .slowDown: return (String(localized: "Slow down"), "exclamationmark.triangle")
        case .exhausted: return (String(localized: "Over budget"), "exclamationmark.octagon")
        }
    }

    var summary: String {
        let format = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0...2))
        return String(format: String(localized: "%@ of %@"), (spent / 100).formatted(format),
                      (allowance / 100).formatted(format))
    }

    var targetLabel: String {
        if globalPlan != nil { return String(localized: "Target pace") }
        return String(format: String(localized: "To last until %@"), deadline.formatted(date: .omitted, time: .shortened))
    }

    var usageLabel: String {
        if globalPlan != nil { return String(localized: "Used in plan") }
        if let reset, reset > interval.start { return String(localized: "Used since reset") }
        return String(localized: "Used today")
    }

    var subtitle: String {
        String(format: String(localized: "Since %@"), points[0].date.formatted(date: .omitted, time: .shortened))
    }

    var accessibilityLabel: String {
        var parts = [globalPlan == nil ? String(localized: "Available today") : String(localized: "Left until reset"), advice, usageLabel, summary, guidance]
        if let savingsSummary {
            parts.append(savingsSummary)
        } else if let availableNow {
            parts.append(String(format: String(localized: "Within plan now: %@ of the remaining budget"), budgetPercent(availableNow)))
        }
        if globalPlan == nil { parts.append(chartLabel) }
        if partial { parts.append(subtitle) }
        if let target { parts += [targetLabel, targetBound + rate(target)] }
        parts += [String(localized: "Current pace"), pace.map(rate) ?? "…"]
        if paceAction == .slowDown && signal != .slowDown { parts.append(String(localized: "Slow down")) }
        if let forecastRow { parts += [forecastRow.label, forecastRow.value] }
        return parts.joined(separator: ", ")
    }

    var targetBound: String { partial && !spendingReserve ? "≤ " : "" }

    enum PaceAction: String {
        case waiting, onPace, speedUp, slowDown, exhausted

        var color: NSColor {
            switch self {
            case .waiting: return .secondaryLabelColor
            case .onPace: return MenuBarPresentation.metricColor(.normal)
            case .speedUp, .slowDown, .exhausted: return .systemRed
            }
        }
    }

    // Compare the displayed precision. Only a reset plan aims to spend the entire balance.
    var paceAction: PaceAction {
        if let resetForecast {
            switch resetForecast {
            case .measuring: return .waiting
            case .exhausted: return .exhausted
            case .onTarget: return .onPace
            case .unused: return .speedUp
            case .runsOut: return .slowDown
            }
        }
        guard let pace, let target else { return .waiting }
        guard paceRemaining > 0 else { return .slowDown }
        if paceNumber(pace) == paceNumber(target) { return .onPace }
        return pace > target ? .slowDown : .onPace
    }

    var targetCaption: String { target.map { targetBound + paceNumber($0) } ?? "…" }

    var paceCaption: String {
        guard let pace else { return "…" }
        let arrow: String
        switch paceAction {
        case .speedUp: arrow = "↑ "
        case .slowDown: arrow = "↓ "
        case .waiting, .onPace, .exhausted: arrow = ""
        }
        return arrow + paceNumber(pace)
    }

    // All three regions and the plan marker share the preferred budget scale.
    var planWidth: CGFloat { adjusted ? allowance / preferred : 1 }
    var meterFraction: CGFloat { allowance > 0 ? remaining / allowance * planWidth : 0 }

    // The meter shows remaining budget, so the plan marker moves left over time.
    var planMarker: CGFloat? {
        guard globalPlan == nil else { return nil }
        switch signal {
        case .starting, .onTrack, .belowPlan, .reduced, .measuring, .speedUp: return nil
        case .abovePlan, .highRisk, .slowDown, .exhausted:
            return (1 - planFraction) * planWidth
        }
    }

    func planColor(text: Bool = false) -> NSColor {
        let status = signal
        let darkHex: Int
        let lightHex: Int
        switch status {
        case .belowPlan, .starting, .onTrack: return MenuBarPresentation.metricColor(.normal)
        case .measuring: return .secondaryLabelColor
        case .exhausted, .slowDown, .speedUp: (darkHex, lightHex) = (0xFF635E, 0xC5252B)
        case .highRisk: (darkHex, lightHex) = (0xFF962E, 0xAD4900)
        case .reduced, .abovePlan: (darkHex, lightHex) = (0xFFF532, text ? 0x6D5700 : 0xF3CA00)
        }
        return NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            func rgb(_ hex: Int) -> NSColor {
                NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                        blue: CGFloat(hex & 255) / 255, alpha: 1)
            }
            return rgb(dark ? darkHex : lightHex)
        }
    }

    // This is part of the daily balance. Never count a possible future reset.
    var availableNow: Double? {
        guard !partial, !spendingReserve, globalPlan != nil || paceSignal == .belowPlan || paceSignal == .starting else { return nil }
        let amount = (min(planDelta, paceRemaining) * 10).rounded(.down) / 10
        return amount >= 0.1 ? amount : nil
    }

    var savingsSummary: String? {
        guard globalPlan != nil, remaining > 0 else { return nil }
        if let availableNow {
            return String(format: String(localized: "Includes %@ pp saved vs. the original plan"), availableNow.formatted())
        }
        if planDelta <= -0.1 {
            let excess = (-planDelta).formatted(.number.precision(.fractionLength(0...1)))
            return String(format: String(localized: "Spent %@ pp more than originally planned"), excess)
        }
        return String(localized: "Balance matches the original plan")
    }

    var forecastRow: (label: String, value: String)? {
        switch resetForecast {
        case .runsOut(let time):
            return (String(localized: "Runs out at this pace"), time.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
        case .unused(let amount):
            return (String(localized: "Unused at reset"), amount < 0.005 ? "<" + budgetPercent(0.01) : "≈ " + budgetPercent(amount))
        case .onTarget:
            return (String(localized: "Unused at reset"), "≈ " + budgetPercent(0))
        case .measuring, .exhausted, nil: return nil
        }
    }

    var statusCaption: NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 7, weight: .semibold)
        let caption = NSMutableAttributedString(string: advice, attributes: [
            .font: font,
            .foregroundColor: planColor(text: true)
        ])
        guard globalPlan == nil, paceRemaining > 0, !spendingReserve else { return caption }
        let delta = roundedPlanDelta
        guard delta != 0 else { return caption }
        // Missing readings can only lower the signed difference from the dashed line.
        let bound = partial ? "≤ " : ""
        let sign = delta < 0 ? "−" : "+"
        let color: NSColor = delta < 0 ? .systemRed : (partial ? .secondaryLabelColor : MenuBarPresentation.metricColor(.normal))
        caption.append(NSAttributedString(string: " (" + bound + sign + budgetPercent(abs(delta)) + ")", attributes: [
            .font: font, .foregroundColor: color
        ]))
        return caption
    }

    var statusWidth: CGFloat { max(54, ceil(statusCaption.size().width)) }

    var pausedBalance: String? {
        guard globalPlan == nil, paceRemaining == 0 else { return nil }
        let bound = partial ? "≤ " : ""
        guard overrun > 0 else { return bound + budgetPercent(0) }
        let amount = overrun < 0.005 ? "<" + budgetPercent(0.01) : budgetPercent(overrun)
        return bound + "−" + amount
    }

    func statusImage(beside usage: NSImage?, textSize: MenuBarTextSize, displayScale: CGFloat = 2) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: textSize.pointSize, weight: .semibold)
        let width = statusWidth
        let title: NSAttributedString
        if let pausedBalance {
            title = NSAttributedString(string: pausedBalance, attributes: [
                .font: font, .foregroundColor: planColor(text: true)
            ])
        } else {
            title = MenuBarPresentation.meter(width: width, fraction: meterFraction, color: planColor(),
                                              font: font, marker: planMarker, planWidth: planWidth,
                                              overrun: overrun > 0 ? overrun / spent : nil)
        }
        let daily = MenuBarPresentation.statusImage(title: title, subtitle: statusCaption,
                                                    dimsTitle: false, minimumWidth: width)
        let height = max(usage?.size.height ?? 0, daily.size.height)
        let pace = paceImage(height: height)
        return MenuBarPresentation.sections([usage, daily, pace].compactMap { $0 }, displayScale: displayScale)
    }

    func paceImage(height: CGFloat) -> NSImage {
        func text(_ string: String, color: NSColor, weight: NSFont.Weight) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 7.5, weight: weight),
                .foregroundColor: color
            ])
        }
        let top = text(String(localized: "Target"), color: .labelColor, weight: .regular)
        let bottom = text(String(localized: "Current"), color: .labelColor, weight: .regular)
        let goal = text(targetCaption, color: .labelColor, weight: .semibold)
        let actual = text(paceCaption, color: paceAction.color, weight: .semibold)
        // Keep the arrow slot stable at ordinary rates. Expand only for wider numbers.
        let reserve = text("↑ " + paceNumber(9.99), color: .labelColor, weight: .semibold)
        let width = ceil(max(top.size().width, bottom.size().width)) + 3
            + ceil(max(goal.size().width, actual.size().width, reserve.size().width))
        return NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            for (label, value, center) in [(top, goal, height * 0.75), (bottom, actual, height * 0.25)] {
                let y = (center - label.size().height / 2).rounded()
                label.draw(at: NSPoint(x: 0, y: y))
                value.draw(at: NSPoint(x: width - ceil(value.size().width), y: y))
            }
            return true
        }
    }
}

/// Leave room for the native command rows and the menu margins on this display.
struct BudgetMenuLayout {
    private var available: CGFloat
    var height: CGFloat { max(440, min(600, available)) }
    private var expansion: CGFloat { (height - 440) / 160 }
    var gap: CGFloat { scaled(5, 9) }
    var chartHeight: CGFloat { scaled(87, 161) }
    var plotTop: CGFloat { 23 }
    var buttonHeight: CGFloat { scaled(26, 32) }
    var verticalInset: CGFloat { scaled(9, 13) }

    init(visibleHeight: CGFloat = .infinity, extraRows: Int = 0) {
        let commands: CGFloat = 190 + CGFloat(extraRows) * 26
        available = floor(visibleHeight - commands)
    }

    func reserving(_ footer: CGFloat) -> Self {
        var result = self
        result.available -= footer
        return result
    }

    func scaled(_ compact: CGFloat, _ full: CGFloat) -> CGFloat {
        (compact + (full - compact) * expansion).rounded()
    }
}

extension DailyBudget {
    var previewWeek: WeeklyOutlook? {
        guard globalPlan == nil, let weekly, weekly.futureWeight > 0, weekly.available > 0 else { return nil }
        return weekly
    }
}

struct DailyBudgetMenu: View {
    @ObservedObject var state: AppState
    let initial: DailyBudget
    enum Section { case summary, details, preview }
    var layout = BudgetMenuLayout()
    var section: Section = .summary
    var openHistory: (() -> Void)?

    var body: some View {
        let budget = state.dailyBudget ?? initial
        switch section {
        case .summary:
            DailyBudgetView(budget: budget, openHistory: openHistory, layout: layout)
        case .details:
            BudgetDetails(budget: budget, percent: $state.dailySettings.percent, layout: layout)
        case .preview:
            if let week = budget.previewWeek {
                BudgetPreview(budget: budget, week: week).id(week.dailyPlan)
            }
        }
    }

    @MainActor
    func menuItem(defaults: UserDefaults = .standard, onToggle: (() -> Void)? = nil) -> NSMenuItem {
        let item = NSMenuItem()
        var content = self
        let preview = initial.previewWeek.map { _ in
            NSHostingView(rootView: DailyBudgetMenu(state: state, initial: initial, section: .preview))
        }
        preview?.sizingOptions = []
        if preview != nil {
            content.layout = layout.reserving(BudgetDisclosureView.footerHeight(in: defaults))
        }
        content.openHistory = { [weak item] in
            item?.menu?.cancelTracking()
            DispatchQueue.main.async { SettingsWindowController.shared.show(.dailyUsage) }
        }
        let summary = NSHostingView(rootView: content)
        let panel = NSHostingView(rootView: DailyBudgetMenu(state: state, initial: initial, layout: content.layout, section: .details))
        summary.sizingOptions = []
        panel.sizingOptions = []
        let view = BudgetDisclosureView(summary: summary, content: panel, preview: preview, defaults: defaults, layout: content.layout)
        view.onToggle = onToggle
        item.view = view
        return item
    }
}

// Details extend to the right. The independent spending preview spans the bottom.
@MainActor
final class BudgetDisclosureView: NSView {
    nonisolated private static let key = "CodexLimits.budgetDetailsExpanded"
    nonisolated private static let previewKey = "CodexLimits.budgetPreviewExpanded"
    private static let left: CGFloat = 306
    private static let right: CGFloat = 290
    private let defaults: UserDefaults
    private let separator = NSBox()
    private let footerSeparator = NSBox()
    private let preview: NSView?
    let previewButton = NSButton(title: String(localized: "What if I use more today?"), target: nil, action: nil)
    private let menuHeight: CGFloat
    private let buttonHeight: CGFloat
    var onToggle: (() -> Void)?
    let summary: NSView
    let content: NSView
    let button: NSButton
    private(set) var expanded: Bool
    private(set) var previewExpanded: Bool

    override var isFlipped: Bool { true }

    nonisolated static func isExpanded(in defaults: UserDefaults) -> Bool {
        (defaults.object(forKey: key) as? Bool) ?? true
    }

    nonisolated static func isPreviewExpanded(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: previewKey)
    }

    private static let footerHeader: CGFloat = 30
    private static func previewHeight(wide: Bool) -> CGFloat { wide ? 56 : 98 }

    static func footerHeight(in defaults: UserDefaults) -> CGFloat {
        footerHeader + (isPreviewExpanded(in: defaults) ? previewHeight(wide: isExpanded(in: defaults)) : 0)
    }

    init(summary: NSView, content: NSView, preview: NSView? = nil, defaults: UserDefaults, layout: BudgetMenuLayout) {
        self.preview = preview
        previewExpanded = Self.isPreviewExpanded(in: defaults)
        menuHeight = layout.height
        buttonHeight = layout.buttonHeight
        self.summary = summary
        self.content = content
        self.defaults = defaults
        expanded = Self.isExpanded(in: defaults)
        let title = String(localized: "Budget details")
        button = NSButton(title: title, target: nil, action: nil)
        super.init(frame: .zero)
        separator.boxType = .separator
        addSubview(summary)
        addSubview(separator)
        configure(button, action: #selector(toggleDetails))
        addSubview(content)
        if let preview {
            footerSeparator.boxType = .separator
            addSubview(footerSeparator)
            configure(previewButton, action: #selector(togglePreview))
            addSubview(preview)
        }
        updateDisclosure()
    }

    required init?(coder: NSCoder) { nil }

    private func configure(_ control: NSButton, action: Selector) {
        control.target = self
        control.action = action
        control.isBordered = false
        control.alignment = .left
        control.imagePosition = .imageLeading
        control.font = .systemFont(ofSize: 13, weight: .medium)
        control.setAccessibilityLabel(control.title)
        addSubview(control)
    }

    @objc private func togglePreview() {
        previewExpanded.toggle()
        defaults.set(previewExpanded, forKey: Self.previewKey)
        updateDisclosure()
        onToggle?()
    }

    @objc private func toggleDetails() {
        expanded.toggle()
        defaults.set(expanded, forKey: Self.key)
        updateDisclosure()
        onToggle?()
    }

    private func updateDisclosure() {
        for (control, open) in [(button, expanded), (previewButton, previewExpanded)] {
            control.image = NSImage(systemSymbolName: open ? "chevron.down" : "chevron.right", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
            control.setAccessibilityExpanded(open)
        }
        preview?.isHidden = !previewExpanded
        content.isHidden = !expanded
        separator.isHidden = !expanded
        let footer = preview == nil ? 0 : Self.footerHeight(in: defaults)
        setFrameSize(NSSize(width: Self.left + (expanded ? Self.right : 0), height: menuHeight + footer))
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = menuHeight
        if let preview {
            footerSeparator.frame = NSRect(x: 14, y: height, width: bounds.width - 28, height: 1)
            previewButton.frame = NSRect(x: 12, y: height, width: bounds.width - 24, height: Self.footerHeader)
            if previewExpanded {
                preview.frame = NSRect(x: 0, y: previewButton.frame.maxY, width: bounds.width,
                                       height: Self.previewHeight(wide: expanded))
            }
        }
        summary.frame = NSRect(x: 0, y: 0, width: Self.left, height: height - buttonHeight)
        button.frame = NSRect(x: 12, y: height - buttonHeight, width: Self.left - 24, height: buttonHeight)
        if expanded {
            separator.frame = NSRect(x: Self.left, y: 0, width: 1, height: height)
            content.frame = NSRect(x: Self.left, y: 0, width: Self.right, height: height)
        }
    }
}

struct BudgetChartAxis: View {
    let start: Date
    let middle: Date
    let end: Date

    var body: some View {
        HStack {
            axisLabel(start)
            Spacer()
            axisLabel(end)
        }
        .overlay { axisLabel(middle) }
        .font(.caption).foregroundStyle(.secondary)
        .minimumScaleFactor(1).frame(height: 24)
    }

    private func axisLabel(_ date: Date) -> some View {
        VStack(spacing: 1) {
            Text(date, style: .time)
            Text(date, format: .dateTime.day().month(.abbreviated))
                .font(.system(size: 9))
        }
    }
}

struct DailyBudgetView: View {
    let budget: DailyBudget
    var openHistory: (() -> Void)?
    var layout = BudgetMenuLayout()
    private var accent: Color { budget.globalPlan == nil ? Color(nsColor: budget.planColor()) : .primary }
    private var ink: Color { Color(nsColor: budget.planColor(text: true)) }
    private var targetColor: Color { .green }

    private func dashedKey(_ color: Color, dash: [CGFloat]) -> some View {
        Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 15, y: 0))
        }.stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: dash))
            .frame(width: 15, height: 1)
    }

    var body: some View {
        VStack(spacing: layout.gap) {
            HStack {
                if budget.globalPlan != nil {
                    Text("Left until reset")
                } else if budget.deadline < budget.interval.end {
                    Text(String(format: String(localized: "Until %@"), budget.deadline.formatted(date: .omitted, time: .shortened)))
                } else {
                    Text("Available today")
                }
                Spacer()
                Text(budget.advice).font(.system(size: 19, weight: .bold))
                    .foregroundStyle(budget.globalPlan == nil ? ink : Color.primary)
            }.fontWeight(.semibold).frame(height: 23)
            if budget.globalPlan != nil {
                if let summary = budget.savingsSummary {
                    Text(summary).font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(width: 278, alignment: .leading)
                }
            } else {
                HStack {
                    Text(budget.usageLabel)
                    if budget.partial { Text(budget.subtitle).font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    if budget.adjusted {
                        HStack(spacing: 4) {
                            Text(String(format: String(localized: "%@ of %@"), budgetPercent(budget.spent), ""))
                            Text(budgetPercent(budget.preferred)).strikethrough().foregroundStyle(.secondary)
                            Text(budgetPercent(budget.allowance)).bold()
                        }
                        .lineLimit(1).minimumScaleFactor(0.85)
                    } else {
                        Text(budget.summary).fontWeight(.semibold)
                    }
                }.font(.system(size: 12)).frame(height: 18)
            }
            HStack(spacing: 4) {
                Capsule().fill(accent).frame(width: 15, height: 2)
                Text("Remaining")
                dashedKey(.secondary, dash: [5, 4])
                if budget.globalPlan != nil {
                    Text("Original")
                    if budget.remaining > 0 {
                        dashedKey(targetColor, dash: [3, 2])
                        Text("Target")
                    }
                } else {
                    Text("Plan")
                }
                Spacer()
                let style = budget.guidanceStyle
                HStack(spacing: 3) {
                    Image(systemName: style.symbol).accessibilityHidden(true)
                    Text(style.title)
                }
                .fontWeight(.semibold)
                .foregroundStyle(ink)
            }.font(.caption).foregroundStyle(.secondary).frame(height: 13)
            chart
            BudgetChartAxis(start: budget.interval.start, middle: budget.noon, end: budget.interval.end)
            if let savings = budget.dailySavingsRow {
                HStack {
                    Text(savings.label)
                    Spacer()
                    Text(savings.value).fontWeight(.semibold).foregroundStyle(savings.color)
                }
                .accessibilityElement(children: .combine)
                .frame(height: 16)
            }
            if let target = budget.target, target > 0 || budget.globalPlan == nil {
                HStack {
                    Text(budget.targetLabel)
                    Spacer()
                    Text(budget.targetBound + rate(target))
                        .fontWeight(.semibold)
                }.frame(height: 16)
            }
            if budget.globalPlan != nil {
                HStack {
                    Text("Current pace")
                    Spacer()
                    Text(budget.pace.map(rate) ?? "…").fontWeight(.semibold).foregroundStyle(ink)
                }
                if let forecast = budget.forecastRow {
                    HStack {
                        Text(forecast.label)
                        Spacer()
                        Text(forecast.value).fontWeight(.semibold).foregroundStyle(ink)
                    }
                }
            }
            Divider()
            UsageHistoryChart(days: budget.usage, openHistory: openHistory, layout: layout)
                .frame(maxHeight: .infinity, alignment: .top)
            if let outlook = budget.weekly {
                Divider()
                HStack {
                    if budget.globalPlan != nil {
                        Text("Global reset")
                        Spacer()
                        Text(budget.deadline, format: .dateTime.day().month(.abbreviated).hour().minute())
                    } else {
                        Text(String(format: String(localized: "Left %@"), budgetPercent(outlook.available)))
                        Spacer()
                        Text(String(format: String(localized: "Resets %@"),
                                    outlook.reset.formatted(.dateTime.day().month(.abbreviated).hour().minute())))
                    }
                }.font(.caption).foregroundStyle(.secondary).frame(height: 13)
            }
        }
        .font(.system(size: 13)).monospacedDigit()
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 14).padding(.vertical, layout.verticalInset)
    }

    private var chart: some View {
        Canvas { context, size in
            let label = context.resolve(Text(budget.chartLabel).font(.caption.bold())
                .foregroundColor(budget.globalPlan == nil ? ink : accent))
            let labelSize = label.measure(in: size)
            let top = layout.plotTop
            let rect = CGRect(x: 5, y: top, width: size.width - 10, height: size.height - top - 5)
            var points = budget.chartPoints().map {
                CGPoint(x: rect.minX + $0.x * rect.width, y: rect.maxY - $0.y * rect.height)
            }
            if let point = points.last {
                points.append(CGPoint(x: rect.minX + rect.width * budget.currentX, y: point.y))
            }
            guard let first = points.first, let last = points.last else { return }
            // Reserve the space above the grid for high values. Otherwise prefer
            // the empty side of the marker, away from the historical line.
            let high = last.y - rect.minY < labelSize.height + 14
            let centered = min(max(0, last.x - labelSize.width / 2), size.width - labelSize.width)
            let fitsRight = last.x + 8 + labelSize.width <= size.width
            let left = !high && fitsRight ? last.x + 8 : centered
            var bottom = last.y - 9
            if !fitsRight {
                // Near the right edge, clear the line where it enters the label area.
                let edge = left - 4
                if let index = points.lastIndex(where: { $0.x <= edge }), index + 1 < points.count {
                    let a = points[index]
                    bottom = min(bottom, a.y - 6)
                } else {
                    bottom = min(bottom, first.y - 6)
                }
            }
            if bottom - labelSize.height < rect.minY + 5 {
                bottom = min(bottom, rect.minY - 6)
            }
            let space = CGRect(x: left, y: bottom - labelSize.height,
                               width: labelSize.width, height: labelSize.height)
            var background = context
            background.clip(to: Path(space.insetBy(dx: -4, dy: -3)), options: .inverse)
            let zero = rect.minY + rect.height * budget.allowance / budget.chartScale
            let over = budget.spent >= budget.allowance
            let gridLines = over ? [rect.minY, zero] : [rect.minY, rect.midY, zero]
            for y in gridLines {
                var grid = Path()
                grid.move(to: CGPoint(x: rect.minX, y: y))
                grid.addLine(to: CGPoint(x: rect.maxX, y: y))
                background.stroke(grid, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
            }
            if over {
                let marker = background.resolve(Text("0%").font(.system(size: 9).bold()).foregroundColor(.secondary))
                background.draw(marker, at: CGPoint(x: rect.minX + 2, y: zero - 2), anchor: .bottomLeading)
            }
            var plan = Path()
            plan.move(to: CGPoint(x: rect.minX + rect.width * budget.planStartX, y: rect.minY))
            let end = CGPoint(x: rect.minX + rect.width * budget.planEndX, y: zero)
            plan.addLine(to: end)
            background.stroke(plan, with: .color(.secondary), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            // The target starts at the live balance, not at the original allowance.
            if budget.globalPlan != nil, !over, last.x < end.x {
                var target = Path()
                target.move(to: last)
                target.addLine(to: end)
                background.stroke(target, with: .color(targetColor), style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
            }
            var line = Path()
            line.move(to: first)
            for (previous, point) in zip(points, points.dropFirst()) {
                line.addLine(to: CGPoint(x: point.x, y: previous.y))
                line.addLine(to: point)
            }
            var area = line
            area.addLine(to: CGPoint(x: last.x, y: zero))
            area.addLine(to: CGPoint(x: first.x, y: zero))
            area.closeSubpath()
            let style = StrokeStyle(lineWidth: 2.5, lineJoin: .round)
            if over {
                // Keep the previous portion neutral and highlight current spending.
                func segment(_ start: CGFloat, _ end: CGFloat, _ color: Color) {
                    guard end > start else { return }
                    var layer = context
                    layer.clip(to: Path(CGRect(x: 0, y: start, width: size.width, height: end - start)))
                    layer.stroke(line, with: .color(color), style: style)
                }
                segment(0, zero, budget.spent == budget.allowance ? accent : .secondary)
                segment(zero, size.height, accent)
            } else {
                context.fill(area, with: .color(accent.opacity(0.10)))
                context.stroke(line, with: .color(accent), style: style)
            }
            if !over && budget.planStatus != .onTrack {
                let planY = last.y + rect.height * budget.planDelta / budget.chartScale
                var gap = Path()
                gap.move(to: last)
                gap.addLine(to: CGPoint(x: last.x, y: planY))
                gap.move(to: CGPoint(x: last.x - 3, y: planY))
                gap.addLine(to: CGPoint(x: last.x + 3, y: planY))
                background.stroke(gap, with: .color(budget.globalPlan == nil ? accent : .secondary), lineWidth: 1.25)
            }
            context.fill(Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)), with: .color(accent))
            context.draw(label, at: CGPoint(x: space.midX, y: bottom), anchor: .bottom)
        }
        .frame(minWidth: 278, idealWidth: 278)
        .frame(minHeight: budget.globalPlan == nil ? layout.chartHeight : 86,
               idealHeight: layout.chartHeight, maxHeight: budget.globalPlan == nil ? layout.chartHeight : .infinity)
        .accessibilityLabel(budget.accessibilityLabel)
    }

}

extension DailyUsage {
    var historyColor: Color {
        switch status {
        case .under: return .green
        case .met: return .yellow
        case .over: return .red
        case .unknown: return .secondary.opacity(0.55)
        }
    }

    var historyLabel: String? {
        guard let amount else { return nil }
        if let split { return budgetPercent(split.after) }
        return (partial ? "≥" : "") + budgetPercent(amount)
    }

    // Compact labels use tenths, keeping hundredths for very small segments.
    var overBudgetLabels: (within: String, excess: String)? {
        guard let overBudget, let plan, let activeAmount else { return nil }
        let precise = min(plan, overBudget) < 0.1 || activeAmount != activeAmount.rounded()
        let within = precise ? (plan * 100).rounded() / 100 : (plan * 10).rounded() / 10
        let excess = precise ? overBudget : activeAmount - within
        let sign = partial && split == nil ? "≥" : "+"
        return (budgetPercent(within), sign + budgetPercent(excess))
    }

    var beforeResetLabel: String? {
        split.map { (partial ? "≥" : "") + budgetPercent($0.before) }
    }

    var openingLabel: String? {
        openingRemaining.map(budgetPercent)
    }

    var openingHelp: String {
        guard let openingLabel else { return "" }
        let title = split == nil ? String(localized: "Weekly balance at midnight") : String(localized: "Weekly balance at reset")
        return title + "  " + openingLabel
    }

    var historyHelp: String {
        var lines = [openingHelp, usageHelp]
        if let overBudget, let plan {
            if split != nil {
                lines.append(String(localized: "Plan") + "  " + budgetPercent(plan))
            } else if let historyLabel {
                lines.append(String(localized: "Total") + "  " + historyLabel)
            }
            let bound = partial && split == nil ? "≥" : ""
            lines.append(String(localized: "Over budget") + "  " + bound + budgetPercent(overBudget))
        }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private var usageHelp: String {
        guard let split, let amount else {
            return plan.map { String(localized: "Plan") + " " + budgetPercent($0) } ?? ""
        }
        let prefix = partial ? "≥" : ""
        return [
            date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)),
            String(localized: "Before reset") + "  " + prefix + budgetPercent(split.before),
            String(localized: "Reset") + "  " + split.reset.formatted(date: .omitted, time: .shortened),
            String(localized: "After reset") + "  " + budgetPercent(split.after),
            String(localized: "Total") + "  " + prefix + budgetPercent(amount)
        ].joined(separator: "\n")
    }
}

private struct UsageHistoryChart: View {
    let days: [DailyUsage]
    let openHistory: (() -> Void)?
    let layout: BudgetMenuLayout

    private func bar(_ amount: Double, label: String, color: Color, scale: Double) -> some View {
        VStack(spacing: 1) {
            Text(label).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.65)
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 19, height: max(2, amount * scale))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    var body: some View {
        let stacked = days.contains { $0.split != nil || $0.overBudget != nil }
        let columnHeight = stacked ? layout.scaled(88, 132) : layout.scaled(72, 116)
        let peak = max(1, days.compactMap(\.amount).max() ?? 0)
        // Each additional segment needs a label. All columns share the same scale.
        let scale = days.reduce(layout.scaled(36, 76) / peak) { scale, day in
            guard let amount = day.amount, amount > 0 else { return scale }
            let extra = (day.split == nil ? 0 : 1) + (day.overBudget == nil ? 0 : 1)
            return min(scale, (columnHeight - 44 - Double(extra * 16)) / amount)
        }
        VStack(alignment: .leading, spacing: layout.scaled(5, 9)) {
            HStack(spacing: 5) {
                Image(systemName: "chart.bar.fill").foregroundStyle(.secondary).accessibilityHidden(true)
                Text("Daily usage")
                Spacer()
                if let openHistory {
                    Button(action: openHistory) {
                        HStack(spacing: 3) {
                            Text("30 days")
                            Image(systemName: "arrow.up.right").accessibilityHidden(true)
                        }
                        .font(.caption.weight(.medium))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Open 30-day history")
                    .accessibilityLabel("Open 30-day history")
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .frame(width: 278)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(days) { day in
                    let today = day.date == days.last?.date
                    VStack(spacing: 2) {
                        if let amount = day.activeAmount, let label = day.historyLabel {
                            if let excess = day.overBudget, let plan = day.plan, let labels = day.overBudgetLabels {
                                bar(excess, label: labels.excess, color: .red, scale: scale).foregroundStyle(.red)
                                if plan > 0 {
                                    bar(plan, label: labels.within, color: .green, scale: scale).foregroundStyle(.green)
                                }
                            } else {
                                bar(amount, label: label, color: day.historyColor, scale: scale)
                            }
                            if let split = day.split, let before = day.beforeResetLabel {
                                bar(split.before, label: before, color: .secondary.opacity(0.55), scale: scale)
                            }
                        } else {
                            Text("–").padding(.bottom, 4)
                        }
                        HStack(spacing: 1) {
                            if day.split != nil {
                                Image(systemName: "arrow.clockwise").font(.system(size: 8, weight: .bold))
                            }
                            Text(day.date, format: .dateTime.weekday(.abbreviated))
                                .fontWeight(today ? .bold : .regular)
                        }
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(today ? Color.primary : Color.secondary)
                    }
                    .frame(width: 39, height: columnHeight, alignment: .bottom)
                    .overlay(alignment: .top) {
                        if let label = day.openingLabel {
                            Text(label)
                                .font(.system(size: 9))
                                .foregroundStyle(.primary.opacity(0.8))
                                .lineLimit(1).minimumScaleFactor(0.75)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                    .help(day.historyHelp)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(day.split != nil ? day.historyHelp :
                        day.date.formatted(.dateTime.month().day()) + ", " +
                        (day.historyLabel ?? String(localized: "No data")) + " " + day.historyHelp)
                }
            }
            .font(.system(size: 10))
            .frame(width: 278)
        }
    }
}

func budgetPercent(_ amount: Double) -> String {
    (amount / 100).formatted(.percent.precision(.fractionLength(0...2)))
}

func rate(_ value: Double) -> String {
    String(format: String(localized: "%@ pp/h"), paceNumber(value))
}

private func signedPoints(_ amount: Double) -> String {
    let sign = amount < 0 ? "−" : (amount > 0 ? "+" : "")
    let magnitude = abs(amount)
    let value = magnitude > 0 && magnitude < 0.01
        ? "<" + 0.01.formatted() : magnitude.formatted(.number.precision(.fractionLength(0...2)))
    return sign + value
}

extension WeeklyOutlook {
    func preferenceChange(from percent: Int) -> (label: String, color: Color, help: String)? {
        guard let daily = dailyIfStopped else { return nil }
        let difference = daily - Double(percent)
        guard difference != 0 else { return nil }
        let sign = difference > 0 ? "+" : "−"
        let help = String(format: String(localized: "If you stop now, you can use %@ per day from tomorrow until reset."),
                          budgetPercent(daily))
        return ("(" + sign + budgetPercent(abs(difference)) + ")", difference > 0 ? .green : .red, help)
    }
}

struct BudgetDetails: View {
    let budget: DailyBudget
    @Binding var percent: Int

    let layout: BudgetMenuLayout

    init(budget: DailyBudget, percent: Binding<Int>? = nil, layout: BudgetMenuLayout = .init()) {
        self.layout = layout
        self.budget = budget
        _percent = percent ?? .constant(Int(budget.preferred))
    }

    var sliderValue: Binding<Double> {
        Binding(get: { Double(percent) }, set: { value in
            let next = Int(value.rounded())
            if DailyBudgetSettings.range.contains(next), next != percent { percent = next }
        })
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            contents
            ScrollView(.vertical) { contents }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var contents: some View {
        Group {
            if budget.globalPlan != nil {
                globalDetails
            } else {
                ordinaryDetails
            }
        }
        .font(.system(size: 13)).monospacedDigit()
        .frame(width: 266)
        .padding(.horizontal, 12).padding(.top, layout.verticalInset)
    }

    private var globalDetails: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(budget.usageLabel)
                Spacer()
                Text(budget.summary)
            }
            if let original = budget.originalPace {
                HStack {
                    Text("Original pace")
                    Spacer()
                    Text(rate(original))
                }
            }
            if let week = budget.weekly {
                HStack {
                    Text("Weekly reset")
                    Spacer()
                    Text(week.reset, format: .dateTime.day().month(.abbreviated).hour().minute())
                }
            }
            Text("Global reset time may change. Your regular daily plan resumes automatically.")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ordinaryDetails: some View {
        VStack(spacing: layout.gap) {
            if let week = budget.weekly {
                if let forecast = BudgetForecast(budget: budget) {
                    BudgetForecastView(forecast: forecast, budget: budget, week: week, layout: layout)
                    Divider()
                }
                Text("Daily plan").font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: week.days.count > 7 ? layout.scaled(0, 2) : layout.scaled(1, 5)) {
                    ForEach(week.days) { day in
                        let today = day.id == week.days.first?.id
                        HStack(spacing: 6) {
                            Text(day.date, format: .dateTime.day().month(.abbreviated))
                            if today {
                                Text(budget.spendingReserve ? String(localized: "Reserve available") : String(localized: "Remaining"))
                                    .font(.caption).foregroundStyle(.secondary)
                            } else if day.weight < 1 {
                                Text(String(format: String(localized: "Until %@"), week.reset.formatted(.dateTime.hour().minute())))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Capsule().fill(.secondary.opacity(0.18))
                                .frame(width: 64, height: 5)
                                .overlay(alignment: .leading) {
                                    Capsule().fill(today ? Color(nsColor: budget.planColor()) : (day.weight < 1 ? Color.blue : Color.secondary))
                                        .frame(width: 64 * day.fraction)
                                        .opacity(today ? 1 : 0.65)
                                }
                                .accessibilityHidden(true)
                            let bound = today && budget.partial && !budget.spendingReserve ? "≤ " : ""
                            Text(bound + budgetPercent(day.amount))
                                .frame(minWidth: 60, alignment: .trailing)
                                .fontWeight(today ? .semibold : .regular)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.system(size: layout.scaled(11, 12)))
                .frame(maxHeight: .infinity, alignment: .top)
                Divider()
            } else {
                HStack {
                    Text("Current pace")
                    Spacer()
                    Text(budget.pace.map(rate) ?? "…")
                }.font(.caption).foregroundStyle(.secondary)
            }
            preferredControl
        }
    }

    private var preferredControl: some View {
        VStack(spacing: layout.verticalInset) {
            HStack(spacing: 5) {
                Text("Preferred daily budget")
                Spacer()
                if budget.adjusted {
                    Text("(−" + budgetPercent(budget.reduction) + ")")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.red)
                        .help(Text(String(format: String(localized: "Today’s plan is %@ based on the weekly balance until reset."), budgetPercent(budget.allowance))))
                }
                Text(budgetPercent(Double(percent))).fontWeight(.semibold)
            }
            .lineLimit(1).minimumScaleFactor(0.88).frame(height: 13)
            HStack(spacing: 7) {
                let range = DailyBudgetSettings.range
                Text((Double(range.lowerBound) / 100).formatted(.percent))
                Slider(value: sliderValue, in: Double(range.lowerBound)...Double(range.upperBound)) {
                    Text("Daily budget")
                }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(Text((Double(percent) / 100).formatted(.percent)))
                Text((Double(range.upperBound) / 100).formatted(.percent))
            }
            .font(.caption).foregroundStyle(.secondary)
            .frame(height: layout.buttonHeight)
        }
    }
}

struct BudgetPreview: View {
    let budget: DailyBudget
    let week: WeeklyOutlook
    @State private var selection: Double?

    var body: some View {
        let extra = min(week.available, selection ?? budget.remaining)
        GeometryReader { proxy in
            if proxy.size.width > 400 {
                HStack(spacing: 0) {
                    controls(extra).frame(width: 278).padding(.horizontal, 14)
                    Divider()
                    result(extra).padding(.horizontal, 14)
                }
            } else {
                VStack(spacing: 8) {
                    controls(extra)
                    result(extra)
                }.padding(.horizontal, 14)
            }
        }
        .font(.system(size: 12)).monospacedDigit()
        .padding(.bottom, 10)
    }

    private func controls(_ extra: Double) -> some View {
        let toGoal = min(week.available, max(0, budget.preferred - budget.spent))
        return VStack(spacing: 5) {
            HStack {
                Slider(value: Binding(get: { extra }, set: { selection = $0 }), in: 0...week.available) {
                    Text("What if I use more today?")
                }
                .labelsHidden().controlSize(.small)
                .accessibilityValue(Text(budgetPercent(extra)))
                Text(budgetPercent(extra)).fontWeight(.semibold).frame(minWidth: 54, alignment: .trailing)
            }
            HStack {
                Button("Stop now") { selection = 0 }
                Spacer()
                Button("Plan") { selection = nil }
                Spacer()
                if toGoal > 0 && budget.preferred - budget.spent <= week.available {
                    Button(String(format: String(localized: "Up to %@"), budgetPercent(budget.preferred))) {
                        selection = toGoal
                    }
                }
            }.buttonStyle(.link).font(.caption)
        }
    }

    private func result(_ extra: Double) -> some View {
        let projection = week.projection(extra: extra)
        return VStack(alignment: .leading, spacing: 4) {
            if extra == 0, week.dailyIfStopped != nil {
                HStack {
                    Text("If you stop now")
                    Spacer()
                    if let change = week.preferenceChange(from: Int(budget.preferred)) {
                        Text(change.label).foregroundStyle(change.color).help(Text(change.help))
                    }
                }
            } else if projection.borrowed >= 0.005 {
                let points = projection.borrowed.formatted(.number.precision(.fractionLength(0...2)))
                Text(String(format: String(localized: "%@ pp borrowed"), points))
            } else if projection.spare >= 0.005 {
                Text(String(format: String(localized: "%@ spare"), budgetPercent(projection.spare)))
            } else {
                Text("No borrowing")
            }
            HStack {
                if week.futureWeight < 1 {
                    let end = week.reset.formatted(.dateTime.day().month(.abbreviated).hour().minute())
                    Text(String(format: String(localized: "Until %@"), end))
                    Spacer()
                    Text(budgetPercent(projection.perDay * week.futureWeight))
                } else {
                    Text("Daily from tomorrow")
                    Spacer()
                    let daily = extra == 0 ? week.dailyIfStopped ?? projection.perDay : projection.perDay
                    Text("≈ " + budgetPercent(daily)).fontWeight(.semibold)
                }
            }
        }
        .font(.caption)
    }
}
