import AppKit
import Combine
import SwiftUI

extension Notification.Name {
    static let haloFocusComposer = Notification.Name("HaloFocusComposer")
}

/// Owns the floating panel: show/hide, animation, frame persistence.
@MainActor
final class PanelController {
    private let panel: FloatingPanel
    private static let frameName = "HaloPanelFrame"
    private let material = NSVisualEffectView()
    private let store: ConversationStore
    private var themeObserver: AnyCancellable?

    init(store: ConversationStore, settings: SettingsStore) {
        self.store = store
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 280))

        // Vibrant material as the window's content view gives native rounded corners + blur.
        material.blendingMode = .behindWindow
        material.state = .active
        material.maskImage = Self.roundedMask(radius: Theme.windowRadius)

        var hideAction: () -> Void = {}
        var fillAction: () -> Void = {}
        let hosting = NSHostingView(rootView: ChatView(store: store, settings: settings, onHide: { hideAction() }, onFill: { fillAction() }))
        hosting.sizingOptions = [] // the window decides its size, not SwiftUI
        hosting.translatesAutoresizingMaskIntoConstraints = false
        material.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: material.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: material.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: material.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: material.bottomAnchor),
        ])
        panel.contentView = material

        if !panel.setFrameUsingName(Self.frameName) {
            panel.center()
        }
        panel.setFrameAutosaveName(Self.frameName)
        themeObserver = settings.$theme.sink { [weak self] theme in self?.apply(theme) }

        panel.onEscape = { [weak self, weak store] in
            if store?.dismissOverlay() == true { return } // Esc closes settings/history first
            self?.hide()
        }
        hideAction = { [weak self] in self?.hide() }
        fillAction = { [weak self] in self?.toggleFill() }
    }

    var isShown: Bool { panel.isVisible && panel.alphaValue > 0 }
    /// What `toggle()` will do next.
    var toggleWillHide: Bool { isShown && panel.isKeyWindow }

    func toggle() {
        // Visible but behind focus (user clicked another app) → bring it back instead of hiding.
        if isShown && panel.isKeyWindow { hide() } else { show() }
    }

    func show() {
        if !panel.isVisible {
            panel.alphaValue = 0
            ensureOnScreen()
        }
        // Become active so keystrokes land in the composer immediately;
        // hide() hands focus back to the previous app.
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        NotificationCenter.default.post(name: .haloFocusComposer, object: nil)
        store.panelDidShow()
    }

    /// `then` runs instead of handing focus back, e.g. to open another Halo window.
    func hide(then: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.panel.orderOut(nil)
                self?.store.panelDidHide()
                if let then { then() } else { NSApp.hide(nil) } // hiding returns focus to the app the user was in
            }
        })
    }

    private func apply(_ theme: AppTheme) {
        panel.appearance = theme.appearance
        material.material = theme == .light ? .popover : .hudWindow
    }

    /// Stretchable rounded-rect mask for the borderless window.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// Fills the screen below the menu bar, or goes back to the size it had before.
    func toggleFill() {
        guard let screen = panel.screen ?? NSScreen.main else { return }
        let full = screen.visibleFrame, frame = panel.frame, key = "HaloPanelFrameBeforeFill"
        // A point of slack: the system may round a window's frame.
        let isFull = abs(frame.width - full.width) < 2 && abs(frame.height - full.height) < 2
        if isFull {
            let before = NSRectFromString(UserDefaults.standard.string(forKey: key) ?? "")
            let usable = before.width >= panel.minSize.width && screen.visibleFrame.intersects(before)
            let size = NSSize(width: 480, height: 560)
            panel.setFrame(usable ? before : NSRect(x: full.midX - size.width / 2, y: full.midY - size.height / 2,
                                                   width: size.width, height: size.height), display: true, animate: true)
        } else {
            UserDefaults.standard.set(NSStringFromRect(frame), forKey: key)
            panel.setFrame(full, display: true, animate: true)
        }
    }

    /// If the saved frame is on a display that's gone, recentre.
    private func ensureOnScreen() {
        let visible = NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
        if !visible { panel.center() }
    }
}
