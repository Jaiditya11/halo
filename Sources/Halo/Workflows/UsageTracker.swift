import Foundation

/// Watches the plan's 5-hour usage during one run and says when it has climbed another step.
struct UsageTracker {
    private(set) var startPercent: Int?
    private var current = 0
    private var stepsWarned = 0
    private var resetsAt: Date?

    static func percent(_ window: PlanUsage.Window) -> Int { Int((window.utilization * 100).rounded()) }

    mutating func update(_ usage: PlanUsage, activeAgents: Int) -> UsageWarning? {
        guard let window = usage.fiveHour else { return nil }
        let percent = Self.percent(window)
        var newWindow = false
        if let old = resetsAt, let new = window.resetsAt { newWindow = abs(new.timeIntervalSince(old)) > 60 }
        if let reset = window.resetsAt { resetsAt = reset }

        // Agents report in parallel, so a slightly lower reading is just an older one.
        let dropped = percent <= current - WorkflowLimits.warningStep
        guard let start = startPercent, !newWindow, !dropped else {
            startPercent = percent
            current = percent
            stepsWarned = 0
            return nil
        }
        current = max(current, percent)
        let steps = (percent - start) / WorkflowLimits.warningStep
        guard steps > stepsWarned else { return nil }
        stepsWarned = steps
        return UsageWarning(startPercent: start, currentPercent: percent, activeAgents: activeAgents)
    }
}
