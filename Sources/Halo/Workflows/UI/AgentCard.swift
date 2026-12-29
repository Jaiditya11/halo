import SwiftUI

/// One job's agents (or one scan): the step it's on, what it has cost, and how to stop it.
struct AgentCard: View {
    @ObservedObject var store: WorkflowStore
    /// Every agent this job has had, oldest first. Never empty.
    let runs: [AgentRun]
    @State private var expanded = false

    /// The agent working now, or the last one to finish.
    private var agent: AgentRun { runs.last(where: \.isActive) ?? runs[runs.count - 1] }
    private var tokens: TokenCount { runs.reduce(TokenCount()) { $0 + $1.tokens } }
    private var events: [RunEvent] { runs.flatMap(\.events) }
    private var startedAt: Date { runs.map(\.startedAt).min() ?? agent.startedAt }
    private var approvals: [WorkflowStore.ApprovalItem] {
        let ids = Set(runs.map(\.id))
        return store.approvals.filter { ids.contains($0.agentID) }
    }

    private var steps: [StepRole] {
        let isEmail = store.jobs.first { $0.id == agent.jobID }?.channel == .email
        return isEmail ? [.checker, .writer, .verifier] : [.checker, .writer, .filler, .verifier]
    }

    private var tint: Color {
        switch agent.phase {
        case .failed: return .red
        case .done: return .green
        case .stopped, .interrupted, .queued: return .secondary
        default: return Theme.accent
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(agent.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Pill(text: agent.phase.rawValue.capitalized, tint: tint)
                Spacer()
                Text(SettingsStore.label(for: agent.model))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .help("Model this agent runs on")
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text(WorkflowFormat.elapsed(from: startedAt, to: agent.endedAt ?? context.date))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if agent.isActive {
                    Button {
                        store.stop(agent.id)
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityLabel("Stop \(agent.title)")
                }
            }
            if agent.role != .scan { StepIndicator(steps: steps, current: agent.role, phase: agent.phase) }
            if let error = agent.error {
                Text(error).font(.system(size: 12)).foregroundStyle(.red).textSelection(.enabled)
            } else if let activity = agent.activity {
                Text(activity).font(.system(size: 12)).lineLimit(2)
            }
            HStack {
                Text("\(ContextUsage.format(tokens.total)) tokens · \(WorkflowFormat.tokens(tokens))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if !events.isEmpty {
                    Button {
                        expanded.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text("Log (\(events.count))")
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? "Hide log" : "Show log")
                }
            }
            if expanded { log }
            if let first = approvals.first {
                PermissionCard(prompt: first.prompt, remaining: approvals.count - 1, allowsAlways: false) { allow, _ in
                    store.answer(first, allow: allow)
                }
                .padding(.horizontal, -12) // the card brings its own inset
                .id(first.id)
            }
        }
        .workflowCard(highlighted: !approvals.isEmpty)
    }

    private var log: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(events) { event in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(event.time, format: .dateTime.hour().minute().second())
                            .foregroundStyle(.secondary)
                        Text(event.text).textSelection(.enabled)
                        Spacer(minLength: 0)
                    }
                }
            }
            .font(.system(size: 11, design: .monospaced))
            .padding(8)
        }
        .defaultScrollAnchor(.bottom)
        .frame(height: 160)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.codeBackground))
    }
}

/// Check → Write → Fill → Verify, with the current step in the accent colour.
private struct StepIndicator: View {
    let steps: [StepRole]
    let current: StepRole
    let phase: StepPhase

    var body: some View {
        let index = steps.firstIndex(of: current) ?? 0
        HStack(spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.element) { i, step in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(width: 16, height: 1) }
                let done = i < index || (i == index && phase == .done)
                let active = i == index && !done
                HStack(spacing: 4) {
                    Image(systemName: done ? "checkmark.circle.fill" : (active ? "circle.inset.filled" : "circle"))
                        .foregroundStyle(done || active ? Theme.accent : Color.secondary.opacity(0.5))
                    Text(name(step))
                        .fontWeight(active ? .semibold : .regular)
                        .foregroundStyle(active ? .primary : .secondary)
                }
            }
        }
        .font(.system(size: 11))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(index + 1) of \(steps.count): \(name(current))")
    }

    private func name(_ role: StepRole) -> String {
        switch role {
        case .checker: return "Check"
        case .writer: return "Write"
        case .filler: return "Fill"
        case .verifier: return "Verify"
        case .scan: return "Scan"
        }
    }
}
