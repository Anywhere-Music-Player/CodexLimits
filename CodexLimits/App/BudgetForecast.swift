import SwiftUI

/// Weekly percentages at known readings or projected calendar boundaries.
struct BudgetForecast {
    struct Point {
        let date: Date
        let remaining: Double
    }

    let recorded: [Point]
    let preferred: [Point]
    let planned: [Point]
    let runsOut: Date?
    let reset: Date
    let balance: Double

    init?(budget: DailyBudget) {
        guard budget.globalPlan == nil, let week = budget.weekly else { return nil }
        reset = week.reset
        balance = week.balance
        let current = Point(date: budget.now, remaining: week.available)
        var past: [Point] = []
        if budget.reset == nil && !budget.partial {
            // A daily opening is a sample. Stop at a gap or the most recent refill.
            let days = budget.usage.suffix(budget.cycleDay ?? budget.usage.count)
            for day in days.dropLast().reversed() {
                guard let opening = day.openingRemaining, !day.partial || day.split != nil else { break }
                past.append(Point(date: day.split?.reset ?? day.date, remaining: opening))
                if day.split != nil { break }
            }
            past.reverse()
        }
        for reading in budget.points where reading.date < budget.now {
            past.append(Point(date: reading.date,
                              remaining: min(100, week.available + budget.spent - reading.spent)))
        }
        recorded = past + [current]

        // The forecast spends only the unused part of today's quota by midnight.
        // Later days use their real durations and the final day ends at reset.
        var goal = [current]
        var plan = [current]
        var depletion: Date? = week.available == 0 ? budget.now : nil
        for (index, day) in week.days.enumerated() {
            let end = index + 1 < week.days.count ? week.days[index + 1].date : week.reset
            let allocation = index == 0 ? week.today : week.perDay * day.weight
            plan.append(Point(date: end, remaining: max(0, plan.last!.remaining - allocation)))
            guard depletion == nil else { continue }
            let cost = index == 0 ? max(0, budget.preferred - budget.spent) : budget.preferred * day.weight
            let last = goal.last!
            if cost > 0 && cost >= last.remaining {
                let date = last.date.addingTimeInterval(end.timeIntervalSince(last.date) * last.remaining / cost)
                goal.append(Point(date: date, remaining: 0))
                depletion = date
            } else {
                goal.append(Point(date: end, remaining: last.remaining - cost))
            }
        }
        preferred = goal
        planned = plan
        runsOut = depletion
    }

    var early: String? {
        guard let runsOut, runsOut < reset else { return nil }
        let minutes = Int(reset.timeIntervalSince(runsOut) / 60)
        if minutes == 0 { return "<1m" }
        let hours = minutes / 60
        let days = hours / 24
        return [days > 0 ? "\(days)d" : nil, hours % 24 > 0 ? "\(hours % 24)h" : nil,
                minutes % 60 > 0 ? "\(minutes % 60)m" : nil].compactMap { $0 }.joined(separator: " ")
    }
}

struct BudgetForecastView: View {
    let forecast: BudgetForecast
    let budget: DailyBudget
    let week: WeeklyOutlook
    let layout: BudgetMenuLayout

    private var deficit: Bool { forecast.balance < 0 }
    private var goal: String { budgetPercent(budget.preferred) + "/day" }
    private var plan: String {
        if week.futureWeight == 0 { return String(localized: "Today’s plan") }
        let value = budgetPercent(week.perDay) + "/day"
        return budget.remaining == 0 ? String(localized: "From tomorrow") + " · " + value : value
    }

    private func key(_ title: String, _ color: Color, dashed: Bool = false) -> some View {
        HStack(spacing: 3) {
            Path { p in
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: 12, y: 0))
            }.stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [3, 2] : []))
                .frame(width: 12, height: 1)
            Text(title)
        }
    }

    var body: some View {
        VStack(spacing: layout.gap) {
            HStack {
                Text("Forecast until reset").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(week.reset, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(height: 23)
            HStack {
                Text(String(format: String(localized: "%@ at %@"),
                            deficit ? String(localized: "Shortfall") : String(localized: "Weekly reserve"), goal))
                Spacer()
                let sign = deficit ? "−" : (forecast.balance > 0 ? "+" : "")
                let magnitude = abs(forecast.balance)
                Text(sign + (magnitude > 0 && magnitude < 0.005 ? "<" + budgetPercent(0.01) : budgetPercent(magnitude)))
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(deficit ? Color.red : .green)
            }.frame(height: 18)
            HStack(spacing: 2) {
                key(String(localized: "Recorded"), .blue)
                Spacer(minLength: 2)
                if week.available > 0 {
                    if deficit {
                        key(goal, .red, dashed: true)
                        Spacer(minLength: 2)
                    }
                    key(deficit ? plan : goal, .green)
                }
            }.font(.system(size: 10)).foregroundStyle(.secondary).frame(height: 13)
            chart
            let start = forecast.recorded.first?.date ?? budget.now
            BudgetChartAxis(start: start, middle: start.addingTimeInterval(week.reset.timeIntervalSince(start) / 2),
                            end: week.reset)
                .padding(.leading, 23)
            if budget.dailySavingsRow != nil || week.available == 0 {
                outcome.frame(height: 16)
            }
            HStack {
                Text("Current pace")
                Spacer()
                Text(budget.pace.map(rate) ?? "…").fontWeight(.semibold)
            }.font(.system(size: 13)).frame(height: 16)
        }
        .font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private var outcome: some View {
        if week.available == 0 {
            Text("Weekly balance exhausted").fontWeight(.semibold).foregroundStyle(.red)
        } else if deficit, let early = forecast.early, let end = forecast.runsOut {
            HStack {
                Text(String(format: String(localized: "Runs out %@ early"), early))
                Spacer()
                Text(end, format: .dateTime.day().month(.abbreviated).hour().minute())
            }
            .fontWeight(.semibold).foregroundStyle(.red)
            .padding(.horizontal, 6)
            .background { RoundedRectangle(cornerRadius: 6).fill(Color.red.opacity(0.09)).padding(.vertical, -3) }
            .accessibilityElement(children: .combine)
        } else {
            HStack {
                Text("Lasts until")
                Spacer()
                Text(week.reset, format: .dateTime.day().month(.abbreviated).hour().minute())
            }.fontWeight(.semibold).foregroundStyle(.green)
        }
    }

    private var chart: some View {
        Canvas { context, size in
            guard let first = forecast.recorded.first, let current = forecast.recorded.last else { return }
            let rect = CGRect(x: 28, y: layout.plotTop, width: size.width - 33, height: size.height - layout.plotTop - 5)
            let duration = max(1, forecast.reset.timeIntervalSince(first.date))
            func point(_ value: BudgetForecast.Point) -> CGPoint {
                CGPoint(x: rect.minX + rect.width * value.date.timeIntervalSince(first.date) / duration,
                        y: rect.maxY - rect.height * value.remaining / 100)
            }
            func label(_ text: String, x: CGFloat, y: CGFloat, anchor: UnitPoint) {
                context.draw(Text(text).font(.system(size: 9, weight: .medium)).foregroundColor(.secondary),
                             at: CGPoint(x: x, y: y), anchor: anchor)
            }
            for value in [0.0, 50, 100] {
                let y = rect.maxY - rect.height * value / 100
                var grid = Path()
                grid.move(to: CGPoint(x: rect.minX, y: y))
                grid.addLine(to: CGPoint(x: rect.maxX, y: y))
                context.stroke(grid, with: .color(.secondary.opacity(0.28)), lineWidth: 1)
                label(budgetPercent(value), x: rect.minX - 3, y: y, anchor: .trailing)
            }
            func draw(_ series: [BudgetForecast.Point], color: Color, dashed: Bool = false) {
                guard let start = series.first, let end = series.last else { return }
                var path = Path()
                path.move(to: point(start))
                for sample in series.dropFirst() { path.addLine(to: point(sample)) }
                context.stroke(path, with: .color(color),
                               style: StrokeStyle(lineWidth: dashed ? 1.5 : 2, dash: dashed ? [3, 3] : []))
                let p = point(end)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(color))
            }
            if week.available > 0 {
                draw(deficit ? forecast.planned : forecast.preferred, color: .green)
                if deficit { draw(forecast.preferred, color: .red, dashed: true) }
            }
            draw(forecast.recorded, color: .blue)
            let now = point(current)
            // The lines descend. Prefer the clear side of the current point and
            // keep the percentage off the horizontal grid as the chart resizes.
            let below = now.y < rect.minY + 18 || (now.x > rect.maxX - 45 && now.y < rect.maxY - 18)
            let value = Text(budgetPercent(current.remaining)).font(.system(size: 9, weight: .medium)).foregroundColor(.blue)
            let resolved = context.resolve(value)
            let halfWidth = resolved.measure(in: size).width / 2
            let preferredX = now.x + (below ? -1 : 1) * (halfWidth + 4)
            let labelX = min(rect.maxX - halfWidth, max(rect.minX + halfWidth, preferredX))
            var labelY = now.y + (below ? 12 : -10)
            if abs(labelY - rect.midY) < 7 { labelY = rect.midY + (below ? 7 : -7) }
            context.draw(resolved, at: CGPoint(x: labelX, y: labelY), anchor: .center)
        }
        .frame(height: layout.chartHeight)
        .accessibilityLabel(String(localized: "Forecast until reset"))
        .accessibilityValue(budgetPercent(week.available))
    }
}
