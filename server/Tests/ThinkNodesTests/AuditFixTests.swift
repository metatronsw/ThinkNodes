import Foundation
import Testing
import VaporTesting
import AsyncHTTPClient
import ThinkTrack
@testable import ThinkCore
@testable import ThinkNodes

// A CODEX.md auditjának 1. javítási csomagja (B1, B2, B3); a B6 a TableFixtures szélsőérték-eseteiben van.

private func temporaryStore(_ label: String) throws -> (WorksheetStore, URL) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-\(label)-\(UUID())")
    return (try WorksheetStore(root: root), root)
}

/// B1: kötelező belépésnél a névtelen látogató a vendégszerkeszthető (publikus) projektben sem tehet fájlt publikussá
/// és nem olvashat; belépés nélküli webhelyen ugyanez továbbra is működik.
@Test func requireLoginBlocksAnonymousFileOperations() throws {
    let (store, root) = try temporaryStore("require-login")
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["nyitott"])
    let sheet = try store.open(project, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    let name = try store.storeAttachment(Data("melléklet".utf8), named: "jegyzet.txt", at: project, user: admin, unlocks: [])

    // Belépés nélküli webhely: a publikus projekt vendégként olvasható, de nem szerkeszthető,
    // a fájl publikussá tétele sem megy.
    let guestAccess = try store.access(project, sheet: sheet, user: nil)
    #expect(guestAccess.readable && !guestAccess.editable)
    #expect(throws: Abort.self) { try store.setFilePublic(name, publicAccess: true, in: project, user: nil, unlocks: []) }
    try store.setFilePublic(name, publicAccess: true, in: project, user: admin, unlocks: [])

    try store.setSettings(SiteSettings(requireLogin: true))
    let access = try store.access(project, sheet: sheet, user: nil)
    #expect(!access.readable && !access.editable && !access.listed)
    #expect(throws: Abort.self) { try store.setFilePublic(name, publicAccess: false, in: project, user: nil, unlocks: []) }
    #expect(throws: Abort.self) { try store.trashTarget(of: "nincs", in: project, user: nil, unlocks: []) }
    // A bejelentkezett felhasználót a kapcsoló nem érinti.
    try store.setFilePublic(name, publicAccess: false, in: project, user: admin, unlocks: [])
}

/// B2: a jelszavas projekt meghívott szerkesztője feloldás nélkül nem teheti publikussá és nem teheti lomtárba a
/// prezentációt; feloldás után igen.
@Test func protectedWebPresentationNeedsUnlockToManage() throws {
    let (store, root) = try temporaryStore("web-manage")
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "owner", role: .admin, passwordHash: "unused")
    try store.setUser(name: "tag", role: .editor, passwordHash: "unused")
    let owner = try #require(try store.user(named: "owner"))
    let member = try #require(try store.user(named: "tag"))
    let project = try WorksheetPath(["vedett"])
    _ = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "tag"), user: owner, unlocks: [])
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "password", value: "project-pass"), user: owner, unlocks: [])
    let presentation = root.appendingPathComponent("vedett/bemutato.web")
    try FileManager.default.createDirectory(at: presentation, withIntermediateDirectories: true)
    try Data("<title>Bemutató</title>".utf8).write(to: presentation.appendingPathComponent("index.html"))

    let publish = WebPresentationSettings(reference: "bemutato.web", publicWeb: true)
    #expect(throws: Abort.self) { try store.setWebPresentation(publish, in: project, user: member, unlocks: []) }
    #expect(throws: Abort.self) { try store.trashWeb("bemutato.web", in: project, user: member, unlocks: []) }
    #expect(!FileManager.default.fileExists(atPath: presentation.appendingPathComponent(".settings.json").path))

    let unlocks = Set(try store.unlock(project, password: "project-pass", user: member))
    try store.setWebPresentation(publish, in: project, user: member, unlocks: unlocks)
    // Publikussá tett prezentációnál is kell a feloldás a kezeléshez.
    #expect(throws: Abort.self) { try store.trashWeb("bemutato.web", in: project, user: member, unlocks: []) }
    try store.trashWeb("bemutato.web", in: project, user: member, unlocks: unlocks)
    #expect(!FileManager.default.fileExists(atPath: presentation.path))
}

/// B3: a kijelentkezéssel törölt munkamenetet egy közben futó kérés végén érkező frissítés nem hozza létre újra.
@Test func deletedSessionIsNotRecreatedByLateUpdate() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sessions-\(UUID())")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let app = try await Application.make(.testing)
    let request = Request(application: app, on: app.eventLoopGroup.next())
    let sessions = FileSessions(directory: root)
    let id = try await sessions.createSession(SessionData(initialData: ["user": "anna", "csrf": "token-1"]), for: request).get()
    try await sessions.deleteSession(id, for: request).get()
    // A kijelentkezés előtt indult kérés (pl. jelenlét long-poll) befejeződik, és a régi adattal frissítene.
    _ = try await sessions.updateSession(id, to: SessionData(initialData: ["user": "anna", "csrf": "token-2"]), for: request).get()
    #expect(try await sessions.readSession(id, for: request).get() == nil)
    sessions.flush()
    #expect(try await FileSessions(directory: root).readSession(id, for: request).get() == nil)
    try await app.asyncShutdown()
}

/// B4: a linkelőnézet az ellenőrzéskor kapott címhez kapcsolódik, nem egy második névfeloldáshoz. A `.invalid` gépnév
/// sosem oldható fel: ha a kérés mégis célba ér, a kliens a rögzített címet használta.
@Test func linkPreviewConnectsToTheCheckedAddress() async throws {
    #expect(try LinkPreviews.checkPublic(URL(string: "http://8.8.8.8/")!) == "8.8.8.8")
    #expect(try LinkPreviews.checkPublic(URL(string: "https://[2001:4860:4860::8888]/")!) == "2001:4860:4860::8888")
    let configuration = LinkPreviews.pinnedConfiguration(host: "Pelda.Invalid", address: "203.0.113.7")
    #expect(configuration.dnsOverride["Pelda.Invalid"] == "203.0.113.7" && configuration.dnsOverride["pelda.invalid"] == "203.0.113.7")

    let app = try await Application.make(.testing)
    app.get("ping") { _ in "pong" }
    app.http.server.configuration.hostname = "127.0.0.1"
    app.http.server.configuration.port = 0
    try await app.server.start()
    let port = try #require(app.http.server.shared.localAddress?.port)
    let client = HTTPClient(eventLoopGroupProvider: .shared(app.eventLoopGroup),
                            configuration: LinkPreviews.pinnedConfiguration(host: "rebind.invalid", address: "127.0.0.1"))
    do {
        let response = try await client.execute(HTTPClientRequest(url: "http://rebind.invalid:\(port)/ping"), timeout: .seconds(5))
        let body = try await response.body.collect(upTo: 1024)
        #expect(String(buffer: body) == "pong")
    } catch {
        Issue.record(error)
    }
    try await client.shutdown()
    await app.server.shutdown()
    try await app.asyncShutdown()
}

// MARK: 3–4. csomag (CODEX B7–B11, F1–F2, rendszerszintű pontok, működési hibák, teljesítmény)

/// B7: a nagy feltöltések útvonalain a jogosultság a törzs beolvasása előtt dől el; jogos feltöltés továbbra is működik.
@Test func largeUploadsCheckRightsBeforeReadingTheBody() async throws {
    let (store, root) = try temporaryStore("upload-rights")
    defer { try? FileManager.default.removeItem(at: root) }
    let password = "titkos-jelszo"
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "szerk", role: .editor, passwordHash: try Bcrypt.hash(password, cost: 4))
    let editor = try #require(try store.user(named: "szerk"))
    let project = try WorksheetPath(["sajat"])
    _ = try store.open(project, user: editor)
    let zip = try Data(contentsOf: try store.exportPackage(project, options: PackageExportRequest(), user: editor, unlocks: []))
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let anonymous = try cookie(loginPage)
        let csrf = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let junk = ByteBuffer(data: Data(repeating: 1, count: 2_000_000))
        let headers: HTTPHeaders = ["Cookie": anonymous, "X-CSRF-Token": csrf, "Content-Type": "application/zip"]
        // Névtelen: importálni nem tud (403), webarchívumot a nem szerkeszthető lapra nem tölthet (401 / 403).
        #expect(try await browser.sendRequest(.POST, "/api/package/upload", headers: headers, body: junk).status == .forbidden)
        let web = try await browser.sendRequest(.POST, "/api/web-archive/sajat?name=a.zip", headers: headers, body: junk)
        #expect([.unauthorized, .forbidden].contains(web.status))
        // Jogos feltöltés: a csomag átmegy.
        let session = try await login(browser, name: "szerk", password: password, path: "sajat")
        let uploaded = try await browser.sendRequest(.POST, "/api/package/upload", headers: [
            "Cookie": session.cookie, "X-CSRF-Token": session.csrf, "Content-Type": "application/zip"], body: ByteBuffer(data: zip))
        #expect(uploaded.status == .ok)
        #expect(try uploaded.content.decode(PackageReport.self).sheets == 1)
    }
}

/// B8: a sikertelen jelszópróbák elfogyasztják a keretet; utána a helyes jelszó sem vizsgálódik (429).
@Test func failedPasswordAttemptsAreLimited() async throws {
    let (store, root) = try temporaryStore("login-limit")
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "anna", role: .admin, passwordHash: try Bcrypt.hash("helyes-jelszo", cost: 4))
    try await withApp(configure: { app in
        configure(app, store: store, secureCookies: false, passwordAttempts: PasswordAttempts(perAddress: 3, perTarget: 3))
    }) { app in
        let browser = try app.testing()
        let page = try await get(browser, "/login")
        let session = try cookie(page)
        let csrf = try attribute("name=\"csrf\" value=\"", in: page.body.string)
        func attempt(_ password: String) async throws -> HTTPStatus {
            try await browser.sendRequest(.POST, "/login", headers: ["Cookie": session]) { request in
                try request.content.encode(Credentials(name: "anna", password: password, csrf: csrf), as: .urlEncodedForm)
            }.status
        }
        for _ in 0..<3 { #expect(try await attempt("rossz") == .unauthorized) }
        #expect(try await attempt("helyes-jelszo") == .tooManyRequests)
    }
    // A sikeres próba nem fogy: a keret csak a sikerteleneken múlik.
    let limiter = TrackRateLimiter(perMinute: 1, burst: 1)
    #expect(limiter.available("x") && limiter.available("x"))
    #expect(limiter.allow("x") && !limiter.available("x"))
}

/// B9: elérhetetlen oldalnál nincs lemezbejegyzés; a takarítás a régieket és a korlát fölöttieket törli.
@Test func linkPreviewStorageIsBounded() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-previews-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let previews = LinkPreviews(root: root, eventLoopGroup: MultiThreadedEventLoopGroup.singleton, maxEntries: 3)
    let directory = root.appendingPathComponent(".link-previews")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let now = Date()
    for (index, age) in [1.0, 2, 3, 4, 40].enumerated() {
        let meta = LinkPreviews.Meta(title: "t", host: "h", image: index == 0 ? "k0.png" : nil, fetched: now.addingTimeInterval(-age * 86_400))
        try JSONEncoder().encode(meta).write(to: directory.appendingPathComponent("k\(index).json"))
    }
    try Data([1]).write(to: directory.appendingPathComponent("k0.png"))
    await previews.prune(now: now)
    let left = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    #expect(left == ["k0.json", "k0.png", "k1.json", "k2.json"], "a 3 legfrissebb marad, a képével")
    // Elérhetetlen (itt: tiltott belső) cím: kártya a gépnévvel, de lemezbejegyzés nélkül.
    let card = try await previews.preview(for: "http://127.0.0.1/", refresh: true, requester: "teszt")
    #expect(card.file == nil && card.meta.title == "127.0.0.1")
    #expect(await previews.storedCount() == 3)
}

/// F1: a rajzeszköz-üzenetek kerete: löketnyi azonnal, utána csak a visszatöltődés ütemében.
@Test func drawingMessagesHaveABudget() {
    let start = ContinuousClock.now
    var budget = MessageBudget(perSecond: 20, burst: 40, now: start)
    var taken = 0
    for _ in 0..<40 where budget.take(now: start) { taken += 1 }
    #expect(taken == 40)
    let overBurst = budget.take(now: start)
    let refilled = budget.take(now: start + .milliseconds(60))
    let again = budget.take(now: start + .milliseconds(60))
    #expect(!overBurst && refilled && !again)
}

/// B10: kijelentkezéskor a munkamenet résztvevője minden szobából kiesik (a csevegés sem jut el hozzá).
@Test func logoutRemovesTheSessionsPeers() throws {
    let (store, root) = try temporaryStore("logout-peers")
    defer { try? FileManager.default.removeItem(at: root) }
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main"])
    let anna = User(name: "anna", role: .admin, passwordHash: ""), bela = User(name: "bela", role: .admin, passwordHash: "")
    _ = try store.open(path, user: anna)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    _ = try live.presence(path, user: anna, client: "anna-tab", action: "select", node: nil, since: nil, loop: loop, session: "S-anna")
    _ = try live.presence(path, user: bela, client: "bela-tab", action: "select", node: nil, since: nil, loop: loop, session: "S-bela")
    live.endSession("S-anna")
    let seen = try live.presence(path, user: bela, client: "bela-tab", action: "select", node: nil, since: nil, loop: loop, session: "S-bela").0
    #expect(seen.participants.map(\.name) == ["bela"])
}

/// B11: az előkészített export csak a készítőnek, egy órán belül, és csak amíg a lapra joga van.
@Test func preparedExportFollowsRightsAndExpiry() throws {
    let (store, root) = try temporaryStore("export-rights")
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "owner", role: .admin, passwordHash: "unused")
    try store.setUser(name: "tag", role: .editor, passwordHash: "unused")
    let owner = try #require(try store.user(named: "owner")), member = try #require(try store.user(named: "tag"))
    let project = try WorksheetPath(["kozos"])
    _ = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "tag"), user: owner, unlocks: [])
    let file = try store.exportPackage(project, options: PackageExportRequest(), user: member, unlocks: [])
    let prepared = try store.registerExport(file, path: project, user: member)
    #expect(try store.registeredExport(prepared.token, user: member) == file)
    #expect(throws: Abort.self) { try store.registeredExport(prepared.token, user: owner) }
    #expect(throws: Abort.self) { try store.registeredExport(prepared.token, user: member, now: Date().addingTimeInterval(7_200)) }
    // A lejárt csomag törlődött; újra elkészítve a jog visszavonása után sem tölthető le.
    let again = try store.registerExport(try store.exportPackage(project, options: PackageExportRequest(), user: member, unlocks: []), path: project, user: member)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "revoke", value: "tag"), user: owner, unlocks: [])
    #expect(throws: Abort.self) { try store.registeredExport(again.token, user: member) }
}

/// Rendszerszintű 3–4. pont: tesztmódban alapból csak a helyi gép; a `--secure-cookies` kapcsoló.
@Test func launchDefaultsKeepTestModeLocal() throws {
    #expect(try LaunchOptions.parse(["--test"]).effectiveHost == "127.0.0.1")
    #expect(try LaunchOptions.parse([]).effectiveHost == "0.0.0.0")
    let exposed = try LaunchOptions.parse(["--test", "--host:::"])
    #expect(exposed.effectiveHost == "::" && exposed.exposedTestMode)
    #expect(!(try LaunchOptions.parse(["--test"]).exposedTestMode))
    #expect(try LaunchOptions.parse(["--http", "--secure-cookies"]).secureCookies)
    #expect(throws: (any Error).self) { try LaunchOptions.parse(["--secure-cookies:1"]) }
    #expect(try LaunchOptions.parse(["--trust-proxy"]).trustProxy && !(try LaunchOptions.parse([]).trustProxy))
}

/// `--trust-proxy`: helyi / magánhálózati kapcsolatnál az `X-Forwarded-For` utolsó tagja a kliens címe; nyilvános címről
/// jövő kérésnél (vagy a kapcsoló nélkül) a fejléc nem számít.
@Test func trustedProxyGivesTheClientAddress() throws {
    #expect(PasswordAttempts.isLocalOrPrivate("127.0.0.1") && PasswordAttempts.isLocalOrPrivate("::1")
            && PasswordAttempts.isLocalOrPrivate("10.1.2.3") && PasswordAttempts.isLocalOrPrivate("172.20.0.1")
            && PasswordAttempts.isLocalOrPrivate("192.168.1.9") && PasswordAttempts.isLocalOrPrivate("::ffff:192.168.1.9")
            && PasswordAttempts.isLocalOrPrivate("fd12::1"))
    #expect(!PasswordAttempts.isLocalOrPrivate("8.8.8.8") && !PasswordAttempts.isLocalOrPrivate("172.32.0.1")
            && !PasswordAttempts.isLocalOrPrivate("2001:db8::1"))
    #expect(PasswordAttempts.clientAddress(remote: "127.0.0.1", forwarded: ["1.1.1.1, 203.0.113.7"], trustProxy: true) == "203.0.113.7")
    #expect(PasswordAttempts.clientAddress(remote: "127.0.0.1", forwarded: ["203.0.113.7"], trustProxy: false) == "127.0.0.1")
    #expect(PasswordAttempts.clientAddress(remote: "198.51.100.2", forwarded: ["203.0.113.7"], trustProxy: true) == "198.51.100.2")
    #expect(PasswordAttempts.clientAddress(remote: "10.0.0.5", forwarded: [], trustProxy: true) == "10.0.0.5")
}

/// Teljesítmény 5: a chatelőzmény a fájl végéről olvasva ugyanazt adja, mint a teljes beolvasás (hibás sorral is).
@Test func chatHistoryReadsFromTheEnd() throws {
    let (store, root) = try temporaryStore("chat-tail")
    defer { try? FileManager.default.removeItem(at: root) }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    var lines: [String] = []
    var all: [ChatMessage] = []
    for index in 0..<500 {
        let message = ChatMessage(id: "m\(index)", author: "anna", time: Date(timeIntervalSince1970: Double(index)), text: String(repeating: "é", count: index % 37))
        all.append(message)
        lines.append(String(decoding: try encoder.encode(message), as: UTF8.self))
        if index == 420 { lines.append("{hibás sor") }
    }
    let url = root.appendingPathComponent("chat.jsonl")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url)
    for block in [7, 100, 4096, 1 << 20] {
        #expect(try store.readChatTail(url, limit: 200, block: block).map(\.id) == all.suffix(200).map(\.id), "blokk: \(block)")
    }
    #expect(try store.readChatTail(url, limit: 1000, block: 64).count == 500)
}

/// Teljesítmény 6: a kódelőnézet csak a fájl elejét olvassa, UTF-8 karakterhatáron lezárva.
@Test func codePreviewReadsOnlyThePrefix() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-prefix-\(UUID()).txt")
    defer { try? FileManager.default.removeItem(at: url) }
    let text = "a" + String(repeating: "ő", count: 10)                  // 21 bájt
    try Data(text.utf8).write(to: url)
    // 3 karakterhez 12 bájt olvasódik: az „a”, öt „ő” és a hatodik első bájtja – ez utóbbi levágódik.
    #expect(utf8Prefix(of: url, characters: 3) == "a" + String(repeating: "ő", count: 5))
    #expect(utf8Prefix(of: url, characters: 100) == text)
    try Data([0xFF, 0xFE, 0x00]).write(to: url)
    #expect(utf8Prefix(of: url, characters: 100) == nil)
}

/// A kívülről bemásolt fájl nem kap magától dobozt, a mappa tartalmában látszik.
@Test func copiedFilesStayOffTheCanvas() throws {
    let (store, root) = try temporaryStore("reconcile")
    defer { try? FileManager.default.removeItem(at: root) }
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let path = try WorksheetPath(["main"])
    _ = try store.open(path, user: admin)
    try Data("# Jegyzet".utf8).write(to: root.appendingPathComponent("main/bemasolt.md"))
    #expect(try store.load(path, user: admin).nodes.isEmpty)
    #expect(try store.contents(path, user: admin, unlocks: []).map(\.lastPathComponent) == ["bemasolt.md"])
}

/// Az oldaltérkép (`<mappa>/~`) a mappa mélyebb szintjeinek változására is ébred; más mappa változására nem.
@Test func sitemapWakesForDeeperFolders() async throws {
    let pages = PageUpdates()
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    let sitemap = pages.subscribe(.viewer("proj/~"))
    pages.publish(.content, at: try WorksheetPath(["masik", "a", "b"]))
    #expect(try await pages.wait(sitemap, on: loop, timeout: 0) == sitemap.version)
    pages.publish(.content, at: try WorksheetPath(["proj", "a", "b", "c"]))
    #expect(try await pages.wait(sitemap, on: loop, timeout: 0) != sitemap.version)
}

/// Leálláskor a várakozó hosszú lekérdezések azonnal válaszolnak (különben a szerver leállása kivárja a 10 mp-es
/// türelmi időt: „Server stop took too long”), és újabb lekérdezés már nem vár.
@Test func shutdownReleasesLongPolls() async throws {
    let (store, root) = try temporaryStore("shutdown")
    defer { try? FileManager.default.removeItem(at: root) }
    let live = Collaboration(store: store)
    let path = try WorksheetPath(["main"])
    let anna = User(name: "anna", role: .admin, passwordHash: "")
    _ = try store.open(path, user: anna)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    let first = try live.presence(path, user: anna, client: "tab", action: "select", node: nil, since: nil, loop: loop).0
    let (_, wait) = try live.presence(path, user: anna, client: "tab", action: "poll", node: nil, since: first.version, loop: loop)
    let pending = try #require(wait)
    let page = live.pages.subscribe(.editor("main"))
    let pageWait = Task { try await live.pages.wait(page.id, since: page.version, on: loop) }
    try await Task.sleep(for: .milliseconds(50))
    let started = ContinuousClock.now
    live.shutdown()
    try await pending.get()
    _ = try await pageWait.value
    // A korlát a 12 mp-es lekérdezési időkorláthoz mér: a teljes tesztkörben az await folytatása mp-eket késhet.
    #expect(started.duration(to: .now) < .seconds(5), "a várakozók azonnal elengednek")
    let (_, later) = try live.presence(path, user: anna, client: "tab", action: "poll", node: nil, since: first.version, loop: loop)
    #expect(later == nil, "leállás közben új lekérdezés nem vár")
}

/// A jogosulatlan módosítás / feltöltés oka érthető üzenetben jön (DocumentAccess.editDenial): belépés nélkül, vendégfiókkal,
/// nem tagként (a létrehozó nevével), zárolt lapnál; szerkesztőnek nincs ok.
@Test func editDenialExplainsWhyUploadIsRefused() throws {
    let (store, root) = try temporaryStore("edit-denial")
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "tag", role: .editor, passwordHash: "unused")
    try store.setUser(name: "kulso", role: .editor, passwordHash: "unused")
    try store.setUser(name: "vendeg", role: .guest, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin")), member = try #require(try store.user(named: "tag"))
    let outsider = try #require(try store.user(named: "kulso")), guest = try #require(try store.user(named: "vendeg"))
    let project = try WorksheetPath(["nyilvanos"])
    let sheet = try store.open(project, user: admin)
    for (action, value) in [("mode", "public"), ("grant", "tag")] {
        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: action, value: value), user: admin, unlocks: [])
    }
    func denial(_ user: User?) throws -> String? { try store.access(project, sheet: sheet, user: user).editDenial(user: user) }
    #expect(try denial(admin) == nil && denial(member) == nil)
    #expect(try denial(nil)?.hasPrefix("Belépés nélkül") == true)
    #expect(try denial(guest)?.hasPrefix("Vendégfiókkal") == true)
    #expect(try denial(outsider)?.contains("Nem vagy ennek a projektnek a szerkesztője") == true)
    #expect(try denial(outsider)?.contains("(admin)") == true)
    // Zárolt lap: a tag sem szerkesztheti, az ok a zárolás.
    _ = try store.manage(project, operation: DocumentAction(scope: "sheet", action: "freeze", value: nil), user: admin, unlocks: [])
    #expect(try denial(member)?.contains("zárolva") == true)
    // A feltöltés hibája ugyanezt az okot hozza.
    do {
        _ = try store.storeAttachment(Data("x".utf8), named: "a.txt", at: project, user: outsider, unlocks: [])
        Issue.record("A nem tag feltöltése nem utasítódott el.")
    } catch let error as Abort {
        #expect(error.status == .forbidden && error.reason.contains("Nem vagy ennek a projektnek a szerkesztője"))
    }
}

/// Postafiók: nyilvános projekt új Log-bejegyzésénél a nem tag olvasó meglévő postafiókja is frissül (nem csak a saját
/// következő olvasásakor).
@Test func publicReaderInboxFollowsTheLog() throws {
    let (store, root) = try temporaryStore("public-inbox")
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "olvaso", role: .editor, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["nyilvanos"])
    _ = try store.open(project, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    let live = TrackLive(store: store)
    // Az olvasónak már van postafiókja (a főoldal egyszer felépítette, még üresen).
    live.inbox.replace("olvaso", [:])
    let access = try store.trackAccess("nyilvanos", user: admin)
    _ = try live.track.perform(access.project, TrackRequest(action: "create", title: "Hír", text: "", kind: .note, recipients: []),
                               rights: access.rights, members: access.members)
    #expect(live.inbox.entries("olvaso")?["nyilvanos"]?.unseen == 1)
    // Nem nyilvános projektnél a nem tag nem kap számlálót.
    let closed = try WorksheetPath(["zart"])
    _ = try store.open(closed, user: admin)
    let closedAccess = try store.trackAccess("zart", user: admin)
    _ = try live.track.perform(closedAccess.project, TrackRequest(action: "create", title: "Belső", text: "", kind: .note, recipients: []),
                               rights: closedAccess.rights, members: closedAccess.members)
    #expect(live.inbox.entries("olvaso")?["zart"] == nil)
}
