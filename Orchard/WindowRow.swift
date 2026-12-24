import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A window in the menu: its app's icon, then its tag, or its own title if it has none. Clicking
/// anywhere on it focuses the window.
struct WindowRow: View {
    let window: WindowRecord
    let isActive: Bool
    let isHighlighted: Bool
    /// Search results have no headers, so the row says which window is active.
    let isResult: Bool
    /// Whether ⌘E edits this window's tag.
    let hasEditShortcut: Bool
    /// The search, emphasized where it matches.
    let query: String
    let highlight: Namespace.ID
    @Binding var color: OrchardColor?
    let focusWindow: () -> Void
    let editTag: () -> Void
    let removeTag: () -> Void

    private var editTitle: String {
        window.isTagged ? "Edit Tag" : "Add Tag"
    }

    private var showsTagButton: Bool {
        isHighlighted || (isActive && !isResult)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: focusWindow) {
                HStack(spacing: RowMetrics.spacing) {
                    AppIcon(bundleIdentifier: window.bundleIdentifier)
                        .frame(width: iconSize, height: iconSize)
                        .frame(width: RowMetrics.iconColumn)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            if let color = window.tagColor {
                                Circle()
                                    .fill(color.swiftUIColor)
                                    .frame(width: 9, height: 9)
                                    .transition(.scale.combined(with: .opacity))
                            }
                            Text(AttributedString(window.displayTitle, emphasizing: query))
                                .fontWeight(window.isTagged ? .medium : .regular)
                        }
                        if window.isTagged, let detail = window.detail {
                            Text(AttributedString(detail, emphasizing: query))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if isResult && isActive {
                        Text("Active")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, RowMetrics.padding)
                // Leaves room for the tag button, so a long title doesn't reflow under the pointer.
                .padding(.trailing, showsTagButton ? 0 : RowMetrics.tagButtonWidth)
                .padding(.vertical, window.isTagged ? 5 : 4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(helpText)
            .accessibilityIdentifier("window-row-\(window.id)")
            .accessibilityLabel(window.spokenDescription(isActive: isActive))
            .accessibilityHint("Focuses the window")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
            .accessibilityAction(named: editTitle, editTag)

            if showsTagButton {
                Button(editTitle, systemImage: "tag", action: editTag)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .keyboardShortcut(hasEditShortcut ? KeyboardShortcut("e") : nil)
                    .help("\(editTitle) (⌘E)")
                    .accessibilityIdentifier("edit-tag-\(window.id)")
                    .padding(.trailing, RowMetrics.padding)
                    .frame(width: RowMetrics.tagButtonWidth, alignment: .trailing)
            }
        }
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: RowMetrics.cornerRadius)
                    .fill(.fill.secondary)
                    .matchedGeometryEffect(id: "highlight", in: highlight)
            }
        }
        .contextMenu {
            Button("Focus Window", action: focusWindow)
            Divider()
            Button(editTitle, action: editTag)
            Picker("Tag Color", selection: $color) {
                ForEach(OrchardColor.allCases) { option in
                    // The system rings the choice in the accent color, which clashes with the others.
                    Label(
                        option.displayName,
                        systemImage: option == color ? "largecircle.fill.circle" : "circle.fill"
                    )
                    .tint(option.swiftUIColor)
                    .tag(Optional(option))
                }
            }
            .pickerStyle(.palette)
            .paletteSelectionEffect(.custom)
            if window.isTagged {
                Button("Remove Tag", action: removeTag)
            }
        }
    }

    private var iconSize: CGFloat {
        window.isTagged ? RowMetrics.iconColumn : 20
    }

    private var helpText: String {
        [window.displayTitle, window.detail].compactMap { $0 }.joined(separator: "\n")
    }
}

/// A row while its tag is edited: the title, and a row of tag colors like Finder's.
struct TagEditor: View {
    let window: WindowRecord
    @Binding var title: String
    @Binding var color: OrchardColor?
    let save: () -> Void
    let cancel: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: RowMetrics.spacing) {
            AppIcon(bundleIdentifier: window.bundleIdentifier)
                .frame(width: RowMetrics.iconColumn, height: RowMetrics.iconColumn)
            VStack(alignment: .leading, spacing: 6) {
                // Moving to the search field saves too, as clicking away from a file's name in Finder does.
                MenuTextField(
                    purpose: .tag,
                    text: $title,
                    onSubmit: save,
                    onCancel: cancel,
                    onEnd: save
                )
                HStack {
                    TagColorPicker(selection: $color)
                    Spacer()
                    if window.isTagged {
                        Button("Remove Tag", action: remove)
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                    }
                }
            }
        }
        .padding(RowMetrics.padding)
        .background(.fill.tertiary, in: .rect(cornerRadius: RowMetrics.cornerRadius))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tag for \(window.nativeTitle)")
        .accessibilityIdentifier("tag-editor")
    }
}

private struct TagColorPicker: View {
    @Binding var selection: OrchardColor?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(OrchardColor.allCases) { color in
                Button {
                    selection = color
                } label: {
                    Circle()
                        .fill(color.swiftUIColor)
                        .frame(width: 14, height: 14)
                        .padding(3)
                        .overlay {
                            if color == selection {
                                Circle().strokeBorder(color.swiftUIColor, lineWidth: 1.5)
                            }
                        }
                        .padding(1)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(color.displayName)
                .accessibilityLabel(color.displayName)
                .accessibilityAddTraits(color == selection ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tag Color")
    }
}

/// An app's icon. Looking one up reads the app's bundle, so each is kept.
private struct AppIcon: View {
    let bundleIdentifier: String

    var body: some View {
        Image(nsImage: Self.icon(for: bundleIdentifier))
            .resizable()
            .accessibilityHidden(true)
    }

    private static var icons: [String: NSImage] = [:]

    private static func icon(for bundleIdentifier: String) -> NSImage {
        if let icon = icons[bundleIdentifier] { return icon }
        let workspace = NSWorkspace.shared
        let icon = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleIdentifier).first?.icon
            ?? workspace.urlForApplication(withBundleIdentifier: bundleIdentifier)
            .map { workspace.icon(forFile: $0.path) }
            ?? workspace.icon(for: .applicationBundle)
        icons[bundleIdentifier] = icon
        return icon
    }
}

/// Headers and icons line up with the search field, 14 points from the edge: `padding` inside the
/// list's own 6.
enum RowMetrics {
    static let iconColumn: CGFloat = 28
    static let spacing: CGFloat = 9
    static let padding: CGFloat = 8
    static let cornerRadius: CGFloat = 8
    static let tagButtonWidth: CGFloat = 32
}

extension OrchardColor {
    var swiftUIColor: Color {
        Color(nsColor: nsColor)
    }
}

private extension AttributedString {
    /// `string`, with the first match for each word of `query` emphasized.
    init(_ string: String, emphasizing query: String) {
        self.init(string)
        for word in query.split(whereSeparator: \.isWhitespace) {
            if let match = range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
                self[match].inlinePresentationIntent = .stronglyEmphasized
            }
        }
    }
}
