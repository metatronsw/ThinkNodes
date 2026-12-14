import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes
@testable import ThinkMcp

// Meghívás a munkalapra és a vendégek sorszáma (docs/google-avatar-plan.md, 8–9. pont).

@Test func inviteReachesPresentPeopleOnly() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-invite-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "anna", role: .admin, passwordHash: "unused")
    try store.setUser(name: "bela", role: .editor, passwordHash: "unused")
    try store.setUser(name: "cili", role: .editor, passwordHash: "unused")
    let anna = try #require(try store.user(named: "anna")), bela = try #require(try store.user(named: "bela"))
    let cili = try #require(try store.user(named: "cili"))
    let project = try WorksheetPath(["main"]), sheet = try WorksheetPath(["main", "lap"])
    _ = try store.open(project, user: anna)
    _ = try store.open(sheet, user: anna)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "bela"), user: anna, unlocks: [])
    let live = Collaboration(store: store)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    _ = try live.presence(sheet, user: anna, client: "anna-1", action: "poll", node: nil, since: nil, loop: loop)

    // Bela nincs a projektben: nem hívható meg.
    #expect(throws: Abort.self) { try live.invite(sheet, to: "bela", from: anna, unlocks: [], view: nil, agent: false) }
    live.visit(project: "main", client: "b1", user: bela, color: "#123456", avatar: 3, leaving: false)
    #expect(live.presentPeople(project: "main").map(\.user).sorted() == ["anna", "bela"])

    let now = Date()
    let invite = try live.invite(sheet, to: "bela", from: anna, unlocks: [], view: [10, 20, 300, 200], agent: false, now: now)
    // A cím a szerkesztő címe (nem a lap belső útja: arra 404 jönne), és a lap kanonikus útja külön.
    #expect(invite.sheet == (try store.sheetPath(url: "main/lap")).address && invite.sheet.hasPrefix("/main/"))
    #expect(invite.path == "main/lap" && invite.title == "main / lap" && invite.view == [10, 20, 300, 200] && !invite.agent)
    #expect(live.invites(for: "bela", project: "main", now: now).map(\.id) == [invite.id])
    #expect(live.invites(for: "anna", project: "main", now: now).isEmpty)
    // Ugyanannak 30 mp-en belül nem küldhet újra; magát nem hívhatja; aki nem láthatja a lapot, az nem kap meghívót.
    #expect(throws: Abort.self) { try live.invite(sheet, to: "bela", from: anna, unlocks: [], view: nil, agent: false, now: now) }
    #expect(throws: Abort.self) { try live.invite(sheet, to: "anna", from: anna, unlocks: [], view: nil, agent: false, now: now) }
    live.visit(project: "main", client: "c1", user: cili, color: "#654321", avatar: 4, leaving: false)
    #expect(throws: Abort.self) { try live.invite(sheet, to: "cili", from: anna, unlocks: [], view: nil, agent: false, now: now) }
    #expect(throws: Abort.self) { try live.invite(sheet, to: "nincs", from: anna, unlocks: [], view: nil, agent: false, now: now) }
    // A rossz nézet kimarad.
    let later = now.addingTimeInterval(Collaboration.inviteInterval + 1)
    let second = try live.invite(sheet, to: "bela", from: anna, unlocks: [], view: [0, 0, -1, 5], agent: true, now: later)
    #expect(second.view == nil && second.agent)
    #expect(live.invites(for: "bela", project: "main", now: later).count == 2)

    // A szerkesztő lekérdezése is hozza (a lapon lévő címzettnek).
    _ = try store.open(try WorksheetPath(["main", "masik"]), user: anna)
    let polled = try live.presence(try WorksheetPath(["main", "masik"]), user: bela, client: "bela-1", action: "poll", node: nil, since: nil, loop: loop).0
    #expect(polled.invites?.count == 2)

    // Válasz: csak a címzett, egyszer.
    #expect(throws: Abort.self) { try live.answerInvite(id: invite.id, user: cili, accept: true, now: later) }
    try live.answerInvite(id: invite.id, user: bela, accept: true, now: later)
    #expect(throws: Abort.self) { try live.answerInvite(id: invite.id, user: bela, accept: false, now: later) }
    #expect(live.invites(for: "bela", project: "main", now: later).map(\.id) == [second.id])
    // Lejárat.
    let expired = later.addingTimeInterval(Collaboration.inviteLifetime + 1)
    #expect(live.invites(for: "bela", project: "main", now: expired).isEmpty)
    #expect(throws: Abort.self) { try live.answerInvite(id: second.id, user: bela, accept: true, now: expired) }
}

@Test func guestsGetNumbersPerSheet() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-guests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "anna", role: .admin, passwordHash: "unused")
    let anna = try #require(try store.user(named: "anna"))
    let sheet = try WorksheetPath(["main", "lap"])
    _ = try store.open(try WorksheetPath(["main"]), user: anna)
    _ = try store.open(sheet, user: anna)
    _ = try store.manage(try WorksheetPath(["main"]), operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: anna, unlocks: [])
    let live = Collaboration(store: store)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    func poll(_ user: User?, _ client: String, session: String?) throws -> LiveState {
        try live.presence(sheet, user: user, client: client, action: "poll", node: nil, since: nil, loop: loop, session: session).0
    }
    _ = try poll(anna, "anna-1", session: "sa")
    _ = try poll(nil, "g1", session: "s1")
    _ = try poll(nil, "g2", session: "s2")
    // Ugyanaz a munkamenet (másik lapfül): ugyanaz a szám.
    let state = try poll(nil, "g3", session: "s1")
    let guests = state.participants.filter { $0.name == "Vendég" }.map { $0.guest }
    #expect(guests.sorted { ($0 ?? 0) < ($1 ?? 0) } == [1, 1, 2])
    #expect(state.participants.first { $0.name == "anna" }?.guest == nil)
    // A vendég nem kap számozott (választható) avatart: a kliens a fix vendégikont rajzolja.
    #expect(state.participants.filter { $0.guest != nil }.allSatisfy { $0.avatar == nil })
    // Kilépés után a szám felszabadul.
    _ = try live.presence(sheet, user: nil, client: "g2", action: "leave", node: nil, since: nil, loop: loop)
    let next = try poll(nil, "g4", session: "s4")
    #expect(next.participants.first { $0.id == next.participants.first(where: \.mine)?.id }?.guest == 2)
}

@Test func inviteOverHTTP() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-invite-http-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "anna", role: .admin, passwordHash: try Bcrypt.hash("anna-jelszo-1", cost: 4))
    try store.setUser(name: "bela", role: .editor, passwordHash: try Bcrypt.hash("bela-jelszo-1", cost: 4))
    let anna = try #require(try store.user(named: "anna"))
    _ = try store.open(try WorksheetPath(["main"]), user: anna)
    _ = try store.open(try WorksheetPath(["main", "lap"]), user: anna)
    _ = try store.manage(try WorksheetPath(["main"]), operation: DocumentAction(scope: "project", action: "grant", value: "bela"), user: anna, unlocks: [])
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let a = try await login(browser, name: "anna", password: "anna-jelszo-1", path: "main/lap")
        let b = try await login(browser, name: "bela", password: "bela-jelszo-1", path: "main")
        struct Visit: Content { var client: String; var csrf: String }
        func visit() async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/api/sitemap-presence/main", headers: ["Cookie": b.cookie]) { request in
                try request.content.encode(Visit(client: "bela-tab", csrf: b.csrf), as: .urlEncodedForm)
            }
        }
        #expect(try await visit().status == .noContent)
        struct Invite: Content { var to: String; var sheet: String; var view: [Double]? }
        func invite(_ to: String) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/api/invite/main", headers: ["Cookie": a.cookie, "X-CSRF-Token": a.csrf]) { request in
                try request.content.encode(Invite(to: to, sheet: "main/lap", view: [0, 0, 100, 100]), as: .json)
            }
        }
        let sent = try await invite("bela")
        #expect(sent.status == .ok)
        let again = try await invite("bela")
        #expect(again.status == .tooManyRequests)
        #expect(again.body.string.contains("várj"))
        // Az oldaltérkép jelentkezése hozza a meghívót.
        let pending = try await visit()
        #expect(pending.status == .ok)
        struct Pending: Content { var invites: [SheetInvite] }
        let invites = try pending.content.decode(Pending.self).invites
        #expect(invites.map(\.from) == ["anna"])
        // „Odamegyek”: a meghívó címe a címzettnek megnyílik (a szerkesztő, nem 404).
        let opened = try await get(browser, try #require(invites.first?.sheet), headers: ["Cookie": b.cookie])
        #expect(opened.status == .ok)
        let shown = opened.body.string.firstMatch(of: /data-path="([^"]*)"/).map { String($0.1) }
        #expect(shown == invites.first?.path, "\(invites.first?.sheet ?? "") → \(shown ?? "nincs data-path")")
        struct Answer: Content { var id: String; var accept: Bool }
        let answered = try await browser.sendRequest(.POST, "/api/invite-answer/main", headers: ["Cookie": b.cookie, "X-CSRF-Token": b.csrf]) { request in
            try request.content.encode(Answer(id: try #require(invites.first?.id), accept: false), as: .json)
        }
        #expect(answered.status == .noContent)
        #expect(try await visit().status == .noContent)
        // CSRF nélkül nem megy.
        let forged = try await browser.sendRequest(.POST, "/api/invite/main", headers: ["Cookie": a.cookie]) { request in
            try request.content.encode(Invite(to: "bela", sheet: "main/lap", view: nil), as: .json)
        }
        #expect(forged.status == .forbidden)
    }
}

@Test func adminSeesWhoIsWhere() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-presence-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "anna", role: .admin, passwordHash: try Bcrypt.hash("anna-jelszo-1", cost: 4))
    try store.setUser(name: "bela", role: .editor, passwordHash: try Bcrypt.hash("bela-jelszo-1", cost: 4))
    let anna = try #require(try store.user(named: "anna")), bela = try #require(try store.user(named: "bela"))
    _ = try store.open(try WorksheetPath(["main"]), user: anna)
    _ = try store.open(try WorksheetPath(["main", "lap"]), user: anna)
    _ = try store.open(try WorksheetPath(["masik"]), user: anna)
    _ = try store.manage(try WorksheetPath(["main"]), operation: DocumentAction(scope: "project", action: "grant", value: "bela"), user: anna, unlocks: [])
    let live = Collaboration(store: store)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    _ = try live.presence(try WorksheetPath(["main", "lap"]), user: anna, client: "anna-1", action: "poll", node: nil, since: nil, loop: loop, editing: true)
    live.visit(project: "masik", client: "a2", user: anna, color: "#123456", avatar: 3, leaving: false, folder: "almappa")
    live.visit(project: "main", client: "g1", user: nil, color: "#888888", avatar: 1, leaving: false)
    let (people, guests) = live.serverPeople()
    #expect(people.map(\.name) == ["anna"])
    #expect(people.first?.places.map(\.project).sorted() == ["main", "masik"])
    #expect(guests == ["main": 1])
    live.noteActivity("bela")
    live.noteActivity("nincs-ilyen")
    let html = adminPresenceSection(live: live, store: store)
    #expect(html.contains("Lap: lap – szerkeszti"))
    #expect(html.contains("Oldaltérkép: almappa"))
    #expect(html.contains("href=\"/masik/almappa/?map\""))
    #expect(html.contains("href=\"\((try store.sheetPath(url: "main/lap")).address)\""))
    #expect(html.contains("Projekten kívül"))
    #expect(html.contains("data-presence-user=\"bela\""))
    #expect(html.contains("data-presence-user=\"anna\" data-online"))
    #expect(html.contains("Jelen van"))
    #expect(!html.contains("nincs-ilyen"))
    #expect(html.contains("Vendégek: main 1"))
    // Lejárat: 15 perc csend után kikerül.
    #expect(live.recentActivity(now: Date().addingTimeInterval(Collaboration.activityWindow + 1)).isEmpty)
    _ = bela

    // A szakasz végpontja csak adminnak; a bejelentkezett kérés rögzül.
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let b = try await login(browser, name: "bela", password: "bela-jelszo-1", path: "main")
        #expect(try await get(browser, "/admin/presence", headers: ["Cookie": b.cookie]).status == .forbidden)
        let a = try await login(browser, name: "anna", password: "anna-jelszo-1", path: "main")
        let section = try await get(browser, "/admin/presence", headers: ["Cookie": a.cookie])
        #expect(section.status == .ok)
        #expect(section.body.string.contains("id=\"presence\""))
        let page = try await get(browser, "/admin", headers: ["Cookie": a.cookie])
        // A jelenlét a Felhasználók szakaszában (külön Jelenlévők szakasz nincs): az utolsó belépés és a bejelentkezett idő.
        #expect(!page.body.string.contains("Jelenlévők"))
        #expect(page.body.string.contains("id=\"users\" data-refresh=\"/admin/presence\""))
        #expect(page.body.string.contains("Utolsó belépés:"))
        #expect(page.body.string.contains("data-presence-user=\"anna\" data-online"))
        #expect(page.body.string.contains("/admin-presence.js"))
        // A projektmappa a lap alján, külön szakasz nélkül.
        #expect(page.body.string.contains("class=\"admin-data-path muted\""))
        #expect(!page.body.string.contains("<h2>Projektmappa</h2>"))
    }
}

/// Az MCP-eszközök: list_present_users (a projekt jelenlévői) és invite_to_sheet (MI-ügynökön keresztüli meghívás).
@Test func mcpListsPresentPeopleAndInvites() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-invite-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "anna", role: .admin, passwordHash: try Bcrypt.hash("anna-jelszo-1", cost: 4))
    try store.setUser(name: "bela", role: .editor, passwordHash: try Bcrypt.hash("bela-jelszo-1", cost: 4))
    let anna = try #require(try store.user(named: "anna"))
    let key = try store.createNamed(.project, in: [], name: "Közös", user: anna).parts[0]
    _ = try store.manage(try WorksheetPath([key]), operation: DocumentAction(scope: "project", action: "grant", value: "bela"), user: anna, unlocks: [])
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let token = try #require(try access.create(user: "anna", label: "író")).secret
    try access.setEnabled(true)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let created = try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Terv"])
        let path = try #require(created["path"] as? String)
        let empty = try await tool(browser, project: key, token: token, "list_present_users", ["path": ""])
        #expect((empty["people"] as? [Any])?.isEmpty == true)
        #expect(try await tool(browser, project: key, token: token, "invite_to_sheet", ["path": path, "user": "bela"])["error"] != nil)
        // Bela az oldaltérképen van.
        let b = try await login(browser, name: "bela", password: "bela-jelszo-1", path: key)
        struct Visit: Content { var client: String; var csrf: String }
        _ = try await browser.sendRequest(.POST, "/api/sitemap-presence/\(key)", headers: ["Cookie": b.cookie]) { request in
            try request.content.encode(Visit(client: "bela-tab", csrf: b.csrf), as: .urlEncodedForm)
        }
        let present = try await tool(browser, project: key, token: token, "list_present_users", ["path": ""])
        #expect((present["people"] as? [[String: Any]])?.compactMap { $0["user"] as? String } == ["bela"])
        let invited = try await tool(browser, project: key, token: token, "invite_to_sheet", ["path": path, "user": "BELA"])
        #expect(invited["invited"] as? String == "bela")
        #expect((try await tool(browser, project: key, token: token, "invite_to_sheet", ["path": path, "user": "bela"]))["error"] as? String != nil)
        // A meghívó az oldaltérkép következő jelentkezésével érkezik, az MI jelzésével.
        let pending = try await browser.sendRequest(.POST, "/api/sitemap-presence/\(key)", headers: ["Cookie": b.cookie]) { request in
            try request.content.encode(Visit(client: "bela-tab", csrf: b.csrf), as: .urlEncodedForm)
        }
        struct Pending: Content { var invites: [SheetInvite] }
        let invite = try #require(try pending.content.decode(Pending.self).invites.first)
        #expect(invite.agent && invite.from == "anna")
    }
}

/// A vendég ikonja fix és külön fájl (`guest-avatar.svg`): regisztrált felhasználó nem választhatja.
@Test func guestIconIsNotSelectable() throws {
    let icons = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Public/icons").standardized
    #expect(FileManager.default.fileExists(atPath: icons.appendingPathComponent("guest-avatar.svg").path))
    let selectable = try FileManager.default.contentsOfDirectory(atPath: icons.path).filter { $0.hasPrefix("avatar-") }
    #expect(selectable.count == avatarCount && !selectable.contains { $0.contains("guest") })
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-guest-icon-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "anna", role: .admin, passwordHash: "unused")
    #expect(throws: Abort.self) { try store.assignAvatar(0, to: "anna") }
    #expect(throws: Abort.self) { try store.assignAvatar(avatarCount + 1, to: "anna") }
}

/// Az admin Jelenlévők eseményre ébred: projekt- vagy lapváltás, belépés, kilépés (nem időzített lekérdezés).
@Test func presenceFeedWakesOnChanges() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-presence-feed-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "anna", role: .admin, passwordHash: "unused")
    let anna = try #require(try store.user(named: "anna"))
    _ = try store.open(try WorksheetPath(["main"]), user: anna)
    let live = Collaboration(store: store)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    func changed(_ action: () throws -> Void) async throws -> Bool {
        let feed = live.pages.subscribe(.presence)
        try action()
        return try await live.pages.wait(feed, on: loop, timeout: 1) != feed.version
    }
    #expect(try await changed { live.visit(project: "main", client: "a1", user: anna, color: "#123456", avatar: 3, leaving: false) })
    // Ugyanaz a hely újra: nincs változás, nem ébred (a várakozás lejár).
    #expect(try await !changed { live.visit(project: "main", client: "a1", user: anna, color: "#123456", avatar: 3, leaving: false) })
    #expect(try await changed { live.visit(project: "main", client: "a1", user: anna, color: "#123456", avatar: 3, leaving: false, folder: "almappa") })
    #expect(try await changed { live.signedOut("anna") })
    #expect(try await changed { live.noteActivity("anna") })
    #expect(try await !changed { live.noteActivity("anna") })
    // A szakasz a csatornáját is hordozza.
    #expect(adminPresenceSection(live: live, store: store).contains("data-feed=\""))
}

/// Utolsó belépés és bejelentkezett idő: a napló túléli az újraindítást, a kérések ideje percenként íródik ki.
@Test func loginLogKeepsLastSession() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-logins-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let log = LoginLog(file: file)
    log.signedIn("anna", now: start)
    log.seen("anna", now: start.addingTimeInterval(30))
    #expect(LoginLog(file: file).entry("anna")?.seen == start.timeIntervalSince1970)
    log.seen("anna", now: start.addingTimeInterval(3900))
    let reloaded = try #require(LoginLog(file: file).entry("anna"))
    #expect(reloaded.login == start.timeIntervalSince1970 && reloaded.duration == 3900 && reloaded.out == nil)
    log.signedOut("anna", now: start.addingTimeInterval(4000))
    #expect(LoginLog(file: file).entry("anna")?.out == true)
    #expect(loginDuration(3900) == "1 óra 5 perc" && loginDuration(20) == "1 percnél rövidebb" && loginDuration(90_000) == "1 nap 1 óra")
    log.forget("anna")
    #expect(LoginLog(file: file).entry("anna") == nil)
}
