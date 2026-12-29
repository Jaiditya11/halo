import SwiftUI

struct HeaderView: View {
    @ObservedObject var store: ConversationStore
    @ObservedObject var settings: SettingsStore
    var onHide: () -> Void = {}
    var onFill: () -> Void = {}

    var body: some View {
        HStack(spacing: 6) {
            // In a very narrow window the name gives way to the buttons.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { HaloMark(size: 13); name }
                HaloMark(size: 13)
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            if store.isStreaming {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 16, height: 16)
            }
            UsageBadge(usage: store.usage) { store.toggle(.settings) }
            ModelMenu(settings: settings)
            IconButton(systemName: "briefcase", help: "Workflows (⌘J)") { WorkflowWindowController.shared.openFromChat() }
                .keyboardShortcut("j", modifiers: .command)
            IconButton(systemName: "clock.arrow.circlepath", help: "Chat history (⌘Y)") { store.toggle(.history) }
                .keyboardShortcut("y", modifiers: .command)
            IconButton(systemName: "square.and.pencil", help: "New chat (⌘N)") { store.newChat() }
                .keyboardShortcut("n", modifiers: .command)
            IconButton(systemName: "arrow.up.left.and.arrow.down.right", help: "Full screen, or back (⌃⌘F)", action: onFill)
                .keyboardShortcut("f", modifiers: [.command, .control])
            IconButton(systemName: "xmark", help: "Hide (Esc)", action: onHide)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(height: 40)
        .background(WindowDragArea())
    }

    private var name: some View {
        Text("Halo")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.primary.opacity(0.9))
            .fixedSize()
    }
}

/// Marks a feature that is still in beta.
struct BetaTag: View {
    var body: some View {
        Text("Beta")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 6)
            .frame(height: 16)
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.55)))
            .fixedSize()
            .help("Workflows is in beta. Things may break or change.")
            .accessibilityLabel("Beta")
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
