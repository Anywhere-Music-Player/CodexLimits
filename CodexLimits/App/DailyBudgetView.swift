import SwiftUI

extension DailyBudget {
    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    var forecast: String {
        guard !partial else { return "–" }
        if remaining == 0, let exhausted = points.first(where: { $0.spent >= allowance }) {
            return time(exhausted.date)
        }
        guard let depletion else { return "–" }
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
        if let planLabel { parts.append(planLabel) }
        if partial || depletion != nil { parts.append(subtitle) }
        return parts.joined(separator: ", ")
    }

    var meterFraction: CGFloat { min(1, max(0, spent / allowance)) }

    var planLabel: String? {
        switch planStatus {
        case .wellBelow: String(localized: "Well below plan")
        case .onTrack: String(localized: "On track")
        case .above: String(localized: "Above plan")
        case .slowDown: String(localized: "Slow down")
        case .unknown: nil
        }
    }

    func planColor(text: Bool = false) -> NSColor {
        let status = planStatus
        guard status != .unknown else { return .systemBlue }
        let deviation = planDeviation
        let exhausted = remaining == 0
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
            if exhausted { return red }
            // Blend around each boundary, keeping a solid yellow warning band.
            func blend(_ start: NSColor, _ end: NSColor, from: Double, to: Double) -> NSColor {
                let fraction = min(1, max(0, (deviation - from) / (to - from)))
                return start.blended(withFraction: fraction, of: end) ?? end
            }
            if deviation < 0 { return blend(lime, green, from: -0.30, to: -0.10) }
            if deviation < 0.12 { return blend(green, yellow, from: 0.02, to: 0.08) }
            return blend(yellow, red, from: 0.16, to: 0.24)
        }
    }

    func statusImage(beside usage: NSImage?, textSize: MenuBarTextSize) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: textSize.pointSize, weight: .semibold)
        let meter = MenuBarPresentation.meter(width: 32, fraction: meterFraction, color: planColor(), font: font)
        let caption = NSAttributedString(string: summary,
                                         attributes: MenuBarPresentation.captionAttributes(color: planColor(text: true)))
        let daily = MenuBarPresentation.statusImage(title: meter, subtitle: caption, dimsTitle: false)
        guard let usage else { return daily }
        let offset = usage.size.width + 10
        let size = NSSize(width: offset + daily.size.width, height: max(usage.size.height, daily.size.height))
        return NSImage(size: size, flipped: false) { _ in
            usage.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
            daily.draw(at: NSPoint(x: offset, y: 0), from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }
}

struct DailyBudgetMenu: View {
    @ObservedObject var state: AppState
    let initial: DailyBudget

    var body: some View {
        DailyBudgetView(budget: state.dailyBudget ?? initial, percent: $state.dailySettings.percent)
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
                if let label = budget.planLabel {
                    Text(label).fontWeight(.semibold).foregroundStyle(ink)
                }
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
            HStack {
                Text("Current pace")
                Spacer()
                rate(budget.pace)
            }
            HStack {
                Text(budget.targetLabel)
                Spacer()
                rate(budget.target)
            }
            HStack {
                Text("Lasts until")
                Spacer()
                Text(budget.forecast).bold()
            }.foregroundStyle(ink)
            if let outlook = budget.weekly {
                Divider()
                WeeklyOutlookView(value: outlook, now: budget.now)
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

    private func rate(_ value: Double?) -> some View {
        Text(value.map {
            String(format: String(localized: "%@ pp/h"), $0.formatted(.number.precision(.fractionLength(2))))
        } ?? "–").fontWeight(.semibold)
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
            for y in [rect.minY, rect.midY, rect.maxY] {
                var grid = Path()
                grid.move(to: CGPoint(x: rect.minX, y: y))
                grid.addLine(to: CGPoint(x: rect.maxX, y: y))
                background.stroke(grid, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
            }
            var plan = Path()
            plan.move(to: CGPoint(x: rect.minX, y: rect.minY))
            plan.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            background.stroke(plan, with: .color(.secondary), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            var line = Path()
            line.addLines(points)
            var area = line
            area.addLine(to: CGPoint(x: last.x, y: rect.maxY))
            area.addLine(to: CGPoint(x: first.x, y: rect.maxY))
            area.closeSubpath()
            context.fill(area, with: .color(accent.opacity(0.10)))
            context.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)), with: .color(accent))
            context.draw(label, at: CGPoint(x: space.midX, y: bottom), anchor: .bottom)
        }
        .frame(minWidth: 278, idealWidth: 278)
        .frame(height: 110)
        .accessibilityLabel(budget.accessibilityLabel)
    }

}

private struct WeeklyOutlookView: View {
    let value: WeeklyOutlook
    let now: Date

    @Environment(\.colorScheme) private var scheme

    private var tone: Color {
        if scheme == .dark { return value.balance >= 0 ? .green : .orange }
        return value.balance >= 0 ? Color(red: 0.02, green: 0.42, blue: 0.23)
            : Color(red: 0.64, green: 0.25, blue: 0.02)
    }

    private func percent(_ amount: Double) -> String {
        (amount / 100).formatted(.percent.precision(.fractionLength(0...2)))
    }

    private var countdown: String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: max(60, value.reset.timeIntervalSince(now))) ?? ""
    }

    private var forecast: String {
        guard let end = value.exhaustion else { return "–" }
        if end >= value.reset { return String(localized: "Until reset") }
        if end <= now { return percent(0) }
        return "≈ " + end.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private var balance: String {
        let amount = abs(value.balance).formatted(.number.precision(.fractionLength(0...2)))
        let format = value.balance >= 0 ? String(localized: "%@ pp spare") : String(localized: "%@ pp short")
        return String(format: format, amount)
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Until reset")
                Spacer()
                Text(countdown).foregroundStyle(.secondary)
            }
            .fontWeight(.semibold)
            .help(value.reset.formatted(date: .abbreviated, time: .shortened))
            VStack(spacing: 7) {
                HStack {
                    if value.balance >= 0 {
                        Label("On track", systemImage: "checkmark")
                    } else {
                        Label("Slow down", systemImage: "arrow.down.right")
                    }
                    Spacer()
                    Text(balance)
                }
                .foregroundStyle(tone).fontWeight(.semibold)
                GeometryReader { proxy in
                    let scale = proxy.size.width / max(100, value.needed)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.secondary.opacity(0.18))
                        Capsule().fill(tone).frame(width: value.available * scale)
                        Capsule().fill(.primary).frame(width: 2, height: 12)
                            .offset(x: max(0, min(proxy.size.width - 2, value.needed * scale - 1)))
                    }
                    .frame(height: 7)
                }
                .frame(height: 7)
                .accessibilityHidden(true)
                HStack {
                    Text(String(format: String(localized: "Left %@"), percent(value.available)))
                    Spacer()
                    Text(String(format: String(localized: "Plan needs %@"), percent(value.needed)))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(9)
            .background(tone.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
            HStack {
                Text("Per day")
                Spacer()
                Text("≈ " + percent(value.perDay)).fontWeight(.semibold)
            }
            HStack {
                Text("More today")
                Spacer()
                Text((value.estimated ? "≈ " : "") + percent(value.today)).foregroundStyle(tone)
            }.fontWeight(.semibold)
            HStack {
                Text("At average pace")
                Spacer()
                Text(forecast).fontWeight(.medium)
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}
