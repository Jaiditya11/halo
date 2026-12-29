import XCTest
@testable import Halo

final class RunPolicyTests: XCTestCase {
    private var base: URL!
    private var workspace: URL { base.appendingPathComponent("workspace") }
    private var jobDir: URL { workspace.appendingPathComponent("applications/job") }

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: jobDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: workspace.appendingPathComponent("out"), withDestinationURL: base)
        try fm.createSymbolicLink(at: jobDir.appendingPathComponent("answers.json"),
                                  withDestinationURL: base.appendingPathComponent("secret"))
    }

    override func tearDown() { try? FileManager.default.removeItem(at: base) }

    private func decide(_ role: StepRole, _ tool: String, _ input: [String: Any]) -> PolicyDecision {
        RunPolicy.decide(role: role, tool: tool, input: input, jobDir: jobDir, workspace: workspace)
    }

    private func allowed(_ role: StepRole, _ tool: String, _ input: [String: Any]) -> Bool {
        decide(role, tool, input) == .allow
    }

    func testReadsStayInTheWorkspace() {
        XCTAssertTrue(allowed(.writer, "Read", ["file_path": workspace.path + "/apply-kit.md"]))
        XCTAssertTrue(allowed(.writer, "Read", ["file_path": "apply-kit.md"]))
        for path in ["/etc/hosts", "../halo.sqlite", "~/.ssh/id_rsa", "out/halo.sqlite", "out/../x",
                     "applications/../../halo.sqlite", workspace.path + "-other/file"] {
            XCTAssertFalse(allowed(.writer, "Read", ["file_path": path]), path)
        }
    }

    func testWritesAreNamedFilesOfThatRole() {
        XCTAssertTrue(allowed(.checker, "Write", ["file_path": jobDir.path + "/jd.md"]))
        XCTAssertTrue(allowed(.writer, "Write", ["file_path": jobDir.path + "/email.json"]))
        XCTAssertFalse(allowed(.writer, "Write", ["file_path": jobDir.path + "/jd.md"]))
        XCTAssertFalse(allowed(.writer, "Write", ["file_path": jobDir.path + "/answers.json"]), "a symlink out")
        XCTAssertFalse(allowed(.writer, "Write", ["file_path": jobDir.path + "/.halo/outcome.json"]))
        XCTAssertFalse(allowed(.writer, "Write", ["file_path": workspace.path + "/email.json"]))
        XCTAssertFalse(allowed(.filler, "Write", ["file_path": jobDir.path + "/packet.md"]))
    }

    func testWebFetch() {
        XCTAssertTrue(allowed(.scan, "WebFetch", ["url": "https://example.com/careers"]))
        for url in ["file:///etc/hosts", "http://localhost:9222", "http://127.0.0.1", "http://127.1", "http://2130706433",
                    "http://[::1]/", "http://192.168.1.1", "http://169.254.169.254", "https://www.linkedin.com/in/x",
                    "https://mail.google.com", "https://hunter.io/search"] {
            XCTAssertFalse(allowed(.scan, "WebFetch", ["url": url]), url)
        }
    }

    func testToolsPerRole() {
        XCTAssertTrue(allowed(.filler, "mcp__halo__fill", [:]))
        XCTAssertFalse(allowed(.verifier, "mcp__halo__fill", [:]))
        XCTAssertFalse(allowed(.writer, "mcp__halo__open_page", [:]))
        XCTAssertFalse(allowed(.filler, "Bash", ["command": "ls"]))
        XCTAssertEqual(decide(.filler, "mcp__halo__click_with_approval", [:]), .askUser)
    }
}

final class ApplyLinkTests: XCTestCase {
    func testJobBoardsClosedToAgentsNeedAnApplyLink() {
        XCTAssertTrue(Job.isClosedToAgents("https://himalayas.app/companies/a/jobs/b?utm_source=api"))
        XCTAssertFalse(Job.isClosedToAgents("https://nothimalayas.app/jobs"))
        var job = Job(company: "A", role: "B", url: "https://himalayas.app/x", foundOn: "2026-12-29")
        job.status = .needsUser
        XCTAssertFalse(job.needsApplyLink, "not searched for yet: Continue does that")
        job.blocker = Job.needsApplyLink
        XCTAssertTrue(job.needsApplyLink)
    }
}
