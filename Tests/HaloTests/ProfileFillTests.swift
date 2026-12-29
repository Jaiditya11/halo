import XCTest
@testable import Halo

final class ProfileFillTests: XCTestCase {
    private func suggestion(_ json: String) throws -> ProfileGenerator.Suggestion {
        try JSONDecoder().decode(ProfileGenerator.Suggestion.self, from: Data(json.utf8))
    }

    func testFillsOnlyWhatIsEmpty() throws {
        var profile = WorkflowProfile()
        profile.name = "Sam E."
        profile.phone = " "
        let filled = ProfileGenerator.fill(profile, from: try suggestion("""
        {"name":"Sam Example","phone":"123","facts":"I built a search page.","links":[{"label":"GitHub","url":"github.com/sam"}],
        "work":[{"company":"Acme","title":"Engineer","start":"2023","end":"present","isCurrent":true},{"company":""}]}
        """))
        XCTAssertEqual(filled.name, "Sam E.")
        XCTAssertEqual(filled.phone, "123")
        XCTAssertEqual(filled.links.map(\.url), ["https://github.com/sam"])
        XCTAssertEqual(filled.work.map(\.company), ["Acme"])
        XCTAssertEqual(filled.work.first?.end, "")
        XCTAssertEqual(filled.signOff, "Best,\nSam E.")
        XCTAssertTrue(filled.answers.allSatisfy { $0.answer.isEmpty })
    }

    func testKeepsTheUsersOwnLists() throws {
        var profile = WorkflowProfile()
        profile.work = [.init(company: "Mine")]
        profile.links = [.init(label: "Site", url: "https://mine.example")]
        profile.answers = [.init(field: "Notice", answer: "None")]
        let filled = ProfileGenerator.fill(profile, from: try suggestion("""
        {"work":[{"company":"Other"}],"links":[{"url":"https://other.example"}]}
        """))
        XCTAssertEqual(filled.work, profile.work)
        XCTAssertEqual(filled.links, profile.links)
        XCTAssertEqual(filled.answers, profile.answers)
    }
}
