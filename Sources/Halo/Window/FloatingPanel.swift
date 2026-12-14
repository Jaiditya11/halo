import AppKit

/// A borderless-looking, non-activating panel that floats above other apps,
/// follows the user across Spaces and sits over full-screen apps.
final class FloatingPanel: NSPanel {
    var onEscape: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // Borderless: no title bar at all, so content starts at the very top edge.
        // Rounded corners come from the content view's mask; the shadow follows that shape.
        backgroundColor = .clear
        isOpaque = false

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        isMovableByWindowBackground = false // drag via the header only, so scrolling/selection work
        isReleasedWhenClosed = false
        hasShadow = true
        minSize = NSSize(width: 320, height: 200)
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        EditShortcuts.handle(event) || super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}
