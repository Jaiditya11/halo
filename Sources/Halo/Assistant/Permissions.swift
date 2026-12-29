import Foundation

/// How much Claude may do on the user's Mac.
enum PermissionMode: String, CaseIterable, Identifiable {
    case readOnly, ask, auto
    var id: String { rawValue }

    var label: String {
        switch self {
        case .readOnly: return "Read only"
        case .ask: return "Ask"
        case .auto: return "Auto"
        }
    }

    var explanation: String {
        switch self {
        case .readOnly: return "Claude can read your attachments and webpages, but can't change files or run commands."
        case .ask: return "Claude can create and edit files and run commands. Halo asks you before each action."
        case .auto: return "Claude Code's auto mode approves routine actions itself and only asks about riskier ones."
        }
    }
}

/// The user's answer to a PermissionPrompt. A deny message tells Claude why.
enum PermissionDecision {
    case allow
    case deny(String?)
}

/// An action Claude Code wants to take, waiting for the user's answer.
struct PermissionPrompt: Identifiable {
    let id: String
    let toolName: String
    let title: String
    let detail: String?
    let note: String?
    /// The tool call's arguments, as Claude sent them.
    var input: [String: Any]
    let reply: (PermissionDecision) -> Void

    init(id: String, toolName: String, input: [String: Any], reply: @escaping (PermissionDecision) -> Void) {
        self.id = id
        self.toolName = toolName
        self.input = input
        self.reply = reply

        let path = (input["file_path"] as? String ?? input["path"] as? String).map(Self.abbreviate)
        switch toolName {
        case "Bash":
            title = "Run a command"
            detail = input["command"] as? String
            note = input["description"] as? String
        case "Write":
            title = "Create or replace a file"
            detail = path
            note = nil
        case "Edit", "MultiEdit", "NotebookEdit":
            title = "Edit a file"
            detail = path
            note = nil
        case "Read":
            title = "Read a file"
            detail = path
            note = nil
        case "Glob", "Grep":
            title = "Search files"
            detail = (input["pattern"] as? String).map { p in path.map { "\(p) in \($0)" } ?? p }
            note = nil
        case "WebFetch":
            title = "Open a webpage"
            detail = input["url"] as? String
            note = nil
        case "WebSearch":
            title = "Search the web"
            detail = input["query"] as? String
            note = nil
        case "mcp__halo__click_with_approval":
            title = "Click a button on the page"
            detail = input["label"] as? String
            note = nil
        default:
            title = "Use \(toolName)"
            let data = try? JSONSerialization.data(withJSONObject: input, options: [.prettyPrinted, .sortedKeys])
            detail = data.flatMap { String(data: $0, encoding: .utf8) }.map { String($0.prefix(600)) }
            note = nil
        }
    }

    static func abbreviate(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}
