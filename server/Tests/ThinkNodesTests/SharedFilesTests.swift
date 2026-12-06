import Foundation
import Testing
import Vapor
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

/// Publikus fájl: belső projektben is bárki letöltheti; a többi fájlhoz jogosultság kell.
@Test func publicFilesAreReadableWithoutLogin() throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-shared-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "owner", role: .admin, passwordHash: try Bcrypt.hash("x", cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["belso"])
    _ = try store.open(project, user: owner)
    _ = try store.storeAttachment(Data("nyilvános".utf8), named: "kozos.txt", at: project, user: owner, unlocks: [])
    _ = try store.storeAttachment(Data("titkos".utf8), named: "titkos.txt", at: project, user: owner, unlocks: [])

    #expect(throws: Abort.self) { try store.contents(project, user: nil, unlocks: [], named: "kozos.txt") }
    try store.setFilePublic("kozos.txt", publicAccess: true, in: project, user: owner, unlocks: [])
    #expect(try store.contents(project, user: nil, unlocks: [], named: "kozos.txt").count == 1)
    #expect(throws: Abort.self) { try store.contents(project, user: nil, unlocks: [], named: "titkos.txt") }
    #expect(try store.browse(project, user: owner, unlocks: []).entries.first { $0.name == "kozos.txt" }?.publicAccess == true)
    #expect(throws: Abort.self) { try store.setFilePublic("kozos.txt", publicAccess: false, in: project, user: nil, unlocks: []) }
    try store.setFilePublic("kozos.txt", publicAccess: false, in: project, user: owner, unlocks: [])
    #expect(throws: Abort.self) { try store.contents(project, user: nil, unlocks: [], named: "kozos.txt") }
}

/// Lomtár: lista az eredeti hellyel, visszaállítás, ürítés; jogosultság nélkül nem érhető el.
@Test func projectTrashRestoresAndEmpties() throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-trash-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "owner", role: .admin, passwordHash: try Bcrypt.hash("x", cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["lomtar"])
    _ = try store.open(project, user: owner)
    let trash = root.appendingPathComponent("lomtar/.trash")
    try directory.createDirectory(at: trash.appendingPathComponent("regi.web"), withIntermediateDirectories: true)
    try Data("x".utf8).write(to: trash.appendingPathComponent("kep.png"))

    #expect(throws: Abort.self) { try store.trashContents("lomtar", user: nil, unlocks: []) }
    let entries = try store.trashContents("lomtar", user: owner, unlocks: [])
    #expect(Set(entries.map(\.path)) == ["kep.png", "regi.web"])
    try store.restoreTrash("lomtar", path: "kep.png", user: owner, unlocks: [])
    #expect(directory.fileExists(atPath: root.appendingPathComponent("lomtar/kep.png").path))
    #expect(throws: Abort.self) { try store.restoreTrash("lomtar", path: "../../kivul", user: owner, unlocks: []) }
    try store.emptyTrash("lomtar", user: owner, unlocks: [])
    #expect(try store.trashContents("lomtar", user: owner, unlocks: []).isEmpty)
}

/// Törölt projekt: a gyökér lomtárába kerül, onnan visszaállítható (ha a név szabad) vagy véglegesen törölhető.
@Test func deletedProjectsRestoreAndPurge() throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-deleted-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "owner", role: .admin, passwordHash: try Bcrypt.hash("x", cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    for name in ["egyik", "masik"] {
        let project = try WorksheetPath([name])
        let sheet = try store.open(project, user: owner)
        try store.archive(project, expected: sheet.revision)
    }
    #expect(store.deletedProjects().map(\.name) == ["egyik", "masik"])
    #expect(!directory.fileExists(atPath: root.appendingPathComponent("egyik").path))

    let first = try #require(store.deletedProjects().first)
    #expect(throws: Abort.self) { try store.restoreProject("../" + first.id) }
    #expect(throws: Abort.self) { try store.restoreProject("nincs-ilyen") }
    // Foglalt név: a visszaállítás nem írja felül az azonos nevű új projektet; új néven viszont visszaállítható.
    _ = try store.open(try WorksheetPath(["egyik"]), user: owner)
    #expect(throws: Abort.self) { try store.restoreProject(first.id) }
    #expect(throws: Abort.self) { try store.restoreProject(first.id, as: "Egyik") }
    let renamed = try store.restoreProject(first.id, as: "Régi egyik")
    #expect(renamed.url == "regi_egyik" && store.folderTitles(["regi_egyik"]).first == "Régi egyik")
    #expect(try store.restoreProject(try #require(store.deletedProjects().first).id).url == "masik")
    #expect(directory.fileExists(atPath: root.appendingPathComponent("masik/masik.thnode").path))
    #expect(try store.open(try WorksheetPath(["masik"]), user: owner).revision >= 1)

    #expect(store.deletedProjects().isEmpty)
}

/// Adminoldal: a törölt projekt megjelenik a „Törölt projektek” panelen; visszaállítás és (megerősítéssel) végleges törlés.
@Test func adminPageManagesDeletedProjects() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-admintrash-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    for name in ["marad", "torolt"] { _ = try store.open(try WorksheetPath([name]), user: admin) }
    try store.archive(try WorksheetPath(["torolt"]), expected: 1)
    let id = try #require(store.deletedProjects().first?.id)
    struct Form: Content { var id: String?; var action: String; var confirm: String?; var csrf: String; var name: String? = nil }

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: "marad")
        func post(_ form: Form) async throws -> HTTPStatus {
            try await browser.sendRequest(.POST, "/admin/trash", headers: ["Cookie": session.cookie]) { request in
                try request.content.encode(form, as: .urlEncodedForm)
            }.status
        }
        let page = try await get(browser, "/admin", headers: ["Cookie": session.cookie]).body.string
        #expect(page.contains("Törölt projektek <small class=\"muted\">1</small>") && page.contains("<strong>torolt</strong>"))
        // Megerősítés nélkül nincs végleges törlés; hibás CSRF-fel semmi.
        #expect(try await post(Form(id: id, action: "purge", confirm: nil, csrf: session.csrf)) == .badRequest)
        #expect(try await post(Form(id: id, action: "restore", confirm: nil, csrf: "hibas")) != .seeOther)
        #expect(store.deletedProjects().count == 1)
        // Foglalt névre: nem hibaoldal, hanem vissza az adminoldalra, a projekt sorában az okkal és a beírt névvel.
        let taken = try await browser.sendRequest(.POST, "/admin/trash", headers: ["Cookie": session.cookie]) { request in
            try request.content.encode(Form(id: id, action: "restore", confirm: nil, csrf: session.csrf, name: "marad"), as: .urlEncodedForm)
        }
        let back = try #require(taken.headers.first(name: .location))
        #expect(taken.status == .seeOther && back.hasPrefix("/admin?restore=") && back.contains("err=taken") && back.hasSuffix("#deleted-projects"))
        let failed = try await get(browser, String(back.prefix { $0 != "#" }), headers: ["Cookie": session.cookie]).body.string
        #expect(failed.contains("ez a név foglalt") && failed.contains("value=\"marad\" autofocus"))
        #expect(store.deletedProjects().count == 1)
        #expect(try await post(Form(id: id, action: "restore", confirm: nil, csrf: session.csrf)) == .seeOther)
        let restored = try WorksheetPath(["torolt"])
        #expect(store.deletedProjects().isEmpty && store.pageExists(restored))
        let after = try await get(browser, "/admin", headers: ["Cookie": session.cookie]).body.string
        #expect(!after.contains("Törölt projektek"))

        try store.archive(restored, expected: try store.load(restored, user: admin).revision)
        let again = try #require(store.deletedProjects().first?.id)
        #expect(try await post(Form(id: again, action: "purge", confirm: "on", csrf: session.csrf)) == .seeOther)
        #expect(store.deletedProjects().isEmpty && !store.pageExists(restored))
    }
}

/// A `common` első szegmens foglalt: a közös könyvtár címe (`/common/...`), projekt nem kaphatja meg.
@Test func commonIsNotAProjectName() {
    #expect(throws: RenderError.self) { try WorksheetPath(["common"]) }
    #expect(throws: RenderError.self) { try WorksheetPath(["Common", "lap"]) }
    #expect((try? WorksheetPath(["commons"])) != nil)
    #expect((try? WorksheetPath(["projekt", "common"])) != nil)
    #expect(CanvasFile.validSource("@common/ikonok"))
}

/// Közös könyvtár (Public/common): a szövegfájl tartalma a megtekintőnek is megvan; a könyvtáron kívülre nem lát.
@Test func commonLibraryTextIsReadForTheViewer() throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-common-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let assets = root.appendingPathComponent("Public")
    try directory.createDirectory(at: assets.appendingPathComponent("common/leirasok"), withIntermediateDirectories: true)
    try Data("# Közös leírás".utf8).write(to: assets.appendingPathComponent("common/leirasok/leiras.md"))
    try Data("titok".utf8).write(to: assets.appendingPathComponent("kulso.md"))
    let store = try WorksheetStore(root: root.appendingPathComponent("projects"))
    try store.setUser(name: "owner", role: .admin, passwordHash: try Bcrypt.hash("x", cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["lap"])
    var sheet = try store.open(project, user: owner)
    sheet.nodes = [Idea(id: "kozos", type: "text", file: CanvasFile(asset: "leiras.md", source: "@common/leirasok", filename: "leiras.md"),
                        position: Point(x: 0, y: 0), width: 340, height: 240)]
    sheet = try store.update(project, worksheet: sheet, user: owner)
    #expect(try store.fileTexts(project, sheet: sheet, user: owner, unlocks: [], commonDirectory: assets.path) == ["@common/leirasok\u{0}leiras.md": "# Közös leírás"])
    #expect(try store.fileTexts(project, sheet: sheet, user: owner, unlocks: []).isEmpty)
    #expect(CommonLibrary.file(CanvasFile(asset: "../kulso.md", source: "@common"), publicDirectory: assets.path) == nil)
    #expect(CommonLibrary.file(CanvasFile(asset: "kulso.md", source: "@common/.."), publicDirectory: assets.path) == nil)
}

/// Mentett állapotok: sorszámozott mentés, visszaállítás; a lomtár ürítése megtartja a mentésben hivatkozott fájlt.
@Test func versionsRestoreAndProtectTrashedFiles() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("thinknodes-versions-\(UUID())")
    defer { try? fm.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["verzio"])
    _ = try store.open(project, user: owner)
    let kept = try store.storeAttachment(Data("marad".utf8), named: "marad.txt", at: project, user: owner, unlocks: [])
    let gone = try store.storeAttachment(Data("torlodik".utf8), named: "torlodik.txt", at: project, user: owner, unlocks: [])
    var sheet = try store.load(project, user: owner)
    sheet.nodes = [Idea(id: "a", type: "text", file: CanvasFile(asset: kept, filename: "marad.txt"), position: Point(x: 0, y: 0))]
    sheet = try store.update(project, worksheet: sheet, user: owner)
    #expect(try store.versions(project, user: owner, unlocks: []).changed)
    #expect(try store.saveVersion(project, user: owner, unlocks: []).number == 1)
    #expect(try !store.versions(project, user: owner, unlocks: []).changed)

    // Mindkét fájl lomtárba kerül (kifejezett lomtárba tétel); a másodikra egyik mentés
    // sem hivatkozik.
    try store.trashTarget(of: "a", in: project, user: owner, unlocks: [])
    sheet.nodes = [Idea(id: "b", type: "text", file: CanvasFile(asset: gone, filename: "torlodik.txt"), position: Point(x: 0, y: 0))]
    sheet = try store.update(project, worksheet: sheet, user: owner)
    try store.trashTarget(of: "b", in: project, user: owner, unlocks: [])
    sheet.nodes = []
    sheet = try store.update(project, worksheet: sheet, user: owner)
    #expect(try store.saveVersion(project, user: owner, unlocks: []).number == 2)
    #expect(try store.versions(project, user: owner, unlocks: []).versions.map(\.number) == [2, 1])
    #expect(!fm.fileExists(atPath: root.appendingPathComponent("verzio/marad.txt").path))

    try store.emptyTrash("verzio", user: owner, unlocks: [])
    #expect(try store.trashContents("verzio", user: owner, unlocks: []).map(\.path) == ["marad.txt"])

    var restored = try store.version(project, number: 1, user: owner, unlocks: [])
    restored.revision = sheet.revision
    _ = try store.update(project, worksheet: restored, user: owner, restoring: true)
    #expect(fm.fileExists(atPath: root.appendingPathComponent("verzio/marad.txt").path))
    #expect(try store.load(project, user: owner).nodes.map(\.id) == ["a"])
}

/// Átnevezés után az elem az új címén érhető el, a régi cím nem irányít át (a régi címfeloldások és az átnevezési napló
/// megszűntek: docs/url-plan.md); a régi néven új elem hozható létre. A lomtárból visszaállított lap újra főlap, és
/// megkapja a beállításait.
@Test func renamedItemsGetNewAddressesAndTrashKeepsMainSheet() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-renames-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = UUID().uuidString
    try store.setUser(name: "owner", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    let sheet = try WorksheetPath(folder: ["proj"], sheet: "regi", main: false)
    _ = try store.open(sheet, user: owner)
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: owner)
    func rename(_ path: WorksheetPath, _ name: String, scope: String = "sheet") throws -> WorksheetPath {
        try #require(try store.manage(path, operation: DocumentAction(scope: scope, action: "rename", value: name), user: owner, unlocks: []))
    }
    // Lap kétszer átnevezve: csak a legújabb név létezik.
    let second = try rename(try store.sheetPath(["proj", "regi"]), "Masodik")
    #expect(store.locate(["proj", "masodik"]) != nil && store.locate(["proj", "regi"]) == nil)
    _ = try rename(second, "Harmadik")
    #expect(store.locate(["proj", "harmadik"]) != nil && store.locate(["proj", "masodik"]) == nil)
    // Mappa: a benne lévő lap az új mappában.
    _ = try store.renameSubfolder(project, named: "al", to: "Új al", user: owner, unlocks: [])
    #expect(store.locate(["proj", "uj_al", "al"]) != nil && store.locate(["proj", "al"]) == nil)
    // A régi néven új lap hozható létre.
    _ = try store.open(try WorksheetPath(folder: ["proj"], sheet: "regi", main: false), user: owner)
    #expect(store.locate(["proj", "regi"]) != nil)

    // Projekt átnevezése; a régi címek nem irányítanak át (a régi címfeloldások megszűntek: docs/url-plan.md).
    let moved = try rename(try store.sheetPath(["proj"]), "Uj projekt", scope: "project")
    #expect(moved.parts == ["uj_projekt"])
    #expect(store.locate(["uj_projekt", "harmadik"]) != nil)
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "owner", password: password, path: "uj_projekt")
        #expect(try await get(browser, "/proj/?page=regi", headers: ["Cookie": session.cookie]).status == .notFound)
        #expect(try await openEditor(browser, "proj/masodik", headers: ["Cookie": session.cookie]).status == .notFound)
        let moved = try await get(browser, "/open?path=uj_projekt/harmadik", headers: ["Cookie": session.cookie])
        #expect(moved.headers.first(name: .location) == "/uj_projekt/?page=harmadik")
    }

    // Lomtár: a kifejezetten beállított főlap a visszaállítás után újra főlap, a létrehozás ideje megmarad.
    let current = try store.sheetPath(["uj_projekt", "harmadik"])
    _ = try store.manage(current, operation: DocumentAction(scope: "sheet", action: "main", value: nil), user: owner, unlocks: [])
    let createdBefore = try store.folderListing(try WorksheetPath(["uj_projekt"]), user: owner, unlocks: []).sheets.first { $0.path.sheet == "harmadik" }
    #expect(createdBefore?.path.isMain == true)
    let main = try store.sheetPath(["uj_projekt"])
    _ = try store.manage(main, operation: DocumentAction(scope: "sheet", action: "delete", value: nil), user: owner, unlocks: [])
    #expect(try store.sheetPath(["uj_projekt"]).sheet != "harmadik")
    let entry = try #require(try store.trashContents("uj_projekt", user: owner, unlocks: []).first { $0.path.hasSuffix("harmadik.thnode") })
    try store.restoreTrash("uj_projekt", path: entry.path, user: owner, unlocks: [])
    #expect(try store.sheetPath(["uj_projekt"]).sheet == "harmadik")
}
