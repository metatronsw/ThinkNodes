import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// YouTube-doboz (YouTube.swift, Public/youtube.js): felismerés, a bélyegkép tárolása a lap mappájában, önálló SVG.

/// Közös esetek: Tests/Fixtures/youtube.json (kliensoldali párja: Tests/Editor/youtube.mjs).
@Test func youtubeLinksMatchSharedFixtures() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/youtube.json")
    struct Case: Decodable { let url: String; let id: String? }
    let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: fixture))
    #expect(cases.count >= 15)
    for item in cases { #expect(YouTube.videoID(item.url) == item.id, "\(item.url)") }
    #expect(YouTube.thumbSize(width: 320, height: 180) == "mq" && YouTube.thumbSize(width: 321, height: 180) == "max")
    #expect(YouTube.sources(id: "dQw4w9WgXcQ", size: "max").first == "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg")
}

/// Önálló SVG: a bélyegkép a szerver tárolt képére mutat (a letöltés beágyazza), rajta lejátszás jel, a doboz a videóra linkel.
@Test func youtubeBoxInStandaloneSVG() throws {
    var node = Idea(id: "yt", text: "Videó", position: Point(x: 0, y: 0))
    node.width = 640
    node.height = 360
    node.link = NodeLink(kind: .url, target: "https://youtu.be/dQw4w9WgXcQ")
    let svg = boardSVG(Worksheet(title: "Videó", nodes: [node]), assetBase: "/projekt/lap")
    #expect(svg.contains("href=\"/api/youtube/projekt/lap?id=dQw4w9WgXcQ&amp;size=max\""))
    #expect(svg.contains("class=\"video-play\"") && svg.contains("<a href=\"https://youtu.be/dQw4w9WgXcQ\" target=\"_blank\""))
    node.width = 300
    node.height = 170
    #expect(boardSVG(Worksheet(title: "Videó", nodes: [node]), assetBase: "/projekt/lap").contains("size=mq\""))
    // Kikapcsolt előnézet: nincs bélyegkép és lejátszás jel; más külső link: a megszokott linkelőnézet.
    node.staticPreview = true
    #expect(!boardSVG(Worksheet(title: "Videó", nodes: [node]), assetBase: "/projekt/lap").contains("video-play"))
    node.staticPreview = nil
    node.link = NodeLink(kind: .url, target: "https://example.com/")
    let other = boardSVG(Worksheet(title: "Link", nodes: [node]), assetBase: "/projekt/lap")
    #expect(!other.contains("/api/youtube") && !other.contains("video-play") && other.contains("/api/link-preview"))
}

/// A bélyegkép a lap mappájában (`.youtube/`): csak a lapon linkelt videóhoz; ha megvan, a szerver hálózat nélkül adja,
/// és az előnézet (önálló SVG) beágyazza.
@Test func youtubeThumbnailIsStoredWithTheSheet() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-youtube-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let password = UUID().uuidString
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash(password, cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let project = try WorksheetPath(["videopro"])
    var sheet = try store.open(project, user: admin)
    var node = Idea(id: "yt", text: "", position: Point(x: 0, y: 0))
    node.width = 320
    node.height = 180
    node.link = NodeLink(kind: .url, target: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
    sheet.nodes = [node]
    _ = try store.update(project, worksheet: sheet, user: admin)
    // Idegen videó, hibás azonosító vagy méret: nem tölthető le a lap mappájába.
    #expect(throws: Abort.self) { try store.youtubeThumbnail(project, id: "aaaaaaaaaaa", size: "mq", user: admin) }
    #expect(throws: Abort.self) { try store.youtubeThumbnail(project, id: "../../etc/x", size: "mq", user: admin) }
    #expect(throws: Abort.self) { try store.youtubeThumbnail(project, id: "dQw4w9WgXcQ", size: "huge", user: admin) }
    let (file, exists) = try store.youtubeThumbnail(project, id: "dQw4w9WgXcQ", size: "mq", user: admin)
    #expect(!exists && file.path.contains("/.youtube/dQw4w9WgXcQ-mq.jpg"))
    let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46, 0x49, 0x46, 0, 1])
    try store.storeYouTubeThumbnail(jpeg, at: file)
    #expect(try store.youtubeThumbnail(project, id: "dQw4w9WgXcQ", size: "mq", user: admin).exists)
    // Az előnézet a tárolt képet beágyazza.
    guard case .drawing(let preview) = try store.preview(project, user: admin) else { Issue.record("nincs rajz"); return }
    #expect(preview.contains("href=\"data:image/jpeg;base64," + jpeg.base64EncodedString() + "\"") && !preview.contains("/api/youtube"))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "admin", password: password, path: project.url)
        let stored = try await browser.sendRequest(.GET, "/api/youtube/" + project.url + "?id=dQw4w9WgXcQ&size=mq", headers: ["Cookie": session.cookie])
        #expect(stored.status == .ok && stored.headers.first(name: .contentType) == "image/jpeg" && Data(buffer: stored.body) == jpeg)
        let foreign = try await browser.sendRequest(.GET, "/api/youtube/" + project.url + "?id=aaaaaaaaaaa&size=mq", headers: ["Cookie": session.cookie])
        #expect(foreign.status == .notFound)
        // A letöltött SVG is beágyazza.
        let svg = try await browser.sendRequest(.GET, "/export/svg/" + project.url, headers: ["Cookie": session.cookie]).body.string
        #expect(svg.contains("href=\"data:image/jpeg;base64," + jpeg.base64EncodedString() + "\"") && svg.contains("video-play"))
    }
}
