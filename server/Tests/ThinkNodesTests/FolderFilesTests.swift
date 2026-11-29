import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Közvetlen fájlcím és mappalista (docs/files-plan.md 4. szakasz).

@Test func directFileURLFollowsProjectRights() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-direct-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(UUID().uuidString, cost: 4))
    try store.setUser(name: "owner", role: .editor, passwordHash: try Bcrypt.hash(UUID().uuidString, cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: owner)
    let folder = root.appendingPathComponent("proj/al")
    try Data([0x89, 0x50, 0x4E, 0x47]).write(to: folder.appendingPathComponent("kép.png"))
    try Data("<script>alert(1)</script>".utf8).write(to: folder.appendingPathComponent("oldal.html"))
    try Data([1, 2, 3]).write(to: folder.appendingPathComponent("adat.bin"))
    try Data("titok".utf8).write(to: folder.appendingPathComponent(".rejtett"))

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        // Belső projekt: belépés nélkül a belépőoldalra irányít.
        let anonymous = try await browser.sendRequest(.GET, "/proj/al/k%C3%A9p.png")
        #expect(anonymous.status == .seeOther)
        #expect(anonymous.headers.first(name: .location)?.hasPrefix("/login?next=") == true)

        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
        // Publikus projekt: a fájl vászon nélkül is elérhető, a böngészőben nyílik meg, elkülönítve.
        let image = try await browser.sendRequest(.GET, "/proj/al/k%C3%A9p.png")
        #expect(image.status == .ok)
        #expect(image.headers.first(name: .contentType) == "image/png")
        #expect(image.headers.first(name: .contentDisposition) == "inline")
        #expect(image.headers.first(name: "X-Content-Type-Options") == "nosniff")
        #expect(image.headers.first(name: "Content-Security-Policy")?.hasPrefix("sandbox") == true)
        #expect(Data(image.body.readableBytesView) == Data([0x89, 0x50, 0x4E, 0x47]))
        // A HTML szövegként jön, soha nem fut; az ismeretlen típus letöltés; `?download` mindig letöltés.
        let html = try await browser.sendRequest(.GET, "/proj/al/oldal.html")
        #expect(html.headers.first(name: .contentType) == "text/plain; charset=utf-8")
        let binary = try await browser.sendRequest(.GET, "/proj/al/adat.bin")
        #expect(binary.headers.first(name: .contentType) == "application/octet-stream")
        #expect(binary.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        let forced = try await browser.sendRequest(.GET, "/proj/al/k%C3%A9p.png?download")
        #expect(forced.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        // Rejtett fájl, beállításfájl, lapfájl és kifelé mutató út nem szolgálható ki.
        for path in ["/proj/al/.rejtett", "/proj/al/.settings.json", "/proj/al/al.thnode", "/proj/al/..%2F..%2F.settings.json", "/proj/al/nincs.txt"] {
            let status = try await browser.sendRequest(.GET, path).status
            // A kifelé mutató utat már a Vapor elutasítja (403), a többit az útvonal (404).
            #expect([.notFound, .forbidden].contains(status), "\(path): \(status)")
        }
        // A lap címe továbbra is a lap.
        let sheet = try await browser.sendRequest(.GET, "/proj/al")
        #expect(sheet.status == .ok && sheet.body.string.contains("worksheet-view"))
    }
}

@Test func folderListingShowsSheetsFoldersAndFiles() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-listing-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
    _ = try store.open(WorksheetPath(folder: ["proj"], sheet: "Masik", main: false), user: owner, createOnly: true)
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: owner)
    let files = root.appendingPathComponent("proj/fajlok")
    try FileManager.default.createDirectory(at: files.appendingPathComponent("belso"), withIntermediateDirectories: true)
    try Data("szöveg".utf8).write(to: files.appendingPathComponent("jegyzet.txt"))

    // Tárolói szinten: a főlap elöl, mappák, fájlok.
    let listing = try store.folderListing(project, user: owner, unlocks: [])
    #expect(listing.sheets.map(\.path.url) == ["proj", "proj/Masik"])
    #expect(listing.folders == ["al", "fajlok"])
    #expect(try store.folderListing(try WorksheetPath(["proj", "fajlok"]), user: owner, unlocks: []).files.map(\.name) == ["jegyzet.txt"])

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        // Lap nélküli mappa: a címe a mappalista.
        let plain = try await browser.sendRequest(.GET, "/proj/fajlok")
        #expect(plain.status == .ok)
        #expect(plain.body.string.contains("folder-view") && plain.body.string.contains("jegyzet.txt"))
        #expect(plain.body.string.contains("href=\"/proj/fajlok/belso?list\""))
        #expect(plain.body.string.contains("href=\"/proj/fajlok/jegyzet.txt\""))
        // Lapos mappa: `?list` (bármely lapjáról) a mappalista, nélküle a lap.
        let listed = try await browser.sendRequest(.GET, "/proj/Masik?list")
        #expect(listed.body.string.contains("folder-view") && listed.body.string.contains("href=\"/proj/Masik\""))
        #expect(listed.body.string.contains("(főlap)"))
        let viewer = try await browser.sendRequest(.GET, "/proj")
        #expect(viewer.body.string.contains("worksheet-view") && viewer.body.string.contains("href=\"/proj?list\""))
        // Nem létező mappa: 404.
        #expect(try await browser.sendRequest(.GET, "/proj/nincs?list").status == .notFound)
    }
}
