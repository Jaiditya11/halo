import SwiftUI
import UniformTypeIdentifiers

/// Model and how many agents run at once.
struct ProfileRunSection: View {
    @ObservedObject var store: WorkflowStore

    var body: some View {
        ProfileSection(title: "Agents") {
            WorkflowModelPicker(store: store)
            help(WorkflowModelPicker.help)
            if store.isRunning { help("A change applies to agents started next.") }
            Stepper("Run up to \(store.maxAgents) at once", value: $store.maxAgents, in: 1...WorkflowLimits.maxAgents)
                .font(.system(size: 12.5))
        }
    }

    private func help(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
    }
}

/// Checklist, resume import and browser sign-in.
struct ProfileSetupSection: View {
    @ObservedObject var store: WorkflowStore
    let ui: WorkflowUIState
    @State private var check: WorkflowStore.SetupCheck?
    /// nil until the user ticks or unticks it.
    @State private var fillChoice: Bool?
    /// Starts ticked only while there is something to fill in.
    private var fillsForm: Bool { fillChoice ?? (store.profile.work.isEmpty || store.profile.facts.isEmpty) }
    private var filling: Bool { store.isFillingProfile }
    @State private var choosingFile = false

    var body: some View {
        ProfileSection(title: "Setup") {
            row("Claude Code found and signed in", check?.claude)
            row("Node 20 or later", check?.node)
            row("Google Chrome", check?.chrome)
            row("Profile filled in", check?.profile)
            row("Resume added", check?.resume)
            HStack(spacing: 8) {
                Button(check?.resume == true ? "Replace resume…" : "Import resume…") { choosingFile = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(filling || store.isRunning)
                if check?.resume == true {
                    Button("Fill from resume") {
                        Task {
                            await store.fillProfileFromResume()
                            await refresh()
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(filling || store.isRunning)
                    .help("Claude fills in the empty fields below")
                }
                Button("Sign in to job sites") { store.openBrowserForSignIn() }
                    .buttonStyle(SecondaryButtonStyle())
                    .help("Opens Halo's own browser profile")
                Button("Check again") { Task { await refresh() } }.buttonStyle(SecondaryButtonStyle())
            }
            Toggle("Also fill in the form below from my resume (uses Claude, takes a little longer)",
                   isOn: Binding(get: { fillsForm }, set: { fillChoice = $0 }))
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .disabled(filling || store.isRunning)
            if filling {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Resume added. Filling in the empty fields below…")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            } else if store.profileWasFilled {
                Text("Claude filled in the empty fields from your resume. Check them, and change anything you like.")
                    .font(.system(size: 12.5)).foregroundStyle(Theme.accent)
            }
            if let file = store.resumeFile {
                HStack(spacing: 8) {
                    Text("Agents upload your file as it is: \(file.lastPathComponent)").font(.system(size: 12.5))
                    Button("Open it") { NSWorkspace.shared.open(file) }.buttonStyle(SecondaryButtonStyle())
                }
            }
        }
        .task { await refresh() }
        .fileImporter(isPresented: $choosingFile,
                      allowedContentTypes: [.pdf, .plainText, UTType("org.openxmlformats.wordprocessingml.document") ?? .data]) { result in
            guard case .success(let url) = result else { return }
            let fill = fillsForm
            Task {
                await store.importResume(url, fillProfile: fill)
                await refresh()
            }
        }
    }

    private func refresh() async {
        guard !ui.isSnapshot else { return }
        check = await store.setupCheck()
    }

    private func row(_ title: String, _ ok: Bool?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok == nil ? "circle.dotted" : (ok == true ? "checkmark.circle.fill" : "exclamationmark.circle"))
                .foregroundStyle(ok == nil ? Color.secondary : (ok == true ? .green : .orange))
                .accessibilityHidden(true)
            Text(title).font(.system(size: 12.5))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(ok == nil ? "checking" : (ok == true ? "done" : "needed"))")
    }
}
