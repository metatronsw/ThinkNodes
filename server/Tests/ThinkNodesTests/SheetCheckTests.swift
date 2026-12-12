import Foundation
import Testing
@testable import ThinkMcp
@testable import ThinkRender

// Dobozon kívüli szöveg az ellenőrzésben (SheetCheck): a doboz neve és megjegyzése, a csomópont címkéje, a vonalfelirat
// valódi (tördelt) mérete, a rajzolt (íves) vonalút; a rendezés a névnek és a megjegyzésnek is helyet hagy.
// Egyszerű kifejezések: a nagy, makrós `#expect` láncok a fordítót túlterhelik.

private func box(_ id: String, _ x: Double, _ y: Double, _ w: Double = 120, _ h: Double = 60) -> Idea {
    var node = try! Outline(arguments: ["nodes": [["id": "a", "text": "x"]]]).drawing().nodes[0]
    node.id = id; node.position = Point(x: x, y: y); node.width = w; node.height = h
    return node
}

private func line(_ a: String, _ b: String) -> Connection {
    var taken = Set<String>()
    return try! Outline.edge(from: a, to: b, link: OutlineLink(from: a, to: b), curved: false, taken: &taken, at: "t")
}

private func problems(_ nodes: [Idea], _ edges: [Connection] = []) -> [[String: Any]] {
    SheetCheck.run(Worksheet(appearance: Appearance(), title: "Ellenőrzés", nodes: nodes, edges: edges)).issues
}

/// Van-e ilyen hiba, a megadott mezőkkel (szöveges értékek).
private func has(_ issues: [[String: Any]], _ problem: String, _ fields: [String: String] = [:]) -> Bool {
    issues.contains { issue in
        guard issue["problem"] as? String == problem else { return false }
        return fields.allSatisfy { key, value in issue[key] as? String == value }
    }
}

@Test func checkFindsNameAndCommentOverlaps() {
    var named = box("nev", 0, 0)
    named.boxName = "Hosszabb név, amely két sorba törik a doboz fölött"
    named.comment = "Megjegyzés\nkét sorban"
    let found = problems([named, box("fent", 0, -80, 120, 30), box("lent", 0, 72, 120, 30)])
    let nameHit = has(found, "name_overlap", ["box": "nev", "with": "box", "with_id": "fent"])
    let commentHit = has(found, "comment_overlap", ["box": "nev", "with_id": "lent"])
    let boxHit = has(found, "overlap")
    #expect(nameHit, "\(found)")
    #expect(commentHit, "\(found)")
    #expect(!boxHit)
}

// Az előnézetes (linkes) doboz alatti megjegyzés (a `text` mező) is helyet foglal: az ellenőrzés és a rendezés számol vele.
@Test func previewBoxCommentIsCheckedAndArranged() {
    var preview = box("elo", 0, 0)
    preview.type = "preview"
    preview.text = "Megjegyzés az előnézet alatt\nmásodik sor"
    let found = problems([preview, box("lent", 0, 66, 120, 20)])
    let commentHit = has(found, "comment_overlap", ["box": "elo", "with_id": "lent"])
    #expect(commentHit, "\(found)")
    let room = Outline.outside(preview)
    #expect(room.bottom > 20, "\(room)")
}

@Test func checkFindsJunctionLabelOverlaps() {
    var hub = Idea(id: "hub", text: "elosztó csomópont", position: Point(x: 0, y: 0), width: 5, height: 5)
    hub.type = "junction"
    let found = problems([box("bal", -300, 0), hub, box("jobb", 300, 0), box("mellette", 80, 0, 40, 40)],
                         [line("bal", "hub"), line("hub", "jobb")])
    let onBox = has(found, "junction_label_overlap", ["junction": "hub", "with_id": "mellette"])
    let ownLine = has(found, "line_through_text", ["text": "junction_label", "of": "hub"])
    #expect(onBox, "\(found)")
    #expect(ownLine, "\(found)")
}

@Test func checkMeasuresWrappedLineLabels() {
    var labelled = line("p", "q")
    labelled.label = "első\nmásodik\nharmadik\nnegyedik"
    let above = box("folotte", 0, -62, 60, 20)
    let tall = problems([box("p", -300, 0), box("q", 300, 0), above], [labelled])
    #expect(has(tall, "label_on_box", ["box": "folotte"]), "\(tall)")
    labelled.label = "egy sor"
    let short = problems([box("p", -300, 0), box("q", 300, 0), above], [labelled])
    #expect(!has(short, "label_on_box"), "\(short)")
}

@Test func checkFollowsDrawnLines() throws {
    var arc = line("p", "q")
    arc.type = .arc
    let ends = [box("p", -300, 0), box("q", 300, 0)]
    let drawn = DrawnGeometry()
    _ = renderWorksheetCanvas(Worksheet(appearance: Appearance(), title: "Ív", nodes: ends, edges: [arc]), siteHost: nil, geometry: drawn)
    let path: [Point] = drawn.wires[arc.id] ?? []
    let heights: [Double] = path.map { $0.y }
    let apex = try #require(heights.min())
    #expect(apex < -20)
    let bent = problems(ends + [box("csucs", 0, apex, 40, 20)], [arc])
    #expect(has(bent, "line_through_box", ["box": "csucs"]), "\(bent)")
    var titled = box("cimes", 0, 60)
    titled.boxName = "Név"
    let crossed = problems([box("p", -300, 18), box("q", 300, 18), titled], [line("p", "q")])
    #expect(has(crossed, "line_through_text", ["text": "name", "of": "cimes"]), "\(crossed)")
}

@Test func arrangeLeavesRoomForNamesAndComments() throws {
    let nodes: [Idea] = (0..<9).map { i in
        var node = box("d\(i)", Double(i) * 10, 0, 120, 50)
        node.boxName = "Doboz neve, ami két sorba törik (\(i))"
        node.comment = "Megjegyzés a doboz alatt,\nkét sorban"
        return node
    }
    let edges = [line("d0", "d1"), line("d0", "d2"), line("d1", "d3"), line("d1", "d4"), line("d2", "d5")]
    var sheet = Worksheet(appearance: Appearance(), title: "Rend", nodes: nodes, edges: edges)
    let kinds: Set<String> = ["overlap", "name_overlap", "comment_overlap"]
    for layout in OutlineLayout.allCases {
        _ = try sheet.arrange(layout)
        let left = SheetCheck.run(sheet).issues.filter { kinds.contains($0["problem"] as? String ?? "") }
        #expect(left.isEmpty, "\(layout): \(left)")
    }
}

// Nagy lap rendezése: minden elrendezés maradjon gyors (a szerkesztő `/api/arrange` kérése ezt futtatja).
@Test func arrangeStaysFastOnLargeSheets() {
    let count = fullSizePerfTests ? 1000 : 150
    var nodes: [Idea] = [], edges: [Connection] = []
    for i in 0..<count {
        nodes.append(box("n\(i)", Double((i * 37) % 53) * 190, Double((i * 11) % 47) * 130, 140, 60))
        if i > 0 { var edge = line("n\((i - 1) / 3)", "n\(i)"); edge.id = "e\(i)"; edges.append(edge) }
        if i % 7 == 3 { var edge = line("n\(i)", "n\((i * 5 + 2) % count)"); edge.id = "x\(i)"; edge.type = .circuit; edges.append(edge) }
    }
    let clock = ContinuousClock()
    for layout in Worksheet.arrangeLayouts {
        var sheet = Worksheet(title: "Nagy", nodes: nodes, edges: edges)
        var moved: Int?
        let time = clock.measure { moved = sheet.arrangeBoxes(layout: layout) }
        print("arrange \(layout): \(count) doboz, \(edges.count) vonal, \(time)")
        #expect(moved != nil && time < .seconds(10), "\(layout)")
        // A rendezett dobozok nem fedik egymást.
        var overlaps = 0
        let placed = sheet.nodes
        for a in placed.indices { for b in placed.indices where b > a {
            let dx = abs(placed[a].position.x - placed[b].position.x), dy = abs(placed[a].position.y - placed[b].position.y)
            if dx < (placed[a].width + placed[b].width) / 2, dy < (placed[a].height + placed[b].height) / 2 { overlaps += 1 }
        } }
        #expect(overlaps == 0, "\(layout): \(overlaps) fedés")
    }
}

// Nagy lap: az ellenőrzés (a rajz mértanával együtt) az író eszközök minden válaszában fut, maradjon gyors.
@Test func checkStaysFastOnLargeSheets() {
    var nodes: [Idea] = [], edges: [Connection] = []
    // Teljes méret (1000 doboz) csak kérésre; különben 200 (lásd fullSizePerfTests).
    let count = fullSizePerfTests ? 1000 : 200
    for i in 0..<count {
        var node = box("n\(i)", Double(i % 40) * 200, Double(i / 40) * 140, 140, 60)
        if i % 3 == 0 { node.boxName = "Név \(i)" }
        if i % 5 == 0 { node.comment = "Megjegyzés \(i)" }
        nodes.append(node)
        if i > 0 {
            var edge = line("n\(i - 1)", "n\(i)")
            edge.id = "e\(i)"
            if i % 4 == 0 { edge.label = "felirat \(i)" }
            edges.append(edge)
        }
    }
    let sheet = Worksheet(appearance: Appearance(), title: "Nagy", nodes: nodes, edges: edges)
    let clock = ContinuousClock()
    let full = clock.measure { _ = SheetCheck.run(sheet) }
    let partial = clock.measure { _ = SheetCheck.run(sheet, only: ["n100", "e100"]) }
    let drawing = clock.measure { _ = renderWorksheetCanvas(sheet, siteHost: nil, showGrid: false, geometry: DrawnGeometry()) }
    print("check \(count) doboz: teljes \(full), egy dobozra \(partial), ebből a rajz \(drawing)")
    #expect(full < .seconds(10) && partial < .seconds(10))
}
