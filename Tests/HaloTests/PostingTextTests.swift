import XCTest
@testable import Halo

final class PostingTextTests: XCTestCase {
    func testPlainKeepsParagraphsAndBullets() {
        XCTAssertEqual(PostingText.plain("<h3>About</h3><p>Build &amp; ship\n things.</p><ul><li><p>React</p></li><li>Node &#8211; <b>daily</b></li></ul><p>Apply</p>"),
                       "About\n\nBuild & ship things.\n• React\n• Node – daily\n\nApply")
        XCTAssertEqual(PostingText.plain("&lt;p&gt;One&lt;/p&gt;&lt;p&gt;Two&lt;/p&gt;"), "One\n\nTwo")
        XCTAssertEqual(PostingText.plain("Line one\nLine two"), "Line one\nLine two")
    }

    func testStructuredDescription() {
        let page = #"<script type="application/ld+json">{"@type":"Organization","description":"No"}</script>"#
            + #"<script type="application/ld+json">{"@graph":[{"@type":"JobPosting","description":"<p>Yes</p>"}]}</script>"#
        XCTAssertEqual(PostingText.structuredDescription(page), "<p>Yes</p>")
        XCTAssertNil(PostingText.structuredDescription("<p>Nothing here</p>"))
    }
}
