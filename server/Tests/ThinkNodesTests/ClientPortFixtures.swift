import Foundation
import Testing
@testable import ThinkNodes
@testable import ThinkRender
@testable import ThinkMcp

// Egyeztető próbaadatok a böngészős (JavaScript) dobozrendezéshez: a szerver `/api/arrange` válasza rögzített kérésekre.
// Csak kérésre fut (TN_PORT_FIXTURES: a kimenet mappája, pl. Tests/Fixtures); a Tests/Editor/arrange-core.mjs ehhez méri
// a Public/arrange-core.js eredményét.

private struct Lcg {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) % 1_000_000) / 1_000_000
    }
}

private func json<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) }

private func box(_ id: String, _ text: String, _ x: Double, _ y: Double, w: Double = 150, h: Double = 70, parent: String? = nil) -> Idea {
    var item = Idea(id: id, text: text, position: Point(x: x, y: y), width: w, height: h)
    item.parent = parent
    return item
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
