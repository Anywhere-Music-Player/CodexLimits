import AppKit
import Combine
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    @Published var selectedSection: SettingsSection? = .general

    func show(_ section: SettingsSection? = nil) {
        if let section { selectedSection = section }
        if window == nil {
            let controller = NSHostingController(rootView: SettingsRoot(navigation: self))
            let window = NSWindow(contentViewController: controller)
            window.title = String(localized: "window.settings.title")
            window.identifier = NSUserInterfaceItemIdentifier("settings")
            window.styleMask = [.titled, .closable, .resizable]
            window.setContentSize(NSSize(width: 980, height: 720))
            window.contentMinSize = NSSize(width: 820, height: 560)
            window.backgroundColor = .windowBackgroundColor
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }

        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct SettingsRoot: View {
    @ObservedObject var navigation: SettingsWindowController

    var body: some View {
        SettingsView(state: .shared, selectedSection: $navigation.selectedSection)
    }
}
