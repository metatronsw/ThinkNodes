import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Közvetlen fájlcím és mappalista.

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
    try Data("%PDF-1.4".utf8).write(to: folder.appendingPathComponent("leiras.pdf"))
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
        // A HTML szövegként jön, soha nem fut; az ismeretlen típus letöltés; `?dl` mindig letöltés.
        let html = try await get(browser, "/proj/al/oldal.html")
        #expect(html.headers.first(name: .contentType) == "text/plain; charset=utf-8")
        let binary = try await get(browser, "/proj/al/adat.bin")
        #expect(binary.headers.first(name: .contentType) == "application/octet-stream")
        #expect(binary.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        // A PDF letöltésként jön (a böngésző PDF-nézője nem nyílik meg a ThinkNodes címén).
        let pdf = try await get(browser, "/proj/al/leiras.pdf")
        #expect(pdf.headers.first(name: .contentType) == "application/octet-stream")
        #expect(pdf.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        #expect(pdf.headers.first(name: "Content-Security-Policy")?.hasPrefix("sandbox") == true)
        let forced = try await get(browser, "/proj/al/k%C3%A9p.png?dl")
        #expect(forced.headers.first(name: .contentDisposition)?.hasPrefix("attachment") == true)
        // Rejtett fájl, beállításfájl, lapfájl és kifelé mutató út nem szolgálható ki.
        for path in ["/proj/al/.rejtett", "/proj/al/.settings.json", "/proj/al/al.thnode", "/proj/al/..%2F..%2F.settings.json", "/proj/al/nincs.txt"] {
            let status = try await get(browser, path).status
            // A kifelé mutató utat már a Vapor elutasítja (403), a többit az útvonal (404).
            #expect([.notFound, .forbidden].contains(status), "\(path): \(status)")
        }
        // A mappa oldaltérképe (`?map`): a fájlja a letölthető fájlok között.
        let sheet = try await get(browser, "/proj/al/?map")
        #expect(sheet.status == .ok && sheet.body.string.contains("id=\"sitemap\""))
        #expect(sheet.body.string.contains("href=\"/proj/al/oldal.html\""))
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
        // Lap nélküli mappa: a címe (kérdés nélkül is) az oldaltérkép; az almappa a fában, a fájl a letölthető fájlok között.
        let plain = try await get(browser, "/proj/fajlok")
        #expect(plain.status == .ok)
        #expect(plain.body.string.contains("id=\"sitemap\"") && plain.body.string.contains("jegyzet.txt"))
        #expect(plain.body.string.contains("href=\"/proj/fajlok/belso/?map\""))
        #expect(plain.body.string.contains("href=\"/proj/fajlok/jegyzet.txt\""))
        // A régi címek megszűntek, átirányítás nélkül (docs/url-plan.md): a lapnév az útvonalban és az `/edit/` 404.
        #expect(try await get(browser, "/proj/Masik?list").status == .notFound)
        #expect(try await get(browser, "/edit/proj/Masik").status == .notFound)
        let viewer = try await get(browser, "/proj/?map")
        #expect(viewer.body.string.contains("id=\"sitemap\"") && !viewer.body.string.contains("?list"))
        // A főlap jele ⦿ (a többi lapé •), felirat nélkül.
        #expect(viewer.body.string.contains("⦿") && !viewer.body.string.contains("(főlap)"))
        // A fa: a mappa lapjai kártyán (a lap címe a szerkesztőt nyitja), az almappa a saját oldaltérképére mutat, a más
        // mappában lévő fájl mellett az útvonala áll.
        // Minden lap kártyája a lap címére (szerkesztő) visz; a nagy megtekintő vászon megszűnt (2026-12-03).
        #expect(viewer.body.string.contains("data-path=\"proj/Masik\"") && viewer.body.string.contains("href=\"/proj/?page=Masik\""))
        #expect(viewer.body.string.contains("data-path=\"proj/proj\"") && viewer.body.string.contains("href=\"/proj/\""))
        #expect(viewer.body.string.contains("href=\"/proj/al/\""))
        #expect(!viewer.body.string.contains("/view-frame/") && !viewer.body.string.contains("sitemap-view") && !viewer.body.string.contains("?sheet="))
        #expect(viewer.body.string.contains("<summary><a href=\"/proj/al/?map\">"))
        // A projekt összes fájlja külön oldalon (`/proj/?file`, a Files gomb): mappánként, egymás alatt; az oldaltérképen a fájlok
        // a mappájuk alatt (a fában a lapok után).
        #expect(viewer.body.string.contains("href=\"/proj/fajlok/jegyzet.txt\"") && viewer.body.string.contains("href=\"/proj/?file&amp;from="))
        let filesPage = try await get(browser, "/proj/?file").body.string
        #expect(filesPage.contains("href=\"/proj/fajlok/jegyzet.txt\"") && filesPage.contains("<a href=\"/proj/fajlok/?map\">"))
        #expect(filesPage.contains("class=\"site-header\""))
        // A lap címe (`?page=`) a szerkesztőt nyitja; a `/open` cím a lap útvonalából ide irányít.
        let direct = try await get(browser, "/proj/?page=Masik")
        #expect(direct.status == .ok && direct.body.string.contains("id=\"editor\"") && direct.body.string.contains("data-path=\"proj/Masik\""))
        let opened = try await get(browser, "/open?path=proj/Masik")
        #expect(opened.status == .seeOther && opened.headers.first(name: .location) == "/proj/?page=Masik")
        let openedFolder = try await get(browser, "/open?path=proj/al")
        #expect(openedFolder.headers.first(name: .location) == "/proj/al/")
        // A lap képe változatlan lapnál 304.
        let picture = try await get(browser, "/api/preview/proj/Masik")
        let tag = try #require(picture.headers.first(name: .eTag))
        #expect(try await get(browser, "/api/preview/proj/Masik", headers: ["If-None-Match": tag]).status == .notModified)
        // Az almappa főlapjának kártyáján a mappa adatai (Mappa átnevezése / lomtárba a helyi menüben).
        #expect(viewer.body.string.contains("data-folder-name=\"al\" data-folder-parent=\"proj\""))
        // A lap API-ja a lap mappáját is megadja (áthúzott fájldoboz forrása).
        let api = try await get(browser, "/api/worksheet/proj/Masik")
        #expect(api.headers.first(name: "X-ThinkNodes-Folder") == "proj")
        // Nem létező mappa: 404.
        #expect(try await get(browser, "/proj/nincs?list").status == .notFound)
    }
}

/// A mappa fájljait a főlap saját zárolása mellett is kezelheti a projekt szerkesztője (a lapot nem); a projekt
/// zárolásánál már nem.
@Test func lockedMainSheetKeepsFolderFilesEditable() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-lockedfiles-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: "x")
    try store.setUser(name: "owner", role: .editor, passwordHash: "x")
    try store.setUser(name: "tag", role: .editor, passwordHash: "x")
    let owner = try #require(try store.user(named: "owner")), member = try #require(try store.user(named: "tag"))
    let project = try WorksheetPath(["proj"]), folder = try WorksheetPath(["proj", "al"])
    _ = try store.open(project, user: owner)
    _ = try store.open(folder, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "tag"), user: owner, unlocks: [])
    try Data("jegyzet".utf8).write(to: root.appendingPathComponent("proj/al/jegyzet.txt"))
    _ = try store.manage(folder, operation: DocumentAction(scope: "sheet", action: "freeze", value: nil), user: owner, unlocks: [])
    #expect(!(try store.access(folder, sheet: Worksheet(title: ""), user: member).editable))
    #expect(try store.access(folder, sheet: Worksheet(title: ""), user: member).filesEditable)
    try store.renameFolderFile(folder, from: "jegyzet.txt", to: "uj.txt", user: member, unlocks: [])
    #expect(throws: Abort.self) { try store.placingFolderFiles(folder, user: member, unlocks: []) }
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "freeze", value: nil), user: owner, unlocks: [])
    #expect(!(try store.access(folder, sheet: Worksheet(title: ""), user: member).filesEditable))
    #expect(throws: Abort.self) { try store.renameFolderFile(folder, from: "uj.txt", to: "masik.txt", user: member, unlocks: []) }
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

/// Mappa feltöltése fájlokként (Public/folder-upload.js): lap nélküli almappa a megjelenített névvel, ASCII fizikai
/// névvel, foglaltnál sorszámmal; alá is lehet mappát tenni és fájlt tölteni; .web alá és jog nélkül nem.
@Test func uploadedFolderBecomesSheetlessSubfolder() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-folder-upload-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root, testMode: true)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    let created = try store.createSubfolder(project, named: "Képek és  rajzok", user: owner, unlocks: [])
    #expect(created.parts == ["proj", "kepek_es_rajzok"])
    #expect(store.folderTitles(created.parts) == ["proj", "Képek és rajzok"])
    #expect(try store.folderListing(created, user: owner, unlocks: []).sheets.isEmpty)
    let second = try store.createSubfolder(project, named: "kepek es rajzok", user: owner, unlocks: [])
    #expect(second.parts == ["proj", "kepek_es_rajzok-2"])
    let nested = try store.createSubfolder(created, named: "ikonok", user: owner, unlocks: [])
    _ = try store.storeAttachment(Data("szöveg".utf8), named: "a.txt", at: try store.sheetPath(nested.parts), user: owner, unlocks: [])
    #expect(try store.folderListing(nested, user: owner, unlocks: []).files.map(\.name) == ["a.txt"])
    #expect(try store.folderListing(created, user: owner, unlocks: []).folders == ["ikonok"])
    #expect(throws: (any Error).self) { try store.createSubfolder(project, named: "!!!", user: owner, unlocks: []) }
    #expect(throws: (any Error).self) { try store.createSubfolder(try WorksheetPath(["proj", "nincs"]), named: "x", user: owner, unlocks: []) }
    #expect(throws: (any Error).self) { try store.createSubfolder(project, named: "x", user: nil, unlocks: []) }
}

/// Fájl és almappa áthelyezése a projekt egy másik mappájába: a rá mutató dobozok és laplinkek követik; önmagába, a saját
/// almappájába, foglalt névre és más projektbe nem.
@Test func filesAndFoldersMoveBetweenFolders() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-move-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root, testMode: true)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    var main = try store.open(project, user: owner)
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: owner)
    _ = try store.open(try WorksheetPath(["proj", "cel"]), user: owner)
    _ = try store.open(try WorksheetPath(["masik"]), user: owner)
    _ = try store.storeAttachment(Data("szöveg".utf8), named: "a.txt", at: project, user: owner, unlocks: [])
    _ = try store.storeAttachment(Data("másik".utf8), named: "b.txt", at: try store.sheetPath(["proj", "al"]), user: owner, unlocks: [])
    main.nodes = [
        Idea(id: "own", type: "text", file: CanvasFile(asset: "a.txt", filename: "a.txt"), position: Point(x: 0, y: 0)),
        Idea(id: "far", type: "text", file: CanvasFile(asset: "b.txt", source: "al", filename: "b.txt"), position: Point(x: 0, y: 200)),
        Idea(id: "link", text: "Al", position: Point(x: 0, y: 400), link: NodeLink(kind: .sheet, target: "al")),
    ]
    main = try store.update(project, worksheet: main, user: owner)

    // Fájl: a saját mappájából az almappába; a doboz forrása az új mappa.
    let fileUpdates = try store.moveFolderFile(project, named: "a.txt", to: try WorksheetPath(["proj", "cel"]), user: owner, unlocks: [])
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("proj/cel/a.txt").path))
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("proj/a.txt").path))
    #expect(fileUpdates.map(\.path.url) == ["proj/proj"])
    main = try store.update(project, worksheet: fileUpdates[0].sheet, user: owner)
    #expect(main.nodes.first { $0.id == "own" }?.file?.source == "cel")
    // Vissza a lap mappájába: forrás nélkül.
    let back = try store.moveFolderFile(try WorksheetPath(["proj", "cel"]), named: "a.txt", to: project, user: owner, unlocks: [])
    #expect(back.first?.sheet.nodes.first { $0.id == "own" }?.file?.source == nil)
    main = try store.update(project, worksheet: back[0].sheet, user: owner)
    // Foglalt név és más projekt: nem.
    _ = try store.storeAttachment(Data("x".utf8), named: "a.txt", at: try store.sheetPath(["proj", "cel"]), user: owner, unlocks: [])
    #expect(throws: Abort.self) { _ = try store.moveFolderFile(project, named: "a.txt", to: try WorksheetPath(["proj", "cel"]), user: owner, unlocks: []) }
    #expect(throws: Abort.self) { _ = try store.moveFolderFile(project, named: "a.txt", to: try WorksheetPath(["masik"]), user: owner, unlocks: []) }

    // Mappa: az „al” a „cel” alá; a laplink és a fájlra mutató doboz követi, a beállításkulcsok is.
    #expect(store.projectFolders("proj").map(\.path.url) == ["proj", "proj/al", "proj/cel"])
    #expect(throws: Abort.self) { _ = try store.moveSubfolder(project, named: "cel", to: try WorksheetPath(["proj", "cel"]), user: owner, unlocks: []) }
    let moved = try store.moveSubfolder(project, named: "al", to: try WorksheetPath(["proj", "cel"]), user: owner, unlocks: [])
    #expect(moved.old.url == "proj/al" && moved.new.url == "proj/cel/al")
    #expect(store.locate(["proj", "cel", "al"]) != nil && store.locate(["proj", "al"]) == nil)
    #expect(throws: Abort.self) { _ = try store.moveSubfolder(try WorksheetPath(["proj", "cel"]), named: "al", to: try WorksheetPath(["proj", "cel", "al"]), user: owner, unlocks: []) }
    let updates = store.folderLinkUpdates(project: "proj", from: moved.old.parts, to: moved.new.parts)
    let sheet = try #require(updates.first { $0.path.url == "proj/proj" }?.sheet)
    #expect(sheet.nodes.first { $0.id == "far" }?.file?.source == "cel/al")
    #expect(sheet.nodes.first { $0.id == "link" }?.link?.target == "cel/al")
    _ = try store.update(project, worksheet: sheet, user: owner)
    #expect(store.projectFolders("proj").map(\.label) == ["proj", "proj / al", "proj / cel", "proj / cel / al"].filter { $0 != "proj / al" })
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

    // Más projekt abszolút laplinkje és a szerver címére mutató webcíme (más gazdagépé nem) is követi (2026-12-07).
    let otherProject = try WorksheetPath(["masik"])
    var foreign = try store.open(otherProject, user: owner)
    foreign.nodes = [
        Idea(id: "abs", text: "Abszolút", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "/proj/al")),
        Idea(id: "web", text: "Cím", position: Point(x: 0, y: 100), link: NodeLink(kind: .url, target: "https://tn.example/proj/al/lap?edit=1#d")),
        Idea(id: "kulso", text: "Külső", position: Point(x: 0, y: 200), link: NodeLink(kind: .url, target: "https://mas.example/proj/al/lap")),
    ]
    foreign = try store.update(otherProject, worksheet: foreign, user: owner)
    let everywhere = store.folderLinkUpdates(project: "proj", from: ["proj", "al"], to: renamed.parts, hosts: ["tn.example"])
    #expect(everywhere.map(\.path.url) == ["proj/proj", "masik/masik"])
    let foreignLinks = Dictionary(uniqueKeysWithValues: everywhere[1].sheet.nodes.map { ($0.id, $0.link?.target ?? "") })
    #expect(foreignLinks == ["abs": "/proj/uj", "web": "https://tn.example/proj/uj/lap?edit=1#d", "kulso": "https://mas.example/proj/al/lap"])

    // Lap nélküli projekt: a főoldalra mappakártyaként kerül.
    try FileManager.default.createDirectory(at: root.appendingPathComponent("csakfajl"), withIntermediateDirectories: true)
    try Data(#"{"owner":"owner","guestReadable":false}"#.utf8).write(to: root.appendingPathComponent("csakfajl/.settings.json"))
    #expect(store.sheetlessProjects(user: owner, unlocks: []).map(\.path.url) == ["csakfajl"])
    #expect(store.sheetlessProjects(user: nil, unlocks: []).isEmpty)
    // Rejtett, publikus lap nélküli projekt: a létrehozó (és az admin) látja, más olvasó nem.
    try Data(#"{"owner":"owner","guestReadable":true,"worksheets":{"csakfajl.thnode":{"hidden":true}}}"#.utf8)
        .write(to: root.appendingPathComponent("csakfajl/.settings.json"))
    let reader = User(name: "olvaso", role: .editor, passwordHash: "")
    let creator = User(name: "owner", role: .editor, passwordHash: "")
    #expect(store.sheetlessProjects(user: creator, unlocks: []).map(\.path.url) == ["csakfajl"])
    #expect(store.sheetlessProjects(user: creator, unlocks: []).first?.access.hidden == true)
    #expect(store.sheetlessProjects(user: reader, unlocks: []).isEmpty)
    try Data(#"{"owner":"owner","guestReadable":true}"#.utf8).write(to: root.appendingPathComponent("csakfajl/.settings.json"))
    #expect(store.sheetlessProjects(user: reader, unlocks: []).map(\.path.url) == ["csakfajl"])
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
    // Szabad név (`unique=1`, a vászonra húzott nagy kép / hang): foglaltnál sorszám, szabadnál marad; más hiba nem nyelődik el.
    #expect(try store.freeUploadName(project, named: "nagy.bin", user: owner, unlocks: []) == "nagy 2.bin")
    try Data().write(to: folder.appendingPathComponent("nagy 2.bin"))
    #expect(try store.freeUploadName(project, named: "nagy.bin", user: owner, unlocks: []) == "nagy 3.bin")
    #expect(try store.freeUploadName(project, named: "uj kép.png", user: owner, unlocks: []) == "uj kép.png")
    #expect(throws: Abort.self) { try store.freeUploadName(project, named: "tabla.tntable", user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.freeUploadName(project, named: "x.bin", user: nil, unlocks: []) }
    let fake = try store.beginFolderUpload(project, named: "kep.png", user: owner, unlocks: [])
    try Data("nem kep".utf8).write(to: fake)
    #expect(throws: Abort.self) { try store.finishFolderUpload(project, temporary: fake, named: "kep.png", user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.beginFolderUpload(project, named: "x.bin", user: nil, unlocks: []) }
    // Dobozon átnevezett fájl régi neve (`mediaFiles[régi] = új`): ugyanúgy foglalt, mint a dobozos feltöltésnél.
    let settings = folder.appendingPathComponent(".settings.json")
    var policy = try JSONSerialization.jsonObject(with: Data(contentsOf: settings)) as! [String: Any]
    policy["mediaFiles"] = ["regi.bin": "nagy.bin"]
    try JSONSerialization.data(withJSONObject: policy).write(to: settings)
    #expect(throws: Abort.self) { try store.beginFolderUpload(project, named: "regi.bin", user: owner, unlocks: []) }
    // Indításkor a félbemaradt feltöltések ideiglenes fájljai törlődnek (almappában is); más rejtett fájl marad.
    let stale = try store.beginFolderUpload(project, named: "felbe.bin", user: owner, unlocks: [])
    try FileManager.default.createDirectory(at: folder.appendingPathComponent("al"), withIntermediateDirectories: true)
    try Data("x".utf8).write(to: folder.appendingPathComponent("al/.upload-regi"))
    #expect(store.removeStaleFolderUploads() == 3)
    #expect(!FileManager.default.fileExists(atPath: stale.path) && !FileManager.default.fileExists(atPath: folder.appendingPathComponent("al/.upload-regi").path))
    #expect(FileManager.default.fileExists(atPath: settings.path))
}

/// Állandó lapcím: a mappa címe a főlapra irányít; a mentés csak a lap kifejezett címére megy, így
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
        // A megszűnt címek (`?viewer=`, a lapnév az útvonalban, `/edit/`) nem irányítanak át (docs/url-plan.md).
        #expect(try await browser.sendRequest(.GET, "/proj/proj?viewer=live").status == .notFound)
        #expect(try await browser.sendRequest(.GET, "/edit/proj").status == .notFound)
        // A mappa címe kérdés nélkül a főlap szerkesztője; a lap kifejezett útvonala a lapé.
        let page = try await get(browser, "/proj/")
        #expect(page.body.string.contains("data-path=\"proj/proj\""))
        // JavaScript nélkül a szerkesztő a mappa oldaltérképére ugrik (`<noscript>` + meta refresh a fejben).
        #expect(page.body.string.contains(#"<noscript><meta http-equiv="refresh" content="0; url=/proj/?map"></noscript>"#))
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

@Test func newItemsGetCleanLowercaseNamesAndNumbers() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-names-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    // A fizikai név csak ASCII: kisbetű, ékezet nélkül, a szóköz `_`, más jel kimarad; a megadott név a cím marad.
    #expect(WorksheetPath.slug("  Új  Projekt / 2026: Terv!  ") == "uj_projekt_2026_terv")
    #expect(WorksheetPath.slug("Árvíztűrő Tükörfúrógép") == "arvizturo_tukorfurogep")
    #expect(WorksheetPath.slug("Kötő-jel és_alá") == "koto-jel_es_ala")
    #expect(WorksheetPath.slug("?! ...") == "")
    let project = try store.createNamed(.project, in: [], name: "Új Projekt", user: owner)
    #expect(project.parts == ["uj_projekt"] && project.url == "uj_projekt/uj_projekt")
    #expect(try store.load(project, user: owner).title == "Új Projekt")
    // A mappa megjelenített neve a beállításfájlban; a fejléc és az oldaltérkép ezt mutatja.
    #expect(store.folderTitles(["uj_projekt"]) == ["Új Projekt"])
    // Foglalt név (kis- és nagybetűtől függetlenül): sorszámot kap.
    #expect(try store.createNamed(.project, in: [], name: "új projekt", user: owner).parts == ["uj_projekt-2"])
    let sheet = try store.createNamed(.sheet, in: ["uj_projekt"], name: "Heti Terv", user: owner)
    let sheetTitle = try store.load(sheet, user: owner).title
    #expect(sheet.sheet == "heti_terv" && sheetTitle == "Heti Terv")
    #expect(try store.createNamed(.sheet, in: ["uj_projekt"], name: "HETI terv", user: owner).sheet == "heti_terv-2")
    // Lap és mappa nem viselhet azonos nevet: a mappa is sorszámot kap.
    let folder = try store.createNamed(.folder, in: ["uj_projekt"], name: "Heti terv", user: owner)
    #expect(folder.parts == ["uj_projekt", "heti_terv-3"] && folder.sheet == "heti_terv-3")
    #expect(store.folderTitles(["uj_projekt", "heti_terv-3"]) == ["Új Projekt", "Heti terv"])
    // Foglalt cím (pl. `admin`) is sorszámot kap; a `log` szabad név (a Log címe `?log`); használható betű nélkül hiba.
    #expect(try store.createNamed(.project, in: [], name: "Admin", user: owner).parts == ["admin-2"])
    #expect(try store.createNamed(.folder, in: ["uj_projekt"], name: "Log", user: owner).parts == ["uj_projekt", "log"])
    #expect(throws: Abort.self) { try store.createNamed(.sheet, in: ["uj_projekt"], name: "  !!  ", user: owner) }
    // Ellenőrzés a jóváhagyás előtt: létrehozásnál a sorszámos alak, átnevezésnél a foglalt név hiba.
    #expect(try store.checkName(.sheet, in: ["uj_projekt"], name: "Heti terv", current: nil, user: owner) == ("heti_terv-4", true, "Már van ilyen nevű; sorszámot kap: heti_terv-4"))
    #expect(try store.checkName(.sheet, in: ["uj_projekt"], name: "Heti terv", current: "heti_terv-2", user: owner).available == false)
    #expect(try store.checkName(.sheet, in: ["uj_projekt"], name: "HETI-terv 2", current: "heti_terv-2", user: owner).available)
    #expect(try store.checkName(.folder, in: ["uj_projekt"], name: "Új név", current: "heti_terv-3", user: owner) == ("uj_nev", true, nil))
    // Mappa átnevezése: a megjelenített és a fizikai név is változik; foglalt névre hiba.
    let moved = try store.renameSubfolder(try WorksheetPath(["uj_projekt"]), named: "heti_terv-3", to: "Új Név", user: owner, unlocks: [])
    #expect(moved.parts == ["uj_projekt", "uj_nev"] && store.folderTitles(moved.parts) == ["Új Projekt", "Új Név"])
    #expect(throws: Abort.self) { try store.renameSubfolder(try WorksheetPath(["uj_projekt"]), named: "uj_nev", to: "Heti terv", user: owner, unlocks: []) }
}

@Test func socialPreviewOnlyForPublicProjects() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-social-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let open = try WorksheetPath(["nyilt"]), closed = try WorksheetPath(["zart"])
    _ = try store.open(open, user: owner)
    _ = try store.open(closed, user: owner)
    _ = try store.manage(open, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
    #expect(store.publiclyReadable(open) && !store.publiclyReadable(closed))
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        // Főoldal: fix kép; a publikus projekt oldaltérképe: a fő munkalap képe; a zárté: nincs közösségi előnézet.
        let home = try await get(browser, "/", headers: ["Host": "think.test"])
        #expect(home.body.string.contains(#"<meta property="og:image" content="http://think.test/social.png">"#))
        let publicMap = try await get(browser, "/nyilt/?map", headers: ["Host": "think.test"])
        if SocialImage.available {
            #expect(publicMap.body.string.contains(#"<meta property="og:image" content="http://think.test/api/social/nyilt/nyilt?v="#))
            let image = try await get(browser, "/api/social/nyilt/nyilt")
            #expect(image.status == .ok && image.headers.contentType?.description == "image/png")
            // A szerkesztő oldala is (a megosztott laplink oda mutat): a lap címével és képével.
            let editor = try await get(browser, "/nyilt/", headers: ["Host": "think.test"]).body.string
            #expect(editor.contains(#"<meta property="og:image" content="http://think.test/api/social/nyilt/nyilt?v="#))
            #expect(editor.contains(#"<meta property="og:url" content="http://think.test/nyilt/">"#))
        }
        let closedMap = try await get(browser, "/zart/?map", headers: ["Host": "think.test", "Cookie": ""])
        #expect(!closedMap.body.string.contains("og:image"))
        #expect(!(try await get(browser, "/zart/", headers: ["Host": "think.test", "Cookie": ""]).body.string.contains("og:image")))
        // A zárt projekt képe a kérő fiókjától függetlenül nem adható ki (a közösségi oldalak belépés nélkül kérik).
        #expect(try await get(browser, "/api/social/zart/zart").status == .notFound)
    }
}

@Test func legacyNamesMigrateToASCIIWithLinksAndRedirects() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-migrate-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    // Régi, ékezetes / nagybetűs nevek: projekt, almappa (a főlapjával), egy második lap.
    let project = try WorksheetPath(["Régi Projekt".replacingOccurrences(of: " ", with: "")])   // "RégiProjekt"
    _ = try store.open(project, user: owner)
    let sub = try WorksheetPath(["RégiProjekt", "Dokumentáció"])
    _ = try store.open(sub, user: owner)
    _ = try store.open(WorksheetPath(folder: ["RégiProjekt"], sheet: "Második", main: false), user: owner, createOnly: true)
    var board = try store.load(project, user: owner)
    board.nodes = [
        Idea(id: "abs", text: "Abszolút", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "/RégiProjekt/Dokumentáció")),
        Idea(id: "rel", text: "Relatív", position: Point(x: 0, y: 100), link: NodeLink(kind: .sheet, target: "Második")),
    ]
    _ = try store.update(project, worksheet: board, user: owner)
    #expect(store.legacyNames() == ["RégiProjekt/", "RégiProjekt/Második", "RégiProjekt/RégiProjekt", "RégiProjekt/Dokumentáció/", "RégiProjekt/Dokumentáció/Dokumentáció"])

    let changes = try store.migrateNamesToASCII()
    #expect(changes.map(\.to) == ["RégiProjekt/dokumentacio", "RégiProjekt/masodik", "RégiProjekt/regiprojekt", "regiprojekt"]
            || changes.contains { $0.to == "regiprojekt" })
    #expect(store.legacyNames().isEmpty)
    let files = FileManager.default
    for path in ["regiprojekt/regiprojekt.thnode", "regiprojekt/masodik.thnode", "regiprojekt/dokumentacio/dokumentacio.thnode"] {
        #expect(files.fileExists(atPath: root.appendingPathComponent(path).path), "\(path)")
    }
    // A régi név a megjelenített név; a lapok címe marad.
    #expect(store.folderTitles(["regiprojekt", "dokumentacio"]) == ["RégiProjekt", "Dokumentáció"])
    let migrated = try store.load(try store.sheetPath(["regiprojekt"]), user: owner)
    #expect(migrated.title == "RégiProjekt")
    // A doboz-linkek az új címre mutatnak (abszolút és relatív is).
    #expect(migrated.nodes.first { $0.id == "abs" }?.link?.target == "/regiprojekt/dokumentacio")
    #expect(migrated.nodes.first { $0.id == "rel" }?.link?.target == "masodik")
    // Ismételhető: már nincs mit átnevezni.
    #expect(try store.migrateNamesToASCII().isEmpty)
    // A régi cím nem irányít át (a régi címfeloldások megszűntek: docs/url-plan.md); az új cím él.
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let old = try await get(browser, "/R%C3%A9giProjekt/Dokument%C3%A1ci%C3%B3/")
        #expect(old.status == .notFound)
        let new = try await get(browser, "/regiprojekt/dokumentacio/?map")
        #expect(new.status == .seeOther && new.headers.first(name: .location) == "/login?next=" + encodeQuery("/regiprojekt/dokumentacio/?map"))
    }
}

/// Oldaltérkép 3. lépés: a fájlkezelés és a feltöltés az oldaltérkép fájában (a mappák fájljai a lapok után),
/// szkript nélkül is (űrlapok, a szerver az oldaltérképre irányít vissza); a régi lapoldal a szerkesztőre irányít.
@Test func sitemapManagesFolderFiles() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sitemap-files-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    try Data("szöveg".utf8).write(to: root.appendingPathComponent("proj/jegyzet.txt"))
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: admin)
    let names = { try store.folderListing(project, user: admin, unlocks: []).files.map(\.name) }

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let page = try await get(browser, "/proj/?map", headers: ["Cookie": session.cookie])
        let html = page.body.string
        #expect(html.contains("upload-open") && html.contains("action=\"/api/upload-form/proj\"") && html.contains("action=\"/api/folder-form/proj\"") && html.contains("Kezelés · jegyzet.txt"))
        // A fájlok a vászon alatt, a lapok után (a mappa fájljai), a terület ráejtési célpont; külön Fájlok szekció nincs.
        #expect(html.contains("class=\"file-grid tree-files with-actions\"") && html.contains("id=\"sitemap-tree\" data-sitemap-tree data-drop-folder=\"proj\" data-upload=\"true\""))
        #expect(!html.contains("data-sitemap-files") && html.contains("files-all"))
        // Az áthelyezés célmappái egyszer az oldalon (`move-targets`), a fájl sorában üres választó és szkript nélküli link;
        // a link címén ennél a fájlnál a teljes lista.
        #expect(html.components(separatedBy: "<template id=\"move-targets\">").count == 2)
        #expect(html.contains("data-move-targets data-exclude=\"proj\"") && html.contains("move=proj%2Fjegyzet%2Etxt"))
        let picked = try await get(browser, "/proj/?map&move=proj%2Fjegyzet.txt", headers: ["Cookie": session.cookie]).body.string
        #expect(picked.contains("aria-label=\"Célmappa · jegyzet.txt\"><option value=\"proj/al\""))
        let csrf = try attribute("data-csrf=\"", in: html)
        struct Action: Content { let action: String; let name: String; let value: String?; let page: String; let csrf: String }
        func act(_ action: String, _ name: String, _ value: String? = nil) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/api/folder-form/proj", headers: ["Cookie": session.cookie]) { request in
                try request.content.encode(Action(action: action, name: name, value: value, page: "proj", csrf: csrf), as: .urlEncodedForm)
            }
        }
        // Átnevezés, publikus jog, lomtár – mindegyik után vissza az oldaltérkép Fájlok szekciójához.
        let renamed = try await act("rename-file", "jegyzet.txt", "uj.txt")
        #expect(renamed.status == .seeOther && renamed.headers.first(name: .location) == "/proj/?map#sitemap-tree")
        #expect(try names() == ["uj.txt"])
        _ = try await act("public-file", "uj.txt", "true")
        #expect(try store.folderListing(project, user: admin, unlocks: []).files.first?.publicAccess == true)
        // Hibás név: a szekció hibával tér vissza, a fájl változatlan.
        let invalid = try await act("rename-file", "uj.txt", "../x")
        #expect(invalid.headers.first(name: .location) == "/proj/?map&err=file-invalid#sitemap-tree")
        #expect(try names() == ["uj.txt"])
        // A hiba oka az oldalon: rögzített szöveg a kód szerint; ismeretlen kódnál az általános üzenet (a címbe írt szöveg
        // nem kerül az oldalra).
        let reason = try await get(browser, "/proj/?map&err=file-invalid", headers: ["Cookie": session.cookie]).body.string
        #expect(reason.contains("a név nem használható"))
        let changed = try await act("rename-file", "uj.txt", "uj.pdf")
        #expect(changed.headers.first(name: .location) == "/proj/?map&err=file-extension#sitemap-tree")
        let missing = try await act("trash-file", "nincs-ilyen.txt")
        #expect(missing.headers.first(name: .location) == "/proj/?map&err=file-missing#sitemap-tree")
        let forged = try await get(browser, "/proj/?map&err=file-%3Cb%3Ehamis%3C/b%3E", headers: ["Cookie": session.cookie]).body.string
        #expect(forged.contains("A fájlművelet nem sikerült (pl.") && !forged.contains("hamis"))
        _ = try await act("trash-file", "uj.txt")
        #expect(try names().isEmpty)

        // Feltöltés űrlappal (multipart, szkript nélkül).
        struct Upload: Content { let files: [File]; let page: String; let csrf: String }
        let uploaded = try await browser.sendRequest(.POST, "/api/upload-form/proj", headers: ["Cookie": session.cookie]) { request in
            try request.content.encode(Upload(files: [File(data: "első", filename: "a.txt"), File(data: "második", filename: "b.txt")], page: "proj", csrf: csrf), as: .formData)
        }
        #expect(uploaded.status == .seeOther && uploaded.headers.first(name: .location) == "/proj/?map#sitemap-tree")
        #expect(try names() == ["a.txt", "b.txt"])
        // Foglalt név feltöltésnél: az ok a címben.
        let taken = try await browser.sendRequest(.POST, "/api/upload-form/proj", headers: ["Cookie": session.cookie]) { request in
            try request.content.encode(Upload(files: [File(data: "újra", filename: "a.txt")], page: "proj", csrf: csrf), as: .formData)
        }
        #expect(taken.headers.first(name: .location) == "/proj/?map&err=file-taken#sitemap-tree")
    }
}

/// Szkript nélküli űrlapok (2026-12-01): Új projekt / munkalap (`/api/create-form`), a lap műveletei (`/api/sheet-form`:
/// átnevezés, főlap, lomtárba) és a projekt letöltése (`/api/package/export-form`, a válasz maga a ZIP).
@Test func noScriptFormsCreateManageAndExport() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-noscript-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: "proj")
        // Az élő-e figyelés (`HEAD /`) a főoldal elkészítése nélkül válaszol.
        let head = try await browser.sendRequest(.HEAD, "/")
        #expect(head.status == .ok && head.body.readableBytes == 0)
        let home = try await get(browser, "/", headers: ["Cookie": session.cookie]).body.string
        #expect(home.contains("action=\"/api/create-form\"") && home.contains("import-package\" hidden"))
        let csrf = try attribute("data-csrf=\"", in: try await get(browser, "/proj/?map", headers: ["Cookie": session.cookie]).body.string)
        struct Create: Content { let kind: String; let name: String; let back: String; let csrf: String }
        func post<T: Content>(_ url: String, _ form: T) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, url, headers: ["Cookie": session.cookie]) { try $0.content.encode(form, as: .urlEncodedForm) }
        }
        // Új projekt és új munkalap: utána a szerkesztő; üres névnél vissza hibával.
        let project = try await post("/api/create-form", Create(kind: "project", name: "Űrlapos projekt", back: "/", csrf: csrf))
        #expect(project.headers.first(name: .location) == "/urlapos_projekt/")
        let sheet = try await post("/api/create-form/proj", Create(kind: "sheet", name: "Második lap", back: "/proj/?map", csrf: csrf))
        #expect(sheet.headers.first(name: .location) == "/proj/?page=masodik_lap")
        let empty = try await post("/api/create-form/proj", Create(kind: "sheet", name: "!!!", back: "/proj/?map", csrf: csrf))
        #expect(empty.headers.first(name: .location) == "/proj/?map&err=new")
        // A lap tulajdonságai (űrlapok) a megtekintővel együtt lekerültek az oldaltérképről (2026-12-03); az API marad.

        // A lap műveletei: átnevezés, főlap, lomtárba – mindegyik után vissza az oldaltérképre.
        struct SheetAction: Content { let action: String; let value: String?; let page: String; let csrf: String }
        let renamed = try await post("/api/sheet-form/proj/masodik_lap", SheetAction(action: "rename", value: "Harmadik", page: "proj", csrf: csrf))
        #expect(renamed.headers.first(name: .location) == "/proj/?map&page=harmadik")
        _ = try await post("/api/sheet-form/proj/harmadik", SheetAction(action: "main", value: nil, page: "proj", csrf: csrf))
        #expect(try store.sheetPath(["proj"]).sheet == "harmadik")
        let deleted = try await post("/api/sheet-form/proj/harmadik", SheetAction(action: "delete", value: nil, page: "proj", csrf: csrf))
        #expect(deleted.headers.first(name: .location) == "/proj/?map")
        #expect(try store.sheetPath(["proj"]).sheet == "proj")

        // Rejtés és zárolás: a rejtett lap a kezelőnek továbbra is látszik (jelölve), így vissza tudja kapcsolni.
        _ = try await post("/api/create-form/proj", Create(kind: "sheet", name: "Negyedik", back: "/proj/?map", csrf: csrf))
        _ = try await post("/api/sheet-form/proj/negyedik", SheetAction(action: "hide", value: nil, page: "proj", csrf: csrf))
        let hidden = try await get(browser, "/proj/?map", headers: ["Cookie": session.cookie]).body.string
        #expect(hidden.contains("· rejtett") && hidden.contains("data-path=\"proj/negyedik\""))
        #expect(!(try await get(browser, "/proj/?map").body.string.contains("data-path=\"proj/negyedik\"")))
        _ = try await post("/api/sheet-form/proj/negyedik", SheetAction(action: "freeze", value: nil, page: "proj", csrf: csrf))
        let frozen = try await get(browser, "/proj/?map", headers: ["Cookie": session.cookie]).body.string
        #expect(frozen.contains(#"data-path="proj/negyedik" data-title="Negyedik"  data-pinned="false" data-hidden="true" data-frozen="true""#))

        // Almappa: átnevezés és lomtárba a szülőmappa űrlapjával.
        _ = try await post("/api/create-form/proj", Create(kind: "folder", name: "Al", back: "/proj/?map", csrf: csrf))
        #expect(try await get(browser, "/proj/?map", headers: ["Cookie": session.cookie]).body.string.contains("A mappa műveletei · Al"))
        struct FolderAction: Content { let action: String; let name: String; let value: String?; let page: String; let csrf: String }
        _ = try await post("/api/folder-form/proj", FolderAction(action: "rename-folder", name: "al", value: "Új al", page: "proj", csrf: csrf))
        #expect(store.locate(["proj", "uj_al"]) != nil && store.locate(["proj", "al"]) == nil)
        // Áthelyezés a projekt egy másik mappájába (a célmappa választóval).
        _ = try await post("/api/create-form/proj", Create(kind: "folder", name: "Cél", back: "/proj/?map", csrf: csrf))
        #expect(try await get(browser, "/proj/?map", headers: ["Cookie": session.cookie]).body.string.contains("value=\"move-folder\""))
        let moved = try await post("/api/folder-form/proj", FolderAction(action: "move-folder", name: "uj_al", value: "proj/cel", page: "proj", csrf: csrf))
        #expect(moved.headers.first(name: .location)?.contains("err=") == false)
        #expect(store.locate(["proj", "cel", "uj_al"]) != nil && store.locate(["proj", "uj_al"]) == nil)
        let inside = try await post("/api/folder-form/proj", FolderAction(action: "move-folder", name: "cel", value: "proj/cel/uj_al", page: "proj", csrf: csrf))
        #expect(inside.headers.first(name: .location)?.contains("err=file-inside") == true)
        _ = try await post("/api/folder-form/proj/cel", FolderAction(action: "trash-folder", name: "uj_al", value: nil, page: "proj", csrf: csrf))
        #expect(store.locate(["proj", "cel", "uj_al"]) == nil)

        // Letöltés: a válasz a ZIP; rövid csomagjelszónál vissza a beállításokhoz.
        struct Export: Content { let scope: String; let external: String; let password: String; let again: String; let csrf: String }
        let zip = try await post("/api/package/export-form/proj", Export(scope: "tree", external: "keep", password: "", again: "", csrf: csrf))
        #expect(zip.status == .ok && zip.headers.contentType == .zip && Array(zip.body.readableBytesView.prefix(2)) == [0x50, 0x4b])
        let short = try await post("/api/package/export-form/proj", Export(scope: "tree", external: "keep", password: "rovid", again: "rovid", csrf: csrf))
        #expect(short.headers.first(name: .location)?.contains("err=pack") == true)
    }
}

/// A főoldal lapszáma beolvasás nélkül (`childSheetCount`) ugyanannyi, mint a lapok listája (rejtett lap, almappák,
/// vendég és kezelő szemével).
@Test func childSheetCountMatchesTheRecursiveList() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-count-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    for name in ["egy", "ketto"] { _ = try store.open(WorksheetPath(folder: ["proj"], sheet: name, main: false), user: admin, createOnly: true) }
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: admin)
    _ = try store.open(WorksheetPath(folder: ["proj", "al"], sheet: "harom", main: false), user: admin, createOnly: true)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    _ = try store.manage(try store.sheetPath(["proj", "ketto"]), operation: DocumentAction(scope: "sheet", action: "hide", value: nil), user: admin, unlocks: [])
    for user in [admin, nil] as [User?] {
        let listed = try store.list(user: user, childrenOf: project, recursive: true, unlocks: []).count
        #expect(try store.childSheetCount(project, user: user) == listed)
    }
    #expect(try store.childSheetCount(project, user: admin) == 3)
}

/// A mappák idejét a múltba állítja (a listázási gyorsítótár csak a `settle`-nél régebbi mappát tárolja).
private func backdateFolders(_ root: URL) throws {
    let past = Date().addingTimeInterval(-30)
    var folders = [root]
    if let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) {
        for case let url as URL in walker where (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { folders.append(url) }
    }
    for folder in folders { try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: folder.path) }
}

/// A mappalisták gyorsítótára (DirectoryListings): régi idejű mappánál tárol, a mappa változásakor újra listáz, a
/// frissen (a `settle`-en belül) változott mappát nem tárolja (Linuxon a fájlidő durva szemcséjű).
@Test func directoryListingsFollowFolderTime() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-listing-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try backdateFolders(folder)
    let listings = DirectoryListings<[String]>()
    var made = 0
    func list() -> [String] { listings.value(folder.path) { made += 1; return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() } }
    #expect(list() == [] && made == 1)
    #expect(list() == [] && made == 1)
    try Data("x".utf8).write(to: folder.appendingPathComponent("uj.txt"))
    #expect(list() == ["uj.txt"] && made == 2)
    // Frissen változott mappa: nem tárolódik (a következő hívás is listáz).
    #expect(list() == ["uj.txt"] && made == 3)
    try backdateFolders(folder)
    #expect(list() == ["uj.txt"] && made == 4)
    #expect(list() == ["uj.txt"] && made == 4)
    // Nanoszekundumos időnél (APFS, ext4, xfs) a várakozás 50 ms: utána a frissen változott mappa is tárolódik.
    try Data("y".utf8).write(to: folder.appendingPathComponent("masik.txt"))
    let time = try #require(ProjectMemo.time(folder.path))
    #expect(DirectoryListings<[String]>.settle(time) == 0.05)
    #expect(DirectoryListings<[String]>.settle(Date(timeIntervalSince1970: 1_700_000_000)) == 1)
    Thread.sleep(forTimeInterval: 0.08)
    #expect(list() == ["masik.txt", "uj.txt"] && made == 5)
    #expect(list() == ["masik.txt", "uj.txt"] && made == 5)
}

/// A tartósan megjegyzett mappalisták mellett a lap feloldása és a lapszámok a tárolón át és kívülről létrehozott,
/// illetve törölt lapot és mappát is azonnal követik.
@Test func listingCacheKeepsPathsAndCountsCurrent() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-listcache-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    _ = try store.open(WorksheetPath(folder: ["proj"], sheet: "egy", main: false), user: admin, createOnly: true)
    try backdateFolders(root)
    #expect(try store.sheetPath(["proj", "egy"]).sheet == "egy")
    #expect(try store.childSheetCount(project, user: admin) == 1)
    #expect(try store.childSheetCount(project, user: admin) == 1)
    // A tárolón át létrehozott lap.
    _ = try store.open(WorksheetPath(folder: ["proj"], sheet: "ketto", main: false), user: admin, createOnly: true)
    #expect(try store.sheetPath(["proj", "ketto"]).sheet == "ketto")
    #expect(try store.childSheetCount(project, user: admin) == 2)
    // Kívülről másolt lap és almappa (a mappák ideje előtte a múltban: a gyorsítótár tárolt állapotból indul).
    try backdateFolders(root)
    #expect(try store.childSheetCount(project, user: admin) == 2)
    let directory = root.appendingPathComponent("proj")
    let source = directory.appendingPathComponent("egy.thnode")
    try FileManager.default.copyItem(at: source, to: directory.appendingPathComponent("harom.thnode"))
    #expect(try store.sheetPath(["proj", "harom"]).sheet == "harom")
    #expect(try store.childSheetCount(project, user: admin) == 3)
    try backdateFolders(root)
    #expect(try store.childSheetCount(project, user: admin) == 3)
    try FileManager.default.createDirectory(at: directory.appendingPathComponent("al"), withIntermediateDirectories: false)
    try FileManager.default.copyItem(at: source, to: directory.appendingPathComponent("al/negy.thnode"))
    #expect(try store.childSheetCount(project, user: admin) == 4)
    try backdateFolders(root)
    #expect(try store.childSheetCount(project, user: admin) == 4)
    // Kívülről törölt lap: a feloldás már nem találja.
    try FileManager.default.removeItem(at: directory.appendingPathComponent("harom.thnode"))
    #expect(try store.sheetPath(["proj", "harom"]).sheet != "harom")
    #expect(try store.childSheetCount(project, user: admin) == 3)
}

/// Egyidejű munkák kulcs szerint (InFlight): ugyanarra a kulcsra a második megvárja az elsőt, más kulcs nem vár.
@Test func inFlightRunsOneAtATimePerKey() async throws {
    let flight = InFlight()
    #expect(flight.begin("a"))
    let waiter = Task.detached { flight.begin("a") }
    try await Task.sleep(nanoseconds: 150_000_000)
    #expect(flight.begin("b"))
    flight.finish("a")
    #expect(await waiter.value == false)
    #expect(flight.begin("a"))
    flight.finish("a")
    flight.finish("b")
}

/// Egyidejű előnézet-kérések ugyanarra a lapra: mind ugyanazt a képet kapja (egy rajzol, a többi a tárolt képet).
@Test func concurrentPreviewsAgree() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-previews-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    final class Collected: @unchecked Sendable { let lock = NSLock(); var images: [String] = [] }
    let collected = Collected()
    DispatchQueue.concurrentPerform(iterations: 6) { _ in
        let svg = (try? store.preview(project, user: admin)) ?? ""
        collected.lock.lock(); collected.images.append(svg); collected.lock.unlock()
    }
    let drawn = collected.images
    #expect(drawn.count == 6 && Set(drawn).count == 1 && drawn[0].contains("<svg"))
}

/// Az előnézet záron kívüli rajzolása alatt a lap megváltozik: a kiírt (régi) előnézet nem számít frissnek, a következő
/// kérés az új lapot rajzolja.
@Test func previewChangedWhileDrawing() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-previews-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    var sheet = try store.open(project, user: admin)
    sheet.nodes = [Idea(id: "a", text: "Elso", position: Point(x: 0, y: 0))]
    sheet = try store.update(project, worksheet: sheet, user: admin)
    var edited = sheet
    edited.nodes[0].text = "Masodik"
    let changed = edited
    final class Once: @unchecked Sendable { var done = false }
    let once = Once()
    store.previewDrawn.withLock { $0 = {
        guard !once.done else { return }
        once.done = true
        Thread.sleep(forTimeInterval: 0.02)
        do { _ = try store.update(project, worksheet: changed, user: admin) } catch { Issue.record(error) }
    } }
    defer { store.previewDrawn.withLock { $0 = nil } }
    let stale = try store.preview(project, user: admin)
    #expect(stale.contains("Elso") && !stale.contains("Masodik"))
    let fresh = try store.preview(project, user: admin)
    #expect(fresh.contains("Masodik") && !fresh.contains("Elso"))
    #expect(try store.preview(project, user: admin) == fresh)
}

/// A kérések közötti gyorsítótár (ProjectMemo) a tárolón át menő változást a következő hívásban mutatja: új lap,
/// almappa, elrejtett lap (beállítás), mentés (utolsó szerkesztés), fájldoboz (nincs lapon).
@Test func projectMemoFollowsChanges() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-memo-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    #expect(try store.childSheetCount(project, user: admin) == 0)
    _ = try store.open(WorksheetPath(folder: ["proj"], sheet: "egy", main: false), user: admin, createOnly: true)
    #expect(try store.childSheetCount(project, user: admin) == 1)
    #expect(try store.childSheetCount(project, user: nil) == 1)
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: admin)
    _ = try store.open(WorksheetPath(folder: ["proj", "al"], sheet: "ketto", main: false), user: admin, createOnly: true)
    #expect(try store.childSheetCount(project, user: admin) == 3)
    _ = try store.manage(try store.sheetPath(["proj", "egy"]), operation: DocumentAction(scope: "sheet", action: "hide", value: nil), user: admin, unlocks: [])
    #expect(try store.childSheetCount(project, user: nil) == 2)
    // Almappában elrejtett lap: a mappánként megjegyzett szám is követi.
    _ = try store.manage(try store.sheetPath(["proj", "al", "ketto"]), operation: DocumentAction(scope: "sheet", action: "hide", value: nil), user: admin, unlocks: [])
    #expect(try store.childSheetCount(project, user: nil) == 1)
    // Mentés: az utolsó szerkesztés ideje és a lapon használt fájlok.
    let before = try #require(store.lastEdited(project: "proj"))
    #expect(!store.linkedFiles(project: "proj").contains("proj/al/jegyzet.txt"))
    Thread.sleep(forTimeInterval: 0.02)
    try Data("szöveg".utf8).write(to: root.appendingPathComponent("proj/al/jegyzet.txt"))
    let path = try store.sheetPath(["proj", "al", "ketto"])
    var sheet = try store.open(path, user: admin)
    sheet.nodes.append(try JSONDecoder().decode(Idea.self, from: Data(#"{"id":"f1","type":"document","file":{"asset":"jegyzet.txt","filename":"jegyzet.txt"},"pos":{"x":0,"y":0},"w":200,"h":100,"text":""}"#.utf8)))
    _ = try store.update(path, worksheet: sheet, user: admin)
    #expect(try #require(store.lastEdited(project: "proj")) > before)
    #expect(store.linkedFiles(project: "proj").contains("proj/al/jegyzet.txt"))
    // A fájlra mutató webcím más projektből (abszolút link): a fájl sem „nincs lapon”.
    try Data("másik".utf8).write(to: root.appendingPathComponent("proj/al/masodik.txt"))
    #expect(!store.linkedFiles(project: "proj").contains("proj/al/masodik.txt"))
    let other = try WorksheetPath(["masik"])
    var foreign = try store.open(other, user: admin)
    foreign.nodes.append(Idea(id: "l1", text: "Fájl", position: Point(x: 0, y: 0), link: NodeLink(kind: .url, target: "https://tn.example/proj/al/masodik.txt")))
    _ = try store.update(other, worksheet: foreign, user: admin)
    #expect(store.linkedFiles(project: "proj").contains("proj/al/masodik.txt"))
}

// A „nincs lapon” jelölés (`linkedFiles`) nagy projekten: 20 almappa × 20 lap, laponként 3 fájldoboz. Az eredmény a fájl
// mappája és neve; az ismételt hívás ideje kiírva (PERF.md: 2026-12-06, debug build 337 → 158 ms).
@Test func linkedFilesLargeProject() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-linked-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(UUID().uuidString, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["nagy"]), user: admin)
    for folder in 0..<20 {
        let directory = root.appendingPathComponent("nagy/al\(folder)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for sheet in 0..<20 {
            let nodes = (0..<3).map { index in
                #"{"id":"f\#(index)","type":"document","file":{"asset":"fajl\#((sheet + index) % 10).txt","filename":"fajl.txt"},"pos":{"x":\#(index * 300),"y":0},"w":260,"h":120,"text":""}"#
            }
            let json = #"{"schemaVersion":3,"revision":1,"title":"Lap \#(sheet)","edges":[],"nodes":[\#(nodes.joined(separator: ","))]}"#
            try Data(json.utf8).write(to: directory.appendingPathComponent("lap\(sheet).thnode"))
        }
    }
    let first = Date()
    let linked = store.linkedFiles(project: "nagy")
    let cold = Date().timeIntervalSince(first)
    #expect(linked.count == 200)
    #expect(linked.contains("nagy/al3/fajl7.txt"))
    var warm = Double.infinity
    for _ in 0..<5 {
        let start = Date()
        #expect(store.linkedFiles(project: "nagy") == linked)
        warm = min(warm, Date().timeIntervalSince(start))
    }
    print("linkedFiles: első \(Int(cold * 1000)) ms, ismételt \(Int(warm * 1000)) ms")
}
