import AppKit
import SwiftUI

/// Running as a bare `swift run` executable (no .app bundle) means macOS doesn't
/// give us a normal app identity on its own: the window renders, but there's no
/// Dock icon and no Cmd+Tab entry. Claim one explicitly on launch.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct DJRecApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}
