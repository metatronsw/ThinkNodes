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
