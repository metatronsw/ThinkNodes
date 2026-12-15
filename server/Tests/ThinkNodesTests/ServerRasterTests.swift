import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Szerveres .web-raszterezés (ServerRaster.swift, docs/szerver-raszter-plan.md): kapcsolók, jogok, a renderelő jelének
// hatóköre, a végpont kikapcsolt állapotban. Maga a Chrome itt nem indul (a próba a G9 lapon, kézzel).

@Test func serverRasterNeedsAdminAndSiteSwitch() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-raster-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "szerk", role: .editor, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin")), editor = try #require(try store.user(named: "szerk"))
    _ = try store.open(try WorksheetPath(["alma"]), user: editor)
    _ = try store.open(try WorksheetPath(["alma", "al"]), user: editor)

    // Alapból minden ki van kapcsolva.
    #expect(store.serverRaster(project: "alma") == (false, false))
    // A projekt engedélyét csak az Admin adhatja meg – a projekt létrehozója sem; almappán nincs ilyen beállítás.
    #expect(throws: Abort.self) {
        try store.manage(try WorksheetPath(["alma"]), operation: DocumentAction(scope: "project", action: "raster"), user: editor, unlocks: [])
    }
    #expect(throws: Abort.self) {
        try store.manage(try WorksheetPath(["alma", "al"]), operation: DocumentAction(scope: "project", action: "raster"), user: admin, unlocks: [])
    }
    _ = try store.manage(try WorksheetPath(["alma"]), operation: DocumentAction(scope: "project", action: "raster"), user: admin, unlocks: [])
    #expect(store.serverRaster(project: "alma") == (false, true))
    #expect(store.rasterProjects().first { $0.name == "alma" }?.allowed == true)
    // A szerverszintű kapcsoló; a többi beállítás mentése nem írja felül.
    try store.setServerRaster(true)
    try store.setSettings(SiteSettings(requireLogin: false))
    #expect(store.serverRaster(project: "alma") == (true, true))
    // Ismét kattintva tiltva; érvénytelen projektnév: nincs engedély.
    _ = try store.manage(try WorksheetPath(["alma"]), operation: DocumentAction(scope: "project", action: "raster"), user: admin, unlocks: [])
    #expect(store.serverRaster(project: "alma") == (true, false))
    #expect(store.serverRaster(project: "../alma") == (true, false))
}

@Test func renderTokenIsScopedToItsProject() {
    let raster = ServerRaster()
    let token = raster.issue(project: "alma", user: nil, unlocks: [])
    #expect(raster.grant(token, scope: "/alma/oldal.web/") != nil)
    #expect(raster.grant(token, scope: "/alma/al/oldal.web/_tn-assets/public/x.ttf") != nil)
    // Más projekt, hasonló nevű projekt, ismeretlen vagy üres jel: nincs jog.
    #expect(raster.grant(token, scope: "/korte/oldal.web/") == nil)
    #expect(raster.grant(token, scope: "/almafa/oldal.web/") == nil)
    #expect(raster.grant("nincs-ilyen", scope: "/alma/oldal.web/") == nil)
    #expect(raster.grant(nil, scope: "/alma/oldal.web/") == nil)
    // A kép után visszavonva.
    raster.revoke(token)
    #expect(raster.grant(token, scope: "/alma/oldal.web/") == nil)
}

@Test func webRenderEndpointExplainsWhyItIsOff() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-raster-api-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    _ = try store.open(try WorksheetPath(["alma"]), user: admin)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let loginPage = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(loginPage)]) { request in
            try request.content.encode(Credentials(name: "admin", password: "titkos-jelszo", csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        let editor = try await get(browser, "/alma/", headers: ["Cookie": session]).body.string
        let csrf = try attribute("data-csrf=\"", in: editor)
        // Kikapcsolva a szerkesztő nem is kéri (nincs jelzés), a végpont pedig okkal utasít el.
        #expect(!editor.contains("data-server-raster"))
        let body = #"{"id":"x","kind":"shot","width":800,"height":600,"boxWidth":800,"boxHeight":600}"#
        let off = try await browser.sendRequest(.POST, "/api/web-render/alma", headers: ["Cookie": session, "X-CSRF-Token": csrf, "Content-Type": "application/json"],
                                                body: .init(string: body))
        #expect(off.status == .serviceUnavailable)
        #expect(off.body.string.contains("\"code\":\"off\""))
        // Az Admin panel Projekt engedélyek szekciójában látszik a kapcsoló és a projektek sora.
        let panel = try await get(browser, "/admin", headers: ["Cookie": session]).body.string
        #expect(panel.contains("id=\"project-permissions\"") && panel.contains("action=\"/admin/raster/project\""))
        #expect(panel.contains("class=\"permission-row\" data-project=\"alma\""))
        #expect(!panel.contains("id=\"server-raster\"") && !panel.contains("name-migration"))
        // A projekt weboldalainak engedélye az Admin paneljéről (WebPermission): gyorsgombbal és a részletes űrlappal.
        #expect(panel.contains("action=\"/admin/scripts/project\"") && panel.contains("value=\"scripts,forms,modals\" aria-pressed=\"false\""))
        func setWeb(_ fields: [String: String]) async throws -> HTTPStatus {
            let csrf = try attribute("name=\"csrf\" value=\"", in: panel)
            return try await browser.sendRequest(.POST, "/admin/scripts/project", headers: ["Cookie": session]) { request in
                try request.content.encode(fields.merging(["project": "alma", "csrf": csrf]) { $1 }, as: .urlEncodedForm)
            }.status
        }
        #expect(try await setWeb(["value": "scripts,forms,modals"]) == .seeOther && store.webScripts.project("alma") == WebPermission.own)
        #expect(try await get(browser, "/admin", headers: ["Cookie": session]).body.string.contains("value=\"scripts,forms,modals\" aria-pressed=\"true\""))
        #expect(try await setWeb(["value": "minden"]) == .badRequest)
        #expect(try await setWeb(["may-scripts": "on", "may-assets": "on", "may-fullscreen": "on"]) == .seeOther)
        #expect(store.webScripts.project("alma") == [.scripts, .assets, .fullscreen])
        #expect(try await get(browser, "/alma/", headers: ["Cookie": session]).body.string.contains(" data-web-fullscreen"))
        #expect(try await setWeb([:]) == .seeOther && store.webScripts.project("alma") == [])
        // Bekapcsolva, engedély nélkül: a projekt engedélye hiányzik.
        try store.setServerRaster(true)
        let project = try await browser.sendRequest(.POST, "/api/web-render/alma", headers: ["Cookie": session, "X-CSRF-Token": csrf, "Content-Type": "application/json"],
                                                    body: .init(string: body))
        #expect(project.status == .serviceUnavailable && project.body.string.contains("\"code\":\"project\""))
        // A renderelő fejlécét kérő CORS-előkérés választ kap; más előkérés nem.
        let preflight = try await browser.sendRequest(.OPTIONS, "/alma/oldal.web/betu.ttf", headers: ["Access-Control-Request-Headers": "x-thinknodes-render"])
        #expect(preflight.status == .noContent && preflight.headers.first(name: "Access-Control-Allow-Headers") == ServerRaster.tokenHeader)
        let other = try await browser.sendRequest(.OPTIONS, "/alma/oldal.web/betu.ttf", headers: ["Access-Control-Request-Headers": "x-other"])
        #expect(other.headers.first(name: "Access-Control-Allow-Origin") == nil)
    }
}
