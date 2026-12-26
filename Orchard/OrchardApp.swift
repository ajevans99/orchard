import AppKit
import SwiftUI

@main
struct OrchardApp: App {
    @NSApplicationDelegateAdaptor(OrchardAppDelegate.self) private var appDelegate
    @StateObject private var controller: OrchardController

    init() {
        OrchardTelemetry.configure()
        _controller = StateObject(wrappedValue: OrchardController())
        OrchardTelemetry.track(
            .appLaunched(accessibilityTrusted: AXIsProcessTrusted())
        )
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView(controller: controller)
        } label: {
            Image("MenuBarIcon")
                .renderingMode(.template)
                .accessibilityLabel("Orchard")
        }
        .menuBarExtraStyle(.window)
    }
}

nonisolated enum OrchardInstallation {
    static func requiresMoveToApplications(
        bundleURL: URL = Bundle.main.bundleURL,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let bundlePath = bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        let applicationDirectories = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            homeDirectory.appendingPathComponent("Applications", isDirectory: true),
        ]

        return !applicationDirectories.contains { directory in
            let directoryPath = directory.resolvingSymlinksInPath().standardizedFileURL.path
            return bundlePath.hasPrefix(directoryPath + "/")
        }
    }
}

@MainActor
private final class OrchardAppDelegate: NSObject, NSApplicationDelegate {
    private var testWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard SampleWindows.current == nil else {
            // The app that hosts the unit tests has samples too, but needs no window.
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                showTestWindow()
            }
            return
        }

        #if !DEBUG
        if OrchardInstallation.requiresMoveToApplications() {
            showMoveToApplicationsAlert()
        }
        #endif

        do {
            try OrchardLaunchAtStartup.synchronize()
        } catch {
            NSLog("Unable to update Orchard's launch-on-startup setting: \(error)")
        }
    }

    private func showTestWindow() {
        // A hosting controller keeps the window as tall as the menu, like the real one.
        let window = NSWindow(
            contentViewController: NSHostingController(
                rootView: ContentView(controller: OrchardController())
            )
        )
        window.styleMask = [.titled, .closable]
        // Choosing a window in the menu closes this one, and `testWindow` still refers to it.
        window.isReleasedWhenClosed = false
        window.title = "Orchard UI Tests"
        window.center()
        window.makeKeyAndOrderFront(nil)
        testWindow = window
    }

    private func showMoveToApplicationsAlert() {
        NSApplication.shared.activate()

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Move Orchard to Applications"
        alert.informativeText = """
        Orchard needs a stable installation path before macOS can grant Accessibility access.

        Quit Orchard, move Orchard.app into Applications, then reopen it before enabling Accessibility.
        """
        alert.addButton(withTitle: "Open Applications Folder")
        alert.addButton(withTitle: "Quit")

        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(
                URL(fileURLWithPath: "/Applications", isDirectory: true)
            )
        }
        NSApplication.shared.terminate(nil)
    }
}
