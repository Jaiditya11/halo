import XCTest
@testable import Halo

final class MissingAnswersTests: XCTestCase {
    func testOnlyUnansweredRequiredQuestionsAreAsked() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func put(_ name: String, _ text: String) throws { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
        XCTAssertEqual(MissingAnswers.load(folder), [])
        try put("questions.json", """
        [{"question":"Resume/CV","required":true,"type":"file"},{"question":"Email ✱","required":true,"type":"text"},
         {"question":"Expected CTC?","required":true,"type":"text","limit":50},{"question":"GitHub","required":false},
         {"question":"Notice period","required":true,"type":"select","options":["30 Days","15 Days"]},
         {"question":"I agree to the privacy policy","required":true,"type":"checkbox"},{"question":"Date of birth","required":true}]
        """)
        try put("answers.json", #"[{"question":"email","answer":"sam@example.com"},{"question":"Notice period","answer":""}]"#)
        let missing = MissingAnswers.load(folder)
        XCTAssertEqual(missing, [.init(question: "Expected CTC?", limit: 50), .init(question: "Notice period", options: ["30 Days", "15 Days"])])

        try MissingAnswers.save([(missing[0], "20"), (missing[1], "30 Days")], in: folder)
        XCTAssertEqual(MissingAnswers.load(folder), [])
        let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("answers.json"))) as? [[String: Any]]
        XCTAssertEqual(saved?.count, 3)
        XCTAssertEqual(saved?.last?["by"] as? String, "user")

        // Found by the filler: asked even though the checker thought it optional, or never saw it.
        try MissingAnswers.note(["GitHub", "Visa status", "Email"], in: folder)
        XCTAssertEqual(MissingAnswers.load(folder).map(\.question), ["GitHub", "Visa status"])
    }
}
