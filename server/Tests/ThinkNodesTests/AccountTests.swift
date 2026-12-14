import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Felhasználónevek (nagybetű, legfeljebb 12 karakter) és a Fiókom oldal (saját avatar, szín, jelszó).

@Test func userNamesAllowCapitalsUpToTwelveCharacters() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-names-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let hash = try Bcrypt.hash("titkos-jelszo", cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "Gabor-Kis12", role: .editor, passwordHash: hash)
    #expect(try store.user(named: "Gabor-Kis12") != nil)
    // 13 karakter, ékezet, szóköz: nem lehet új név.
    #expect(throws: Abort.self) { try store.setUser(name: "Abcdefghijklm", role: .editor, passwordHash: hash) }
    #expect(throws: Abort.self) { try store.setUser(name: "Gábor", role: .editor, passwordHash: hash) }
    #expect(throws: Abort.self) { try store.setUser(name: "Kis Anna", role: .editor, passwordHash: hash) }
    // Kis- és nagybetűtől függetlenül egyedi.
    #expect(throws: Abort.self) { try store.setUser(name: "gabor-kis12", role: .editor, passwordHash: hash) }
    #expect(throws: Abort.self) { try store.setUser(name: "ADMIN", role: .editor, passwordHash: hash) }
    // A bejelentkezés kis- és nagybetűtől függetlenül megtalálja a fiókot; pontos egyezés nélkül csak kérésre.
    #expect(try store.user(named: "gabor-kis12") == nil)
    #expect(try store.user(named: "gabor-kis12", ignoringCase: true)?.name == "Gabor-Kis12")
}

@Test func accountPageChangesOwnPasswordAvatarAndColor() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-account-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Anna", role: .editor, passwordHash: try Bcrypt.hash("anna-jelszava", cost: 4))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        #expect(try await get(browser, "/account").status == .seeOther)

        // Belépés kisbetűs névvel: a tárolt (nagybetűs) fiók nyílik.
        let loginPage = try await get(browser, "/login")
        let sessionCookie = try cookie(loginPage)
        let loginToken = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": sessionCookie]) { request in
            try request.content.encode(Credentials(name: "anna", password: "anna-jelszava", csrf: loginToken), as: .urlEncodedForm)
        }
        #expect(signedIn.status == .seeOther)
        let session = try cookie(signedIn)
        let page = try await get(browser, "/account", headers: ["Cookie": session])
        #expect(page.status == .ok)
        #expect(page.body.string.contains("<h1>Fiókom</h1>"))
        #expect(page.body.string.contains("href=\"/account\""))
        let csrf = try attribute("name=\"csrf\" value=\"", in: page.body.string)

        struct Avatar: Content { var avatar: Int; var csrf: String }
        let avatar = try await browser.sendRequest(.POST, "/account/avatar", headers: ["Cookie": session]) { request in
            try request.content.encode(Avatar(avatar: 7, csrf: csrf), as: .urlEncodedForm)
        }
        #expect(avatar.status == .seeOther)
        #expect(try store.user(named: "Anna")?.avatar == 7)

        struct Color: Content { var color: String; var csrf: String }
        let color = try await browser.sendRequest(.POST, "/account/color", headers: ["Cookie": session]) { request in
            try request.content.encode(Color(color: "#12AB34", csrf: csrf), as: .urlEncodedForm)
        }
        #expect(color.status == .seeOther)
        #expect(try store.settings().preferences?["Anna"]?.color == "#12ab34")

        // Megjeleníthető név: a profilban ez látszik, mellette a felhasználónév; túl hosszúnál hiba, a név marad.
        struct DisplayName: Content { var displayName: String; var csrf: String }
        func rename(_ text: String) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/account/name", headers: ["Cookie": session]) { request in
                try request.content.encode(DisplayName(displayName: text, csrf: csrf), as: .urlEncodedForm)
            }
        }
        #expect(try await rename("Nagy Anna").status == .seeOther)
        #expect(try store.user(named: "Anna")?.displayName == "Nagy Anna")
        let named = try await get(browser, "/account", headers: ["Cookie": session]).body.string
        #expect(named.contains("<h2>Nagy Anna</h2>") && named.contains("Anna · szerkesztő"))
        #expect(try await rename(String(repeating: "a", count: 61)).status == .unprocessableEntity)
        #expect(try store.user(named: "Anna")?.displayName == "Nagy Anna")

        struct Password: Content { var current: String; var password: String; var confirm: String; var csrf: String }
        func change(_ current: String, _ password: String, _ confirm: String, cookie: String) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/account/password", headers: ["Cookie": cookie]) { request in
                try request.content.encode(Password(current: current, password: password, confirm: confirm, csrf: csrf), as: .urlEncodedForm)
            }
        }
        // Hibás jelenlegi jelszó, eltérő ismétlés, rövid jelszó: marad a régi.
        #expect(try await change("rossz-jelszo", "uj-jelszo-123", "uj-jelszo-123", cookie: session).status == .forbidden)
        #expect(try await change("anna-jelszava", "uj-jelszo-123", "uj-jelszo-124", cookie: session).status == .unprocessableEntity)
        #expect(try await change("anna-jelszava", "rovid", "rovid", cookie: session).status == .unprocessableEntity)
        let changed = try await change("anna-jelszava", "uj-jelszo-123", "uj-jelszo-123", cookie: session)
        #expect(changed.status == .seeOther)
        let stored = try #require(try store.user(named: "Anna"))
        #expect(try Bcrypt.verify("uj-jelszo-123", created: stored.passwordHash))
        // A saját munkamenet él tovább (új sütivel).
        let renewed = try cookie(changed)
        #expect(try await get(browser, "/account", headers: ["Cookie": renewed]).status == .ok)
        // A régi munkamenet kilépett.
        #expect(try await get(browser, "/account", headers: ["Cookie": session]).status == .seeOther)
    }
}

@Test func editorManagerWorksWithPlainForms() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-editors-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Owner", role: .editor, passwordHash: try Bcrypt.hash("owner-jelszava", cost: 4))
    try store.setUser(name: "Bea", role: .editor, passwordHash: "unused")
    try store.setUser(name: "Cili", role: .editor, passwordHash: "unused")
    try store.setUser(name: "Vendeg", role: .guest, passwordHash: "unused")
    let owner = try #require(try store.user(named: "Owner"))
    _ = try store.open(try WorksheetPath(["proj"]), user: owner)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let loginToken = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "Owner", password: "owner-jelszava", csrf: loginToken), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        // A panel szkript nélkül: űrlapok a fiókokkal; alapból csukva, a `team` kulccsal nyitva.
        let closed = try await get(browser, "/proj/?map", headers: ["Cookie": session])
        #expect(closed.body.string.contains("data-editor-manager>"))
        #expect(closed.body.string.contains("aria-label=\"Hozzáadás · Bea\"") && closed.body.string.contains("aria-label=\"Hozzáadás · Cili\""))
        #expect(!closed.body.string.contains("Hozzáadás · Vendeg") && !closed.body.string.contains("Hozzáadás · Owner"))
        let csrf = try attribute("name=\"csrf\" value=\"", in: closed.body.string)

        struct Change: Content { var name: String; var action: String; var csrf: String }
        func send(_ name: String, _ action: String) async throws -> String {
            let response = try await browser.sendRequest(.POST, "/api/editors/proj", headers: ["Cookie": session]) { request in
                try request.content.encode(Change(name: name, action: action, csrf: csrf), as: .urlEncodedForm)
            }
            #expect(response.status == .seeOther)
            return try #require(response.headers.first(name: .location))
        }
        // Egymás után két fiók; a visszairányítás nyitott panelre visz, az eredmény szövegével.
        let first = try await send("Bea", "grant")
        #expect(first.hasPrefix("/proj/?map&tab=set&team=") && first.hasSuffix("#sitemap-editors"))
        _ = try await send("Cili", "grant")
        let reopened = try await get(browser, first, headers: ["Cookie": session])
        #expect(reopened.body.string.contains("data-editor-manager open>"))
        #expect(reopened.body.string.contains("Bea hozzáadva a szerkesztőkhöz"))
        #expect(reopened.body.string.contains("aria-label=\"Eltávolítás · Bea\"") && reopened.body.string.contains("aria-label=\"Eltávolítás · Cili\""))
        // Vendég szerepkör nem adható hozzá: hibaszöveg, a panel nyitva.
        let failed = try await send("Vendeg", "grant")
        #expect(try await get(browser, failed, headers: ["Cookie": session]).body.string.contains("a módosítás nem sikerült"))
        _ = try await send("Bea", "revoke")
        let after = try await get(browser, "/proj/?map", headers: ["Cookie": session])
        #expect(after.body.string.contains("aria-label=\"Hozzáadás · Bea\"") && after.body.string.contains("aria-label=\"Eltávolítás · Cili\""))
        // Rossz CSRF: tiltva.
        let forged = try await browser.sendRequest(.POST, "/api/editors/proj", headers: ["Cookie": session]) { request in
            try request.content.encode(Change(name: "Bea", action: "grant", csrf: "hamis"), as: .urlEncodedForm)
        }
        #expect(forged.status == .forbidden)

        // Admin oldal: a saját fiók Törlés gombja a helyén van, letiltva (a sorok egy rácsba esnek).
        let adminLoginPage = try await get(browser, "/login")
        let adminToken = try attribute("name=\"csrf\" value=\"", in: adminLoginPage.body.string)
        let adminSignedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(adminLoginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: "titkos-jelszo", csrf: adminToken), as: .urlEncodedForm)
        }
        let adminPage = try await get(browser, "/admin", headers: ["Cookie": try cookie(adminSignedIn)])
        #expect(adminPage.body.string.contains("disabled title=\"A saját fiókodat nem törölheted\""))
        #expect(adminPage.body.string.contains("aria-label=\"Törlés · Owner\""))
        #expect(adminPage.body.string.contains("class=\"admin-columns\""))
    }
}

@Test func accountPageListsUnreadTicketsPerProject() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-inbox-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    let hash = try Bcrypt.hash(password, cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "anna", role: .editor, passwordHash: hash)
    let admin = try #require(try store.user(named: "admin"))
    for name in ["alfa", "beta"] {
        let project = try WorksheetPath([name])
        _ = try store.open(project, user: admin)
        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "anna"), user: admin, unlocks: [])
    }
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        func signIn(_ name: String) async throws -> (cookie: String, csrf: String) {
            let loginPage = try await get(browser, "/login")
            let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
            let response = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
                try request.content.encode(Credentials(name: name, password: password, csrf: token), as: .urlEncodedForm)
            }
            let session = try cookie(response)
            let page = try await get(browser, "/account", headers: ["Cookie": session])
            return (session, try attribute("name=\"csrf\" value=\"", in: page.body.string))
        }
        // Az admin két projektben ír: egy Annának szóló és egy általános bejegyzést, illetve egy harmadikat a másikban.
        let writer = try await signIn("admin")
        struct Post: Content { var action = "create"; var kind = "note"; var title: String; var text = ""; var recipients: [String] }
        for (project, title, recipients) in [("alfa", "Neked szól", ["anna"]), ("alfa", "Általános", []), ("beta", "Másik projekt", [])] {
            let created = try await browser.sendRequest(.POST, "/api/track/\(project)", headers: ["Cookie": writer.cookie, "X-CSRF-Token": writer.csrf]) { request in
                try request.content.encode(Post(title: title, recipients: recipients), as: .json)
            }
            #expect(created.status == .ok, "\(project) \(title): \(created.body.string)")
        }
        // Az admin a csevegésben megemlíti Annát (és egy másik üzenetet is ír).
        struct Chat: Content { var text: String }
        for text in ["@anna nézd meg ezt", "általános üzenet"] {
            let sent = try await browser.sendRequest(.POST, "/api/chat/alfa", headers: ["Cookie": writer.cookie, "X-CSRF-Token": writer.csrf]) { request in
                try request.content.encode(Chat(text: text), as: .json)
            }
            #expect(sent.status == .ok, "\(sent.body.string)")
        }
        let reader = try await signIn("anna")
        let page = try await get(browser, "/account", headers: ["Cookie": reader.cookie]).body.string
        #expect(page.contains("<strong>3</strong> olvasatlan Log-bejegyzés") && page.contains("<strong>1</strong> neked szól"))
        #expect(page.contains("<strong>1</strong> olvasatlan említés") && page.contains("@anna nézd meg ezt") && !page.contains("általános üzenet"))
        // A beállítások felugró ablakban; szkript nélkül a gomb a `?tab=` címre visz, ahol az ablak nyitva jön.
        #expect(page.contains("href=\"/account?tab=pw\" data-dialog=\"account-password\"") && !page.contains("id=\"account-password\" aria-labelledby=\"account-password-title\" open"))
        let opened = try await get(browser, "/account?tab=pw", headers: ["Cookie": reader.cookie]).body.string
        #expect(opened.contains("id=\"account-password\" aria-labelledby=\"account-password-title\" open>"))
        #expect(page.contains("href=\"/alfa/?map#sitemap-chat\""))
        // Anna szerkesztőként van a két projektben: a „Szerkesztőként” csoportban két blokk, a főlap kártyájával.
        #expect(page.components(separatedBy: "class=\"account-project\"").count == 3)
        #expect(page.contains("account-project-card\" href=\"/alfa/?map\""))
        // A neki szóló elöl; a kártya a projekt Logjában nyitja meg a bejegyzést, onnan vissza a projekt oldaltérképére.
        let first = try #require(page.range(of: "Neked szól")), general = try #require(page.range(of: "Általános"))
        #expect(first.lowerBound < general.lowerBound)
        #expect(page.contains("href=\"/alfa/?log&amp;from=%2Faccount#"))
        #expect(page.contains("data-log-total"))
        let log = try await get(browser, "/alfa/?log&from=%2Faccount", headers: ["Cookie": reader.cookie]).body.string
        // A Log Vissza gombja a Fiókom oldalról nyitva is a projekt oldaltérképére visz.
        #expect(log.contains("data-back=\"/alfa/?map\""))
        // A csevegés olvasása (chat.js `markRead`) után az említés eltűnik.
        let history = try await get(browser, "/api/chat/alfa", headers: ["Cookie": reader.cookie]).body.string
        let tail = try #require(history.components(separatedBy: "\"time\":\"").last)
        let last = try #require(tail.split(separator: "\"").first)
        struct Read: Content { var time: String }
        let marked = try await browser.sendRequest(.POST, "/api/chat-read/alfa", headers: ["Cookie": reader.cookie, "X-CSRF-Token": reader.csrf]) { request in
            try request.content.encode(Read(time: String(last)), as: .json)
        }
        #expect(marked.status == .noContent)
        let after = try await get(browser, "/account", headers: ["Cookie": reader.cookie]).body.string
        #expect(after.contains("<strong>0</strong> olvasatlan említés") && !after.contains("@anna nézd meg ezt"))
        // A számlálók gombok: „neked szól” → csak a neki szóló bejegyzés lesz olvasott; „Log” → mind.
        #expect(page.contains("action=\"/account/read\"") && page.contains("name=\"what\" value=\"direct\""))
        struct MarkRead: Content { var what: String; var csrf: String }
        func markRead(_ what: String) async throws -> String {
            let response = try await browser.sendRequest(.POST, "/account/read", headers: ["Cookie": reader.cookie]) { request in
                try request.content.encode(MarkRead(what: what, csrf: reader.csrf), as: .urlEncodedForm)
            }
            #expect(response.status == .seeOther && response.headers.first(name: .location) == "/account")
            return try await get(browser, "/account", headers: ["Cookie": reader.cookie]).body.string
        }
        let direct = try await markRead("direct")
        #expect(direct.contains("<strong>2</strong> olvasatlan Log-bejegyzés") && direct.contains("<strong>0</strong> neked szól"))
        let all = try await markRead("log")
        #expect(all.contains("<strong>0</strong> olvasatlan Log-bejegyzés"))
        let wrong = try await browser.sendRequest(.POST, "/account/read", headers: ["Cookie": reader.cookie]) { request in
            try request.content.encode(MarkRead(what: "minden", csrf: reader.csrf), as: .urlEncodedForm)
        }
        #expect(wrong.status == .badRequest)
    }
}

@Test func chatMentionsAreCollectedWhenWritten() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mentions-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    for name in ["Pro", "Proba"] { try store.setUser(name: name, role: .editor, passwordHash: "unused") }
    let admin = try #require(try store.user(named: "admin"))
    let pro = try #require(try store.user(named: "Pro")), proba = try #require(try store.user(named: "Proba"))
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    for name in ["Pro", "Proba"] {
        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: name), user: admin, unlocks: [])
    }
    // Az üzenet elküldésekor kerül a megemlített gyűjteményébe; a `@Proba` nem említi `Pro`-t (szóhatár).
    let first = try store.postChat(project: "proj", text: "Szia @proba, nézd meg!", user: admin)
    #expect(store.unreadMentions(project: "proj", user: proba).map(\.id) == [first.id])
    #expect(store.unreadMentions(project: "proj", user: pro).isEmpty)
    // A törölt üzenet említése kikerül.
    try store.deleteChat(project: "proj", id: first.id, user: admin)
    #expect(store.unreadMentions(project: "proj", user: proba).isEmpty)
    // Olvasáskor (a projekt csevegése eddig az időpontig) kikerül; az utána érkező megmarad.
    let second = try store.postChat(project: "proj", text: "@Proba és @Pro", user: admin)
    #expect(store.unreadMentions(project: "proj", user: pro).count == 1)
    try store.markChatRead(project: "proj", time: second.time, user: proba)
    #expect(store.unreadMentions(project: "proj", user: proba).isEmpty)
    #expect(store.unreadMentions(project: "proj", user: pro).count == 1)
    // A projekt átnevezése után az említés az új néven is megvan.
    let moved = try #require(try store.manage(project, operation: DocumentAction(scope: "project", action: "rename", value: "Új projekt"), user: admin, unlocks: []))
    #expect(moved.parts[0] == "uj_projekt")
    #expect(store.unreadMentions(project: "uj_projekt", user: pro).count == 1)
    #expect(store.unreadMentions(project: "proj", user: pro).isEmpty)
}

/// A fejléc jelvénye: az olvasatlan említések száma (csak a ma is olvasható projektekből), és a változásfigyelő az
/// érintett felhasználóval hívódik (TrackLive ezzel küldi el az új számot).
@Test func unreadMentionCountFeedsTheHeaderBadge() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mention-count-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "anna", role: .editor, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin")), anna = try #require(try store.user(named: "anna"))
    let changed = Locked<[String]>([])
    store.mentionsChanged = { name in changed.withLock { $0.append(name) } }
    for name in ["egy", "ketto"] {
        let project = try WorksheetPath([name])
        _ = try store.open(project, user: admin)
        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "anna"), user: admin, unlocks: [])
    }
    let first = try store.postChat(project: "egy", text: "@anna nézd", user: admin)
    _ = try store.postChat(project: "ketto", text: "@Anna ez is", user: admin)
    _ = try store.postChat(project: "ketto", text: "és ez @anna", user: admin)
    #expect(store.unreadMentionCount(user: anna) == 3)
    // A projektből kikerülve (már nem olvashatja) az ottani említés nem számít.
    _ = try store.manage(try WorksheetPath(["ketto"]), operation: DocumentAction(scope: "project", action: "revoke", value: "anna"), user: admin, unlocks: [])
    #expect(store.unreadMentionCount(user: anna) == 1)
    try store.markChatRead(project: "egy", time: first.time, user: anna)
    #expect(store.unreadMentionCount(user: anna) == 0)
    // A figyelő háttérszálon fut: mind a négy változás (3 új, 1 olvasás) megérkezik. Terhelt gépen (párhuzamos tesztek)
    // ez 1 mp-nél tovább is tarthat: legfeljebb 10 mp-ig vár, de amint megvan, továbblép.
    for _ in 0..<500 where changed.withLock({ $0.count }) < 4 { try await Task.sleep(nanoseconds: 20_000_000) }
    #expect(changed.withLock { $0 } == ["anna", "anna", "anna", "anna"])
}

// A Google-fiók állandó azonosítója (`sub`): az első belépés rögzíti; a címet később megkapó másik Google-fiók nem léphet
// be; a Google-fiók címének változásakor a fiók az új címet kapja; az admin címcseréje az azonosítót törli.
@Test func googleSubjectBindsTheAccount() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-google-sub-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Anna", role: .editor, passwordHash: nil, google: "anna@example.com")
    #expect(try store.user(google: "anna@example.com", subject: "111")?.name == "Anna")
    #expect(try store.user(named: "Anna")?.googleSubject == "111")
    #expect(try store.user(google: "anna@example.com", subject: "222") == nil)
    #expect(try store.user(google: "anna.uj@example.com", subject: "111")?.name == "Anna")
    #expect(try store.user(named: "Anna")?.google == "anna.uj@example.com")
    try store.setUser(name: "Anna", role: .editor, passwordHash: nil, google: "anna@masik.com")
    #expect(try store.user(named: "Anna")?.googleSubject == nil)
    #expect(try store.user(google: "anna@masik.com", subject: "333")?.name == "Anna")
    // Összekötés az azonosítóval: másik fiók ugyanazzal az azonosítóval nem köthető.
    try store.setUser(name: "Bela", role: .editor, passwordHash: try Bcrypt.hash("bela-jelszava", cost: 4))
    #expect(throws: Abort.self) { try store.linkOwnGoogle(name: "Bela", email: "bela@example.com", subject: "333") }
    #expect(try store.linkOwnGoogle(name: "Bela", email: "bela@example.com", subject: "444").googleSubject == "444")
}

// Saját Google-fiók (Fiókom): összekötés az igazolt címmel (másé nem lehet), leválasztás csak a jelenlegi jelszóval.
@Test func ownGoogleAccountLinksAndUnlinks() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-google-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4), google: "admin@example.com")
    try store.setUser(name: "Anna", role: .editor, passwordHash: try Bcrypt.hash("anna-jelszava", cost: 4))
    #expect(throws: Abort.self) { try store.linkOwnGoogle(name: "Anna", email: "ADMIN@example.com") }
    #expect(try store.linkOwnGoogle(name: "Anna", email: " Anna@Example.com ").google == "anna@example.com")
    #expect(try store.user(google: "anna@example.com")?.name == "Anna")
    #expect(throws: Abort.self) { try store.unlinkOwnGoogle(name: "Anna", current: "rossz-jelszo") }
    #expect(try store.user(named: "Anna")?.google == "anna@example.com")
    #expect(try store.unlinkOwnGoogle(name: "Anna", current: "anna-jelszava").google == nil)
    #expect(try store.user(google: "anna@example.com") == nil)

    // A Fiókom oldalon: Google nélküli szervernél és összekötött fiók nélkül nincs Google-gomb; összekötve van, a
    // leválasztás űrlapjával.
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let loginToken = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "Anna", password: "anna-jelszava", csrf: loginToken), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        #expect(!(try await get(browser, "/account", headers: ["Cookie": session]).body.string.contains("account-google")))
        _ = try store.linkOwnGoogle(name: "Anna", email: "anna@example.com")
        // A Google-fiók a Profilom ablakban (a régi `?tab=google` cím is ezt nyitja).
        let page = try await get(browser, "/account?tab=google", headers: ["Cookie": session]).body.string
        #expect(page.contains("id=\"account-profile\" aria-labelledby=\"account-profile-title\" open") && page.contains("anna@example.com")
                && page.contains("action=\"/account/google-unlink\""))
        let csrf = try attribute("name=\"csrf\" value=\"", in: page)
        struct Unlink: Content { var current: String; var csrf: String }
        let wrong = try await browser.sendRequest(.POST, "/account/google-unlink", headers: ["Cookie": session]) { request in
            try request.content.encode(Unlink(current: "rossz-jelszo", csrf: csrf), as: .urlEncodedForm)
        }
        #expect(wrong.status == .forbidden)
        let done = try await browser.sendRequest(.POST, "/account/google-unlink", headers: ["Cookie": session]) { request in
            try request.content.encode(Unlink(current: "anna-jelszava", csrf: csrf), as: .urlEncodedForm)
        }
        #expect(done.status == .seeOther)
        #expect(try store.user(named: "Anna")?.google == nil)
        #expect(try await get(browser, "/account", headers: ["Cookie": try cookie(done)]).status == .ok)
    }
}
