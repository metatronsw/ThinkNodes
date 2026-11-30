import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Laplinkes előnézet-dobozok: a céllap bélyegképe (a doboz arányára vágva, 512 px, WebP 75%) az előnézeti és a letöltött SVG-ben.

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
    // Egy azonos projektbeli céllap két, más arányú dobozban (két bélyegkép), és egy másik (belső) projektbeli céllap.
    var wide = Idea(id: "same", text: "Másik", position: Point(x: 0, y: 0), link: NodeLink(kind: .sheet, target: "masik"))
    wide.width = 320; wide.height = 180
    var tall = Idea(id: "tall", text: "Másik", position: Point(x: 0, y: 300), link: NodeLink(kind: .sheet, target: "masik"))
    tall.width = 150; tall.height = 300
    main.nodes = [wide, tall, Idea(id: "foreign", text: "Titok", position: Point(x: 400, y: 0), link: NodeLink(kind: .sheet, target: "/titok"))]
    main = try store.update(project, worksheet: main, user: admin)

    guard case .drawing(let svg) = try store.preview(project, user: admin) else { Issue.record("rajz várható"); return }
    // A projekten belüli céllap képe beágyazva; a másik projekté nem (a gyorsítótárazott rajzot minden olvasó kapja).
    #expect(svg.contains("href=\"data:image/webp;base64,"))
    #expect(!svg.contains("href=\"/api/preview/proj/masik?fill=1\""))
    #expect(svg.contains("href=\"/api/preview/titok?fill=1\""))
    #expect(svg.components(separatedBy: "href=\"data:image/webp;base64,").count == 3)
    let thumbs = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("proj/masik").path).filter { $0.contains(".thumb-") }.sorted()
    #expect(thumbs == [".masik.preview.thumb-256x512.webp", ".masik.preview.thumb-512x279.webp"])
    let thumb = root.appendingPathComponent("proj/masik").appendingPathComponent(".masik.preview.thumb-512x279.webp")
    let bytes = try Data(contentsOf: thumb)
    #expect(String(decoding: bytes.prefix(4), as: UTF8.self) == "RIFF" && bytes.count < 300_000)
    let made = try #require(try thumb.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)

    // Változatlan céllapnál a gyorsítótár marad (nincs új bélyegkép); a céllap változása után újrakészül.
    guard case .drawing(let again) = try store.preview(project, user: admin) else { return }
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
    #expect(Set(embedded.keys) == ["/api/preview/proj/masik?fill=1|512x279", "/api/preview/proj/masik?fill=1|256x512", "/api/preview/titok?fill=1|512x235"])
    #expect(embedded.values.allSatisfy { $0.hasPrefix("data:image/webp;base64,") })
}

@Test func thumbnailSizeFollowsTheBoxInBands() {
    #expect(PreviewRaster.thumbnailSize(width: 320, height: 180) == (512, 279))
    #expect(PreviewRaster.thumbnailSize(width: 330, height: 180) == (512, 279))  // kis eltérés: ugyanaz a sáv
    #expect(PreviewRaster.thumbnailSize(width: 150, height: 300) == (256, 512))
    #expect(PreviewRaster.thumbnailSize(width: 100, height: 100) == (512, 512))
    #expect(PreviewRaster.thumbnailSize(width: 5000, height: 10) == (512, 64))   // legfeljebb 8 : 1
    // Dobozonkénti csere: a kép mérete a képelemből, csak az ismert cím és sáv cserélődik.
    let svg = #"<image href="/api/preview/a?fill=1" x="-1" y="-1" width="320" height="180"/><image href="/api/preview/a?fill=1" x="-1" y="-1" width="150" height="300"/><image href="/api/preview/b?fill=1" x="0" y="0" width="10" height="10"/>"#
    let result = PreviewRaster.replaceLinkThumbs(svg, images: ["/api/preview/a?fill=1|512x279": "data:wide", "/api/preview/a?fill=1|256x512": "data:tall"])
    #expect(result == #"<image href="data:wide" x="-1" y="-1" width="320" height="180"/><image href="data:tall" x="-1" y="-1" width="150" height="300"/><image href="/api/preview/b?fill=1" x="0" y="0" width="10" height="10"/>"#)
}
