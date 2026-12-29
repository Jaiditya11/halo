import SwiftUI
import UniformTypeIdentifiers

struct ChatView: View {
    @ObservedObject var store: ConversationStore
    @ObservedObject var settings: SettingsStore
    var onHide: () -> Void = {}
    var onFill: () -> Void = {}
    @State private var draft = ""
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(store: store, settings: settings, onHide: onHide, onFill: onFill)
            Divider().opacity(0.35)

            if store.messages.isEmpty {
                EmptyStateView()
            } else {
                conversation
            }

            if let notice = store.systemNotice {
                NoticeBar(text: notice) { store.systemNotice = nil }
            }

            if let prompt = store.permissionQueue.first {
                PermissionCard(prompt: prompt, remaining: store.permissionQueue.count - 1) { allow, always in
                    store.answer(prompt, allow: allow, always: always)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            ComposerView(store: store, draft: $draft)
        }
        .overlay {
            switch store.overlay {
            case .settings:
                SettingsView(settings: settings, history: store.history, usage: store.usage) { store.overlay = nil }
                    .transition(.opacity)
            case .history:
                HistoryView(store: store, history: store.history)
                    .transition(.opacity)
            case nil:
                EmptyView()
            }
        }
        .animation(.easeOut(duration: 0.15), value: store.overlay)
        .background {
            if let fill = Theme.windowFill(settings.theme) {
                RoundedRectangle(cornerRadius: Theme.windowRadius).fill(fill)
            }
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: Theme.windowRadius)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(RoundedRectangle(cornerRadius: Theme.windowRadius).fill(Theme.accent.opacity(0.08)))
                    .overlay(Label("Drop to attach", systemImage: "paperclip").font(.system(size: 13, weight: .medium)))
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $dropTargeted, perform: handleDrop)
        .clipShape(RoundedRectangle(cornerRadius: Theme.windowRadius)) // keep sheets inside the rounded window
        .ignoresSafeArea() // no reserved title-bar strip: header sits at the very top
        .environment(\.haloTheme, settings.theme)
        .tint(Theme.accent)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async {
                        let result = PasteboardReader.stage([url])
                        store.attach(result.items, errors: result.errors)
                    }
                }
            } else if provider.canLoadObject(ofClass: NSImage.self) {
                handled = true
                _ = provider.loadObject(ofClass: NSImage.self) { object, _ in
                    guard let image = object as? NSImage else { return }
                    DispatchQueue.main.async {
                        do { store.attach([try AttachmentStager.stage(image: image, suggestedName: "Dropped image")]) }
                        catch { store.attach([], errors: [error.localizedDescription]) }
                    }
                }
            }
        }
        if handled { NotificationCenter.default.post(name: .haloFocusComposer, object: nil) }
        return handled
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { // not Lazy: lazy rows leave blank gaps when a streaming message grows
                    ForEach(store.messages) { message in
                        MessageView(message: message, activity: message.isStreaming ? store.activity : nil)
                            .id(message.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.automatic)
            .onChange(of: store.messages.last?.text) { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: store.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
    }
}

private struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            HaloMark(size: 34)
            Text("Ask anything")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary.opacity(0.85))
            Text("⌘⇧Space to summon · Esc to hide")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button { WorkflowWindowController.shared.openFromChat() } label: {
                Label("Workflows (beta): job applications", systemImage: "briefcase")
            }
            .buttonStyle(SecondaryButtonStyle())
            .padding(.top, 8)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct NoticeBar: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle")
            Text(text).lineLimit(2)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}
