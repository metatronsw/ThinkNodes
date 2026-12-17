import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Munkalap: teljes HTTP-körút, formátum, útvonalak, első adminisztrátor.

@Test func worksheetRoundTrip() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }

    let route = try WorksheetPath(["gondolatok", "mégnincsilyen"])
    let path = route.url
    let file = root.appendingPathComponent("gondolatok/mégnincsilyen/mégnincsilyen.thnode")
    let password = UUID().uuidString
    let hash = try Bcrypt.hash(password, cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "editor", role: .editor, passwordHash: hash)
    try store.setUser(name: "shared", role: .editor, passwordHash: hash)
    try store.setUser(name: "outsider", role: .editor, passwordHash: hash)

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let beforeOpen = try await get(browser, "/api/worksheet/\(path)")
        verify(beforeOpen.status == .notFound)
        let guestOpen = try await get(browser, "/\(path)")
        verify(guestOpen.status == .notFound)
        verify(guestOpen.body.string.contains("Ez az oldal nem létezik"))
        verify(guestOpen.body.string.contains("href=\"/login\""))
        let invalid = try await get(browser, "/nincs.ilyen")
        verify(invalid.status == .notFound)
        verify(invalid.headers.first(name: .contentType)?.hasPrefix("text/html") == true)
        verify(invalid.body.string.contains("href=\"/\""))
        verify(!FileManager.default.fileExists(atPath: file.path))
        let creator = try #require(try store.user(named: "editor"))
        let project = try WorksheetPath(["gondolatok"])
        _ = try store.open(project, user: creator)
        for (action, value) in [("mode", "public"), ("grant", "shared")] {
            _ = try store.manage(project, operation: DocumentAction(scope: "project", action: action, value: value), user: creator, unlocks: [])
        }
        _ = try store.open(route, user: creator)
        let editor = try await login(browser, name: "editor", password: password, path: path)
        let newParent = try await get(browser, "/gondolatok/?map", headers: ["Cookie": editor.cookie])
        verify(newParent.status == .ok)
        // A mappa oldaltérképe: a cím sorában nincs útvonal-kiírás (a fejléc útvonala mutatja).
        verify(!newParent.body.string.contains("main-worksheet-indicator") && newParent.body.string.contains("id=\"sitemap\"") && !newParent.body.string.contains("viewer-heading-credits"))
        verify(FileManager.default.fileExists(atPath: file.path))
        verify(FileManager.default.fileExists(atPath: root.appendingPathComponent("gondolatok/gondolatok.thnode").path))
        let index = try await get(browser, "/")
        // A főoldali kártya: név, a főlap bélyegképe (16 : 10), az utolsó szerkesztés ideje, a létrehozó és a szerkesztők.
        verify(index.body.string.contains("class=\"sub-preview preview-link home-card\""))
        verify(index.body.string.contains("src=\"/api/thumbnail/gondolatok/gondolatok?v=") && index.body.string.contains("title=\"Utolsó szerkesztés\""))
        verify(!index.body.string.contains("project-background"))
        verify(index.body.string.contains("class=\"button header-button\" href=\"/utmutato.html\""))
        let guide = try await get(browser, "/utmutato.html")
        verify(guide.status == .ok && guide.body.string.contains("Példák a vásznon"))
        verify(guide.body.string.contains("<kbd>Ctrl</kbd>") && guide.body.string.contains("/site-mode.js"))
        let openedAgain = try await get(browser, "/\(path)", headers: ["Cookie": editor.cookie])
        verify(openedAgain.status == .ok)
        let guestPrivate = try await get(browser, "/export/svg/\(path)")
        verify(guestPrivate.status == .ok)

        let owner = try #require(try store.user(named: "editor"))
        var worksheet = try store.load(route, user: owner)
        verify(worksheet.title == "mégnincsilyen")
        verify(worksheet.revision == 1)
        worksheet.background = "@0"
        worksheet.text = "**A munkalap bevezetője**"
        worksheet.nodes = [
            Idea(id: "elso", text: "# Első <ötlet>\n\n## Próba\n\n**Szöveg**",
                 position: Point(x: -250, y: 0), width: 260, height: 160),
            Idea(id: "masodik", text: "Második ötlet", position: Point(x: 250, y: 0), shape: .ellipse)
        ]
        worksheet.edges = [
            Connection(id: "kapcsolat", source: "elso", target: ConnectionTarget(node: "masodik"), startArrow: true),
            Connection(id: "szabad", source: "masodik", target: ConnectionTarget(point: Point(x: 810, y: 12)), appearance: .dashed),
            Connection(id: "szabad-kezdet", sourcePoint: Point(x: -410, y: -170),
                       target: ConnectionTarget(point: Point(x: -250, y: -70)), type: .rope,
                       color: "@4", size: 2, startArrow: true, endArrow: false, label: "Szabad vonal")
        ]
        let noLogin = try await browser.sendRequest(.PUT, "/api/worksheet/\(path)")
        verify(noLogin.status == .unauthorized)
        let admin = try await login(browser, name: "admin", password: password, path: path)
        let saved = try await save(browser, path: path, worksheet: worksheet, session: editor)
        verify(saved.status == .ok)
        verify(saved.headers.first(name: .eTag) == "\"2\"")
        verify(try store.load(route, user: nil).nodes.count == 2)
        let stale = try await save(browser, path: path, worksheet: worksheet, session: editor)
        verify(stale.status == .preconditionFailed)

        let shared = try await login(browser, name: "shared", password: password, path: path)
        let outsider = try await login(browser, name: "outsider", password: password, path: path, canEdit: false)
        let childURL = "/api/subworksheet/" + path + "/terv"
        let headers: HTTPHeaders = ["Cookie": shared.cookie, "X-CSRF-Token": shared.csrf]
        try await roundTripSubsheet(browser, path: path, file: file, parent: worksheet, shared: shared, childURL: childURL, headers: headers)
        let parent = try await get(browser, "/" + path + "/?map")
        // A mappa címe az oldaltérkép: a fában az almappa és a lapja.
        verify(parent.body.string.contains("data-sitemap-tree") && parent.body.string.contains("<summary><a href=\"/" + path + "/terv/?map\">"))
        verify(try await browser.sendRequest(.POST, childURL, headers: headers).status == .conflict)
        for cookie in [editor.cookie, admin.cookie, shared.cookie] {
            let home = try await get(browser, "/", headers: ["Cookie": cookie])
            verify(!home.body.string.contains("href=\"/" + path + "/?map\""))
        }
        let outsidersView = try await get(browser, "/\(path)/?map", headers: ["Cookie": outsider.cookie])
        verify(outsidersView.status == .ok)
        verify(!outsidersView.body.string.contains("aria-label=\"Szerkesztés\""))
        let tampered = try await save(browser, path: path, worksheet: worksheet, session: outsider)
        verify(tampered.status == .forbidden)
        // A meghívott szerkesztő nem kezelheti a szerkesztőket; a létrehozó és az admin igen.
        // (Az oldaltérkép Szerkesztők kezelése panelje: csak a létrehozónak és az adminnak, a projekt gyökerén.)
        verify(!(try await get(browser, "/" + project.url + "/?map", headers: ["Cookie": shared.cookie]).body.string.contains("data-editor-manager")))
        let managed = try await get(browser, "/" + project.url + "/?map", headers: ["Cookie": admin.cookie]).body.string
        verify(managed.contains("data-editor-manager") && managed.contains("· shared\""))
        verify(!(try await get(browser, "/\(path)/?map", headers: ["Cookie": admin.cookie]).body.string.contains("data-editor-manager")))

        try await roundTripViewsAndExports(browser, path: path, editor: editor)
        try await roundTripAdminAndDelete(browser, store: store, root: root, file: file, path: path, password: password, editor: editor, admin: admin)
    }
}

// A worksheetRoundTrip szakaszai külön függvényben: egyetlen, sok await-et tartalmazó async függvény fordítása
// (kódgenerálás) 1,5 GB fölötti memóriát kért; szakaszokra bontva töredéke.

/// Allap a megosztott szerkesztővel: csatolmány, kép és SVG feltöltése, rajz, előnézet, bélyegkép.
private func roundTripSubsheet(_ browser: some TestingApplicationTester, path: String, file: URL, parent: Worksheet, shared: (cookie: String, csrf: String),
                               childURL: String, headers: HTTPHeaders) async throws {
    let created = try await browser.sendRequest(.POST, childURL, headers: headers)
    verify(created.status == .ok)
    let child = try created.content.decode(Worksheet.self)
    verify(child.title == "terv" && child.nodes.isEmpty && child.edges.isEmpty)
    verify(child.creator == "shared")
    verify(child.background == parent.background)
    verify(child.creator == "shared")
    let attachmentURL = "/api/attachment/" + path + "/terv?name="
    let source = #"{"title":"Táblázat","rows":[]}"#
    let attachmentHeaders: HTTPHeaders = [
        "Cookie": shared.cookie, "X-CSRF-Token": shared.csrf, "Content-Type": "application/octet-stream"
    ]
    func upload(_ name: String, headers: HTTPHeaders) async throws -> HTTPStatus {
        try await browser.sendRequest(.POST, attachmentURL + encodeQuery(name), headers: headers) { request in
            request.body = ByteBuffer(string: source)
        }.status
    }
    verify(try await upload("adat.json", headers: [:]) == .unauthorized)
    verify(try await upload("adat.json", headers: ["Cookie": shared.cookie]) == .forbidden)
    verify(try await upload("../adat.json", headers: attachmentHeaders) == .badRequest)
    verify(try await upload("hamis.png", headers: attachmentHeaders) == .unsupportedMediaType)
    verify(try await upload("adat.json", headers: attachmentHeaders) == .created)
    verify(try await upload("adat.json", headers: attachmentHeaders) == .conflict)
    let downloaded = try await get(browser, attachmentURL + "adat.json&inline=1")
    verify(downloaded.status == .ok && downloaded.body.string == source)
    verify(downloaded.headers.first(name: .contentDisposition)?.hasPrefix("attachment;") == true)
    verify(try await get(browser, "/api/worksheet/" + path + "/terv/adat").status == .notFound)
    let flatDocument = file.deletingLastPathComponent().appendingPathComponent("terv/adat.json")
    verify(try String(contentsOf: flatDocument, encoding: .utf8) == source)
    verify(!FileManager.default.fileExists(atPath: flatDocument.deletingLastPathComponent().appendingPathComponent(".attachments").path))
    verify(try await browser.sendRequest(.POST, "/api/subworksheet/" + path + "/terv/adat", headers: headers).status == .ok)
    let childView = try await get(browser, "/" + path + "/terv/?map")
    verify(childView.body.string.contains("adat.json"))
    let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jWZkAAAAASUVORK5CYII="))
    var mediaHeaders = headers
    mediaHeaders.replaceOrAdd(name: .contentType, value: "image/png")
    let media = try await browser.sendRequest(.POST, "/api/media/" + path + "/terv?filename=K%C3%A9p.png", headers: mediaHeaders) { request in
        request.body = ByteBuffer(bytes: png)
    }
    let mediaAsset = try #require(try media.content.decode([String: String].self)["asset"])
    let inline = try await get(browser, attachmentURL + encodeQuery(mediaAsset) + "&inline=1")
    verify(inline.status == .ok && inline.headers.first(name: .contentType) == "image/png")
    verify(try Data(contentsOf: flatDocument.deletingLastPathComponent().appendingPathComponent("Kép.png")) == png)
    let animation = """
        <?xml version="1.0"?>
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10">
          <style>@keyframes fade { to { opacity: .2 } } rect { animation: fade 1s infinite }</style>
          <rect width="10" height="10">
            <animate attributeName="x" from="0" to="10" dur="1s" repeatCount="indefinite"/>
          </rect>
        </svg>
        """
    mediaHeaders.replaceOrAdd(name: .contentType, value: "image/svg+xml")
    let svgUpload = try await browser.sendRequest(.POST, "/api/media/" + path + "/terv?filename=Mozgas.SVG", headers: mediaHeaders) { request in
        request.body = ByteBuffer(string: animation)
    }
    verify(svgUpload.status == .ok)
    let svgAsset = try #require(try svgUpload.content.decode([String: String].self)["asset"])
    verify(svgAsset.hasSuffix(".svg"))
    let inlineSVG = try await get(browser, attachmentURL + encodeQuery(svgAsset) + "&inline=1")
    verify(inlineSVG.body.string == animation)
    verify(inlineSVG.headers.first(name: .contentType) == "image/svg+xml")
    verify(inlineSVG.headers.first(name: .contentDisposition) == "inline")
    verify(inlineSVG.headers.first(name: "Content-Security-Policy")?.hasPrefix("sandbox; default-src 'none'; style-src 'unsafe-inline'") == true)
    var withAnimation = child
    withAnimation.nodes = [Idea(id: "animation", type: "image", file: CanvasFile(asset: svgAsset), position: Point(x: 0, y: 0))]
    try withAnimation.validate()
    let animatedCanvas = boardSVG(withAnimation, assetBase: "/" + path + "/terv")
    verify(animatedCanvas.contains("<image") && animatedCanvas.contains("name=" + encodeQuery(svgAsset)))
    for invalid in ["<html/>", "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect></svg>"] {
        let rejected = try await browser.sendRequest(.POST, "/api/media/" + path + "/terv?filename=hibas.svg", headers: mediaHeaders) { request in
            request.body = ByteBuffer(string: invalid)
        }
        verify(rejected.status == .unsupportedMediaType)
    }
    var withArchive = child
    withArchive.nodes = [Idea(id: "archive", type: "document", file: CanvasFile(asset: "Ötletek.zip"), position: Point(x: 0, y: 0))]
    try withArchive.validate()
    let archiveSVG = boardSVG(withArchive, assetBase: "/" + path + "/terv")
    verify(archiveSVG.contains("/api/box-file/" + path + "/terv?id=archive"))
    // A fájlnév alapból látszik (képnél és hangnál nem); a ShowName kapcsoló (`showName: false`) rejti el.
    verify(archiveSVG.contains(">Ötletek.zip</text>"))
    withArchive.nodes[0].showName = false
    try withArchive.validate()
    let hidden = boardSVG(withArchive, assetBase: "/" + path + "/terv")
    verify(hidden.contains("/api/box-file/" + path + "/terv?id=archive"))
    verify(!hidden.contains(">Ötletek.zip</text>"))
    let stored = try JSONDecoder().decode(Idea.self, from: JSONEncoder().encode(withArchive.nodes[0]))
    verify(stored.showName == false && !stored.showsName)
    withArchive.nodes[0].file?.asset = "../Ötletek.zip"
    #expect(throws: RenderError.self) { try withArchive.validate() }
    let preview = try await get(browser, "/api/preview/" + path + "/terv")
    verify(preview.status == .ok && preview.body.string.contains("<svg"))
    verify(FileManager.default.fileExists(atPath: file.deletingLastPathComponent().appendingPathComponent("terv/.terv.preview.svg").path))
    // A lap bélyegképe: fix méretű (16 : 10) .webp (PreviewRaster); eszköz nélkül SVG jön helyette.
    let raster = try await thumbnailWhenReady(browser, path + "/terv")
    verify(raster.status == .ok)
    if PreviewRaster.available {
        verify(raster.headers.contentType?.description == "image/webp")
        verify(String(decoding: Data(raster.body.readableBytesView).prefix(4), as: UTF8.self) == "RIFF")
        verify(FileManager.default.fileExists(atPath: file.deletingLastPathComponent().appendingPathComponent("terv/.terv.preview.thumb.webp").path))
    } else { verify(raster.body.string.contains("<svg")) }
    try await checkPreviewAndPreferences(browser, path: path + "/terv", sheet: child, session: shared, png: png)
}

/// Oldaltérkép, a lap címei, előnézet, dobozrajz, SVG / szöveg / JSON export.
private func roundTripViewsAndExports(_ browser: some TestingApplicationTester, path: String, editor: (cookie: String, csrf: String)) async throws {
    // A mappa oldaltérképe: csak a lapok bélyegképei (a nagy megtekintő vászon megszűnt, 2026-12-03); a letöltések a
    // kártya helyi menüjében (cards.js).
    let map = try await get(browser, "/\(path)/?map")
    verify(map.status == .ok)
    verify(map.body.string.contains("/sitemap.js") && !map.body.string.contains("/viewer.js"))
    verify(!map.body.string.contains("sitemap-frame") && !map.body.string.contains("/view-frame/") && !map.body.string.contains("data-view-src"))
    verify(map.body.string.contains("/api/thumbnail/\(path)"))
    // A Projekt beállítások csak bejelentkezett szerkesztőnek (felugró ablakban); névtelen látogatónak nincs.
    verify(map.body.string.contains("files-all") && !map.body.string.contains("settings-open") && !map.body.string.contains("upload-open"))
    // Helyette a projekt állapota látszik (nyilvános / belső, zárolt, jelszavas).
    verify(map.body.string.contains("data-project-state"))
    // A régi címek (a lapnév az útvonalban, `?viewer=`) megszűntek, átirányítás nélkül (docs/url-plan.md): a lapot a
    // `?page=` adja; a mappa címe kérdés nélkül a szerkesztő.
    let sheetName = path.split(separator: "/").last!
    verify(try await get(browser, "/\(path)/\(sheetName)").status == .notFound)
    let byPage = try await get(browser, "/\(path)/?page=\(sheetName)")
    verify(byPage.status == .ok && byPage.body.string.contains("id=\"editor\""))
    let still = try await get(browser, "/\(path)/")
    verify(still.status == .ok && still.body.string.contains("id=\"editor\"") && !still.body.string.contains("id=\"sitemap\""))
    let drawing = try await get(browser, "/api/preview/\(path)")
    verify(drawing.status == .ok && drawing.body.string.contains("<svg"))

    // Egy doboz önálló rajza (a szerkesztő nyugalmi képe): a doboz területe, vászonháttér nélkül; ETag-gel 304.
    let piece = try await get(browser, "/api/box-svg/\(path)?id=elso")
    verify(piece.status == .ok && piece.body.string.contains("<svg") && piece.body.string.contains("Első"))
    let pieceTag = try #require(piece.headers.first(name: .eTag))
    verify(try await get(browser, "/api/box-svg/\(path)?id=elso", headers: ["If-None-Match": pieceTag]).status == .notModified)
    verify(try await get(browser, "/api/box-svg/\(path)?id=nincs-ilyen").status == .notFound)


    let svg = try await get(browser, "/export/svg/\(path)")
    verify(svg.status == .ok)
    verify(svg.headers.first(name: .contentDisposition)?.contains(".svg") == true)
    // A kép kerete a tartalom széleihez igazodik (a szabad vonal -410…810 között fut), nem az origó köré szimmetrikus.
    verify(svg.body.string.contains("viewBox=\"-450.000 -285.000 1300.000 480.000\""))
    verify(svg.body.string.contains("marker-start="))
    verify(svg.body.string.contains("stroke-dasharray="))
    verify(svg.body.string.contains("font-weight=\"700\">Szöveg</tspan>"))
    verify(svg.body.string.contains("fill=\"#f9f9fb\""))
    verify(svg.body.string.contains("stroke=\"#0090ff\" stroke-width=\"5.000\""))
    verify(svg.body.string.contains("rotate(49.931)"))
    verify(svg.body.string.contains(">Szabad vonal</tspan></text>"))
    verify(!svg.body.string.contains("<a href="))

    let markdown = try await get(browser, "/export/text/\(path)")
    verify(markdown.status == .ok)
    verify(markdown.body.string.contains("**Szöveg**"))
    verify(markdown.body.string.contains("**A munkalap bevezetője**"))
    verify(markdown.body.string.contains("↔"))
    verify(markdown.body.string.contains("· Egyenes"))
    verify(markdown.body.string.contains("810.000, 12.000"))

    let canvasNotes = try await browser.sendRequest(.POST, "/api/text/canvas", headers: [
        "Cookie": editor.cookie, "X-CSRF-Token": editor.csrf
    ]) { request in
        try request.content.encode(["sources": ["## Próba\n\n**Szöveg**"]])
    }
    verify(canvasNotes.status == .ok)
    let blocks = try canvasNotes.content.decode([String: [[MarkdownBlock]]].self)["blocks"]?.first
    verify(blocks?.first?.kind == .heading)
    verify(blocks?.last?.runs.first?.format.bold == true)

    let json = try await get(browser, "/export/json/\(path)")
    verify(try json.content.decode(Worksheet.self).nodes.count == 2)
    verify(json.body.string.contains("\"pos\""))
    verify(!json.body.string.contains("\"position\""))
    verify(!json.body.string.contains("\"boards\""))
    verify(!json.body.string.contains("\"editors\""))
    verify(!json.body.string.contains("\"owner\""))
}

/// Admin oldal, fiók létrehozása és törlése, kötelező bejelentkezés, a lap törlése.
private func roundTripAdminAndDelete(_ browser: some TestingApplicationTester, store: WorksheetStore, root: URL, file: URL, path: String,
                                     password: String, editor: (cookie: String, csrf: String), admin: (cookie: String, csrf: String)) async throws {
    let unauthorizedAdmin = try await get(browser, "/admin", headers: ["Cookie": editor.cookie])
    verify(unauthorizedAdmin.status == .forbidden)
    let adminPage = try await get(browser, "/admin", headers: ["Cookie": admin.cookie])
    verify(adminPage.status == .ok)
    verify(adminPage.body.string.contains("Felhasználók"))
    verify(!FileManager.default.fileExists(atPath: root.appendingPathComponent("admin.json").path))

    let newAccount = try await browser.sendRequest(.POST, "/admin/users", headers: ["Cookie": admin.cookie]) { request in
        try request.content.encode(["name": "uj", "role": "editor", "password": password, "csrf": admin.csrf], as: .urlEncodedForm)
    }
    verify(newAccount.status == .seeOther)
    verify(try store.user(named: "uj")?.role == .editor)
    let removedAccount = try await browser.sendRequest(.POST, "/admin/users/delete", headers: ["Cookie": admin.cookie]) { request in
        try request.content.encode(["name": "uj", "csrf": admin.csrf], as: .urlEncodedForm)
    }
    verify(removedAccount.status == .seeOther)
    verify(try store.user(named: "uj") == nil)

    let editorDelete = try await remove(browser, path: path, session: editor)
    verify(editorDelete.status == .forbidden)
    let settings = try await browser.sendRequest(.POST, "/admin/settings", headers: ["Cookie": admin.cookie]) { request in
        try request.content.encode(["requireLogin": "on", "csrf": admin.csrf], as: .urlEncodedForm)
    }
    verify(settings.status == .seeOther)
    let privateExport = try await get(browser, "/export/json/\(path)")
    verify(privateExport.status == .unauthorized)
    let privatePage = try await get(browser, "/\(path)")
    verify(privatePage.status == .seeOther)
    let blockedCreate = try await get(browser, "/gondolatok/masik")
    verify(blockedCreate.status == .notFound)
    verify(!FileManager.default.fileExists(atPath: root.appendingPathComponent("gondolatok/masik/masik.thnode").path))
    let missingAuthenticated = try await get(browser, "/gondolatok/masik", headers: ["Cookie": editor.cookie])
    verify(missingAuthenticated.status == .notFound)
    let authenticatedCreate = try await browser.sendRequest(.POST, "/api/subworksheet/gondolatok/masik",
        headers: ["Cookie": editor.cookie, "X-CSRF-Token": editor.csrf])
    verify(authenticatedCreate.status == .ok)
    verify(FileManager.default.fileExists(atPath: root.appendingPathComponent("gondolatok/masik/masik.thnode").path))

    let adminDelete = try await remove(browser, path: path, session: admin)
    verify(adminDelete.status == .noContent)
    verify(!FileManager.default.fileExists(atPath: file.path))
    let archived = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("gondolatok/.trash").path)
    verify(archived.count == 1)
}

@Test func loginPageWarnsWhenTheDataFolderHasNoAccounts() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-noaccounts-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let notice = "még nincs felhasználói fiók"

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let browser = try app.testing()
        let empty = try await get(browser, "/login")
        #expect(empty.status == .ok)
        #expect(empty.body.string.contains(notice))
        // Sikertelen belépés után is látszik.
        let token = try attribute("name=\"csrf\" value=\"", in: empty.body.string)
        let failed = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(empty)]) { request in
            try request.content.encode(Credentials(name: "admin", password: "rossz-jelszo", csrf: token), as: .urlEncodedForm)
        }
        #expect(failed.status == .unauthorized)
        #expect(failed.body.string.contains(notice))

        try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
        let ready = try await get(browser, "/login")
        #expect(!ready.body.string.contains(notice))
    }
}

@Test func debugBuildShowsBadgeWithRealDataFolder() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-badge-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try await withApp(configure: { app in configure(app, store: store) }) { app in
        let page = try await app.testing().sendRequest(.GET, "/").body.string
        #if DEBUG
        #expect(page.contains("class=\"debug-badge\""))
        // A szimbolikus linkek feloldva (macOS-en /var → /private/var).
        #expect(page.contains(root.resolvingSymlinksInPath().path))
        #else
        #expect(!page.contains("debug-badge"))
        #endif
    }
}

@Test func firstAdminCanBeCreatedFromLoopback() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-setup-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }

    try await withApp(configure: { app in configure(app, store: store) }) { app in
        _ = try app.testing()
        let form = try await setupRequest(app, .GET, "/admin")
        #expect(form.status == .ok)
        let html = try #require(try await form.body.collect(on: app.eventLoopGroup.next()).get()).string
        let csrf = try attribute("name=\"csrf\" value=\"", in: html)
        let cookie = try #require(form.headers.first(name: .setCookie)).prefix { $0 != ";" }
        let formBody = "name=localadmin&password=\(UUID().uuidString)&csrf=\(csrf)"
        let grant = try await setupRequest(app, .POST, "/admin/setup", headers: [
            "Host": "localhost:8080", "Cookie": String(cookie), "Content-Type": "application/x-www-form-urlencoded"
        ], body: ByteBuffer(string: formBody))
        #expect(grant.status == .seeOther)
        #expect(grant.headers.first(name: .location) == "/admin")
        #expect(try store.user(named: "localadmin")?.role == .admin)
        let unsafe = try await setupRequest(app, .POST, "/admin/setup", headers: ["Host": "another-host.example"])
        #expect(unsafe.status == .forbidden)
    }
}

@Test func worksheetLinkPaths() throws {
    let path = try WorksheetPath(["main", "lab"])
    // Laplinknél a `/open` cím: a szerver dönti el, mappa vagy lap a cél (docs/url-plan.md).
    for (value, expected) in [("notes", "/open?path=main/lab/notes"), ("./ötlet", "/open?path=main/lab/%C3%B6tlet"),
                              ("/..", "/open?path=main"), ("../other", "/open?path=main/other"), ("/top", "/open?path=top"),
                              ("../../..", "/"), ("https://example.org", "https://example.org")] {
        #expect(WorksheetLink(value)?.destination(from: path) == expected)
    }
    for value in ["javascript:alert(1)", "//example.org", "data:text/html,test", "foo%2Fbar", "a\\b"] {
        #expect(WorksheetLink(value) == nil)
    }
}

@Test func virtualPreviewAndRecreatedLeaf() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["project"])
    let child = try WorksheetPath(["project", "child"])
    let sheet = try store.open(child, user: owner)
    #expect(files.fileExists(atPath: root.appendingPathComponent("project/project.thnode").path))
    #expect(try store.preview(project, user: owner).contains("<svg"))
    _ = try store.manage(child, operation: DocumentAction(scope: "sheet", action: "freeze"), user: owner, unlocks: [])
    try store.archive(child, expected: sheet.revision)
    let recreated = try store.open(child, user: owner)
    #expect(try !store.access(child, sheet: recreated, user: owner).frozen)
}

@Test func compactWorksheetKeysRoundTrip() throws {
    let node = Idea(id: "idea", text: "Ötlet", position: Point(x: 12, y: 34),
                    alignment: .left, verticalAlignment: .top)
    let edge = Connection(id: "wire", sourcePoint: Point(x: 0, y: 0),
                          target: ConnectionTarget(node: node.id), size: 2)
    let sheet = Worksheet(title: "Teszt", gridSpacing: 25, nodes: [node], edges: [edge])
    let compact = try JSONEncoder().encode(sheet)
    #expect(try JSONDecoder().decode(Worksheet.self, from: compact) == sheet)
    let longKeys = String(decoding: compact, as: UTF8.self).replacingOccurrences(of: "\"pos\"", with: "\"position\"")
    #expect(try JSONDecoder().decode(Worksheet.self, from: Data(longKeys.utf8)).nodes.first?.position == Point(x: 0, y: 0))
    let keys = String(decoding: compact, as: UTF8.self)
    for key in ["pos", "align", "textCol", "w", "h", "vAlign", "srcPt", "gridStep"] {
        #expect(keys.contains("\"\(key)\""))
    }
}

@Test func malformedWorksheetNodesRejectTheWholeDocument() {
    let bytes = Data(#"{"schemaVersion":3,"nodes":[{"id":"good","type":"box"},{"id":"bad"}],"edges":[]}"#.utf8)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(Worksheet.self, from: bytes) }
}

@Test func incompleteWorksheetUsesDefaultsAndDropsUnknownKeys() throws {
    let data = Data(##"{"schemaVersion":3,"gridCol":"#ff0000","gridVisible":false,"nodes":[{"id":"a","type":"box","shape":"unknown","pos":{"x":42},"border":"#ffffff","textFill":"#ffffff","textBorder":"#663344","extra":true}]}"##.utf8)
    let board = try JSONDecoder().decode(Worksheet.self, from: data)
    try board.validate()
    let node = try #require(board.nodes.first)
    #expect(node.position == Point(x: 42, y: 0))
    #expect(node.shape == .rounded)
    let encoded = String(decoding: try JSONEncoder().encode(board), as: UTF8.self)
    for key in ["border", "textFill", "textBorder", "extra", "gridCol", "gridVisible"] { #expect(!encoded.contains(key)) }
}

@Test func uploadedWorksheetsUseTheirOwnFolder() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-import-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["project"])
    _ = try store.open(project, user: owner)
    let attachment = try store.storeAttachment(Data("peldaszoveg".utf8), named: "note.txt", at: project, user: owner, unlocks: [])
    let note = Idea(id: "note", type: "text", file: CanvasFile(asset: attachment, filename: "note.txt"),
                    position: Point(x: 0, y: 0))
    let source = try JSONEncoder().encode(Worksheet(title: "Importált", nodes: [note]))
    let imported = try store.importWorksheet(source, named: "lap.thnode", at: project, user: owner, unlocks: [])
    #expect(imported.url == "project/lap")
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/lap/lap.thnode").path))
    #expect(try store.load(project, user: owner).nodes.isEmpty)
    #expect(try store.list(user: owner, childrenOf: project).map(\.path.url) == ["project/lap/lap"])
    #expect(try store.contents(imported, user: owner, unlocks: [], named: attachment).first?.lastPathComponent == "note.txt")
    _ = try store.preview(imported, user: owner)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/lap/.lap.preview.svg").path))
    // A lap átnevezése a mappát nem érinti (a mappa főlapja marad, a címe a mappáé).
    let renamed = try #require(try store.manage(imported, operation: DocumentAction(scope: "sheet", action: "rename", value: "uj"), user: owner, unlocks: []))
    #expect(renamed.url == "project/lap/uj" && renamed.sheet == "uj")
    // A lap címe az átnevezéskor megadott név (új revízióval).
    #expect(try store.load(renamed, user: owner).title == "uj")
    // Az előnézet gyorsítótára az új névvel megy tovább, a régi nevű nem marad a mappában.
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/lap/.uj.preview.svg").path))
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("project/lap/.lap.preview.svg").path))
    #expect(try store.load(project, user: owner).nodes.isEmpty)
    try store.archive(renamed, expected: 2)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/.trash/lap/uj.thnode").path))
}

/// Oldaltérkép „Feltöltés” (.thnode): a .thnode fájlból új lap a mappában (nem allapmappa), a név a fájlnévből, foglaltnál
/// sorszámmal; a feltöltő a létrehozó, a revízió 1; hibás vagy nem .thnode fájl nem kerül be.
@Test func uploadedSheetFileBecomesASheetInTheFolder() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sheet-upload-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["project"])
    _ = try store.open(project, user: owner)
    var source = Worksheet(title: "Feltöltött lap", nodes: [Idea(id: "a", text: "A", position: Point(x: 0, y: 0))])
    source.creator = "valaki"
    source.revision = 40
    let bytes = try JSONEncoder().encode(source)
    let first = try store.uploadSheet(bytes, named: "Feltöltött lap.thnode", in: ["project"], user: owner, unlocks: [])
    #expect(first.parts == ["project"] && first.sheet == "feltoltott_lap")
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/feltoltott_lap.thnode").path))
    let loaded = try store.load(first, user: owner)
    #expect(loaded.title == "Feltöltött lap" && loaded.creator == "owner" && loaded.revision == 1 && loaded.nodes.count == 1)
    let second = try store.uploadSheet(bytes, named: "Feltöltött lap.thnode", in: ["project"], user: owner, unlocks: [])
    #expect(second.sheet == "feltoltott_lap-2")
    #expect(throws: Abort.self) { try store.uploadSheet(bytes, named: "lap.json", in: ["project"], user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.uploadSheet(Data("nem lap".utf8), named: "hibas.thnode", in: ["project"], user: owner, unlocks: []) }
    #expect(throws: Abort.self) { try store.uploadSheet(bytes, named: "idegen.thnode", in: ["project"], user: nil, unlocks: []) }
}

@Test func sheetMovesToAnotherFolderWithItsFilesAndLinks() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sheet-move-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["project"])
    _ = try store.open(project, user: owner)
    try FileManager.default.createDirectory(at: root.appendingPathComponent("project/sub"), withIntermediateDirectories: true)
    let picture = Idea(id: "kep", type: "document", file: CanvasFile(asset: "adat.bin", filename: "adat.bin"), position: Point(x: 0, y: 0))
    var link = Idea(id: "link", text: "Almappa", position: Point(x: 0, y: 100))
    link.link = NodeLink(kind: .sheet, target: "sub")
    let bytes = try JSONEncoder().encode(Worksheet(title: "Lap", nodes: [picture, link]))
    let sheet = try store.uploadSheet(bytes, named: "lap.thnode", in: ["project"], user: owner, unlocks: [])
    try Data("előnézet".utf8).write(to: root.appendingPathComponent("project/.lap.preview.svg"))
    let moved = try #require(try store.manage(sheet, operation: DocumentAction(scope: "sheet", action: "move", value: "project/sub"), user: owner, unlocks: []))
    #expect(moved.parts == ["project", "sub"] && moved.sheet == "lap")
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/sub/lap.thnode").path))
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/sub/.lap.preview.svg").path))
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("project/lap.thnode").path))
    let loaded = try store.load(moved, user: owner)
    // A kép a régi mappából (a projekt gyökeréből), a relatív laplink az új helyről mutat ugyanoda.
    #expect(loaded.nodes.first { $0.id == "kep" }?.file?.source == "")
    #expect(loaded.nodes.first { $0.id == "link" }?.link?.target == ".")
    // A projekten kívülre nem helyezhető át; vissza a gyökérbe igen, és a gyökér főlapja marad.
    let main = try store.sheetPath(["project"])
    _ = try store.open(try WorksheetPath(["masik"]), user: owner)
    let second = try store.uploadSheet(bytes, named: "lap.thnode", in: ["project", "sub"], user: owner, unlocks: [])
    #expect(throws: Abort.self) { try store.manage(second, operation: DocumentAction(scope: "sheet", action: "move", value: "masik"), user: owner, unlocks: []) }
    let back = try #require(try store.manage(second, operation: DocumentAction(scope: "sheet", action: "move", value: "project"), user: owner, unlocks: []))
    #expect(second.sheet == "lap-2" && back.parts == ["project"] && back.sheet == "lap-2" && !back.isMain)
    #expect(try store.sheetPath(["project"]).sheet == main.sheet)
    #expect(try store.projectFolders("project", user: owner, unlocks: []).map(\.path.url) == ["project", "project/sub"])
    // Az almappa főlapja is áthelyezhető: a célmappában nem főlap, az almappa lap nélkül marad (a címe a mappa, a
    // fájljai listázhatók), szerkeszteni a címén nem lehet.
    try Data("adat".utf8).write(to: root.appendingPathComponent("project/sub/adat.txt"))
    let subMain = try store.sheetPath(["project", "sub"])
    #expect(subMain.isMain && subMain.sheet == "lap")
    let out = try #require(try store.manage(subMain, operation: DocumentAction(scope: "sheet", action: "move", value: "project"), user: owner, unlocks: []))
    #expect(out.parts == ["project"] && out.sheet == "lap" && !out.isMain)
    #expect(try store.sheetPath(["project"]).sheet == main.sheet)
    guard case .folder? = store.locate(["project", "sub"]) else { Issue.record("a lap nélküli almappa címe nem mappa"); return }
    #expect(try store.folderListing(try WorksheetPath(["project", "sub"]), user: owner, unlocks: []).files.map(\.name) == ["adat.txt"])
    #expect(!store.pageExists(try store.sheetPath(["project", "sub"])))
    // A gyökér főlapja, ha van más lapja is: a gyökér főlapja a következő legrégebbi lap lesz.
    let rootMain = try #require(try store.manage(main, operation: DocumentAction(scope: "sheet", action: "move", value: "project/sub"), user: owner, unlocks: []))
    #expect(rootMain.parts == ["project", "sub"] && rootMain.sheet == main.sheet && rootMain.isMain)
    #expect(try store.sheetPath(["project"]).sheet != main.sheet && store.pageExists(try store.sheetPath(["project"])))
    // A gyökér utolsó lapja is: a lap nélküli projekt a főoldalon mappakártya.
    for _ in 0..<2 {
        let next = try store.sheetPath(["project"])
        _ = try #require(try store.manage(next, operation: DocumentAction(scope: "sheet", action: "move", value: "project/sub"), user: owner, unlocks: []))
    }
    guard case .folder? = store.locate(["project"]) else { Issue.record("a lap nélküli projekt címe nem mappa"); return }
    #expect(store.sheetlessProjects(user: owner, unlocks: []).map(\.path.parts).contains(["project"]))
    #expect(try store.sheetPath(["project", "sub"]).sheet == main.sheet)
}

@Test func sheetCopiesToAnotherFolderAndItsOwn() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-sheet-copy-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    _ = try store.open(try WorksheetPath(["project"]), user: owner)
    try FileManager.default.createDirectory(at: root.appendingPathComponent("project/sub"), withIntermediateDirectories: true)
    let picture = Idea(id: "kep", type: "document", file: CanvasFile(asset: "adat.bin", filename: "adat.bin"), position: Point(x: 0, y: 0))
    var link = Idea(id: "link", text: "Almappa", position: Point(x: 0, y: 100))
    link.link = NodeLink(kind: .sheet, target: "sub")
    let bytes = try JSONEncoder().encode(Worksheet(title: "Lap", nodes: [picture, link]))
    let sheet = try store.uploadSheet(bytes, named: "lap.thnode", in: ["project"], user: owner, unlocks: [])
    let main = try store.sheetPath(["project"])
    // Másik mappába: az eredeti marad, a másolat a régi mappa fájljára és az új helyről ugyanoda mutat.
    let copied = try #require(try store.manage(sheet, operation: DocumentAction(scope: "sheet", action: "copy", value: "project/sub"), user: owner, unlocks: []))
    #expect(copied.parts == ["project", "sub"] && copied.sheet == "lap")
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("project/lap.thnode").path))
    let loaded = try store.load(copied, user: owner)
    #expect(loaded.title == "Lap" && loaded.revision == 1 && loaded.creator == "owner")
    #expect(loaded.nodes.first { $0.id == "kep" }?.file?.source == "")
    #expect(loaded.nodes.first { $0.id == "link" }?.link?.target == ".")
    // A saját mappájába: sorszámos név, a mappa főlapja nem változik.
    let twin = try #require(try store.manage(sheet, operation: DocumentAction(scope: "sheet", action: "copy", value: "project"), user: owner, unlocks: []))
    #expect(twin.parts == ["project"] && twin.sheet == "lap-2" && !twin.isMain)
    #expect(try store.load(twin, user: owner).nodes.first { $0.id == "kep" }?.file?.source == nil)
    #expect(try store.sheetPath(["project"]).sheet == main.sheet)
    #expect(throws: Abort.self) { try store.manage(sheet, operation: DocumentAction(scope: "sheet", action: "copy", value: "masik"), user: owner, unlocks: []) }
}

@Test func legacyWorksheetsOpenInCurrentSchema() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-legacy-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let owner = User(name: "owner", role: .admin, passwordHash: "")
    let project = try WorksheetPath(["project"])
    _ = try store.open(project, user: owner)
    try Data("""
        {"schemaVersion":2,"title":"Régi lap","nodes":[{"id":"note","title":"Jegyzet","pos":{"x":0,"y":0}}]}
        """.utf8).write(to: root.appendingPathComponent("project/project.thnode"))
    let loaded = try store.load(project, user: owner)
    #expect(loaded.schemaVersion == Worksheet.currentSchema)
    #expect(loaded.nodes.first?.text == "Jegyzet")
    #expect(throws: Abort.self) { try store.importWorksheet(Data(#"{"title":"Régi","nodes":[]}"#.utf8), named: "regi.thnode", at: project, user: owner, unlocks: []) }
}

@Test func nodeTypeRegistryClassifiesFiles() throws {
    #expect(NodeTypes.classify(filename: "kép.PNG", bytes: Data()) == "image")
    #expect(NodeTypes.classify(filename: "dal.flac", bytes: Data()) == "audio")
    #expect(NodeTypes.classify(filename: "app.swift", bytes: Data("let a = 1".utf8)) == "code")
    #expect(NodeTypes.classify(filename: "adat.csv", bytes: Data("a,b\n1,2".utf8)) == "csv")
    #expect(NodeTypes.classify(filename: "jegyzet", bytes: Data("szöveg".utf8)) == "text")
    #expect(NodeTypes.classify(filename: "doc.pdf", bytes: Data([0x25, 0x50, 0x00, 0x01])) == "document")
    #expect(NodeTypes.classify(filename: "ascii.pdf", bytes: Data("%PDF-1.4 szöveg".utf8)) == "document")
    #expect(NodeTypes.root("code") == "text" && NodeTypes.has("code", "fileText") && !NodeTypes.has("text", "link"))
    #expect(NodeTypes.has("image", "link") && NodeTypes.has("box", "children"))
    #expect(parseCSV("a,\"b,c\"\n1,\"x\"\"y\"") == [["a", "b,c"], ["1", "x\"y"]])
    // Az olvasó nézet korlátja: legfeljebb csvPreviewRows sor és csvPreviewColumns oszlop.
    let wide = (0..<(csvPreviewColumns + 10)).map(String.init).joined(separator: ",")
    let big = parseCSV(Array(repeating: wide, count: csvPreviewRows + 500).joined(separator: "\n"))
    #expect(big.count == csvPreviewRows && big.allSatisfy { $0.count == csvPreviewColumns })
    #expect(plainFirstLine("\n# **Cím** [link](https://x)\nmásodik") == "Cím link")
}

// Élő weboldal: a doboz új mezői (webView, webScale, webSnapshot) és a vonalvég horgonya (docs/web-elo-ablak-plan.md).
@Test func liveWebFieldsAndAnchors() throws {
    let document = Data(#"""
    {"schemaVersion":3,"revision":1,"title":"t","nodes":[
      {"id":"web","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webView":"live","webScale":0.5,"webShared":false,"webSnapshot":"v12-ab"},
      {"id":"bad","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webView":"other","webScale":7,"webSnapshot":"../x"},
      {"id":"one","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webScale":1},
      {"id":"box","type":"box","pos":{"x":0,"y":0},"w":100,"h":60,"webView":"live","webScale":0.5,"webShared":false,"webSnapshot":"v1"}],
     "edges":[
      {"id":"e1","source":"box","srcAnchor":"#gomb","target":{"node":"web","anchor":"main > button:nth-of-type(1)"}},
      {"id":"e2","source":"box","target":{"node":"web","anchor":"#masik"}},
      {"id":"e3","srcPt":{"x":1,"y":2},"srcAnchor":"#x","target":{"point":{"x":5,"y":5},"anchor":"#y"}},
      {"id":"e4","source":"bad","target":{"node":"web","anchor":"a\u0001b"}}]}
    """#.utf8)
    let sheet = try JSONDecoder().decode(Worksheet.self, from: document)
    let node = { (id: String) in sheet.nodes.first { $0.id == id }! }
    #expect(node("web").webView == "live" && node("web").webScale == 0.5 && node("web").webSnapshot == "v12-ab")
    #expect(node("bad").webView == nil && node("bad").webScale == nil && node("bad").webSnapshot == nil)
    #expect(node("one").webScale == nil)
    #expect(node("web").webShared == false && node("one").webShared == nil && node("box").webShared == nil)
    #expect(node("box").webView == nil && node("box").webScale == nil && node("box").webSnapshot == nil)
    let edge = { (id: String) in sheet.edges.first { $0.id == id }! }
    #expect(edge("e1").sourceAnchor == "#gomb" && edge("e1").target.anchor == "main > button:nth-of-type(1)")
    #expect(edge("e1").origin.anchor == "#gomb")
    // Pontra kötött végen és érvénytelen választóval nincs horgony.
    #expect(edge("e3").sourceAnchor == nil && edge("e3").target.anchor == nil)
    #expect(edge("e4").target.anchor == nil)
    // Ugyanarra a dobozra két vonal mehet, ha más elemhez kötött.
    try sheet.validate()
    let ids = Set(sheet.nodes.map(\.id))
    #expect(ConnectionTarget(node: "web", anchor: "#a").isValid(in: ids))
    #expect(!ConnectionTarget(point: Point(x: 0, y: 0), anchor: "#a").isValid(in: ids))
    #expect(!ConnectionTarget(node: "web", anchor: "").isValid(in: ids))
    // Körút: a mezők megmaradnak a fájlban (`srcAnchor` kulccsal).
    let encoded = try JSONEncoder().encode(sheet)
    let text = String(decoding: encoded, as: UTF8.self)
    #expect(text.contains(##""srcAnchor":"#gomb""##) && text.contains(##""webView":"live""##))
    #expect(try JSONDecoder().decode(Worksheet.self, from: encoded) == sheet)
}

// Élő .web ablak közös állapota (2026-12-07): `webPage` (a .web címéhez képest relatív aloldal) és `webScroll`.
@Test func liveWebSharedView() throws {
    let document = Data(#"""
    {"schemaVersion":3,"revision":1,"title":"t","nodes":[
      {"id":"ok","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webView":"live","webPage":"al/oldal.html?x=1#r","webScroll":{"x":0,"y":420}},
      {"id":"abs","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webPage":"/masik/hely","webScroll":{"x":-5,"y":10}},
      {"id":"out","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webPage":"../kifele.html"},
      {"id":"ext","type":"preview","pos":{"x":0,"y":0},"w":320,"h":200,"link":{"kind":"web","target":"a.web"},"webPage":"https://pelda.hu/"},
      {"id":"box","type":"box","pos":{"x":0,"y":0},"w":100,"h":60,"webPage":"a.html","webScroll":{"x":1,"y":2}}],"edges":[]}
    """#.utf8)
    let sheet = try JSONDecoder().decode(Worksheet.self, from: document)
    let node = { (id: String) in sheet.nodes.first { $0.id == id }! }
    #expect(node("ok").webPage == "al/oldal.html?x=1#r" && node("ok").webScroll == Point(x: 0, y: 420))
    #expect(node("abs").webPage == nil && node("abs").webScroll == nil)
    #expect(node("out").webPage == nil && node("ext").webPage == nil)
    #expect(node("box").webPage == nil && node("box").webScroll == nil)
    try sheet.validate()
    let encoded = try JSONEncoder().encode(sheet)
    #expect(try JSONDecoder().decode(Worksheet.self, from: encoded) == sheet)
}

/// Példányok (docs/instance-plan.md): a fájlban a közös rész egyszer áll, betöltve minden példány teljes doboz; a
/// megváltozott tag közös mezői a csoportra átkerülnek, a saját mezők (hely, megjegyzés, címke) maradnak.
@Test func instancesShareEverythingButTheirOwnFields() throws {
    let group = "0123456789abcdef0123456789abcdef"
    let first = Idea(id: "a", text: "Közös", position: Point(x: 0, y: 0), fill: "@5", boxName: "Szerver", instance: group, instanceNo: 1)
    var second = first
    second.id = "b"; second.position = Point(x: 300, y: 0); second.instanceNo = 2; second.comment = "tartalék"; second.tags = ["teszt"]
    let plain = Idea(id: "c", text: "Sima", position: Point(x: 0, y: 300))
    var sheet = Worksheet(title: "Példány", nodes: [first, second, plain])
    try sheet.validate()
    // Tömör alak: a közös szöveg egyszer szerepel, a példány doboza csak a saját mezőit viszi.
    let data = try JSONEncoder().encode(sheet)
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect((json["instances"] as? [[String: Any]])?.count == 1)
    let stored = try #require(json["nodes"] as? [[String: Any]])
    #expect(stored[0]["text"] == nil && stored[1]["comment"] as? String == "tartalék" && stored[2]["text"] as? String == "Sima")
    #expect(try JSONDecoder().decode(Worksheet.self, from: data) == sheet)
    // Példány nélküli lapon nincs `instances` kulcs.
    let bare = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Worksheet(title: "Sima", nodes: [plain]))) as? [String: Any]
    #expect(bare?["instances"] == nil)
    // Az egyik tag módosítása mindre hat; a saját mezők maradnak.
    var edited = sheet
    edited.nodes[1].text = "Új szöveg"; edited.nodes[1].fill = "@7"
    try edited.syncInstances(from: sheet)
    #expect(edited.nodes[0].text == "Új szöveg" && edited.nodes[0].fill == "@7" && edited.nodes[0].comment == nil)
    #expect(edited.nodes[1].comment == "tartalék" && edited.nodes[1].position.x == 300 && edited.nodes[2].text == "Sima")
    try edited.validate()
    // Két tag eltérő módosítása nem menthető.
    var conflict = sheet
    conflict.nodes[0].text = "egy"; conflict.nodes[1].text = "kettő"
    #expect(throws: RenderError.self) { try conflict.syncInstances(from: sheet) }
    // Új tag sorszám nélkül: a legnagyobb + 1. Leválasztva önálló doboz; az utolsó taggal a csoport megszűnik.
    var grown = sheet
    var third = first; third.id = "d"; third.instanceNo = nil; third.position = Point(x: 600, y: 0)
    grown.nodes.append(third)
    try grown.syncInstances(from: sheet)
    #expect(grown.nodes[3].instanceNo == 3)
    var alone = sheet
    alone.nodes.removeAll { $0.id == "a" || $0.id == "b" }
    #expect((try JSONSerialization.jsonObject(with: JSONEncoder().encode(alone)) as? [String: Any])?["instances"] == nil)
    // Példányba nem tehető doboz; a név után az [összes/sorszám] áll a képen.
    var nested = sheet
    nested.nodes[2].parent = "a"
    #expect(throws: RenderError.self) { try nested.validate() }
    #expect(sheet.rankedInstances().nodes.first { $0.id == "b" }.flatMap { nameLayout($0) }?.lines.joined(separator: " ") == "Szerver [2/2]")
    // A látszó sorszám a létrehozás sorrendje szerinti hely (1..N): törlés után a többi előrébb lép; egyedül nincs jel.
    var four = sheet
    for (id, number) in [("e", 3), ("f", 4)] { var more = first; more.id = id; more.instanceNo = number; four.nodes.append(more) }
    four.nodes.removeAll { $0.id == "b" }
    let ranked = four.rankedInstances().nodes
    #expect(ranked.map(\.instanceNo) == [1, nil, 2, 3])
    #expect(four.nodes.map(\.instanceNo) == [1, nil, 3, 4])
    four.nodes.removeAll { $0.id == "e" || $0.id == "f" }
    #expect(four.rankedInstances().nodes[0].instanceNo == nil && nameLayout(four.rankedInstances().nodes[0])?.lines == ["Szerver"])
}
