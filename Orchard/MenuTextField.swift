import AppKit
import SwiftUI

/// The menu's text fields: one finds a window, the other names its tag. They're AppKit-backed so that
/// ↑, ↓, Return, and Esc reach the menu instead of the field editor, and so that the right one always
/// has the keyboard. SwiftUI's focus sometimes misses a field that has just appeared.
struct MenuTextField: NSViewRepresentable {
    enum Purpose {
        case search
        case tag
    }

    let purpose: Purpose
    @Binding var text: String
    /// Whether typing goes here. The search field gives it up while a tag is being edited.
    var hasKeyboard = true
    var onMove: ((Int) -> Void)?
    let onSubmit: () -> Void
    let onCancel: () -> Void
    /// The keyboard went to another field.
    var onEnd: () -> Void = {}

    func makeNSView(context: Context) -> KeyWindowTextField {
        let field = KeyWindowTextField()
        switch purpose {
        case .search:
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = .preferredFont(forTextStyle: .title3)
            field.placeholderString = "Find a window"
            field.setAccessibilityIdentifier("window-search")
            field.setAccessibilityLabel("Find a window")
            field.setAccessibilityHelp(
                "Use the Up Arrow and Down Arrow keys to choose a window, then press Return to focus it."
            )
        case .tag:
            field.bezelStyle = .roundedBezel
            field.placeholderString = "Name this window"
            field.selectsTextOnFocus = true
            field.setAccessibilityIdentifier("tag-title")
            field.setAccessibilityLabel("Tag")
        }
        field.delegate = context.coordinator
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.hasKeyboard = hasKeyboard
        return field
    }

    func updateNSView(_ field: KeyWindowTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if field.hasKeyboard != hasKeyboard {
            field.hasKeyboard = hasKeyboard
            field.takeKeyboard()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: MenuTextField

        init(parent: MenuTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            parent.onEnd()
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy selector: Selector
        ) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                guard let onMove = parent.onMove else { return false }
                onMove(-1)
            case #selector(NSResponder.moveDown(_:)):
                guard let onMove = parent.onMove else { return false }
                onMove(1)
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
            default:
                return false
            }
            return true
        }
    }
}

/// Takes the keyboard when it appears, and whenever its window becomes key. The menu's window is kept
/// between openings, so appearing isn't enough.
final class KeyWindowTextField: NSTextField {
    var hasKeyboard = true
    var selectsTextOnFocus = false

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        if let newWindow {
            center.addObserver(
                self,
                selector: #selector(takeKeyboard),
                name: NSWindow.didBecomeKeyNotification,
                object: newWindow
            )
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        takeKeyboard()
    }

    /// Waits a turn, because SwiftUI may still be adding or removing the views around the field. By
    /// then, the keyboard may belong to the other one.
    @objc func takeKeyboard() {
        DispatchQueue.main.async { [weak self] in
            guard let self, hasKeyboard, let window, currentEditor() == nil else { return }
            window.makeFirstResponder(self)
            if !selectsTextOnFocus {
                currentEditor()?.selectedRange = NSRange(location: stringValue.utf16.count, length: 0)
            }
        }
    }
}
