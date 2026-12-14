import Foundation
import Testing
@testable import ThinkNodes
@testable import ThinkRender

// A Circuit vonalak közös törzse és felirata (LineBundles.swift, OrthoLine.swift; a szerkesztő párja: geometry.js).
// A vezetés a böngészőben fut (route-core.js, circuit-core.js), annak tesztjei: Tests/Editor/circuit-*.mjs.

// Közös törzs egyszeri rajzolása: a gazda (a leghosszabb út) teljes, a többi az elágazástól (geometry.js orthoTrunks
// párja; ugyanezek az esetek: Tests/Editor/wires.mjs).
@Test func trunkBranchesOfSharedPrefixes() {
    func path(_ points: [(Double, Double)]) -> [Point] { points.map { Point(x: $0.0, y: $0.1) } }
    let branches = orthoTrunks([path([(0, 0), (100, 0), (100, 50)]), path([(0, 0), (100, 0), (100, -300)]), path([(0, 0), (100, 0), (300, 0)])])
    #expect(branches[0] == path([(100, 0), (100, 50)]))
    #expect(branches[1] == nil)
    #expect(branches[2] == path([(100, 0), (300, 0)]))
    // Egy irányban mennek tovább: a rövidebb szakasz végétől.
    #expect(orthoTrunks([path([(0, 0), (100, 0), (100, 500)]), path([(0, 0), (60, 0), (60, 90)])]) == [nil, path([(60, 0), (60, 90)])])
    // Közös szakasz nélkül, vagy ha a vonal a másik útján ér véget, nincs vágás.
    #expect(orthoTrunks([path([(0, 0), (0, 500)]), path([(0, 0), (90, 0)])]) == [nil, nil])
    #expect(orthoTrunks([path([(0, 0), (100, 0), (100, 500)]), path([(0, 0), (100, 0)])]) == [nil, nil])
}

// A köteg tagjának felirata az elágazás után (geometry.js labelStretch párja; ugyanezek: Tests/Editor/wires.mjs).
@Test func labelStretchSkipsTheTrunk() {
    func path(_ points: [(Double, Double)]) -> [Point] { points.map { Point(x: $0.0, y: $0.1) } }
    let host = path([(0, 0), (400, 0), (400, 60)])
    #expect(labelStretch(host, forks: path([(100, 0), (300, 0)]), atSource: true) == path([(300, 0), (400, 0), (400, 60)]))
    #expect(labelStretch(host, forks: path([(100, 0), (300, 0)]), atSource: false) == path([(0, 0), (100, 0)]))
    #expect(labelStretch(host, forks: path([(400, 60)]), atSource: true) == host)
    #expect(labelStretch(host, forks: [], atSource: true) == host)
}

// A felirat a leghosszabb hídmentes darabon (geometry.js labelPiece párja; ugyanezek: Tests/Editor/wires.mjs).
@Test func labelPieceAvoidsHops() {
    func path(_ points: [(Double, Double)]) -> [Point] { points.map { Point(x: $0.0, y: $0.1) } }
    let road = path([(0, 0), (300, 0), (300, 120)])
    let one = labelPiece(road, hops: path([(150, 0)]), radius: 6)
    #expect(one.p == Point(x: 0, y: 0) && one.q == Point(x: 144, y: 0) && one.length == 144)
    let other = labelPiece(road, hops: path([(100, 0)]), radius: 6)
    #expect(other.p == Point(x: 106, y: 0) && other.q == Point(x: 300, y: 0) && other.length == 194)
    let back = labelPiece(road.reversed(), hops: path([(100, 0), (250, 0)]), radius: 6)
    #expect(back.p == Point(x: 244, y: 0) && back.q == Point(x: 106, y: 0) && back.length == 138)
    #expect(labelPiece(road, hops: [], radius: 6).length == 300)
}

/// A kötegek szabálya (kézi és automatikus) egyezzen a szerkesztőével: közös próbalap a Tests/Fixtures/bundles.json
/// (Tests/Editor/wires.mjs írja: --write; Public/geometry.js lineBundles).
@Test func lineBundlesMatchSharedFixture() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/bundles.json")
    // A köteg jele helyett a fajtája (tail / out / in / kézi) és a csoportja (a legkisebb tagazonosító): a jelben a
    // kinézet kódolása a két oldalon eltér.
    struct Bundle: Decodable, Equatable { let id: String; let kind: String; let group: String; let hub: String; let atSource: Bool; var tail: Bool? }
    struct Case: Decodable { let nodes: [Idea]; let edges: [Connection]; let bundles: [Bundle] }
    let item = try JSONDecoder().decode(Case.self, from: Data(contentsOf: fixture))
    func bundles(_ edges: [Connection]) -> [Bundle] {
        let found = Worksheet(title: "Kötegek", nodes: item.nodes, edges: edges).lineBundles()
        var first: [String: String] = [:]
        for (id, bundle) in found where first[bundle.key].map({ id < $0 }) ?? true { first[bundle.key] = id }
        func kind(_ key: String) -> String { ["tail", "out", "in"].first { key.hasSuffix("|" + $0) } ?? "" }
        return found.map { Bundle(id: $0.key, kind: kind($0.value.key), group: first[$0.value.key]!, hub: $0.value.hub, atSource: $0.value.atSource, tail: $0.value.tail ? true : nil) }
            .sorted { $0.id < $1.id }
    }
    let found = bundles(item.edges)
    #expect(found.count == item.bundles.count)
    #expect(found == item.bundles.sorted { $0.id < $1.id })
    // A küszöb alatt csak az összefogott doboz és a saját törzsű vonal (`bundle: true`) kötegel (és a Circuit vonal
    // rövid törzse, `tail`); a kikapcsolt sosem.
    let own = Set(item.edges.filter { $0.bundle == true }.map(\.id)), off = Set(item.edges.filter { $0.bundle == false }.map(\.id))
    #expect(found.contains { $0.hub != "n7" && $0.tail == nil && !own.contains($0.id) })
    // Automatikus köteg csak a dobozon, amelyből 10-nél több vonal indul (döntés 2026-12-14).
    var leaving: [String: Int] = [:]
    for edge in item.edges where edge.type == .circuit && !edge.isManualRoute && edge.bundle == nil && edge.source != edge.target.node {
        if let source = edge.source { leaving[source, default: 0] += 1 }
    }
    #expect(Worksheet.autoBundleFrom == 11)
    #expect(found.filter { $0.hub != "n7" && $0.tail == nil && !own.contains($0.id) }.allSatisfy { leaving[$0.hub, default: 0] >= Worksheet.autoBundleFrom })
    let few = bundles(item.edges.filter { leaving[$0.source ?? "", default: 0] < Worksheet.autoBundleFrom })
    #expect(!few.isEmpty && few.allSatisfy { $0.hub == "n7" || own.contains($0.id) || $0.tail == true } && few.contains { own.contains($0.id) })
    #expect(few.contains { $0.tail == true })
    #expect(!off.isEmpty && !found.contains { off.contains($0.id) })
    // Circuit vonal (docs/oldal-kozep-torzs-plan.md): a célnál csak rövid törzs (`tail`), hosszú köteg nem; a szabad
    // helyre vagy horgonyra kötött és a kézi vonal kimarad belőle.
    let byID = Dictionary(uniqueKeysWithValues: item.edges.map { ($0.id, $0) })
    let circuitIn = found.filter { byID[$0.id]?.type == .circuit && !$0.atSource }
    #expect(!circuitIn.isEmpty && circuitIn.allSatisfy { $0.tail == true && $0.kind == "tail" })
    let exempt = item.edges.filter { $0.type == .circuit && ($0.target.at != nil || $0.target.anchor != nil || $0.isManualRoute) }.map(\.id)
    #expect(!exempt.isEmpty && !found.contains { exempt.contains($0.id) && $0.tail == true })
}

@Test func forkPointsOfSharedPrefixes() {
    func path(_ points: [(Double, Double)]) -> [Point] { points.map { Point(x: $0.0, y: $0.1) } }
    let forks = orthoForks([path([(0, 0), (50, 0), (50, -80), (200, -80)]), path([(0, 0), (200, 0)]), path([(0, 0), (50, 0), (50, 80), (200, 80)]),
                            path([(0, 0), (50, 0), (50, -80), (120, -80), (120, -160), (200, -160)])])
    #expect(forks[0] == [Point(x: 50, y: 0), Point(x: 120, y: -80)])
    #expect(forks[1] == [Point(x: 50, y: 0)])
    #expect(forks[2] == [Point(x: 50, y: 0)])
    #expect(forks[3] == [Point(x: 120, y: -80), Point(x: 50, y: 0)])
}
