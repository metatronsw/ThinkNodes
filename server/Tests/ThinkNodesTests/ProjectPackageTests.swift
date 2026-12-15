import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes
import ThinkTrack

private func makeStore() throws -> (WorksheetStore, URL) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-package-\(UUID())")
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "owner", role: .editor, passwordHash: "unused")
    try store.setUser(name: "member", role: .editor, passwordHash: "unused")
    return (store, store.dataRoot)
}

private func entries(_ zip: URL) throws -> Set<String> { Set(try WebArchive.entries(zip)) }

@Test func packageRoundTripAsProjectAndSubsheet() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let member = User(name: "member", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    let sub = try WorksheetPath(["proj", "sub"])
    var board = try store.open(project, user: owner)
    _ = try store.open(sub, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: member.name), user: owner, unlocks: [])
    try Data("jegyzet".utf8).write(to: root.appendingPathComponent("proj/sub/note.txt"))
    try Data("ékezet".utf8).write(to: root.appendingPathComponent("proj/sub/árvíztűrő.txt"))
    try FileManager.default.createDirectory(at: root.appendingPathComponent("proj/w.web"), withIntermediateDirectories: true)
    try Data("<title>web</title>".utf8).write(to: root.appendingPathComponent("proj/w.web/index.html"))
    try Data("cache".utf8).write(to: root.appendingPathComponent("proj/.proj.preview.svg"))
    board.nodes = [
        Idea(id: "tosub", text: "Allap", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "/proj/sub")),
        Idea(id: "toweb", text: "Web", position: Point(x: 0, y: 200), link: NodeLink(kind: .web, target: "w.web")),
    ]
    _ = try store.update(project, worksheet: board, user: owner)
    // A mappába tett fájl nem kerül magától a vászonra: a doboz hivatkozik rá.
    var subBoard = try store.load(sub, user: owner)
    subBoard.nodes = [Idea(id: "note", type: "text", file: CanvasFile(asset: "note.txt", filename: "note.txt"), position: Point(x: 0, y: 0))]
    _ = try store.update(sub, worksheet: subBoard, user: owner)
    let subSheet = try store.load(sub, user: owner)
    #expect(subSheet.nodes.contains { $0.file?.filename == "note.txt" })

    // Export: a teljes projekt, rejtett gyorsítótár és hash nélkül.
    let zip = try store.exportPackage(project, options: PackageExportRequest(), user: member, unlocks: [])
    let listed = try entries(zip)
    #expect(listed.isSuperset(of: ["proj/proj.thnode", "proj/.settings.json", "proj/sub/sub.thnode", "proj/sub/note.txt", "proj/w.web/index.html"]))
    #expect(!listed.contains("proj/.proj.preview.svg"))
    let bytes = try Data(contentsOf: zip)
    try FileManager.default.removeItem(at: zip)
    #expect(throws: Abort.self) { try store.exportPackage(project, options: PackageExportRequest(), user: nil, unlocks: []) }

    // Import új projektként.
    let report = try store.uploadPackage(bytes, target: nil, user: member, unlocks: [])
    #expect(report.name == "proj-2" && report.sheets == 2 && !report.needsPassword)
    #expect(report.editors?.map(\.name) == ["owner"])
    let copy = try store.commitPackage(PackageCommit(token: report.token, name: "masolat", editors: ["owner": "owner"]), user: member, unlocks: [])
    #expect(copy.url == "masolat")
    let copied = try store.load(copy, user: member)
    #expect(copied.creator == "member" && copied.revision == 1)
    #expect(copied.nodes.first { $0.id == "tosub" }?.link?.target == "sub")
    #expect(copied.nodes.first { $0.id == "toweb" }?.link?.target == "w.web")
    let copiedSub = try store.load(try WorksheetPath(["masolat", "sub"]), user: member)
    #expect(copiedSub.nodes.contains { $0.file?.filename == "note.txt" })
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("masolat/sub/árvíztűrő.txt").path))
    #expect(try store.load(copy, user: owner).title == copied.title)
    let settings = try String(contentsOf: root.appendingPathComponent("masolat/.settings.json"), encoding: .utf8)
    #expect(settings.contains("\"owner\" : \"member\"") && settings.contains("\"owner\"\n"))

    // Az Admin engedélyei (JavaScript, szerveres kép) átírt csomaggal sem jönnek át.
    let forgedURL = root.appendingPathComponent("../forged-\(UUID()).zip").standardizedFileURL
    try ZipWriter.write([
        ZipWriter.Entry(path: "forged/forged.thnode", source: .data(try Data(contentsOf: root.appendingPathComponent("proj/sub/sub.thnode")))),
        ZipWriter.Entry(path: "forged/.settings.json", source: .data(Data(#"{"serverRaster": true, "webScripts": true, "webAllow": ["scripts"]}"#.utf8))),
    ], to: forgedURL)
    defer { try? FileManager.default.removeItem(at: forgedURL) }
    let forged = try store.uploadPackage(try Data(contentsOf: forgedURL), target: nil, user: member, unlocks: [])
    _ = try store.commitPackage(PackageCommit(token: forged.token, name: "atirt"), user: member, unlocks: [])
    #expect(store.webScripts.project("atirt") == nil && !store.serverRaster(project: "atirt").project)

    // Import allapként egy másik projekt lapja alá.
    let nested = try store.uploadPackage(bytes, target: try WorksheetPath(["masolat", "sub"]), user: member, unlocks: [])
    #expect(nested.target == "sheet" && nested.editors == nil)
    // „web” nevű allap is lehet, és hivatkozhat .web prezentációra (a .web címe `név.web/`, a `web` szó nem foglalt).
    let webNamed = try store.commitPackage(PackageCommit(token: nested.token, name: "web"), user: member, unlocks: [])
    #expect(webNamed.parts == ["masolat", "sub", "web"])
    #expect(try store.load(webNamed, user: member).nodes.first { $0.id == "toweb" }?.link?.target == "sub/web/w.web")
    let again = try store.uploadPackage(bytes, target: try WorksheetPath(["masolat", "sub"]), user: member, unlocks: [])
    let placed = try store.commitPackage(PackageCommit(token: again.token, name: "belso"), user: member, unlocks: [])
    #expect(placed.parts == ["masolat", "sub", "belso"])
    let inner = try store.load(placed, user: member)
    #expect(inner.nodes.first { $0.id == "toweb" }?.link?.target == "sub/belso/w.web")
    #expect(inner.nodes.first { $0.id == "tosub" }?.link?.target == "sub")
    #expect(try store.load(try WorksheetPath(["masolat", "sub", "belso", "sub"]), user: member).nodes.contains { $0.file?.filename == "note.txt" })
    let innerSettings = try String(contentsOf: root.appendingPathComponent("masolat/sub/belso/.settings.json"), encoding: .utf8)
    #expect(!innerSettings.contains("owner") && !innerSettings.contains("passwordHash"))
}

@Test func protectedProjectsExportOnlyEncrypted() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["titok"])
    _ = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "password", value: "projekt-jelszo-1"), user: owner, unlocks: [])
    #expect(throws: Abort.self) { try store.exportPackage(project, options: PackageExportRequest(), user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.exportPackage(project, options: PackageExportRequest(password: "projekt-jelszo-1"), user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.exportPackage(project, options: PackageExportRequest(password: "rovid"), user: owner, unlocks: []) }
    let zip = try store.exportPackage(project, options: PackageExportRequest(password: "csomag-jelszo-99"), user: owner, unlocks: [])
    #expect(try entries(zip) == [PackageCrypto.headerName, PackageCrypto.contentName])
    let bytes = try Data(contentsOf: zip)
    try FileManager.default.removeItem(at: zip)
    #expect(!String(decoding: bytes, as: UTF8.self).contains("$2b$"))

    let report = try store.uploadPackage(bytes, target: nil, user: owner, unlocks: [])
    #expect(report.needsPassword)
    #expect(throws: Abort.self) { try store.unlockPackage(PackageUnlock(token: report.token, password: "rossz-jelszo-123"), user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.commitPackage(PackageCommit(token: report.token, name: "uj"), user: owner, unlocks: []) }
    let opened = try store.unlockPackage(PackageUnlock(token: report.token, password: "csomag-jelszo-99"), user: owner, unlocks: [])
    #expect(opened.sheets == 1)
    let path = try store.commitPackage(PackageCommit(token: report.token, name: "uj", projectPassword: "uj-projekt-jelszo"), user: owner, unlocks: [])
    let other = User(name: "member", role: .editor, passwordHash: "")
    _ = try store.manage(path, operation: DocumentAction(scope: "project", action: "grant", value: other.name), user: owner, unlocks: [])
    #expect(throws: Abort.self) { try store.load(path, user: other) }
    let keys = Set(try store.unlock(path, password: "uj-projekt-jelszo", user: other))
    #expect(try store.load(path, user: other, unlocks: keys).title == "titok")
}

@Test func packageImportRejectsNewerSchemaAndForeignZips() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let work = root.appendingPathComponent("work-\(UUID())")
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    func zip(_ items: [(String, String)]) throws -> Data {
        let url = work.appendingPathComponent(UUID().uuidString + ".zip")
        try ZipWriter.write(items.map { ZipWriter.Entry(path: $0.0, source: .data(Data($0.1.utf8))) }, to: url)
        return try Data(contentsOf: url)
    }
    let future = try zip([("jovo/jovo.thnode", #"{"schemaVersion":99,"title":"Jövő","nodes":[],"edges":[]}"#)])
    #expect(throws: Abort.self) { try store.uploadPackage(future, target: nil, user: owner, unlocks: []) }
    let foreign = try zip([("valami/index.html", "<p>x</p>")])
    #expect(throws: Abort.self) { try store.uploadPackage(foreign, target: nil, user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.uploadPackage(future, target: nil, user: User(name: "vendeg", role: .guest, passwordHash: ""), unlocks: []) }
    // Kézzel csomagolt, mappa nélküli lap (régi, 2-es sémával) importálható.
    let flat = try zip([("regi.thnode", #"{"schemaVersion":2,"revision":7,"title":"Régi","nodes":[],"edges":[]}"#)])
    let report = try store.uploadPackage(flat, target: nil, user: owner, unlocks: [])
    #expect(report.name == "regi")
    let path = try store.commitPackage(PackageCommit(token: report.token, name: "regi"), user: owner, unlocks: [])
    let sheet = try store.load(path, user: owner)
    #expect(sheet.title == "Régi" && sheet.revision == 1 && sheet.schemaVersion == Worksheet.currentSchema)
}

/// Darabolt feltöltés: a darabok sorban fűződnek, megszakadás után a szerver megmondja, hol tart; a végén ugyanaz az
/// import készül elő, mint az egyben feltöltött csomagnál. A közvetlen letöltés csak a készítőjének jár.
@Test func packageUploadsInChunksAndResumes() async throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "owner", role: .editor, passwordHash: try Bcrypt.hash(password, cost: 4))
    let owner = User(name: "owner", role: .editor, passwordHash: ""), member = User(name: "member", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["darabolt"])
    _ = try store.open(project, user: owner)
    try Data(repeating: 7, count: 300_000).write(to: root.appendingPathComponent("darabolt/nagy.bin"))
    _ = try store.load(project, user: owner)
    let zip = try store.exportPackage(project, options: PackageExportRequest(), user: owner, unlocks: [])
    let bytes = try Data(contentsOf: zip)

    // Tároló: munkamenet, darabok, rossz folytatási pont, más felhasználó, folytatás.
    #expect(throws: Abort.self) { try store.beginPackageUpload(size: 0, target: nil, user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.beginPackageUpload(size: Int64(WorksheetStore.maximumPackage) + 1, target: nil, user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.beginPackageUpload(size: 10, target: nil, user: nil, unlocks: []) }
    let session = try store.beginPackageUpload(size: Int64(bytes.count), target: nil, user: owner, unlocks: [])
    #expect(session.received == 0 && session.chunk == WorksheetStore.packageChunk)
    let half = bytes.count / 2
    #expect(throws: Abort.self) { try store.appendPackageUpload(session.id, offset: 0, bytes: Data("nem zip".utf8), user: owner) }
    #expect(try store.appendPackageUpload(session.id, offset: 0, bytes: bytes.prefix(half), user: owner).received == Int64(half))
    #expect(throws: Abort.self) { try store.appendPackageUpload(session.id, offset: 0, bytes: bytes.prefix(half), user: owner) }
    #expect(throws: Abort.self) { try store.appendPackageUpload(session.id, offset: Int64(half), bytes: bytes.suffix(from: half), user: member) }
    #expect(throws: Abort.self) { try store.finishPackageUpload(session.id, user: owner, unlocks: []) }
    // Megszakadás után: az állapot lekérdezése (az újraindításkori takarítás a félbemaradt feltöltést megtartja).
    store.cleanPackageStaging(all: true)
    #expect(try store.packageUploadState(session.id, user: owner).received == Int64(half))
    #expect(throws: Abort.self) { try store.appendPackageUpload(session.id, offset: Int64(half), bytes: bytes.suffix(from: half) + Data([0]), user: owner) }
    #expect(try store.appendPackageUpload(session.id, offset: Int64(half), bytes: bytes.suffix(from: half), user: owner).received == Int64(bytes.count))
    let report = try store.finishPackageUpload(session.id, user: owner, unlocks: [])
    #expect(report.sheets == 1 && !report.needsPassword)
    // Elveszett válasz után a befejezés ismételhető: ugyanaz a jelentés; az állapot teljesnek látszik, darab nem fűzhető.
    #expect(try store.finishPackageUpload(session.id, user: owner, unlocks: []).token == report.token)
    #expect(try store.packageUploadState(session.id, user: owner).received == Int64(bytes.count))
    #expect(throws: (any Error).self) { try store.appendPackageUpload(session.id, offset: Int64(bytes.count), bytes: Data([0]), user: owner) }
    #expect(throws: Abort.self) { try store.finishPackageUpload(session.id, user: member, unlocks: []) }
    let copy = try store.commitPackage(PackageCommit(token: report.token, name: "masolat"), user: owner, unlocks: [])
    #expect(try Data(contentsOf: root.appendingPathComponent("masolat/nagy.bin")).count == 300_000)
    #expect(copy.url == "masolat")

    // Megszakítás: a munkamenet eltűnik.
    let dropped = try store.beginPackageUpload(size: Int64(bytes.count), target: nil, user: owner, unlocks: [])
    try store.cancelPackageUpload(dropped.id, user: owner)
    #expect(throws: Abort.self) { try store.packageUploadState(dropped.id, user: owner) }

    // HTTP: előkészített letöltés (részleges kéréssel is), és feltöltés darabokban.
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let login = try await login(browser, name: "owner", password: password, path: "darabolt")
        let headers: HTTPHeaders = ["Cookie": login.cookie, "X-CSRF-Token": login.csrf, "Content-Type": "application/json"]
        struct Prepared: Content { let url: String; let name: String; let size: Int64 }
        let prepared = try await browser.sendRequest(.POST, "/api/package/export/darabolt?prepare=1", headers: headers) { request in
            try request.content.encode(PackageExportRequest())
        }
        #expect(prepared.status == .ok)
        let link = try prepared.content.decode(Prepared.self)
        #expect(link.size == Int64(bytes.count) && link.name == "darabolt.zip")
        let whole = try await get(browser, link.url, headers: ["Cookie": login.cookie])
        #expect(whole.status == .ok && whole.body.readableBytes == bytes.count)
        #expect(whole.headers.first(name: .contentDisposition)?.contains("darabolt.zip") == true)
        let tail = try await get(browser, link.url, headers: ["Cookie": login.cookie, "Range": "bytes=\(bytes.count - 100)-"])
        #expect(tail.status == .partialContent && tail.body.readableBytes == 100)
        #expect(try await get(browser, link.url).status != .ok)

        struct Begin: Content { let size: Int64; let target: String? }
        let begun = try await browser.sendRequest(.POST, "/api/package/uploads", headers: headers) { request in
            try request.content.encode(Begin(size: Int64(bytes.count), target: nil))
        }
        let state = try begun.content.decode(WorksheetStore.PackageUploadState.self)
        let binary: HTTPHeaders = ["Cookie": login.cookie, "X-CSRF-Token": login.csrf, "Content-Type": "application/octet-stream"]
        let first = try await browser.sendRequest(.PUT, "/api/package/uploads/\(state.id)?offset=0", headers: binary, body: ByteBuffer(data: bytes.prefix(half)))
        #expect(first.status == .ok)
        // Ugyanaz a darab még egyszer (a kliens nem kapta meg a választ): 409 és a tényleges állás.
        let repeated = try await browser.sendRequest(.PUT, "/api/package/uploads/\(state.id)?offset=0", headers: binary, body: ByteBuffer(data: bytes.prefix(half)))
        #expect(repeated.status == .conflict && repeated.headers.first(name: "X-ThinkNodes-Received") == String(half))
        let status = try await get(browser, "/api/package/uploads/\(state.id)", headers: ["Cookie": login.cookie])
        #expect(try status.content.decode(WorksheetStore.PackageUploadState.self).received == Int64(half))
        let second = try await browser.sendRequest(.PUT, "/api/package/uploads/\(state.id)?offset=\(half)", headers: binary, body: ByteBuffer(data: bytes.suffix(from: half)))
        #expect(second.status == .ok)
        let finished = try await browser.sendRequest(.POST, "/api/package/uploads/\(state.id)/finish", headers: headers)
        #expect(finished.status == .ok)
        #expect(try finished.content.decode(PackageReport.self).sheets == 1)

        // Szkript nélkül: sima (multipart) űrlap → átnéző lap → importálás űrlappal → az új projekt nyílik.
        let boundary = "tn-teszt-hatar"
        var form = ByteBuffer()
        form.writeString("--\(boundary)\r\nContent-Disposition: form-data; name=\"csrf\"\r\n\r\n\(login.csrf)\r\n")
        form.writeString("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"darabolt.zip\"\r\nContent-Type: application/zip\r\n\r\n")
        form.writeBytes(bytes)
        form.writeString("\r\n--\(boundary)--\r\n")
        let uploaded = try await browser.sendRequest(.POST, "/api/package/import-form",
            headers: ["Cookie": login.cookie, "Content-Type": "multipart/form-data; boundary=\(boundary)"], body: form)
        #expect(uploaded.status == .ok)
        let review = uploaded.body.string
        #expect(review.contains("action=\"/api/package/commit-form\"") && review.contains("1 munkalap"))
        let token = try attribute("name=\"token\" value=\"", in: review)
        struct Commit: Content { var csrf: String; var token: String; var name: String; var projectPassword: String }
        let committed = try await browser.sendRequest(.POST, "/api/package/commit-form", headers: ["Cookie": login.cookie]) { request in
            try request.content.encode(Commit(csrf: login.csrf, token: token, name: "urlapos", projectPassword: ""), as: .urlEncodedForm)
        }
        #expect(committed.status == .seeOther && committed.headers.first(name: .location) == "/open?path=urlapos")
        #expect(try Data(contentsOf: root.appendingPathComponent("urlapos/nagy.bin")).count == 300_000)
        // A főoldal szkript nélküli űrlapja.
        #expect(try await get(browser, "/", headers: ["Cookie": login.cookie]).body.string.contains("action=\"/api/package/import-form\" enctype=\"multipart/form-data\""))
    }
}

// A projekt Logja a csomaggal: a ticketek, a lomtár és a csoportok mennek; az index és az olvasottság nem; importkor csak
// az érvényes ticketek maradnak.
@Test func packageCarriesTheProjectLog() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    let track = TrackStore(flushDelay: 60)
    let access = try store.trackAccess("proj", user: owner)
    let ticket = try #require(try track.perform(access.project, TrackRequest(action: "create", title: "Átvitt", text: "Szöveg"),
                                                rights: access.rights, members: access.members).ticket)
    _ = try track.perform(access.project, TrackRequest(action: "groupSave", group: TrackGroup(name: "csapat", members: ["owner"])),
                          rights: access.rights, members: access.members)
    track.flush()
    let log = root.appendingPathComponent("proj/.log")
    try Data("{}".utf8).write(to: log.appendingPathComponent("tickets/ROSSZ.json"))
    try Data(#"{"id":"masik"}"#.utf8).write(to: log.appendingPathComponent("tickets/hamis.json"))

    let zip = try store.exportPackage(project, options: PackageExportRequest(), user: owner, unlocks: [])
    let listed = try entries(zip)
    #expect(listed.contains("proj/.log/tickets/\(ticket.id).json") && listed.contains("proj/.log/groups.json"))
    #expect(!listed.contains { $0.contains("index.json") || $0.contains("/reads/") })
    let bytes = try Data(contentsOf: zip)
    try FileManager.default.removeItem(at: zip)

    let report = try store.uploadPackage(bytes, target: nil, user: owner, unlocks: [])
    let copy = try store.commitPackage(PackageCommit(token: report.token, name: "masolat"), user: owner, unlocks: [])
    let copied = root.appendingPathComponent(copy.url + "/.log")
    let names = try FileManager.default.contentsOfDirectory(atPath: copied.appendingPathComponent("tickets").path)
    #expect(names == ["\(ticket.id).json"])
    let fresh = TrackStore(flushDelay: 60)
    let copiedAccess = try store.trackAccess(copy.url, user: owner)
    let snapshot = try fresh.snapshot(copiedAccess.project, rights: copiedAccess.rights)
    #expect(snapshot.tickets.map(\.title) == ["Átvitt"] && snapshot.groups.map(\.name) == ["csapat"])
}

/// Több lap egy mappában, főlap-jelölés és lap nélküli almappa (csak fájlok): a csomag mindet viszi.
@Test func packageKeepsSheetsMainAndFileFolders() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["tobb"])
    _ = try store.open(project, user: owner)
    _ = try store.open(WorksheetPath(folder: ["tobb"], sheet: "Masik", main: false), user: owner, createOnly: true)
    _ = try store.manage(try store.sheetPath(["tobb", "Masik"]), operation: DocumentAction(scope: "sheet", action: "main"), user: owner, unlocks: [])
    try FileManager.default.createDirectory(at: root.appendingPathComponent("tobb/fajlok/melyebb"), withIntermediateDirectories: true)
    try Data("adat".utf8).write(to: root.appendingPathComponent("tobb/fajlok/adat.txt"))
    try Data("mely".utf8).write(to: root.appendingPathComponent("tobb/fajlok/melyebb/mely.txt"))

    let zip = try store.exportPackage(project, options: PackageExportRequest(), user: owner, unlocks: [])
    let listed = try entries(zip)
    #expect(listed.isSuperset(of: ["tobb/tobb.thnode", "tobb/Masik.thnode", "tobb/fajlok/adat.txt", "tobb/fajlok/melyebb/mely.txt"]))
    let bytes = try Data(contentsOf: zip)
    try FileManager.default.removeItem(at: zip)

    let report = try store.uploadPackage(bytes, target: nil, user: owner, unlocks: [])
    #expect(report.sheets == 2)
    let copy = try store.commitPackage(PackageCommit(token: report.token, name: "masolat2"), user: owner, unlocks: [])
    #expect(try store.sheetPath([copy.parts[0]]).sheet == "Masik")
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("masolat2/fajlok/adat.txt").path))
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("masolat2/fajlok/melyebb/mely.txt").path))
}

/// Lap nélküli projekt (csak fájlok és almappa): az exportja importálható, új lap nélküli projekt lesz belőle.
@Test func sheetlessProjectPackageRoundTrips() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let folder = root.appendingPathComponent("fajlok")
    try FileManager.default.createDirectory(at: folder.appendingPathComponent("al"), withIntermediateDirectories: true)
    try Data(#"{"owner":"owner","guestReadable":false}"#.utf8).write(to: folder.appendingPathComponent(".settings.json"))
    try Data("jegyzet".utf8).write(to: folder.appendingPathComponent("jegyzet.txt"))
    try Data("belso".utf8).write(to: folder.appendingPathComponent("al/belso.txt"))
    let zip = try store.exportPackage(try WorksheetPath(["fajlok"]), options: PackageExportRequest(), user: owner, unlocks: [])
    #expect(try entries(zip).isSuperset(of: ["fajlok/.settings.json", "fajlok/jegyzet.txt", "fajlok/al/belso.txt"]))
    let bytes = try Data(contentsOf: zip)
    try FileManager.default.removeItem(at: zip)

    let report = try store.uploadPackage(bytes, target: nil, user: owner, unlocks: [])
    #expect(report.name == "fajlok-2" && report.sheets == 0)
    let copy = try store.commitPackage(PackageCommit(token: report.token, name: "fajlok-2"), user: owner, unlocks: [])
    #expect(try String(contentsOf: root.appendingPathComponent("fajlok-2/jegyzet.txt"), encoding: .utf8) == "jegyzet")
    #expect(try String(contentsOf: root.appendingPathComponent("fajlok-2/al/belso.txt"), encoding: .utf8) == "belso")
    #expect(store.sheetlessProjects(user: owner, unlocks: []).map(\.path.url).contains(copy.url))
}

/// Navigációs oldal: a ZIP gyökerében `<Név>.html` (szkript nélküli, összecsukható fa relatív hivatkozásokkal) és
/// `<Név>.files/` a lapok képeivel; kérés nélkül nincs, importáláskor kimarad.
@Test func packageNavigationPageAndPictures() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["navi"])
    var board = try store.open(project, user: owner)
    board.nodes = [Idea(id: "a", text: "Doboz", position: Point(x: 0, y: 0))]
    _ = try store.update(project, worksheet: board, user: owner)
    _ = try store.open(try WorksheetPath(["navi", "al_lap"]), user: owner)
    try Data("jegyzet".utf8).write(to: root.appendingPathComponent("navi/al_lap/árvíz & <tűrő>.txt"))
    try FileManager.default.createDirectory(at: root.appendingPathComponent("navi/w.web/css"), withIntermediateDirectories: true)
    try Data("<title>web</title>".utf8).write(to: root.appendingPathComponent("navi/w.web/index.html"))
    try Data("body{}".utf8).write(to: root.appendingPathComponent("navi/w.web/css/a.css"))

    let plain = try store.exportPackage(project, options: PackageExportRequest(), user: owner, unlocks: [])
    #expect(!(try entries(plain)).contains { $0.hasPrefix("navi.") })
    try FileManager.default.removeItem(at: plain)

    let zip = try store.exportPackage(project, options: PackageExportRequest(navigation: true), user: owner, unlocks: [])
    let listed = try entries(zip)
    #expect(listed.isSuperset(of: ["navi.html", "navi.files/navi.svg", "navi.files/al_lap/al_lap.svg", "navi/navi.thnode", "navi/al_lap/al_lap.thnode"]))
    if PreviewRaster.available { #expect(listed.isSuperset(of: ["navi.files/navi.webp", "navi.files/al_lap/al_lap.webp"])) }
    let bytes = try Data(contentsOf: zip)
    let unpacked = root.appendingPathComponent("kibontva")
    try WebArchive.extractSafely(zip, into: unpacked, maximumEntries: 1000, maximumExtracted: 1 << 30, sizeMessage: "nagy")
    try? FileManager.default.removeItem(at: zip)
    let page = try String(contentsOf: unpacked.appendingPathComponent("navi.html"), encoding: .utf8)
    #expect(!page.contains("<script") && page.contains("<details class=\"folder\" open>"))
    #expect(page.contains("href=\"navi.files/navi.svg\"") && page.contains("href=\"navi.files/al_lap/al_lap.svg\""))
    #expect(page.contains("href=\"navi/al_lap/al_lap.thnode\"") && page.contains("href=\"navi/w.web/index.html\""))
    #expect(page.contains("href=\"navi/w.web/css/a.css\"") && page.contains("<details class=\"web\">"))
    // A fájlnév kódolva a címben, a felirat HTML-ként; az ékezet formája (összetett / felbontott) a fájlrendszertől függ
    // (macOS-en a ZIP is a felbontottat viszi), ezért a cím visszafejtve, egységes formában számít.
    let link = try #require(page.range(of: #"href="navi/al_lap/[^"]*\.txt">[^<]*</a>"#, options: .regularExpression).map { String(page[$0]) })
    let href = link.dropFirst(6).prefix { $0 != "\"" }
    #expect(href.removingPercentEncoding?.precomposedStringWithCanonicalMapping == "navi/al_lap/árvíz & <tűrő>.txt" && !href.contains(" "))
    #expect(link.precomposedStringWithCanonicalMapping.hasSuffix(">árvíz &amp; &lt;tűrő&gt;.txt</a>"))
    // A lapok és a fájlok száma (a .thnode lap, a .settings.json nem fájl): a .txt és a .web oldal két fájlja.
    #expect(!page.contains(".settings.json") && page.contains("2 munkalap · 3 fájl"))
    #expect(page.contains("src=\"navi.files/navi.webp\"") == PreviewRaster.available)
    let drawing = try String(contentsOf: unpacked.appendingPathComponent("navi.files/navi.svg"), encoding: .utf8)
    #expect(drawing.contains("<svg") && drawing.contains("Doboz"))

    // Visszaimportálva a navigációs oldal és a képek nem kerülnek a projektbe.
    let report = try store.uploadPackage(bytes, target: nil, user: owner, unlocks: [])
    #expect(report.name == "navi-2" && report.sheets == 2)
    let copy = try store.commitPackage(PackageCommit(token: report.token, name: "navi-masolat"), user: owner, unlocks: [])
    #expect(try store.load(copy, user: owner).nodes.map(\.id) == ["a"])
    let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("navi-masolat").path)
    #expect(names.contains("w.web") && names.contains("al_lap") && !names.contains { $0.hasSuffix(".html") || $0.hasSuffix(".files") || $0.hasSuffix(".svg") })
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("navi.html").path))
}
