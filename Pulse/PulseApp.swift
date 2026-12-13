import SwiftUI

@main
struct PulseApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var monitor: Monitor

    init() {
        let monitor = Monitor()
        _monitor = State(initialValue: monitor)
        // Sampling belongs to the app, not to a window, so the menu bar stays live when the window is closed.
        Task { await monitor.run() }
    }

    var body: some Scene {
        Window("Pulse", id: Self.mainWindow) {
            DashboardView().environment(monitor)
        }
        .defaultSize(width: 1160, height: 800)
        .windowResizability(.contentMinSize)

        MenuBarExtra {
            QuickPanel().environment(monitor)
        } label: {
            MenuBarLabel().environment(monitor)
        }
        .menuBarExtraStyle(.window)
    }

    static let mainWindow = "main"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
