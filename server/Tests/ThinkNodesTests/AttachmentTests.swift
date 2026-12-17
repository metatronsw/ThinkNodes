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
    // A kép fájlneve alapból nem látszik (a régi `showFilename` sem mutatja), csak a ShowName kapcsolóval.
    #expect(!boardSVG(sheet, assetBase: "/image").contains(">Új név.png<"))
    sheet.nodes[0].showName = true
    let svg = boardSVG(sheet, assetBase: "/image")
    #expect(svg.contains(">Új név.png<"))
    #expect(svg.contains("node-below") && svg.contains("Csak mutatáskor"))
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

/// A mappába kívülről tett fájl nem kerül magától a vászonra; dobozzal hivatkozva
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
        // A szülőlap üres dobozzá alakított doboza is visszaáll (2026-12-07; a szerver külön szálon menti).
        func parentBox(_ wanted: (Idea?) -> Bool) async throws -> Idea? {
            for _ in 0..<60 { let node = try store.load(project, user: admin).nodes.first { $0.id == "parentfile" }; if wanted(node) { return node }; try await Task.sleep(for: .milliseconds(50)) }
            return try store.load(project, user: admin).nodes.first { $0.id == "parentfile" }
        }
        let back = try await parentBox { $0?.file != nil }
        #expect(back?.type == "text" && back?.file?.asset == asset)

        // Törléssel (a többi lap doboza és vonala törlődik), majd visszaállítás a lomtárból: a doboz a vonalával visszajön.
        var wired = try store.load(project, user: admin)
        wired.nodes.append(Idea(id: "masik", text: "Másik", position: Point(x: 500, y: 0)))
        wired.edges = [Connection(id: "vonal", source: "masik", target: ConnectionTarget(node: "parentfile", point: nil))]
        _ = try store.update(project, worksheet: wired, user: admin)
        let removed = try await browser.sendRequest(.POST, "/api/release/" + child.url,
            headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "Content-Type": "application/json"]) { request in
            try request.content.encode(["id": "childfile", "mode": "delete"])
        }
        #expect(removed.status == .ok)
        let after = try store.load(project, user: admin)
        #expect(!after.nodes.contains { $0.id == "parentfile" } && after.edges.isEmpty)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/.trash/.jegyzet.md.released.json").path))
        _ = try store.restoreTrash("kozos", path: "jegyzet.md", user: admin, unlocks: [])
        let restored = try await parentBox { $0 != nil }
        #expect(restored?.file?.asset == asset)
        #expect(try store.load(project, user: admin).edges.map(\.id) == ["vonal"])
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("kozos/.trash/.jegyzet.md.released.json").path))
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
        let page = try await get(browser, "/szoveg/?txt=doboz", headers: ["Cookie": session.cookie])
        #expect(page.status == .ok && page.body.string.contains("id=\"text-editor\"") && page.body.string.contains("data-rev=\"0\""))
        #expect(page.body.string.contains("nagy.md") && page.body.string.contains("/text-editor.js"))
        #expect(try await get(browser, "/szoveg/?txt=sima", headers: ["Cookie": session.cookie]).status == .notFound)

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

/// .md fájl külön ablakban (`?md=<doboz>`, docs/md-kulso-szerkeszto-plan.md): a szerkesztő a forrást és a GitHub-nézetet
/// kapja tartalomjegyzékkel; a nyilvános projekt belépés nélküli olvasója csak a GitHub-nézetet (megosztható cím).
/// Nem .md fájlra és nem fájldobozra nincs ablak. Az élő előnézet végpontja a címsorokat azonosítóval adja vissza.
@Test func markdownWindowForEditorsAndReaders() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mdwindow-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["jegyzet"])
    var sheet = try store.open(project, user: admin)
    let asset = try store.storeAttachment(Data("# Cím\n\nSzöveg.\n\n## Második & harmadik\n\n```js\n// # nem cím\n```\n".utf8), named: "hosszu.md", at: project, user: admin, unlocks: [])
    let other = try store.storeAttachment(Data("sima".utf8), named: "sima.txt", at: project, user: admin, unlocks: [])
    sheet.nodes = [Idea(id: "md", type: "text", file: CanvasFile(asset: asset, filename: "hosszu.md"), position: Point(x: 0, y: 0), width: 340, height: 240),
                   Idea(id: "txt", type: "text", file: CanvasFile(asset: other, filename: "sima.txt"), position: Point(x: 400, y: 0), width: 340, height: 240),
                   Idea(id: "doboz", text: "nem fájl", position: Point(x: 800, y: 0))]
    sheet = try store.update(project, worksheet: sheet, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let page = try await get(browser, "/jegyzet/?md=md", headers: ["Cookie": session.cookie])
        let html = page.body.string
        #expect(page.status == .ok && html.contains("id=\"md-window\"") && html.contains("data-editable=\"true\"") && html.contains("md-window-source"))
        #expect(html.contains("<h1 id=\"md-1\">Cím</h1>") && html.contains("<h2 id=\"md-2\">Második &amp; harmadik</h2>"))
        #expect(html.contains("<a href=\"#md-1\">Cím</a>") && html.contains("<a href=\"#md-2\">Második &amp; harmadik</a>") && !html.contains("md-3"))
        #expect(try await get(browser, "/jegyzet/?md=txt", headers: ["Cookie": session.cookie]).status == .notFound)
        // Sima doboz szövege (2026-12-07): a forrás az oldalba ágyazva, mentés a `/api/box-text`-tel, ütközés a kiinduló szövegen.
        let box = try await get(browser, "/jegyzet/?md=doboz", headers: ["Cookie": session.cookie])
        #expect(box.status == .ok && box.body.string.contains("data-box=\"true\"") && box.body.string.contains(">nem fájl</textarea>"))
        struct Change: Content { let id: String; let text: String; let base: String }
        let saved = try await browser.sendRequest(.PUT, "/api/box-text/jegyzet", headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf,
            "Content-Type": "application/json"]) { try $0.content.encode(Change(id: "doboz", text: "# Új", base: "nem fájl")) }
        #expect(saved.status == .noContent)
        #expect(try store.load(project, user: admin).nodes.first { $0.id == "doboz" }?.text == "# Új")
        let stale = try await browser.sendRequest(.PUT, "/api/box-text/jegyzet", headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf,
            "Content-Type": "application/json"]) { try $0.content.encode(Change(id: "doboz", text: "régi", base: "nem fájl")) }
        #expect(stale.status == .conflict)
        #expect(try await browser.sendRequest(.PUT, "/api/box-text/jegyzet", headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf,
            "Content-Type": "application/json"]) { try $0.content.encode(Change(id: "md", text: "x", base: "")) }.status == .notFound)
        // Belépés nélkül (nyilvános projekt): csak olvasható nézet, forrás és mentés nélkül.
        let reader = try await get(browser, "/jegyzet/?md=md")
        #expect(reader.status == .ok && reader.body.string.contains("data-editable=\"false\"") && reader.body.string.contains("<h1 id=\"md-1\">Cím</h1>"))
        #expect(!reader.body.string.contains("md-window-source") && !reader.body.string.contains("data-save"))
        // Élő előnézet.
        let preview = try await browser.sendRequest(.POST, "/api/text/page", headers: ["Cookie": session.cookie, "X-CSRF-Token": session.csrf,
            "Content-Type": "application/json"]) { try $0.content.encode(["text": "# A\n\n### B"]) }
        struct Page: Decodable { let html: String; let toc: [MarkdownHeading] }
        let decoded = try preview.content.decode(Page.self)
        #expect(decoded.toc.map(\.id) == ["md-1", "md-2"] && decoded.toc.map(\.level) == [1, 3] && decoded.html.contains("<h3 id=\"md-2\">B</h3>"))
    }
}

/// Közös szövegfájl mentése (külön ablak, szerkesztő): a fájlt használó másik lap dobozának változatszáma is nő, így az
/// ott nyitott szerkesztő újratölti, és a struktúra-konténere újragenerálódik (2026-12-07).
@Test func savingSharedTextFileTouchesOtherSheets() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-touch-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["kozos"]), child = try WorksheetPath(["kozos", "al"])
    var parent = try store.open(project, user: admin)
    var sub = try store.open(child, user: admin)
    let asset = try store.storeAttachment(Data("{\"a\": 1}".utf8), named: "adat.json", at: project, user: admin, unlocks: [])
    parent.nodes = [Idea(id: "forras", type: "text", file: CanvasFile(asset: asset, filename: "adat.json"), position: Point(x: 0, y: 0), width: 340, height: 240)]
    parent = try store.update(project, worksheet: parent, user: admin)
    sub.nodes = [Idea(id: "masolat", type: "text", file: CanvasFile(asset: asset, source: "", filename: "adat.json"), position: Point(x: 0, y: 0), width: 340, height: 240)]
    sub = try store.update(child, worksheet: sub, user: admin)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let saved = try await browser.sendRequest(.PUT, "/api/text-file/kozos?id=forras&rev=0", headers: ["Cookie": session.cookie,
            "X-CSRF-Token": session.csrf, "Content-Type": "text/plain; charset=utf-8"]) { $0.body = ByteBuffer(string: "{\"a\": 2}") }
        #expect(saved.status == .ok)
        #expect(try store.load(child, user: admin).nodes.first?.file?.rev == 1)
        // A szerkesztő mentése (`from`: a saját lapja): a saját lapot nem, a másikat lépteti.
        let put = try await browser.sendRequest(.PUT, "/api/attachment/kozos?name=\(asset)&from=kozos", headers: ["Cookie": session.cookie,
            "X-CSRF-Token": session.csrf, "Content-Type": "text/plain; charset=utf-8"]) { $0.body = ByteBuffer(string: "{\"a\": 3}") }
        #expect(put.status == .noContent)
        #expect(try store.load(child, user: admin).nodes.first?.file?.rev == 2)
        #expect(try store.load(project, user: admin).nodes.first?.file?.rev == 1)
    }
}
