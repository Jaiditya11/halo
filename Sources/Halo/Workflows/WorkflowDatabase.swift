import Foundation
import SQLite3

/// Calendar days as "YYYY-MM-DD" in the Mac's time zone.
enum WorkflowDay {
    private static func formatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        return f
    }

    static func string(_ date: Date) -> String { formatter().string(from: date) }

    static func date(_ text: String) -> Date? {
        let f = formatter()
        guard text.count == 10, let date = f.date(from: text), f.string(from: date) == text else { return nil }
        return date
    }

    /// Whole days from `text` to `now`; negative for the future, nil for a bad date.
    static func age(of text: String, now: Date) -> Int? {
        guard let posted = date(text), let today = date(string(now)) else { return nil }
        return Calendar(identifier: .gregorian).dateComponents([.day], from: posted, to: today).day
    }
}

enum ReserveError: Error, Equatable, LocalizedError {
    case notFound, notStartable, stale, duplicate, capReached

    var errorDescription: String? {
        switch self {
        case .notFound: return "This job is no longer in the list."
        case .notStartable: return "This job is already finished."
        case .stale: return "Posted more than \(WorkflowLimits.maxAgeDays) days ago."
        case .duplicate: return "You already have an application for this company and role."
        case .capReached: return "Today's limit is used up."
        }
    }
}

struct DatabaseError: Error, LocalizedError {
    let message: String
    var errorDescription: String? { "Workflows database: \(message)" }
}

/// Jobs, applications and runs in SQLite. Caps and duplicates are enforced here, not by any prompt.
final class WorkflowDatabase {
    private var db: OpaquePointer?
    private let exports: URL

    init(path: URL = WorkflowPaths.database, exports: URL? = nil) throws {
        self.exports = exports ?? path.deletingLastPathComponent().appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        guard sqlite3_open(path.path, &db) == SQLITE_OK else { throw failure() }
        sqlite3_busy_timeout(db, 3000)
        for statement in Self.schema { try run(statement) }
    }

    deinit { sqlite3_close(db) }

    private static let schema = [
        """
        CREATE TABLE IF NOT EXISTS jobs (
          id INTEGER PRIMARY KEY AUTOINCREMENT, company TEXT NOT NULL, role TEXT NOT NULL,
          company_key TEXT NOT NULL, role_key TEXT NOT NULL, url TEXT NOT NULL, location TEXT, pay TEXT,
          posted_on TEXT, found_on TEXT NOT NULL, status TEXT NOT NULL, channel TEXT NOT NULL, notes TEXT,
          recipient TEXT, source_url TEXT, folder TEXT, final_button TEXT, blocker TEXT,
          prepared_on TEXT, submitted_at REAL)
        """,
        """
        CREATE TABLE IF NOT EXISTS applications (
          id INTEGER PRIMARY KEY AUTOINCREMENT, job_id INTEGER NOT NULL UNIQUE,
          company_key TEXT NOT NULL, role_key TEXT NOT NULL, channel TEXT NOT NULL,
          reserved_on TEXT NOT NULL, touched INTEGER NOT NULL DEFAULT 0)
        """,
        "CREATE UNIQUE INDEX IF NOT EXISTS applications_key ON applications(company_key, role_key)",
        "CREATE TABLE IF NOT EXISTS runs (id INTEGER PRIMARY KEY AUTOINCREMENT, started_at REAL, ended_at REAL, status TEXT)",
        """
        CREATE TABLE IF NOT EXISTS steps (
          id INTEGER PRIMARY KEY AUTOINCREMENT, run_id INTEGER, job_id INTEGER, role TEXT NOT NULL,
          session_id TEXT, model TEXT NOT NULL, status TEXT NOT NULL, outcome TEXT, fix_round INTEGER NOT NULL DEFAULT 0,
          error TEXT, input_tokens INTEGER DEFAULT 0, output_tokens INTEGER DEFAULT 0, cached_tokens INTEGER DEFAULT 0)
        """,
        "CREATE TABLE IF NOT EXISTS events (id INTEGER PRIMARY KEY AUTOINCREMENT, step_id INTEGER, time REAL, summary TEXT)",
    ]

    // MARK: Keys

    private static let companySuffixes: Set<String> = [
        "inc", "incorporated", "llc", "llp", "ltd", "limited", "pvt", "private", "corp", "corporation", "gmbh", "plc",
    ]

    private static func split(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "+" && $0 != "#" }.map(String.init)
    }

    /// "Acme Pvt Ltd (YC S25)" and "acme, Inc." are the same company.
    static func companyKey(_ name: String) -> String {
        var words = split(name.replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression))
        while words.count > 1, let last = words.last, companySuffixes.contains(last) { words.removeLast() }
        return words.joined(separator: " ")
    }

    static func roleKey(_ role: String) -> String { split(role).joined(separator: " ") }

    // MARK: Jobs

    func jobs() -> [Job] {
        rows("SELECT * FROM jobs ORDER BY COALESCE(posted_on, found_on) DESC, id DESC").compactMap(Self.job)
    }

    func job(_ id: Int64) -> Job? {
        rows("SELECT * FROM jobs WHERE id = ?", [id]).first.flatMap(Self.job)
    }

    /// An existing job with the same link, or the same company and role.
    func duplicate(of job: Job) -> Job? {
        rows("SELECT * FROM jobs WHERE url = ? OR (company_key = ? AND role_key = ?) LIMIT 1",
             [job.url, Self.companyKey(job.company), Self.roleKey(job.role)]).first.flatMap(Self.job)
    }

    @discardableResult
    func insert(_ job: Job) throws -> Int64 {
        try run("""
            INSERT INTO jobs (company, role, company_key, role_key, url, location, pay, posted_on, found_on, status,
              channel, notes, recipient, source_url, folder, final_button, blocker, prepared_on, submitted_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            """, Self.values(job))
        let id = sqlite3_last_insert_rowid(db)
        export()
        return id
    }

    func update(_ job: Job) throws {
        try run("""
            UPDATE jobs SET company=?, role=?, company_key=?, role_key=?, url=?, location=?, pay=?, posted_on=?,
              found_on=?, status=?, channel=?, notes=?, recipient=?, source_url=?, folder=?, final_button=?,
              blocker=?, prepared_on=?, submitted_at=? WHERE id=?
            """, Self.values(job) + [job.id])
        export()
    }

    /// New jobs past the freshness limit are hidden as stale.
    func markStaleJobs(now: Date = Date()) {
        for var job in jobs() where job.status == .new {
            guard let posted = job.postedOn, let age = WorkflowDay.age(of: posted, now: now),
                  age > WorkflowLimits.maxAgeDays else { continue }
            job.status = .stale
            try? update(job)
        }
    }

    private static func values(_ j: Job) -> [Any?] {
        [j.company, j.role, companyKey(j.company), roleKey(j.role), j.url, j.location, j.pay, j.postedOn, j.foundOn,
         j.status.rawValue, j.channel.rawValue, j.fitNote, j.recipient, j.recipientSourceURL, j.folder,
         j.finalButton, j.blocker, j.preparedOn, j.submittedAt?.timeIntervalSince1970]
    }

    private static func job(_ row: [String: Any]) -> Job? {
        guard let id = row["id"] as? Int64, let company = row["company"] as? String,
              let role = row["role"] as? String, let url = row["url"] as? String,
              let found = row["found_on"] as? String else { return nil }
        var job = Job(company: company, role: role, url: url, foundOn: found)
        job.id = id
        job.location = row["location"] as? String
        job.pay = row["pay"] as? String
        job.postedOn = row["posted_on"] as? String
        job.status = (row["status"] as? String).flatMap(JobStatus.init) ?? .new
        job.channel = (row["channel"] as? String).flatMap(JobChannel.init) ?? .form
        job.fitNote = row["notes"] as? String
        job.recipient = row["recipient"] as? String
        job.recipientSourceURL = row["source_url"] as? String
        job.folder = row["folder"] as? String
        job.finalButton = row["final_button"] as? String
        job.blocker = row["blocker"] as? String
        job.preparedOn = row["prepared_on"] as? String
        job.submittedAt = (row["submitted_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
        return job
    }

    // MARK: Caps

    /// Checks freshness, duplicates and today's cap, and takes the slot, in one transaction.
    /// A job that already holds a slot (resume) keeps it.
    func reserve(jobID: Int64, now: Date = Date()) throws {
        try run("BEGIN IMMEDIATE")
        do {
            guard let job = self.job(jobID) else { throw ReserveError.notFound }
            if [.submitted, .closed, .skipped, .rejected].contains(job.status) { throw ReserveError.notStartable }
            if let posted = job.postedOn {
                guard let age = WorkflowDay.age(of: posted, now: now), age <= WorkflowLimits.maxAgeDays else {
                    throw ReserveError.stale
                }
            }
            if rows("SELECT id FROM applications WHERE job_id = ?", [jobID]).isEmpty {
                let company = Self.companyKey(job.company), role = Self.roleKey(job.role)
                if !rows("SELECT id FROM applications WHERE company_key = ? AND role_key = ?", [company, role]).isEmpty {
                    throw ReserveError.duplicate
                }
                if left(job.channel, now: now) == 0 { throw ReserveError.capReached }
                try run("INSERT INTO applications (job_id, company_key, role_key, channel, reserved_on) VALUES (?,?,?,?,?)",
                        [jobID, company, role, job.channel.rawValue, WorkflowDay.string(now)])
            }
            try run("COMMIT")
        } catch {
            _ = try? run("ROLLBACK")
            throw error
        }
    }

    /// Applications (form) or emails still allowed today.
    func left(_ channel: JobChannel, now: Date = Date()) -> Int {
        let used = rows("SELECT COUNT(*) AS n FROM applications WHERE channel = ? AND reserved_on = ?",
                        [channel.rawValue, WorkflowDay.string(now)]).first?["n"] as? Int64 ?? 0
        let cap = channel == .email ? WorkflowLimits.emailsPerDay : WorkflowLimits.applicationsPerDay
        return max(cap - Int(used), 0)
    }

    /// Gives a job added by link its real company and role. Throws `duplicate` if that pair is taken.
    func rename(jobID: Int64, company: String, role: String) throws {
        let keys = [Self.companyKey(company), Self.roleKey(role)]
        guard rows("SELECT id FROM applications WHERE company_key = ? AND role_key = ? AND job_id != ?",
                   keys + [jobID]).isEmpty else { throw ReserveError.duplicate }
        try run("UPDATE applications SET company_key = ?, role_key = ? WHERE job_id = ?", keys + [jobID])
        guard var job = job(jobID) else { return }
        job.company = company
        job.role = role
        try update(job)
    }

    /// The form was touched, or an email draft made: the slot is now spent.
    func markTouched(jobID: Int64) {
        _ = try? run("UPDATE applications SET touched = 1 WHERE job_id = ?", [jobID])
    }

    func releaseIfUntouched(jobID: Int64) {
        _ = try? run("DELETE FROM applications WHERE job_id = ? AND touched = 0", [jobID])
    }

    // MARK: Runs and steps

    func startRun() -> Int64 {
        _ = try? run("INSERT INTO runs (started_at, status) VALUES (?, 'running')", [Date().timeIntervalSince1970])
        return sqlite3_last_insert_rowid(db)
    }

    func endRun(_ id: Int64) {
        _ = try? run("UPDATE runs SET ended_at = ?, status = 'done' WHERE id = ?", [Date().timeIntervalSince1970, id])
    }

    func startStep(runID: Int64, jobID: Int64?, role: StepRole, model: String, sessionID: String?, fixRound: Int) -> Int64 {
        _ = try? run("INSERT INTO steps (run_id, job_id, role, model, session_id, status, fix_round) VALUES (?,?,?,?,?,'running',?)",
                 [runID, jobID, role.rawValue, model, sessionID, fixRound])
        return sqlite3_last_insert_rowid(db)
    }

    func saveSession(step: Int64, _ sessionID: String) {
        _ = try? run("UPDATE steps SET session_id = ? WHERE id = ?", [sessionID, step])
    }

    func saveTokens(step: Int64, _ t: TokenCount) {
        _ = try? run("UPDATE steps SET input_tokens = ?, output_tokens = ?, cached_tokens = ? WHERE id = ?",
                 [t.input, t.output, t.cached, step])
    }

    func endStep(_ id: Int64, status: StepPhase, error: String? = nil) {
        _ = try? run("UPDATE steps SET status = ?, error = ? WHERE id = ?", [status.rawValue, error, id])
    }

    func saveOutcome(step: Int64, _ outcome: String) {
        _ = try? run("UPDATE steps SET outcome = ? WHERE id = ?", [outcome, step])
    }

    /// The latest step of one kind for a job: its session (with the model it began with) and what it reported.
    func lastStep(jobID: Int64, role: StepRole) -> (session: String?, model: String, outcome: String?)? {
        guard let row = rows("SELECT session_id, model, outcome FROM steps WHERE job_id = ? AND role = ? ORDER BY id DESC LIMIT 1",
                             [jobID, role.rawValue]).first, let model = row["model"] as? String else { return nil }
        return (row["session_id"] as? String, model, row["outcome"] as? String)
    }

    /// Forgets sessions Claude Code can no longer find, so the next try starts fresh.
    func clearSessions(jobID: Int64) {
        _ = try? run("UPDATE steps SET session_id = NULL WHERE job_id = ?", [jobID])
    }

    func addEvent(step: Int64, _ summary: String) {
        _ = try? run("INSERT INTO events (step_id, time, summary) VALUES (?,?,?)",
                 [step, Date().timeIntervalSince1970, summary])
    }

    /// Call at launch: anything still "running" was cut off by a crash or quit.
    func recoverInterrupted() {
        _ = try? run("UPDATE steps SET status = 'interrupted' WHERE status = 'running'")
        _ = try? run("UPDATE runs SET status = 'interrupted' WHERE status = 'running'")
        for var job in jobs() where job.status == .running {
            job.status = .stopped
            job.blocker = "Interrupted when Halo quit."
            try? update(job)
        }
    }

    // MARK: Export

    func export() {
        let all = jobs()
        func cell(_ text: String?) -> String {
            (text ?? "").replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "|", with: "\\|")
                .components(separatedBy: .newlines).joined(separator: " ")
        }
        func table(_ header: [String], _ rows: [[String?]]) -> String {
            let lines = [header, header.map { _ in "---" }] + rows.map { $0.map(cell) }
            return lines.map { "| " + $0.joined(separator: " | ") + " |" }.joined(separator: "\n") + "\n"
        }
        let queue = table(["Company", "Role", "Status", "Channel", "Posted", "Link", "Notes"],
                          all.map { [$0.company, $0.role, $0.status.rawValue, $0.channel.rawValue, $0.postedOn, $0.url,
                                     $0.blocker ?? $0.fitNote] })
        let log = table(["Prepared", "Company", "Role", "Channel", "Status", "Submitted"],
                        all.filter { $0.preparedOn != nil }.map {
                            [$0.preparedOn, $0.company, $0.role, $0.channel.rawValue, $0.status.rawValue,
                             $0.submittedAt.map(WorkflowDay.string)]
                        })
        try? FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
        try? queue.write(to: exports.appendingPathComponent("job-queue.md"), atomically: true, encoding: .utf8)
        try? log.write(to: exports.appendingPathComponent("log.md"), atomically: true, encoding: .utf8)
    }

    // MARK: SQLite

    private func failure() -> DatabaseError { DatabaseError(message: String(cString: sqlite3_errmsg(db))) }

    /// Runs one statement with bound values and returns its rows (NULL columns are left out).
    @discardableResult
    private func run(_ sql: String, _ values: [Any?] = []) throws -> [[String: Any]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let i = Int32(offset + 1)
            switch value {
            case let v as String: sqlite3_bind_text(statement, i, v, -1, transient)
            case let v as Int64: sqlite3_bind_int64(statement, i, v)
            case let v as Int: sqlite3_bind_int64(statement, i, Int64(v))
            case let v as Double: sqlite3_bind_double(statement, i, v)
            default: sqlite3_bind_null(statement, i)
            }
        }
        var result: [[String: Any]] = []
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return result }
            guard code == SQLITE_ROW else { throw failure() }
            var row: [String: Any] = [:]
            for i in 0..<sqlite3_column_count(statement) {
                let name = String(cString: sqlite3_column_name(statement, i))
                switch sqlite3_column_type(statement, i) {
                case SQLITE_INTEGER: row[name] = sqlite3_column_int64(statement, i)
                case SQLITE_FLOAT: row[name] = sqlite3_column_double(statement, i)
                case SQLITE_TEXT: row[name] = String(cString: sqlite3_column_text(statement, i))
                default: break
                }
            }
            result.append(row)
        }
    }

    private func rows(_ sql: String, _ values: [Any?] = []) -> [[String: Any]] {
        (try? run(sql, values)) ?? []
    }
}
