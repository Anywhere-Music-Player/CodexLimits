import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarController: MenuBarController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LaunchAtLogin.shared.enableByDefaultIfNeeded()
        let state = AppState.shared
        if CommandLine.arguments.contains("--enable-daily-budget") {
            state.dailySettings.enabled = true
            let saved = DailyHistory().settings
            NSLog("Daily budget enabled: %@, allowance: %ld%%", saved.enabled ? "yes" : "no", saved.percent)
        }
        menuBarController = MenuBarController(state: state)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppState.shared.shutDown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        SettingsWindowController.shared.show()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(where: { $0.scheme == AppConfiguration.urlScheme }) {
            SettingsWindowController.shared.show()
        }
    }
}

@main
struct SwiftCodexLimitsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        if CommandLine.arguments.contains("--recent-readings") {
            print(DailyHistory.recentReadings())
            exit(0)
        }
        if CommandLine.arguments.contains("--reset-diagnostics") {
            let report = UserDefaults.standard.dictionary(forKey: "lastResetPresentation_v1") ?? [:]
            let data = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
            print(data.map { String(decoding: $0, as: UTF8.self) } ?? "{}")
            exit(0)
        }
        if CommandLine.arguments.contains("--budget-diagnostics") {
            BudgetDiagnostics.printLatest()
            exit(0)
        }
    }

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commandsRemoved()
    }
}
