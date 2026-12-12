import Foundation
import Testing
@testable import ThinkNodes
@testable import ThinkRender
@testable import ThinkMcp

// Egyeztető próbaadatok a böngészős (JavaScript) útkeresőhöz és dobozrendezéshez: a szerver `/api/route-lines` és
// `/api/arrange` válasza rögzített kérésekre. Csak kérésre fut (TN_PORT_FIXTURES: a kimenet mappája, pl. Tests/Fixtures);
// a Tests/Editor/route-core.mjs és arrange-core.mjs ezekhez méri a Public/route-core.js és arrange-core.js eredményét.

private struct Lcg {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) % 1_000_000) / 1_000_000
    }
}

private func json<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) }

/// A lap derékszögű vonalai a szerkesztő kérésének formájában (editor.js routeSnapshot párja; csak doboz–doboz, csomópont
/// és szabad végű vonalak).
private func routeRequest(_ sheet: Worksheet, all: Bool = false, only: [String] = [], changed: [[String: Any]] = []) -> [String: Any] {
    let byID = Dictionary(sheet.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let boxes: [[String: Any]] = sheet.routeObstacles.map { o in
        var box: [String: Any] = ["id": o.id, "x": (o.x0 + o.x1) / 2, "y": (o.y0 + o.y1) / 2, "w": o.x1 - o.x0, "h": o.y1 - o.y0]
        if let parent = o.parent { box["parent"] = parent }
        if o.dot { box["dot"] = true }
        if let owner = o.owner { box["owner"] = owner }
        return box
    }
    let bundles = sheet.lineBundles()
    func end(_ node: String?, _ point: Point?) -> [String: Any]? {
        if let node, let box = byID[node] {
            var item: [String: Any] = ["node": node, "x": box.position.x, "y": box.position.y]
            if box.isJunction { item["pinned"] = true }
            return item
        }
        return point.map { ["x": $0.x, "y": $0.y, "pinned": true] }
    }
    var lines: [[String: Any]] = []
    for edge in sheet.edges where edge.type == .ortho {
        guard let s = end(edge.source, edge.sourcePoint), let t = end(edge.target.node, edge.target.point) else { continue }
        var line: [String: Any] = ["id": edge.id, "s": s, "t": t, "width": edge.lineWidth]
        if let via = edge.via { line["via"] = via }
        if let at = edge.viaAt { line["at"] = at }
        if edge.isManualRoute { line["manual"] = true }
        if let bundle = bundles[edge.id]?.key { line["bundle"] = bundle }
        lines.append(line)
    }
    var request: [String: Any] = ["boxes": boxes, "lines": lines]
    if all { request["all"] = true }
    if !only.isEmpty { request["only"] = only }
    if !changed.isEmpty { request["changed"] = changed }
    return request
}

private func routeCase(_ name: String, _ request: [String: Any]) throws -> [String: Any] {
    let decoded = try JSONDecoder().decode(RouteLinesRequest.self, from: JSONSerialization.data(withJSONObject: request))
    let answer = decoded.answer()
    #expect(answer.unfinished.isEmpty, "\(name): az időkorlát közbeszólt")
    return ["name": name, "request": request, "response": try json(answer)]
}

private func box(_ id: String, _ text: String, _ x: Double, _ y: Double, w: Double = 150, h: Double = 70, parent: String? = nil) -> Idea {
    var item = Idea(id: id, text: text, position: Point(x: x, y: y), width: w, height: h)
    item.parent = parent
    return item
}
private func ortho(_ id: String, _ a: String, _ b: String) -> Connection { Connection(id: id, source: a, target: ConnectionTarget(node: b), type: .ortho) }

/// Szórt lap: rácsra tett, kicsit eltolt dobozok (nem fedik egymást), véletlen vonalak, két összefogott doboz, egy konténer
/// két tagjával, egy csomópont, egy névvel ellátott doboz és egy szabad végű vonal.
private func scattered(seed: UInt64, boxes count: Int, lines: Int) -> Worksheet {
    var random = Lcg(state: seed)
    var nodes: [Idea] = [], edges: [Connection] = []
    let columns = Int(Double(count).squareRoot().rounded(.up))
    for i in 0..<count {
        let x = Double(i % columns) * 330 + random.next() * 110, y = Double(i / columns) * 230 + random.next() * 90
        nodes.append(box("n\(i)", "Doboz \(i)", (x * 10).rounded() / 10, (y * 10).rounded() / 10, w: 120 + (random.next() * 6).rounded() * 10, h: 60 + (random.next() * 4).rounded() * 10))
    }
    nodes[3].bundle = true; nodes[count / 2].bundle = true
    nodes[5].boxName = "Névvel ellátott doboz"
    let host = Idea(id: "kont", text: "", position: Point(x: -520, y: 260), width: 420, height: 320, container: true)
    nodes += [host, box("k1", "Belül 1", -600, 200, w: 130, h: 60, parent: "kont"), box("k2", "Belül 2", -440, 330, w: 130, h: 60, parent: "kont")]
    var joint = Idea(id: "csomo", text: "", position: Point(x: -260, y: -160), width: 5, height: 5)
    joint.type = "junction"
    nodes.append(joint)
    var seen = Set<String>()
    while edges.count < lines {
        let a = Int(random.next() * Double(count)), b = Int(random.next() * Double(count))
        // A 3-as és a középső doboz több vonalat kap (köteg).
        let from = edges.count % 9 == 0 ? 3 : edges.count % 11 == 0 ? count / 2 : a
        guard from != b, seen.insert("\(min(from, b))-\(max(from, b))").inserted else { continue }
        edges.append(ortho("e\(edges.count)", "n\(from)", "n\(b)"))
    }
    edges += [ortho("ek1", "k1", "k2"), ortho("ek2", "k2", "n0"), ortho("ej1", "n1", "csomo"), ortho("ej2", "csomo", "k1")]
    var loose = Connection(id: "szabad", source: "n2", target: ConnectionTarget(point: Point(x: -300, y: 620)), type: .ortho)
    loose.endArrow = true
    edges.append(loose)
    return Worksheet(title: "Szórt", nodes: nodes, edges: edges)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TN_PORT_FIXTURES"] != nil))
func writeClientRoutingFixture() throws {
    var cases: [[String: Any]] = []
    // 1. Kötegek: a közös elágazási oszlop mindkét irányban, és ugyanaz kötegelés nélkül.
    let spots: [(Double, Double)] = [(420, -260), (900, -140), (660, 200), (1150, 330), (1400, -380)]
    var nodes: [Idea] = [], edges: [Connection] = []
    for (group, (bundled, outward)) in [(true, true), (true, false), (false, true)].enumerated() {
        let top = Double(group) * 1100, prefix = "g\(group)"
        var hub = box(prefix + "hub", "Közös", 0, top, w: 190, h: 90)
        hub.bundle = bundled ? true : nil
        nodes.append(hub)
        for (n, spot) in spots.enumerated() {
            nodes.append(box(prefix + "t\(n)", "Vég \(n)", spot.0, top + spot.1))
            edges.append(outward ? ortho(prefix + "e\(n)", hub.id, prefix + "t\(n)") : ortho(prefix + "e\(n)", prefix + "t\(n)", hub.id))
        }
    }
    cases.append(try routeCase("kotegek", routeRequest(Worksheet(title: "Kötegek", nodes: nodes, edges: edges), all: true)))
    // 2. Kis szórt lap, minden vonal; 3. ugyanaz négy doboz elmozdítása után (részleges újravezetés a meglévő utakkal).
    var small = scattered(seed: 7, boxes: 30, lines: 45)
    cases.append(try routeCase("szort-kicsi", routeRequest(small, all: true)))
    small.routeOrthoLines(all: true)
    var changed: [[String: Any]] = []
    for (index, shift) in [(4, Point(x: 60, y: -40)), (11, Point(x: -90, y: 30)), (17, Point(x: 0, y: 120)), (3, Point(x: 45, y: 45))] {
        let old = small.nodes[index]
        changed.append(["id": old.id, "x": old.position.x, "y": old.position.y, "w": old.width, "h": old.height])
        small.nodes[index].position = Point(x: old.position.x + shift.x, y: old.position.y + shift.y)
    }
    cases.append(try routeCase("szort-mozgatva", routeRequest(small, changed: changed)))
    // 4. Csak név szerint kért vonalak.
    cases.append(try routeCase("szort-nev-szerint", routeRequest(small, only: ["e2", "e9", "ek2"])))
    // 5. Nagyobb szórt lap (a sávok ritkítása nélkül még), minden vonal.
    cases.append(try routeCase("szort-nagy", routeRequest(scattered(seed: 21, boxes: 90, lines: 150), all: true)))
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TN_PORT_FIXTURES"]!).appendingPathComponent("route-core.json")
    try JSONSerialization.data(withJSONObject: cases, options: [.sortedKeys]).write(to: url)
    print("PORT_FIXTURE route \(cases.count)")
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TN_PORT_FIXTURES"] != nil))
func writeClientArrangeFixture() throws {
    func link(_ id: String, _ a: String, _ b: String, label: String? = nil) -> Connection {
        var line = Connection(id: id, source: a, target: ConnectionTarget(node: b))
        line.label = label
        return line
    }
    // Fa: 22 doboz, a gyökérből ágazva, névvel, megjegyzéssel, zárolt dobozzal, szabad végű vonallal és egy magányos dobozzal.
    var nodes: [Idea] = [], edges: [Connection] = []
    var random = Lcg(state: 5)
    for i in 0..<22 {
        var item = box("a\(i)", i % 4 == 0 ? "Hosszabb szövegű doboz \(i)" : "Doboz \(i)", (random.next() * 1600).rounded(), (random.next() * 900).rounded(),
                       w: 120 + Double(i % 3) * 30, h: 60 + Double(i % 2) * 20)
        if i == 6 { item.boxName = "A doboz neve a doboz fölött" }
        if i == 9 { item.comment = "Megjegyzés a doboz alatt\nkét sorban" }
        if i == 13 { item.locked = true }
        nodes.append(item)
        if i > 0 && i != 21 { edges.append(link("l\(i)", "a\((i - 1) / 3)", "a\(i)", label: i == 4 ? "felirat" : nil)) }
    }
    edges.append(Connection(id: "szabad", source: "a7", target: ConnectionTarget(point: Point(x: 1900, y: 400))))
    edges.append(link("kereszt", "a12", "a2"))
    let tree = Worksheet(title: "Fa", nodes: nodes, edges: edges)
    // Konténerek: két konténer tagokkal (az egyik a másikban), kívül három doboz, vonalak kívül-belül.
    let outer = Idea(id: "kulso", text: "", position: Point(x: 300, y: 300), width: 700, height: 500, container: true)
    var inner = Idea(id: "belso", text: "", position: Point(x: 420, y: 380), width: 320, height: 220, container: true)
    inner.parent = "kulso"
    var named = box("b3", "Névvel", 380, 400, parent: "belso")
    named.boxName = "Belső doboz neve"
    let grouped = Worksheet(title: "Konténerek", nodes: [outer, inner, box("b1", "Egy", 100, 150, parent: "kulso"), box("b2", "Kettő", 150, 480, parent: "kulso"),
                                                        named, box("b4", "Négy", 480, 340, parent: "belso"), box("b5", "Öt", 520, 430, parent: "belso"),
                                                        box("c1", "Kint 1", 900, 100), box("c2", "Kint 2", 1000, 500), box("c3", "Kint 3", -200, 300)],
                            edges: [link("x1", "b1", "b2"), link("x2", "b3", "b4"), link("x3", "b4", "b5"), link("x4", "c1", "b1"), link("x5", "c1", "c2"),
                                    link("x6", "c3", "kulso"), link("x7", "b2", "belso")])
    var cases: [[String: Any]] = []
    func add(_ name: String, _ sheet: Worksheet, _ layout: String, only: [String]? = nil, inside: String? = nil) throws {
        let answer = ArrangeRequest(sheet: sheet, layout: layout, only: only, inside: inside).answer()
        var request: [String: Any] = ["sheet": try json(sheet), "layout": layout]
        if let only { request["only"] = only }
        if let inside { request["inside"] = inside }
        cases.append(["name": name, "request": request, "response": try json(answer)])
    }
    for layout in Worksheet.arrangeLayouts {
        try add("fa-" + layout, tree, layout)
        try add("kontener-" + layout, grouped, layout)
    }
    try add("fa-kijeloltek", tree, "down", only: ["a1", "a4", "a5", "a14", "a15"])
    try add("kontener-belul", grouped, "grid", inside: "belso")
    try add("kontener-kulso-belul", grouped, "right", inside: "kulso")
    try add("kontener-kijelolt", grouped, "down", only: ["kulso"])
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TN_PORT_FIXTURES"]!).appendingPathComponent("arrange-core.json")
    try JSONSerialization.data(withJSONObject: cases, options: [.sortedKeys]).write(to: url)
    print("PORT_FIXTURE arrange \(cases.count)")
}
