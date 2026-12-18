import Foundation
import Testing
@testable import ThinkCore

// Önálló SVG (letöltés, előnézet): a fájldobozok, a grafikon és a megjegyzések tiszta SVG-ként (StaticBoxes.swift),
// foreignObject és stíluslap nélkül – így librsvg (főoldali kártya), Inkscape és a böngésző <img>-ként is ugyanazt rajzolja.

private let at = Point(x: 0, y: 0)

@Test func standaloneSVGHasNoHTMLForAnyBoxType() throws {
    var nodes = [
        Idea(id: "md", type: "text", file: CanvasFile(asset: "file-md", filename: "j.md"), position: at),
        Idea(id: "txt", type: "text", file: CanvasFile(asset: "file-txt", filename: "j.txt"), position: Point(x: 300, y: 0)),
        Idea(id: "code", type: "code", file: CanvasFile(asset: "file-js", filename: "a.js"), position: Point(x: 600, y: 0)),
        Idea(id: "csv", type: "csv", file: CanvasFile(asset: "file-csv", filename: "a.csv"), position: Point(x: 0, y: 300)),
        Idea(id: "table", type: "table", file: CanvasFile(asset: "file-tb", filename: "t.table"), position: Point(x: 300, y: 300)),
        Idea(id: "image", type: "image", file: CanvasFile(asset: "kep.png", filename: "kep.png"), position: Point(x: 600, y: 300)),
        Idea(id: "audio", type: "audio", file: CanvasFile(asset: "hang.mp3", filename: "hang.mp3"), position: Point(x: 0, y: 600)),
        Idea(id: "doc", type: "document", file: CanvasFile(asset: "leiras.pdf", filename: "leiras.pdf"), position: Point(x: 300, y: 600)),
        Idea(id: "chart", type: "chart", text: "Megjegyzés **félkövér**", position: Point(x: 600, y: 600)),
    ]
    nodes[0].text = "Alatta"
    let table = #"{"format":"thinknodes-table","id":"t","sheets":[{"cells":{"A1":{"v":"Fejléc"},"B2":{"v":1500}},"grid":true,"header":{"rows":1,"cols":0},"id":"sh-1","name":"Munka1","size":{"cols":3,"rows":4}}],"styles":[{}],"version":2}"#
    let texts = ["md": "# Cím\n\n- a\n- b", "txt": "sima szöveg", "code": "let a = 1", "csv": "a,b\n1,2", "table": table]
    let edges = [Connection(id: "adat", source: "csv", target: ConnectionTarget(node: "chart", point: nil))]
    let sheet = Worksheet(title: "Mind", nodes: nodes, edges: edges)
    let svg = boardSVG(sheet, assetBase: "/projekt/lap", fileText: { texts[$0.id] })
    #expect(!svg.contains("foreignObject") && !svg.contains("xmlns=\"http://www.w3.org/1999/xhtml\"") && !svg.contains("<style"))
    #expect(svg.contains(">Fejléc</text>") && svg.contains(">1500</text>") && svg.contains(">sima szöveg</text>"))
    #expect(svg.contains("<image href=\"/api/attachment/projekt/lap?inline=1&amp;name=kep%2Epng\""))
    // A .md a GitHub-nézet rajzával (githubMarkdownSVG: darabonként tspan), a megjegyzés a régi markdownSVG-vel.
    // A megjegyzés (itt a grafikoné) sima szöveg: a markdown-jelek változatlanul látszanak.
    #expect(svg.contains(">Cím</tspan>") && svg.contains(">Alatta</text>") && svg.contains(">Megjegyzés **félkövér**</text>"))
    // Az ikonok a fájlba ágyazva (nem a szerver /icons.svg-jére hivatkozva).
    #expect(!svg.contains("/icons.svg#") && svg.contains("<symbol id=\"package\""))
    // A grafikon kirajzolva (oszlopok a paletta első színével).
    #expect(svg.contains("fill=\"#2a78d6\""))
    let parser = XMLParser(data: Data(svg.utf8))
    #expect(parser.parse(), "Nem érvényes XML: \(parser.parserError.map(String.init(describing:)) ?? "?")")
}

/// A táblázat cellái: számok jobbra, a hosszú szöveg „…”-tal rövidül, a fejléc félkövér háttérrel; a szöveg oszloponként
/// a cellára vágva; csak a dobozba eső sorok kerülnek a fájlba.
@Test func standaloneTableDrawsVisibleCellsOnly() throws {
    var cells: [String] = []
    for row in 1...300 { cells.append("\"A\(row)\":{\"v\":\"sor \(row) nagyon hosszú szöveg, ami nem fér ki\"},\"B\(row)\":{\"v\":\(row)}") }
    let table = #"{"format":"thinknodes-table","id":"t","sheets":[{"cells":{"# + cells.joined(separator: ",") + #"},"grid":true,"header":{"rows":1,"cols":0},"id":"sh-1","name":"Munka1","size":{"cols":2,"rows":300}}],"styles":[{}],"version":2}"#
    var node = Idea(id: "tb", type: "table", file: CanvasFile(asset: "file-tb", filename: "t.table"), position: at)
    node.width = 300
    node.height = 200
    let svg = boardSVG(Worksheet(title: "Nagy", nodes: [node]), fileText: { _ in table })
    #expect(svg.contains("font-weight=\"650\""))
    #expect(svg.contains("text-anchor=\"end\">2</text>"))
    #expect(svg.contains(">sor 2 ") && svg.contains("…</text>") && !svg.contains("nem fér ki"))
    #expect(!svg.contains("sor 20 ") && svg.contains("clip-path=\"url(#grid-tb-c0)\""))
    // Görgetve a látható sorok jönnek.
    node.scroll = Point(x: 0, y: 24 * 100)
    let scrolled = boardSVG(Worksheet(title: "Nagy", nodes: [node]), fileText: { _ in table })
    // Egyenközű betűvel az oszlopba csak „sor 10…” fér (2026-12-18); a 2. sor nem rajzolódik.
    #expect(scrolled.contains(">sor 10…</text>") && !scrolled.contains(">sor 2 "))
}

/// A .md fájldoboz a letöltött SVG-ben is GitHub-nézetben (githubMarkdownSVG): táblázat, áthúzás, feladatlista, színezett kód.
@Test func standaloneMarkdownUsesGitHubView() throws {
    var node = Idea(id: "md", type: "text", file: CanvasFile(asset: "file-md", filename: "jegyzet.md"), position: at)
    node.width = 420
    node.height = 900
    let source = "# Cím\n\n| A | B |\n|:--|--:|\n| 1 | ~~2~~ |\n\n- [x] kész\n- [ ] nyitott\n  1. beágyazott\n\n> idézet `kód`\n\n```swift\nlet a = 1 // x\n```\n\n---\n\nLábjegyzet[^1].\n\n[^1]: A jegyzet.\n"
    let svg = boardSVG(Worksheet(title: "MD", nodes: [node]), fileText: { _ in source })
    #expect(!svg.contains("foreignObject") && !svg.contains("**"))
    #expect(svg.contains(">Cím</tspan>") && svg.contains("text-decoration=\"line-through\"") && svg.contains(">2</tspan>"))
    #expect(svg.contains("stroke-linecap=\"round\"") && svg.contains(">1.</text>"))
    // A kód a kódszínezés színeivel (a fájldoboz tintájából keverve).
    #expect(svg.range(of: ##"<tspan fill="#[0-9a-f]{6}">let</tspan>"##, options: .regularExpression) != nil)
    #expect(svg.contains(">1. A jegyzet.</tspan>"))
    // Görgetve a tartalom eleje kimarad (a tartalomnál magasabb dobozon nincs görgetés).
    node.height = 200
    node.scroll = Point(x: 0, y: 400)
    #expect(!boardSVG(Worksheet(title: "MD", nodes: [node]), fileText: { _ in source }).contains(">Cím</tspan>"))
}

@Test func standaloneCodeKeepsColoursAsAttributes() throws {
    let code = Idea(id: "code", type: "code", file: CanvasFile(asset: "file-code", filename: "adat.json"), position: at)
    let svg = boardSVG(Worksheet(title: "Kód", nodes: [code]), fileText: { _ in "{\"a\": true}" })
    let ink = code.textColor
    let keyword = try #require(oklabMix(Worksheet(title: "", nodes: [code]).painted(mode: nil).nodes[0].textColor, 0.35, "#d6336c"))
    #expect(svg.contains("<tspan fill=\"\(keyword)\">true</tspan>"), "\(ink)")
    // A kód betűje név szerint megy (mint a sima szövegé): a `monospace` SVG-képben Safariban Courier, a lapon Menlo.
    #expect(svg.contains("font-family=\"ui-monospace, SFMono-Regular, Menlo, monospace\""))
}

@Test func colourMixesMatchCSS() {
    #expect(mixedColor("#000000", 0.25, "#ffffff") == "#bfbfbf")
    #expect(oklabMix("#ffffff", 1, "#000000") == "#ffffff")
    #expect(oklabMix("#000000", 0, "#2f9e44") == "#2f9e44")
    #expect(hexColor("#abc") == "#aabbcc" && hexColor("#AABBCCDD") == "#aabbcc" && hexColor("red") == nil)
}

/// Intl.NumberFormat("hu-HU") párja (chart.js): öt jegytől nem törhető szóközzel tagol, tizedesvessző.
@Test func hungarianNumbersMatchIntl() {
    #expect(huNumber(2500) == "2500")
    #expect(huNumber(12500) == "12\u{00A0}500")
    #expect(huNumber(-1500.456) == "-1500,46")
    #expect(huNumber(0.125) == "0,13")
    #expect(huNumber(1234567) == "1\u{00A0}234\u{00A0}567")
    #expect(huNumber(12.15, digits: 1) == "12,2")
}

/// A rendszerbetű mért szélességei: a „…”-os rövidítés és a CSV oszlopszélessége ezekből számol.
@Test func sansWidthsAreMeasured() {
    #expect(abs(sansWidth("Hónap", size: 1000) - sansWidth("Honap", size: 1000)) < 1)
    #expect(sansWidth("W", size: 10) > sansWidth("i", size: 10) * 3)
    #expect(sansWidth("a", size: 12, weight: 700) > sansWidth("a", size: 12))
}

/// Hangfájl hossza a fejlécből (AudioDuration): minden támogatott formátum egy 2,5 mp-es mintán (Tests/Fixtures/audio,
/// ffmpeg-gel készült; a nyers AAC a kódoló bevezető mintáival hosszabb). Az önálló SVG lejátszója „0:00 / 0:02”-t mutat.
@Test func audioDurationsComeFromHeaders() throws {
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/audio")
    let expected = ["hang.wav": 2.5, "hang-cbr.mp3": 2.5, "hang-vbr.mp3": 2.5, "hang-noxing.mp3": 2.6, "hang.flac": 2.5,
                    "hang.ogg": 2.5, "hang-opus.ogg": 2.5, "hang.m4a": 2.5, "hang.aac": 2.69]
    for (name, seconds) in expected {
        let found = try #require(AudioDuration.seconds(of: folder.appendingPathComponent(name)), "\(name)")
        #expect(abs(found - seconds) < 0.25, "\(name): \(found)")
    }
    #expect(AudioDuration.seconds(of: folder.appendingPathComponent("nincs.wav")) == nil)
    #expect(AudioDuration.clock(2.9) == "0:02" && AudioDuration.clock(83) == "1:23" && AudioDuration.clock(600) == "10:00")
    var node = Idea(id: "hang", type: "audio", file: CanvasFile(asset: "hang.mp3", filename: "hang.mp3"), position: at)
    node.width = 300
    #expect(boardSVG(Worksheet(title: "Hang", nodes: [node]), fileText: { _ in "83.4" }).contains(">0:00 / 1:23</text>"))
    #expect(boardSVG(Worksheet(title: "Hang", nodes: [node])).contains(">0:00</text>"))
}

/// Darab-gyorsítótár (Rendering.swift FragmentCache, docs/export-darabokbol-plan.md): a gyorsítótárból összerakott lap
/// bájtra azonos a frissen rajzolttal – változatlanul, és a doboz, a fájlszöveg, a grafikon forrása, a konténer
/// gyermeke (körbefuttatás), a téma, a nyugalmi kép változata vagy a címek alapja megváltozása után is.
@Test func fragmentCacheMatchesFreshDrawing() throws {
    var nodes = [
        Idea(id: "md", type: "text", file: CanvasFile(asset: "file-md", filename: "j.md"), position: at),
        Idea(id: "code", type: "code", file: CanvasFile(asset: "file-js", filename: "a.js"), position: Point(x: 600, y: 0)),
        Idea(id: "csv", type: "csv", file: CanvasFile(asset: "file-csv", filename: "a.csv"), position: Point(x: 0, y: 300)),
        Idea(id: "chart", type: "chart", text: "Megjegyzés", position: Point(x: 600, y: 600)),
        Idea(id: "box", type: "box", text: "Konténer szövege, amely a gyermekét körbefutja, több sorban is", position: Point(x: 1200, y: 0)),
        Idea(id: "kid", type: "box", text: "Gyermek", position: Point(x: 1200, y: 20)),
    ]
    nodes[4].width = 360; nodes[4].height = 240
    nodes[5].parent = "box"
    var texts = ["md": "# Cím\n\n- a\n- b", "code": "let a = 1", "csv": "a,b\n1,2\n3,4"]
    let edges = [Connection(id: "adat", source: "csv", target: ConnectionTarget(node: "chart", point: nil)),
                 Connection(id: "v", source: "md", target: ConnectionTarget(node: "box", point: nil))]
    var sheet = Worksheet(title: "Darabok", nodes: nodes, edges: edges)
    func check(_ label: String, base: String? = "/projekt/lap", rest: Bool = false) {
        let draw = { StaticRest.$scrollbars.withValue(rest) { boardSVG(sheet, assetBase: base, fileText: { texts[$0.id] }) } }
        let warm = draw(), again = draw()
        FragmentCache.shared.clear()
        let fresh = draw()
        #expect(warm == fresh, "eltér a friss rajztól: \(label)")
        #expect(again == fresh, "eltér ismételve: \(label)")
    }
    check("kiinduló")
    sheet.nodes[4].text = "Másik szöveg"
    check("doboz szövege")
    texts["csv"] = "a,b\n1,9\n3,4"
    check("grafikon forrása")
    texts["code"] = "let b = 2"
    check("kódfájl")
    sheet.nodes[5].position = Point(x: 1100, y: -60)
    check("körbefuttatott gyermek helye")
    sheet.appearance = Appearance(theme: 3, palette: 2)
    check("téma")
    check("nyugalmi kép", rest: true)
    check("címek alapja", base: "/masik/lap")
    check("előnézet", base: nil)
}

/// Munkafüzet (docs/munkalapok-plan.md): a nyugalmi kép a doboz mutatott munkalapját rajzolja, alul a fülsorral (a mutatott
/// fül félkövér); egy munkalapnál nincs fülsor. A grafikon a saját munkalapját rajzolja, nem a dobozon mutatottat.
@Test func standaloneWorkbookShowsSheetTabs() throws {
    let table = #"{"format":"thinknodes-table","id":"t","styles":[{}],"version":2,"sheets":["#
        + #"{"id":"sh-1","name":"Bevétel","size":{"rows":2,"cols":2},"cells":{"A1":{"v":"Egy"},"A2":{"v":"x"},"B2":{"v":5}}},"#
        + #"{"id":"sh-2","name":"Kiadás","size":{"rows":2,"cols":2},"cells":{"A1":{"v":"Kettő"},"A2":{"v":"y"},"B2":{"v":7}}}]}"#
    var node = Idea(id: "tb", type: "table", file: CanvasFile(asset: "file-tb", filename: "t.table"), position: at)
    node.width = 300
    node.height = 200
    var svg = boardSVG(Worksheet(title: "Füzet", nodes: [node]), fileText: { _ in table })
    #expect(svg.contains(">Egy</text>") && !svg.contains(">Kettő</text>"))
    #expect(svg.contains("font-weight=\"650\" text-anchor=\"middle\">Bevétel</text>") && svg.contains(">Kiadás</text>"))
    node.file?.sheet = "sh-2"
    svg = boardSVG(Worksheet(title: "Füzet", nodes: [node]), fileText: { _ in table })
    #expect(svg.contains(">Kettő</text>") && svg.contains("font-weight=\"650\" text-anchor=\"middle\">Kiadás</text>"))
    // Illesztett táblázatnál a fülsor a skálázott rétegben.
    node.contentFit = true
    svg = boardSVG(Worksheet(title: "Füzet", nodes: [node]), fileText: { _ in table })
    #expect(svg.contains("class=\"table-fit\"") && svg.contains(">Kiadás</text>"))
    // Egy munkalap: nincs fülsor.
    let single = #"{"format":"thinknodes-table","id":"t","styles":[{}],"version":2,"sheets":[{"id":"sh-1","name":"Egyetlen","size":{"rows":1,"cols":1},"cells":{"A1":{"v":1}}}]}"#
    node.contentFit = nil
    svg = boardSVG(Worksheet(title: "Füzet", nodes: [node]), fileText: { _ in single })
    #expect(!svg.contains(">Egyetlen</text>"))
    // Grafikon: a saját munkalapja (alapból az első), nem a dobozon mutatott. A doboz itt az elsőt mutatja (x), a grafikon
    // címkéje (y) csak a második munkalapon van.
    node.file?.sheet = nil
    var chart = Idea(id: "ch", type: "chart", position: Point(x: 500, y: 0))
    chart.chart = ChartSettings(kind: "bar")
    let edges = [Connection(id: "e", source: "tb", target: ConnectionTarget(node: "ch", point: nil))]
    svg = boardSVG(Worksheet(title: "Füzet", nodes: [node, chart], edges: edges), fileText: { $0.id == "tb" ? table : nil })
    #expect(!svg.contains(">y</text>"))
    chart.chart = ChartSettings(kind: "bar", sheet: "sh-2")
    svg = boardSVG(Worksheet(title: "Füzet", nodes: [node, chart], edges: edges), fileText: { $0.id == "tb" ? table : nil })
    #expect(svg.contains(">y</text>"))
    let parser = XMLParser(data: Data(svg.utf8))
    #expect(parser.parse())
}
