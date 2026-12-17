import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkMcp
@testable import ThinkNodes

@Test func themeProjectRoundTrip() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let creator = User(name: "creator", role: .editor, passwordHash: "")
    let other = User(name: "other", role: .admin, passwordHash: "")
    let path = try WorksheetPath(["ThemeDemo"])
    var sheet = try store.open(path, user: creator)
    sheet.background = "@0"
    sheet.nodes = [Idea(id: "box", text: "Vázlat", position: Point(x: 0, y: 0), fill: "@2", textColor: "@1")]
    sheet.appearance = Appearance(theme: 3, palette: 1)
    sheet.gridSpacing = 24
    sheet.edges = [Connection(id: "wire", sourcePoint: Point(x: 0, y: 80),
                              target: ConnectionTarget(point: Point(x: 120, y: 80)))]
    let saved = try store.update(path, worksheet: sheet, user: other)
    #expect(saved.creator == creator.name)
    let reopened = try store.load(path, user: creator)
    #expect(reopened == saved)
    let data = try Data(contentsOf: root.appendingPathComponent("ThemeDemo/ThemeDemo.thnode"))
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(json["background"] as? Int == 0)
    #expect((json["nodes"] as? [[String: Any]])?.first?["fill"] as? Int == 2)
    let dark = boardSVG(reopened, mode: "dark")
    let light = boardSVG(reopened, mode: "light")
    // A Blueprint egymódú (csak esti): nappali kérésre is az esti színek.
    #expect(dark.contains("#14273a") && light.contains("#14273a") && !light.contains("#f2f7fa"))
    #expect(dark.contains(#"points="-83.000,-40.000 83.000,-40.000 88.000,-35.000 "#))
    #expect(dark.contains(##"<pattern id="draft-grid" x="-12.000" y="-12.000" width="120.000" height="120.000""##))
    // Az előnézeti képek (bélyegkép, oldaltérkép, főoldal) rács nélkül készülnek.
    #expect(!boardSVG(reopened, mode: "dark", grid: false).contains("draft-grid"))
    #expect(dark.contains(##"M0 36.000 H120.000 M36.000 0 V120.000"##))
    #expect(dark.contains(##"M0 108.000 H120.000 M108.000 0 V120.000" stroke="#789bb0" stroke-opacity=".08""##))
    #expect(dark.contains(##"M0 12.000 H120.000 M12.000 0 V120.000" stroke="#789bb0" stroke-opacity=".22""##))
    #expect(reopened.painted(mode: "dark").edges[0].type == .straight)
    #expect(!dark.contains("fill=\"@"))
    var liquidGlass = reopened
    liquidGlass.appearance = Appearance(theme: 4, palette: 1)
    liquidGlass.edges.append(Connection(id: "curved", sourcePoint: Point(x: 0, y: 100),
                                         target: ConnectionTarget(point: Point(x: 120, y: 140)), type: .sCurve))
    let glass = boardSVG(liquidGlass, mode: "dark")
    // Üveges látványcsomag (LiquidGlass, id 4): csillogás és fénylő perem a doboz felületén.
    #expect(glass.contains(##"class="fx-sheen" fill="url(#fx-sheen)" pointer-events="none""##))
    #expect(glass.contains(##"fill="#1d2f44" stroke="url(#fx-rim)" stroke-width="1.6" fill-opacity=".64""##))
    #expect(glass.contains("data-wire-taper"))
    var withoutArrows = liquidGlass
    withoutArrows.edges[0].startArrow = false
    withoutArrows.edges[0].endArrow = false
    #expect(boardSVG(withoutArrows, mode: "dark").contains("M 0.000 80.000 Q 60.000 65.600 120.000 80.000"))
    #expect(glass.contains("M 0.000 100.000 C 60.000 100.000 60.000 140.000 108.850 140.000"))
    #expect(!glass.contains("glass-ambient"))
    liquidGlass.edges = [
        Connection(id: "bolt", sourcePoint: Point(x: 0, y: 80),
                   target: ConnectionTarget(point: Point(x: 140, y: 80)), type: .zigzag),
        Connection(id: "zigzag", sourcePoint: Point(x: 0, y: 100),
                   target: ConnectionTarget(point: Point(x: 140, y: 100)), type: .lightning, label: "Zigzag"),
    ]
    let rounded = boardSVG(liquidGlass, mode: "dark")
    // A zigzag (140 hosszon 2 törés, a távolsággal arányos) egyenes kezdő- és végszakasza két további lekerekített
    // töréspont; a villám 2.
    #expect(rounded.components(separatedBy: " Q ").count - 1 == 6)
    #expect(rounded.contains(">Zigzag</tspan></text>"))
    var otherEdit = reopened
    otherEdit.title = "Közös szerkesztés"
    _ = try store.update(path, worksheet: otherEdit, user: other)
}

@Test func themePaletteBoundaries() throws {
    var theme = try #require(Themes.catalog.first { $0.id == 1 })
    theme.modes = ["dark"]
    // Régi témafájl: külön vászonszínek nélkül a paletta 0. színe a vászon.
    theme.canvases = nil
    theme.palettes.removeLast(theme.palettes.count - 1)
    theme.palettes[0].aliases = nil
    var colors = (0..<64).map { VisualTheme.Color(id: $0, name: "Tinta", light: "#123456", dark: nil) }
    theme.palettes[0].colors = colors
    #expect(theme.valid)
    var sheet = Worksheet(appearance: Appearance(theme: theme.id, palette: theme.palettes[0].id), title: "Paletta")
    sheet.background = "@63"
    #expect(sheet.painted(mode: "light", catalog: [theme]).background == "#123456")
    colors[0].light = nil
    colors[0].dark = "#456789"
    colors.removeLast(52)
    theme.palettes[0].colors = colors
    #expect(theme.valid)
    #expect(sheet.painted(mode: "light", catalog: [theme]).background == "#456789")
    #expect(sheet.background == "@63")
    theme.palettes[0].colors.removeLast()
    #expect(!theme.valid)
}

/// DESIGN.md „Színek”: a ThinkDefault és a Blueprint palettái: 4 szürke + 20 szín (öt-öt árnyalat világos és sötét sora), külön négy
/// vászonszínnel; a megszűnt színek és paletták a megmaradtakra esnek vissza.
@Test func defaultThemePalettesAndCanvases() throws {
    for theme in Themes.catalog {
        #expect(theme.valid)
        for palette in theme.palettes {
            #expect(!theme.canvases(for: palette).isEmpty && !palette.colors.contains { $0.id == 0 })
            // Minden színnév (MCP) minden palettában feloldható.
            #expect((1...26).allSatisfy { palette.color($0) != nil })
        }
    }
    let theme = try #require(Themes.catalog.first { $0.id == 1 })
    #expect(theme.palettes.map(\.id) == [1, 11, 10] && theme.palettes.allSatisfy { $0.colors.count == 24 })
    #expect(theme.canvases?.map(\.id) == [0, 1, 2, 3])
    func luminance(_ color: VisualTheme.Color) -> Double { contrastRatio(color.light ?? "", "#000000") ?? 0 }
    let blueprint = try #require(Themes.catalog.first { $0.id == 3 })
    for palette in theme.palettes + blueprint.palettes {
        #expect(palette.colors.count == 24 && palette.colors.prefix(4).map(\.id) == [8, 26, 3, 1])
        // Egymás alatti sorok: ugyanaz az árnyalat világosabb, alatta sötétebb változata.
        for start in [4, 14] { for i in start..<start + 5 { #expect(luminance(palette.colors[i]) > luminance(palette.colors[i + 5])) } }
    }
    var sheet = Worksheet(title: "Vászon")
    sheet.appearance = Appearance(theme: 1, palette: 1)
    sheet.background = "@2"
    sheet.nodes = [Idea(id: "canvas", text: "a", position: Point(x: 0, y: 0), fill: "@0", textColor: "@1"),
                   Idea(id: "former", text: "b", position: Point(x: 300, y: 0), fill: "@19", textColor: "@1")]
    let painted = sheet.painted(mode: "light")
    // A háttér a vászonszínek 2-ese (nem a paletta 2-es színe); a vászonszínű doboz ezt követi.
    #expect(painted.background == "#f3f7fc" && painted.nodes[0].fill == "#f3f7fc")
    #expect(painted.nodes[1].fill == theme.palettes[0].color(11)?.light)
}

/// Automatikus színek: a vonal a vászonhoz igazodik, a Blueprint betűje a doboz színének árnyalata (tonalInk).
@Test func automaticLineAndTonalTextColors() throws {
    var sheet = Worksheet(title: "Automatikus")
    sheet.appearance = Appearance(theme: 1, palette: 1)
    sheet.edges = [Connection(id: "wire", sourcePoint: Point(x: 0, y: 0), target: ConnectionTarget(point: Point(x: 100, y: 0)))]
    #expect(sheet.painted(mode: "light").edges[0].color == "#60646c")
    sheet.background = "#50545c"
    let wire = try #require(sheet.painted(mode: "light").edges[0].color)
    #expect((contrastRatio(wire, "#50545c") ?? 0) >= 3)
    var plan = Worksheet(title: "Terv")
    plan.appearance = Appearance(theme: 3, palette: 1)
    plan.nodes = [Idea(id: "a", text: "a", position: Point(x: 0, y: 0), fill: "@6", textColor: "@1"),
                  Idea(id: "b", text: "b", position: Point(x: 300, y: 0), fill: "@6", textColor: "#ff0000"),
                  Idea(id: "c", text: "c", position: Point(x: 600, y: 0), fill: "@6", backgroundMode: .free, textColor: "@7")]
    let inks = plan.painted(mode: "dark").nodes
    let ink = try #require(inks[0].labelInk)
    #expect(ink != "#000000" && ink != "#ffffff" && (contrastRatio(ink, inks[0].fill) ?? 0) >= 4.5)
    // Kézi szín és a Keret nélküli szöveg választott színe változatlan.
    #expect(inks[1].labelInk == nil && inks[2].labelInk == nil)
    // A vászonszínű doboz kerete minden témában és módban elválik a vászontól.
    for theme in Themes.catalog {
        var board = Worksheet(title: "Vászonszín")
        board.appearance = Appearance(theme: theme.id, palette: theme.palettes[0].id)
        board.nodes = [Idea(id: "a", text: "a", position: Point(x: 0, y: 0), fill: "@0")]
        for mode in ["light", "dark"] {
            let node = board.painted(mode: mode).nodes[0]
            let border = node.surfaceBorder ?? (theme.graphics?.frame?.color == "fill" ? node.fill : node.border)
            #expect((contrastRatio(border, node.fill) ?? 0) >= 1.5, "\(theme.name) \(mode)")
        }
    }
    #expect(tonalInk("#ffffff") == "#6b6b6b" || (contrastRatio(tonalInk("#ffffff") ?? "", "#ffffff") ?? 0) >= 6)
}

@Test func themeChangesPreserveLiteralColorsOnDisk() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let creator = User(name: "creator", role: .editor, passwordHash: "")
    let path = try WorksheetPath(["MixedPaint"])
    var sheet = try store.open(path, user: creator)
    sheet.background = "#213a57"
    sheet.nodes = [Idea(id: "box", text: "Vázlat", position: Point(x: 0, y: 0),
                        fill: "@2", textColor: "#aBcDeF")]
    sheet.edges = [Connection(id: "wire", sourcePoint: Point(x: 0, y: 80),
                              target: ConnectionTarget(point: Point(x: 120, y: 80)), color: "#9022AA")]
    sheet = try store.update(path, worksheet: sheet, user: creator)
    let originalFill = sheet.painted(mode: "light").nodes[0].fill
    sheet.appearance = Appearance(theme: 3, palette: 1)
    _ = try store.update(path, worksheet: sheet, user: creator)
    let reopened = try store.load(path, user: creator)
    let data = try Data(contentsOf: root.appendingPathComponent("MixedPaint/MixedPaint.thnode"))
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let box = try #require((json["nodes"] as? [[String: Any]])?.first)
    #expect(json["background"] as? String == "#213a57")
    #expect(box["fill"] as? Int == 2)
    #expect(box["textCol"] as? String == "#aBcDeF")
    #expect((json["edges"] as? [[String: Any]])?.first?["color"] as? String == "#9022AA")
    #expect(reopened.painted(mode: "light").nodes[0].fill != originalFill)
    for mode in ["light", "dark"] {
        let display = reopened.painted(mode: mode)
        #expect(display.nodes[0].textColor == "#aBcDeF")
        #expect(display.edges[0].color == "#9022AA")
        #expect(reopened.resolvedBackground(mode: mode) == "#213a57")
    }
}

@Test func lineScaleByTypeAndAppearance() throws {
    let scale = try JSONDecoder().decode([String: LineScale].self,
        from: Data(#"{"straight": 2, "arc": {"plain": 0.5, "dashed": 1.5, "thick": 3}}"#.utf8))
    var wire = Connection(id: "wire", sourcePoint: Point(x: 0, y: 0), target: ConnectionTarget(point: Point(x: 100, y: 0)))
    #expect(wire.scaledWidth(scale) == 4)
    wire.type = .arc
    #expect(wire.scaledWidth(scale) == 1)
    wire.appearance = .dashed
    #expect(wire.scaledWidth(scale) == 3)
    // Megjelenés, amelyhez a téma nem ad szorzót: 1 (a régi „thick” kulcs érvényes, de hatástalan).
    wire.appearance = .dotted
    #expect(wire.scaledWidth(scale) == 2)
    let allValid = scale.values.allSatisfy { $0.valid }
    #expect(allValid)
    #expect(!LineScale.byAppearance(["wavy": 1]).valid && !LineScale.uniform(0).valid)
}

@Test func liquidGlassTheme() throws {
    let theme = try #require(Themes.catalog.first { $0.name == "Liquid Glass" })
    let colorCounts = theme.palettes.map(\.colors.count)
    #expect(theme.valid && colorCounts == [20, 20, 20, 20, 20])
    var sheet = Worksheet(title: "Liquid")
    sheet.background = "@0"
    sheet.appearance = Appearance(theme: theme.id, palette: 2)
    sheet.nodes = [Idea(id: "box", text: "Üveg", position: Point(x: 0, y: 0), fill: "@2", textColor: "@1")]
    let svg = boardSVG(sheet, mode: "dark")
    #expect(svg.contains(#"data-effects="liquid""#) && svg.contains(#"stroke="url(#fx-rim)""#))
    #expect(svg.contains(#"class="fx-sheen" fill="url(#fx-sheen)""#) && svg.contains(#"class="fx-shadow""#))
    #expect(svg.contains(#"rx="22.000""#) && svg.contains("fx-aurora-2"))
    // Más témában a látványcsomag egyetlen eleme sem jelenik meg.
    sheet.appearance = Appearance(theme: 1, palette: 1)
    #expect(!boardSVG(sheet, mode: "dark").contains("fx-"))
}

/// A megszűnt Minimalist téma (7) és a ThinkDefault megszűnt palettái (2–9): a régi lap megnyitáskor az alaptéma első
/// palettáját kapja (Theme.swift repairAppearance).
@Test func retiredThemesAndPalettesFallBackToTheDefault() throws {
    #expect(!Themes.catalog.contains { $0.id == 7 || $0.name == "Minimalist" })
    let theme = try #require(Themes.catalog.first { $0.id == 1 })
    #expect(theme.valid && !theme.palettes.contains { (2...9).contains($0.id) })
    var sheet = Worksheet(title: "Régi Minimalist")
    sheet.appearance = Appearance(theme: 7, palette: 2)
    sheet.repairAppearance()
    #expect(sheet.appearance == Appearance(theme: 1, palette: 1))
    sheet.appearance = Appearance(theme: 1, palette: 6)
    sheet.repairAppearance()
    #expect(sheet.appearance == Appearance(theme: 1, palette: 1))
    // A keret fajtája csak "outline" vagy "none" lehet.
    var frame = try JSONDecoder().decode(VisualTheme.Graphics.Frame.self, from: Data(#"{"kind": "none"}"#.utf8))
    #expect(frame.valid && frame.hidden)
    frame.kind = "side"
    #expect(!frame.valid)
}

/// NCurses téma (graphics.effects "terminal"): a sima doboz belső kerete egyetlen path a szöveg színében, a felületnek nincs
/// körvonala. Lekerekített doboz: egy vonal kerek sarkokkal (a doboz szögletes, rx 0); téglalap: dupla vonal; más forma:
/// dupla vonal a beljebb tolt formával. Kemény árnyék csak a Kiemelés alatt. A Keret nélküli doboznak nincs kerete. A szürke
/// ablakon a fehér tinta helyett a fekete (a tinta nappali változata) olvasható.
@Test func ncursesThemeDrawsShapeFramesAndHardShadow() throws {
    let theme = try #require(Themes.catalog.first { $0.name == "NCurses" })
    #expect(theme.valid && theme.graphics?.effects == "terminal" && theme.graphics?.glow == 0 && theme.modes == ["dark"])
    #expect(theme.palettes.count == 5 && theme.palettes.allSatisfy { $0.colors.count >= 16 })
    var sheet = Worksheet(title: "NCurses")
    sheet.background = "@0"
    sheet.appearance = Appearance(theme: theme.id, palette: 1)
    var rectangle = Idea(id: "rect", text: "Téglalap", position: Point(x: 0, y: 200), fill: "@2", textColor: "@1")
    rectangle.shape = .rectangle
    rectangle.elevated = true
    var diamond = Idea(id: "diamond", text: "Rombusz", position: Point(x: 300, y: 200), fill: "@2", textColor: "@1")
    diamond.shape = .diamond
    sheet.nodes = [Idea(id: "gray", text: "Ablak", position: Point(x: 0, y: 0), fill: "@2", textColor: "@1"),
                   Idea(id: "free", text: "Szabad", position: Point(x: 300, y: 0), fill: "@4", backgroundMode: .free, textColor: "@1"),
                   rectangle, diamond]
    #expect(sheet.painted(mode: "dark").nodes[0].labelInk == "#000000")
    let svg = boardSVG(sheet, mode: "dark")
    let frames = try NSRegularExpression(pattern: #"class="tui-frame" d="([^"]+)""#)
    let paths = frames.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { String(svg[Range($0.range(at: 1), in: svg)!]) }
    #expect(paths.count == 3)
    let subpaths = paths.map { $0.components(separatedBy: "M").count - 1 }
    // Lekerekített (alap) doboz: egy kerek sarkú vonal; téglalap, rombusz: dupla.
    #expect(subpaths.sorted() == [1, 2, 2])
    #expect(paths.contains { $0.contains(" 0 0 1 ") })
    #expect(svg.contains(##"stroke="#000000""##))
    // A doboz maga szögletes, árnyék csak a kiemelt téglalap alatt.
    #expect(svg.contains(##"rx="0" class="node-surface" fill="#aaaaaa" stroke="none""##) || svg.contains(##"class="node-surface" fill="#aaaaaa" stroke="none""##))
    #expect(!svg.contains(##"rx="12""##))
    #expect(svg.components(separatedBy: #"class="tui-shadow""#).count - 1 == 1)
    // A rombusz belső keretei befelé tolva: a csúcsok a doboz félméreténél közelebb vannak a középponthoz.
    #expect(insetPolygon([(0, -10), (10, 0), (0, 10), (-10, 0)], 1).allSatisfy { abs(abs($0.x) + abs($0.y) - 8.5858) < 0.001 })
    // Más témában a csomag egyetlen eleme sem jelenik meg.
    sheet.appearance = Appearance(theme: 1, palette: 1)
    #expect(!boardSVG(sheet, mode: "dark").contains("tui-"))
}

/// Olvasható szöveg (Rendering.swift labelInk, editor.js boxInk): ha az automatikus vagy a palettából választott szövegszín
/// a doboz felületén (a kitöltés a vászon fölött, a téma átlátszatlanságával) nem elég kontrasztos, a téma tintájának
/// jobb változata jön; a kézzel megadott #rrggbb változatlan.
@Test func unreadableBoxTextGetsThemeInk() throws {
    let theme = try #require(Themes.catalog.first { $0.name == "Liquid Glass" })
    let palette = try #require(theme.palettes.first)
    var sheet = Worksheet(title: "Kontraszt")
    sheet.background = "@0"
    sheet.appearance = Appearance(theme: theme.id, palette: palette.id)
    let ink = { (id: Int, mode: String) in palette.colors.first { $0.id == id }.flatMap { mode == "dark" ? $0.dark : $0.light } }
    // Világos módban világos (paletta 2) szöveg a zöld (64%-os üveg) kitöltésen: a téma sötét tintája.
    sheet.nodes = [Idea(id: "green", text: "Zöld", position: Point(x: 0, y: 0), fill: "@13", textColor: "@2"),
                   Idea(id: "plain", text: "Alap", position: Point(x: 300, y: 0), fill: "@2", textColor: "@1"),
                   Idea(id: "free", text: "Szabad", position: Point(x: 600, y: 0), fill: "@13", backgroundMode: .free, textColor: "@2")]
    let light = sheet.painted(mode: "light")
    #expect(light.nodes[0].labelInk == ink(1, "light"))
    // (a Keret nélküli szöveg választott színe viszont pontosan a választott).
    #expect(light.nodes[1].labelInk == nil && light.nodes[2].labelInk == nil)
    #expect(boardSVG(sheet, mode: "light").contains(##"fill="\##(ink(1, "light") ?? "")""##))
    // Kézi szín: rosszul olvashatóan is az marad, ami meg van adva; az MCP ellenőrzése (manualInks: false) megtalálja.
    sheet.nodes[0].textColor = "#ffffff"
    #expect(sheet.painted(mode: "light").nodes[0].labelInk == nil && sheet.painted(mode: "light").nodes[0].textColor == "#ffffff")
    #expect(sheet.painted(mode: "light", manualInks: false).nodes[0].labelInk == ink(1, "light"))
    // Fájldoboz és grafikon: az automatikus szín sötét dobozon világos tinta; a kép felirata nem változik.
    sheet.nodes = [Idea(id: "file", type: "text", file: CanvasFile(asset: "a.txt"), position: Point(x: 0, y: 0), fill: "#101820", textColor: "@1"),
                   Idea(id: "chart", type: "chart", text: "", position: Point(x: 600, y: 0), fill: "#101820", textColor: "@1"),
                   Idea(id: "image", type: "image", file: CanvasFile(asset: "a.png"), position: Point(x: 1200, y: 0), fill: "#101820", textColor: "@1")]
    let files = sheet.painted(mode: "light").nodes
    #expect(files[0].labelInk == ink(1, "dark") && files[1].labelInk == ink(1, "dark") && files[2].labelInk == nil)
    // Sötét módban sötét szöveg a sötét kitöltésen: a téma világos tintája.
    sheet.nodes = [Idea(id: "dark", text: "Sötét", position: Point(x: 0, y: 0), fill: "@2", textColor: "@2")]
    #expect(sheet.painted(mode: "dark").nodes[0].labelInk == ink(1, "dark"))
    #expect(contrastRatio("#ffffff", "#000000").map { abs($0 - 21) < 0.001 } == true)
    // Konténerbe tett Keret nélküli doboz: alatta a (sötét) konténer látszik, nem a világos vászon – a világos tinta jön.
    sheet.nodes = [Idea(id: "outer", text: "", position: Point(x: 0, y: 0), width: 600, height: 400, fill: "#101820", container: true),
                   Idea(id: "inner", text: "Benne", position: Point(x: 0, y: 0), fill: "@2", backgroundMode: .free, textColor: "@1", parent: "outer"),
                   Idea(id: "outside", text: "Kint", position: Point(x: 900, y: 0), fill: "@2", backgroundMode: .free, textColor: "@1")]
    let nested = sheet.painted(mode: "light")
    #expect(nested.nodes[1].labelInk == ink(1, "dark"))
    #expect(nested.nodes[2].labelInk == nil)
}

@Test func themedBoxFrame() throws {
    var sheet = Worksheet(title: "Keret")
    sheet.background = "@0"
    sheet.nodes = [Idea(id: "box", text: "Keret", position: Point(x: 0, y: 0), fill: "@4", textColor: "@1")]
    let bad = VisualTheme.Graphics.Frame(width: 40, color: "fill", fillOpacity: nil, halo: nil)
    #expect(!bad.valid)
    // Keret nélküli témában a doboz változatlan.
    sheet.appearance = Appearance(theme: 1, palette: 1)
    let plain = boardSVG(sheet, mode: "dark")
    #expect(plain.contains(#"stroke-width="1.6""#) && !plain.contains("node-halo"))
}

/// Szabadkézi rajz: a szerver (Sketch.swift) ugyanazt rajzolja, mint a szerkesztő (Public/sketch.js). Közös esetek:
/// Tests/Fixtures/sketch.json (kliensoldali párja: Tests/Editor/sketch.mjs). A két oldal trigonometriája egy-egy
/// utolsó jegyben eltérhet, ezért a számok 0,11-es tűréssel egyeznek.
@Test func sketchMatchesSharedFixtures() throws {
    struct Case: Decodable {
        var id: String; var shape: String; var width: Double; var height: Double; var roughness: Double; var passes: Int
        var vertices: [[Double]]?; var fill: [Token]; var strokes: [[Token]]; var shift: [Double]
    }
    enum Token: Decodable {
        case command(String), number(Double)
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let number = try? value.decode(Double.self) { self = .number(number) } else { self = .command(try value.decode(String.self)) }
        }
    }
    struct Fixture: Decodable { var seed: UInt32; var sticky: String; var cases: [Case] }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/sketch.json")
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    #expect(sketchSeed("box-a") == fixture.seed && stickyColor("#f0bd23") == fixture.sticky)
    func tokens(_ d: String) -> [Token] {
        var result: [Token] = [], number = ""
        func flush() { if !number.isEmpty { result.append(.number(Double(number)!)); number = "" } }
        for character in d {
            if character.isLetter { flush(); result.append(.command(String(character))) }
            else if character == " " { flush() }
            else if character == "-" { flush(); number = "-" }
            else { number.append(character) }
        }
        flush()
        return result
    }
    func same(_ a: [Token], _ b: [Token]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { pair in
            switch pair {
            case let (.command(x), .command(y)): x == y
            case let (.number(x), .number(y)): abs(x - y) <= 0.11
            default: false
            }
        }
    }
    for item in fixture.cases {
        let shape = try #require(Shape(rawValue: item.shape))
        let outline = sketchOutline(shape, width: item.width, height: item.height, vertices: item.vertices?.map { ($0[0], $0[1]) })
        let drawn = SketchPen.paths(seed: sketchSeed(item.id), outline: outline, rough: item.roughness, passes: item.passes)
        #expect(same(tokens(drawn.fill), item.fill), "kitöltés: \(item.id)")
        #expect(drawn.strokes.count == item.strokes.count && zip(drawn.strokes, item.strokes).allSatisfy { same(tokens($0), $1) }, "körvonal: \(item.id)")
        let shift = sketchShift(sketchSeed(item.id), rough: item.roughness)
        #expect(abs(shift.0 - item.shift[0]) <= 0.11 && abs(shift.1 - item.shift[1]) <= 0.11, "eltolás: \(item.id)")
    }
}

@Test func whiteBoardTheme() throws {
    let theme = try #require(Themes.catalog.first { $0.name == "WhiteBoard" })
    #expect(theme.valid && theme.graphics?.sketch != nil && theme.graphics?.paper?.grid == "sticky")
    var sheet = Worksheet(title: "Tábla")
    sheet.background = "@0"
    sheet.appearance = Appearance(theme: theme.id, palette: 1)
    sheet.nodes = [Idea(id: "box", text: "Filc", position: Point(x: 0, y: 0), fill: "@4", textColor: "@1")]
    for mode in ["light", "dark"] {
        let svg = boardSVG(sheet, mode: mode)
        // A kattintható felület a szabályos alak (láthatatlan), fölötte a szabadkézi kitöltés és egyetlen folytonos vonal.
        #expect(svg.contains(#"class="node-surface""#) && svg.contains(#"fill-opacity="0" stroke="none""#))
        #expect(svg.contains("sketch-fill") && svg.components(separatedBy: "class=\"sketch-stroke\"").count - 1 == 1)
        // Háttérfény (filcnyom) nincs; a vászon textúrája mintaként (graphics.textures), a doboz nem kap külön textúrát.
        #expect(!svg.contains("sketch-smudge") && !svg.contains("stroke-dasharray"))
        #expect(svg.contains(#"id="worksheet-texture""#) && svg.contains("url(#worksheet-texture)") && !svg.contains("tn-texture-box"))
    }
    // Más témában semmi szabadkézi elem nincs.
    sheet.appearance = Appearance(theme: 1, palette: 1)
    let plain = boardSVG(sheet, mode: "light")
    #expect(!plain.contains("sketch-") && !plain.contains("paper-"))
}

/// Törölt téma vagy paletta: a lap megnyílik az alaptémával, és menthető (Theme.swift repairAppearance).
@Test func missingThemeFallsBackToDefault() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let user = User(name: "creator", role: .editor, passwordHash: "")
    let path = try WorksheetPath(["Torolt"])
    var sheet = try WorksheetStore(root: root).open(path, user: user)
    sheet.background = "@0"
    sheet.nodes = [Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0), fill: "@2", textColor: "@1")]
    sheet.appearance = Appearance(theme: 3, palette: 1)
    _ = try WorksheetStore(root: root).update(path, worksheet: sheet, user: user)
    let file = root.appendingPathComponent("Torolt/Torolt.thnode")
    func rewrite(theme: Int, palette: Int) throws {
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["appearance"] = ["theme": theme, "palette": palette]
        try JSONSerialization.data(withJSONObject: json).write(to: file)
    }
    // Nem létező téma: az alaptéma (ThinkDefault, 1) első palettája.
    try rewrite(theme: 999, palette: 7)
    var loaded = try WorksheetStore(root: root).load(path, user: user)
    #expect(loaded.appearance == Appearance(theme: 1, palette: 1))
    #expect(!boardSVG(loaded, mode: "dark").contains("fill=\"@"))
    // Létező téma, nem létező paletta: a téma első palettája.
    try rewrite(theme: 3, palette: 42)
    loaded = try WorksheetStore(root: root).load(path, user: user)
    #expect(loaded.appearance == Appearance(theme: 3, palette: 1))
    // A szerkesztő még a törölt témát küldi: a mentés sikerül, az alaptémát írja ki.
    var stale = loaded
    stale.appearance = Appearance(theme: 999, palette: 1)
    let saved = try WorksheetStore(root: root).update(path, worksheet: stale, user: user)
    #expect(saved.appearance == Appearance(theme: 1, palette: 1))
    // Téma nélküli (régi) munkalap változatlan marad.
    var plain = Worksheet(title: "Régi")
    plain.repairAppearance()
    #expect(plain.appearance == nil)
}

/// Esti színek nélküli téma: a `modes` elhagyható, sötét módban a nappali színek látszanak.
@Test func themeWithoutDarkColors() throws {
    // 16 szín, csak nappali változattal: #102233, #182233, #202233 …
    let colors = (0..<16).map { id in
        ["id": id, "name": "Szín \(id)", "light": "#" + String(format: "%02x", 0x10 + id * 8) + "2233"] as [String: Any]
    }
    let document: [String: Any] = ["version": 1, "id": 77, "name": "Nappali", "palettes": [["id": 1, "name": "Egy", "colors": colors]]]
    let light = try JSONDecoder().decode(VisualTheme.self, from: JSONSerialization.data(withJSONObject: document))
    #expect(light.valid && light.modes == ["light"])
    var sheet = Worksheet(title: "Nappali")
    sheet.background = "@0"
    sheet.appearance = Appearance(theme: 77, palette: 1)
    sheet.nodes = [Idea(id: "box", text: "Doboz", position: Point(x: 0, y: 0), fill: "@2", textColor: "@1")]
    let dark = sheet.painted(mode: "dark", catalog: [light])
    #expect(dark.background == "#102233" && dark.nodes[0].fill == "#202233")
    // A téma sötét módot is ígér, de a palettának nincs esti színe: szintén a nappali színek.
    var promised = light
    promised.modes = ["light", "dark"]
    #expect(sheet.painted(mode: "dark", catalog: [promised]).background == "#102233")
    // Esti színnel, `modes` nélkül: mindkét mód.
    let both = try JSONDecoder().decode(VisualTheme.self, from: Data(#"""
        {"version": 1, "id": 78, "name": "Kettő", "palettes": [{"id": 1, "name": "Egy", "colors": [
        {"id": 0, "name": "a", "light": "#ffffff", "dark": "#000000"}]}]}
        """#.utf8))
    #expect(both.modes == ["light", "dark"])
}

// A doboz neve és megjegyzése a mögötte lévő felülethez olvasható: sötét konténerben világos, a konténerből kilógó
// doboznál (a név már a vászon fölött áll) a vászonhoz igazodik; félig kilógva a rosszabbik háttérhez is olvasható.
@Test func nameAndCommentInkFollowTheContainerBehindThem() throws {
    func box(_ id: String, x: Double, y: Double, parent: String? = nil) -> Idea {
        var node = Idea(id: id, text: "x", position: Point(x: x, y: y), width: 120, height: 60, parent: parent, boxName: "Név")
        node.comment = "megjegyzés"
        return node
    }
    var host = Idea(id: "host", text: "Konténer", position: Point(x: 0, y: 0), width: 600, height: 400, fill: "#0b1420", container: true, boxName: "Konténer neve")
    host.verticalAlignment = .top
    let sheet = Worksheet(appearance: Appearance(), title: "Lap", nodes: [
        host, box("in", x: 0, y: 0, parent: "host"), box("top", x: 0, y: -190, parent: "host"), box("low", x: 0, y: 190, parent: "host"),
        box("free", x: 900, y: 0)], edges: []).painted(mode: "light")
    func node(_ id: String) -> Idea { sheet.nodes.first { $0.id == id }! }
    let canvas = try #require(node("free").canvasInk)
    // Konténer nélküli doboznál és a konténer saját nevénél nincs sávkeresés: a vászon tintája.
    #expect(node("free").inkHosts == nil && node("host").inkHosts == nil && node("host").outsideInk(-220) == canvas)
    // Belül: a név és a megjegyzés sorai a sötét konténeren, a vászonétól eltérő (világos) tintával.
    let inside = try #require(node("in").outsideInk(-45))
    #expect(inside != canvas && node("in").outsideInk(45) == inside && node("in").outsideInk(60) == inside)
    #expect((contrastRatio(inside, "#0b1420") ?? 0) > (contrastRatio(canvas, "#0b1420") ?? 0))
    // Felül kilógó doboz (a teteje a konténer fölött 20 képponttal): a neve a vásznon, a megjegyzése a konténeren.
    #expect(node("top").outsideInk(-45) == canvas && node("top").outsideInk(45) == inside)
    // Alul kilógó doboz: a megjegyzés sorai egyenként – ami a szélen belül van, világos; ami kívül, sötét.
    #expect(node("low").outsideInk(-45) == inside && node("low").outsideInk(5) == inside && node("low").outsideInk(15) == canvas)
    // A rajzban a név a kiszámolt színnel áll.
    let svg = renderWorksheetCanvas(Worksheet(appearance: Appearance(), title: "Lap", nodes: [host, box("in", x: 0, y: 0, parent: "host")], edges: []).painted(mode: "light"), siteHost: nil)
    #expect(svg.contains("class=\"node-name\"") && svg.contains("fill=\"\(inside)\">Név</tspan>"))
}

// A bekötött vonal vége a doboz fölötti név, illetve a doboz alatti megjegyzés külső szélénél áll meg; szöveg nélküli
// doboznál és a szöveg mellett elhaladó vonalnál nem változik.
@Test func lineEndsStopAtTheNameAndCommentOutsideTheBox() {
    var named = Idea(id: "n", text: "Doboz", position: Point(x: 0, y: 0), width: 160, height: 60)
    named.boxName = "Név"
    named.comment = "megjegyzés"
    let boxes = outsideTextBoxes(named)
    #expect(boxes.count == 2 && boxes[0].y1 == -30 && boxes[0].y0 < -30 && boxes[1].y0 == 30 && boxes[1].y1 > 30)
    // Felülről, középen érkező vonal: a név teteje.
    let above = clearOfText(Point(x: 0, y: -30), toward: Point(x: 0, y: -300), node: named)
    #expect(above.x == 0 && above.y == boxes[0].y0)
    // Alulról: a megjegyzés alja.
    let below = clearOfText(Point(x: 0, y: 30), toward: Point(x: 0, y: 300), node: named)
    #expect(below.y == boxes[1].y1)
    // Oldalról és a szöveg mellett felfelé: változatlan.
    #expect(clearOfText(Point(x: 80, y: 0), toward: Point(x: 400, y: 0), node: named) == Point(x: 80, y: 0))
    #expect(clearOfText(Point(x: 70, y: -30), toward: Point(x: 70, y: -300), node: named) == Point(x: 70, y: -30))
    // Ferdén: a szöveg oldalán lép ki.
    let slanted = clearOfText(Point(x: 0, y: -30), toward: Point(x: 300, y: -60), node: named)
    #expect(abs(slanted.x - boxes[0].x1) < 0.001 && slanted.y < -30 && slanted.y > boxes[0].y0)
    // Szöveg nélkül nincs téglalap.
    #expect(outsideTextBoxes(Idea(id: "x", text: "Doboz", position: Point(x: 0, y: 0), width: 160, height: 60)).isEmpty)
}
