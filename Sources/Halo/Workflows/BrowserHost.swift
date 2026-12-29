import AppKit

/// The Chrome window the workflow agents drive: its own profile and a localhost debugging port.
/// Chrome isn't tied to any agent, so filled forms stay open after they exit.
@MainActor
final class BrowserHost {
    static let shared = BrowserHost()

    enum Failure: LocalizedError {
        case chromeNotFound, noDebuggingPort

        var errorDescription: String? {
            switch self {
            case .chromeNotFound: return "Google Chrome isn't installed. Install it, then try again."
            case .noDebuggingPort: return "Halo's Chrome window didn't start. If it's already open, quit it and try again."
            }
        }
    }

    /// A Chrome this run of Halo started.
    private var process: Process?
    /// One found already running from an earlier launch.
    private var reusedPID: pid_t?
    private var starting: Task<String, Error>?

    private var portFile: URL { WorkflowPaths.browserProfile.appendingPathComponent("DevToolsActivePort") }

    nonisolated static func chromeURL() -> URL? {
        let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome")
            ?? URL(fileURLWithPath: "/Applications/Google Chrome.app")
        let binary = app.appendingPathComponent("Contents/MacOS/Google Chrome")
        return FileManager.default.isExecutableFile(atPath: binary.path) ? binary : nil
    }

    var isRunning: Bool {
        if process?.isRunning == true { return true }
        guard let reusedPID else { return false }
        return Self.isChrome(reusedPID)
    }

    /// Returns the CDP URL, reusing a live Chrome on this profile.
    func start() async throws -> String {
        // Agents starting together share one launch.
        if let starting { return try await starting.value }
        let task = Task { try await self.connect() }
        starting = task
        defer { starting = nil }
        return try await task.value
    }

    private func connect() async throws -> String {
        if let url = await liveURL() {
            if process?.isRunning != true { reusedPID = lockPID() }
            try await openWindowIfNone(url)
            return url
        }
        try launch()
        for _ in 0..<80 {
            try await Task.sleep(nanoseconds: 250_000_000)
            if let url = await liveURL() { return url }
        }
        stop()
        throw Failure.noDebuggingPort
    }

    /// Closing the last window leaves Chrome running with nothing agents can connect to.
    private func openWindowIfNone(_ url: String) async throws {
        if await hasPage(url) { return }
        guard let chrome = Self.chromeURL() else { throw Failure.chromeNotFound }
        // Handed to the Chrome already running on this profile; this process then exits.
        let opener = Process()
        opener.executableURL = chrome
        opener.arguments = ["--user-data-dir=\(WorkflowPaths.browserProfile.path)", "about:blank"]
        opener.standardOutput = FileHandle.nullDevice
        opener.standardError = FileHandle.nullDevice
        try opener.run()
        for _ in 0..<40 {
            try await Task.sleep(nanoseconds: 250_000_000)
            if await hasPage(url) { return }
        }
        throw Failure.noDebuggingPort
    }

    private func hasPage(_ url: String) async -> Bool {
        guard let list = URL(string: url + "/json/list"), let (data, _) = try? await URLSession.shared.data(from: list),
              let targets = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return false }
        return targets.contains { $0["type"] as? String == "page" }
    }

    private func launch() throws {
        guard let chrome = Self.chromeURL() else { throw Failure.chromeNotFound }
        let fm = FileManager.default
        let profile = WorkflowPaths.browserProfile
        try fm.createDirectory(at: profile, withIntermediateDirectories: true)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: profile.path)
        try? fm.removeItem(at: portFile) // stale from an earlier run

        let process = Process()
        process.executableURL = chrome
        process.arguments = [
            "--user-data-dir=\(profile.path)",
            "--remote-debugging-port=0", // Chrome picks one and listens on localhost only
            "--no-first-run",
            "--no-default-browser-check",
            // Agents work in tabs that aren't in front.
            "--disable-background-timer-throttling",
            "--disable-backgrounding-occluded-windows",
            "--disable-renderer-backgrounding",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.process = process
        reusedPID = nil
    }

    /// The CDP URL if the port in DevToolsActivePort answers.
    private func liveURL() async -> String? {
        guard let text = try? String(contentsOf: portFile, encoding: .utf8),
              let line = text.split(separator: "\n").first, let port = Int(line),
              let version = URL(string: "http://127.0.0.1:\(port)/json/version") else { return nil }
        var request = URLRequest(url: version)
        request.timeoutInterval = 2
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return "http://127.0.0.1:\(port)"
    }

    /// Chrome's profile lock is a symlink to "<host>-<pid>".
    private func lockPID() -> pid_t? {
        let lock = WorkflowPaths.browserProfile.appendingPathComponent("SingletonLock").path
        let target = try? FileManager.default.destinationOfSymbolicLink(atPath: lock)
        return target?.split(separator: "-").last.flatMap { pid_t($0) }
    }

    /// Guards against a recycled process id.
    private static func isChrome(_ pid: pid_t) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.google.Chrome"
    }

    func stop() {
        if let process, process.isRunning {
            process.terminate()
        } else if let reusedPID, Self.isChrome(reusedPID) {
            kill(reusedPID, SIGTERM)
        }
        process = nil
        reusedPID = nil
    }
}
