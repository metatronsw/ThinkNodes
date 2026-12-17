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
        let order = ["/szilva/?map\"", "/alma/?map\"", "/korte/?map\""].map { home.range(of: "href=\"" + $0)?.lowerBound }
        #expect(order.allSatisfy { $0 != nil })
        if let pinned = order[0], let first = order[1], let second = order[2] { #expect(pinned < first && first < second) }
        #expect(home.contains("data-pinned=\"true\"") && home.contains("aria-label=\"Rögzítve elöl\""))
        // Lábléc a verziószámmal; a szerkesztőben nincs.
        #expect(home.contains("<footer class=\"site-footer\">ThinkNodes \(thinkNodesVersion)</footer>"))
        #expect(thinkNodesVersion.range(of: #"^\d+\.\d+$"#, options: .regularExpression) != nil)
        let editor = try await get(browser, "/szilva/", headers: ["Cookie": session])
        #expect(editor.status == .ok && editor.body.string.contains("id=\"editor\"") && !editor.body.string.contains("site-footer"))

        // Oldaltérkép: a gombok mellett nincs címke, a létrehozó és a szerkesztők a Szerkesztők kezelése mellett, a
        // letöltés legalul.
        let map = try await get(browser, "/szilva/?map", headers: ["Cookie": session]).body.string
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
        #expect(unpinned.status == .seeOther && unpinned.headers.first(name: .location) == "/szilva/?map&page=szilva&tab=set")
        let after = try await get(browser, "/", headers: ["Cookie": session]).body.string
        #expect(!after.contains("data-pinned=\"true\""))
        // Jelszó beállítása és feloldása; hibás érték: vissza a hibajelzéssel; ismeretlen művelet: 400.
        let szilva = try WorksheetPath(["szilva"])
        func protected() throws -> Bool { try store.access(szilva, sheet: store.load(szilva, user: admin), user: admin).protectedByPassword }
        #expect(try await set("password", "titkos-projekt").status == .seeOther)
        #expect(try protected())
        #expect(try await set("password", "").status == .seeOther)
        #expect(try !protected())
        #expect(try await set("mode", "bármi").headers.first(name: .location) == "/szilva/?map&tab=set&err=set")
        // A beállítások ablaka nyitva jön, a hibajelzéssel.
        let failed = try await get(browser, "/szilva/?map&tab=set&err=set", headers: ["Cookie": session]).body.string
        #expect(failed.contains("A beállítás nem sikerült.") && failed.contains("id=\"project-settings\" aria-labelledby=\"project-settings-title\" open>"))
        #expect(failed.contains("<dt>Munkalap</dt>") && failed.contains("<dt>Utoljára szerkesztve</dt>"))
        #expect(try await set("bármi").status == .badRequest)
        // Projekt törlése a beállításokból: lomtárba kerül, a válasz a főoldalra visz.
        let deleted = try await set("delete")
        #expect(deleted.status == .seeOther && deleted.headers.first(name: .location) == "/")
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("szilva").path))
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
    // Főoldali rögzítés: a tag nem, a létrehozó igen.
    let member = try #require(try store.user(named: "member"))
    #expect(throws: Abort.self) {
        try store.manage(project, operation: DocumentAction(scope: "project", action: "pin"), user: member, unlocks: [])
    }
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "pin"), user: owner, unlocks: [])
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "pin"), user: owner, unlocks: [])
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
            #expect(home.contains("href=\"/rejtett/?map\"") == visible, "\(name)")
            if visible { #expect(home.contains("aria-label=\"Rejtett\"")) }
        }
        // Oldaltérkép: a fában nincs fájllista; jobb oldalon a lapra nem tett fájl jelölve.
        let map = try await get(browser, "/rejtett/?map", headers: ["Cookie": try await signIn("owner")]).body.string
        #expect(!map.contains("tree-files-label"))
        // A tag oldaltérképén nincs rögzítő gomb, csak az állapot.
        let memberMap = try await get(browser, "/rejtett/?map", headers: ["Cookie": try await signIn("member")]).body.string
        #expect(!memberMap.contains("data-document-action=\"pin\"") && memberMap.contains("<span class=\"setting-label\">Rögzítés</span>"))
        // A sor elején a kezelés („⋯”), utána a név: a sor jelölése a saját `<li>`-jén.
        func row(_ name: String) -> Substring? {
            guard let link = map.range(of: "<a class=\"file-name\" href=\"/rejtett/\(name)\""),
                  let start = map[..<link.lowerBound].range(of: "<li", options: .backwards) else { return nil }
            return map[start.lowerBound..<link.lowerBound]
        }
        #expect(row("magaban.txt")?.hasPrefix("<li class=\"is-unlinked\"><details class=\"file-actions\"") == true)
        #expect(row("lapon.txt")?.hasPrefix("<li><details class=\"file-actions\"") == true)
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
        // Részletkérés: a fájl eleje 206-tal jön, az üres fájl 200-zal (nem hibával).
        try Data().write(to: bare.appendingPathComponent("ures.txt"))
        let part = try await get(browser, "/api/attachment/proj/csak_fajl?name=adat.txt", headers: ["Cookie": session, "Range": "bytes=0-3"])
        #expect(part.status == .partialContent && part.body.string == "tart")
        let short = try await get(browser, "/api/attachment/proj/csak_fajl?name=adat.txt", headers: ["Cookie": session, "Range": "bytes=0-65535"])
        #expect(short.status == .partialContent && short.body.string == "tartalom", "a fájlnál hosszabb kért rész a fájl végéig tart")
        let empty = try await get(browser, "/api/attachment/proj/csak_fajl?name=ures.txt", headers: ["Cookie": session, "Range": "bytes=0-65535"])
        #expect(empty.status == .ok && empty.body.readableBytes == 0)
        #expect(try await get(browser, "/api/attachment/proj/nincs_ilyen?name=adat.txt", headers: ["Cookie": session]).status == .notFound)
        // Értelmezhetetlen cím (kódolatlan kapcsos zárójel): 400, nem a főoldal. Ahol a Foundation magától kódolja, ott a lap jön.
        let raw = #"/proj/?tnPerf={"renderer":"dom"}"#
        let bad = try await get(browser, raw, headers: ["Cookie": session])
        if URL(string: raw) == nil {
            #expect(bad.status == .badRequest && bad.body.string.contains("Hibás cím"))
        } else {
            #expect(bad.status != .badRequest)
        }
    }
}

@Test func editorHeaderBackAndUpButtons() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-navs-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: admin)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: password, csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        func editor(_ path: String, referer: String?) async throws -> String {
            var headers: HTTPHeaders = ["Cookie": session, "Host": "localhost:8080"]
            if let referer { headers.add(name: .referer, value: "http://localhost:8080" + referer) }
            return try await get(browser, "/" + path + "/", headers: headers).body.string
        }
        // A projekt (legfelső) mappájában nincs Fel; az almappában a szülőmappába visz.
        #expect(!(try await editor("proj", referer: nil)).contains("data-nav-up"))
        #expect(try await editor("proj/al", referer: nil).contains("data-nav-up aria-label=\"Fel\" title=\"Fel: a szülőmappa\" href=\"/proj/\""))
        // A szerkesztő fejlécében nincs Vissza gomb, bárhonnan nyitották.
        #expect(!(try await editor("proj/al", referer: nil)).contains("nav-back"))
        #expect(!(try await editor("proj/al", referer: "/proj/")).contains("nav-back"))
        // Fejléc balról jobbra: Admin, a felhasználó gombja (jelvénnyel), a Kijelentkezés felirattal a jobb szélen.
        let home = try await get(browser, "/", headers: ["Cookie": session]).body.string
        let user = try #require(home.range(of: "account-link")), logout = try #require(home.range(of: "<span>Kijelentkezés</span>")),
            adminLink = try #require(home.range(of: "admin-link")), mode = try #require(home.range(of: "data-site-mode-picker"))
        #expect(mode.lowerBound < adminLink.lowerBound && adminLink.lowerBound < user.lowerBound && user.lowerBound < logout.lowerBound)
        #expect(home.contains("data-log-total hidden"))
    }
}

@Test func sitemapChatSectionWorksWithPlainForms() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sitechat-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        // Belépés nélkül nincs csevegés-szekció.
        #expect(!(try await get(browser, "/proj/?map").body.string.contains("data-sitemap-chat")))
        let loginPage = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: password, csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        let map = try await get(browser, "/proj/?map", headers: ["Cookie": session]).body.string
        #expect(map.contains("data-sitemap-chat") && map.contains("Még nincs üzenet a projektben."))
        // A csevegés fölött a Szerkesztők: a felirat gomb (a Szerkesztők kezelése), a saját név nem látszik (rajta kívül
        // senki sincs); a Küldés gomb nem kiemelt.
        #expect(map.contains("data-sitemap-users") && map.contains("Rajtad kívül nincs szerkesztő, és most senki sincs a projektben."))
        #expect(map.contains("href=\"/proj/?map&amp;tab=set&amp;team\" data-open-editors>"))
        // A Log fejléce a Tickets gomb, a csevegésé a Chat gomb (a teljes oldalra, Vissza ide).
        #expect(map.contains("Tickets</a>") && map.contains("href=\"/proj/?chat&amp;from=%2Fproj%2F%3Fmap\""))
        #expect(map.contains("<button class=\"button\" type=\"submit\">") && !map.contains("viewer-heading"))
        // Balra a projekt gombjai (beállítások, Files, Lomtár), alattuk a lapkártyák; jobbra a csevegés és a Log.
        let side = try #require(map.range(of: "class=\"sitemap-side\"")), tree = try #require(map.range(of: "data-sitemap-tree")),
            chatSection = try #require(map.range(of: "data-sitemap-chat"))
        let settings = try #require(map.range(of: "data-sitemap-settings")), log = try #require(map.range(of: "data-sitemap-log"))
        #expect(side.lowerBound < settings.lowerBound && settings.lowerBound < tree.lowerBound && tree.lowerBound < chatSection.lowerBound && chatSection.lowerBound < log.lowerBound)
        let csrf = try attribute("name=\"csrf\" value=\"", in: map)
        struct Message: Content { var text: String; var sheet: String?; var csrf: String }
        let sent = try await browser.sendRequest(.POST, "/api/chat-form/proj", headers: ["Cookie": session]) { request in
            try request.content.encode(Message(text: "Helló <mindenki>!", sheet: "proj", csrf: csrf), as: .urlEncodedForm)
        }
        #expect(sent.status == .seeOther && sent.headers.first(name: .location) == "/proj/?map&page=proj#sitemap-chat")
        let after = try await get(browser, "/proj/?map", headers: ["Cookie": session]).body.string
        #expect(after.contains("<span class=\"sitemap-chat-text\">Helló &lt;mindenki&gt;!</span>"))
        // Üres üzenet: vissza a hibajelzéssel.
        let empty = try await browser.sendRequest(.POST, "/api/chat-form/proj", headers: ["Cookie": session]) { request in
            try request.content.encode(Message(text: "   ", sheet: nil, csrf: csrf), as: .urlEncodedForm)
        }
        #expect(empty.headers.first(name: .location) == "/proj/?map&err=chat#sitemap-chat")
        #expect(try await get(browser, "/proj/?map&err=chat", headers: ["Cookie": session]).body.string.contains("Az üzenet nem ment el."))
        // Chat oldal (`/proj/?chat`): a teljes csevegés napokra bontva, az űrlap ide tér vissza; belépés nélkül a belépésre visz.
        let page = try await get(browser, "/proj/?chat", headers: ["Cookie": session]).body.string
        #expect(page.contains("chat-page") && page.contains("data-full=\"1\"") && page.contains("class=\"chat-day\"")
                && page.contains("Helló &lt;mindenki&gt;!") && page.contains("name=\"full\" value=\"1\""))
        struct FullMessage: Content { var text: String; var csrf: String; var full: String }
        let fromPage = try await browser.sendRequest(.POST, "/api/chat-form/proj", headers: ["Cookie": session]) { request in
            try request.content.encode(FullMessage(text: "Az oldalról", csrf: csrf, full: "1"), as: .urlEncodedForm)
        }
        #expect(fromPage.headers.first(name: .location) == "/proj/?chat#sitemap-chat")
        let section = try await get(browser, "/api/chat-section/proj?full=1", headers: ["Cookie": session]).body.string
        #expect(section.contains("data-full=\"1\"") && section.contains("Az oldalról") && !section.contains("Chat</a>"))
        // A Chat oldalon az üzenet törölhető (űrlappal, szkript nélkül); az oldaltérképen nincs törlés gomb.
        #expect(section.contains("data-chat-delete") && !after.contains("data-chat-delete"))
        let id = try attribute("name=\"delete\" value=\"", in: section)
        struct Removal: Content { var delete: String; var csrf: String; var full: String }
        let removed = try await browser.sendRequest(.POST, "/api/chat-form/proj", headers: ["Cookie": session]) { request in
            try request.content.encode(Removal(delete: id, csrf: csrf, full: "1"), as: .urlEncodedForm)
        }
        #expect(removed.headers.first(name: .location) == "/proj/?chat#sitemap-chat")
        let remaining = try await get(browser, "/api/chat-section/proj?full=1", headers: ["Cookie": session]).body.string
        #expect(remaining.components(separatedBy: "data-chat-delete").count == section.components(separatedBy: "data-chat-delete").count - 1)
        #expect(try await get(browser, "/proj/?chat").headers.first(name: .location)?.hasPrefix("/login") == true)
    }
}

/// Projekt átnevezése a Projekt beállításokból (űrlappal, szkript nélkül): utána a projekt új címére visz.
@Test func projectRenameWorksFromTheSitemapSettings() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-rename-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: password, csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        let map = try await get(browser, "/proj/?map", headers: ["Cookie": session]).body.string
        #expect(map.contains("Projekt átnevezése") && map.contains("data-full-submit"))
        let csrf = try attribute("name=\"csrf\" value=\"", in: map)
        struct Rename: Content { var action = "rename"; var value: String; var csrf: String }
        let renamed = try await browser.sendRequest(.POST, "/api/document-form/proj", headers: ["Cookie": session]) { request in
            try request.content.encode(Rename(value: "Új név", csrf: csrf), as: .urlEncodedForm)
        }
        #expect(renamed.status == .seeOther && renamed.headers.first(name: .location) == "/uj_nev/?map&tab=set")
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("uj_nev").path))
    }
}
