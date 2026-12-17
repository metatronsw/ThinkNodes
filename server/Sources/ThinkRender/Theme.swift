import Foundation

// Color references travel as integers. Old documents may still contain literal colors.
@propertyWrapper package struct StoredPaint: Codable, Equatable, Sendable {
    package var wrappedValue: String
    package init(wrappedValue: String) { self.wrappedValue = wrappedValue }
    package init(from decoder: Decoder) throws {
        let field = try decoder.singleValueContainer()
        if let id = try? field.decode(Int.self), (0..<64).contains(id) { wrappedValue = "@\(id)" }
        else { wrappedValue = try field.decode(String.self) }
    }
    package func encode(to encoder: Encoder) throws {
        var field = encoder.singleValueContainer()
        if let id = paintID(wrappedValue) { try field.encode(id) }
        else { try field.encode(wrappedValue) }
    }
}

package func paintID(_ value: String) -> Int? {
    guard value.first == "@", let id = Int(value.dropFirst()), (0..<64).contains(id) else { return nil }
    return id
}

@propertyWrapper package struct OptionalPaint: Codable, Equatable, Sendable {
    package var wrappedValue: String?
    package init(wrappedValue: String?) { self.wrappedValue = wrappedValue }
    package init(from decoder: Decoder) throws { wrappedValue = try StoredPaint(from: decoder).wrappedValue }
    package func encode(to encoder: Encoder) throws {
        if let wrappedValue { try StoredPaint(wrappedValue: wrappedValue).encode(to: encoder) }
        else { var field = encoder.singleValueContainer(); try field.encodeNil() }
    }
}
extension KeyedDecodingContainer {
    package func decode(_ type: OptionalPaint.Type, forKey key: Key) throws -> OptionalPaint {
        try decodeIfPresent(type, forKey: key) ?? OptionalPaint(wrappedValue: nil)
    }
}
extension KeyedEncodingContainer {
    package mutating func encode(_ paint: OptionalPaint, forKey key: Key) throws {
        if let value = paint.wrappedValue { try encode(StoredPaint(wrappedValue: value), forKey: key) }
    }
}

package struct Appearance: Codable, Equatable, Sendable {
    package var theme = 1
    package var palette = 1

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(theme: Int = 1, palette: Int = 1) {
        self.theme = theme; self.palette = palette
    }
}
package struct VisualTheme: Codable, Sendable, Equatable {
    package struct Color: Codable, Equatable, Sendable {
        package var id: Int; package var name: String; package var light: String?; package var dark: String?
        package init(id: Int, name: String, light: String? = nil, dark: String? = nil) { self.id = id; self.name = name; self.light = light; self.dark = dark }
    }
    package struct Palette: Codable, Equatable, Sendable {
        package var id: Int; package var name: String; package var colors: [Color]
        /// A paletta saját vászonszínei a témáé (`VisualTheme.canvases`) helyett.
        package var canvases: [Color]? = nil
        /// A palettából hiányzó szín-ID helyett használt szín („13” → 16): megszűnt szín, vagy amelyet csak más paletta ismer.
        package var aliases: [String: Int]? = nil
        package init(id: Int, name: String, colors: [Color]) { self.id = id; self.name = name; self.colors = colors }
        package func color(_ id: Int) -> Color? {
            colors.first { $0.id == id } ?? aliases?["\(id)"].flatMap { other in colors.first { $0.id == other } }
        }
        /// Van-e a palettának esti színe; ha nincs, sötét módban is a nappali színek látszanak.
        package var hasDark: Bool { colors.contains { $0.dark != nil } }
    }
    package struct Graphics: Codable, Equatable, Sendable {
        package var glow: Double?
        package var selection: Int?
        // Clockwise convex contour in units of half the box dimensions.
        package var contour: [Point]?
        package var linePoints: [Point]?
        package var box: Shape?
        package var boxChamfer: Double?
        package var validGeometry: Bool {
            if let linePoints, linePoints.isEmpty || linePoints.count > 12 ||
                !linePoints.allSatisfy({ (0...1).contains($0.x) && (-1...1).contains($0.y) }) { return false }
            guard let contour else { return true }
            guard [.diamond,.triangle,.pentagon,.hexagon,.parallelogram].contains(box),
                  (3...32).contains(contour.count),
                  contour.allSatisfy({ abs($0.x) <= 1 && abs($0.y) <= 1 }) else { return false }
            for i in contour.indices {
                let a = contour[i], b = contour[(i+1) % contour.count]
                guard a.x*b.y-a.y*b.x > 0.0001 else { return false }
                for p in contour where (b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x) < -0.0001 { return false }
            }
            return true
        }
        package var line: ConnectionType?
        package var lineArc: Double?
        package var roundedWires: Bool?
        package var junction: Shape?
        package var grid: String?
        package var glass: Bool?
        package var junctionSize: Double?
        /// Vonalvastagság-szorzók vonaltípusonként (straight, sCurve, zigzag, lightning, arc, rope) és megjelenésenként
        /// (plain, thick, dashed, dotted). Egy típus értéke egyetlen szám (minden megjelenésre) vagy megjelenésenkénti
        /// szorzók. A vonal vastagsága = a méret alapvastagsága × a szorzó (vastag megjelenésnél ennek kétszerese).
        package var lineScale: [String: LineScale]?
        /// A lekerekített doboz sarkának sugara vászonegységben (alap: 12).
        package var boxRadius: Double?
        /// A doboz kerete a témából (nélküle: 1,6 vastag, a kitöltésből számolt színnel). `width`: vastagság; `color`:
        /// "fill" = a doboz saját színe, kitöltött dobozon is; `fillOpacity`: a kitöltött felület átlátszatlansága
        /// (áttetsző módban a fele); `halo`: a keret körüli fényudvar átlátszatlansága (háromszoros vastagságú körvonal).
        /// `kind`: a keret fajtája / helye – "outline" (alap): körvonal a doboz körül; "none": a kitöltött dobozon nincs keret
        /// (az üres háttérmódú dobozé és a zárolt konténer jelzése marad; editor.js shape, Rendering.swift boxSurface).
        /// Későbbi bővítésre fenntartva pl. "side": a doboz oldalának színezése keret helyett.
        package struct Frame: Codable, Equatable, Sendable {
            package var width: Double?
            package var color: String?
            package var fillOpacity: Double?
            package var halo: Double?
            package var kind: String?
            package init(width: Double? = nil, color: String? = nil, fillOpacity: Double? = nil, halo: Double? = nil, kind: String? = nil) {
                self.width = width; self.color = color; self.fillOpacity = fillOpacity; self.halo = halo; self.kind = kind
            }
            package var valid: Bool {
                (0.5...16.0).contains(width ?? 1.6) && ["auto", "fill"].contains(color ?? "auto")
                    && (0.0...1.0).contains(fillOpacity ?? 1) && (0.0...1.0).contains(halo ?? 0)
                    && ["outline", "none"].contains(kind ?? "outline")
            }
            /// Kitöltött dobozon nincs keret.
            package var hidden: Bool { kind == "none" }
        }
        package var frame: Frame?
        /// Szabadkézi rajz (sketch.js, Rendering.swift SketchPen): `roughness` a remegés mértéke vászonegységben (0–5,
        /// alap 1,2), `passes` a körvonal húzásainak száma (1–3, alap 2). Sötét módban ugyanígy rajzol, csak a színek mások.
        package struct Sketch: Codable, Equatable, Sendable {
            package var roughness: Double?
            package var passes: Int?
            package var valid: Bool { (0.0...5.0).contains(roughness ?? 1.2) && (1...3).contains(passes ?? 2) }
        }
        package var sketch: Sketch?
        /// Papírfelületek: `grid` (táblázat, CSV) "sticky" = cetli, `text` (szöveg- és kódfájl) "notebook" = füzetlap;
        /// `sheet` a füzetlap, `ink` a papíron álló szöveg, `rule` a sorvonalak, `margin` a margóvonal színe.
        package struct Paper: Codable, Equatable, Sendable {
            package var grid: String?
            package var text: String?
            package var sheet: String?
            package var ink: String?
            package var rule: String?
            package var margin: String?
            package var valid: Bool {
                ["sticky", "plain"].contains(grid ?? "plain") && ["notebook", "plain"].contains(text ?? "plain")
                    && [sheet, ink, rule, margin].allSatisfy { color in
                        color.map { $0.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil } ?? true
                    }
            }
        }
        package var paper: Paper?
        /// Ismétlődő raszteres textúrák (editor.js textureLayer / drawTexture / textureDefinitions, Rendering.swift
        /// textureDefinitions): `images` név → a téma JSON-ja mellett álló képfájl neve (pl. `WhiteBoard.paper.webp`;
        /// webp, png vagy jpg, alkönyvtár nélkül), a szerkesztő a `/themes/<fájl>` címről tölti (gyorsítótárazható); az
        /// önálló SVG-be a betöltéskor beolvasott tartalma kerül (`embedded`, a kliens felé nem kódolt). `size` a csempe
        /// mérete vászonegységben (alap 256). `canvas` a vászon háttere módonként ("light" / "dark"): a kép neve és az
        /// átlátszatlansága; a szerkesztőben a tartalommal együtt mozog és nagyul, szintenként (2^n) áttűnő csempével.
        /// `paper` a papírfelületeké (füzetlap, cetli), módtól független, mert a papír mindig világos. A szabadkézi doboz
        /// nem kap külön textúrát (a felülete halvány tónus, a vászoné átlátszik). A „Díszítő háttér kikapcsolása” elrejti őket.
        package struct Textures: Codable, Equatable, Sendable {
            package struct Layer: Codable, Equatable, Sendable {
                package var image: String
                package var opacity: Double?
            }
            package var size: Double?
            package var images: [String: String]
            package var canvas: [String: Layer]?
            package var paper: Layer?
            /// A képek data URL-ként (név → `data:…;base64,…`): a témakatalógus betöltése tölti ki, az SVG-export használja.
            package var embedded: [String: String] = [:]
            private enum CodingKeys: String, CodingKey { case size, images, canvas, paper }
            package var layers: [Layer] { Array((canvas ?? [:]).values) + (paper.map { [$0] } ?? []) }
            package var valid: Bool {
                guard (32.0...4096.0).contains(size ?? 256), !images.isEmpty, images.count <= 8 else { return false }
                guard Set((canvas ?? [:]).keys).isSubset(of: ["light", "dark"]) else { return false }
                guard images.allSatisfy({ name, file in
                    !name.isEmpty && name.count <= 40 && file.count <= 120 && !file.contains("..")
                        && file.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]*\\.(webp|png|jpg|jpeg)$", options: .regularExpression) != nil
                }) else { return false }
                return layers.allSatisfy { images[$0.image] != nil && (0.0...1.0).contains($0.opacity ?? 1) }
            }
            /// A módhoz tartozó réteg (sötét: a vászon háttere sötét).
            package func canvasLayer(dark: Bool) -> Layer? { canvas?[dark ? "dark" : "light"] }
        }
        package var textures: Textures?
        /// Látványcsomag: "liquid" gazdagabb dobozfelület, háttérfények, rámutatás-, kattintás- és kijelöléseffektek;
        /// "terminal" szöveges képernyő (DOS / ncurses): dupla vonalú keret, kemény árnyék, egyszínű, keret- és
        /// árnyékos panelek. A csomag stílusai az app.css `[data-effects]` / `[data-terminal]` szabályaiban vannak; téma nélküle nem fizet értük.
        package var effects: String?
        package var motionSpeed: Double?
        /// Az automatikus betűszín módja kitöltött dobozon (DESIGN.md „Betűszín”): "contrast" (alap) a téma tintájának
        /// jobban olvasható változata; "tonal" a doboz színének sötétebb vagy világosabb árnyalata (tonalInk).
        package var ink: String?
        /// A Kiemelés árnyékának átlátszatlansága (sima kitöltött dobozon, 0–1, alap 0,44).
        package var shadowOpacity: Double?
        /// Három betűtípus (CSS font-family): alap, valamint két jól eltérő választható.
        package var fonts: [String]?
    }
    package var version: Int
    package var id: Int
    package var name: String
    /// A támogatott módok. Elhagyható: ilyenkor "light", és ha bármelyik színnek van esti változata, "dark" is.
    package var modes: [String]
    /// A vászon (munkalap-háttér) választható színei, a palettától külön; a 0. az alap. A munkalap `background` mezője az
    /// azonosítójukat tárolja. Egy paletta sajátot is adhat (`Palette.canvases`).
    package var canvases: [Color]?
    package var palettes: [Palette]
    package var graphics: Graphics?

    private enum CodingKeys: String, CodingKey { case version, id, name, modes, canvases, palettes, graphics }
    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        version = try fields.decode(Int.self, forKey: .version)
        id = try fields.decode(Int.self, forKey: .id)
        name = try fields.decode(String.self, forKey: .name)
        canvases = try fields.decodeIfPresent([Color].self, forKey: .canvases)
        palettes = try fields.decode([Palette].self, forKey: .palettes)
        graphics = try fields.decodeIfPresent(Graphics.self, forKey: .graphics)
        let hasDark = palettes.contains { $0.colors.contains { $0.dark != nil } }
        modes = try fields.decodeIfPresent([String].self, forKey: .modes) ?? (hasDark ? ["light", "dark"] : ["light"])
    }
    // Lépésenkénti guard: az egyetlen hosszú `&&`-lánc típusellenőrzése ~2 s fordítási időt vitt el.
    package var valid: Bool {
        guard version == 1, !name.isEmpty, !modes.isEmpty, !palettes.isEmpty else { return false }
        let modeSet = Set<String>(modes)
        guard modeSet.count == modes.count, modeSet.isSubset(of: ["light", "dark"]) else { return false }
        let paletteIDs = Set<Int>(palettes.map(\.id))
        guard paletteIDs.count == palettes.count, palettes.allSatisfy(Self.validPalette),
              palettes.allSatisfy({ Self.validCanvases(canvases(for: $0)) }) else { return false }
        guard let graphics else { return true }
        return Self.validGraphics(graphics)
    }

    /// A paletta vászonszínei: a sajátjai, különben a témáé; régi témafájlnál a paletta 0. színe.
    package func canvases(for palette: Palette) -> [Color] {
        palette.canvases ?? canvases ?? palette.colors.filter { $0.id == 0 }
    }

    private static func validCanvases(_ list: [Color]) -> Bool {
        let ids = Set<Int>(list.map(\.id))
        return ids.count == list.count && ids.contains(0) && ids.isSubset(of: Set<Int>(0..<16)) && list.allSatisfy(validColor)
    }

    private static func validPalette(_ palette: Palette) -> Bool {
        let ids = Set<Int>(palette.colors.map(\.id))
        guard (12...64).contains(palette.colors.count), ids.count == palette.colors.count else { return false }
        // A szerepszínek (1 tinta, 2 alap dobozszín, 3 vonal, 4 kijelölés, 5–7 hangsúly) kötelezők.
        guard Set<Int>(1..<8).isSubset(of: ids), ids.isSubset(of: Set<Int>(0..<64)) else { return false }
        guard (palette.aliases ?? [:]).allSatisfy({ key, id in Int(key).map { (1..<64).contains($0) && !ids.contains($0) } == true && ids.contains(id) }) else { return false }
        return palette.colors.allSatisfy(validColor)
    }

    private static func validColor(_ color: Color) -> Bool {
        let variants: [String] = [color.light, color.dark].compactMap { $0 }
        guard !color.name.isEmpty, !variants.isEmpty else { return false }
        return variants.allSatisfy { (value: String) -> Bool in
            value.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil
        }
    }

    private static func validGraphics(_ graphics: Graphics) -> Bool {
        guard graphics.validGeometry else { return false }
        let boxChamfer: Double = graphics.boxChamfer ?? 0
        let glow: Double = graphics.glow ?? 3
        let selection: Int = graphics.selection ?? 4
        let junctionSize: Double = graphics.junctionSize ?? 12
        let lineArc: Double = graphics.lineArc ?? 0
        let motionSpeed: Double = graphics.motionSpeed ?? 1
        guard (0.0...24.0).contains(boxChamfer), (0.0...24.0).contains(glow), (0..<8).contains(selection),
              (4.0...128.0).contains(junctionSize), (0.0...0.25).contains(lineArc), (0.1...5.0).contains(motionSpeed),
              (0.0...1.0).contains(graphics.shadowOpacity ?? 0.44), ["contrast", "tonal"].contains(graphics.ink ?? "contrast")
        else { return false }
        for (name, scale) in graphics.lineScale ?? [:] {
            guard ConnectionType(rawValue: name) != nil, scale.valid else { return false }
        }
        guard graphics.frame?.valid ?? true, graphics.sketch?.valid ?? true, graphics.paper?.valid ?? true,
              graphics.textures?.valid ?? true else { return false }
        guard (0.0...40.0).contains(graphics.boxRadius ?? 12), ["liquid", "terminal"].contains(graphics.effects ?? "liquid") else { return false }
        let grids: [String] = ["dots", "lines", "drafting"]
        guard grids.contains(graphics.grid ?? "dots") else { return false }
        let junctions: [Shape] = [.rectangle, .ellipse, .diamond]
        guard junctions.contains(graphics.junction ?? .ellipse) else { return false }
        guard let fonts = graphics.fonts else { return true }
        return fonts.count == 3 && fonts.allSatisfy(validFont)
    }

    private static func validFont(_ font: String) -> Bool {
        let forbidden: Set<Character> = ["<", ">", "\"", ";", "{", "}"]
        return !font.isEmpty && font.count <= 200 && !font.contains(where: forbidden.contains)
    }
}

/// Egy vonaltípus vastagságszorzója: egyetlen szám, vagy megjelenésenként (plain, thick, dashed, dotted) külön szám.
package enum LineScale: Codable, Equatable, Sendable {
    case uniform(Double)
    case byAppearance([String: Double])
    package init(from decoder: Decoder) throws {
        let field = try decoder.singleValueContainer()
        if let factor = try? field.decode(Double.self) { self = .uniform(factor) }
        else { self = .byAppearance(try field.decode([String: Double].self)) }
    }
    package func encode(to encoder: Encoder) throws {
        var field = encoder.singleValueContainer()
        switch self {
        case .uniform(let factor): try field.encode(factor)
        case .byAppearance(let factors): try field.encode(factors)
        }
    }
    package func factor(_ appearance: ConnectionAppearance) -> Double {
        switch self {
        case .uniform(let factor): factor
        case .byAppearance(let factors): factors[appearance.rawValue] ?? 1
        }
    }
    package var valid: Bool {
        switch self {
        case .uniform(let factor): (0.1...10.0).contains(factor)
        case .byAppearance(let factors):
            factors.allSatisfy { (ConnectionAppearance(rawValue: $0.key) != nil || $0.key == "thick") && (0.1...10.0).contains($0.value) }
        }
    }
}

extension VisualTheme.Graphics {
    package static let defaultFonts = ["system-ui, sans-serif", "Georgia, 'Times New Roman', serif", "'Chalkboard SE', 'Comic Sans MS', cursive"]
    /// A doboz betűtípusa a téma három betűtípusa közül (1-től számozva).
    package func fontFamily(_ index: Int?) -> String {
        let list = fonts ?? Self.defaultFonts
        return list[min(max((index ?? 1) - 1, 0), list.count - 1)]
    }
}

package enum Themes {
    /// A rajzolás alapjának utolsó változása: a futó program (új build), a témák és az ikonkészlet fájljainak legkésőbbi
    /// módosítási ideje. Az ennél régebbi előnézet és bélyegkép újrakészül; sima újraindításkor (változatlan program és
    /// témák) a gyorsítótár megmarad, a szervernek nem kell mindent újrarajzolnia.
    package static let renderEpoch: Date = {
        var latest = Date.distantPast
        func consider(_ url: URL) {
            if let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, date > latest { latest = date }
        }
        if let program = Bundle.main.executableURL { consider(program.resolvingSymlinksInPath()) }
        let folder = URL(fileURLWithPath: RenderResources.publicDirectory)
        for url in (try? FileManager.default.contentsOfDirectory(at: folder.appendingPathComponent("themes"), includingPropertiesForKeys: nil)) ?? [] { consider(url) }
        consider(folder.appendingPathComponent("icons.svg"))
        return latest == .distantPast ? Date() : min(latest, Date())
    }()
    package static let catalog: [VisualTheme] = {
        let dir = URL(fileURLWithPath: RenderResources.publicDirectory).appendingPathComponent("themes")
        var result = [VisualTheme]()
        for url in ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).sorted(by: { $0.path < $1.path }) where url.pathExtension == "json" {
            do {
                var theme = try JSONDecoder().decode(VisualTheme.self, from: Data(contentsOf: url))
                guard theme.valid, !result.contains(where: { $0.id == theme.id }) else { throw RenderError(.invalid) }
                // A textúrák képfájljai a téma JSON-ja mellett; az SVG-exporthoz egyszer beolvasva (legfeljebb 2 MB / kép).
                if let images = theme.graphics?.textures?.images {
                    var embedded = [String: String]()
                    for (name, file) in images {
                        let data = try Data(contentsOf: dir.appendingPathComponent(file))
                        guard data.count <= 2_000_000 else { throw RenderError(.tooLarge) }
                        let ext = (file as NSString).pathExtension.lowercased()
                        let mime = ext == "png" ? "image/png" : ext == "webp" ? "image/webp" : "image/jpeg"
                        embedded[name] = "data:" + mime + ";base64," + data.base64EncodedString()
                    }
                    theme.graphics?.textures?.embedded = embedded
                }
                result.append(theme)
            } catch { print("ThinkNodes: invalid theme \(url.lastPathComponent): \(error)") }
        }
        return result.sorted { $0.id < $1.id }
    }()
}

extension VisualTheme {
    /// Egy tárolt szín (`@ID`, #hex vagy nil) és a szerepe → #hex. A 0. szerep a vászon: az ID a vászonszíneké (régi lapon
    /// a paletta színe is lehet). Más szerepben a 0. szín a munkalap mostani vászonszíne (`background`; editor.js paint).
    fileprivate func paintResolver(paletteID: Int, mode: String?, background: String? = nil) -> ((String?, Int) -> String)? {
        guard let palette = palettes.first(where: { $0.id == paletteID }) else { return nil }
        // Esti színek nélküli paletta sötét módban is a nappali színeket adja (editor.js mode).
        let dark = (mode.flatMap { modes.contains($0) ? $0 : nil } ?? modes[0]) == "dark" && palette.hasDark
        var colors = Dictionary(uniqueKeysWithValues: palette.colors.map { ($0.id, $0) })
        for (key, id) in palette.aliases ?? [:] { if let key = Int(key), colors[key] == nil { colors[key] = colors[id] } }
        let canvases = Dictionary(canvases(for: palette).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func shade(_ color: Color) -> String { (dark ? color.dark ?? color.light : color.light ?? color.dark)! }
        func canvas(_ value: String?) -> String {
            if let value, value.hasPrefix("#") { return value }
            return shade(value.flatMap(paintID).flatMap { canvases[$0] ?? colors[$0] } ?? canvases[0]!)
        }
        let board = canvas(background)
        return { value, role in
            if let value, value.hasPrefix("#") { return value }
            if role == 0 { return canvas(value) }
            let id = value.flatMap(paintID)
            return id == 0 ? board : shade(id.flatMap { colors[$0] } ?? colors[role]!)
        }
    }
}

extension Worksheet {
    /// Törölt (a katalógusban nem szereplő) téma helyett az alaptéma: a ThinkDefault (1), ennek híján a katalógus első
    /// témája, annak első palettája; meglévő témánál a hiányzó paletta helyett a téma első palettája. A színek
    /// paletta-ID-k, így az új palettán a megfelelő szerepszínt kapják. Téma nélküli (régi) munkalap változatlan marad.
    package mutating func repairAppearance(catalog: [VisualTheme] = Themes.catalog) {
        guard let current = appearance, !catalog.isEmpty else { return }
        if let theme = catalog.first(where: { $0.id == current.theme }) {
            if !theme.palettes.contains(where: { $0.id == current.palette }), let first = theme.palettes.first { appearance?.palette = first.id }
            return
        }
        let fallback = catalog.first { $0.id == 1 } ?? catalog[0]
        appearance = Appearance(theme: fallback.id, palette: fallback.palettes.first?.id ?? 1)
    }

    package func resolvedBackground(mode: String?) -> String {
        let appearance = self.appearance ?? Appearance()
        return Themes.catalog.first(where: { $0.id == appearance.theme })?
            .paintResolver(paletteID: appearance.palette, mode: mode)?(background, 0) ?? backgroundColor
    }

    /// `manualInks`: a kézzel megadott #rrggbb betűszín változatlan marad; hamisnál ez is olvashatóra cserélődik (az MCP
    /// ellenőrzése így találja meg a rosszul olvasható választást).
    package func painted(mode: String?, manualInks: Bool = true, catalog: [VisualTheme] = Themes.catalog) -> Worksheet {
        let appearance = self.appearance ?? Appearance()
        guard let theme = catalog.first(where: { $0.id == appearance.theme }),
              let resolve = theme.paintResolver(paletteID: appearance.palette, mode: mode, background: background) else { return self }
        var sheet = self
        sheet.background = resolve(background, 0)
        // A téma tintájának két változata: ezek közül kap a doboz szövege, ha a beállított szín nem olvasható (labelInk).
        // A két változat közvetlenül a palettából (editor.js paint(1, 1, "light" / "dark")): csak sötét módú témában
        // (pl. NCurses) is a „light” változat a második tinta, nem a mód szerinti szín.
        let ink = theme.palettes.first { $0.id == appearance.palette }?.colors.first { $0.id == 1 }
        let inks = [ink?.light ?? ink?.dark, ink?.dark ?? ink?.light].compactMap { $0 }
        // Az automatikus (meg nem adott vagy 3-as) vonalszín a vászonhoz igazodik (editor.js automaticWire).
        let wire = theme.palettes.first { $0.id == appearance.palette }?.colors.first { $0.id == 3 }
        let automaticWire = wireInk(resolve("@3", 3), background: resolve(background, 0), candidates: [wire?.light, wire?.dark].compactMap { $0 } + inks)
        for i in sheet.nodes.indices {
            let node = nodes[i]
            if node.isJunction { sheet.nodes[i].shape = theme.graphics?.junction ?? .ellipse }
            else if node.shape == .rounded { sheet.nodes[i].shape = theme.graphics?.box ?? .rounded }
            sheet.nodes[i].fill = node.isJunction && node.fill == "@3" ? automaticWire : resolve(node.fill, 2)
            // A 0. szín kitöltésként: vászonszínű felület (a munkalap háttere, rács nélkül; editor.js canvasSurface).
            if node.fill == "@0", !node.isJunction, node.resolvedBackgroundMode == .solid { sheet.nodes[i].backgroundMode = .canvas }
            // A vászonszínű doboz kerete, ha beleolvadna a vászonba, az automatikus vonalszín (editor.js boxBorder).
            if node.fill == "@0", !node.isJunction {
                let fill = sheet.nodes[i].fill, border = theme.graphics?.frame?.color == "fill" ? fill : automaticBorder(fill)
                if let contrast = contrastRatio(border, fill), contrast < 1.5 { sheet.nodes[i].surfaceBorder = automaticWire }
            }
            sheet.nodes[i].textColor = resolve(node.textColor, 1)
            if let color = node.file?.alphaBackground { sheet.nodes[i].file?.alphaBackground = resolve(color, 2) }
            // Papírfelület: a cetli színe a doboz színe fehérrel keverve (alapszínnél a paletta sárgája, 6); a papíron
            // a szöveg a téma tintája, hacsak a doboz szövegszínét külön nem állították be (editor.js paperColor, paperInk).
            // A papír mindkét módban világos: a paletta színeinek nappali változata számít.
            if let kind = paperKind(node, theme.graphics), let day = theme.paintResolver(paletteID: appearance.palette, mode: "light", background: background) {
                if kind == "sticky" { sheet.nodes[i].fill = stickyColor(node.fill == "@2" ? day("@6", 6) : day(node.fill, 2)) }
                sheet.nodes[i].paperInk = node.textColor == "@1" ? theme.graphics?.paper?.ink ?? "#25314d" : day(node.textColor, 1)
            }
            sheet.nodes[i].canvasInk = canvasInk(background: sheet.background ?? resolve(nil, 0), candidates: inks)
        }
        // Olvasható szöveg a dobozon (labelInk): a konténerbe tett doboz alatt a konténer látott színe számít (editor.js
        // surfaceUnder), ezért a színek feloldása után, külön menetben.
        let canvasColor = sheet.background ?? resolve(nil, 0)
        let indexByID = Dictionary(sheet.nodes.indices.map { (sheet.nodes[$0].id, $0) }, uniquingKeysWith: { first, _ in first })
        var surfaces: [String: String] = [:]
        func under(_ node: Idea, _ depth: Int) -> String {
            guard depth < 32, let parent = node.parent, parent != node.id, let index = indexByID[parent] else { return canvasColor }
            return surface(sheet.nodes[index], depth + 1)
        }
        func surface(_ node: Idea, _ depth: Int) -> String {
            if let known = surfaces[node.id] { return known }
            let value = visibleBoxSurface(node, background: canvasColor, under: under(node, depth), graphics: theme.graphics)
            surfaces[node.id] = value
            return value
        }
        // A doboz fölött / alatt álló szöveg (név, megjegyzés) soronként a mögötte lévő felülethez olvasható: konténerben a
        // legbelső konténer, amelybe a sor beleesik (kilógó doboznál a következő, végül a vászon; editor.js outsideInk).
        // Csak annál a doboznál készül el, amelyik konténerben van, és van a dobozon kívül álló szövege.
        var hostInks: [String: String] = [:]
        for i in sheet.nodes.indices {
            let node = sheet.nodes[i]
            guard node.parent != nil, node.type != "box" || node.structure != nil || node.instance != nil || node.boxName?.isEmpty == false
                    || !node.commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            var hosts: [Idea.InkHost] = [], current = node, depth = 0
            while depth < 32, let parent = current.parent, parent != current.id, let index = indexByID[parent] {
                let host = sheet.nodes[index]
                if abs(node.position.x - host.position.x) <= host.width / 2 {
                    let back = surface(host, 0)
                    let ink = hostInks[back] ?? canvasInk(background: back, candidates: inks) ?? node.canvasInk ?? node.textColor
                    hostInks[back] = ink
                    hosts.append(Idea.InkHost(top: host.position.y - host.height / 2 - node.position.y, bottom: host.position.y + host.height / 2 - node.position.y, ink: ink))
                }
                current = host; depth += 1
            }
            if !hosts.isEmpty { sheet.nodes[i].inkHosts = hosts }
        }
        let readable = sheet.nodes.indices.map { i in labelInk(sheet.nodes[i], stored: manualInks || nodes[i].textColor == "@1" ? nodes[i].textColor : nil, background: canvasColor, under: under(sheet.nodes[i], 0), graphics: theme.graphics, candidates: inks) }
        for i in sheet.nodes.indices { sheet.nodes[i].labelInk = readable[i] }
        for i in sheet.edges.indices {
            sheet.edges[i].color = (edges[i].color ?? "@3") == "@3" ? automaticWire : resolve(edges[i].color, 3)
            if edges[i].type == .straight { sheet.edges[i].type = theme.graphics?.line ?? .straight }
        }
        return sheet
    }
}
