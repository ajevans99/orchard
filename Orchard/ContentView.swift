import Accessibility
import AppKit
import SwiftUI

/// The menu: a search field, then the open windows and their tags.
struct ContentView: View {
    @ObservedObject var controller: OrchardController
    @AppStorage(OrchardLaunchAtStartup.preferenceKey) private var opensAtLogin = true
    @State private var query = ""
    @State private var highlightedID: WindowRecord.ID?
    @State private var edit: TagEdit?
    @State private var editCount = 0
    @State private var draftTitle = ""
    @State private var loginItemError: String?
    @State private var pointer = PointerTracker()
    /// The highlight slides from row to row.
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    /// A tag being edited. Its number tells it from the edit before, whose editor may still be fading
    /// out and reporting that it lost the keyboard.
    private struct TagEdit: Equatable {
        let windowID: WindowRecord.ID
        let number: Int
    }

    private var list: WindowList {
        WindowList(controller.windows, activeWindowID: controller.activeWindowID, query: query)
    }

    private var showsWindows: Bool {
        controller.isAccessibilityTrusted && !controller.windows.isEmpty
    }

    var body: some View {
        // Around the whole menu, so that the search field can scroll the list.
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(scrolling: proxy)
                Divider()
                if !controller.isAccessibilityTrusted {
                    accessibilityRequest
                } else if controller.windows.isEmpty {
                    noWindows
                } else {
                    windowList
                }
                if let loginItemError {
                    Divider()
                    Label(loginItemError, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
            }
            .onChange(of: query) { queryChanged(scrolling: proxy) }
            .onChange(of: controller.windows) { windowsChanged() }
        }
        .frame(width: 360)
        .onContinuousHover(coordinateSpace: .global) { phase in
            if case .active(let location) = phase { pointer.location = location }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("orchard-menu")
        .onAppear { menuOpened() }
        .onDisappear { menuClosed() }
    }

    // MARK: Header

    private func header(scrolling proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 8) {
            if showsWindows {
                Image(systemName: "magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                MenuTextField(
                    purpose: .search,
                    text: $query,
                    hasKeyboard: edit == nil,
                    onMove: { moveHighlight(by: $0, scrolling: proxy) },
                    onSubmit: { returnPressed() },
                    onCancel: { escapePressed() }
                )
            } else {
                Text("Orchard")
                    .font(.headline)
                Spacer()
            }
            moreMenu
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var moreMenu: some View {
        Menu {
            refreshButton
            inspectButton
            Divider()
            Toggle("Open at Login", isOn: $opensAtLogin)
            Divider()
            quitButton
        } label: {
            Label("More", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
                .font(.title3)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
        .accessibilityIdentifier("more")
        .background {
            // The menu's items, and their shortcuts, exist only while it's open.
            Group {
                refreshButton
                inspectButton
                quitButton
            }
            .hidden()
        }
        .onChange(of: opensAtLogin) { opensAtLoginChanged() }
    }

    private var refreshButton: some View {
        Button("Refresh") { controller.refresh(manual: true) }
            .keyboardShortcut("r")
    }

    private var inspectButton: some View {
        Button("Inspect Window Identity") { controller.showIdentityInspector() }
            .keyboardShortcut("i")
            .accessibilityIdentifier("inspect-window-identity")
    }

    private var quitButton: some View {
        Button("Quit Orchard") { quitButtonTapped() }
            .keyboardShortcut("q")
    }

    // MARK: Windows

    /// Leaves room on a small screen for the menu bar, the search field, and the Dock.
    private static var maximumListHeight: CGFloat {
        min(560, (NSScreen.main?.visibleFrame.height ?? 900) - 120)
    }

    private var windowList: some View {
        let list = self.list
        let highlightedID = highlightedWindow(in: list)?.id
        let shortcutID = highlightedID ?? controller.activeWindowID
        return ScrollView {
            VStack(spacing: 0) {
                ForEach(list.items) { item in
                    switch item {
                    case .header(let section, let count):
                        SectionHeader(
                            section: section,
                            count: count,
                            isOnlySection: count == list.windows.count
                        )
                    case .window(let window):
                        row(
                            for: window,
                            isHighlighted: window.id == highlightedID,
                            isResult: list.isSearch,
                            hasEditShortcut: window.id == shortcutID
                        )
                    }
                }
                if list.windows.isEmpty {
                    Text("No windows match “\(query)”")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
            .padding(6)
            // Tagging a window, or a window opening or closing, moves rows. A search doesn't.
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: controller.windows)
            .id(Self.listID)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: Self.maximumListHeight)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static let listID = "list"

    @ViewBuilder
    private func row(
        for window: WindowRecord,
        isHighlighted: Bool,
        isResult: Bool,
        hasEditShortcut: Bool
    ) -> some View {
        if let edit, edit.windowID == window.id {
            TagEditor(
                window: window,
                title: $draftTitle,
                color: $controller[colorOf: window.id],
                save: { if edit == self.edit { saveTag() } },
                cancel: { endEditing() },
                remove: { removeTag(from: window) }
            )
            .id(edit.number)
            .transition(.opacity)
        } else {
            WindowRow(
                window: window,
                isActive: window.id == controller.activeWindowID,
                isHighlighted: isHighlighted,
                isResult: isResult,
                hasEditShortcut: hasEditShortcut,
                query: query,
                highlight: highlight,
                color: $controller[colorOf: window.id],
                focusWindow: { focus(window) },
                editTag: { editTag(of: window.id) },
                removeTag: { removeTag(from: window) }
            )
            .onContinuousHover(coordinateSpace: .global) { pointerMoved($0, over: window) }
            .transition(.opacity)
        }
    }

    private var noWindows: some View {
        ContentUnavailableView {
            unavailableLabel("No Open Windows", systemImage: "macwindow")
        } description: {
            Text("Windows you open appear here.")
        }
        .frame(height: 190)
    }

    private var accessibilityRequest: some View {
        ContentUnavailableView {
            unavailableLabel("Allow Accessibility Access", systemImage: "accessibility")
        } description: {
            Text("Orchard uses Accessibility to find, outline, and focus your windows.\nIt never captures their contents.")
        } actions: {
            Button("Open Accessibility Settings") { controller.requestAccessibilityAccess() }
                .buttonStyle(.borderedProminent)
        }
        .frame(height: 280)
    }

    /// The system's own title is too large for the menu before macOS 27.
    private func unavailableLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label {
            Text(title)
                .font(.title3.bold())
        } icon: {
            Image(systemName: systemImage)
        }
    }

    // MARK: Highlight

    /// In a search, Return focuses the best match without an arrow key. Before one, nothing is
    /// highlighted until the pointer or an arrow key picks a row.
    private func highlightedWindow(in list: WindowList) -> WindowRecord? {
        list.windows.first { $0.id == highlightedID } ?? (list.isSearch ? list.windows.first : nil)
    }

    private func moveHighlight(by offset: Int, scrolling proxy: ScrollViewProxy) {
        let list = self.list
        guard !list.windows.isEmpty else { return }
        let index: Int
        if let current = list.windows.firstIndex(where: { $0.id == highlightedWindow(in: list)?.id }) {
            index = min(max(current + offset, 0), list.windows.count - 1)
        } else {
            index = offset > 0 ? 0 : list.windows.count - 1
        }
        let window = list.windows[index]
        pointer.rest()
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
            highlightedID = window.id
        }
        // Not in `onChange`, which skips changes when several key presses arrive in one frame. Going
        // up, a section's first row brings its header along.
        let header = offset < 0 ? list.header(above: window.id) : nil
        proxy.scrollTo(header ?? .window(window.id))
        // The keyboard stays in the search field, so VoiceOver doesn't follow the highlight.
        AccessibilityNotification.Announcement(
            window.spokenDescription(isActive: window.id == controller.activeWindowID)
        )
        .post()
    }

    private func queryChanged(scrolling proxy: ScrollViewProxy) {
        pointer.rest()
        highlightedID = nil
        proxy.scrollTo(Self.listID, anchor: .top)
    }

    private func pointerMoved(_ phase: HoverPhase, over window: WindowRecord) {
        switch phase {
        case .active(let location):
            if pointer.moved(to: location) { highlightedID = window.id }
        case .ended:
            if pointer.hasHighlight, highlightedID == window.id { highlightedID = nil }
        }
    }

    // MARK: Actions

    private func menuOpened() {
        OrchardTelemetry.track(
            .menuPresented(
                windowCount: controller.windows.count,
                labeledWindowCount: controller.windows.filter(\.isTagged).count,
                accessibilityTrusted: controller.isAccessibilityTrusted
            )
        )
    }

    private func menuClosed() {
        saveTag()
        query = ""
        highlightedID = nil
        loginItemError = nil
    }

    private func returnPressed() {
        guard let window = highlightedWindow(in: list) else { return }
        focus(window)
    }

    private func escapePressed() {
        if query.isEmpty {
            dismiss()
        } else {
            query = ""
        }
    }

    private func focus(_ window: WindowRecord) {
        saveTag()
        if controller.focus(window.id) {
            dismiss()
        } else {
            NSSound.beep()
            controller.refresh()
        }
    }

    private func editTag(of windowID: WindowRecord.ID) {
        saveTag()
        // The row may have been drawn before a tag was saved, so it could have the title from then.
        guard let window = controller.windows.first(where: { $0.id == windowID }) else { return }
        draftTitle = window.customTitle ?? ""
        editCount += 1
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            edit = TagEdit(windowID: window.id, number: editCount)
        }
    }

    private func saveTag() {
        guard let edit else { return }
        endEditing()
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let window = controller.windows.first(where: { $0.id == edit.windowID }),
              title != window.customTitle ?? "" else { return }
        controller.rename(window.id, title: title)
    }

    /// A window can close while its tag is being edited.
    private func windowsChanged() {
        guard let edit, !controller.windows.contains(where: { $0.id == edit.windowID }) else { return }
        endEditing()
    }

    private func endEditing() {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            edit = nil
        }
    }

    private func removeTag(from window: WindowRecord) {
        if edit?.windowID == window.id { endEditing() }
        controller.clear(window.id)
    }

    private func opensAtLoginChanged() {
        do {
            try OrchardLaunchAtStartup.setEnabled(opensAtLogin)
            loginItemError = nil
        } catch {
            loginItemError = "Orchard couldn’t change Open at Login. \(error.localizedDescription)"
        }
    }

    private func quitButtonTapped() {
        OrchardTelemetry.track(.appQuit)
        OrchardTelemetry.flush()
        NSApplication.shared.terminate(nil)
    }
}

private struct SectionHeader: View {
    let section: WindowList.Section
    let count: Int
    let isOnlySection: Bool

    private var title: LocalizedStringKey {
        switch section {
        case .active: "Active Window"
        case .tagged: "Tagged"
        case .other: isOnlySection ? "Windows" : "Other Windows"
        }
    }

    var body: some View {
        HStack {
            Text(title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if section != .active {
                Text(count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel(count == 1 ? "1 window" : "\(count) windows")
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, RowMetrics.padding)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

/// Tells the pointer moving over rows from rows moving under a still pointer, as they do in a search
/// or when an arrow key scrolls the list. Only the pointer moving takes the highlight from the keyboard.
private final class PointerTracker {
    var location: CGPoint?
    private var restingPlace: CGPoint?
    private(set) var hasHighlight = false

    func moved(to location: CGPoint) -> Bool {
        self.location = location
        guard location != restingPlace else { return false }
        restingPlace = nil
        hasHighlight = true
        return true
    }

    /// Leaves the highlight to the keyboard until the pointer moves.
    func rest() {
        restingPlace = location
        hasHighlight = false
    }
}

private extension OrchardController {
    /// For the color pickers. A tag's color can change but not be removed on its own.
    subscript(colorOf windowID: WindowRecord.ID) -> OrchardColor? {
        get { windows.first { $0.id == windowID }?.color }
        set {
            guard let newValue else { return }
            setColor(windowID, color: newValue)
        }
    }
}

@MainActor
final class IdentityInspectorWindowController: NSWindowController {
    init(controller: OrchardController) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Window Identity"
        window.minSize = NSSize(width: 480, height: 400)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WindowIdentityInspector(controller: controller))
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private struct WindowIdentityInspector: View {
    @ObservedObject var controller: OrchardController
    @State private var selectedWindowID: String?

    private var inspectedWindowID: String? {
        selectedWindowID ?? controller.activeWindowID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Inspect", selection: $selectedWindowID) {
                Text("Follow active window").tag(String?.none)
                ForEach(controller.windows) { window in
                    Text("\(window.appName): \(window.displayTitle)").tag(Optional(window.id))
                }
            }
            .accessibilityIdentifier("identity-window-picker")

            if let id = inspectedWindowID,
               let window = controller.windows.first(where: { $0.id == id }),
               let diagnostics = controller.windowDiagnostics[id] {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        GroupBox("Why this tag?") {
                            VStack(alignment: .leading, spacing: 8) {
                                LabeledContent("Application", value: window.appName)
                                LabeledContent("Native title", value: window.nativeTitle)
                                LabeledContent("Tag", value: window.customTitle ?? "No title tag")
                                LabeledContent("Color", value: window.color?.displayName ?? "None")
                                LabeledContent("Identity source", value: diagnostics.sourceDescription)
                                    .accessibilityIdentifier("identity-source")
                                Text(diagnostics.persistenceDescription)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                        }
                        GroupBox("Observed identity") {
                            VStack(alignment: .leading, spacing: 8) {
                                LabeledContent("Orchard ID", value: diagnostics.windowID)
                                LabeledContent("Process ID", value: String(diagnostics.processIdentifier))
                                LabeledContent("Bundle ID", value: window.bundleIdentifier)
                                LabeledContent("AX document", value: diagnostics.document ?? "Not exposed")
                                LabeledContent("Resolved context", value: diagnostics.contextPath ?? "Unavailable")
                                if let head = diagnostics.head {
                                    LabeledContent("Git HEAD", value: head)
                                }
                                LabeledContent("Matching windows", value: String(diagnostics.matchingContextCount))
                                if let error = diagnostics.contextError {
                                    Text(error)
                                        .foregroundStyle(.red)
                                }
                            }
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                        }
                        GroupBox("Recent identity decisions") {
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(diagnostics.transitions.reversed()) { transition in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(transition.date.formatted(date: .omitted, time: .standard))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(transition.summary)
                                        if let previous = transition.previousWindowID,
                                           previous != transition.windowID {
                                            Text("\(previous) -> \(transition.windowID)")
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                        }
                    }
                    .textSelection(.enabled)
                }
            } else {
                ContentUnavailableView(
                    "No Window to Inspect",
                    systemImage: "macwindow",
                    description: Text("Focus another app or choose a live window. A pinned identity may have closed or changed.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text("Local diagnostics only. The latest 10 decisions per live window are included in Orchard's local snapshot, never telemetry.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(minWidth: 440, minHeight: 360)
    }
}
