import AppKit
import Combine
import Darwin
import Foundation
import WidgetKit

@MainActor
final class AppState: NSObject, ObservableObject {
    static let shared = AppState()
    private static let loginStateKey = "CodexLimits.isLoggedIn"

    @Published private(set) var snapshot: UsageSnapshot? {
        didSet {
            if let snapshot { dailyHistory.record(snapshot) } else { dailyHistory.clear() }
            publicResets.observe(snapshot, previous: oldValue)
            publicResetMenu.budgetDidChange()
            resetExpiry.update(snapshot?.resetCredits, status: usageStatus)
        }
    }
    @Published private(set) var usageStatus: UsageStatus {
        didSet {
            if oldValue != usageStatus {
                resetExpiry.update(snapshot?.resetCredits, status: usageStatus)
                publicResetMenu.budgetDidChange()
            }
        }
    }
    @Published private(set) var statusMessage: String
    @Published private(set) var isRefreshing = false
    @Published private(set) var isLoggedIn = false
    @Published private(set) var isSigningIn = false
    @Published private(set) var browserLoginError: String?
    @Published private(set) var isMenuBarItemVisible: Bool
    @Published private(set) var showsPercentagesInMenuBar: Bool
    @Published private(set) var showsProgressInMenuBar: Bool
    @Published private(set) var menuBarTextSize: MenuBarTextSize
    @Published private(set) var widgetLayoutStyle: WidgetLayoutStyle

    private let dailyHistory = DailyHistory()
    @Published var dailySettings: DailyBudgetSettings {
        didSet {
            dailyHistory.settings = dailySettings
            if dailySettings.enabled, let snapshot, usageStatus == .ready {
                dailyHistory.record(snapshot)
            }
            if dailySettings.enabled != oldValue.enabled { publicResetMenu.budgetDidChange() }
        }
    }

    func monthlyUsage(at date: Date) -> [DailyUsage] {
        dailyHistory.monthlyUsage(at: date)
    }

    var dailyBudget: DailyBudget? {
        budget(using: publicResetMenu.plan)
    }

    private func budget(using plan: GlobalBudgetPlan?) -> DailyBudget? {
        guard usageStatus == .ready, let window = snapshot?.secondaryWindow,
              abs(window.limitWindowSeconds - 604800) <= 1 else { return nil }
        return dailyHistory.budget(at: Date(), lastRefill: publicResets.lastRefill, plan: plan)
    }

    private let publicResets = PublicResets()
    let resetExpiry = ResetExpiryReminder(defaults: AppGroupDefaults.shared)
    lazy var publicResetMenu = PublicResetMenu(resets: publicResets, defaults: AppGroupDefaults.shared) { [weak self] in
        self?.budget(using: nil)
    }
    private let browserService = CodexAppServer()
    private var loginTask: Task<Void, Never>?
    private var refreshGeneration = UUID()
    private var refreshTask: Task<Void, Never>?
    private var snapshotObserver: DispatchSourceFileSystemObject?

    init(startsServices: Bool = true) {
        var storedSnapshot = UsageSnapshotStore.load()
        if let stored = storedSnapshot, dailyHistory.isStaleWeeklyReading(stored) {
            storedSnapshot = nil
        }
        dailySettings = dailyHistory.settings
        self.snapshot = storedSnapshot
        let loggedIn = (UserDefaults.standard.object(forKey: Self.loginStateKey) as? Bool)
            ?? (storedSnapshot != nil)
        self.usageStatus = loggedIn
            ? UsageStatusStore.load(hasSnapshot: storedSnapshot != nil) : .signedOut
        self.statusMessage = storedSnapshot == nil
            ? String(localized: "content.notFetched")
            : String(localized: "status.updated")
        self.isLoggedIn = loggedIn
        self.isMenuBarItemVisible = MenuBarSettings.isItemVisible
        self.showsPercentagesInMenuBar = MenuBarSettings.showsPercentages
        self.showsProgressInMenuBar = MenuBarSettings.showsProgress
        self.menuBarTextSize = MenuBarSettings.textSize
        self.widgetLayoutStyle = WidgetLayoutStyleSettings.current
        super.init()
        resetExpiry.update(snapshot?.resetCredits, status: usageStatus)

        guard startsServices else { return }
        if let storedSnapshot, usageStatus == .ready { dailyHistory.record(storedSnapshot) }
        if let storedSnapshot { publicResets.observe(storedSnapshot, previous: nil) }
        UsageStatusStore.save(usageStatus)
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        startAutoRefresh()
        startSnapshotSync()
        WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)
        Task { [weak self] in
            await self?.refresh()
        }
    }

    func refresh() async {
        guard !isRefreshing, !isSigningIn else { return }
        publicResets.refresh()
        let generation = refreshGeneration
        isRefreshing = true
        defer {
            if generation == refreshGeneration { isRefreshing = false }
        }

        do {
            let newSnapshot = try await browserService.fetch()
            guard generation == refreshGeneration else { return }
            // Keep the last accepted timestamp and balance for both the menu and widget.
            guard !dailyHistory.isStaleWeeklyReading(newSnapshot) else { return }
            try UsageSnapshotStore.save(newSnapshot)
            snapshot = newSnapshot
            updateLoginState(true)
            statusMessage = String(localized: "status.updated")
            updateUsageStatus(.ready)
        } catch CodexUsageFetcherError.signedOut {
            guard generation == refreshGeneration else { return }
            updateLoginState(false)
            statusMessage = String(localized: "Sign in required")
            updateUsageStatus(.signedOut)
        } catch is CancellationError {
            return
        } catch {
            guard generation == refreshGeneration else { return }
            statusMessage = error.localizedDescription
            updateUsageStatus(isLoggedIn ? .failed : .signedOut)
        }
    }

    private func updateUsageStatus(_ status: UsageStatus) {
        usageStatus = status
        UsageStatusStore.save(status)
        WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)
    }

    func updateRefreshInterval(_ minutes: Int) {
        RefreshIntervalSettings.save(minutes)
        startAutoRefresh()
        WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)
    }

    func updateShowsPercentagesInMenuBar(_ isVisible: Bool) {
        MenuBarSettings.saveShowsPercentages(isVisible)
        showsPercentagesInMenuBar = isVisible
    }

    func updateMenuBarItemVisibility(_ isVisible: Bool) {
        MenuBarSettings.saveItemVisibility(isVisible)
        isMenuBarItemVisible = isVisible
    }

    func updateShowsProgressInMenuBar(_ value: Bool) {
        MenuBarSettings.saveShowsProgress(value)
        showsProgressInMenuBar = value
    }

    func updateMenuBarTextSize(_ size: MenuBarTextSize) {
        MenuBarSettings.saveTextSize(size)
        menuBarTextSize = size
    }

    func updateWidgetLayoutStyle(_ style: WidgetLayoutStyle) {
        WidgetLayoutStyleSettings.save(style)
        widgetLayoutStyle = style
        WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)
    }

    private func updateLoginState(_ isLoggedIn: Bool) {
        self.isLoggedIn = isLoggedIn
        UserDefaults.standard.set(isLoggedIn, forKey: Self.loginStateKey)
    }

    func beginBrowserSignIn() {
        guard !isSigningIn else { return }
        refreshGeneration = UUID()
        browserService.stop()
        isRefreshing = false
        browserLoginError = nil
        isSigningIn = true
        loginTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await browserService.signIn { NSWorkspace.shared.open($0) }
                try Task.checkCancellation()
                // A new login can select another account. Never retain the previous account's usage.
                try UsageSnapshotStore.clear()
                publicResetMenu.resetPlanSession()
                snapshot = nil
                updateLoginState(true)
                updateUsageStatus(.failed)
                isSigningIn = false
                loginTask = nil
                await refresh()
            } catch is CancellationError {
                // Cancel is a user action, not an authentication failure.
                isSigningIn = false
                loginTask = nil
            } catch {
                browserService.stop()
                browserLoginError = error.localizedDescription
                isSigningIn = false
                loginTask = nil
            }
        }
    }

    func cancelBrowserSignIn() {
        guard isSigningIn else { return }
        loginTask?.cancel()
        browserService.stop(error: CancellationError())
    }

    func shutDown() {
        publicResets.stop()
        loginTask?.cancel()
        refreshTask?.cancel()
        snapshotObserver?.cancel()
        snapshotObserver = nil
        browserService.stop()
    }

    func startAutoRefresh() {
        refreshTask?.cancel()
        let seconds = RefreshIntervalSettings.currentMinutes * 60
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                await self?.refresh()
            }
        }
    }

    private func startSnapshotSync() {
        snapshotObserver?.cancel()
        guard let directory = UsageSnapshotStore.directory else { return }
        snapshotObserver = Self.observeSnapshots(in: directory) { [weak self] in
            self?.syncSnapshotFromSharedStore()
        }
        syncSnapshotFromSharedStore()
    }

    // Atomic saves replace the file, so observe its containing directory.
    static func observeSnapshots(in directory: URL, changed: @escaping @MainActor () -> Void)
        -> DispatchSourceFileSystemObject? {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch { return nil }
        let descriptor = open(directory.path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main
        )
        source.setCancelHandler { close(descriptor) }
        source.setEventHandler { MainActor.assumeIsolated { changed() } }
        source.activate()
        return source
    }

    private func syncSnapshotFromSharedStore() {
        guard let storedSnapshot = UsageSnapshotStore.load(),
              !dailyHistory.isStaleWeeklyReading(storedSnapshot) else { return }
        if let snapshot, storedSnapshot.fetchedAt <= snapshot.fetchedAt { return }
        snapshot = storedSnapshot
    }

    @objc private func handleSystemWake() {
        startSnapshotSync()
        startAutoRefresh()
        WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)

        Task { [weak self] in
            await self?.refresh()
            try? await Task.sleep(for: .seconds(2))
            WidgetCenter.shared.reloadTimelines(ofKind: AppConfiguration.widgetKind)
        }
    }
}
