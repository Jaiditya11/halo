import SwiftUI

/// Prepared and submitted jobs, with the same detail panel as the board.
struct ApplicationsView: View {
    @ObservedObject var store: WorkflowStore
    @ObservedObject var ui: WorkflowUIState

    static func isApplication(_ job: Job) -> Bool {
        job.status == .ready || job.status == .submitted || job.preparedOn != nil
    }

    private var applications: [Job] {
        store.jobs.filter(Self.isApplication).sorted {
            // Unsent first, then the most recently prepared.
            if ($0.status == .submitted) != ($1.status == .submitted) { return $1.status == .submitted }
            return ($0.preparedOn ?? "", $0.id) > ($1.preparedOn ?? "", $1.id)
        }
    }

    var body: some View {
        let list = applications
        let current = list.first { $0.id == ui.applicationID } ?? list.first
        if list.isEmpty {
            WorkflowEmptyState(title: "No applications yet", message: "Once an agent has prepared a job, its answers and resume are kept here.") {
                Button("Choose jobs") { ui.tab = .jobs }.buttonStyle(PrimaryButtonStyle())
            }
        } else {
            HStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(list) { job in
                            JobCard(job: job, isSelected: false, isOpen: job.id == current?.id, toggle: nil) {
                                ui.applicationID = job.id
                            }
                        }
                    }
                    .padding(16)
                }
                .frame(width: 320)
                Divider().opacity(0.35)
                if let current {
                    JobDetailPanel(store: store, job: current).id(current.id)
                }
            }
        }
    }
}
