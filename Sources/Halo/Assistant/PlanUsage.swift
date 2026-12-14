import Foundation

/// How full the current conversation's context window is.
struct ContextUsage: Codable, Equatable {
    /// Tokens in the most recent request (input + cache + output), i.e. the conversation so far.
    var usedTokens: Int
    var windowTokens: Int

    var fraction: Double { windowTokens > 0 ? min(Double(usedTokens) / Double(windowTokens), 1) : 0 }

    static func format(_ tokens: Int) -> String {
        switch tokens {
        case ..<1_000: return "\(tokens)"
        case ..<1_000_000:
            let k = Double(tokens) / 1_000
            return k < 10 ? String(format: "%.1fk", k) : "\(Int(k.rounded()))k"
        default:
            let m = Double(tokens) / 1_000_000
            return m == m.rounded() ? "\(Int(m))M" : String(format: "%.1fM", m)
        }
    }
}

/// Plan usage as reported by Claude Code's `rate_limit_event` (fractions 0...1).
struct PlanUsage: Codable, Equatable {
    struct Window: Codable, Equatable {
        var utilization: Double
        var resetsAt: Date?
        var status: String?
    }

    /// Keyed by Claude Code's window name, e.g. "five_hour", "seven_day".
    var windows: [String: Window]
    var updatedAt: Date

    var fiveHour: Window? { windows["five_hour"] }

    /// The window closest to its limit (what the meter shows).
    var tightest: (name: String, window: Window)? {
        windows.max { $0.value.utilization < $1.value.utilization }.map { ($0.key, $0.value) }
    }

    static func label(for window: String) -> String {
        switch window {
        case "five_hour": return "5-hour limit"
        case "seven_day": return "Weekly limit"
        default:
            return window.replacingOccurrences(of: "_", with: " ").capitalized + " limit"
        }
    }

    init(windows: [String: Window], updatedAt: Date = Date()) {
        self.windows = windows
        self.updatedAt = updatedAt
    }

    /// Parses `rate_limit_info` from a rate_limit_event line.
    init?(rateLimitInfo info: [String: Any]) {
        var parsed: [String: Window] = [:]
        if let unified = info["unifiedWindows"] as? [String: Any] {
            for (name, value) in unified {
                guard let w = value as? [String: Any], let u = (w["utilization"] as? NSNumber)?.doubleValue else { continue }
                parsed[name] = Window(
                    utilization: min(max(u, 0), 1),
                    resetsAt: (w["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) },
                    status: w["status"] as? String
                )
            }
        }
        guard !parsed.isEmpty else { return nil }
        self.init(windows: parsed)
    }
}
