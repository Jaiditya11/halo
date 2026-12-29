import AppKit

/// What the Workflows window shows. The work itself is in `WorkflowRunner`.
@MainActor
final class WorkflowStore: ObservableObject {
    struct ApprovalItem: Identifiable {
        let id: String
        let agentID: UUID
        let prompt: PermissionPrompt
    }

    struct SetupCheck {
        var claude: Bool, node: Bool, chrome: Bool, profile: Bool, resume: Bool
    }

    @Published private(set) var jobs: [Job] = []
    @Published private(set) var agents: [AgentRun] = []
    @Published private(set) var usage: PlanUsage?
    @Published private(set) var usageAtStart: Int?
    @Published private(set) var warning: UsageWarning?
    @Published private(set) var approvals: [ApprovalItem] = []
    @Published private(set) var isPausedForUsage = false
    @Published private(set) var applicationsLeftToday = WorkflowLimits.applicationsPerDay
    @Published private(set) var emailsLeftToday = WorkflowLimits.emailsPerDay
    @Published var profile = WorkflowProfile()
    /// Claude filled in empty fields this session, so the user is asked to check them.
    @Published private(set) var profileWasFilled = false
    @Published private(set) var isFillingProfile = false
    @Published var notice: String?
    @Published var maxAgents = WorkflowLimits.maxAgents {
        didSet {
            let clamped = min(max(maxAgents, 1), WorkflowLimits.maxAgents)
            if clamped != maxAgents { maxAgents = clamped; return }
            guard let runner else { return }
            UserDefaults.standard.set(maxAgents, forKey: Keys.maxAgents)
            runner.maxAgents = maxAgents
        }
    }
    /// Models for workflow agents, separate from the chat model. Applies to agents started afterwards.
    @Published var modelPlan = ModelPlan.auto {
        didSet {
            guard let runner else { return }
            UserDefaults.standard.set(modelPlan.rawValue, forKey: Keys.modelPlan)
            runner.modelPlan = modelPlan
        }
    }

    private enum Keys {
        static let modelPlan = "workflowModelPlan"
        static let maxAgents = "workflowMaxAgents"
    }

    private var runner: WorkflowRunner?
    private var client: AssistantClient?
    private var settings: SettingsStore?
    private let notifier = WorkflowNotifier()

    var isRunning: Bool { agents.contains(where: \.isActive) }
    var runTokens: TokenCount { agents.reduce(TokenCount()) { $0 + $1.tokens } }

    /// For the menu bar; nil when there is nothing to say.
    var statusLine: String? {
        let running = agents.filter { $0.isActive && $0.phase != .queued }.count
        let queued = agents.filter { $0.isActive && $0.phase == .queued }.count
        let ready = jobs.filter { $0.status == .ready }.count
        var parts: [String] = []
        if running > 0 { parts.append("\(running) running") }
        if queued > 0 { parts.append("\(queued) queued") }
        if ready > 0 { parts.append("\(ready) ready for you") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// `client` should be one the chat doesn't use, so agents never take its pre-started process.
    init(client: AssistantClient, settings: SettingsStore) {
        self.client = client
        self.settings = settings
        profile = ProfileGenerator.load()
        // Refreshes the generated agent files after an app update.
        if profile.isUsable {
            do { try ProfileGenerator.save(profile) } catch { notice = error.localizedDescription }
        }
        do {
            let runner = WorkflowRunner(database: try WorkflowDatabase(), client: client, settings: settings)
            self.runner = runner
            let saved = UserDefaults.standard.string(forKey: Keys.modelPlan).flatMap(ModelPlan.init)
            modelPlan = saved ?? .auto
            maxAgents = UserDefaults.standard.object(forKey: Keys.maxAgents) as? Int ?? WorkflowLimits.maxAgents
            runner.modelPlan = modelPlan
            runner.maxAgents = maxAgents
            connect(runner)
            sync()
            reload()
        } catch {
            notice = error.localizedDescription
        }
    }

    /// No runner: nothing touches disk or starts a process.
    private init() {}

    private func connect(_ runner: WorkflowRunner) {
        runner.onChange = { [weak self] in self?.sync() }
        runner.onJobsChange = { [weak self] in self?.reload() }
        runner.onNotice = { [weak self] in self?.notice = $0 }
        runner.onWarning = { [weak self] warning in
            self?.notifier.post(
                title: "Claude is now at \(warning.currentPercent)%",
                body: "This run started at \(warning.startPercent)%. \(warning.activeAgents) agents running. Includes Claude use outside Halo.",
                category: "usage")
        }
        runner.onJobDone = { [weak self] job in
            let ready = job.status == .ready
            self?.notifier.post(
                title: ready ? "Ready for you: \(job.company)" : "\(job.company) needs you",
                body: ready ? [job.blocker.map { $0 + "." }, "Click \(job.finalButton ?? "Submit") yourself in the browser tab."].compactMap { $0 }.joined(separator: " ") : job.blocker ?? job.role)
        }
        notifier.onStopAll = { [weak self] in self?.stopAll() }
        notifier.onKeepGoing = { [weak self] in
            // Only closes the warning: the 80% pause needs its own Continue.
            self?.dismissWarning()
        }
        notifier.setUp()
    }

    func refreshUsage() {
        runner?.refreshUsage()
        if let latest = runner?.usage, latest != usage { usage = latest }
    }

    private func sync() {
        guard let runner else { return }
        agents = runner.agents
        usage = runner.usage
        usageAtStart = runner.usageAtStart
        warning = runner.warning
        approvals = runner.approvals
        isPausedForUsage = runner.isPaused
    }

    private func reload() {
        guard let database = runner?.database else { return }
        jobs = database.jobs()
        applicationsLeftToday = database.left(.form)
        emailsLeftToday = database.left(.email)
    }

    // MARK: Resume

    /// The file agents upload, exactly as the user imported it.
    var resumeFile: URL? { runner == nil ? nil : WorkflowPaths.resumeFile }

    // MARK: Runs

    /// Finding jobs only needs the profile. Applying also needs the file to upload.
    private func canStart(needsResume: Bool = true) -> Bool {
        guard profile.isUsable else {
            notice = "Fill in your name, email and stories in Profile first."
            return false
        }
        guard !needsResume || resumeFile != nil else {
            notice = "Add the resume file to upload: Profile, then Import resume."
            return false
        }
        notifier.requestPermission()
        return true
    }

    func run(_ ids: [Int64]) {
        guard canStart() else { return }
        runner?.run(ids)
    }

    func scan() {
        guard canStart(needsResume: false) else { return }
        runner?.scan()
    }

    func addLink(_ url: String) {
        guard let database = runner?.database else { return }
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        guard let link = URL(string: text), ["http", "https"].contains(link.scheme?.lowercased() ?? ""),
              let host = link.host, host.contains(".") else {
            notice = "That doesn't look like a web link."
            return
        }
        // The link's tail keeps two jobs from one site from counting as duplicates.
        let tail = [link.path, link.query ?? ""].filter { !$0.isEmpty && $0 != "/" }.joined(separator: "?")
        let job = Job(company: host.replacingOccurrences(of: "www.", with: ""),
                      role: tail.isEmpty ? Job.addedLinkRole : "\(Job.addedLinkRole) \(tail)",
                      url: text, foundOn: WorkflowDay.string(Date()))
        guard database.duplicate(of: job) == nil else {
            notice = "That job is already in the list."
            return
        }
        do { try database.insert(job) } catch { notice = error.localizedDescription }
        reload()
    }

    /// The user found the company's own application page; carry on from there. False if the link can't be used.
    func useApplyLink(_ text: String, for jobID: Int64) -> Bool {
        guard let database = runner?.database, var job = database.job(jobID), job.needsApplyLink else { return false }
        var url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !url.contains("://") { url = "https://" + url }
        guard RunPolicy.isFetchable(url) else {
            notice = "Halo can't open that link. Paste the address of the company's application page."
            return false
        }
        guard !Job.isClosedToAgents(url) else {
            notice = "That's still the job board. Press Apply there first, then paste the address of the page that opens."
            return false
        }
        guard !jobs.contains(where: { $0.id != jobID && $0.url == url }) else {
            notice = "Another job in the list already has that link."
            return false
        }
        guard canStart() else { return false }
        job.url = url
        job.blocker = nil
        do { try database.update(job) } catch {
            notice = error.localizedDescription
            return false
        }
        database.clearSessions(jobID: jobID)
        // Another page means other questions, so the check and the answers are done again.
        if let folder = job.folder {
            for name in ["jd.md", "questions.json", "answers.json"] {
                try? FileManager.default.removeItem(atPath: folder + "/" + name)
            }
        }
        runner?.run([jobID])
        reload()
        return true
    }

    /// What the form asks that only the user knows. Empty unless the job is waiting on them.
    func missingQuestions(_ job: Job) -> [MissingQuestion] {
        guard job.status == .needsUser, job.channel == .form, !job.needsApplyLink else { return [] }
        guard runner != nil else { return previewQuestions[job.id] ?? [] }
        return job.folder.map { MissingAnswers.load(URL(fileURLWithPath: $0, isDirectory: true)) } ?? []
    }

    private var previewQuestions: [Int64: [MissingQuestion]] = [:]

    /// Saves the user's answers for this job, and in the profile when they're worth keeping, then carries on.
    func answerQuestions(_ answers: [(question: MissingQuestion, answer: String)], remember: Bool, for jobID: Int64) {
        guard runner != nil, let folder = jobs.first(where: { $0.id == jobID })?.folder else { return }
        do { try MissingAnswers.save(answers, in: URL(fileURLWithPath: folder, isDirectory: true)) } catch {
            notice = "Couldn't save your answers: \(error.localizedDescription)"
            return
        }
        if remember {
            for (question, answer) in answers {
                if let index = profile.answers.firstIndex(where: { $0.field.caseInsensitiveCompare(question.question) == .orderedSame }) {
                    profile.answers[index].answer = answer
                } else {
                    profile.answers.append(.init(field: question.question, answer: answer))
                }
            }
            saveProfile()
        }
        run([jobID])
    }

    func stop(_ agentID: UUID) { runner?.stop(agentID) }
    func stopAll() { runner?.stopAll() }
    func resume(_ jobID: Int64) { run([jobID]) }
    func discard(_ jobID: Int64) { runner?.discard(jobID) }
    func continueDespiteUsage() { runner?.continueDespiteUsage() }
    func dismissWarning() { runner?.dismissWarning() }
    func answer(_ item: ApprovalItem, allow: Bool) { runner?.answer(item, allow: allow) }

    /// Only the user's button calls this: nothing else can mark a job as submitted.
    func markSubmitted(_ jobID: Int64) {
        guard let database = runner?.database, var job = database.job(jobID),
              [.ready, .needsUser, .stopped].contains(job.status),
              !agents.contains(where: { $0.jobID == jobID && $0.isActive }) else { return }
        job.status = .submitted
        job.submittedAt = Date()
        job.blocker = nil
        do { try database.update(job) } catch { notice = error.localizedDescription }
        reload()
    }

    // MARK: Job files and browser

    func showTab(_ jobID: Int64) {
        guard runner != nil, let folder = jobs.first(where: { $0.id == jobID })?.folder else { return }
        Task {
            do {
                let cdp = try await BrowserHost.shared.start()
                let result = await GuardCLI.run(["show-tab", "--job-dir", folder], stdin: nil, cdp: cdp)
                if result["ok"] as? Bool != true { tabIsGone(jobID, result["error"] as? String) }
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    /// A closed tab takes its filled form with it, so a "ready" job isn't ready any more.
    private func tabIsGone(_ jobID: Int64, _ error: String?) {
        guard error?.contains("no longer open") ?? true, let database = runner?.database, var job = database.job(jobID) else {
            notice = error
            return
        }
        guard job.status == .ready, job.channel == .form else {
            notice = "That tab was closed. Press Continue and Halo opens the form again."
            return
        }
        job.status = .stopped
        job.blocker = "The tab was closed, so the form needs filling in again. Your answers are saved."
        try? database.update(job)
        reload()
    }

    /// Nil in previews, and when the posting can't be read.
    func description(of job: Job) async -> String? {
        runner == nil ? nil : await PostingText.load(job)
    }

    func packet(for jobID: Int64) -> JobPacket {
        var packet = JobPacket()
        guard let path = jobs.first(where: { $0.id == jobID })?.folder else { return packet }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        func data(_ name: String) -> Data? { try? Data(contentsOf: folder.appendingPathComponent(name)) }
        packet.jobDescription = data("jd.md").flatMap { String(data: $0, encoding: .utf8) }
        packet.answers = data("answers.json").flatMap { try? JSONDecoder().decode([AnswerItem].self, from: $0) } ?? []
        packet.email = data("email.json").flatMap { try? JSONDecoder().decode(EmailDraft.self, from: $0) }
        packet.verdict = data(".halo/verdict.json").flatMap(Self.verdictText)
        packet.resume = WorkflowPaths.resumeFile
        return packet
    }

    private static func verdictText(_ data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let verdict = json["verdict"] as? String else { return nil }
        var lines = [verdict]
        lines += ["reason", "question"].compactMap { json[$0] as? String }
        lines += (json["fixes"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.map { "- \($0)" }
        lines += (json["checklist"] as? [Any] ?? []).map { "- \($0)" }
        if let text = json["checklist"] as? String { lines.append(text) }
        return lines.joined(separator: "\n")
    }

    // MARK: Profile and setup

    func saveProfile() {
        guard runner != nil else { return }
        do { try ProfileGenerator.save(profile) } catch { notice = "Couldn't save your profile: \(error.localizedDescription)" }
    }

    /// Copies the file, which is instant. Filling in the form with Claude is the user's choice.
    func importResume(_ file: URL, fillProfile: Bool) async {
        guard runner != nil else { return }
        do { try ProfileGenerator.importResume(file) } catch {
            notice = "Couldn't import that resume: \(error.localizedDescription)"
            return
        }
        notice = nil
        profileWasFilled = false
        if fillProfile { await fillProfileFromResume() }
    }

    /// Claude fills the profile's empty fields from the imported resume; the user edits from there.
    func fillProfileFromResume() async {
        guard let file = resumeFile, let client, let settings, !isFillingProfile else { return }
        isFillingProfile = true
        defer { isFillingProfile = false }
        let claudePath = settings.claudePathOverride.isEmpty ? nil : settings.claudePathOverride
        do {
            let suggestion = try await ProfileGenerator.suggestProfile(from: file, client: client, model: modelPlan.model(for: .writer),
                                                                       claudePath: claudePath)
            // Merged into the profile as it is now, so typing meanwhile isn't lost.
            profile = ProfileGenerator.fill(profile, from: suggestion)
            saveProfile()
            profileWasFilled = true
        } catch {
            notice = "Couldn't fill in your profile: \(error.localizedDescription)"
        }
    }

    /// Returns "rule: match" for everything the never-mention check would stop.
    func lintTest(_ text: String) async -> [String] {
        guard runner != nil else { return [] }
        let result = await GuardCLI.run(["lint", "--workspace", WorkflowPaths.workspace.path], stdin: text, cdp: nil)
        if result["ok"] as? Bool != true, let error = result["error"] as? String { notice = error }
        return (result["hits"] as? [[String: Any]] ?? []).map { "\($0["rule"] ?? ""): \($0["match"] ?? "")" }
    }

    func setupCheck() async -> SetupCheck {
        guard runner != nil, let settings else {
            return SetupCheck(claude: true, node: true, chrome: true, profile: true, resume: true)
        }
        let node = await GuardCLI.findNode() != nil
        return SetupCheck(
            claude: ClaudeLocator.locate(override: settings.claudePathOverride.isEmpty ? nil : settings.claudePathOverride) != nil,
            node: node,
            chrome: BrowserHost.chromeURL() != nil,
            profile: profile.isUsable,
            resume: resumeFile != nil)
    }

    func openBrowserForSignIn() {
        guard runner != nil else { return }
        Task {
            do { _ = try await BrowserHost.shared.start() } catch { notice = error.localizedDescription }
        }
    }

    // MARK: Preview

    /// Made-up data for screenshots and UI work.
    static func preview() -> WorkflowStore {
        let store = WorkflowStore()
        let now = Date()
        func day(_ ago: Int) -> String { WorkflowDay.string(now.addingTimeInterval(Double(-ago) * 86_400)) }
        let rows: [(String, String, JobStatus, String, String?, String?)] = [
            ("Northwind Robotics", "Product Engineer", .new, "Remote", "$120k-150k", nil),
            ("Lumen Ledger", "Full Stack Developer", .new, "Berlin", nil, nil),
            ("Paper Kite", "Mobile Engineer", .running, "Remote (EU)", "€70k-85k", nil),
            ("Orchard Labs", "Founding Engineer", .running, "London", "£90k + equity", nil),
            ("Tidewater AI", "Backend Engineer", .ready, "Remote", nil, nil),
            ("Cobalt Harbor", "Frontend Engineer", .submitted, "Toronto", "C$130k", nil),
            ("Juniper Freight", "Software Engineer", .needsUser, "Austin", nil, Job.needsApplyLink),
            ("Marrow & Pine", "Backend Engineer", .needsUser, "Remote", nil, "The form asks for details your profile doesn't have."),
            ("Glasshouse Health", "iOS Engineer", .stopped, "Remote", nil, "Stopped."),
            ("Fernway", "Web Developer", .closed, "Dublin", nil, "The posting is closed."),
            ("Brightmoor", "Data Engineer", .skipped, "Onsite", nil, "Needs 8+ years."),
            ("Kestrel Works", "Platform Engineer", .stale, "Remote", nil, "Posted more than 30 days ago."),
            ("Saltmarsh Studio", "Design Engineer", .rejected, "Lisbon", nil, "Requires a visa the profile doesn't have."),
        ]
        store.jobs = rows.enumerated().map { index, row in
            var job = Job(company: row.0, role: row.1, url: "https://example.com/jobs/\(index + 1)", foundOn: day(index / 3))
            job.id = Int64(index + 1)
            job.status = row.2
            job.location = row.3
            job.pay = row.4
            job.blocker = row.5
            job.postedOn = day(row.2 == .stale ? 41 : index + 1)
            job.fitNote = "Small product company, matches the target roles."
            if [.ready, .submitted].contains(row.2) {
                job.finalButton = "Submit application"
                job.preparedOn = day(0)
            }
            if row.2 == .submitted { job.submittedAt = now.addingTimeInterval(-3600) }
            return job
        }
        store.previewQuestions[8] = [
            .init(question: "LinkedIn URL"), .init(question: "What is your expected salary?"),
            .init(question: "What is your notice period?", options: ["90 days", "60 days", "30 days", "Immediate"]),
        ]
        func agent(_ index: Int, _ role: StepRole, _ phase: StepPhase, _ activity: String?,
                   _ tokens: TokenCount, _ age: Double) -> AgentRun {
            let job = store.jobs[index]
            var run = AgentRun(id: UUID(), jobID: job.id, title: "\(job.company): \(job.role)", role: role,
                               model: ModelPlan.auto.model(for: role), phase: phase, activity: activity)
            run.tokens = tokens
            run.startedAt = now.addingTimeInterval(-age)
            run.events = ["open_page: \(job.url)", "read_page", "Write: answers.json"].map { RunEvent(text: $0) }
            if phase == .done { run.endedAt = now.addingTimeInterval(-20) }
            return run
        }
        store.agents = [
            agent(2, .filler, .filling, "fill: Why do you want to join?",
                  TokenCount(input: 8_200, output: 1_900, cached: 41_000), 140),
            agent(3, .verifier, .verifying, "read_form", TokenCount(input: 5_100, output: 700, cached: 22_000), 95),
            agent(4, .verifier, .done, nil, TokenCount(input: 12_400, output: 3_100, cached: 68_000), 420),
        ]
        store.usage = PlanUsage(windows: [
            "five_hour": .init(utilization: 0.46, resetsAt: now.addingTimeInterval(2 * 3600), status: "allowed"),
            "seven_day": .init(utilization: 0.31, resetsAt: now.addingTimeInterval(3 * 86_400), status: "allowed"),
        ])
        store.usageAtStart = 35
        store.warning = UsageWarning(startPercent: 35, currentPercent: 46, activeAgents: 2)
        store.applicationsLeftToday = 6
        store.profile = WorkflowProfile(name: "Sam Example", email: "sam@example.com", facts: "Built a made-up app.")
        return store
    }
}
