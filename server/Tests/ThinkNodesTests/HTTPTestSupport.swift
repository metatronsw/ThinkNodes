import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Közös HTTP-segédfüggvények a tesztekhez (bejelentkezés, mentés, sütik).

func remove(_ browser: some TestingApplicationTester, path: String, session: (cookie: String, csrf: String)) async throws -> TestingHTTPResponse {
    try await browser.sendRequest(.DELETE, "/api/worksheet/\(path)", headers: [
        "Cookie": session.cookie, "If-Match": "\"2\"", "X-CSRF-Token": session.csrf
    ])
}

struct Credentials: Content {
    var name: String
    var password: String
    var csrf: String
}

func login(_ browser: some TestingApplicationTester, name: String, password: String, path: String, canEdit: Bool = true) async throws -> (cookie: String, csrf: String) {
    let loginPage = try await browser.sendRequest(.GET, "/login")
    let sessionCookie = try cookie(loginPage)
    let initialToken = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
    let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": sessionCookie]) { request in
        try request.content.encode(Credentials(name: name, password: password, csrf: initialToken), as: .urlEncodedForm)
    }
    #expect(signedIn.status == .seeOther)
    let signedInCookie = try cookie(signedIn)
    #expect(sessionCookie != signedInCookie)
    // A szerkesztő a lap kifejezett címére irányít (`mappa/lapnév`), ha mappacímmel nyitják.
    var editor = try await browser.sendRequest(.GET, "/edit/\(path)", headers: ["Cookie": signedInCookie])
    if editor.status == .seeOther, let location = editor.headers.first(name: .location) {
        editor = try await browser.sendRequest(.GET, location, headers: ["Cookie": signedInCookie])
    }
    if !canEdit {
        // Aki a lapot olvashatja, de nem szerkesztheti, a csak olvasható szerkesztőt kapja (docs/sitemap-plan.md 6/2).
        #expect(editor.status == .ok)
        #expect(editor.body.string.contains("data-readonly=\"true\""))
        return (signedInCookie, try attribute("data-csrf=\"", in: editor.body.string))
    }
    #expect(editor.status == .ok)
    #expect(editor.body.string.contains("worksheet-nav"))
    #expect(editor.body.string.contains(#"class="button header-button brand" href="/""#))
    #expect(editor.body.string.contains("brand-icon"))
    // Az útvonal utolsó gombja a szerkesztőben a mappa oldaltérképére visz (mint a bezárás).
    #expect(editor.body.string.contains("aria-current=\"location\""))
    let token = try attribute("data-csrf=\"", in: editor.body.string)
    return (signedInCookie, token)
}

/// A lap bélyegképe: az első kérés a helyettesítőt kaphatja (a kép a háttérsorban készül, Model.swift `thumbnailState`),
/// ezért legfeljebb 30 mp-ig újrakéri, amíg kész nem lesz. Eszköz nélkül az első válasz (a lap rajza) megy vissza.
func thumbnailWhenReady(_ browser: some TestingApplicationTester, _ path: String, headers: HTTPHeaders = [:]) async throws -> TestingHTTPResponse {
    var image = try await browser.sendRequest(.GET, "/api/thumbnail/" + path, headers: headers)
    guard PreviewRaster.available else { return image }
    for _ in 0..<150 where image.headers.contentType?.description != "image/webp" {
        try await Task.sleep(nanoseconds: 200_000_000)
        image = try await browser.sendRequest(.GET, "/api/thumbnail/" + path, headers: headers)
    }
    return image
}

func checkPreviewAndPreferences(_ browser: some TestingApplicationTester, path: String, sheet: Worksheet,
                                        session: (cookie: String, csrf: String), png: Data) async throws {
    let headers: HTTPHeaders = ["Cookie": session.cookie, "X-CSRF-Token": session.csrf]
    // A bélyegkép mindig automatikus (a lap rajzából); eszköz nélkül maga a rajz megy.
    let image = try await thumbnailWhenReady(browser, path)
    if PreviewRaster.available { #expect(image.headers.first(name: .contentType) == "image/webp") }
    else { #expect(image.body.string.contains("<svg")) }
    #expect(try await browser.sendRequest(.GET, "/api/preview/" + path).body.string.contains("<svg"))
    let preferences = UserPreferences(snap: true, showGrid: false, avatar: 12)
    let result = try await browser.sendRequest(.POST, "/api/preferences", headers: headers) { request in
        try request.content.encode(preferences)
    }
    #expect(result.status == .noContent)
    let page = try await browser.sendRequest(.GET, "/edit/" + path, headers: headers)
    #expect(!page.body.string.contains("&quot;avatar&quot;:12"))
}

/// GET, amely a lap kanonikus címére irányítást követi (a mappacím `mappa/lapnév` alakra bővül, docs/files-plan.md);
/// a többi átirányítást (pl. a belépésre) nem.
func get(_ browser: some TestingApplicationTester, _ url: String, headers: HTTPHeaders = [:]) async throws -> TestingHTTPResponse {
    let response = try await browser.sendRequest(.GET, url, headers: headers)
    let path = url.split(separator: "?", maxSplits: 1).first.map(String.init) ?? url
    let prefix = (path.hasSuffix("/") ? String(path.dropLast()) : path) + "/"
    guard response.status == .seeOther, let location = response.headers.first(name: .location), location.hasPrefix(prefix),
          let extra = location.dropFirst(prefix.count).split(separator: "?", omittingEmptySubsequences: false).first, !extra.isEmpty
    else { return response }
    return try await browser.sendRequest(.GET, location, headers: headers)
}

/// A tesztek lapjai a mappájuk első lapjai (a lapnév a mappa neve): a lap kifejezett címe `mappa/lapnév`. A már
/// kifejezett címet (az utolsó két szegmens azonos) változatlanul hagyja.
func sheetURL(_ path: String) -> String {
    let parts = path.split(separator: "/")
    guard let last = parts.last else { return path }
    return parts.count > 1 && parts[parts.count - 2] == last ? path : path + "/" + last
}

/// Mentés a lap kifejezett címére (a mappacímre küldött mentést a szerver 409-cel elutasítja).
func save(_ browser: some TestingApplicationTester, path: String, worksheet: Worksheet,
                  session: (cookie: String, csrf: String)) async throws -> TestingHTTPResponse {
    try await browser.sendRequest(.PUT, "/api/worksheet/\(sheetURL(path))", headers: [
        "Cookie": session.cookie, "If-Match": "\"\(worksheet.revision)\"", "X-CSRF-Token": session.csrf
    ]) { request in
        try request.content.encode(worksheet)
    }
}

func cookie(_ response: TestingHTTPResponse) throws -> String {
    let header = try #require(response.headers.first(name: .setCookie))
    return String(header.prefix { $0 != ";" })
}

func attribute(_ prefix: String, in html: String) throws -> String {
    let range = try #require(html.range(of: prefix))
    return String(html[range.upperBound...].prefix { $0 != "\"" })
}

func setupRequest(_ app: Application, _ method: HTTPMethod, _ path: String,
                          headers: HTTPHeaders = ["Host": "localhost:8080"], body: ByteBuffer? = nil) async throws -> Response {
    let eventLoop = app.eventLoopGroup.next()
    let req = Request(application: app, method: method, url: .init(path: path), headers: headers,
                      collectedBody: body, remoteAddress: try .some(.init(ipAddress: "127.0.0.1", port: 12345)),
                      logger: app.logger, on: eventLoop)
    return try await app.responder.respond(to: req).get()
}
