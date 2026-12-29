import Foundation

/// One turn sent to the assistant backend.
struct AssistantRequest {
    var prompt: String
    /// Backend conversation id to continue, nil for a new conversation.
    var sessionID: String?
    var model: String
    /// Directory the backend may read attachments from.
    var workingDirectory: URL
    /// Optional explicit path to the backend executable.
    var claudePath: String?
    var config: RunConfig = .chat(.ask)
}

/// Everything about how `claude` is launched that differs between chat and workflow agents.
struct RunConfig: Equatable {
    /// Built-in tools Claude has at all (--tools).
    var tools: [String]
    /// Tools that run without asking (--allowedTools).
    var allowedTools: [String]
    /// --mcp-config; --strict-mcp-config is always passed.
    var mcpConfig: URL?
    var agent: String?
    var systemPrompt: String?
    var slashCommandsEnabled: Bool
    var permissionMode: PermissionMode
    /// nil uses the signed-in Claude plan.
    var apiKey: String?
    /// Emit .toolUse and .toolResult events.
    var forwardsToolEvents: Bool

    static func chat(_ mode: PermissionMode) -> RunConfig {
        RunConfig(tools: mode == .readOnly ? ["Read", "WebFetch"] : ClaudeCodeClient.fullTools,
                  allowedTools: ["WebFetch", "WebSearch"],
                  mcpConfig: nil,
                  agent: nil,
                  systemPrompt: ClaudeCodeClient.systemPrompt(for: mode),
                  slashCommandsEnabled: false,
                  permissionMode: mode,
                  apiKey: nil,
                  forwardsToolEvents: false)
    }
}

enum AssistantEvent {
    case session(String)
    case textDelta(String)
    /// Summarised reasoning, streamed before (and between) answer text.
    case thinkingDelta(String)
    /// Text already streamed as answer turned out to be a note before a tool call
    /// ("Let me check that."): move it from the answer to the reasoning.
    case demoteText(String)
    /// Short activity label ("Thinking…", "Reading file…"); nil clears it.
    case activity(String?)
    /// Claude wants to use a tool that needs the user's approval.
    case permissionRequest(PermissionPrompt)
    /// Context-window fill after this turn.
    case context(ContextUsage)
    /// Latest plan usage reported by the backend.
    case usage(PlanUsage)
    /// A pending request was withdrawn by Claude Code.
    case permissionCancelled(id: String)
    /// A tool call and its outcome; only when the run forwards tool events.
    case toolUse(name: String, summary: String)
    case toolResult(isError: Bool)
    /// Running count for one API message: replace by id, then sum.
    case tokens(messageID: String, TokenCount)
}

enum AssistantError: LocalizedError {
    case cliNotFound
    case notSignedIn(String)
    case rateLimited(resetsAt: Date?)
    case diskFull
    case sessionLost
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .cliNotFound:
            return "Claude Code isn't installed. Install it from claude.com/claude-code, run `claude` once in Terminal to sign in, then try again."
        case .notSignedIn:
            return "Claude Code isn't signed in. Run `claude` in Terminal, sign in with your Claude account, then try again."
        case .rateLimited(let date):
            if let date {
                let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none
                return "You've hit your Claude plan's usage limit. It resets at \(f.string(from: date))."
            }
            return "You've hit your Claude plan's usage limit. Try again later."
        case .diskFull:
            return "Your Mac is out of disk space, so Claude Code can't save this chat. Free up some space, then try again."
        case .sessionLost:
            return "This conversation couldn't be found any more. Start a new chat to keep going."
        case .failed(let message):
            return message
        }
    }
}

/// The UI talks only to this protocol; the backend can be swapped (Claude Code CLI today).
@MainActor
protocol AssistantClient: AnyObject {
    func stream(_ request: AssistantRequest) -> AsyncThrowingStream<AssistantEvent, Error>
    /// Start the backend ahead of time for a request like this one (prompt ignored).
    func prewarm(_ request: AssistantRequest)
    /// Drop any pre-started backend (e.g. after Halo has been hidden for a while).
    func discardWarm()
}
