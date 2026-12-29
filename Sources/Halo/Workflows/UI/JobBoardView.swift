import SwiftUI

struct JobBoardView: View {
    @ObservedObject var store: WorkflowStore
    @ObservedObject var ui: WorkflowUIState
    @State private var addingLink = false
    @State private var link = ""

    private var scan: AgentRun? { store.agents.last { $0.role == .scan } }
    private var isScanning: Bool { scan?.isActive == true }

    private var visible: [Job] {
        let q = ui.query.trimmingCharacters(in: .whitespaces)
        return store.jobs
            .filter { ui.filter.includes($0.status) }
            .filter { q.isEmpty || $0.company.localizedCaseInsensitiveContains(q) || $0.role.localizedCaseInsensitiveContains(q) }
            .sorted { ($0.postedOn ?? "", $0.foundOn, $0.id) > ($1.postedOn ?? "", $1.foundOn, $1.id) }
    }

    /// Picked jobs that are still new.
    private var picked: [Int64] { store.jobs.filter { $0.status == .new && ui.selected.contains($0.id) }.map(\.id) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                toolbar
                if let scan, scan.phase == .failed {
                    Banner(icon: "exclamationmark.triangle", tint: .red, title: "The last scan failed",
                           message: scan.error) {
                        Button("Try again") { store.scan() }.buttonStyle(SecondaryButtonStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                board
                Divider().opacity(0.35)
                actionBar
            }
            if let job = store.jobs.first(where: { $0.id == ui.detailID }) {
                Divider().opacity(0.35)
                JobDetailPanel(store: store, job: job, close: { ui.detailID = nil })
                    .frame(width: 360)
                    .id(job.id)
            }
        }
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Search company or role", text: $ui.query).textFieldStyle(.plain)
                    if !ui.query.isEmpty {
                        IconButton(systemName: "xmark.circle.fill", help: "Clear search") { ui.query = "" }
                            .accessibilityLabel("Clear search")
                    }
                }
                .font(.system(size: 12.5))
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline))
                .frame(maxWidth: 280)
                Spacer()
                Button("Add link") { addingLink = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .popover(isPresented: $addingLink, arrowEdge: .bottom) { linkForm }
                Button(isScanning ? "Scanning…" : "Scan") { store.scan() }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(isScanning)
                    .help("Look for new jobs that fit your profile")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(JobFilter.allCases) { filter in
                        FilterChip(label: filter.label,
                                   count: store.jobs.filter { filter.includes($0.status) }.count,
                                   selected: ui.filter == filter) { ui.filter = filter }
                    }
                }
            }
        }
        .padding(16)
    }

    private var linkForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Link to a job posting").font(.system(size: 12.5, weight: .semibold))
            TextField("https://", text: $link)
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
                .onSubmit(addLink)
            HStack {
                Spacer()
                Button("Add", action: addLink).buttonStyle(PrimaryButtonStyle()).disabled(!linkIsValid)
            }
        }
        .padding(16)
    }

    private var linkIsValid: Bool {
        let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines))
        return ["http", "https"].contains(url?.scheme?.lowercased() ?? "") && url?.host != nil
    }

    private func addLink() {
        guard linkIsValid else { return }
        store.addLink(link.trimmingCharacters(in: .whitespacesAndNewlines))
        link = ""
        addingLink = false
    }

    @ViewBuilder
    private var board: some View {
        if store.jobs.isEmpty {
            if isScanning {
                WorkflowEmptyState(title: "Looking for jobs", message: scan?.activity ?? "New jobs appear here as they are found.", busy: true) {
                    Button("Stop") { if let id = scan?.id { store.stop(id) } }.buttonStyle(SecondaryButtonStyle())
                }
            } else {
                WorkflowEmptyState(title: "No jobs yet", message: "Scan for roles that fit your profile, or paste a link to one you've found.") {
                    Button("Scan for jobs") { store.scan() }.buttonStyle(PrimaryButtonStyle())
                    Button("Add link") { addingLink = true }.buttonStyle(SecondaryButtonStyle())
                }
            }
        } else if visible.isEmpty {
            WorkflowEmptyState(title: "Nothing here", message: ui.query.isEmpty ? "No jobs are in this filter." : "No jobs match your search.") {
                Button("Show all jobs") { ui.filter = .all; ui.query = "" }.buttonStyle(SecondaryButtonStyle())
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(visible) { job in
                        JobCard(job: job, isSelected: picked.contains(job.id), isOpen: ui.detailID == job.id,
                                toggle: canPick(job) ? { toggle(job.id) } : nil,
                                open: { ui.detailID = job.id })
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .padding(.bottom, 12)
            }
        }
    }

    private func canPick(_ job: Job) -> Bool {
        job.status == .new && (picked.contains(job.id) || picked.count < WorkflowLimits.jobsPerRun)
    }

    private func toggle(_ id: Int64) {
        if ui.selected.remove(id) == nil { ui.selected.insert(id) }
    }

    private var actionBar: some View {
        let count = picked.count
        let left = store.applicationsLeftToday
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 0 ? "Select up to \(WorkflowLimits.jobsPerRun) new jobs" : "\(count) of \(WorkflowLimits.jobsPerRun) selected")
                    .font(.system(size: 12.5, weight: .medium))
                Text("\(left) application\(left == 1 ? "" : "s") left today")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if count > 0 {
                Button("Clear") { ui.selected = [] }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            WorkflowModelPicker(store: store)
            Button(count > 0 ? "Run \(count)" : "Run") {
                let ids = picked
                ui.selected = []
                ui.tab = .run
                store.run(ids)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(count == 0 || left <= 0)
            .keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }
}

private struct FilterChip: View {
    let label: String
    let count: Int
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label)
                Text("\(count)").monospacedDigit().foregroundStyle(selected ? Theme.accent : .secondary)
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(selected || hovering ? Theme.surfaceStrong : .clear))
            .overlay(Capsule().strokeBorder(selected ? Theme.accent.opacity(0.6) : Theme.hairline))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
