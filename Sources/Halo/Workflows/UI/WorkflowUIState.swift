import Foundation

enum WorkflowTab: String, CaseIterable, Identifiable {
    case jobs, run, applications, profile
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

/// Job board filter chips. `hidden` collects what "All" leaves out.
enum JobFilter: String, CaseIterable, Identifiable {
    case all, new, running, ready, submitted, needsYou, hidden
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .new: return "New"
        case .running: return "Running"
        case .ready: return "Ready for you"
        case .submitted: return "Submitted"
        case .needsYou: return "Needs you"
        case .hidden: return "Hidden"
        }
    }
    func includes(_ status: JobStatus) -> Bool {
        switch self {
        case .all: return !JobFilter.hidden.includes(status)
        case .new: return status == .new
        case .running: return status == .running
        case .ready: return status == .ready
        case .submitted: return status == .submitted
        case .needsYou: return status == .needsUser || status == .stopped || status == .rejected
        case .hidden: return status == .stale || status == .closed || status == .skipped
        }
    }
}

/// Window state that outlives tab switches.
@MainActor
final class WorkflowUIState: ObservableObject {
    @Published var tab: WorkflowTab = .jobs
    @Published var filter: JobFilter = .all
    @Published var query = ""
    @Published var selected: Set<Int64> = []
    @Published var detailID: Int64?
    @Published var applicationID: Int64?
    @Published var isFullScreen = false
    /// Set when rendering PNGs: views skip anything that would start a process.
    var isSnapshot = false
}
