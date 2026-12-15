import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes
import ThinkMcp

// Közös szerkesztés: kijelölés, munkamenetek, élő frissítés, vendégek.

@Test func exclusiveSelectionAndCableChanges() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-live-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main", "lab"])
    let a = User(name: "anna", role: .admin, passwordHash: "")
    let b = User(name: "bela", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: a)
    sheet.nodes = [Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0))]
    sheet = try store.update(path, worksheet: sheet, user: a)
    let eventLoop = MultiThreadedEventLoopGroup.singleton.next()
    func select(_ user: User, node: String?) throws -> LiveState {
        try live.presence(path, user: user, client: user.name, action: "select", node: node, since: nil, loop: eventLoop).0
    }
    _ = try store.manage(WorksheetPath(["main"]), operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: a, unlocks: [])
    let viewer = User(name: "viewer", role: .editor, passwordHash: "")
    _ = try live.presence(path, user: viewer, client: viewer.name, action: "view-select", node: "box", since: nil, loop: eventLoop)
    let first = try select(a, node: "box")
    #expect(first.participants.map(\.name) == ["anna", "viewer"])
    #expect(first.participants.last?.node == "box" && first.participants.last?.viewing == true)
    let poll = try #require(try live.presence(path, user: a, client: a.name, action: "poll", node: nil,
                                             since: first.version, loop: eventLoop).1)
    let both = try select(b, node: nil)
    try await poll.get()
    #expect(Set(both.participants.map(\.color)).count == 3)
    #expect(throws: Abort.self) { try select(b, node: "box") }
    var moved = sheet
    moved.nodes[0].position.x = 40
    #expect(throws: Abort.self) { try live.update(path, sheet: moved, user: b, client: b.name) }
    #expect(throws: Abort.self) { try live.update(path, sheet: moved, user: b, client: nil) }
    #expect(throws: Abort.self) { try live.update(path, sheet: moved, user: b, client: a.name) }
    sheet.edges = [Connection(id: "wire", source: "box", target: ConnectionTarget(point: Point(x: 0, y: 50)), endArrow: false)]
    sheet = try live.update(path, sheet: sheet, user: b, client: b.name)
    sheet.edges[0].source = nil
    sheet.edges[0].sourcePoint = Point(x: 0, y: 10)
    sheet = try live.update(path, sheet: sheet, user: b, client: b.name)
    _ = try live.presence(path, user: a, client: a.name, action: "leave", node: nil, since: nil, loop: eventLoop)
    #expect(try select(b, node: "box").participants.first?.mine == true)
    sheet.nodes[0].position.x = 40
    #expect(try live.update(path, sheet: sheet, user: b, client: b.name).nodes[0].position.x == 40)
}

/// Kilépéskor a többiek várakozó lekérdezése összevonva, egyszer ébred (nem kilépésenként), az ezután érkező
/// lekérdezés pedig rögtön visszatér (a szoba változata azonnal új).
@Test func departuresWakeWaitersOnce() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-live-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main", "lab"])
    let a = User(name: "anna", role: .admin, passwordHash: "")
    _ = try store.open(path, user: a)
    let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    let loop = group.next()
    let users = ["anna", "bela", "cili", "dani", "edit"].map { User(name: $0, role: .admin, passwordHash: "") }
    var version = ""
    for user in users { version = try live.presence(path, user: user, client: user.name, action: "select", node: nil, since: nil, loop: loop).0.version }
    let waiting = try #require(try live.presence(path, user: users[0], client: users[0].name, action: "poll", node: nil, since: version, loop: loop).1)
    let started = ContinuousClock.now
    for user in users.dropFirst(2) { _ = try live.presence(path, user: user, client: user.name, action: "leave", node: nil, since: nil, loop: loop) }
    // A még nem várakozó résztvevő régi változattal rögtön választ kap (nincs várakozó jövője).
    #expect(try live.presence(path, user: users[1], client: users[1].name, action: "poll", node: nil, since: version, loop: loop).1 == nil)
    // Az időt a teljesülés pillanatában (az eseményhurkon) méri: a teljes tesztkörben az await folytatása késhet.
    final class Stamp: @unchecked Sendable { var at: ContinuousClock.Instant? }
    let woke = Stamp()
    waiting.whenComplete { _ in woke.at = .now }
    try await waiting.get()
    try await loop.submit {}.get()
    let waited = try #require(woke.at).duration(to: started) * -1
    #expect(waited >= .milliseconds(100) && waited < .seconds(5))
    let now = try live.presence(path, user: users[0], client: users[0].name, action: "poll", node: nil, since: nil, loop: loop).0
    #expect(now.participants.map(\.name).sorted() == ["anna", "bela"])
    try await group.shutdownGracefully()
}

@Test func sharedSessionCheckpoint() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-checkpoint-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["snapshot"])
    let user = User(name: "anna", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: user)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    func action(_ client: String, _ action: String, _ checkpoint: Int? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: client, action: action, node: nil, since: nil,
                          loop: loop, editing: client != "viewer", revision: sheet.revision, checkpointRevision: checkpoint).0
    }
    #expect(try action("viewer", "poll").checkpointRevision == nil)
    let initial = sheet
    _ = try action("first", "poll")
    sheet.title = "Piszkozat"
    sheet = try live.update(path, sheet: sheet, user: user, client: "first")
    #expect(try action("second", "poll").checkpointChanged)
    #expect(try action("second", "poll").checkpointRevision == initial.revision)
    _ = try action("second", "resign", initial.revision)
    sheet = try store.load(path, user: user)
    #expect(sheet.title == initial.title && sheet.resetRevision == sheet.revision)
    let restored = sheet.revision
    sheet.title = "Rögzített"
    sheet = try live.update(path, sheet: sheet, user: user, client: "first")
    let pinned = try action("first", "checkpoint", restored)
    #expect(!pinned.checkpointChanged)
    sheet.title = "Eldobott"
    sheet = try live.update(path, sheet: sheet, user: user, client: "second")
    #expect(throws: Abort.self) { try action("viewer", "resign", pinned.checkpointRevision) }
    #expect(throws: Abort.self) { try action("first", "resign", restored) }
    _ = try action("second", "resign", pinned.checkpointRevision)
    sheet = try store.load(path, user: user)
    #expect(sheet.title == "Rögzített")
    _ = try action("first", "leave")
    #expect(try action("second", "leave").checkpointRevision == nil)
    #expect(try action("new", "poll").checkpointRevision == sheet.revision)
}

@Test func testerSessions() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-testers-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root, testMode: true)
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let first = try await get(browser, "/")
        let second = try await get(browser, "/")
        #expect(first.body.string.contains("Tester1") && second.body.string.contains("Tester2"))
        let cookie = try cookie(first)
        let csrf = try attribute("data-csrf=\"", in: first.body.string)
        let created = try await browser.sendRequest(.POST, "/api/subworksheet/proba", headers: ["Cookie": cookie, "X-CSRF-Token": csrf])
        #expect(created.status == .ok)
        let page = try await get(browser, "/proba/", headers: ["Cookie": cookie])
        #expect(page.status == .ok && page.body.string.contains("data-user=\"Tester1\""))
        #expect(page.body.string.contains("data-role=\"admin\""))
        #expect(try store.allUsers().isEmpty)
    }
}

@Test func publishedProjectsAndViewerChangesWakeOpenPages() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-live-pages-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    let hash = try Bcrypt.hash(password, cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "member", role: .editor, passwordHash: hash)
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["live-project"])
    let child = try WorksheetPath(["live-project", "child"])
    _ = try store.open(child, user: admin)

    func watchURL(_ page: TestingHTTPResponse) throws -> String {
        let html = page.body.string
        let id = try attribute(#"name="thinknodes-updates" data-id=""#, in: html)
        let version = try attribute(#"data-id=""# + id + #"" content=""#, in: html)
        return "/api/page-changes/" + id + "?since=" + version
    }

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let administrator = try await login(browser, name: "admin", password: password, path: project.url)
        let loginForm = try await get(browser, "/login")
        let loginCookie = try cookie(loginForm)
        let loginToken = try attribute(#"name="csrf" value=""#, in: loginForm.body.string)
        let memberLogin = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": loginCookie]) { request in
            try request.content.encode(Credentials(name: "member", password: password, csrf: loginToken), as: .urlEncodedForm)
        }
        let memberCookie = try cookie(memberLogin)
        let guestHome = try await get(browser, "/")
        let memberHome = try await get(browser, "/", headers: ["Cookie": memberCookie])
        #expect(!guestHome.body.string.contains("href=\"/live-project/?map\""))
        #expect(!memberHome.body.string.contains("href=\"/live-project/?map\""))

        let homeWatch = try watchURL(guestHome)
        async let homeEvent = get(browser, homeWatch)
        let published = try await browser.sendRequest(.POST, "/api/document/" + project.url, headers: [
            "Cookie": administrator.cookie, "X-CSRF-Token": administrator.csrf,
        ]) { request in
            try request.content.encode(DocumentAction(scope: "project", action: "mode", value: "public"))
        }
        #expect(published.status == .ok)
        let notice = try await homeEvent
        #expect(notice.status == .ok && !homeWatch.hasSuffix(notice.body.string))
        let freshGuest = try await get(browser, "/")
        let freshMember = try await get(browser, "/", headers: ["Cookie": memberCookie])
        #expect(freshGuest.body.string.contains("href=\"/live-project/?map\""))
        #expect(freshMember.body.string.contains("href=\"/live-project/?map\""))

        // A mappa oldaltérképe az almappa lapjának mentésére ébred.
        let projectPage = try await get(browser, "/" + project.folderURL + "/?map")
        let projectWatch = try watchURL(projectPage)
        async let projectEvent = get(browser, projectWatch)
        var changed = try store.load(child, user: admin)
        changed.title = "Élő előnézet"
        #expect(try await save(browser, path: child.url, worksheet: changed, session: administrator).status == .ok)
        let parentNotice = try await projectEvent
        #expect(parentNotice.status == .ok && !projectWatch.hasSuffix(parentNotice.body.string))
        // A mappa oldaltérképén a fa kártyája is az új címet mutatja.
        #expect(try await get(browser, "/" + project.folderURL + "/?map").body.string.contains("Élő előnézet"))
    }
}

/// Publikus projektben a vendég olvas, de nem ír: sem mentés, sem új lap.
@Test func publicGuestReadsButCannotEdit() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-guest-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["project"])
    let folder = try WorksheetPath(["project", "folder"])
    let draft = try store.open(folder, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let page = try await get(browser, "/" + folder.url + "/")
        #expect(page.status == .ok && page.body.string.contains("data-readonly=\"true\""))
        let session = (cookie: try cookie(page), csrf: try attribute("data-csrf=\"", in: page.body.string))
        let headers: HTTPHeaders = ["Cookie": session.cookie, "X-CSRF-Token": session.csrf]
        var edited = draft
        edited.title = "Vendég szerkesztése"
        #expect(try await save(browser, path: folder.url, worksheet: edited, session: session).status == .forbidden)
        #expect(try await browser.sendRequest(.POST, "/api/subworksheet/" + folder.url + "/new-page", headers: headers).status == .forbidden)
        #expect(try await browser.sendRequest(.POST, "/api/subworksheet/new-project", headers: headers).status == .unauthorized)
        #expect(try await remove(browser, path: project.url, session: session).status == .unauthorized)

        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "internal"), user: admin, unlocks: [])
        edited.revision += 1
        #expect(try await save(browser, path: folder.url, worksheet: edited, session: session).status == .forbidden)
    }
}

// Felhasználói színek: automatikus (a paletta szabad színeiből, fiókonként eltérő) vagy az admin által megadott #hex;
// a jelenlévők között a szín és az, hogy ki nem nézi éppen a lapot.
@Test func userColorsAndAwayPeers() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-colors-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    for name in ["anna", "bela", "cili"] { try store.setUser(name: name, role: .admin, passwordHash: "x") }
    let automatic = try ["anna", "bela", "cili"].map { try #require(try store.user(named: $0)?.color) }
    #expect(Set(automatic).count == 3 && automatic.allSatisfy(userPalette.contains))
    try store.assignColor("#ABCDEF", to: "bela")
    #expect(try store.user(named: "bela")?.color == "#abcdef")
    #expect(throws: Abort.self) { try store.assignColor("red", to: "bela") }
    #expect(throws: Abort.self) { try store.assignColor("#123456", to: "nincs") }
    try store.assignColor(userPalette[0], to: "cili")
    #expect(try store.user(named: "anna")?.color != userPalette[0])
    try store.savePreferences(UserPreferences(snap: true), for: "bela")
    #expect(try store.user(named: "bela")?.color == "#abcdef")
    // A kurzormegosztás a fiókhoz kötődik: csak a kikapcsolás tárolódik (a bekapcsolt az alap).
    try store.savePreferences(UserPreferences(cursorShare: false), for: "bela")
    #expect(try store.settings().preferences?["bela"]?.cursorShare == false)
    try store.savePreferences(UserPreferences(cursorShare: true), for: "bela")
    #expect(try store.settings().preferences?["bela"]?.cursorShare == nil)
    // Megjeleníthető név (Fiókom): a szóközök összevonva; a beállítások mentése nem írja felül; üres vagy a
    // felhasználónévvel azonos = nincs; túl hosszú: hiba.
    try store.assignDisplayName("  Kiss   Béla\n", to: "bela")
    #expect(try store.user(named: "bela")?.displayName == "Kiss Béla")
    try store.savePreferences(UserPreferences(snap: false), for: "bela")
    #expect(try store.user(named: "bela")?.displayName == "Kiss Béla")
    #expect(throws: Abort.self) { try store.assignDisplayName(String(repeating: "x", count: WorksheetStore.displayNameLimit + 1), to: "bela") }
    #expect(throws: Abort.self) { try store.assignDisplayName("Valaki", to: "nincs") }
    try store.assignDisplayName("bela", to: "bela")
    #expect(try store.user(named: "bela")?.displayName == nil)
    try store.assignColor(nil, to: "bela")
    #expect(try store.user(named: "bela")?.color != "#abcdef")
    #expect(throws: Abort.self) { try store.assignAvatar(avatarCount + 1, to: "anna") }
    try store.assignAvatar(avatarCount, to: "anna")
    let avatars = try FileManager.default.contentsOfDirectory(atPath: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("../../Public/icons").standardized.path).filter { $0.hasPrefix("avatar-") }
    #expect(avatars.count == avatarCount)

    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main", "szinek"])
    let anna = try #require(try store.user(named: "anna")), cili = try #require(try store.user(named: "cili"))
    _ = try store.open(path, user: anna)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    func poll(_ user: User, away: Bool? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: user.name, action: "poll", node: nil, since: nil, loop: loop, away: away).0
    }
    _ = try poll(anna)
    let state = try poll(cili, away: true)
    #expect(state.participants.first { $0.name == "cili" }?.color == userPalette[0])
    #expect(state.participants.first { $0.name == "cili" }?.away == true)
    #expect(Set(state.participants.map(\.id)).count == 2 && !state.participants.contains { $0.id.isEmpty })
    #expect(state.participants.first { $0.name == "anna" }?.color == anna.color && state.participants.first { $0.name == "anna" }?.away == false)
    #expect(try poll(cili).participants.first { $0.name == "cili" }?.away == true)
    let back = try live.presence(path, user: cili, client: cili.name, action: "status", node: nil, since: nil, loop: loop, away: false).0
    #expect(back.participants.first { $0.name == "cili" }?.away == false)
}

// Előadás: egyszerre egy előadó; nem admin nem veheti át, admin igen; az előadó távozásával véget ér.
@Test func presentationOwnership() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-present-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main", "eloadas"])
    let anna = User(name: "anna", role: .editor, passwordHash: ""), bela = User(name: "bela", role: .editor, passwordHash: "")
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    _ = try store.open(path, user: admin)
    _ = try store.manage(WorksheetPath(["main"]), operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    func act(_ user: User, _ action: String, mode: String? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: user.name, action: action, node: nil, since: nil, loop: loop, mode: mode).0
    }
    _ = try act(bela, "poll")
    #expect(throws: Abort.self) { try act(anna, "present", mode: "slides") }
    let started = try act(anna, "present", mode: "forced")
    let annaID = try #require(started.participants.first { $0.name == "anna" }?.id)
    #expect(started.presentation?.presenter == annaID && started.presentation?.mode == "forced" && started.presentation?.name == "anna")
    #expect(throws: Abort.self) { try act(bela, "present", mode: "invite") }
    _ = try act(bela, "unpresent")
    #expect(try act(bela, "poll").presentation?.presenter == annaID)
    let takeover = try act(admin, "present", mode: "invite")
    #expect(takeover.presentation?.name == "admin" && takeover.presentation?.mode == "invite")
    _ = try act(admin, "leave")
    #expect(try act(bela, "poll").presentation == nil)
}

// Csevegés: csak bejelentkezve; az üzenet a projekt mappájában tárolódik (vele mozog), a szerző színével / avatarjával
// olvasható; törölni a szerző vagy admin tud; üres és túl hosszú üzenet nem megy.
@Test func projectChat() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-chat-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: "x")
    for name in ["anna", "bela"] { try store.setUser(name: name, role: .editor, passwordHash: "x") }
    let anna = try #require(try store.user(named: "anna")), bela = try #require(try store.user(named: "bela"))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["main", "beszelgetes"]), user: admin)
    _ = try store.manage(WorksheetPath(["main"]), operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    #expect(throws: Abort.self) { try store.chat(project: "main", user: nil) }
    #expect(throws: Abort.self) { try store.postChat(project: "main", text: "szia", user: nil) }
    #expect(throws: Abort.self) { try store.postChat(project: "main", text: "   ", user: anna) }
    #expect(throws: Abort.self) { try store.postChat(project: "main", text: String(repeating: "a", count: chatMessageLimit + 1), user: anna) }
    let first = try store.postChat(project: "main", text: "  Szia @bela!\nMásodik sor  ", user: anna)
    #expect(first.text == "Szia @bela!\nMásodik sor" && first.author == "anna" && first.color == anna.color)
    let second = try store.postChat(project: "main", text: "Helló", user: bela)
    #expect(try store.chat(project: "main", user: bela).map(\.id) == [first.id, second.id])
    #expect(throws: Abort.self) { try store.deleteChat(project: "main", id: first.id, user: bela) }
    try store.deleteChat(project: "main", id: second.id, user: bela)
    try store.deleteChat(project: "main", id: first.id, user: admin)
    #expect(try store.chat(project: "main", user: anna).isEmpty)
    _ = try store.postChat(project: "main", text: "Marad", user: anna)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("main/.chat.jsonl").path))
}

/// Tétlen foglalás és szakadt kapcsolat: a legalább `idleHold` ideje fogott dobozt, ha a gazdája azóta nem csinált semmit,
/// más átveheti (a régi gazda egyszer értesül); tevékenység után nem. A bezárult WebSocket után `disconnectGrace` idővel
/// (újracsatlakozás és lekérdezés nélkül) a résztvevő kiesik, a doboza felszabadul.
@Test func idleHoldsCanBeTakenAndDisconnectedPeersLeave() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-idle-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    // Bő tartalékkal (teljes tesztfuttatásnál, terhelés alatt a várakozások elhúzódnak – 400 ms-os foglalásnál és 150 ms
    // tartaléknál, majd 1,5 mp-es foglalásnál és 0,9 mp tartaléknál is ingadozott a teljes futásban): a foglalási idő
    // 3 mp; a tevékenység utáni ellenőrzés 1 mp-nél jön (2 mp tartalék), a tétlenség 3,6 mp-nél.
    live.idleHold = .milliseconds(3000)
    live.disconnectGrace = .milliseconds(300)
    let path = try WorksheetPath(["main", "idle"])
    let a = User(name: "anna", role: .admin, passwordHash: "")
    let b = User(name: "bela", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: a)
    sheet.nodes = [Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0)), Idea(id: "other", text: "Másik", position: Point(x: 300, y: 0))]
    sheet = try store.update(path, worksheet: sheet, user: a)
    let eventLoop = MultiThreadedEventLoopGroup.singleton.next()
    func act(_ user: User, _ action: String, node: String? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: user.name, action: action, node: node, since: nil, loop: eventLoop).0
    }
    _ = try act(a, "select", node: "box")
    _ = try act(b, "poll")
    // Friss foglalás: nem vehető át.
    #expect(throws: Abort.self) { try act(b, "select", node: "box") }
    // Tevékenység közben (a foglalási időn túl is) nem vehető át.
    try await Task.sleep(for: .milliseconds(2200))
    live.noteActivity(path, client: a.name)
    try await Task.sleep(for: .milliseconds(1000))
    #expect(throws: Abort.self) { try act(b, "select", node: "box") }
    // Tétlen: a többiek látják (idle), és átvehető.
    try await Task.sleep(for: .milliseconds(2600))
    let seen = try act(b, "poll")
    #expect(seen.participants.first { $0.name == "anna" }?.idle == true)
    let taken = try act(b, "select", node: "box")
    #expect(taken.participants.first { $0.name == "bela" }?.node == "box")
    #expect(taken.participants.first { $0.name == "anna" }?.node == nil)
    // A régi gazda egyszer értesül, és a dobozt már nem módosíthatja.
    let notice = try act(a, "poll")
    #expect(notice.participants.first { $0.mine }?.lost?.node == "box" && notice.participants.first { $0.mine }?.lost?.by == "bela")
    #expect(try act(a, "poll").participants.first { $0.mine }?.lost == nil)
    var moved = sheet
    moved.nodes[0].position.x = 40
    #expect(throws: Abort.self) { try live.update(path, sheet: moved, user: a, client: a.name) }

    // Szakadt kapcsolat: a türelmi idő után (újracsatlakozás és lekérdezés nélkül) kiesik, a doboza felszabadul.
    _ = try act(a, "select", node: "other")
    live.markDisconnected(path, client: a.name)
    #expect(throws: Abort.self) { try act(b, "select", node: "other") }
    try await Task.sleep(for: .milliseconds(600))
    let after = try act(b, "select", node: "other")
    #expect(!after.participants.contains { $0.name == "anna" })
    #expect(after.participants.first { $0.name == "bela" }?.node == "other")
    // A lap bezárása (1001-es zárás): azonnal távozik, türelmi idő nélkül; a doboza rögtön felszabadul.
    _ = try act(a, "select", node: "box")
    live.markGoingAway(path, client: a.name)
    let gone = try act(b, "select", node: "box")
    #expect(!gone.participants.contains { $0.name == "anna" } && gone.participants.first { $0.name == "bela" }?.node == "box")
}

/// Az AI ügynök (MCP, `client` nélküli mentés) és a kijelölés: a saját felhasználója kijelölését mindig átveszi (a gazda
/// egyszer értesül: `lost`, `agent`, `own`); más tevékeny kijelölésénél hibát kap, semmi nem mentődik, a gazda értesül
/// (`wanted`); tétlen foglalást átvesz (`lost`, `agent`). A nem AI-tól jövő, kliens nélküli mentést a kijelölés továbbra is
/// visszatartja.
@Test func mcpAgentTakesOwnAndIdleSelectionsOnly() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-agent-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    // Mint fent: 1,5 mp-es foglalási idő bő tartalékkal.
    live.idleHold = .milliseconds(1500)
    let path = try WorksheetPath(["main", "agent"])
    let a = User(name: "anna", role: .admin, passwordHash: "")
    let b = User(name: "bela", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: a)
    sheet.nodes = [Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0)), Idea(id: "other", text: "Másik", position: Point(x: 300, y: 0))]
    sheet = try store.update(path, worksheet: sheet, user: a)
    let eventLoop = MultiThreadedEventLoopGroup.singleton.next()
    func act(_ user: User, _ action: String, node: String? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: user.name, action: action, node: node, since: nil, loop: eventLoop).0
    }
    func moved(_ user: User, _ id: String) throws -> Worksheet {
        var board = try store.load(path, user: user, unlocks: [])
        board.nodes[try #require(board.nodes.firstIndex { $0.id == id })].position.x += 32
        return board
    }
    func agent(_ user: User, _ id: String) throws {
        _ = try live.save(path, sheet: try moved(user, id), user: user, client: nil, unlocks: [], ownSelections: false)
    }
    _ = try act(a, "select", node: "box")
    _ = try act(b, "select", node: "other")

    // Saját kijelölés: az AI azonnal átveszi, a gazda egyszer értesül.
    try agent(a, "box")
    let own = try act(a, "poll")
    let ownRow = try #require(own.participants.first { $0.mine })
    #expect(ownRow.node == nil && ownRow.lost?.node == "box" && ownRow.lost?.by == "anna" && ownRow.lost?.agent == true && ownRow.lost?.own == true)
    #expect(try act(a, "poll").participants.first { $0.mine }?.lost == nil)

    // Más tevékeny kijelölése: hiba, semmi nem mentődik, a gazda egyszer értesül, a doboz nála marad.
    let revision = try store.load(path, user: a, unlocks: []).revision
    #expect(throws: Abort.self) { try agent(a, "other") }
    #expect(try store.load(path, user: a, unlocks: []).revision == revision)
    let warned = try act(b, "poll")
    let warnedRow = try #require(warned.participants.first { $0.mine })
    #expect(warnedRow.node == "other" && warnedRow.wanted?.node == "other" && warnedRow.wanted?.by == "anna" && warnedRow.wanted?.agent == true)
    #expect(warnedRow.lost == nil)
    #expect(try act(b, "poll").participants.first { $0.mine }?.wanted == nil)
    // Nem AI-tól jövő, kliens nélküli mentés (pl. fájlfrissítés): a kijelölés visszatartja, értesítés nélkül.
    #expect(throws: Abort.self) { try live.update(path, sheet: try moved(a, "other"), user: a, client: nil) }
    #expect(try act(b, "poll").participants.first { $0.mine }?.wanted == nil)

    // Tétlen foglalás: az AI is átveszi, a gazda értesül (nem a saját AI-ja).
    try await Task.sleep(for: .milliseconds(1800))
    try agent(a, "other")
    let idle = try act(b, "poll")
    let idleRow = try #require(idle.participants.first { $0.mine })
    #expect(idleRow.node == nil && idleRow.lost?.node == "other" && idleRow.lost?.by == "anna" && idleRow.lost?.agent == true && idleRow.lost?.own == nil)
}

/// MCP `selections` / `request_selection`: a fogott doboz és a többes kijelölés látszik; a saját és a tétlen kijelölés
/// kérdés nélkül átjön, máshoz a gazda „Átadom” / „Nem” kérdést kap (`handover`), a hívás a válaszig (vagy lejáratig) vár.
@Test func agentSeesAndRequestsSelections() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-handover-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    // Terhelt gépen (párhuzamos tesztek) a lépések között is eltelhet idő: bő foglalási idő, és minden kérés előtt friss
    // tevékenység. (3 mp-cel a teljes körben előfordult, hogy a kérdés helyett a tétlen kijelölés jött át, 2026-12-13.)
    live.idleHold = .seconds(6)
    let path = try WorksheetPath(["main", "hand"])
    let a = User(name: "anna", role: .admin, passwordHash: "")
    var b = User(name: "bela", role: .admin, passwordHash: "")
    b.displayName = "Béla"
    var sheet = try store.open(path, user: a)
    sheet.nodes = ["x", "y", "z"].enumerated().map { Idea(id: $1, text: "Doboz " + $1, position: Point(x: Double($0) * 300, y: 0)) }
    sheet = try store.update(path, worksheet: sheet, user: a)
    let eventLoop = MultiThreadedEventLoopGroup.singleton.next()
    func act(_ user: User, _ action: String, node: String? = nil, nodes: [String]? = nil, handover: String? = nil, answer: Bool? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: user.name, action: action, node: node, since: nil, loop: eventLoop,
                          nodes: nodes, handover: handover, answer: answer).0
    }
    // A kérés a válaszig blokkol (élesben az MCP munkaszálán): a tesztben azonnal induló saját szálon fut (a közös
    // szálkészlet terhelt gépen másodpercekig késhet, addigra a kijelölés tétlen lenne).
    final class Asked: @unchecked Sendable {
        var value: McpHandover?
        let done = DispatchSemaphore(value: 0)
        func result() -> McpHandover? { done.wait(timeout: .now() + 25) == .success ? value : nil }
    }
    func asking(_ wait: TimeInterval) -> Asked {
        let asked = Asked()
        Thread.detachNewThread { asked.value = live.requestSelection(path, from: "bela", by: a, wait: wait); asked.done.signal() }
        return asked
    }
    _ = try act(a, "select", node: "x")
    _ = try act(b, "select", node: "y")
    _ = try act(b, "group", nodes: ["z", "nincs", "z"])

    // Lekérdezés: a fogott doboz és a többes kijelölés (a nem létező doboz és az ismétlés kiesik).
    let all = live.selections(project: "main", sheet: nil)
    #expect(all.count == 2)
    let bela = try #require(all.first { $0.user == "bela" })
    #expect(bela.box == "y" && bela.boxes == ["z"] && bela.display == "Béla" && bela.path.url == path.url)
    #expect(live.selections(project: "masik", sheet: nil).isEmpty)

    // Saját kijelölés: azonnal átjön, a gazda (a saját ablak) értesül.
    #expect(live.requestSelection(path, from: "anna", by: a, wait: 5) == .granted(boxes: ["x"], how: "own"))
    #expect(try act(a, "poll").participants.first { $0.mine }?.lost?.own == true)

    // Más tevékeny kijelölése: kérdés; „Nem” → elutasítva, a kijelölés marad.
    _ = try act(b, "group", nodes: ["z"])
    let declined = asking(20)
    var request: HandoverRequest?
    for _ in 0..<300 where request == nil && declined.value == nil {
        try await Task.sleep(for: .milliseconds(50))
        request = try act(b, "poll").participants.first { $0.mine }?.handover
    }
    let asked = try #require(request, "a kérés kérdés nélkül zárult: \(String(describing: declined.value))")
    #expect(asked.by == "anna" && asked.boxes == 2)
    _ = try act(b, "handover", handover: asked.id, answer: false)
    #expect(declined.result() == .declined)
    let kept = try #require(try act(b, "poll").participants.first { $0.mine })
    #expect(kept.node == "y" && kept.handover == nil)

    // „Átadom” → a foglalás és a többes kijelölés megszűnik, az AI módosíthat.
    _ = try act(b, "group", nodes: ["z"])
    let given = asking(20)
    request = nil
    for _ in 0..<300 where request == nil {
        try await Task.sleep(for: .milliseconds(50))
        request = try act(b, "poll").participants.first { $0.mine }?.handover
    }
    _ = try act(b, "handover", handover: try #require(request).id, answer: true)
    #expect(given.result() == .granted(boxes: ["y", "z"], how: "given"))
    #expect(try act(b, "poll").participants.first { $0.mine }?.node == nil)
    #expect(live.selections(project: "main", sheet: path).first { $0.user == "bela" }?.boxes == [])
    var board = try store.load(path, user: a, unlocks: [])
    board.nodes[1].text = "AI"
    _ = try live.save(path, sheet: board, user: a, client: nil, unlocks: [], ownSelections: false)
    // A régi kérésre adott válasz már nem érvényes.
    #expect(throws: Abort.self) { try act(b, "handover", handover: try #require(request).id, answer: true) }

    // Nincs válasz: lejár, a kérdés eltűnik.
    _ = try act(b, "select", node: "y")
    #expect(live.requestSelection(path, from: "bela", by: a, wait: 1) == .timeout)
    #expect(try act(b, "poll").participants.first { $0.mine }?.handover == nil)
    // Tétlen kijelölés: kérdés nélkül átjön.
    try await Task.sleep(for: .milliseconds(6300))
    #expect(live.requestSelection(path, from: "bela", by: a, wait: 5) == .granted(boxes: ["y"], how: "idle"))
    // Akinek nincs kijelölése.
    #expect(live.requestSelection(path, from: "bela", by: a, wait: 5) == .nothing)
    #expect(live.requestSelection(path, from: "senki", by: a, wait: 5) == .nothing)
}

/// Az oldaltérkép nézője is a projekt jelenlévője (Felhasználók szekció): név szerint egyszer, a vendég csak számként;
/// kijelentkezéskor kikerül.
@Test func sitemapVisitorsArePresentInTheProject() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-visit-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: "x")
    try store.setUser(name: "anna", role: .editor, passwordHash: "x")
    let anna = try #require(try store.user(named: "anna"))
    let live = Collaboration(store: store)
    live.visit(project: "proj", client: "a1", user: anna, color: "#123456", avatar: 3, leaving: false)
    live.visit(project: "proj", client: "a2", user: anna, color: "#123456", avatar: 3, leaving: false)
    live.visit(project: "proj", client: "g1", user: nil, color: "#888888", avatar: 1, leaving: false)
    live.visit(project: "masik", client: "b1", user: anna, color: "#123456", avatar: 3, leaving: false)
    var people = live.projectPeople("proj")
    #expect(people.users.map(\.name) == ["anna"] && people.users.first?.avatar == 3 && people.guests == 1)
    // Ugyanaz a vendég (munkamenet) két lapfülön egyszer számít.
    live.visit(project: "proj", client: "g2", user: nil, color: "#888888", avatar: 1, leaving: false, session: "s1")
    live.visit(project: "proj", client: "g3", user: nil, color: "#888888", avatar: 1, leaving: false, session: "s1")
    #expect(live.projectPeople("proj").guests == 2)
    live.visit(project: "proj", client: "g2", user: nil, color: "#888888", avatar: 1, leaving: true, session: "s1")
    live.visit(project: "proj", client: "g3", user: nil, color: "#888888", avatar: 1, leaving: true, session: "s1")
    // Szkript nélküli néző: a lapletöltéskor felvett helyét a szkriptes jelentkezés kiváltja (nem marad kettő).
    live.visit(project: "proj", client: Collaboration.pageClient("s2"), user: anna, color: "#123456", avatar: 3, leaving: false, folder: "x", session: "s2")
    #expect(live.projectPeople("proj").users.first?.places.count == 3)
    live.visit(project: "proj", client: "a3", user: anna, color: "#123456", avatar: 3, leaving: false, folder: "x", session: "s2")
    #expect(live.projectPeople("proj").users.first?.places.count == 3)
    live.visit(project: "proj", client: "a3", user: anna, color: "#123456", avatar: 3, leaving: true, session: "s2")
    // A helyek (lapfülenként): az oldaltérkép mappája és a Chat oldal; a háttérben lévő hely és a csak háttérben lévő személy.
    #expect(people.users.first?.places.count == 2 && people.users.first?.away == false)
    live.visit(project: "proj", client: "a1", user: anna, color: "#123456", avatar: 3, leaving: false, away: true, folder: "sub")
    live.visit(project: "proj", client: "a2", user: anna, color: "#123456", avatar: 3, leaving: false, away: true, view: "chat")
    people = live.projectPeople("proj")
    #expect(Set(people.users.first?.places.map(\.label) ?? []) == ["Oldaltérkép: sub (háttérben)", "Chat oldal (háttérben)"] && people.users.first?.away == true)
    live.visit(project: "proj", client: "g1", user: nil, color: "#888888", avatar: 1, leaving: true)
    people = live.projectPeople("proj")
    #expect(people.guests == 0 && people.users.count == 1)
}

@Test func sheetRenameUpdatesLinksPointingToIt() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sheet-rename-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["proj"])
    var main = try store.open(project, user: admin)
    let other = try WorksheetPath(folder: ["proj"], sheet: "masik", main: false)
    _ = try store.open(other, user: admin)
    main.nodes = [
        Idea(id: "rel", text: "Relatív", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "masik")),
        Idea(id: "abs", text: "Abszolút", position: Point(x: 0, y: 100), link: NodeLink(kind: .sheet, target: "/proj/masik")),
        Idea(id: "folder", text: "Mappa", position: Point(x: 0, y: 200), link: NodeLink(kind: .sheet, target: "/proj")),
    ]
    _ = try store.update(project, worksheet: main, user: admin)

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let renamed = try await browser.sendRequest(.POST, "/api/document/" + other.url, headers: [
            "Cookie": session.cookie, "X-CSRF-Token": session.csrf,
        ]) { request in
            try request.content.encode(DocumentAction(scope: "sheet", action: "rename", value: "Új lap"))
        }
        #expect(renamed.status == .ok && renamed.body.string.contains("uj_lap"))
        let links = Dictionary(uniqueKeysWithValues: try store.load(project, user: admin).nodes.map { ($0.id, $0.link?.target ?? "") })
        #expect(links == ["rel": "uj_lap", "abs": "/proj/uj_lap", "folder": "/proj"])
    }
}

/// Oldaltérkép 2. lépés: publikus projektben a vendég a szerkesztőt csak olvasható módban kapja,
/// és a mentése elutasítódik; a tag szerkeszt.
@Test func guestsOpenPublicSheetsReadOnly() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-readonly-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    let hash = try Bcrypt.hash(password, cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "member", role: .editor, passwordHash: hash)
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["nyilt"])
    var sheet = try store.open(project, user: admin)
    sheet.nodes = [Idea(id: "a", text: "Doboz", position: Point(x: 0, y: 0))]
    sheet = try store.update(project, worksheet: sheet, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "member"), user: admin, unlocks: [])
    _ = try store.open(try WorksheetPath(["zart"]), user: admin)

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        // Vendég: a szerkesztő megnyílik, csak olvashatóan.
        let page = try await get(browser, "/nyilt/")
        #expect(page.status == .ok)
        #expect(page.body.string.contains("data-readonly=\"true\""))
        // A lap címe (`?page=`) is a szerkesztőbe visz (nem az oldaltérképre).
        let address = try await get(browser, "/nyilt/?page=nyilt")
        #expect(address.status == .ok && address.body.string.contains("data-readonly=\"true\""))
        // A csak olvasható szerkesztő megkapja az okot (a ráhúzott fájl elutasításának üzenetéhez).
        #expect(page.body.string.contains("data-readonly-reason=\"Belépés nélkül ezt a projektet csak olvashatod"))
        // A vendég mentése elutasítódik.
        let guest = (cookie: try cookie(page), csrf: try attribute("data-csrf=\"", in: page.body.string))
        // A vendég feltöltése is, érthető okkal.
        let upload = try await browser.sendRequest(.POST, "/api/attachment/nyilt?name=kep.txt", headers: [
            "Cookie": guest.cookie, "X-CSRF-Token": guest.csrf, "Content-Type": "application/octet-stream"]) { request in
            request.body = ByteBuffer(string: "tartalom")
        }
        #expect(upload.status == .forbidden && upload.body.string.contains("Belépés nélkül ezt a projektet csak olvashatod"))
        // Az oldaltérkép is hordozza az okot (ráhúzásnál ezt látja); feltöltés gomb és feltöltési célpont nincs.
        let map = try await get(browser, "/nyilt/?map", headers: ["Cookie": guest.cookie])
        #expect(map.body.string.contains("data-upload-denied=\"Belépés nélkül") && !map.body.string.contains("upload-open") && !map.body.string.contains("data-upload=\"true\""))
        var changed = sheet
        changed.nodes[0].text = "Vendég írta"
        let saved = try await save(browser, path: project.url, worksheet: changed, session: guest)
        #expect(saved.status == .forbidden)
        #expect(try store.load(project, user: admin).nodes.first?.text == "Doboz")
        // Nem publikus projekt vendégként: belépés kell.
        let closed = try await get(browser, "/zart/")
        #expect(closed.headers.first(name: .location)?.hasPrefix("/login") == true)
        // A tag szerkeszti.
        let member = try await login(browser, name: "member", password: password, path: project.url)
        let memberPage = try await get(browser, "/nyilt/", headers: ["Cookie": member.cookie])
        #expect(memberPage.body.string.contains("data-readonly=\"false\""))
        #expect(try await save(browser, path: project.url, worksheet: changed, session: member).status == .ok)
    }
}

/// Az élő weboldal átmeneti kerete (docs/web-elo-ablak-plan.md 5.9): alak.
@Test func liveWebFramesAreValidatedAndRestricted() throws {
    #expect(WebLiveFrame(#"{"webPreview":"/demo/prezi.web/","version":"1764600000000"}"#) == nil, "előnézet-értesítés már nincs")
    let navigation = try #require(WebLiveFrame(#"{"webNav":"doboz1","path":"/demo/prezi.web/masik.html","scroll":[0,420]}"#))
    #expect(navigation.message.contains("masik.html"))
    // A fogó szerkesztő is küldheti (élő görgetés szinkron): a szerver a dobozt és a fajtát látja.
    #expect(navigation.node == "doboz1" && navigation.navigation && !navigation.resync)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","scroll":[0,10]}"#) != nil)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","path":"https://example.com/","scroll":[0,0]}"#) == nil)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","path":"//example.com/x.web","scroll":[0,0]}"#) == nil)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","path":"/demo/prezi.web/../../titok","scroll":[0,0]}"#) == nil)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","path":"/demo/prezi.web/","scroll":[0,200000]}"#) == nil)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","path":"/demo/prezi.web/","scroll":[0]}"#) == nil)
    #expect(WebLiveFrame(#"{"scroll":true,"node":"n","x":1,"y":2}"#) == nil)
    // Elemhez kötött görgetés és újraszinkronizálás (előadás).
    let anchored = try #require(WebLiveFrame(##"{"webNav":"doboz1","path":"/demo/prezi.web/","scroll":[0,420],"at":{"selector":"#resz","offset":-12.5},"resync":true}"##))
    #expect(anchored.message.contains("#resz") && anchored.message.contains("resync"))
    #expect(anchored.resync)
    #expect(WebLiveFrame(#"{"webNav":"doboz1","scroll":[0,1],"at":{"selector":"","offset":0}}"#) == nil)
    // Az előadó művelete: kattintás, mező értéke, billentyű; ismeretlen fajta és hibás alak nem megy tovább.
    let click = try #require(WebLiveFrame(##"{"webAct":"doboz1","kind":"click","selector":"#gomb","point":[0.5,0.25]}"##))
    #expect(click.node == "doboz1" && !click.navigation, "művelet csak az előadótól")
    #expect(WebLiveFrame(#"{"webAct":"doboz1","kind":"input","selector":"input[name=\"q\"]","value":"szöveg","checked":false}"#) != nil)
    #expect(WebLiveFrame(#"{"webAct":"doboz1","kind":"key","key":"ArrowRight","code":"ArrowRight","mods":[false,false,false,false]}"#) != nil)
    #expect(WebLiveFrame(##"{"webAct":"doboz1","kind":"click","selector":"#gomb","point":[2,0]}"##) == nil)
    #expect(WebLiveFrame(##"{"webAct":"doboz1","kind":"eval","selector":"#gomb"}"##) == nil)
    #expect(WebLiveFrame(#"{"webAct":"Rossz Doboz","kind":"key","key":"a","code":"KeyA","mods":[false,false,false,false]}"#) == nil)
}

/// Élő weboldal követése előadás nélkül (docs/web-kovetes-prezentacio-nelkul-plan.md): ki küldhet, és mit kap a később érkező.
@Test func liveWebActsFollowTheHolder() throws {
    func act(_ selector: String, path: String = "/demo/prezi.web/") throws -> WebLiveFrame {
        try #require(WebLiveFrame(##"{"webAct":"doboz1","path":"\##(path)","kind":"click","selector":"\##(selector)","point":[0.5,0.5]}"##))
    }
    func input(_ value: String) throws -> WebLiveFrame {
        try #require(WebLiveFrame(##"{"webAct":"doboz1","path":"/demo/prezi.web/","kind":"input","selector":"#nev","value":"\##(value)","checked":false}"##))
    }
    func nav(_ path: String, extra: String = "") throws -> WebLiveFrame {
        try #require(WebLiveFrame(#"{"webNav":"doboz1","path":"\#(path)","scroll":[0,40]\#(extra)}"#))
    }
    let click = try act("#gomb"), typed = try input("Anna")
    #expect(click.allowed(presenter: false, viewing: false, holds: true))
    #expect(click.allowed(presenter: true, viewing: false, holds: false))
    #expect(!click.allowed(presenter: false, viewing: false, holds: false), "aki nem fogja a dobozt")
    #expect(!click.allowed(presenter: false, viewing: true, holds: true), "csak néző")
    #expect(!click.allowed(presenter: false, viewing: false, holds: false, left: .milliseconds(100)))
    #expect(typed.allowed(presenter: false, viewing: false, holds: false, left: .milliseconds(100)), "a mező utolsó értéke elengedés után")
    #expect(!typed.allowed(presenter: false, viewing: false, holds: false, left: .milliseconds(100), taken: true))
    #expect(!typed.allowed(presenter: false, viewing: false, holds: false, left: .seconds(2)))
    #expect(try input(String(repeating: "x", count: 1000)).field == "input #nev", "hosszú mezőérték")
    #expect(WebLiveFrame(##"{"webAct":"doboz1","path":"//mas.hu/a.web/","kind":"click","selector":"#g","point":[0,0]}"##) == nil)

    var log = WebLog()
    log.record(click)
    #expect(log.page == "/demo/prezi.web/" && log.acts.count == 1)
    log.record(try input("A")); log.record(try input("An")); log.record(typed)
    #expect(log.acts.count == 2, "mezőnként az utolsó érték")
    log.record(try nav("/demo/prezi.web/"))
    struct Message: Decodable { struct Act: Decodable { let kind: String; let value: String? }
        let webLog: String; let path: String; let scroll: [Double]; let acts: [Act]; let partial: Bool? }
    let message = try JSONDecoder().decode(Message.self, from: Data(try #require(log.message(node: "doboz1")).utf8))
    #expect(message.webLog == "doboz1" && message.scroll == [0, 40] && message.acts.map(\.kind) == ["click", "input"] && message.acts.last?.value == "Anna")
    log.record(try nav("/demo/prezi.web/", extra: #","resync":true"#))
    #expect(log.acts.count == 2, "az újraszinkronizálás nem törli")
    log.record(try nav("/demo/prezi.web/", extra: #","fresh":true"#))
    #expect(log.acts.isEmpty && log.bytes == 0, "elölről indult oldal")
    log.record(click); log.record(try nav("/demo/prezi.web/masik.html"))
    #expect(log.acts.isEmpty && log.page.hasSuffix("masik.html"))
    func scroll(_ top: Int) throws -> WebLiveFrame {
        try #require(WebLiveFrame(##"{"webAct":"doboz1","path":"/demo/prezi.web/masik.html","kind":"scroll","selector":"#lista","to":[0,\##(top)]}"##))
    }
    for top in [10, 20, 30] { log.record(try scroll(top)) }
    #expect(log.acts.count == 1 && log.acts[0].message.contains("30"), "belső görgetésből az utolsó hely")
    #expect(WebLiveFrame(##"{"webAct":"doboz1","kind":"scroll","selector":"#lista","to":[0,-5]}"##) == nil)
    #expect(WebLiveFrame(##"{"webAct":"doboz1","kind":"scroll","to":[0,5]}"##) == nil)
    log.forgetActs()
    #expect(log.acts.isEmpty && log.bytes == 0 && log.page.hasSuffix("masik.html"), "saját állapot: a hely marad")
    for index in 0...WebLog.limit { log.record(try act("#g\(index)", path: "/demo/prezi.web/masik.html")) }
    #expect(log.partial && log.acts.isEmpty && log.bytes == 0)
    #expect(log.message(node: "doboz1")?.contains(#""partial":true"#) == true)
}

/// Frissítés előtti leállás (RestartNotice): a várakozó hosszú lekérdezés azonnal válaszol `restarting`-gal, újabb nem
/// vár; a szerkesztő mentése még átmegy, és a `ready` után a szerver nem vár tovább rá. A néző nem számít.
@Test func restartNoticeWaitsForEditors() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-restart-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main", "restart"])
    let anna = User(name: "anna", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: anna)
    sheet.nodes = [Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0))]
    sheet = try store.update(path, worksheet: sheet, user: anna)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    #expect(!live.announceRestart())   // nincs kire várni
    let fresh = Collaboration(store: store)
    let first = try fresh.presence(path, user: anna, client: "editor", action: "poll", node: nil, since: nil, loop: loop, editing: true).0
    #expect(first.server == fresh.instance && first.restarting == nil)
    let latest = try fresh.presence(path, user: anna, client: "viewer", action: "poll", node: nil, since: nil, loop: loop).0
    let waiting = try #require(try fresh.presence(path, user: anna, client: "editor", action: "poll", node: nil,
                                                  since: latest.version, loop: loop, editing: true).1)
    #expect(fresh.announceRestart())
    try await waiting.get()
    let during = try fresh.presence(path, user: anna, client: "editor", action: "poll", node: nil, since: latest.version, loop: loop, editing: true)
    #expect(during.0.restarting == true && during.1 == nil)
    #expect(!fresh.restartSettled())
    sheet.nodes[0].position.x = 40
    _ = try fresh.update(path, sheet: sheet, user: anna, client: "editor")
    _ = try fresh.presence(path, user: anna, client: "editor", action: "ready", node: nil, since: nil, loop: loop)
    #expect(fresh.restartSettled())
    #expect(try store.load(path, user: anna).nodes[0].position.x == 40)
    #expect(Collaboration(store: store).instance != fresh.instance)
}

/// Éppen húzott vonal (WireFrame): alak, továbbítás a küldő azonosítójával és színével.
@Test func wireFramesAreValidatedAndRelayed() throws {
    func frame(_ text: String) -> WireFrame? { try? JSONDecoder().decode(WireFrame.self, from: Data(text.utf8)) }
    let drawn = try #require(frame(#"{"wi":true,"fr":{"n":"a1"},"to":{"p":[10.5,-20]}}"#))
    #expect(drawn.isValid)
    let relay = try #require(drawn.relay())
    let relayed = relay("c1", "#ff0000")
    #expect(relayed.contains(#""wi":"c1""#) && relayed.contains("#ff0000") && relayed.contains("10.5"))
    #expect(frame(##"{"wi":true,"fr":{"n":"w","an":"#cim","at":[0.5,0.5]},"to":{"n":"b"}}"##)?.isValid == true)
    #expect(frame(#"{"wi":true,"fr":{"n":"a1"}}"#)?.isValid == false, "a másik vég hiányzik")
    #expect(frame(#"{"wi":true,"e":"e-1","fr":{"n":"a1"},"to":{"n":"b"}}"#)?.isValid == true)
    #expect(frame(#"{"wi":true,"e":"E 1","fr":{"n":"a1"},"to":{"n":"b"}}"#)?.isValid == false)
    #expect(frame(#"{"wi":true,"fr":{"p":[0,1]},"to":{"p":[0,200000]}}"#)?.isValid == false)
    #expect(frame(#"{"wi":true,"fr":{"n":"a1","at":[2,0]},"to":{"p":[0,0]}}"#)?.isValid == false)
    #expect(frame(##"{"wi":true,"fr":{"p":[0,0],"an":"#x"},"to":{"p":[0,0]}}"##)?.isValid == false)
    let ended = try #require(frame(#"{"wi":false}"#))
    let endRelay = try #require(ended.relay())
    #expect(ended.isValid)
    #expect(endRelay("c1", "#000").contains(#""x":true"#))
    #expect(frame(#"{"wi":true,"e":"e1","sp":[5,6],"fr":{"n":"a1"},"to":{"n":"b"}}"#)?.isValid == true)
    #expect(frame(#"{"wi":true,"sp":[5,6],"fr":{"n":"a1"},"to":{"n":"b"}}"#)?.isValid == false, "split vonal nélkül")
    let committed = try #require(frame(#"{"wi":false,"cm":true}"#)?.relay())
    #expect(committed("c1", "#000").contains(#""cm":true"#))
}

/// Módosításalapú szinkron, 2. fázis (docs/szinkron-modositasok-plan.md): a mentés különbsége a szobanaplóba kerül, a
/// lemaradt kliens onnan pótol; a mentés csak a WebSocket nélküli résztvevő hosszú lekérdezését ébreszti, a jelenlét
/// változata nem változik; visszaállításnál a napló megszakad.
@Test func savesAreLoggedAsPatchesForCatchUp() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-patchlog-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["naplo"])
    let user = User(name: "anna", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: user)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    func poll(_ client: String, since: String? = nil) throws -> (LiveState, EventLoopFuture<Void>?) {
        try live.presence(path, user: user, client: client, action: "poll", node: nil, since: since, loop: loop, editing: true)
    }
    let first = sheet.revision
    // Mentés előtt: a mostani sorszámnál nincs pótolnivaló, régebbinél a teljes lap kell (410).
    #expect(try live.changes(path, since: first, user: user).patches.isEmpty)
    #expect(throws: Abort.self) { try live.changes(path, since: first - 1, user: user) }
    _ = try poll("a")
    let joined = try poll("b").0
    let initial = sheet
    sheet.nodes = [Idea(id: "egy", text: "Egy", position: Point(x: 0, y: 0))]
    sheet = try live.update(path, sheet: sheet, user: user, client: "a")
    // A WebSocket nélküli „b” hosszú lekérdezése a mentésre visszatér; a jelenlét változata marad.
    let waiting = try #require(try poll("b", since: joined.version).1)
    sheet.nodes[0].position = Point(x: 64, y: 32)
    sheet.title = "Új cím"
    sheet = try live.update(path, sheet: sheet, user: user, client: "a")
    try await waiting.get()
    let after = try poll("b").0
    #expect(after.version == joined.version && after.revision == sheet.revision)
    let all = try live.changes(path, since: first, user: user)
    #expect(all.revision == sheet.revision)
    #expect(all.patches.map(\.from) == [first, first + 1] && all.patches.map(\.rev) == [first + 1, first + 2])
    #expect(all.patches[0].nodes.map(\.id) == ["egy"] && all.patches[0].sheet == nil)
    #expect(all.patches[1].nodes.first?.position == Point(x: 64, y: 32) && all.patches[1].sheet?.title == "Új cím")
    // A különbségek sorban alkalmazva a mentett lapot adják.
    var rebuilt = all.patches.reduce(initial) { $1.applied(to: $0) }
    rebuilt.revision = sheet.revision
    #expect(rebuilt == sheet)
    // Részleges pótlás, naprakész kliens, ismeretlen sorszám.
    #expect(try live.changes(path, since: first + 1, user: user).patches.map(\.rev) == [first + 2])
    #expect(try live.changes(path, since: sheet.revision, user: user).patches.isEmpty)
    #expect(throws: Abort.self) { try live.changes(path, since: first - 1, user: user) }
    #expect(throws: Abort.self) { try live.changes(path, since: sheet.revision + 1, user: user) }
    // A szétküldött keret a különbséget viszi, oda-vissza egyezően.
    struct Frame: Decodable { let patch: WorksheetPatch }
    let frame = try #require(Collaboration.patchFrame(all.patches[1]))
    #expect(try JSONDecoder().decode(Frame.self, from: Data(frame.utf8)).patch == all.patches[1])
    // Belső író (kliens nélkül, pl. MCP): ugyanúgy a naplóba kerül.
    sheet.nodes.append(Idea(id: "ketto", text: "Kettő", position: Point(x: 300, y: 0)))
    sheet = try live.update(path, sheet: sheet, user: user, client: nil)
    #expect(try live.changes(path, since: first, user: user).patches.count == 3)
    // Visszaállítás: a napló megszakad, a jelenlét változata is új (mindenki a teljes lapot tölti le).
    let before = sheet.revision
    var restored = initial
    restored.revision = sheet.revision
    sheet = try live.update(path, sheet: restored, user: user, client: nil, restoring: true)
    #expect(sheet.resetRevision == sheet.revision)
    #expect(throws: Abort.self) { try live.changes(path, since: before, user: user) }
    #expect(try live.changes(path, since: sheet.revision, user: user).patches.isEmpty)
    #expect(try poll("b").0.version != joined.version)
    // A visszaállítás utáni mentés új láncot kezd.
    sheet.title = "Folytatás"
    let resumed = sheet.revision
    sheet = try live.update(path, sheet: sheet, user: user, client: "a")
    #expect(try live.changes(path, since: resumed, user: user).patches.map(\.rev) == [sheet.revision])
    // A szoba bezárásával a napló megszűnik.
    _ = try live.presence(path, user: user, client: "a", action: "leave", node: nil, since: nil, loop: loop)
    _ = try live.presence(path, user: user, client: "b", action: "leave", node: nil, since: nil, loop: loop)
    #expect(throws: Abort.self) { try live.changes(path, since: resumed, user: user) }
    #expect(try live.changes(path, since: sheet.revision, user: user).patches.isEmpty)
}

/// A pótlás-végpont (`GET /api/worksheet-changes/…?since=`): jogosultság, mint a lap letöltésénél; 410, ha a napló nem ér vissza.
@Test func worksheetChangesEndpoint() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-changes-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    var sheet = try store.open(try WorksheetPath(["zart"]), user: admin)
    let first = sheet.revision
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: "zart")
        let client = String(repeating: "a", count: 32)
        let headers: HTTPHeaders = ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "X-Worksheet-Client": client]
        struct Poll: Content { var action = "poll"; var editing = true }
        let joined = try await browser.sendRequest(.POST, "/api/presence/\(sheetURL("zart"))", headers: headers) { try $0.content.encode(Poll()) }
        verify(joined.status == .ok, "\(joined.status)")
        sheet.nodes = [Idea(id: "egy", text: "Egy", position: Point(x: 0, y: 0))]
        var saveHeaders = headers
        saveHeaders.add(name: "If-Match", value: "\"\(sheet.revision)\"")
        let saved = try await browser.sendRequest(.PUT, "/api/worksheet/\(sheetURL("zart"))", headers: saveHeaders) { try $0.content.encode(sheet) }
        verify(saved.status == .ok, "\(saved.status)")
        struct Changes: Decodable { let revision: Int; let patches: [WorksheetPatch] }
        let found = try await get(browser, "/api/worksheet-changes/\(sheetURL("zart"))?since=\(first)", headers: ["Cookie": session.cookie])
        verify(found.status == .ok && found.headers.first(name: .cacheControl) == "no-store", "\(found.status)")
        let changes = try JSONDecoder().decode(Changes.self, from: Data(found.body.string.utf8))
        verify(changes.revision == first + 1 && changes.patches.map(\.rev) == [first + 1] && changes.patches[0].nodes.map(\.id) == ["egy"])
        // A napló nem ér vissza: 410; hiányzó `since`: 400; belépés nélkül a zárt lap nem olvasható.
        verify(try await get(browser, "/api/worksheet-changes/\(sheetURL("zart"))?since=\(first - 1)", headers: ["Cookie": session.cookie]).status == .gone)
        verify(try await get(browser, "/api/worksheet-changes/\(sheetURL("zart"))", headers: ["Cookie": session.cookie]).status == .badRequest)
        let anonymous = try await get(browser, "/api/worksheet-changes/\(sheetURL("zart"))?since=\(first)")
        verify(anonymous.status != .ok && !anonymous.body.string.contains("\"egy\""), "\(anonymous.status)")
    }
}

/// Feltöltés különbségként, 3. fázis (docs/szinkron-modositasok-plan.md): közös előkészítés a próbákhoz – három doboz
/// és egy vonal, két résztvevő („a” és „b”) a szobában.
private struct PatchRoom {
    let root: URL
    let store: WorksheetStore
    let live: Collaboration
    let path: WorksheetPath
    let user = User(name: "anna", role: .admin, passwordHash: "")
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    var sheet: Worksheet

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-patchup-\(UUID())")
        store = try WorksheetStore(root: root)
        store.auditScopedSaves = true
        live = Collaboration(store: store)
        path = try WorksheetPath(["feltoltes"])
        sheet = try store.open(path, user: user)
        sheet.nodes = [Idea(id: "egy", text: "Egy", position: Point(x: 0, y: 0)), Idea(id: "ketto", text: "Kettő", position: Point(x: 300, y: 0)),
                       Idea(id: "harom", text: "Három", position: Point(x: 600, y: 0))]
        sheet.edges = [try JSONDecoder().decode(Connection.self, from: Data(#"{"id":"vonal","source":"egy","target":{"node":"ketto"},"type":"straight"}"#.utf8))]
        sheet = try live.update(path, sheet: sheet, user: user, client: nil)
        for client in ["a", "b"] { try select(client, nil, action: "poll") }
    }

    func select(_ client: String, _ node: String?, action: String = "select") throws {
        _ = try live.presence(path, user: user, client: client, action: action, node: node, since: nil, loop: loop, editing: true)
    }

    /// A `client` a `base` lapjához képest a `change` módosítást küldi.
    func send(_ client: String, base: Worksheet, id: String = UUID().uuidString, _ change: (inout Worksheet) -> Void) throws -> PatchOutcome {
        var edited = base
        change(&edited)
        var patch = WorksheetPatch.between(base, edited)
        patch.id = id
        patch.base = base.revision
        return try live.patch(path, patch: patch, user: user, client: client)
    }

    func current() throws -> Worksheet { try store.load(path, user: user) }
    /// A szűkített mentés (csak az érintett objektumok ellenőrzése és összevetése) minden mentésnél a teljessel egyezett.
    func cleanUp() {
        #expect(store.scopedMismatches.withLock { $0 } == 0, "a szűkített mentés eltért a teljestől")
        try? FileManager.default.removeItem(at: root)
    }
}

private func node(_ sheet: Worksheet, _ id: String) -> Idea? { sheet.nodes.first { $0.id == id } }

/// Objektumonként az első nyer: a lemaradt kliens különbségéből csak az marad ki, amit közben más módosított; a válasz
/// a `base` óta történt különbségek lánca, a sajátjával a végén. Ugyanaz a különbség kétszer nem alkalmazódik.
@Test func patchUploadFirstWinsPerObject() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    let start = room.sheet, first = start.revision
    let a = try room.send("a", base: start) { $0.nodes[0].position = Point(x: 32, y: 64) }
    #expect(a.revision == first + 1 && a.saved && a.rejected.isEmpty && a.sheet == nil)
    #expect(a.patches?.map(\.rev) == [first + 1] && a.patches?.first?.nodes.map(\.id) == ["egy"])
    // „b” még a régi lapon áll: ugyanazt a dobozt máshová vinné (kimarad), egy másikat is mozgat (mentődik).
    let b = try room.send("b", base: start, id: "ismetelt") { $0.nodes[0].position = Point(x: 500, y: 500); $0.nodes[1].position = Point(x: 320, y: 96) }
    #expect(b.revision == first + 2 && b.saved && b.rejected == PatchRejection(nodes: ["egy"]))
    #expect(b.patches?.map(\.from) == [first, first + 1] && b.patches?.last?.nodes.map(\.id) == ["ketto"])
    var saved = try room.current()
    #expect(node(saved, "egy")?.position == Point(x: 32, y: 64) && node(saved, "ketto")?.position == Point(x: 320, y: 96))
    // A válasz lánca a kliens régi lapjára alkalmazva a szerver lapját adja.
    var rebuilt = (b.patches ?? []).reduce(start) { $1.applied(to: $0) }
    rebuilt.revision = saved.revision
    #expect(rebuilt == saved)
    // Ismételt küldés (a válasz elveszett): nincs új sorszám, a válasz ugyanazt mondja.
    let again = try room.send("b", base: start, id: "ismetelt") { $0.nodes[0].position = Point(x: 500, y: 500); $0.nodes[1].position = Point(x: 320, y: 96) }
    #expect(again.revision == first + 2 && !again.saved && again.rejected == b.rejected && again.patches?.count == 2)
    #expect(try room.current().revision == first + 2)
    // Ugyanarra az eredményre jutó változtatás nem elutasítás, csak nincs mit menteni.
    let same = try room.send("b", base: start) { $0.nodes[0].position = Point(x: 32, y: 64) }
    #expect(same.revision == first + 2 && !same.saved && same.rejected.isEmpty)
    // Törlés és módosítás ugyanazon a dobozon: az első (a törlés) nyer; a már törölt doboz törlése nem hiba.
    saved = try room.current()
    let removed = try room.send("a", base: saved) { $0.nodes.removeAll { $0.id == "harom" } }
    #expect(removed.saved && removed.revision == first + 3)
    let late = try room.send("b", base: saved) { $0.nodes[2].text = "Késő" }
    #expect(!late.saved && late.rejected == PatchRejection(nodes: ["harom"]) && late.patches?.map(\.rev) == [first + 3])
    let gone = try room.send("b", base: saved) { $0.nodes.removeAll { $0.id == "harom" } }
    #expect(!gone.saved && gone.rejected.isEmpty && gone.revision == first + 3)
    #expect(node(try room.current(), "harom") == nil)
}

/// A lap saját mezői, a vonalak és a foglalt doboz: mindegyik külön dől el; a túl régi `base` 412 (a kliens pótol).
@Test func patchUploadSheetEdgesAndHolds() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    let start = room.sheet, first = start.revision
    // Lapcím: az első nyer, a második kimarad (más mezője – a doboz – közben mentődik).
    #expect(try room.send("a", base: start) { $0.title = "Első cím" }.saved)
    let title = try room.send("b", base: start) { $0.title = "Második cím"; $0.nodes[2].text = "Harmadik" }
    #expect(title.saved && title.rejected == PatchRejection(sheet: true))
    var saved = try room.current()
    #expect(saved.title == "Első cím" && node(saved, "harom")?.text == "Harmadik" && saved.revision == first + 2)
    // Vonal: az egyik törli, a másik (régi lapról) átszínezné – kimarad.
    #expect(try room.send("a", base: saved) { $0.edges.removeAll() }.saved)
    let edge = try room.send("b", base: saved) { $0.edges[0].size = 3 }
    #expect(!edge.saved && edge.rejected == PatchRejection(edges: ["vonal"]))
    // Más által fogott doboz: csak az marad ki, a többi mentődik (a teljes mentés ilyenkor 423-mal mindent eldobott).
    saved = try room.current()
    try room.select("b", "ketto")
    let held = try room.send("a", base: saved) { $0.nodes[0].text = "Szabad"; $0.nodes[1].text = "Foglalt" }
    #expect(held.saved && held.rejected == PatchRejection(nodes: ["ketto"]))
    saved = try room.current()
    #expect(node(saved, "egy")?.text == "Szabad" && node(saved, "ketto")?.text == "Kettő")
    // A saját fogott dobozát a gazdája menti.
    #expect(try room.send("b", base: saved) { $0.nodes[1].text = "Enyém" }.rejected.isEmpty)
    // Hibás kérések: azonosító nélkül, ismeretlen résztvevővel, a naplónál régebbi vagy jövőbeli sorszámmal.
    var bare = WorksheetPatch.between(saved, saved)
    bare.base = saved.revision
    #expect(throws: Abort.self) { try room.live.patch(room.path, patch: bare, user: room.user, client: "a") }
    #expect(throws: Abort.self) { try room.send("nincs", base: saved) { $0.title = "X" } }
    var old = start
    old.revision = first - 1
    let before = try room.current().revision
    #expect(throws: Abort.self) { try room.send("a", base: old) { $0.title = "Régi" } }
    var future = saved
    future.revision = before + 10
    #expect(throws: Abort.self) { try room.send("a", base: future) { $0.title = "Jövő" } }
    #expect(try room.current().revision == before)
}

/// A feltöltés a többieknek ugyanúgy megy szét és kerül a szobanaplóba, mint a teljes mentés; visszaállítás után a
/// régi sorszámra épülő különbség 412-t kap.
@Test func patchUploadFeedsLogAndStopsAtReset() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    let start = room.sheet, first = start.revision
    _ = try room.send("a", base: start) { $0.nodes[0].text = "Naplózva" }
    let logged = try room.live.changes(room.path, since: first, user: room.user)
    #expect(logged.patches.map(\.rev) == [first + 1] && logged.patches[0].nodes.first?.text == "Naplózva")
    // A közben érvénytelenné váló összevonás (ugyanaz a vonal kétszer) nem mentődik: a kliens pótol és újra küld.
    let saved = try room.current()
    let wire = #"{"id":"masik","source":"ketto","target":{"node":"harom"},"type":"straight"}"#
    _ = try room.send("a", base: saved) { $0.edges.append(try! JSONDecoder().decode(Connection.self, from: Data(wire.utf8))) }
    let duplicate = wire.replacingOccurrences(of: "masik", with: "ugyanaz")
    #expect(throws: Abort.self) { try room.send("b", base: saved) { $0.edges.append(try! JSONDecoder().decode(Connection.self, from: Data(duplicate.utf8))) } }
    #expect(try room.current().edges.map(\.id) == ["vonal", "masik"])
    // Visszaállítás: a napló megszakad, a régi lapra épülő különbség nem alkalmazható.
    var restored = start
    restored.revision = try room.current().revision
    let reset = try room.live.update(room.path, sheet: restored, user: room.user, client: nil, restoring: true)
    #expect(throws: Abort.self) { try room.send("b", base: saved) { $0.nodes[0].text = "Elkésett" } }
    #expect(try room.send("b", base: reset) { $0.nodes[0].text = "Új lánc" }.saved)
}

/// A feltöltés végpontja (`POST /api/worksheet-patch/…`): a szerkesztő alakjában (rövid mezőnevek) fogad, a válasz az
/// új sorszám és a különbségek; résztvevő-azonosító nélkül 400, túl régi sorszámnál 412.
@Test func worksheetPatchEndpoint() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-patchapi-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let sheet = try store.open(try WorksheetPath(["zart"]), user: admin)
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: "zart")
        let client = String(repeating: "b", count: 32)
        let headers: HTTPHeaders = ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "X-Worksheet-Client": client, "Content-Type": "application/json"]
        struct Poll: Content { var action = "poll"; var editing = true }
        let joined = try await browser.sendRequest(.POST, "/api/presence/\(sheetURL("zart"))", headers: headers) { try $0.content.encode(Poll()) }
        verify(joined.status == .ok, "\(joined.status)")
        func post(_ body: String, headers: HTTPHeaders) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/api/worksheet-patch/\(sheetURL("zart"))", headers: headers) { $0.body = ByteBuffer(string: body) }
        }
        let body = #"{"id":"elso","base":\#(sheet.revision),"nodes":[{"id":"egy","type":"box","text":"Egy","pos":{"x":64,"y":32},"w":160,"h":80}]}"#
        let saved = try await post(body, headers: headers)
        #expect(saved.status == .ok && saved.headers.first(name: .cacheControl) == "no-store", "\(saved.status) \(saved.body.string)")
        struct Outcome: Decodable { let revision: Int; let saved: Bool?; let patches: [WorksheetPatch]?; let rejected: PatchRejection? }
        let outcome = try JSONDecoder().decode(Outcome.self, from: Data(saved.body.string.utf8))
        verify(outcome.revision == sheet.revision + 1 && outcome.saved == true && outcome.rejected == nil && outcome.patches?.map(\.rev) == [sheet.revision + 1])
        let stored = try store.load(try WorksheetPath(["zart"]), user: admin)
        verify(stored.nodes.map(\.id) == ["egy"] && stored.nodes.first?.position == Point(x: 64, y: 32))
        // Ugyanaz újra: nem alkalmazódik kétszer.
        verify(try JSONDecoder().decode(Outcome.self, from: Data(try await post(body, headers: headers).body.string.utf8)).revision == sheet.revision + 1)
        // Hibák: résztvevő-azonosító nélkül, CSRF nélkül, túl régi sorszámmal.
        var bare = headers
        bare.remove(name: "X-Worksheet-Client")
        verify(try await post(body.replacingOccurrences(of: "elso", with: "masodik"), headers: bare).status == .badRequest)
        var forged = headers
        forged.remove(name: "X-CSRF-Token")
        verify(try await post(body.replacingOccurrences(of: "elso", with: "harmadik"), headers: forged).status != .ok)
        let stale = #"{"id":"regi","base":\#(sheet.revision - 1),"sheet":{"title":"Régi"}}"#
        verify(try await post(stale, headers: headers).status == .preconditionFailed)
        verify(try store.load(try WorksheetPath(["zart"]), user: admin).revision == sheet.revision + 1)
        // Csoportzár a jelenlét végpontján (5. fázis): a `grab` művelet elfogadott, a válasz a saját sorban hozza.
        let grabbed = try await browser.sendRequest(.POST, "/api/presence/\(sheetURL("zart"))", headers: headers) {
            $0.body = ByteBuffer(string: #"{"action":"grab","nodes":["egy","nincs"],"editing":true}"#)
        }
        verify(grabbed.status == .ok, "\(grabbed.status) \(grabbed.body.string)")
        verify(try JSONDecoder().decode(LiveState.self, from: Data(grabbed.body.string.utf8)).participants.first { $0.mine }?.grab == ["egy"])
    }
}

/// 3b fázis: a kijelölés változása nem lépteti a szoba változatát (a többiek kis keretet kapnak a WebSocketen); a
/// WebSocket nélküli résztvevő hosszú lekérdezése visszatér, és az állapot a foglalások sorszámát is hozza.
@Test func selectionChangesAnnounceHoldsWithoutNewVersion() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    func poll(_ client: String, since: String? = nil) throws -> (LiveState, EventLoopFuture<Void>?) {
        try room.live.presence(room.path, user: room.user, client: client, action: "poll", node: nil, since: since, loop: room.loop, editing: true)
    }
    let joined = try poll("b").0
    let waiting = try #require(try poll("b", since: joined.version).1)
    try room.select("a", "egy")
    try await waiting.get()
    let held = try poll("b").0
    #expect(held.version == joined.version && held.holds == joined.holds + 1)
    #expect(held.participants.first { !$0.mine }?.node == "egy")
    // Ugyanaz a kijelölés újra: nincs változás, nincs új sorszám.
    try room.select("a", "egy")
    #expect(try poll("b").0.holds == held.holds)
    // Elengedés: újabb sorszám, a változat marad; a másik ezután megfoghatja.
    try room.select("a", nil)
    let released = try poll("b").0
    #expect(released.version == joined.version && released.holds == held.holds + 1 && released.participants.allSatisfy { $0.node == nil })
    try room.select("b", "egy")
    #expect(throws: Abort.self) { try room.select("a", "egy") }
    // A lap és a visszaállítási pont eltérése a gyorsítótárból is helyes marad mentés után.
    #expect(try !poll("a").0.checkpointChanged)
    _ = try room.send("a", base: room.sheet) { $0.nodes[2].text = "Változott" }
    #expect(try poll("a").0.checkpointChanged && poll("b").0.checkpointChanged)
}

// Élő lap és napló, 4. fázis (docs/szinkron-modositasok-plan.md): nyitott szobában a mentés a memóriában él, a
// különbsége a lap melletti naplóba kerül; a teljes írás szünetben, küszöbnél, bezáráskor és más tárolóművelet előtt.

private extension PatchRoom {
    var file: URL { get throws { try store.worksheetURL(path) } }
    var journal: URL { get throws { try file.deletingLastPathComponent().appendingPathComponent("." + file.lastPathComponent + ".journal") } }
    /// A lemezen lévő lapfájl sorszáma (a tároló megkerülésével).
    func diskRevision() throws -> Int { try Worksheet.decodeFile(Data(contentsOf: file)).revision }
    func journalLines() throws -> Int { try String(contentsOf: journal, encoding: .utf8).split(separator: "\n").count }
    var journalExists: Bool { (try? FileManager.default.fileExists(atPath: journal.path)) ?? false }
}

/// A mentés nem írja újra a lapfájlt: a napló nő, a betöltés a memóriából a mostani lapot adja; a teljes írás után a
/// fájl naprakész, és a napló megszűnik.
@Test func liveSheetIsJournaledAndFlushed() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    room.store.liveIdle = 3600
    let first = room.sheet.revision
    // A szoba megnyitása előtti mentés (PatchRoom.init) szoba nélkül ment: azonnal a fájlba került.
    #expect(try room.diskRevision() == first && !room.store.livePending(room.path) && !room.journalExists)
    _ = try room.send("a", base: room.sheet) { $0.nodes[0].text = "Első" }
    #expect(try room.diskRevision() == first && room.store.livePending(room.path))
    #expect(try room.journalLines() == 2 && room.current().revision == first + 1)
    _ = try room.send("b", base: try room.current()) { $0.nodes[1].text = "Második" }
    #expect(try room.journalLines() == 3 && room.diskRevision() == first)
    let live = try room.current()
    room.store.flushLive()
    #expect(try room.diskRevision() == first + 2 && !room.store.livePending(room.path) && !room.journalExists)
    #expect(try room.current() == live && Worksheet.decodeFile(Data(contentsOf: room.file)) == live)
    // A kiírás után a következő mentés új naplót kezd.
    _ = try room.send("a", base: live) { $0.nodes[2].text = "Harmadik" }
    #expect(try room.journalLines() == 2 && room.diskRevision() == first + 2)
    // A tároló más művelete (itt: mentett állapot készítése) előbb kiírja az élő lapot.
    _ = try room.store.saveVersion(room.path, user: room.user, unlocks: [])
    #expect(try room.diskRevision() == first + 3 && !room.journalExists)
    // A lap saját mezőinek (cím, háttér) változása azonnal a fájlba kerül: a listák a fájl változásából veszik észre.
    _ = try room.send("a", base: try room.current()) { $0.nodes[0].text = "Függő" }
    #expect(room.store.livePending(room.path))
    let titled = try room.send("a", base: try room.current()) { $0.title = "Új cím" }
    #expect(try !room.store.livePending(room.path) && !room.journalExists && room.diskRevision() == titled.revision)
    #expect(try Worksheet.decodeFile(Data(contentsOf: room.file)).title == "Új cím")
    // Visszaállítás: teljes írás, napló nélkül.
    _ = try room.send("a", base: try room.current()) { $0.nodes[0].text = "Függő megint" }
    var restored = room.sheet
    restored.revision = try room.current().revision
    let reset = try room.live.update(room.path, sheet: restored, user: room.user, client: nil, restoring: true)
    #expect(try room.diskRevision() == reset.revision && !room.journalExists && !room.store.livePending(room.path))
}

/// Összeomlás után (új tároló ugyanazon a mappán) az első olvasás a naplót a fájlra játssza; a csonka utolsó sor kimarad.
@Test func journalIsReplayedAfterCrash() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    room.store.liveIdle = 3600
    let first = room.sheet.revision
    _ = try room.send("a", base: room.sheet) { $0.nodes[0].text = "Megmarad" }
    _ = try room.send("a", base: try room.current()) { $0.nodes[1].position = Point(x: 640, y: 320); $0.nodes[2].text = "Naplóból" }
    let expected = try room.current()
    #expect(try room.diskRevision() == first)
    // Megszakadt írás: fél sor a napló végén.
    let handle = try FileHandle(forWritingTo: room.journal)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(#"{"from":\#(first + 2),"rev":\#(first + 3),"nodes":[{"id":"cson"#.utf8))
    try handle.close()
    let restarted = try WorksheetStore(root: room.root)
    let recovered = try restarted.load(room.path, user: room.user)
    #expect(recovered == expected && recovered.revision == first + 2)
    #expect(try room.diskRevision() == first + 2 && !room.journalExists && restarted.alerts.saveFailures.isEmpty)
    // Másodszorra már nincs mit visszajátszani.
    #expect(try WorksheetStore(root: room.root).load(room.path, user: room.user) == expected)
    // A teljes írás megtörtént, de a napló törlése elmaradt (összeomlás a kettő között): a napló csendben megszűnik.
    _ = try room.send("a", base: expected) { $0.nodes[2].text = "Kiírva" }
    let kept = try Data(contentsOf: room.journal)
    room.store.flushLive()
    try kept.write(to: room.journal)
    let again = try WorksheetStore(root: room.root)
    #expect(try again.load(room.path, user: room.user).revision == first + 3)
    #expect(!room.journalExists && again.alerts.saveFailures.isEmpty)
}

/// Indulás utáni előmelegítés (`warmSheets`): a lapok a közös zár nélkül kerülnek a gyorsítótárba, a betöltés ugyanazt
/// adja; a függő naplójú laphoz nem nyúl (a napló visszajátszása megmarad), és a közben kívülről módosított fájlnál a
/// friss változat jön.
@Test func warmingSheetsKeepsLoadsCorrect() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    room.store.liveIdle = 3600
    let first = room.sheet.revision
    // Tiszta lap: előmelegítve is ugyanaz töltődik be.
    let cold = try WorksheetStore(root: room.root)
    cold.warmSheets()
    #expect(try cold.load(room.path, user: room.user) == room.sheet)
    // Kívülről módosított fájl az előmelegítés után: a friss változat nyer.
    var outside = room.sheet
    outside.title = "Kívülről írt változat az előmelegítés után"
    try (JSONEncoder().encode(outside) + Data([10])).write(to: room.file, options: .atomic)
    #expect(try cold.load(room.path, user: room.user).title == outside.title)
    // Függő napló (összeomlás): az előmelegítés kihagyja a lapot, a betöltés visszajátssza a naplót.
    let base = try room.store.load(room.path, user: room.user)
    _ = try room.send("a", base: base) { $0.nodes[0].text = "Naplóból, előmelegítés után is" }
    let expected = try room.current()
    #expect(room.journalExists)
    let restarted = try WorksheetStore(root: room.root)
    restarted.warmSheets()
    #expect(room.journalExists)
    let recovered = try restarted.load(room.path, user: room.user)
    #expect(recovered == expected && recovered.nodes[0].text == "Naplóból, előmelegítés után is" && recovered.revision > first)
    #expect(!room.journalExists && restarted.alerts.saveFailures.isEmpty)
}

/// A lapfájl a függő napló alatt kívülről megváltozik: a külső változat nyer, a napló félrekerül, az admin jelzést kap.
@Test func externalChangeWinsOverJournal() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    room.store.liveIdle = 3600
    _ = try room.send("a", base: room.sheet) { $0.nodes[0].text = "Függő módosítás" }
    #expect(room.store.livePending(room.path))
    var outside = room.sheet
    outside.title = "Kívülről írt változat, más mérettel"
    try (JSONEncoder().encode(outside) + Data([10])).write(to: room.file, options: .atomic)
    let stale = try room.journal.appendingPathExtension("stale")
    // Ugyanaz a tároló: az olvasás észreveszi, hogy a fájl más.
    #expect(try room.current().title == outside.title && !room.store.livePending(room.path))
    #expect(FileManager.default.fileExists(atPath: stale.path) && !room.journalExists && room.store.alerts.saveFailures.count == 1)
    // Újraindulás után talált, nem ehhez a fájlhoz tartozó napló: szintén félre.
    try FileManager.default.moveItem(at: stale, to: room.journal)
    let restarted = try WorksheetStore(root: room.root)
    #expect(try restarted.load(room.path, user: room.user).title == outside.title)
    #expect(FileManager.default.fileExists(atPath: stale.path) && !room.journalExists && restarted.alerts.saveFailures.count == 1)
}

/// A teljes írás küszöbei: napló mérete (sor), a szerkesztés szünete, a szoba bezárása; szoba nélkül nincs napló.
@Test func liveSheetFlushTriggers() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    func settled() async throws -> Bool {
        for _ in 0..<40 where room.store.livePending(room.path) { try await Task.sleep(for: .milliseconds(50)) }
        return !room.store.livePending(room.path)
    }
    // Sorok száma.
    room.store.liveIdle = 3600
    room.store.liveMaxLines = 2
    let first = room.sheet.revision
    _ = try room.send("a", base: room.sheet) { $0.nodes[0].text = "1" }
    #expect(room.store.livePending(room.path))
    _ = try room.send("a", base: try room.current()) { $0.nodes[0].text = "2" }
    #expect(try !room.store.livePending(room.path) && room.diskRevision() == first + 2)
    // Szünet.
    room.store.liveMaxLines = 500
    room.store.liveIdle = 0.2
    _ = try room.send("a", base: try room.current()) { $0.nodes[0].text = "3" }
    #expect(room.store.livePending(room.path))
    #expect(try await settled() && room.diskRevision() == first + 3)
    // A szoba bezárása.
    room.store.liveIdle = 3600
    _ = try room.send("a", base: try room.current()) { $0.nodes[0].text = "4" }
    #expect(room.store.livePending(room.path))
    for client in ["a", "b"] { try room.select(client, nil, action: "leave") }
    #expect(try await settled() && room.diskRevision() == first + 4 && !room.journalExists)
    // Szoba nélkül (belső író): azonnal a fájlba.
    var sheet = try room.current()
    sheet.title = "Szoba nélkül"
    let saved = try room.live.update(room.path, sheet: sheet, user: room.user, client: nil)
    #expect(try !room.store.livePending(room.path) && room.diskRevision() == saved.revision)
}

// Csoportzár a húzás idejére, 5. fázis (docs/szinkron-modositasok-plan.md).

private extension PatchRoom {
    func grab(_ client: String, _ nodes: [String], wires: [String]? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: client, action: "grab", node: nil, since: nil, loop: loop, editing: true, nodes: nodes, edges: wires).0
    }
    func state(_ client: String) throws -> LiveState {
        try live.presence(path, user: user, client: client, action: "poll", node: nil, since: nil, loop: loop, editing: true).0
    }
}

private extension PatchRoom {
    func group(_ client: String, _ nodes: [String], edges: [String]) throws -> LiveState {
        try live.presence(path, user: user, client: client, action: "group", node: nil, since: nil, loop: loop, editing: true, nodes: nodes, edges: edges).0
    }
    func selectEdge(_ client: String, _ edge: String) throws {
        _ = try live.presence(path, user: user, client: client, action: "select", node: nil, edge: edge, since: nil, loop: loop, editing: true)
    }
}

/// A többes kijelölés (dobozok és vonalak) foglal, és a többiek látják: más nem jelölheti ki, nem veheti be a saját
/// többes kijelölésébe (kimarad), nem foghatja meg húzásra és nem módosíthatja (különbségmentés: objektumonként kimarad,
/// teljes mentés: elutasítva). Az egy kijelölt vonal is foglal.
@Test func groupSelectionAndLinesHold() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    let picked = try room.group("a", ["egy", "ketto", "nincs-ilyen"], edges: ["vonal", "nincs-ilyen"])
    let mine = try #require(picked.participants.first { $0.mine })
    #expect(mine.group == ["egy", "ketto"] && mine.groupEdges == ["vonal"])
    // Az AI ügynök (MCP `selections`) is látja a többes kijelölés vonalait.
    #expect(room.live.selections(project: "feltoltes", sheet: nil).contains { $0.boxes == ["egy", "ketto"] && $0.lines == ["vonal"] })
    let seen = try #require(try room.state("b").participants.first { !$0.mine })
    #expect(seen.group == ["egy", "ketto"] && seen.groupEdges == ["vonal"])
    #expect { try room.select("b", "egy") } throws: { ($0 as? Abort)?.status == .locked }
    #expect { try room.selectEdge("b", "vonal") } throws: { ($0 as? Abort)?.status == .locked }
    #expect { try room.grab("b", ["ketto"]) } throws: { ($0 as? Abort)?.status == .locked }
    // A más által kijelöltek kimaradnak a többes kijelölésből (a válasz saját sora mutatja, mi maradt).
    let other = try #require(try room.group("b", ["ketto", "harom"], edges: ["vonal"]).participants.first { $0.mine })
    #expect(other.group == ["harom"] && other.groupEdges == [])
    let attempt = try room.send("b", base: try room.current()) { $0.nodes[0].text = "Tilos"; $0.edges[0].width = 7; $0.nodes[2].text = "Szabad" }
    #expect(attempt.rejected == PatchRejection(nodes: ["egy"], edges: ["vonal"]) && attempt.saved)
    var whole = try room.current()
    whole.edges[0].width = 9
    #expect { try room.live.update(room.path, sheet: whole, user: room.user, client: "b") } throws: { ($0 as? Abort)?.status == .locked }
    // Elengedés után szabad; ekkor „b” egy vonalat jelöl ki: az is foglal.
    _ = try room.group("a", [], edges: [])
    _ = try room.group("b", [], edges: [])
    try room.selectEdge("b", "vonal")
    #expect(try room.state("a").participants.first { !$0.mine }?.edge == "vonal")
    #expect { try room.selectEdge("a", "vonal") } throws: { ($0 as? Abort)?.status == .locked }
    #expect(try room.group("a", ["egy"], edges: ["vonal"]).participants.first { $0.mine }?.groupEdges == [])
    let blocked = try room.send("a", base: try room.current()) { $0.edges[0].width = 5 }
    #expect(blocked.rejected == PatchRejection(edges: ["vonal"]) && !blocked.saved)
    try room.select("b", nil)
    try room.selectEdge("a", "vonal")
}

/// A tétlen többes kijelölés és kijelölt vonal átvehető: kijelöléssel, illetve a saját többes kijelölésbe vételével.
@Test func idleGroupSelectionAndLineCanBeTaken() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    room.live.idleHold = .milliseconds(300)
    _ = try room.group("a", ["egy", "ketto"], edges: [])
    try room.selectEdge("b", "vonal")
    try await Task.sleep(for: .milliseconds(450))
    try room.select("b", "egy")
    #expect(try room.state("a").participants.first { $0.mine }?.group == ["ketto"])
    try await Task.sleep(for: .milliseconds(450))
    let taken = try #require(try room.group("a", ["ketto"], edges: ["vonal"]).participants.first { $0.mine })
    #expect(taken.groupEdges == ["vonal"])
    #expect(try room.state("b").participants.first { $0.mine }?.edge == nil)
}

/// A mentés átveszi a tétlenül fogott dobozt, amelyet módosít (pl. egy elhúzott konténer belső doboza), és a régi gazda
/// értesül; a tevékeny gazda doboza kimarad. A csoport húzása (`grab`) ugyanígy átveszi.
@Test func savingTakesOverIdleHolds() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    room.live.idleHold = .milliseconds(600)
    _ = try room.state("a")
    try room.select("b", "egy")
    let start = try room.current(), places = start.nodes.map(\.position)
    let one = try #require(start.nodes.firstIndex { $0.id == "egy" }), two = try #require(start.nodes.firstIndex { $0.id == "ketto" })
    // Tevékeny gazda: csak a szabad doboz mozdul.
    let blocked = try room.send("a", base: start) { $0.nodes[one].position.x += 40; $0.nodes[two].position.x += 40 }
    #expect(blocked.rejected == PatchRejection(nodes: ["egy"]) && blocked.saved)
    #expect(try room.state("b").participants.first { $0.mine }?.node == "egy")
    try await Task.sleep(for: .milliseconds(900))
    // Tétlen gazda: a fogott doboz is mozdul, a foglalása megszűnik.
    let taken = try room.send("a", base: try room.current()) { $0.nodes[one].position.x += 40; $0.nodes[two].position.x += 40 }
    #expect(taken.rejected == PatchRejection() && taken.saved)
    let moved = try room.current()
    #expect(moved.nodes[one].position.x == places[one].x + 40 && moved.nodes[two].position.x == places[two].x + 80)
    let owner = try #require(try room.state("b").participants.first { $0.mine })
    #expect(owner.node == nil && owner.lost?.node == "egy" && owner.lost?.agent == nil && owner.lost?.own == nil)
    // Csoport húzása.
    try room.select("b", "egy")
    #expect(throws: Abort.self) { try room.grab("a", ["egy", "ketto"], wires: []) }
    try await Task.sleep(for: .milliseconds(900))
    _ = try room.grab("a", ["egy", "ketto"], wires: [])
    let after = try #require(try room.state("b").participants.first { $0.mine })
    #expect(after.node == nil && after.lost?.node == "egy")
}

/// A kijelölés szűkített válasza (`slim`) csak a kérő saját sorát hozza; a foglalás ettől még megtörténik, a teljes
/// állapot (lekérdezés) mindenkit mutat.
@Test func slimSelectAnswersWithOwnRowOnly() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    _ = try room.state("a")
    _ = try room.state("b")
    let slim = try room.live.presence(room.path, user: room.user, client: "a", action: "select", node: "egy", since: nil, loop: room.loop,
                                      editing: true, slim: true).0
    #expect(slim.partial == true && slim.participants.count == 1 && slim.participants[0].mine && slim.participants[0].node == "egy")
    #expect(slim.projectPeople == nil)
    let full = try room.state("b")
    #expect(full.partial == nil && full.participants.count == 2 && full.participants.first { !$0.mine }?.node == "egy")
    // Más műveletnél a kapcsoló nem szűkít.
    let poll = try room.live.presence(room.path, user: room.user, client: "a", action: "poll", node: nil, since: nil, loop: room.loop,
                                      editing: true, slim: true).0
    #expect(poll.partial == nil && poll.participants.count == 2)
}

/// A csoporttal húzott vonalak listája (a többiek látványához) a csoportzárral együtt él: csak a lapon lévő vonalak,
/// ismétlés nélkül; elengedéskor megszűnik. Csak vonalakból álló kijelölés húzásánál dobozok nélkül is (2026-12-13):
/// ekkor is megy a közös eltolás, és a vonalat más nem veheti a saját húzásába.
@Test func groupGrabCarriesItsWires() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    _ = try room.state("b")
    let grabbed = try room.grab("a", ["egy"], wires: ["vonal", "nincs-ilyen", "vonal"])
    #expect(grabbed.participants.first { $0.mine }?.wires == ["vonal"])
    #expect(try room.state("b").participants.first { !$0.mine }?.wires == ["vonal"])
    // Csak vonalak: a lista megmarad; más húzása nem kapja meg a vonalat.
    #expect(try room.grab("a", [], wires: ["vonal"]).participants.first { $0.mine }?.wires == ["vonal"])
    #expect(try room.state("b").participants.first { !$0.mine }?.wires == ["vonal"])
    #expect(try room.grab("b", [], wires: ["vonal"]).participants.first { $0.mine }?.wires == nil)
    // Elengedés (üres foglalás): megszűnik.
    #expect(try room.grab("a", []).participants.first { $0.mine }?.wires == nil)
    #expect(try room.state("b").participants.first { !$0.mine }?.wires == nil)
}

/// A húzott csoport tagjai foglaltak: más nem jelölheti ki, nem foghatja meg és nem módosíthatja őket; az első nyer.
/// Elengedés után minden szabad. A foglalás a szoba változatát nem növeli (a többiek keretet kapnak róla).
@Test func groupGrabLocksMembersForTheDrag() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    let before = try room.state("b")
    let grabbed = try room.grab("a", ["egy", "ketto", "nincs-ilyen"])
    #expect(grabbed.participants.first { $0.mine }?.grab == ["egy", "ketto"])
    let seen = try room.state("b")
    #expect(seen.participants.first { !$0.mine }?.grab == ["egy", "ketto"] && seen.version == before.version && seen.holds == before.holds + 1)
    // Más nem jelölheti ki és nem foghatja meg a csoport tagját; a csoporton kívülit igen.
    #expect { try room.select("b", "egy") } throws: { ($0 as? Abort)?.status == .locked }
    #expect { try room.grab("b", ["ketto", "harom"]) } throws: { ($0 as? Abort)?.status == .locked }
    try room.select("b", "harom")
    // „a” nem foghatja meg, amit „b” kijelölt.
    #expect { try room.grab("a", ["egy", "harom"]) } throws: { ($0 as? Abort)?.status == .locked }
    #expect(try room.state("a").participants.first { $0.mine }?.grab == ["egy", "ketto"])
    // „b” mentése a csoport tagján kimarad (objektumonként), a többi mentődik; a teljes mentés (régi út) elutasítva.
    let sheet = try room.current()
    let attempt = try room.send("b", base: sheet) { $0.nodes[0].position = Point(x: 64, y: 64); $0.nodes[2].text = "Szabad" }
    #expect(attempt.rejected == PatchRejection(nodes: ["egy"]) && attempt.saved)
    var whole = try room.current()
    whole.nodes[1].text = "Tilos"
    #expect { try room.live.update(room.path, sheet: whole, user: room.user, client: "b") } throws: { ($0 as? Abort)?.status == .locked }
    // A fogó maga menthet; az elengedés (üres lista) után más is.
    let moved = try room.send("a", base: try room.current()) { $0.nodes[0].position = Point(x: 96, y: 0); $0.nodes[1].position = Point(x: 396, y: 0) }
    #expect(moved.saved && moved.rejected.isEmpty)
    #expect(try room.grab("a", []).participants.first { $0.mine }?.grab == nil)
    try room.select("b", "egy")
    #expect(try room.send("b", base: try room.current()) { $0.nodes[0].text = "Most már" }.rejected.isEmpty)
}

/// A törölt doboz kikerül a csoportzárból; a visszaállítás minden csoportzárat megszüntet.
@Test func groupGrabFollowsTheSheet() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    _ = try room.grab("a", ["ketto", "harom"])
    _ = try room.send("a", base: try room.current()) { $0.nodes.removeAll { $0.id == "harom" } }
    #expect(try room.state("b").participants.first { !$0.mine }?.grab == ["ketto"])
    var restored = room.sheet
    restored.revision = try room.current().revision
    _ = try room.live.update(room.path, sheet: restored, user: room.user, client: nil, restoring: true)
    #expect(try room.state("b").participants.first { !$0.mine }?.grab == nil)
}

/// Szinkronellenőrzés (8. fázis): a kliens lapkódja az azonos sorszámú lap kódjával mérődik. Egyezésnél `synced`,
/// eltérésnél `drift` (várakozás nélkül), az Admin listájában jelzéssel; a kód a mentések különbségeiből frissül.
@Test func syncCheckComparesFingerprints() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    func poll(_ client: String, check: SyncCheck? = nil, healed: SyncHealed? = nil, since: String? = nil) throws -> (LiveState, EventLoopFuture<Void>?) {
        try room.live.presence(room.path, user: room.user, client: client, action: "poll", node: nil, since: since, loop: room.loop, editing: true,
                               check: check, healed: healed)
    }
    let start = try room.current(), code = SheetFingerprint(start).code
    // Kód nélkül nincs ítélet.
    let plain = try poll("a").0
    #expect(plain.synced == nil && plain.drift == nil)
    // Egyező kód: `synced`, és a résztvevőnél megmarad (a várakozás utáni állapot is hozza).
    let matched = try poll("a", check: SyncCheck(revision: start.revision, code: code)).0
    #expect(matched.synced == SyncCheck(revision: start.revision, code: code) && matched.drift == nil)
    #expect(try poll("a").0.synced?.revision == start.revision)
    #expect(try poll("b").0.synced == nil, "résztvevőnként")
    #expect(room.store.alerts.saveFailures.isEmpty)
    // Eltérő kód: `drift`, a válasz nem vár (hosszú lekérdezésnél sem), jelzés az adminnak.
    let (drifted, wait) = try poll("b", check: SyncCheck(revision: start.revision, code: code &+ 1), since: matched.version)
    #expect(drifted.drift == start.revision && drifted.synced == nil && wait == nil)
    #expect(try poll("b").0.synced == nil)
    // Ugyanarról a sorszámról (ha a javítás nem sikerül, a kliens újra küldi) egyszer megy jelzés.
    #expect(try poll("b", check: SyncCheck(revision: start.revision, code: code &+ 1)).0.drift == start.revision)
    #expect(room.store.alerts.saveFailures.count == 1)
    #expect(room.store.alerts.saveFailures.count == 1 && room.store.alerts.saveFailures.last?.reason.contains("Szinkroneltérés") == true)
    #expect(room.store.alerts.saveFailures.last?.path == room.path.url && room.store.alerts.saveFailures.last?.notice == true)
    #expect(try room.store.adminMessages().first { $0.kind == .saveFailures }?.text == "1 szinkronjelzés")
    // Mentés után: az új sorszám kódja a különbségből frissül, a régi sorszámé is ismert marad (a lemaradt kliensnek).
    let saved = try room.send("a", base: start) { $0.nodes[0].position = Point(x: 48, y: 16); $0.nodes.append(Idea(id: "uj", text: "Új", position: Point(x: 0, y: 200))) }
    let now = try room.current(), fresh = SheetFingerprint(now).code
    #expect(saved.revision == now.revision && fresh != code)
    #expect(try poll("a", check: SyncCheck(revision: now.revision, code: fresh)).0.synced?.revision == now.revision)
    #expect(try poll("b", check: SyncCheck(revision: start.revision, code: code)).0.synced?.revision == start.revision, "a régebbi sorszám a saját kódjával")
    #expect(try poll("b", check: SyncCheck(revision: now.revision, code: code)).0.drift == now.revision, "az új sorszámhoz a régi kód eltér")
    // Ismeretlen (túl régi vagy jövőbeli) sorszám: nincs ítélet.
    let unknown = try poll("a", check: SyncCheck(revision: now.revision + 5, code: 1)).0
    #expect(unknown.drift == nil && unknown.synced?.revision == now.revision)
    // A javításról szóló jelentés az admin listájába kerül.
    let before = room.store.alerts.saveFailures.count
    _ = try poll("b", healed: SyncHealed(revision: now.revision, kind: "drift", nodes: ["egy"], edges: nil, sheet: nil, order: true))
    _ = try poll("b", healed: SyncHealed(revision: now.revision, kind: "codec", nodes: nil, edges: nil, sheet: nil, order: nil))
    let notes = room.store.alerts.saveFailures.suffix(2).map(\.reason)
    #expect(room.store.alerts.saveFailures.count == before + 2)
    #expect(notes.first?.contains("1 doboz (egy)") == true && notes.first?.contains("rajzolási sorrend") == true)
    #expect(notes.last?.contains("kikapcsolva") == true)
}

/// A szobát megkerülő változásnál (visszaállítás, teljes mentés különbség nélkül) az ujjlenyomat újraépül: nincs hamis eltérés.
@Test func syncCheckSurvivesRestoreAndFullSaves() async throws {
    let room = try PatchRoom()
    defer { room.cleanUp() }
    func check(_ client: String, _ sheet: Worksheet) throws -> LiveState {
        try room.live.presence(room.path, user: room.user, client: client, action: "poll", node: nil, since: nil, loop: room.loop, editing: true,
                               check: SyncCheck(revision: sheet.revision, code: SheetFingerprint(sheet).code)).0
    }
    var sheet = try room.current()
    #expect(try check("a", sheet).synced?.revision == sheet.revision)
    // Teljes mentés (régi út, pl. MCP): a különbség a szerveren készül, a kód követi.
    sheet.nodes[1].text = "Átírva"
    sheet.nodes.removeLast()
    sheet = try room.live.update(room.path, sheet: sheet, user: room.user, client: "a")
    #expect(try check("a", sheet).synced?.revision == sheet.revision)
    // Sok egymás utáni mentés: a kód minden sorszámnál egyezik a teljes újraszámolással.
    for step in 0..<12 {
        let outcome = try room.send("b", base: sheet) { $0.nodes[step % $0.nodes.count].position = Point(x: Double(step) * 16.5, y: Double(step)); $0.title = "Lap \(step / 4)" }
        #expect(outcome.saved)
        sheet = try room.current()
        #expect(try check(step % 2 == 0 ? "a" : "b", sheet).synced?.revision == sheet.revision, "\(step). lépés")
    }
    // A tárolót közvetlenül író mentés (a szobát megkerülve): a következő ellenőrzés a mostani lapból számol.
    sheet.nodes[0].text = "Kívülről"
    sheet = try room.store.update(room.path, worksheet: sheet, user: room.user)
    let after = try check("a", sheet)
    #expect(after.synced?.revision == sheet.revision && after.drift == nil)
}

/// A gépelt szöveg élő kerete (TypingFrame): érvényesség, és a továbbított alak ugyanazt a keretet adja vissza.
@Test func typingFrameValidation() throws {
    func frame(_ json: String) -> TypingFrame? { try? JSONDecoder().decode(TypingFrame.self, from: Data(json.utf8)) }
    func valid(_ json: String) -> Bool { frame(json)?.isValid == true }
    let ok = try #require(frame(#"{"ty":true,"n":"n1","ky":"text","at":3,"ct":2,"ad":"é🙂 \"/","sz":10,"su":4000000000}"#))
    #expect(ok.isValid)
    let message = try #require(ok.message)
    #expect(message.hasPrefix(TypingFrame.prefix) && message.utf8.count < TypingFrame.limit)
    #expect(frame(message) == ok)
    #expect(valid(#"{"ty":true,"e":"e1","ky":"label","at":0,"ct":0,"ad":"","sz":0,"su":0}"#))
    #expect(valid(#"{"ty":true,"n":"n1","ky":"comment","at":0,"ct":4,"ad":"x","sz":4,"su":1}"#))
    // A doboz neve a szerkesztő mezőnevén (`name`) megy; a modell belső neve (`boxName`) nem mezőnév a vezetéken.
    #expect(valid(#"{"ty":true,"n":"n1","ky":"name","at":0,"ct":0,"ad":"Név","sz":0,"su":0}"#))
    #expect(!valid(#"{"ty":true,"n":"n1","ky":"boxName","at":0,"ct":0,"ad":"Név","sz":0,"su":0}"#))
    // Érvénytelen: nem szövegmező, vonalnál dobozmező, mindkét / egyik célpont sem, a szövegen túli hely, negatív érték.
    for bad in [#"{"ty":true,"n":"n1","ky":"type","at":0,"ct":0,"ad":"x","sz":0,"su":0}"#,
                #"{"ty":true,"e":"e1","ky":"text","at":0,"ct":0,"ad":"x","sz":0,"su":0}"#,
                #"{"ty":true,"n":"n1","e":"e1","ky":"text","at":0,"ct":0,"ad":"x","sz":0,"su":0}"#,
                #"{"ty":true,"ky":"text","at":0,"ct":0,"ad":"x","sz":0,"su":0}"#,
                #"{"ty":true,"n":"N 1","ky":"text","at":0,"ct":0,"ad":"x","sz":0,"su":0}"#,
                #"{"ty":true,"n":"n1","ky":"text","at":5,"ct":0,"ad":"x","sz":4,"su":0}"#,
                #"{"ty":true,"n":"n1","ky":"text","at":2,"ct":3,"ad":"x","sz":4,"su":0}"#,
                #"{"ty":true,"n":"n1","ky":"text","at":-1,"ct":0,"ad":"x","sz":4,"su":0}"#,
                #"{"ty":false,"n":"n1","ky":"text","at":0,"ct":0,"ad":"x","sz":4,"su":0}"#] {
        #expect(!valid(bad), "\(bad)")
    }
    #expect(!valid(#"{"ty":true,"n":"n1","ky":"text","at":0,"ct":0,"ad":""# + String(repeating: "a", count: 100_001) + #"","sz":0,"su":0}"#))
}
