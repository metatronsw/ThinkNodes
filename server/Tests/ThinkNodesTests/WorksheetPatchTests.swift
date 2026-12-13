import Foundation
import Testing
@testable import ThinkRender

// Lapok különbsége és alkalmazása (WorksheetPatch.swift; docs/szinkron-modositasok-plan.md, 1. fázis).

private struct PatchCase: Decodable {
    let name: String
    let before: Worksheet
    let after: Worksheet
    let patch: WorksheetPatch
}

private func patchCases() throws -> [PatchCase] {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/sheet-patch.json")
    return try JSONDecoder().decode([PatchCase].self, from: Data(contentsOf: fixture))
}

/// Közös esetek: Tests/Fixtures/sheet-patch.json (kliensoldali párja: Tests/Editor/sheet-patch.mjs).
@Test func worksheetPatchMatchesSharedFixtures() throws {
    let cases = try patchCases()
    #expect(cases.count >= 16)
    for item in cases {
        #expect(throws: Never.self, "\(item.name): érvénytelen lap az esetben") { try item.before.validate(); try item.after.validate() }
        let patch = WorksheetPatch.between(item.before, item.after)
        #expect(patch == item.patch, "\(item.name): a különbség eltér")
        #expect(item.patch.applied(to: item.before) == item.after, "\(item.name): az alkalmazott lap eltér")
        #expect(patch.isEmpty == (item.name == "nincs változás"), "\(item.name): üres-e")
        // Visszafelé is: az `after`-ból a `before` előáll.
        #expect(WorksheetPatch.between(item.after, item.before).applied(to: item.after) == item.before, "\(item.name): visszafelé")
    }
}

/// A vezetéken: az üres listák kimaradnak, a kísérő mezők (azonosító, sorszámok) megmaradnak, a kódolás oda-vissza egyezik.
@Test func worksheetPatchCoding() throws {
    let cases = try patchCases()
    #expect(String(decoding: try JSONEncoder().encode(WorksheetPatch()), as: UTF8.self) == "{}")
    for item in cases {
        var patch = item.patch
        patch.id = "k-1"; patch.base = 7; patch.from = 7; patch.rev = 8
        let data = try JSONEncoder().encode(patch)
        #expect(try JSONDecoder().decode(WorksheetPatch.self, from: data) == patch, "\(item.name)")
    }
    // Egy doboz elmozdítása csak azt a dobozt viszi (rövid mezőnevekkel), más kulcs nincs a keretben.
    let moved = try #require(cases.first { $0.name == "egy doboz elmozdult" })
    let object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(moved.patch)) as? [String: Any])
    #expect(Array(object.keys) == ["nodes"])
    let node = try #require((object["nodes"] as? [[String: Any]])?.first)
    #expect(node["id"] as? String == "b" && node["pos"] != nil && node["w"] != nil)
    // A lap mezői: a háttér és a rács a lapfájl mezőneveivel megy.
    let header = try #require(cases.first { $0.name == "a lap címe és háttere" })
    let sheet = try #require((try JSONSerialization.jsonObject(with: JSONEncoder().encode(header.patch)) as? [String: Any])?["sheet"] as? [String: Any])
    #expect(sheet["title"] as? String == "Új cím" && sheet["background"] as? String == "#101820" && sheet["gridStep"] as? Double == 32)
}

/// Sorrend és határesetek: a közben más által hozzáadott elem a végén marad, a hiányzó törlendő kimarad, a sorszám nem változik.
@Test func worksheetPatchOrderAndEdges() throws {
    func box(_ id: String, _ text: String = "") -> Idea { Idea(id: id, text: text, position: Point(x: 0, y: 0)) }
    var sheet = Worksheet(title: "Lap", nodes: [box("a"), box("b"), box("x")])
    sheet.revision = 3
    sheet.creator = "admin"
    var patch = WorksheetPatch()
    patch.nodes = [box("a", "új"), box("n")]
    patch.removedNodes = ["nincs"]
    patch.nodeOrder = ["b", "a"]
    var header = SheetHeader(sheet)
    header.title = "Más"
    patch.sheet = header
    let next = patch.applied(to: sheet)
    #expect(next.nodes.map(\.id) == ["b", "a", "x", "n"])
    #expect(next.nodes[1].text == "új" && next.title == "Más" && next.revision == 3 && next.creator == "admin")
    #expect(patch.touchedNodes == ["a", "n", "nincs"] && patch.touchedEdges.isEmpty && !patch.isEmpty)
    // A sorszám, a létrehozó és a visszaállítási sorszám nem része a különbségnek.
    var later = sheet
    later.revision = 9
    later.creator = "más"
    later.resetRevision = 5
    #expect(WorksheetPatch.between(sheet, later).isEmpty)
    // Ami törölt és módosított is: módosított, új elemként a végére.
    var both = WorksheetPatch()
    both.nodes = [box("a", "vissza")]
    both.removedNodes = ["a"]
    #expect(both.applied(to: sheet).nodes.map(\.id) == ["b", "x", "a"])
}

/// A szűkített (csak az érintett objektumokra futó) összevetés és ellenőrzés a teljessel egyezik: a közös eseteken, és
/// szándékosan elrontott lapokon is (a szűkített ellenőrzés pontosan akkor hibázik, amikor a teljes).
@Test func scopedDiffAndValidationMatchFull() throws {
    for item in try patchCases() {
        let scope = item.patch.touched
        #expect(WorksheetPatch.between(item.before, item.after, among: scope) == item.patch, "\(item.name): a szűkített különbség eltér")
        #expect(throws: Never.self, "\(item.name): a szűkített ellenőrzés hibázott") { try item.after.validate(changedOnly: scope) }
        // Visszafelé is.
        let back = WorksheetPatch.between(item.after, item.before)
        #expect(WorksheetPatch.between(item.after, item.before, among: back.touched) == back, "\(item.name): visszafelé")
    }
    var base = Worksheet(title: "Szűkített")
    base.nodes = (0..<8).map { Idea(id: "n\($0)", text: "Doboz \($0)", position: Point(x: Double($0) * 200, y: 0)) }
    base.nodes[1].parent = "n0"
    base.nodes[2].parent = "n1"
    base.edges = [Connection(id: "e0", source: "n3", target: ConnectionTarget(node: "n4")),
                  Connection(id: "e1", source: "n4", target: ConnectionTarget(node: "n5"))]
    try base.validate()
    let broken: [(name: String, change: (inout Worksheet) -> Void)] = [
        ("vonal végén törölt doboz", { $0.nodes.removeAll { $0.id == "n4" } }),
        ("törölt szülő", { $0.nodes.removeAll { $0.id == "n0" } }),
        ("ismeretlen szülő", { $0.nodes[6].parent = "nincs" }),
        ("szülőkör", { $0.nodes[0].parent = "n2" }),
        ("érvénytelen méret", { $0.nodes[7].width = -4 }),
        ("ismétlődő azonosító", { $0.nodes.append($0.nodes[7]) }),
        ("ismétlődő útvonal", { $0.edges.append(Connection(id: "e2", source: "n3", target: ConnectionTarget(node: "n4"))) }),
        ("ismétlődő vonalazonosító", { $0.edges.append(Connection(id: "e1", source: "n6", target: ConnectionTarget(node: "n7"))) }),
        ("önmagába kötött vonal", { $0.edges[1] = Connection(id: "e1", source: "n4", target: ConnectionTarget(node: "n4")) }),
        ("érvénytelen vonalvastagság", { $0.edges[0].size = 9 }),
        ("ismeretlen dobozra kötött vonal", { $0.edges[0] = Connection(id: "e0", source: "n3", target: ConnectionTarget(node: "nincs")) }),
        ("üres cím", { $0.title = " " }),
    ]
    for item in broken {
        var changed = base
        item.change(&changed)
        let scope = WorksheetPatch.between(base, changed).touched
        #expect(throws: (any Error).self, "\(item.name): a teljes ellenőrzés elfogadta") { try changed.validate() }
        #expect(throws: (any Error).self, "\(item.name): a szűkített ellenőrzés elfogadta") { try changed.validate(changedOnly: scope) }
    }
    // Érvényes változások: a szűkített különbség a teljessel egyezik (áthelyezés, törlés, új elem, sorrend).
    let valid: [(inout Worksheet) -> Void] = [
        { $0.nodes[5].position = Point(x: 1, y: 2) },
        { $0.nodes.removeAll { $0.id == "n7" } },
        { $0.nodes.append(Idea(id: "uj", position: Point(x: 0, y: 400))) },
        { $0.nodes.swapAt(6, 7) },
        { $0.edges.removeAll { $0.id == "e1" }; $0.nodes[6].text = "Más" },
        { $0.edges.swapAt(0, 1) },
        { $0.title = "Új cím" },
    ]
    for change in valid {
        var changed = base
        change(&changed)
        let full = WorksheetPatch.between(base, changed)
        #expect(WorksheetPatch.between(base, changed, among: full.touched) == full)
        #expect(throws: Never.self) { try changed.validate(changedOnly: full.touched) }
        #expect(full.applied(to: base) == changed)
    }
}
