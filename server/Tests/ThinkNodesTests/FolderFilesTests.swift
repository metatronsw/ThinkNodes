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
        let anonymous = try await get(browser, "/proj/al/k%C3%A9p.png")
        #expect(anonymous.status == .seeOther)
        #expect(anonymous.headers.first(name: .location)?.hasPrefix("/login?next=") == true)

        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
        // Publikus projekt: a fájl vászon nélkül is elérhető, a böngészőben nyílik meg, elkülönítve.
        let image = try await get(browser, "/proj/al/k%C3%A9p.png")
        #expect(image.status == .ok)
        #expect(image.headers.first(name: .contentType) == "image/png")
        #expect(image.headers.first(name: .contentDisposition) == "inline")
        #expect(image.headers.first(name: "X-Content-Type-Options") == "nosniff")
        #expect(image.headers.first(name: "Content-Security-Policy")?.hasPrefix("sandbox") == true)
        #expect(Data(image.body.readableBytesView) == Data([0x89, 0x50, 0x4E, 0x47]))
        // A HTML szövegként jön, soha nem fut; az ismeretlen típus letöltés; `?download` mindig letöltés.
        let html = try await get(browser, "/proj/al/oldal.html")
        #expect(html.headers.first(name: .contentType) == "text/plain; charset=utf-8")
        let binary = try await get(browser, "/proj/al/adat.bin")
        #expect(binary.headers.first(name: .contentType) == "application/octet-stream")
        #expect(binary.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        let forced = try await get(browser, "/proj/al/k%C3%A9p.png?download")
        #expect(forced.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        // Rejtett fájl, beállításfájl, lapfájl és kifelé mutató út nem szolgálható ki.
        for path in ["/proj/al/.rejtett", "/proj/al/.settings.json", "/proj/al/al.thnode", "/proj/al/..%2F..%2F.settings.json", "/proj/al/nincs.txt"] {
            let status = try await get(browser, path).status
            // A kifelé mutató utat már a Vapor elutasítja (403), a többit az útvonal (404).
            #expect([.notFound, .forbidden].contains(status), "\(path): \(status)")
        }
        // A lap címe továbbra is a lap.
        let sheet = try await get(browser, "/proj/al")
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
    #expect(listing.sheets.map(\.path.url) == ["proj/proj", "proj/Masik"])
    #expect(listing.folders == ["al", "fajlok"])
    #expect(try store.folderListing(try WorksheetPath(["proj", "fajlok"]), user: owner, unlocks: []).files.map(\.name) == ["jegyzet.txt"])

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        // Lap nélküli mappa: a címe a mappalista.
        let plain = try await get(browser, "/proj/fajlok")
        #expect(plain.status == .ok)
        #expect(plain.body.string.contains("folder-view") && plain.body.string.contains("jegyzet.txt"))
        #expect(plain.body.string.contains("href=\"/proj/fajlok/belso?list\""))
        #expect(plain.body.string.contains("href=\"/proj/fajlok/jegyzet.txt\""))
        // Lapos mappa: `?list` (bármely lapjáról) a mappalista, nélküle a lap.
        let listed = try await get(browser, "/proj/Masik?list")
        #expect(listed.body.string.contains("folder-view") && listed.body.string.contains("href=\"/proj/Masik\""))
        #expect(listed.body.string.contains("(főlap)"))
        let viewer = try await get(browser, "/proj")
        #expect(viewer.body.string.contains("worksheet-view") && viewer.body.string.contains("href=\"/proj/proj?list\""))
        // Az almappa főlapjának kártyáján a mappa adatai (Mappa átnevezése / lomtárba a helyi menüben).
        #expect(viewer.body.string.contains("data-folder-name=\"al\" data-folder-parent=\"proj\""))
        // A lap API-ja a lap mappáját is megadja (áthúzott fájldoboz forrása).
        let api = try await get(browser, "/api/worksheet/proj/Masik")
        #expect(api.headers.first(name: "X-ThinkNodes-Folder") == "proj")
        // Nem létező mappa: 404.
        #expect(try await get(browser, "/proj/nincs?list").status == .notFound)
    }
}

@Test func folderListingManagesFilesAndFolders() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-manage-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    let folder = root.appendingPathComponent("proj")
    try Data("jegyzet".utf8).write(to: folder.appendingPathComponent("jegyzet.txt"))

    // Fájlok a vászonra: a lapon nem szereplő fájl dobozt kap (egyszer).
    var sheet = try store.placingFolderFiles(project, user: owner, unlocks: [])
    #expect(sheet.nodes.map { $0.file?.filename } == ["jegyzet.txt"])
    sheet = try store.update(project, worksheet: sheet, user: owner)
    #expect(try store.placingFolderFiles(project, user: owner, unlocks: []).nodes.count == 1)

    // Átnevezés: a doboz követi; a kiterjesztés nem változhat; foglalt név nem lehet.
    try store.renameFolderFile(project, from: "jegyzet.txt", to: "uj.txt", user: owner, unlocks: [])
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("uj.txt").path))
    #expect(try store.load(project, user: owner).nodes.first?.file?.filename == "uj.txt")
    #expect(throws: Abort.self) { try store.renameFolderFile(project, from: "uj.txt", to: "uj.md", user: owner, unlocks: []) }
    try Data("masik".utf8).write(to: folder.appendingPathComponent("masik.txt"))
    #expect(throws: Abort.self) { try store.renameFolderFile(project, from: "masik.txt", to: "uj.txt", user: owner, unlocks: []) }
    // Név szerint hivatkozó doboz (azonosító nélkül) is követi.
    sheet = try store.load(project, user: owner)
    sheet.nodes.append(Idea(id: "byname", type: "text", file: CanvasFile(asset: "masik.txt", filename: "masik.txt"), position: Point(x: 0, y: 400)))
    sheet = try store.update(project, worksheet: sheet, user: owner)
    try store.renameFolderFile(project, from: "masik.txt", to: "harmadik.txt", user: owner, unlocks: [])
    #expect(try store.load(project, user: owner).nodes.last?.file?.filename == "harmadik.txt")

    // Publikus jog és lomtár; a doboz visszavonással visszahozza a fájlt.
    try store.setFolderFilePublic(project, named: "uj.txt", publicAccess: true, user: owner, unlocks: [])
    #expect(try store.folderListing(project, user: owner, unlocks: []).files.first { $0.name == "uj.txt" }?.publicAccess == true)
    try store.trashFolderFile(project, named: "uj.txt", user: owner, unlocks: [])
    #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("uj.txt").path))
    #expect(try store.trashContents("proj", user: owner, unlocks: []).map(\.path).contains("uj.txt"))

    // Almappa: átnevezéskor a laponkénti beállítás és a főlap-jelölés követi; lomtárba a tartalmával.
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: owner)
    _ = try store.open(WorksheetPath(folder: ["proj", "al"], sheet: "Masik", main: false), user: owner, createOnly: true)
    _ = try store.manage(try store.sheetPath(["proj", "al", "Masik"]), operation: DocumentAction(scope: "sheet", action: "main"), user: owner, unlocks: [])
    let renamed = try store.renameSubfolder(project, named: "al", to: "uj", user: owner, unlocks: [])
    #expect(renamed.url == "proj/uj")
    #expect(try store.sheetPath(["proj", "uj"]).sheet == "Masik")
    let settings = try String(contentsOf: folder.appendingPathComponent(".settings.json"), encoding: .utf8)
    #expect(settings.contains("\"uj/Masik.thnode\"") && settings.contains("\"uj\" : \"Masik\"") && !settings.contains("\"al/"))
    #expect(throws: Abort.self) { _ = try store.renameSubfolder(project, named: "uj", to: "proj", user: owner, unlocks: []) }
    try store.trashSubfolder(project, named: "uj", user: owner, unlocks: [])
    #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("uj").path))
    let afterTrash = try String(contentsOf: folder.appendingPathComponent(".settings.json"), encoding: .utf8)
    #expect(!afterTrash.contains("\"uj/") && !afterTrash.contains("\"uj\" :"))
    #expect(try store.trashContents("proj", user: owner, unlocks: []).contains { $0.path == "uj" && $0.kind == "folder" })
}

@Test func uploadIntoFolderWithoutSheets() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-upload-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root, testMode: true)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    _ = try store.open(try WorksheetPath(["proj"]), user: owner)
    try FileManager.default.createDirectory(at: root.appendingPathComponent("proj/fajlok"), withIntermediateDirectories: true)
    let stored = try store.storeAttachment(Data("szöveg".utf8), named: "a.txt", at: try store.sheetPath(["proj", "fajlok"]), user: owner, unlocks: [])
    #expect(!stored.isEmpty)
    #expect(try store.folderListing(try WorksheetPath(["proj", "fajlok"]), user: owner, unlocks: []).files.map(\.name) == ["a.txt"])
}

@Test func folderRenameUpdatesLinksAndSheetlessProjectsAreListed() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-links-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    var main = try store.open(project, user: owner)
    var inner = try store.open(try WorksheetPath(["proj", "al"]), user: owner)
    main.nodes = [
        Idea(id: "rel", text: "Relatív", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "al")),
        Idea(id: "abs", text: "Abszolút", position: Point(x: 0, y: 100), link: NodeLink(kind: .sheet, target: "/proj/al")),
        Idea(id: "other", text: "Más", position: Point(x: 0, y: 200), link: NodeLink(kind: .sheet, target: "/proj")),
    ]
    main = try store.update(project, worksheet: main, user: owner)
    inner.nodes = [Idea(id: "up", text: "Fel", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: ".."))]
    inner = try store.update(try WorksheetPath(["proj", "al"]), worksheet: inner, user: owner)

    let renamed = try store.renameSubfolder(project, named: "al", to: "uj", user: owner, unlocks: [])
    let updates = store.folderLinkUpdates(project: "proj", from: ["proj", "al"], to: renamed.parts)
    #expect(updates.map(\.path.url) == ["proj/proj"])
    let links = Dictionary(uniqueKeysWithValues: updates[0].sheet.nodes.map { ($0.id, $0.link?.target ?? "") })
    #expect(links == ["rel": "uj", "abs": "/proj/uj", "other": "/proj"])

    // Lap nélküli projekt: a főoldalra mappakártyaként kerül.
    try FileManager.default.createDirectory(at: root.appendingPathComponent("csakfajl"), withIntermediateDirectories: true)
    try Data(#"{"owner":"owner","guestReadable":false}"#.utf8).write(to: root.appendingPathComponent("csakfajl/.settings.json"))
    #expect(store.sheetlessProjects(user: owner, unlocks: []).map(\.path.url) == ["csakfajl"])
    #expect(store.sheetlessProjects(user: nil, unlocks: []).isEmpty)
}

@Test func largeUploadsStreamIntoTheFolder() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-stream-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    let folder = root.appendingPathComponent("proj")

    let temporary = try store.beginFolderUpload(project, named: "nagy.bin", user: owner, unlocks: [])
    #expect(temporary.lastPathComponent.hasPrefix(".upload-") && temporary.deletingLastPathComponent().lastPathComponent == "proj")
    try Data(repeating: 7, count: 1024).write(to: temporary)
    try store.finishFolderUpload(project, temporary: temporary, named: "nagy.bin", user: owner, unlocks: [])
    #expect(try Data(contentsOf: folder.appendingPathComponent("nagy.bin")).count == 1024)
    // Foglalt név, táblázatfájl, rossz fejléc (PNG-nek mondott szöveg), jogosulatlan feltöltő.
    #expect(throws: Abort.self) { try store.beginFolderUpload(project, named: "nagy.bin", user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.beginFolderUpload(project, named: "tabla.tntable", user: owner, unlocks: []) }
    let fake = try store.beginFolderUpload(project, named: "kep.png", user: owner, unlocks: [])
    try Data("nem kep".utf8).write(to: fake)
    #expect(throws: Abort.self) { try store.finishFolderUpload(project, temporary: fake, named: "kep.png", user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.beginFolderUpload(project, named: "x.bin", user: nil, unlocks: []) }
}

/// Állandó lapcím (docs/files-plan.md): a mappa címe a főlapra irányít; a mentés csak a lap kifejezett címére megy, így
/// főlapváltás után a régi főlap szerkesztője nem írhatja felül az új főlapot (a BUGS.md adatvesztéses esete).
@Test func stableSheetAddressesPreventOverwritesAfterMainChange() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-stable-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root, testMode: true)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    _ = try store.open(WorksheetPath(folder: ["proj"], sheet: "Masik", main: false), user: owner, createOnly: true)

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        // A mappa címe a főlap kifejezett címére irányít (a megtekintő és a szerkesztő is).
        let folder = try await browser.sendRequest(.GET, "/proj?note=x")
        #expect(folder.status == .seeOther && folder.headers.first(name: .location) == "/proj/proj?note=x")
        let editorRedirect = try await browser.sendRequest(.GET, "/edit/proj")
        #expect(editorRedirect.headers.first(name: .location) == "/edit/proj/proj")
        let page = try await get(browser, "/edit/proj")
        #expect(page.body.string.contains("data-path=\"proj/proj\""))
        let session = (cookie: try cookie(page), csrf: try attribute("data-csrf=\"", in: page.body.string))

        // A régi főlap szerkesztője betöltötte a lapot, közben a Masik lett a főlap.
        var oldMain = try store.load(try store.sheetPath(["proj", "proj"]), user: owner)
        _ = try store.manage(try store.sheetPath(["proj", "Masik"]), operation: DocumentAction(scope: "sheet", action: "main"), user: owner, unlocks: [])
        oldMain.title = "A régi főlap mentése"
        // A mappacímre küldött mentés nem jut el az új főlapra.
        let viaFolder = try await browser.sendRequest(.PUT, "/api/worksheet/proj", headers: [
            "Cookie": session.cookie, "If-Match": "\"\(oldMain.revision)\"", "X-CSRF-Token": session.csrf,
        ]) { try $0.content.encode(oldMain) }
        #expect(viaFolder.status == .conflict)
        #expect(try store.load(try store.sheetPath(["proj", "Masik"]), user: owner).title == "Masik")
        // A kifejezett címre küldött mentés a saját lapot menti.
        let explicit = try await save(browser, path: "proj/proj", worksheet: oldMain, session: session)
        #expect(explicit.status == .ok)
        #expect(try store.load(try store.sheetPath(["proj", "proj"]), user: owner).title == "A régi főlap mentése")
        #expect(try store.load(try store.sheetPath(["proj", "Masik"]), user: owner).title == "Masik")
    }
}
