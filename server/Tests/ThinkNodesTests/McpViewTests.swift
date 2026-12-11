import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkMcp
@testable import ThinkNodes

// A lap képe SVG-ként (`view_sheet` `format: "svg"`): a rajz szövegként, a dobozokra vágva, kép nélkül.
// Külön fájlban, egyszerű kifejezésekkel: a nagy McpTests függvényei a fordítót túlterhelik.
@Test func viewSheetReturnsSvgText() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-svg-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let key = try store.createNamed(.project, in: [], name: "Kép", user: admin).parts[0]
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let token = try #require(try access.create(user: "admin", label: "olvasó")).secret
    try access.setEnabled(true)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let created: [String: Any] = try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Fő",
            "nodes": [["id": "a", "text": "Egy"], ["id": "b", "text": "Kettő", "parent": "a"]]])
        let sheetPath: String = try #require(created["path"] as? String)
        let ids: [String: String] = try #require(created["ids"] as? [String: String])
        let first: String = try #require(ids["a"])

        let whole: [String: Any] = try await tool(browser, project: key, token: token, "view_sheet", ["path": sheetPath, "format": "svg"])
        let wholeText: String = whole["svg"] as? String ?? ""
        #expect(wholeText.contains("<svg") && wholeText.contains("Kettő"), "\(whole)")
        let wholeNote: String = whole["note"] as? String ?? ""
        #expect(wholeNote.contains("whole sheet"))

        let zoomed: [String: Any] = try await tool(browser, project: key, token: token, "view_sheet", ["path": sheetPath, "format": "svg", "boxes": [first]])
        let zoomedText: String = zoomed["svg"] as? String ?? ""
        #expect(zoomedText.contains("viewBox=") && zoomedText != wholeText)
        #expect(zoomed["zoomed_to"] as? [String] == [first])
    }
}
