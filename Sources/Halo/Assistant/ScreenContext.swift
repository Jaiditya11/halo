import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

/// Reads the text selected in the app the user was in, through the Accessibility API.
/// Needs Halo to be allowed under Privacy & Security → Accessibility.
enum SelectionReader {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to the Accessibility list.
    static func requestAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// The frontmost app's selected text, or nil (no permission, nothing selected, or Halo is in front).
    static func selectedText() -> String? {
        guard isTrusted, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 0.3)
        // Chromium and Electron apps (Chrome, Slack, VS Code…) only build their tree once asked.
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement // swiftlint:disable:this force_cast
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String else { return nil }
        return clean(text)
    }

    /// Fallback for apps that don't expose their selection (Warp, VS Code, Slack…): press ⌘C in the
    /// frontmost app, read the clipboard, then put the user's clipboard back. Nil if nothing was copied.
    static func selectedTextViaCopy() -> String? {
        guard isTrusted, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let pasteboard = NSPasteboard.general
        let saved = snapshot(pasteboard)
        let before = pasteboard.changeCount

        // Explicit flags: the user is still holding ⌘⇧ from the shortcut, and ⌘⇧C means something else.
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: down)
            event?.flags = .maskCommand
            event?.postToPid(app.processIdentifier)
        }

        let deadline = Date().addingTimeInterval(0.3)
        while pasteboard.changeCount == before && Date() < deadline { usleep(10_000) }
        guard pasteboard.changeCount != before else { return nil } // nothing selected
        let text = pasteboard.string(forType: .string)
        restore(saved, to: pasteboard)
        return text.flatMap(clean)
    }

    private static func clean(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(20_000))
    }

    private static func snapshot(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var types: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types { if let data = item.data(forType: type) { types[type] = data } }
            return types
        }
    }

    private static func restore(_ items: [[NSPasteboard.PasteboardType: Data]], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        pasteboard.writeObjects(items.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        })
    }
}

/// The system's region screenshot tool (the one behind ⌘⇧4), saved straight into Halo's attachments.
@MainActor
enum ScreenshotTaker {
    /// Hides `window`, lets the user drag a region (Space switches to window mode, Esc cancels),
    /// then shows the window again. Calls back with nil if cancelled.
    static func captureRegion(hiding window: NSWindow?, completion: @escaping @MainActor (Attachment?) -> Void) {
        let destination = AttachmentStager.newURL(for: "Screenshot.png")
        window?.orderOut(nil)
        CaptureBorder.show()

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", destination.path] // interactive, no shutter sound
        process.terminationHandler = { _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    CaptureBorder.hide()
                    NSApp.activate()
                    window?.makeKeyAndOrderFront(nil)
                    let saved = FileManager.default.fileExists(atPath: destination.path)
                    completion(saved ? Attachment(kind: .image, name: "Screenshot.png", path: destination.path) : nil)
                }
            }
        }
        // Let the panel disappear before the crosshair appears.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            do { try process.run() } catch {
                CaptureBorder.hide()
                window?.makeKeyAndOrderFront(nil)
                completion(nil)
            }
        }
    }
}

/// A golden glow around every screen while a screenshot is being taken, so it's clear
/// Halo is waiting for a selection rather than closed. Click-through and kept out of the capture.
@MainActor
enum CaptureBorder {
    private static var windows: [NSWindow] = []

    static func show() {
        hide(animated: false)
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.sharingType = .none // not part of the screenshot
            window.level = .statusBar
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: CaptureBorderView(showHint: screen == NSScreen.main))
            hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
            window.contentView = hosting
            window.setFrame(screen.frame, display: false)
            window.alphaValue = 0
            window.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.15; window.animator().alphaValue = 1 }
            windows.append(window)
        }
    }

    static func hide(animated: Bool = true) {
        let closing = windows
        windows = []
        guard animated else { closing.forEach { $0.orderOut(nil) }; return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            closing.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            MainActor.assumeIsolated { closing.forEach { $0.orderOut(nil) } }
        })
    }
}

private struct CaptureBorderView: View {
    let showHint: Bool
    private let gold = Color(red: 0.98, green: 0.80, blue: 0.45)

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .strokeBorder(gold, lineWidth: 4)
                .shadow(color: gold.opacity(0.9), radius: 10)
                .shadow(color: gold.opacity(0.5), radius: 24)
            if showHint {
                HStack(spacing: 7) {
                    Image(systemName: "camera.viewfinder").font(.system(size: 12, weight: .semibold))
                    Text("Halo: drag to capture an area  ·  Space for a window  ·  Esc to cancel")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(gold))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                .padding(.top, 44)
            }
        }
        .ignoresSafeArea()
    }
}
