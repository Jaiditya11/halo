import SwiftUI

/// Sticky strip: this run's tokens, the plan's limits and Stop all.
struct RunUsageBar: View {
    @ObservedObject var store: WorkflowStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    caption("Run tokens")
                    Text(ContextUsage.format(store.runTokens.total))
                        .font(.system(size: 20, weight: .semibold).monospacedDigit())
                    Text(WorkflowFormat.tokens(store.runTokens))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                meter("five_hour")
                meter("seven_day")
                Button {
                    store.stopAll()
                } label: {
                    Label("Stop all", systemImage: "stop.fill")
                }
                .buttonStyle(SecondaryButtonStyle(tint: .red))
                .disabled(!store.isRunning)
                .keyboardShortcut(".", modifiers: .command)
            }
            HStack(spacing: 12) {
                if let text = sinceStart {
                    Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Text(store.isRunning ? "Model changes apply to agents started next." : "")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                WorkflowModelPicker(store: store)
            }
        }
        .padding(16)
    }

    private var sinceStart: String? {
        guard let start = store.usageAtStart, let now = store.usage?.fiveHour?.utilization else { return nil }
        let used = max(0, WorkflowFormat.percent(now) - start)
        return "+\(used) point\(used == 1 ? "" : "s") of the 5-hour limit since this run began (all Claude use on your plan)"
    }

    private func meter(_ name: String) -> some View {
        let window = store.usage?.windows[name]
        let value = window?.utilization ?? 0
        let color: Color = value >= 0.95 ? .red : (value >= 0.8 ? .orange : Theme.accent)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                caption(PlanUsage.label(for: name))
                Spacer()
                Text(window == nil ? "—" : "\(WorkflowFormat.percent(value))%")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceStrong)
                    Capsule().fill(color).frame(width: window == nil ? 0 : max(4, geo.size.width * value))
                }
            }
            .frame(height: 6)
            Text(reset(window))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func reset(_ window: PlanUsage.Window?) -> String {
        guard let window else { return "Shows once an agent replies" }
        guard let date = window.resetsAt else { return "Reset time not reported" }
        if date < Date() { return "Reset" }
        let today = Calendar.current.isDateInToday(date)
        return "Resets \(date.formatted(date: today ? .omitted : .abbreviated, time: .shortened))"
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
    }
}

struct UsageWarningBanner: View {
    let store: WorkflowStore
    let warning: UsageWarning

    var body: some View {
        Banner(icon: "gauge.with.dots.needle.67percent", tint: .orange,
               title: "Claude usage is now at \(warning.currentPercent)%",
               message: "This run started at \(warning.startPercent)%. \(warning.activeAgents) agent\(warning.activeAgents == 1 ? "" : "s") running. The percentage covers all Claude use on your plan, not only this run.") {
            Button("Stop all") { store.stopAll() }.buttonStyle(SecondaryButtonStyle(tint: .red))
            Button("Keep going") { store.dismissWarning() }.buttonStyle(SecondaryButtonStyle())
        }
    }
}
