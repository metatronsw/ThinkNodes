import Foundation
import Testing
import VaporTesting
import AsyncHTTPClient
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

    // Belépés nélküli webhely: a publikus projekt vendégként szerkeszthető, a fájl publikussá tehető.
    #expect(try store.access(project, sheet: sheet, user: nil).editable)
    try store.setFilePublic(name, publicAccess: true, in: project, user: nil, unlocks: [])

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

/// B5: a képernyőkép-Chromium hálózat nélkül fut (a helyi címek sem kivételek, névfeloldás nincs, WebRTC sem kerülhet
/// meg). A tényleges hatást helyi Chromiummal és figyelő szerverrel ellenőriztük (a feltöltött oldal kérései nem érnek célba).
@Test func screenshotBrowserRunsOffline() {
    let arguments = WebScreenshot.offlineArguments
    #expect(arguments.contains { $0.hasPrefix("--proxy-server=") })
    #expect(arguments.contains("--proxy-bypass-list=<-loopback>"))
    #expect(arguments.contains("--host-resolver-rules=MAP * ~NOTFOUND"))
    #expect(arguments.contains("--force-webrtc-ip-handling-policy=disable_non_proxied_udp"))
}
