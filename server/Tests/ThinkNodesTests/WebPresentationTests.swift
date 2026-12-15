import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

/// A .web doboz hosszú, keskeny oldalhoz tovább nyúlhat (hosszabb oldal 16 000, terület 4096²); a többi doboz 4096 × 4096.
@Test func webBoxesMayBeLongAndNarrow() {
    #expect(Idea.sizeFits(width: 1000, height: 16000, web: true) && Idea.sizeFits(width: 16000, height: 1000, web: true))
    #expect(!Idea.sizeFits(width: 1000, height: 16000, web: false) && Idea.sizeFits(width: 4096, height: 4096, web: false))
    #expect(!Idea.sizeFits(width: 4200, height: 4200, web: true), "a terület több, mint 4096²")
    #expect(!Idea.sizeFits(width: 800, height: 16001, web: true) && !Idea.sizeFits(width: 63, height: 400, web: true))
    let long = Idea(id: "web", text: "Oldal", position: Point(x: 0, y: 0), width: 1000, height: 16000, link: NodeLink(kind: .web, target: "prezi.web"))
    #expect(long.isValid)
    var plain = long
    plain.link = nil
    #expect(!plain.isValid)
    let preview = webPreviewBoxSize(width: 1000, height: 16000)
    #expect(preview?.width == 1000 && preview?.height == 16000)
}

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
        // Szkript nélküli (és nem jóváhagyott) oldalon csak a szerkesztő hídja futhat (WebScripts).
        #expect(!csp.contains("https:") && !csp.contains("allow-popups") && !csp.contains("'unsafe-eval'") && !csp.contains("'unsafe-inline' 'unsafe-eval'"))
        #expect(index.headers.first(name: "X-Frame-Options") == nil)
        // Csak a .web ágyazható be: minden más válasz (itt egy sima útvonal) `frame-ancestors 'none'`-t kap
        // (FrameGuardMiddleware); a .web válasz a saját szabályán kívül nem kap továbbit (docs/web-plan.md).
        #expect(index.headers["Content-Security-Policy"].count == 1)
        let health = try await get(browser, "/health")
        #expect(health.headers["Content-Security-Policy"].contains("frame-ancestors 'none'"))
        #expect(index.body.string.contains(#"<script src="/web-bridge.js?v=\#(webBridgeVersion)"></script>"#))
        #expect(index.body.string.range(of: #"<base href="[^"]*"><script src="/web-bridge.js\?v=\d+"></script>"#, options: .regularExpression) != nil)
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
        #expect(try await get(browser, "/demoproject/web/ordinary/").status == .ok)
        // Egyszerűsített jogok: a mappák és a .web oldalak saját korlátozásai (szerkesztők, jelszó) nem számítanak;
        // a publikusnak jelölt .web bárkinek elérhető.
        let publicNested = try await get(browser, "/demoproject/anyagok/nested.web/")
        #expect(publicNested.status == .ok && publicNested.body.string.contains("nested-private"))

        let projectURL = "/demoproject/masik.web/"
        let opened = try await get(browser, projectURL + "app.js")
        #expect(opened.status == .ok && opened.body.string.contains("protectedResource"))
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
        // Az elkülönített oldal szkriptje (`Origin: null`) a .web saját fájlját olvashatja, a projekt többi fájlját csak
        // megjelenítheti: azok CORS-engedély nélkül mennek.
        let opaque: HTTPHeaders = ["Origin": "null"], allowHeader = "Access-Control-Allow-Origin"
        #expect(try await get(browser, try resolve("pic.png", against: publicBase), headers: opaque).headers.first(name: allowHeader) == "*")
        #expect(try await get(browser, try resolve("../../top.png", against: publicBase), headers: opaque).headers.first(name: allowHeader) == nil)
        let download = try await get(browser, try resolve("pic.png", against: publicBase) + "?_tn-download=k%C3%A9p.png")
        #expect(download.headers.first(name: "Content-Disposition") == "attachment; filename=\"munkalap.png\"; filename*=UTF-8''k%C3%A9p.png")
        #expect(try await get(browser, try resolve("pic.png", against: publicBase)).headers.first(name: "Content-Disposition") == nil)
        #expect(try await get(browser, try resolve("pic.png", against: publicBase), headers: ["Origin": "https://example.com"]).headers.first(name: allowHeader) == nil)
    }
}

/// A .web képek megbízhatósága (docs/web-kepek-plan.md): a bérlet túléli az újraindítást, a lejárt bérlet felismerhető,
/// a nem HTML erőforrás ETag-gel újraellenőrizhető (304), és az oldal változata a .web mappa teljes tartalmát és a `../`
/// hivatkozással használt közös fájlokat is követi.
@Test func webAssetsSurviveRestartAndPageVersionFollowsSharedFiles() async throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-web-lease-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("owner-password", cost: 4)
    try store.setUser(name: "owner", role: .admin, passwordHash: hash)
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: owner)
    func write(_ text: String, _ path: String) throws {
        let url = root.appendingPathComponent(path)
        try directory.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    try write("<!doctype html><link rel=\"stylesheet\" href=\"css/main.css\"><img src=\"../kepek/logo.png\">", "proj/prezi.web/index.html")
    try write("body{color:red}", "proj/prezi.web/css/main.css")
    try write("logo-1", "proj/kepek/logo.png")
    let request = try #require(try WebPresentationRequest.candidates("/proj/prezi.web/_tn-preview").first { $0.asset == ["_tn-preview"] })
    let initial = try #require(try store.webPageVersion(request, user: owner, unlocks: []))

    var base = "", session = "", shared = ""
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let login = try await get(browser, "/login")
        let cookie = try #require(login.headers.first(name: .setCookie)).split(separator: ";")[0]
        let csrf = try #require(login.body.string.components(separatedBy: #"name="csrf" value=""#).last).split(separator: "\"")[0]
        let signIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": String(cookie)]) { request in
            try request.content.encode(["csrf": String(csrf), "name": "owner", "password": "owner-password", "next": "/"], as: .urlEncodedForm)
        }
        session = (signIn.headers.first(name: .setCookie)?.split(separator: ";")[0]).map(String.init) ?? String(cookie)
        let page = try await get(browser, "/proj/prezi.web/", headers: ["Cookie": session])
        #expect(page.status == .ok && page.headers.first(name: .cacheControl) == "no-store")
        let part = try #require(page.body.string.components(separatedBy: #"<base href=""#).dropFirst().first)
        base = String(part.split(separator: "\"")[0])
        #expect(base.hasSuffix("/prezi.web/"))
        shared = String(base.dropLast("prezi.web/".count)) + "kepek/logo.png"
        // A közös kép: ETag, `no-cache`; a változatlan kép újraellenőrzése 304, a változás után új tartalom.
        let logo = try await get(browser, shared)
        #expect(logo.status == .ok && logo.body.string == "logo-1")
        #expect(logo.headers.first(name: .cacheControl) == "private, no-cache")
        let etag = try #require(logo.headers.first(name: .eTag))
        #expect(try await get(browser, shared, headers: ["If-None-Match": etag]).status == .notModified)
        // Ismeretlen bérlet: felismerhetően lejárt (a kliens átmeneti hibának veszi).
        let stale = base.replacingOccurrences(of: #"_tn-assets/[0-9A-Fa-f-]{36}/"#, with: "_tn-assets/" + UUID().uuidString + "/", options: .regularExpression)
        #expect(stale != base)
        let expired = try await get(browser, stale + "css/main.css")
        #expect(expired.status == .forbidden && expired.headers.first(name: "X-ThinkNodes-Lease") == "expired")
    }
    // A kiszolgált `../` fájl az oldal függősége: a változata innentől a közös kép változását is követi.
    let observed = try #require(try store.webPageVersion(request, user: owner, unlocks: []))
    #expect(observed != initial)
    try write("logo-2-changed", "proj/kepek/logo.png")
    let afterLogo = try #require(try store.webPageVersion(request, user: owner, unlocks: []))
    #expect(afterLogo != observed)
    // Almappa fájlja (a régi változat csak az index és a mappa idejét nézte); a gyorsítótárazott bejárás 2 mp-ig él.
    try await Task.sleep(nanoseconds: 2_100_000_000)
    try write("body{color:blue}", "proj/prezi.web/css/main.css")
    #expect(try store.webPageVersion(request, user: owner, unlocks: []) != afterLogo)

    // Újraindítás: új alkalmazás ugyanazzal az adatkönyvtárral – a korábbi bérletes cím tovább működik.
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let logo = try await get(browser, shared)
        #expect(logo.status == .ok && logo.body.string == "logo-2-changed")
    }
}

/// Weboldal frissítése (docs/web-frissites-plan.md): teljes csere ZIP-ből (a régi a lomtárba, a publikus jog marad),
/// fájlok összefésülése (gyökér, egyértelmű almappa, új fájl; több azonos név: hiba), jog, a `.web` névvég levágása.
@Test func webPagesCanBeReplacedAndMergedInPlace() async throws {
    let fileManager = FileManager.default
    let root = fileManager.temporaryDirectory.appendingPathComponent("thinknodes-web-update-\(UUID())")
    defer { try? fileManager.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("owner-password", cost: 4)
    try store.setUser(name: "boss", role: .admin, passwordHash: hash)
    try store.setUser(name: "writer", role: .editor, passwordHash: hash)
    let admin = try #require(try store.user(named: "boss")), writer = try #require(try store.user(named: "writer"))
    let project = try WorksheetPath(["demo"])
    _ = try store.open(project, user: admin)
    let work = root.appendingPathComponent("work")
    try fileManager.createDirectory(at: work, withIntermediateDirectories: true)
    func zip(_ items: [(String, String)]) throws -> Data {
        let url = work.appendingPathComponent(UUID().uuidString + ".zip")
        try ZipWriter.write(items.map { ZipWriter.Entry(path: $0.0, source: .data(Data($0.1.utf8))) }, to: url)
        return try Data(contentsOf: url)
    }
    func read(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    // A `.web` névvég nem kell és nem kettőződik.
    let info = try store.importWebArchive(try zip([("index.html", "<p>v1</p>"), ("kep/logo.png", "logo-1"), ("css/a.css", "a{}")]),
                                          named: "oldal.web.zip", at: project, user: admin, unlocks: [])
    #expect(info.reference == "oldal.web")
    #expect(read("demo/oldal.web/index.html") == "<p>v1</p>")
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    try Data(#"{"guestReadable":true}"#.utf8).write(to: root.appendingPathComponent("demo/oldal.web/.settings.json"))

    // Jog: a projekt szerkesztője nélküli felhasználó nem frissíthet.
    #expect(throws: (any Error).self) { try store.writeWebFile(Data("x".utf8), named: "logo.png", project: "demo", reference: "oldal.web", user: writer, unlocks: []) }
    #expect(throws: (any Error).self) { try store.writeWebFile(Data("x".utf8), named: "logo.png", project: "demo", reference: "oldal.web", user: nil, unlocks: []) }

    // Összefésülés: az almappában egyértelmű fájl ott cserélődik, az új a gyökérbe kerül, a többi marad.
    let merged = try store.writeWebFile(Data("logo-2".utf8), named: "logo.png", project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(merged.file == "kep/logo.png" && read("demo/oldal.web/kep/logo.png") == "logo-2" && read("demo/oldal.web/logo.png") == nil)
    #expect(merged.url == "/demo/oldal.web/")
    _ = try store.writeWebFile(Data("uj".utf8), named: "uj.txt", project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(read("demo/oldal.web/uj.txt") == "uj" && read("demo/oldal.web/css/a.css") == "a{}")
    // Több azonos nevű (a gyökérben nincs): nem egyértelmű.
    try fileManager.createDirectory(at: root.appendingPathComponent("demo/oldal.web/b"), withIntermediateDirectories: true)
    try Data("b".utf8).write(to: root.appendingPathComponent("demo/oldal.web/b/a.css"))
    #expect(throws: (any Error).self) { try store.writeWebFile(Data("c".utf8), named: "a.css", project: "demo", reference: "oldal.web", user: admin, unlocks: []) }
    // Rejtett, útvonalas, lap- és beállításfájl nem írható.
    for name in [".settings.json", "../x.png", "a/b.png", "lap.thnode", ".."] {
        #expect(throws: (any Error).self, "\(name)") { try store.writeWebFile(Data("x".utf8), named: name, project: "demo", reference: "oldal.web", user: admin, unlocks: []) }
    }
    // Szkriptes fájl: a projekt beállítása dönt, adminisztrátor írása sem kap külön engedélyt.
    #expect(try store.writeWebFile(Data("<script>0</script>".utf8), named: "index.html", project: "demo", reference: "oldal.web", user: admin, unlocks: []).scripts == "pending")
    _ = try store.manage(try WorksheetPath(["demo"]), operation: DocumentAction(scope: "project", action: "scripts", value: "scripts"), user: admin, unlocks: [])
    let scripted = try store.writeWebFile(Data("<script>1</script>".utf8), named: "index.html", project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(scripted.scripts == "approved")

    // Teljes csere: az új tartalom a helyén, a régi a lomtárban, a publikus jog marad; weboldal nélküli ZIP-et elutasít.
    #expect(throws: (any Error).self) { try store.replaceWeb(try zip([("leiras.txt", "nincs oldal")]), project: "demo", reference: "oldal.web", user: admin, unlocks: []) }
    #expect(read("demo/oldal.web/index.html") == "<script>1</script>")
    let replaced = try store.replaceWeb(try zip([("site/index.html", "<p>v2</p>"), ("site/kep.png", "uj-kep")]), project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(replaced.scripts == nil && replaced.file == nil)
    #expect(read("demo/oldal.web/index.html") == "<p>v2</p>" && read("demo/oldal.web/kep.png") == "uj-kep")
    #expect(read("demo/oldal.web/uj.txt") == nil && read("demo/oldal.web/.settings.json") == #"{"guestReadable":true}"#)
    let trash = try store.trashContents("demo", user: admin, unlocks: [])
    #expect(trash.contains { $0.original.hasSuffix("oldal.web") && $0.kind == "web" })
    #expect((try fileManager.contentsOfDirectory(atPath: root.appendingPathComponent("demo").path)).allSatisfy { !$0.hasPrefix(".tn-upload-") })

    // HTTP: a végpont a beolvasás előtt ellenőrzi a jogot; a sikeres frissítés a .web címét és állapotát adja.
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let (session, token) = try await login(browser, name: "boss", password: "owner-password", path: "demo")
        let reply = try await browser.sendRequest(.POST, "/api/web-file/demo?web=oldal.web&name=kep.png",
                                                  headers: ["Cookie": session, "X-CSRF-Token": token, "Content-Type": "application/octet-stream"]) { request in
            request.body = ByteBuffer(string: "kep-3")
        }
        #expect(reply.status == .ok && reply.body.string.contains("\"url\":\"\\/demo\\/oldal.web\\/\""), "\(reply.status) \(reply.body.string)")
        #expect(read("demo/oldal.web/kep.png") == "kep-3")
        let anonymous = try await browser.sendRequest(.POST, "/api/web-file/demo?web=oldal.web&name=kep.png",
                                                      headers: ["X-CSRF-Token": token, "Content-Type": "application/octet-stream"]) { request in
            request.body = ByteBuffer(string: "rossz")
        }
        #expect(anonymous.status != .ok && read("demo/oldal.web/kep.png") == "kep-3")
    }
}

@Test func webFoldersOpenInTheSitemap() async throws {
    let fileManager = FileManager.default
    let root = fileManager.temporaryDirectory.appendingPathComponent("thinknodes-web-folder-\(UUID())")
    defer { try? fileManager.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("owner-password", cost: 4)
    try store.setUser(name: "boss", role: .admin, passwordHash: hash)
    try store.setUser(name: "writer", role: .editor, passwordHash: hash)
    let admin = try #require(try store.user(named: "boss")), writer = try #require(try store.user(named: "writer"))
    let project = try WorksheetPath(["demo"])
    _ = try store.open(project, user: admin)
    let site = root.appendingPathComponent("demo/oldal.web")
    try fileManager.createDirectory(at: site.appendingPathComponent("kep"), withIntermediateDirectories: true)
    try Data("<p>v1</p>".utf8).write(to: site.appendingPathComponent("index.html"))
    try Data("logo".utf8).write(to: site.appendingPathComponent("kep/logo.png"))
    try Data("{}".utf8).write(to: site.appendingPathComponent(".settings.json"))
    func read(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    // Tartalom: mappák elöl, rejtett elem (beállításfájl) nélkül; a kezelési jog a kérőé.
    let contents = try #require(try store.webContents(project: "demo", reference: "oldal.web", user: admin, unlocks: []))
    #expect(contents.entries.map(\.name) == ["kep", "index.html"] && contents.entries[0].children?.map(\.name) == ["logo.png"])
    #expect(contents.manageable && contents.url == "/demo/oldal.web/")
    #expect(throws: (any Error).self) { try store.webContents(project: "demo", reference: "oldal.web", user: writer, unlocks: []) }

    // Feltöltés egy megadott mappába (keresés nélkül): az azonos nevűt cseréli, nem létező mappába nem ír.
    _ = try store.writeWebFile(Data("logo-2".utf8), named: "logo.png", project: "demo", reference: "oldal.web", folder: ["kep"], user: admin, unlocks: [])
    _ = try store.writeWebFile(Data("gyoker".utf8), named: "logo.png", project: "demo", reference: "oldal.web", folder: [], user: admin, unlocks: [])
    #expect(read("demo/oldal.web/kep/logo.png") == "logo-2" && read("demo/oldal.web/logo.png") == "gyoker")
    #expect(throws: (any Error).self) { try store.writeWebFile(Data("x".utf8), named: "a.png", project: "demo", reference: "oldal.web", folder: ["nincs"], user: admin, unlocks: []) }
    #expect(throws: (any Error).self) { try store.writeWebFile(Data("x".utf8), named: "a.png", project: "demo", reference: "oldal.web", folder: [".."], user: admin, unlocks: []) }
    #expect(throws: (any Error).self) { try store.writeWebFile(Data("x".utf8), named: "kep", project: "demo", reference: "oldal.web", folder: [], user: admin, unlocks: []) }

    // Új mappa, átnevezés, ütközés, jog.
    _ = try store.createWebFolder(["kep"], named: "ikonok", project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(fileManager.fileExists(atPath: site.appendingPathComponent("kep/ikonok").path))
    #expect(throws: (any Error).self) { try store.createWebFolder([], named: "kep", project: "demo", reference: "oldal.web", user: admin, unlocks: []) }
    #expect(throws: (any Error).self) { try store.createWebFolder([], named: ".rejtett", project: "demo", reference: "oldal.web", user: admin, unlocks: []) }
    let renamed = try store.renameWebEntry(["kep", "logo.png"], to: "jel.png", project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(renamed.file == "kep/jel.png" && read("demo/oldal.web/kep/jel.png") == "logo-2")
    #expect(throws: (any Error).self) { try store.renameWebEntry(["index.html"], to: "logo.png", project: "demo", reference: "oldal.web", user: admin, unlocks: []) }
    #expect(throws: (any Error).self) { try store.renameWebEntry(["index.html"], to: "x.html", project: "demo", reference: "oldal.web", user: writer, unlocks: []) }

    // Lomtárba: egyenként látszik és visszaállítható (nem egész weboldalként); a .web marad.
    _ = try store.trashWebEntry(["kep", "jel.png"], project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    _ = try store.trashWebEntry(["kep", "ikonok"], project: "demo", reference: "oldal.web", user: admin, unlocks: [])
    #expect(read("demo/oldal.web/kep/jel.png") == nil && read("demo/oldal.web/index.html") == "<p>v1</p>")
    let trash = try store.trashContents("demo", user: admin, unlocks: [])
    let file = try #require(trash.first { $0.original == "oldal.web/kep/jel.png" })
    #expect(file.kind == "file" && trash.contains { $0.original == "oldal.web/kep/ikonok" && $0.kind == "folder" })
    #expect(!trash.contains { $0.kind == "web" })
    // A visszaállított elem a .web-en belül van: a .web címe jön vissza (a nyitott szerkesztők `webUpdated` jelzéséhez).
    let restored = try store.restoreTrash("demo", path: file.path, user: admin, unlocks: [])
    #expect(restored?.url == "/demo/oldal.web/")
    #expect(read("demo/oldal.web/kep/jel.png") == "logo-2")

    // HTTP: az oldaltérkép a .web tartalmát mutatja, az űrlap (szkript nélkül) visszairányít.
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let (session, token) = try await login(browser, name: "boss", password: "owner-password", path: "demo")
        let map = try await browser.sendRequest(.GET, "/demo/?map", headers: ["Cookie": session])
        #expect(map.body.string.contains("data-web=\"oldal.web\"") && map.body.string.contains("/demo/oldal.web/kep/jel.png"))
        #expect(map.body.string.contains("action=\"/api/web-form/demo\""))
        let form = try await browser.sendRequest(.POST, "/api/web-form/demo", headers: ["Cookie": session, "Content-Type": "application/x-www-form-urlencoded"]) { request in
            request.body = ByteBuffer(string: "action=rename&web=oldal.web&path=index.html&value=kezdo.html&page=demo&csrf=" + (token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? token))
        }
        #expect(form.status == .seeOther, "\(form.status)")
        #expect(read("demo/oldal.web/kezdo.html") == "<p>v1</p>")
        let upload = try await browser.sendRequest(.POST, "/api/web-file/demo?web=oldal.web&name=uj.css&dir=kep",
                                                   headers: ["Cookie": session, "X-CSRF-Token": token, "Content-Type": "application/octet-stream"]) { request in
            request.body = ByteBuffer(string: "a{}")
        }
        #expect(upload.status == .ok && read("demo/oldal.web/kep/uj.css") == "a{}", "\(upload.status) \(upload.body.string)")

        // A .web egésze az oldaltérképről: nyilvános ki / be, átnevezés (a rá mutató doboz linkje követi), lomtárba.
        var sheet = try store.load(project, user: admin)
        sheet.nodes = [Idea(id: "w1", text: "oldal", position: Point(x: 0, y: 0), link: NodeLink(kind: .web, target: "oldal.web"))]
        _ = try store.update(project, worksheet: sheet, user: admin)
        #expect(map.body.string.contains("value=\"web-rename\"") && map.body.string.contains("value=\"web-trash\""))
        func act(_ fields: String) async throws -> TestingHTTPResponse {
            try await browser.sendRequest(.POST, "/api/web-form/demo", headers: ["Cookie": session, "Content-Type": "application/x-www-form-urlencoded"]) { request in
                request.body = ByteBuffer(string: fields + "&page=demo&csrf=" + (token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? token))
            }
        }
        #expect(try await act("action=web-public&web=oldal.web&value=public").status == .seeOther)
        #expect(try store.webContents(project: "demo", reference: "oldal.web", user: admin, unlocks: [])?.publicWeb == true)
        #expect(try await act("action=web-public&web=oldal.web&value=internal").status == .seeOther)
        #expect(try store.webContents(project: "demo", reference: "oldal.web", user: admin, unlocks: [])?.publicWeb == false)
        #expect(try await act("action=web-rename&web=oldal.web&value=lap").status == .seeOther)
        #expect(fileManager.fileExists(atPath: root.appendingPathComponent("demo/lap.web").path))
        #expect(try store.load(project, user: admin).nodes.first?.link?.target == "lap.web")
        #expect(try await act("action=web-trash&web=lap.web").status == .seeOther)
        #expect(!fileManager.fileExists(atPath: root.appendingPathComponent("demo/lap.web").path))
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

    // A szerver csak az oldal változatát adja (a kliens ezzel kulcsolja a saját, böngészőben tartott képét), és kliens
    // készítette előnézetet nem tárol, a régről maradt feltöltött képet nem szolgálja ki.
    let page = try #require(try store.webPageVersion(request, user: owner, unlocks: []))
    let seen = try store.webPageVersion(request, user: outsider, unlocks: [])
    #expect(page != "0" && seen == page)
    try fakePNG(640, 400).write(to: root.appendingPathComponent("demo/.prezi.web.tn-preview.png"))
    let served = try #require(try store.webAsset(request, user: owner, unlocks: []))
    #expect(served.asset == nil)
    // Pillanatkép nélkül a lapnak nincs tárolt horgony-helye: az exportban a vonal a doboz széléhez fut.
    #expect(store.webAnchors(board, at: project).isEmpty)
    let line = try NSRegularExpression(pattern: #"<path class="wire-line"[^>]* d="([^"]*)""#)
    func wire(_ svg: String) -> String? { line.firstMatch(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { String(svg[Range($0.range(at: 1), in: svg)!]) } }
    let plain = wire(boardSVG(board, assetBase: "/demo"))
    #expect(worksheetMarkdown(board).contains("› `#gomb`"))

    // Pillanatkép: a lap szerkesztője mentheti; a doboz mezője után az exportban ez a kép és ezek a horgonyok érvényesek.
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(640, 400), anchors: [:], user: outsider, unlocks: []) }
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "box", image: fakePNG(640, 400), anchors: [:], user: owner, unlocks: []) }
    // Hosszú, keskeny oldal képe: a hosszabb oldala legfeljebb 16 000, a területe legfeljebb 4096² képpont.
    _ = try store.storeWebSnapshot(project, node: "web", image: fakePNG(1000, 16000), anchors: [:], user: owner, unlocks: [])
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(1000, 17000), anchors: [:], user: owner, unlocks: []) }
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(5000, 5000), anchors: [:], user: owner, unlocks: []) }
    let shot = try store.storeWebSnapshot(project, node: "web", image: fakePNG(640, 400), anchors: ["#gomb": [0.5, 0.5, 0.2, 0.2]], user: owner, unlocks: [])
    #expect(Idea.validWebSnapshot(shot))
    // A kép a .web mappa `_kepek` almappájában van (kívülről linkelhető), a kísérője rejtett; az oldal változata nem
    // változik tőle (nincs újratöltés, a szkript-jóváhagyás marad).
    let pictures = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("demo/prezi.web/_kepek").path)) ?? []
    #expect(pictures.contains { $0.hasSuffix("~web.png") && !$0.hasPrefix(".") } && pictures.contains { $0.hasPrefix(".") && $0.hasSuffix("~web.json") })
    #expect(try store.webPageVersion(request, user: owner, unlocks: []) == page)
    #expect(try store.webSnapshot(project, node: "web", user: outsider, unlocks: []).type == "image/png")
    #expect(try store.webSnapshotAnchors(project, node: "web", user: owner, unlocks: []) == ["#gomb": [0.5, 0.5, 0.2, 0.2]])
    board.nodes[0].webSnapshot = shot
    board = try store.update(project, worksheet: board, user: owner)
    #expect(store.webAnchors(board, at: project) == ["web": ["#gomb": [0.5, 0.5, 0.2, 0.2]]])
    // Az exportban a vonal a pillanatkép horgonyához fut (más, mint a doboz széléhez).
    let anchored = wire(boardSVG(board, assetBase: "/demo", anchors: store.webAnchors(board, at: project)))
    #expect(plain != nil && anchored != nil && plain != anchored)
    #expect(boardSVG(board, assetBase: "/demo").contains("/api/web-snapshot/demo?id=web&amp;v=" + shot))
    // A lap rajza (`/api/preview`, az oldaltérkép vászna, <img>-ként): a pillanatkép beágyazva, mert a képként betöltött
    // SVG külső címet nem tölt be.
    let snapshotPreview = try store.preview(project, user: owner)
    #expect(snapshotPreview.contains("data:image/png;base64," + fakePNG(640, 400).base64EncodedString()) && !snapshotPreview.contains("/api/web-snapshot/"))
    // A mező kikerül: a kép törlődik, a horgony-helyek vele; a rajzba nem kerül kliens készítette előnézet.
    board.nodes[0].webSnapshot = nil
    board = try store.update(project, worksheet: board, user: owner)
    #expect(throws: (any Error).self) { try store.webSnapshot(project, node: "web", user: owner, unlocks: []) }
    #expect(store.webAnchors(board, at: project).isEmpty)
    let drawing = try store.preview(project, user: owner)
    #expect(!drawing.contains("data:image/png;base64," + fakePNG(640, 400).base64EncodedString()))
    // Kép nélkül a horgonyhelyek kérése is 404 (a szerkesztő ebből tudja, hogy új képet kell készítenie).
    #expect(throws: (any Error).self) { try store.webSnapshotAnchors(project, node: "web", user: owner, unlocks: []) }
    // Kézzel feltöltött tartalékkép: külön fájl (`~kezi`), a rajzban készített kép híján ez áll; a mező törlésével törlődik.
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(300, 200), anchors: [:], user: outsider, unlocks: [], kind: .manual) }
    let manual = try store.storeWebSnapshot(project, node: "web", image: fakePNG(300, 200), anchors: [:], user: owner, unlocks: [], kind: .manual)
    #expect(Idea.validWebSnapshot(manual))
    let kept = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("demo/prezi.web/_kepek").path)) ?? []
    #expect(kept.contains { $0.hasSuffix("~web~kezi.png") })
    #expect(try store.webSnapshot(project, node: "web", user: outsider, unlocks: [], kind: .manual).type == "image/png")
    #expect(throws: (any Error).self) { try store.webSnapshot(project, node: "web", user: owner, unlocks: []) }
    board.nodes[0].webManual = manual
    board = try store.update(project, worksheet: board, user: owner)
    #expect(boardSVG(board, assetBase: "/demo").contains("/api/web-snapshot/demo?id=web&amp;kind=manual&amp;v=" + manual))
    #expect(try store.preview(project, user: owner).contains("data:image/png;base64," + fakePNG(300, 200).base64EncodedString()))
    let both = try store.storeWebSnapshot(project, node: "web", image: fakePNG(320, 200), anchors: [:], user: owner, unlocks: [])
    board.nodes[0].webSnapshot = both
    board = try store.update(project, worksheet: board, user: owner)
    #expect(boardSVG(board, assetBase: "/demo").contains("/api/web-snapshot/demo?id=web&amp;v=" + both))
    #expect(try store.webSnapshot(project, node: "web", user: owner, unlocks: [], kind: .manual).type == "image/png")
    // Passzív kép szeletekben: a fő kép (0.) viszi a szeletek magasságát, a többi utána jön; legfeljebb 4096 × 4096.
    let folder = root.appendingPathComponent("demo/prezi.web/_kepek").path
    let tiled = try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 4096), anchors: ["#a": [0.1, 0.2, 0.3, 0.05]], user: owner, unlocks: [], kind: .plain, tiles: [4096, 4096, 1200])
    #expect(tiled.hasPrefix("p") && Idea.validWebSnapshot(tiled))
    _ = try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 4096), anchors: [:], user: owner, unlocks: [], kind: .plain, part: 1)
    _ = try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 1200), anchors: [:], user: owner, unlocks: [], kind: .plain, part: 2)
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 1200), anchors: [:], user: owner, unlocks: [], kind: .plain, part: 3) }
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 5000), anchors: [:], user: owner, unlocks: [], kind: .plain, part: 1) }
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 1200), anchors: [:], user: owner, unlocks: [], part: 1) }
    let companion = try store.webSnapshotCompanion(project, node: "web", user: owner, unlocks: [], kind: .plain)
    #expect(companion.width == 800 && companion.height == 9392 && companion.tiles == [4096, 4096, 1200] && companion.anchors["#a"] != nil)
    #expect(try store.webSnapshot(project, node: "web", user: owner, unlocks: [], kind: .plain, part: 2).file.path.hasSuffix("~web~teljes-2.png"))
    #expect(((try? FileManager.default.contentsOfDirectory(atPath: folder + "/.slices")) ?? []).filter { $0.contains("~web~teljes-") }.count == 2)
    #expect(!((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).contains { $0.contains("~teljes-") })
    #expect(throws: (any Error).self) { try store.webSnapshot(project, node: "web", user: owner, unlocks: [], kind: .plain, part: 3) }
    // Új (egy szeletes) kép: a régi szeletek törlődnek, a többi kép marad.
    _ = try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 600), anchors: [:], user: owner, unlocks: [], kind: .plain)
    let after = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
    #expect(((try? FileManager.default.contentsOfDirectory(atPath: folder + "/.slices")) ?? []).isEmpty)
    // Vízszintesen is szeletelt (széles) oldal: sorok × oszlopok, sorfolytonos számozás; a kísérőben a teljes méret és az arány.
    let wideVersion = try store.storeWebSnapshot(project, node: "web", image: fakePNG(4096, 900), anchors: [:], user: owner, unlocks: [], kind: .plain, tiles: [900, 300], columns: [4096, 1000], span: 2.5)
    for part in 1...3 { _ = try store.storeWebSnapshot(project, node: "web", image: fakePNG(part % 2 == 1 ? 1000 : 4096, part < 2 ? 900 : 300), anchors: [:], user: owner, unlocks: [], kind: .plain, part: part) }
    #expect(throws: (any Error).self) { try store.storeWebSnapshot(project, node: "web", image: fakePNG(10, 10), anchors: [:], user: owner, unlocks: [], kind: .plain, part: 4) }
    let wide = try store.webSnapshotCompanion(project, node: "web", user: owner, unlocks: [], kind: .plain)
    #expect(wide.width == 5096 && wide.height == 1200 && wide.tiles == [900, 300] && wide.columns == [4096, 1000] && wide.span == 2.5)
    // A bélyegképen és a letöltött SVG-ben a doboz minden látható szelete (320 × 200-as doboz, 2,5-szeres szélesség: a 0. és
    // a 2. szelet), nem csak a fő kép; a nem látszó 1. és 3. nem kerül bele.
    board.nodes[0].webPlain = wideVersion
    board = try store.update(project, worksheet: board, user: owner)
    let tiledSVG = store.plainTiles(boardSVG(board, assetBase: "/demo"), sheet: board, path: project)
    #expect(tiledSVG.contains("&amp;part=0\"") && tiledSVG.contains("&amp;part=2\"") && !tiledSVG.contains("&amp;part=1\"") && !tiledSVG.contains("&amp;part=3\""))
    let tiledThumb = try store.preview(project, user: owner)
    #expect(tiledThumb.contains(fakePNG(4096, 300).base64EncodedString()) && tiledThumb.contains(fakePNG(4096, 900).base64EncodedString())
            && !tiledThumb.contains("&amp;part="))
    board.nodes[0].webPlain = nil
    board = try store.update(project, worksheet: board, user: owner)
    _ = try store.storeWebSnapshot(project, node: "web", image: fakePNG(800, 600), anchors: [:], user: owner, unlocks: [], kind: .plain)
    #expect(((try? FileManager.default.contentsOfDirectory(atPath: folder + "/.slices")) ?? []).isEmpty)
    #expect(!after.contains { $0.contains("~teljes-") } && after.contains { $0.hasSuffix("~web~teljes.png") } && after.contains { $0.hasSuffix("~web~kezi.png") })
    #expect(try store.webSnapshotCompanion(project, node: "web", user: owner, unlocks: [], kind: .plain).tiles == nil)
    try store.removeWebSnapshot(project, node: "web", user: owner, unlocks: [], kind: .plain)
    board.nodes[0].webSnapshot = nil; board.nodes[0].webManual = nil
    board = try store.update(project, worksheet: board, user: owner)
    #expect(throws: (any Error).self) { try store.webSnapshot(project, node: "web", user: owner, unlocks: [], kind: .manual) }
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
        #expect(reply.status == .ok && reply.body.string == "{\"page\":\"" + page + "\"}")
        try directory.createDirectory(at: root.appendingPathComponent("demo/ures.web"), withIntermediateDirectories: true)
        try Data("<!doctype html><p>x</p>".utf8).write(to: root.appendingPathComponent("demo/ures.web/index.html"))
        let card = try await get(browser, "/demo/ures.web/_tn-preview?w=320&h=200")
        #expect(card.headers.first(name: .contentType) == "image/svg+xml" && card.body.string.contains("Élő weboldal"))
        // Előnézet nem tölthető fel: a végpont megszűnt.
        let gone = try await browser.sendRequest(.PUT, "/api/web-preview?target=/demo/prezi.web/&w=320&h=200", headers: ["Content-Type": "image/png"]) { request in
            request.body = ByteBuffer(data: fakePNG(640, 400))
        }
        #expect(gone.status == .notFound || gone.status == .forbidden || gone.status == .methodNotAllowed)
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

/// Szkriptes .web: a projekt beállítása dönt, minden mostani, módosított és új oldalra; beállítás nélkül csak a szerkesztő hídja
/// fut (CSP). Beállítani csak adminisztrátor tud; a doboz `webScripts` mezője és az adminisztrátori teendő követi.
@Test func webPagesFollowTheProjectPermission() async throws {
    let fileManager = FileManager.default
    let root = fileManager.temporaryDirectory.appendingPathComponent("thinknodes-webjs-\(UUID())")
    defer { try? fileManager.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("presentation-password", cost: 4)
    try store.setUser(name: "boss", role: .admin, passwordHash: hash)
    try store.setUser(name: "writer", role: .editor, passwordHash: hash)
    let admin = try #require(try store.user(named: "boss"))
    let writer = try #require(try store.user(named: "writer"))
    let project = try WorksheetPath(["demo"])
    var board = try store.open(project, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    func write(_ text: String, _ path: String) throws {
        let url = root.appendingPathComponent(path)
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    try write(#"<!doctype html><title>App</title><script src="app.js"></script>"#, "demo/app.web/index.html")
    try write("document.title = 'fut';", "demo/app.web/app.js")
    try write(#"<button onclick="go()">Gomb</button>"#, "demo/inline.web/index.html")
    try write("<title>Sima</title><p>Nincs benne szkript, a button szó és az on= szöveg sem az.</p>", "demo/plain.web/index.html")
    try write("hidden", "demo/app.web/.settings-extra")

    // Felismerés.
    #expect(WebScripts.containsScript(Data(#"<SCRIPT type="module">"#.utf8)))
    #expect(WebScripts.containsScript(Data(#"<img src=x onerror="a()">"#.utf8)))
    #expect(WebScripts.containsScript(Data(#"<a href=" javascript:void(0)">"#.utf8)))
    #expect(!WebScripts.containsScript(Data("<p>description = button on = off</p><scripted>".utf8)))
    let appDirectory = root.appendingPathComponent("demo/app.web")
    let pending = store.webScripts.status(of: appDirectory, path: "demo/app.web", maxAge: 0)
    #expect(pending.state == .pending && Set(pending.scripts) == ["app.js", "index.html"])
    #expect(store.webScripts.status(of: root.appendingPathComponent("demo/plain.web"), path: "demo/plain.web").state == nil)
    #expect(store.webScripts.status(of: root.appendingPathComponent("demo/inline.web"), path: "demo/inline.web").state == .pending)
    #expect(try store.adminMessages().first { $0.kind == .webScripts }?.count == 2)
    // Az admin oldal megnyitása után a jelvény (a néző adminnál) csak az azután érkezett kérelmeket számolja.
    try store.markAdminSeen(admin.name, now: Date().addingTimeInterval(60))
    #expect(try store.adminMessages(for: admin.name).first { $0.kind == .webScripts } == nil)
    #expect(try store.adminMessages().first { $0.kind == .webScripts }?.count == 2)

    // A doboz mezője olvasáskor.
    board.nodes = [Idea(id: "app", text: "App", position: Point(x: 0, y: 0), link: NodeLink(kind: .web, target: "app.web")),
                   Idea(id: "plain", text: "Sima", position: Point(x: 0, y: 200), link: NodeLink(kind: .web, target: "plain.web"))]
    _ = try store.update(project, worksheet: board, user: admin)
    var loaded = try store.load(project, user: admin)
    #expect(loaded.nodes.first { $0.id == "app" }?.webScripts == "pending")
    #expect(loaded.nodes.first { $0.id == "plain" }?.webScripts == nil)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let host: HTTPHeaders = ["Host": "localhost:8888"]
        func scriptSource(_ url: String) async throws -> String {
            let page = try await get(browser, url, headers: host)
            #expect(page.status == .ok)
            let csp = try #require(page.headers.first(name: "Content-Security-Policy"))
            return String(try #require(csp.split(separator: ";").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix("script-src") }))
                .trimmingCharacters(in: .whitespaces)
        }
        // Beállítás nélkül: csak a híd (nincs beágyazott szkript, eval, saját fájl).
        #expect(try await scriptSource("/demo/app.web/") == "script-src http://localhost:8888/web-bridge.js")
        #expect(try await scriptSource("/demo/plain.web/") == "script-src http://localhost:8888/web-bridge.js")
        // A nem HTML fájl (pl. a .web-be tett SVG oldal) sem kap szkriptjogot.
        #expect(try await get(browser, "/demo/app.web/app.js", headers: host).headers.first(name: "Content-Security-Policy")?
            .contains("script-src http://localhost:8888/web-bridge.js;") == true)

        // Csak az Admin állíthatja, ismert nevekkel; egy beállítás a projekt minden oldalára.
        func allow(_ names: String?) -> DocumentAction { DocumentAction(scope: "project", action: "scripts", value: names) }
        #expect(throws: (any Error).self) { try store.manage(project, operation: allow("scripts"), user: writer, unlocks: []) }
        #expect(throws: (any Error).self) { try store.manage(project, operation: allow(nil), user: admin, unlocks: []) }
        #expect(throws: (any Error).self) { try store.manage(project, operation: allow("scripts,minden"), user: admin, unlocks: []) }
        #expect(store.webScripts.project("demo") == nil)
        _ = try store.manage(project, operation: allow("scripts"), user: admin, unlocks: [])
        let running = "script-src http://localhost:8888/web-bridge.js http://localhost:8888/demo/app.web/_tn-assets/public/app.web/ 'unsafe-inline' 'unsafe-eval'"
        #expect(try await scriptSource("/demo/app.web/") == running)
        #expect(try await scriptSource("/demo/inline.web/").hasSuffix("'unsafe-inline' 'unsafe-eval'"))
        #expect(store.webScripts.pending().isEmpty && store.rasterProjects().first { $0.name == "demo" }?.web == [.scripts])
        #expect(try store.adminMessages().first { $0.kind == .webScripts } == nil)
        loaded = try store.load(project, user: admin)
        #expect(loaded.nodes.first { $0.id == "app" }?.webScripts == "approved")
        // Módosított és új oldal: ugyanaz a beállítás.
        try write("document.title = 'mas tartalom, mas hossz';", "demo/app.web/app.js")
        #expect(try await scriptSource("/demo/app.web/") == running)
        try write("<script>uj()</script>", "demo/later.web/index.html")
        #expect(try await scriptSource("/demo/later.web/").hasSuffix("'unsafe-eval'"))

        // Letiltva: semmi nem fut, de ez döntés: az adminisztrátornak nincs teendője.
        _ = try store.manage(project, operation: allow(""), user: admin, unlocks: [])
        #expect(try await scriptSource("/demo/app.web/") == "script-src http://localhost:8888/web-bridge.js")
        #expect(store.webScripts.project("demo") == [] && store.webScripts.pending().isEmpty)
        #expect(store.webScripts.status(of: appDirectory, path: "demo/app.web", maxAge: 0).state == .pending)
        // JavaScript nélkül a csak vele értelmes engedélyek nem maradnak be.
        _ = try store.manage(project, operation: allow("assets,libraries,data,modals,forms"), user: admin, unlocks: [])
        #expect(store.webScripts.project("demo") == [.assets, .forms])
    }
}

/// Az induláskori bejárás a még meg nem nyitott lapok .web oldalait is a váró listára teszi; a rejtett mappák (lomtár)
/// kimaradnak. A korábbi, oldalankénti jóváhagyás fájlja nem ad engedélyt.
@Test func startupScanListsUndecidedWebPages() throws {
    let fileManager = FileManager.default
    let root = fileManager.temporaryDirectory.appendingPathComponent("thinknodes-webjs-scan-\(UUID())")
    defer { try? fileManager.removeItem(at: root) }
    for (path, text) in [("demo/a/old.web/index.html", "<script>1</script>"), ("demo/.trash/gone.web/index.html", "<script>2</script>"),
                         ("demo/plain.web/index.html", "<p>"), ("kesz/x.web/index.html", "<script>3</script>"),
                         ("kesz/.settings.json", #"{"webScripts": true}"#),
                         (".web-approvals.json", #"{"approved": [{"by": "boss", "date": 1, "fingerprint": "x", "path": "demo/a/old.web"}], "pending": []}"#)] {
        let url = root.appendingPathComponent(path)
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    let scripts = WebScripts(root: root)
    scripts.scanAll()
    #expect(scripts.pending().map(\.path) == ["demo/a/old.web"] && scripts.pending().first?.missing == ["scripts"])
    // A korábbi egyetlen kapcsoló: ugyanaz, mint eddig (JavaScript és külső elérés).
    #expect(scripts.project("kesz") == [.scripts, .assets, .libraries, .data, .frames])
    #expect(scripts.status(of: root.appendingPathComponent("kesz/x.web"), path: "kesz/x.web").state == .approved)
}

/// Az oldal saját betűje és JS-modulja átlátszatlan originből, süti nélküli CORS-kéréssel jön: ezek a bérlet címén süti
/// nélkül is kiszolgálhatók, más fájl (HTML, adat, kép, a .web-en kívüli) nem; rossz süti soha nem jó.
@Test func ownFontsAndModulesLoadWithoutTheLeaseCookie() throws {
    let lease = UUID()
    func request(_ asset: [String], outside: [String]? = nil) throws -> WebPresentationRequest {
        WebPresentationRequest(project: "demo", reference: try WebPresentationReference("app.web"), asset: asset, trailingSlash: false, lease: lease, outside: outside)
    }
    for name in ["betu.woff2", "Betu.TTF", "app.mjs", "app.js"] { #expect(WebPresentationSessions.cookieless(try request(["fonts", name])), "\(name)") }
    for name in ["index.html", "adat.json", "kep.png", "lista.csv"] { #expect(!WebPresentationSessions.cookieless(try request([name])), "\(name)") }
    #expect(!WebPresentationSessions.cookieless(try request(["app.js"], outside: ["kozos", "app.js"])))
    let sessions = WebPresentationSessions(), session = SessionID(string: "munkamenet")
    let grant = sessions.issue(session: session, scope: "/demo/app.web/")
    #expect(sessions.session(lease: grant.id, scope: "/demo/app.web/", cookie: nil) == nil)
    #expect(sessions.session(lease: grant.id, scope: "/demo/app.web/", cookie: nil, cookieless: true)?.string == session.string)
    #expect(sessions.session(lease: grant.id, scope: "/demo/app.web/", cookie: "rossz", cookieless: true) == nil)
    #expect(sessions.session(lease: grant.id, scope: "/demo/masik.web/", cookie: nil, cookieless: true) == nil)
}

/// Valódi (dekódolható) PNG zajjal, tömörítés nélküli deflate-blokkokkal: a mérete a képpontokkal arányos (RGB).
private func noisePNG(_ width: Int, _ height: Int) -> Data {
    func be(_ value: UInt32) -> [UInt8] { [UInt8(value >> 24 & 0xff), UInt8(value >> 16 & 0xff), UInt8(value >> 8 & 0xff), UInt8(value & 0xff)] }
    var table = [UInt32](repeating: 0, count: 256)
    for n in 0..<256 { var c = UInt32(n); for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }; table[n] = c }
    func crc(_ bytes: [UInt8]) -> UInt32 { ~bytes.reduce(UInt32(0xFFFFFFFF)) { table[Int(($0 ^ UInt32($1)) & 0xff)] ^ ($0 >> 8) } }
    func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] { let typed = Array(type.utf8) + body; return be(UInt32(body.count)) + typed + be(crc(typed)) }
    var random: UInt32 = 12345
    var raw: [UInt8] = []
    raw.reserveCapacity((width * 3 + 1) * height)
    for _ in 0..<height {
        raw.append(0)
        for _ in 0..<(width * 3) { random = random &* 1103515245 &+ 12345; raw.append(UInt8(random >> 16 & 0xff)) }
    }
    var a: UInt32 = 1, b: UInt32 = 0
    for byte in raw { a = (a + UInt32(byte)) % 65521; b = (b + a) % 65521 }
    var deflate: [UInt8] = [0x78, 0x01]
    var offset = 0
    while offset < raw.count {
        let count = min(65535, raw.count - offset), last: UInt8 = offset + count == raw.count ? 1 : 0
        deflate += [last, UInt8(count & 0xff), UInt8(count >> 8), UInt8(~count & 0xff), UInt8(~count >> 8 & 0xff)]
        deflate += raw[offset..<(offset + count)]
        offset += count
    }
    deflate += be((b << 16) | a)
    let header = be(UInt32(width)) + be(UInt32(height)) + [8, 2, 0, 0, 0]
    return Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a] + chunk("IHDR", header) + chunk("IDAT", deflate) + chunk("IEND", []))
}

/// A háttérben készülő bélyegkép a nagy (1,5 MB fölötti, pl. Safari PNG-) .web-képnek is elkészíti a kicsinyített
/// másolatát, és azt ágyazza a rajzba – nem marad a helyén szerveres cím, amelyet a raszterező nem tölt be (2026-12-09).
@Test(.enabled(if: PreviewRaster.available)) func thumbnailEmbedsLargeWebSnapshot() async throws {
    let directory = FileManager.default
    let root = directory.temporaryDirectory.appendingPathComponent("thinknodes-web-thumb-\(UUID())")
    defer { try? directory.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "owner", role: .admin, passwordHash: try Bcrypt.hash("owner-password", cost: 4))
    let owner = try #require(try store.user(named: "owner"))
    let project = try WorksheetPath(["demo"])
    var board = try store.open(project, user: owner)
    let site = root.appendingPathComponent("demo/oldal.web")
    try directory.createDirectory(at: site, withIntermediateDirectories: true)
    try Data("<!doctype html><p>Oldal</p>".utf8).write(to: site.appendingPathComponent("index.html"))
    var web = Idea(id: "web", text: "Oldal", position: Point(x: 0, y: 0), width: 800, height: 600, link: NodeLink(kind: .web, target: "oldal.web"))
    web.webView = "live"
    board.nodes = [web]
    board = try store.update(project, worksheet: board, user: owner)
    let image = noisePNG(900, 620)
    #expect(image.count > WorksheetStore.webEmbedLimit)
    board.nodes[0].webSnapshot = try store.storeWebSnapshot(project, node: "web", image: image, anchors: [:], user: owner, unlocks: [])
    board = try store.update(project, worksheet: board, user: owner)
    var made = false
    for _ in 0..<200 {
        if case .ready = try store.thumbnailState(project, user: owner) { made = true; break }
        try await Task.sleep(nanoseconds: 100_000_000)
    }
    #expect(made)
    let folder = root.appendingPathComponent("demo")
    let drawing = try #require(try directory.contentsOfDirectory(atPath: folder.path).first { $0.hasSuffix(".preview.svg") })
    let svg = try String(contentsOf: folder.appendingPathComponent(drawing), encoding: .utf8)
    #expect(!svg.contains("/api/web-snapshot/"), "a kép helyén nem maradhat szerveres cím")
    #expect(svg.contains("node-site-preview\" href=\"data:image/webp;base64,"))
}

/// Részletes projektengedély: a felismerés megmondja, mi kell az oldalnak, a CSP pedig engedélyenként nyílik; a ténylegesen
/// külső címről töltő oldal szerveres képe kimarad.
@Test func externalWebResourcesFollowTheDetailedPermission() async throws {
    // Felismerés: betöltő elemek, CSS; hivatkozás, preconnect, relatív cím nem.
    #expect(WebScripts.containsExternal(Data(#"<script src="https://cdn.tailwindcss.com"></script>"#.utf8)))
    #expect(WebScripts.containsExternal(Data(#"<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter">"#.utf8)))
    #expect(WebScripts.containsExternal(Data(#"<img alt=x src='//example.com/a.png'>"#.utf8)))
    #expect(WebScripts.containsExternal(Data(#"body { background: url("https://example.com/bg.jpg") }"#.utf8)))
    #expect(WebScripts.containsExternal(Data(#"@import "https://example.com/a.css";"#.utf8)))
    #expect(!WebScripts.containsExternal(Data(#"<a href="https://example.com">Link</a><link rel="preconnect" href="https://fonts.gstatic.com">"#.utf8)))
    #expect(!WebScripts.containsExternal(Data(#"<img src="img/a.png" data-src="https://x.com/a.png"><link rel="canonical" href="https://x.com/">"#.utf8)))
    #expect(WebScripts.externalReferences(in: #"<link href="https://a.com/s.css" rel=stylesheet>"#) == ["https://a.com/s.css"])

    #expect(WebScripts.externalNeeds(in: #"<script src="https://cdn.tailwindcss.com"></script>"#) == [.scripts, .libraries])
    #expect(WebScripts.externalNeeds(in: #"<iframe src="https://example.com/"></iframe><img src="https://a.com/x.png">"#) == [.frames, .assets])
    #expect(WebScripts.externalNeeds(in: #"<a href="https://example.com">Link</a>"#).isEmpty)

    let fileManager = FileManager.default
    let root = fileManager.temporaryDirectory.appendingPathComponent("thinknodes-webext-\(UUID())")
    defer { try? fileManager.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("presentation-password", cost: 4)
    try store.setUser(name: "boss", role: .admin, passwordHash: hash)
    let admin = try #require(try store.user(named: "boss"))
    let project = try WorksheetPath(["demo"])
    _ = try store.open(project, user: admin)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: admin, unlocks: [])
    func write(_ text: String, _ path: String) throws {
        let url = root.appendingPathComponent(path)
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    // Szkript nélkül, csak külső stíluslap (CSS fájlból is felismeri).
    try write(#"<!doctype html><title>Fonts</title><link rel="stylesheet" href="css/main.css"><p>Szia</p>"#, "demo/fonts.web/index.html")
    try write(#"@import url("https://fonts.googleapis.com/css2?family=Inter"); body { font-family: Inter }"#, "demo/fonts.web/css/main.css")
    let directory = root.appendingPathComponent("demo/fonts.web")
    let reference = try WebPresentationReference("fonts.web")
    let pending = store.webScripts.status(of: directory, path: "demo/fonts.web", maxAge: 0)
    #expect(pending.state == .pending && pending.needs == [.assets] && !pending.external && pending.scripts == ["css/main.css"])
    #expect(store.webScripts.pending().first { $0.path == "demo/fonts.web" }?.missing == ["assets"])
    #expect(!store.webNeedsNetwork(project: "demo", reference: reference))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let host: HTTPHeaders = ["Host": "localhost:8888"]
        func policy() async throws -> [String: String] {
            let page = try await get(browser, "/demo/fonts.web/", headers: host)
            #expect(page.status == .ok)
            let csp = try #require(page.headers.first(name: "Content-Security-Policy"))
            var result: [String: String] = [:]
            for part in csp.split(separator: ";") {
                let words = part.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
                if let name = words.first { result[String(name)] = words.count > 1 ? String(words[1]) : "" }
            }
            return result
        }
        func allow(_ set: WebPermission.Set) throws {
            _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "scripts", value: WebPermission.names(set).joined(separator: ",")), user: admin, unlocks: [])
        }
        // Beállítás nélkül nincs külső forrás.
        let before = try await policy()
        #expect(!(before.values.contains { $0.contains("https:") }))
        #expect(before["frame-src"] == nil && before["sandbox"] == "allow-scripts" && before["form-action"] == "'none'")

        // Belső: a saját szkript fut, űrlap és párbeszédablak van, külső forrás nincs.
        try allow(WebPermission.own)
        let own = try await policy()
        #expect(own["script-src"] == "http://localhost:8888/web-bridge.js http://localhost:8888/demo/fonts.web/_tn-assets/public/fonts.web/ 'unsafe-inline' 'unsafe-eval'")
        #expect(own["worker-src"]?.contains("blob:") == true && own["sandbox"] == "allow-scripts allow-forms allow-modals")
        #expect(own["form-action"] == "'self' http://localhost:8888")
        #expect(!(own.values.contains { $0.contains("https:") || $0.contains("wss:") }) && own["frame-src"] == nil)
        #expect(store.webScripts.status(of: directory, path: "demo/fonts.web", maxAge: 0).state == .pending)
        #expect(!store.webNeedsNetwork(project: "demo", reference: reference))

        // Csak külső betű, stílus, kép: a többi zárva marad, szkript sem fut.
        try allow([.assets])
        let assets = try await policy()
        for directive in ["style-src", "img-src", "font-src", "media-src"] { #expect(assets[directive]?.hasSuffix(" https:") == true, "\(directive)") }
        #expect(assets["script-src"] == "http://localhost:8888/web-bridge.js" && assets["connect-src"] == "'self' http://localhost:8888")
        #expect(assets["sandbox"] == "allow-scripts" && assets["frame-src"] == nil && assets["form-action"] == "'none'")
        #expect(store.webScripts.status(of: directory, path: "demo/fonts.web", maxAge: 0).state == .approved)
        #expect(store.webNeedsNetwork(project: "demo", reference: reference))

        // Minden.
        try allow(WebPermission.all)
        let after = try await policy()
        for directive in ["script-src", "style-src", "img-src", "font-src", "media-src", "connect-src", "frame-src", "form-action"] {
            #expect(after[directive]?.split(separator: " ").contains("https:") == true, "\(directive)")
        }
        #expect(after["connect-src"]?.contains("wss:") == true)
        #expect(after["style-src"]?.contains("'unsafe-inline'") == true)
        // Az oldal elszigetelve marad, a felső ablakot nem navigálhatja.
        #expect(after["sandbox"] == "allow-scripts allow-forms allow-modals allow-popups allow-popups-to-escape-sandbox allow-downloads")
        #expect(after["object-src"] == "'none'")
        #expect(!(after.values.contains { $0.split(separator: " ").contains("http:") }))
        // A szerveres kép (csak a saját szerver felé kapcsolódik) ilyen oldalt nem készít.
        #expect(store.webNeedsNetwork(project: "demo", reference: reference))
    }
}
