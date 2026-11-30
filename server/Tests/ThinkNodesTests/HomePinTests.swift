import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Főoldali rögzítés (projekt elöl, mindenkinek) és az oldaltérkép Projekt beállításai (gombok címke nélkül).

@Test func pinnedProjectsComeFirstOnTheHomePage() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-pin-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    for name in ["alma", "korte", "szilva"] { _ = try store.open(try WorksheetPath([name]), user: admin) }
    // Csak a projekt rögzíthető; almappa nem.
    _ = try store.open(try WorksheetPath(["alma", "al"]), user: admin)
    #expect(throws: Abort.self) {
        try store.manage(try WorksheetPath(["alma", "al"]), operation: DocumentAction(scope: "project", action: "pin"), user: admin, unlocks: [])
    }
    _ = try store.manage(try WorksheetPath(["szilva"]), operation: DocumentAction(scope: "project", action: "pin"), user: admin, unlocks: [])

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: "titkos-jelszo", csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        let home = try await get(browser, "/", headers: ["Cookie": session]).body.string
        let order = ["/szilva\"", "/alma\"", "/korte\""].map { home.range(of: "href=\"" + $0)?.lowerBound }
        #expect(order.allSatisfy { $0 != nil })
        if let pinned = order[0], let first = order[1], let second = order[2] { #expect(pinned < first && first < second) }
        #expect(home.contains("data-pinned=\"true\"") && home.contains("aria-label=\"Rögzítve elöl\""))

        // Oldaltérkép: a gombok mellett nincs címke, a létrehozó és a szerkesztők a Szerkesztők kezelése mellett, a
        // letöltés legalul.
        let map = try await get(browser, "/szilva", headers: ["Cookie": session]).body.string
        #expect(!map.contains("<span class=\"setting-label\">"))
        #expect(map.contains("data-document-action=\"pin\"") && map.contains("Rögzítés feloldása"))
        #expect(map.contains("<span class=\"editor-people\">Létrehozó: <strong>admin</strong>"))
        let download = try #require(map.range(of: "data-package-export")), editors = try #require(map.range(of: "data-editor-manager"))
        #expect(editors.lowerBound < download.lowerBound)

        // Feloldás után a rögzítés megszűnik.
        _ = try store.manage(try WorksheetPath(["szilva"]), operation: DocumentAction(scope: "project", action: "pin"), user: admin, unlocks: [])
        let after = try await get(browser, "/", headers: ["Cookie": session]).body.string
        #expect(!after.contains("data-pinned=\"true\""))
    }
}
