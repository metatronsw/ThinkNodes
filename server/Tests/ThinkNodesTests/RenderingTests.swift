import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// SVG-renderelés: dobozok, vonalak, animációk, feliratok.

@Test func autoSizeSurvivesRoundTripAndFitsSVGText() throws {
    let idea = Idea(id: "fit", text: "Cím\n\nTörzs", position: Point(x: 0, y: 0),
                    width: 240, height: 100, shape: .rectangle, backgroundMode: .free, fitText: true)
    let board = Worksheet(title: "AutoSize", nodes: [idea])
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(board))
    #expect(saved.nodes[0].fitText == true)
    #expect(saved.nodes[0].backgroundMode == .free)
    #expect(saved.nodes[0].fontSize == 16)
    let svg = boardSVG(saved)
    #expect(!svg.contains("rx=\"0\""))
    #expect(!svg.contains("node-surface"))
    #expect(svg.contains("font-weight=\"400\">Cím</tspan>"))
    #expect(svg.contains("font-weight=\"400\">Törzs</tspan>"))
}

@Test func transparentBoxSurfacesExportWithTheirContent() throws {
    let position = Point(x: 0, y: 0)
    let note = Idea(id: "note", type: "text", file: CanvasFile(asset: "file-note", filename: "jegyzet.txt"),
                    position: position, backgroundMode: .free)
    let asset = UUID().uuidString.lowercased() + ".png"
    let image = Idea(id: "image", type: "image", file: CanvasFile(asset: asset, alphaEnabled: false),
                     position: position, backgroundMode: .free)
    let transparent = Worksheet(title: "Átlátszó", nodes: [note, image])
    try transparent.validate()
    let exported = boardSVG(transparent, fileText: { $0.id == "note" ? "Tartalom" : nil })
    #expect(exported.contains("Tartalom") && exported.contains("<image"))
    #expect(!exported.contains("node-surface") && !exported.contains("pointer-events=\"fill\""))
    #expect(!exported.contains("background-color:") && !exported.contains("box-background-blur"))
    // A megszűnt elmosott ("blurred") mód régi munkalapból kitöltött háttérként töltődik be.
    let old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(transparent)) as! [String: Any]
    var nodes = old["nodes"] as! [[String: Any]]
    nodes[0]["backgroundMode"] = "blurred"
    var legacy = old
    legacy["nodes"] = nodes
    var solid = try JSONDecoder().decode(Worksheet.self, from: JSONSerialization.data(withJSONObject: legacy))
    #expect(solid.nodes[0].backgroundMode == nil)
    let svg = boardSVG(solid)
    #expect(!svg.contains("box-background-blur") && !svg.contains("feGaussianBlur"))
    #expect(svg.components(separatedBy: "node-surface").count == 2)
    // A régi "empty" és "translucent" mód kitöltöttként töltődik be; a Keret nélküli dobozból nem kerül felület a képbe.
    for old in ["empty", "translucent"] {
        nodes[0]["backgroundMode"] = old
        legacy["nodes"] = nodes
        #expect(try JSONDecoder().decode(Worksheet.self, from: JSONSerialization.data(withJSONObject: legacy)).nodes[0].backgroundMode == nil)
    }
    solid.nodes[0].backgroundMode = .free
    #expect(!boardSVG(solid).contains("node-surface"))
    // Vászonszín: közönséges dobozon is a munkalap háttérszíne a felület.
    var tinted = Worksheet(title: "Vászonszín", nodes: [Idea(id: "box", text: "Doboz", position: position, backgroundMode: .canvas)])
    tinted.background = "#123456"
    #expect(boardSVG(tinted).contains(##"class="node-surface" fill="#123456""##))
}

/// A vászonszín a paletta 0. színe: a régi "canvas" háttérmód betöltéskor 0. színű kitöltés lesz, és a 0. színű,
/// kitöltött doboz felülete a munkalap háttere (editor.js canvasSurface).
@Test func paletteColorZeroIsTheCanvasSurface() throws {
    let legacy = #"{"schemaVersion":3,"title":"Vászon","nodes":[{"id":"box","type":"box","text":"Doboz","position":{"x":0,"y":0},"fill":5,"backgroundMode":"canvas"}],"edges":[]}"#
    let board = try JSONDecoder().decode(Worksheet.self, from: Data(legacy.utf8))
    #expect(board.nodes[0].backgroundMode == nil)
    #expect(board.nodes[0].fill == "@0")
    let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board)) as! [String: Any]
    #expect((saved["nodes"] as! [[String: Any]])[0]["fill"] as? Int == 0)
    var themed = board
    themed.appearance = Appearance()
    themed.background = "#123456"
    #expect(boardSVG(themed).contains(##"class="node-surface" fill="#123456""##))
    // Textúrás vásznon (Liquid Glass) a felület átlátszó: a vászon és ami mögötte van átlátszik (nincs vászonmásolat,
    // döntés 2026-12-14).
    var liquid = themed
    liquid.appearance = Appearance(theme: 4, palette: 1)
    let glass = boardSVG(liquid)
    #expect(glass.contains(##"class="node-surface" fill="none""##) && glass.contains("fx-aurora"))
    #expect(!glass.contains("canvas-art") && !glass.contains("canvas-clip"))
    // Közvetlen (#hex) szín: változatlanul megmarad és úgy rajzolódik.
    themed.nodes[0].fill = "#a1b2c3"
    #expect(boardSVG(themed).contains(##"fill="#a1b2c3""##))
}


/// Szövegfájl doboz: a keretkapcsoló megszűnt; a régi `frame: false` már nem veszi le a keretet (keret nélkül: Keret nélkül mód).
@Test func textFileBoxFrameSwitchIsGone() throws {
    var note = Idea(id: "note", type: "text", file: CanvasFile(asset: "file-note", filename: "jegyzet.txt"), position: Point(x: 0, y: 0))
    note.frame = false
    #expect(!boardSVG(Worksheet(title: "Keret", nodes: [note])).contains(#"class="node-surface" fill="\#(note.fill)" stroke="none""#))
}

/// A vonal vastagsága a méretből (1–3) és a téma szorzójából jön; a pontozott és a lüktető (vastag, animált) vonal sem
/// lehet 32-nél vastagabb (geometry.js edgePaint, maximumLineWidth).
@Test func maximumWireThicknessIncludesDottedAndAnimatedStrokes() throws {
    var edge = Connection(id: "wide", sourcePoint: Point(x: 0, y: 0), target: ConnectionTarget(point: Point(x: 200, y: 0)),
                          appearance: .dotted, animated: true, size: 3)
    try Worksheet(title: "Vonal", edges: [edge]).validate()
    // Erős témaszorzóval a vastagság eléri a felső korlátot (10,5 × 4 = 42 → 32), a pontozott (10,5 × 2 × 2) sem nő tovább.
    edge.appearance = .plain
    edge.width = edge.scaledWidth(["straight": .uniform(4)])
    #expect(edge.lineWidth == 32 && edge.pulseWidth == 32)
    edge.appearance = .dotted
    edge.width = edge.scaledWidth(["straight": .uniform(2)])
    #expect(edge.width == 21 && edge.lineWidth == 32)
    // A megszűnt vastag stílus: a régi adat sima vonal eggyel nagyobb mérettel, a szár nem lüktet.
    let legacy = try JSONDecoder().decode(Connection.self, from: Data(#"{"id":"old","srcPt":{"x":0,"y":0},"target":{"point":{"x":9,"y":0}},"appearance":"thick","size":2}"#.utf8))
    #expect(legacy.appearance == .plain && legacy.size == 3)
    edge.width = nil
    edge.appearance = .plain
    #expect(!boardSVG(Worksheet(title: "Vonal", edges: [edge])).contains(#"attributeName="stroke-width""#))
    edge.size = 4
    #expect(throws: RenderError.self) { try Worksheet(title: "Vonal", edges: [edge]).validate() }
}

@Test func svgShortensBoxLabelsWithoutClipping() throws {
    var node = Idea(id: "box", text: "Hosszú cím\n\nNagy szöveg", position: Point(x: 0, y: 0),
                    width: 64, height: 40, shape: .ellipse, fontSize: 80)
    let bounded = boardSVG(Worksheet(title: "Doboz", nodes: [node]))
    #expect(!bounded.contains("<clipPath"))
    #expect(!bounded.contains("clip-path="))
    // Ha egy sor sem fér el a dobozban, nem rajzolunk sort vagy pontokat az eredeti betűmérettel.
    #expect(!bounded.contains("…") && bounded.contains(#"<text class="node-text""#))
    node.backgroundMode = .free
    let board = Worksheet(title: "Doboz", nodes: [node])
    try board.validate()
    let free = boardSVG(board)
    #expect(!free.contains("<clipPath"))
    #expect(!free.contains("textLength"))
    #expect(!free.contains("…"))
    #expect(!free.contains("node-surface"))
}

@Test func containerStylesAndJunctionsSurviveRoundTrip() throws {
    let origin = Point(x: 0, y: 0)
    var container = Idea(id: "group", text: "Konténer", position: origin, link: NodeLink(kind: .sheet, target: "aloldal"), container: true)
    let child = Idea(id: "child", text: "Ötlet\n\n**törzs** *kiemelés*", position: origin, width: 300, height: 120, textColor: "#663300",
                     fontSize: 17, italic: true, underline: true, alignment: .left, parent: "group")
    let junction = Idea(id: "joint", type: "junction", text: "Kapocs", position: Point(x: 200, y: 80), width: 34, height: 34,
                        shape: .ellipse, angle: 30)
    let line = Connection(id: "line", source: child.id, target: ConnectionTarget(node: junction.id))
    let second = Connection(id: "other-line", source: junction.id, target: ConnectionTarget(point: origin), endArrow: false)
    var board = Worksheet(title: "Ábra", gridSpacing: 32,
                          nodes: [child, junction, container], edges: [line, second])
    try board.validate()
    var largeTitle = board
    largeTitle.nodes[0].fontSize = 10000
    try largeTitle.validate()
    var legacy = board
    var duplicate = line
    duplicate.id = "parallel"
    legacy.edges.append(duplicate)
    #expect(throws: RenderError.self) { try legacy.validate() }
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(board))
    try saved.validate()
    #expect(saved.nodes.first?.parent == container.id)
    #expect(saved.nodes.first?.fontSize == 17)
    #expect(saved.nodes[1].angle == 30)
    #expect(saved.nodes.last?.link == NodeLink(kind: .sheet, target: "aloldal"))
    let svg = boardSVG(saved)
    #expect(!svg.contains("worksheet-grid"))
    #expect(!svg.contains("<pattern"))
    #expect(svg.contains("text-anchor=\"start\""))
    #expect(!svg.contains("text-decoration=\"underline\" font-size"), "a Dőlt/Aláhúzott gombok megszűntek")
    #expect(!svg.contains("font-style=\"normal\""), "a Dőlt gomb nem írja felül a markdown dőlt szöveget")
    #expect(svg.contains("r=\"17.000\" fill=\"#dce9ff\""))
    #expect(svg.contains("rotate(30.000)") && svg.contains(">Kapocs</text>"))
    #expect(!svg.contains("data-locked-outline"), "a zárolt konténer megszűnt (2026-12-14)")
    #expect(svg.contains("font-size=\"13\" fill=\"#182335\">aloldal</text>"))
    #expect(svg.contains("has-children") && svg.contains("node is-junction"))
    board.nodes[1].text = ""
    try board.validate()
    let groupStart = try #require(svg.range(of: "aria-label=\"Konténer\" transform="))
    let edgeStart = try #require(svg.range(of: "marker-end=\"url(#arrow-line)"))
    let childStart = try #require(svg.range(of: "aria-label=\"Ötlet\" transform="))
    // A konténer tartalmából induló vonal a konténer fölött, a tartalma (a végei dobozai) alatt fut.
    #expect(groupStart.lowerBound < edgeStart.lowerBound && edgeStart.lowerBound < childStart.lowerBound)
    let plain = boardSVG(board)
    #expect(!plain.contains("worksheet-grid"))
    #expect(!plain.contains("stroke=\"none\"/>"))
    board.edges = [line]
    #expect(throws: RenderError.self) { try board.validate() }
    board.edges = []
    board.nodes = [container]
    container.parent = container.id
    board.nodes[0] = container
    #expect(throws: RenderError.self) { try board.validate() }
    board.nodes[0].parent = "missing"
    #expect(throws: RenderError.self) { try board.validate() }
    var fileLink = Worksheet(title: "Link", nodes: [Idea(id: "doc", type: "document", file: CanvasFile(asset: "file-doc", filename: "a.pdf"),
                                                     position: origin, link: NodeLink(kind: .url, target: "https://example.org"))])
    #expect(throws: RenderError.self) { try fileLink.validate() }
    fileLink.nodes[0].link = nil
    try fileLink.validate()
}

@Test func elevatedBoxesKeepTheirShadowAndStayOutsideContainers() throws {
    let position = Point(x: 0, y: 0)
    let group = Idea(id: "group", text: "Kiemelt konténer", position: position, container: true, elevated: true)
    let child = Idea(id: "child", text: "Tartalom", position: position, parent: group.id)
    let ordinary = Idea(id: "ordinary", text: "Másik doboz", position: position)
    let file = Idea(id: "file", type: "text", file: CanvasFile(asset: "file-kiemelt", filename: "kiemelt.txt"), position: position, elevated: true)
    var sheet = Worksheet(title: "Kiemelés", nodes: [group, child, ordinary, file])
    sheet = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sheet))
    try sheet.validate()
    #expect(sheet.nodes[0].elevated == true && sheet.nodes[2].elevated == nil)
    let svg = boardSVG(sheet, assetBase: "/sheet")
    #expect(!svg.contains("elevated-clip"))
    #expect(!svg.contains("feDropShadow"))
    #expect(svg.components(separatedBy: "node-shadow").count == 3)
    // A rétegsorrend a dobozok szövegének helyéből (az önálló SVG-ben nincs dobozazonosító); a kiemelt konténeré az első
    // árnyéka (a felirata a gyereke alatt nem látszik).
    let ordinaryLayer = try #require(svg.range(of: ">Másik doboz"))
    let raisedLayer = try #require(svg.range(of: "node-shadow"))
    let childLayer = try #require(svg.range(of: ">Tartalom"))
    #expect(ordinaryLayer.lowerBound < raisedLayer.lowerBound && raisedLayer.lowerBound < childLayer.lowerBound)
    sheet.nodes[1].elevated = true
    #expect(throws: RenderError.self) { try sheet.validate() }
}

@Test func bodyJustificationSurvivesRoundTrip() throws {
    let node = Idea(id: "box", text: "# Cím\n\nEz egy rövid példa több szövegsorral.",
                    position: Point(x: 0, y: 0), width: 130, height: 180, justified: true)
    let board = Worksheet(title: "Munkalap", text: "Bevezetés", textJustified: true, nodes: [node])
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(board))
    #expect(saved.textJustified == true)
    #expect(saved.nodes[0].justified == true)
    let svg = boardSVG(saved)
    // A tördelt sorok célszélességet kapnak; a szóközöket a böngésző tágítja (Public/justify.js), nem betűritkítás.
    #expect(svg.contains("data-justify=") && !svg.contains("lengthAdjust=\"spacing\""))
}

@Test func connectionTypesAndAppearances() throws {
    let from = Point(x: -100, y: 0)
    let to = Point(x: 100, y: 0)
    var edge = Connection(id: "wire", sourcePoint: from, target: ConnectionTarget(point: to), endArrow: false)
    func render() -> String { boardSVG(Worksheet(title: "Vonalak", edges: [edge])) }

    edge.type = .sCurve
    #expect(render().contains("M -100.000 0.000 L 100.000 0.000"))
    edge.target.point?.y = 60
    edge.appearance = .dotted
    let curve = render()
    #expect(curve.contains("C 0.000 0.000 0.000 60.000"))
    #expect(curve.contains("stroke-linecap=\"round\" stroke-dasharray=\"0 16.000\""))

    edge.type = .lightning
    edge.target.point = to
    edge.appearance = .plain
    edge.size = 2
    let zigzag = render()
    // A két vég egyenes (50 egység, rövid vonalon legfeljebb a hossz negyede: itt 50; a nyíl a vonal irányába mutat), köztük a cikcakk.
    #expect(zigzag.contains("L -50.000 0.000") && zigzag.contains("50.000 0.000 100.000 0.000"))
    #expect(zigzag.contains("stroke-width=\"5.000\"") && zigzag.contains("stroke-linecap=\"round\""))
    edge.size = nil
    #expect(edge.type.label == "Zigzag")
    edge.type = .arc
    #expect(render().contains("Q 0.000 -56.000"))
    edge.type = .rope
    #expect(render().contains("Q 0.000 170.000"))

    let previous = #"{"id":"wire","srcPt":{"x":0,"y":0},"target":{"point":{"x":50,"y":20}},"style":"rope"}"#
    let decoded = try JSONDecoder().decode(Connection.self, from: Data(previous.utf8))
    #expect(decoded.type == .rope && decoded.appearance == .plain && !decoded.hasEndArrow)
    let saved = String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self)
    #expect(!saved.contains("\"style\""))
}

@Test func arcWidthFollowsArrowDirectionsInSVG() throws {
    var edge = Connection(id: "arc", sourcePoint: Point(x: 0, y: 0),
                          target: ConnectionTarget(point: Point(x: 200, y: 0)),
                          type: .arc, size: 3, startArrow: false, endArrow: true)
    func render() -> String { boardSVG(Worksheet(title: "Íves vonal", edges: [edge])) }
    func widths(_ svg: String) throws -> [Int] {
        let suffix = try #require(svg.components(separatedBy: "data-wire-taper=\"\" d=\"M ").dropFirst().first)
        let drawing = try #require(suffix.components(separatedBy: " Z\"").first)
        let points = drawing.components(separatedBy: " L ").map { pair in pair.split(separator: " ").compactMap { Double($0) } }
        try #require(points.count == 66 && points.allSatisfy { $0.count == 2 })
        return [0, 16, 32].map { i in
            Int(hypot(points[i][0] - points[65 - i][0], points[i][1] - points[65 - i][1]).rounded())
        }
    }
    // 3-as méret (10,5): a vékony végtől (a vastagság negyede) a nyílig fokozatosan vastagodik; a nyílhegy ehhez méretezett.
    #expect(try widths(render()) == [3, 7, 11])
    #expect(render().contains("scale(30.500)"))
    edge.startArrow = true
    #expect(try widths(render()) == [11, 3, 11])
    edge.endArrow = false
    #expect(try widths(render()) == [11, 7, 3])
    edge.startArrow = false
    #expect(!render().contains("data-wire-taper"))
}

@Test func animatedConnectionsRoundTripAndRenderSVG() throws {
    var edge = Connection(id: "animated", sourcePoint: Point(x: 0, y: 0),
                          target: ConnectionTarget(point: Point(x: 100, y: 0)),
                          animated: true, startArrow: true, endArrow: true)
    edge = try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(edge))
    #expect(edge.animated == true)
    func render() -> String { boardSVG(Worksheet(title: "Animáció", edges: [edge])) }
    // Sima vonal: egy kis pötty fut végig az útvonalon; két nyílnál oda-vissza (a gradiens animáció megszűnt).
    #expect(!render().contains("wire-gradient"))
    #expect(render().contains(#"<circle class="wire-dot" r="3.000""#))
    #expect(render().contains(#"keyPoints="0;1;0" keyTimes="0;0.5;1" repeatCount="indefinite""#))
    #expect(render().contains(#"dur="3.000s""#))
    // A vastag stílus lüktetése megszűnt: a szár vastagsága és a nyílhegy nem animálódik.
    #expect(!render().contains("attributeName=\"stroke-width\"") && !render().contains("type=\"scale\" additive=\"sum\""))
    edge.label = "Inline"
    let above = render()
    #expect(!above.contains("clip-path="))
    #expect(above.contains(#"font-size="14.000" font-weight="400""#))
    edge.labelInLine = true
    edge = try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(edge))
    #expect(edge.labelInLine == true)
    let labeled = render()
    // A vonalba férő felirat kivágja a vonalat, a betűi nem nyomódnak össze.
    #expect(labeled.contains("wire-gap-animated") && !labeled.contains("textLength"))
    #expect(labeled.contains(#"data-arrow-end="target""#))
    edge.appearance = .dashed
    #expect(render().contains(##"clip-path="url(#wire-gap-animated)""##))
    #expect(render().contains(#"font-size="14.000" font-weight="400""#))
    edge.size = 2
    #expect(render().contains(#"font-size="17.000" font-weight="400""#))
    edge.size = nil
    edge.labelInLine = nil
    #expect(!render().contains("clip-path="))
    #expect(render().contains("attributeName=\"stroke-dashoffset\" values=\"0;-12.000;0\""))
    edge.appearance = .dotted
    edge.endArrow = false
    #expect(render().contains("attributeName=\"stroke-dashoffset\" values=\"0;16.000\""))
    edge.animated = false
    #expect(!render().contains("<animate"))
}

@Test func boxAnimationsRoundTripAndRenderSVG() throws {
    var box = Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0))
    for (mode, track): (BoxAnimation, String) in [
        (.pulse, "type=\"scale\""), (.blink, "attributeName=\"opacity\""),
        (.rock, "type=\"rotate\""), (.hop, "type=\"translate\""),
    ] {
        box.animation = mode
        let saved = try JSONDecoder().decode(Idea.self, from: JSONEncoder().encode(box))
        #expect(saved.animation == mode)
        let svg = boardSVG(Worksheet(title: "Animáció", nodes: [saved]))
        #expect(svg.contains("data-box-animation=\"\(mode.rawValue)\""))
        #expect(svg.contains(track))
        #expect(svg.contains("repeatCount=\"indefinite\""))
    }
    box.animation = BoxAnimation.none
    #expect(!boardSVG(Worksheet(title: "Animáció", nodes: [box])).contains("data-box-animation"))
}

@Test func wiresRunUnderTheBoxesAboveTheirContainers() throws {
    let container = Idea(id: "container", text: "Konténer", position: Point(x: 0, y: 0),
                         width: 600, height: 320, container: true)
    let source = Idea(id: "source", text: "Kezdőpont", position: Point(x: -120, y: 0), parent: container.id)
    let target = Idea(id: "target", text: "Végpont", position: Point(x: 120, y: 0), animation: .pulse, parent: container.id)
    let edge = Connection(id: "wire", source: source.id, target: ConnectionTarget(node: target.id))
    let raised = Idea(id: "raised", text: "Kiemelt", position: Point(x: 0, y: 200), elevated: true)
    let svg = boardSVG(Worksheet(title: "Rétegek", nodes: [raised, source, target, container], edges: [edge]), assetBase: "/retegek")
    let containerOffset = try #require(svg.range(of: ">Konté")).lowerBound
    let wireOffset = try #require(svg.range(of: "class=\"wire\"")).lowerBound
    let sourceOffset = try #require(svg.range(of: ">Kezdőpont")).lowerBound
    let targetOffset = try #require(svg.range(of: ">Végpont")).lowerBound
    let raisedOffset = try #require(svg.range(of: ">Kiemelt")).lowerBound
    // A vonal a végei konténere fölött, a végei dobozai és a Kiemelt objektum alatt fut (editor.js wireLayers).
    #expect(containerOffset < wireOffset && wireOffset < sourceOffset && wireOffset < targetOffset)
    #expect(wireOffset < raisedOffset)
    // Konténer nélkül a vonal minden doboz alatt van.
    let plain = boardSVG(Worksheet(title: "Rétegek", nodes: [Idea(id: "a", text: "Egyik", position: Point(x: 0, y: 0)),
                                                              Idea(id: "b", text: "Másik", position: Point(x: 400, y: 0))],
                                   edges: [Connection(id: "w", source: "a", target: ConnectionTarget(node: "b"))]))
    let wire = try #require(plain.range(of: "class=\"wire\"")).lowerBound
    #expect(try #require(plain.range(of: ">Egyik")).lowerBound > wire && (try #require(plain.range(of: ">Másik")).lowerBound) > wire)
    // A horgonyos vonal (a doboz eleméhez kötött) a horgony doboza fölött fut (döntés 2026-12-14: „saját doboza után”).
    var anchored = Connection(id: "h", source: "a", target: ConnectionTarget(node: "b"))
    anchored.target.anchor = "#gomb"
    let hooked = boardSVG(Worksheet(title: "Rétegek", nodes: [Idea(id: "a", text: "Egyik", position: Point(x: 0, y: 0)),
                                                               Idea(id: "b", text: "Másik", position: Point(x: 400, y: 0))],
                                    edges: [anchored]))
    let hook = try #require(hooked.range(of: "class=\"wire\"")).lowerBound
    #expect(try #require(hooked.range(of: ">Másik")).lowerBound < hook)
    // A dobozon belüli szabad helyre mutató vonal (a vászonról induló nyíl is) a saját doboza fölött, de a sorrendben
    // később következő doboz (itt egy másik konténer) alatt – nem kerül minden doboz fölé (2026-12-14, a konténerek fölé
    // került sima vonal hibája). A sima vonal (nincs belső vége) a dobozok alatt marad.
    let big = Idea(id: "big", text: "Nagy", position: Point(x: 0, y: 0), width: 400, height: 300)
    let small = Idea(id: "small", text: "Kicsi", position: Point(x: 300, y: 0))
    let cover = Idea(id: "cover", text: "Takaró", position: Point(x: 0, y: 0), width: 200, height: 120, container: true)
    var pointer = Connection(id: "p", sourcePoint: Point(x: -400, y: -300), target: ConnectionTarget(node: big.id))
    pointer.target.at = [0.25, 0.25]
    var inner = Connection(id: "i", source: small.id, target: ConnectionTarget(node: big.id))
    inner.target.at = [0.75, 0.5]
    let plainWire = Connection(id: "s", source: small.id, target: ConnectionTarget(node: big.id))
    let raisedBox = Idea(id: "kiemelt", text: "Kiemelt", position: Point(x: 0, y: 400), elevated: true)
    let pointed = boardSVG(Worksheet(title: "Rétegek", nodes: [big, cover, small, raisedBox], edges: [pointer, inner, plainWire]))
    let wires = pointed.components(separatedBy: "class=\"wire\"").count - 1
    #expect(wires == 3)
    let bigBox = try #require(pointed.range(of: ">Nagy")).upperBound
    let coverBox = try #require(pointed.range(of: ">Takaró")).lowerBound
    let firstWire = try #require(pointed.range(of: "class=\"wire\"")).lowerBound
    let afterBig = pointed[bigBox...].components(separatedBy: "class=\"wire\"").count - 1
    // A sima vonal a Nagy előtt (alatta), a két belső végű utána, és mind a Takaró konténer előtt (alatta).
    #expect(firstWire < bigBox && afterBig == 2)
    #expect(bigBox < coverBox && pointed[coverBox...].components(separatedBy: "class=\"wire\"").count - 1 == 0)
}

/// Egy vonalrétegben a feliratok a vonalak után állnak: más vonal nem takarja ki őket (editor.js WireLayer).
@Test func wireLabelsRenderAfterEveryWireOfTheirLayer() throws {
    let a = Idea(id: "a", text: "A", position: Point(x: 0, y: 0)), b = Idea(id: "b", text: "B", position: Point(x: 400, y: 0))
    let c = Idea(id: "c", text: "C", position: Point(x: 200, y: -200)), d = Idea(id: "d", text: "D", position: Point(x: 200, y: 200))
    let labelled = Connection(id: "elso", source: "a", target: ConnectionTarget(node: "b"), label: "Felirat")
    let crossing = Connection(id: "masodik", source: "c", target: ConnectionTarget(node: "d"))
    let svg = boardSVG(Worksheet(title: "Feliratok", nodes: [a, b, c, d], edges: [labelled, crossing]))
    let lines = svg.components(separatedBy: "class=\"wire-line\"").count - 1
    let label = try #require(svg.range(of: "class=\"wire-label\"")).lowerBound
    #expect(lines == 2 && String(svg[..<label]).components(separatedBy: "class=\"wire-line\"").count - 1 == 2)
}

/// Hullámvonal felirata: a két vég közti egyenes szakasz közepén, annak irányában, nem a hullám helyi ívéhez igazodva
/// (geometry.js measure; Tests/Editor/wires.mjs).
@Test func wavyLabelFollowsTheStraightLine() throws {
    let a = Idea(id: "a", text: "A", position: Point(x: -300, y: 0)), b = Idea(id: "b", text: "B", position: Point(x: 300, y: 0))
    // A Zigzag felirata is (2026-12-12).
    for type in [ConnectionType.wavy, .lightning] { for inline in [false, true] {
        var wave = Connection(id: "w", source: "a", target: ConnectionTarget(node: "b"), label: "Hullám")
        wave.type = type
        wave.labelInLine = inline
        let svg = boardSVG(Worksheet(title: "Hullám", nodes: [a, b], edges: [wave]))
        #expect(svg.contains(#"<text class="wire-label" transform="translate(0.000 0.000) rotate(0.000)""#), "\(type) \(inline)")
    } }
}

@Test func wiresBetweenBoxesInDifferentContainersRenderAboveBothContainers() throws {
    let first = Idea(id: "first", text: "Első", position: Point(x: 0, y: 0), width: 360, height: 300, container: true)
    let second = Idea(id: "second", text: "Második", position: Point(x: 500, y: 0), width: 360, height: 300, container: true)
    let a = Idea(id: "a", text: "A", position: Point(x: 0, y: 0), width: 100, height: 60, parent: first.id)
    let b = Idea(id: "b", text: "B", position: Point(x: 500, y: 0), width: 100, height: 60, parent: second.id)
    let edge = Connection(id: "wire", source: a.id, target: ConnectionTarget(node: b.id))
    let svg = boardSVG(Worksheet(title: "Két konténer", nodes: [a, b, first, second], edges: [edge]), assetBase: "/ket-kontener")
    let offset = { (text: String) in try #require(svg.range(of: ">" + text)).lowerBound }
    let wire = try #require(svg.range(of: "class=\"wire\"")).lowerBound
    #expect(try offset("Első") < wire)
    #expect(try offset("Második") < wire)
}

/// A vonalak kirajzolt útvonala a szerveren pontosan egyezzen a szerkesztőével: oda-vissza kötések eltolása a
/// vonalvastagság szerint, és a vonal vége a nyílhegy talpánál. Közös esetek: Tests/Fixtures/wires.json
/// (kliensoldali párja: Tests/Editor/wires.mjs, Public/geometry.js edgeGeometry / wireHeads / pairShift).
@Test func wirePathsMatchSharedFixtures() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/wires.json")
    enum Token: Decodable, Equatable {
        case command(String), number(Double)
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let number = try? value.decode(Double.self) { self = .number(number) } else { self = .command(try value.decode(String.self)) }
        }
    }
    struct Path: Decodable { let id: String; let path: [Token] }
    struct Case: Decodable { let name: String; let nodes: [Idea]; let edges: [Connection]; let paths: [Path]; let anchors: WebAnchors? }
    let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: fixture))
    #expect(cases.count >= 17)
    let line = try NSRegularExpression(pattern: #"<path class="wire-line"[^>]* d="([^"]*)""#)
    let piece = try NSRegularExpression(pattern: #"[A-Za-z]|-?[0-9]+(?:\.[0-9]+)?"#)
    for item in cases {
        let svg = boardSVG(Worksheet(title: "Vonalak", nodes: item.nodes, edges: item.edges), anchors: item.anchors ?? [:])
        let drawn = line.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { String(svg[Range($0.range(at: 1), in: svg)!]) }
        #expect(drawn.count == item.paths.count, "Vonalak száma eltér: \(item.name)")
        // A rajzban a vonalak rétegenként állnak (a dobozon belül végződő vonal a doboza fölött, a többi alatta: editor.js
        // wireLayers), nem a lap sorrendjében: minden elvárt útnak egy (még nem párosított) rajzolt út feleljen meg.
        var unmatched = drawn.map { d in
            piece.matches(in: d, range: NSRange(d.startIndex..., in: d)).map { match -> Token in
                let text = String(d[Range(match.range, in: d)!])
                return Double(text).map(Token.number) ?? .command(text)
            }
        }
        for expected in item.paths {
            let index = unmatched.firstIndex { tokens in
                tokens.count == expected.path.count && zip(tokens, expected.path).allSatisfy { actual, wanted in
                    switch (actual, wanted) {
                    case let (.number(a), .number(b)): abs(a - b) < 0.002
                    default: actual == wanted
                    }
                }
            }
            #expect(index != nil, "Eltérés: \(item.name) / \(expected.id)")
            if let index { unmatched.remove(at: index) }
        }
    }
}

/// A konténer szövegének körbefuttatása a szerveren pontosan egyezzen a szerkesztőével: közös esetek a
/// Tests/Fixtures/text-flow.json fájlban (kliensoldali párja: Tests/Editor/text-flow.mjs, Public/geometry.js labelLayout).
@Test func textFlowMatchesSharedFixtures() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/text-flow.json")
    struct Line: Decodable { let text: String; let x: Double; let y: Double; let anchor: String }
    struct Case: Decodable { let name: String; let nodes: [Idea]; let lines: [Line] }
    let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: fixture))
    #expect(cases.count >= 10)
    let row = try NSRegularExpression(pattern: #"<tspan text-anchor="(start|middle|end)"(?: data-justify="[^"]*")? x="([-0-9.]+)" y="([-0-9.]+)"[^>]*>([^<]*)</tspan>"#)
    for item in cases {
        let svg = boardSVG(Worksheet(title: "Körbefuttatás", nodes: item.nodes))
        let found = row.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { match in
            (1...4).map { String(svg[Range(match.range(at: $0), in: svg)!]) }
        }
        #expect(found.count == item.lines.count, "Sorok száma eltér: \(item.name)")
        for (actual, expected) in zip(found, item.lines) {
            let x = try #require(Double(actual[1])), y = try #require(Double(actual[2]))
            #expect(actual[0] == expected.anchor && actual[3] == expected.text && abs(x - expected.x) < 0.002 && abs(y - expected.y) < 0.002,
                    "Eltérés: \(item.name) – „\(expected.text)” (\(expected.x), \(expected.y)) helyett „\(actual[3])” (\(x), \(y))")
        }
    }
}

/// A .md GitHub-nézetének SVG-je: a csak képekből álló bekezdés képe valódi kép (a .md mellől, a mellékletcímen), a
/// szöveg közti kép és a nem engedett cím (data:, abszolút útvonal, alkönyvtár) az alt szövegével marad.
@Test func githubMarkdownImagesAreDrawn() throws {
    let file = "/api/attachment/proj/lap?inline=1&name=leiras.md"
    #expect(markdownImageAddress("kep.png", beside: file) == "/api/attachment/proj/lap?inline=1&name=" + encodeQuery("kep.png"))
    #expect(markdownImageAddress("szép%20kép.png", beside: file) == "/api/attachment/proj/lap?inline=1&name=" + encodeQuery("szép kép.png"))
    #expect(markdownImageAddress("https://example.com/a.png", beside: file) == "https://example.com/a.png")
    for rejected in ["data:image/png;base64,AA", "/etc/passwd", "kepek/a.png", "../a.png", "javascript:alert(1)", "a.png?x=1"] {
        #expect(markdownImageAddress(rejected, beside: file) == nil, "\(rejected)")
    }
    #expect(markdownImageAddress("a.png", beside: "/common/mappa/leiras.md") == "/common/mappa/a.png")
    let resolve: (String) -> String? = { markdownImageAddress($0, beside: file) }
    let alone = githubMarkdownSVG("# Cím\n\n![ábra](kep.png)\n\nVége", left: 0, top: 0, width: 320, ink: "#000000", surface: "#ffffff", imageAddress: resolve)
    let svg = alone.pieces.map(\.svg).joined()
    #expect(svg.contains("<image class=\"md-image\" href=\"/api/attachment/proj/lap?inline=1&amp;name=" + encodeQuery("kep.png") + "\""))
    #expect(!svg.contains(">ábra<"))
    let inline = githubMarkdownSVG("Szöveg ![ábra](kep.png) közben", left: 0, top: 0, width: 320, ink: "#000000", surface: "#ffffff", imageAddress: resolve)
    #expect(!inline.pieces.map(\.svg).joined().contains("<image") && inline.pieces.map(\.svg).joined().contains("ábra"))
    let none = githubMarkdownSVG("![ábra](kep.png)", left: 0, top: 0, width: 320, ink: "#000000", surface: "#ffffff")
    #expect(!none.pieces.map(\.svg).joined().contains("<image"))
}

/// GitHub-nézet (.md fájldoboz): GFM-kiterjesztések, a saját kódszínezőnk, nyers HTML nélkül.
@Test func githubViewFollowsNotebookRules() throws {
    let pitch = 1.6 * 16
    let layout = githubMarkdownSVG("Egy\n\n# Cím\n\nKettő\n\n```\nkód\n```", left: 0, top: 0, width: 400, ink: "#000000", surface: "#ffffff",
                                   base: 16, pitch: pitch)
    for piece in layout.pieces { #expect(abs(piece.top / pitch - (piece.top / pitch).rounded()) < 0.001) }
    #expect(abs(layout.height / pitch - (layout.height / pitch).rounded()) < 0.001)
    // Egy (1 sor) + köz + Cím (2 sor: 40 px > 25,6) + köz + Kettő + köz + kód (1 sor) = 8 sorköz.
    #expect(abs(layout.height - 8 * pitch) < 0.01, "\(layout.pieces.map { ($0.top / pitch, $0.bottom / pitch) })")
}

@Test func githubMarkdownRendersGFM() throws {
    let source = """
        # Cím

        | A | B |
        |:--|--:|
        | 1 | ~~2~~ |

        - [x] kész
        - [ ] nyitott

        Lásd https://example.com és <script>alert(1)</script> \u{E000}0\u{E001}

        ```swift
        let a = 1 // x
        ```

        ```ismeretlen
        <b>x</b>
        ```
        """
    let html = githubMarkdownHTML(source)
    #expect(html.contains("<table>") && html.contains("<th align=\"left\">A</th>") && html.contains("<del>2</del>"))
    #expect(html.contains("<input type=\"checkbox\" checked=\"\" disabled=\"\" />") && html.contains("<a href=\"https://example.com\">"))
    #expect(html.contains("<span class=\"hl-k\">let</span>") && html.contains("<span class=\"hl-c\">// x</span>"))
    #expect(html.contains("&lt;b&gt;x&lt;/b&gt;") && !html.contains("<script>") && !html.contains("\u{E000}"))
    #expect(!githubMarkdownHTML("a\nb").contains("<br"))
}

/// A szerkesztő fejlécében a mappa főlapja is az útvonal része, ⦿ jellel; a mappa gombja ilyenkor sima link.
@Test func headerShowsMainSheet() {
    let main = siteHeader(path: "projekt/mappa", user: nil, csrf: nil, editing: true, here: "/projekt/mappa/?map", main: "Terv <1>")
    #expect(main.contains("⦿ Terv &lt;1&gt;</span>") && main.components(separatedBy: "aria-current").count == 2)
    #expect(main.contains("crumb\" title=\"mappa\" aria-label=\"mappa\" href=\"/projekt/mappa/?map\""))
    #expect(!siteHeader(path: "projekt/lap", user: nil, csrf: nil, editing: true, here: "/projekt/?map").contains("⦿"))
}

/// Több egymás utáni szóköz a .md nézetében megmarad; egyetlen szóköz és a címkék belseje változatlan.
@Test func markdownKeepsRepeatedSpaces() {
    #expect(githubMarkdownHTML("a  b c").contains("a<span class=\"md-sp\">  </span>b c"))
    #expect(!githubMarkdownHTML("a b").contains("md-sp"))
}

/// Ha a sima doboz nem minden sora fér ki, az utolsó látható sor helyén „•••” áll; a többi sor szövege nem látszik.
@Test func overflowingBoxEndsWithDots() {
    let text = (1...20).map { "sor\($0)" }.joined(separator: "\n")
    func svg(_ height: Double) -> String {
        renderWorksheetCanvas(Worksheet(title: "Hosszú", nodes: [Idea(id: "doboz", text: text, position: Point(x: 0, y: 0), width: 200, height: height)]),
                              siteHost: nil, assetBase: "/hosszu")
    }
    #expect(svg(100).contains(">•••</tspan>") && svg(100).contains(">sor1</tspan>") && !svg(100).contains(">sor20</tspan>"))
    #expect(!svg(900).contains("•••") && svg(900).contains(">sor20</tspan>"))
}

/// A szövegfájl doboza nem lehet nagybetűs (a régi lapok `uppercase` mezője sem hat rá); a „Nyers nézet” mentődik.
@Test func textFileBoxFlags() throws {
    var node = Idea(id: "fajl", type: "text", text: "", position: Point(x: 0, y: 0))
    node.uppercase = true
    node.rawText = true
    #expect(!nodeClasses(node).contains("is-uppercase"))
    #expect(try JSONDecoder().decode(Idea.self, from: JSONEncoder().encode(node)).rawText == true)
}

/// „Disable Wrap”: a hosszú sor egyetlen sorban marad, a kép vízszintes sávot is mutat, és a vízszintes görgetés eltolja a szöveget; alapból
/// (kikapcsolva) a sor törik. A tabulátor négy oszlopig tart.
@Test func noWrapKeepsLongLines() throws {
    let long = (0..<60).map { "szó\($0)" }.joined(separator: "_"), text = "rövid\n" + long + "\n\ta\nab\tc"
    var node = Idea(id: "fajl", type: "text", text: "", position: Point(x: 0, y: 0), width: 300, height: 200)
    node.file = CanvasFile(asset: "file-1", filename: "jegyzet.txt")
    func draw() -> String {
        StaticRest.$scrollbars.withValue(true) { StaticRest.$contentOnly.withValue(true) {
            staticFileBox(node, file: node.file!, url: "/a", download: "/a", text: text, chrome: "", framed: "", publicMark: "", graphics: nil, darkPage: false)
        } }
    }
    let wrapped = draw()
    #expect(!wrapped.contains("text-area-") && wrapped.components(separatedBy: "<text ").count > 5)
    node.noWrap = true
    let free = draw()
    #expect(free.components(separatedBy: "<text ").count == 5)
    #expect(free.contains("szó0_szó1_szó2_") && free.contains("text-area-fajl"))
    #expect(free.contains(">\u{00A0}\u{00A0}\u{00A0}\u{00A0}a<") && free.contains(">ab \u{00A0}c<"))
    // Egyetlen (vízszintes) sáv; a magasság elfér.
    let bars = try #require(free.components(separatedBy: "rest-scrollbars").last)
    #expect(bars.components(separatedBy: "<rect").count == 2 && bars.contains("height=\"7\""))
    node.scroll = Point(x: 120, y: 0)
    #expect(draw().contains("translate(-252 -84)"))
    #expect(try JSONDecoder().decode(Idea.self, from: JSONEncoder().encode(node)).noWrap == true)
}

/// A doboz megjegyzése (fájl-, előnézetes, grafikondoboz) sima szöveg, nem markdown: a jelek változatlanul, a sortörések megmaradnak.
@Test func boxCommentIsPlainText() throws {
    var node = Idea(id: "fajl", type: "text", text: "**nem félkövér**\n# nem cím <b>", position: Point(x: 0, y: 0))
    node.file = CanvasFile(asset: "file-1", filename: "jegyzet.txt")
    let svg = boardSVG(Worksheet(title: "Megjegyzés", nodes: [node]), assetBase: "/megjegyzes", fileText: { _ in "x" })
    #expect(svg.contains("node-below") && svg.contains(">**nem félkövér**<") && svg.contains("># nem cím &lt;b&gt;<"))
    #expect(!svg.contains("<strong>nem félkövér</strong>"))
}

/// A doboz szövege sima szöveg: a markdown-jelek, a behúzás és a szóközök változatlanul látszanak, egy betűmérettel.
@Test func boxTextIsPlainText() throws {
    let box = Idea(id: "doboz", text: "# Cím **félkövér**\n  - `elem`  <b>", position: Point(x: 0, y: 0), width: 300, height: 120, alignment: .left)
    let svg = renderWorksheetCanvas(Worksheet(title: "Sima", nodes: [box]), siteHost: nil, assetBase: "/sima")
    #expect(svg.contains("># Cím **félkövér**</tspan>") && svg.contains(">  - `elem`  &lt;b&gt;</tspan>"))
    #expect(!svg.contains("md-source") && !svg.contains("font-weight=\"700\""))
    #expect(UserPreferences(markdownView: "source").markdownView == "source")
}

@Test func formerAutoLayoutKeyLoadsAsTextFlow() throws {
    // A 2026-11-25-i első változat `autoLayout` néven írta a szövegkörbefuttatás kapcsolóját.
    let data = Data(#"{"id":"group","type":"box","text":"Konténer","pos":{"x":0,"y":0},"w":300,"h":200,"container":true,"autoLayout":false}"#.utf8)
    let box = try JSONDecoder().decode(Idea.self, from: data)
    #expect(box.textFlow == false)
    let saved = String(decoding: try JSONEncoder().encode(box), as: UTF8.self)
    #expect(saved.contains("\"textFlow\":false") && !saved.contains("autoLayout"))
}

@Test func boxesAboveAContainerAlsoCoverItsContents() throws {
    let container = Idea(id: "container", text: "Konténer", position: Point(x: 0, y: 0),
                         width: 300, height: 300, container: true)
    let child = Idea(id: "child", text: "Tartalom", position: Point(x: 0, y: 0), width: 100, height: 60, parent: container.id)
    let cover = Idea(id: "cover", text: "Rálógó doboz", position: Point(x: 150, y: 0), width: 500, height: 400)
    let svg = boardSVG(Worksheet(title: "Kitakarás", nodes: [cover, child, container]), assetBase: "/kitakaras")
    let offset = { (text: String) in try #require(svg.range(of: ">" + text)).lowerBound }
    #expect(try offset("Konté") < offset("Tartalom"))
    #expect(try offset("Tartalom") < offset("Rálógó"))
}

@Test(arguments: [
    (Shape.triangle, 3, "30.000"),
    (.pentagon, 5, "55.587"),
    (.hexagon, 6, "60.000"),
    (.parallelogram, 4, "53.250"),
])
func polygonBoxesRoundTrip(shape: Shape, corners: Int, borderX: String) throws {
    let box = Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0), width: 120, height: 80, shape: shape)
    let edge = Connection(id: "wire", source: box.id, target: ConnectionTarget(point: Point(x: 200, y: 0)), endArrow: false)
    let sheet = Worksheet(title: "Sokszögek", nodes: [box], edges: [edge])
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sheet))
    #expect(saved.nodes.first?.shape == shape)
    let svg = boardSVG(saved, assetBase: "/polygons")
    let polygon = try #require(svg.components(separatedBy: "<polygon points=\"").dropFirst().first)
    #expect(polygon.prefix(while: { $0 != "\"" }).split(separator: " ").count == corners)
    #expect(svg.contains("M \(borderX) 0.000 L 200.000 0.000"))
}

@Test func experimentalAnchorsLoadAsAutomaticConnections() throws {
    let box = Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0), width: 120, height: 80, shape: .rectangle)
    var second = box
    second.id = "second"
    second.position = Point(x: 200, y: 60)
    let data = Data(#"{"id":"wire","source":"box","sourceAnchor":"n","target":{"node":"second","anchor":"sw"}}"#.utf8)
    let edge = try JSONDecoder().decode(Connection.self, from: data)
    let sheet = Worksheet(title: "Pontok", nodes: [box, second], edges: [edge])
    try sheet.validate()
    // A vonal 1 egységgel a nyílhegy talpa alá fut (12,5 képponttal a végpont előtt).
    #expect(boardSVG(sheet).contains("M 60.000 18.000 L 128.027 38.408"))
    let encoded = String(decoding: try JSONEncoder().encode(edge), as: UTF8.self)
    #expect(!encoded.lowercased().contains("anchor"))
}

/// Szabad helyre (CTRL) kötött vonalvég: `at` / `srcAt` arányok a dobozon belül; érvénytelen hely
/// eldobva (a vég a doboz széléhez kötődik); más helyre mutató vonal ugyanarra a dobozpárra nem ismétlődő útvonal.
@Test func freePlacedConnectionEnds() throws {
    let box = Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0), width: 120, height: 80, shape: .rectangle)
    var second = box
    second.id = "second"
    second.text = "Kép"
    second.position = Point(x: 300, y: 0)
    let decode = { (json: String) in try JSONDecoder().decode(Connection.self, from: Data(json.utf8)) }
    let placed = try decode(#"{"id":"e1","source":"box","srcAt":[0.9,0.1],"target":{"node":"second","at":[0.25,0.75]}}"#)
    #expect(placed.sourceAt == [0.9, 0.1] && placed.target.at == [0.25, 0.75])
    let encoded = try JSONEncoder().encode(placed)
    #expect(String(decoding: encoded, as: UTF8.self).contains(#""srcAt":["#))
    #expect(try JSONDecoder().decode(Connection.self, from: encoded) == placed)
    // Kívül eső, hiányos vagy pont végen álló hely nem marad meg.
    for json in [#"{"id":"x","source":"box","srcAt":[1.5,0],"target":{"node":"second","at":[0.5]}}"#,
                 #"{"id":"x","sourcePoint":{"x":0,"y":0},"srcAt":[0.5,0.5],"target":{"point":{"x":9,"y":9},"at":[0.5,0.5]}}"#] {
        let edge = try decode(json)
        #expect(edge.sourceAt == nil && edge.target.at == nil, "\(json)")
    }
    // Két vonal ugyanarra a dobozpárra: más szabad helyre mutatva érvényes, ugyanarra a helyre ismétlődés.
    let other = try decode(#"{"id":"e2","source":"box","target":{"node":"second","at":[0.5,0.5]}}"#)
    try Worksheet(title: "Pontok", nodes: [box, second], edges: [placed, other]).validate()
    #expect(throws: (any Error).self) { try Worksheet(title: "Pontok", nodes: [box, second], edges: [other, Connection(id: "e3", source: "box", target: other.target)]).validate() }
    // A vonal a doboz belsejében ér véget (12,5 képponttal a pont előtt, a nyílhegy talpa alatt): a cél (255, 20).
    let svg = boardSVG(Worksheet(title: "Pontok", nodes: [box, second], edges: [placed]))
    #expect(svg.contains("M 48.500 -31.883 L 257.329 17.032"), "\(svg)")
    #expect(worksheetMarkdown(Worksheet(title: "Pontok", nodes: [box, second], edges: [placed])).contains("Doboz › 90% · 10% → Kép › 25% · 75%"))
}

/// Nagy weboldal-elemre (CTRL) kötött vég: a horgony mellett arányos hely az elemen belül. Ismert elemhelynél a vég az
/// elem téglalapján belüli pontban áll; ismeretlennél a hely nem számít. Ugyanarra az elemre más helyre kötött vonal nem ismétlődés.
@Test func anchoredEndKeepsPlaceWithinElement() throws {
    let box = Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0), width: 120, height: 80, shape: .rectangle)
    var page = box
    page.id = "web"
    page.text = "Oldal"
    page.position = Point(x: 300, y: 0)
    page.width = 200
    page.height = 200
    let decode = { (json: String) in try JSONDecoder().decode(Connection.self, from: Data(json.utf8)) }
    let edge = try decode(##"{"id":"e1","source":"box","srcAnchor":"#fej","srcAt":[0.5,0.5],"target":{"node":"web","anchor":"#kartya","at":[0.75,0.25]}}"##)
    #expect(edge.target.anchor == "#kartya" && edge.target.at == [0.75, 0.25] && edge.sourceAnchor == "#fej" && edge.sourceAt == [0.5, 0.5])
    #expect(try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(edge)) == edge)
    let other = Connection(id: "e2", source: "box", target: ConnectionTarget(node: "web", anchor: "#kartya", at: [0.1, 0.9]))
    try Worksheet(title: "Elem", nodes: [box, page], edges: [edge, other]).validate()
    // Elem a doboz bal felső negyedében: (200..300, -100..0) → a 75% · 25% pont (275, -75), a nyílhegy előtte ér véget.
    let anchors: WebAnchors = ["web": ["#kartya": [0, 0, 0.5, 0.5]]]
    let target = Connection(id: "e3", source: "box", target: ConnectionTarget(node: "web", anchor: "#kartya", at: [0.75, 0.25]))
    let line = try NSRegularExpression(pattern: #"<path class="wire-line"[^>]* d="M [-0-9.]+ [-0-9.]+ L ([-0-9.]+) ([-0-9.]+)""#)
    func end(_ svg: String) -> (Double, Double)? {
        guard let match = line.firstMatch(in: svg, range: NSRange(svg.startIndex..., in: svg)) else { return nil }
        return (Double(svg[Range(match.range(at: 1), in: svg)!])!, Double(svg[Range(match.range(at: 2), in: svg)!])!)
    }
    let known = try #require(end(boardSVG(Worksheet(title: "Elem", nodes: [box, page], edges: [target]), anchors: anchors)))
    let reach = ((275 - known.0) * (275 - known.0) + (-75 - known.1) * (-75 - known.1)).squareRoot()
    // A nyílhegy (13,5, a szár 1 egységgel alá fut) és a pontnyi ál-doboz fél képpontja.
    #expect(abs(reach - 13) < 0.1, "\(known)")
    // Ismeretlen elemhely: mintha nem is lenne hely (a doboz széle).
    let plain = Connection(id: "e3", source: "box", target: ConnectionTarget(node: "web"))
    #expect(end(boardSVG(Worksheet(title: "Elem", nodes: [box, page], edges: [target]))).map { "\($0)" } == end(boardSVG(Worksheet(title: "Elem", nodes: [box, page], edges: [plain]))).map { "\($0)" })
    #expect(worksheetMarkdown(Worksheet(title: "Elem", nodes: [box, page], edges: [target])).contains("Oldal › `#kartya` · 75% · 25%"))
}

/// BUGS.md: kikapcsolt előnézetnél (`staticPreview`) a linkes doboz szövege csak a dobozban látszik, alatta nem ismétlődik.
@Test func staticPreviewLinkBoxShowsTextOnlyOnce() {
    var withPreview = Idea(id: "kartya", type: "preview", text: "Egyszer látszik", position: Point(x: 0, y: 0),
                           link: NodeLink(kind: .url, target: "https://example.com"))
    #expect(boardSVG(Worksheet(title: "Link", nodes: [withPreview])).contains("node-below"))
    withPreview.staticPreview = true
    let svg = boardSVG(Worksheet(title: "Link", nodes: [withPreview]))
    #expect(!svg.contains("node-below"))
    #expect(svg.contains("Egyszer látszik"))
}

/// A szabad végű vonal (legalább az egyik vége a vásznon áll) minden doboz mögött van, a két dobozt összekötő is.
@Test func freeEndedWireRunsBehindTheBoxes() throws {
    let a = Idea(id: "a", text: "A", position: Point(x: 0, y: 0)), b = Idea(id: "b", text: "B", position: Point(x: 400, y: 0))
    let free = Connection(id: "szabad", source: "a", target: ConnectionTarget(node: nil, point: Point(x: 200, y: 300)))
    var loose = Connection(id: "laza", source: nil, target: ConnectionTarget(node: "b", point: nil))
    loose.sourcePoint = Point(x: 200, y: -300)
    let tied = Connection(id: "kotott", source: "a", target: ConnectionTarget(node: "b", point: nil))
    let sheet = Worksheet(title: "Rétegek", nodes: [a, b], edges: [free, loose, tied])
    try sheet.validate()
    let svg = boardSVG(sheet)
    let firstBox = try #require(svg.range(of: "class=\"node-surface\"")).lowerBound
    // A vonalak csoportja (`class="wire"`): mind a dobozok előtt (a két dobozt összekötő is: a vonal a dobozok alatt fut).
    let wires = svg.components(separatedBy: "class=\"wire\"").count - 1
    let before = String(svg[..<firstBox]).components(separatedBy: "class=\"wire\"").count - 1
    #expect(wires == 3 && before == 3)
}

@Test func chartIsAStandaloneObjectFedByTheConnectedTable() throws {
    var table = Idea(id: "adat", type: "csv", file: CanvasFile(asset: "adat.csv", filename: "adat.csv"), position: Point(x: 0, y: 0))
    table.width = 300; table.height = 200
    var chart = Idea(id: "rajz", type: "chart", position: Point(x: 500, y: 0))
    chart.width = 380; chart.height = 260
    chart.chart = ChartSettings(kind: "line", labels: 0, values: [1, 2], header: nil)
    let note = Idea(id: "doboz", text: "Megjegyzés", position: Point(x: 500, y: 400))
    let link = Connection(id: "adatvonal", source: "adat", target: ConnectionTarget(node: "rajz", point: nil))
    let arrow = Connection(id: "nyil", source: "doboz", target: ConnectionTarget(node: "rajz", point: nil))
    var sheet = Worksheet(title: "Grafikon", nodes: [table, chart, note], edges: [link, arrow])
    try sheet.validate()
    sheet = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sheet))
    #expect(sheet.nodes[1].chart == chart.chart && sheet.nodes[1].file == nil)

    let text: (Idea) -> String? = { _ in "Hónap;Bevétel\nJan;1\n" }
    let viewer = boardSVG(sheet, assetBase: "/projekt/lap", fileText: text)
    // Adatvonal: nyíl nélkül, mindkét végén félkorong; a másik dobozból jövő vonal közönséges nyíl marad.
    #expect(viewer.components(separatedBy: "data-plug").count == 3)
    #expect(!viewer.contains("id=\"arrow-adatvonal\"") && viewer.contains("id=\"arrow-nyil\""))
    // Az adatvonal a két doboz egymás felé eső oldalának közepéhez csatlakozik, és minden objektum mögött van.
    #expect(viewer.contains("translate(150.000 0.000)") && viewer.contains("translate(310.000 0.000)"))
    let plug = try #require(viewer.range(of: "data-plug")), firstBox = try #require(viewer.range(of: "class=\"node-surface\""))
    #expect(plug.lowerBound < firstBox.lowerBound)
    // A táblázat rácsa szögletes, a (3,2 px-es) keret teljesen kívül áll, csak a külső íve kerek (2026-12-18); a grafikoné a szokásos.
    #expect(viewer.contains(#"x="-151.600" y="-101.600" width="303.200" height="203.200" rx="1.600""#) && viewer.contains(#"width="380.000" height="260.000" rx="12""#))

    // Bekötött táblázat nélkül (a táblázat törlése után) a grafikon megmarad, üresen.
    var alone = sheet
    alone.nodes.removeFirst()
    alone.edges.removeFirst()
    try alone.validate()
    let empty = boardSVG(alone, assetBase: "/projekt/lap", fileText: text)
    #expect(!empty.contains("data-plug"))
    // Szkript nélküli kimenet (SVG-export, előnézeti kép): a grafikon doboza üres.
    #expect(!boardSVG(sheet, fileText: text).contains("node-chart\""))

    // Érvénytelen beállítás; grafikon-beállítás más típuson; fájl a grafikonon: a lap nem menthető.
    for wrong in [ChartSettings(kind: "radar"), ChartSettings(kind: "pie", labels: -2), ChartSettings(kind: "line", values: Array(0..<9))] {
        var bad = sheet
        bad.nodes[1].chart = wrong
        #expect(throws: (any Error).self) { try bad.validate() }
    }
    var bad = sheet
    bad.nodes[0].chart = chart.chart
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = sheet
    bad.nodes[1].file = CanvasFile(asset: "adat.csv", filename: "adat.csv")
    #expect(throws: (any Error).self) { try bad.validate() }
}

@Test func structureContainerStoresNamedBoxesAndDrawsADataLink() throws {
    var source = Idea(id: "forras", type: "code", file: CanvasFile(asset: "file-1", filename: "adat.json"), position: Point(x: 0, y: 0))
    source.width = 200; source.height = 120
    var box = Idea(id: "kontener", text: "", position: Point(x: 400, y: 0))
    box.width = 300; box.height = 200; box.container = true; box.list = false; box.boxName = "adat.json"
    box.structure = StructureSettings(digest: "0123456789abcdef01234567", boxes: "abcdef0123456789abcdef01")
    var item = Idea(id: "0123456789abcdef0123456789abcdef", text: "teszt", position: Point(x: 400, y: 20))
    item.parent = "kontener"; item.boxName = "name"; item.alignment = .left
    let link = Connection(id: "adatvonal", source: "forras", target: ConnectionTarget(node: "kontener", point: nil))
    var sheet = Worksheet(title: "Struktúra", nodes: [source, box, item], edges: [link])
    try sheet.validate()
    let encoded = String(decoding: try JSONEncoder().encode(sheet), as: UTF8.self)
    #expect(encoded.contains("\"name\":\"name\"") && encoded.contains("\"list\":false"))
    sheet = try JSONDecoder().decode(Worksheet.self, from: Data(encoded.utf8))
    #expect(sheet.nodes[1].structure == box.structure && sheet.nodes[1].list == false && sheet.nodes[2].boxName == "name")
    // A rövid név (kereső, akadálymentes felirat) a doboz neve.
    #expect(sheet.nodes[2].name == "name")

    // A .json forrás és a konténer közti vonal adatvonal (félkorong, nyíl nélkül); más kiterjesztésnél közönséges vonal.
    let text: (Idea) -> String? = { _ in "{\"name\": \"teszt\"}" }
    let viewer = boardSVG(sheet, assetBase: "/projekt/lap", fileText: text)
    #expect(viewer.components(separatedBy: "data-plug").count == 3 && !viewer.contains("id=\"arrow-adatvonal\""))
    // A név a doboz fölött, mindig középre zárva (a szöveg igazításától függetlenül); a konténer neve után halvány {} jel.
    #expect(viewer.contains(#"<text class="node-name" text-anchor="middle""#) && viewer.contains(#"<tspan x="0.000" y="-48.000">name</tspan>"#))
    #expect(viewer.contains(#"adat.json <tspan class="node-name-marker" opacity="0.5" font-weight="400">{}</tspan>"#))
    var plain = sheet
    plain.nodes[0].file = CanvasFile(asset: "file-1", filename: "adat.css")
    #expect(!boardSVG(plain, assetBase: "/projekt/lap", fileText: text).contains("data-plug"))
    plain = sheet
    plain.nodes[1].structure = nil
    #expect(!boardSVG(plain, assetBase: "/projekt/lap", fileText: text).contains("data-plug"))

    // Struktúra-beállítás és list jelző csak sima dobozon; az ujjlenyomatok azonosító-formájúak; a név legfeljebb 255
    // karakter, sortörés nélkül, csak dobozon.
    var bad = sheet
    bad.nodes[0].structure = StructureSettings()
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = sheet
    bad.nodes[1].structure = StructureSettings(digest: "Nem jó")
    #expect(throws: (any Error).self) { try bad.validate() }
    // A séma-nézet (`kind: "schema"`) megmarad; más nézet nem érvényes.
    var schema = sheet
    schema.nodes[1].structure = StructureSettings(kind: "schema")
    try schema.validate()
    let decoded = try JSONDecoder().decode(Worksheet.self, from: try JSONEncoder().encode(schema))
    #expect(decoded.nodes[1].structure?.kind == "schema")
    bad = sheet
    bad.nodes[1].structure = StructureSettings(kind: "yaml")
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = sheet
    bad.nodes[0].list = true
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = sheet
    bad.nodes[2].boxName = String(repeating: "x", count: 256)
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = sheet
    bad.nodes[2].boxName = "két\nsor"
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = sheet
    bad.nodes[0].boxName = "fájl"
    #expect(throws: (any Error).self) { try bad.validate() }
    var long = sheet
    long.nodes[2].boxName = String(repeating: "é", count: 255)
    try long.validate()

    // Swift-forrás: a .swift is forrás; a név előtti halvány jel (nameNote) és a számított érték szaggatott kerete.
    var swift = sheet
    swift.nodes[0].file = CanvasFile(asset: "file-1", filename: "Modell.swift")
    swift.nodes[2].nameNote = "ƒ"; swift.nodes[2].computed = true
    try swift.validate()
    swift = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(swift))
    #expect(swift.nodes[2].nameNote == "ƒ" && swift.nodes[2].computed == true)
    let drawn = boardSVG(swift, assetBase: "/projekt/lap", fileText: text)
    #expect(drawn.components(separatedBy: "data-plug").count == 3)
    #expect(drawn.contains(#"<tspan class="node-name-marker" opacity="0.5" font-weight="400">ƒ</tspan> name</tspan>"#))
    #expect(drawn.contains(#"stroke-dasharray="7 5""#))
    bad = swift
    bad.nodes[0].nameNote = "x"
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = swift
    bad.nodes[2].nameNote = String(repeating: "x", count: 25)
    #expect(throws: (any Error).self) { try bad.validate() }
    bad = swift
    bad.nodes[0].computed = true
    #expect(throws: (any Error).self) { try bad.validate() }

    // Kézi szélesség (átméretezés a struktúrában): tárolódik; csak dobozon, 64–4096.
    var sized = swift
    sized.nodes[1].layoutWidth = 640; sized.nodes[1].layoutHeight = 480
    try sized.validate()
    sized = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sized))
    #expect(sized.nodes[1].layoutWidth == 640 && sized.nodes[1].layoutHeight == 480)
    bad = sized
    bad.nodes[1].layoutHeight = 20
    #expect(throws: (any Error).self) { try bad.validate() }
    for wrong in [10.0, 5000, .infinity] {
        bad = sized
        bad.nodes[1].layoutWidth = wrong
        #expect(throws: (any Error).self) { try bad.validate() }
    }
    bad = sized
    bad.nodes[0].layoutWidth = 300
    #expect(throws: (any Error).self) { try bad.validate() }

    // Összecsukott konténer: a tartalma nem rajzolódik, a rá mutató vonal a konténerhez fut; csak dobozon.
    var folded = sized
    folded.nodes[1].collapsed = true
    folded.edges.append(Connection(id: "belso", source: "forras", target: ConnectionTarget(node: folded.nodes[2].id, point: nil)))
    try folded.validate()
    folded = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(folded))
    #expect(folded.nodes[1].collapsed == true)
    let view = collapsedView(folded)
    #expect(view.nodes.map(\.id) == ["forras", "kontener"])
    #expect(view.edges.first { $0.id == "belso" }?.target.node == "kontener")
    let drawnFolded = boardSVG(folded, assetBase: "/projekt/lap", fileText: text)
    #expect(drawn.contains(#"</tspan> name</tspan>"#) && !drawnFolded.contains(#"</tspan> name</tspan>"#) && drawnFolded.contains("adat.json"))
    bad = folded
    bad.nodes[0].collapsed = true
    #expect(throws: (any Error).self) { try bad.validate() }
}

/// A doboz nevének tördelése a szerveren pontosan egyezzen a szerkesztőével (Public/geometry.js nameLayout).
/// Közös esetek: Tests/Fixtures/box-names.json (kliensoldali párja: Tests/Editor/box-names.mjs).
@Test func boxNamesMatchSharedFixtures() throws {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/box-names.json")
    struct Case: Decodable { let name: String; let note: String?; let list: Bool?; let width: Double; let lines: [String]; let height: Double }
    let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: fixture))
    #expect(cases.count >= 10)
    for item in cases {
        var node = Idea(id: "n", text: "", position: Point(x: 0, y: 0))
        node.boxName = item.name; node.nameNote = item.note; node.list = item.list; node.width = item.width
        let layout = nameLayout(node)
        #expect((layout?.lines ?? []) == item.lines, "\(item.name.prefix(30))")
        #expect((layout?.height ?? 0) == item.height, "\(item.name.prefix(30))")
    }
}

/// Színezett kódfájl: az önálló SVG-ben (letöltés, előnézeti kép) a színek attribútumként (kiszámolt oklab-keverék),
/// stíluslap nélkül; a megtekintő oldalon a HTML-es változat (osztályok, app.css).
@Test func standaloneSVGEmbedsCodeColours() throws {
    let position = Point(x: 0, y: 0)
    let code = Idea(id: "code", type: "code", file: CanvasFile(asset: "file-code", filename: "adat.json"), position: position)
    let sheet = Worksheet(title: "Kód", nodes: [code])
    try sheet.validate()
    let text: (Idea) -> String? = { _ in "{\"a\": true}" }
    let exported = boardSVG(sheet, fileText: text)
    #expect(exported.contains(">true</tspan>") && !exported.contains("hl-k") && !exported.contains("<style>"))
    var plain = sheet
    plain.nodes[0].file?.filename = "adat.py"
    #expect(!boardSVG(plain, fileText: text).contains("<style>"))
}

/// „Tartalom a dobozhoz” táblázat: saját, SVG-vel skálázott foreignObject (torzítás nélkül), a jegyzet üres; a beállítás
/// mentés után is megmarad.
@Test func contentFitTableIsScaledAsAWhole() throws {
    let text = #"{"format":"thinknodes-table","id":"tbl-fit","sheets":[{"cells":{},"grid":true,"id":"sh-1","name":"Munka1","size":{"cols":5,"rows":20}}],"styles":[{}],"version":2}"#
    var node = Idea(id: "tb", type: "table", file: CanvasFile(asset: "file-tb", filename: "t.table"), position: Point(x: 0, y: 0))
    node.width = 420
    node.height = 260
    node.contentFit = true
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(Worksheet(title: "Táblázat", nodes: [node])))
    #expect(saved.nodes[0].contentFit == true)
    let svg = boardSVG(saved, fileText: { _ in text })
    // Margó nélkül, a doboz bal felső sarkából (2026-12-08): 20 sor × 24 px + 1 = 481 magas; 260 / 481 = 0,5405 (a
    // szélesség: 420 / 401 = 1,047 – a kisebb számít).
    #expect(svg.contains(#"<g class="table-fit" transform="translate(-210 -130) scale(0.541)">"#))
    // Legfeljebb 2%-os aránykülönbség (pl. kerekítés, más által módosított tábla): a tábla mindkét irányban a dobozra feszül.
    var near = saved.nodes[0]
    near.width = 401; near.height = 485
    let stretched = boardSVG(Worksheet(title: "Táblázat", nodes: [near]), fileText: { _ in text })
    #expect(stretched.contains(#"scale(1 1.008)"#) || stretched.contains(#"scale(1.000 1.008)"#))
    // A tábla mérete a vágásban: 5 × 80 + 1 széles, 481 magas.
    #expect(svg.contains(#"<rect width="401" height="481"/>"#))
    node.contentFit = nil
    #expect(!boardSVG(Worksheet(title: "Táblázat", nodes: [node]), fileText: { _ in text }).contains("table-fit"))
}

/// „Tartalom a dobozhoz” CSV: a szerkesztő táblázatdokumentuma (editor.js csvDocument, Rendering.swift csvGridDocument)
/// skálázva. A sorok a szerkesztőével egyeznek (table-csv.js parseCSVRows: a záró üres sor is sor), az oszlopszélesség a
/// leghosszabb mező 13 px-es szélessége + 20 (48 és 420 között).
@Test func contentFitCSVUsesTheEditorTable() throws {
    #expect(csvEditorRows("név,érték\nalma,1\nkörte,22\n\n", separator: ",") == [["név", "érték"], ["alma", "1"], ["körte", "22"], [""]])
    #expect(csvEditorRows("a,\"b,\"\"c\"\"\"\r\n1,2", separator: ",") == [["a", "b,\"c\""], ["1", "2"]])
    #expect(csvEditorRows("\"\",x\n", separator: ",") == [["", "x"]])
    #expect(csvEditorRows("a;b\r\n\r\n", separator: ";") == [["a", "b"], [""]])
    let text = "név,érték\nalma,1\nkörte,22\n\n"
    var node = Idea(id: "cv", type: "csv", file: CanvasFile(asset: "file-cv", filename: "adat.csv"), position: Point(x: 0, y: 0))
    node.width = 300
    node.height = 200
    node.contentFit = true
    let svg = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    // 4 sor × 24 + 1 = 97 magas; 2 × 65 + 1 = 131 széles (5 egyenközű betű a 16-os doboz 0,9-es betűjével:
    // 5 × 14,4 × 0,618 + 20, felfelé kerekítve); 200 / 97 = 2,062 (a szélesség: 300 / 131 = 2,29).
    #expect(svg.contains(#"<rect width="131" height="97"/>"#))
    #expect(svg.contains(#"scale(2.062)"#) && svg.contains(">körte</text>"))
    node.contentFit = nil
    let plain = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(!plain.contains("table-fit") && plain.contains(">körte</text>"))
}

/// A kis CSV (legfeljebb 300 adatsor) olvasó nézete a szerver képén a szerkesztő rácsa (csvGridDocument; 2026-12-08):
/// 24 px-es sorok, margó nélkül, a mentett görgetés (táblázatnézet: fájlsor × 24) közvetlenül.
@Test func smallCSVRestImageUsesTheEditorGrid() throws {
    var lines = (0..<60).map { "sor\($0),\($0)" }
    lines[1] = "rovid"
    let text = lines.joined(separator: "\n")
    var node = Idea(id: "cv", type: "csv", file: CanvasFile(asset: "file-cv", filename: "adat.csv"), position: Point(x: 0, y: 0))
    node.width = 300
    node.height = 200
    let top = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(top.contains(">sor0</text>") && top.contains(">rovid</text>"))
    // A rács a doboz bal felső sarkában kezdődik (-150, -100), a sorok 24 px-esek.
    #expect(top.contains(#"translate(-150 -100)"#) && top.contains("M0 24.5H") && top.contains("M0 48.5H"))
    node.scroll = Point(x: 0, y: 720)
    let scrolled = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(scrolled.contains(">sor30</text>") && !scrolled.contains(">sor5</text>"))
}

/// A szerkeszthető CSV (legfeljebb 1000 sor, 300 fölött is; 2026-12-18) nyugalmi képe a szerkesztő rácsa: 24 px-es sorok,
/// a mentett görgetés a rács képpontjaiban (editor.js renderGridWindow), a régi olvasó sormagassága (23,72) nincs.
@Test func editableCSVRestImageIsTheEditorGrid() throws {
    var lines = (0..<400).map { "sor\($0),\($0)" }
    lines[1] = "rovid"
    let text = lines.joined(separator: "\n")
    var node = Idea(id: "cv", type: "csv", file: CanvasFile(asset: "file-cv", filename: "adat.csv"), position: Point(x: 0, y: 0))
    node.width = 300
    node.height = 200
    let top = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(top.contains(">sor0</text>") && top.contains(">rovid</text>") && !top.contains("23.72"))
    node.scroll = Point(x: 0, y: 720)
    let scrolled = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(scrolled.contains(">sor30</text>") && !scrolled.contains(">sor5</text>"))
}

/// A nem szerkeszthető nagy CSV (1000 sor fölött) olvasó nézete a szerver képén úgy, mint a szerkesztő HTML-táblájában: a
/// rövid sor után nincs keret (cellánkénti rács), a sor kerekítetlen (0,9 em × 1,3 + 5), a mentett görgetés (táblázatnézet:
/// fájlsor × 24) az olvasó sorain.
@Test func csvRestImageFollowsTheReaderTable() throws {
    var lines = (0..<1200).map { "sor\($0),\($0)" }
    lines[1] = "rovid"
    let text = lines.joined(separator: "\n")
    var node = Idea(id: "cv", type: "csv", file: CanvasFile(asset: "file-cv", filename: "adat.csv"), position: Point(x: 0, y: 0))
    node.width = 300
    node.height = 200
    let top = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(top.contains(">sor0</text>") && top.contains(">rovid</text>"))
    // A 2. sor (rovid) egycellás: a 2. oszlop jobb széle ott nem kap függőleges vonalat; a sormagasság 14,4 × 1,3 + 5 = 23,72.
    #expect(top.contains("V23.72M") && top.contains("V47.44"))
    // 30. fájlsor (30 × 24 = 720): az olvasó nézetben a 30. sor teteje (0,5 + 30 × 23,72 = 712,1).
    node.scroll = Point(x: 0, y: 720)
    let scrolled = boardSVG(Worksheet(title: "CSV", nodes: [node]), fileText: { _ in text })
    #expect(scrolled.contains(">sor30</text>") && !scrolled.contains(">sor5</text>"))
}

/// Az önálló SVG (letöltés, előnézeti kép) szigorú XML: ha bármelyik doboz HTML-je nem XHTML (pl. lezáratlan <col>),
/// a böngésző az előnézetet képként nem tölti be, és a főoldali kártyák háttere üres marad. Minden doboztípus egy lapon.
@Test func standaloneSVGIsWellFormedXMLForEveryBoxType() throws {
    let at = Point(x: 0, y: 0)
    var nodes = [
        Idea(id: "box", text: "# Cím\n\n- egy\n- kettő\n\n---\n\nsor  \ntörés & <jel>", position: at),
        Idea(id: "md", type: "text", file: CanvasFile(asset: "file-md", filename: "j.md"), position: Point(x: 300, y: 0)),
        Idea(id: "txt", type: "text", file: CanvasFile(asset: "file-txt", filename: "j.txt"), position: Point(x: 600, y: 0)),
        Idea(id: "code", type: "code", file: CanvasFile(asset: "file-js", filename: "a.js"), position: Point(x: 900, y: 0)),
        Idea(id: "csv", type: "csv", file: CanvasFile(asset: "file-csv", filename: "a.csv"), position: Point(x: 0, y: 300)),
        Idea(id: "table", type: "table", file: CanvasFile(asset: "file-tb", filename: "t.table"), position: Point(x: 300, y: 300)),
        Idea(id: "fit", type: "table", file: CanvasFile(asset: "file-tb2", filename: "u.table"), position: Point(x: 600, y: 300)),
        Idea(id: "image", type: "image", file: CanvasFile(asset: "kep.png", filename: "kep.png"), position: Point(x: 900, y: 300)),
        Idea(id: "audio", type: "audio", file: CanvasFile(asset: "hang.mp3", filename: "hang.mp3"), position: Point(x: 0, y: 600)),
        Idea(id: "doc", type: "document", file: CanvasFile(asset: "leiras.pdf", filename: "leiras.pdf"), position: Point(x: 300, y: 600)),
    ]
    nodes[6].contentFit = true
    nodes[0].text += "\n\n[link](https://example.com)"
    let table = #"{"format":"thinknodes-table","id":"tbl-xml","sheets":[{"cells":{"A1":{"v":"<b>&</b>"},"B2":{"v":1500}},"grid":true,"id":"sh-1","name":"Munka1","size":{"cols":3,"rows":4}}],"styles":[{}],"version":2}"#
    let texts = ["md": "# Cím\nsor<br>\n\n- a\n- b\n\n---\n\n&nbsp; <i>x</i>", "txt": "a < b & c", "code": "if (a < b) { x = \"&\"; }",
                 "csv": "a,b\n1,<2>\n&,x", "table": table, "fit": table]
    let svg = boardSVG(Worksheet(title: "XML & <próba>", nodes: nodes), fileText: { texts[$0.id] })
    let parser = XMLParser(data: Data(svg.utf8))
    let parsed = parser.parse()
    #expect(parsed, "Az önálló SVG nem érvényes XML: \(parser.parserError.map(String.init(describing:)) ?? "?") (sor \(parser.lineNumber))")
}

/// A lap bélyegképe (PreviewRaster): fix méretű (16 : 10), elmosás nélküli .webp az előnézeti SVG-ből. Csak ha a gépen
/// van `rsvg-convert` és `cwebp` (különben a szerver az SVG-előnézetet adja).
@Test(.enabled(if: PreviewRaster.available)) func previewRasterIsAFixedSizeWebP() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("raster-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("lap.svg"), target = folder.appendingPathComponent("lap.webp")
    // Szándékosan más arányú (magas) rajz: a kép kitölti a 16 : 10-et, levágva.
    try Data(boardSVG(Worksheet(title: "Raszter", nodes: [Idea(id: "a", text: "Doboz", position: Point(x: 0, y: 0)),
        Idea(id: "b", text: "Másik", position: Point(x: 0, y: 900))])).utf8).write(to: source)
    #expect(PreviewRaster.thumbnail(source: source, to: target))
    let data = try Data(contentsOf: target)
    #expect(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF" && String(decoding: data[8..<12], as: UTF8.self) == "WEBP")
    #expect(data.count < 60_000)
    // A WebP mérete a fejlécből (VP8X: 24 bites szélesség-1 / magasság-1; VP8L: 14 bites mezők; VP8: 14 bites mezők).
    let chunk = String(decoding: data[12..<16], as: UTF8.self)
    func le(_ at: Int, _ count: Int) -> Int { (0..<count).reduce(0) { $0 | Int(data[at + $1]) << (8 * $1) } }
    let size: (Int, Int) = switch chunk {
    case "VP8X": (le(24, 3) + 1, le(27, 3) + 1)
    case "VP8L": { let bits = le(21, 4); return ((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1) }()
    default: (le(26, 2) & 0x3FFF, le(28, 2) & 0x3FFF)
    }
    #expect(size.0 == PreviewRaster.width && size.1 == PreviewRaster.height)
    // Egyetlen statikus képkocka: nincs animációs blokk (ANIM / ANMF), és a VP8X animáció-jelzője (0x02) sincs beállítva.
    #expect(data.range(of: Data("ANIM".utf8)) == nil && data.range(of: Data("ANMF".utf8)) == nil)
    if chunk == "VP8X" { #expect(data[20] & 0x02 == 0) }
    // A rajz teljesen fedi a képet: nincs átlátszósági réteg.
    #expect(data.range(of: Data("ALPH".utf8)) == nil)
    if chunk == "VP8X" { #expect(data[20] & 0x10 == 0) }
}

@Test func commentsShowEveryWrappedLine() {
    // A megjegyzés a doboz szélességére tördelve minden sorát mutatja (geometry.js commentRows), nincs „…” és buboréksúgó;
    // a név és a megjegyzés mindig középre zárt.
    var idea = Idea(id: "c", type: "document", text: "egy\nkettő\nhárom", file: CanvasFile(asset: "a.zip"),
                    position: Point(x: 0, y: 0), width: 120, alignment: .left)
    #expect(visibleComment(idea) == "egy\nkettő\nhárom")
    idea.text = "egy kettő három négy öt hat hét nyolc kilenc tíz tizenegy tizenkettő tizenhárom tizennégy"
    let rows = commentRows(idea)
    #expect(rows.count > 3)
    #expect(visibleComment(idea) == rows.joined(separator: "\n"))
    let svg = boardSVG(Worksheet(title: "Megjegyzés", nodes: [idea]), assetBase: "/lap")
    #expect(svg.contains("node-below") && rows.allSatisfy { svg.contains(">" + $0 + "<") })
}

// GitHub-nézet: a csak képekből álló bekezdés `md-images` jelölést kap (app.css: 16:9-es hely, mint a letöltött SVG-ben);
// szöveg mellett álló kép nem.
@Test func githubMarkdownMarksImageParagraphs() {
    let images = githubMarkdownHTML("![egy](a.png)\n![ketto](b.png)\n\n[![link](c.png)](https://example.com)")
    #expect(images.components(separatedBy: "<p class=\"md-images\">").count == 3)
    let mixed = githubMarkdownHTML("Szöveg ![kép](a.png) után")
    #expect(!mixed.contains("md-images"))
    #expect(mixed.contains("<img src=\"a.png\""))
    let breaks = githubMarkdownHTML("![egy](a.png)  \n[![b](b.png)](x) ![c](c.png)")
    #expect(breaks.contains("<p class=\"md-images\">") && breaks.contains("<br />"))
}

/// Támadó szándékú forrás: a feldolgozás ideje és a kimenet mérete a forráséval arányos marad (SECURITY.md H1, H2, A1).
@Test(.timeLimit(.minutes(1))) func githubMarkdownStaysBounded() {
    // Sok kép egy bekezdésben, a végén szöveg: a képbekezdés mintája nem próbálgathatja végig a közök felosztásait.
    let images = githubMarkdownHTML(String(repeating: "![a](b) ", count: 5_000) + "vége")
    #expect(!images.contains("md-images") && images.components(separatedBy: "<img ").count == 5_001)
    #expect(githubMarkdownHTML(String(repeating: "![a](b) ", count: 5_000)).contains("md-images"))
    // A szövegbe írt jelölő szöveg marad: nem sokszorozza a kódot, és attribútumba sem ültet HTML-t.
    let block = "```md\n\" class=\"beszurt\" onmouseover=\"x\n```\n\n"
    let forged = githubMarkdownHTML(block + "[x](https://a.b \"&#xE000;0&#xE001;\") " + String(repeating: "&#xE000;0&#xE001; \u{E000}0\u{E001} ", count: 200))
    #expect(forged.components(separatedBy: "beszurt").count == 2 && forged.components(separatedBy: "<pre>").count == 2)
    #expect(!forged.contains("title=\"\" class"))
    // Sok kis kódblokk: mindegyik a saját helyén, színezve.
    let blocks = githubMarkdownHTML((0..<5_000).map { "```js\nlet a\($0)\n```\n" }.joined())
    #expect(blocks.components(separatedBy: "class=\"hl-k\">let</span>").count == 5_001)
    #expect(blocks.contains(" a0\n</code>") && blocks.contains(" a4999\n</code>"))
    // A színezés az egész dokumentumra korlátos: a kimaradó blokk színezés nélkül, de hiánytalanul jelenik meg.
    let large = "```js\n" + String(repeating: "a(1);\n", count: 15_000) + "```\n"
    let document = githubMarkdownHTML(String(repeating: large, count: 14))
    #expect(document.components(separatedBy: "<pre>").count == 15 && document.utf8.count < 60_000_000)
    _ = githubMarkdownHTML("```jsx\n" + String(repeating: "<a {", count: 4_000) + "\n```")
}

/// Az új dobozalakok (letört sarkú, levágott sarkú, trapéz, kapszula) és a hullámos vonal rajza (geometry.js párja).
@Test func newShapesAndWavyLineAreDrawn() throws {
    func box(_ id: String, _ shape: Shape, x: Double) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: 0), width: 200, height: 80, shape: shape) }
    let nodes = [box("a", .chamfered, x: 0), box("b", .cutCorner, x: 300), box("c", .trapezoid, x: 600), box("d", .capsule, x: 900)]
    let sheet = Worksheet(title: "Alakok", nodes: nodes)
    try sheet.validate()
    let svg = boardSVG(sheet)
    // Letört sarkú: 8 csúcs, 14 egységnyi (0,35 × 40) 45°-os letöréssel; levágott sarkú: 5 csúcs, a jobb alsó sarok a
    // szélesség fele 15%-ával (15), a magasságtól függetlenül.
    #expect(svg.contains("points=\"-86.000,-40.000 86.000,-40.000 100.000,-26.000 100.000,26.000 86.000,40.000 -86.000,40.000 -100.000,26.000 -100.000,-26.000\""))
    #expect(svg.contains("points=\"-100.000,-40.000 100.000,-40.000 100.000,25.000 85.000,40.000 -100.000,40.000\""))
    // Magasabb dobozon a levágás ugyanakkora marad.
    #expect(cornerCut(.cutCorner, 100, 40) == cornerCut(.cutCorner, 100, 200))
    #expect(svg.contains("points=\"-62.000,-40.000 62.000,-40.000 100.000,40.000 -100.000,40.000\""))
    #expect(svg.contains("width=\"200.000\" height=\"80.000\" rx=\"40.000\""))
    #expect(capsuleVertices(100, 40).count == 26 && capsuleVertices(50, 50, steps: 4).count == 8 && capsuleVertices(40, 100).allSatisfy { abs($0.x) <= 40.001 && abs($0.y) <= 100.001 })
    // A forma neve megmarad mentés és betöltés után.
    let stored = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(sheet))
    #expect(stored.nodes.map(\.shape) == [.chamfered, .cutCorner, .trapezoid, .capsule])

    // Hullámos vonal: lekerekített hullámok (Q), a számuk a távolsággal nő; rövid vonalon kevés.
    func waves(_ gap: Double) throws -> Int {
        let ends = [Idea(id: "p", position: Point(x: 0, y: 0), width: 40, height: 40, shape: .rectangle),
                    Idea(id: "q", position: Point(x: gap + 40, y: 0), width: 40, height: 40, shape: .rectangle)]
        let drawn = boardSVG(Worksheet(title: "Hullám", nodes: ends, edges: [Connection(id: "w", source: "p", target: ConnectionTarget(node: "q"), type: .wavy)]))
        let path = try #require(drawn.range(of: #"<path class="wire-line"[^>]* d="[^"]*""#, options: .regularExpression).map { String(drawn[$0]) })
        return path.components(separatedBy: " Q ").count - 1
    }
    let counts = [try waves(40), try waves(220), try waves(5000)]
    // A hullámok a két egyenes vég (50 egység, rövid vonalon a hossz negyede) között; az egyenes kezdő- és végszakasz két
    // további lekerekített töréspont.
    #expect(counts == [4, 7, 82], "\(counts)")
}

/// Sima doboz megjegyzése (`comment`) a doboz alatt: ugyanaz a rajz, mint a fájldobozé; a doboz szövege a dobozban marad.
/// Linkes (előnézetes) dobozon a `comment` megmarad, de nem látszik; fájldobozon érvénytelen.
@Test func plainBoxShowsItsCommentBelow() throws {
    var box = Idea(id: "doboz", text: "Belül", position: Point(x: 0, y: 0), width: 120, comment: "első sor\n**nem félkövér**")
    #expect(box.isValid && box.commentText == "első sor\n**nem félkövér**")
    let saved = try JSONDecoder().decode(Worksheet.self, from: JSONEncoder().encode(Worksheet(title: "Megjegyzés", nodes: [box])))
    #expect(saved.nodes[0].comment == box.comment)
    let svg = boardSVG(saved)
    #expect(svg.contains("node-below") && svg.contains(">első sor<") && svg.contains(">**nem félkövér**<") && svg.contains("Belül"))
    // Megjegyzés nélkül nincs doboz alatti rész; a megjegyzés a lap képének határát lefelé növeli.
    box.comment = nil
    #expect(!boardSVG(Worksheet(title: "Megjegyzés", nodes: [box])).contains("node-below"))
    // Linkes doboz: a megjegyzés mező megmarad, de a doboz alatt a link előnézetének megjegyzése (a `text`) áll.
    var linked = Idea(id: "link", type: "preview", text: "Szöveg", position: Point(x: 0, y: 0),
                      link: NodeLink(kind: .url, target: "https://example.com"), comment: "rejtett")
    linked.staticPreview = true
    #expect(linked.isValid && linked.commentText == "Szöveg")
    #expect(!boardSVG(Worksheet(title: "Link", nodes: [linked])).contains("rejtett"))
    var file = Idea(id: "fajl", type: "document", text: "x", file: CanvasFile(asset: "a.zip"), position: Point(x: 0, y: 0))
    file.comment = "nem lehet"
    #expect(!file.isValid)
}

/// Az új formák (félkapszulák, fordított trapéz és háromszög) érvényesek és kirajzolódnak; a téglalap szövegmargója
/// minden oldalon ugyanannyi.
@Test func halfCapsulesAndInvertedShapesAreDrawn() throws {
    func box(_ id: String, _ shape: Shape, x: Double) -> Idea { Idea(id: id, text: id, position: Point(x: x, y: 0), width: 200, height: 80, shape: shape) }
    let sheet = Worksheet(title: "Új alakok", nodes: [box("a", .capsuleLeft, x: 0), box("b", .capsuleRight, x: 300),
                                                     box("c", .invertedTrapezoid, x: 600), box("d", .invertedTriangle, x: 900)])
    try sheet.validate()
    let svg = boardSVG(sheet)
    #expect(svg.contains("points=\"-100.000,-40.000 100.000,-40.000 62.000,40.000 -62.000,40.000\""))
    #expect(svg.contains("points=\"-100.000,-40.000 100.000,-40.000 0.000,40.000\""))
    // Bal félkapszula: a jobb oldala egyenes, a bal széle a doboz szélén (félkör, sugara a magasság fele).
    let left = halfCapsuleVertices(100, 40, left: true)
    #expect(left.contains { $0.x == 100 && $0.y == -40 } && left.contains { $0.x == 100 && $0.y == 40 })
    #expect(abs((left.map(\.x).min() ?? 0) + 100) < 0.001 && left.allSatisfy { abs($0.y) <= 40.001 })
    let right = halfCapsuleVertices(100, 40, left: false)
    #expect(abs((right.map(\.x).max() ?? 0) - 100) < 0.001 && right.contains { $0.x == -100 && $0.y == 40 })
    let area = labelArea(Idea(id: "t", position: Point(x: 0, y: 0), width: 600, height: 80, shape: .rectangle))
    #expect(abs(area.width - 504) < 1e-9 && abs(area.height - 67.2) < 1e-9)
    var aligned = Idea(id: "l", position: Point(x: 0, y: 0), width: 600, height: 80, shape: .rounded)
    aligned.alignment = .left
    #expect(labelArea(aligned) == area)
    // Félkapszula: az egyenes oldalon a margó a fenti és lenti margóval egyezik.
    for shape in [Shape.capsuleLeft, .capsuleRight] {
        let half = labelArea(Idea(id: "h", position: Point(x: 0, y: 0), width: 300, height: 100, shape: shape))
        let straight = 150 - (half.x * (shape == .capsuleLeft ? 1 : -1) + half.width / 2)
        #expect(abs(straight - (100 - half.height) / 2) < 1e-9)
    }
    // Keret nélkül: 12 minden oldalon; egysoros, alacsony dobozon a szöveg sora még kifér.
    var free = Idea(id: "f", position: Point(x: 0, y: 0), width: 200, height: 100, shape: .rectangle, backgroundMode: .free)
    #expect(labelArea(free).width == 176 && labelArea(free).height == 76)
    free.height = 30
    #expect(labelArea(free).height == free.fontSize * 1.25)
    // Struktúra-konténer: fix margó (a cím a konténer tetején marad).
    aligned.list = false
    #expect(labelArea(aligned).width == 600 - 20 && labelArea(aligned).height == 80 - 20)
}

/// Csomópont: a nyíl nélküli vonal a középpontjáig fut, a nyílhegy csúcsa a kör szélétől 2 egységre; a címke ±90° fölött
/// megfordul, automatikus módban a szabad oldalra kerül; a csomópont a vonalak fölött rajzolódik.
@Test func junctionLinesEndAtCentreAndLabelsTurn() throws {
    var dot = Idea(id: "j", type: "junction", text: "busz", position: Point(x: 0, y: 0), width: 10, height: 10, shape: .ellipse)
    #expect(junctionEnd(dot, Point(x: 5, y: 0), arrow: false) == dot.position)
    #expect(junctionEnd(dot, Point(x: 5, y: 0), arrow: true) == Point(x: 7, y: 0))
    dot.angle = 135
    let turned = junctionLabelPlacement(dot, directions: [])
    #expect(turned.angle == -45 && turned.x < 0 && turned.anchor == "end")
    dot.angle = 90
    #expect(junctionLabelPlacement(dot, directions: []).anchor == "start")
    dot.angle = nil; dot.labelAuto = true
    // Jobbra és balra fut vonal, fent és lent nincs: a címke fölé kerül (a jobb és bal foglalt, a fent előbb jön a lentnél).
    let auto = junctionLabelPlacement(dot, directions: [Point(x: 100, y: 0), Point(x: -100, y: 10)])
    #expect(auto.angle == 0 && auto.x == 0 && auto.y < 0 && auto.anchor == "middle")
    #expect(junctionLabelPlacement(dot, directions: [Point(x: -100, y: 0)]).anchor == "start")
    let sheet = Worksheet(title: "Csomópont", nodes: [Idea(id: "a", text: "A", position: Point(x: -200, y: 0)),
                                                      Idea(id: "b", text: "B", position: Point(x: 200, y: 0)), dot],
                          edges: [Connection(id: "e", source: "a", target: ConnectionTarget(node: "j"), endArrow: false),
                                  Connection(id: "f", source: "j", target: ConnectionTarget(node: "b"))])
    try sheet.validate()
    let svg = boardSVG(sheet)
    // A vonal (path) a csomópont köre előtt áll a rajzban, és a középpontig (0 0) fut.
    let line = try #require(svg.range(of: "<path")), circle = try #require(svg.range(of: "<circle"))
    #expect(line.lowerBound < circle.lowerBound)
    #expect(svg.contains("0.000 0.000\"") || svg.contains(" 0.000 0.000"))
}

@Test func wireLabelsWrapAndFlatModeCutsTheLine() throws {
    var edge = Connection(id: "w", sourcePoint: Point(x: -150, y: 0), target: ConnectionTarget(point: Point(x: 150, y: 0)),
                          label: "első sor\nmásodik sor")
    func render() -> String { boardSVG(Worksheet(title: "Felirat", edges: [edge])) }
    try Worksheet(title: "Felirat", edges: [edge]).validate()
    // A `\n` sortörés: soronként egy tspan, középre igazítva, a vonal fölött.
    #expect(render().components(separatedBy: "<tspan x=\"0\"").count == 3 && !render().contains("clip-path="))
    // Hosszú felirat a vonal 90%-áig tördel.
    edge.label = String(repeating: "szó ", count: 40)
    #expect(render().components(separatedBy: "<tspan").count > 3)
    // Vízszintes mód: nem forgatott, a vonal a felirat helyén kivágva; csak a `\n` tör.
    edge.label = "egy\nkettő"
    edge.labelFlat = true
    edge = try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(edge))
    #expect(edge.labelFlat == true)
    let flat = render()
    #expect(flat.contains("clip-path=") && flat.contains(#"<text class="wire-label" transform="translate(0.000 0.000)" font-family"#))
    // A sorok a vonalra középre zárva, számolt alapvonallal: a nagybetű közepe (0,35 betűméret) a vonalon.
    let firstRow = -14 * wireLabelLineHeight / 2 + wireLabelMiddle * 14
    #expect(flat.contains(#"<tspan x="0" y="\#(String(format: "%.3f", firstRow))">egy</tspan>"#), "\(firstRow)")
    #expect(flat.components(separatedBy: "<tspan").count == 3)
    // Más vezérlőkarakter és a túl hosszú felirat érvénytelen.
    edge.label = "a\tb"
    #expect(throws: RenderError.self) { try Worksheet(title: "Felirat", edges: [edge]).validate() }
    edge.label = String(repeating: "x", count: Connection.labelLimit + 1)
    #expect(throws: RenderError.self) { try Worksheet(title: "Felirat", edges: [edge]).validate() }
}
