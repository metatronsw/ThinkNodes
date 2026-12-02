import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

/// A .web oldal címe a lemezen lévő útvonal (`/projekt/mappa/név.web/`): a `web` szó mappa- és lapnévként is szabad,
/// a régi `/projekt/web/név/` cím nem prezentáció.
@Test func webPresentationAddressIsTheFolderPath() throws {
    let reference = try WebPresentationReference("web/anyag/prezi.web")
    #expect(reference.folders == ["web", "anyag"] && reference.url(in: "demo") == "/demo/web/anyag/prezi.web/")
    let request = try #require(try WebPresentationRequest.candidates("/demo/web/anyag/prezi.web/css/main.css").first)
    #expect(request.reference.relativePath == "web/anyag/prezi.web" && request.asset == ["css", "main.css"])
    #expect(try WebPresentationRequest.candidates("/demo/web/prezi/").isEmpty)
    #expect(try WebPresentationRequest.candidates("/demo/.web/").isEmpty)
}

@Test func webPresentationsUseScopedAccessAndSafeFiles() async throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-web-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let password = "presentation-password"
    let hash = try Bcrypt.hash(password, cost: 4)
    try store.setUser(name: "owner", role: .admin, passwordHash: hash)
    try store.setUser(name: "outsider", role: .editor, passwordHash: hash)
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["demoproject"])
    var board = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
    let ordinary = try WorksheetPath(["demoproject", "web", "ordinary"])
    _ = try store.open(ordinary, user: owner)
    let prezi = root.appendingPathComponent("demoproject/prezi.web")
    let other = root.appendingPathComponent("demoproject/masik.web")
    let nested = root.appendingPathComponent("demoproject/anyagok/nested.web")
    for folder in [prezi, other, nested] { try directory.createDirectory(at: folder, withIntermediateDirectories: true) }
    func write(_ text: String, _ place: URL, _ filename: String) throws {
        try Data(text.utf8).write(to: place.appendingPathComponent(filename))
    }
    try directory.createDirectory(at: prezi.appendingPathComponent("css"), withIntermediateDirectories: false)
    try directory.createDirectory(at: prezi.appendingPathComponent("slides"), withIntermediateDirectories: false)
    try write("<!doctype html><title>Public prezi</title><link rel=\"stylesheet\" href=\"css/main.css\">", prezi, "index.html")
    try write("body{color:red}", prezi, "css/main.css")
    try write("<title>Nested slide</title>", prezi, "slides/index.html")
    try write("0123456789", prezi, "clip.webm")
    try write("export-screenshot", prezi, "screen.png")
    try write("hidden", prezi, ".private")
    try write(#"{"guestReadable":true}"#, prezi, ".settings.json")
    try write(#"{"guestReadable":false}"#, nested.deletingLastPathComponent(), ".settings.json")
    try write(#"{"guestReadable":true}"#, nested, ".settings.json")
    try write("nested-private", nested, "index.html")
    try write("private-presentation", other, "index.html")
    let exported = root.appendingPathComponent("demoproject/export.web")
    try directory.createDirectory(at: exported, withIntermediateDirectories: true)
    try write("<title>Stitch export</title>", exported, "code.html")
    try write("window.protectedResource = true;", other, "app.js")
    try write(#"{"passwordHash":"\#(hash)"}"#, other, ".settings.json")
    try write("outside-secret", root, "outside.txt")
    try directory.createSymbolicLink(at: prezi.appendingPathComponent("symlink.txt"), withDestinationURL: root.appendingPathComponent("outside.txt"))
    try directory.createSymbolicLink(at: prezi.appendingPathComponent("symlink-dir"), withDestinationURL: root)
    try directory.createSymbolicLink(at: root.appendingPathComponent("demoproject/link.web"), withDestinationURL: prezi)

    board.nodes = [Idea(id: "webbox", text: "Bemutató", position: Point(x: 0, y: 0),
                        link: NodeLink(kind: .web, target: "anyagok/nested.web"))]
    _ = try store.update(project, worksheet: board, user: owner)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: true) }) { app in
        let browser = try app.testing()
        let base = "/demoproject/prezi.web/"
        let index = try await get(browser, base + "index.html")
        #expect(index.status == .ok && index.body.string.contains("Public prezi"))
        #expect(index.headers.first(name: .cacheControl) == "no-store")
        #expect(index.headers.first(name: "X-Content-Type-Options") == "nosniff")
        let csp = try #require(index.headers.first(name: "Content-Security-Policy"))
        #expect(csp.contains("sandbox allow-scripts") && !csp.contains("allow-same-origin"))
        let directoryIndex = try await get(browser, String(base.dropLast()))
        #expect(directoryIndex.headers.first(name: .location) == base)
        // Belső oldal: nincs külső forrás és felugró ablak; beágyazni csak a kiszolgáló originje tudja.
        #expect(!csp.contains("https:") && !csp.contains("allow-popups") && csp.contains("'unsafe-eval'"))
        #expect(index.headers.first(name: "X-Frame-Options") == nil)
        #expect(index.body.string.contains(#"<script src="/web-bridge.js"></script>"#))
        #expect(index.body.string.range(of: #"<base href="[^"]*"><script src="/web-bridge.js"></script>"#, options: .regularExpression) != nil)
        #expect(index.body.string.hasPrefix("<!doctype html><base href="))
        let sheet = try await get(browser, base + "css/main.css")
        #expect(sheet.status == .ok && sheet.body.string == "body{color:red}")
        let hosted = try await get(browser, base, headers: ["Host": "192.168.1.20:8080"])
        #expect(hosted.headers.first(name: "Content-Security-Policy")?.contains("img-src 'self' http://192.168.1.20:8080 ") == true)
        #expect(csp.contains("script-src") && csp.contains("frame-ancestors ") && !csp.contains("frame-ancestors 'none'"))
        #expect(hosted.headers.first(name: "Content-Security-Policy")?.hasSuffix("frame-ancestors http://192.168.1.20:8080") == true)
        let export = try await get(browser, "/demoproject/export.web/")
        #expect(export.status == .ok && export.body.string.contains("Stitch export"))
        let fallback = try await get(browser, "/demoproject/export.web/_tn-preview")
        #expect(fallback.status == .ok && fallback.headers.first(name: .contentType) == "image/svg+xml")
        let slide = try await get(browser, base + "slides/")
        #expect(slide.status == .ok && slide.body.string.contains("Nested slide"))
        let preview = try await get(browser, base + "_tn-preview")
        #expect(preview.status == .ok && preview.body.string == "export-screenshot")
        #expect(preview.headers.first(name: .contentType) == "image/png")
        try write("preferred-screenshot", prezi, "preview.png")
        #expect(try await get(browser, base + "_tn-preview").body.string == "preferred-screenshot")
        let css = try await get(browser, base + "css/main.css")
        #expect(css.status == .ok && css.body.string == "body{color:red}")
        #expect(css.headers.first(name: .contentType)?.hasPrefix("text/css") == true)
        let clip = try await get(browser, base + "clip.webm", headers: ["Range": "bytes=2-5"])
        #expect(clip.status == .partialContent && clip.body.string == "2345")
        #expect(clip.headers.first(name: .contentType) == "video/webm")
        for file in [".settings.json", ".private", "%2E%2E/outside.txt", "css%2fmain.css", "css%5Cmain.css",
                     "css%00main.css", "css//main.css", "missing", "css/", "symlink.txt", "symlink-dir/outside.txt"] {
            let response = try await get(browser, base + file)
            #expect(response.status == .notFound || response.status == .forbidden)
            #expect(!response.body.string.contains("outside-secret"))
        }
        let linkedFolder = try await get(browser, "/demoproject/link.web/index.html")
        #expect(linkedFolder.status == .notFound || linkedFolder.status == .forbidden)
        // A `web` nevű mappa lapja (a .web oldalak címe `név.web/`, így a `web` szó nem foglalt).
        #expect(try await get(browser, "/demoproject/web/ordinary").status == .ok)
        // Egyszerűsített jogok: a mappák és a .web oldalak saját korlátozásai (szerkesztők, jelszó) nem számítanak;
        // a publikusnak jelölt .web bárkinek elérhető.
        let publicNested = try await get(browser, "/demoproject/anyagok/nested.web/")
        #expect(publicNested.status == .ok && publicNested.body.string.contains("nested-private"))

        let projectURL = "/demoproject/masik.web/"
        let opened = try await get(browser, projectURL + "app.js")
        #expect(opened.status == .ok && opened.body.string.contains("protectedResource"))
        // A doboz hivatkozása a régi, élő megtekintő vásznán van (a lap oldala alapból statikus előnézet).
        let page = try await get(browser, "/demoproject?viewer=live")
        #expect(page.body.string.contains(#"href="/demoproject/anyagok/nested.web/" data-web-presentation="true" target="_blank""#))
        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "internal"), user: owner, unlocks: [])
        // Zárt projektben a publikusnak jelölt .web kívülről is elérhető marad, a többi nem.
        let stillPublic = try await get(browser, base + "css/main.css")
        #expect(stillPublic.status == .ok && stillPublic.body.string.contains("color:red"))
        let newlyPrivate = try await get(browser, projectURL + "app.js")
        #expect(newlyPrivate.status == .seeOther && !newlyPrivate.body.string.contains("protectedResource"))

    }
}

@Test func protectedPresentationAssetsLoadOverPlainHTTP() async throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-web-http-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("owner-password", cost: 4)
    try store.setUser(name: "owner", role: .admin, passwordHash: hash)
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["lan"])
    _ = try store.open(project, user: owner)
    let prezi = root.appendingPathComponent("lan/prezi.web")
    try directory.createDirectory(at: prezi, withIntermediateDirectories: true)
    try Data("<!doctype html><img src=\"pic.png\">".utf8).write(to: prezi.appendingPathComponent("index.html"))
    try Data("png-bytes".utf8).write(to: prezi.appendingPathComponent("pic.png"))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let login = try await get(browser, "/login")
        let cookie = try #require(login.headers.first(name: .setCookie)).split(separator: ";")[0]
        let csrf = try #require(login.body.string.components(separatedBy: #"name="csrf" value=""#).last).split(separator: "\"")[0]
        let signIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": String(cookie)]) { request in
            try request.content.encode(["csrf": String(csrf), "name": "owner", "password": "owner-password", "next": "/"], as: .urlEncodedForm)
        }
        let session = (signIn.headers.first(name: .setCookie)?.split(separator: ";")[0]).map(String.init) ?? String(cookie)
        let page = try await get(browser, "/lan/prezi.web/", headers: ["Cookie": session])
        #expect(page.status == .ok)
        #expect(!page.headers[.setCookie].contains { $0.hasPrefix("thinknodes_web_asset=") })
        let basePart = try #require(page.body.string.components(separatedBy: #"<base href=""#).dropFirst().first)
        let assetURL = String(basePart.split(separator: "\"")[0]) + "pic.png"
        // A sandboxed page sends no cookies on plain HTTP; the session-bound lease alone must work.
        let image = try await get(browser, assetURL)
        #expect(image.status == .ok && image.body.string == "png-bytes")
        #expect(try await get(browser, "/lan/prezi.web/pic.png").status != .ok)
    }
}

/// `../` hivatkozás a .web oldalból: a projektmappán belül feloldódik, fölötte nem; a projekt saját joga érvényes.
@Test func presentationParentReferencesStayInsideProject() async throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-web-parent-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("owner-password", cost: 4)
    try store.setUser(name: "owner", role: .admin, passwordHash: hash)
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    let projectDir = root.appendingPathComponent("proj")
    let prezi = projectDir.appendingPathComponent("anyag/prezi.web")
    try directory.createDirectory(at: prezi.appendingPathComponent("sub"), withIntermediateDirectories: true)
    try directory.createDirectory(at: projectDir.appendingPathComponent("kepek"), withIntermediateDirectories: true)
    func write(_ text: String, _ path: String) throws { try Data(text.utf8).write(to: root.appendingPathComponent(path)) }
    try write("<!doctype html><img src=\"../../kepek/logo.png\">", "proj/anyag/prezi.web/index.html")
    try write("<title>Sub</title>", "proj/anyag/prezi.web/sub/index.html")
    try write("own-pic", "proj/anyag/prezi.web/pic.png")
    try write("sibling-pic", "proj/anyag/sibling.png")
    try write("top-pic", "proj/top.png")
    try write("logo-pic", "proj/kepek/logo.png")
    try write("<script>steal()</script>", "proj/page.html")
    try write("hidden", "proj/kepek/.secret.png")
    try write("outside-secret", "outside.txt")
    try directory.createSymbolicLink(at: projectDir.appendingPathComponent("kepek/link.png"), withDestinationURL: root.appendingPathComponent("outside.txt"))

    /// A böngésző feloldása: relatív cím a `<base>`-hez képest.
    func resolve(_ reference: String, against base: String) throws -> String {
        let url = try #require(URL(string: reference, relativeTo: URL(string: "http://host" + base)))
        return String(url.absoluteString.dropFirst("http://host".count))
    }
    func baseHref(_ body: String) throws -> String {
        let part = try #require(body.components(separatedBy: #"<base href=""#).dropFirst().first)
        return String(part.split(separator: "\"")[0])
    }

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let login = try await get(browser, "/login")
        let cookie = try #require(login.headers.first(name: .setCookie)).split(separator: ";")[0]
        let csrf = try #require(login.body.string.components(separatedBy: #"name="csrf" value=""#).last).split(separator: "\"")[0]
        let signIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": String(cookie)]) { request in
            try request.content.encode(["csrf": String(csrf), "name": "owner", "password": "owner-password", "next": "/"], as: .urlEncodedForm)
        }
        let session = (signIn.headers.first(name: .setCookie)?.split(separator: ";")[0]).map(String.init) ?? String(cookie)
        let page = try await get(browser, "/proj/anyag/prezi.web/", headers: ["Cookie": session])
        #expect(page.status == .ok)
        let base = try baseHref(page.body.string)
        #expect(base.hasSuffix("/anyag/prezi.web/"))
        // A homokozó cookie nélkül kér: a bérletes cím önmagában elég.
        for (reference, body) in [("pic.png", "own-pic"), ("../sibling.png", "sibling-pic"), ("../../top.png", "top-pic"),
                                  ("../../kepek/logo.png", "logo-pic"), ("../prezi.web/pic.png", "own-pic")] {
            let response = try await get(browser, try resolve(reference, against: base))
            #expect(response.status == .ok && response.body.string == body, "\(reference)")
        }
        for reference in ["../../../outside.txt", "../../../../outside.txt", "../../../../../x", "../../proj.thnode",
                          "../../.settings.json", "../../kepek/.secret.png", "../../kepek/link.png", "../../page.html",
                          "../../kepek/", "../../kepek", "../../%2E%2E/outside.txt"] {
            let response = try await get(browser, try resolve(reference, against: base))
            #expect(response.status != .ok, "\(reference)")
            #expect(!response.body.string.contains("outside-secret") && !response.body.string.contains("steal"))
        }
        // Almappa oldala: a base az almappát tükrözi.
        let sub = try await get(browser, "/proj/anyag/prezi.web/sub/", headers: ["Cookie": session])
        let subBase = try baseHref(sub.body.string)
        #expect(subBase.hasSuffix("/anyag/prezi.web/sub/"))
        #expect(try await get(browser, try resolve("../../../top.png", against: subBase)).body.string == "top-pic")
        // Bérletes HTML-cím visszairányít a természetes címre.
        let mirroredPage = try await get(browser, try resolve("sub/index.html", against: base))
        #expect(mirroredPage.status == .seeOther || mirroredPage.status == .found || mirroredPage.status == .temporaryRedirect)

        // Zárt projekt: publikus jelölővel, bejelentkezés nélkül a projekt fájljai nem érhetők el.
        #expect(try await get(browser, "/proj/anyag/prezi.web/_tn-assets/public/top.png").status != .ok)
        #expect(try await get(browser, "/proj/anyag/prezi.web/_tn-assets/public/anyag/prezi.web/pic.png").status != .ok)

        // Publikus .web zárt projektben: a saját fájljai igen, a projekt többi fájlja nem.
        try write(#"{"guestReadable":true}"#, "proj/anyag/prezi.web/.settings.json")
        let publicWeb = try await get(browser, "/proj/anyag/prezi.web/")
        let publicBase = try baseHref(publicWeb.body.string)
        #expect(publicBase.contains("/_tn-assets/public/"))
        #expect(try await get(browser, try resolve("pic.png", against: publicBase)).body.string == "own-pic")
        #expect(try await get(browser, try resolve("../../top.png", against: publicBase)).status != .ok)

        // Publikus projekt: bárki számára feloldódik a `../`.
        _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
        #expect(try await get(browser, try resolve("../../top.png", against: publicBase)).body.string == "top-pic")
        #expect(try await get(browser, try resolve("../../../outside.txt", against: publicBase)).status != .ok)
    }
}

/// Hamis PNG a megadott mérettel: a szerver csak a fejlécből olvas méretet (WebScreenshot.pixelSize).
private func fakePNG(_ width: Int, _ height: Int) -> Data {
    func be(_ value: Int) -> [UInt8] { [UInt8(value >> 24 & 0xff), UInt8(value >> 16 & 0xff), UInt8(value >> 8 & 0xff), UInt8(value & 0xff)] }
    var bytes: [UInt8] = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]
    bytes += be(13)
    bytes += Array("IHDR".utf8)
    bytes += be(width)
    bytes += be(height)
    bytes += [8, 6, 0, 0, 0]
    bytes += [UInt8](repeating: 0, count: 16)
    return Data(bytes)
}

/// Az előnézetet a kliens készíti és tölti fel (docs/web-elo-ablak-plan.md 5.6–5.8): jog, méret, formátum, elavulás,
/// a kísérő horgony-helyek az exportban, a doboz pillanatképe és takarítása, a letöltés előtti lista.
@Test func clientWebPreviewsSnapshotsAndAnchors() async throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-web-client-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("owner-password", cost: 4)
    try store.setUser(name: "owner", role: .admin, passwordHash: hash)
    try store.setUser(name: "outsider", role: .editor, passwordHash: hash)
    let owner = try #require(try store.user(named: "owner")), outsider = try #require(try store.user(named: "outsider"))
    let project = try WorksheetPath(["demo"])
    var board = try store.open(project, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
    let prezi = root.appendingPathComponent("demo/prezi.web")
    try directory.createDirectory(at: prezi, withIntermediateDirectories: true)
    try Data("<!doctype html><button id=\"gomb\">Gomb</button>".utf8).write(to: prezi.appendingPathComponent("index.html"))
    board.nodes = [Idea(id: "web", text: "Oldal", position: Point(x: 0, y: 0), width: 320, height: 200, link: NodeLink(kind: .web, target: "prezi.web")),
                   Idea(id: "box", text: "Doboz", position: Point(x: -400, y: 0), width: 120, height: 80, shape: .rectangle)]
    board.edges = [Connection(id: "wire", source: "box", target: ConnectionTarget(node: "web", anchor: "#gomb"))]
    board = try store.update(project, worksheet: board, user: owner)
    let request = try #require(try WebPresentationRequest.candidates("/demo/prezi.web/_tn-preview").first { $0.asset == ["_tn-preview"] })
    let size = (width: 320, height: 200), anchors = ["#gomb": [0.1, 0.2, 0.25, 0.1]]

    // Kezdetben nincs generált kép: elavult.
    var state = try #require(try store.webPreviewState(request, user: owner, unlocks: [], size: size))
    #expect(state.stale && state.version == "0" && !state.pending && state.anchors.isEmpty)
    // Feltöltés: csak tag vagy admin; vendég és nem tag nem.
    #expect(throws: (any Error).self) { try store.storeWebPreview(request, user: outsider, unlocks: [], size: size, scale: 1, image: fakePNG(640, 400), anchors: anchors) }
    #expect(throws: (any Error).self) { try store.storeWebPreview(request, user: nil, unlocks: [], size: size, scale: 1, image: fakePNG(640, 400), anchors: anchors) }
    // Hibás kép és rossz méret elutasítva (a kép a doboz méretének kétszerese: 640 × 400).
    #expect(throws: (any Error).self) { try store.storeWebPreview(request, user: owner, unlocks: [], size: size, scale: 1, image: Data("nem kép, csak szöveg, de elég hosszú hozzá".utf8), anchors: [:]) }
    #expect(throws: (any Error).self) { try store.storeWebPreview(request, user: owner, unlocks: [], size: size, scale: 1, image: fakePNG(100, 100), anchors: [:]) }
    #expect(try store.webPreviewState(request, user: owner, unlocks: [], size: size)?.version == "0")
    let version = try #require(try store.storeWebPreview(request, user: owner, unlocks: [], size: size, scale: 1, image: fakePNG(640, 400),
                                                         anchors: anchors.merging(["rossz\u{1}": [0, 0, 1, 1], "#rovid": [1, 2]]) { first, _ in first }))
    #expect(version != "0")
    state = try #require(try store.webPreviewState(request, user: outsider, unlocks: [], size: size))
    #expect(!state.stale && state.version == version && state.anchors == anchors)
    // A kép kiszolgálható (a kísérő JSON nem számít képnek), és egy kép marad.
    let served = try #require(try store.webAsset(request, user: owner, unlocks: [], size: size))
    #expect(served.asset?.isHTML == false)
    let hidden = try directory.contentsOfDirectory(atPath: root.appendingPathComponent("demo").path).filter { $0.hasPrefix(".prezi.web.tn-preview") }.sorted()
    #expect(hidden == [".prezi.web.tn-preview.json", ".prezi.web.tn-preview.png"])
    // Más méret, más oldalnagyítás, vagy az oldal módosítása után elavult.
    #expect(try store.webPreviewState(request, user: owner, unlocks: [], size: (width: 400, height: 200))?.stale == true)
    #expect(try store.webPreviewState(request, user: owner, unlocks: [], size: size, scale: 0.5)?.stale == true)
    // A lap horgony-helyei a rajzolónak: az exportban a vonal a horgonyhoz fut (más, mint a doboz széléhez).
    #expect(store.webAnchors(board, at: project) == ["web": anchors])
    let line = try NSRegularExpression(pattern: #"<path class="wire-line"[^>]* d="([^"]*)""#)
    func wire(_ svg: String) -> String? { line.firstMatch(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { String(svg[Range($0.range(at: 1), in: svg)!]) } }
    let plain = wire(boardSVG(board, assetBase: "/demo")), anchored = wire(boardSVG(board, assetBase: "/demo", anchors: store.webAnchors(board, at: project)))
    #expect(plain != nil && anchored != nil && plain != anchored)
    #expect(worksheetMarkdown(board).contains("› `#gomb`"))

    // Pillanatkép: a lap szerkesztője mentheti; a doboz mezője után az exportban ez a kép és ezek a horgonyok érvényesek.
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(640, 400), anchors: [:], user: outsider, unlocks: []) }
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "box", image: fakePNG(640, 400), anchors: [:], user: owner, unlocks: []) }
    let shot = try store.storeWebSnapshot(project, node: "web", image: fakePNG(640, 400), anchors: ["#gomb": [0.5, 0.5, 0.2, 0.2]], user: owner, unlocks: [])
    #expect(Idea.validWebSnapshot(shot))
    #expect(try store.webSnapshot(project, node: "web", user: outsider, unlocks: []).type == "image/png")
    #expect(try store.webSnapshotAnchors(project, node: "web", user: owner, unlocks: []) == ["#gomb": [0.5, 0.5, 0.2, 0.2]])
    board.nodes[0].webSnapshot = shot
    board = try store.update(project, worksheet: board, user: owner)
    #expect(store.webAnchors(board, at: project) == ["web": ["#gomb": [0.5, 0.5, 0.2, 0.2]]])
    #expect(boardSVG(board, assetBase: "/demo").contains("/api/web-snapshot/demo?id=web&amp;v=" + shot))
    // A lap rajza (`/api/preview`, az oldaltérkép vászna, <img>-ként): a pillanatkép beágyazva, mert a képként betöltött
    // SVG külső címet nem tölt be.
    let snapshotPreview = try store.preview(project, user: owner)
    #expect(snapshotPreview.contains("data:image/png;base64," + fakePNG(640, 400).base64EncodedString()) && !snapshotPreview.contains("/api/web-snapshot/"))
    // A pillanatképes doboz nem kér új előnézetet a letöltés előtt.
    try directory.setAttributes([.modificationDate: Date().addingTimeInterval(3600)], ofItemAtPath: prezi.appendingPathComponent("index.html").path)
    #expect(try store.webPreviewState(request, user: owner, unlocks: [], size: size)?.stale == true)
    #expect(try store.staleWebPreviews(project, user: owner, unlocks: []).isEmpty)
    // A mező kikerül: a kép törlődik, a doboz az előnézetre esik vissza, és az elavult előnézet a listára kerül.
    board.nodes[0].webSnapshot = nil
    board = try store.update(project, worksheet: board, user: owner)
    #expect(throws: (any Error).self) { try store.webSnapshot(project, node: "web", user: owner, unlocks: []) }
    #expect(store.webAnchors(board, at: project) == ["web": anchors])
    let stale = try store.staleWebPreviews(project, user: owner, unlocks: [])
    #expect(stale == [WorksheetStore.StaleWebPreview(href: "/demo/prezi.web/", width: 320, height: 200, scale: 1, anchors: ["#gomb"])])
    // Pillanatkép nélkül a .web közös előnézete kerül a rajzba; ha a kép a lap nélkül változik, a rajz is újra készül.
    let shared = try store.preview(project, user: owner)
    #expect(shared.contains("data:image/png;base64," + fakePNG(640, 400).base64EncodedString()) && !shared.contains("prezi.web/_tn-preview"))
    let replaced = fakePNG(320, 200)
    let sharedImage = root.appendingPathComponent("demo/.prezi.web.tn-preview.png")
    try replaced.write(to: sharedImage)
    try directory.setAttributes([.modificationDate: Date().addingTimeInterval(7200)], ofItemAtPath: sharedImage.path)
    #expect(try store.preview(project, user: owner).contains("data:image/png;base64," + replaced.base64EncodedString()))
    // Aki nem szerkesztheti a lapot, annak a lista üres (a letöltés a meglévő képpel megy).
    #expect(try store.staleWebPreviews(project, user: outsider, unlocks: []).isEmpty)
    // Doboz törlése: a pillanatképe is törlődik.
    let again = try store.storeWebSnapshot(project, node: "web", image: fakePNG(320, 200), anchors: [:], user: owner, unlocks: [])
    board.nodes[0].webSnapshot = again
    board = try store.update(project, worksheet: board, user: owner)
    board.nodes.removeFirst(); board.edges = []
    board = try store.update(project, worksheet: board, user: owner)
    #expect((try? directory.contentsOfDirectory(atPath: root.appendingPathComponent("demo/.tn-web").path))?.isEmpty != false)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: true) }) { app in
        let browser = try app.testing()
        // Az állapot JSON-ja a kliensnek, és a kép híján adott helyettesítő kártya.
        let reply = try await get(browser, "/demo/prezi.web/_tn-preview?w=320&h=200&state=1")
        #expect(reply.status == .ok && reply.body.string.contains("\"stale\":true") && reply.body.string.contains("\"anchors\":{\"#gomb\""))
        try directory.createDirectory(at: root.appendingPathComponent("demo/ures.web"), withIntermediateDirectories: true)
        try Data("<!doctype html><p>x</p>".utf8).write(to: root.appendingPathComponent("demo/ures.web/index.html"))
        let card = try await get(browser, "/demo/ures.web/_tn-preview?w=320&h=200")
        #expect(card.headers.first(name: .contentType) == "image/svg+xml" && card.body.string.contains("Élő weboldal"))
        // Feltöltés munkamenet (CSRF) nélkül elutasítva.
        let denied = try await browser.sendRequest(.PUT, "/api/web-preview?target=/demo/prezi.web/&w=320&h=200", headers: ["Content-Type": "image/png"]) { request in
            request.body = ByteBuffer(data: fakePNG(640, 400))
        }
        #expect(denied.status == .forbidden)
    }
}

@Test func webPreviewImageIsFoundByNamePrefixAndInImageFolders() throws {
    let site = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-web-preview-" + UUID().uuidString + ".web")
    defer { try? FileManager.default.removeItem(at: site) }
    let files = FileManager.default
    try files.createDirectory(at: site.appendingPathComponent("assets/img"), withIntermediateDirectories: true)
    func put(_ path: String, bytes: Int = 20_000) throws { try Data(count: bytes).write(to: site.appendingPathComponent(path)) }
    func found() -> String? { WebScreenshot.namedImage(in: site).map { $0.path.components(separatedBy: ".web/").last! } }
    try put("index.html")
    // Csak ikon, logó, kis kép: nincs előnézet.
    try put("favicon.png"); try put("site-logo.png"); try put("hero.jpg", bytes: 2_000)
    #expect(found() == nil)
    #expect(WebScreenshot.anyImage(in: site) == nil)
    // Képmappában névkezdettel; svg nem számít.
    try put("assets/img/Screenshot 2024-05-01.png"); try put("preview.svg")
    #expect(found() == "assets/img/Screenshot 2024-05-01.png")
    // A gyökér előnyt élvez, ott a pontos név a névkezdet előtt.
    try put("preview-desktop.webp")
    #expect(found() == "preview-desktop.webp")
    try put("screen.jpg")
    #expect(found() == "screen.jpg")
    try put("preview.png")
    #expect(found() == "preview.png")
    // A tartalék a nagy, nem ikon képet választja.
    try put("hero-big.jpg")
    #expect(WebScreenshot.anyImage(in: site)?.lastPathComponent == "Screenshot 2024-05-01.png" || WebScreenshot.anyImage(in: site)?.lastPathComponent == "hero-big.jpg")
}
