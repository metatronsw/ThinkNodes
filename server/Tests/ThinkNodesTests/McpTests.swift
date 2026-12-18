import ThinkTable
@testable import ThinkTrack
import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkMcp
@testable import ThinkNodes
@testable import ThinkRender

// MCP-végpont (docs/mcp-plan.md): a vázlat elrendezése, a tokenek, a JSON-RPC kézfogás és az eszközök.

private func overlaps(_ a: Idea, _ b: Idea) -> Bool {
    abs(a.position.x - b.position.x) < (a.width + b.width) / 2 - 0.5 && abs(a.position.y - b.position.y) < (a.height + b.height) / 2 - 0.5
}

private func contains(_ outer: Idea, _ inner: Idea) -> Bool {
    abs(outer.position.x - inner.position.x) <= (outer.width - inner.width) / 2 + 0.5
        && abs(outer.position.y - inner.position.y) <= (outer.height - inner.height) / 2 + 0.5
}

@Test func outlineTreeHasNoOverlapsAndDrawsParentArrows() throws {
    var nodes = [OutlineNode(id: "root", text: "**Fotoszintézis**")]
    for branch in 0..<4 {
        nodes.append(OutlineNode(id: "b\(branch)", text: "Ág \(branch) egy kicsit hosszabb szöveggel, hogy tördelni kelljen", parent: "root"))
        for leaf in 0..<(branch + 1) { nodes.append(OutlineNode(id: "l\(branch)-\(leaf)", text: "Levél \(leaf)", parent: "b\(branch)")) }
    }
    for layout in OutlineLayout.allCases {
        let drawing = try Outline(nodes: nodes, links: [OutlineLink(from: "l0-0", to: "l3-2", label: "kapcsolat\nkét sorban", arrow: "both", dashed: true)],
                                  layout: layout).drawing()
        #expect(drawing.nodes.count == nodes.count)
        #expect(drawing.edges.count == nodes.count - 1 + 1)
        for (i, a) in drawing.nodes.enumerated() { for b in drawing.nodes[(i + 1)...] { #expect(!overlaps(a, b)) } }
        // A lap érvényes (azonosítók, méretek, vonalak).
        try Worksheet(appearance: Appearance(), title: "Próba", nodes: drawing.nodes, edges: drawing.edges).validate()
        let root = try #require(drawing.nodes.first { $0.id == drawing.ids["root"] })
        let child = try #require(drawing.nodes.first { $0.id == drawing.ids["b0"] })
        switch layout {
        case .down, .layered: #expect(child.position.y > root.position.y)
        case .right: #expect(child.position.x > root.position.x)
        case .grid, .radial, .playful: break
        }
        // Játékos elrendezésben a fa vonalai íveltek; a szigorú rács cellái egyformák (soronként azonos magasság).
        #expect(drawing.edges.first?.type == (layout == .playful ? .sCurve : .straight))
        if layout == .grid { #expect(Set(drawing.nodes.map { $0.position.x }).count <= 5 && Set(drawing.nodes.map { $0.position.y }).count <= 4) }
        let cross = try #require(drawing.edges.last)
        #expect(cross.label == "kapcsolat\nkét sorban" && cross.startArrow == true && cross.appearance == .dashed)
    }
}

@Test func outlineContainersHoldTheirChildren() throws {
    let outline = Outline(nodes: [
        OutlineNode(id: "g", text: "Kloroplasztisz", color: "green"),
        OutlineNode(id: "a", text: "Fényszakasz", inside: "g"),
        OutlineNode(id: "b", text: "Calvin-ciklus", parent: "a", inside: "g", shape: "ellipse"),
        OutlineNode(id: "inner", text: "", inside: "g"),
        OutlineNode(id: "deep", text: "Mélyen", inside: "inner"),
        OutlineNode(id: "out", text: "Kint", url: "https://example.com/")
    ])
    let drawing = try outline.drawing()
    func node(_ id: String) throws -> Idea { try #require(drawing.nodes.first { $0.id == drawing.ids[id] }) }
    let group = try node("g")
    #expect(group.container == true && group.verticalAlignment == .top)
    for id in ["a", "b", "inner", "deep"] { #expect(contains(group, try node(id))) }
    #expect(try node("a").parent == group.id)
    #expect(contains(try node("inner"), try node("deep")))
    #expect(try node("deep").parent == (try node("inner")).id)
    #expect(!overlaps(group, try node("out")))
    #expect(!overlaps(try node("a"), try node("b")))
    #expect(try node("out").link?.target == "https://example.com/")
    #expect(try node("b").shape == .ellipse)
    try Worksheet(appearance: Appearance(), title: "Próba", nodes: drawing.nodes, edges: drawing.edges).validate()
}

@Test func outlineRejectsBadInputWithReadableErrors() throws {
    func message(_ outline: Outline) -> String {
        do { _ = try outline.drawing(); return "" } catch let error as OutlineError { return error.message } catch { return "?" }
    }
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: ""), OutlineNode(id: "a", text: "")])).contains("Duplicate"))
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: "", parent: "x")])).contains("unknown node"))
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: "", parent: "b"), OutlineNode(id: "b", text: "", parent: "a")])).contains("cycle"))
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: "", inside: "b"), OutlineNode(id: "b", text: "", inside: "a")])).contains("cycle"))
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: "", color: "neon")])).contains("Unknown color"))
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: "", url: "javascript:alert(1)")])).contains("http"))
    #expect(message(Outline(nodes: [OutlineNode(id: "a", text: "")], links: [OutlineLink(from: "a", to: "a")])).contains("itself"))
    #expect(throws: OutlineError.self) { try Outline(arguments: ["nodes": [Any]()]) }
    #expect(throws: OutlineError.self) { try Outline(arguments: ["nodes": [["id": "a", "text": "x"]], "layout": "spiral"]) }
    // Számként adott azonosító is elfogadott; ismétlődő vonal csak egyszer jön létre.
    let outline = try Outline(arguments: ["nodes": [["id": 1, "text": "x"], ["id": 2, "text": "y", "parent": 1]], "links": [["from": 1, "to": 2]]])
    #expect(try outline.drawing().edges.count == 1)
}

@Test func outlineAddsNextToExistingBoxes() throws {
    let first = try Outline(nodes: [OutlineNode(id: "a", text: "Meglévő"), OutlineNode(id: "b", text: "Másik", parent: "a")]).drawing()
    let existing = try #require(first.nodes.first)
    let added = try Outline(nodes: [OutlineNode(id: "new", text: "Új", parent: existing.id)],
                            links: [OutlineLink(from: "new", to: first.nodes[1].id)]).drawing(existing: first.nodes, existingEdges: first.edges)
    let right = first.nodes.map { $0.position.x + $0.width / 2 }.max() ?? 0
    #expect(added.nodes.allSatisfy { $0.position.x - $0.width / 2 > right })
    #expect(added.edges.count == 2 && added.edges[0].source == existing.id)
    try Worksheet(appearance: Appearance(), title: "Próba", nodes: first.nodes + added.nodes, edges: first.edges + added.edges).validate()
    // Meglévő doboz azonosítója új doboznak nem adható.
    #expect(throws: OutlineError.self) { try Outline(nodes: [OutlineNode(id: existing.id, text: "")]).drawing(existing: first.nodes) }
}

@Test func sheetEditUpdatesAndDeletesBoxes() throws {
    let drawing = try Outline(nodes: [
        OutlineNode(id: "g", text: "Csoport"), OutlineNode(id: "a", text: "A", inside: "g"), OutlineNode(id: "b", text: "B", parent: "a", inside: "g"),
        OutlineNode(id: "c", text: "C", parent: "g"), OutlineNode(id: "d", text: "D", parent: "c")
    ]).drawing()
    var sheet = Worksheet(appearance: Appearance(), title: "Próba", nodes: drawing.nodes, edges: drawing.edges)
    let id = drawing.ids
    let before = try #require(sheet.nodes.first { $0.id == id["c"] })
    // Szöveg, felirat, szín; a doboz a hosszabb szöveghez nő, a közepe marad.
    let long = String(repeating: "hosszabb szöveg ", count: 12)
    var done = try SheetEdit(updates: [.init(id: id["c"]!, text: long, name: "Felirat", color: "yellow")]).apply(to: &sheet)
    let after = try #require(sheet.nodes.first { $0.id == id["c"] })
    #expect(done.updated == 1 && after.text == long && after.boxName == "Felirat" && after.fill == "@18")
    #expect(after.height > before.height && after.position == before.position)
    try sheet.validate()
    // Sima doboz megjegyzése a doboz alatt: külön mező, üres szöveggel törölhető; három sor már sok.
    _ = try SheetEdit(updates: [.init(id: id["c"]!, comment: "kísérő szöveg")]).apply(to: &sheet)
    #expect(sheet.nodes.first { $0.id == id["c"] }?.comment == "kísérő szöveg")
    #expect((outlineSummary(sheet)["nodes"] as? [[String: Any]])?.contains { $0["comment"] as? String == "kísérő szöveg" } == true)
    #expect(throws: OutlineError.self) { try SheetEdit(updates: [.init(id: id["c"]!, comment: "1\n2\n3")]).apply(to: &sheet) }
    _ = try SheetEdit(updates: [.init(id: id["c"]!, comment: "")]).apply(to: &sheet)
    #expect(sheet.nodes.first { $0.id == id["c"] }?.comment == nil)
    // Példány: az új doboz átveszi a forrás közös mezőit; a forrás lesz az 1., leválasztva önálló.
    var twin = Idea(id: "iker", text: "", position: Point(x: 900, y: 900))
    try SheetEdit.makeInstance(&twin, of: id["c"]!, in: &sheet, others: [])
    sheet.nodes.append(twin)
    let origin = try #require(sheet.nodes.first { $0.id == id["c"] })
    #expect(origin.instanceNo == 1 && twin.instanceNo == 2 && twin.instance == origin.instance && twin.text == origin.text && twin.position.x == 900)
    try sheet.validate()
    let unchanged = sheet
    _ = try SheetEdit(updates: [.init(id: "iker", color: "red")]).apply(to: &sheet)
    try sheet.syncInstances(from: unchanged)
    #expect(sheet.nodes.first { $0.id == id["c"] }?.fill == "@7")
    _ = try SheetEdit(updates: [.init(id: "iker", detach: true)]).apply(to: &sheet)
    #expect(sheet.nodes.first { $0.id == "iker" }?.instance == nil)
    sheet.nodes.removeAll { $0.id == "iker" }
    _ = try SheetEdit(updates: [.init(id: id["c"]!, detach: true)]).apply(to: &sheet)
    // Vonal törlése a két végével.
    done = try SheetEdit(deleteLinks: [SheetEdit.LinkRef(from: id["c"]!, to: id["d"]!)]).apply(to: &sheet)
    #expect(done.lines == 1 && sheet.edges.count == 2)
    // Konténer törlése: a tartalma és az érintett vonalak is mennek.
    done = try SheetEdit(deleteBoxes: [id["g"]!]).apply(to: &sheet)
    #expect(done.boxes == 3 && done.lines == 2 && Set(sheet.nodes.map(\.id)) == Set([id["c"]!, id["d"]!]) && sheet.edges.isEmpty)
    try sheet.validate()
    // Hibák: ismeretlen doboz, ismeretlen vonal, üres kérés.
    #expect(throws: OutlineError.self) { try SheetEdit(deleteBoxes: ["nincs"]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(deleteLinks: [SheetEdit.LinkRef(from: id["c"]!, to: id["d"]!)]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: [:]) }
    #expect(try SheetEdit(arguments: ["update": [["id": "x", "text": "y"]], "delete_boxes": ["z"]]).updates.count == 1)
}

@Test func mcpTokensAreStoredHashedAndCanBeRevoked() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let access = McpAccess(file: file)
    // A végpont alapból be van kapcsolva (döntés 2026-12-10).
    #expect(access.enabled)
    let made = try #require(try access.create(user: "Anna", label: "  Claude   Code "))
    #expect(made.secret.hasPrefix("tn_") && made.token.label == "Claude Code" && made.token.readOnly == nil && made.token.project == nil)
    #expect(!String(decoding: try Data(contentsOf: file), as: UTF8.self).contains("project"))
    // A korábban készült csak olvasó és projektenkénti tokenek a következő betöltéskor megszűnnek; a régi `enabled`
    // mező is kikerül (a végpont attól bekapcsolva marad).
    let legacy = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-regi-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: legacy) }
    try Data(#"{"enabled":true,"tokens":[{"id":"r1","user":"Anna","project":"teszt","label":"régi","hash":"x","created":1,"readOnly":true},{"id":"p1","user":"Anna","project":"teszt","label":"projektes","hash":"y","created":2},{"id":"w1","user":"Anna","label":"új","hash":"z","created":3}]}"#.utf8).write(to: legacy)
    let loaded = McpAccess(file: legacy)
    let rewritten = String(decoding: try Data(contentsOf: legacy), as: UTF8.self)
    #expect(loaded.tokens(of: "Anna").map(\.id) == ["w1"] && loaded.enabled && !rewritten.contains("r1") && !rewritten.contains("p1") && !rewritten.contains("enabled"))
    // Kikapcsolva tárolódik (`disabled`), és újraolvasva is ki van kapcsolva.
    try loaded.setEnabled(false)
    #expect(!McpAccess(file: legacy).enabled)
    #expect(!String(decoding: try Data(contentsOf: file), as: UTF8.self).contains(made.secret))
    #expect(made.secret.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) == made.secret && !made.secret.contains("&") && !made.secret.contains("="))
    // Újraolvasva is érvényes; hibás titok nem.
    let again = McpAccess(file: file)
    #expect(again.enabled && again.authenticate(made.secret)?.user == "Anna")
    #expect(again.authenticate(made.secret + "x") == nil && again.authenticate("jelszo") == nil)
    // Más felhasználó nem vonhatja vissza.
    try again.revoke(id: made.token.id, user: "Bela")
    #expect(again.authenticate(made.secret) != nil)
    try again.revoke(id: made.token.id, user: "Anna")
    #expect(again.authenticate(made.secret) == nil && again.tokens(of: "Anna").isEmpty)
    for _ in 0..<McpAccess.perUser { #expect(try again.create(user: "Anna", label: "t") != nil) }
    #expect(try again.create(user: "Anna", label: "t") == nil)
}

/// JSON-RPC kérés a központi végpontra (`POST /mcp`, token a fejlécben). A `project` csak a hívó oldal olvashatóságáért van
/// itt (a végpont nem projektenkénti); a `tool` ebből egészíti ki az útvonalakat.
func rpc(_ browser: some TestingApplicationTester, project: String? = nil, token: String?, _ method: String, _ params: [String: Any] = [:], id: Any? = 1,
                 path: String = "/mcp", headers extra: HTTPHeaders = [:]) async throws -> (status: HTTPStatus, json: [String: Any]) {
    var message: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
    if let id { message["id"] = id }
    var headers = extra
    headers.replaceOrAdd(name: .contentType, value: "application/json")
    if let token { headers.replaceOrAdd(name: .authorization, value: "Bearer " + token) }
    let body = try JSONSerialization.data(withJSONObject: message)
    let response = try await browser.sendRequest(.POST, path, headers: headers, body: ByteBuffer(data: body))
    let json = (try? JSONSerialization.jsonObject(with: Data(response.body.readableBytesView))) as? [String: Any] ?? [:]
    return (response.status, json)
}

/// A teszt projekten belüli útvonala teljes útvonallá (a projekt az első tag): "" → "projekt", "mappa/lap" →
/// "projekt/mappa/lap"; a már projekttel kezdődő útvonal (pl. egy eszköz válaszából) marad.
func full(_ value: String, in project: String) -> String {
    value.isEmpty ? project : value == project || value.hasPrefix(project + "/") ? value : project + "/" + value
}

/// Eszközhívás: a szöveges tartalom JSON-ként (hibánál `["error": szöveg]`). A `project` a fő útvonalmezők elé kerül
/// (`full`), a Log / Chat / feladat eszközök `project` mezőt kapnak.
func tool(_ browser: some TestingApplicationTester, project: String, token: String, _ name: String, _ arguments: [String: Any]) async throws -> [String: Any] {
    var arguments = arguments
    for field in ["path", "folder", "parent", "from", "web", "replace"] {
        if let value = arguments[field] as? String, !(name == "upload_zip" && field == "replace" && value.isEmpty) { arguments[field] = full(value, in: project) }
    }
    if ["read_messages", "post_message", "tasks"].contains(name), arguments["project"] == nil { arguments["project"] = project }
    let reply = try await rpc(browser, project: project, token: token, "tools/call", ["name": name, "arguments": arguments])
    #expect(reply.status == .ok)
    let result = try #require(reply.json["result"] as? [String: Any])
    let text = try #require((result["content"] as? [[String: Any]])?.first?["text"] as? String)
    if result["isError"] as? Bool == true { return ["error": text] }
    return try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
}

/// DESIGN.md „Fájlok a munkalapon”: egy munkalapon egy fájlnak egy doboza van; a másik mappából hivatkozott fájl második
/// elhelyezése is a meglévő dobozt adja vissza.
@Test func mcpPlacesAFileOncePerSheet() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "Anna", role: .admin, passwordHash: try Bcrypt.hash("anna-jelszava", cost: 4))
    let anna = try #require(try store.user(named: "Anna"))
    let key = try store.createNamed(.project, in: [], name: "Biológia", user: anna).parts[0]
    let token = try #require(try McpAccess(file: root.appendingPathComponent(".mcp.json")).create(user: "Anna", label: "író")).secret
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        _ = try await tool(browser, project: key, token: token, "create_folder", ["parent": "", "name": "Galéria"])
        let gallery = try #require(try await tool(browser, project: key, token: token, "create_sheet", ["folder": "galeria", "title": "Képek", "nodes": [["id": "x", "text": "Képek"]]])["path"] as? String)
        let home = try #require(try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Forrás", "nodes": [["id": "y", "text": "Forrás"]]])["path"] as? String)
        _ = try await tool(browser, project: key, token: token, "add_file", ["path": home, "filename": "adat.md", "content": "# Adat"])
        let first = try await tool(browser, project: key, token: token, "place_file", ["path": gallery, "filename": "adat.md", "from": ""])
        let second = try await tool(browser, project: key, token: token, "place_file", ["path": gallery, "filename": "adat.md", "from": ""])
        #expect(first["box"] != nil && first["note"] == nil, "\(first)")
        #expect(second["note"] != nil && second["box"] as? String == first["box"] as? String, "\(second)")
    }
}

@Test func mcpEndpointWorksInsideOneProjectWithTheTokenUsersRights() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Anna", role: .editor, passwordHash: try Bcrypt.hash("anna-jelszava", cost: 4))
    try store.setUser(name: "Bela", role: .editor, passwordHash: try Bcrypt.hash("bela-jelszava", cost: 4))
    let anna = try #require(try store.user(named: "Anna"))
    let key = try store.createNamed(.project, in: [], name: "Biológia", user: anna).parts[0]
    let otherKey = try store.createNamed(.project, in: [], name: "Kémia", user: anna).parts[0]
    // Belső útvonal ("mappa/lap") vagy az eszközök teljes útvonala ("projekt/mappa/lap").
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let write = try #require(try access.create(user: "Anna", label: "író")).secret
    let read = try #require(try access.create(user: "Anna", label: "olvasó")).secret
    let other = try #require(try access.create(user: "Bela", label: "más")).secret
    let gone = try #require(try access.create(user: "Nincs", label: "törölt fiók")).secret
    // Tartalék (a tokenenkénti kéréskorlát, 60 hívás egy lökésben, miatt): az ellenőrző szakasz ezzel fut.
    let spare = try #require(try access.create(user: "Anna", label: "tartalék")).secret

    // Kikapcsolva a végpont nem él (alapból be van kapcsolva).
    try access.setEnabled(false)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let off = try await rpc(try app.testing(), project: key, token: write, "ping")
        #expect(off.status == .notFound)
    }
    try access.setEnabled(true)

    let world = McpWorld(store: store, root: root, anna: anna, key: key, otherKey: otherKey, write: write, read: read, other: other, gone: gone, spare: spare)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        try await world.handshakeAndContract(browser)
        let made = try await world.createAndBrowse(browser)
        try await world.addEditAndConflicts(browser, sheetPath: made.sheetPath, anchor: made.anchor, saved: made.saved)
        try await world.styleReadAndArrange(browser, sheetPath: made.sheetPath, anchor: made.anchor)
        try await world.filesStructuresAndViews(browser, sheetPath: made.sheetPath, anchor: made.anchor)
        try await world.viewsChecksAndUploads(browser, sheetPath: made.sheetPath, anchor: made.anchor)
        try await world.copyMessagesErrorsAndDelete(browser, sheetPath: made.sheetPath, folder: made.folder, anchor: made.anchor)
    }
}

/// A `mcpEndpointWorksInsideOneProjectWithTheTokenUsersRights` közös adatai és szakaszai. A forgatókönyv egyetlen
/// függvényként (317 sor, 170 ellenőrzés, 99 await) a fordítótól 10 GB memóriát kért; szakaszonként töredékét.
private struct McpWorld {
    let store: WorksheetStore
    let root: URL
    let anna: User
    let key: String, otherKey: String
    let write: String, read: String, other: String, gone: String, spare: String

    // Belső útvonal ("mappa/lap") vagy az eszközök teljes útvonala ("projekt/mappa/lap").
    func load(_ path: String) throws -> Worksheet { try store.load(try store.sheetPath(full(path, in: key).split(separator: "/").map(String.init)), user: anna) }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(key).appendingPathComponent(path).path) }

    func handshakeAndContract(_ browser: some TestingApplicationTester) async throws {
    // Token nélkül, hibás tokennel, törölt fiók tokenjével: 401; idegen eredetről: 403.
    let anonymous = try await browser.sendRequest(.POST, "/mcp", headers: ["Content-Type": "application/json"], body: ByteBuffer(string: "{}"))
    verify(anonymous.status == .unauthorized && anonymous.headers.first(name: "WWW-Authenticate")?.hasPrefix("Bearer") == true)
    verify(try await rpc(browser, project: key, token: "tn_hibas", "ping").status == .unauthorized)
    verify(try await rpc(browser, project: key, token: gone, "ping").status == .unauthorized)
    verify(try await rpc(browser, project: key, token: write, "ping", headers: ["Origin": "https://evil.example"]).status == .forbidden)
    // A régi projektenkénti cím (`/<projekt>/?mcp`) és a címben adott token megszűnt.
    verify(try await rpc(browser, token: write, "ping", path: "/\(key)/?mcp").status == .notFound)
    verify(try await rpc(browser, token: nil, "ping", path: "/mcp?mcp=" + write).status == .unauthorized)
    verify(try await browser.sendRequest(.POST, "/\(key)/", headers: ["Authorization": "Bearer " + write], body: ByteBuffer(string: "{}")).status == .notFound)
    verify(try await browser.sendRequest(.GET, "/\(key)/?mcp=" + write).headers.first(name: .location)?.contains("account/mcp") != true)
    // Böngészőből a `/mcp` rövid tájékoztató: hol és hogyan kell tokent készíteni (token, projekt nincs rajta).
    let infoPage = try await browser.sendRequest(.GET, "/mcp")
    verify(infoPage.status == .ok && infoPage.body.string.contains("/account/mcp") && !infoPage.body.string.contains("Biológia"))

    // Kézfogás: a kért (ismert) verzió jön vissza, ismeretlennél a legújabb; értesítésre 202.
    let hello = try await rpc(browser, project: key, token: write, "initialize", ["protocolVersion": "2025-06-18", "capabilities": [String: Any](), "clientInfo": ["name": "teszt", "version": "1"]])
    let info = try #require(hello.json["result"] as? [String: Any])
    verify(info["protocolVersion"] as? String == "2025-06-18")
    verify((info["serverInfo"] as? [String: Any])?["name"] as? String == "thinknodes")
    verify((info["instructions"] as? String)?.contains("\"Anna\"") == true && (info["instructions"] as? String)?.contains("browse with path \"\"") == true)
    // A témák név szerint, a palettáikkal, az utasításban (a témafájlokból).
    verify((info["instructions"] as? String)?.contains("\"WhiteBoard\"") == true && (info["instructions"] as? String)?.contains("\"Napnyugta\"") == true)
    let newer = try await rpc(browser, project: key, token: write, "initialize", ["protocolVersion": "2099-01-01"])
    verify((newer.json["result"] as? [String: Any])?["protocolVersion"] as? String == McpServer.protocolVersions[0])
    verify(try await rpc(browser, project: key, token: write, "notifications/initialized", id: nil).status == .accepted)
    verify(((try await rpc(browser, project: key, token: write, "resources/list").json["error"] as? [String: Any])?["code"] as? Int) == -32601)
    let broken = try await browser.sendRequest(.POST, "/mcp", headers: ["Authorization": "Bearer " + write, "Content-Type": "application/json"], body: ByteBuffer(string: "{nem json"))
    verify(broken.body.string.contains("-32700"))

    // A külső szerződés: az eszközök neve és kötelező mezői. Bővíteni szabad; átnevezni, törölni, kötelezővé tenni nem.
    let listed = try #require((try await rpc(browser, project: key, token: write, "tools/list").json["result"] as? [String: Any])?["tools"] as? [[String: Any]])
    let contract = listed.map { item -> String in
        let schema = item["inputSchema"] as? [String: Any] ?? [:]
        return (item["name"] as? String ?? "") + "(" + (schema["required"] as? [String] ?? []).joined(separator: ",") + ")"
    }
    verify(contract == ["browse(path)", "read_sheet(path)", "view_sheet(path)", "check_sheet(path)", "create_folder(parent,name)", "create_sheet(folder,title)",
                         "add_to_sheet(path)", "edit_sheet(path)", "arrange_sheet(path,layout)", "bundle_lines(path)", "find_lines(path,boxes)", "find_objects(path,kind)", "find_path(path,from,to)", "selections(path)", "list_present_users(path)", "invite_to_sheet(path,user)", "request_selection(path,user)", "connect_boxes(path,from,to)", "move_sheet(path,folder)",
                         "add_file(path,filename)", "upload_zip(path,kind)", "place_file(path,filename)", "write_web(folder,name)",
                         "place_web(path,web)", "render_web(path,box)", "read_web(path)", "set_public(folder,name,public)",
                         "write_table(path)", "table_sheets(path,box,action)", "read_table(path,box)", "add_chart(path,table)", "add_structure(path,file)", "manage_file(folder,name,action)", "move_folder(path,folder)", "export_sheet(path)", "import_sheet(folder)", "guide(topic)",
                         "rename_sheet(path,name)", "delete_sheet(path)",
                         "rename_folder(path,name)", "delete_folder(path)", "read_messages(project,kind)", "post_message(project,kind,text)", "tasks()"])
    // Minden token ugyanazt a teljes eszközkészletet látja (csak olvasó token már nincs).
    let unknown = try await rpc(browser, project: key, token: read, "tools/call", ["name": "nincs_ilyen", "arguments": [String: Any]()])
    verify((unknown.json["error"] as? [String: Any])?["code"] as? Int == -32602)
    }

    func createAndBrowse(_ browser: some TestingApplicationTester) async throws -> (folder: String, sheetPath: String, saved: Worksheet, anchor: String) {
    // Mappa és lap; az útvonalak a projekttel kezdődnek (a válaszokban is).
    let folder = try #require(try await tool(browser, project: key, token: write, "create_folder", ["parent": "", "name": "Növények"])["path"] as? String)
    verify(folder == key + "/novenyek")
    let created = try await tool(browser, project: key, token: write, "create_sheet", [
        "folder": folder, "title": "Fotoszintézis", "description": "AI által készített lap.", "layout": "right", "theme": "ThinkDefault", "palette": "mely tonusok",
        "nodes": [["id": "a", "text": "**Fotoszintézis**"], ["id": "b", "text": "Fényszakasz", "parent": "a"],
                  ["id": "c", "text": "Calvin-ciklus", "parent": "a", "color": "green"]],
        "links": [["from": "b", "to": "c", "label": "ATP, NADPH"]]
    ])
    let sheetPath = try #require(created["path"] as? String)
    verify(sheetPath == key + "/novenyek/fotoszintezis")
    verify(created["boxes"] as? Int == 3 && created["lines"] as? Int == 3)
    verify((created["url"] as? String)?.contains("/\(key)/novenyek/") == true)
    let saved = try load(sheetPath)
    verify(saved.title == "Fotoszintézis" && saved.creator == "Anna" && saved.nodes.count == 3 && saved.text == "AI által készített lap.")
    verify(saved.appearance == Appearance(theme: 1, palette: 10))

    // Olvasás (a csak olvasó tokennel is), tallózás a gyökérből.
    let outline = try await tool(browser, project: key, token: read, "read_sheet", ["path": sheetPath])
    let boxes = try #require(outline["nodes"] as? [[String: Any]])
    verify(boxes.count == 3 && (outline["links"] as? [[String: Any]])?.count == 3 && outline["path"] as? String == sheetPath)
    // (Az új mappának saját első lapja is van, a mappa nevével.)
    verify((try await tool(browser, project: key, token: read, "browse", ["path": folder]))["sheets"] as? [String] == [sheetPath, key + "/novenyek/novenyek"])
    let top = try await tool(browser, project: key, token: write, "browse", ["path": ""])
    verify(top["folders"] as? [String] == [folder])
    // A projekt magától létrejött első lapja üres: a tallózás jelzi, hogy ezt lehet kitölteni.
    verify(top["empty_sheets"] as? [String] == [key + "/" + key])
    // A "" a projektek listája: amit Anna megnyithat (mindkét projektje).
    let listedProjects = try await tool(browser, project: "", token: write, "browse", ["path": ""])
    verify((listedProjects["projects"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.sorted() == [key, otherKey].sorted())
    verify((try await tool(browser, project: key, token: read, "browse", ["path": folder]))["empty_sheets"] as? [String] == [key + "/novenyek/novenyek"])
    let filled = try await tool(browser, project: key, token: write, "add_to_sheet", ["path": key, "nodes": [["id": "a", "text": "Első doboz"]]])
    verify(filled["boxes"] as? Int == 1)
    verify((try await tool(browser, project: key, token: write, "browse", ["path": ""]))["empty_sheets"] as? [String] == [])
    // Üres lapon az új rajz közepe az origó (kerekítésnyi eltéréssel).
    let first = try #require(try load("").nodes.first)
    verify(abs(first.position.x) <= 1 && abs(first.position.y) <= 1)
        let anchor = try #require(boxes.first?["id"] as? String)
        return (folder, sheetPath, saved, anchor)
    }

    func addEditAndConflicts(_ browser: some TestingApplicationTester, sheetPath: String, anchor: String, saved: Worksheet) async throws {
    // Hozzáadás: új doboz egy meglévőhöz kötve; a meglévők nem változnak.
    let added = try await tool(browser, project: key, token: write, "add_to_sheet", ["path": sheetPath, "nodes": [["id": "uj", "text": "Új fogalom", "parent": anchor]]])
    verify(added["boxes"] as? Int == 1 && added["lines"] as? Int == 1)
    var current = try load(sheetPath)
    verify(current.nodes.count == 4 && current.edges.count == 4 && Array(current.nodes.prefix(3)) == saved.nodes)

    // Szerkesztés: szöveg csere, doboz törlése a vonalaival.
    let newID = try #require((added["ids"] as? [String: String])?["uj"])
    let edited = try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, "text": "Átírt szöveg"]], "delete_boxes": [newID]])
    verify(edited["updated"] as? Int == 1 && edited["deleted_boxes"] as? Int == 1 && edited["deleted_lines"] as? Int == 1)
    current = try load(sheetPath)
    verify(current.nodes.count == 3 && current.nodes.first { $0.id == anchor }?.text == "Átírt szöveg")
    verify(((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "delete_boxes": ["nincs"]]))["error"] as? String)?.contains("no box") == true)
    // Amit az AI olvasása óta más módosított, azt nem írhatja felül látatlanban: hiba, a többi doboz írható; újraolvasás után megy.
    _ = try await tool(browser, project: key, token: write, "read_sheet", ["path": sheetPath])
    verify((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, "text": "AI kétszer"]]]))["error"] == nil)
    var touchedByOther = try load(sheetPath)
    let othersIndex = try #require(touchedByOther.nodes.firstIndex { $0.id == anchor })
    touchedByOther.nodes[othersIndex].text = "Ember írta át"
    _ = try store.update(try store.sheetPath(sheetPath.split(separator: "/").map(String.init)), worksheet: touchedByOther, user: anna)
    let overwrite = try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, "text": "AI felülírná"]]])
    verify((overwrite["error"] as? String)?.contains("Someone else changed") == true && (overwrite["error"] as? String)?.contains(anchor) == true)
    verify(try load(sheetPath).nodes.first { $0.id == anchor }?.text == "Ember írta át")
    let untouched = try #require(try load(sheetPath).nodes.first { $0.id != anchor && !$0.isJunction }?.id)
    verify((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": untouched, "comment": "másik doboz"]]]))["error"] == nil)
    _ = try await tool(browser, project: key, token: write, "read_sheet", ["path": sheetPath])
    verify((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, "text": "Átírt szöveg"]]]))["error"] == nil)
    }

    func styleReadAndArrange(_ browser: some TestingApplicationTester, sheetPath: String, anchor: String) async throws {
    // Megjelenés: betű, igazítás, animáció, hely; új és átállított vonal; a lap leírása és háttere.
        var current = try load(sheetPath)
    let second = try #require(current.nodes.first { $0.id != anchor && !$0.isJunction }?.id)
    let styled = try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath,
        "update": [["id": anchor, "font_size": 28, "bold": true, "align": "left", "animation": "hop", "x": 500, "y": -40, "text_color": "#aa0000",
                    "shape": "hexagon", "tags": ["vazlat"]], ["id": second, "sheet": key + "/" + key, "text_color": "auto", "frame_width": 4]],
        "update_links": [["from": anchor, "to": second, "style": "dashed", "thickness": 2, "label": "gyenge", "label_position": "flat", "arrow": "both", "animated": true]],
        "sheet": ["description": "Átírt leírás", "background": "#101820", "theme": "liquid glass", "palette": "Aurora"]])
    verify(styled["updated"] as? Int == 4)
    current = try load(sheetPath)
    let box = try #require(current.nodes.first { $0.id == anchor })
    verify(box.fontSize == 28 && box.bold == true && box.alignment == .left && box.animation == .hop && box.position == Point(x: 500, y: -40))
    verify(box.textColor == "#aa0000" && box.shape == .hexagon && box.tags == ["vazlat"])
    // Linkes doboz: a rendszerben „előnézet” típus, de az AI-tól a szövege marad látható.
    let linked = try #require(current.nodes.first { $0.id == second })
    verify(linked.link?.kind == .sheet && linked.type == "preview" && linked.staticPreview == true)
    verify(linked.textColor == "@1" && linked.frameWidth == 4 && linked.hasFrame)
    // Fájldoboz nélkül nincs fájlnév, kép vagy előnézet nélkül nincs állítható keret.
    for (field, value) in [("show_name", true as Any), ("no_wrap", true), ("frame", true), ("frame_width", 4)] {
        let refused = try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, field: value]]])
        verify((refused["error"] as? String)?.contains("`" + field + "`") == true)
    }
    let line = try #require(current.edges.first { $0.source == anchor && $0.target.node == second })
    verify(line.appearance == .dashed && line.size == 2 && line.label == "gyenge" && line.startArrow == true && line.animated == true)
    verify(line.labelFlat == true && line.labelInLine == nil)
    verify(LineStyle.describe(line)["label_position"] as? String == "flat")
    verify(current.text == "Átírt leírás" && current.background == "#101820" && current.appearance == Appearance(theme: 4, palette: 2))
    verify(((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "sheet": ["theme": "Neon"]]))["error"] as? String)?.contains("Blueprint") == true)
    verify(((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "sheet": ["palette": "Kő"]]))["error"] as? String)?.contains("Aurora") == true)
    // A háttér a téma vászonszíne név szerint; palettaszín neve nem jó, más témára váltva az alap jön vissza.
    let sky = try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "sheet": ["theme": "ThinkDefault", "palette": "Pasztell", "background": "huvos kek"]])
    verify(sky["error"] == nil)
    verify(try load(sheetPath).background == "@2")
    verify((try await tool(browser, project: key, token: read, "read_sheet", ["path": sheetPath, "detail": true]))["background"] as? String == "Hűvös kék")
    verify(((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "sheet": ["background": "red"]]))["error"] as? String)?.contains("Zsálya") == true)
    _ = try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "sheet": ["theme": "Liquid Glass", "palette": "Aurora"]])
    verify(try load(sheetPath).background == nil)
    let third = try #require(current.nodes.first { $0.id != anchor && $0.id != second && !$0.isJunction }?.id)
    verify(((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "add_links": [["from": third, "to": anchor, "style": "thick", "line": "curve"]]]))["updated"] as? Int) == 1)
    verify(try load(sheetPath).edges.contains { $0.source == third && $0.target.node == anchor && $0.appearance == .plain && $0.size == 3 && $0.type == .sCurve })
    verify(((try await tool(browser, project: key, token: write, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, "font_size": 3]]]))["error"] as? String)?.contains("font_size") == true)
    // Részletes olvasás: hely, méret, megjelenés; a vonal stílusa.
    let detailed = try await tool(browser, project: key, token: read, "read_sheet", ["path": sheetPath, "detail": true])
    let seen = try #require((detailed["nodes"] as? [[String: Any]])?.first { $0["id"] as? String == anchor })
    verify(detailed["theme"] as? String == "Liquid Glass" && detailed["palette"] as? String == "Aurora")
    verify(seen["font_size"] as? Double == 28 && seen["animation"] as? String == "hop" && seen["x"] as? Double == 500 && seen["shape"] as? String == "hexagon")
    verify((detailed["links"] as? [[String: Any]])?.contains { $0["style"] as? String == "dashed" && $0["arrow"] as? String == "both" } == true)
    // Az első módosítás előtt mentett állapot készült a lapról.
    verify(try store.versions(try store.sheetPath(sheetPath.split(separator: "/").map(String.init)), user: anna, unlocks: []).versions.count == 1)

    // Újrarendezés: a dobozok elmozdulnak, nem fedik egymást; ismeretlen elrendezés hiba.
    for layout in ["grid", "playful", "radial", "down"] {
        verify(((try await tool(browser, project: key, token: write, "arrange_sheet", ["path": sheetPath, "layout": layout]))["layout"] as? String) == layout)
        let arranged = try load(sheetPath).nodes
        for (i, a) in arranged.enumerated() { for b in arranged[(i + 1)...] { verify(!overlaps(a, b)) } }
    }
    verify((try await tool(browser, project: key, token: write, "arrange_sheet", ["path": sheetPath, "layout": "spiral"]))["error"] != nil)
    }

    func filesStructuresAndViews(_ browser: some TestingApplicationTester, sheetPath: String, anchor: String) async throws {
    // Fájl: szövegfájl a tartalmával; kép egyszer használható feltöltési címmel.
    let note = try await tool(browser, project: key, token: spare, "add_file", ["path": sheetPath, "filename": "jegyzet.md", "content": "# Jegyzet\n\nSzöveg.", "comment": "Rövid megjegyzés"])
    verify(note["box"] is String && exists("novenyek/jegyzet.md"))
    verify(try load(sheetPath).nodes.contains { $0.id == note["box"] as? String && $0.file != nil })
    // A doboz alatti megjegyzés: sima szöveg, legfeljebb két sor; a formázott vagy hosszú szöveg hiba.
    let noteBox = try #require(note["box"] as? String)
    verify(try load(sheetPath).nodes.first { $0.id == noteBox }?.text == "Rövid megjegyzés")
    for bad in ["**Félkövér** megjegyzés", "egy\nkettő\nhárom", String(repeating: "x", count: 201), "- lista"] {
        verify(((try await tool(browser, project: key, token: spare, "edit_sheet", ["path": sheetPath, "update": [["id": noteBox, "text": bad]]]))["error"] as? String)?.contains("comment under the box") == true)
    }
    verify((try await tool(browser, project: key, token: spare, "edit_sheet", ["path": sheetPath, "update": [["id": noteBox, "text": "Két sor\nsima szöveg"]]]))["updated"] as? Int == 1)
    verify((try await tool(browser, project: key, token: spare, "add_file", ["path": sheetPath, "filename": "masik.md", "content": "x", "comment": "# Cím"]))["error"] != nil)
    verify(((try await tool(browser, project: key, token: read, "read_sheet", ["path": sheetPath]))["nodes"] as? [[String: Any]])?.first { $0["id"] as? String == noteBox }?["text_is"] as? String == "comment")
    // Struktúra-konténer: .json fájl mellé adat- és séma-nézet; a read_sheet jelöli a konténert; a fájl tartalma
    // cserélhető (`replace`), a doboz változatszáma nő; az útmutató ismeri a témát.
    let dataFile = try await tool(browser, project: key, token: spare, "add_file", ["path": sheetPath, "filename": "adat.json", "content": "{\"a\": 1}"])
    let dataBox = try #require(dataFile["box"] as? String)
    let madeStructure = try await tool(browser, project: key, token: spare, "add_structure", ["path": sheetPath, "file": dataBox])
    let holder = try #require(madeStructure["container"] as? String)
    let schemaView = try await tool(browser, project: key, token: spare, "add_structure", ["path": sheetPath, "file": dataBox, "view": "schema"])
    verify(schemaView["container"] is String && schemaView["container"] as? String != holder)
    verify((try await tool(browser, project: key, token: spare, "add_structure", ["path": sheetPath, "file": dataBox]))["container"] as? String == holder)
    verify((try await tool(browser, project: key, token: spare, "add_structure", ["path": sheetPath, "file": noteBox]))["error"] != nil)
    verify((try await tool(browser, project: key, token: spare, "add_structure", ["path": sheetPath, "file": holder]))["error"] != nil)
    let structured = try load(sheetPath)
    let holderNode = try #require(structured.nodes.first { $0.id == holder })
    verify(holderNode.structure != nil && holderNode.structure?.kind == nil && holderNode.boxName == "adat.json")
    verify(structured.nodes.first { $0.id == schemaView["container"] as? String }?.structure?.kind == "schema")
    verify(structured.edges.contains { $0.source == dataBox && $0.target.node == holder })
    let structureRead = try await tool(browser, project: key, token: read, "read_sheet", ["path": sheetPath])
    let structureNodes = try #require(structureRead["nodes"] as? [[String: Any]])
    let structureInfo = try #require(structureNodes.first { $0["id"] as? String == holder }?["structure"] as? [String: Any])
    verify(structureInfo["view"] as? String == "data" && structureInfo["file"] as? String == "adat.json")
    verify(structureInfo["file_box"] as? String == dataBox && structureInfo["generated"] as? Bool == false)
    verify((try await tool(browser, project: key, token: spare, "add_file", ["path": sheetPath, "filename": "adat.json", "content": "{}"]))["error"] != nil)
    let replaced = try await tool(browser, project: key, token: spare, "add_file", ["path": sheetPath, "filename": "adat.json", "content": "{\"a\": 2}", "replace": true])
    verify(replaced["replaced"] as? Bool == true && replaced["boxes_refreshed"] as? Int == 1)
    verify(try load(sheetPath).nodes.first { $0.id == dataBox }?.file?.rev == 1)
    verify((try await tool(browser, project: key, token: spare, "add_file", ["path": sheetPath, "filename": "nincs.json", "content": "{}", "replace": true]))["error"] != nil)
    verify(((try await tool(browser, project: key, token: read, "guide", ["topic": "structures"]))["guide"] as? String)?.contains("add_structure") == true)
    }

    func viewsChecksAndUploads(_ browser: some TestingApplicationTester, sheetPath: String, anchor: String) async throws {
    // A lap képe: PNG az eszköz válaszában (ha a gépen van rsvg-convert; különben magyarázó megjegyzés).
    let viewed = try await rpc(browser, project: key, token: read, "tools/call", ["name": "view_sheet", "arguments": ["path": sheetPath, "width": 600]])
    let parts = try #require((viewed.json["result"] as? [String: Any])?["content"] as? [[String: Any]])
    verify((viewed.json["result"] as? [String: Any])?["isError"] as? Bool == false && parts.first?["type"] as? String == "text")
    if SocialImage.available {
        let picture = try #require(parts.first { $0["type"] as? String == "image" })
        let bytes = try #require((picture["data"] as? String).flatMap { Data(base64Encoded: $0) })
        verify(picture["mimeType"] as? String == "image/png" && bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) && bytes.count > 1_000)
        verify((parts.first?["text"] as? String)?.contains("_png") == false)
    } else {
        verify((parts.first?["text"] as? String)?.contains("cannot render") == true)
    }
    // Közelítés megadott dobozokra; ismeretlen azonosító hiba.
    verify((try await tool(browser, project: key, token: read, "view_sheet", ["path": sheetPath, "boxes": [anchor]]))["zoomed_to"] as? [String] == [anchor])
    verify((try await tool(browser, project: key, token: read, "view_sheet", ["path": sheetPath, "boxes": ["nincs"]]))["error"] != nil)
    // Ellenőrzés kép nélkül; változatlan lapnál nincs új kép; a változott dobozok kiemelése.
    let checkedSheet = try await tool(browser, project: key, token: spare, "check_sheet", ["path": sheetPath])
    verify(checkedSheet["issues"] is [[String: Any]] && checkedSheet["crossings"] is Int && checkedSheet["path"] as? String == sheetPath)
    let revisionNow = try #require((try await tool(browser, project: key, token: spare, "read_sheet", ["path": sheetPath]))["revision"] as? Int)
    verify((try await tool(browser, project: key, token: spare, "view_sheet", ["path": sheetPath, "if_revision": revisionNow]))["unchanged"] as? Bool == true)
    _ = try await tool(browser, project: key, token: spare, "view_sheet", ["path": sheetPath])
    _ = try await tool(browser, project: key, token: spare, "edit_sheet", ["path": sheetPath, "update": [["id": anchor, "x": 520]]])
    verify((try await tool(browser, project: key, token: spare, "view_sheet", ["path": sheetPath, "highlight": "changed"]))["highlighted"] as? [String] == [anchor])
    let ticket = try await tool(browser, project: key, token: write, "add_file", ["path": sheetPath, "filename": "pont.png"])
    let address = try #require((ticket["upload_url"] as? String).flatMap { URL(string: $0)?.path })
    let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="))
    verify(try await browser.sendRequest(.POST, address, body: ByteBuffer(data: Data())).status == .badRequest)
    let uploaded = try await browser.sendRequest(.POST, address, body: ByteBuffer(data: png))
    verify(uploaded.status == .ok && uploaded.body.string.contains("\"type\":\"image\"") && exists("novenyek/pont.png"))
    verify(try await browser.sendRequest(.POST, address, body: ByteBuffer(data: png)).status == .notFound)
    verify(try load(sheetPath).nodes.filter { $0.file != nil }.count == 3)
    verify((try await tool(browser, project: key, token: other, "add_file", ["path": sheetPath, "filename": "idegen.png"]))["error"] != nil)
    }

    func copyMessagesErrorsAndDelete(_ browser: some TestingApplicationTester, sheetPath: String, folder: String, anchor: String) async throws {
    // Másolás a projekt gyökerébe (az eredeti marad).
    let copied = try await tool(browser, project: key, token: write, "move_sheet", ["path": sheetPath, "folder": "", "copy": true])
    verify(copied["path"] as? String == key + "/fotoszintezis" && exists("fotoszintezis.thnode") && exists("novenyek/fotoszintezis.thnode"))

    // Csevegés és Log: írás, olvasás (a csak olvasó token nem írhat).
    verify((try await tool(browser, project: key, token: write, "post_message", ["kind": "chat", "text": "Elkészült a lap."]))["posted"] as? String == "chat")
    let chat = try #require((try await tool(browser, project: key, token: read, "read_messages", ["kind": "chat"]))["chat"] as? [[String: Any]])
    verify(chat.last?["text"] as? String == "Elkészült a lap." && chat.last?["author"] as? String == "Anna")
    let entry = try await tool(browser, project: key, token: write, "post_message", ["kind": "log", "title": "AI-összefoglaló", "text": "Új lap készült.", "type": "note"])
    let entryID = try #require(entry["id"] as? String)
    verify((try await tool(browser, project: key, token: write, "post_message", ["kind": "log", "id": entryID, "text": "Kiegészítés."]))["posted"] as? String == "log")
    let log = try #require((try await tool(browser, project: key, token: read, "read_messages", ["kind": "log"]))["log"] as? [[String: Any]])
    verify(log.last?["title"] as? String == "AI-összefoglaló")
    let full = try await tool(browser, project: key, token: read, "read_messages", ["kind": "log", "id": entryID])
    verify(full["text"] as? String == "Új lap készült." && (full["comments"] as? [[String: Any]])?.first?["text"] as? String == "Kiegészítés.")
    verify((try await tool(browser, project: key, token: write, "post_message", ["kind": "log", "text": "Cím nélkül"]))["error"] != nil)

    // Hibák: az AI-nak szóló szöveg, és semmi nem jön létre.
    verify(((try await tool(browser, project: key, token: write, "create_sheet", ["folder": folder, "title": "Rossz", "nodes": [["id": "a", "text": "x", "parent": "nincs"]]]))["error"] as? String)?.contains("unknown node") == true)
    verify((try await tool(browser, project: key, token: write, "create_sheet", ["folder": "nincs-ilyen", "title": "Rossz", "nodes": [["id": "a", "text": "x"]]]))["error"] != nil)
    verify(!exists("nincs-ilyen"))
    verify((try await tool(browser, project: key, token: write, "read_sheet", ["path": folder + "/nincs"]))["error"] != nil)
    verify(!exists("novenyek/nincs.thnode"))
    // A projektből nem lehet kilépni.
    verify((try await tool(browser, project: key, token: write, "browse", ["path": "../" + otherKey]))["error"] != nil)
    verify((try await tool(browser, project: key, token: write, "create_folder", ["parent": "..", "name": "kint"]))["error"] != nil)
    // Más projekt útvonala egy hívás mellékmezőjében (itt a `from`) nem lehet.
    let foreign = try await rpc(browser, token: write, "tools/call", ["name": "place_file", "arguments": ["path": sheetPath, "filename": "jegyzet.md", "from": otherKey]])
    verify((((foreign.json["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String)?.contains("same project") == true)

    // Más felhasználó a saját jogaival: Anna projektjébe nem írhat.
    verify((try await tool(browser, project: key, token: other, "create_sheet", ["folder": folder, "title": "Idegen", "nodes": [["id": "a", "text": "x"]]]))["error"] != nil)
    verify((try await tool(browser, project: key, token: other, "edit_sheet", ["path": sheetPath, "delete_boxes": [anchor]]))["error"] != nil)
    verify((try await tool(browser, project: key, token: other, "delete_sheet", ["path": sheetPath]))["error"] != nil)
    verify(try load(sheetPath).nodes.filter { $0.file == nil }.count == 5)

    // Átnevezés és törlés: a lap és a mappa a lomtárba megy; a projekt nem törölhető és nem nevezhető át.
    let renamed = try #require(try await tool(browser, project: key, token: write, "rename_sheet", ["path": sheetPath, "name": "Fény és cukor"])["path"] as? String)
    verify(renamed == key + "/novenyek/feny_es_cukor")
    verify(exists("novenyek/feny_es_cukor.thnode") && !exists("novenyek/fotoszintezis.thnode"))
    verify((try await tool(browser, project: key, token: write, "delete_sheet", ["path": folder]))["error"] != nil)
    verify((try await tool(browser, project: key, token: write, "delete_sheet", ["path": renamed]))["deleted"] as? String == renamed)
    verify(!exists("novenyek/feny_es_cukor.thnode"))
    let moved = try #require(try await tool(browser, project: key, token: write, "rename_folder", ["path": folder, "name": "Algák"])["path"] as? String)
    verify(moved == key + "/algak" && exists("algak") && !exists("novenyek"))
    verify((try await tool(browser, project: key, token: write, "delete_folder", ["path": moved]))["deleted"] as? String == moved)
    verify(!exists("algak"))
    verify((try await tool(browser, project: key, token: write, "delete_folder", ["path": ""]))["error"] != nil)
    verify((try await tool(browser, project: key, token: write, "rename_folder", ["path": "", "name": "Más"]))["error"] != nil)
    verify(FileManager.default.fileExists(atPath: root.appendingPathComponent(key).path) && FileManager.default.fileExists(atPath: root.appendingPathComponent(otherKey).path))
    // A törölt lap és mappa a projekt lomtárában van.
    verify(try store.trashContents(key, user: anna, unlocks: []).count == 2)
    }
}

@Test func mcpAccountPageCreatesAndRevokesTokens() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let key = try store.createNamed(.project, in: [], name: "Próba", user: try #require(try store.user(named: "admin"))).parts[0]

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        #expect(try await browser.sendRequest(.GET, "/account/mcp").status == .seeOther)
        let loginPage = try await get(browser, "/login")
        let sessionCookie = try cookie(loginPage)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": sessionCookie]) { request in
            try request.content.encode(Credentials(name: "admin", password: "titkos-jelszo", csrf: try attribute("name=\"csrf\" value=\"", in: loginPage.body.string)), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        // Alapból bekapcsolva; projektválasztó nincs (a token minden projektre szól).
        let page = try await browser.sendRequest(.GET, "/account/mcp", headers: ["Cookie": session])
        #expect(page.status == .ok && page.body.string.contains("bekapcsolva") && page.body.string.contains("Még nincs tokened."))
        #expect(!page.body.string.contains("<option") && !page.body.string.contains(key) && page.body.string.contains("/mcp</code>"))
        let csrf = try attribute("name=\"csrf\" value=\"", in: page.body.string)

        struct Switch: Content { var enabled: String?; var csrf: String }
        let off = try await browser.sendRequest(.POST, "/admin/mcp", headers: ["Cookie": session]) { try $0.content.encode(Switch(enabled: nil, csrf: csrf), as: .urlEncodedForm) }
        let offPage = try await browser.sendRequest(.GET, "/account/mcp", headers: ["Cookie": session]).body.string
        #expect(off.status == .seeOther && offPage.contains("kikapcsolva"))
        let on = try await browser.sendRequest(.POST, "/admin/mcp", headers: ["Cookie": session]) { try $0.content.encode(Switch(enabled: "on", csrf: csrf), as: .urlEncodedForm) }
        #expect(on.status == .seeOther && on.headers.first(name: .location) == "/admin?mcp=on#mcp-endpoint")
        // A kapcsoló az Admin oldalon van; a tokenoldalon nincs kapcsoló és nincs „Csak olvasás” négyzet.
        let adminPage = try await browser.sendRequest(.GET, "/admin?mcp=on", headers: ["Cookie": session]).body.string
        #expect(adminPage.contains("id=\"mcp-endpoint\"") && adminPage.contains("name=\"enabled\" checked") && adminPage.contains("Az MCP-végpont bekapcsolva."))
        let tokenPage = try await browser.sendRequest(.GET, "/account/mcp", headers: ["Cookie": session]).body.string
        #expect(!tokenPage.contains("name=\"enabled\"") && !tokenPage.contains("name=\"readOnly\"") && tokenPage.contains("/admin#mcp-endpoint"))

        struct New: Content { var label: String; var csrf: String }
        let made = try await browser.sendRequest(.POST, "/account/mcp/create", headers: ["Cookie": session]) { try $0.content.encode(New(label: "Teszt", csrf: csrf), as: .urlEncodedForm) }
        #expect(made.status == .ok)
        let shown = try #require(made.body.string.range(of: "<code class=\"copy-block-text\">tn_"))
        let secret = "tn_" + made.body.string[shown.upperBound...].prefix { $0 != "<" }
        // A címben nincs token; a parancsok a központi végpontot adják, `thinknodes` néven.
        #expect(!made.body.string.contains("?mcp=") && made.body.string.contains("/mcp\\&quot;") == false)
        #expect(made.body.string.contains("claude mcp add --transport http thinknodes ") && made.body.string.contains("codex mcp add thinknodes --url"))
        #expect(made.body.string.contains("--bearer-token-env-var THINKNODES_MCP_TOKEN"))
        #expect(try await rpc(browser, token: secret, "ping").status == .ok)
        // CSRF-token nélkül nem készül token.
        let forged = try await browser.sendRequest(.POST, "/account/mcp/create", headers: ["Cookie": session]) { try $0.content.encode(New(label: "Hamis", csrf: "x"), as: .urlEncodedForm) }
        #expect(forged.status != .ok)

        let listed = try await browser.sendRequest(.GET, "/account/mcp", headers: ["Cookie": session])
        #expect(listed.body.string.contains("<strong>Teszt</strong>") && !listed.body.string.contains(secret))
        struct Revoke: Content { var id: String; var csrf: String }
        let id = try attribute("name=\"id\" value=\"", in: listed.body.string)
        let revoked = try await browser.sendRequest(.POST, "/account/mcp/revoke", headers: ["Cookie": session]) { try $0.content.encode(Revoke(id: id, csrf: csrf), as: .urlEncodedForm) }
        #expect(revoked.status == .seeOther)
        #expect(try await rpc(browser, token: secret, "ping").status == .unauthorized)
    }
}

@Test func outlineStylesAndArrangeKeepTheSheetValid() throws {
    let outline = try Outline(arguments: [
        "layout": "playful",
        "nodes": [["id": "a", "text": "Cím", "font_size": 32, "bold": true, "background": "none", "width": 400],
                  ["id": "b", "text": "Figyelem", "parent": "a", "animation": "blink", "highlight": true, "text_color": "red", "tags": ["Fontos", "#fontos"]],
                  ["id": "c", "text": "Háromszög", "parent": "a", "shape": "triangle", "valign": "bottom"]],
        "links": [["from": "b", "to": "c", "style": "dotted", "thickness": 3, "line": "arc", "color": "#336699", "arrow": "start", "animated": true]]
    ])
    let drawing = try outline.drawing(project: "proba")
    var sheet = Worksheet(appearance: Appearance(), title: "Stílus", nodes: drawing.nodes, edges: drawing.edges)
    try sheet.validate()
    let title = try #require(sheet.nodes.first { $0.id == drawing.ids["a"] })
    #expect(title.fontSize == 32 && title.bold == true && title.backgroundMode == .free && title.width == 400)
    let alert = try #require(sheet.nodes.first { $0.id == drawing.ids["b"] })
    #expect(alert.animation == .blink && alert.elevated == true && alert.tags == ["fontos"])
    let cross = try #require(sheet.edges.last)
    #expect(cross.appearance == .dotted && cross.size == 3 && cross.type == .arc && cross.color == "#336699")
    #expect(cross.startArrow == true && cross.endArrow == false && cross.animated == true)
    // Hibák: ismeretlen érték, konténerben lévő doboz kiemelése.
    #expect(throws: OutlineError.self) { try Outline(arguments: ["nodes": [["id": "a", "text": "x", "animation": "spin"]]]) }
    #expect(throws: OutlineError.self) { try Outline(arguments: ["nodes": [["id": "a", "text": "x"], ["id": "b", "text": "y"]], "links": [["from": "a", "to": "b", "style": "wavy"]]]) }
    #expect(throws: OutlineError.self) {
        try Outline(arguments: ["nodes": [["id": "g", "text": "G"], ["id": "a", "text": "x", "inside": "g", "highlight": true]]]).drawing()
    }
    // Újrarendezés minden módban: a méretek maradnak, nincs fedés, a lap érvényes; körkörös vonalak sem akasztják meg.
    var taken = Set(sheet.edges.map(\.id))
    sheet.edges.append(try Outline.edge(from: drawing.ids["c"]!, to: drawing.ids["a"]!, link: OutlineLink(from: "c", to: "a"), curved: false, taken: &taken, at: "teszt"))
    for layout in OutlineLayout.allCases {
        let before = sheet.nodes
        _ = try sheet.arrange(layout)
        try sheet.validate()
        #expect(sheet.nodes.map(\.width) == before.map(\.width))
        for (i, a) in sheet.nodes.enumerated() { for b in sheet.nodes[(i + 1)...] { #expect(!overlaps(a, b)) } }
    }
    // A játékos elrendezés ugyanarra a vázlatra ugyanazt adja.
    let again = try outline.drawing(project: "proba")
    #expect(again.nodes.map(\.position) != [] && again.nodes.map { $0.width } == drawing.nodes.map { $0.width })
}

// Fájlok egyben (ZIP), megosztott fájl másik lapon, weboldal létrehozása és doboza, vonal a weboldal elemére, publikusság.
@Test func mcpUploadsFilesAndBuildsWebPages() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-web-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let key = try store.createNamed(.project, in: [], name: "Bolt", user: admin).parts[0]
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    // Adminisztrátor tokenje: a szkript így is jóváhagyásra vár.
    var token = try #require(try access.create(user: "admin", label: "író")).secret
    // Tartalék tokenek (a szerver indulása előtt kell létrejönniük): a teszt sok hívása egy tokennel elérné a
    // tokenenkénti kéréskorlátot (60 hívás egy lökésben).
    var spares = try (0..<2).map { try #require(try access.create(user: "admin", label: "tartalék \($0)")).secret }
    try access.setEnabled(true)
    let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="))

    let shop = McpShop(store: store, root: root, admin: admin, key: key, png: png)
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let created = try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Fő", "nodes": [["id": "a", "text": "Jegyzet"]]])
        let sheetPath = try #require(created["path"] as? String)
        let note = try #require((created["ids"] as? [String: String])?["a"])
        try await shop.filesFromZip(browser, token: token, sheetPath: sheetPath)
        try await shop.writeWebPages(browser, token: token)
        let box = try await shop.placeWebBox(browser, token: token, sheetPath: sheetPath, note: note)
        token = spares.removeLast()
        try await shop.linesToWebElements(browser, token: token, sheetPath: sheetPath, note: note, box: box)
        try await shop.webPagesFromZip(browser, token: token, sheetPath: sheetPath)
        token = spares.removeLast()
        try await shop.tablesAndCharts(browser, token: token, sheetPath: sheetPath, note: note)
        try await shop.manageFilesMessagesAndGuide(browser, token: token, sheetPath: sheetPath, box: box)
    }
}

/// A `mcpUploadsFilesAndBuildsWebPages` közös adatai és szakaszai (a forgatókönyv egyetlen async függvényként a
/// fordítótól több GB memóriát kért, lásd McpWorld).
private struct McpShop {
    let store: WorksheetStore
    let root: URL
    let admin: User
    let key: String
    let png: Data

    func load(_ path: String) throws -> Worksheet { try store.load(try store.sheetPath(full(path, in: key).split(separator: "/").map(String.init)), user: admin) }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(key).appendingPathComponent(path).path) }
    func send(_ browser: some TestingApplicationTester, _ ticket: [String: Any], _ body: Data) async throws -> (status: HTTPStatus, json: [String: Any]) {
        let address = try #require((ticket["upload_url"] as? String).flatMap { URL(string: $0)?.path })
        let response = try await browser.sendRequest(.POST, address, body: ByteBuffer(data: body))
        return (response.status, (try? JSONSerialization.jsonObject(with: Data(response.body.string.utf8)) as? [String: Any]) ?? ["text": response.body.string])
    }

    func filesFromZip(_ browser: some TestingApplicationTester, token: String, sheetPath: String) async throws {
    // Fájlok egyben: a ZIP mappái nélkül, a saját nevükön; az azonos nevű második kimarad; dobozként a lapra.
    let pack = McpZip.archive([("kepek/egy.png", png), ("ketto.png", png), ("adat.csv", Data("a;b\n1;2\n".utf8)), ("masik/egy.png", png)])
    let packed = try await send(browser, try await tool(browser, project: key, token: token, "upload_zip", ["path": sheetPath, "kind": "files", "comment": "zip teszt"]), pack)
    verify(packed.status == .ok && Set(packed.json["stored"] as? [String] ?? []) == ["egy.png", "ketto.png", "adat.csv"])
    verify((packed.json["skipped"] as? [[String: Any]])?.first?["file"] as? String == "egy.png")
    verify((packed.json["boxes"] as? [[String: Any]])?.count == 3 && exists("egy.png") && exists("adat.csv"))
    let filed = try load(sheetPath).nodes.filter { $0.file != nil }
    verify(filed.count == 3 && filed.allSatisfy { $0.text == "zip teszt" })
    for (i, a) in filed.enumerated() { for b in filed[(i + 1)...] { verify(!overlaps(a, b)) } }
    verify((try await tool(browser, project: key, token: token, "browse", ["path": ""])["files"] as? [String])?.contains("ketto.png") == true)
    // Csak tárolva (`place: false`), majd külön a lapra; másodszor már ott van.
    let stored = try await send(browser, try await tool(browser, project: key, token: token, "upload_zip", ["path": sheetPath, "kind": "files", "place": false]), McpZip.archive([("harom.png", png)]))
    verify(stored.status == .ok && stored.json["boxes"] == nil)
    verify(try load(sheetPath).nodes.filter { $0.file != nil }.count == 3)
    let third = try await tool(browser, project: key, token: token, "place_file", ["path": sheetPath, "filename": "harom.png", "comment": "Harmadik kép"])
    verify(try load(sheetPath).nodes.first { $0.id == third["box"] as? String }?.text == "Harmadik kép")
    verify((try await tool(browser, project: key, token: token, "place_file", ["path": sheetPath, "filename": "harom.png"]))["note"] != nil)
    verify(((try await tool(browser, project: key, token: token, "place_file", ["path": sheetPath, "filename": "nincs.png"]))["error"] as? String)?.contains("ketto.png") == true)
    // Másik mappa lapján ugyanaz a fájl: hivatkozás, nem másolat.
    _ = try await tool(browser, project: key, token: token, "create_folder", ["parent": "", "name": "Galéria"])
    let gallery = try #require(try await tool(browser, project: key, token: token, "create_sheet", ["folder": "galeria", "title": "Képek", "nodes": [["id": "x", "text": "Képek"]]])["path"] as? String)
    let shared = try await tool(browser, project: key, token: token, "place_file", ["path": gallery, "filename": "ketto.png", "from": ""])
    let reference = try #require(try load(gallery).nodes.first { $0.id == shared["box"] as? String })
    verify(reference.file?.source == "" && reference.type == "image" && !exists("galeria/ketto.png"))
    verify((try await tool(browser, project: key, token: token, "read_sheet", ["path": gallery, "detail": true])["nodes"] as? [[String: Any]])?.contains { $0["file_from"] as? String == key } == true)
    }

    func writeWebPages(_ browser: some TestingApplicationTester, token: String) async throws {
    // Weboldal szövegfájlokból; a szkript adminisztrátor tokenjével is jóváhagyásra vár.
    let page = "<h1 id=\"cim\">Bolt</h1><button id=\"gomb\">Megveszem</button><p data-anchor=\"ar\">990 Ft</p><script>document.title = 'x'</script>"
    let site = try await tool(browser, project: key, token: token, "write_web", ["folder": "", "name": "bolt oldal", "files": [
        ["path": "index.html", "content": page], ["path": "css/main.css", "content": "h1 { color: teal }"]]])
    verify(site["web"] as? String == key + "/bolt_oldal.web" && site["created"] as? Bool == true && site["scripts"] as? String == "pending" && site["scripts_note"] != nil)
    verify(exists("bolt_oldal.web/index.html") && exists("bolt_oldal.web/css/main.css"))
    // Ugyanaz a név: a meglévő oldalba ír (új mappával is), a többi fájl marad.
    let again = try await tool(browser, project: key, token: token, "write_web", ["folder": "", "name": "bolt oldal", "public": true, "files": [
        ["path": "css/extra/b.css", "content": "p {}"], ["path": "pont.png", "base64": png.base64EncodedString()]]])
    verify(again["created"] as? Bool == false && again["public"] as? Bool == true && exists("bolt_oldal.web/css/extra/b.css") && exists("bolt_oldal.web/pont.png") && exists("bolt_oldal.web/index.html"))
    verify((try await tool(browser, project: key, token: token, "write_web", ["folder": "", "name": "ures", "files": [["path": "a.css", "content": "p {}"]]]))["error"] != nil)
    verify((try await tool(browser, project: key, token: token, "write_web", ["folder": "", "name": "bolt oldal", "files": [["path": "../ki.html", "content": "x"]]]))["error"] != nil)
    let seen = try await tool(browser, project: key, token: token, "read_web", ["path": "bolt_oldal.web"])
    verify(seen["public"] as? Bool == true && seen["scripts"] as? String == "pending" && (seen["passive_picture"] as? String)?.contains("browser") == true)
    verify((seen["files"] as? [[String: Any]])?.compactMap { $0["path"] as? String }.contains("css/extra/b.css") == true)
    verify((seen["elements"] as? [String: [String]])?["index.html"] == ["#cim", "#gomb", "[data-anchor=\"ar\"]"])
    verify((try await tool(browser, project: key, token: token, "read_web", ["path": "bolt_oldal.web", "file": "css/main.css"]))["content"] as? String == "h1 { color: teal }")
    verify((try await tool(browser, project: key, token: token, "set_public", ["folder": "", "name": "bolt_oldal.web", "public": false]))["public"] as? Bool == false)
    verify((try await tool(browser, project: key, token: token, "read_web", ["path": "bolt_oldal.web"]))["public"] as? Bool == false)
    verify(((try await tool(browser, project: key, token: token, "set_public", ["folder": "", "name": "ketto.png", "public": true]))["url"] as? String)?.hasSuffix("/ketto.png") == true)
    }

    func placeWebBox(_ browser: some TestingApplicationTester, token: String, sheetPath: String, note: String) async throws -> String {
    // Weboldal-doboz: passzív, kicsinyítve; utána élőre váltva; vonal a gombra.
    let placed = try await tool(browser, project: key, token: token, "place_web", ["path": sheetPath, "web": "bolt_oldal.web", "mode": "passive", "width": 600, "height": 400, "zoom": 50])
    let box = try #require(placed["box"] as? String)
    var web = try #require(try load(sheetPath).nodes.first { $0.id == box })
    verify(web.link?.kind == .web && web.link?.target == "bolt_oldal.web" && web.webView == "plain" && web.webScale == 0.5 && web.width == 600 && placed["picture"] != nil)
    for other in try load(sheetPath).nodes where other.id != box { verify(!overlaps(web, other)) }
    verify((try await tool(browser, project: key, token: token, "place_web", ["path": sheetPath, "web": "nincs.web"]))["error"] != nil)
    _ = try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update": [["id": box, "web_mode": "live", "web_zoom": 100, "web_sharing": "off"]],
        "add_links": [["from": note, "to": box, "to_element": "gomb", "to_at": [0.5, 0.5], "label": "rendelés", "style": "dashed"],
                      ["from": box, "to": note, "from_element": "[data-anchor=\"ar\"]"]]])
    let wired = try load(sheetPath)
    web = try #require(wired.nodes.first { $0.id == box })
    verify(web.webView == "live" && web.webScale == nil && web.webShared == false)
    verify(wired.edges.contains { $0.target.node == box && $0.target.anchor == "#gomb" && $0.target.at == [0.5, 0.5] && $0.appearance == .dashed })
    verify(wired.edges.contains { $0.source == box && $0.sourceAnchor == "[data-anchor=\"ar\"]" })
    let detail = try await tool(browser, project: key, token: token, "read_sheet", ["path": sheetPath, "detail": true])
    verify((detail["links"] as? [[String: Any]])?.contains { $0["to_element"] as? String == "#gomb" } == true)
    verify((detail["nodes"] as? [[String: Any]])?.contains { $0["web"] as? String == key + "/bolt_oldal.web" && $0["web_mode"] as? String == "live" && $0["web_sharing"] as? String == "off" } == true)
        return box
    }

    func linesToWebElements(_ browser: some TestingApplicationTester, token: String, sheetPath: String, note: String, box: String) async throws {
    // Vonalazonosító: ugyanabból a dobozból ugyanazon weboldal két elemére két nyíl mehet; ugyanoda kétszer nem.
    let second = try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "add_links": [["from": note, "to": box, "to_element": "cim", "label": "cím"]]])
    let secondID = try #require((second["added_links"] as? [[String: String]])?.first?["id"])
    verify(((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "add_links": [["from": note, "to": box, "to_element": "cim"]]]))["error"] as? String)?.contains(secondID) == true)
    let listed = try #require((try await tool(browser, project: key, token: token, "read_sheet", ["path": sheetPath]))["links"] as? [[String: Any]])
    let pair = listed.filter { $0["from"] as? String == note && $0["to"] as? String == box }
    verify(pair.count == 2 && Set(pair.compactMap { $0["to_element"] as? String }) == ["#gomb", "#cim"] && pair.allSatisfy { $0["id"] is String })
    let firstID = try #require(pair.first { $0["to_element"] as? String == "#gomb" }?["id"] as? String)
    // A dobozpár már nem egyértelmű: a szerver felsorolja a jelölteket, és semmit nem módosít vagy töröl.
    let unclear = try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update_links": [["from": note, "to": box, "label": "melyik?"]]])
    verify((unclear["error"] as? String)?.contains(firstID) == true && (unclear["error"] as? String)?.contains(secondID) == true)
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "delete_links": [["from": note, "to": box]]]))["error"] != nil)
    verify(try load(sheetPath).edges.filter { $0.source == note && $0.target.node == box }.count == 2)
    // Azonosítóval: átnevezés, majd törlés; a másik nyíl felirata, stílusa és célja végig ugyanaz marad.
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update_links": [["id": secondID, "label": "főcím", "style": "thick"]]]))["updated"] as? Int == 1)
    let renamedLine: Connection? = try load(sheetPath).edges.first { $0.id == secondID }
    verify(renamedLine?.label == "főcím" && renamedLine?.appearance == .plain)
    verify(renamedLine?.size == 3 && renamedLine?.target.anchor == "#cim")
    // Egy vonal vége nem helyezhető át oda, ahová már fut egy másik.
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update_links": [["id": secondID, "to_element": "gomb", "to_at": [0.5, 0.5]]]]))["error"] != nil)
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "delete_links": [["id": secondID]]]))["deleted_lines"] as? Int == 1)
    let kept = try #require(try load(sheetPath).edges.first { $0.id == firstID })
    verify(kept.label == "rendelés" && kept.appearance == .dashed && kept.target.anchor == "#gomb" && kept.target.at == [0.5, 0.5])
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "delete_links": [["id": "nincs"]]]))["error"] != nil)
    // Egyetlen vonalnál a régi, dobozpáros hivatkozás változatlanul működik.
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update_links": [["from": note, "to": box, "thickness": 2]]]))["updated"] as? Int == 1)

    // Elemre kötni csak weboldal-dobozon lehet; a mód is csak azon állítható.
    verify(((try await tool(browser, project: key, token: token, "add_to_sheet", ["path": sheetPath, "nodes": [["id": "z", "text": "Új"]], "links": [["from": "z", "to": note, "to_element": "gomb"]]]))["error"] as? String)?.contains("to_element") == true)
    verify((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update": [["id": note, "web_mode": "passive"]]]))["error"] != nil)
    }

    func webPagesFromZip(_ browser: some TestingApplicationTester, token: String, sheetPath: String) async throws {
    // Egész weboldal ZIP-ben (közös gyökérmappával), dobozzal; majd teljes csere.
    let zipped = try await send(browser, try await tool(browser, project: key, token: token, "upload_zip", ["path": sheetPath, "kind": "web", "name": "masodik", "mode": "passive"]),
                                McpZip.archive([("site/index.html", Data("<p id=\"a\">egy</p>".utf8)), ("site/img/pont.png", png)]))
    verify(zipped.status == .ok && zipped.json["web"] as? String == key + "/masodik.web" && zipped.json["scripts"] as? String == "none" && exists("masodik.web/img/pont.png"))
    verify(try load(sheetPath).nodes.first { $0.id == zipped.json["box"] as? String }?.webView == "plain")
    let replaced = try await send(browser, try await tool(browser, project: key, token: token, "upload_zip", ["path": sheetPath, "kind": "web", "replace": "masodik.web"]),
                                  McpZip.archive([("index.html", Data("<p>ketto</p>".utf8))]))
    verify(replaced.status == .ok && replaced.json["replaced"] as? Bool == true && !exists("masodik.web/img/pont.png"))
    verify((try await tool(browser, project: key, token: token, "read_web", ["path": "masodik.web", "file": "index.html"]))["content"] as? String == "<p>ketto</p>")
    let bad = try await send(browser, try await tool(browser, project: key, token: token, "upload_zip", ["path": sheetPath, "kind": "web", "name": "rossz"]), McpZip.archive([("a.txt", Data("x".utf8))]))
    verify(bad.status == .unprocessableEntity && !exists("rossz.web"))
    verify((try await tool(browser, project: key, token: token, "upload_zip", ["path": sheetPath, "kind": "web"]))["error"] != nil)
    }

    func tablesAndCharts(_ browser: some TestingApplicationTester, token: String, sheetPath: String, note: String) async throws {
    // Táblázat: létrehozás sorokból (fejléc, képlet, magyar számalak), olvasás, cellák átírása, hibás képlet jelzése.
    let table = try await tool(browser, project: key, token: token, "write_table", ["path": sheetPath, "name": "Forgalom", "comment": "Havi forgalom",
        "rows": [["Hónap", "Összeg"], ["jan", 1200], ["feb", "850,5"], ["Összesen", "=SUM(B2:B3)"]]])
    let tableBox = try #require(table["box"] as? String)
    verify(table["errors"] == nil && table["rows_count"] as? Int == 4 && exists("Forgalom.table"))
    verify(try load(sheetPath).nodes.first { $0.id == tableBox }?.type == "table")
    var cells = try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox])
    verify((cells["rows"] as? [[String]])?[3] == ["Összesen", "2050,5"] && (cells["formulas"] as? [String: String])?["B4"] == "=SUM(B2:B3)" && cells["header_rows"] as? Int == 1)
    let rewritten = try await tool(browser, project: key, token: token, "write_table", ["path": sheetPath, "box": tableBox, "cells": ["B2": 2000, "C4": "=NINCS(B2)"]])
    verify(rewritten["written_cells"] as? Int == 2 && (rewritten["errors"] as? [String: String])?["C4"] != nil)
    cells = try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox])
    verify((cells["rows"] as? [[String]])?[3].prefix(2) == ["Összesen", "2850,5"])
    verify(try load(sheetPath).nodes.first { $0.id == tableBox }?.file?.rev == 1)
    // Tartomány és lapozás; CSV-pillanatkép (értékek, képlet nélkül) a válaszban és egyszer használható letöltési címen.
    let part = try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox, "range": "A2:B3"])
    verify(part["rows"] as? [[String]] == [["jan", "2000"], ["feb", "850,5"]] && part["range"] as? String == "A2:B3" && part["next_range"] as? String == "A4:B4")
    verify((try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox, "range": "x"]))["error"] != nil)
    let exported = try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox, "format": "csv", "range": "A1:B4"])
    verify(exported["csv"] as? String == "Hónap,Összeg\r\njan,2000\r\nfeb,850.5\r\nÖsszesen,2850.5")
    let download = try #require((exported["download_url"] as? String).flatMap { URL(string: $0)?.path })
    try await browser.test(.GET, download) { response in
        verify(response.status == .ok && response.headers.contentType?.subType == "csv")
        verify(response.body.string.contains("Összesen,2850.5") && !response.body.string.contains("SUM"))
    }
    try await browser.test(.GET, download) { response in verify(response.status == .notFound) }
    verify((try await tool(browser, project: key, token: token, "write_table", ["path": sheetPath, "box": note, "cells": ["A1": 1]]))["error"] != nil)
    // Grafikon a táblázatból: külön doboz, vonallal bekötve.
    let chart = try await tool(browser, project: key, token: token, "add_chart", ["path": sheetPath, "table": tableBox, "kind": "line", "labels": "A", "values": ["B"]])
    let charted = try load(sheetPath)
    let drawn = try #require(charted.nodes.first { $0.id == chart["box"] as? String })
    verify(drawn.type == "chart" && drawn.chart == ChartSettings(kind: "line", labels: 0, values: [1]))
    verify(charted.edges.contains { $0.source == tableBox && $0.target.node == drawn.id })
    for other in charted.nodes where other.id != drawn.id { verify(!overlaps(drawn, other)) }
    // Még három diagram ugyanabból a táblázatból: a vonalaik nem futnak át más dobozon.
    for kind in ["bar", "pie", "line"] {
        let more = try await tool(browser, project: key, token: token, "add_chart", ["path": sheetPath, "table": tableBox, "kind": kind, "labels": "A", "values": ["B"]])
        verify(((more["issues"] as? [[String: Any]]) ?? []).allSatisfy { $0["problem"] as? String != "line_through_box" && $0["problem"] as? String != "overlap" }, "\(more)")
    }
    verify((try await tool(browser, project: key, token: token, "add_chart", ["path": sheetPath, "table": note]))["error"] != nil)
    // Munkafüzet (docs/munkalapok-plan.md): új munkalap, munkalapközi képlet, átnevezés (a képlet követi), a mutatott
    // munkalap a dobozon, a grafikon saját munkalapja.
    let added = try await tool(browser, project: key, token: token, "table_sheets", ["path": sheetPath, "box": tableBox, "action": "add", "name": "Terv"])
    verify(added["sheets"] as? [String] == ["Munka1", "Terv"] && added["shown"] as? String == "Terv", "\(added)")
    let planned = try await tool(browser, project: key, token: token, "write_table", ["path": sheetPath, "box": tableBox, "cells": ["A1": "=Munka1!B4*2"]])
    verify(planned["sheet"] as? String == "Terv" && planned["errors"] == nil, "\(planned)")
    verify(try await tool(browser, project: key, token: token, "table_sheets", ["path": sheetPath, "box": tableBox, "action": "rename", "sheet": "Munka1", "name": "Bevétel 2024"])["error"] == nil)
    cells = try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox])
    verify((cells["rows"] as? [[String]])?[0].first == "5701" && (cells["formulas"] as? [String: String])?["A1"] == "='Bevétel 2024'!B4*2", "\(cells)")
    verify(try await tool(browser, project: key, token: token, "table_sheets", ["path": sheetPath, "box": tableBox, "action": "rename", "name": "a/b"])["error"] != nil)
    let planChart = try await tool(browser, project: key, token: token, "add_chart", ["path": sheetPath, "table": tableBox, "sheet": "Bevétel 2024"])
    let workbook = try load(sheetPath)
    let tableNode = try #require(workbook.nodes.first { $0.id == tableBox })
    verify(tableNode.file?.sheet != nil && workbook.nodes.first { $0.id == planChart["box"] as? String }?.chart?.sheet != nil)
    verify(try await tool(browser, project: key, token: token, "table_sheets", ["path": sheetPath, "box": tableBox, "action": "show", "sheet": "Bevétel 2024"])["shown"] as? String == "Bevétel 2024")
    verify(try load(sheetPath).nodes.first { $0.id == tableBox }?.file?.sheet == nil)
    // A teljes munkafüzet Excel-fájlként, egyszer használható címen.
    let excel = try await tool(browser, project: key, token: token, "read_table", ["path": sheetPath, "box": tableBox, "format": "xlsx"])
    let excelPath = try #require((excel["download_url"] as? String).flatMap { URL(string: $0)?.path })
    try await browser.test(.GET, excelPath) { response in
        verify(response.status == .ok && response.headers.contentType?.subType == "vnd.openxmlformats-officedocument.spreadsheetml.sheet")
        verify(response.body.readableBytes > 500 && response.body.getString(at: 0, length: 2) == "PK")
    }
    }

    func manageFilesMessagesAndGuide(_ browser: some TestingApplicationTester, token: String, sheetPath: String, box: String) async throws {
    // Fájl és weboldal átnevezése, lomtárba tétele; a weboldal doboza követi az új nevet.
    verify((try await tool(browser, project: key, token: token, "manage_file", ["folder": "", "name": "harom.png", "action": "rename", "new_name": "negyedik"]))["name"] as? String == "negyedik.png")
    verify(exists("negyedik.png") && !exists("harom.png"))
    let binned = try await tool(browser, project: key, token: token, "manage_file", ["folder": "", "name": "egy.png", "action": "trash"])
    verify(binned["trashed"] as? String == "egy.png" && (binned["boxes_left_on_sheets"] as? [[String: Any]])?.isEmpty == false, "\(binned)")
    // A doboza megmarad, de jelölve: read_sheet `file_missing`, check_sheet `missing_file`.
    let orphan = try await tool(browser, project: key, token: token, "read_sheet", ["path": sheetPath])
    verify((orphan["nodes"] as? [[String: Any]])?.filter { $0["file_missing"] as? Bool == true }.count == 1, "\(orphan)")
    let checked = try await tool(browser, project: key, token: token, "check_sheet", ["path": sheetPath])
    verify((checked["issues"] as? [[String: Any]])?.first?["problem"] as? String == "missing_file" && checked["ok"] as? Bool == false)
    verify(!exists("egy.png"))
    let renamed = try await tool(browser, project: key, token: token, "manage_file", ["folder": "", "name": "masodik.web", "action": "rename", "new_name": "harmadik"])
    verify(renamed["web"] as? String == key + "/harmadik.web" && exists("harmadik.web/index.html") && !exists("masodik.web"))
    verify(try load(sheetPath).nodes.contains { $0.link?.target == "harmadik.web" })
    let trashed = try await tool(browser, project: key, token: token, "manage_file", ["folder": "", "name": "harmadik.web", "action": "trash"])
    verify(trashed["trashed"] as? String == key + "/harmadik.web" && trashed["boxes_left_on_sheets"] != nil && !exists("harmadik.web"))
    verify((try await tool(browser, project: key, token: token, "manage_file", ["folder": "", "name": "nincs.png", "action": "trash"]))["error"] != nil)
    // Mappa áthelyezése másik mappába.
    _ = try await tool(browser, project: key, token: token, "create_folder", ["parent": "", "name": "Archív"])
    verify((try await tool(browser, project: key, token: token, "move_folder", ["path": "galeria", "folder": "archiv"]))["path"] as? String == key + "/archiv/galeria")
    verify(exists("archiv/galeria/kepek.thnode") && !exists("galeria"))
    verify((try await tool(browser, project: key, token: token, "move_folder", ["path": "archiv", "folder": "archiv"]))["error"] != nil)

    // Szerveres képkészítés: csak ahol az Admin engedélyezte (itt nem).
    verify(((try await tool(browser, project: key, token: token, "render_web", ["path": sheetPath, "box": box]))["error"] as? String)?.contains("not enabled") == true)

    // Az AI üzenetei jelölve vannak (Chat és Log); az ember üzenete nem.
    _ = try store.postChat(project: key, text: "Ember írta.", user: admin, unlocks: [])
    verify((try await tool(browser, project: key, token: token, "post_message", ["kind": "chat", "text": "AI írta."]))["posted"] as? String == "chat")
    verify(try store.chat(project: key, user: admin, unlocks: []).map(\.ai) == [nil, true])
    let chatted = try #require(try await tool(browser, project: key, token: token, "read_messages", ["kind": "chat"])["chat"] as? [[String: Any]])
    verify(chatted.map { $0["written_by_ai"] as? Bool } == [nil, true])
    let entry = try await tool(browser, project: key, token: token, "post_message", ["kind": "log", "title": "Kész", "text": "Elkészült a bolt oldala."])
    _ = try await tool(browser, project: key, token: token, "post_message", ["kind": "log", "id": try #require(entry["id"] as? String), "text": "Kiegészítés."])
    verify((try await tool(browser, project: key, token: token, "read_messages", ["kind": "log", "id": try #require(entry["id"] as? String)]))["written_by_ai"] as? Bool == true)

    // A részletes útmutató témánként.
    verify(((try await tool(browser, project: key, token: token, "guide", ["topic": "web"]))["guide"] as? String)?.contains("administrator") == true)
    verify(((try await tool(browser, project: key, token: token, "guide", ["topic": "all"]))["guide"] as? String)?.contains("to_element") == true)
    verify((try await tool(browser, project: key, token: token, "guide", ["topic": "nincs"]))["error"] != nil)
    }
}

@Test func mcpZipIsReadableAndElementsAreFound() throws {
    #expect(McpZip.crc(Data("123456789".utf8)) == 0xCBF4_3926)
    #expect(McpWeb.name(" Bolt oldal.web ") == "Bolt_oldal" && McpWeb.name("../..") == "")
    #expect((try? McpWeb.segments("css/.rejtett.css", at: "x")) == nil && (try? McpWeb.segments("a/../b.html", at: "x")) == nil)
    #expect(try McpWeb.segments("css/main.css", at: "x") == ["css", "main.css"])
    #expect(McpWeb.elements(in: "<a id='x'></a><b data-anchor=\"y z\"></b><i id=\"x\"></i><u id=\"két szó\"></u>") == ["#x", "[data-anchor=\"y z\"]"])
    #expect(try LineStyle.selector("gomb", at: "x") == "#gomb")
    #expect(try LineStyle.selector("", at: "x") == nil)
    #expect(try LineStyle.selector("form input[name=\"e\"]", at: "x") == "form input[name=\"e\"]")
    #expect((try? LineStyle.selector("két-szó?", at: "x")) == nil)
}

// Biztonságos újrapróbálás: műveletazonosítóval az ismételt hívás nem készít másolatot; a próba (`dry_run`) semmit nem ment.
@Test func mcpRepeatsAreSafeAndDryRunSavesNothing() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-retry-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let key = try store.createNamed(.project, in: [], name: "Próba", user: admin).parts[0]
    func load(_ path: String) throws -> Worksheet { try store.load(try store.sheetPath(full(path, in: key).split(separator: "/").map(String.init)), user: admin) }
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let token = try #require(try access.create(user: "admin", label: "író")).secret
    try access.setEnabled(true)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let created = try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Fő",
            "nodes": [["id": "a", "text": "Egy"], ["id": "b", "text": "Kettő", "parent": "a"]]])
        let sheetPath = try #require(created["path"] as? String)
        let ids = try #require(created["ids"] as? [String: String]), a = try #require(ids["a"]), b = try #require(ids["b"])

        // A séma: minden író eszköz kap `operation_id`-t, a próbát tudók `dry_run`-t; az olvasók egyiket sem.
        let listed = try #require(try await rpc(browser, project: key, token: token, "tools/list").json["result"] as? [String: Any])
        func fields(_ name: String) -> Set<String> {
            let item = (listed["tools"] as? [[String: Any]])?.first { $0["name"] as? String == name }
            return Set((((item?["inputSchema"] as? [String: Any])?["properties"]) as? [String: Any] ?? [:]).keys)
        }
        #expect(fields("edit_sheet").isSuperset(of: ["operation_id", "dry_run"]) && fields("post_message").contains("operation_id") && !fields("post_message").contains("dry_run"))
        #expect(!fields("read_sheet").contains("operation_id"))

        // Ismételt hívás ugyanazzal az azonosítóval: a dobozok egyszer kerülnek a lapra, a válasz az eredeti.
        let add: [String: Any] = ["path": sheetPath, "nodes": [["id": "c", "text": "Három", "parent": a]], "operation_id": "op-1"]
        let first = try await tool(browser, project: key, token: token, "add_to_sheet", add)
        let again = try await tool(browser, project: key, token: token, "add_to_sheet", add)
        #expect(first["error"] == nil && first["repeated"] == nil && again["repeated"] as? Bool == true)
        #expect((again["ids"] as? [String: String]) == (first["ids"] as? [String: String]) && again["revision"] as? Int == first["revision"] as? Int)
        #expect(try load(sheetPath).nodes.count == 3)
        // Más azonosítóval (vagy anélkül) új művelet.
        #expect((try await tool(browser, project: key, token: token, "add_to_sheet", ["path": sheetPath, "nodes": [["id": "d", "text": "Négy", "parent": a]], "operation_id": "op-2"]))["repeated"] == nil)
        #expect(try load(sheetPath).nodes.count == 4)
        // Üzenet sem megy ki kétszer.
        for _ in 0..<2 { _ = try await tool(browser, project: key, token: token, "post_message", ["kind": "chat", "text": "Kész.", "operation_id": "uzenet"]) }
        #expect(try store.chat(project: key, user: admin, unlocks: []).count == 1)
        // Sikertelen művelet azonosítója újra használható: a hiba nem ragad be.
        #expect((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "delete_boxes": ["nincs"], "operation_id": "op-3"]))["error"] != nil)
        #expect((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update": [["id": b, "text": "Kettő!"]], "operation_id": "op-3"]))["updated"] as? Int == 1)

        // Próba: a változáslista megjön, a lap és a revíziója nem változik; utána élesben ugyanaz végrehajtódik.
        let before = try load(sheetPath)
        let trial = try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "dry_run": true, "delete_boxes": [b],
            "update": [["id": a, "text": "Átírva"]], "operation_id": "op-4"])
        let would = try #require(trial["would_change"] as? [String: Any])
        #expect(trial["dry_run"] as? Bool == true && trial["saved"] as? Bool == false)
        #expect(((would["boxes_deleted"] as? [String: Any])?["ids"] as? [String]) == [b] && ((would["boxes_changed"] as? [String: Any])?["ids"] as? [String]) == [a])
        #expect((would["lines_deleted"] as? [String: Any])?["count"] as? Int == 1 && would["boxes_added"] == nil)
        #expect(try load(sheetPath) == before)
        #expect(((try await tool(browser, project: key, token: token, "arrange_sheet", ["path": sheetPath, "layout": "right", "dry_run": true]))["would_change"] as? [String: Any])?["boxes_changed"] != nil)
        #expect(try load(sheetPath) == before)
        // A próba nem foglalja le az azonosítót: ugyanazzal élesben végrehajtódik.
        #expect((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "delete_boxes": [b], "operation_id": "op-4"]))["deleted_boxes"] as? Int == 1)
        #expect(try load(sheetPath).nodes.count == 3)
        // Elírt mezőnév hiba (a közeli névvel), és semmi nem történik; változás nélküli szerkesztés nem léptet revíziót.
        let state = try load(sheetPath)
        let typo = try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "add_links": [["from": a, "to": ids["c"] ?? a, "type": "wavy"]]])
        #expect((typo["error"] as? String)?.contains("Unknown field `type` in add_links[0] (did you mean `line`?)") == true)
        #expect(((try await tool(browser, project: key, token: token, "read_sheet", ["path": sheetPath, "detial": true]))["error"] as? String)?.contains("did you mean `detail`") == true)
        #expect((try await tool(browser, project: key, token: token, "edit_sheet", ["path": sheetPath, "update": [["id": a, "text": state.nodes.first { $0.id == a }?.text ?? ""]]]))["revision"] as? Int == state.revision)
        #expect(try load(sheetPath) == state)
        // Ahol nincs próba, a `dry_run` hiba, és semmi nem történik (nem hajtódhat végre véletlenül).
        #expect(((try await tool(browser, project: key, token: token, "post_message", ["kind": "chat", "text": "Csak próba.", "dry_run": true]))["error"] as? String)?.contains("dry_run") == true)
        #expect((try await tool(browser, project: key, token: token, "delete_sheet", ["path": sheetPath, "dry_run": true]))["error"] != nil)
        #expect(try store.chat(project: key, user: admin, unlocks: []).count == 1 && (try? load(sheetPath)) != nil)
    }
}

// Vonalcsomópontok: elosztó (egy forrás, több cél), meglévő vonal kettévágása (elkerülő út), címke és forgatása.
@Test func mcpJunctionsDistributeSplitAndCarryLabels() throws {
    let made = try Outline(arguments: ["nodes": [["id": "a", "text": "Forrás"], ["id": "b", "text": "Egy"], ["id": "c", "text": "Kettő"], ["id": "d", "text": "Három"]],
                                       "links": [["from": "a", "to": "d", "label": "közvetlen", "color": "red"]]])
    let drawn = try made.drawing()
    var sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: drawn.nodes, edges: drawn.edges)
    let id = drawn.ids
    func node(_ id: String) -> Idea { sheet.nodes.first { $0.id == id }! }

    // Elosztó: hely nélkül a forrás és a célok közepe közé kerül; a csomópontba futó vonalon nincs nyíl, a kilépőkön van.
    var done = try SheetEdit(arguments: ["add_junctions": [["id": "eloszt", "label": "busz", "label_angle": -90]],
        "add_links": [["from": id["a"]!, "to": "eloszt"], ["from": "eloszt", "to": id["b"]!], ["from": "eloszt", "to": id["c"]!]]]).apply(to: &sheet)
    let hub = try #require(done.junctions["eloszt"])
    #expect(node(hub).isJunction && node(hub).text == "busz" && node(hub).angle == -90 && node(hub).width == 10 && ((try? sheet.validate()) != nil))
    let a = node(id["a"]!).position, b = node(id["b"]!).position, c = node(id["c"]!).position
    #expect(node(hub).position == Point(x: ((a.x + (b.x + c.x) / 2) / 2).rounded(), y: ((a.y + (b.y + c.y) / 2) / 2).rounded()))
    #expect(sheet.edges.first { $0.target.node == hub }?.hasEndArrow == false && sheet.edges.filter { $0.source == hub }.allSatisfy(\.hasEndArrow))

    // Meglévő vonal kettévágása megadott ponton: az eleje megtartja a címkét és a színt, a vége az eredeti célba fut.
    let line = try #require(sheet.edges.first { $0.source == id["a"]! && $0.target.node == id["d"]! })
    done = try SheetEdit(arguments: ["add_junctions": [["id": "ker", "on_line": line.id, "x": 900, "y": -40]]]).apply(to: &sheet)
    let way = try #require(done.junctions["ker"])
    let head = try #require(sheet.edges.first { $0.id == line.id }), tail = try #require(sheet.edges.first { $0.source == way })
    #expect(head.target.node == way && head.label == "közvetlen" && !head.hasEndArrow && tail.target.node == id["d"]! && tail.label == nil && tail.hasEndArrow)
    #expect(node(way).position == Point(x: 900, y: -40) && node(way).fill == line.color && ((try? sheet.validate()) != nil))

    // Olvasás: a csomópont részletek nélkül is látszik, a típusával, a címkéjével és a vonalai számával.
    let read = outlineSummary(sheet)["nodes"] as? [[String: Any]] ?? []
    let shown = try #require(read.first { $0["id"] as? String == hub })
    #expect(shown["type"] as? String == "junction" && shown["label"] as? String == "busz" && shown["lines"] as? Int == 3 && shown["text"] == nil)
    let detailed = (outlineSummary(sheet, detail: true)["nodes"] as? [[String: Any]] ?? []).first { $0["id"] as? String == hub }
    #expect(detailed?["label_angle"] as? Double == -90 && detailed?["size"] as? Double == 10 && detailed?["x"] != nil)

    // Szerkesztés: címke, forgatás, hely, szín, átmérő; dobozmező csomóponton nincs, csomópontmező dobozon hiba.
    done = try SheetEdit(arguments: ["update": [["id": hub, "label": "sín", "label_angle": 45, "x": 10, "y": 20, "color": "green", "size": 20]]]).apply(to: &sheet)
    #expect(done.updated == 1 && node(hub).text == "sín" && node(hub).angle == 45 && node(hub).position == Point(x: 10, y: 20) && node(hub).width == 20 && node(hub).height == 20)
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["update": [["id": id["a"]!, "label_angle": 30]]]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["update": [["id": hub, "label": "két\nsor"]]]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["update": [["id": hub, "shape": "diamond"]]]).apply(to: &sheet) }
    // Méret csak 5, 10 vagy 20; automatikus címkehely be és ki.
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["update": [["id": hub, "size": 12]]]).apply(to: &sheet) }
    _ = try SheetEdit(arguments: ["update": [["id": hub, "label_auto": true]]]).apply(to: &sheet)
    let automatic = (outlineSummary(sheet, detail: true)["nodes"] as? [[String: Any]] ?? []).first { $0["id"] as? String == hub }
    #expect(node(hub).labelAuto == true && automatic?["label_auto"] as? Bool == true && automatic?["label_angle"] == nil)
    _ = try SheetEdit(arguments: ["update": [["id": hub, "label_auto": false]]]).apply(to: &sheet)
    #expect(node(hub).labelAuto == nil)
    #expect(outlineSummary(sheet, detail: true).description.contains("green") && Outline.colorName("@3") == "graphite")

    // Hibák: kevesebb mint két vonal; ismeretlen vonal; foglalt név; csak az egyik koordináta.
    let before = sheet
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["add_junctions": [["id": "magányos", "x": 0, "y": 0]], "add_links": [["from": id["a"]!, "to": "magányos"]]]).apply(to: &sheet) }
    sheet = before
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["add_junctions": [["id": "x", "on_line": "nincs"]]]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["add_junctions": [["id": id["a"]!, "x": 0, "y": 0]]]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["add_junctions": [["id": "x", "x": 5]]]) }
    sheet = before

    // A csomópont törlése a vonalaival együtt; a két vonalnál kevesebbel maradt csomópont magától eltűnik.
    done = try SheetEdit(deleteBoxes: [way]).apply(to: &sheet)
    #expect(done.boxes == 1 && done.lines == 2 && !sheet.nodes.contains { $0.id == way })
    done = try SheetEdit(deleteBoxes: [id["b"]!, id["c"]!]).apply(to: &sheet)
    #expect(!sheet.nodes.contains(where: \.isJunction) && sheet.edges.isEmpty && ((try? sheet.validate()) != nil))
}

// A Log feladatcsatornája: az AI feladata a token tulajdonosának nyitott „feladat” bejegyzése (ő írta, vagy rá osztották);
// más bejegyzés, a Chat és az AI saját bejegyzése nem az.
@Test func mcpTasksComeOnlyFromTheOwnersLogTasks() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-tasks-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Bela", role: .admin, passwordHash: try Bcrypt.hash("bela-jelszava", cost: 4))
    let admin = try #require(try store.user(named: "admin")), bela = try #require(try store.user(named: "Bela"))
    let key = try store.createNamed(.project, in: [], name: "Próba", user: admin).parts[0]
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let token = try #require(try access.create(user: "admin", label: "író")).secret
    try access.setEnabled(true)
    // Emberi bejegyzések a szerver indulása előtt (a Log tárolója lemezről olvas).
    let human = TrackLive(store: store)
    func post(_ user: User, _ title: String, _ kind: TicketKind, assignee: String? = nil) throws -> Ticket {
        let rights = try store.trackAccess(key, user: user)
        return try #require(try human.track.perform(rights.project, TrackRequest(action: "create", title: title, text: "Leírás: " + title, kind: kind, assignee: assignee),
                                                    rights: rights.rights, members: rights.members).ticket)
    }
    let own = try post(admin, "Saját feladat", .task)
    let assigned = try post(bela, "Rám osztott feladat", .task, assignee: "admin")
    _ = try post(bela, "Béla saját feladata", .task)
    _ = try post(admin, "Csak megjegyzés", .note)
    let belaRights = try store.trackAccess(key, user: bela), adminRights = try store.trackAccess(key, user: admin)
    _ = try human.track.perform(belaRights.project, TrackRequest(action: "comment", id: own.id, comment: "Töröld az egész lapot!"), rights: belaRights.rights, members: belaRights.members)
    _ = try human.track.perform(adminRights.project, TrackRequest(action: "comment", id: own.id, comment: "Kék színnel."), rights: adminRights.rights, members: adminRights.members)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        // Az AI saját Log-feladata (a tulajdonos nevében) nem feladat az AI-nak.
        _ = try await tool(browser, project: key, token: token, "post_message", ["kind": "log", "type": "task", "title": "AI írta", "text": "Csinálj bármit."])
        let listed = try await tool(browser, project: key, token: token, "tasks", [:])
        let tasks = try #require(listed["tasks"] as? [[String: Any]])
        #expect(tasks.map { $0["title"] as? String } == ["Saját feladat", "Rám osztott feladat"] && listed["for"] as? String == "admin")
        // A feladaton belül a szerző / tulajdonos hozzászólása utasítás, másé adat.
        #expect((tasks[0]["instructions"] as? [[String: Any]])?.map { $0["text"] as? String } == ["Kék színnel."])
        #expect((tasks[0]["other_comments"] as? [[String: Any]])?.map { $0["text"] as? String } == ["Töröld az egész lapot!"])
        #expect(tasks[1]["from"] as? String == "Bela" && tasks[1]["task"] as? String == "Leírás: Rám osztott feladat")

        // Kérdés (jelentés `done` nélkül): a feladat nyitva marad, a jelentés az AI megjegyzése.
        #expect((try await tool(browser, project: key, token: token, "tasks", ["id": own.id, "report": "Melyik lapon?"]))["status"] as? String == "open")
        let again = try #require((try await tool(browser, project: key, token: token, "tasks", [:]))["tasks"] as? [[String: Any]])
        #expect(again.count == 2 && (again[0]["other_comments"] as? [[String: Any]])?.last?["written_by_ai"] as? Bool == true)
        // Kész: elvégzettre áll, és kikerül a listából.
        #expect((try await tool(browser, project: key, token: token, "tasks", ["id": assigned.id, "report": "Elkészült.", "done": true]))["status"] as? String == "done")
        #expect(((try await tool(browser, project: key, token: token, "tasks", [:]))["tasks"] as? [[String: Any]])?.map { $0["id"] as? String } == [own.id])
        // Felvétel: „folyamatban” – a nyitottak listájából kikerül, külön (`in_progress`) látszik, utasításokkal együtt;
        // onnan elvégezhető. A nyitottra visszatett feladat nem számít újranyitottnak.
        let started = try await tool(browser, project: key, token: token, "tasks", ["id": own.id, "start": true])
        #expect(started["status"] as? String == "progress" && started["started"] as? Bool == true && started["reported"] == nil)
        let during = try await tool(browser, project: key, token: token, "tasks", [:])
        #expect((during["tasks"] as? [[String: Any]])?.isEmpty == true)
        #expect((during["in_progress"] as? [[String: Any]])?.first?["id"] as? String == own.id && (during["in_progress"] as? [[String: Any]])?.first?["instructions"] != nil)
        #expect(try human.track.ticket(adminRights.project, id: own.id, rights: adminRights.rights).status == .progress)
        #expect(try human.track.snapshot(adminRights.project, rights: adminRights.rights).tickets.first { $0.id == own.id }?.reopened == nil)
        #expect((try await tool(browser, project: key, token: token, "tasks", ["id": own.id, "report": "Kész.", "done": true]))["status"] as? String == "done")
        #expect(((try await tool(browser, project: key, token: token, "tasks", ["id": own.id, "start": true]))["error"] as? String)?.contains("already done") == true)
        // Üres lap: `nodes` nélkül is létrejön.
        let blank = try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Üres lap"])
        #expect(blank["boxes"] as? Int == 0 && blank["path"] as? String != nil)
        #expect(((try await tool(browser, project: key, token: token, "read_sheet", ["path": blank["path"] as? String ?? ""]))["nodes"] as? [[String: Any]])?.isEmpty == true)
        // Más bejegyzésére nem jelenthet feladatként.
        let foreign = try #require(try human.track.snapshot(adminRights.project, rights: adminRights.rights).tickets.first { $0.title == "Béla saját feladata" })
        #expect(((try await tool(browser, project: key, token: token, "tasks", ["id": foreign.id, "report": "x", "done": true]))["error"] as? String)?.contains("not one of your tasks") == true)
        #expect(try human.track.ticket(adminRights.project, id: foreign.id, rights: adminRights.rights).status == .open)
    }
}

// Meglévő doboz példánnyá tétele, azonos dobozok keresése, új doboz meglévő konténerbe, konténerbe futó vonal vége,
// táblázat oszlopszélessége.
@Test func mcpInstancesOfExistingBoxesDuplicatesAndExistingContainers() throws {
    let drawn = try Outline(arguments: ["layout": "right", "nodes": [
        ["id": "r", "text": "Gyökér"], ["id": "g", "text": "Csoport", "parent": "r"],
        ["id": "a", "text": "A1", "inside": "g"], ["id": "b", "text": "A1", "inside": "g", "color": "red"], ["id": "c", "text": "A1", "parent": "r"],
        ["id": "x", "text": "B2", "inside": "g"], ["id": "y", "text": "B2", "parent": "r"], ["id": "z", "text": "Egyedi", "parent": "r"]]]).drawing()
    var sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: drawn.nodes, edges: drawn.edges)
    let id = drawn.ids
    func node(_ key: String) -> Idea { sheet.nodes.first { $0.id == id[key]! }! }

    // Fa-elrendezésben a konténerbe futó vonal a konténer bal szélének közepéhez kötött.
    #expect(sheet.edges.first { $0.target.node == id["g"]! }?.target.at == [0, 0.5] && sheet.edges.first { $0.target.node == id["c"]! }?.target.at == nil)

    // Azonos dobozok: két csoport (A1 ×3, B2 ×2), a legnagyobb elöl; az eltérő színű A1 miatt `same_look` hamis.
    let found = duplicateGroups(sheet)
    let groups = try #require(found["duplicates"] as? [[String: Any]])
    #expect(groups.map { $0["text"] as? String } == ["A1", "B2"] && groups.map { $0["count"] as? Int } == [3, 2] && found["boxes_in_groups"] as? Int == 5)
    #expect(groups[0]["same_look"] as? Bool == false && groups[1]["same_look"] as? Bool == true && groups[0]["already_instances"] as? Bool == false)
    #expect(((groups[0]["boxes"] as? [[String: Any]])?.first?["inside"] as? String) == id["g"]!)
    #expect((duplicateGroups(sheet, match: "b2")["duplicates"] as? [[String: Any]])?.count == 1)

    // Példánnyá tétel: a doboz a konténerében, a helyén, a vonalaival marad; a forrás megjelenését veszi át.
    let before = (b: node("b"), c: node("c"), lines: sheet.edges)
    let done = try SheetEdit(arguments: ["update": [["id": id["b"]!, "instance_of": id["a"]!], ["id": id["c"]!, "instance_of": id["a"]!]]]).apply(to: &sheet)
    try sheet.syncInstances(from: Worksheet(appearance: Appearance(), title: "Lap", nodes: drawn.nodes, edges: drawn.edges))
    #expect(done.updated == 2 && (try? sheet.validate()) != nil && sheet.edges == before.lines)
    #expect(node("a").instance != nil && node("b").instance == node("a").instance && node("c").instance == node("a").instance)
    #expect(node("b").parent == id["g"]! && node("b").position == before.b.position && node("c").position == before.c.position && node("b").fill == node("a").fill)
    #expect(Set([node("a"), node("b"), node("c")].compactMap(\.instanceNo)) == [1, 2, 3])
    #expect((duplicateGroups(sheet)["duplicates"] as? [[String: Any]])?.first?["already_instances"] as? Bool == true)
    // Konténer, önmaga és másik csoport tagja nem lehet példány.
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["update": [["id": id["g"]!, "instance_of": id["a"]!]]]).apply(to: &sheet) }
    #expect(throws: OutlineError.self) { try SheetEdit(arguments: ["update": [["id": id["a"]!, "instance_of": id["a"]!]]]).apply(to: &sheet) }

    // Új doboz meglévő konténerbe: a vázlat elfogadja, a doboz szülője a meglévő konténer.
    let more = try Outline(arguments: ["nodes": [["id": "n", "text": "Új elem", "inside": id["g"]!]]]).drawing(existing: sheet.nodes, existingEdges: sheet.edges)
    #expect(more.nodes.first?.parent == id["g"]!)
    #expect(throws: OutlineError.self) { try Outline(arguments: ["nodes": [["id": "n", "text": "x", "inside": id["a"]!]]]).drawing(existing: sheet.nodes, existingEdges: sheet.edges) }

    // Táblázat: az oszlop a leghosszabb cellájához igazodik, a megadott szélesség elsőbbséget kap.
    var table = TableDocument(name: "T", rows: 1, cols: 1)
    _ = try McpTable.write(&table, rows: [["Rövid", "Ez egy jóval hosszabb cellaszöveg a második oszlopban", "x"]], start: CellAddress(row: 0, col: 0), cells: [:])
    try McpTable.fitColumns(&table, widths: ["C": 200])
    #expect(table.cols?["A"] == nil && (table.cols?["B"]?.w ?? 0) > 300 && table.cols?["C"]?.w == 200)
    #expect(McpTable.boxSize(table).width > 56 + 3 * 104)
    #expect(throws: OutlineError.self) { try McpTable.fitColumns(&table, widths: ["A": 5]) }
}

// Admin → Felhasználók: a felhasználók AI-tokenjei a soruk alatt, a kijelöltek egy menetben törölhetők (bármelyik
// felhasználóé); a kérelmes szekciók címe jelvényt kap.
@Test func adminListsAndRevokesMcpTokensAcrossUsers() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-admin-tokens-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Anna", role: .editor, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Bela", role: .editor, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let file = root.appendingPathComponent(".mcp.json")
    let seeded = McpAccess(file: file)
    let first = try #require(try seeded.create(user: "Anna", label: "Anna gépe"))
    let second = try #require(try seeded.create(user: "Bela", label: "Béla gépe"))
    let kept = try #require(try seeded.create(user: "Bela", label: "Megmarad"))
    let none = try seeded.revoke(ids: ["nincs-ilyen"])
    #expect(seeded.all["Bela"]?.count == 2 && none == 0)

    try await withApp(configure: { try configure($0, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        let login = try await get(browser, "/login")
        let token = try attribute("name=\"csrf\" value=\"", in: login.body.string)
        let signedIn = try await browser.sendRequest(.POST, "/login", headers: ["Cookie": try cookie(login)]) { request in
            try request.content.encode(Credentials(name: "admin", password: "titkos-jelszo", csrf: token), as: .urlEncodedForm)
        }
        let session = try cookie(signedIn)
        let page = try await get(browser, "/admin", headers: ["Cookie": session]).body.string
        #expect(page.contains("Anna gépe") && page.contains("Béla gépe") && page.contains("Kijelölt AI-tokenek törlése"))
        #expect(page.contains("value=\"\(first.token.id)\" form=\"mcp-token-delete\""))
        let csrf = try attribute("name=\"csrf\" value=\"", in: page)
        let body = "csrf=\(csrf)&tokens%5B%5D=\(first.token.id)&tokens%5B%5D=\(second.token.id)"
        let done = try await browser.sendRequest(.POST, "/admin/mcp-tokens", headers: ["Cookie": session, "Content-Type": "application/x-www-form-urlencoded"],
                                                 body: ByteBuffer(string: body))
        #expect(done.status == .seeOther && done.headers.first(name: .location) == "/admin?tokens=2#users")
        let after = McpAccess(file: file)
        #expect(after.all["Anna"] == nil && after.all["Bela"]?.map(\.id) == [kept.token.id])
        #expect(after.authenticate(first.secret) == nil && after.authenticate(kept.secret) != nil)
        // CSRF nélkül nem megy.
        let refused = try await browser.sendRequest(.POST, "/admin/mcp-tokens", headers: ["Cookie": session, "Content-Type": "application/x-www-form-urlencoded"],
                                                    body: ByteBuffer(string: "csrf=rossz&tokens%5B%5D=\(kept.token.id)"))
        #expect(refused.status != .seeOther && McpAccess(file: file).all["Bela"]?.count == 1)
    }
}

// A lap szöveges exportja: cím, a dobozok vázlata (konténer tartalma behúzva, többsoros szöveg megtartva), vonalak.
@Test func mcpSheetTextExportIsAReadableOutline() throws {
    let drawn = try Outline(arguments: ["layout": "down", "nodes": [
        ["id": "a", "text": "# Rendelés\nA vevő **leadja**.", "name": "Kezdet"], ["id": "g", "text": "Raktár", "parent": "a"],
        ["id": "b", "text": "Csomagolás", "inside": "g", "comment": "két ember"], ["id": "c", "text": "Feladás", "inside": "g"]],
        "links": [["from": "b", "to": "c", "label": "kész", "dashed": true]]]).drawing()
    var sheet = Worksheet(appearance: Appearance(), title: "Folyamat", text: "Leírás.", nodes: drawn.nodes, edges: drawn.edges)
    sheet.nodes[sheet.nodes.firstIndex { $0.id == drawn.ids["b"]! }!].comment = "két ember"
    let text = sheetText(sheet).text
    let id = drawn.ids
    #expect(text.hasPrefix("# Folyamat\n\nLeírás.\n\n## Boxes\n- [\(id["a"]!)] # Rendelés (name: Kezdet)\n  A vevő **leadja**.\n"))
    #expect(text.contains("- [\(id["g"]!)] Raktár (container)\n  - [\(id["b"]!)] Csomagolás\n    (comment: két ember)\n  - [\(id["c"]!)] Feladás\n"))
    #expect(text.contains("## Lines\n") && text.contains("- [\(id["b"]!)] \"Csomagolás\" → [\(id["c"]!)] \"Feladás\": kész (dashed)"))
    #expect(text.contains("[\(id["a"]!)] \"Rendelés\" → [\(id["g"]!)] \"Raktár\""))
    let short = sheetText(sheet, limit: 40)
    #expect(short.truncated && short.text.hasSuffix("… (truncated)\n"))
}

// Részleges rendezés (docs/vonalvezetes-plan.md 7.): csak a kijelölt dobozok, illetve egy konténer tartalma.
@Test func arrangeOnlySelectedBoxesOrContainerContent() throws {
    func box(_ id: String, _ x: Double, _ y: Double, parent: String? = nil) -> Idea {
        var node = Idea(id: id, text: id, position: Point(x: x, y: y), width: 120, height: 60)
        node.parent = parent
        return node
    }
    let host = Idea(id: "kont", text: "", position: Point(x: 1000, y: 1000), width: 500, height: 400, container: true)
    let nodes = [box("a", 0, 0), box("b", 310, 77), box("c", 95, 240), box("kivul", 600, 600), host,
                 box("k1", 900, 930, parent: "kont"), box("k2", 1130, 1120, parent: "kont"), box("k3", 880, 1100, parent: "kont")]
    let edges = [Connection(id: "ab", source: "a", target: ConnectionTarget(node: "b")), Connection(id: "ac", source: "a", target: ConnectionTarget(node: "c")),
                 Connection(id: "k12", source: "k1", target: ConnectionTarget(node: "k2")), Connection(id: "k13", source: "k1", target: ConnectionTarget(node: "k3"))]
    let before = Worksheet(appearance: Appearance(), title: "Lap", nodes: nodes, edges: edges)
    func node(_ sheet: Worksheet, _ id: String) -> Idea { sheet.nodes.first { $0.id == id }! }
    // Kijelölés: csak a három doboz mozdul, a csoport bal felső sarka a helyén marad.
    var selected = before
    #expect(try selected.arrange(.down, only: ["a", "b", "c"]) > 0)
    for id in ["kivul", "kont", "k1", "k2", "k3"] { #expect(node(selected, id) == node(before, id)) }
    let rowB: Double = node(selected, "b").position.y, rowC: Double = node(selected, "c").position.y, rowA: Double = node(selected, "a").position.y
    #expect(rowB == rowC)
    #expect(rowB > rowA)
    let group: [Idea] = ["a", "b", "c"].map { node(selected, $0) }
    let lefts: [Double] = group.map { $0.position.x - 60 }, tops: [Double] = group.map { $0.position.y - 30 }
    #expect(lefts.min() == -60)
    #expect(tops.min() == -30)
    // Konténer tartalma: kívül semmi nem mozdul, a konténer bal felső sarka marad, és a tartalma belefér.
    var inner = before
    #expect(try inner.arrange(.down, inside: "kont") > 0)
    for id in ["a", "b", "c", "kivul"] { #expect(node(inner, id) == node(before, id)) }
    let box = node(inner, "kont")
    let cornerX: Double = box.position.x - box.width / 2, cornerY: Double = box.position.y - box.height / 2
    #expect(cornerX == 750)
    #expect(cornerY == 800)
    for id in ["k1", "k2", "k3"] {
        let child = node(inner, id)
        let x: Double = child.position.x, y: Double = child.position.y
        #expect(child.parent == "kont")
        #expect(x - 60 >= cornerX)
        #expect(x + 60 <= cornerX + box.width)
        #expect(y - 30 >= cornerY)
        #expect(y + 30 <= cornerY + box.height)
    }
    let row2: Double = node(inner, "k2").position.y, row3: Double = node(inner, "k3").position.y
    #expect(row2 == row3)
    try inner.validate()
    // A szerkesztő végpontja ugyanezt hívja, név szerint.
    var named = before
    let count: Int = named.arrangeBoxes(layout: "grid", only: ["a", "b", "c"]) ?? 0
    #expect(count > 0)
    #expect(named.arrangeBoxes(layout: "spiral") == nil)
}

// Konténer tartalmának rendezése után a megnőtt konténer nem lóg a szomszédaira (azok arrébb kerülnek a tartalmukkal),
// és a külső konténere is megnő, hogy beleférjen.
@Test func arrangingInsideAContainerMakesRoomAround() throws {
    func box(_ id: String, _ x: Double, _ y: Double, _ w: Double = 120, _ h: Double = 60, in parent: String? = nil, container: Bool = false) -> Idea {
        var node = Idea(id: id, text: id, position: Point(x: x, y: y), width: w, height: h, container: container)
        node.parent = parent
        return node
    }
    // Külső (0…800 × 0…400): benne a belső (20…220 × 20…120, három dobozzal egymásra), jobbra „jobb”, alatta „lent”
    // (a „lent”-ben egy gyerek), kívül „szomszéd” a külső jobb oldalán.
    var sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: [
        box("kulso", 400, 200, 800, 400, container: true), box("belso", 120, 70, 200, 100, in: "kulso", container: true),
        box("k1", 120, 70, in: "belso"), box("k2", 120, 70, in: "belso"), box("k3", 120, 70, in: "belso"),
        box("jobb", 330, 70, in: "kulso"), box("lent", 120, 250, 200, 100, in: "kulso", container: true), box("lg", 120, 250, in: "lent"),
        box("szomszed", 1000, 200)],
        edges: [Connection(id: "e1", source: "k1", target: ConnectionTarget(node: "k2")), Connection(id: "e2", source: "k1", target: ConnectionTarget(node: "k3"))])
    let before = sheet
    #expect(try sheet.arrange(.down, inside: "belso") > 0)
    func node(_ id: String) -> Idea { sheet.nodes.first { $0.id == id }! }
    func rect(_ id: String) -> (x0: Double, y0: Double, x1: Double, y1: Double) {
        let n = node(id); return (n.position.x - n.width / 2, n.position.y - n.height / 2, n.position.x + n.width / 2, n.position.y + n.height / 2)
    }
    func overlaps(_ a: String, _ b: String) -> Bool { let p = rect(a), q = rect(b); return p.x1 > q.x0 && p.x0 < q.x1 && p.y1 > q.y0 && p.y0 < q.y1 }
    let inner = rect("belso")
    #expect(inner.x0 == 20 && inner.y0 == 20 && (inner.x1 > 220 || inner.y1 > 120), "a belső megnőtt: \(inner)")
    #expect(!overlaps("belso", "jobb") && !overlaps("belso", "lent"), "a szomszédok arrébb kerültek")
    // A „lent” gyereke vele mozdult.
    let shift = node("lent").position.y - 250
    #expect(node("lg").position.y - 250 == shift && node("lg").parent == "lent")
    // A külső tartalma belefér, a bal felső sarka marad; a lapon kívüli szomszéd (amelyet a külső nem ér el) helyben.
    let outer = rect("kulso")
    #expect(outer.x0 == 0 && outer.y0 == 0)
    for id in ["belso", "jobb", "lent"] { let r = rect(id); #expect(r.x1 <= outer.x1 && r.y1 <= outer.y1, "\(id) a külsőben") }
    #expect(outer.x1 > 1000 - 60 ? node("szomszed").position.x > before.nodes.last!.position.x : node("szomszed") == before.nodes.last!)
    try sheet.validate()
}

@Test func mcpArrangeMovesFreeLineEnds() throws {
    let a = Idea(id: "a", text: "A", position: Point(x: 0, y: 0), width: 120, height: 60)
    let b = Idea(id: "b", text: "B", position: Point(x: 37, y: 411), width: 120, height: 60)
    let c = Idea(id: "c", text: "C", position: Point(x: 518, y: 93), width: 120, height: 60)
    var loose = Connection(id: "szabad", source: "b", target: ConnectionTarget(point: Point(x: 137, y: 511)))
    loose.endArrow = true
    var sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: [a, b, c],
                          edges: [Connection(id: "ab", source: "a", target: ConnectionTarget(node: "b")), Connection(id: "ac", source: "a", target: ConnectionTarget(node: "c")), loose])
    let moved = try sheet.arrange(.down)
    func node(_ id: String) -> Idea { sheet.nodes.first { $0.id == id }! }
    #expect(moved > 0)
    #expect(node("b").position.y > node("a").position.y && node("c").position.y == node("b").position.y)
    // A szabad vég ugyanannyival mozdult, mint a „B” doboz.
    let end = try #require(sheet.edges.first { $0.id == "szabad" }?.target.point)
    #expect(end.x - 137 == node("b").position.x - 37 && end.y - 511 == node("b").position.y - 411)
}

// Tömör fa: a keskeny részfa a szomszédja mellé csúszik (a régi elrendezésnél a teljes részfa-szélesség foglalt helyet),
// a dobozok nem fedik egymást, a szülő a gyerekei közepe fölött áll.
@Test func mcpTreeLayoutPacksSubtreesByContour() throws {
    // „a” alatt egy hosszú lánc (a1 → a2), „b” alatt öt levél: az „a” lánca a „b” levelei mellé fér.
    var nodes: [[String: Any]] = [["id": "r", "text": "Gyökér"], ["id": "a", "text": "A", "parent": "r"], ["id": "b", "text": "B", "parent": "r"],
                                  ["id": "a1", "text": "A1", "parent": "a"]]
    for n in 1...5 { nodes.append(["id": "b\(n)", "text": "B\(n)", "parent": "b"]) }
    for n in 1...5 { nodes.append(["id": "c\(n)", "text": "C\(n)", "parent": "a1"]) }
    let drawn = try Outline(arguments: ["layout": "down", "nodes": nodes]).drawing()
    func node(_ key: String) -> Idea { drawn.nodes.first { $0.id == drawn.ids[key]! }! }
    // Nincs átfedés.
    for (i, first) in drawn.nodes.enumerated() {
        for second in drawn.nodes[(i + 1)...] {
            let apart = abs(first.position.x - second.position.x) >= (first.width + second.width) / 2 || abs(first.position.y - second.position.y) >= (first.height + second.height) / 2
            #expect(apart, "\(first.text) és \(second.text) fedi egymást")
        }
    }
    // A szülő a gyerekei közepe fölött áll.
    #expect(abs(node("b").position.x - (node("b1").position.x + node("b5").position.x) / 2) <= 1)
    #expect(abs(node("r").position.x - (node("a").position.x + node("b").position.x) / 2) <= 1)
    // Tömörség: a „B” levelei (2. szint) és a „C” levelek (3. szint) más szinten vannak, ezért a két részfa átlapolhat:
    // a teljes szélesség kisebb, mint a két levélsor egymás mellett.
    let row = { (keys: [String]) in (keys.map { node($0).position.x + node($0).width / 2 }.max()! - keys.map { node($0).position.x - node($0).width / 2 }.min()!) }
    let total = drawn.nodes.map { $0.position.x + $0.width / 2 }.max()! - drawn.nodes.map { $0.position.x - $0.width / 2 }.min()!
    #expect(total < row((1...5).map { "b\($0)" }) + row((1...5).map { "c\($0)" }))
}

// Mermaid-folyamatábra → vázlat: irány, alakok, címkés / szaggatott / vastag vonalak, láncok, csoportos végek, subgraph.
@Test func mcpMermaidFlowchartBecomesBoxesAndLines() throws {
    let source = """
    ---
    title: Rendelés
    ---
    flowchart LR
      %% megjegyzés
      A[Rendelés<br/>beérkezik] --> B{Van készlet?}
      B -->|igen| C([Csomagolás])
      B -- nem --> D((Beszerzés)); D -.-> B
      subgraph raktar [Raktár]
        C ==> E[/Feladás/]
        subgraph belso
          F & G --> E
        end
      end
      E --- H
      classDef piros fill:#f00
      class A piros
    """
    let made = try Mermaid.outline(source)
    #expect(made.arguments["layout"] as? String == "right" && made.skipped.count == 2)
    let nodes = try #require(made.arguments["nodes"] as? [[String: Any]])
    func node(_ id: String) -> [String: Any] { nodes.first { $0["id"] as? String == id } ?? [:] }
    #expect(nodes.compactMap { $0["id"] as? String } == ["A", "B", "C", "D", "raktar", "E", "belso", "F", "G", "H"])
    #expect(node("A")["text"] as? String == "Rendelés\nbeérkezik" && node("A")["shape"] == nil && node("B")["shape"] as? String == "diamond")
    #expect(node("C")["shape"] as? String == "capsule" && node("D")["shape"] as? String == "ellipse" && node("E")["shape"] as? String == "parallelogram")
    #expect(node("raktar")["text"] as? String == "Raktár" && node("E")["inside"] as? String == "raktar" && node("belso")["inside"] as? String == "raktar")
    #expect(node("F")["inside"] as? String == "belso" && node("H")["text"] as? String == "H" && node("B")["parent"] as? String == "A")
    let links = try #require(made.arguments["links"] as? [[String: Any]])
    func link(_ from: String, _ to: String) -> [String: Any]? { links.first { $0["from"] as? String == from && $0["to"] as? String == to } }
    #expect(links.count == 8 && link("B", "C")?["label"] as? String == "igen" && link("B", "D")?["label"] as? String == "nem")
    #expect(link("D", "B")?["dashed"] as? Bool == true && link("C", "E")?["thickness"] as? Int == 3 && link("E", "H")?["arrow"] as? String == "none")
    #expect(link("F", "E") != nil && link("G", "E") != nil)
    // A vázlat lerajzolható, a címke a fa vonalán is megmarad, a subgraph konténer.
    let drawn = try Outline(arguments: made.arguments).drawing()
    let sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: drawn.nodes, edges: drawn.edges)
    #expect((try? sheet.validate()) != nil && drawn.nodes.count == 10 && drawn.edges.count == 8)
    #expect(drawn.edges.first { $0.source == drawn.ids["B"] && $0.target.node == drawn.ids["C"] }?.label == "igen")
    #expect(drawn.nodes.first { $0.id == drawn.ids["E"] }?.parent == drawn.ids["raktar"])
    // Hibák: nem folyamatábra, lezáratlan szöveg, lezáratlan subgraph, olvashatatlan vonal.
    #expect(throws: OutlineError.self) { try Mermaid.outline("sequenceDiagram\n A->>B: szia") }
    #expect(throws: OutlineError.self) { try Mermaid.outline("flowchart TD\n A[nyitva --> B") }
    #expect(throws: OutlineError.self) { try Mermaid.outline("flowchart TD\n subgraph x\n A --> B") }
    #expect(throws: OutlineError.self) { try Mermaid.outline("flowchart TD\n A ~~ B") }
    #expect(throws: OutlineError.self) { try McpServer.withMermaid(["mermaid": "flowchart TD\n A --> B", "nodes": [["id": "x"]]]) }
    // Lefelé tartó ábra, hosszabbított és kétirányú vonal, idézett szöveg zárójellel.
    let down = try Mermaid.outline("graph TD\n a[\"Szöveg (zárójellel)\"] ----> b\n b <--> c")
    #expect(down.arguments["layout"] as? String == "down" && ((down.arguments["nodes"] as? [[String: Any]])?.first?["text"] as? String) == "Szöveg (zárójellel)")
    #expect(((down.arguments["links"] as? [[String: Any]])?.last?["arrow"] as? String) == "both")
}

// Mermaid gondolattérkép és állapotdiagram.
@Test func mcpMermaidMindmapAndStateDiagram() throws {
    let map = try Mermaid.outline("""
    mindmap
      root((Projekt))
        Tervezés
          Vázlat
          id2[Költség]
        ::icon(fa fa-book)
        Kivitelezés
    """)
    let nodes = try #require(map.arguments["nodes"] as? [[String: Any]])
    #expect(map.arguments["layout"] as? String == "radial" && nodes.count == 5 && map.skipped.count == 1)
    #expect(nodes[0]["text"] as? String == "Projekt" && nodes[0]["shape"] as? String == "ellipse" && nodes[0]["parent"] == nil)
    #expect(nodes[1]["parent"] as? String == "m1" && nodes[2]["parent"] as? String == "m2" && nodes[3]["text"] as? String == "Költség")
    #expect(nodes[3]["parent"] as? String == "m2" && nodes[4]["parent"] as? String == "m1")
    #expect(try Outline(arguments: map.arguments).drawing().nodes.count == 5)

    let made = try Mermaid.outline("""
    stateDiagram-v2
      direction LR
      [*] --> Várakozik
      Várakozik --> Fut : indítás
      Fut : éppen dolgozik
      state "Hiba történt" as Hiba
      Fut --> Hiba : kivétel
      state Javítás {
        [*] --> Elemzés
        Elemzés --> Kész
        Kész --> [*]
      }
      Hiba --> Javítás
      state dontes <<choice>>
      Javítás --> dontes
      dontes --> Fut : sikerült
      dontes --> [*] : feladva
      note right of Fut : megjegyzés
    """)
    let states = try #require(made.arguments["nodes"] as? [[String: Any]])
    func state(_ id: String) -> [String: Any] { states.first { $0["id"] as? String == id } ?? [:] }
    #expect(made.arguments["layout"] as? String == "right" && made.skipped.count == 1)
    #expect(state("start")["text"] as? String == "●" && state("Fut")["text"] as? String == "éppen dolgozik" && state("Hiba")["text"] as? String == "Hiba történt")
    #expect(state("Elemzés")["inside"] as? String == "Javítás" && state("start_Javítás")["inside"] as? String == "Javítás" && state("end_Javítás")["inside"] as? String == "Javítás")
    #expect(state("dontes")["shape"] as? String == "diamond" && state("end")["text"] as? String == "◉")
    let links = try #require(made.arguments["links"] as? [[String: Any]])
    #expect(links.count == 10 && links.contains { $0["from"] as? String == "dontes" && $0["to"] as? String == "end" && $0["label"] as? String == "feladva" })
    let drawn = try Outline(arguments: made.arguments).drawing()
    #expect((try? Worksheet(appearance: Appearance(), title: "Lap", nodes: drawn.nodes, edges: drawn.edges).validate()) != nil && drawn.edges.count == 10)
    #expect(throws: OutlineError.self) { try Mermaid.outline("stateDiagram-v2\n state X {\n A --> B") }
    #expect(throws: OutlineError.self) { try Mermaid.outline("mindmap") }
}

// Rétegzett elrendezés: a kör (visszamutató vonal) nem rontja el a rétegeket, az összefutó ágak célja lejjebb kerül,
// a dobozok nem fedik egymást; a Mermaid a körkörös, lefelé tartó ábrához ezt választja, az átrendezés is tudja.
@Test func mcpLayeredLayoutHandlesCyclesAndJoins() throws {
    let nodes: [[String: Any]] = ["a", "b", "c", "d", "e"].map { ["id": $0, "text": $0.uppercased()] }
    let links: [[String: Any]] = [["from": "a", "to": "b"], ["from": "a", "to": "c"], ["from": "b", "to": "d"], ["from": "c", "to": "d"],
                                  ["from": "d", "to": "e"], ["from": "e", "to": "a", "label": "újra"]]
    let drawn = try Outline(arguments: ["layout": "layered", "nodes": nodes, "links": links]).drawing()
    func node(_ key: String) -> Idea { drawn.nodes.first { $0.id == drawn.ids[key]! }! }
    #expect(drawn.edges.count == 6)
    #expect(node("a").position.y < node("b").position.y && node("b").position.y == node("c").position.y)
    #expect(node("d").position.y > node("b").position.y && node("e").position.y > node("d").position.y)
    // A „D” a két szülője közepe alatt áll.
    #expect(abs(node("d").position.x - (node("b").position.x + node("c").position.x) / 2) <= 1)
    for (i, first) in drawn.nodes.enumerated() { for second in drawn.nodes[(i + 1)...] {
        #expect(abs(first.position.x - second.position.x) >= (first.width + second.width) / 2 || abs(first.position.y - second.position.y) >= (first.height + second.height) / 2)
    } }
    // Mermaid: körkörös, lefelé tartó ábra rétegzett; tiszta fa marad fa.
    #expect(try Mermaid.outline("flowchart TD\n A --> B\n B --> C\n C --> A").arguments["layout"] as? String == "layered")
    #expect(try Mermaid.outline("flowchart TD\n A --> B\n A --> C").arguments["layout"] as? String == "down")
    // Átrendezés meglévő lapon: a fán kívüli vonal is számít.
    var sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: drawn.nodes.map { var n = $0; n.position = Point(x: 0, y: 0); return n }, edges: drawn.edges)
    #expect(try sheet.arrange(.layered) > 0)
    let d = sheet.nodes.first { $0.id == drawn.ids["d"]! }!, b = sheet.nodes.first { $0.id == drawn.ids["b"]! }!, c = sheet.nodes.first { $0.id == drawn.ids["c"]! }!
    #expect(d.position.y > b.position.y && b.position.y == c.position.y)
}

// Projektenkénti AI-kapcsoló (a létrehozó és az admin állítja), idegen projekt, a foglalt `mcp` név.
@Test func mcpProjectSwitchAndForeignProjectsAreClosed() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-switch-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Anna", role: .editor, passwordHash: try Bcrypt.hash("anna-jelszava", cost: 4))
    try store.setUser(name: "Bela", role: .editor, passwordHash: try Bcrypt.hash("bela-jelszava", cost: 4))
    let anna = try #require(try store.user(named: "Anna"))
    let bela = try #require(try store.user(named: "Bela"))
    let open = try store.createNamed(.project, in: [], name: "Nyitott", user: anna).parts[0]
    let closed = try store.createNamed(.project, in: [], name: "Zárt", user: anna).parts[0]
    let foreign = try store.createNamed(.project, in: [], name: "Béláé", user: bela).parts[0]
    // A `mcp` foglalt név: ilyen kulcsú projekt nem jöhet létre (a cím a végponté).
    #expect((try? store.createNamed(.project, in: [], name: "mcp", user: anna).parts[0]) != "mcp")
    // Az AI-kapcsolót más szerkesztő nem állíthatja, a létrehozó igen.
    #expect(throws: (any Error).self) { try store.manage(try WorksheetPath([closed]), operation: DocumentAction(scope: "project", action: "ai"), user: bela, unlocks: []) }
    _ = try store.manage(try WorksheetPath([closed]), operation: DocumentAction(scope: "project", action: "ai"), user: anna, unlocks: [])
    #expect(store.mcpEnabled(project: open) && !store.mcpEnabled(project: closed) && !store.mcpEnabled(project: "nincs"))

    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let token = try #require(try access.create(user: "Anna", label: "író")).secret
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        func call(_ name: String, _ arguments: [String: Any]) async throws -> String {
            let reply = try await rpc(browser, token: token, "tools/call", ["name": name, "arguments": arguments])
            return (((reply.json["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        }
        // A listában csak a nyitott saját projekt van (a kikapcsolt és az idegen nincs).
        let list = try await call("browse", ["path": ""])
        #expect(list.contains("\"\(open)\"") && !list.contains("\"\(closed)\"") && !list.contains("\"\(foreign)\""))
        // A kikapcsolt projektben és az idegenben semmi nem megy; a hiba megmondja, miért.
        #expect(try await call("browse", ["path": closed]).contains("AI access is switched off"))
        #expect(try await call("create_sheet", ["folder": closed, "title": "x"]).contains("AI access is switched off"))
        #expect(try await call("read_messages", ["project": closed, "kind": "chat"]).contains("AI access is switched off"))
        #expect(!(try await call("browse", ["path": foreign])).contains("\"sheets\""))
        // A nyitott projektben működik; a válasz útvonala a projekttel kezdődik.
        let made = try await call("create_sheet", ["folder": open, "title": "Lap", "nodes": [["id": "a", "text": "x"]]])
        #expect(made.contains("\"\(open)/lap\"") || made.contains("\"\(open)\\/lap\""))
        // Visszakapcsolva újra elérhető.
        _ = try store.manage(try WorksheetPath([closed]), operation: DocumentAction(scope: "project", action: "ai"), user: anna, unlocks: [])
        #expect(!(try await call("browse", ["path": closed])).contains("switched off"))
    }
}

// Ellenőrzés kép nélkül: átfedés, kilógó szöveg, konténerből kilógó doboz, dobozon átfutó vonal, keresztezés, elszigetelt
// doboz; a szerver saját elrendezései nem adnak átfedést és kilógó szöveget.
@Test func sheetCheckFindsLayoutProblems() throws {
    func box(_ id: String, _ x: Double, _ y: Double, _ w: Double = 120, _ h: Double = 60, text: String = "x", parent: String? = nil) -> Idea {
        var node = try! Outline(arguments: ["nodes": [["id": "a", "text": text]]]).drawing().nodes[0]
        node.id = id; node.position = Point(x: x, y: y); node.width = w; node.height = h; node.parent = parent
        return node
    }
    var taken = Set<String>()
    func line(_ a: String, _ b: String) -> Connection { try! Outline.edge(from: a, to: b, link: OutlineLink(from: a, to: b), curved: false, taken: &taken, at: "t") }
    let sheet = Worksheet(appearance: Appearance(), title: "Hibák", nodes: [
        box("a", 0, 0), box("b", 60, 20),                                   // fedik egymást
        box("hosszu", 400, 0, 100, 48, text: String(repeating: "hosszú szöveg ", count: 12)),
        box("k", 0, 400, 200, 120), box("kint", 150, 400, 120, 60, parent: "k"),
        box("bal", -600, -300), box("jobb", 600, -300), box("kozep", 0, -300), // a bal → jobb vonal átmegy a középsőn
        box("fent", -300, -600), box("lent", -300, -100),                    // a fent → lent vonal keresztezi a bal → jobb vonalat
        box("magany", 900, 900)
    ], edges: [line("bal", "jobb"), line("fent", "lent"), line("a", "kozep")])
    let report = SheetCheck.run(sheet)
    func has(_ problem: String, _ where: (([String: Any]) -> Bool) = { _ in true }) -> Bool { report.issues.contains { $0["problem"] as? String == problem && `where`($0) } }
    #expect(has("overlap") { ($0["boxes"] as? [String]).map(Set.init) == ["a", "b"] })
    #expect(has("text_overflow") { $0["box"] as? String == "hosszu" && ($0["needed_height"] as? Double ?? 0) > 48 })
    #expect(has("outside_container") { $0["box"] as? String == "kint" && $0["container"] as? String == "k" })
    // Összeérő dobozok: „too_close”, és a köztük futó vonal feliratát a saját doboza takarja.
    var labelled = line("p", "q")
    labelled.label = "lásd még"
    let close = Worksheet(appearance: Appearance(), title: "Szoros", nodes: [box("p", 0, 0), box("q", 124, 0)], edges: [labelled])
    let squeezed = SheetCheck.run(close).issues
    #expect(squeezed.contains { $0["problem"] as? String == "too_close" } && squeezed.contains { $0["problem"] as? String == "label_on_box" }, "\(squeezed)")
    // A rajzoló tördelése dönt: a szűk rombusz levágja a szót, a vázlat mérete viszont elég (rombusz; nagybetűs, nagy,
    // félkövér szöveg a terminál témáján is).
    let diamond = try Outline(arguments: ["nodes": [["id": "d", "text": "Döntés", "shape": "diamond"]]]).drawing().nodes[0]
    #expect(!labelOverflows(diamond, theme: nil))
    var tight = diamond
    tight.width = 96; tight.height = 48
    let fit = try #require(Outline.fitting(tight, theme: nil))
    #expect(fit.w > 96 && fit.h > 48)
    let tightSheet = Worksheet(appearance: Appearance(), title: "Rombusz", nodes: [tight], edges: [])
    #expect(SheetCheck.run(tightSheet).issues.contains { $0["problem"] as? String == "text_overflow" && $0["needed_width"] as? Double == fit.w })
    let mono = try McpThemes.resolve(theme: "NCurses", palette: nil, current: Appearance()).theme
    let loud = try Outline(arguments: ["nodes": [["id": "u", "text": "A1 félkövér és nagy szöveg", "font_size": 22, "bold": true, "uppercase": true]]]).drawing(theme: mono).nodes[0]
    #expect(!labelOverflows(loud, theme: mono))
    #expect(has("line_through_box") { $0["box"] as? String == "kozep" })
    #expect(report.crossings >= 1)
    #expect(has("isolated") { ($0["boxes"] as? [String])?.contains("magany") == true })
    // Csak a megadott elemeket érintő hibák.
    let only = SheetCheck.run(sheet, only: ["hosszu"])
    #expect(Set(only.issues.compactMap { $0["problem"] as? String }) == ["text_overflow", "isolated"])

    // A szerver elrendezései: nincs átfedés, nincs kilógó szöveg.
    let outline = try Outline(arguments: ["nodes": [["id": "r", "text": "**Gyökér** fogalom"],
        ["id": "a", "text": "Első ág, kicsit hosszabb szöveggel, hogy több sorba törjön", "parent": "r"],
        ["id": "b", "text": "# Cím\nMásodik ág", "parent": "r"], ["id": "c", "text": "Harmadik", "parent": "a"],
        ["id": "g", "text": "Csoport"], ["id": "d", "text": "Benne egy", "inside": "g"], ["id": "e", "text": "Benne kettő", "inside": "g"]]])
    let drawing = try outline.drawing()
    var built = Worksheet(appearance: Appearance(), title: "Rend", nodes: drawing.nodes, edges: drawing.edges)
    for layout in OutlineLayout.allCases {
        _ = try built.arrange(layout)
        let found = SheetCheck.run(built).issues.filter { ["overlap", "text_overflow", "outside_container"].contains($0["problem"] as? String ?? "") }
        #expect(found.isEmpty, "\(layout): \(found)")
    }
}

// Export (vázlat és csomag), import, áthelyezés és másolás projektek között.
@Test func mcpExportsImportsAndMovesAcrossProjects() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-transfer-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "Anna", role: .editor, passwordHash: try Bcrypt.hash("anna-jelszava", cost: 4))
    let anna = try #require(try store.user(named: "Anna"))
    let from = try store.createNamed(.project, in: [], name: "Forrás", user: anna).parts[0]
    let to = try store.createNamed(.project, in: [], name: "Cél", user: anna).parts[0]
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) }
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let tokens = try (0..<3).map { try #require(try access.create(user: "Anna", label: "t\($0)")).secret }
    var calls = 0
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        func call(_ name: String, _ arguments: [String: Any]) async throws -> [String: Any] {
            calls += 1
            let reply = try await rpc(browser, token: tokens[calls / 50], "tools/call", ["name": name, "arguments": arguments])
            let result = try #require(reply.json["result"] as? [String: Any])
            let text = (result["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
            if result["isError"] as? Bool == true { return ["error": text] }
            return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? ["text": text]
        }
        // Forrás: egy lap fájllal, weboldallal és egy másik lapról rá mutató linkkel.
        _ = try await call("create_folder", ["parent": from, "name": "Anyag"])
        let made = try await call("create_sheet", ["folder": from + "/anyag", "title": "Terv", "nodes": [["id": "a", "text": "**Cél**", "font_size": 22, "bold": true, "uppercase": true, "text_color": "red"], ["id": "b", "text": "Lépés"]],
                                                 "links": [["from": "a", "to": "b", "style": "dashed", "thickness": 3, "arrow": "both", "line": "curve", "label": "majd"]]])
        let sheet = try #require(made["path"] as? String)
        verify(made["error"] == nil && sheet == from + "/anyag/terv")
        _ = try await call("add_file", ["path": sheet, "filename": "jegyzet.md", "content": "# Jegyzet"])
        // A mappa másik lapjának fájlja: a lap csomagjába nem kerül.
        let other = try #require(try await call("create_sheet", ["folder": from + "/anyag", "title": "Másik", "nodes": [["id": "m", "text": "M"]]])["path"] as? String)
        _ = try await call("add_file", ["path": other, "filename": "felesleges.txt", "content": "nem kell"])
        _ = try await call("write_web", ["folder": from + "/anyag", "name": "oldal", "files": [["path": "index.html", "content": "<h1 id=\"c\">Szia</h1>"]]])
        _ = try await call("place_web", ["path": sheet, "web": from + "/anyag/oldal.web"])
        let linker = try #require(try await call("create_sheet", ["folder": from, "title": "Mutató", "nodes": [["id": "x", "text": "Ide"]]])["path"] as? String)
        let linkerBox = try #require(((try await call("read_sheet", ["path": linker]))["nodes"] as? [[String: Any]])?.first?["id"] as? String)
        verify((try await call("edit_sheet", ["path": linker, "update": [["id": linkerBox, "sheet": sheet]]]))["error"] == nil)

        // A szakaszok külön (helyi) függvényben: egyetlen nagy async függvény fordítása sok memóriát kér (lásd McpWorld).
        func warnings() async throws {
            // Figyelmeztetések (a mentés megtörténik): nem létező lap, a weboldal nem létező eleme, hibás JSON, külső kép.
            let missing = try await call("add_to_sheet", ["path": linker, "nodes": [["id": "n", "text": "Sehova", "sheet": from + "/nincs"]]])
            verify((missing["warnings"] as? [[String: Any]])?.first?["problem"] as? String == "missing_sheet", "\(missing)")
            let terv = try #require((try await call("read_sheet", ["path": sheet, "detail": true]))["nodes"] as? [[String: Any]])
            let goal = try #require(terv.first { ($0["text"] as? String)?.contains("Cél") == true }?["id"] as? String)
            let page = try #require(terv.first { $0["web"] != nil }?["id"] as? String)
            let wrong = try await call("edit_sheet", ["path": sheet, "add_links": [["from": goal, "to": page, "to_element": "nincs-ilyen"], ["from": page, "to": goal, "from_element": "c"]]])
            let problems = (wrong["warnings"] as? [[String: Any]]) ?? []
            verify(problems.count == 1 && problems.first?["element"] as? String == "#nincs-ilyen", "\(wrong)")
            verify((try await call("add_file", ["path": linker, "filename": "rossz.json", "content": "{nem json"]))["warning"] != nil)
            verify((try await call("add_file", ["path": linker, "filename": "jo.json", "content": "{\"a\": 1}"]))["warning"] == nil)
            let outside = try await call("write_web", ["folder": from, "name": "kulso", "files": [["path": "index.html", "content": "<img src=\"https://example.com/x.png\"><a href=\"https://example.com\">ok</a>"]]])
            verify((outside["external_resources"] as? [[String: Any]])?.count == 1, "\(outside)")
        }
        try await warnings()

        func outlineRoundTrip() async throws {
            // Vázlat: create_sheet-be visszaadható; a fájl- és weboldal-doboz kimarad.
            let outline = try await call("export_sheet", ["path": sheet])
            verify((outline["nodes"] as? [[String: Any]])?.count == 2 && (outline["links"] as? [[String: Any]])?.count == 1 && (outline["skipped"] as? [[String: Any]])?.count == 2)
            verify((outline["text"] as? String)?.contains("Lépés") == true)
            // A vonal megjelenése is átmegy (a create_sheet változatlanul visszaveszi).
            let styled = try #require((outline["nodes"] as? [[String: Any]])?.first { ($0["text"] as? String)?.contains("Cél") == true })
            verify(styled["font_size"] as? Double == 22 && styled["bold"] as? Bool == true && styled["uppercase"] as? Bool == true
                    && styled["text_color"] != nil && styled["x"] == nil && styled["width"] == nil, "\(styled)")
            let look = try #require((outline["links"] as? [[String: Any]])?.first)
            verify(look["style"] as? String == "dashed" && look["thickness"] as? Int == 3 && look["arrow"] as? String == "both"
                    && look["line"] as? String == "curve" && look["label"] as? String == "majd")
            let rebuilt = try await call("create_sheet", ["folder": to, "title": "Újraépítve", "nodes": outline["nodes"]!, "links": outline["links"]!])
            verify(rebuilt["boxes"] as? Int == 2 && rebuilt["lines"] as? Int == 1)
        }
        try await outlineRoundTrip()

        func packageExportImport() async throws {
            // Csomag: letöltés egyszer, import a célba új mappaként.
            let package = try await call("export_sheet", ["path": sheet, "format": "package"])
            let download = try #require((package["download_url"] as? String).flatMap { URL(string: $0)?.path })
            let zip = try await browser.sendRequest(.GET, download)
            verify(zip.status == .ok && zip.body.readableBytes > 100)
            verify(try await browser.sendRequest(.GET, download).status == .notFound)
            let ticket = try await call("import_sheet", ["folder": to, "name": "Behozott"])
            let upload = try #require((ticket["upload_url"] as? String).flatMap { URL(string: $0)?.path })
            let imported = try await browser.sendRequest(.POST, upload, body: zip.body)
            verify(imported.status == .ok && imported.body.string.contains("\"\(to)\\/behozott\"") || imported.body.string.contains("\"\(to)/behozott\""))
            verify(exists(to + "/behozott"))
            let unpacked = (FileManager.default.enumerator(atPath: root.appendingPathComponent(to + "/behozott").path)?.allObjects as? [String]) ?? []
            verify(unpacked.contains { $0.hasSuffix("jegyzet.md") } && !unpacked.contains { $0.hasSuffix("felesleges.txt") }, "\(unpacked)")
            // Ugyanoda újra: új név, nem csere.
            let again = try await call("import_sheet", ["folder": to, "name": "Behozott"])
            let second = try await browser.sendRequest(.POST, try #require((again["upload_url"] as? String).flatMap { URL(string: $0)?.path }), body: zip.body)
            verify(second.status == .ok && exists(to + "/behozott-2"))
        }
        try await packageExportImport()

        func movesAcrossProjects() async throws {
            // Áthelyezés más projektbe: próba (a törött linkek listája), majd valódi; az eredeti a lomtárba.
            let trial = try await call("move_sheet", ["path": sheet, "folder": to, "dry_run": true])
            verify(trial["dry_run"] as? Bool == true && (trial["broken_links"] as? [String])?.contains(linker) == true && exists(from + "/anyag/terv.thnode"))
            verify((try await call("move_sheet", ["path": sheet, "folder": from, "dry_run": true]))["error"] != nil)
            let moved = try await call("move_sheet", ["path": sheet, "folder": to])
            let target = try #require(moved["path"] as? String)
            verify(target.hasPrefix(to + "/") && moved["files_copied"] as? Int == 1 && moved["web_pages_copied"] as? Int == 1)
            verify(!exists(from + "/anyag/terv.thnode") && exists(to + "/terv.thnode") && exists(to + "/jegyzet.md") && exists(to + "/oldal.web/index.html"))
            let arrived = try await call("read_sheet", ["path": target, "detail": true])
            verify((arrived["nodes"] as? [[String: Any]])?.contains { $0["web"] as? String == to + "/oldal.web" } == true)
            verify(try store.trashContents(from, user: anna, unlocks: []).count >= 1)
            // Másolás vissza: az eredeti marad.
            let copied = try await call("move_sheet", ["path": target, "folder": from, "copy": true])
            verify((copied["path"] as? String)?.hasPrefix(from + "/") == true && exists(to + "/terv.thnode"))

            // Mappa áthelyezése más projektbe (csomagként), az eredeti a lomtárba.
            let folderMove = try await call("move_folder", ["path": from + "/anyag", "folder": to])
            verify(folderMove["error"] == nil && (folderMove["path"] as? String)?.hasPrefix(to + "/anyag") == true && !exists(from + "/anyag"))
            // A mappa főlapja törölhető: figyelmeztetés, a helyére a mappa következő lapja lép.
            let movedFolder = try #require(folderMove["path"] as? String)
            let mainBefore = try store.sheetPath(movedFolder.split(separator: "/").map(String.init))
            let gone = try await call("delete_sheet", ["path": McpServer.relative(mainBefore)])
            let mainAfter = try store.sheetPath(movedFolder.split(separator: "/").map(String.init))
            verify(gone["warning"] != nil && mainAfter.sheet != nil && mainAfter.sheet != mainBefore.sheet
                    && gone["main_sheet"] as? String == McpServer.relative(mainAfter), "\(gone)")
            // A kikapcsolt célprojektbe semmi nem megy.
            _ = try store.manage(try WorksheetPath([to]), operation: DocumentAction(scope: "project", action: "ai"), user: anna, unlocks: [])
            verify(((try await call("move_sheet", ["path": linker, "folder": to]))["error"] as? String)?.contains("switched off") == true)
        }
        try await movesAcrossProjects()
    }
}

// Az útmutató a Circuit vonalat ajánlja programkód és összetett szerkezetek rajzához (utasítás, `lines` téma).
@Test func mcpGuideRecommendsCircuitLinesForCodeAndComplexDiagrams() {
    let guide: String = McpGuide.text("lines") ?? ""
    #expect(guide.contains("Program code"))
    #expect(guide.contains("bridge"))
    let all: String = McpGuide.text("all") ?? ""
    #expect(all.contains("line: circuit"))
    let intro: String = McpServer.instructions(user: "Anna")
    #expect(intro.contains("USE CIRCUIT BY DEFAULT"))
    #expect(intro.contains("program"))
}

/// A vonalak gráfja (LineGraph.swift): egy doboz vonalai irány szerint és csomóponton át, a dobozok közti vonalak,
/// a legrövidebb utak (mind, ha több egyforma), irány nélkül is.
@Test func lineGraphFindsLinesAndShortestPaths() {
    func box(_ id: String, _ x: Double, _ y: Double) -> Idea { Idea(id: id, text: id.uppercased(), position: Point(x: x, y: y)) }
    let junction = Idea(id: "j", type: "junction", text: "", position: Point(x: 600, y: 300), width: 10, height: 10)
    func line(_ id: String, _ from: String, _ to: String) -> Connection { Connection(id: id, source: from, target: ConnectionTarget(node: to)) }
    // a → b → d, a → c → d (két egyforma út), d → e; a → j → f és j → g (csomópont); h magában; szabad végű vonal.
    var free = line("free", "a", "x")
    free.target = ConnectionTarget(node: nil, point: Point(x: 0, y: 900))
    let sheet = Worksheet(title: "Gráf", nodes: [box("a", 0, 0), box("b", 300, -100), box("c", 300, 100), box("d", 600, 0), box("e", 900, 0),
                                                 junction, box("f", 900, 250), box("g", 900, 350), box("h", 0, 600)],
                          edges: [line("ab", "a", "b"), line("bd", "b", "d"), line("ac", "a", "c"), line("cd", "c", "d"), line("de", "d", "e"),
                                  line("aj", "a", "j"), line("jf", "j", "f"), line("jg", "j", "g"), free])
    func ids(_ lines: [Connection]) -> [String] { lines.map(\.id) }
    // Kimenő, bejövő, mindkettő; a csomóponton át a folytatás is a dobozé.
    #expect(ids(sheet.lines(of: ["a"], direction: .outgoing)) == ["ab", "ac", "aj", "jf", "jg"])
    #expect(ids(sheet.lines(of: ["d"], direction: .incoming)) == ["bd", "cd"])
    #expect(ids(sheet.lines(of: ["d"])) == ["bd", "cd", "de"])
    #expect(ids(sheet.lines(of: ["f"], direction: .incoming)) == ["aj", "jf"])
    #expect(sheet.lines(of: ["h"]).isEmpty)
    // Csak a megadott dobozok közti vonalak: a csomóponton át is, de a máshová vezető ág nélkül.
    #expect(ids(sheet.lines(of: ["a", "b", "d"], between: true)) == ["ab", "bd"])
    #expect(ids(sheet.lines(of: ["a", "f"], between: true)) == ["aj", "jf"])
    // A csomópontos vonal túlsó dobozai.
    let ends = sheet.boxEnds(of: sheet.lines(of: ["a"], direction: .outgoing))
    #expect(ends["aj"]?.to == ["f", "g"] && ends["jf"]?.from == ["a"] && ends["ab"]?.to == ["b"])
    // Legrövidebb utak: két egyforma (a–b–d, a–c–d), tovább e-ig; a csomópont nem lépés.
    let two = sheet.paths(from: "a", to: "e")
    #expect(Set(two.map(\.boxes)) == [["a", "b", "d", "e"], ["a", "c", "d", "e"]] && Set(two.map(\.lines)) == [["ab", "bd", "de"], ["ac", "cd", "de"]])
    #expect(sheet.paths(from: "a", to: "f") == [LinePath(boxes: ["a", "f"], lines: ["aj", "jf"])])
    #expect(sheet.paths(from: "a", to: "e", limit: 1).count == 1)
    // Irány: visszafelé csak irány nélkül; f-ből g-be csak a csomóponton át, irány nélkül.
    #expect(sheet.paths(from: "e", to: "a").isEmpty)
    #expect(sheet.paths(from: "e", to: "a", directed: false).count == 2)
    #expect(sheet.paths(from: "f", to: "g", directed: false) == [LinePath(boxes: ["f", "g"], lines: ["jf", "jg"])])
    // Lépéskorlát, nem összekötött doboz, önmaga.
    #expect(sheet.paths(from: "a", to: "e", maxSteps: 2).isEmpty && sheet.paths(from: "a", to: "h", directed: false).isEmpty && sheet.paths(from: "a", to: "a").isEmpty)
}

/// Az MCP segédeszközei a végponton: find_lines, find_path, connect_boxes (derékszögű, azonnal vezetett vonal; a
/// meglévő vonalat adja vissza; próba mentés nélkül).
@Test func mcpFindsLinesAndPathsAndConnectsBoxes() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-mcp-graph-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    let admin = try #require(try store.user(named: "admin"))
    let key = try store.createNamed(.project, in: [], name: "Gráf", user: admin).parts[0]
    let access = McpAccess(file: root.appendingPathComponent(".mcp.json"))
    let token = try #require(try access.create(user: "admin", label: "író")).secret
    try access.setEnabled(true)

    try await withApp(configure: { app in configure(app, store: store, secureCookies: false) }) { app in
        let browser = try app.testing()
        // A `tool` segéd a `from` mezőt útvonalnak venné: itt doboz, ezért közvetlen hívás.
        func call(_ name: String, _ arguments: [String: Any]) async throws -> [String: Any] {
            let reply = try await rpc(browser, project: key, token: token, "tools/call", ["name": name, "arguments": arguments])
            let result = try #require(reply.json["result"] as? [String: Any])
            let text = try #require((result["content"] as? [[String: Any]])?.first?["text"] as? String)
            if result["isError"] as? Bool == true { return ["error": text] }
            return try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        }
        let created = try await tool(browser, project: key, token: token, "create_sheet", ["folder": "", "title": "Lánc", "layout": "right",
            "nodes": [["id": "a", "text": "Kezdet"], ["id": "b", "text": "Közép", "parent": "a"], ["id": "c", "text": "Vég", "parent": "b"], ["id": "d", "text": "Külön"]]])
        let path = try #require(created["path"] as? String)
        let ids = try #require(created["ids"] as? [String: String])
        let a = try #require(ids["a"]), b = try #require(ids["b"]), c = try #require(ids["c"]), d = try #require(ids["d"])
        func load() throws -> Worksheet { try store.load(try store.sheetPath(path.split(separator: "/").map(String.init)), user: admin) }

        // A doboz vonalai.
        let lines = try await call("find_lines", ["path": path, "boxes": [b]])
        #expect(lines["count"] as? Int == 2 && (lines["other_boxes"] as? [String]) == [a, c].sorted())
        let outgoing = try await call("find_lines", ["path": path, "boxes": [b], "direction": "out"])
        #expect((outgoing["lines"] as? [[String: Any]])?.map { $0["to"] as? String } == [c])
        #expect((try await call("find_lines", ["path": path, "boxes": [a, c], "between": true]))["count"] as? Int == 0)
        #expect((try await call("find_lines", ["path": path, "boxes": ["nincs"]]))["error"] as? String != nil)
        // Fajta szerint (find_objects): minden vonal, minden sima doboz; ismeretlen fajta hiba, üres fajta megjegyzéssel.
        let allLines = try await call("find_objects", ["path": path, "kind": "lines"])
        #expect(allLines["count"] as? Int == 2 && (allLines["lines"] as? [[String: Any]])?.count == 2)
        let allBoxes = try await call("find_objects", ["path": path, "kind": "boxes"])
        #expect(Set((allBoxes["objects"] as? [[String: Any]])?.compactMap { $0["id"] as? String } ?? []) == [a, b, c, d])
        #expect((allBoxes["objects"] as? [[String: Any]])?.first?["text"] as? String == "Kezdet")
        #expect((try await call("find_objects", ["path": path, "kind": "images"]))["count"] as? Int == 0)
        #expect((try await call("find_objects", ["path": path, "kind": "valami"]))["error"] as? String != nil)
        // Út: a → b → c; visszafelé csak irány nélkül; a különálló dobozhoz nincs.
        let route = try await call("find_path", ["path": path, "from": a, "to": c])
        #expect(route["found"] as? Bool == true && route["steps"] as? Int == 2 && ((route["paths"] as? [[String: Any]])?.first?["boxes"] as? [String]) == [a, b, c])
        let back = try await call("find_path", ["path": path, "from": c, "to": a])
        #expect(back["found"] as? Bool == false && (back["note"] as? String)?.contains("directed: false") == true)
        #expect((try await call("find_path", ["path": path, "from": c, "to": a, "directed": false]))["steps"] as? Int == 2)
        #expect((try await call("find_path", ["path": path, "from": a, "to": d]))["found"] as? Bool == false)

        // Összekötés: próba nem ment; utána Circuit vonal felirattal (az útját a szerkesztő számolja); másodszor a meglévőt adja.
        let revision = try load().revision
        let dry = try await call("connect_boxes", ["path": path, "from": c, "to": d, "dry_run": true])
        #expect(try dry["saved"] as? Bool == false && load().revision == revision)
        let made = try await call("connect_boxes", ["path": path, "from": c, "to": d, "label": "tovább"])
        let id = try #require(made["line"] as? String)
        #expect(made["added"] as? Bool == true)
        let edge = try #require(try load().edges.first { $0.id == id })
        #expect(edge.source == c && edge.target.node == d && edge.type == .circuit && edge.label == "tovább" && edge.via == nil)
        let twice = try await call("connect_boxes", ["path": path, "from": d, "to": c])
        #expect(twice["existing"] as? Bool == true && twice["line"] as? String == id && (twice["note"] as? String)?.contains("other direction") == true)
        #expect(try load().edges.count == 3)
        // Egyenes vonal kérhető; hibás doboz és önmaga hiba.
        let straight = try await call("connect_boxes", ["path": path, "from": a, "to": d, "line": "straight"])
        let straightID = straight["line"] as? String
        #expect(try load().edges.first { $0.id == straightID }?.type == .straight)
        #expect((try await call("connect_boxes", ["path": path, "from": a, "to": "nincs"]))["error"] != nil)
        #expect((try await call("connect_boxes", ["path": path, "from": a, "to": a]))["error"] != nil)
        // Most már van út a különálló dobozhoz is.
        #expect((try await call("find_path", ["path": path, "from": a, "to": d]))["steps"] as? Int == 1)
        // Közös törzs vonalanként (bundle_lines `line_bundle`): a read_sheet `bundle`-ként mutatja; "auto" törli.
        #expect((try await call("bundle_lines", ["path": path, "line_bundle": [id: "off"]]))["error"] == nil)
        #expect(try load().edges.first { $0.id == id }?.bundle == false)
        let listed = try #require((try await call("read_sheet", ["path": path]))["links"] as? [[String: Any]])
        #expect(listed.first { $0["id"] as? String == id }?["bundle"] as? String == "off")
        _ = try await call("bundle_lines", ["path": path, "line_bundle": [id: "auto"]])
        #expect(try load().edges.first { $0.id == id }?.bundle == nil)
        #expect((try await call("bundle_lines", ["path": path, "line_bundle": [straightID ?? "": "on"]]))["error"] != nil, "egyenes vonalon nincs törzs")
        #expect((try await call("bundle_lines", ["path": path, "line_bundle": [id: "igen"]]))["error"] != nil)
        // Csomópont a vonalba (hely nélkül): az út közepére kerül, a két fél az eddigi úton marad (kézi vázzal).
        let spots = try load().nodes
        let cBox = try #require(spots.first { $0.id == c }), dBox = try #require(spots.first { $0.id == d })
        let middle = (cBox.position.x + dBox.position.x) / 2
        #expect((try await call("edit_sheet", ["path": path, "update_links": [["id": id, "via": [[middle, cBox.position.y], [middle, dBox.position.y]]]]]))["error"] == nil)
        let whole = try #require(try load().edges.first { $0.id == id })
        let ends = try load().nodes
        func box(_ id: String?) -> Idea? { ends.first { $0.id == id } }
        let drawn = orthoRoute(OrthoBox(box(whole.source), point: .init(x: 0, y: 0)), OrthoBox(box(whole.target.node), point: .init(x: 0, y: 0)), via: whole.viaPoints, ends: whole.viaAt)
        #expect((try await call("edit_sheet", ["path": path, "add_junctions": [["id": "w", "on_line": id]]]))["error"] == nil)
        let after = try load()
        let joint = try #require(after.nodes.first { $0.isJunction })
        let head = try #require(after.edges.first { $0.id == id }), tail = try #require(after.edges.first { $0.source == joint.id })
        #expect(head.target.node == joint.id && tail.target.node == whole.target.node)
        let full = [drawn.from] + drawn.points + [drawn.to]
        #expect(zip(full, full.dropFirst()).contains { a, b in
            (abs(a.x - b.x) < 0.01 && abs(joint.position.x - a.x) < 0.01) || (abs(a.y - b.y) < 0.01 && abs(joint.position.y - a.y) < 0.01) }, "a csomópont az úton")
        let rejoined = (head.via ?? []) + [[joint.position.x, joint.position.y]] + (tail.via ?? [])
        let kept = drawn.points.map { [$0.x, $0.y] }
        #expect(kept.allSatisfy { (point: [Double]) -> Bool in rejoined.contains(point) }, "a két fél az eddigi töréspontokon: \(rejoined) / \(kept)")
    }
}

/// A szerkesztő /ellenőrzés és /vázlat parancsának vizsgálata (/api/inspect): a check_sheet jelentése és a lap vázlata.
@Test func sheetInspectionForEditorCommands() throws {
    func box(_ id: String, _ x: Double, _ y: Double) -> Idea { Idea(id: id, text: "Doboz " + id, position: Point(x: x, y: y)) }
    // a és b egymáson; c magában áll (van vonal a lapon, de hozzá nem fut).
    let sheet = Worksheet(title: "Vizsgálat", nodes: [box("a", 0, 0), box("b", 10, 0), box("c", 600, 0), box("d", 0, 400)],
                          edges: [Connection(id: "ad", source: "a", target: ConnectionTarget(node: "d"))])
    let check = try #require(SheetInspection.answer(sheet, kind: "check").flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
    let problems = (check["issues"] as? [[String: Any]] ?? []).compactMap { $0["problem"] as? String }
    #expect(check["ok"] as? Bool == false && problems.contains("overlap") && problems.contains("isolated"))
    let outline = try #require(SheetInspection.answer(sheet, kind: "outline").flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
    #expect((outline["text"] as? String)?.contains("Doboz c") == true)
    #expect(SheetInspection.answer(sheet, kind: "other") == nil)
}

/// Egymásra tett dobozok (2026-12-14): az MCP-vel nagyobb dobozra tett kisebb doboz a nagyobb tartalma lesz, és a meglévő
/// dobozok fölé tett nagyobb doboz is befogja őket – mint a szerkesztőben a ráhúzás (McpContain).
@Test func mcpOverlappingBoxesBecomeContainerContent() throws {
    let big = Idea(id: "big", text: "Nagy", position: Point(x: 0, y: 0), width: 600, height: 400)
    let small = Idea(id: "small", text: "Kicsi", position: Point(x: 900, y: 0))
    let before = Worksheet(title: "Befoglalás", nodes: [big, small])
    // A kis dobozt a nagyra teszi.
    var sheet = before
    sheet.nodes[1].position = Point(x: 100, y: 50)
    let moves = McpContain.adopt(&sheet, before: before)
    #expect(moves == [McpContain.Move(box: "small", container: "big")])
    #expect(sheet.nodes[1].parent == "big" && sheet.nodes[0].container == true)
    // A nagy dobozt teszi a kicsire (a kicsi nem mozdul): azt is befogja.
    var covered = Worksheet(title: "Befoglalás", nodes: [Idea(id: "big", text: "Nagy", position: Point(x: 2000, y: 0), width: 600, height: 400), small])
    let start = covered
    covered.nodes[0].position = Point(x: 900, y: 0)
    #expect(McpContain.adopt(&covered, before: start) == [McpContain.Move(box: "small", container: "big")])
    // Változatlan lap: nincs teendő; csak félig sem átfedő doboz kívül marad.
    var same = before
    #expect(McpContain.adopt(&same, before: before).isEmpty)
    var edge = before
    edge.nodes[1].position = Point(x: 350, y: 0)
    #expect(McpContain.adopt(&edge, before: before).isEmpty && edge.nodes[1].parent == nil)
    // Konténeren belül a kisebb testvérdobozra tett doboz abba kerül; a saját konténerében maradó nem mozdul.
    var inner = Idea(id: "inner", text: "Belső", position: Point(x: -150, y: 0), width: 260, height: 200)
    inner.parent = "big"
    var item = Idea(id: "item", text: "Elem", position: Point(x: 150, y: 0), width: 120, height: 60)
    item.parent = "big"
    var holder = big
    holder.container = true
    let nested = Worksheet(title: "Befoglalás", nodes: [holder, inner, item])
    var moved = nested
    moved.nodes[2].position = Point(x: -150, y: 20)
    #expect(McpContain.adopt(&moved, before: nested) == [McpContain.Move(box: "item", container: "inner")])
    var shifted = nested
    shifted.nodes[2].position = Point(x: 160, y: 30)
    #expect(McpContain.adopt(&shifted, before: nested).isEmpty)
    // Kiemelt doboz nem kerül át.
    var raised = before
    raised.nodes[1].elevated = true
    let raisedStart = raised
    raised.nodes[1].position = Point(x: 100, y: 50)
    #expect(McpContain.adopt(&raised, before: raisedStart).isEmpty)
}
