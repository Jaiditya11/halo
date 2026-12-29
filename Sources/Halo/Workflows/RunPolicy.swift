import Foundation

enum PolicyDecision: Equatable {
    case allow
    case deny(String)
    case askUser
}

/// Answers every permission request from a workflow agent. Job postings are untrusted text,
/// so anything not listed here is refused.
enum RunPolicy {
    /// The only files each kind of agent may create or change, all inside its own job folder.
    static func writableFiles(_ role: StepRole) -> Set<String> {
        switch role {
        case .checker: return ["jd.md", "questions.json"]
        case .writer: return ["answers.json", "packet.md", "email.json"]
        case .filler, .verifier, .scan: return []
        }
    }

    static func builtInTools(_ role: StepRole) -> [String] {
        switch role {
        case .checker: return ["Read", "Write", "WebFetch", "WebSearch"]
        case .writer: return ["Read", "Write", "Edit"]
        case .filler: return ["Read"]
        case .verifier: return ["Read", "WebFetch"]
        case .scan: return ["Read", "WebFetch", "WebSearch"]
        }
    }

    static func guardTools(_ role: StepRole) -> Set<String> {
        switch role {
        case .checker: return ["open_page", "read_page", "screenshot", "click", "click_with_approval", "report"]
        case .writer: return ["report"]
        case .filler:
            return ["open_page", "read_page", "screenshot", "fill", "select", "set_checked", "upload_resume",
                    "click", "click_with_approval", "report"]
        case .verifier: return ["read_page", "screenshot", "read_form", "verdict"]
        case .scan: return ["add_job", "mark_stale"]
        }
    }

    static func decide(role: StepRole, tool: String, input: [String: Any], jobDir: URL,
                       workspace: URL = WorkflowPaths.workspace) -> PolicyDecision {
        if tool.hasPrefix("mcp__halo__") {
            let name = String(tool.dropFirst("mcp__halo__".count))
            guard guardTools(role).contains(name) else { return .deny("This role can't use \(name).") }
            return name == "click_with_approval" ? .askUser : .allow
        }
        guard builtInTools(role).contains(tool) else { return .deny("\(tool) isn't available in workflows.") }

        switch tool {
        case "Read", "Glob", "Grep":
            if tool == "Glob", let pattern = input["pattern"] as? String, escapes(pattern) {
                return .deny("Search patterns must stay inside the workspace.")
            }
            if tool == "Grep", let glob = input["glob"] as? String, escapes(glob) {
                return .deny("Search patterns must stay inside the workspace.")
            }
            let path = (input["file_path"] ?? input["path"]) as? String
            if tool == "Read", path == nil { return .deny("No file given.") }
            guard let target = resolve(path ?? ".", relativeTo: workspace),
                  let root = resolve(workspace.path, relativeTo: workspace),
                  target == root || target.hasPrefix(root + "/") else {
                return .deny("Only files in the Halo workspace can be read.")
            }
            return .allow
        case "Write", "Edit":
            guard let path = input["file_path"] as? String,
                  let target = resolve(path, relativeTo: workspace),
                  let folder = resolve(jobDir.path, relativeTo: workspace),
                  (target as NSString).deletingLastPathComponent == folder,
                  writableFiles(role).contains((target as NSString).lastPathComponent) else {
                return .deny("Only \(writableFiles(role).sorted().joined(separator: ", ")) in this job's folder can be written.")
            }
            return .allow
        case "WebFetch":
            guard let url = input["url"] as? String, isFetchable(url) else {
                return .deny("That address can't be fetched: only public web pages, never LinkedIn, mail or email finders.")
            }
            return .allow
        case "WebSearch":
            return .allow
        default:
            return .deny("\(tool) isn't available in workflows.")
        }
    }

    private static func escapes(_ pattern: String) -> Bool {
        pattern.hasPrefix("/") || pattern.hasPrefix("~") || pattern.contains("..")
    }

    /// The real path: symlinks are followed before a later ".." is applied, as the file system does.
    static func resolve(_ path: String, relativeTo base: URL) -> String? {
        guard !path.isEmpty, !path.hasPrefix("~"), !path.contains("\0") else { return nil }
        var pending = (path.hasPrefix("/") ? path : base.path + "/" + path).split(separator: "/").map(String.init)
        var resolved = ""
        var links = 0
        while !pending.isEmpty {
            let part = pending.removeFirst()
            if part == "." { continue }
            if part == ".." {
                resolved = resolved.lastIndex(of: "/").map { String(resolved[..<$0]) } ?? ""
                continue
            }
            let next = resolved + "/" + part
            guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: next) else {
                resolved = next
                continue
            }
            links += 1
            if links > 32 { return nil }
            if destination.hasPrefix("/") { resolved = "" }
            pending = destination.split(separator: "/").map(String.init) + pending
        }
        return resolved.isEmpty ? "/" : resolved
    }

    private static let blockedHosts = [
        "linkedin.com", "lnkd.in",
        "gmail.com", "mail.google.com", "outlook.com", "outlook.live.com", "outlook.office.com",
        "outlook.office365.com", "mail.yahoo.com", "mail.proton.me", "icloud.com",
        "hunter.io", "apollo.io", "rocketreach.co", "lusha.com", "snov.io", "contactout.com", "signalhire.com",
        "zoominfo.com", "findthatlead.com", "anymailfinder.com", "voilanorbert.com", "skrapp.io",
        "getprospect.com", "clearbit.com", "emailfinder.io", "prospeo.io",
    ]

    /// A public http(s) page that agents may fetch.
    static func isFetchable(_ text: String) -> Bool {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased() else { return false }
        while host.hasSuffix(".") { host.removeLast() }
        // Plain ASCII names only: this also refuses IPv6 literals and percent-encoded hosts.
        guard !host.isEmpty, host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") })
        else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard labels.count > 1, !labels.contains("") else { return false }
        if ["localhost", "local", "internal", "lan", "home", "arpa"].contains(labels.last!) { return false }
        if blockedHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return false }

        // A numeric last label means an IP address: accept only a plain public dotted quad.
        let last = labels.last!
        guard last.allSatisfy(\.isNumber) || last.hasPrefix("0x") else { return true }
        let parts = labels.compactMap { label -> Int? in
            guard let n = Int(label), n < 256, String(n) == label else { return nil }
            return n
        }
        guard parts.count == 4, labels.count == 4 else { return false }
        switch (parts[0], parts[1]) {
        case (0, _), (10, _), (127, _), (169, 254), (192, 168): return false
        case (172, 16...31), (100, 64...127): return false
        default: return parts[0] < 224
        }
    }
}
