import SwiftUI

struct RunView: View {
    @ObservedObject var store: WorkflowStore
    @ObservedObject var ui: WorkflowUIState

    /// Jobs waiting on the user, in the order they should be dealt with.
    private var waiting: [Job] {
        let order: [JobStatus] = [.ready, .needsUser, .stopped]
        return order.flatMap { status in store.jobs.filter { $0.status == status } }
    }

    /// One group per job (each scan on its own): running first, then the newest finished.
    private var groups: [[AgentRun]] {
        var order: [String] = []
        var byKey: [String: [AgentRun]] = [:]
        for agent in store.agents {
            let key = agent.jobID.map { "job \($0)" } ?? agent.id.uuidString
            if byKey[key] == nil { order.append(key) }
            byKey[key, default: []].append(agent)
        }
        let all = order.compactMap { byKey[$0] }
        return all.filter { $0.contains(where: \.isActive) } + all.filter { !$0.contains(where: \.isActive) }.reversed()
    }

    var body: some View {
        VStack(spacing: 0) {
            RunUsageBar(store: store)
            if let warning = store.warning {
                UsageWarningBanner(store: store, warning: warning)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            if store.isPausedForUsage {
                Banner(icon: "pause.circle", tint: .orange,
                       title: "Paused at \(WorkflowLimits.pausePercent)% of your 5-hour limit",
                       message: "No new agents start until you continue. Agents already running carry on.") {
                    Button("Stop all") { store.stopAll() }.buttonStyle(SecondaryButtonStyle(tint: .red))
                    Button("Continue") { store.continueDespiteUsage() }.buttonStyle(PrimaryButtonStyle())
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            Divider().opacity(0.35)
            if groups.isEmpty && waiting.isEmpty {
                WorkflowEmptyState(title: "Nothing running", message: "Pick up to \(WorkflowLimits.jobsPerRun) jobs and press Run. Agents stop before the final button, so you send each one yourself.") {
                    Button("Choose jobs") { ui.tab = .jobs }.buttonStyle(PrimaryButtonStyle())
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(waiting) { WaitingCard(store: store, job: $0) }
                        ForEach(groups, id: \.first?.id) { AgentCard(store: store, runs: $0) }
                    }
                    .padding(16)
                }
            }
        }
    }
}

private struct WaitingCard: View {
    let store: WorkflowStore
    let job: Job

    private var questions: [MissingQuestion] { store.missingQuestions(job) }

    private var headline: String {
        switch job.status {
        case .ready: return "Ready for you: click \(job.finalButton ?? "the final button") in the \(job.company) tab"
        case .stopped: return "Stopped: \(job.company)"
        default:
            let count = questions.count
            return count == 0 ? "\(job.company) needs you" : "\(job.company) has \(count) question\(count == 1 ? "" : "s") for you"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            summary
            if job.needsApplyLink { ApplyLinkRow(store: store, job: job) }
            if !questions.isEmpty { MissingAnswersForm(store: store, job: job, questions: questions) }
        }
        .workflowCard(highlighted: job.status == .ready)
    }

    private var summary: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline).font(.system(size: 13, weight: .semibold))
                Text([job.role, questions.isEmpty ? job.blocker : "The form isn't filled in yet. Answer these and Halo does the rest."].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if job.status == .stopped {
                Button("Discard") { store.discard(job.id) }.buttonStyle(SecondaryButtonStyle())
                Button("Resume") { store.resume(job.id) }.buttonStyle(PrimaryButtonStyle())
            } else if job.needsApplyLink || !questions.isEmpty {
                Button("Discard") { store.discard(job.id) }.buttonStyle(SecondaryButtonStyle())
            } else {
                if job.status == .needsUser {
                    // After the user has signed in or supplied what was missing.
                    Button("Continue") { store.resume(job.id) }.buttonStyle(SecondaryButtonStyle())
                }
                Button("Show tab") { store.showTab(job.id) }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }
}
