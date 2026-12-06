import Foundation
import Testing
@testable import ThinkCore

/// Külső webbetűk tükrözése a .web-be (WebFonts): a betűkészlet-stíluslap és a betűfájlok a `_betuk/` mappába kerülnek,
/// a HTML és a CSS hivatkozásai a helyi másolatra mutatnak (az almappában `../`-vel); ami nem tölthető le, marad.
@Test func webFontsAreMirroredIntoTheWebFolder() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-fonts-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let site = root.appendingPathComponent("oldal.web")
    try FileManager.default.createDirectory(at: site.appendingPathComponent("css"), withIntermediateDirectories: true)
    let html = #"<link rel="preconnect" href="https://fonts.googleapis.com"><link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;700&amp;display=swap" rel="stylesheet"><img src="https://example.com/kep.png">"#
    try Data(html.utf8).write(to: site.appendingPathComponent("index.html"))
    let css = #"@font-face { font-family: X; src: url("https://cdn.example.com/x.woff2") format("woff2"), url(https://cdn.example.com/hiba.woff); } body { background: url(https://example.com/h.png); }"#
    try Data(css.utf8).write(to: site.appendingPathComponent("css/style.css"))
    let font = Data("wOF2".utf8) + Data(repeating: 1, count: 100)
    let count = await WebFonts.mirror(in: site) { url, _, _ in
        switch url.absoluteString {
        case "https://fonts.googleapis.com/css2?family=Inter:wght@400;700&display=swap":
            return Data("@font-face { font-family: Inter; src: url(https://fonts.gstatic.com/s/inter/v1/a.woff2) format('woff2'); }".utf8)
        case "https://fonts.gstatic.com/s/inter/v1/a.woff2", "https://cdn.example.com/x.woff2": return font
        case "https://cdn.example.com/hiba.woff": return Data("<html>404</html>".utf8)
        default: return nil
        }
    }
    #expect(count == 3)
    let page = try String(contentsOf: site.appendingPathComponent("index.html"), encoding: .utf8)
    #expect(page.contains(#"href="_betuk/"#) && !page.contains("css2?family") && page.contains(#"href="https://fonts.googleapis.com""#))
    #expect(page.contains("https://example.com/kep.png"))
    let style = try String(contentsOf: site.appendingPathComponent("css/style.css"), encoding: .utf8)
    #expect(style.contains(#"url("../_betuk/"#) && style.contains("https://cdn.example.com/hiba.woff") && style.contains("https://example.com/h.png"))
    let mirrored = try FileManager.default.contentsOfDirectory(atPath: site.appendingPathComponent("_betuk").path)
    #expect(mirrored.filter { $0.hasSuffix(".woff2") }.count == 2 && mirrored.filter { $0.hasSuffix(".css") }.count == 1)
    let sheet = try #require(mirrored.first { $0.hasSuffix(".css") })
    let stored = try String(contentsOf: site.appendingPathComponent("_betuk/" + sheet), encoding: .utf8)
    #expect(!stored.contains("gstatic") && stored.contains(".woff2)"))
    // Másodszor nincs mit tükrözni.
    #expect(await WebFonts.mirror(in: site) { _, _, _ in nil } == 0)
}
