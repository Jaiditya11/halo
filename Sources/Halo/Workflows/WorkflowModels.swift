import Foundation

enum JobStatus: String, Codable, CaseIterable {
    case new, running, ready, submitted, needsUser, closed, skipped, stale, rejected, stopped
}

enum JobChannel: String, Codable { case form, email }

struct Job: Identifiable, Equatable, Codable {
    var id: Int64 = 0
    var company: String
    var role: String
    var url: String
    var location: String?
    var pay: String?
    /// "YYYY-MM-DD"; nil until someone has seen the real posting date.
    var postedOn: String?
    var foundOn: String
    var status: JobStatus = .new
    var channel: JobChannel = .form
    var fitNote: String?
    /// Public address and the page it is printed on (email channel only).
    var recipient: String?
    var recipientSourceURL: String?
    /// Absolute path of the job folder once prepared.
    var folder: String?
    /// Label of the button left for the user, e.g. "Submit application".
    var finalButton: String?
    /// Why the job needs the user, or was rejected or skipped.
    var blocker: String?
    var preparedOn: String?
    var submittedAt: Date?

    static let addedLinkRole = "Added link"
    /// Added by link and not opened yet, so the company and role aren't known.
    var isUnnamedLink: Bool { role.hasPrefix(Self.addedLinkRole) }

    /// Job boards whose pages turn away any browser driven by software.
    static func isClosedToAgents(_ url: String) -> Bool {
        guard let host = URL(string: url)?.host?.lowercased() else { return false }
        return host == "himalayas.app" || host.hasSuffix(".himalayas.app")
    }

    static let needsApplyLink = "This job board only lets people in, and Halo couldn't find the job on the company's own site. "
        + "Open the posting in your browser, press Apply, then paste the address of the page it takes you to."
    /// Only the company's own application link can move this job on.
    var needsApplyLink: Bool {
        status == .needsUser && channel == .form && blocker == Self.needsApplyLink
    }
}

struct TokenCount: Equatable, Codable {
    var input = 0
    var output = 0
    var cached = 0
    var total: Int { input + output + cached }
    static func + (a: TokenCount, b: TokenCount) -> TokenCount {
        TokenCount(input: a.input + b.input, output: a.output + b.output, cached: a.cached + b.cached)
    }
}

/// One kind of agent. A job goes checker → writer → filler (form jobs) → verifier.
enum StepRole: String, Codable, CaseIterable { case checker, writer, filler, verifier, scan }

/// Which model each kind of agent uses. `auto` spends Sonnet only where thinking and writing matter.
enum ModelPlan: String, Codable, CaseIterable, Identifiable {
    case auto, haiku, sonnet, opus
    var id: String { rawValue }

    var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    func model(for role: StepRole) -> String {
        guard self == .auto else { return rawValue }
        switch role {
        case .writer, .verifier: return "sonnet"
        case .checker, .filler, .scan: return "haiku"
        }
    }
}
enum StepPhase: String, Codable { case queued, checking, writing, filling, verifying, fixing, done, failed, stopped, interrupted }

/// One agent as shown on the Run tab.
struct AgentRun: Identifiable, Equatable {
    let id: UUID
    var jobID: Int64?
    var title: String
    var role: StepRole
    /// Model this agent runs on, e.g. "haiku".
    var model: String = "haiku"
    var phase: StepPhase
    var activity: String?
    var tokens = TokenCount()
    var startedAt = Date()
    var endedAt: Date?
    var error: String?
    var events: [RunEvent] = []
    var isActive: Bool { endedAt == nil }
}

struct RunEvent: Identifiable, Equatable {
    let id = UUID()
    let time = Date()
    let text: String
}

/// Raised each time the plan's 5-hour usage rises another 5 points during a run.
struct UsageWarning: Identifiable, Equatable {
    let id = UUID()
    let startPercent: Int
    let currentPercent: Int
    let activeAgents: Int
}

struct AnswerItem: Codable, Equatable, Hashable {
    var question: String
    var answer: String
    var limit: Int?
    var required: Bool?
}

struct EmailDraft: Codable, Equatable {
    var to: String
    var sourceUrl: String
    var subject: String
    var body: String
}

/// Files of one prepared job, for the side panel.
struct JobPacket: Equatable {
    var jobDescription: String?
    var answers: [AnswerItem] = []
    var email: EmailDraft?
    var verdict: String?
    var resume: URL?
}

struct WorkflowProfile: Codable, Equatable {
    struct Work: Codable, Equatable, Identifiable {
        var id = UUID()
        var company = "", title = "", start = "", end = "", location = ""
        var isCurrent = false
    }
    struct Link: Codable, Equatable, Identifiable { var id = UUID(); var label = "", url = "" }
    struct Answer: Codable, Equatable, Identifiable { var id = UUID(); var field = "", answer = "" }

    var name = "", email = "", phone = "", location = ""
    var targetRoles = "", targetLocations = "", experience = "", hardSkips = ""
    var links: [Link] = []
    var work: [Work] = []
    var answers: [Answer] = []
    /// Stories and facts the agents may use, in the user's words.
    var facts = ""
    var writingStyle = ""
    var signOff = ""
    /// Preset ids: teamSize, leavingJob, prCounts.
    var neverPresets: [String] = []
    /// Extra words, phrases or names that must never appear.
    var neverPhrases: [String] = []
    var isUsable: Bool { !name.isEmpty && !email.isEmpty && !facts.isEmpty }
}

enum WorkflowLimits {
    static let jobsPerRun = 6
    static let applicationsPerDay = 10
    static let emailsPerDay = 5
    static let maxAgeDays = 30
    static let fixRounds = 2
    static let maxAgents = 4
    static let warningStep = 5
    /// No new agent starts above this 5-hour percentage unless the user continues.
    static let pausePercent = 80
}

/// root/ holds state and the browser profile; workspace/ is the only folder agents can read.
enum WorkflowPaths {
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Halo/Workflows/jobs", isDirectory: true)
    }
    static var database: URL { root.appendingPathComponent("halo.sqlite") }
    static var profile: URL { root.appendingPathComponent("profile.json") }
    static var browserProfile: URL { root.appendingPathComponent("browser-profile", isDirectory: true) }
    /// Job descriptions already read from their postings.
    static var descriptions: URL { root.appendingPathComponent("descriptions", isDirectory: true) }
    static var exports: URL { root.appendingPathComponent("exports", isDirectory: true) }
    static var workspace: URL { root.appendingPathComponent("workspace", isDirectory: true) }
    static var applications: URL { workspace.appendingPathComponent("applications", isDirectory: true) }
    static var resume: URL { workspace.appendingPathComponent("resume", isDirectory: true) }
    /// Holds one file: the resume exactly as imported, under its own name. It is what gets uploaded.
    static var resumeFolder: URL { resume.appendingPathComponent("file", isDirectory: true) }
    static var resumeFile: URL? {
        (try? FileManager.default.contentsOfDirectory(at: resumeFolder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles))?.first
    }
    /// Resources/Workflows inside the app bundle.
    static var resources: URL? { Bundle.main.resourceURL?.appendingPathComponent("Workflows", isDirectory: true) }
}
