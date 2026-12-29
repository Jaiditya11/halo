import AppKit
import SwiftUI

/// Accent capsule, as in `PermissionCard`'s Allow button.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryBody(configuration: configuration)
    }

    private struct PrimaryBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(enabled ? AnyShapeStyle(.black) : AnyShapeStyle(.tertiary))
                .padding(.horizontal, 16)
                .frame(height: 28)
                .background(Capsule().fill(enabled ? Theme.accent : Theme.surfaceStrong))
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Capsule())
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color?
    func makeBody(configuration: Configuration) -> some View {
        SecondaryBody(configuration: configuration, tint: tint)
    }

    private struct SecondaryBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color?
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint ?? Color.primary)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(hovering || configuration.isPressed ? Theme.surfaceStrong : Theme.surface))
                .overlay(Capsule().strokeBorder(Theme.hairline))
                .opacity(enabled ? 1 : 0.45)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}

extension JobStatus {
    var label: String {
        switch self {
        case .new: return "New"
        case .running: return "Running"
        case .ready: return "Ready for you"
        case .submitted: return "Submitted"
        case .needsUser: return "Needs you"
        case .closed: return "Closed"
        case .skipped: return "Skipped"
        case .stale: return "Stale"
        case .rejected: return "Rejected"
        case .stopped: return "Stopped"
        }
    }
    var tint: Color {
        switch self {
        case .running, .ready: return Theme.accent
        case .needsUser, .rejected: return .orange
        case .submitted: return .green
        default: return .secondary
        }
    }
}

struct Pill: View {
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Capsule().fill(Theme.surfaceStrong))
        .fixedSize()
    }
}

extension View {
    /// The one card surface used across the window.
    func workflowCard(highlighted: Bool = false, padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(highlighted ? Theme.accent.opacity(0.6) : Theme.hairline))
    }
}

struct WorkflowEmptyState<Actions: View>: View {
    let title: String
    let message: String
    var busy = false
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 8) {
            if busy { ProgressView().controlSize(.small).padding(.bottom, 8) } else { HaloMark(size: 32).padding(.bottom, 8) }
            Text(title).font(.system(size: 15, weight: .semibold))
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            HStack(spacing: 8) { actions }.padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Tinted strip for notices, errors and usage warnings.
struct Banner<Actions: View>: View {
    let icon: String
    let tint: Color
    let title: String
    var message: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12.5, weight: .semibold))
                if let message {
                    Text(message).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            actions
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.4)))
    }
}

/// The questions only the user can answer, right on the job's card.
struct MissingAnswersForm: View {
    let store: WorkflowStore
    let job: Job
    let questions: [MissingQuestion]
    @State private var answers: [String: String] = [:]
    @State private var remember = true

    private func answer(_ question: MissingQuestion) -> String {
        (answers[question.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isComplete: Bool {
        questions.allSatisfy { !answer($0).isEmpty && answer($0).count <= $0.limit ?? .max }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(questions) { question in
                VStack(alignment: .leading, spacing: 4) {
                    Text(question.question).font(.system(size: 11.5, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    let text = Binding(get: { answers[question.id] ?? "" }, set: { answers[question.id] = $0 })
                    if question.options.isEmpty {
                        TextField("Your answer", text: text, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(1...5)
                            .accessibilityLabel(question.question)
                        if let limit = question.limit, answer(question).count > limit {
                            Text("\(answer(question).count) of \(limit) characters").font(.system(size: 11)).foregroundStyle(.red)
                        }
                    } else {
                        Picker(question.question, selection: text) {
                            Text("Choose…").tag("")
                            ForEach(question.options, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }
            HStack {
                Toggle("Remember for other applications", isOn: $remember).font(.system(size: 12))
                Spacer(minLength: 8)
                Button("Save and fill the form") {
                    store.answerQuestions(questions.map { ($0, answer($0)) }, remember: remember, for: job.id)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isComplete)
            }
        }
    }
}

/// For a job whose board turns agents away: the user opens it themselves and pastes where Apply leads.
struct ApplyLinkRow: View {
    let store: WorkflowStore
    let job: Job
    @State private var link = ""

    var body: some View {
        HStack(spacing: 8) {
            if let url = URL(string: job.url) {
                Button("Open posting") { NSWorkspace.shared.open(url) }.buttonStyle(SecondaryButtonStyle())
            }
            TextField("Paste the apply link", text: $link)
                .textFieldStyle(.roundedBorder)
                .onSubmit(use)
            Button("Continue", action: use)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(link.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func use() {
        if store.useApplyLink(link, for: job.id) { link = "" }
    }
}

struct CopyButton: View {
    let text: String
    var label = "Copy"
    @State private var copied = false

    var body: some View {
        IconButton(systemName: copied ? "checkmark" : "doc.on.doc", help: copied ? "Copied" : label) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        }
        .accessibilityLabel(label)
    }
}

/// Which models the workflow agents use, separate from the chat model.
struct WorkflowModelPicker: View {
    @ObservedObject var store: WorkflowStore
    static let help = "Auto uses Haiku to find jobs and fill forms, and Sonnet to write and check."

    var body: some View {
        Picker("Model", selection: $store.modelPlan) {
            ForEach(ModelPlan.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.menu)
        .controlSize(.small)
        .font(.system(size: 12))
        .fixedSize()
        .help(store.isRunning ? "\(Self.help) A change applies to agents started next." : Self.help)
    }
}

enum WorkflowFormat {
    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func posted(_ value: String?, now: Date = Date()) -> String {
        guard let value, let date = day.date(from: value) else { return "Posting date unknown" }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: date, to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<1: return "Posted today"
        case 1: return "Posted yesterday"
        default: return "Posted \(days) days ago"
        }
    }

    static func elapsed(from start: Date, to end: Date) -> String {
        let s = max(0, Int(end.timeIntervalSince(start)))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    static func tokens(_ t: TokenCount) -> String {
        "\(ContextUsage.format(t.input)) in · \(ContextUsage.format(t.output)) out · \(ContextUsage.format(t.cached)) cached"
    }

    static func percent(_ fraction: Double) -> Int { Int((fraction * 100).rounded()) }
}
