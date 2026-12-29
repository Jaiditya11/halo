import XCTest
@testable import Halo

final class WorkflowDatabaseTests: XCTestCase {
    private var folder: URL!
    private var database: WorkflowDatabase!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        database = try WorkflowDatabase(path: folder.appendingPathComponent("test.sqlite"))
    }

    override func tearDown() {
        database = nil
        try? FileManager.default.removeItem(at: folder)
    }

    private func add(_ company: String, _ role: String = "Engineer", postedDaysAgo: Int = 1) throws -> Int64 {
        var job = Job(company: company, role: role, url: "https://example.com/\(UUID().uuidString)",
                      foundOn: WorkflowDay.string(Date()))
        job.postedOn = WorkflowDay.string(Date().addingTimeInterval(Double(-postedDaysAgo) * 86_400))
        return try database.insert(job)
    }

    private func assertRefused(_ id: Int64, _ expected: ReserveError) {
        XCTAssertThrowsError(try database.reserve(jobID: id)) { XCTAssertEqual($0 as? ReserveError, expected) }
    }

    func testCompanyKeyDropsSuffixes() {
        for name in ["Acme", "Acme, Inc.", "ACME Pvt Ltd", "Acme (YC S25)"] {
            XCTAssertEqual(WorkflowDatabase.companyKey(name), "acme", name)
        }
    }

    func testSameCompanyAndRoleIsADuplicate() throws {
        try database.reserve(jobID: add("Acme"))
        assertRefused(try add("Acme Inc"), .duplicate)
    }

    func testDailyCapAndRelease() throws {
        var ids: [Int64] = []
        for index in 0..<WorkflowLimits.applicationsPerDay { ids.append(try add("Company \(index)")) }
        try ids.forEach { try database.reserve(jobID: $0) }
        let extra = try add("One more")
        assertRefused(extra, .capReached)

        try database.reserve(jobID: ids[0]) // a resume keeps its slot
        database.markTouched(jobID: ids[1])
        database.releaseIfUntouched(jobID: ids[1])
        XCTAssertEqual(database.left(.form), 0)
        database.releaseIfUntouched(jobID: ids[0])
        try database.reserve(jobID: extra)
    }

    func testOldPostingsAreRefused() throws {
        assertRefused(try add("Old", postedDaysAgo: WorkflowLimits.maxAgeDays + 1), .stale)
        try database.reserve(jobID: add("Fresh", postedDaysAgo: WorkflowLimits.maxAgeDays))
    }

    func testExportEscapesPipes() throws {
        _ = try add("Pipe | Co")
        let text = try String(contentsOf: folder.appendingPathComponent("exports/job-queue.md"), encoding: .utf8)
        XCTAssertTrue(text.contains("Pipe \\| Co"))
    }

    func testRunningJobsBecomeStoppedAtLaunch() throws {
        let id = try add("Acme")
        var job = try XCTUnwrap(database.job(id))
        job.status = .running
        try database.update(job)
        database.recoverInterrupted()
        XCTAssertEqual(database.job(id)?.status, .stopped)
    }
}
