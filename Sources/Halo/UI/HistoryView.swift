import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: ConversationStore
    @ObservedObject var history: ChatHistoryStore
    @State private var query = ""

    private var filtered: [ChatRecord] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return history.chats }
        return history.chats.filter { chat in
            chat.title.localizedCaseInsensitiveContains(q)
                || chat.messages.contains { $0.text.localizedCaseInsensitiveContains(q) }
        }
    }

    var body: some View {
        OverlayPanel(title: "Chats", close: { store.overlay = nil }) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Search chats", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5))

                if filtered.isEmpty {
                    Text(history.chats.isEmpty ? "No saved chats yet." : "No matches.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(filtered) { chat in
                            HistoryRow(chat: chat, isCurrent: chat.id == store.currentChatID,
                                       open: { store.open(chat) },
                                       delete: { store.deleteChat(chat.id) })
                        }
                    }
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let chat: ChatRecord
    let isCurrent: Bool
    let open: () -> Void
    let delete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(chat.title)
                    .font(.system(size: 13))
                    .lineLimit(1)
                Text(chat.updatedAt, format: .relative(presentation: .named))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if hovering {
                Button(action: delete) {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Delete chat")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(isCurrent || hovering ? Theme.surfaceStrong : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
    }
}
