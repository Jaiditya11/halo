import AppKit
import SwiftUI

/// Everything known about one job: description, prepared answers, verdict and resume.
struct JobDetailPanel: View {
    let store: WorkflowStore
    let job: Job
    /// Nil where the panel is the permanent second column.
    var close: (() -> Void)?
    @State private var packet = JobPacket()
    @State private var loadingDescription = false
    @State private var confirmSubmitted = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let blocker = job.blocker, !blocker.isEmpty {
                        Banner(icon: "exclamationmark.circle", tint: job.status.tint, title: blocker) { EmptyView() }
                    }
                    let questions = store.missingQuestions(job)
                    if !questions.isEmpty {
                        section("Questions for you") { MissingAnswersForm(store: store, job: job, questions: questions) }
                    }
                    if let fit = job.fitNote { section("Fit") { prose(fit) } }
                    if let email = packet.email { emailSection(email) }
                    if !packet.answers.isEmpty { answersSection }
                    if let verdict = packet.verdict { section("Verdict") { prose(verdict) } }
                    if let resume = packet.resume {
                        section("Resume") {
                            Button("Open \(resume.lastPathComponent)") { NSWorkspace.shared.open(resume) }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                    section("Job description") {
                        if let description = packet.jobDescription, !description.isEmpty {
                            prose(description)
                        } else if loadingDescription {
                            ProgressView().controlSize(.small)
                        } else {
                            prose("This site doesn't let Halo read it. Use Open posting above.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if job.status == .ready || job.status == .needsUser || job.status == .stopped {
                Divider().opacity(0.35)
                actions
            }
        }
        .task(id: job) {
            packet = store.packet(for: job.id)
            // The agent's own copy, once there is one, comes first.
            guard packet.jobDescription?.isEmpty ?? true else { return }
            loadingDescription = true
            let text = await store.description(of: job)
            guard !Task.isCancelled else { return }
            packet.jobDescription = text
            loadingDescription = false
        }
        .confirmationDialog("Mark \(job.company) as submitted?", isPresented: $confirmSubmitted) {
            Button("Mark submitted") { store.markSubmitted(job.id) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only do this after you've sent it yourself. This can't be undone.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.company).font(.system(size: 17, weight: .semibold))
                    Text(job.role).font(.system(size: 13))
                }
                .textSelection(.enabled)
                Spacer()
                if let close {
                    IconButton(systemName: "xmark", help: "Close (Esc)", action: close)
                        .accessibilityLabel("Close details")
                        .keyboardShortcut(.cancelAction)
                }
            }
            Text([job.location, job.pay, WorkflowFormat.posted(job.postedOn)].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            HStack {
                Pill(text: job.status.label, tint: job.status.tint)
                if let url = URL(string: job.url), ["http", "https"].contains(url.scheme ?? "") {
                    Link("Open posting", destination: url).font(.system(size: 11.5))
                }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if job.needsApplyLink {
                ApplyLinkRow(store: store, job: job)
            } else if !store.missingQuestions(job).isEmpty {
                Button("Discard") { store.discard(job.id) }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Mark submitted…") { confirmSubmitted = true }.buttonStyle(SecondaryButtonStyle())
            } else if job.status == .stopped {
                Button("Discard") { store.discard(job.id) }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Resume") { store.resume(job.id) }.buttonStyle(PrimaryButtonStyle())
            } else {
                Button("Mark submitted…") { confirmSubmitted = true }.buttonStyle(SecondaryButtonStyle())
                Spacer()
                if job.status == .needsUser {
                    Button("Continue") { store.resume(job.id) }.buttonStyle(SecondaryButtonStyle())
                }
                Button("Show tab") { store.showTab(job.id) }.buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    private var answersSection: some View {
        section("Answers") {
            ForEach(packet.answers, id: \.self) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top) {
                        Text(item.question).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        CopyButton(text: item.answer, label: "Copy answer")
                    }
                    prose(item.answer)
                }
                .workflowCard(padding: 12)
            }
        }
    }

    private func emailSection(_ email: EmailDraft) -> some View {
        section("Email draft") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("To \(email.to)").font(.system(size: 11.5)).foregroundStyle(.secondary).textSelection(.enabled)
                    Spacer(minLength: 0)
                    CopyButton(text: "\(email.subject)\n\n\(email.body)", label: "Copy email")
                }
                Text(email.subject).font(.system(size: 12.5, weight: .semibold)).textSelection(.enabled)
                prose(email.body)
                if let source = URL(string: email.sourceUrl), ["http", "https"].contains(source.scheme ?? "") {
                    Link("Where the address is published", destination: source).font(.system(size: 11))
                }
            }
            .workflowCard(padding: 12)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func prose(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5))
            .lineSpacing(2)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}
