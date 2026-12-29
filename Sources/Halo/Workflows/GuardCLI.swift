import Foundation

/// Runs the browser guard (Resources/Workflows/guard) with the user's own Node.
enum GuardCLI {
    private static let minimumNode = 20
    private static let timeout: TimeInterval = 180
    private static let lock = NSLock()
    private static var cached: URL?

    enum Failure: LocalizedError {
        case nodeNotFound, guardMissing

        var errorDescription: String? {
            switch self {
            case .nodeNotFound: return "Node \(minimumNode) or newer isn't installed. Install it from nodejs.org, then try again."
            case .guardMissing: return "Halo's browser guard is missing from the app. Reinstall Halo."
            }
        }
    }

    private static var script: URL? {
        guard let url = WorkflowPaths.resources?.appendingPathComponent("guard/guard.js"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// The Node found by `findNode()`, or nil. Never starts a process, so it is safe on the main thread.
    static func nodeURL() -> URL? {
        lock.lock()
        defer { lock.unlock() }
        guard let cached, FileManager.default.isExecutableFile(atPath: cached.path) else { return nil }
        return cached
    }

    /// Looks for Node 20 or newer off the main thread and remembers it.
    static func findNode() async -> URL? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async { continuation.resume(returning: lookUp()) }
        }
    }

    /// Blocks: call only from a background queue.
    private static func lookUp() -> URL? {
        if let hit = nodeURL() { return hit }
        let found = candidates().first(where: isRecentEnough)
            ?? loginShellLookup().flatMap { isRecentEnough($0) ? $0 : nil }
        lock.lock()
        cached = found
        lock.unlock()
        return found
    }

    private static func candidates() -> [URL] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var paths = ["/opt/homebrew/bin/node", "/usr/local/bin/node", "\(home)/.volta/bin/node"]
        // Version managers keep one folder per version: newest first.
        let managed = [
            ("\(home)/.nvm/versions/node", "bin/node"),
            ("\(home)/.local/share/fnm/node-versions", "installation/bin/node"),
            ("\(home)/Library/Application Support/fnm/node-versions", "installation/bin/node"),
        ]
        for (folder, binary) in managed {
            let versions = (try? fm.contentsOfDirectory(atPath: folder)) ?? []
            paths += versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { "\(folder)/\($0)/\(binary)" }
        }
        return paths.filter { fm.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    private static func isRecentEnough(_ node: URL) -> Bool {
        guard let version = output(node, ["--version"]), version.hasPrefix("v"),
              let major = Int(version.dropFirst().prefix { $0 != "." }) else { return false }
        return major >= minimumNode
    }

    private static func loginShellLookup() -> URL? {
        guard let path = output(URL(fileURLWithPath: "/bin/zsh"), ["-lc", "command -v node"])?
            .split(separator: "\n").last else { return nil }
        return URL(fileURLWithPath: String(path))
    }

    private static func output(_ executable: URL, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (text?.isEmpty == false) ? text : nil
    }

    /// Runs one guard command and returns its JSON object; failures come back as {ok:false, error}.
    static func run(_ args: [String], stdin: String? = nil, cdp: String? = nil) async -> [String: Any] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: runBlocking(args, stdin: stdin, cdp: cdp))
            }
        }
    }

    private static func runBlocking(_ args: [String], stdin: String?, cdp: String?) -> [String: Any] {
        func failed(_ message: String) -> [String: Any] { ["ok": false, "error": message] }
        guard let node = lookUp() else { return failed(Failure.nodeNotFound.localizedDescription) }
        guard let script else { return failed(Failure.guardMissing.localizedDescription) }

        let process = Process()
        process.executableURL = node
        process.arguments = [script.path] + args
        var environment = ProcessInfo.processInfo.environment
        environment.removeValue(forKey: "ANTHROPIC_API_KEY")
        if let cdp { environment["HALO_CDP"] = cdp }
        process.environment = environment
        let input = Pipe(), out = Pipe()
        process.standardInput = input
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return failed("Couldn't start Node: \(error.localizedDescription)") }

        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer { watchdog.cancel() }

        // A guard that exits early must not take Halo down with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        if let stdin { try? input.fileHandleForWriting.write(contentsOf: Data(stdin.utf8)) }
        try? input.fileHandleForWriting.close()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let line = String(data: data, encoding: .utf8)?.split(separator: "\n").last.map(String.init) ?? ""
        let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
        return json ?? failed("The browser guard gave no answer (code \(process.terminationStatus)).")
    }

    /// Writes the --mcp-config file that gives one agent its guard. Kept outside the workspace.
    /// Await `findNode()` first.
    static func mcpConfig(role: StepRole, jobDir: URL, channel: JobChannel, cdp: String?) throws -> URL {
        guard let node = nodeURL() else { throw Failure.nodeNotFound }
        guard let script else { throw Failure.guardMissing }
        var env = [
            "HALO_JOB_DIR": jobDir.path,
            "HALO_WORKSPACE": WorkflowPaths.workspace.path,
            "HALO_CHANNEL": channel.rawValue,
        ]
        env["HALO_CDP"] = cdp
        let config: [String: Any] = ["mcpServers": ["halo": [
            "type": "stdio",
            "command": node.path,
            "args": [script.path, "mcp", "--role", role.rawValue],
            "env": env,
        ]]]

        let fm = FileManager.default
        let folder = WorkflowPaths.root.appendingPathComponent("mcp", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = folder.appendingPathComponent("\(jobDir.lastPathComponent)-\(role.rawValue).json")
        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        guard fm.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return file
    }
}
