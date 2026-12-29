import Foundation

/// The per-job state machine: checker → writer → filler (form jobs) → verifier. Swift decides what
/// runs next, each step is its own `claude` process, and steps hand over through the job folder.
/// A queued item holds one slot for its whole pipeline, so at most `maxAgents` processes run at once.
@MainActor
final class WorkflowRunner {
    let database: WorkflowDatabase
    private let client: AssistantClient
    private let settings: SettingsStore
    var modelPlan = ModelPlan.auto
    var maxAgents = WorkflowLimits.maxAgents { didSet { pump() } }

    private(set) var agents: [AgentRun] = []
    private(set) var approvals: [WorkflowStore.ApprovalItem] = []
    private(set) var usage: PlanUsage?
    private(set) var usageAtStart: Int?
    private(set) var warning: UsageWarning?
    private(set) var isPaused = false

    var onChange: () -> Void = {}
    var onJobsChange: () -> Void = {}
    var onWarning: (UsageWarning) -> Void = { _ in }
    var onJobDone: (Job) -> Void = { _ in }
    var onNotice: (String) -> Void = { _ in }

    private enum Work {
        case job(Int64)
        case scan
    }

    /// How a pipeline ends when the job doesn't reach "ready".
    private struct Halt: Error {
        let status: JobStatus
        let blocker: String
    }

    /// What every step of one job needs.
    private struct Pipeline {
        let agentID: UUID
        let jobID: Int64
        let folder: URL
        let channel: JobChannel
        let cdp: String
        /// The job, as told to each agent.
        var subject: String
    }

    private var queue: [(agent: UUID, work: Work)] = []
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var steps: [UUID: Int64] = [:]
    /// Tokens of an agent's finished steps; the current step is added per message id.
    private var earlierTokens: [UUID: TokenCount] = [:]
    private var messageTokens: [UUID: [String: TokenCount]] = [:]
    private var runID: Int64?
    /// What each agent has said since its last tool call; at the end, its closing line.
    private var replies: [UUID: String] = [:]
    private var tracker = UsageTracker()
    private var ignoreUsage = false
    private var rateLimited = false
    private var activity: NSObjectProtocol?

    var isRunning: Bool { !tasks.isEmpty || !queue.isEmpty }
    private var claudePath: String? { settings.claudePathOverride.isEmpty ? nil : settings.claudePathOverride }

    init(database: WorkflowDatabase, client: AssistantClient, settings: SettingsStore) {
        self.database = database
        self.client = client
        self.settings = settings
        for folder in [WorkflowPaths.applications, WorkflowPaths.resume] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: WorkflowPaths.root.path)
        database.recoverInterrupted()
        database.markStaleJobs()
        if let data = UserDefaults.standard.data(forKey: "planUsage") {
            usage = try? JSONDecoder().decode(PlanUsage.self, from: data)
        }
    }

    // MARK: Commands

    /// Starts new jobs, and resumes stopped ones or ones that needed the user.
    func run(_ ids: [Int64]) {
        var added = 0
        for id in ids where added < WorkflowLimits.jobsPerRun {
            guard let job = database.job(id), [.new, .stopped, .needsUser].contains(job.status),
                  !agents.contains(where: { $0.jobID == id && $0.isActive }) else { continue }
            enqueue(.job(id), jobID: id, title: "\(job.company): \(job.role)", role: .checker)
            added += 1
        }
        pump()
    }

    func scan() {
        guard !agents.contains(where: { $0.role == .scan && $0.isActive }) else { return }
        enqueue(.scan, jobID: nil, title: "Scan for jobs", role: .scan)
        pump()
    }

    func stop(_ agentID: UUID) {
        halt(agentID)
        pump()
    }

    func stopAll() {
        let active = agents.filter(\.isActive).map(\.id)
        queue.removeAll()
        for id in active { halt(id) }
        pump()
    }

    func discard(_ jobID: Int64) {
        for agent in agents where agent.jobID == jobID && agent.isActive { halt(agent.id) }
        if var job = database.job(jobID), job.status != .submitted {
            job.status = .skipped
            job.blocker = "Discarded."
            database.releaseIfUntouched(jobID: jobID)
            try? database.update(job)
            onJobsChange()
        }
        pump()
    }

    func continueDespiteUsage() {
        ignoreUsage = true
        rateLimited = false
        isPaused = false
        pump()
    }

    func dismissWarning() {
        warning = nil
        onChange()
    }

    func answer(_ item: WorkflowStore.ApprovalItem, allow: Bool) {
        guard let index = approvals.firstIndex(where: { $0.id == item.id && $0.agentID == item.agentID }) else { return }
        approvals.remove(at: index)
        item.prompt.reply(allow ? .allow : .deny("The user said no to this click."))
        edit(item.agentID) { $0.activity = nil }
        onChange()
    }

    // MARK: Queue

    private func enqueue(_ work: Work, jobID: Int64?, title: String, role: StepRole) {
        if !isRunning { beginRun() }
        // One card per job: a resumed job replaces its finished card.
        if let jobID { agents.removeAll { $0.jobID == jobID && !$0.isActive } }
        let agent = AgentRun(id: UUID(), jobID: jobID, title: title, role: role,
                             model: modelPlan.model(for: role), phase: .queued)
        agents.append(agent)
        queue.append((agent.id, work))
    }

    private func beginRun() {
        agents.removeAll { !$0.isActive }
        ignoreUsage = false
        rateLimited = false
        warning = nil
        tracker = UsageTracker()
        usageAtStart = nil
        isPaused = false
        if let usage, let window = usage.fiveHour, (window.resetsAt ?? .distantPast) > Date() {
            // A recent reading is where this run starts from; an old one only decides whether to wait.
            if Date().timeIntervalSince(usage.updatedAt) < 600 {
                _ = tracker.update(usage, activeAgents: 0)
                usageAtStart = tracker.startPercent
            }
            isPaused = UsageTracker.percent(window) >= WorkflowLimits.pausePercent
        }
        runID = database.startRun()
    }

    private func pump() {
        while !isPaused, tasks.count < maxAgents, !queue.isEmpty {
            let item = queue.removeFirst()
            tasks[item.agent] = Task { [weak self] in
                await self?.perform(item.agent, item.work)
                self?.finished(item.agent)
            }
        }
        if tasks.isEmpty, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        } else if !tasks.isEmpty, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Halo workflow agents are running")
        }
        if !isRunning, let runID {
            database.endRun(runID)
            self.runID = nil
            isPaused = false
        }
        onChange()
    }

    private func finished(_ agentID: UUID) {
        // A stopped agent was already removed, and its slot reused.
        guard !Task.isCancelled, tasks[agentID] != nil else { return }
        tasks[agentID] = nil
        pump()
    }

    private func halt(_ agentID: UUID) {
        queue.removeAll { $0.agent == agentID }
        tasks.removeValue(forKey: agentID)?.cancel() // ends the stream, which terminates `claude`
        approvals.removeAll { $0.agentID == agentID }
        guard let agent = agents.first(where: { $0.id == agentID }), agent.isActive else { return }
        if let step = steps.removeValue(forKey: agentID) { database.endStep(step, status: .stopped) }
        if let id = agent.jobID, var job = database.job(id), job.status == .running {
            job.status = .stopped
            job.blocker = "Stopped."
            try? database.update(job)
            onJobsChange()
        }
        close(agentID, phase: .stopped, error: nil)
    }

    // MARK: Pipelines

    private func perform(_ agentID: UUID, _ work: Work) async {
        guard !Task.isCancelled else { return }
        do {
            switch work {
            case .job(let id): try await runJob(agentID, id)
            case .scan: try await runScan(agentID)
            }
        } catch {
            guard !Task.isCancelled else { return }
            let jobID = agents.first { $0.id == agentID }?.jobID
            if let failure = error as? AssistantError {
                if case .rateLimited = failure { return waitForLimit(agentID, work, failure) }
                if case .sessionLost = failure, let jobID { database.clearSessions(jobID: jobID) }
            }
            if let jobID {
                finishJob(agentID, jobID, error as? Halt ?? Halt(status: .stopped, blocker: error.localizedDescription))
            } else {
                close(agentID, phase: .failed, error: error.localizedDescription)
            }
        }
    }

    /// The plan limit hit: keep the job queued and pause, instead of failing everything.
    private func waitForLimit(_ agentID: UUID, _ work: Work, _ error: Error) {
        rateLimited = true
        isPaused = true
        if case .job(let id) = work, var job = database.job(id) {
            job.status = .stopped
            job.blocker = error.localizedDescription
            try? database.update(job)
            onJobsChange()
        }
        edit(agentID) {
            $0.phase = .queued
            $0.activity = error.localizedDescription
        }
        queue.insert((agentID, work), at: 0)
        onNotice(error.localizedDescription)
    }

    private func finishJob(_ agentID: UUID, _ jobID: Int64, _ halt: Halt) {
        guard var job = database.job(jobID) else { return }
        job.status = halt.status
        job.blocker = halt.blocker
        if [.closed, .skipped, .stale].contains(halt.status) { database.releaseIfUntouched(jobID: jobID) }
        try? database.update(job)
        onJobsChange()
        let failed = halt.status == .stopped
        close(agentID, phase: failed ? .failed : .done, error: failed ? halt.blocker : nil)
        if halt.status == .needsUser || failed { onJobDone(job) }
    }

    private func runJob(_ agentID: UUID, _ jobID: Int64) async throws {
        do {
            try database.reserve(jobID: jobID)
        } catch let error as ReserveError {
            switch error {
            case .stale: throw Halt(status: .stale, blocker: error.localizedDescription)
            case .duplicate: throw Halt(status: .skipped, blocker: error.localizedDescription)
            default:
                // Nothing about the job changed (e.g. today's cap), so leave its status alone.
                close(agentID, phase: .failed, error: error.localizedDescription)
                onNotice(error.localizedDescription)
                return
            }
        }
        guard var job = database.job(jobID) else { return }
        let folder = job.folder.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Self.folder(for: job)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        job.folder = folder.path
        job.status = .running
        job.blocker = nil
        try database.update(job)
        onJobsChange()
        setPhase(agentID, .checking)

        if job.channel == .email {
            guard let to = job.recipient, let source = job.recipientSourceURL else {
                throw Halt(status: .needsUser, blocker: "No public email address with a source page.")
            }
            try await checkEmail(to, source)
        }
        let cdp = try await BrowserHost.shared.start()
        try Task.checkCancellation()

        let subject = Self.subject(for: job, folder: folder)
        let pipeline = Pipeline(agentID: agentID, jobID: jobID, folder: folder, channel: job.channel, cdp: cdp, subject: subject)

        // Steps that already succeeded (a resumed job) aren't paid for twice.
        if !succeeded(pipeline, .checker, "open", file: "jd.md") {
            // Halo reads the description itself where it can, so the agent needn't copy it out.
            var task = "Check this job: \(subject)"
            if job.channel == .form, Job.isClosedToAgents(job.url) {
                // An earlier try only remembers the locked page.
                database.clearSessions(jobID: jobID)
                task += " This listing is closed to agents: don't open its URL, find the job at its source."
            }
            if let text = await PostingText.load(job) {
                let head = [job.role, job.company, job.location, job.pay].compactMap { $0 }.joined(separator: " | ")
                try Data("\(head)\n\n\(text)\n".utf8).write(to: folder.appendingPathComponent("jd.md"), options: .atomic)
                task += " jd.md is already saved there: read it, don't write it."
            }
            try Task.checkCancellation()
            let outcome = try await report(pipeline, .checker, task)
            try expect("open", outcome)
            try nameAddedLink(jobID, agentID, outcome)
            if let posted = outcome["postedOn"] as? String, WorkflowDay.date(posted) != nil, var job = database.job(jobID) {
                job.postedOn = posted
                try database.update(job)
                onJobsChange()
            }
        }
        // Freshness is settled before anything is written.
        guard let posted = database.job(jobID)?.postedOn, let age = WorkflowDay.age(of: posted, now: Date()) else {
            throw Halt(status: .needsUser, blocker: "Couldn't find when this was posted.")
        }
        if age > WorkflowLimits.maxAgeDays { throw Halt(status: .stale, blocker: ReserveError.stale.localizedDescription) }

        var named = pipeline
        if let job = database.job(jobID) { named.subject = Self.subject(for: job, folder: folder) }
        try await prepare(named)
        try await handOff(named)
    }

    /// A job added by link is known only by its address until the checker reads the page.
    private func nameAddedLink(_ jobID: Int64, _ agentID: UUID, _ outcome: [String: Any]) throws {
        guard let job = database.job(jobID), job.isUnnamedLink else { return }
        guard let company = outcome["company"] as? String, let role = outcome["role_title"] as? String,
              !WorkflowDatabase.companyKey(company).isEmpty, !WorkflowDatabase.roleKey(role).isEmpty else {
            throw Halt(status: .needsUser, blocker: "Couldn't read the company and role from the page.")
        }
        do {
            try database.rename(jobID: jobID, company: company, role: role)
        } catch let error as ReserveError {
            throw Halt(status: .skipped, blocker: error.localizedDescription)
        }
        edit(agentID) { $0.title = "\(company): \(role)" }
        onJobsChange()
    }

    /// Writer, filler and verifier until PASS, with bounded rounds for missing answers and fixes.
    private func prepare(_ pipeline: Pipeline) async throws {
        let subject = pipeline.subject
        let isForm = pipeline.channel == .form
        let draft = isForm ? "answers.json" : "email.json"
        var writerTask: String? = succeeded(pipeline, .writer, "drafted", file: draft) ? nil : "Write the application: \(subject) If answers.json exists, keep what's in it and write only what's missing."
        var fillerTask: String? = isForm ? "Fill the form: \(subject)" : nil
        var fixRound = 0, answerRounds = 0

        while true {
            if let task = writerTask {
                try expect("drafted", try await report(pipeline, .writer, task, round: fixRound))
                writerTask = nil
            }
            if let task = fillerTask {
                let outcome = try await report(pipeline, .filler, task, round: fixRound)
                if outcome["status"] as? String == "needs-answers" {
                    let questions = Self.text(outcome["questions"] ?? [])
                    // Whatever the writer can't answer either, the card then asks the user.
                    try? MissingAnswers.note(outcome["questions"] as? [String] ?? [], in: pipeline.folder)
                    guard answerRounds < WorkflowLimits.fixRounds else {
                        throw Halt(status: .needsUser, blocker: "The form asks for answers Halo doesn't have: \(questions)")
                    }
                    answerRounds += 1
                    writerTask = "The form also asks these; add answers to answers.json, then report: \(questions)"
                    fillerTask = "answers.json has new answers. Fill the remaining fields, then report. \(subject)"
                    continue
                }
                try expect("ready", outcome)
                fillerTask = nil
            }

            try await step(pipeline, .verifier, "Check the prepared application: \(subject) End by calling verdict.", round: fixRound)
            guard let verdict = Self.json(pipeline.folder.appendingPathComponent(".halo/verdict.json")),
                  let result = verdict["verdict"] as? String else {
                throw Halt(status: .stopped, blocker: "The verifier finished without a verdict.")
            }
            let reason = verdict["reason"] as? String
            if result == "PASS" { return }
            if result == "REJECT" { throw Halt(status: .rejected, blocker: reason ?? "Rejected by the verifier.") }
            if result != "FIX" {
                throw Halt(status: .needsUser, blocker: verdict["question"] as? String ?? reason ?? "The verifier needs you.")
            }
            let fixes = verdict["fixes"] as? [[String: Any]] ?? []
            let all = fixes.compactMap { $0["text"] as? String }.joined(separator: "; ")
            guard fixRound < WorkflowLimits.fixRounds else {
                throw Halt(status: .needsUser, blocker: "Still needs fixes after \(fixRound) rounds: \(all)")
            }
            fixRound += 1
            let written = fixes.filter { $0["target"] as? String == "answer" }.compactMap { $0["text"] as? String }
            if !isForm || !written.isEmpty {
                writerTask = "The verifier asked for these fixes; make them, then report: \(isForm ? written.joined(separator: "; ") : all)"
            }
            if isForm { fillerTask = "The verifier asked for these fixes; apply them to the form, then report: \(all)" }
        }
    }

    private func succeeded(_ pipeline: Pipeline, _ role: StepRole, _ outcome: String, file: String) -> Bool {
        database.lastStep(jobID: pipeline.jobID, role: role)?.outcome == outcome
            && FileManager.default.fileExists(atPath: pipeline.folder.appendingPathComponent(file).path)
    }

    /// Runs a step that ends with `report`. Without an outcome from this role the step failed,
    /// whatever the process said. closed, skip and needs-user end the job here.
    private func report(_ pipeline: Pipeline, _ role: StepRole, _ task: String, round: Int = 0) async throws -> [String: Any] {
        let stepID = try await step(pipeline, role, "\(task) End by calling report.", round: round)
        guard let outcome = Self.json(pipeline.folder.appendingPathComponent(".halo/outcome.json")),
              outcome["role"] as? String == role.rawValue, let status = outcome["status"] as? String else {
            throw Halt(status: .stopped, blocker: "The \(role.rawValue) finished without reporting a result.")
        }
        database.saveOutcome(step: stepID, status)
        let reason = outcome["reason"] as? String
        // The board turned agents away: from here on the job lives at the company's own page, if that was found.
        var needsLink = false
        if pipeline.channel == .form, var job = database.job(pipeline.jobID),
           outcome["humanCheck"] as? Bool == true || Job.isClosedToAgents(job.url) {
            if role == .checker, let url = outcome["url"] as? String, RunPolicy.isFetchable(url), !Job.isClosedToAgents(url) {
                job.url = url
                try database.update(job)
                onJobsChange()
            } else {
                needsLink = true
            }
        }
        switch status {
        case "closed": throw Halt(status: .closed, blocker: reason ?? "The posting is closed.")
        case "skip": throw Halt(status: .skipped, blocker: reason ?? "Not a fit.")
        case "needs-user" where needsLink:
            throw Halt(status: .needsUser, blocker: Job.needsApplyLink)
        case "needs-user": throw Halt(status: .needsUser, blocker: reason ?? "The agent needs you.")
        default: return outcome
        }
    }

    private func expect(_ status: String, _ outcome: [String: Any]) throws {
        guard outcome["status"] as? String != status else { return }
        throw Halt(status: .stopped, blocker: "An agent reported an unexpected result.")
    }

    private func checkEmail(_ address: String, _ source: String) async throws {
        let result = await GuardCLI.run(["check-email", "--url", source, "--address", address], stdin: nil, cdp: nil)
        try Task.checkCancellation()
        try Self.require(result, "Couldn't confirm \(address) on its source page")
    }

    private static func require(_ result: [String: Any], _ what: String) throws {
        guard result["ok"] as? Bool != true else { return }
        let problems = (result["problems"] as? [Any])?.map { "\($0)" }.joined(separator: "; ")
        let detail = result["error"] as? String ?? problems
        throw Halt(status: .needsUser, blocker: detail.map { "\(what): \($0)" } ?? "\(what).")
    }

    /// Fixed code after PASS: re-check the live form, or create the email draft. Never sends.
    private func handOff(_ pipeline: Pipeline) async throws {
        guard let job = database.job(pipeline.jobID) else { return }
        let folder = pipeline.folder.path, workspace = WorkflowPaths.workspace.path
        var finalButton: String?
        var consent: [String] = []
        if job.channel == .form {
            let result = await GuardCLI.run(["check-ready", "--job-dir", folder, "--workspace", workspace],
                                            stdin: nil, cdp: pipeline.cdp)
            try Task.checkCancellation()
            try Self.require(result, "The form didn't pass the final check")
            finalButton = result["finalButton"] as? String
            consent = result["consent"] as? [String] ?? []
        } else {
            guard let data = try? Data(contentsOf: pipeline.folder.appendingPathComponent("email.json")),
                  let draft = try? JSONDecoder().decode(EmailDraft.self, from: data),
                  draft.to.lowercased() == job.recipient?.lowercased(), draft.sourceUrl == job.recipientSourceURL else {
                throw Halt(status: .needsUser, blocker: "The draft is missing, or isn't addressed to the checked recipient.")
            }
            try await checkEmail(draft.to, draft.sourceUrl)
            let lint = await GuardCLI.run(["lint", "--workspace", workspace], stdin: draft.subject + "\n" + draft.body, cdp: nil)
            try Task.checkCancellation()
            guard lint["ok"] as? Bool == true, (lint["hits"] as? [Any])?.isEmpty != false else {
                throw Halt(status: .needsUser, blocker: "The email breaks a never-mention or style rule.")
            }
            let result = await GuardCLI.run(["email-draft", "--job-dir", folder, "--workspace", workspace,
                                             "--from", ProfileGenerator.load().email], stdin: nil, cdp: pipeline.cdp)
            try Task.checkCancellation()
            try Self.require(result, "Couldn't create the email draft")
            finalButton = "Send"
            database.markTouched(jobID: pipeline.jobID)
        }
        guard var done = database.job(pipeline.jobID) else { return }
        done.status = .ready
        // Not a blocker: what only the user may tick before the final click.
        done.blocker = consent.isEmpty ? nil : "First tick: " + consent.joined(separator: "; ")
        done.finalButton = finalButton
        done.preparedOn = WorkflowDay.string(Date())
        try database.update(done)
        onJobsChange()
        close(pipeline.agentID, phase: .done, error: nil)
        onJobDone(done)
    }

    // MARK: Scan

    private func runScan(_ agentID: UUID) async throws {
        let folder = WorkflowPaths.root.appendingPathComponent("scans/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let known = database.jobs().sorted { $0.id > $1.id }.prefix(100).map(\.url).joined(separator: " ")
        setPhase(agentID, .checking)
        // Rows already added are kept even if the agent is stopped or fails.
        let before = database.jobs().count
        replies[agentID] = nil
        defer { importScan(folder.appendingPathComponent(".halo/scan.jsonl")) }
        _ = try await agentProcess(agentID, jobID: nil, role: .scan,
                                   prompt: "Find new openings and add each with add_job. Skip these already saved, and mark_stale any that have closed: \(known.isEmpty ? "none yet" : known)",
                                   jobDir: folder, channel: .form, cdp: nil, round: 0)
        importScan(folder.appendingPathComponent(".halo/scan.jsonl"))
        if database.jobs().count == before {
            let why = (replies[agentID] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            onNotice("No new jobs this time. " + (why.isEmpty ? "Try more roles or locations in Profile." : String(why.prefix(400))))
        }
        close(agentID, phase: .done, error: nil)
    }

    private func importScan(_ file: URL) {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        for line in text.split(whereSeparator: \.isNewline) {
            guard let row = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if row["type"] as? String == "stale" {
                for var job in database.jobs() where job.status == .new && job.url == row["url"] as? String {
                    job.status = .stale
                    job.blocker = row["reason"] as? String
                    try? database.update(job)
                }
            } else if let job = Self.scannedJob(row, now: Date()), database.duplicate(of: job) == nil {
                _ = try? database.insert(job)
                Task { _ = await PostingText.load(job) } // ready by the time the user opens it
            }
        }
        onJobsChange()
    }

    /// Validates one row written by the scan agent; nil drops it.
    static func scannedJob(_ row: [String: Any], now: Date) -> Job? {
        func text(_ key: String) -> String? {
            let value = (row[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value?.isEmpty == false ? value : nil
        }
        func isWeb(_ link: String) -> Bool {
            guard let url = URL(string: link), url.host != nil else { return false }
            return ["http", "https"].contains(url.scheme?.lowercased() ?? "")
        }
        guard row["type"] as? String == "add", let company = text("company"), let role = text("role"),
              let url = text("url"), isWeb(url), let posted = text("postedOn"),
              let age = WorkflowDay.age(of: posted, now: now), (-1...WorkflowLimits.maxAgeDays).contains(age)
        else { return nil }
        var job = Job(company: company, role: role, url: url, foundOn: WorkflowDay.string(now))
        job.postedOn = posted
        job.location = text("location")
        job.pay = text("pay")
        job.fitNote = text("fitNote")
        job.channel = text("channel").flatMap(JobChannel.init) ?? .form
        if let to = text("recipient"), to.contains("@"), let source = text("recipientSourceUrl"), isWeb(source) {
            job.recipient = to
            job.recipientSourceURL = source
        }
        return job
    }

    // MARK: One agent process

    @discardableResult
    private func step(_ pipeline: Pipeline, _ role: StepRole, _ prompt: String, round: Int) async throws -> Int64 {
        try await agentProcess(pipeline.agentID, jobID: pipeline.jobID, role: role, prompt: prompt,
                               jobDir: pipeline.folder, channel: pipeline.channel, cdp: pipeline.cdp, round: round)
    }

    /// No agent starts while the plan is nearly used up, or after a limit error.
    private func waitWhilePaused(_ agentID: UUID) async throws {
        while isPaused {
            if !rateLimited, let reset = usage?.fiveHour?.resetsAt, reset < Date() {
                isPaused = false
                break
            }
            edit(agentID) { $0.activity = "Paused: your Claude plan is nearly used up" }
            onChange()
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        try Task.checkCancellation()
    }

    private func agentProcess(_ agentID: UUID, jobID: Int64?, role: StepRole, prompt: String, jobDir: URL,
                              channel: JobChannel, cdp: String?, round: Int) async throws -> Int64 {
        try await waitWhilePaused(agentID)
        _ = await GuardCLI.findNode()
        try Task.checkCancellation()
        // The writer and filler (and an interrupted checker) pick up their own session; the verifier is always new.
        let previous = role == .verifier ? nil : jobID.flatMap { database.lastStep(jobID: $0, role: role) }
        let session = previous?.session
        let model = session == nil ? modelPlan.model(for: role) : previous?.model ?? modelPlan.model(for: role)
        let message = session == nil ? prompt
            : "Continuing your earlier session: re-read the job files (and your tab) first. \(prompt)"
        let mcpConfig = try GuardCLI.mcpConfig(role: role, jobDir: jobDir, channel: channel, cdp: cdp)
        // A result left by an earlier step must never count for this one.
        for name in ["outcome.json", "verdict.json", "scan.jsonl"] {
            try? FileManager.default.removeItem(at: jobDir.appendingPathComponent(".halo/\(name)"))
        }

        let agentName: String
        switch role {
        case .checker: agentName = "job-checker"
        case .writer: agentName = "job-writer"
        case .filler: agentName = "form-filler"
        case .verifier: agentName = "application-verifier"
        case .scan: agentName = "job-scan"
        }
        // allowedTools stays empty so every call that needs permission reaches RunPolicy.
        let config = RunConfig(tools: RunPolicy.builtInTools(role), allowedTools: [], mcpConfig: mcpConfig,
                               agent: agentName, systemPrompt: nil, slashCommandsEnabled: false,
                               permissionMode: .ask, apiKey: nil, forwardsToolEvents: true)
        let request = AssistantRequest(prompt: message, sessionID: session, model: model,
                                       workingDirectory: WorkflowPaths.workspace, claudePath: claudePath, config: config)
        let stepID = database.startStep(runID: runID ?? 0, jobID: jobID, role: role, model: model,
                                        sessionID: session, fixRound: round)
        steps[agentID] = stepID
        earlierTokens[agentID] = agents.first { $0.id == agentID }?.tokens ?? TokenCount()
        messageTokens[agentID] = [:]
        edit(agentID) {
            $0.role = role
            $0.model = model
            $0.activity = nil
            switch role {
            case .checker, .scan: $0.phase = .checking
            case .writer: $0.phase = round > 0 ? .fixing : .writing
            case .filler: $0.phase = round > 0 ? .fixing : .filling
            case .verifier: $0.phase = .verifying
            }
        }
        onChange()

        do {
            for try await event in client.stream(request) {
                if Task.isCancelled { break }
                handle(event, agentID: agentID, jobID: jobID, role: role, jobDir: jobDir, stepID: stepID)
            }
            try Task.checkCancellation()
        } catch {
            // When stopped, halt() has already recorded the step.
            if !Task.isCancelled { endStep(agentID, .failed, error: error.localizedDescription) }
            throw error
        }
        endStep(agentID, .done, error: nil)
        return stepID
    }

    private func endStep(_ agentID: UUID, _ status: StepPhase, error: String?) {
        approvals.removeAll { $0.agentID == agentID }
        if let step = steps.removeValue(forKey: agentID) { database.endStep(step, status: status, error: error) }
    }

    private func handle(_ event: AssistantEvent, agentID: UUID, jobID: Int64?, role: StepRole, jobDir: URL, stepID: Int64) {
        switch event {
        case .session(let id):
            database.saveSession(step: stepID, id)
            return
        case .tokens(let messageID, let count):
            messageTokens[agentID, default: [:]][messageID] = count
            let current = (messageTokens[agentID] ?? [:]).values.reduce(TokenCount(), +)
            database.saveTokens(step: stepID, current)
            let total = (earlierTokens[agentID] ?? TokenCount()) + current
            edit(agentID) { $0.tokens = total }
        case .toolUse(let name, let summary):
            let tool = name.replacingOccurrences(of: "mcp__halo__", with: "")
            replies[agentID] = nil
            let text = summary.isEmpty ? tool : "\(tool): \(summary)"
            note(agentID, stepID, text)
            edit(agentID) {
                $0.activity = text
            }
            // Once the filler has touched the form, today's slot is spent.
            let formTools = ["fill", "select", "set_checked", "upload_resume", "click", "click_with_approval"]
            if role == .filler, let jobID, formTools.contains(tool) { database.markTouched(jobID: jobID) }
        case .textDelta(let delta):
            replies[agentID, default: ""] += delta
            return
        case .toolResult(let isError):
            // Jobs show up on the board as they are found, not only at the end.
            if role == .scan { importScan(jobDir.appendingPathComponent(".halo/scan.jsonl")) }
            guard isError else { return }
            note(agentID, stepID, "That step was refused or failed.")
        case .activity(let text):
            guard let text else { return }
            edit(agentID) { $0.activity = text }
        case .permissionRequest(let prompt):
            switch RunPolicy.decide(role: role, tool: prompt.toolName, input: prompt.input, jobDir: jobDir) {
            case .allow:
                prompt.reply(.allow)
            case .deny(let reason):
                prompt.reply(.deny(reason))
                note(agentID, stepID, "Refused \(prompt.toolName): \(reason)")
            case .askUser:
                approvals.append(.init(id: prompt.id, agentID: agentID, prompt: prompt))
                edit(agentID) { $0.activity = "Waiting for your approval" }
            }
        case .permissionCancelled(let id):
            approvals.removeAll { $0.agentID == agentID && $0.id == id }
        case .usage(let reading):
            record(reading)
        default:
            return
        }
        onChange()
    }

    /// Picks up a newer reading from the chat window.
    func refreshUsage() {
        guard let data = UserDefaults.standard.data(forKey: "planUsage"),
              let saved = try? JSONDecoder().decode(PlanUsage.self, from: data),
              saved.updatedAt > usage?.updatedAt ?? .distantPast else { return }
        usage = saved
        onChange()
    }

    private func record(_ reading: PlanUsage) {
        usage = reading
        if let data = try? JSONEncoder().encode(reading) { UserDefaults.standard.set(data, forKey: "planUsage") }
        if let new = tracker.update(reading, activeAgents: tasks.count) {
            warning = new
            onWarning(new)
        }
        usageAtStart = tracker.startPercent
        let high = reading.fiveHour.map { UsageTracker.percent($0) >= WorkflowLimits.pausePercent } ?? false
        let wasPaused = isPaused
        isPaused = rateLimited || (high && !ignoreUsage)
        if wasPaused && !isPaused { pump() }
    }

    // MARK: Helpers

    private func edit(_ agentID: UUID, _ change: (inout AgentRun) -> Void) {
        guard let index = agents.firstIndex(where: { $0.id == agentID }) else { return }
        change(&agents[index])
    }

    private func setPhase(_ agentID: UUID, _ phase: StepPhase) {
        edit(agentID) { $0.phase = phase }
        onChange()
    }

    private func note(_ agentID: UUID, _ stepID: Int64, _ text: String) {
        database.addEvent(step: stepID, text)
        edit(agentID) {
            $0.events.append(RunEvent(text: text))
            if $0.events.count > 200 { $0.events.removeFirst($0.events.count - 200) }
        }
    }

    private func close(_ agentID: UUID, phase: StepPhase, error: String?) {
        edit(agentID) {
            $0.phase = phase
            $0.error = error
            $0.activity = nil
            $0.endedAt = Date()
        }
        onChange()
    }

    private static func subject(for job: Job, folder: URL) -> String {
        let name = job.isUnnamedLink ? "A job added by link (also report its company and role_title)" : "\(job.role) at \(job.company)"
        var text = "\(name). URL: \(job.url). Channel: \(job.channel.rawValue). Job folder: \(folder.path)."
        if let to = job.recipient, let source = job.recipientSourceURL { text += " Recipient: \(to), printed at \(source)." }
        return text
    }

    private static func folder(for job: Job) -> URL {
        func slug(_ text: String) -> String {
            let parts = text.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
            return String(parts.joined(separator: "-").prefix(40))
        }
        let name = [WorkflowDay.string(Date()), slug(job.company), slug(job.role), String(job.id)]
            .filter { !$0.isEmpty }.joined(separator: "-")
        return WorkflowPaths.applications.appendingPathComponent(name, isDirectory: true)
    }

    private static func json(_ file: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func text(_ value: Any) -> String {
        let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "\(value)"
    }
}
