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
        // Lábléc a verziószámmal; a szerkesztőben nincs.
        #expect(home.contains("<footer class=\"site-footer\">ThinkNodes \(thinkNodesVersion)</footer>"))
        #expect(thinkNodesVersion.range(of: #"^\d+\.\d+$"#, options: .regularExpression) != nil)
        var editor = try await get(browser, "/edit/szilva", headers: ["Cookie": session])
        if editor.status == .seeOther, let location = editor.headers.first(name: .location) { editor = try await get(browser, location, headers: ["Cookie": session]) }
        #expect(editor.status == .ok && editor.body.string.contains("id=\"editor\"") && !editor.body.string.contains("site-footer"))

        // Oldaltérkép: a gombok mellett nincs címke, a létrehozó és a szerkesztők a Szerkesztők kezelése mellett, a
        // letöltés legalul.
        let map = try await get(browser, "/szilva", headers: ["Cookie": session]).body.string
        #expect(!map.contains("<span class=\"setting-label\">"))
        #expect(map.contains("data-document-action=\"pin\"") && map.contains("Rögzítés feloldása"))
        #expect(map.contains("<span class=\"editor-people\">Létrehozó: <strong>admin</strong>"))
        let download = try #require(map.range(of: "data-package-export")), editors = try #require(map.range(of: "data-editor-manager"))
        #expect(editors.lowerBound < download.lowerBound)

        // A beállító gombok sima űrlapok (JavaScript nélkül is): a feloldás után vissza az oldaltérképre.
        #expect(map.contains("<form method=\"post\" action=\"/api/document-form/szilva\" class=\"setting-form\">"))
        let csrf = try attribute("name=\"csrf\" value=\"", in: map)
        struct Setting: Content { var action: String; var value: String?; var sheet: String?; var csrf: String }
        func set(_ action: String, _ value: String? = nil, sheet: String? = nil) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/api/document-form/szilva", headers: ["Cookie": session]) { request in
                try request.content.encode(Setting(action: action, value: value, sheet: sheet, csrf: csrf), as: .urlEncodedForm)
            }
        }
        let unpinned = try await set("pin", sheet: "szilva")
        #expect(unpinned.status == .seeOther && unpinned.headers.first(name: .location) == "/szilva?sheet=szilva#sitemap-settings")
        let after = try await get(browser, "/", headers: ["Cookie": session]).body.string
        #expect(!after.contains("data-pinned=\"true\""))
        // Jelszó beállítása és feloldása; hibás érték: vissza a hibajelzéssel; ismeretlen művelet: 400.
        let szilva = try WorksheetPath(["szilva"])
        func protected() throws -> Bool { try store.access(szilva, sheet: store.load(szilva, user: admin), user: admin).protectedByPassword }
        #expect(try await set("password", "titkos-projekt").status == .seeOther)
        #expect(try protected())
        #expect(try await set("password", "").status == .seeOther)
        #expect(try !protected())
        #expect(try await set("mode", "bármi").headers.first(name: .location) == "/szilva?settings=error#sitemap-settings")
        #expect(try await get(browser, "/szilva?settings=error", headers: ["Cookie": session]).body.string.contains("A beállítás nem sikerült."))
        #expect(try await set("delete").status == .badRequest)
    }
}

@Test func hiddenProjectsShowForAdminAndCreatorOnly() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-hidden-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    let hash = try Bcrypt.hash(password, cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "owner", role: .editor, passwordHash: hash)
    try store.setUser(name: "member", role: .editor, passwordHash: hash)
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["rejtett"])
    var sheet = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "member"), user: owner, unlocks: [])
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "hide"), user: owner, unlocks: [])
    // Egy lapra tett és egy lapra nem tett fájl a projekt mappájában.
    try Data("a".utf8).write(to: root.appendingPathComponent("rejtett/lapon.txt"))
    try Data("b".utf8).write(to: root.appendingPathComponent("rejtett/magaban.txt"))
    sheet.nodes = [Idea(id: "doc", type: "document", file: CanvasFile(asset: "lapon.txt"), position: Point(x: 0, y: 0))]
    _ = try store.update(project, worksheet: sheet, user: owner)
    #expect(store.linkedFiles(project: "rejtett").contains("rejtett/lapon.txt"))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        func signIn(_ name: String) async throws -> String {
            let loginPage = try await get(browser, "/login")
            let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
            let response = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
                try request.content.encode(Credentials(name: name, password: password, csrf: token), as: .urlEncodedForm)
            }
            return try cookie(response)
        }
        for (name, visible) in [("admin", true), ("owner", true), ("member", false)] {
            let home = try await get(browser, "/", headers: ["Cookie": try await signIn(name)]).body.string
            #expect(home.contains("href=\"/rejtett\"") == visible, "\(name)")
            if visible { #expect(home.contains("aria-label=\"Rejtett\"")) }
        }
        // Oldaltérkép: a fában nincs fájllista; jobb oldalon a lapra nem tett fájl jelölve.
        let map = try await get(browser, "/rejtett", headers: ["Cookie": try await signIn("owner")]).body.string
        #expect(!map.contains("tree-files-label"))
        #expect(map.contains("<li class=\"is-unlinked\"><a class=\"file-name\" href=\"/rejtett/magaban.txt\""))
        #expect(map.contains("<li><a class=\"file-name\" href=\"/rejtett/lapon.txt\""))
    }
}

@Test func badAddressesAndSheetlessFolderFiles() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-bugs-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    // Lap nélküli almappa egy fájllal: a fájl a mappa jogával betölthető (a rá hivatkozó dobozok nem ürülnek ki).
    let bare = root.appendingPathComponent("proj/csak_fajl")
    try FileManager.default.createDirectory(at: bare, withIntermediateDirectories: true)
    try Data("tartalom".utf8).write(to: bare.appendingPathComponent("adat.txt"))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: password, csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        let file = try await get(browser, "/api/attachment/proj/csak_fajl?name=adat.txt", headers: ["Cookie": session])
        #expect(file.status == .ok && file.body.string == "tartalom")
        #expect(try await get(browser, "/api/attachment/proj/nincs_ilyen?name=adat.txt", headers: ["Cookie": session]).status == .notFound)
        // Értelmezhetetlen cím (kódolatlan kapcsos zárójel): 400, nem a főoldal. Ahol a Foundation magától kódolja, ott a lap jön.
        let raw = #"/edit/proj?tnPerf={"renderer":"dom"}"#
        let bad = try await get(browser, raw, headers: ["Cookie": session])
        if URL(string: raw) == nil {
            #expect(bad.status == .badRequest && bad.body.string.contains("Hibás cím"))
        } else {
            #expect(bad.status != .badRequest)
        }
    }
}
