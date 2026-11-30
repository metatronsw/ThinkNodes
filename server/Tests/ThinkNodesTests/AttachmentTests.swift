import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Csatolmányok: átnevezés, mappahatárok, külső és közös fájlok, .web átnevezés.

@Test func canvasImageRenamePreservesAttachmentIdentity() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-image-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let path = try WorksheetPath(["image"])
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    var sheet = try store.open(path, user: owner)
    let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jWZkAAAAASUVORK5CYII="))
    let asset = try store.storeMedia(png, type: "image/png", filename: "Eredeti.png", at: path, user: owner, unlocks: [])
    let original = try #require(store.contents(path, user: owner, unlocks: [], named: asset).first)
    #expect(original.lastPathComponent == "Eredeti.png")
    let directory = root.resolvingSymlinksInPath().appendingPathComponent("image")
    #expect(original == directory.appendingPathComponent("Eredeti.png"))
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(".canvas-images").path))
    #expect(throws: Abort.self) {
        try store.storeMedia(png, type: "image/png", filename: "Eredeti.png", at: path, user: owner, unlocks: [])
    }
    sheet.nodes = [
        Idea(id: "one", type: "image", text: "Csak mutatáskor", file: CanvasFile(asset: asset, filename: "Eredeti"), position: Point(x: 0, y: 0)),
        Idea(id: "two", type: "image", file: CanvasFile(asset: asset, filename: "Eredeti"), position: Point(x: 400, y: 0)),
    ]
    sheet = try store.update(path, worksheet: sheet, user: owner)
    sheet.nodes[0].file?.filename = "Új név"
    sheet.nodes[0].file?.showFilename = true
    sheet = try store.update(path, worksheet: sheet, user: owner)
    let renamed = try #require(store.contents(path, user: owner, unlocks: [], named: asset).first)
    #expect(renamed.lastPathComponent == "Új név.png")
    #expect(!FileManager.default.fileExists(atPath: original.path))
    #expect(try Data(contentsOf: renamed) == png)
    #expect(renamed == directory.appendingPathComponent("Új név.png"))
    let named = try #require(store.contents(path, user: owner, unlocks: [], named: "Új név.png").first)
    let namedAttributes = try FileManager.default.attributesOfItem(atPath: named.path)
    let renamedAttributes = try FileManager.default.attributesOfItem(atPath: renamed.path)
    #expect(namedAttributes[.systemFileNumber] as? NSNumber == renamedAttributes[.systemFileNumber] as? NSNumber)
    try store.storeAttachment(png, named: "Foglalt.png", at: path, user: owner, unlocks: [])
    var collision = sheet
    collision.nodes[0].file?.filename = "Foglalt"
    #expect(throws: Abort.self) { try store.update(path, worksheet: collision, user: owner) }
    #expect(try Data(contentsOf: directory.appendingPathComponent("Foglalt.png")) == png)
    #expect(FileManager.default.fileExists(atPath: renamed.path))
    #expect(sheet.nodes[1].file?.filename == "Új név")
    #expect(!needsTextTooltip(sheet.nodes[0]))
    let svg = boardSVG(sheet, noteBase: "/image")
    #expect(svg.contains("<span>Új név.png</span>"))
    #expect(svg.contains("node-comment") && svg.contains("Csak mutatáskor"))
    sheet.nodes[0].file?.filename = "../tiltott"
    #expect(throws: RenderError.self) { try store.update(path, worksheet: sheet, user: owner) }
    #expect(FileManager.default.fileExists(atPath: renamed.path))
}

@Test func folderBoundariesAndSharedAttachments() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let admin = User(name: "admin", role: .admin, passwordHash: "unused")
    let editor = User(name: "member", role: .editor, passwordHash: "unused")
    try store.setUser(name: admin.name, role: .admin, passwordHash: "unused")
    try store.setUser(name: editor.name, role: .editor, passwordHash: "unused")
    let project = try WorksheetPath(["Team"])
    let folder = try WorksheetPath(["Team", "Sub"])
    let side = try WorksheetPath(["Team", "Sub", "Draft"])
    func change(_ path: WorksheetPath, _ action: String, _ value: String? = nil) throws {
        _ = try store.manage(path, operation: DocumentAction(scope: "sheet", action: action, value: value), user: admin, unlocks: [])
    }
    _ = try store.open(project, user: admin)
    try change(project, "grant", editor.name)
    _ = try store.open(folder, user: admin)
    _ = try store.open(side, user: editor)
    let payload = Data(#"{"title":"this is still an attachment","nodes":[]}"#.utf8)
    try store.storeAttachment(payload, named: "Draft.json", at: side, user: editor, unlocks: [])
    #expect(try store.contents(folder, user: editor, unlocks: []).isEmpty)
    #expect(try store.contents(side, user: editor, unlocks: []).map(\.lastPathComponent) == ["Draft.json"])
    for name in [".settings.json", "Draft.thnode", "../.settings.json"] {
        #expect(try store.contents(side, user: editor, unlocks: [], named: name).isEmpty)
    }
    try change(side, "hide")
    #expect(try store.list(user: editor, childrenOf: folder).isEmpty)
    #expect(try store.load(side, user: editor).creator == editor.name)
    let settings = try String(contentsOf: root.appendingPathComponent("Team/.settings.json"), encoding: .utf8)
    #expect(settings.contains("Sub/Draft/Draft.thnode"))
    #expect(throws: Abort.self) { try change(folder, "revoke", editor.name) }
    #expect(!(try store.contents(side, user: editor, unlocks: [], named: "Draft.json")).isEmpty)
    try change(project, "revoke", editor.name)
    #expect(throws: Abort.self) { try store.preview(side, user: editor) }
    #expect(throws: Abort.self) { try store.contents(side, user: editor, unlocks: [], named: "Draft.json") }
    #expect(throws: Abort.self) { try change(folder, "grant", editor.name) }
    #expect(throws: Abort.self) { try store.open(WorksheetPath(["Team","Sub","Other"]), user: editor) }
    try change(project, "grant", editor.name)
    try store.removeUser(named: editor.name)
    try store.setUser(name: editor.name, role: .editor, passwordHash: "new")
    #expect(throws: Abort.self) { try store.load(side, user: editor) }
    try change(project, "grant", editor.name)
    #expect(try store.load(side, user: editor).creator == editor.name)
}

/// A mappába kívülről tett fájl nem kerül magától a vászonra (docs/files-plan.md 4. döntés); dobozzal hivatkozva
/// átnevezhető, a doboz törlése nem viszi lomtárba (2. döntés), a kifejezett lomtárba tétel után visszavonással visszaáll.
@Test func externalFilesAreListedRenamedTrashedAndRestored() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-external-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let folder = try WorksheetPath(["project", "folder"])
    _ = try store.open(folder, user: owner)
    let directory = root.appendingPathComponent("project/folder")
    let original = directory.appendingPathComponent("adat.bin")
    try Data([1, 2, 3]).write(to: original)
    try Data("Szöveg".utf8).write(to: directory.appendingPathComponent("jegyzet.txt"))
    var sheet = try store.load(folder, user: owner)
    #expect(sheet.nodes.isEmpty)
    // A tallózó a mappa lapját is felsorolja (link tallózásakor választható), utána a fájlokat.
    #expect(try store.browse(folder, user: owner, unlocks: []).entries.map(\.name) == ["folder", "adat.bin", "jegyzet.txt"])
    #expect(throws: Abort.self) { try store.load(WorksheetPath(["project", "folder", "ujmappa"]), user: owner) }

    sheet.nodes = [Idea(id: "adat", type: "document", file: CanvasFile(asset: "adat.bin", filename: "adat.bin", showFilename: true),
                        position: Point(x: 0, y: 0))]
    sheet = try store.update(folder, worksheet: sheet, user: owner)
    let id = sheet.nodes[0].id
    sheet.nodes[0].file?.filename = "rossz.txt"
    #expect(throws: Abort.self) { try store.update(folder, worksheet: sheet, user: owner) }
    sheet.nodes[0].file?.filename = "új.bin"
    sheet = try store.update(folder, worksheet: sheet, user: owner)
    let renamed = directory.appendingPathComponent("új.bin")
    #expect(FileManager.default.fileExists(atPath: renamed.path))
    #expect(!FileManager.default.fileExists(atPath: original.path))
    if case .disk(let download) = try store.boxFile(folder, id: id, user: owner, unlocks: []) {
        #expect(download.lastPathComponent == "új.bin")
    } else { Issue.record("A bináris fájl nem tölthető le.") }

    // A doboz törlése: a fájl marad.
    let removed = sheet.nodes.removeFirst()
    sheet = try store.update(folder, worksheet: sheet, user: owner)
    #expect(FileManager.default.fileExists(atPath: renamed.path))
    // Kifejezett lomtárba tétel (a doboz menüjéből), majd visszavonás: a fájl visszaáll.
    sheet.nodes.insert(removed, at: 0)
    sheet = try store.update(folder, worksheet: sheet, user: owner)
    try store.trashTarget(of: id, in: folder, user: owner, unlocks: [])
    let archived = root.appendingPathComponent("project/.trash/folder/új.bin")
    #expect(try Data(contentsOf: archived) == Data([1, 2, 3]))
    sheet.nodes.removeFirst()
    sheet = try store.update(folder, worksheet: sheet, user: owner)
    sheet.nodes.insert(removed, at: 0)
    _ = try store.update(folder, worksheet: sheet, user: owner, restoring: true)
    #expect(try Data(contentsOf: renamed) == Data([1, 2, 3]))
    #expect(!FileManager.default.fileExists(atPath: archived.path))
}

/// Közös fájl: az átnevezés és a publikus jog a többi lap dobozán is megjelenik (olvasáskor a szerver adja).
@Test func sharedFileNameAndPublicStateFollowTheOwner() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-follow-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("x", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["kozos"]), child = try WorksheetPath(["kozos", "al"])
    var parent = try store.open(project, user: admin)
    var sub = try store.open(child, user: admin)
    let asset = try store.storeAttachment(Data("# Jegyzet".utf8), named: "jegyzet.md", at: project, user: admin, unlocks: [])
    parent.nodes = [Idea(id: "parentfile", type: "text", file: CanvasFile(asset: asset, filename: "jegyzet.md"), position: Point(x: 0, y: 0), width: 340, height: 240)]
    parent = try store.update(project, worksheet: parent, user: admin)
    sub.nodes = [Idea(id: "childfile", type: "text", file: CanvasFile(asset: asset, source: "", filename: "jegyzet.md"), position: Point(x: 0, y: 0), width: 340, height: 240)]
    sub = try store.update(child, worksheet: sub, user: admin)
    #expect(try store.load(child, user: admin).nodes.first?.webPublic == nil)

    // Átnevezés a tulajdonos lapon: az allap doboza a következő olvasáskor már az új nevet mutatja.
    parent.nodes[0].file?.filename = "uj-nev.md"
    parent = try store.update(project, worksheet: parent, user: admin)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/uj-nev.md").path))
    #expect(try store.load(child, user: admin).nodes.first?.file?.filename == "uj-nev.md")

    // Publikus jog: mindkét lap doboza a tulajdonos mappa állapotát kapja, akkor is, ha a dobozban más van elmentve.
    try store.setFilePublic(asset, publicAccess: true, in: project, user: admin, unlocks: [])
    #expect(try store.load(child, user: admin).nodes.first?.webPublic == true)
    #expect(try store.load(project, user: admin).nodes.first?.webPublic == true)
    try store.setFilePublic(asset, publicAccess: false, in: project, user: admin, unlocks: [])
    #expect(try store.load(child, user: admin).nodes.first?.webPublic == nil)
}

/// Két lap azonos nevű fájlja egy lapon: mindkét doboz a saját fájlja tartalmát kapja (a kulcs a forrással együtt egyedi).
@Test func sameNamedFilesFromTwoSheetsKeepTheirOwnText() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-samename-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("x", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["nevek"]), child = try WorksheetPath(["nevek", "al"])
    _ = try store.open(project, user: admin)
    var sub = try store.open(child, user: admin)
    // Azonosító nélküli (a fájlnévvel hivatkozott) fájlok, ahogy a tallózóból beillesztve keletkeznek.
    try Data("szülő".utf8).write(to: root.appendingPathComponent("nevek/jegyzet.md"))
    try Data("allap".utf8).write(to: root.appendingPathComponent("nevek/al/jegyzet.md"))
    sub.nodes = [
        Idea(id: "sajat", type: "text", file: CanvasFile(asset: "jegyzet.md", filename: "jegyzet.md"), position: Point(x: 0, y: 0), width: 340, height: 240),
        Idea(id: "szulo", type: "text", file: CanvasFile(asset: "jegyzet.md", source: "", filename: "jegyzet.md"), position: Point(x: 400, y: 0), width: 340, height: 240),
    ]
    sub = try store.update(child, worksheet: sub, user: admin)
    let texts = try store.fileTexts(child, sheet: sub, user: admin, unlocks: [])
    let own = try #require(sub.nodes.first { $0.id == "sajat" }?.file), parent = try #require(sub.nodes.first { $0.id == "szulo" }?.file)
    #expect(texts[own.textKey] == "allap")
    #expect(texts[parent.textKey] == "szülő")
}

/// Közös fájl: másik lapról is hivatkozható; lomtárba tételkor a többi lap doboza üres dobozzá válik.
@Test func sharedFileReleaseUnlinksOtherSheets() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-release-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["kozos"]), child = try WorksheetPath(["kozos", "al"])
    var parent = try store.open(project, user: admin)
    var sub = try store.open(child, user: admin)
    let asset = try store.storeAttachment(Data("# Jegyzet".utf8), named: "jegyzet.md", at: project, user: admin, unlocks: [])
    parent.nodes = [Idea(id: "parentfile", type: "text", file: CanvasFile(asset: asset, filename: "jegyzet.md"), position: Point(x: 0, y: 0), width: 340, height: 240)]
    parent = try store.update(project, worksheet: parent, user: admin)
    sub.nodes = [Idea(id: "childfile", type: "text", file: CanvasFile(asset: asset, source: "", filename: "jegyzet.md"), position: Point(x: 0, y: 0), width: 340, height: 240)]
    sub = try store.update(child, worksheet: sub, user: admin)
    #expect(try store.usage(of: "childfile", in: child, user: admin, unlocks: []).map(\.sheet).sorted() == ["kozos/al/al", "kozos/kozos"])

    // Az allap dobozának törlése (mentéssel) nem viszi lomtárba a szülőlap fájlját.
    var trimmed = sub
    trimmed.nodes = []
    _ = try store.update(child, worksheet: trimmed, user: admin)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/jegyzet.md").path))
    sub = try store.update(child, worksheet: { var restored = sub; restored.revision += 1; return restored }(), user: admin)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: child.url)
        let response = try await browser.sendRequest(.POST, "/api/release/" + child.url,
            headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "Content-Type": "application/json"]) { request in
            try request.content.encode(["id": "childfile", "mode": "unlink"])
        }
        #expect(response.status == .ok)
        let updated = try store.load(project, user: admin)
        #expect(updated.nodes.first?.type == "box" && updated.nodes.first?.file == nil && updated.nodes.first?.text.contains("lomtárban") == true)
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/jegyzet.md").path))
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/.trash/jegyzet.md").path))

        // Visszavonás az allapon: a közös fájldoboz visszakerül, a mentés visszahozza a fájlt a lomtárból.
        // (A kliens a lomtárba tétel után a saját dobozát is törli, majd a visszavonás újra felveszi.)
        var undone = try store.load(child, user: admin)
        undone.nodes = []
        undone = try store.update(child, worksheet: undone, user: admin)
        undone.nodes = [Idea(id: "childfile", type: "text", file: CanvasFile(asset: asset, source: "", filename: "jegyzet.md"), position: Point(x: 0, y: 0), width: 340, height: 240)]
        _ = try store.update(child, worksheet: undone, user: admin)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/jegyzet.md").path))
        #expect(try store.fileTexts(child, sheet: try store.load(child, user: admin), user: admin, unlocks: [])["\u{0}" + asset] == "# Jegyzet")
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/.trash/jegyzet.md").path))
    }
}

/// .web átnevezése: a projekt többi lapjának linkje is az új nevet kapja.
@Test func webRenameUpdatesOtherSheets() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-rename-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["nevek"]), child = try WorksheetPath(["nevek", "al"])
    var parent = try store.open(project, user: admin)
    var sub = try store.open(child, user: admin)
    let site = root.appendingPathComponent("nevek/regi.web")
    try FileManager.default.createDirectory(at: site, withIntermediateDirectories: true)
    try Data("<title>x</title>".utf8).write(to: site.appendingPathComponent("index.html"))
    parent.nodes = [Idea(id: "parentweb", text: "regi", position: Point(x: 0, y: 0), link: NodeLink(kind: .web, target: "regi.web"))]
    parent = try store.update(project, worksheet: parent, user: admin)
    sub.nodes = [Idea(id: "childweb", text: "regi", position: Point(x: 0, y: 0), link: NodeLink(kind: .web, target: "regi.web"))]
    sub = try store.update(child, worksheet: sub, user: admin)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let response = try await browser.sendRequest(.POST, "/api/web-rename/" + project.url,
            headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "Content-Type": "application/json"]) { request in
            try request.content.encode(["reference": "regi.web", "name": "uj"])
        }
        #expect(response.status == .ok)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("nevek/uj.web/index.html").path))
        #expect(try store.load(child, user: admin).nodes.first?.link?.target == "uj.web")
    }
}

/// Nagy szövegfájl külön ablakos szerkesztője: oldal, mentés (a változásszámláló nő), ütközés régi változattal.
@Test func textFileEditorSavesAndDetectsConflicts() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-texteditor-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["szoveg"])
    var sheet = try store.open(project, user: admin)
    let asset = try store.storeAttachment(Data("első".utf8), named: "nagy.md", at: project, user: admin, unlocks: [])
    sheet.nodes = [Idea(id: "doboz", type: "text", file: CanvasFile(asset: asset, filename: "nagy.md"), position: Point(x: 0, y: 0), width: 340, height: 240),
                   Idea(id: "sima", text: "nem fájl", position: Point(x: 400, y: 0))]
    sheet = try store.update(project, worksheet: sheet, user: admin)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let page = try await get(browser, "/edit/szoveg?text=doboz", headers: ["Cookie": session.cookie])
        #expect(page.status == .ok && page.body.string.contains("id=\"text-editor\"") && page.body.string.contains("data-rev=\"0\""))
        #expect(page.body.string.contains("nagy.md") && page.body.string.contains("/text-editor.js"))
        #expect(try await get(browser, "/edit/szoveg?text=sima", headers: ["Cookie": session.cookie]).status == .notFound)

        let headers: HTTPHeaders = ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "Content-Type": "text/plain; charset=utf-8"]
        func put(_ text: String, rev: Int, id: String = "doboz", headers: HTTPHeaders = headers) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.PUT, "/api/text-file/szoveg?id=\(id)&rev=\(rev)", headers: headers, body: ByteBuffer(string: text))
        }
        let saved = try await put("második változat", rev: 0)
        #expect(saved.status == .ok)
        #expect(try saved.content.decode([String: Int].self) == ["rev": 1])
        #expect(try String(contentsOf: root.appendingPathComponent("szoveg/nagy.md"), encoding: .utf8) == "második változat")
        #expect(try store.load(project, user: admin).nodes.first { $0.id == "doboz" }?.file?.rev == 1)
        // Régi változatból mentve: ütközés, a fájl nem változik.
        #expect(try await put("elavult", rev: 0).status == .conflict)
        #expect(try String(contentsOf: root.appendingPathComponent("szoveg/nagy.md"), encoding: .utf8) == "második változat")
        #expect(try await put("harmadik", rev: 1).status == .ok)
        #expect(try await put("x", rev: 0, id: "sima").status == .notFound)
        #expect(try await put("x", rev: 2, headers: ["Cookie": session.cookie, "Content-Type": "text/plain"]).status != .ok)
        #expect(try String(contentsOf: root.appendingPathComponent("szoveg/nagy.md"), encoding: .utf8) == "harmadik")
    }
}
