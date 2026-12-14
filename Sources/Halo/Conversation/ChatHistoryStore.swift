import Foundation

/// A saved conversation. `sessionID` lets Claude Code resume it with full context.
struct ChatRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var sessionID: String?
    var messages: [ChatMessage]
    /// Optional so chats saved before this existed still load.
    var context: ContextUsage?
}

/// Persists chats as one JSON file each in ~/Library/Application Support/Halo/Chats.
@MainActor
final class ChatHistoryStore: ObservableObject {
    /// Most recently updated first.
    @Published private(set) var chats: [ChatRecord] = []

    private let directory: URL
    private let ioQueue = DispatchQueue(label: "app.halo.history", qos: .utility)

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("Halo/Chats", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        load()
    }

    func save(_ chat: ChatRecord) {
        chats.removeAll { $0.id == chat.id }
        chats.insert(chat, at: 0)
        let url = fileURL(chat.id)
        ioQueue.async {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let data = try? encoder.encode(chat) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func delete(_ id: UUID) {
        chats.removeAll { $0.id == id }
        let url = fileURL(id)
        ioQueue.async { try? FileManager.default.removeItem(at: url) }
    }

    func deleteAll() {
        let ids = chats.map(\.id)
        chats = []
        ioQueue.async { ids.forEach { try? FileManager.default.removeItem(at: self.fileURL($0)) } }
    }

    private nonisolated func fileURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        chats = files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(ChatRecord.self, from: Data(contentsOf: $0)) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }
}
