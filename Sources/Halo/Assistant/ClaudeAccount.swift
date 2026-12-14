import AppKit

/// Sign-in state of the user's Claude Code install (`claude auth …`).
struct AccountStatus: Equatable {
    var loggedIn: Bool
    var email: String?
    var plan: String?
    var organization: String?
    var method: String?

    var planLabel: String? {
        guard let plan, !plan.isEmpty else { return nil }
        return plan.prefix(1).uppercased() + plan.dropFirst() + " plan"
    }
}

enum ClaudeAccount {
    /// Reads `claude auth status --json`. Nil if the CLI is missing or the output is unreadable.
    static func status(claudePath: String?) async -> AccountStatus? {
        guard let result = await run(["auth", "status", "--json"], claudePath: claudePath),
              let json = try? JSONSerialization.jsonObject(with: result.output) as? [String: Any] else { return nil }
        return AccountStatus(
            loggedIn: json["loggedIn"] as? Bool ?? false,
            email: json["email"] as? String,
            plan: json["subscriptionType"] as? String,
            organization: json["orgName"] as? String,
            method: json["authMethod"] as? String
        )
    }

    /// Opens Terminal running `claude auth login` (browser sign-in), so the CLI's own flow
    /// handles any prompts. Halo then re-reads the status.
    @MainActor
    static func openLogin(claudePath: String?) -> Bool {
        guard let cli = ClaudeLocator.locate(override: claudePath) else { return false }
        let script = """
        #!/bin/zsh
        clear
        echo "Signing in to Claude for Halo…"
        echo
        "\(cli.path)" auth login --claudeai
        echo
        echo "Done. You can close this window and go back to Halo."
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Halo-Claude-Login.command")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        } catch {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    /// Runs `claude auth logout`. Signs Claude Code out on this Mac (Terminal included).
    static func logout(claudePath: String?) async -> Bool {
        await run(["auth", "logout"], claudePath: claudePath)?.status == 0
    }

    private static func run(_ args: [String], claudePath: String?) async -> (status: Int32, output: Data)? {
        guard let cli = ClaudeLocator.locate(override: claudePath) else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = cli
                process.arguments = args
                process.environment = ClaudeCodeClient.environment(cliDirectory: cli.deletingLastPathComponent().path)
                let out = Pipe()
                process.standardOutput = out
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch { continuation.resume(returning: nil); return }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: (process.terminationStatus, data))
            }
        }
    }
}
