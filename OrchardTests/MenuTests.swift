import AppKit
import SwiftUI
import Testing
@testable import Orchard

/// The menu in a window that's off screen and never becomes key, so that running these tests doesn't
/// take the keyboard from whoever is using the Mac.
@MainActor
struct MenuTests {
    /// The editor of the tag just saved is still fading out, and must not close the new one.
    @Test func tagCanBeEditedAgainRightAfterSaving() async throws {
        let controller = OrchardController(sample: .standard)
        let window = NSWindow(
            contentViewController: NSHostingController(rootView: ContentView(controller: controller))
        )
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        window.orderFrontRegardless()
        defer { window.close() }

        try await waitUntil { pressEditShortcut(in: window) }
        try await waitUntil { titleEditor(in: window) != nil }
        titleEditor(in: window)?.insertText(
            "Renamed",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        titleEditor(in: window)?.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(controller.windows.first { $0.id == "ui-active" }?.customTitle == "Renamed")

        // Halfway through the fade, and then well past it.
        try await Task.sleep(for: .milliseconds(100))
        #expect(pressEditShortcut(in: window))
        try await Task.sleep(for: .milliseconds(600))
        #expect(titleEditor(in: window)?.string == "Renamed")
    }

    /// Presses ⌘E, and returns whether anything responded.
    private func pressEditShortcut(in window: NSWindow) -> Bool {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: .command,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "e",
            charactersIgnoringModifiers: "e",
            isARepeat: false,
            keyCode: 14
        ) else { return false }
        return window.performKeyEquivalent(with: event)
    }

    /// The text being edited, if it's a tag's title that has the keyboard.
    private func titleEditor(in window: NSWindow) -> NSTextView? {
        guard let editor = window.firstResponder as? NSTextView,
              let field = editor.delegate as? NSTextField,
              field.accessibilityIdentifier() == "tag-title" else { return nil }
        return editor
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<250 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("Nothing happened within five seconds.")
    }
}
