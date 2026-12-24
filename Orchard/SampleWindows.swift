import Foundation

/// Sample windows for tests, in place of the ones open on this Mac.
///
/// With samples, Orchard works in memory. It doesn't read or save tags, write the window list the
/// `orchard` command reads, ask for Accessibility access, send telemetry, or change its login item.
/// A test build can then run beside the user's own copy without touching its data.
nonisolated enum SampleWindows: String {
    /// A tagged active window and an untagged Finder window.
    case standard
    /// A busy Mac: 25 windows, some with long, repeated, or missing titles.
    case many
    case empty
    /// No Accessibility access. Asking for it grants it and shows the `standard` windows.
    case denied

    /// `--ui-testing` shows the `standard` windows, and `ORCHARD_SAMPLE_WINDOWS` picks others.
    static let current: SampleWindows? = {
        let process = ProcessInfo.processInfo
        let isUITest = process.arguments.contains("--ui-testing")
        // Unit tests run inside the app, which launches with them.
        let hostsUnitTests = process.environment.keys.contains { $0.hasPrefix("XCTest") }
        guard isUITest || hostsUnitTests else { return nil }
        return process.environment["ORCHARD_SAMPLE_WINDOWS"].flatMap(SampleWindows.init(rawValue:))
            ?? (isUITest ? .standard : .empty)
    }()

    var activeWindowID: String? {
        windows.first?.id
    }

    var labels: [String: WindowLabel] {
        Dictionary(uniqueKeysWithValues: windows.compactMap { window in
            guard window.isTagged else { return nil }
            return (window.id, WindowLabel(title: window.customTitle, color: window.color))
        })
    }

    var windows: [WindowRecord] {
        switch self {
        case .standard: Self.standardWindows
        case .many: Self.manyWindows
        case .empty, .denied: []
        }
    }

    private static let standardWindows = [
        window("ui-active", .copilot, "GitHub Copilot", tag: "Hello, Orchard", .green),
        window("ui-finder", .finder, "Documents"),
    ]

    private static let manyWindows = [
        window("ui-active", .copilot, "GitHub Copilot", tag: "Orchard menu redesign", .green),
        window("ui-icons", .copilot, "GitHub Copilot", tag: "UI pass and icon refresh", .orange),
        window("ui-podcast", .copilot, "GitHub Copilot", tag: "Podcast Transfer redesign", .purple),
        window("ui-signing", .xcode, "Orchard — release.yml", tag: "Fix release signing", .red),
        window("ui-queue", .xcode, "OrchardTests.swift — queue-tests", tag: "Improve queue tests", .blue),
        window(
            "ui-long", .code, "WindowIdentity.swift — ajevans99-fix-window-identity-inspection",
            tag: "Keep a window’s tag when its worktree switches branches and comes back", .pink
        ),
        window("ui-colored", .terminal, "ajevans — -zsh — 120×40", .yellow),
        window("ui-copilot-1", .copilot, "GitHub Copilot"),
        window("ui-copilot-2", .copilot, "GitHub Copilot"),
        window("ui-copilot-3", .copilot, "GitHub Copilot"),
        window("ui-xcode-1", .xcode, "Tablet — CommandPalette.swift"),
        window("ui-xcode-2", .xcode, "Bracket — DocumentWindow.swift"),
        window("ui-xcode-3", .xcode, "Organizer"),
        window("ui-code", .code, "README.md — homebrew-tap"),
        window("ui-terminal-1", .terminal, "orchard list — 80×24"),
        window("ui-terminal-2", .terminal, "git log — orchard — 120×40"),
        window("ui-safari-1", .safari, "MenuBarExtra | Apple Developer Documentation"),
        window("ui-safari-2", .safari, "Actions · ajevans99/orchard"),
        window("ui-safari-3", .safari, "Untitled"),
        window("ui-finder-1", .finder, "Downloads"),
        window("ui-finder-2", .finder, "Applications"),
        window("ui-notes", .notes, "Notes"),
        window("ui-messages", .messages, "Messages"),
        window("ui-music", .music, "Music"),
        window("ui-calendar", .calendar, "Calendar"),
    ]

    private enum App {
        case calendar, code, copilot, finder, messages, music, notes, safari, terminal, xcode

        var name: String {
            switch self {
            case .calendar: "Calendar"
            case .code: "Visual Studio Code"
            case .copilot: "GitHub Copilot"
            case .finder: "Finder"
            case .messages: "Messages"
            case .music: "Music"
            case .notes: "Notes"
            case .safari: "Safari"
            case .terminal: "Terminal"
            case .xcode: "Xcode"
            }
        }

        var bundleIdentifier: String {
            switch self {
            case .calendar: "com.apple.iCal"
            case .code: "com.microsoft.VSCode"
            case .copilot: "com.github.githubapp"
            case .finder: "com.apple.finder"
            case .messages: "com.apple.MobileSMS"
            case .music: "com.apple.Music"
            case .notes: "com.apple.Notes"
            case .safari: "com.apple.Safari"
            case .terminal: "com.apple.Terminal"
            case .xcode: "com.apple.dt.Xcode"
            }
        }
    }

    private static func window(
        _ id: String,
        _ app: App,
        _ title: String,
        tag: String? = nil,
        _ color: OrchardColor? = nil
    ) -> WindowRecord {
        WindowRecord(
            id: id,
            appName: app.name,
            bundleIdentifier: app.bundleIdentifier,
            nativeTitle: title,
            customTitle: tag,
            color: color
        )
    }
}
