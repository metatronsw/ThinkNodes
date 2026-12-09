import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Laplinkes előnézet-dobozok: a céllap egyetlen bélyegképe (16 : 10, WebP) az előnézeti és a letöltött SVG-ben; a doboz
// a képelem `slice` igazításával vágja.

@Test func linkedSheetThumbnailsAreEmbedded() throws {
    guard PreviewRaster.available else { return }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-thumbs-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["proj"]), child = try WorksheetPath(["proj", "masik"]), other = try WorksheetPath(["titok"])
    var main = try store.open(project, user: admin)
    var linked = try store.open(child, user: admin)
    _ = try store.open(other, user: admin)
    linked.nodes = [Idea(id: "a", text: "Belső doboz", position: Point(x: 0, y: 0))]
    linked = try store.update(child, worksheet: linked, user: admin)
    // Egy azonos projektbeli céllap két, más arányú dobozban (egy bélyegkép), és egy másik (belső) projektbeli céllap.
    var wide = Idea(id: "same", text: "Másik", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "masik"))
    wide.width = 320; wide.height = 180
    var tall = Idea(id: "tall", text: "Másik", position: Point(x: 0, y: 300), link: NodeLink(kind: .sheet, target: "masik"))
    tall.width = 150; tall.height = 300
    main.nodes = [wide, tall, Idea(id: "foreign", text: "Titok", position: Point(x: 400, y: 0), link: NodeLink(kind: .sheet, target: "/titok"))]
    main = try store.update(project, worksheet: main, user: admin)

    let svg = try store.preview(project, user: admin)
    // A projekten belüli céllap képe beágyazva; a másik projekté nem (a gyorsítótárazott rajzot minden olvasó kapja).
    #expect(svg.contains("href=\"data:image/webp;base64,"))
    #expect(!svg.contains("href=\"/api/thumbnail/proj/masik\""))
    #expect(svg.contains("href=\"/api/thumbnail/titok\""))
    #expect(svg.components(separatedBy: "href=\"data:image/webp;base64,").count == 3)
    let thumbs = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("proj/masik").path).filter { $0.contains(".thumb") }.sorted()
    #expect(thumbs == [".masik.preview.thumb.webp"])
    let thumb = root.appendingPathComponent("proj/masik").appendingPathComponent(".masik.preview.thumb.webp")
    let bytes = try Data(contentsOf: thumb)
    #expect(String(decoding: bytes.prefix(4), as: UTF8.self) == "RIFF" && bytes.count < 300_000)
    let made = try #require(try thumb.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)

    // Változatlan céllapnál a gyorsítótár marad (nincs új bélyegkép); a céllap változása után újrakészül.
    let again = try store.preview(project, user: admin)
    #expect(again == svg)
    Thread.sleep(forTimeInterval: 1.1)
    linked.nodes.append(Idea(id: "b", text: "Új doboz", position: Point(x: 200, y: 100)))
    linked = try store.update(child, worksheet: linked, user: admin)
    _ = try store.preview(project, user: admin)
    var fresh = thumb
    fresh.removeAllCachedResourceValues()
    let remade = try #require(try fresh.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
    #expect(remade > made)

    // Letöltés: a kérő által olvasható céllapok mind (a másik projekté is).
    let embedded = store.linkThumbnails(project, sheet: main, user: admin, unlocks: [], mode: nil)
    #expect(Set(embedded.keys) == ["/api/thumbnail/proj/masik", "/api/thumbnail/titok"])
    #expect(embedded.values.allSatisfy { $0.hasPrefix("data:image/webp;base64,") })
}

@Test func linkThumbsAreReplacedByAddress() {
    // A cím szerinti csere: csak az ismert cím cserélődik, a doboz méretétől függetlenül.
    let svg = #"<image href="/api/thumbnail/a" x="-1" y="-1" width="320" height="180"/><image href="/api/thumbnail/a" x="-1" y="-1" width="150" height="300"/><image href="/api/thumbnail/b" x="0" y="0" width="10" height="10"/>"#
    let result = PreviewRaster.replaceLinkThumbs(svg, images: ["/api/thumbnail/a": "data:a"])
    #expect(result == #"<image href="data:a" x="-1" y="-1" width="320" height="180"/><image href="data:a" x="-1" y="-1" width="150" height="300"/><image href="/api/thumbnail/b" x="0" y="0" width="10" height="10"/>"#)
}

/// Az előnézeti rajz 16 : 10-es: a rövidebb irány bővül, a vászon háttere a bővített területet is kitölti.
@Test func previewDrawingIsSixteenByTen() throws {
    let sheet = Worksheet(title: "Magas", nodes: [Idea(id: "a", text: "Fent", position: Point(x: 0, y: 0)), Idea(id: "b", text: "Lent", position: Point(x: 0, y: 1200))])
    let svg = boardSVG(sheet, aspect: PreviewRaster.aspect)
    let range = try #require(svg.range(of: #"viewBox="[^"]*""#, options: .regularExpression))
    let numbers = svg[range].dropFirst(9).dropLast().split(separator: " ").compactMap { Double($0) }
    #expect(numbers.count == 4 && abs(numbers[2] / numbers[3] - 1.6) < 0.01)
}

/// A szerkesztett lap bélyegképe a szünet után készül el (`scheduleThumbnail`); addig a lekérés a meglévőt adja, nem
/// konvertál újra.
@Test func editedSheetThumbnailIsMadeAfterThePause() throws {
    guard PreviewRaster.available else { return }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-pause-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    var sheet = try store.open(try WorksheetPath(["proj"]), user: admin)
    let path = try store.sheetPath(["proj"])
    var thumb = try #require(try store.thumbnail(path, user: admin))
    func made() throws -> Date {
        thumb.removeAllCachedResourceValues()
        return try #require(try thumb.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
    }
    let first = try made()
    Thread.sleep(forTimeInterval: 1.1)
    sheet.nodes.append(Idea(id: "uj", text: "Új doboz", position: Point(x: 300, y: 200)))
    sheet = try store.update(path, worksheet: sheet, user: admin)
    store.scheduleThumbnail(path, after: 0.5)
    _ = try store.thumbnail(path, user: admin)
    Thread.sleep(forTimeInterval: 0.3)
    #expect(try made() == first)
    // A szünet után a háttérben készül (teljes tesztterhelésnél a konvertálások sorára is várhat).
    let deadline = Date().addingTimeInterval(20)
    while try made() <= first, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
    #expect(try made() > first)
}

/// A projekt saját képe: a projekt mappájának képéből átméretezett önálló másolat (a forrás törlése után is megmarad);
/// „automatikus” választásnál törlődik.
@Test func projectPictureIsAnIndependentScaledCopy() throws {
    guard PreviewRaster.available else { return }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-picture-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    // Szándékosan más arányú (magas) kép.
    let source = root.appendingPathComponent("proj/kep.svg")
    try Data(##"<svg xmlns="http://www.w3.org/2000/svg" width="100" height="300"><rect width="100" height="300" fill="#3366cc"/></svg>"##.utf8).write(to: source)
    #expect(store.projectPictureSources("proj", user: admin, unlocks: []) == ["kep.svg"])
    #expect(try store.projectPicture("proj", user: admin, unlocks: []) == nil)
    try store.setProjectPicture("proj", file: "kep.svg", user: admin, unlocks: [])
    let picture = try #require(try store.projectPicture("proj", user: admin, unlocks: []))
    #expect(String(decoding: try Data(contentsOf: picture).prefix(4), as: UTF8.self) == "RIFF")
    #expect(store.projectPictureDate("proj") != nil)
    try FileManager.default.removeItem(at: source)
    #expect(try store.projectPicture("proj", user: admin, unlocks: []) != nil)
    #expect(throws: Abort.self) { try store.setProjectPicture("proj", file: "hianyzo.png", user: admin, unlocks: []) }
    try store.setProjectPicture("proj", file: nil, user: admin, unlocks: [])
    #expect(try store.projectPicture("proj", user: admin, unlocks: []) == nil)
}

/// A lap bélyegképe csak akkor frissül, ha a lapon senki nincs bent: amíg a szoba foglalt, a várakozó kép nem készül el
/// (a szünet után sem); a szoba kiürülésekor (`flushThumbnail`) azonnal elkészül, és a kártyát mutató oldalak jelzést kapnak.
@Test func thumbnailWaitsUntilEveryoneLeft() throws {
    guard PreviewRaster.available else { return }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-leave-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    var sheet = try store.open(try WorksheetPath(["proj"]), user: admin)
    let path = try store.sheetPath(["proj"])
    _ = try store.thumbnail(path, user: admin)
    let first = store.thumbnailStamp(path)
    let notified = Locked<[String]>([])
    store.thumbnailMade = { path in notified.withLock { $0.append(path.url) } }
    let occupied = Locked(true)
    store.sheetOccupied = { _ in occupied.withLock { $0 } }
    Thread.sleep(forTimeInterval: 1.1)
    sheet.nodes.append(Idea(id: "uj", text: "Új doboz", position: Point(x: 300, y: 200)))
    sheet = try store.update(path, worksheet: sheet, user: admin)
    // Bent ülő felhasználó mellett a szünet lejárta sem frissít; a lekérés is a régi képet adja.
    store.scheduleThumbnail(path, after: 0.05)
    Thread.sleep(forTimeInterval: 0.5)
    _ = try store.thumbnail(path, user: admin)
    #expect(store.thumbnailStamp(path) == first)
    #expect(notified.withLock { $0 }.isEmpty)
    // Az utolsó is kilépett: azonnal elkészül.
    occupied.withLock { $0 = false }
    store.flushThumbnail(path.url)
    #expect(store.thumbnailStamp(path) > first)
    #expect(notified.withLock { $0 } == [path.url])
    // Nincs várakozó kép: a kiürülés nem rajzol újra.
    let second = store.thumbnailStamp(path)
    store.flushThumbnail(path.url)
    #expect(store.thumbnailStamp(path) == second)
    // Sürgős kép (új vagy törölt .web pillanatkép): bent ülő felhasználó mellett is elkészül, és az utána jövő szokásos
    // mentés nem halasztja el (docs/web-kepek-plan.md).
    occupied.withLock { $0 = true }
    Thread.sleep(forTimeInterval: 1.1)
    sheet.nodes.append(Idea(id: "masik", text: "Másik doboz", position: Point(x: -300, y: 200)))
    sheet = try store.update(path, worksheet: sheet, user: admin)
    store.scheduleThumbnail(path, after: 0.05, urgent: true)
    store.scheduleThumbnail(path)
    // A háttérsor (utility) terhelt gépen (párhuzamos tesztek) akár 10–15 mp-et is késhet: legfeljebb 30 mp-ig vár.
    for _ in 0..<300 where store.thumbnailStamp(path) <= second { Thread.sleep(forTimeInterval: 0.1) }
    #expect(store.thumbnailStamp(path) > second)
}

/// Elavult kép, várakozó készítés nélkül (pl. mentés nélküli látogatás, vagy a kép a mentés idejéről), és a kártyát még a
/// kilépés feldolgozása előtt kérik (a lapról az oldaltérképre lépve): a kép a szoba kiürülésekor elkészül, a kártyát
/// mutató oldalak jelzést kapnak – eddig ilyenkor sosem készült újra, a kártya az újratöltésig a régit mutatta (2026-12-09).
@Test func staleThumbnailAskedWhileOccupiedIsMadeOnLeave() async throws {
    guard PreviewRaster.available else { return }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-stale-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    var sheet = try store.open(try WorksheetPath(["proj"]), user: admin)
    let path = try store.sheetPath(["proj"])
    _ = try store.thumbnail(path, user: admin)
    let first = store.thumbnailStamp(path)
    let notified = Locked<[String]>([])
    store.thumbnailMade = { path in notified.withLock { $0.append(path.url) } }
    let occupied = Locked(true)
    store.sheetOccupied = { _ in occupied.withLock { $0 } }
    try await Task.sleep(for: .milliseconds(1100))
    // Mentés `scheduleThumbnail` nélkül: a kép elavult, de nincs várakozó készítés.
    sheet.nodes.append(Idea(id: "uj", text: "Új doboz", position: Point(x: 300, y: 200)))
    sheet = try store.update(path, worksheet: sheet, user: admin)
    guard case .ready = try store.thumbnailState(path, user: admin) else { Issue.record("a meglévő képet adja"); return }
    #expect(store.thumbnailStamp(path) == first)
    occupied.withLock { $0 = false }
    store.flushThumbnail(path.url)
    #expect(store.thumbnailStamp(path) > first)
    #expect(notified.withLock { $0 } == [path.url])
}
