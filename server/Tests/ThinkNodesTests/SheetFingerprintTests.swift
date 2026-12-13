import Foundation
import Testing
@testable import ThinkRender

// Szinkronellenőrzés: a lap tartalmának ujjlenyomata (SheetFingerprint.swift; docs/szinkron-modositasok-plan.md, 8. fázis).
// A közös esetek (Tests/Fixtures/sheet-print.json, előállítja a JS megvalósítás: Tests/Fixtures/sheet-print.mjs) a
// kliensoldali párral (Public/sheet-patch.js, Tests/Editor/sheet-print.mjs) egyezően.

private struct PrintFixture: Decodable {
    struct Canonical: Decodable { let name: String; let json: String; let canonical: String }
    struct Hash: Decodable { let text: String; let hash: UInt32 }
    struct Sheet: Decodable { let name: String; let code: UInt32; let header: UInt32; let order: UInt32; let nodes: [String: UInt32]; let edges: [String: UInt32] }
    let canonical: [Canonical]
    let hashes: [Hash]
    let sheets: [Sheet]
}

private struct PrintCase: Decodable {
    let name: String
    let before: Worksheet
    let after: Worksheet
}

private func fixture<Value: Decodable>(_ name: String, as type: Value.Type) throws -> Value {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/" + name)
    return try JSONDecoder().decode(type, from: Data(contentsOf: url))
}

/// A kanonikus alak és az FNV-1a kód a JS megvalósításéval egyezik.
@Test func fingerprintCanonicalFormMatchesSharedFixtures() throws {
    let shared = try fixture("sheet-print.json", as: PrintFixture.self)
    #expect(shared.canonical.count >= 10)
    for item in shared.canonical {
        #expect(String(decoding: SheetFingerprint.canonical(Data(item.json.utf8)), as: UTF8.self) == item.canonical, "\(item.name)")
    }
    for item in shared.hashes { #expect(SheetFingerprint.hash(Array(item.text.utf8)) == item.hash, "\(item.text)") }
    // A JSONEncoder saját kimenetén (a `/` kódolva megy, az ékezetes betű nem): ugyanaz az alak.
    struct Sample: Encodable { let text: String; let size: Double; let none: String? }
    let encoded = try JSONEncoder().encode(Sample(text: "a/b \"é\"\n", size: 176, none: nil))
    #expect(String(decoding: SheetFingerprint.canonical(encoded), as: UTF8.self) == "{\"size\":176000,\"text\":\"a/b \"é\"\n\"}")
}

/// A lapok kódja (és objektumonként a dobozoké, vonalaké) a JS által számolttal egyezik.
@Test func fingerprintMatchesSharedSheets() throws {
    let shared = try fixture("sheet-print.json", as: PrintFixture.self)
    let cases = try fixture("sheet-patch.json", as: [PrintCase].self)
    let expected = Dictionary(shared.sheets.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    #expect(expected.count == cases.count * 2)
    let encoder = JSONEncoder()
    for item in cases {
        for (side, sheet) in [("before", item.before), ("after", item.after)] {
            let want = try #require(expected["\(item.name) / \(side)"])
            for node in sheet.nodes {
                #expect(SheetFingerprint.code("n", node, encoder) == want.nodes[node.id], "\(item.name) / \(side): \(node.id) doboz")
            }
            for edge in sheet.edges {
                #expect(SheetFingerprint.code("e", edge, encoder) == want.edges[edge.id], "\(item.name) / \(side): \(edge.id) vonal")
            }
            #expect(SheetFingerprint.code("s", SheetHeader(sheet), encoder) == want.header, "\(item.name) / \(side): a lap mezői")
            #expect(SheetFingerprint.order(sheet) == want.order, "\(item.name) / \(side): sorrend")
            #expect(SheetFingerprint(sheet).code == want.code, "\(item.name) / \(side): a lap kódja")
        }
    }
}

/// A különbségből frissített ujjlenyomat a teljes újraszámolással egyezik (oda és vissza is).
@Test func fingerprintFollowsPatches() throws {
    let cases = try fixture("sheet-patch.json", as: [PrintCase].self)
    for item in cases {
        var after = item.after
        after.revision = item.before.revision + 1
        var print = SheetFingerprint(item.before)
        #expect(print.revision == item.before.revision)
        print.apply(WorksheetPatch.between(item.before, after), result: after)
        #expect(print == SheetFingerprint(after), "\(item.name): előre")
        var back = item.before
        back.revision = after.revision + 1
        print.apply(WorksheetPatch.between(after, back), result: back)
        #expect(print == SheetFingerprint(back), "\(item.name): vissza")
        #expect(print.code == SheetFingerprint(item.before).code, "\(item.name): a sorszám nem része a kódnak")
    }
    // A sorrend és a tartalom is számít.
    func box(_ id: String, _ x: Double = 0) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: 0)) }
    let sheet = Worksheet(title: "Lap", nodes: [box("a"), box("b")])
    #expect(SheetFingerprint(sheet).code != SheetFingerprint(Worksheet(title: "Lap", nodes: [box("b"), box("a")])).code)
    #expect(SheetFingerprint(sheet).code != SheetFingerprint(Worksheet(title: "Lap", nodes: [box("a"), box("b", 0.5)])).code)
    #expect(SheetFingerprint(sheet).code == SheetFingerprint(Worksheet(title: "Lap", nodes: [box("a"), box("b", 0.0001)])).code)
    #expect(SheetFingerprint(sheet).code != SheetFingerprint(Worksheet(title: "Más", nodes: [box("a"), box("b")])).code)
}
