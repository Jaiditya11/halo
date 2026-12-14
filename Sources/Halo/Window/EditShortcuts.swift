import AppKit

/// Standard editing shortcuts, handled by the window itself.
/// Halo's panel can be key while the app isn't active (non-activating panel), and then the
/// main menu never sees ⌘V/⌘C/…; routing them here makes them work regardless.
enum EditShortcuts {
    static func handle(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return false }

        let action: Selector?
        switch (flags, key) {
        case ([.command], "v"): action = #selector(NSText.paste(_:))
        case ([.command], "c"): action = #selector(NSText.copy(_:))
        case ([.command], "x"): action = #selector(NSText.cut(_:))
        case ([.command], "a"): action = #selector(NSText.selectAll(_:))
        case ([.command], "z"): action = Selector(("undo:"))
        case ([.command, .shift], "z"): action = Selector(("redo:"))
        case ([.command, .option, .shift], "v"): action = #selector(NSTextView.pasteAsPlainText(_:))
        default: action = nil
        }
        guard let action else { return false }
        return NSApp.sendAction(action, to: nil, from: nil)
    }
}

/// Plain window that also honours the editing shortcuts (used for code windows).
final class EditableWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        EditShortcuts.handle(event) || super.performKeyEquivalent(with: event)
    }
}
