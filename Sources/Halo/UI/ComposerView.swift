import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ComposerView: View {
    @ObservedObject var store: ConversationStore
    @Binding var draft: String
    @State private var textHeight: CGFloat = 20

    private var canSend: Bool {
        store.canSend && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !store.pending.isEmpty
                          || store.selection != nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let selection = store.selection {
                SelectionChip(text: selection) { store.selection = nil }
            }
            if !store.pending.isEmpty {
                AttachmentStrip(attachments: store.pending, onRemove: store.removePending)
            }

            HStack(alignment: .bottom, spacing: 4) {
                IconButton(systemName: "gearshape", help: "Settings (⌘,)") { store.toggle(.settings) }
                    .keyboardShortcut(",", modifiers: .command)
                IconButton(systemName: "plus", help: "Attach files", action: pickFiles)
                IconButton(systemName: "camera.viewfinder", help: "Screenshot an area", action: takeScreenshot)

                ZStack(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Ask anything…")
                            .font(.system(size: 13.5))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 1)
                            .padding(.top, 2) // same as the text view's inset, so it lines up with typed text
                            .allowsHitTesting(false)
                    }
                    ComposerTextView(
                        text: $draft,
                        height: $textHeight,
                        onSubmit: submit,
                        onPasteAttachments: { result in store.attach(result.items, errors: result.errors) }
                    )
                    .frame(height: textHeight)
                }
                .padding(.vertical, 3)

                if let context = store.context {
                    ContextRing(context: context)
                }
                sendButton
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .padding(.top, 6)
    }

    @ViewBuilder
    private var sendButton: some View {
        if store.isStreaming {
            Button(action: store.stop) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.surfaceStrong))
            }
            .buttonStyle(.plain)
            .help("Stop")
        } else {
            Button(action: submit) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(canSend ? Color.black : Color.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(canSend ? Theme.accent : Theme.surfaceStrong))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help("Send (↩)")
        }
    }

    private func submit() {
        guard canSend else { return }
        store.send(draft)
        draft = ""
    }

    private func takeScreenshot() {
        // No permission pre-check: CGPreflightScreenCaptureAccess stays false until Halo relaunches,
        // even after the user allows it. If access is really missing, macOS asks on its own.
        let window = NSApp.windows.first { $0 is FloatingPanel }
        ScreenshotTaker.captureRegion(hiding: window) { attachment in
            if let attachment { store.attach([attachment]) }
            NotificationCenter.default.post(name: .haloFocusComposer, object: nil)
        }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.message = "Choose images, PDFs or text files to attach"
        panel.prompt = "Attach"
        // Above Halo's floating panel.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.begin { response in
            guard response == .OK else { return }
            let result = PasteboardReader.stage(panel.urls)
            store.attach(result.items, errors: result.errors)
            NotificationCenter.default.post(name: .haloFocusComposer, object: nil)
        }
    }
}

// MARK: Attachment chips

/// The text picked up from the app the user was in.
struct SelectionChip: View {
    let text: String
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "text.quote")
                .font(.system(size: 11))
                .foregroundStyle(Theme.accent)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Don't send the selected text")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surfaceStrong))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
        .help(text.count > 600 ? String(text.prefix(600)) + "…" : text)
    }
}

struct AttachmentStrip: View {
    let attachments: [Attachment]
    var onRemove: ((UUID) -> Void)?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(attachments) { item in
                    AttachmentChip(attachment: item, onRemove: onRemove.map { remove in { remove(item.id) } })
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
        }
    }
}

struct AttachmentChip: View {
    let attachment: Attachment
    var onRemove: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            thumbnail
            Text(attachment.name)
                .font(.system(size: 11.5))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 140, alignment: .leading)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Remove")
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, onRemove == nil ? 8 : 6)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surfaceStrong))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(attachment.url) }
        .help("Double-click to open")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if attachment.kind == .image, let image = NSImage(contentsOf: attachment.url) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            Image(systemName: attachment.kind == .pdf ? "doc.richtext" : "doc.text")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
        }
    }
}

// MARK: Text input

/// NSTextView-backed input: Enter sends, Shift+Enter inserts a newline, grows to ~7 lines,
/// and pasted files/images become attachments.
struct ComposerTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    var onSubmit: () -> Void
    var onPasteAttachments: ((items: [Attachment], errors: [String])) -> Void

    static let minHeight: CGFloat = 20
    static let maxHeight: CGFloat = 140

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let tv = PasteAwareTextView(frame: .zero)
        tv.minSize = .zero
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)

        tv.delegate = context.coordinator
        tv.drawsBackground = false
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.font = .systemFont(ofSize: 13.5)
        tv.textColor = .labelColor
        tv.insertionPointColor = Theme.accentNSColor
        tv.textContainerInset = NSSize(width: 0, height: 2)
        tv.textContainer?.lineFragmentPadding = 0
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.string = text
        tv.onPasteAttachments = { [weak coordinator = context.coordinator] result in
            coordinator?.parent.onPasteAttachments(result)
        }

        scroll.documentView = tv
        context.coordinator.textView = tv
        context.coordinator.observeFocusRequests()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? NSTextView else { return }
        if tv.string != text {
            tv.string = text
            context.coordinator.recalculateHeight()
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ComposerTextView
        weak var textView: NSTextView?
        private var focusObserver: NSObjectProtocol?

        init(_ parent: ComposerTextView) { self.parent = parent }

        deinit {
            if let focusObserver { NotificationCenter.default.removeObserver(focusObserver) }
        }

        func observeFocusRequests() {
            focusObserver = NotificationCenter.default.addObserver(forName: .haloFocusComposer, object: nil, queue: .main) { [weak self] _ in
                guard let tv = self?.textView else { return }
                tv.window?.makeFirstResponder(tv)
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            parent.text = tv.string
            recalculateHeight()
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                    textView.insertNewlineIgnoringFieldEditor(nil)
                } else {
                    parent.onSubmit()
                }
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                textView.window?.cancelOperation(nil) // closes overlay or hides the panel
                return true
            default:
                return false
            }
        }

        func recalculateHeight() {
            guard let tv = textView, let container = tv.textContainer, let layout = tv.layoutManager else { return }
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container).height + tv.textContainerInset.height * 2
            let clamped = min(max(used, ComposerTextView.minHeight), ComposerTextView.maxHeight)
            if abs(clamped - parent.height) > 0.5 {
                DispatchQueue.main.async { self.parent.height = clamped }
            }
            tv.enclosingScrollView?.hasVerticalScroller = used > ComposerTextView.maxHeight
        }
    }
}

/// Intercepts ⌘V: files and images become attachments, text pastes normally.
final class PasteAwareTextView: NSTextView {
    var onPasteAttachments: (((items: [Attachment], errors: [String])) -> Void)?

    // Belt and braces: catch editing shortcuts even if the window didn't route them.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, EditShortcuts.handle(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), EditShortcuts.handle(event) { return }
        super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
        if let result = PasteboardReader.attachments(from: .general) {
            onPasteAttachments?(result)
        } else {
            super.paste(sender)
        }
    }

    // Files dragged straight onto the text field attach instead of inserting their path.
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let result = PasteboardReader.attachments(from: sender.draggingPasteboard) {
            onPasteAttachments?(result)
            return true
        }
        return super.performDragOperation(sender)
    }
}
