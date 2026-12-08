import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes
import ThinkTrack

// A Log (ThinkTrack) biztonsági tesztjei a szerveren át: hozzáférés projektjog szerint (privát,
// nyilvános, jelszavas), vendég, CSRF, útvonal-trükkök, méretkorlát, tárolt HTML, „Vissza” cím, WebSocket-eredet.

/// Bejelentkezés jelszóval; a CSRF-token a Log oldalról (az a projekt minden olvasójának elérhető).
private func signIn(_ browser: some TestingApplicationTester, _ name: String, logOf project: String) async throws -> (cookie: String, csrf: String) {
    let loginPage = try await get(browser, "/login")
    let first = try cookie(loginPage)
    let token = try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)
    let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": first]) { request in
        try request.content.encode(Credentials(name: name, password: "titkos-jelszo", csrf: token), as: .urlEncodedForm)
    }
    let session = try cookie(signedIn)
    let page = try await get(browser, "/\(project)/?log", headers: ["Cookie": session])
    return (session, try attribute("data-csrf=\"", in: page.body.string))
}

@Test func trackEndpointsEnforceProjectAccess() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-tracksec-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("titkos-jelszo", cost: 4)
    for (name, role) in [("admin", Role.admin), ("owner", .editor), ("member", .editor), ("outsider", .editor), ("visitor", .guest)] {
        try store.setUser(name: name, role: role, passwordHash: hash)
    }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    func project(_ name: String) throws -> WorksheetPath {
        let path = try WorksheetPath([name])
        _ = try store.open(path, user: owner)
        _ = try store.manage(path, operation: DocumentAction(scope: "project", action: "grant", value: "member"), user: owner, unlocks: [])
        return path
    }
    _ = try project("titok")
    let open = try project("nyilt")
    _ = try store.manage(open, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])
    let locked = try project("zart")
    _ = try store.manage(locked, operation: DocumentAction(scope: "project", action: "password", value: "zart-jelszo"), user: owner, unlocks: [])
    let outsiderHome = try WorksheetPath(["kint"])
    _ = try store.open(outsiderHome, user: User(name: "outsider", role: .editor, passwordHash: ""))

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let readPaths = ["/titok/?log", "/api/track/titok", "/api/track/titok/ticket/abc", "/api/track/titok/search?q=x", "/api/track/titok/tag/ui"]

        // Bejelentkezés nélkül a privát projekt Logja semmilyen formában nem olvasható.
        for path in readPaths {
            #expect(try await get(browser, path).status == .unauthorized, "névtelen: \(path)")
        }
        // Más projekt szerkesztője sem olvashatja.
        let outsider = try await signIn(browser, "outsider", logOf: "kint")
        for path in readPaths {
            #expect(try await get(browser, path, headers: ["Cookie": outsider.cookie]).status == .forbidden, "kívülálló: \(path)")
        }
        let foreign = try await browser.sendRequest(.POST, "/api/track/titok", headers: ["Cookie": outsider.cookie, "X-CSRF-Token": outsider.csrf,
            "Content-Type": "application/json"], body: ByteBuffer(string: #"{"action":"create","title":"Betörés"}"#))
        #expect(foreign.status == .forbidden)

        // Nyilvános projekt: névtelenül olvasható, de nem írható (CSRF-token sincs).
        #expect(try await get(browser, "/api/track/nyilt").status == .ok)
        let anonymousWrite = try await browser.sendRequest(.POST, "/api/track/nyilt", headers: ["Content-Type": "application/json"],
            body: ByteBuffer(string: #"{"action":"create","title":"Spam"}"#))
        #expect(anonymousWrite.status == .forbidden)
        // Vendég szerepkör: olvas, de érvényes tokennel sem írhat.
        let visitor = try await signIn(browser, "visitor", logOf: "nyilt")
        let visitorListing = try await get(browser, "/api/track/nyilt", headers: ["Cookie": visitor.cookie])
        #expect(visitorListing.body.string.contains("\"writable\":false"))
        let visitorWrite = try await browser.sendRequest(.POST, "/api/track/nyilt", headers: ["Cookie": visitor.cookie, "X-CSRF-Token": visitor.csrf,
            "Content-Type": "application/json"], body: ByteBuffer(string: #"{"action":"create","title":"Vendég"}"#))
        #expect(visitorWrite.status == .forbidden)

        // Jelszavas projekt: a tag is csak feloldás után (423).
        let member = try await signIn(browser, "member", logOf: "titok")
        #expect(try await get(browser, "/api/track/zart", headers: ["Cookie": member.cookie]).status == .locked)

        // CSRF: hiányzó vagy hibás token.
        let json: HTTPHeaders = ["Cookie": member.cookie, "Content-Type": "application/json"]
        var wrong = json
        wrong.add(name: "X-CSRF-Token", value: "rossz-token")
        for headers in [json, wrong] {
            #expect(try await browser.sendRequest(.POST, "/api/track/titok", headers: headers,
                                                  body: ByteBuffer(string: #"{"action":"create","title":"x"}"#)).status == .forbidden)
        }
        var good = json
        good.add(name: "X-CSRF-Token", value: member.csrf)

        // Útvonal-trükkök: ticketazonosító és címke.
        for id in ["..%2F..%2Fetc%2Fpasswd", "ABC", "a%00b", String(repeating: "a", count: 65)] {
            let status = try await get(browser, "/api/track/titok/ticket/\(id)", headers: ["Cookie": member.cookie]).status
            // A `..` útvonalat már a statikus fájlkezelő előszűrője elutasítja (403); a többi a Log útvonaláig ér (404 / 400).
            #expect([.notFound, .badRequest, .forbidden].contains(status), "ticket: \(id) → \(status)")
        }
        #expect(try await get(browser, "/api/track/titok/tag/%3Cscript%3E", headers: ["Cookie": member.cookie]).status == .badRequest)

        // Méretkorlát: a kérés törzse legfeljebb 512 KB.
        let huge = #"{"action":"create","title":"x","text":""# + String(repeating: "a", count: 600_000) + #""}"#
        #expect(try await browser.sendRequest(.POST, "/api/track/titok", headers: good, body: ByteBuffer(string: huge)).status == .payloadTooLarge)

        // Tárolt HTML: JSON-ként, szövegként jön vissza; a szerver HTML-be sosem rajzolja.
        let payload = #"<img src=x onerror=alert(1)><script>alert(2)</script>"#
        let created = try await browser.sendRequest(.POST, "/api/track/titok", headers: good,
            body: ByteBuffer(string: #"{"action":"create","title":"\#(payload.replacingOccurrences(of: "\"", with: "\\\""))","text":"[x](javascript:alert(3))"}"#))
        #expect(created.status == .ok && created.headers.first(name: .contentType)?.hasPrefix("application/json") == true)
        let page = try await get(browser, "/titok/?log", headers: ["Cookie": member.cookie])
        #expect(!page.body.string.contains("onerror") && !page.body.string.contains("alert("))
        #expect(page.headers.first(name: "Content-Security-Policy")?.contains("script-src 'self'") == true)

        // „Vissza” cím: csak a projekt saját címe; külső vagy trükkös cím helyett a projekt oldaltérképe.
        for from in ["https://gonosz.example/", "//gonosz.example", "javascript:alert(1)", "/masik/", "/titok?x=1", "/titok/#x", "/titok//x"] {
            let html = try await get(browser, "/titok/?log&from=" + encodeQuery(from), headers: ["Cookie": member.cookie]).body.string
            #expect(html.contains("data-back=\"/titok/?map\""), "from: \(from)")
        }
        // Lapról nyitva is a projekt oldaltérképére visz; egy mappa oldaltérképe (a mutatott lappal) megmarad.
        let back = try await get(browser, "/titok/?log&from=" + encodeQuery("/titok/al/?page=b"), headers: ["Cookie": member.cookie]).body.string
        #expect(back.contains("data-back=\"/titok/?map\""))
        let map = try await get(browser, "/titok/?log&from=" + encodeQuery("/titok/al/?map&page=b"), headers: ["Cookie": member.cookie]).body.string
        #expect(map.contains("data-back=\"/titok/al/?map&amp;page=b\"") || map.contains("data-back=\"/titok/al/?map&page=b\""))
    }
}

@Test func trackWebSocketAcceptsOnlySameOrigin() {
    #expect(TrackLive.sameOrigin(origin: nil, host: "localhost:8888"))
    #expect(TrackLive.sameOrigin(origin: "http://localhost:8888", host: "localhost:8888"))
    #expect(TrackLive.sameOrigin(origin: "https://Pelda.hu", host: "pelda.hu"))
    #expect(!TrackLive.sameOrigin(origin: "http://localhost:9999", host: "localhost:8888"))
    #expect(!TrackLive.sameOrigin(origin: "https://gonosz.example", host: "pelda.hu"))
    #expect(!TrackLive.sameOrigin(origin: "null", host: "pelda.hu"))
    #expect(!TrackLive.sameOrigin(origin: "https://pelda.hu.gonosz.example", host: "pelda.hu"))
    #expect(!TrackLive.sameOrigin(origin: "http://localhost:8888", host: nil))
}

@Test func trackAuditFixesOnTheServer() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-trackfix-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let hash = try Bcrypt.hash("titkos-jelszo", cost: 4)
    for (name, role) in [("admin", Role.admin), ("owner", .editor), ("member", .editor)] { try store.setUser(name: name, role: role, passwordHash: hash) }
    let owner = User(name: "owner", role: .editor, passwordHash: "")
    let open = try WorksheetPath(["nyilt"])
    var sheet = try store.open(open, user: owner)
    _ = try store.manage(open, operation: DocumentAction(scope: "project", action: "grant", value: "member"), user: owner, unlocks: [])
    _ = try store.manage(open, operation: DocumentAction(scope: "project", action: "mode", value: "public"), user: owner, unlocks: [])

    // A3: csoport nevét új fiók nem kaphatja meg.
    let track = TrackStore(flushDelay: 60)
    let access = try store.trackAccess("nyilt", user: owner)
    _ = try track.perform(access.project, TrackRequest(action: "groupSave", group: TrackGroup(name: "fejlesztok", members: ["member"])),
                          rights: access.rights, members: access.members)
    track.flush()
    #expect(throws: Abort.self) { try store.setUser(name: "fejlesztok", role: .editor, passwordHash: hash) }

    // Csoport átnevezése: a ticketek címzettjei és @említései is az új nevet kapják (a hasonló kezdetű név nem).
    let created = try track.perform(access.project, TrackRequest(action: "create", title: "Csoportnak", text: "Szia @fejlesztok és @fejlesztokx, `@fejlesztok`",
                                                                 recipients: ["fejlesztok"]), rights: access.rights, members: access.members)
    let ticketID = try #require(created.ticket?.id)
    _ = try track.perform(access.project, TrackRequest(action: "comment", id: ticketID, comment: "Kérdés @fejlesztok!"),
                          rights: access.rights, members: access.members)
    _ = try track.perform(access.project, TrackRequest(action: "groupSave", group: TrackGroup(name: "fejlesztes", members: ["member"]), name: "fejlesztok"),
                          rights: access.rights, members: access.members)
    let renamed = try track.ticket(access.project, id: ticketID, rights: access.rights)
    #expect(renamed.recipients == ["fejlesztes"])
    #expect(renamed.text == "Szia @fejlesztes és @fejlesztokx, `@fejlesztok`")
    #expect(renamed.comments.last?.text == "Kérdés @fejlesztes!")
    #expect(TrackText.renamingMention("@a-b @a- @a", from: "a", to: "c") == "@a-b @c- @c")
    _ = try track.perform(access.project, TrackRequest(action: "groupSave", group: TrackGroup(name: "fejlesztok", members: ["member"]), name: "fejlesztes"),
                          rights: access.rights, members: access.members)
    for action in ["trash", "purge"] {
        _ = try track.perform(access.project, TrackRequest(action: action, id: ticketID), rights: access.rights, members: access.members)
    }
    track.flush()

    // A5: a címkenézet a lap változását követi (gyorsítótár a módosítási idő szerint).
    sheet.nodes = [try JSONDecoder().decode(Idea.self, from: Data(##"{"id":"d1","type":"box","text":"A","pos":{"x":0,"y":0},"tags":["ui"]}"##.utf8))]
    sheet = try store.update(open, worksheet: sheet, user: owner)
    #expect(try store.taggedBoxes("nyilt", tag: "ui", user: owner).map(\.node) == ["d1"])
    try await Task.sleep(nanoseconds: 1_100_000_000)
    sheet.nodes[0].tags = ["mas"]
    _ = try store.update(open, worksheet: sheet, user: owner)
    #expect(try store.taggedBoxes("nyilt", tag: "ui", user: owner).isEmpty)
    // Nem főlap címkéi is: a mappa minden lapja (a projekt gyökerében és az almappában is).
    let second = try WorksheetPath(folder: ["nyilt"], sheet: "masodik", main: false)
    var other = try store.open(second, user: owner, createOnly: true)
    other.nodes = [try JSONDecoder().decode(Idea.self, from: Data(##"{"id":"d2","type":"box","text":"B","pos":{"x":0,"y":0},"tags":["mas"]}"##.utf8))]
    _ = try store.update(second, worksheet: other, user: owner)
    _ = try store.createSubfolder(open, named: "al", user: owner, unlocks: [])
    let nested = try WorksheetPath(folder: ["nyilt", "al"], sheet: "belso", main: false)
    var inner = try store.open(nested, user: owner, createOnly: true)
    inner.nodes = [try JSONDecoder().decode(Idea.self, from: Data(##"{"id":"d3","type":"box","text":"C","pos":{"x":0,"y":0},"tags":["mas"]}"##.utf8))]
    _ = try store.update(nested, worksheet: inner, user: owner)
    #expect(try Set(store.taggedBoxes("nyilt", tag: "mas", user: owner).map(\.node)) == ["d1", "d2", "d3"])

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let member = try await signIn(browser, "member", logOf: "nyilt")
        let headers: HTTPHeaders = ["Cookie": member.cookie, "X-CSRF-Token": member.csrf, "Content-Type": "application/json"]
        _ = try await browser.sendRequest(.POST, "/api/track/nyilt", headers: headers, body: ByteBuffer(string: #"{"action":"create","title":"Első"}"#))

        // K1: névtelen olvasó nem kapja meg a tagok és a csoportok tagjainak nevét; az író igen.
        let anonymous = try JSONSerialization.jsonObject(with: Data(try await get(browser, "/api/track/nyilt").body.string.utf8)) as? [String: Any]
        #expect((anonymous?["members"] as? [String])?.isEmpty == true)
        #expect(Set((anonymous?["people"] as? [String: Any])?.keys.map { $0 } ?? []) == ["member"])
        let groups = (anonymous?["snapshot"] as? [String: Any])?["groups"] as? [[String: Any]]
        #expect(groups?.first?["members"] as? [String] == [])
        let writer = try JSONSerialization.jsonObject(with: Data(try await get(browser, "/api/track/nyilt", headers: ["Cookie": member.cookie]).body.string.utf8)) as? [String: Any]
        #expect((writer?["members"] as? [String])?.contains("admin") == true)

        // A1: nosniff.
        #expect(try await get(browser, "/api/track/nyilt").headers.first(name: "X-Content-Type-Options") == "nosniff")

        // K2: a löket (10) után 429; a saját állapot (látta) külön, bőkezűbb vödörből.
        var statuses: [HTTPStatus] = []
        for index in 0..<12 {
            statuses.append(try await browser.sendRequest(.POST, "/api/track/nyilt", headers: headers,
                                                          body: ByteBuffer(string: #"{"action":"create","title":"Sok \#(index)"}"#)).status)
        }
        #expect(statuses.contains(.tooManyRequests))
        #expect(try await browser.sendRequest(.POST, "/api/track/nyilt", headers: headers, body: ByteBuffer(string: #"{"action":"readAll"}"#)).status == .ok)
    }
}

@Test func trackWebSocketAcceptsConfiguredOrigins() {
    #expect(TrackLive.sameOrigin(origin: "https://thinknodes.example.org", host: "127.0.0.1:8080", allowed: ["https://thinknodes.example.org"]))
    #expect(!TrackLive.sameOrigin(origin: "https://mas.example.org", host: "127.0.0.1:8080", allowed: ["https://thinknodes.example.org"]))
}
