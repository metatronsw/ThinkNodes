import Foundation
import Testing
@testable import ThinkNodes
@testable import ThinkRender

// Derékszögű vonalak automatikus vezetése (LineRouting.swift, docs/vonalvezetes-plan.md 3. szakasz).

private func box(_ id: String, _ x: Double, _ y: Double, _ w: Double = 140, _ h: Double = 80, parent: String? = nil) -> RouteObstacle {
    RouteObstacle(id: id, x0: x - w / 2, y0: y - h / 2, x1: x + w / 2, y1: y + h / 2, parent: parent)
}
private func centre(_ o: RouteObstacle) -> Point { Point(x: (o.x0 + o.x1) / 2, y: (o.y0 + o.y1) / 2) }
private func link(_ id: String, _ a: RouteObstacle, _ b: RouteObstacle) -> RouteLine {
    RouteLine(id: id, source: RouteEnd(node: a.id, centre: centre(a)), target: RouteEnd(node: b.id, centre: centre(b)))
}
/// A rajzolt út (a rajzoló szerint): a két vég a dobozok oldalán, köztük a töréspontok.
private func drawn(_ line: RouteLine, _ via: [Point], _ boxes: [RouteObstacle]) -> [Point] {
    func ortho(_ end: RouteEnd) -> OrthoBox {
        guard let node = end.node, let o = boxes.first(where: { $0.id == node }), !o.dot, !end.pinned else { return OrthoBox(x: end.centre.x, y: end.centre.y) }
        return OrthoBox(x: (o.x0 + o.x1) / 2, y: (o.y0 + o.y1) / 2, w: (o.x1 - o.x0) / 2, h: (o.y1 - o.y0) / 2)
    }
    let route = orthoRoute(ortho(line.source), ortho(line.target), via: via)
    return [route.from] + route.points + [route.to]
}
private func crosses(_ path: [Point], _ o: RouteObstacle) -> Bool {
    zip(path, path.dropFirst()).contains { a, b in
        max(a.x, b.x) > o.x0 + 0.5 && min(a.x, b.x) < o.x1 - 0.5 && max(a.y, b.y) > o.y0 + 0.5 && min(a.y, b.y) < o.y1 - 0.5
    }
}
private func orthogonal(_ path: [Point]) -> Bool {
    zip(path, path.dropFirst()).allSatisfy { abs($0.x - $1.x) < 0.01 || abs($0.y - $1.y) < 0.01 }
}
/// Két út valódi kereszteződéseinek száma (egy vízszintes és egy függőleges szakasz belső metszése).
private func crossings(_ p: [Point], _ q: [Point]) -> Int {
    var count = 0
    for (a, b) in zip(p, p.dropFirst()) { for (c, d) in zip(q, q.dropFirst()) {
        let (h0, h1, v0, v1): (Point, Point, Point, Point)
        if abs(a.y - b.y) < 0.01 && abs(c.x - d.x) < 0.01 { (h0, h1, v0, v1) = (a, b, c, d) }
        else if abs(a.x - b.x) < 0.01 && abs(c.y - d.y) < 0.01 { (h0, h1, v0, v1) = (c, d, a, b) }
        else { continue }
        if v0.x > min(h0.x, h1.x) + 0.01 && v0.x < max(h0.x, h1.x) - 0.01 && h0.y > min(v0.y, v1.y) + 0.01 && h0.y < max(v0.y, v1.y) - 0.01 { count += 1 }
    } }
    return count
}

/// Van-e a két útnak egymásra futó (azonos sávban átfedő) szakasza.
private func overlapping(_ p: [Point], _ q: [Point]) -> Bool {
    for (a1, b1) in zip(p, p.dropFirst()) { for (a2, b2) in zip(q, q.dropFirst()) {
        let level1 = abs(a1.y - b1.y) < 0.01, level2 = abs(a2.y - b2.y) < 0.01
        let upright1 = abs(a1.x - b1.x) < 0.01, upright2 = abs(a2.x - b2.x) < 0.01
        if level1 && level2 && abs(a1.y - a2.y) < 2 {
            let from: Double = max(min(a1.x, b1.x), min(a2.x, b2.x)), to: Double = min(max(a1.x, b1.x), max(a2.x, b2.x))
            if to - from > 1 { return true }
        }
        if upright1 && upright2 && abs(a1.x - a2.x) < 2 {
            let from: Double = max(min(a1.y, b1.y), min(a2.y, b2.y)), to: Double = min(max(a1.y, b1.y), max(a2.y, b2.y))
            if to - from > 1 { return true }
        }
    } }
    return false
}

@Test func routeGoesAroundTheBoxInTheWay() {
    let a = box("a", -300, 0), b = box("b", 300, 0), c = box("c", 0, 0, 120, 200)
    let line = link("l", a, b)
    let result = routeLines(obstacles: [a, b, c], lines: [line])
    let via = result.via["l"] ?? []
    #expect(result.blocked.isEmpty && via.count >= 2)
    let path = drawn(line, via, [a, b, c])
    #expect(orthogonal(path), "\(path)")
    #expect(!crosses(path, c) && !crosses(Array(path.dropFirst()), a) && !crosses(Array(path.dropLast()), b), "\(path)")
}

@Test func straightLineBetweenFacingBoxes() {
    let a = box("a", -300, 0), b = box("b", 300, 20)
    let line = link("l", a, b)
    let via = routeLines(obstacles: [a, b], lines: [line]).via["l"] ?? []
    let path = drawn(line, via, [a, b])
    #expect(orthogonal(path) && Set(path.map(\.y)).count == 1, "\(path)")
}

@Test func parallelLinesRunSideBySide() {
    let a = box("a", -300, 0), b = box("b", 300, 0), c = box("c", 0, 0, 120, 200)
    let lines = [link("l1", a, b), link("l2", a, b), link("l3", a, b)]
    let result = routeLines(obstacles: [a, b, c], lines: lines)
    let paths = lines.map { drawn($0, result.via[$0.id] ?? [], [a, b, c]) }
    for path in paths { #expect(orthogonal(path) && !crosses(path, c), "\(path)") }
    // A csatlakozási pontok a doboz oldalán szétosztva, a vonalak nem fedik egymást.
    #expect(Set(paths.map { $0[0].y }).count == 3, "\(paths.map { $0[0] })")
    for i in 0..<3 { for j in (i + 1)..<3 {
        #expect(crossings(paths[i], paths[j]) == 0, "\(paths[i]) × \(paths[j])")
        let shared = overlapping(paths[i], paths[j])
        #expect(!shared, "egymásra futó szakasz: \(paths[i]) / \(paths[j])")
    } }
}

@Test func fanOutFromOneBoxDoesNotCross() {
    let a = box("a", -300, 0)
    let targets = [box("t1", 300, -300), box("t2", 300, -150), box("t3", 300, 0), box("t4", 300, 150), box("t5", 300, 300)]
    let lines = targets.map { link("to-" + $0.id, a, $0) }
    let all = [a] + targets
    let result = routeLines(obstacles: all, lines: lines)
    #expect(result.blocked.isEmpty)
    let paths = lines.map { drawn($0, result.via[$0.id] ?? [], all) }
    for path in paths { #expect(orthogonal(path), "\(path)") }
    for i in paths.indices { for j in paths.indices where i < j { #expect(crossings(paths[i], paths[j]) == 0, "\(paths[i]) × \(paths[j])") } }
}

@Test func containerIsNoObstacleForItsOwnBoxes() {
    let container = box("c", 0, 0, 500, 400), inner = box("in", -100, 0, 120, 60, parent: "c"), other = box("in2", 120, 100, 120, 60, parent: "c")
    let outside = box("out", 600, 0), left = box("left", -600, 0)
    let all = [container, inner, other, outside, left]
    let leaving = link("leaving", inner, outside), within = link("within", inner, other), around = link("around", left, outside)
    let result = routeLines(obstacles: all, lines: [leaving, within, around])
    #expect(result.blocked.isEmpty, "\(result.blocked)")
    let path = drawn(around, result.via["around"] ?? [], all)
    #expect(orthogonal(path) && !crosses(path, container), "\(path)")
    #expect(orthogonal(drawn(leaving, result.via["leaving"] ?? [], all)))
    let inside = drawn(within, result.via["within"] ?? [], all)
    #expect(inside.allSatisfy { abs($0.x) <= 250 && abs($0.y) <= 200 }, "\(inside)")
    // A konténer és a saját doboza közti vonal nem vezetett (egyenes marad).
    #expect(routeLines(obstacles: all, lines: [link("nested", container, inner)]).nested == ["nested"])
}

@Test func freeEndAndJunction() {
    let a = box("a", 0, 0), wall = box("w", 300, 0, 60, 300)
    let dot = RouteObstacle(id: "j", x0: 595, y0: 95, x1: 605, y1: 105, dot: true)
    let toPoint = RouteLine(id: "p", source: RouteEnd(node: "a", centre: centre(a)), target: RouteEnd(centre: Point(x: 600, y: -40), pinned: true))
    let toDot = RouteLine(id: "d", source: RouteEnd(node: "a", centre: centre(a)), target: RouteEnd(node: "j", centre: Point(x: 600, y: 100), pinned: true))
    let result = routeLines(obstacles: [a, wall, dot], lines: [toPoint, toDot])
    #expect(result.blocked.isEmpty)
    for line in [toPoint, toDot] {
        let path = drawn(line, result.via[line.id] ?? [], [a, wall, dot])
        #expect(orthogonal(path) && !crosses(path, wall), "\(line.id): \(path)")
        #expect(path.last == line.target.centre)
    }
}

@Test func enclosedTargetIsReportedAsBlocked() {
    let a = box("a", -400, 0), b = box("b", 0, 0, 100, 60)
    let walls = [box("n", 0, -80, 300, 60), box("s", 0, 80, 300, 60), box("w", -110, 0, 80, 220), box("e", 110, 0, 80, 220)]
    let result = routeLines(obstacles: [a, b] + walls, lines: [link("l", a, b)])
    #expect(result.blocked == ["l"] && result.via.isEmpty)
}

@Test func sideRestrictionAndDeterminism() {
    let a = box("a", -300, 0), b = box("b", 300, 200)
    var line = link("l", a, b)
    line.source.sides = [.top]; line.target.sides = [.bottom]
    let first = routeLines(obstacles: [a, b], lines: [line]), second = routeLines(obstacles: [a, b], lines: [line])
    #expect(first.via["l"] == second.via["l"])
    let path = drawn(line, first.via["l"] ?? [], [a, b])
    #expect(orthogonal(path) && path[0].y == -40 && path[path.count - 1].y == 240, "\(path)")
}

@Test func largeSheetRoutesQuickly() {
    var boxes: [RouteObstacle] = []
    // Teljes méret (300 doboz, 400 vonal, debug buildben ~9 mp) csak kérésre; különben kis lap (lásd fullSizePerfTests).
    let rows = fullSizePerfTests ? 15 : 6, columns = fullSizePerfTests ? 20 : 8, count = fullSizePerfTests ? 400 : 70
    for row in 0..<rows { for column in 0..<columns { boxes.append(box("b\(row)-\(column)", Double(column) * 260, Double(row) * 180)) } }
    var lines: [RouteLine] = []
    for index in 0..<count {
        let a = boxes[(index * 7) % boxes.count], b = boxes[(index * 7 + 1 + (index * 13) % 45) % boxes.count]
        if a.id != b.id { lines.append(link("l\(index)", a, b)) }
    }
    let started = Date()
    let result = routeLines(obstacles: boxes, lines: lines)
    let elapsed = Date().timeIntervalSince(started)
    print("routeLines: \(boxes.count) doboz, \(lines.count) vonal, \(Int(elapsed * 1000)) ms, elakadt: \(result.blocked.count)")
    #expect(result.blocked.isEmpty)
    var through = 0
    for line in lines {
        let path = drawn(line, result.via[line.id] ?? [], boxes)
        #expect(orthogonal(path), "\(line.id): \(path)")
        for o in boxes where o.id != line.source.node && o.id != line.target.node && crosses(path, o) { through += 1 }
    }
    #expect(through == 0)
    #expect(elapsed < 20)
}

/// Szórtan álló dobozok (a valódi lapok ilyenek: nincs két doboz egy vonalban): a rács a dobozszám négyzetével nő, a
/// keresés ilyenkor ritkított sávokon fut. Minden vonalnak legyen útja, és egyik se menjen át dobozon.
@Test func scatteredBoxesRouteOnThinnedLanes() {
    var boxes: [RouteObstacle] = [], seed: UInt64 = 12345
    func random() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40) / Double(1 << 24) }
    let rows = fullSizePerfTests ? 25 : 9, columns = fullSizePerfTests ? 40 : 10, count = fullSizePerfTests ? 1500 : 110
    for row in 0..<rows { for column in 0..<columns {
        boxes.append(box("b\(row)-\(column)", Double(column) * 260 + random() * 90, Double(row) * 180 + random() * 70))
    } }
    var lines: [RouteLine] = []
    for index in 0..<count {
        let a = boxes[(index * 7) % boxes.count], b = boxes[(index * 7 + 1 + (index * 13) % 45) % boxes.count]
        if a.id != b.id { lines.append(link("l\(index)", a, b)) }
    }
    let started = Date()
    let result = routeLines(obstacles: boxes, lines: lines)
    print("routeLines (szórt): \(boxes.count) doboz, \(lines.count) vonal, \(Int(Date().timeIntervalSince(started) * 1000)) ms, elakadt: \(result.blocked.count)")
    #expect(result.blocked.isEmpty && result.unfinished.isEmpty)
    var through = 0, crooked = 0
    for line in lines {
        let path = drawn(line, result.via[line.id] ?? [], boxes)
        if !orthogonal(path) { crooked += 1 }
        for o in boxes where o.id != line.source.node && o.id != line.target.node && crosses(path, o) { through += 1 }
    }
    #expect(through == 0 && crooked == 0)
    // Azonos bemenetre azonos eredmény.
    let again = routeLines(obstacles: boxes, lines: Array(lines.prefix(30)))
    let once = routeLines(obstacles: boxes, lines: Array(lines.prefix(30)))
    #expect(again.via.mapValues { $0.map { [$0.x, $0.y] } } == once.via.mapValues { $0.map { [$0.x, $0.y] } })
}

@Test func routingStopsAtTheDeadlineOrWhenCancelled() {
    let a = box("a", 0, 0), b = box("b", 400, 0), c = box("c", 0, 300), d = box("d", 400, 300)
    let lines = [link("ab", a, b), link("cd", c, d), link("ad", a, d)]
    var options = RouteOptions()
    options.deadline = Date().addingTimeInterval(-1)
    let late = routeLines(obstacles: [a, b, c, d], lines: lines, options: options)
    #expect(late.via.isEmpty && late.blocked.isEmpty && late.unfinished == ["ab", "ad", "cd"])
    // Megszakítás menet közben: ami addig elkészült, megmarad.
    final class Counter: @unchecked Sendable { let lock = NSLock(); var value = 0; func next() -> Int { lock.withLock { value += 1; return value } } }
    let asked = Counter()
    options.deadline = nil
    options.cancelled = { asked.next() > 1 }
    let partial = routeLines(obstacles: [a, b, c, d], lines: lines, options: options)
    #expect(partial.via.count == 1 && partial.unfinished.count == 2)
    #expect(routeLines(obstacles: [a, b, c, d], lines: lines).unfinished.isEmpty)
}

@Test func worksheetRoutingTouchesOnlyAffectedLines() throws {
    func node(_ id: String, _ x: Double, _ y: Double) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: y), width: 140, height: 80, shape: .rectangle) }
    func wire(_ id: String, _ a: String, _ b: String) -> Connection { Connection(id: id, source: a, target: ConnectionTarget(node: b), type: .ortho) }
    var sheet = Worksheet(title: "Vezetés", nodes: [node("a", -300, 0), node("b", 300, 0), node("c", 0, 0), node("d", -300, 400), node("e", 300, 400)],
                          edges: [wire("ab", "a", "b"), wire("de", "d", "e"), Connection(id: "old", source: "a", target: ConnectionTarget(node: "d"))])
    let first = sheet.routeOrthoLines()
    #expect(Set(first.routed.keys) == ["ab", "de"] && first.blocked.isEmpty)
    #expect(sheet.edges[0].via != nil && sheet.edges[0].viaAt == [-300, 0, 300, 0])
    #expect(sheet.edges[2].via == nil, "a régi típusú vonal érintetlen")
    try sheet.validate()
    // A lap a töréspontokkal együtt menthető és visszaolvasható.
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sheet))
    #expect(saved.edges[0].via == sheet.edges[0].via && saved.edges[0].viaAt == sheet.edges[0].viaAt)
    // Változatlan lapon nincs mit számolni.
    #expect(sheet.routeOrthoLines().routed.isEmpty)
    // A „c” doboz a „de” vonal útjába kerül: csak az számolódik újra (és a régi helyét kerülő „ab”).
    let before = sheet.routeObstacles.first { $0.id == "c" }
    sheet.nodes[2].position = Point(x: 0, y: 400)
    let second = sheet.routeOrthoLines(changed: ["c": before])
    #expect(Set(second.routed.keys) == ["ab", "de"])
    #expect(sheet.edges[0].via?.count == 1, "az „ab” újra egyenes: \(sheet.edges[0].via ?? [])")
    // Kézi vonal: az automatika kihagyja, név szerint kérve újraszámolódik, és a jele törlődik.
    sheet.edges[1].via = [[0, 700]]; sheet.edges[1].viaAt = nil; sheet.edges[1].route = "manual"
    #expect(sheet.routeOrthoLines(all: true).routed["de"] == nil && sheet.edges[1].via == [[0, 700]])
    #expect(sheet.routeOrthoLines(explicit: ["de"]).routed["de"] != nil && sheet.edges[1].route == nil)
    // A rajz a töréspontokból készül.
    #expect(boardSVG(sheet).contains("wire-line"))
}

// Közös törzs (docs/vonalvezetes-plan.md 8.): az összefogott doboz egyforma vonalai együtt indulnak és később válnak szét.
@Test func bundledLinesShareATrunkAndFork() throws {
    func node(_ id: String, _ x: Double, _ y: Double) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: y), width: 140, height: 80, shape: .rectangle) }
    func wire(_ id: String, _ b: String) -> Connection { Connection(id: id, source: "hub", target: ConnectionTarget(node: b), type: .ortho) }
    var hub = node("hub", 0, 0)
    hub.bundle = true
    var sheet = Worksheet(title: "Törzs", nodes: [hub, node("b", 500, -200), node("c", 500, 0), node("d", 500, 200)],
                          edges: [wire("hb", "b"), wire("hc", "c"), wire("hd", "d")])
    let summary = sheet.routeOrthoLines(all: true)
    #expect(summary.blocked.isEmpty)
    var paths: [[Point]] = []
    for edge in sheet.edges {
        let target = sheet.nodes.first { $0.id == edge.target.node }!
        let route = orthoRoute(OrthoBox(sheet.nodes[0], point: sheet.nodes[0].position), OrthoBox(target, point: target.position), via: edge.viaPoints, ends: edge.viaAt)
        paths.append([route.from] + route.points + [route.to])
    }
    // Mindhárom vonal ugyanott hagyja el a dobozt, és a két szélső a középső törzséről ágazik le.
    let starts: [Point] = paths.map { $0[0] }
    #expect(starts[0] == starts[1])
    #expect(starts[1] == starts[2])
    let forks = orthoForks(paths)
    #expect(!forks[0].isEmpty)
    #expect(!forks[2].isEmpty)
    // Az elágazás a középső (egyenes) vonal törzsén van.
    let upper: Double = forks[0].first?.y ?? -1, lower: Double = forks[2].first?.y ?? -1
    #expect(upper == 0)
    #expect(lower == 0)
    // Kikapcsolva külön indulnak: nincs elágazási pont.
    sheet.nodes[0].bundle = nil
    _ = sheet.routeOrthoLines(all: true)
    var apart: [[Point]] = []
    for edge in sheet.edges {
        let target = sheet.nodes.first { $0.id == edge.target.node }!
        let route = orthoRoute(OrthoBox(sheet.nodes[0], point: sheet.nodes[0].position), OrthoBox(target, point: target.position), via: edge.viaPoints, ends: edge.viaAt)
        apart.append([route.from] + route.points + [route.to])
    }
    let loose: [[Point]] = orthoForks(apart)
    let dots: Int = loose.reduce(0) { $0 + $1.count }
    #expect(dots == 0)
}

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

/// A kötegek szabálya (kézi és automatikus) egyezzen a szerkesztőével: közös próbalap a Tests/Fixtures/bundles.json
/// (Tests/Editor/wires.mjs írja: --write; Public/geometry.js lineBundles).
@Test func lineBundlesMatchSharedFixture() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/bundles.json")
    struct Bundle: Decodable, Equatable { let id: String; let hub: String; let atSource: Bool }
    struct Case: Decodable { let nodes: [Idea]; let edges: [Connection]; let bundles: [Bundle] }
    let item = try JSONDecoder().decode(Case.self, from: Data(contentsOf: fixture))
    func bundles(_ edges: [Connection]) -> [Bundle] {
        Worksheet(title: "Kötegek", nodes: item.nodes, edges: edges).lineBundles()
            .map { Bundle(id: $0.key, hub: $0.value.hub, atSource: $0.value.atSource) }.sorted { $0.id < $1.id }
    }
    let found = bundles(item.edges)
    #expect(found.count == item.bundles.count)
    #expect(found == item.bundles.sorted { $0.id < $1.id })
    #expect(found.contains { $0.hub != "n7" })
    // A küszöb alatt csak az összefogott doboz kötegel.
    let few = bundles(Array(item.edges.prefix(150)))
    #expect(!few.isEmpty && few.allSatisfy { $0.hub == "n7" })
}

// Nagy lapon magától is kötegel: az egy dobozból induló egyforma vonalak közös törzsön futnak, a kézi töréspontú és a
// más megjelenésű vonal kimarad.
@Test func largeSheetsBundleLinesOfOneBoxAutomatically() {
    func node(_ id: String, _ x: Double, _ y: Double) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: y), width: 140, height: 80, shape: .rectangle) }
    var nodes = [node("hub", 0, 0)], edges: [Connection] = []
    for i in 0..<12 { nodes.append(node("t\(i)", 600 + Double(i / 6) * 300, Double(i % 6) * 160 - 400)) }
    for i in 0..<12 {
        var edge = Connection(id: "h\(i)", source: "hub", target: ConnectionTarget(node: "t\(i)"), type: .ortho)
        if i == 3 { edge.route = "manual"; edge.via = [[300, -300]] }
        if i == 4 { edge.size = 3 }
        edges.append(edge)
    }
    // Töltelék a küszöbig: páronként összekötött dobozok (egy vonal dobozonként: nem köteg).
    for i in 0..<Worksheet.autoBundleFrom {
        nodes.append(node("a\(i)", Double(i % 20) * 260, 900 + Double(i / 20) * 300)); nodes.append(node("b\(i)", Double(i % 20) * 260, 1040 + Double(i / 20) * 300))
        edges.append(Connection(id: "p\(i)", source: "a\(i)", target: ConnectionTarget(node: "b\(i)"), type: .ortho))
    }
    var sheet = Worksheet(title: "Nagy", nodes: nodes, edges: edges)
    let bundles = sheet.lineBundles()
    #expect(bundles.count == 10)
    #expect(bundles["h3"] == nil && bundles["h4"] == nil && bundles["p0"] == nil)
    #expect(bundles["h0"] == LineBundle(key: bundles["h1"]!.key, hub: "hub", atSource: true))
    // A vezetés után a köteg vonalai ugyanott hagyják el a dobozt, és a törzs csak egyszer rajzolódik.
    let summary = sheet.routeOrthoLines(all: true)
    #expect(summary.blocked.isEmpty && summary.unfinished.isEmpty)
    let hub = sheet.nodes[0]
    var paths: [[Point]] = []
    for edge in sheet.edges where bundles[edge.id] != nil {
        let target = sheet.nodes.first { $0.id == edge.target.node }!
        let route = orthoRoute(OrthoBox(hub, point: hub.position), OrthoBox(target, point: target.position), via: edge.viaPoints, ends: edge.viaAt)
        paths.append([route.from] + route.points + [route.to])
    }
    #expect(Set(paths.map { "\($0[0].x),\($0[0].y)" }).count == 1)
    let branches = orthoTrunks(paths)
    #expect(branches.filter { $0 == nil }.count == 1)
    func length(_ path: [Point]) -> Double { zip(path, path.dropFirst()).reduce(0) { $0 + abs($1.1.x - $1.0.x) + abs($1.1.y - $1.0.y) } }
    let whole = paths.reduce(0) { $0 + length($1) }, drawn = zip(paths, branches).reduce(0) { $0 + length($1.1 ?? $1.0) }
    print("köteg: \(paths.count) vonal, teljes hossz \(Int(whole)), rajzolt hossz \(Int(drawn))")
    #expect(drawn < whole * 0.8)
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

// Próbalap a szerkesztőhöz (a Test projekt `vonalvezetes` mappájába): csak kérésre fut, a kimenet helye a
// TN_ROUTE_DEMO környezeti változóban (pl. projects/test/vonalvezetes/vonalvezetes.thnode).
@Test(.enabled(if: ProcessInfo.processInfo.environment["TN_ROUTE_DEMO"] != nil))
func writeRoutingDemoSheet() throws {
    func node(_ id: String, _ text: String, _ x: Double, _ y: Double, w: Double = 160, h: Double = 70, parent: String? = nil) -> Idea {
        var item = Idea(id: id, text: text, position: Point(x: x, y: y), width: w, height: h)
        item.parent = parent
        return item
    }
    func wire(_ id: String, _ a: String, _ b: String, label: String? = nil) -> Connection {
        var line = Connection(id: id, source: a, target: ConnectionTarget(node: b), type: .ortho)
        line.label = label
        return line
    }
    var hub = node("forras", "Forrás (összefogott vonalak)", -700, 0)
    hub.bundle = true
    let host = Idea(id: "kont", text: "", position: Point(x: 620, y: 420), width: 520, height: 300, container: true)
    let nodes = [hub, node("a", "A cél", -250, -220), node("b", "B cél", -250, 0), node("c", "C cél", -250, 220),
                 node("akadaly", "Akadály", 80, 0, w: 180, h: 200), node("vege", "Vége", 420, 0),
                 node("fent", "Fent", 420, -260), node("lent", "Lent", 80, 420),
                 host, node("k1", "Belül 1", 480, 420, parent: "kont"), node("k2", "Belül 2", 760, 420, parent: "kont")]
    var loose = Connection(id: "szabad", source: "fent", target: ConnectionTarget(point: Point(x: 800, y: -120)), type: .ortho)
    loose.endArrow = true
    let edges = [wire("fa", "forras", "a"), wire("fb", "forras", "b"), wire("fc", "forras", "c"),
                 wire("bv", "b", "vege", label: "megkerüli"), wire("av", "a", "vege"), wire("cv", "c", "vege"),
                 wire("af", "a", "fent"), wire("cl", "c", "lent"), wire("lk", "lent", "k1"), wire("k12", "k1", "k2"), wire("vk", "vege", "k2"),
                 // Keresztező vonalak: a kereszteződéseknél híd (docs/vonal-athidalas-plan.md).
                 wire("fl", "fent", "lent", label: "keresztez"), wire("ak1", "a", "k1"), loose]
    var sheet = Worksheet(title: "Vonalvezetés", text: "Derékszögű vonalak próbalapja: mozgasd a dobozokat, a vonalak elengedéskor újravezetődnek.", nodes: nodes, edges: edges)
    let summary = sheet.routeOrthoLines(all: true)
    try sheet.validate()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TN_ROUTE_DEMO"]!)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try encoder.encode(sheet).write(to: url)
    print("ROUTE_DEMO routed \(summary.routed.count) blocked \(summary.blocked) nested \(summary.nested)")
}

// Hidak (docs/vonal-athidalas-plan.md): a vízszintes szakasz hidal a függőlegesen; saroknál, vonalvégnél és kötegen belül nem.
private func hopLine(_ id: String, _ points: [Point], bundle: String? = nil) -> HopLine {
    let first = points.first!, last = points.last!
    let via: [Point] = Array(points.dropFirst().dropLast())
    return HopLine(id: id, source: OrthoBox(x: first.x, y: first.y), target: OrthoBox(x: last.x, y: last.y), via: via, bundle: bundle)
}
private func hopXs(_ found: [String: [[Double]]], _ id: String) -> [Double] {
    let points: [[Double]] = found[id] ?? []
    return points.map { $0[0] }
}

@Test func hopsWhereHorizontalCrossesVertical() throws {
    let across: [Point] = [Point(x: -200, y: 0), Point(x: 0, y: 0), Point(x: 200, y: 0)]
    let down: [Point] = [Point(x: 50, y: -200), Point(x: 50, y: 0.2), Point(x: 50, y: 200)]
    // Egy vízszintes és egy függőleges vonal: a vízszintes kap hidat a metszéspontban.
    let cross = orthoHops([hopLine("h", across), hopLine("v", down)])
    let crossH: [Double] = hopXs(cross, "h"), crossV: [Double] = hopXs(cross, "v")
    #expect(crossH == [50])
    #expect(crossV.isEmpty)
    // A függőleges vonal a vízszintesen ér véget (csatlakozás), vagy a sarkánál keresztezi: nincs híd.
    let ending: [Point] = [Point(x: 50, y: -200), Point(x: 50, y: -100), Point(x: 50, y: 0)]
    let joint = orthoHops([hopLine("h", across), hopLine("v", ending)])
    #expect(joint.isEmpty)
    let bent: [Point] = [Point(x: -200, y: 0), Point(x: 60, y: 0), Point(x: 60, y: 200)]
    let straight: [Point] = [Point(x: 50, y: -200), Point(x: 50, y: 0), Point(x: 50, y: 200)]
    let corner = orthoHops([hopLine("h", bent), hopLine("v", straight)])
    #expect(corner.isEmpty)
    // Egy köteg tagjai egymáson nem hidalnak; több kereszteződés sorban áll.
    let left: [Point] = [Point(x: -80, y: -200), Point(x: -80, y: 0), Point(x: -80, y: 200)]
    let right: [Point] = [Point(x: 120, y: 200), Point(x: 120, y: 0), Point(x: 120, y: -200)]
    let bundled = orthoHops([hopLine("h", across, bundle: "k"), hopLine("v", straight, bundle: "k"), hopLine("w", left), hopLine("z", right)])
    let bundledH: [Double] = hopXs(bundled, "h")
    #expect(bundledH == [-80, 120])
}

// Lapon: a vezetés beírja a hidakat, a rajzban ív (A parancs) jelenik meg; a keresztező vonal törlésével a híd is eltűnik.
@Test func worksheetRoutingWritesHops() throws {
    func node(_ id: String, _ x: Double, _ y: Double) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: y), width: 140, height: 80, shape: .rectangle) }
    func wire(_ id: String, _ a: String, _ b: String) -> Connection { Connection(id: id, source: a, target: ConnectionTarget(node: b), type: .ortho) }
    let nodes: [Idea] = [node("a", -400, 0), node("b", 400, 0), node("c", 0, -300), node("d", 0, 300)]
    var sheet = Worksheet(title: "Hidak", nodes: nodes, edges: [wire("ab", "a", "b"), wire("cd", "c", "d")])
    _ = sheet.routeOrthoLines(all: true)
    let ab: Int = sheet.edges[0].hops?.count ?? 0, cd: Int = sheet.edges[1].hops?.count ?? 0
    #expect(ab == 1)
    #expect(cd == 0)
    try sheet.validate()
    let svg: String = boardSVG(sheet)
    let arc: Bool = svg.contains(" A 5.000 5.000 0 0 1 ")
    #expect(arc)
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sheet))
    let kept: Bool = saved.edges[0].hops == sheet.edges[0].hops
    #expect(kept)
    sheet.edges.remove(at: 1)
    sheet.writeHops()
    let left: Int = sheet.edges[0].hops?.count ?? 0
    #expect(left == 0)
}

// A futó vezetés megszakítása (`/api/route-cancel`): a megjelölt munka egy vonalat sem vezet, a régi utak megmaradnak;
// ismeretlen azonosító nem hagy nyomot, és a kész munka kikerül a nyilvántartásból.
@Test func routeJobsCancelRunningWork() throws {
    let jobs = RouteJobs.shared
    jobs.cancel("nincs-ilyen")
    #expect(!jobs.isCancelled("nincs-ilyen"))
    jobs.begin("fut"); #expect(!jobs.isCancelled("fut"))
    jobs.cancel("fut"); #expect(jobs.isCancelled("fut"))
    jobs.end("fut"); #expect(!jobs.isCancelled("fut"))
    let json = #"{"boxes":[{"id":"a","x":0,"y":0,"w":120,"h":60},{"id":"b","x":400,"y":200,"w":120,"h":60}],"# +
        #""lines":[{"id":"e1","s":{"node":"a","x":0,"y":0},"t":{"node":"b","x":400,"y":200}}],"all":true,"job":"proba"}"#
    let request = try JSONDecoder().decode(RouteLinesRequest.self, from: Data(json.utf8))
    #expect(request.isValid)
    let answer = request.answer()
    #expect(answer.unfinished.isEmpty && answer.blocked.isEmpty)
    #expect(!jobs.isCancelled("proba"))
}
