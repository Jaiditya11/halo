import Combine
import Foundation

struct ChatMessage: Identifiable, Equatable, Codable {
    enum Role: String, Codable { case user, assistant }
    var id = UUID()
    let role: Role
    var text: String
    var isStreaming = false
    var error: String?
    /// Summarised reasoning for assistant messages.
    var thinking: String?
    /// Files sent with a user message (optional so older saved chats still decode).
    var attachments: [Attachment]?
    /// Text the user had selected in another app, sent along with this message.
    var quote: String?
}

/// Conversation state for the active chat. Lives for the app's lifetime,
/// so hiding the panel keeps everything.
@MainActor
final class ConversationStore: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isStreaming = false
    @Published private(set) var activity: String?
    enum Overlay { case settings, history }
    @Published var overlay: Overlay?
    /// One-off notice shown above the composer (e.g. hotkey conflict).
    @Published var systemNotice: String?
    /// Actions Claude is waiting on the user to approve (first one is shown).
    @Published private(set) var permissionQueue: [PermissionPrompt] = []
    /// Tools the user chose "Always allow" for in this chat.
    private var alwaysAllowedTools: Set<String> = []
    /// Attachments waiting to be sent with the next message.
    @Published private(set) var pending: [Attachment] = []
    /// Text selected in the app the user summoned Halo from; sent with the next message.
    @Published var selection: String?

    private let client: AssistantClient
    private let settings: SettingsStore
    let history: ChatHistoryStore
    private var sessionID: String?
    @Published private(set) var currentChatID = UUID()
    /// How full this chat's context window is (nil until the first reply).
    @Published private(set) var context: ContextUsage?
    private var chatCreatedAt = Date()
    private var task: Task<Void, Never>?
    /// Bumped per turn so a late-finishing cancelled turn can't clobber a newer one.
    private var generation = 0

    // Streaming text is coalesced so Markdown isn't re-laid-out on every token.
    private var pendingText = ""
    private var pendingThinking = ""
    private var flushScheduled = false

    private var settingsObserver: AnyCancellable?

    init(client: AssistantClient, settings: SettingsStore, history: ChatHistoryStore) {
        self.client = client
        self.settings = settings
        self.history = history
        // Model or permission changes change how Claude is launched: re-prepare it.
        settingsObserver = settings.objectWillChange
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.prewarm() }
    }

    /// Closes settings/history if open. Returns true if something was closed.
    func dismissOverlay() -> Bool {
        guard overlay != nil else { return false }
        overlay = nil
        return true
    }

    func toggle(_ target: Overlay) {
        overlay = (overlay == target) ? nil : target
    }

    // MARK: Attachments

    func attach(_ items: [Attachment], errors: [String] = []) {
        pending.append(contentsOf: items)
        if !errors.isEmpty { systemNotice = errors.joined(separator: " ") }
    }

    func removePending(_ id: UUID) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        let removed = pending.remove(at: index)
        try? FileManager.default.removeItem(at: removed.url)
    }

    var canSend: Bool { !isStreaming }

    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = pending
        let quote = selection
        guard !text.isEmpty || !files.isEmpty || quote != nil, !isStreaming else { return }
        pending = []
        selection = nil

        messages.append(ChatMessage(role: .user, text: text, attachments: files.isEmpty ? nil : files, quote: quote))
        let reply = ChatMessage(role: .assistant, text: "", isStreaming: true)
        messages.append(reply)
        let replyID = reply.id
        isStreaming = true
        activity = "Thinking…"
        generation += 1
        let turn = generation

        let prompt = Self.prompt(text: text, files: files, quote: quote)
        runTurn(makeRequest(prompt: prompt), prompt: prompt, replyID: replyID, turn: turn, canRetry: sessionID != nil)
    }

    private func runTurn(_ request: AssistantRequest, prompt: String, replyID: UUID, turn: Int, canRetry: Bool) {
        task = Task { [weak self] in
            guard let self else { return }
            do {
                for try await event in self.client.stream(request) {
                    guard turn == self.generation else { break }
                    switch event {
                    case .session(let id): self.sessionID = id
                    case .textDelta(let delta): self.enqueue(delta, into: replyID)
                    case .thinkingDelta(let delta): self.enqueue(thinking: delta, into: replyID)
                    case .demoteText(let note): self.demote(note, in: replyID)
                    case .activity(let label): self.activity = label
                    case .permissionRequest(let prompt): self.receive(prompt)
                    case .permissionCancelled(let id): self.permissionQueue.removeAll { $0.id == id }
                    case .usage(let usage): self.record(usage)
                    case .context(let context): self.context = context
                    case .toolUse, .toolResult, .tokens: break // workflow runs only
                    }
                }
            } catch AssistantError.sessionLost where canRetry && turn == self.generation {
                // Claude Code lost the saved session (e.g. the disk filled up mid-chat).
                // Start a fresh session and carry the visible conversation over as text.
                self.sessionID = nil
                self.client.discardWarm()
                let retry = self.makeRequest(prompt: self.recap(excluding: replyID) + prompt)
                self.runTurn(retry, prompt: prompt, replyID: replyID, turn: turn, canRetry: false)
                return
            } catch {
                self.flush(into: replyID)
                self.update(replyID) { $0.error = error.localizedDescription }
            }
            self.finish(replyID, turn: turn)
        }
    }

    /// The earlier turns of this chat as plain text, for restarting a lost session.
    private func recap(excluding replyID: UUID) -> String {
        let earlier = messages.dropLast(2).filter { $0.id != replyID && $0.error == nil && !$0.text.isEmpty }
        guard !earlier.isEmpty else { return "" }
        var lines = earlier.map { "\($0.role == .user ? "User" : "Assistant"): \($0.text)" }
        while lines.joined(separator: "\n\n").count > 8000, lines.count > 1 { lines.removeFirst() }
        return "<earlier_conversation>\n\(lines.joined(separator: "\n\n"))\n</earlier_conversation>\n\n"
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    func newChat() {
        resetTurnState()
        messages = []
        context = nil
        pending = []
        alwaysAllowedTools = []
        sessionID = nil
        currentChatID = UUID()
        chatCreatedAt = Date()
        overlay = nil
        prewarm()
    }

    /// Reopen a saved chat; follow-ups resume its Claude session with full context.
    func open(_ chat: ChatRecord) {
        resetTurnState()
        messages = chat.messages
        context = chat.context
        alwaysAllowedTools = []
        sessionID = chat.sessionID
        currentChatID = chat.id
        chatCreatedAt = chat.createdAt
        overlay = nil
        prewarm()
    }

    func deleteChat(_ id: UUID) {
        history.delete(id)
        if id == currentChatID { newChat() }
    }

    /// Files are passed by path; Claude Code's Read tool handles images, PDFs and text natively.
    private static func prompt(text: String, files: [Attachment], quote: String?) -> String {
        var question = text
        if question.isEmpty {
            question = files.isEmpty ? "Explain the selected text." : "Take a look at the attached file\(files.count == 1 ? "" : "s")."
        }
        var prompt = question
        if let quote {
            prompt += "\n\n<selected_text>\nText I had selected on screen:\n\(quote)\n</selected_text>"
        }
        if !files.isEmpty {
            let list = files.map { "- \($0.name): \($0.path)" }.joined(separator: "\n")
            prompt += "\n\n<attachments>\nRead these files before answering:\n\(list)\n</attachments>"
        }
        return prompt
    }

    // MARK: Pre-starting Claude

    private var panelVisible = false
    private var discardTask: Task<Void, Never>?

    private func makeRequest(prompt: String) -> AssistantRequest {
        AssistantRequest(
            prompt: prompt,
            sessionID: sessionID,
            model: settings.model,
            workingDirectory: SettingsStore.workspaceURL,
            claudePath: settings.claudePathOverride,
            config: .chat(settings.permissionMode)
        )
    }

    /// Start Claude Code for the next message now, so sending doesn't wait on process startup.
    func prewarm() {
        guard panelVisible, !isStreaming else { return }
        client.prewarm(makeRequest(prompt: ""))
    }

    func panelDidShow() {
        panelVisible = true
        discardTask?.cancel()
        prewarm()
    }

    /// Keep the pre-started process briefly (quick re-summons), then free it.
    func panelDidHide() {
        panelVisible = false
        discardTask?.cancel()
        discardTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120 * 1_000_000_000)
            guard let self, !Task.isCancelled, !self.panelVisible else { return }
            self.client.discardWarm()
        }
    }

    // MARK: Plan usage

    @Published private(set) var usage: PlanUsage? = ConversationStore.loadUsage()
    private var warnedLevel: Int = 0

    private func record(_ new: PlanUsage) {
        let previous = usage?.tightest?.window.utilization ?? 0
        usage = new
        if let data = try? JSONEncoder().encode(new) { UserDefaults.standard.set(data, forKey: "planUsage") }

        // Warn once when crossing 80% and 95% (reset when usage drops, i.e. a new window).
        guard let tight = new.tightest else { return }
        let u = tight.window.utilization
        if u < previous - 0.2 { warnedLevel = 0 }
        let level = u >= 0.95 ? 2 : (u >= 0.8 ? 1 : 0)
        if level > warnedLevel {
            warnedLevel = level
            var when = ""
            if let reset = tight.window.resetsAt {
                let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = Calendar.current.isDateInToday(reset) ? .none : .short
                when = " It resets at \(f.string(from: reset))."
            }
            systemNotice = "You've used \(Int(u * 100))% of your \(PlanUsage.label(for: tight.name).lowercased()).\(when)"
        }
    }

    private static func loadUsage() -> PlanUsage? {
        guard let data = UserDefaults.standard.data(forKey: "planUsage") else { return nil }
        return try? JSONDecoder().decode(PlanUsage.self, from: data)
    }

    // MARK: Permissions

    private func receive(_ prompt: PermissionPrompt) {
        if alwaysAllowedTools.contains(prompt.toolName) {
            prompt.reply(.allow)
            return
        }
        permissionQueue.append(prompt)
        activity = "Waiting for your approval…"
    }

    func answer(_ prompt: PermissionPrompt, allow: Bool, always: Bool = false) {
        permissionQueue.removeAll { $0.id == prompt.id }
        if always { alwaysAllowedTools.insert(prompt.toolName) }
        prompt.reply(allow ? .allow : .deny(nil))
        if permissionQueue.isEmpty, isStreaming { activity = allow ? "Working…" : "Thinking…" }
        // Approvals given via "always" also clear matching queued prompts.
        if always {
            let matching = permissionQueue.filter { $0.toolName == prompt.toolName }
            permissionQueue.removeAll { $0.toolName == prompt.toolName }
            matching.forEach { $0.reply(.allow) }
        }
    }

    private func resetTurnState() {
        if isStreaming { persist() }
        stop()
        generation += 1
        activity = nil
        isStreaming = false
        pendingText = ""
        pendingThinking = ""
        flushScheduled = false
        permissionQueue = []
    }

    private func persist() {
        guard messages.contains(where: { $0.role == .user }) else { return }
        let firstLine = messages.first { $0.role == .user }?.text
            .split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? "New chat"
        let saved = messages.map { m -> ChatMessage in
            var copy = m
            copy.isStreaming = false
            return copy
        }
        history.save(ChatRecord(
            id: currentChatID,
            title: String(firstLine.prefix(80)),
            createdAt: chatCreatedAt,
            updatedAt: Date(),
            sessionID: sessionID,
            messages: saved,
            context: context
        ))
    }

    // MARK: Private

    private func enqueue(_ delta: String, into id: UUID) {
        pendingText += delta
        scheduleFlush(into: id)
    }

    private func enqueue(thinking delta: String, into id: UUID) {
        pendingThinking += delta
        scheduleFlush(into: id)
    }

    /// Moves a pre-tool note from the end of the answer into the reasoning.
    private func demote(_ note: String, in id: UUID) {
        flush(into: id)
        update(id) { message in
            guard message.text.hasSuffix(note) else { return }
            message.text = String(message.text.dropLast(note.count))
            while message.text.hasSuffix("\n") { message.text.removeLast() }
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            let thinking = message.thinking ?? ""
            message.thinking = thinking.isEmpty ? trimmed : thinking + "\n\n" + trimmed
        }
    }

    private func scheduleFlush(into id: UUID) {
        guard !flushScheduled else { return }
        flushScheduled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 33_000_000)
            self?.flush(into: id)
        }
    }

    private func flush(into id: UUID) {
        flushScheduled = false
        guard !pendingText.isEmpty || !pendingThinking.isEmpty else { return }
        let chunk = pendingText, thought = pendingThinking
        pendingText = ""
        pendingThinking = ""
        update(id) { message in
            message.text += chunk
            if !thought.isEmpty { message.thinking = (message.thinking ?? "") + thought }
        }
    }

    private func finish(_ id: UUID, turn: Int) {
        let cancelled = Task.isCancelled
        flush(into: id)
        update(id) { message in
            message.isStreaming = false
            if message.text.isEmpty && message.error == nil {
                message.error = cancelled ? "Stopped." : "No response."
            }
        }
        guard turn == generation else { return }
        permissionQueue = []
        isStreaming = false
        activity = nil
        task = nil
        persist()
        prewarm() // ready for the follow-up, resuming this session
    }

    private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        change(&messages[index])
    }
}
