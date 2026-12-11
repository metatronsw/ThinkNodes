import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes
import ThinkTrack

// A Log (ThinkTrack) szerveroldali illesztése: jogok a projekt szerint, CSRF, címkézett dobozok, a régi napló gombja helyett
// a Log. A napló saját működését a ThinkTrackTests vizsgálja.

@Test func trackRoutesFollowProjectAccess() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-track-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("titkos-jelszo", cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "owner", role: .editor, passwordHash: hash)
    try store.setUser(name: "member", role: .editor, passwordHash: hash)
    try store.setUser(name: "outsider", role: .editor, passwordHash: hash)
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["main"]), child = try WorksheetPath(["main", "lap"])
    _ = try store.open(project, user: owner)
    var sheet = try store.open(child, user: owner)
    _ = try store.manage(project, operation: DocumentAction(scope: "project", action: "grant", value: "member"), user: owner, unlocks: [])
    _ = try store.open(try WorksheetPath(["sajat"]), user: User(name: "outsider", role: .editor, passwordHash: ""))

    // A `log` szabad név (a Log címe `/<projekt>/?log`, docs/url-plan.md).
    #expect((try? WorksheetPath(["main", "log"])) != nil && (try? WorksheetPath(["log"])) != nil)

    // Címkézett doboz: a címke tárolt alakja kisbetűs, `#` nélküli; az érvénytelen kimarad.
    let box = try JSONDecoder().decode(Idea.self, from: Data(##"{"id":"doboz-1","type":"box","text":"Mentés gomb","pos":{"x":0,"y":0},"tags":["#UI","ui","nem jó"]}"##.utf8))
    #expect(box.tags == ["ui"] && box.isValid)
    sheet.nodes = [box]
    _ = try store.update(child, worksheet: sheet, user: owner)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let session = try await login(browser, name: "member", password: "titkos-jelszo", path: "main/lap")
        let headers: HTTPHeaders = ["Cookie": session.cookie, "X-CSRF-Token": session.csrf, "Content-Type": "application/json"]

        // Oldal és a fejléc Log-gombja élő számlálóval.
        // A Vissza gomb mindig a projekt oldaltérképére visz (lapról nyitva is); egy mappa oldaltérképe megmarad.
        let page = try await get(browser, "/main/?log&from=/main/lap/", headers: headers)
        #expect(page.status == .ok && page.body.string.contains("id=\"track\"") && page.body.string.contains("data-back=\"/main/?map\""))
        // A Vissza gomb a közös fejlécben (Pages.swift siteHeader `back`).
        #expect(page.body.string.contains(#"class="button header-button nav-back" href="/main/?map""#))
        let fromMap = try await get(browser, "/main/?log&from=%2Fmain%2Flap%2F%3Fmap", headers: headers).body.string
        #expect(fromMap.contains("data-back=\"/main/lap/?map\""))
        // A munkalap-útvonal nem sérül: a projekt allapja a szerkesztőben nyílik.
        let editor = try await get(browser, "/main/lap/", headers: headers)
        #expect(editor.body.string.contains("id=\"track\"") == false)
        // A Log gombja nincs a fejlécben (a Log az oldaltérképről érhető el).
        #expect(!editor.body.string.contains("href=\"/main/?log&amp;from=") && !editor.body.string.contains("data-log-badge=\"main\""))

        // Új ticket: CSRF nélkül elutasítva.
        let body = ##"{"action":"create","title":"Mentés hiba","text":"#ui @owner @/lap#doboz-1","kind":"bug","recipients":["owner"]}"##
        var noToken = headers
        noToken.remove(name: "X-CSRF-Token")
        #expect(try await browser.sendRequest(.POST, "/api/track/main", headers: noToken, body: ByteBuffer(string: body)).status == .forbidden)
        let created = try await browser.sendRequest(.POST, "/api/track/main", headers: headers, body: ByteBuffer(string: body))
        #expect(created.status == .ok)
        #expect(created.body.string.contains("\"number\":1"))
        // Ismeretlen címzett: 422.
        let stranger = #"{"action":"create","title":"x","recipients":["senki"]}"#
        #expect(try await browser.sendRequest(.POST, "/api/track/main", headers: headers, body: ByteBuffer(string: stranger)).status == .unprocessableEntity)

        let listing = try await get(browser, "/api/track/main", headers: headers)
        #expect(listing.status == .ok)
        let text = listing.body.string
        let json = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(json["members"] as? [String] == ["admin", "member", "owner"])
        #expect((json["snapshot"] as? [String: Any])?["writable"] as? Bool == true)
        #expect((json["people"] as? [String: Any])?["owner"] != nil)
        // A sorok kész HTML-je a szervertől (az egyetlen sorépítő: trackRowHTML): a Log oldala és az oldaltérkép is ezt használja.
        let rows = try #require(json["rows"] as? [String: String])
        let row = try #require(rows.values.first)
        #expect(rows.count == 1 && row.hasPrefix("<li class=\"track-row kind-bug ") && row.contains("href=\"#1\""))
        #expect(row.contains("<strong>Mentés hiba</strong>") && row.contains("class=\"track-tag\">#ui") && row.contains("track-person-name"))
        // Az oldaltérképen (olvasatlan és kitűzött bejegyzések) ugyanez a sor, a Log címére mutató linkkel: kitűzve megjelenik.
        let ticketID = try #require(rows.keys.first)
        #expect(try await get(browser, "/main/?map", headers: headers).body.string.contains("Nincs olvasatlan vagy kitűzött bejegyzés."))
        let pin = "{\"action\":\"update\",\"id\":\"\(ticketID)\",\"pinned\":true}"
        #expect(try await browser.sendRequest(.POST, "/api/track/main", headers: headers, body: ByteBuffer(string: pin)).status == .ok)
        let map = try await get(browser, "/main/?map", headers: headers)
        #expect(map.body.string.contains("<ol class=\"track-list\"><li class=\"track-row kind-bug ") && map.body.string.contains("href=\"/main/?log&amp;from=%2Fmain%2F%3Fmap#1\""))

        // Szkript nélkül: a Log oldalának noscript-linkje a csak olvasható listához; ott minden bejegyzés sora.
        #expect(try await get(browser, "/main/?log", headers: headers).body.string.contains("href=\"/main/?log&amp;lista\""))
        let plain = try await get(browser, "/main/?log&lista", headers: headers).body.string
        #expect(plain.contains("Csak olvasható lista (1 bejegyzés)") && plain.contains("<ol class=\"track-list\"><li class=\"track-row kind-bug ")
                && plain.contains("<strong>Mentés hiba</strong>") && !plain.contains("log.js"))

        let tagged = try await get(browser, "/api/track/main/tag/UI", headers: headers)
        #expect(tagged.body.string.contains("\"node\":\"doboz-1\"") && tagged.body.string.contains("\"sheet\":\"lap\""))
        #expect(tagged.body.string.contains("Mentés hiba") && tagged.body.string.contains("\"rows\"") && tagged.body.string.contains("track-row kind-bug"))

        // Kívülálló szerkesztő: nem látja a projekt naplóját.
        let outsider = try await login(browser, name: "outsider", password: "titkos-jelszo", path: "sajat")
        #expect(try await get(browser, "/api/track/main", headers: ["Cookie": outsider.cookie]).status == .forbidden)
        // Bejelentkezés nélkül: nem nyilvános projekt.
        #expect(try await get(browser, "/api/track/main").status == .unauthorized)

        // A tulajdonos számlálója: neki szól (címzett és említés).
        let ownerSession = try await login(browser, name: "owner", password: "titkos-jelszo", path: "main/lap")
        let ownerListing = try await get(browser, "/api/track/main", headers: ["Cookie": ownerSession.cookie])
        let ownerJSON = try #require(JSONSerialization.jsonObject(with: Data(ownerListing.body.string.utf8)) as? [String: Any])
        let counts = (ownerJSON["snapshot"] as? [String: Any])?["counts"] as? [String: Int]
        #expect(counts == ["unseen": 1, "direct": 1])
    }
}

// Lap és mappa átnevezése / áthelyezése: a Log `@/…` hivatkozásai az új útvonalat kapják (döntés: 2026-12-07).
@Test func trackLinksFollowRenamedSheets() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-track-rename-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("titkos-jelszo", cost: 4)
    try store.setUser(name: "admin", role: .admin, passwordHash: hash)
    try store.setUser(name: "owner", role: .editor, passwordHash: hash)
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let project = try WorksheetPath(["main"])
    _ = try store.open(project, user: owner)
    _ = try store.open(WorksheetPath(folder: ["main"], sheet: "lap", main: false), user: owner, createOnly: true)
    _ = try store.open(try WorksheetPath(["main", "al"]), user: owner)
    let live = TrackLive(store: store)
    let access = try store.trackAccess("main", user: owner)
    let ticket = try live.track.perform(access.project, TrackRequest(action: "create", title: "Hivatkozások",
        text: "@/lap#doboz-1 @/al @/al/belso @/lapka", kind: .note), rights: access.rights, members: access.members).ticket!
    let text = { try live.track.ticket(access.project, id: ticket.id, rights: access.rights).text }

    _ = try #require(try store.manage(try store.sheetPath(["main", "lap"]), operation: DocumentAction(scope: "sheet", action: "rename", value: "Új lap"),
                                      user: owner, unlocks: []))
    #expect(try text() == "@/uj_lap#doboz-1 @/al @/al/belso @/lapka")
    _ = try store.renameSubfolder(project, named: "al", to: "Másik", user: owner, unlocks: [])
    #expect(try text() == "@/uj_lap#doboz-1 @/masik @/masik/belso @/lapka")
    _ = try store.manage(try store.sheetPath(["main", "uj_lap"]), operation: DocumentAction(scope: "sheet", action: "move", value: "main/masik"),
                         user: owner, unlocks: [])
    #expect(try text() == "@/masik/uj_lap#doboz-1 @/masik @/masik/belso @/lapka")
}
