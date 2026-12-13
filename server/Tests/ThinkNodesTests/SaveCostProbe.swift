import Foundation
import Testing
import VaporTesting
@testable import ThinkNodes
@testable import ThinkCore
@testable import ThinkRender

// Mérés (nem ellenőrzés): mi viszi az időt egy különbség-mentésben az 1000 dobozos lapon (`COST …` sorok). Csak kérésre
// fut: `THINKNODES_COST_PROBE=1` és a `saveCostProbe` szűrő (PERF.md; a helyi `projects/test/perf/doboz-1000` lap kell hozzá).
// A szerver saját szakaszidejeit a `THINKNODES_SAVE_LOG=1` írja ki (SaveTrace).
@Test(.enabled(if: ProcessInfo.processInfo.environment["THINKNODES_COST_PROBE"] != nil)) func saveCostProbe() throws {
    let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("projects/test/perf/doboz-1000.thnode")
    let big = try Worksheet.decodeFile(Data(contentsOf: source))
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-cost-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    store.liveIdle = 3600
    let live = Collaboration(store: store)
    let user = User(name: "anna", role: .admin, passwordHash: "")
    let path = try WorksheetPath(["koltseg"])
    var sheet = try store.open(path, user: user)
    sheet.nodes = big.nodes; sheet.edges = big.edges
    sheet = try live.update(path, sheet: sheet, user: user, client: nil)
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    _ = try live.presence(path, user: user, client: "a", action: "poll", node: nil, since: nil, loop: loop, editing: true)
    func time(_ name: String, _ count: Int = 20, _ body: () throws -> Void) rethrows {
        let start = ContinuousClock.now
        for _ in 0..<count { try body() }
        let d = start.duration(to: .now)
        let ms = (Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15) / Double(count)
        print("COST \(name): \(String(format: "%.2f", ms)) ms")
    }
    var current = try store.load(path, user: user)
    try time("teljes mentés (live.patch)") {
        var edited = current
        edited.nodes[5].position.x += 16
        var patch = WorksheetPatch.between(current, edited)
        patch.id = UUID().uuidString; patch.base = current.revision
        _ = try live.patch(path, patch: patch, user: user, client: "a")
        current = try store.load(path, user: user)
    }
    try time("jelenlét (poll)") { _ = try live.presence(path, user: user, client: "a", action: "poll", node: nil, since: nil, loop: loop, editing: true) }
    try time("store.load") { _ = try store.load(path, user: user) }
    try time("store.access") { _ = try store.access(path, sheet: current, user: user) }
    try time("validate") { try current.validate() }
    let one = ChangedObjects(nodes: [current.nodes[7].id])
    print("COST lap: \(current.nodes.count) doboz, \(current.edges.count) vonal")
    try time("validate(changedOnly: 1 doboz)") { try current.validate(changedOnly: one) }
    time("between(among: 1 doboz)") { var m = current; m.nodes[7].position.x += 1; _ = WorksheetPatch.between(current, m, among: one) }
    time("Set(nodes.map id) + Set(edges.map id)") { _ = Set(current.nodes.map(\.id)); _ = Set(current.edges.map(\.id)) }
    time("byID szótár") { _ = Dictionary(uniqueKeysWithValues: current.nodes.map { ($0.id, $0) }) }
    try time("csak a mentés (előkészített különbséggel)") {
        var edited = current
        edited.nodes[5].position.x += 16
        var patch = WorksheetPatch.between(current, edited, among: ChangedObjects(nodes: [current.nodes[5].id]))
        patch.id = UUID().uuidString; patch.base = current.revision
        let outcome = try live.patch(path, patch: patch, user: user, client: "a")
        current = outcome.patches!.last!.applied(to: current); current.revision = outcome.revision
    }
    try time("syncInstances") { var copy = current; try copy.syncInstances(from: current) }
    try time("repairAppearance") { var copy = current; copy.repairAppearance() }
    var moved = current
    moved.nodes[7].position.x += 16
    time("WorksheetPatch.between") { _ = WorksheetPatch.between(current, moved) }
    let small = WorksheetPatch.between(current, moved)
    time("patch.applied") { _ = small.applied(to: current) }
    time("szótárak (nodes, edges)") {
        _ = Dictionary(current.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        _ = Dictionary(current.edges.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
    time("linkek ellenőrzése") { for node in current.nodes { if let link = node.link, !link.isValid { _ = link } } }
    time("webSnapshots") { _ = Collaboration.webSnapshots(current) }
    time("lap == lap") { _ = current == moved }
    var prints = SheetFingerprint(current)
    time("ujjlenyomat: teljes", 5) { _ = SheetFingerprint(current) }
    time("ujjlenyomat: apply") { prints.apply(small, result: moved) }
    time("patchFrame") { _ = Collaboration.patchFrame(small) }
    try time("store.update (szoba nélkül, teljes írás)", 5) {
        var edited = try store.load(path, user: user)
        edited.nodes[9].position.x += 16
        _ = try store.update(path, worksheet: edited, user: user)
    }
}
