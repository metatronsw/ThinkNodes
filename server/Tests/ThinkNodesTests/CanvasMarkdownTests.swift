import Foundation
import Testing
@testable import ThinkCore
@testable import ThinkNodes

/// A doboz szövegének blokkjai (CanvasMarkdown.swift canvasMarkdown, cmark-gfm) egyezzenek a közös tesztkészlettel. A szerkesztő
/// ugyanezeket a blokkokat kapja a szervertől (POST /api/text/canvas); a böngészőben nincs külön markdown-elemző.
/// Újraírás (ha a kimenet szándékosan változott): `THINKNODES_WRITE_FIXTURES=1 swift test --filter canvasMarkdownMatchesSharedFixtures`.
@Test func canvasMarkdownMatchesSharedFixtures() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/canvas-markdown.json")
    let cases = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [[String: Any]])
    #expect(cases.count >= 50)
    var written: [[String: Any]] = []
    for item in cases {
        let source = try #require(item["source"] as? String)
        let expected = try #require(item["blocks"] as? NSArray)
        let actual = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(canvasMarkdown(source))) as? NSArray)
        written.append(["source": source, "blocks": actual])
        if ProcessInfo.processInfo.environment["THINKNODES_WRITE_FIXTURES"] == nil {
            #expect(actual == expected, "Eltérés: \(source.prefix(60))")
        }
    }
    if ProcessInfo.processInfo.environment["THINKNODES_WRITE_FIXTURES"] != nil {
        try JSONSerialization.data(withJSONObject: written, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: fixture)
    }
}
