import Foundation

/// Runs the user's own Claude Code CLI (`claude -p`) so replies use their Claude plan.
/// Each turn is one process; `--resume` carries the conversation forward.
/// The prompt and permission answers go over stdin as stream-json, so Halo can approve or deny
/// tool use in its own UI (Claude Code's `--permission-prompt-tool stdio` host protocol).
@MainActor
final class ClaudeCodeClient: AssistantClient {
    nonisolated private static let basePrompt = """
    You are Halo, a fast AI assistant that floats on the user's Mac desktop. \
    Answer directly and concisely in Markdown; go into depth only when asked. \
    When the user attaches files, they are referenced by path in the message: read them with the Read tool before answering. \
    When the user's message contains a URL, fetch it with WebFetch and use its content; if it can't be fetched, say so briefly. \
    Your working directory is Halo's private workspace, not the user's project: use absolute paths \
    (e.g. ~/Desktop is \(NSHomeDirectory())/Desktop) when the user names a location.
    """

    nonisolated static func systemPrompt(for mode: PermissionMode) -> String {
        switch mode {
        case .readOnly:
            return basePrompt + " You cannot create or change files or run commands in this mode; if asked, " +
                "say that the user can allow it under Settings → Permissions, then give the content inline instead."
        case .ask, .auto:
            return basePrompt + " When the user asks you to create or change files or run something on their Mac, " +
                "do it directly with your tools; the user approves actions in Halo. Keep the chat reply short and say what you did."
        }
    }

    nonisolated static let fullTools = ["Read", "Write", "Edit", "Bash", "Glob", "Grep", "WebFetch", "WebSearch"]
    /// How long a cancelled process gets to exit before it is killed.
    nonisolated private static let killDelay: TimeInterval = 3

    // MARK: Pre-started process

    /// Everything that decides how `claude` is launched (the prompt is sent later over stdin).
    private struct LaunchConfig: Equatable {
        var model: String
        var config: RunConfig
        var sessionID: String?
        var workingDirectory: String
        var claudePath: String?

        init(_ r: AssistantRequest) {
            model = r.model
            config = r.config
            sessionID = r.sessionID
            workingDirectory = r.workingDirectory.path
            claudePath = r.claudePath
        }
    }

    private struct Launched {
        let process: Process
        let stdin: Pipe, stdout: Pipe, stderr: Pipe
        let config: LaunchConfig
        let startedAt = Date()
    }

    /// A process started ahead of time so its startup overlaps with the user typing.
    private var warm: Launched?
    private static let warmMaxAge: TimeInterval = 10 * 60

    func prewarm(_ request: AssistantRequest) {
        let config = LaunchConfig(request)
        if let warm, warm.config == config, warm.process.isRunning,
           Date().timeIntervalSince(warm.startedAt) < Self.warmMaxAge { return }
        discardWarm()
        warm = try? launch(request)
    }

    func discardWarm() {
        if let warm, warm.process.isRunning { warm.process.terminate() }
        warm = nil
    }

    private func takeWarm(matching request: AssistantRequest) -> Launched? {
        // A run elsewhere (a workflow agent) leaves the chat's warm process alone.
        if let warm, warm.config.workingDirectory != request.workingDirectory.path { return nil }
        defer { warm = nil }
        guard let warm, warm.config == LaunchConfig(request), warm.process.isRunning,
              Date().timeIntervalSince(warm.startedAt) < Self.warmMaxAge else {
            discardWarm()
            return nil
        }
        return warm
    }

    private func launch(_ request: AssistantRequest) throws -> Launched {
        guard let executable = ClaudeLocator.locate(override: request.claudePath) else {
            throw AssistantError.cliNotFound
        }
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = request.workingDirectory
        process.arguments = Self.arguments(for: request)
        process.environment = Self.environment(cliDirectory: executable.deletingLastPathComponent().path,
                                               apiKey: request.config.apiKey)

        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        do {
            try process.run()
        } catch {
            throw AssistantError.failed("Couldn't start Claude Code: \(error.localizedDescription)")
        }
        return Launched(process: process, stdin: stdin, stdout: stdout, stderr: stderr, config: LaunchConfig(request))
    }

    // MARK: Streaming

    func stream(_ request: AssistantRequest) -> AsyncThrowingStream<AssistantEvent, Error> {
        if Self.diskIsFull() {
            return AsyncThrowingStream { $0.finish(throwing: AssistantError.diskFull) }
        }
        let launched: Launched
        do {
            launched = try takeWarm(matching: request) ?? launch(request)
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
        let process = launched.process, stdout = launched.stdout, stderr = launched.stderr

        return AsyncThrowingStream { continuation in
            continuation.onTermination = { _ in
                guard process.isRunning else { return }
                process.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + Self.killDelay) {
                    if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                }
            }

            // stdin stays open for permission answers until the turn's result arrives.
            let writer = StdinWriter(handle: launched.stdin.fileHandleForWriting)
            writer.send(["type": "user", "message": ["role": "user", "content": request.prompt]])

            let forwardsToolEvents = request.config.forwardsToolEvents
            Task.detached {
                var parser = StreamParser(forwardsToolEvents: forwardsToolEvents)
                do {
                    for try await line in stdout.fileHandleForReading.bytes.lines {
                        if let control = Self.controlEvent(line, writer: writer) {
                            if let event = control.event { continuation.yield(event) }
                            continue
                        }
                        for event in parser.consume(line) { continuation.yield(event) }
                        if parser.finished { writer.close() }
                    }
                } catch {
                    // Pipe closed early; the exit status below decides what to report.
                }
                writer.close()
                process.waitUntilExit()

                if let error = parser.error {
                    continuation.finish(throwing: error)
                } else if parser.finished {
                    continuation.finish()
                } else if process.terminationReason == .uncaughtSignal {
                    continuation.finish() // cancelled by us
                } else {
                    let errText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    continuation.finish(throwing: Self.classify(errText, exitCode: process.terminationStatus))
                }
            }
        }
    }

    // MARK: Invocation

    nonisolated static func arguments(for request: AssistantRequest) -> [String] {
        let config = request.config
        var args = [
            "-p",
            "--output-format", "stream-json",
            "--verbose",
            "--include-partial-messages",
            "--input-format", "stream-json",
            "--permission-prompt-tool", "stdio",
            "--model", request.model,
            // Isolation: none of the user's MCP servers, hooks, settings or commands.
            "--tools", config.tools.joined(separator: ","),
        ]
        if !config.allowedTools.isEmpty {
            args += ["--allowedTools", config.allowedTools.joined(separator: ",")]
        }
        if let mcp = config.mcpConfig {
            args += ["--mcp-config", mcp.path]
        }
        args += ["--strict-mcp-config", "--setting-sources", "project"]
        if !config.slashCommandsEnabled {
            args.append("--disable-slash-commands")
        }
        if let agent = config.agent {
            args += ["--agent", agent]
        }
        if let prompt = config.systemPrompt {
            args += ["--system-prompt", prompt]
        }
        // Stream readable thinking summaries (otherwise thinking blocks arrive empty).
        // Workflow agents get their rules from Halo alone: the user's own CLAUDE.md files are about other work.
        args += ["--settings", config.agent == nil ? #"{"showThinkingSummaries": true}"#
                    : #"{"showThinkingSummaries": true, "claudeMdExcludes": ["**/CLAUDE.md", "**/CLAUDE.local.md", "**/.claude/rules/**"]}"#]
        if config.permissionMode == .auto {
            args += ["--permission-mode", "auto"]
        }
        if let session = request.sessionID {
            args += ["--resume", session]
        }
        return args
    }

    /// Handles control-protocol lines (permission prompts). Returns nil for ordinary stream lines;
    /// a control line yields an optional event for the UI.
    nonisolated private static func controlEvent(_ line: String, writer: StdinWriter) -> (event: AssistantEvent?, Void)? {
        guard line.contains("\"control_"),
              let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else { return nil }

        switch type {
        case "control_request":
            guard let requestID = json["request_id"] as? String,
                  let request = json["request"] as? [String: Any] else { return (nil, ()) }
            guard request["subtype"] as? String == "can_use_tool" else {
                writer.send(["type": "control_response",
                             "response": ["subtype": "error", "request_id": requestID, "error": "Not supported by Halo"]])
                return (nil, ())
            }
            let tool = request["tool_name"] as? String ?? "tool"
            let input = request["input"] as? [String: Any] ?? [:]
            let prompt = PermissionPrompt(id: requestID, toolName: tool, input: input) { decision in
                let answer: [String: Any]
                switch decision {
                case .allow:
                    answer = ["behavior": "allow", "updatedInput": input]
                case .deny(let reason):
                    answer = ["behavior": "deny", "message": reason ?? "The user declined this action in Halo."]
                }
                writer.send(["type": "control_response",
                             "response": ["subtype": "success", "request_id": requestID, "response": answer]])
            }
            return (.permissionRequest(prompt), ())
        case "control_cancel_request":
            return (.permissionCancelled(id: json["request_id"] as? String ?? ""), ())
        case "control_response":
            return (nil, ()) // answers to requests Halo never sends; ignore
        default:
            return nil
        }
    }

    nonisolated static func environment(cliDirectory: String, apiKey: String? = nil) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        // Use the signed-in Claude plan, never a stray API key; only one the run asks for.
        env["ANTHROPIC_API_KEY"] = apiKey
        env.removeValue(forKey: "CLAUDECODE")
        let path = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = "\(cliDirectory):/opt/homebrew/bin:/usr/local/bin:\(path)"
        return env
    }

    /// Claude Code saves every turn to ~/.claude; below ~200 MB free that write fails and
    /// the next turn's --resume can't find the session.
    nonisolated static func diskIsFull() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        guard let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let free = values.volumeAvailableCapacityForImportantUsage else { return false }
        return free < 200_000_000
    }

    nonisolated static func classify(_ text: String, exitCode: Int32) -> AssistantError {
        let lower = text.lowercased()
        if lower.contains("no space left") || lower.contains("enospc") || lower.contains("disk is full") {
            return .diskFull
        }
        if lower.contains("no conversation found") {
            return .sessionLost
        }
        if lower.contains("login") || lower.contains("log in") || lower.contains("not logged")
            || lower.contains("invalid api key") || lower.contains("authentication") || lower.contains("oauth") {
            return .notSignedIn(text)
        }
        if lower.contains("usage limit") || lower.contains("rate limit") {
            return .rateLimited(resetsAt: nil)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .failed("Claude Code exited unexpectedly (code \(exitCode)).")
        }
        return .failed(String(trimmed.prefix(400)))
    }
}

/// Turns Claude Code's stream-json lines into AssistantEvents.
struct StreamParser {
    private(set) var finished = false
    private(set) var error: AssistantError?
    private var hasText = false
    private var hasThinking = false
    /// Token count of the latest API request in this turn (grows with each tool round-trip).
    private var lastRequestTokens: Int?
    private var needsSeparator = false
    /// Answer text since the last tool call; short notes like this get demoted when a tool follows.
    private var segment = ""
    /// Whether answer text was kept before the current segment (so it needs a separator).
    private var needsSeparatorBeforeSegment = false
    static let maxNoteLength = 280
    private var rateLimitReset: Date?
    private let forwardsToolEvents: Bool
    /// The API message now streaming, and its running token count.
    private var messageID: String?
    private var messageTokens = TokenCount()

    init(forwardsToolEvents: Bool = false) {
        self.forwardsToolEvents = forwardsToolEvents
    }

    mutating func consume(_ line: String) -> [AssistantEvent] {
        guard let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else { return [] }

        switch type {
        case "system":
            if json["subtype"] as? String == "init", let id = json["session_id"] as? String {
                return [.session(id)]
            }
        case "assistant", "user":
            if forwardsToolEvents { return toolEvents(json["message"] as? [String: Any] ?? [:]) }
        case "stream_event":
            return handleStreamEvent(json["event"] as? [String: Any] ?? [:])
        case "rate_limit_event":
            guard let info = json["rate_limit_info"] as? [String: Any] else { break }
            if info["status"] as? String == "rejected" {
                rateLimitReset = (info["resetsAt"] as? Double).map { Date(timeIntervalSince1970: $0) }
            }
            if let usage = PlanUsage(rateLimitInfo: info) { return [.usage(usage)] }
        case "result":
            finished = true
            var contextEvent: [AssistantEvent] = []
            if let used = lastRequestTokens,
               let models = json["modelUsage"] as? [String: Any],
               let window = models.values.compactMap({ ($0 as? [String: Any])?["contextWindow"] as? Int }).max() {
                contextEvent = [.context(ContextUsage(usedTokens: used, windowTokens: window))]
            }
            let isError = json["is_error"] as? Bool ?? false
            if isError || (json["subtype"] as? String).map({ $0 != "success" }) == true {
                if rateLimitReset != nil {
                    error = .rateLimited(resetsAt: rateLimitReset)
                } else {
                    let message = (json["result"] as? String)
                        ?? (json["errors"] as? [String])?.joined(separator: "\n")
                        ?? "Claude Code reported an error."
                    error = ClaudeCodeClient.classify(message, exitCode: 1)
                }
            }
            var events: [AssistantEvent] = [.activity(nil)] + contextEvent
            if let id = json["session_id"] as? String { events.insert(.session(id), at: 0) }
            return events
        default:
            break
        }
        return []
    }

    /// message_start names the message and counts its input; message_delta updates the output.
    /// Fields a later event omits keep their earlier value.
    private mutating func tokenEvents(_ event: [String: Any], usage: [String: Any]) -> [AssistantEvent] {
        if event["type"] as? String == "message_start" {
            messageID = (event["message"] as? [String: Any])?["id"] as? String
            messageTokens = TokenCount()
        }
        guard let messageID, !usage.isEmpty else { return [] }
        if let input = usage["input_tokens"] as? Int {
            messageTokens.input = input + (usage["cache_creation_input_tokens"] as? Int ?? 0)
        }
        if let cached = usage["cache_read_input_tokens"] as? Int { messageTokens.cached = cached }
        if let output = usage["output_tokens"] as? Int { messageTokens.output = output }
        return [.tokens(messageID: messageID, messageTokens)]
    }

    /// Tool calls and results, read from whole messages because their input is complete there.
    private func toolEvents(_ message: [String: Any]) -> [AssistantEvent] {
        let blocks = message["content"] as? [[String: Any]] ?? []
        return blocks.compactMap { block -> AssistantEvent? in
            switch block["type"] as? String {
            case "tool_use":
                let input = block["input"] as? [String: Any] ?? [:]
                let keys = ["label", "url", "file_path", "query", "status", "verdict", "company", "ref"]
                let summary = keys.lazy.compactMap { input[$0] as? String }.first ?? ""
                return .toolUse(name: block["name"] as? String ?? "tool", summary: String(summary.prefix(160)))
            case "tool_result":
                return .toolResult(isError: block["is_error"] as? Bool ?? false)
            default:
                return nil
            }
        }
    }

    private mutating func handleStreamEvent(_ event: [String: Any]) -> [AssistantEvent] {
        switch event["type"] as? String {
        case "content_block_start":
            let block = event["content_block"] as? [String: Any] ?? [:]
            switch block["type"] as? String {
            case "tool_use":
                var events: [AssistantEvent] = []
                let note = segment.trimmingCharacters(in: .whitespacesAndNewlines)
                if !note.isEmpty && note.count <= Self.maxNoteLength {
                    events.append(.demoteText(segment))
                    hasText = needsSeparatorBeforeSegment
                } else if !note.isEmpty {
                    needsSeparatorBeforeSegment = true
                }
                segment = ""
                needsSeparator = hasText
                let label: String
                switch block["name"] as? String {
                case "WebFetch": label = "Reading webpage…"
                case "WebSearch": label = "Searching the web…"
                case "Write", "Edit", "MultiEdit": label = "Writing file…"
                case "Bash": label = "Running command…"
                case "Glob", "Grep": label = "Searching files…"
                default: label = "Reading file…"
                }
                return events + [.activity(label)]
            case "thinking", "redacted_thinking":
                var events: [AssistantEvent] = [.activity("Thinking…")]
                if hasThinking { events.append(.thinkingDelta("\n\n")) }
                return events
            default:
                return []
            }
        case "message_delta", "message_start":
            let usage = (event["usage"] as? [String: Any])
                ?? ((event["message"] as? [String: Any])?["usage"] as? [String: Any]) ?? [:]
            let keys = ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens"]
            let total = keys.reduce(0) { $0 + ((usage[$1] as? Int) ?? 0) }
            if total > 0 { lastRequestTokens = total }
            return tokenEvents(event, usage: usage)
        case "content_block_delta":
            let delta = event["delta"] as? [String: Any] ?? [:]
            if delta["type"] as? String == "thinking_delta" {
                guard let thinking = delta["thinking"] as? String, !thinking.isEmpty else { return [] }
                hasThinking = true
                return [.thinkingDelta(thinking)]
            }
            guard delta["type"] as? String == "text_delta", let text = delta["text"] as? String, !text.isEmpty else {
                return []
            }
            var events: [AssistantEvent] = []
            if !hasText { events.append(.activity(nil)) }
            if needsSeparator { events.append(.textDelta("\n\n")); needsSeparator = false }
            hasText = true
            segment += text
            events.append(.textDelta(text))
            return events
        default:
            return []
        }
    }
}

/// Serialised, thread-safe writes of JSON lines to Claude Code's stdin.
final class StdinWriter: @unchecked Sendable {
    private let handle: FileHandle
    private let queue = DispatchQueue(label: "app.halo.stdin")
    private var closed = false

    init(handle: FileHandle) { self.handle = handle }

    func send(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        queue.async {
            guard !self.closed else { return }
            try? self.handle.write(contentsOf: data + Data("\n".utf8))
        }
    }

    func close() {
        queue.async {
            guard !self.closed else { return }
            self.closed = true
            try? self.handle.close()
        }
    }
}
