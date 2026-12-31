import AppKit
import SwiftUI
import WidgetKit
import ServiceManagement

private enum DashboardTheme {
    static let backgroundTop = adaptive(
        light: nsColor(0.97, 0.995, 0.98),
        dark: nsColor(0.02, 0.11, 0.15)
    )
    static let backgroundBottom = adaptive(
        light: nsColor(0.84, 0.96, 0.90),
        dark: nsColor(0.005, 0.025, 0.04)
    )
    static let panelTop = adaptive(
        light: nsColor(1.00, 1.00, 1.00, 0.97),
        dark: nsColor(0.055, 0.18, 0.18, 0.98)
    )
    static let panelBottom = adaptive(
        light: nsColor(0.91, 0.97, 0.93, 0.97),
        dark: nsColor(0.025, 0.095, 0.12, 0.98)
    )
    static let border = adaptive(
        light: nsColor(0.04, 0.34, 0.27, 0.24),
        dark: nsColor(0.18, 0.75, 0.66, 0.34)
    )
    static let text = adaptive(
        light: nsColor(0.02, 0.12, 0.14, 0.98),
        dark: nsColor(1.00, 1.00, 1.00, 0.98)
    )
    static let secondaryText = adaptive(
        light: nsColor(0.20, 0.34, 0.35, 0.72),
        dark: nsColor(0.72, 0.84, 0.82, 0.72)
    )
    static let accent = adaptive(
        light: nsColor(0.06, 0.76, 0.22),
        dark: nsColor(0.39, 0.95, 0.26)
    )
    static let warning = adaptive(
        light: nsColor(1.00, 0.49, 0.04),
        dark: nsColor(1.00, 0.58, 0.08)
    )
    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? dark
                : light
        })
    }

    private static func nsColor(
        _ red: CGFloat,
        _ green: CGFloat,
        _ blue: CGFloat,
        _ alpha: CGFloat = 1
    ) -> NSColor {
        NSColor(
            calibratedRed: red,
            green: green,
            blue: blue,
            alpha: alpha
        )
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case menuBar
    case dailyUsage
    case themes
    case colors
    case account
    case about

    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .menuBar: String(localized: "Menu bar")
        case .dailyUsage: String(localized: "Daily usage")
        case .themes: String(localized: "Themes")
        case .colors: String(localized: "Usage colors")
        case .account: String(localized: "Account")
        case .about: String(localized: "About")
        }
    }
    var tint: Color {
        switch self {
        case .general: .indigo
        case .menuBar: .blue
        case .dailyUsage: .teal
        case .themes: .purple
        case .colors: .pink
        case .account: .green
        case .about: .teal
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .menuBar: "menubar.rectangle"
        case .dailyUsage: "chart.bar.fill"
        case .themes: "square.grid.2x2"
        case .colors: "paintpalette"
        case .account: "person.crop.circle"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var state: AppState
    @ObservedObject private var launchAtLogin = LaunchAtLogin.shared
    @State private var refreshMinutes = RefreshIntervalSettings.currentMinutes
    @Binding var selectedSection: SettingsSection?
    @State private var previewDark = false
    @State private var colorSettings = UsageColorSettingsStore.current

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selectedSection) { section in
                Label {
                    Text(section.title)
                        .foregroundStyle(selectedSection == section || colorScheme == .dark ? Color.white : .primary)
                } icon: {
                    Image(systemName: section.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(section.tint.gradient, in: RoundedRectangle(cornerRadius: 6))
                }
                .tag(section)
            }
            .listStyle(.sidebar)
            .navigationTitle("SwiftCodexLimits")
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            settingsContent
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle((selectedSection ?? .general).title)
        }
        .frame(minWidth: 820, minHeight: 560)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
        .onAppear { launchAtLogin.refresh() }
    }

    private var settingsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text((selectedSection ?? .general).title)
                    .font(.system(size: 26, weight: .bold))
                selectedSettingsContent
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var selectedSettingsContent: some View {
        switch selectedSection ?? .general {
        case .general:
            dashboardHeader
            resetCreditsPanel
            launchAtLoginPanel
            automationPanel
        case .menuBar:
            menuBarPanel
        case .dailyUsage:
            TimelineView(.everyMinute) { _ in
                MonthlyUsageView(days: state.monthlyUsage(at: Date()), tracking: state.dailySettings.enabled)
            }
        case .themes:
            widgetPanel
        case .colors:
            colorSettingsPanel
        case .account:
            accountPanel
        case .about:
            AboutView()
        }
    }

    private var menuBarPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Preview").font(.headline)
            HStack {
                Spacer()
                if state.isMenuBarItemVisible {
                    ResetNoticesPreview(menu: state.publicResetMenu, expiry: state.resetExpiry,
                                        textSize: state.menuBarTextSize, usage: usagePreview)
                }
                Spacer()
            }
            .frame(height: 40)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var usagePreview: NSImage? {
        guard let snapshot = state.snapshot, snapshot.primaryWindow != nil || snapshot.secondaryWindow != nil,
              state.showsPercentagesInMenuBar || state.showsProgressInMenuBar else {
            return state.dailyBudget?.statusImage(beside: nil, textSize: state.menuBarTextSize, displayScale: displayScale)
        }
        let updated = String(localized: "usage.updated").trimmingCharacters(in: .whitespacesAndNewlines)
        let time = snapshot.fetchedAt.formatted(date: .omitted, time: .shortened)
        let caption = NSAttributedString(string: "\(updated) \(time)", attributes: MenuBarPresentation.captionAttributes())
        return MenuBarPresentation.usageImage(
            windows: [snapshot.primaryWindow, snapshot.secondaryWindow].compactMap { $0 },
            showsPercentages: state.showsPercentagesInMenuBar, showsProgress: state.showsProgressInMenuBar,
            textSize: state.menuBarTextSize, subtitle: caption, dimsTitle: false, daily: state.dailyBudget,
            displayScale: displayScale
        )
    }

    private var dashboardHeader: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                Text("SwiftCodexLimits")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))

                HStack(spacing: 7) {
                    Circle()
                        .fill(state.usageStatus.needsAttention ? Color.red : DashboardTheme.accent)
                        .frame(width: 7, height: 7)
                    Text("codex")
                        .foregroundStyle(DashboardTheme.accent)
                    Text("•")
                    Text("auto")
                    Text("•")
                    Text(updatedStatus)
                        .foregroundStyle(state.usageStatus.needsAttention ? Color.red : DashboardTheme.secondaryText)
                        .lineLimit(1)
                }
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(DashboardTheme.secondaryText)
            }

            Spacer(minLength: 16)
            refreshButton
        }
    }

    private var refreshButton: some View {
        Button {
            Task { await state.refresh() }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Image(systemName: "arrow.clockwise")
                        .opacity(state.isRefreshing ? 0 : 1)
                    if state.isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                            .tint(DashboardTheme.accent)
                    }
                }
                .frame(width: 16, height: 16)

                Text(state.isRefreshing ? "Refreshing" : "Refresh")
                    .lineLimit(1)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .frame(width: 112, height: 36)
            .background(
                Capsule()
                    .fill(DashboardTheme.accent.opacity(0.13))
            )
            .overlay {
                Capsule()
                    .stroke(DashboardTheme.accent.opacity(0.34), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(state.isRefreshing)
    }

    private var updatedStatus: String {
        if let message = state.usageStatus.message { return "! \(message)" }
        if let fetchedAt = state.snapshot?.fetchedAt {
            return "updated \(fetchedAt.formatted(date: .omitted, time: .shortened))"
        }
        return state.statusMessage.lowercased()
    }

    private var launchAtLoginPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Self.settingsToggle("Launch at login", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.setEnabled($0) }
            ))
            if launchAtLogin.status == .requiresApproval {
                Text("Allow SwiftCodexLimits in Login Items to enable automatic launch.")
                    .foregroundStyle(.secondary)
                Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = launchAtLogin.errorMessage {
                Text(error).foregroundStyle(.red).textSelection(.enabled)
            }
        }
        .dashboardPanel()
    }

    private var automationPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Automatic refresh",
                subtitle: "Keep the menu bar and widgets current",
                symbol: "clock.arrow.circlepath", tint: .orange
            )

            HStack {
                Text("Update every")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(DashboardTheme.secondaryText)

                Spacer()

                Picker("Update every", selection: $refreshMinutes) {
                    ForEach(RefreshIntervalSettings.options, id: \.self) { minutes in
                        Text("\(minutes)m").tag(minutes)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 230)
                .onChange(of: refreshMinutes) { _, value in
                    state.updateRefreshInterval(value)
                }
            }
        }
        .dashboardPanel()
    }

    private var resetCreditsPanel: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            UsageResetCreditsPanel(
                resetCredits: state.snapshot?.resetCredits,
                usageStatus: state.usageStatus,
                date: context.date
            )
        }
    }

    private var menuBarPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader(
                    title: "Menu bar",
                    subtitle: "Choose what stays visible at a glance",
                    symbol: "menubar.rectangle", tint: SettingsSection.menuBar.tint
                )
                Spacer()
                Toggle("Menu bar", isOn: Binding(
                    get: { state.isMenuBarItemVisible },
                    set: { state.updateMenuBarItemVisibility($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }

            if state.isMenuBarItemVisible {
                menuBarPreview
                Divider()

                VStack(spacing: 16) {
                    Self.settingsToggle("Show percentages", isOn: Binding(
                        get: { state.showsPercentagesInMenuBar },
                        set: { state.updateShowsPercentagesInMenuBar($0) }
                    ))
                    Self.settingsToggle("Show progress", isOn: Binding(
                        get: { state.showsProgressInMenuBar },
                        set: { state.updateShowsProgressInMenuBar($0) }
                    ))
                    Self.settingsToggle("Show daily budget", isOn: $state.dailySettings.enabled)
                    if state.dailySettings.enabled {
                        HStack(spacing: 8) {
                            Text("Daily budget")
                            Text((Double(state.dailySettings.percent) / 100).formatted(.percent))
                                .monospacedDigit().fontWeight(.semibold)
                            Stepper("Daily budget", value: $state.dailySettings.percent, in: DailyBudgetSettings.range)
                                .labelsHidden().fixedSize()
                            Spacer()
                        }
                    }
                    UpcomingResetToggle(menu: state.publicResetMenu)
                    ExpiringResetToggle(reminder: state.resetExpiry)
                }

                Divider()

                HStack {
                    Text("Text size")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(DashboardTheme.secondaryText)
                    Spacer()
                    Picker("Text size", selection: Binding(
                        get: { state.menuBarTextSize },
                        set: { state.updateMenuBarTextSize($0) }
                    )) {
                        ForEach(MenuBarTextSize.allCases) { size in
                            Text(size.title).tag(size)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }
            }
        }
        .dashboardPanel()
    }

    fileprivate static func settingsToggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .medium))
            Spacer()
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch)
        }
    }

    private var widgetPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Toggle("Dark preview", isOn: $previewDark).toggleStyle(.switch)
                Spacer()
            }
            ForEach(WidgetLayoutStyle.allCases) { style in
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(style.title).font(.headline)
                        Spacer()
                        Button {
                            state.updateWidgetLayoutStyle(style)
                        } label: {
                            Label(state.widgetLayoutStyle == style ? String(localized: "Selected") : String(localized: "Use theme"),
                                  systemImage: state.widgetLayoutStyle == style ? "checkmark.circle.fill" : "circle")
                        }
                        .disabled(state.widgetLayoutStyle == style)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) {
                            widgetPreview(style, family: .medium)
                            widgetPreview(style, family: .small)
                        }
                        VStack(alignment: .leading, spacing: 16) {
                            widgetPreview(style, family: .medium)
                            widgetPreview(style, family: .small)
                        }
                    }
                }
                .dashboardPanel()
            }
        }
    }

    private func widgetPreview(_ style: WidgetLayoutStyle, family: CodexWidgetFamily) -> some View {
        CodexWidgetContentView(
            snapshot: state.snapshot, family: family, style: style,
            usageStatus: state.usageStatus
        )
            .environment(\.colorScheme, previewDark ? .dark : .light)
            .environment(\.widgetRenderingMode, .fullColor)
            .frame(width: family == .small ? 170 : 344, height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .accessibilityLabel(style.title)
    }

    private var colorSettingsPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Usage colors",
                subtitle: "Customize both appearances and tune every color together",
                symbol: "paintpalette", tint: SettingsSection.colors.tint
            )

            HStack(alignment: .top, spacing: 12) {
                palettePreview(appearance: .light)
                palettePreview(appearance: .dark)
            }

            HStack(alignment: .top, spacing: 12) {
                paletteEditor(appearance: .light)
                paletteEditor(appearance: .dark)
            }

            Rectangle()
                .fill(DashboardTheme.border)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Global HSB adjustment")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                        Text("Applies to every light and dark color")
                            .font(.caption)
                            .foregroundStyle(DashboardTheme.secondaryText)
                    }
                    Spacer()
                    Button("Reset HSB") {
                        var updated = colorSettings
                        updated.hueShiftDegrees = 0
                        updated.saturationAdjustment = 0
                        updated.brightnessAdjustment = 0
                        applyColorSettings(updated)
                    }
                    .buttonStyle(.bordered)
                }

                hsbSlider(
                    title: "Hue",
                    value: adjustmentBinding(\.hueShiftDegrees),
                    range: -180...180,
                    step: 1,
                    valueText: "\(Int(colorSettings.hueShiftDegrees.rounded()))°"
                )
                hsbSlider(
                    title: "Saturation",
                    value: adjustmentBinding(\.saturationAdjustment),
                    range: -0.5...0.5,
                    step: 0.01,
                    valueText: String(format: "%+.0f%%", colorSettings.saturationAdjustment * 100)
                )
                hsbSlider(
                    title: "Brightness",
                    value: adjustmentBinding(\.brightnessAdjustment),
                    range: -0.5...0.5,
                    step: 0.01,
                    valueText: String(format: "%+.0f%%", colorSettings.brightnessAdjustment * 100)
                )
            }

            HStack {
                Spacer()
                Button("Reset All Colors") {
                    applyColorSettings(.defaultValue)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .dashboardPanel()
    }

    private func palettePreview(appearance: UsagePaletteAppearance) -> some View {
        let isDark = appearance == .dark

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isDark ? "Dark preview" : "Light preview")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Spacer()
                Text("45%")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(usageColor(for: .warning, appearance: appearance))
            }

            ForEach(UsageLevel.allCases, id: \.self) { level in
                HStack(spacing: 8) {
                    Text(levelRange(level))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .frame(width: 48, alignment: .leading)
                        .opacity(0.68)

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.09))
                            Capsule()
                                .fill(usageColor(for: level, appearance: appearance))
                                .frame(width: geometry.size.width * previewAmount(level))
                        }
                    }
                    .frame(height: 8)
                }
                .frame(height: 14)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .foregroundStyle(isDark ? Color.white : Color(red: 0.02, green: 0.12, blue: 0.14))
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isDark ? Color(red: 0.02, green: 0.11, blue: 0.15) : Color.white)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), lineWidth: 1)
        }
    }

    private func paletteEditor(appearance: UsagePaletteAppearance) -> some View {
        let title = appearance == .light ? "Light colors" : "Dark colors"

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Spacer()
                Button("Reset") {
                    var updated = colorSettings
                    if appearance == .light {
                        updated.light = .defaultLight
                    } else {
                        updated.dark = .defaultDark
                    }
                    applyColorSettings(updated)
                }
                .buttonStyle(.borderless)
            }

            ForEach(UsageLevel.allCases, id: \.self) { level in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(levelTitle(level))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                        Text(levelRange(level))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(DashboardTheme.secondaryText)
                    }
                    Spacer()
                    ColorPicker(
                        levelTitle(level),
                        selection: colorBinding(for: level, appearance: appearance),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .frame(width: 30)
                }
                .frame(height: 28)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DashboardTheme.panelTop.opacity(0.62))
        )
    }

    private func hsbSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .frame(width: 76, alignment: .leading)
            Slider(value: value, in: range, step: step)
            Text(valueText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .frame(width: 52, alignment: .trailing)
        }
    }

    private func usageColor(
        for level: UsageLevel,
        appearance: UsagePaletteAppearance
    ) -> Color {
        let color = colorSettings.resolvedColor(for: level, appearance: appearance)
        return Color(
            hue: color.hue,
            saturation: color.saturation,
            brightness: color.brightness
        )
    }

    private func colorBinding(
        for level: UsageLevel,
        appearance: UsagePaletteAppearance
    ) -> Binding<Color> {
        Binding(
            get: { usageColor(for: level, appearance: appearance) },
            set: { newColor in
                guard let converted = NSColor(newColor).usingColorSpace(.deviceRGB) else { return }
                var hue: CGFloat = 0
                var saturation: CGFloat = 0
                var brightness: CGFloat = 0
                var alpha: CGFloat = 0
                converted.getHue(
                    &hue,
                    saturation: &saturation,
                    brightness: &brightness,
                    alpha: &alpha
                )

                var updated = colorSettings
                updated.setResolvedColor(
                    UsageHSBColor(
                        hue: Double(hue),
                        saturation: Double(saturation),
                        brightness: Double(brightness)
                    ),
                    for: level,
                    appearance: appearance
                )
                applyColorSettings(updated)
            }
        )
    }

    private func adjustmentBinding(
        _ keyPath: WritableKeyPath<UsageColorSettings, Double>
    ) -> Binding<Double> {
        Binding(
            get: { colorSettings[keyPath: keyPath] },
            set: { value in
                var updated = colorSettings
                updated[keyPath: keyPath] = value
                applyColorSettings(updated)
            }
        )
    }

    private func applyColorSettings(_ settings: UsageColorSettings) {
        colorSettings = settings
        UsageColorSettingsStore.save(settings)
        NotificationCenter.default.post(name: .usageColorSettingsDidChange, object: nil)
        WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)
    }

    private func levelTitle(_ level: UsageLevel) -> String {
        switch level {
        case .normal: return "Healthy"
        case .good: return "Good"
        case .warning: return "Attention"
        case .low: return "Low"
        case .danger: return "Critical"
        }
    }

    private func levelRange(_ level: UsageLevel) -> String {
        switch level {
        case .normal: return "81–100"
        case .good: return "61–80"
        case .warning: return "41–60"
        case .low: return "21–40"
        case .danger: return "0–20"
        }
    }

    private func previewAmount(_ level: UsageLevel) -> Double {
        switch level {
        case .normal: return 0.90
        case .good: return 0.70
        case .warning: return 0.50
        case .low: return 0.30
        case .danger: return 0.10
        }
    }

    private var accountPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill((state.isLoggedIn ? DashboardTheme.accent : DashboardTheme.warning).opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: state.isLoggedIn ? "checkmark" : "person.crop.circle")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(state.isLoggedIn ? DashboardTheme.accent : DashboardTheme.warning)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Codex account")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text(state.isLoggedIn ? "Signed in" : "Sign in to fetch usage")
                        .font(.caption)
                        .foregroundStyle(DashboardTheme.secondaryText)
                }

                Spacer()

                Button {
                    state.beginBrowserSignIn()
                } label: {
                    Label(
                        String(localized: "Sign in with browser"),
                        systemImage: "arrow.up.right"
                    )
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay {
                        Capsule()
                            .stroke(DashboardTheme.border, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(state.isSigningIn)
            }
            if state.isSigningIn {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Complete sign in in your browser.")
                    Spacer()
                    Button("Cancel") { state.cancelBrowserSignIn() }
                }
                .font(.caption)
            } else {
                Text("Sign in with Apple or another method in your browser. Requires ChatGPT or Codex CLI.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let error = state.browserLoginError {
                Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            } else if state.usageStatus == .failed {
                Text(state.statusMessage).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            }
        }
        .dashboardPanel()
    }

    private func sectionHeader(title: String, subtitle: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.12))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(DashboardTheme.secondaryText)
            }
        }
    }

}

private extension View {
    func dashboardPanel() -> some View {
        padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            }
    }
}

struct UsageResetCreditsPanel: View {
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    let resetCredits: UsageResetCredits?
    let usageStatus: UsageStatus
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                Image(systemName: "arrow.counterclockwise.circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DashboardTheme.accent)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(DashboardTheme.accent.opacity(0.12))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("Usage limit resets")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text("Expiration dates in your local time")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if usageStatus == .signedOut {
                Text("Sign in to fetch usage")
                    .foregroundStyle(.secondary)
            } else if let resetCredits {
                let count = resetCredits.availableCount(at: date)
                let credits = resetCredits.availableCredits(at: date)

                HStack {
                    Text("Available")
                    Spacer()
                    Text(count, format: .number)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }

                if usageStatus == .failed {
                    Label("Refresh failed", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }

                if !credits.isEmpty {
                    ForEach(credits) { credit in
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Expires")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let expiresAt = credit.expiresAt {
                                Text(ResetExpiration.text(for: expiresAt, locale: locale, timeZone: timeZone))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            } else {
                                Text("Expiration not provided")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if count > credits.count {
                    Text("Some expiration dates are unavailable. Try refreshing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Reset information is unavailable. Try refreshing.")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .dashboardPanel()
    }
}

private struct UpcomingResetToggle: View {
    @ObservedObject var menu: PublicResetMenu

    var body: some View {
        SettingsView.settingsToggle("Show upcoming reset", isOn: $menu.showsUpcomingReset)
    }
}

private struct ExpiringResetToggle: View {
    @ObservedObject var reminder: ResetExpiryReminder

    var body: some View {
        SettingsView.settingsToggle("Show resets expiring within 24 hours", isOn: $reminder.isEnabled)
    }
}

private struct ResetNoticesPreview: View {
    @Environment(\.displayScale) private var displayScale
    @ObservedObject var menu: PublicResetMenu
    @ObservedObject var expiry: ResetExpiryReminder
    let textSize: MenuBarTextSize
    let usage: NSImage?

    var body: some View {
        if let image = MenuBarPresentation.withResetNotices(beside: usage, upcoming: menu.countdown,
                                                           expiring: expiry.warning, textSize: textSize,
                                                           displayScale: displayScale) {
            Image(nsImage: image)
                .accessibilityLabel([expiry.warning?.detail, menu.countdown?.detail]
                    .compactMap { $0 }.joined(separator: ", "))
        } else {
            Image("MenuBarIcon").renderingMode(.template)
        }
    }
}

struct MonthlyUsageView: View {
    let days: [DailyUsage]
    let tracking: Bool

    var body: some View {
        let recorded = days.compactMap(\.amount)
        let complete = days.dropLast().filter { !$0.partial }.compactMap(\.amount)
        let peak = max(1, recorded.max() ?? 0)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Last 30 days").font(.headline)
                Spacer()
                if let first = days.first, let last = days.last {
                    Text(first.date.formatted(date: .abbreviated, time: .omitted) + " – " + last.date.formatted(date: .abbreviated, time: .omitted))
                        .foregroundStyle(.secondary)
                }
            }
            if !tracking {
                Label("Recording paused. Enable Daily budget in Menu bar to resume.", systemImage: "pause.circle")
                    .foregroundStyle(.secondary)
            }
            if recorded.isEmpty {
                ContentUnavailableView("No usage recorded", systemImage: "chart.bar")
            } else {
                HStack(spacing: 12) {
                    metric("Days recorded", String(recorded.count))
                    metric("Daily average", complete.isEmpty ? "–" : budgetPercent(complete.reduce(0, +) / Double(complete.count)))
                    metric("Highest day", complete.max().map(budgetPercent) ?? "–")
                }
                Text("Average and peak use complete days only. ≥ marks partial usage.")
                    .font(.caption).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                    GridRow {
                        Text("Date")
                        Text("Opening").gridColumnAlignment(.trailing)
                        Text("Daily usage")
                        Text("Used").gridColumnAlignment(.trailing)
                        Text("Plan").gridColumnAlignment(.trailing)
                        Text("Reset")
                    }
                    .font(.caption.bold()).foregroundStyle(.secondary)
                    Divider()
                    ForEach(days.reversed()) { day in
                        GridRow {
                            Text(day.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                                .fontWeight(day.id == days.last?.id ? .bold : .regular)
                            Text(day.openingLabel ?? "–").foregroundStyle(.secondary)
                            GeometryReader { box in
                                if let amount = day.amount {
                                    Capsule().fill(.quaternary)
                                        .overlay(alignment: .leading) {
                                            HStack(spacing: 0) {
                                                if let split = day.split {
                                                    Color.secondary.opacity(0.55).frame(width: box.size.width * split.before / peak)
                                                }
                                                if let excess = day.overBudget, let plan = day.plan {
                                                    Color.green.frame(width: box.size.width * plan / peak)
                                                    Color.red.frame(width: box.size.width * excess / peak)
                                                } else {
                                                    day.historyColor.frame(width: box.size.width * (day.split?.after ?? amount) / peak)
                                                }
                                            }
                                            .clipShape(Capsule())
                                        }
                                }
                            }
                            .frame(minWidth: 80, maxWidth: .infinity).frame(height: 8)
                            .accessibilityHidden(true)
                            Text(day.amount.map { (day.partial ? "≥" : "") + budgetPercent($0) } ?? "–")
                                .fontWeight(.semibold)
                            Text(day.plan.map(budgetPercent) ?? "–").foregroundStyle(.secondary)
                            if let split = day.split {
                                Label(split.reset.formatted(date: .omitted, time: .shortened), systemImage: "arrow.clockwise")
                                    .font(.caption)
                            } else {
                                Text(" ").accessibilityHidden(true)
                            }
                        }
                        .help(day.historyHelp)
                        .accessibilityElement(children: .combine)
                    }
                }
                .monospacedDigit()
                Text("Opening shows the weekly balance at midnight or after a reset. Gray shows prior usage on reset days. Hover for details.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Label("Stored on this Mac. Signing in again clears history.", systemImage: "internaldrive")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func metric(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).monospacedDigit()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }
}
