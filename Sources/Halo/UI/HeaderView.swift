import SwiftUI

struct HeaderView: View {
    @ObservedObject var store: ConversationStore
    @ObservedObject var settings: SettingsStore
    var onHide: () -> Void = {}

    var body: some View {
        HStack(spacing: 6) {
            HaloMark(size: 13)
            Text("Halo")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.9))

            Spacer(minLength: 4)

            if store.isStreaming {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 16, height: 16)
            }
            UsageBadge(usage: store.usage) { store.toggle(.settings) }
            ModelMenu(settings: settings)
            IconButton(systemName: "clock.arrow.circlepath", help: "Chat history (⌘Y)") { store.toggle(.history) }
                .keyboardShortcut("y", modifiers: .command)
            IconButton(systemName: "square.and.pencil", help: "New chat (⌘N)") { store.newChat() }
                .keyboardShortcut("n", modifiers: .command)
            IconButton(systemName: "xmark", help: "Hide (Esc)", action: onHide)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(height: 40)
        .background(WindowDragArea())
    }
}

/// Compact model switcher; applies from the next message, even mid-conversation.
struct ModelMenu: View {
    @ObservedObject var settings: SettingsStore
    @State private var hovering = false

    var body: some View {
        Menu {
            ForEach(SettingsStore.modelPresets, id: \.id) { preset in
                Button {
                    settings.model = preset.id
                } label: {
                    if settings.model == preset.id {
                        Label(preset.label, systemImage: "checkmark")
                    } else {
                        Text(preset.label)
                    }
                }
            }
            Divider()
            Text("More models in Settings")
        } label: {
            HStack(spacing: 3) {
                Text(SettingsStore.label(for: settings.model))
                    .font(.system(size: 11.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(hovering ? .primary : .secondary)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Theme.surfaceStrong : Theme.surface))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help("Model")
    }
}
