import AppKit
import SwiftUI

/// Live model behind an external code window.
@MainActor
final class CodeDocument: ObservableObject {
    @Published var code: String
    @Published var isLive: Bool
    let language: String

    init(code: String, language: String, isLive: Bool) {
        self.code = code
        self.language = language
        self.isLive = isLive
    }
}

/// Opens code blocks in their own resizable windows, keyed per block so a window
/// keeps receiving the block's text while it streams.
@MainActor
final class CodeWindowManager {
    static let shared = CodeWindowManager()

    private var windows: [String: (window: NSWindow, document: CodeDocument)] = [:]
    private var closeObservers: [String: NSObjectProtocol] = [:]

    func open(key: String, language: String, code: String, isLive: Bool) {
        if let existing = windows[key] {
            existing.document.code = code
            existing.document.isLive = isLive
            existing.window.makeKeyAndOrderFront(nil)
            return
        }

        let document = CodeDocument(code: code, language: language, isLive: isLive)
        let window = EditableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Halo — \(language.isEmpty ? "Code" : language)"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden // our header already shows the language
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = CodeWindowView.background
        window.level = .floating // stays above other apps, like Halo itself
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 360, height: 220)
        window.contentView = NSHostingView(rootView: CodeWindowView(document: document))
        window.center()
        if let last = windows.values.first?.window { window.cascadeTopLeft(from: last.frame.origin) }

        windows[key] = (window, document)
        closeObservers[key] = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.forget(key) }
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func update(key: String, code: String, isLive: Bool) {
        guard let entry = windows[key] else { return }
        if entry.document.code != code { entry.document.code = code }
        if entry.document.isLive != isLive { entry.document.isLive = isLive }
    }

    private func forget(_ key: String) {
        if let observer = closeObservers.removeValue(forKey: key) {
            NotificationCenter.default.removeObserver(observer)
        }
        windows.removeValue(forKey: key)
    }
}

struct CodeWindowView: View {
    @ObservedObject var document: CodeDocument
    @State private var copied = false

    static let background = NSColor(red: 0.082, green: 0.071, blue: 0.063, alpha: 1)

    private var lineCount: Int { document.code.reduce(1) { $1 == "\n" ? $0 + 1 : $0 } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(document.language.isEmpty ? "code" : document.language)
                    .font(.system(size: 12, weight: .medium))
                Text("\(lineCount) lines")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                if document.isLive {
                    StreamingIndicator(label: "Writing…")
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(document.code, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.leading, 80) // clear of the traffic lights
            .padding(.trailing, 14)
            .frame(height: 38)

            Divider().opacity(0.4)

            CodeTextView(code: document.code, language: document.language, followTail: document.isLive)
        }
        .background(Color(nsColor: Self.background))
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
    }
}

/// Read-only NSTextView: fast for long code, no wrapping, selectable, follows the tail while streaming.
struct CodeTextView: NSViewRepresentable {
    let code: String
    let language: String
    let followTail: Bool

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        let tv = NSTextView(frame: .zero)
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.isRichText = false
        tv.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        tv.textColor = NSColor(white: 0.9, alpha: 1)
        tv.textContainerInset = NSSize(width: 18, height: 14)
        tv.minSize = .zero
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = true
        tv.autoresizingMask = [.width, .height]
        tv.textContainer?.widthTracksTextView = false
        tv.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        tv.defaultParagraphStyle = paragraph
        tv.typingAttributes[.paragraphStyle] = paragraph

        scroll.documentView = tv
        apply(code, to: tv)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? NSTextView, tv.string != code else { return }
        apply(code, to: tv)
        if followTail { tv.scrollToEndOfDocument(nil) }
    }

    private func apply(_ code: String, to tv: NSTextView) {
        let highlighted = SyntaxHighlighter.attributed(
            code, language: language,
            font: .monospacedSystemFont(ofSize: 13, weight: .regular),
            paragraph: tv.defaultParagraphStyle ?? .default
        )
        tv.textStorage?.setAttributedString(highlighted)
    }
}
