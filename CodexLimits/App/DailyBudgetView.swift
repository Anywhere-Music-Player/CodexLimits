import SwiftUI

extension DailyBudget {
    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    var forecast: String {
        if remaining == 0, let exhausted = points.first(where: { $0.spent >= allowance }) {
            return (partial ? "≤ " : "") + time(exhausted.date)
        }
        guard let depletion else {
            return pace == 0 ? "≥ " + time(interval.end) : "…"
        }
        if depletion.timeIntervalSince(now) >= 86400 {
            return "> " + Duration.seconds(86400).formatted(.units(allowed: [.hours], width: .abbreviated))
        }
        return "≈ " + depletion.formatted(date: Calendar.current.isDate(now, inSameDayAs: depletion)
                                         ? .omitted : .abbreviated, time: .shortened)
    }

    var summary: String {
        let format = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0...2))
        return String(format: String(localized: "%@ of %@"), (spent / 100).formatted(format),
                      (allowance / 100).formatted(format))
    }

    var targetLabel: String {
        String(format: String(localized: "To last until %@"), time(interval.end))
    }

    fileprivate var subtitle: String {
        if partial {
            return String(format: String(localized: "Since %@"), time(points[0].date))
        }
        guard let depletion, Calendar.current.isDate(now, inSameDayAs: depletion) else {
            return String(localized: "Daily budget")
        }
        return String(format: String(localized: "Until %@"), time(depletion))
    }

    var accessibilityLabel: String {
        var parts = [String(localized: "Daily budget"), summary]
        parts.append(planLabel)
        if let weekly { parts.append(String(localized: "Available today") + " " + percent(weekly.today)) }
        if partial || depletion != nil { parts.append(subtitle) }
        return parts.joined(separator: ", ")
    }

    var meterFraction: CGFloat {
        let limit = weekly?.limitToday ?? allowance
        return limit > 0 ? min(1, spent / limit) : 1
    }

    var planMarker: CGFloat? {
        guard let weekly, weekly.limitToday > allowance else { return nil }
        return allowance / weekly.limitToday
    }

    var planLabel: String {
        switch planStatus {
        case .reserveAvailable: String(localized: "Reserve available")
        case .usingReserve: String(localized: "Using reserve")
        case .shortfall: String(localized: "Weekly shortfall")
        case .wellBelow: String(localized: "Well below plan")
        case .onTrack: String(localized: "On track")
        case .above: String(localized: "Above plan")
        case .warning, .slowDown: String(localized: "Slow down")
        }
    }

    func planColor(text: Bool = false) -> NSColor {
        let deviation = planDeviation
        let status = planStatus
        return NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            func rgb(_ hex: Int) -> NSColor {
                NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                        blue: CGFloat(hex & 255) / 255, alpha: 1)
            }
            let lime = rgb(dark ? 0xA5F63B : 0x4B7600)
            let green = rgb(dark ? 0x36D783 : 0x00764A)
            let yellow = dark ? rgb(0xFFF532) : rgb(text ? 0x262626 : 0xFFEB00)
            let red = rgb(dark ? 0xFF635E : 0xC5252B)
            let orange = rgb(dark ? 0xFF962E : 0xAD4900)
            switch status {
            case .slowDown, .shortfall: return red
            case .warning, .reserveAvailable, .usingReserve: return orange
            case .above: return yellow
            case .wellBelow, .onTrack:
                let fraction = min(1, max(0, (deviation + 0.30) / 0.20))
                return lime.blended(withFraction: fraction, of: green) ?? green
            }
        }
    }

    private var reserveColor: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 1, green: 0.28, blue: 0.30, alpha: 1)
                : NSColor(srgbRed: 0.81, green: 0.07, blue: 0.13, alpha: 1)
        }
    }

    var statusCaption: NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 7, weight: .medium)
        let ink = spent >= allowance ? reserveColor : planColor(text: true)
        let caption = NSMutableAttributedString(
            string: weekly.map { percent(spent) + " / " + percent($0.limitToday) } ?? summary,
            attributes: [.font: font, .foregroundColor: ink])
        if let weekly {
            let left = (weekly.today / 100).formatted(.percent.precision(.fractionLength(0...2))
                .sign(strategy: .always(includingZero: false)))
            caption.append(NSAttributedString(string: " (" + left + ")",
                                              attributes: [.font: font, .foregroundColor: NSColor.labelColor]))
        }
        return caption
    }

    var statusWidth: CGFloat { max(66, ceil(statusCaption.size().width)) }

    func statusImage(beside usage: NSImage?, textSize: MenuBarTextSize) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: textSize.pointSize, weight: .semibold)
        let width = max(statusWidth, usage?.size.width ?? 0)
        let color = spent >= allowance ? NSColor(srgbRed: 0.98, green: 0.46, blue: 0.36, alpha: 1) : planColor()
        let meter = MenuBarPresentation.meter(width: width, fraction: meterFraction, color: color,
                                              font: font, marker: planMarker, extraColor: reserveColor)
        let daily = MenuBarPresentation.statusImage(title: meter, subtitle: statusCaption, dimsTitle: false)
        guard let usage else { return daily }
        let offset = width + 12
        let size = NSSize(width: offset + width, height: max(usage.size.height, daily.size.height))
        return NSImage(size: size, flipped: false) { _ in
            usage.draw(at: NSPoint(x: (width - usage.size.width) / 2, y: 0), from: .zero, operation: .sourceOver, fraction: 1)
            daily.draw(at: NSPoint(x: offset, y: 0), from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }
}

struct DailyBudgetMenu: View {
    @ObservedObject var state: AppState
    let initial: DailyBudget
    var details = false

    var body: some View {
        let budget = state.dailyBudget ?? initial
        if details {
            BudgetDetails(budget: budget)
        } else {
            DailyBudgetView(budget: budget, percent: $state.dailySettings.percent)
        }
    }

    @MainActor
    func detailsItem(defaults: UserDefaults = .standard) -> NSMenuItem {
        let title = String(localized: "Budget details")
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let content = NSHostingView(rootView: DailyBudgetMenu(state: state, initial: initial, details: true))
        item.view = BudgetDisclosureView(title: title, content: content, defaults: defaults)
        return item
    }

    @MainActor
    func menuItem() -> NSMenuItem {
        let item = NSMenuItem()
        let view = NSHostingView(rootView: self)
        view.setFrameSize(view.fittingSize)
        item.view = view
        return item
    }
}

// A custom menu view receives clicks without dismissing the menu. AppKit follows
// changes to its frame while tracking, so the rows below move with the disclosure.
@MainActor
final class BudgetDisclosureView: NSView {
    private static let key = "CodexLimits.budgetDetailsExpanded"
    private let defaults: UserDefaults
    private let content: NSView
    let button: NSButton
    private(set) var expanded: Bool

    override var isFlipped: Bool { true }

    init(title: String, content: NSView, defaults: UserDefaults) {
        self.content = content
        self.defaults = defaults
        expanded = (defaults.object(forKey: Self.key) as? Bool) ?? true
        button = NSButton(title: title, target: nil, action: nil)
        super.init(frame: .zero)
        autoresizingMask = [.width]
        button.target = self
        button.action = #selector(toggleDetails)
        button.isBordered = false
        button.alignment = .left
        button.imagePosition = .imageLeading
        button.font = .systemFont(ofSize: 13, weight: .medium)
        button.setAccessibilityLabel(title)
        addSubview(button)
        addSubview(content)
        setFrameSize(NSSize(width: max(306, content.fittingSize.width), height: 0))
        updateDisclosure()
    }

    required init?(coder: NSCoder) { nil }

    @objc private func toggleDetails() {
        expanded.toggle()
        defaults.set(expanded, forKey: Self.key)
        updateDisclosure()
    }

    private func updateDisclosure() {
        let symbol = expanded ? "chevron.down" : "chevron.right"
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        button.setAccessibilityExpanded(expanded)
        content.isHidden = !expanded
        resizeToFit()
        needsLayout = true
    }

    private func resizeToFit() {
        let height = 26 + (expanded ? ceil(content.fittingSize.height) : 0)
        if frame.height != height { setFrameSize(NSSize(width: frame.width, height: height)) }
    }

    override func layout() {
        super.layout()
        // A slider change can move the current pace row into the details section.
        resizeToFit()
        button.frame = NSRect(x: 12, y: 0, width: bounds.width - 24, height: 26)
        if expanded {
            content.frame = NSRect(x: 0, y: 26, width: bounds.width, height: bounds.height - 26)
        }
    }
}

struct DailyBudgetView: View {
    let budget: DailyBudget
    private var accent: Color { Color(nsColor: budget.planColor()) }
    private var ink: Color { Color(nsColor: budget.planColor(text: true)) }
    @Binding var percent: Int

    init(budget: DailyBudget, percent: Binding<Int>? = nil) {
        self.budget = budget
        _percent = percent ?? .constant(Int(budget.allowance))
    }

    var sliderValue: Binding<Double> {
        Binding(get: { Double(percent) }, set: { value in
            let next = Int(value.rounded())
            if DailyBudgetSettings.range.contains(next), next != percent { percent = next }
        })
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Daily budget")
                if let day = budget.cycleDay {
                    Text(String(format: String(localized: "Day %@"), day.formatted()))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(budget.summary).foregroundStyle(ink)
            }.fontWeight(.semibold)
            HStack(spacing: 7) {
                let range = DailyBudgetSettings.range
                Text((Double(range.lowerBound) / 100).formatted(.percent))
                Slider(value: sliderValue, in: Double(range.lowerBound)...Double(range.upperBound)) {
                    Text("Daily budget")
                }
                .labelsHidden()
                .controlSize(.small).tint(accent)
                .accessibilityValue(Text((Double(percent) / 100).formatted(.percent)))
                Text((Double(range.upperBound) / 100).formatted(.percent))
            }
            .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 5) {
                Capsule().fill(accent).frame(width: 17, height: 2)
                Text("Remaining")
                if budget.partial { Text(budget.subtitle) }
                Path { p in
                    p.move(to: .zero)
                    p.addLine(to: CGPoint(x: 18, y: 0))
                }.stroke(style: StrokeStyle(lineWidth: 2, dash: [4, 3])).frame(width: 18, height: 1)
                Text("Plan")
                Spacer()
                Text(budget.planLabel).fontWeight(.semibold).foregroundStyle(ink)
            }.font(.caption).foregroundStyle(.secondary)
            chart
            HStack {
                axisLabel(budget.interval.start)
                Spacer()
                axisLabel(budget.interval.end)
            }
            .overlay {
                axisLabel(budget.noon)
            }
            .font(.caption).foregroundStyle(.secondary)
            Divider()
            if let outlook = budget.weekly {
                WeeklyOutlookView(value: outlook, budget: budget)
            } else {
                BudgetPaceView(budget: budget)
            }
        }
        .font(.system(size: 13)).monospacedDigit()
        .fixedSize(horizontal: true, vertical: true)
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func axisLabel(_ date: Date) -> some View {
        VStack(spacing: 1) {
            Text(date, style: .time)
            Text(date, format: .dateTime.day().month(.abbreviated))
                .font(.system(size: 9))
        }
    }

    private var chart: some View {
        Canvas { context, size in
            let label = context.resolve(Text(budget.chartLabel).font(.caption.bold()).foregroundColor(ink))
            let labelSize = label.measure(in: size)
            let top = ceil(labelSize.height) + 10
            let rect = CGRect(x: 5, y: top, width: size.width - 10, height: size.height - top - 5)
            let points = budget.chartPoints().map {
                CGPoint(x: rect.minX + $0.x * rect.width, y: rect.maxY - $0.y * rect.height)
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
                    let b = points[index + 1]
                    let y = a.y + (b.y - a.y) * (edge - a.x) / (b.x - a.x)
                    bottom = min(bottom, y - 6)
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
            let boundary = min(rect.maxY, rect.minY + rect.height * budget.reserveBoundary / budget.chartScale)
            let over = budget.spent >= budget.allowance
            let gridLines = over ? [rect.minY, zero] : [rect.minY, rect.midY, zero]
            for y in gridLines {
                var grid = Path()
                grid.move(to: CGPoint(x: rect.minX, y: y))
                grid.addLine(to: CGPoint(x: rect.maxX, y: y))
                background.stroke(grid, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
            }
            if over {
                background.fill(Path(CGRect(x: rect.minX, y: zero, width: rect.width, height: boundary - zero)),
                                with: .color(.orange.opacity(0.12)))
                background.fill(Path(CGRect(x: rect.minX, y: boundary, width: rect.width, height: rect.maxY - boundary)),
                                with: .color(.red.opacity(0.16)))
                let marker = background.resolve(Text("0%").font(.system(size: 9).bold()).foregroundColor(.secondary))
                background.draw(marker, at: CGPoint(x: rect.minX + 2, y: zero - 2), anchor: .bottomLeading)
            }
            var plan = Path()
            plan.move(to: CGPoint(x: rect.minX, y: rect.minY))
            plan.addLine(to: CGPoint(x: rect.maxX, y: zero))
            background.stroke(plan, with: .color(.secondary), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            var line = Path()
            line.addLines(points)
            var area = line
            area.addLine(to: CGPoint(x: last.x, y: zero))
            area.addLine(to: CGPoint(x: first.x, y: zero))
            area.closeSubpath()
            let style = StrokeStyle(lineWidth: 2.5, lineJoin: .round)
            if over {
                // Clip by budget thresholds so a single large charge can cross both bands.
                func segment(_ start: CGFloat, _ end: CGFloat, _ color: Color) {
                    guard end > start else { return }
                    var layer = context
                    layer.clip(to: Path(CGRect(x: 0, y: start, width: size.width, height: end - start)))
                    layer.stroke(line, with: .color(color), style: style)
                }
                segment(0, zero, budget.spent == budget.allowance ? accent : .secondary)
                segment(zero, boundary, .orange)
                segment(boundary, size.height, .red)
            } else {
                context.fill(area, with: .color(accent.opacity(0.10)))
                context.stroke(line, with: .color(accent), style: style)
            }
            context.fill(Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)), with: .color(accent))
            context.draw(label, at: CGPoint(x: space.midX, y: bottom), anchor: .bottom)
        }
        .frame(minWidth: 278, idealWidth: 278)
        .frame(height: 110)
        .accessibilityLabel(budget.accessibilityLabel)
    }

}

extension WeeklyOutlook {
    var reserveLabel: String {
        (balance / 100).formatted(.percent.precision(.fractionLength(0...2))
            .sign(strategy: .always(includingZero: false)))
    }
}

private func percent(_ amount: Double) -> String {
    (amount / 100).formatted(.percent.precision(.fractionLength(0...2)))
}

private struct BudgetPaceView: View {
    let budget: DailyBudget
    private var ink: Color { Color(nsColor: budget.planColor(text: true)) }

    private func rate(_ value: Double?, upperBound: Bool = false) -> some View {
        Text(value.map {
            (upperBound ? "≤ " : "") + String(format: String(localized: "%@ pp/h"), $0.formatted(.number.precision(.fractionLength(2))))
        } ?? "…").fontWeight(.semibold)
    }

    var current: some View {
        HStack {
            Text("Current pace")
            if budget.paceTooFast { Text("Too fast").font(.caption.bold()) }
            Spacer()
            rate(budget.pace)
        }
        .foregroundStyle(budget.paceTooFast ? ink : Color.primary)
    }

    var body: some View {
        if budget.weekly?.hasShortfall != false { current }
        HStack {
            Text(budget.targetLabel)
            Spacer()
            rate(budget.target, upperBound: budget.partial)
        }
        HStack {
            Text("Lasts until")
            Spacer()
            Text(budget.forecast).bold()
        }.foregroundStyle(ink)
    }
}

private struct WeeklyOutlookView: View {
    let value: WeeklyOutlook
    let budget: DailyBudget

    private var countdown: String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: max(60, value.reset.timeIntervalSince(budget.now))) ?? ""
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                if budget.spent > budget.allowance {
                    Text("Over budget")
                    Spacer()
                    Text((budget.partial ? "≥ " : "") + percent(budget.spent - budget.allowance))
                        .foregroundStyle(Color(nsColor: budget.planColor(text: true)))
                } else {
                    Text("Daily budget left")
                    Spacer()
                    Text((budget.partial && budget.remaining > 0 ? "≤ " : "") + percent(budget.remaining))
                }
            }
            HStack {
                Text("Weekly reserve")
                Spacer()
                Text((budget.partial && budget.remaining > 0 ? "≥ " : "") + value.reserveLabel)
                    .foregroundStyle(value.balance < 0 ? Color.red : Color.primary)
            }
            HStack {
                if value.reset < budget.interval.end {
                    Text(String(format: String(localized: "Until %@"), value.reset.formatted(date: .omitted, time: .shortened)))
                } else {
                    Text("Available today")
                }
                Spacer()
                Text(percent(value.today))
                    .foregroundStyle(value.today > 0 ? Color.primary : Color.red)
            }
            .font(.system(size: 15, weight: .bold))
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            if value.hasShortfall {
                HStack {
                    Text("Daily from tomorrow")
                    Spacer()
                    Text("≈ " + percent(value.perDay)).bold()
                }.foregroundStyle(.red)
            } else {
                BudgetPaceView(budget: budget).current
            }
            Divider()
            HStack {
                Text(String(format: String(localized: "Left %@"), percent(value.available)))
                Spacer()
                Text("Until reset")
                Text(countdown)
            }.font(.caption).foregroundStyle(.secondary)
            .help(value.reset.formatted(date: .abbreviated, time: .shortened))
        }
    }
}

private struct BudgetDetails: View {
    let budget: DailyBudget

    var body: some View {
        VStack(spacing: 7) {
            BudgetPaceView(budget: budget)
            if let week = budget.weekly {
                Divider()
                HStack {
                    Text("Total today")
                    Spacer()
                    Text((budget.partial ? "≥ " : "") + percent(week.limitToday)).bold()
                }
                HStack {
                    Text("Reserved for later")
                    Spacer()
                    Text(percent(week.futureCost))
                }
                Divider()
                HStack {
                    Text("Scheduled reset")
                    Spacer()
                    Text(week.reset.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                }
                HStack {
                    Text("At average pace")
                    Spacer()
                    Text(week.exhaustion.map { end in
                        end >= week.reset ? String(localized: "Until reset") :
                            "≈ " + end.formatted(.dateTime.weekday(.abbreviated).hour().minute())
                    } ?? (week.projectedBalance == nil ? "…" : String(localized: "Until reset")))
                }.foregroundStyle(.secondary)
                HStack {
                    Text("Projected at reset")
                    Spacer()
                    if let balance = week.projectedBalance {
                        Text("≈ " + (balance / 100).formatted(.percent.precision(.fractionLength(0...2))
                            .sign(strategy: .always(includingZero: false))))
                            .foregroundStyle(balance < 0 ? Color.red : Color.primary)
                    } else {
                        Text("…")
                    }
                }.fontWeight(.semibold)
            }
        }
        .font(.system(size: 13)).monospacedDigit()
        .frame(minWidth: 278, maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.top, 5).padding(.bottom, 10)
    }
}
