import AppKit
import Combine
import SwiftUI

/// The Workflows window: an ordinary window, unlike the floating chat panel.
/// Closing it leaves agents running.
@MainActor
final class WorkflowWindowController: NSObject, NSWindowDelegate {
    static let shared = WorkflowWindowController()

    /// Supplies the theme; set by the app delegate before the first `show`.
    var settings: SettingsStore?
    /// Opens Workflows from the chat panel; set by the app delegate.
    var openFromChat: () -> Void = {}

    private static let frameName = "HaloWorkflowsFrame"
    private var window: NSWindow?
    private let ui = WorkflowUIState()
    private var themeObserver: AnyCancellable?

    var isOpen: Bool { window?.isVisible == true || window?.isMiniaturized == true }

    func show(store: WorkflowStore) {
        let window = self.window ?? makeWindow(store: store)
        self.window = window
        if !isOpen && !store.profile.isUsable { ui.tab = .profile }
        NSApp.setActivationPolicy(.regular) // so it appears in ⌘Tab and the Dock
        NSApp.activate()
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        centerWindowButtons()
        // Opening the window must not leave the cursor in the first field.
        DispatchQueue.main.async { window.makeFirstResponder(nil) }
    }

    private func makeWindow(store: WorkflowStore) -> NSWindow {
        let settings = self.settings ?? SettingsStore()
        let window = EditableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Halo Workflows"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden // the header carries the name and tabs
        window.isReleasedWhenClosed = false
        window.canHide = false // hiding the chat panel hides the app; this window stays
        window.minSize = NSSize(width: 820, height: 560)
        window.delegate = self
        window.collectionBehavior.insert(.fullScreenPrimary)

        let material = NSVisualEffectView()
        material.material = .underWindowBackground
        material.blendingMode = .behindWindow
        material.state = .active
        let hosting = NSHostingView(rootView: WorkflowThemedRoot(store: store, settings: settings, ui: ui))
        hosting.sizingOptions = [] // the window decides its size, not SwiftUI
        hosting.translatesAutoresizingMaskIntoConstraints = false
        material.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: material.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: material.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: material.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: material.bottomAnchor),
        ])
        window.contentView = material
        themeObserver = settings.$theme.sink { [weak window] theme in window?.appearance = theme.appearance }

        if !window.setFrameUsingName(Self.frameName) { window.center() }
        window.setFrameAutosaveName(Self.frameName)
        return window
    }

    /// The header is taller than a title bar, so the close, minimise and zoom buttons are centred on it.
    /// AppKit puts them back on resize and when leaving full screen.
    private func centerWindowButtons() {
        guard let window, !window.styleMask.contains(.fullScreen),
              let bar = window.standardWindowButton(.closeButton)?.superview, let container = bar.superview else { return }
        let height = WorkflowRootView.headerHeight
        container.frame = NSRect(x: 0, y: window.frame.height - height, width: container.frame.width, height: height)
        bar.frame = container.bounds
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = window.standardWindowButton(type) else { continue }
            button.setFrameOrigin(NSPoint(x: button.frame.origin.x, y: (height - button.frame.height) / 2))
        }
    }

    func windowDidResize(_ notification: Notification) { centerWindowButtons() }
    func windowDidBecomeKey(_ notification: Notification) { centerWindowButtons() }
    func windowDidResignKey(_ notification: Notification) { centerWindowButtons() }
    func windowWillEnterFullScreen(_ notification: Notification) { ui.isFullScreen = true }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { ui.isFullScreen = false }
    func windowDidExitFullScreen(_ notification: Notification) {
        ui.isFullScreen = false
        centerWindowButtons()
    }

    func toggleFullScreen() { window?.toggleFullScreen(nil) }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
