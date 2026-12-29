import XCTest
@testable import Halo

final class UsageTrackerTests: XCTestCase {
    private var tracker = UsageTracker()
    private let reset = Date(timeIntervalSince1970: 1_000_000)

    private func read(_ percent: Int, resetsAt: Date? = nil) -> UsageWarning? {
        let window = PlanUsage.Window(utilization: Double(percent) / 100, resetsAt: resetsAt ?? reset, status: nil)
        return tracker.update(PlanUsage(windows: ["five_hour": window]), activeAgents: 2)
    }

    func testWarnsAtEachStep() {
        XCTAssertNil(read(20))
        XCTAssertNil(read(24))
        XCTAssertEqual(read(25)?.currentPercent, 25)
        XCTAssertNil(read(29))
        XCTAssertEqual(read(30)?.startPercent, 20)
    }

    func testOneWarningForAJump() {
        XCTAssertNil(read(10))
        XCTAssertEqual(read(27)?.currentPercent, 27)
        XCTAssertNil(read(29))
        XCTAssertNotNil(read(30))
    }

    func testIgnoresAnOlderReadingFromAnotherAgent() {
        XCTAssertNil(read(20))
        XCTAssertNil(read(24))
        XCTAssertNil(read(23))
        XCTAssertEqual(read(25)?.startPercent, 20)
    }

    func testRestartsAfterAReset() {
        XCTAssertNil(read(60))
        XCTAssertNil(read(3, resetsAt: reset.addingTimeInterval(18_000)))
        XCTAssertEqual(read(8, resetsAt: reset.addingTimeInterval(18_000))?.startPercent, 3)
    }
}
