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

/// A bélyegképen olvashatatlanul apró szöveg kimarad (PreviewRaster.withoutSmallText): a döntés a kész képen mért
/// betűméretből születik (betűméret × a rajz kicsinyítése × a csoportok nagyítása), soronként.
@Test func thumbnailDropsUnreadableText() {
    // 4000 egység széles rajz 400 képpontra: a kicsinyítés 0,1 (16-os betű 1,6, 32-es 3,2, 50-es 5 képpont).
    func sheet(_ body: String, width: Int = 4000) -> String {
        #"<svg xmlns="http://www.w3.org/2000/svg" class="canvas passive-canvas" width="\#(width)" height="\#(width * 5 / 8)" viewBox="-100 -50 \#(width) \#(width * 5 / 8)"><title>Lap</title>"# + body + "</svg>"
    }
    // A szöveg nélküli rajz (a helyükön álló halvány sávok nélkül; azokat a végén külön nézzük).
    func raw(_ svg: String) -> String { String(decoding: PreviewRaster.withoutSmallText(Data(svg.utf8)), as: UTF8.self) }
    func strip(_ svg: String) -> String { raw(svg).replacingOccurrences(of: #"<g class="greeking"[^>]*>(<rect[^>]*/>)*</g>"#, with: "", options: .regularExpression) }
    let box = #"<g class="node"><rect class="node-surface" width="200" height="80"/>"#
    // Apró szöveg: az egész elem kimarad, a doboz marad.
    #expect(strip(sheet(box + #"<text class="node-text"><tspan x="0" y="5" font-size="16.000" font-weight="400">apró</tspan></text></g>"#)) == sheet(box + "</g>"))
    // Nagy betű marad; félkövérnél a határ 3, normálnál 4 képpont.
    let large = sheet(box + #"<text><tspan x="0" y="5" font-size="50">Nagy cím</tspan></text></g>"#)
    #expect(strip(large) == large)
    let bold = sheet(#"<text font-size="32" font-weight="600"><tspan x="0" y="5">Félkövér</tspan></text>"#)
    #expect(strip(bold) == bold)
    #expect(strip(sheet(#"<text font-size="32" font-weight="400"><tspan x="0" y="5">Normál</tspan></text><rect/>"#)) == sheet("<rect/>"))
    // Címsor és törzsszöveg egy dobozban: a címsor marad, az apró sorok (a beágyazott kiemeléssel együtt) kimaradnak.
    let mixed = #"<text class="node-text"><tspan x="0" y="-20" font-size="44.800" font-weight="700">Címsor</tspan>"#
        + #"<tspan x="0" y="5" font-size="16.000" font-weight="400"><tspan font-weight="700">apró</tspan> sor</tspan>"#
        + #"<tspan x="0" y="27" font-size="16.000" font-weight="400">másik sor</tspan></text>"#
    #expect(strip(sheet(mixed)) == sheet(#"<text class="node-text"><tspan x="0" y="-20" font-size="44.800" font-weight="700">Címsor</tspan></text>"#))
    // Saját hely (x és y) nélküli sor a megmaradó elemben nem hagyható el (a következő sor helye tőle függhet).
    let flowing = sheet(#"<text y="20" font-size="50"><tspan x="0">Cím</tspan><tspan x="0" font-size="10">folytatás</tspan></text>"#)
    #expect(strip(flowing) == flowing)
    // Szöveg `tspan` nélkül és örökölt betűméret; a csoport nagyítása is számít (16 × 3 × 0,1 = 4,8 képpont).
    #expect(strip(sheet(#"<g font-size="11"><text>cella</text><text font-weight="700">fej</text></g>"#)) == sheet(#"<g font-size="11"></g>"#))
    let zoomed = sheet(#"<g transform="translate(5 5) scale(3)"><text font-size="16">nagyított</text></g>"#)
    #expect(strip(zoomed) == zoomed)
    #expect(strip(sheet(#"<svg x="0" y="0" width="100" height="100" viewBox="0 0 1000 1000"><text font-size="200">kicsinyített</text></svg>"#))
            == sheet(#"<svg x="0" y="0" width="100" height="100" viewBox="0 0 1000 1000"></svg>"#))
    // Kis lapon (1000 egység: a 16-os betű 6,4 képpont) semmi nem változik; az üres szövegelem kimarad.
    let near = sheet(box + #"<text class="node-text"><tspan x="0" y="5" font-size="16.000">olvasható</tspan></text></g>"#, width: 1000)
    #expect(strip(near) == near)
    #expect(strip(sheet(#"<text class="node-text"></text><rect/>"#, width: 1000)) == sheet("<rect/>", width: 1000))
    // Idegen SVG (nem a rajzolónké) változatlan: ott a betűméret stíluslapból is jöhet.
    let foreign = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 4000 2500"><text font-size="16">idegen</text></svg>"#
    #expect(strip(foreign) == foreign)
    // Megjegyzés és idézőjelben álló `>` nem zavarja meg az olvasót.
    #expect(strip(sheet(#"<!-- a > b --><g aria-label="a > b"><text font-size="16">apró</text></g>"#)) == sheet(#"<!-- a > b --><g aria-label="a > b"></g>"#))
    // Az elhagyott sor helyén halvány sáv a sor színével: szélessége a betűk száma × 0,52 × betűméret (félkövérnél
    // 0,58), magassága a betűméret 0,45-szöröse, az alapvonal fölött; az igazítás (középre, jobbra) szerint áll.
    let greek = #"<g class="greeking" opacity="0.4">"#
    #expect(raw(sheet(box + ##"<text class="node-text"><tspan x="0" y="5" font-size="16.000" font-weight="400" fill="#123456">apró</tspan></text></g>"##))
            .contains(greek + ##"<rect x="0" y="-3.8" width="33.3" height="7.2" rx="3.6" fill="#123456"/></g>"##))
    let centred = raw(sheet(##"<text fill="#fff" text-anchor="middle"><tspan x="100" y="5" font-size="16">abcd</tspan><tspan x="100" y="27" font-size="16" font-weight="700">ab</tspan></text>"##))
    #expect(centred.contains(##"<rect x="83.4" y="-3.8" width="33.3" height="7.2" rx="3.6" fill="#fff"/><rect x="90.7" y="18.2" width="18.6" height="7.2" rx="3.6" fill="#fff"/>"##))
    // Vegyes elemben csak az elhagyott sorok kapnak sávot (az elem után), a megmaradó címsor nem.
    let kept = raw(sheet(mixed))
    #expect(kept.components(separatedBy: "<rect").count - 1 == 2 && kept.contains("Címsor</tspan></text>" + greek))
    // A szöveg saját forgatása a sávok csoportjára kerül; a tspan nélküli szöveg helye az elem x / y-ja.
    #expect(raw(sheet(#"<text x="10" y="20" font-size="16" transform="rotate(30)">felirat</text>"#))
            .contains(##"<g class="greeking" opacity="0.4" transform="rotate(30)"><rect x="10" y="11.2" width="58.2" height="7.2" rx="3.6" fill="#000"/></g>"##))
}

/// Valódi lapon: nagy, kizoomolt lap bélyegképén a törzsszöveg kimarad, a dobozok és a vonalak megmaradnak; a nagy
/// betűs cím megmarad. Ugyanaz a doboz kis lapon megtartja a szövegét.
@Test func thumbnailTextFollowsTheZoomOfTheSheet() {
    func texts(_ svg: String) -> Int { svg.components(separatedBy: "<tspan").count - 1 }
    func surfaces(_ svg: String) -> Int { svg.components(separatedBy: "node-surface").count - 1 }
    func strip(_ svg: String) -> String { String(decoding: PreviewRaster.withoutSmallText(Data(svg.utf8)), as: UTF8.self) }
    var nodes: [Idea] = []
    for i in 0..<120 { nodes.append(Idea(id: "n\(i)", text: "Doboz \(i)", position: Point(x: Double(i % 12) * 400, y: Double(i / 12) * 300))) }
    var title = Idea(id: "cim", text: "Nagy cím", position: Point(x: 2000, y: -600), width: 1600, height: 300)
    title.fontSize = 160
    let far = boardSVG(Worksheet(title: "Távoli", nodes: nodes + [title]), aspect: PreviewRaster.aspect)
    let farThumb = strip(far)
    #expect(texts(far) >= 121)
    #expect(texts(farThumb) == 1 && farThumb.contains("Nagy cím") && !farThumb.contains("Doboz 7<"))
    #expect(surfaces(farThumb) == surfaces(far))
    let near = boardSVG(Worksheet(title: "Közeli", nodes: Array(nodes.prefix(3))), aspect: PreviewRaster.aspect)
    #expect(strip(near) == near)
}

/// Nagy lapon a szűrő maga gyors, és a bélyegkép szöveg nélkül készül (a mért időket kiírja).
@Test func largeSheetThumbnailSkipsItsText() throws {
    var nodes: [Idea] = [], edges: [Connection] = []
    for i in 0..<1000 {
        nodes.append(Idea(id: "n\(i)", text: "# Doboz \(i)\n\nterv állapot vázlat réteg szerver", position: Point(x: Double(i % 40) * 280, y: Double(i / 40) * 200), width: 230, height: 110))
        if i > 0 { edges.append(Connection(id: "e\(i)", source: "n\(i - 1)", target: ConnectionTarget(node: "n\(i)"))) }
    }
    let svg = Data(boardSVG(Worksheet(title: "Nagy", nodes: nodes, edges: edges), aspect: PreviewRaster.aspect).utf8)
    let clock = ContinuousClock()
    var stripped = Data()
    let filter = clock.measure { stripped = PreviewRaster.withoutSmallText(svg) }
    print("bélyegkép-szűrő: \(svg.count / 1024) KB → \(stripped.count / 1024) KB, \(filter)")
    #expect(filter < .seconds(2))
    #expect(!String(decoding: stripped, as: UTF8.self).contains("<tspan"))
    guard PreviewRaster.available else { return }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-thumbtext-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("lap.svg"), target = folder.appendingPathComponent("lap.webp")
    try svg.write(to: source)
    var made = false
    let whole = clock.measure { made = PreviewRaster.thumbnail(source: source, to: target) }
    print("bélyegkép 1000 dobozból: \(whole)")
    #expect(made && whole < .seconds(10))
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
    // A szünet után a háttérben készül. Teljes tesztterhelésnél a konvertálások közös sorára (PreviewRaster.slots: 2
    // hely a folyamat minden tesztjének) és a CPU-ra is várhat: a nagy lapos teljesítménytesztek mellett 20 mp nem volt
    // elég, ezért a felső korlát bő; üresjáratban a kép ~1 mp alatt kész, a ciklus akkor kilép.
    let deadline = Date().addingTimeInterval(90)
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

/// A képdobozok képei beágyazva kerülnek az előnézetbe (a bélyegkép forrása): a JPEG is, amelynek a címe a rajzban a
/// megjelenítési változaté (`&display=1`), és az 1,5 MB-nál nagyobb fotó is, kisebb méretszinttel.
@Test func picturesAreEmbeddedInThePreview() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-pictures-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["proj"])
    var sheet = try store.open(project, user: admin)
    let folder = root.appendingPathComponent("proj")
    let small = Data([0xFF, 0xD8, 0xFF, 0xD9])
    // A vászon képfájlja `<azonosító>.<kiterjesztés>` nevű.
    let smallName = UUID().uuidString.lowercased() + ".jpg", bigName = UUID().uuidString.lowercased() + ".jpg"
    try small.write(to: folder.appendingPathComponent(smallName))
    var names = [smallName]
    // Nagy fotó: zajból készült BMP, a `sips` alakítja JPEG-gé.
    let sips = "/usr/bin/sips", big = folder.appendingPathComponent(bigName)
    if DisplayImage.scaler != "none", FileManager.default.isExecutableFile(atPath: sips) {
        let side = 1800
        func little(_ value: Int) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
        let pixels: Int = side * side * 3
        var bytes: [UInt8] = Array("BM".utf8)
        for value: Int in [54 + pixels, 0, 54, 40, side, side] { bytes.append(contentsOf: little(value)) }
        bytes.append(contentsOf: [1, 0, 24, 0] as [UInt8])
        for value: Int in [0, pixels, 2835, 2835, 0, 0] { bytes.append(contentsOf: little(value)) }
        var seed: UInt32 = 7
        for _ in 0..<pixels { seed = seed &* 1_664_525 &+ 1_013_904_223; bytes.append(UInt8(truncatingIfNeeded: seed >> 24)) }
        let source = root.appendingPathComponent("zaj.bmp")
        try Data(bytes).write(to: source)
        #expect(PreviewRaster.run(sips, ["-s", "format", "jpeg", "-s", "formatOptions", "90", source.path, "--out", big.path]))
        #expect(try #require(try big.resourceValues(forKeys: [.fileSizeKey]).fileSize) > 1_500_000)
        names.append(bigName)
    }
    sheet.nodes = names.enumerated().map { index, name in
        Idea(id: "k\(index)", type: "image", file: CanvasFile(asset: name), position: Point(x: Double(index) * 300, y: 0))
    }
    _ = try store.update(project, worksheet: sheet, user: admin)
    let svg = try store.preview(project, user: admin)
    #expect(svg.contains("href=\"data:image/jpeg;base64," + small.base64EncodedString() + "\""))
    #expect(!svg.contains("<image href=\"/api/attachment"))
    #expect(svg.components(separatedBy: "<image href=\"data:image/jpeg;base64,").count == names.count + 1)
    #expect(svg.utf8.count < 3_000_000)
    // A kimenet mérete dönti el a szintet: a legkisebb, amely a kép látszó méretét eléri.
    guard names.count == 2, let info = DisplayImage.prepare(big, root: root), let ready = DisplayImage.ready(big, root: root) else { return }
    let box = try #require(try store.load(project, user: admin).nodes.first { $0.id == "k1" })
    let side = max(box.width, box.height)
    func picture(_ level: Int) throws -> String { try Data(contentsOf: ready.folder.appendingPathComponent("\(level).\(info.ext)")).base64EncodedString() }
    #expect(info.levels.contains(64) && info.levels.contains(512))
    #expect(try store.preview(project, user: admin, detail: .scaled(60 / side, area: nil)).contains(picture(64)))
    #expect(try store.preview(project, user: admin, detail: .scaled(300 / side, area: nil)).contains(picture(512)))
    // A megadott területen kívüli doboz képe kimarad.
    let left = PictureDetail.Area(left: -100, top: -100, right: 100, bottom: 100)
    let cropped = try store.preview(project, user: admin, detail: .scaled(60 / side, area: left))
    #expect(try !cropped.contains(picture(64)) && cropped.contains(small.base64EncodedString()))
    // A tárolt rajz (a bélyegképé) a 400 képpontos mérethez illő szintet kapja, és a többi kérés nem írja felül.
    let stored = try store.preview(project, user: admin, detail: .stored)
    let scale = PictureDetail.stored.scale(drawing: stored)
    let level = try #require(info.levels.sorted().first { Double($0) >= side * scale })
    #expect(try stored.contains(picture(level)))
    let file = folder.appendingPathComponent(".proj.preview.svg")
    #expect(try String(contentsOf: file, encoding: .utf8) == stored)
    _ = try store.preview(project, user: admin)
    #expect(try String(contentsOf: file, encoding: .utf8) == stored)
}

/// A szükséges képméret: a dobozt kitöltő (levágott) kép hosszabbik oldala, és a rajz képpontaránya a kimenet keretéből.
@Test func pictureDetailFollowsTheShownSize() {
    let info = DisplayImage.Info(width: 4000, height: 3000, alpha: false, levels: [64, 128], ext: "jpg", full: false, scaler: "vips")
    #expect(DisplayImage.wanted(info, width: 400, height: 300) == 400)
    // Négyzetes doboz: a magasság szerint tölt ki, a széle levágva.
    #expect(DisplayImage.wanted(info, width: 300, height: 300) == 400)
    #expect(DisplayImage.wanted(info, width: .infinity, height: 1) == 0)
    let svg = "<svg width=\"1600\" height=\"1000\" viewBox=\"-800 -500 1600 1000\"><title>x</title><svg viewBox=\"0 0 1 1\"/></svg>"
    #expect(PictureDetail.stored.scale(drawing: svg) == 0.25)
    #expect(PictureDetail.fitted(width: 1600, height: 500).scale(drawing: svg) == 0.5)
    #expect(PictureDetail.document.scale(drawing: svg) == 2)
    #expect(PictureDetail.stored.scale(drawing: "<svg>") == 1)
}
