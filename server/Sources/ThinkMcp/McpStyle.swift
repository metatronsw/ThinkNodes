import Foundation
import ThinkRender

// MCP: a dobozok és vonalak megjelenése, a lap olvasása és szerkesztése, újrarendezés (docs/mcp-plan.md). A külső nevek
// (`font_size`, `style`, `thickness`…) a szerződés részei; a lapmodell mezőire itt fordulnak le, így a modell változását
// a fordító itt jelzi. A hibák az AI-nak szólnak (angolul, hogy javítani tudja a hívást).

extension Outline {
    /// Szín az AI-tól: a paletta egy neve (`Outline.colors`) vagy `#rrggbb`.
    static func paint(_ raw: String, at place: String) throws -> String {
        if let id = colors[raw.lowercased()] { return "@\(id)" }
        if raw.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil { return raw.lowercased() }
        throw OutlineError("Unknown color \"\(raw)\" on \(place). Use a name (" + colors.keys.sorted().joined(separator: ", ") + ") or #rrggbb.")
    }

    /// Megjegyzés (a doboz alatt álló szöveg: fájldoboznál és előnézetet mutató linkes doboznál): legfeljebb két sor,
    /// 200 karakter, formázás nélkül. A doboz tartalma ilyenkor a fájl, illetve az előnézet – a szöveg csak kísérő.
    static let captionLimit = 200
    static func isCaption(_ node: Idea) -> Bool {
        node.file != nil || (node.link != nil && node.link?.kind != .web && node.staticPreview != true) || node.link?.kind == .web
    }
    static func checkCaption(_ text: String, at place: String) throws {
        let lines = text.split(whereSeparator: \.isNewline)
        let formatted = text.range(of: #"(^|\n)\s*(#{1,6}\s|[-*+]\s|\d+\.\s|>)|\*\*|__|`|\[[^\]]*\]\("#, options: .regularExpression) != nil
        guard text.count <= captionLimit, lines.count <= 2, !formatted else {
            throw OutlineError("\(place): this box shows a file or a preview, so its `text` is a comment under the box: plain text, at most 2 lines and \(captionLimit) characters.")
        }
    }

    /// A tárolt szín neve az AI-nak (a paletta neve, különben a tárolt érték).
    static func colorName(_ stored: String) -> String {
        if stored.hasPrefix("@"), let id = Int(stored.dropFirst()),
           let name = colors.filter({ $0.value == id && !["default", "purple", "white"].contains($0.key) }).keys.sorted().first ?? formerColors[id] { return name }
        return stored
    }
}

private func flag(_ item: [String: Any], _ key: String, at place: String) throws -> Bool? {
    guard let raw = item[key], !(raw is NSNull) else { return nil }
    guard let value = raw as? Bool else { throw OutlineError("\(place).\(key) must be true or false.") }
    return value
}

private func number(_ item: [String: Any], _ key: String, _ range: ClosedRange<Double>, at place: String) throws -> Double? {
    guard let raw = item[key], !(raw is NSNull) else { return nil }
    guard let value = (raw as? NSNumber)?.doubleValue, value.isFinite, range.contains(value) else {
        throw OutlineError("\(place).\(key) must be a number between \(Int(range.lowerBound)) and \(Int(range.upperBound)).")
    }
    return value
}

private func choice(_ item: [String: Any], _ key: String, _ allowed: [String], at place: String) throws -> String? {
    guard let raw = item[key], !(raw is NSNull) else { return nil }
    guard let value = raw as? String, allowed.contains(value) else {
        throw OutlineError("\(place).\(key) must be one of: " + allowed.joined(separator: ", ") + ".")
    }
    return value
}

/// Egy doboz megjelenése a szövegén, nevén, színén, alakján és linkjén túl; a meg nem adott mező nem változik.
struct BoxStyle: Equatable {
    var textColor: String?
    var fontSize: Double?
    var bold: Bool?
    var italic: Bool?
    var underline: Bool?
    var uppercase: Bool?
    var justified: Bool?
    var align: LabelAlignment?
    var valign: VerticalAlignment?
    /// `solid` (kitöltött) vagy `none` (keret és háttér nélkül, csak a szöveg).
    var background: String?
    var animation: BoxAnimation?
    /// Kiemelés (árnyékkal a vászon fölé emelve); konténerben lévő dobozon nincs.
    var highlight: Bool?
    /// Fájldoboz: a fájlnév látszik-e a doboz fölött (alapból képen és hangon nem, más fájlon igen).
    var showName: Bool?
    /// .md fájldoboz: a formázott nézet helyett a Markdown-forrás.
    var rawText: Bool?
    var noWrap: Bool?
    /// Kép és előnézetes doboz kerete és a vastagsága.
    var frame: Bool?
    var frameWidth: Double?
    var tags: [String]?
    /// Link egy lapra a projekten belül (`mappa/lap`); üres szöveg: a link törlése.
    var sheet: String?
    /// Linkes dobozon: true = a hivatkozott lap / oldal előnézete látszik; false (az AI-tól ez az alap) = a doboz szövege.
    var preview: Bool?
    /// Weboldal-doboz: `live` (élő oldal) vagy `passive` (az oldal görgethető képe); és az oldalnagyítás százalékban.
    var webMode: String?
    var webZoom: Double?
    var webSharing: String?
    var x: Double?
    var y: Double?
    var width: Double?
    var height: Double?

    static let webModes = ["live", "passive"]
    static let webSharings = ["auto", "on", "off"]
    static let animations = ["none", "pulse", "blink", "rock", "hop"]
    static let backgrounds = ["solid", "none"]

    init() {}

    init(_ item: [String: Any], at place: String) throws {
        if let raw = item["text_color"] as? String { textColor = raw.lowercased() == "auto" ? "@1" : try Outline.paint(raw, at: place) }
        fontSize = try number(item, "font_size", 8...200, at: place)?.rounded()
        bold = try flag(item, "bold", at: place)
        italic = try flag(item, "italic", at: place)
        underline = try flag(item, "underline", at: place)
        uppercase = try flag(item, "uppercase", at: place)
        justified = try flag(item, "justified", at: place)
        align = try choice(item, "align", ["left", "center", "right"], at: place).flatMap(LabelAlignment.init(rawValue:))
        valign = try choice(item, "valign", ["top", "middle", "bottom"], at: place).flatMap(VerticalAlignment.init(rawValue:))
        background = try choice(item, "background", Self.backgrounds, at: place)
        animation = try choice(item, "animation", Self.animations, at: place).flatMap(BoxAnimation.init(rawValue:))
        highlight = try flag(item, "highlight", at: place)
        showName = try flag(item, "show_name", at: place)
        rawText = try flag(item, "raw_markdown", at: place)
        noWrap = try flag(item, "no_wrap", at: place)
        frame = try flag(item, "frame", at: place)
        frameWidth = try number(item, "frame_width", 1...32, at: place)
        if let raw = item["tags"], !(raw is NSNull) {
            guard let list = raw as? [String], list.count <= 32 else { throw OutlineError("\(place).tags must be an array of at most 32 words.") }
            tags = list
        }
        if let raw = item["sheet"], !(raw is NSNull) {
            guard let value = raw as? String else { throw OutlineError("\(place).sheet must be a sheet path starting with the project, like \"project/folder/sheet\".") }
            sheet = value
        }
        preview = try flag(item, "preview", at: place)
        webMode = try choice(item, "web_mode", Self.webModes, at: place)
        webZoom = try number(item, "web_zoom", 25...200, at: place)
        webSharing = try choice(item, "web_sharing", Self.webSharings, at: place)
        x = try number(item, "x", -100_000...100_000, at: place)
        y = try number(item, "y", -100_000...100_000, at: place)
        width = try number(item, "width", 24...4096, at: place)
        height = try number(item, "height", 24...16_000, at: place)
    }

    var changesText: Bool {
        textColor != nil || fontSize != nil || bold != nil || italic != nil || underline != nil || uppercase != nil || justified != nil
            || align != nil || valign != nil
    }

    /// - `project`: a lap projektje; a laplink (`sheet`) a projekttel kezdődik, és csak ugyanebbe a projektbe mutathat.
    func apply(to node: inout Idea, project: String, at place: String) throws {
        if changesText || background != nil || animation != nil {
            guard node.isBox else { throw OutlineError("\(place): text style, background and animation apply to plain boxes only (this is a \(node.type)).") }
        }
        if let textColor { node.textColor = textColor }
        if let fontSize { node.fontSize = fontSize }
        if let bold { node.bold = bold ? true : nil }
        if let italic { node.italic = italic ? true : nil }
        if let underline { node.underline = underline ? true : nil }
        if let uppercase { node.uppercase = uppercase && node.type != "text" ? true : nil }
        if let justified { node.justified = justified ? true : nil }
        if let align { node.alignment = align }
        if let valign { node.verticalAlignment = valign }
        if let background { node.backgroundMode = background == "none" ? .free : nil }
        if let animation { node.animation = animation == BoxAnimation.none ? nil : animation }
        if let highlight {
            guard !highlight || (node.parent == nil && !node.isJunction) else { throw OutlineError("\(place): `highlight` is not available for boxes inside a container.") }
            node.elevated = highlight ? true : nil
        }
        if let showName {
            guard node.file != nil else { throw OutlineError("\(place): `show_name` applies to file boxes only.") }
            node.showName = showName == node.defaultShowName ? nil : showName
        }
        if let rawText {
            let name = (node.file?.filename ?? node.file?.asset ?? "").lowercased()
            guard name.hasSuffix(".md") || name.hasSuffix(".markdown") else { throw OutlineError("\(place): `raw_markdown` applies to .md file boxes only.") }
            node.rawText = rawText ? true : nil
        }
        if let noWrap {
            guard node.file != nil, node.type == "text" || node.type == "code" else { throw OutlineError("\(place): `no_wrap` applies to text and code file boxes only.") }
            node.noWrap = noWrap ? true : nil
        }
        if let tags {
            let clean = Idea.normalizedTags(tags)
            let wanted = Set(tags.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 })
            guard (clean?.count ?? 0) == wanted.count else {
                throw OutlineError("\(place): a tag is one word starting with a letter (letters, digits, - and _), e.g. \"draft\".")
            }
            node.tags = clean
        }
        if let sheet {
            if sheet.trimmingCharacters(in: .whitespaces).isEmpty {
                if node.link?.kind == .sheet { node.link = nil; node.staticPreview = nil }
            } else {
                let given = sheet.split(separator: "/").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard given.first?.precomposedStringWithCanonicalMapping == project else {
                    throw OutlineError("\(place).sheet must be a sheet path of the same project, starting with it: \"\(project)/folder/sheet\".")
                }
                let parts = Array(given.dropFirst())
                let link = NodeLink(kind: .sheet, target: "/" + ([project] + parts).map(WorksheetPath.encodeSegment).joined(separator: "/"))
                guard !project.isEmpty, !parts.isEmpty, !parts.contains(".."), link.isValid else { throw OutlineError("\(place).sheet must be a sheet path of the project, like \"\(project)/folder/sheet\".") }
                node.link = link
                node.staticPreview = true
            }
        }
        if let preview, let link = node.link, link.kind != .web { node.staticPreview = preview ? nil : true }
        if Outline.isCaption(node), !node.text.isEmpty, preview != nil || sheet != nil { try Outline.checkCaption(node.text, at: place) }
        // A link után: az ugyanebben a hívásban linkelt doboz is előnézetes lesz (a típusa csak mentéskor vált).
        if frame != nil || frameWidth != nil {
            guard node.isImage || node.type == "preview" || node.link != nil else { throw OutlineError("\(place): `frame` and `frame_width` apply to images and boxes with a preview only.") }
            let shown = frame ?? true
            node.frame = node.isImage ? (shown ? true : nil) : (shown ? nil : false)
            if let frameWidth { node.frameWidth = frameWidth == node.defaultFrameWidth ? nil : frameWidth }
        }
        if webMode != nil || webZoom != nil || webSharing != nil {
            guard node.link?.kind == .web else { throw OutlineError("\(place): `web_mode`, `web_zoom` and `web_sharing` apply to web page boxes only (made with place_web).") }
            if let webMode { node.webView = webMode == "passive" ? "plain" : "live" }
            if let webSharing { node.webShared = webSharing == "auto" ? nil : webSharing == "on" }
            if let webZoom { node.webScale = webZoom == 100 ? nil : webZoom / 100 }
        }
        if let x { node.position.x = x.rounded() }
        if let y { node.position.y = y.rounded() }
        if let width { node.width = width.rounded() }
        if let height { node.height = height.rounded() }
        // A weboldal-doboz hosszabb lehet (16 000), de a területe legfeljebb 4096²; minden más doboz legfeljebb 4096.
        if node.link?.kind == .web {
            guard node.width * node.height <= Idea.webArea else { throw OutlineError("\(place): a web page box may be up to 16000 long, but its area at most 4096 × 4096.") }
        } else if width != nil || height != nil {
            guard node.width <= 4096, node.height <= 4096 else { throw OutlineError("\(place): width and height are at most 4096.") }
        }
    }

    /// A doboz megjelenése az AI-nak (`read_sheet` részletes módja): csak az alapértelmezettől eltérő mezők, a hely és
    /// a méret mindig.
    static func describe(_ node: Idea, project: String) -> [String: Any] {
        var item: [String: Any] = ["x": node.position.x, "y": node.position.y, "width": node.width, "height": node.height]
        if node.bundle == true { item["bundle_lines"] = true }
        if node.isJunction {
            item = ["x": node.position.x, "y": node.position.y, "size": node.width, "color": Outline.colorName(node.fill)]
            if let angle = node.angle, angle != 0, node.labelAuto != true { item["label_angle"] = angle }
            if node.labelAuto == true { item["label_auto"] = true }
            return item
        }
        item["color"] = Outline.colorName(node.fill)
        if node.link != nil, node.link?.kind != .web, node.staticPreview != true { item["preview"] = true }
        if let link = node.link, link.kind == .web {
            item["web"] = project.isEmpty ? link.target : project + "/" + link.target
            item["web_mode"] = node.webView == "plain" ? "passive" : "live"
            if let shared = node.webShared { item["web_sharing"] = shared ? "on" : "off" }
            if let scale = node.webScale { item["web_zoom"] = (scale * 100).rounded() }
            if let page = node.webPage { item["web_page"] = page }
        }
        if let source = node.file?.source { item["file_from"] = project.isEmpty ? source : ([project] + source.split(separator: "/").map(String.init)).joined(separator: "/") }
        if let chart = node.chart { item["chart"] = chart.kind }
        if node.isBox {
            if node.shape != .rounded { item["shape"] = node.shape.rawValue }
            if node.textColor != "@1" { item["text_color"] = Outline.colorName(node.textColor) }
            if node.fontSize != 16 { item["font_size"] = node.fontSize }
            if node.bold == true { item["bold"] = true }
            if node.italic == true { item["italic"] = true }
            if node.underline == true { item["underline"] = true }
            if node.uppercase == true { item["uppercase"] = true }
            if node.justified == true { item["justified"] = true }
            if node.alignment != .center { item["align"] = node.alignment.rawValue }
            if let valign = node.verticalAlignment, valign != .middle { item["valign"] = valign.rawValue }
            if node.resolvedBackgroundMode == .free { item["background"] = "none" }
            if let animation = node.animation, animation != BoxAnimation.none { item["animation"] = animation.rawValue }
        }
        if node.elevated == true { item["highlight"] = true }
        if node.file != nil, node.showsName != node.defaultShowName { item["show_name"] = node.showsName }
        if node.rawText == true { item["raw_markdown"] = true }
        if node.noWrap == true { item["no_wrap"] = true }
        if node.isImage || node.type == "preview" {
            if node.hasFrame != !node.isImage { item["frame"] = node.hasFrame }
            if node.hasFrame, let width = node.frameWidth { item["frame_width"] = width }
        }
        if let tags = node.tags { item["tags"] = tags }
        if let link = node.link, link.kind == .sheet {
            item["sheet"] = WorksheetLink.resolve(link.target, from: [project]).joined(separator: "/")
        }
        return item
    }
}

/// Egy vonal megjelenése; a meg nem adott mező nem változik.
struct LineStyle: Equatable {
    var type: ConnectionType?
    var appearance: ConnectionAppearance?
    var size: Int?
    var color: String?
    /// `end` (alap), `none`, `both`, `start`.
    var arrow: String?
    var label: String?
    /// A felirat helye: `above` (alap, a vonal fölött), `inline` (a vonalban, a vonal irányában), `flat` (vízszintesen a
    /// vonal közepén).
    var labelPosition: String?
    var animated: Bool?
    /// A vonalvég a weboldal-doboz egy elemén (CSS-választó; üres: leválasztás) és / vagy a dobozon belüli helyen
    /// (`[x, y]`, 0–1; üres tömb: leválasztás).
    var fromElement: String?
    var toElement: String?
    var fromAt: [Double]?
    var toAt: [Double]?
    /// A Circuit vonal derékszögű váza kézzel (`[[x, y], …]`; a vonal kézi lesz, az automatika kihagyja); üres tömb:
    /// vissza automatikusra. `route`: `auto` / `manual` (a mostani út megtartása).
    var via: [[Double]]?
    var route: String?

    /// Az AI által adott elemnév választóvá: a puszta név az elem `id`-je (`#név`); a `#`, `[`, `.` kezdetű vagy
    /// összetett szöveg már választó.
    static func selector(_ raw: String, at place: String) throws -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        let simple = value.range(of: #"^[A-Za-z_][A-Za-z0-9_-]*$"#, options: .regularExpression) != nil
        let result = simple ? "#" + value : value
        guard ConnectionTarget.validAnchor(result), simple || value.hasPrefix("#") || value.hasPrefix("[") || value.hasPrefix(".") || value.contains(" ") || value.contains(":") else {
            throw OutlineError("\(place): give the element's id (like \"buy-button\"), or a CSS selector such as #buy-button or [data-anchor=\"price\"] (max 256 characters).")
        }
        return result
    }
    private static func spot(_ item: [String: Any], _ key: String, at place: String) throws -> [Double]? {
        guard let raw = item[key], !(raw is NSNull) else { return nil }
        guard let list = raw as? [NSNumber], list.isEmpty || list.count == 2 else { throw OutlineError("\(place).\(key) must be [x, y] with numbers from 0 to 1 ([] removes it).") }
        let value = list.map(\.doubleValue)
        guard value.isEmpty || ConnectionTarget.validAt(value) else { throw OutlineError("\(place).\(key) must be [x, y] with numbers from 0 to 1 ([] removes it).") }
        return value
    }

    /// A vonalfajták külső neve → a lapmodellé.
    static let lines: [(name: String, type: ConnectionType)] = [
        ("straight", .straight), ("curve", .sCurve), ("arc", .arc), ("zigzag", .zigzag), ("lightning", .lightning), ("rope", .rope), ("wavy", .wavy), ("circuit", .circuit)
    ]
    static let routes = ["auto", "manual"]
    static let styles = ConnectionAppearance.allCases.map(\.rawValue)
    static let arrows = ["end", "none", "both", "start"]
    static let labelPositions = ["above", "inline", "flat"]

    init() {}

    init(_ item: [String: Any], at place: String) throws {
        type = try choice(item, "line", Self.lines.map(\.name), at: place).flatMap { name in Self.lines.first { $0.name == name }?.type }
        // A megszűnt `thick` stílus (2026-12-10): vastag sima vonal (thickness 3, ha nincs megadva).
        let legacyThick = item["style"] as? String == "thick"
        appearance = legacyThick ? .plain : try choice(item, "style", Self.styles, at: place).flatMap(ConnectionAppearance.init(rawValue:))
        size = try number(item, "thickness", 1...3, at: place).map { Int($0.rounded()) } ?? (legacyThick ? 3 : nil)
        labelPosition = try choice(item, "label_position", Self.labelPositions, at: place)
        if let raw = item["color"] as? String { color = try Outline.paint(raw, at: place) }
        arrow = try choice(item, "arrow", Self.arrows, at: place)
        if let raw = item["label"], !(raw is NSNull) {
            guard let value = Outline.string(raw) else { throw OutlineError("\(place).label must be a string.") }
            label = value
        }
        animated = try flag(item, "animated", at: place)
        for (key, path) in [("from_element", \LineStyle.fromElement), ("to_element", \LineStyle.toElement)] {
            guard let raw = item[key], !(raw is NSNull) else { continue }
            guard let value = raw as? String else { throw OutlineError("\(place).\(key) must be a string.") }
            self[keyPath: path] = try Self.selector(value, at: place + "." + key) ?? ""
        }
        fromAt = try Self.spot(item, "from_at", at: place)
        toAt = try Self.spot(item, "to_at", at: place)
        if let raw = item["via"], !(raw is NSNull) {
            guard let list = raw as? [[NSNumber]], list.count <= Connection.viaLimit else { throw OutlineError("\(place).via must be an array of [x, y] points (max \(Connection.viaLimit); [] returns the line to automatic routing).") }
            let points = list.map { $0.map(\.doubleValue) }
            guard Connection.validVia(points) else { throw OutlineError("\(place).via must be an array of [x, y] points with sheet coordinates.") }
            via = points
        }
        route = try choice(item, "route", Self.routes, at: place)
    }

    var isEmpty: Bool { self == LineStyle() }

    func apply(to edge: inout Connection, at place: String) throws {
        if let type { edge.type = type }
        if let appearance { edge.appearance = appearance }
        if let size { edge.size = size == 1 ? nil : size }
        if let color { edge.color = color }
        if let arrow {
            guard Self.arrows.contains(arrow) else { throw OutlineError("\(place).arrow must be one of: " + Self.arrows.joined(separator: ", ") + ".") }
            edge.startArrow = arrow == "both" || arrow == "start" ? true : nil
            edge.endArrow = arrow == "none" || arrow == "start" ? false : nil
        }
        if let label {
            // Sima szöveg, a `\n` sortörés (más vezérlőkarakter szóköz), legfeljebb 250 karakter (a lap szabálya: 300 UTF-16 egység).
            var text = String(String.UnicodeScalarView(label.replacingOccurrences(of: "\r\n", with: "\n").unicodeScalars.map {
                $0 != "\n" && CharacterSet.controlCharacters.contains($0) ? " " : $0 }))
            text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(250))
            while text.utf16.count > Connection.labelLimit { text = String(text.dropLast()) }
            edge.label = text.isEmpty ? nil : text
        }
        if let labelPosition {
            edge.labelInLine = labelPosition == "inline" ? true : nil
            edge.labelFlat = labelPosition == "flat" ? true : nil
        }
        if let animated { edge.animated = animated ? true : nil }
        if let fromElement { edge.sourceAnchor = fromElement.isEmpty ? nil : fromElement }
        if let toElement { edge.target.anchor = toElement.isEmpty ? nil : toElement }
        if let fromAt { edge.sourceAt = fromAt.isEmpty ? nil : fromAt }
        if let toAt { edge.target.at = toAt.isEmpty ? nil : toAt }
        // Töréspont és kézi jel csak Circuit vonalon; más típusra váltva törlődnek.
        guard edge.type.isRouted else {
            guard via?.isEmpty ?? true, route == nil else { throw OutlineError("\(place): `via` and `route` need `line: circuit`.") }
            edge.via = nil; edge.viaAt = nil; edge.route = nil; edge.hops = nil; edge.cuts = nil
            return
        }
        if let via {
            // Kézzel adott út: az automatika kihagyja. Üres lista: vissza automatikusra (a mentéskor újraszámolódik).
            edge.via = via.isEmpty ? nil : via; edge.viaAt = nil; edge.route = via.isEmpty ? nil : "manual"; edge.cuts = nil
        }
        if route == "manual" { edge.route = "manual" }
        if route == "auto", via?.isEmpty ?? true, edge.route == "manual" { edge.route = nil; edge.via = nil; edge.viaAt = nil }
    }

    static func describe(_ edge: Connection) -> [String: Any] {
        var item: [String: Any] = [:]
        if edge.type != .straight { item["line"] = lines.first { $0.type == edge.type }?.name ?? edge.type.rawValue }
        if edge.appearance != .plain { item["style"] = edge.appearance.rawValue }
        if let size = edge.size, size > 1 { item["thickness"] = size }
        if let color = edge.color { item["color"] = Outline.colorName(color) }
        let arrow = edge.hasStartArrow ? (edge.hasEndArrow ? "both" : "start") : (edge.hasEndArrow ? "end" : "none")
        if arrow != "end" { item["arrow"] = arrow }
        if edge.animated == true { item["animated"] = true }
        if edge.labelFlat == true { item["label_position"] = "flat" } else if edge.labelInLine == true { item["label_position"] = "inline" }
        if let anchor = edge.sourceAnchor { item["from_element"] = anchor }
        if let anchor = edge.target.anchor { item["to_element"] = anchor }
        if let at = edge.sourceAt { item["from_at"] = at }
        if let at = edge.target.at { item["to_at"] = at }
        // A töréspontok csak kézi vonalon látszanak (az automatikusat a szerver számolja, nem kell vele foglalkozni).
        if edge.isManualRoute { item["route"] = "manual"; if let via = edge.via { item["via"] = via } }
        // Saját közös törzs (bundle_lines `line_bundle`): "on" – a forrás dobozánál kötegel, "off" – soha.
        if edge.type.isRouted, let bundle = edge.bundle { item["bundle"] = bundle ? "on" : "off" }
        return item
    }
}

/// Témák és paletták az AI-nak: név szerint választhatók (a sorszám is jó). A lista a témafájlokból jön
/// (`Public/themes`, `Themes.catalog`), így az új téma magától megjelenik; a rövid jellemzés itt van (új témához ide
/// kell egy sor, különben csak a neve és a palettái látszanak).
enum McpThemes {
    /// A téma neve → egy mondat arról, milyen és mire illik.
    static let notes: [String: String] = [
        "ThinkDefault": "the default: clean, friendly rounded boxes on a light canvas; fits anything (palette Pasztell: pale and vivid colours; Mély tónusok: vivid and deep colours)",
        "Blueprint": "technical drawing on tracing paper; fits architecture, engineering, system diagrams",
        "Liquid Glass": "translucent glass boxes over soft colour gradients; fits presentations and showcase sheets",
        "WhiteBoard": "hand-drawn marker sketch on a whiteboard; fits brainstorming and the playful layout",
        "NCurses": "retro text-terminal look with monospace type; fits developer topics and a deliberate retro mood"
    ]

    private static func fold(_ text: String) -> String {
        text.lowercased().folding(options: .diacriticInsensitive, locale: nil).filter { $0.isLetter || $0.isNumber }
    }

    /// A témák listája az utasításba: név, jellemzés, paletták.
    static func summary(_ catalog: [VisualTheme] = Themes.catalog) -> String {
        func names(_ list: [String]) -> String { list.map { "\"" + $0 + "\"" }.joined(separator: ", ") }
        let lines: [String] = catalog.sorted { $0.id < $1.id }.map { theme in
            var line = "\"" + theme.name + "\""
            if let note = notes[theme.name] { line += " – " + note }
            line += "; palettes: " + names(theme.palettes.map(\.name))
            if let canvases = theme.canvases { line += "; canvas colours: " + names(canvases.map(\.name)) }
            return line
        }
        return lines.joined(separator: ". ") + "."
    }

    private static func canvases(_ appearance: Appearance?, _ catalog: [VisualTheme]) -> [VisualTheme.Color] {
        let current = appearance ?? Appearance()
        guard let theme = catalog.first(where: { $0.id == current.theme }),
              let palette = theme.palettes.first(where: { $0.id == current.palette }) ?? theme.palettes.first else { return [] }
        return theme.canvases(for: palette)
    }

    /// A munkalap háttere: a téma egyik vászonszíne (név vagy sorszám) vagy #rrggbb → a tárolt szín.
    static func canvas(_ raw: String, appearance: Appearance?, _ catalog: [VisualTheme] = Themes.catalog) throws -> String {
        if raw.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil { return raw.lowercased() }
        let list = canvases(appearance, catalog)
        guard let found = list.first(where: { fold($0.name) == fold(raw) || String($0.id) == raw }) else {
            throw OutlineError("Unknown canvas colour \"\(raw)\" in sheet.background. The theme's canvas colours: " + list.map { "\"\($0.name)\"" }.joined(separator: ", ") + "; or #rrggbb, or \"default\".")
        }
        return "@\(found.id)"
    }

    static func hasCanvas(_ stored: String, appearance: Appearance?, _ catalog: [VisualTheme] = Themes.catalog) -> Bool {
        canvases(appearance, catalog).contains { "@\($0.id)" == stored }
    }

    static func canvasName(_ stored: String, appearance: Appearance?, _ catalog: [VisualTheme] = Themes.catalog) -> String {
        canvases(appearance, catalog).first { "@\($0.id)" == stored }?.name ?? Outline.colorName(stored)
    }

    static func names(_ appearance: Appearance?, _ catalog: [VisualTheme] = Themes.catalog) -> (theme: String, palette: String)? {
        let current = appearance ?? Appearance()
        guard let theme = catalog.first(where: { $0.id == current.theme }) else { return nil }
        return (theme.name, theme.palettes.first { $0.id == current.palette }?.name ?? theme.palettes.first?.name ?? "")
    }

    /// A kért téma és paletta (név vagy sorszám) a lap megjelenéseként. Csak paletta: a mostani témán belül; csak téma:
    /// a téma első palettája (ha a mostani sorszám ott nincs).
    static func resolve(theme: String?, palette: String?, current: Appearance?, _ catalog: [VisualTheme] = Themes.catalog) throws -> Appearance {
        var result = current ?? Appearance()
        var chosen = catalog.first { $0.id == result.theme }
        if let theme {
            guard let found = catalog.first(where: { fold($0.name) == fold(theme) || String($0.id) == theme }) else {
                throw OutlineError("Unknown theme \"\(theme)\". Themes: " + catalog.sorted { $0.id < $1.id }.map { "\"\($0.name)\"" }.joined(separator: ", ") + ".")
            }
            chosen = found
            result.theme = found.id
            if palette == nil, !found.palettes.contains(where: { $0.id == result.palette }) { result.palette = found.palettes.first?.id ?? 1 }
        }
        if let palette {
            guard let chosen, let found = chosen.palettes.first(where: { fold($0.name) == fold(palette) || String($0.id) == palette }) else {
                throw OutlineError("Unknown palette \"\(palette)\" in theme \"\(chosen?.name ?? "")\". Palettes: " + (chosen?.palettes.map { "\"\($0.name)\"" }.joined(separator: ", ") ?? "") + ".")
            }
            result.palette = found.id
        }
        return result
    }
}

/// A lap vázlata az AI-nak (`read_sheet`): a dobozok a valódi azonosítójukkal (hozzáadáskor, szerkesztéskor ezekkel
/// hivatkozhatók). `detail`: a hely, a méret és a teljes megjelenés is.
func outlineSummary(_ sheet: Worksheet, textLimit: Int = 2_000, detail: Bool = false, project: String = "") -> [String: Any] {
    let sheet = sheet.rankedInstances()
    // Struktúra-konténerek (a .json / .swift fájlból a szerkesztő által generált dobozok): a konténer forrása és nézete,
    // a leszármazottak `generated` jele (a tartalmuk a fájlból jön; a fájlt kell módosítani).
    let containers = sheet.nodes.filter { $0.structure != nil }
    var generated = Set<String>()
    if !containers.isEmpty {
        var frontier = Set(containers.map(\.id))
        while !frontier.isEmpty {
            let next = Set(sheet.nodes.filter { node in node.parent.map(frontier.contains) == true && !generated.contains(node.id) }.map(\.id))
            generated.formUnion(next)
            frontier = next
        }
    }
    let nodes: [[String: Any]] = sheet.nodes.map { node in
        var item: [String: Any] = ["id": node.id, "type": node.type]
        if let structure = node.structure {
            var info: [String: Any] = ["view": structure.kind == "schema" ? "schema" : "data", "generated": structure.digest != nil]
            let source = sheet.edges.lazy.compactMap { edge -> Idea? in
                let other = edge.source == node.id ? edge.target.node : edge.target.node == node.id ? edge.source : nil
                return other.flatMap { id in sheet.nodes.first { $0.id == id && $0.file != nil } }
            }.first
            if let source { info["file_box"] = source.id; if let name = source.file?.filename ?? source.file?.asset { info["file"] = name } }
            item["structure"] = info
        }
        if generated.contains(node.id) {
            item["generated"] = true
            if let list = node.list { item["holds"] = list ? "array" : "object" }
            if let note = node.nameNote { item["note"] = note }
            if let hint = node.hint { item["hint"] = hint.count > 300 ? String(hint.prefix(300)) + "…" : hint }
        }
        // Vonalcsomópont: nem doboz; a szövege a címkéje, a rá futó vonalak száma mutatja, mire való (2: töréspont, több: elosztó).
        if node.isJunction {
            if !node.text.isEmpty { item["label"] = node.text }
            item["lines"] = sheet.edges.filter { $0.source == node.id || $0.target.node == node.id }.count
            if let parent = node.parent { item["inside"] = parent }
            if detail { item.merge(BoxStyle.describe(node, project: project)) { first, _ in first } }
            return item
        }
        // Fájl- és előnézetes doboznál a szöveg a doboz alatti megjegyzés.
        if Outline.isCaption(node) { item["text_is"] = "comment" }
        if !node.text.isEmpty { item["text"] = node.text.count > textLimit ? String(node.text.prefix(textLimit)) + "…" : node.text }
        if let name = node.boxName { item["name"] = name }
        // Sima doboz megjegyzése a doboz alatt (külön mező; fájl- és előnézetes doboznál a `text` az).
        if node.type == "box", let comment = node.comment, !comment.isEmpty { item["comment"] = comment }
        // Példány: a csoport azonosítója és a sorszáma (a név után [összes/sorszám] alakban látszik); a közös mezők a csoportban egyeznek.
        if let group = node.instance { item["instance"] = group; if let number = node.instanceNo { item["instance_no"] = number } }
        if let parent = node.parent { item["inside"] = parent }
        // A fájl neve mindig kiterjesztéssel (a képdoboz a nevet kiterjesztés nélkül tárolja); a place_file is így várja.
        if let file = node.file, var name = file.filename ?? Optional(file.asset) {
            if (name as NSString).pathExtension.isEmpty, let ext = file.fileExtension, !ext.isEmpty { name += "." + ext }
            item["file"] = name
        }
        // A weboldal linkje teljes útvonallal (a projekttel kezdve), mint a `web` mező.
        if let link = node.link, link.kind != .sheet || !detail {
            item["link"] = link.kind == .web && !project.isEmpty ? project + "/" + link.target : link.target
        }
        if detail { item.merge(BoxStyle.describe(node, project: project)) { first, _ in first } }
        return item
    }
    let links: [[String: Any]] = sheet.edges.compactMap { edge in
        guard let from = edge.source, let to = edge.target.node else { return nil }
        var item: [String: Any] = ["id": edge.id, "from": from, "to": to]
        if let label = edge.label, !label.isEmpty { item["label"] = label }
        // A vég helye részletek nélkül is látszik: ebből különböztethetők meg az azonos dobozpár vonalai.
        if !detail {
            if let anchor = edge.sourceAnchor { item["from_element"] = anchor }
            if let anchor = edge.target.anchor { item["to_element"] = anchor }
            if let at = edge.sourceAt { item["from_at"] = at }
            if let at = edge.target.at { item["to_at"] = at }
            if edge.type.isRouted, let bundle = edge.bundle { item["bundle"] = bundle ? "on" : "off" }
        }
        if detail { item.merge(LineStyle.describe(edge)) { first, _ in first } }
        return item
    }
    var result: [String: Any] = ["title": sheet.title, "revision": sheet.revision, "nodes": nodes, "links": links, "grid": sheet.gridSpacing ?? 32]
    if let text = sheet.text, !text.isEmpty { result["description"] = text.count > textLimit ? String(text.prefix(textLimit)) + "…" : text }
    if detail {
        if let background = sheet.background { result["background"] = McpThemes.canvasName(background, appearance: sheet.appearance) }
        if let names = McpThemes.names(sheet.appearance) { result["theme"] = names.theme; result["palette"] = names.palette }
    }
    return result
}

/// A lap tartalma egy darabban, olvasható szövegként (`read_sheet` `format: "text"`): cím, leírás, a dobozok vázlata
/// (a konténer tartalma behúzva, a doboz teljes szövegével) és a vonalak „A → B: címke” sorokként. Arra való, hogy az AI
/// megértse és összefoglalja a lapot; szerkesztéshez (azonosítók, stílus, hely) a JSON-nézet kell.
func sheetText(_ sheet: Worksheet, limit: Int = 60_000) -> (text: String, truncated: Bool) {
    let sheet = sheet.rankedInstances()
    let byID = Dictionary(sheet.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    func oneLine(_ text: String, _ max: Int = 60) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        let plain = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        return plain.count > max ? String(plain.prefix(max)) + "…" : plain
    }
    /// A doboz rövid megnevezése a vonalak sorában.
    func title(_ node: Idea) -> String {
        if node.isJunction { return node.text.isEmpty ? "(junction)" : "(junction: \(oneLine(node.text)))" }
        let head = oneLine(node.text)
        if !head.isEmpty { return "\"" + head + "\"" }
        if let name = node.boxName, !name.isEmpty { return "\"" + name + "\"" }
        if let file = node.file?.filename ?? node.file?.asset { return "file " + file }
        return node.type
    }
    var out = "# " + sheet.title + "\n"
    if let text = sheet.text, !text.isEmpty { out += "\n" + text + "\n" }
    var children: [String: [Idea]] = [:], top: [Idea] = []
    for node in sheet.nodes where !node.isJunction {
        if let parent = node.parent, byID[parent] != nil, parent != node.id { children[parent, default: []].append(node) } else { top.append(node) }
    }
    // Olvasási sorrend: fentről lefelé, azon belül balról jobbra.
    let reading = { (a: Idea, b: Idea) in abs(a.position.y - b.position.y) > 24 ? a.position.y < b.position.y : a.position.x < b.position.x }
    var seen = Set<String>()
    func write(_ node: Idea, _ depth: Int) {
        guard seen.insert(node.id).inserted, depth < 32 else { return }
        let pad = String(repeating: "  ", count: depth)
        var notes: [String] = []
        if node.type != "box" { notes.append(node.type) }
        if let name = node.boxName, !name.isEmpty { notes.append("name: " + (node.instanceMark.map { "\(name) \($0)" } ?? name)) }
        if let file = node.file?.filename ?? node.file?.asset { notes.append("file: " + file) }
        if let link = node.link { notes.append("link: " + link.target) }
        if children[node.id] != nil { notes.append("container") }
        let lines = node.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        let first = lines.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        out += pad + "- [" + node.id + "] " + first + (notes.isEmpty ? "" : (first.isEmpty ? "" : " ") + "(" + notes.joined(separator: "; ") + ")") + "\n"
        var started = false
        for line in lines {
            if !started { if line == first { started = true }; continue }
            out += pad + "  " + line + "\n"
        }
        if node.type == "box", let comment = node.comment, !comment.isEmpty { out += pad + "  (comment: " + comment.replacingOccurrences(of: "\n", with: " / ") + ")\n" }
        for child in (children[node.id] ?? []).sorted(by: reading) { write(child, depth + 1) }
    }
    out += "\n## Boxes\n"
    for node in top.sorted(by: reading) { write(node, 0) }
    let edges = sheet.edges.filter { $0.source != nil && $0.target.node != nil }
    if !edges.isEmpty {
        out += "\n## Lines\n"
        for edge in edges {
            guard let from = edge.source.flatMap({ byID[$0] }), let to = edge.target.node.flatMap({ byID[$0] }) else { continue }
            let both = edge.startArrow == true && edge.endArrow != false, none = edge.startArrow != true && edge.endArrow == false
            let arrow = both ? "↔" : none ? "—" : edge.startArrow == true ? "←" : "→"
            out += "- [\(from.id)] \(title(from)) \(arrow) [\(to.id)] \(title(to))" + ((edge.label?.isEmpty == false) ? ": " + edge.label!.replacingOccurrences(of: "\n", with: " ") : "")
                + (edge.appearance == .dashed ? " (dashed)" : "") + "\n"
        }
    }
    guard out.count > limit else { return (out, false) }
    return (String(out.prefix(limit)) + "\n… (truncated)\n", true)
}

/// Az azonos tartalmú sima dobozok csoportjai (`read_sheet` `duplicates`): ugyanaz a szöveg és ugyanaz a felirat. Ebből
/// látja az AI, mit érdemes példánnyá tenni (`edit_sheet` `update` `instance_of`), a teljes lap letöltése nélkül.
/// `match`: csak azok a csoportok, amelyek szövege vagy felirata tartalmazza (kis- és nagybetű nem számít).
func duplicateGroups(_ sheet: Worksheet, match: String? = nil, limit: Int = 200) -> [String: Any] {
    let containers = Set(sheet.nodes.compactMap(\.parent))
    var groups: [String: [Idea]] = [:], order: [String] = []
    for node in sheet.nodes where node.type == "box" && !containers.contains(node.id) {
        let text = node.text.trimmingCharacters(in: .whitespacesAndNewlines), name = node.boxName ?? ""
        guard !text.isEmpty || !name.isEmpty else { continue }
        if let match, !match.isEmpty, !(text + "\n" + name).lowercased().contains(match.lowercased()) { continue }
        let key = name + "\u{1}" + text
        if groups[key] == nil { order.append(key) }
        groups[key, default: []].append(node)
    }
    let found = order.compactMap { groups[$0] }.filter { $0.count > 1 }.sorted { $0.count > $1.count }
    let list = found.prefix(limit).map { members -> [String: Any] in
        let first = members[0]
        var item: [String: Any] = ["text": first.text.count > 200 ? String(first.text.prefix(200)) + "…" : first.text, "count": members.count,
                                   "boxes": members.map { node -> [String: Any] in
                                       var box: [String: Any] = ["id": node.id]
                                       if let parent = node.parent { box["inside"] = parent }
                                       if let group = node.instance { box["instance"] = group }
                                       return box
                                   }]
        if let name = first.boxName { item["name"] = name }
        // Egyezik-e a megjelenés (a példányok közös mezői): ha igen, példánnyá tételkor semmi látható nem változik.
        item["same_look"] = members.allSatisfy { $0.sharedPart(id: "g") == first.sharedPart(id: "g") }
        let instanced = Set(members.compactMap(\.instance))
        item["already_instances"] = instanced.count == 1 && members.allSatisfy { $0.instance != nil }
        return item
    }
    var result: [String: Any] = ["title": sheet.title, "revision": sheet.revision, "duplicates": list, "groups": found.count,
                                 "boxes_in_groups": found.reduce(0) { $0 + $1.count }]
    if found.count > list.count { result["note"] = "Only the \(limit) largest groups are listed; narrow with `match`." }
    else if !list.isEmpty {
        result["next"] = "To make a group share one content: pick one box as the source and send edit_sheet update [{id: <other box>, instance_of: <source id>}] for the others (dry_run first). The boxes keep their place, container and lines; where `same_look` is false they take the source's size and look."
    }
    return result
}

/// Meglévő lap módosítása (`edit_sheet`): dobozok és vonalak a valódi azonosítójukkal (a `read_sheet`-ből).
struct SheetEdit: Equatable {
    struct Update: Equatable {
        var id: String
        var text: String?
        var name: String?
        /// Sima doboz megjegyzése a doboz alatt; üres szöveg: törlés.
        var comment: String?
        /// Példány leválasztása: önálló doboz lesz.
        var detach: Bool?
        var color: String?
        var shape: String?
        /// http(s) link; üres szöveg: a link törlése.
        var url: String?
        var style = BoxStyle()
        /// Csak csomóponton: a címke (a `text` párja), a címke forgatása fokban, az átmérő.
        var label: String?
        var labelAngle: Double?
        var size: Double?
        /// Csak csomóponton: automatikus címkehely (true) vagy kézi szög (false).
        var labelAuto: Bool?
        /// Meglévő doboz példánnyá tétele: egy másik meglévő doboz azonosítója (a doboz a helyén, a konténerében, a
        /// vonalaival marad; a közös mezőket – szöveg, név, méret, megjelenés – a forrástól veszi át).
        var instanceOf: String?
    }
    /// Új vonalcsomópont (`add_junctions`): kis pont a vásznon, amelyben vonalak találkoznak. `id`: helyi név, amellyel
    /// ugyanennek a hívásnak az `add_links` vonalai hivatkoznak rá. `onLine`: meglévő vonal, amelyet a csomópont kettévág.
    struct Junction: Equatable {
        var id: String
        var x: Double?
        var y: Double?
        var label: String?
        var labelAngle: Double?
        var color: String?
        var size: Double?
        var onLine: LinkRef?
        var labelAuto: Bool?
    }
    static let junctionLabelLimit = 120
    /// A csomópont választható átmérői (a szerkesztő helyi menüjével egyezően) és az új csomópont mérete.
    static let junctionSizes: [Double] = [10, 20, 30]
    static let junctionSize = 10.0
    static func checkJunction(label: String?, angle: Double?, size: Double?, at place: String) throws {
        if let label { guard label.count <= junctionLabelLimit, !label.contains(where: \.isNewline) else { throw OutlineError("\(place): a junction label is one line of at most \(junctionLabelLimit) characters.") } }
        if let angle { guard angle.isFinite, (-360...360).contains(angle) else { throw OutlineError("\(place).label_angle must be between -360 and 360 degrees.") } }
        if let size { guard Self.junctionSizes.contains(size) else { throw OutlineError("\(place).size (the dot's diameter) must be 10, 20 or 30.") } }
    }
    /// Meglévő vonal kijelölése: az azonosítójával (`id`, a `read_sheet`-ből), vagy a két végével (ha a dobozpár között
    /// egyetlen vonal van).
    struct LinkRef: Equatable {
        var id: String?
        var from: String?
        var to: String?

        /// A vonal helye a lapon. Több találatnál hiba, a jelöltek felsorolásával: az AI nem írhat át vagy törölhet
        /// találomra.
        func index(in sheet: Worksheet, at field: String) throws -> Int {
            if let id {
                guard let index = sheet.edges.firstIndex(where: { $0.id == id }) else { throw OutlineError("\(field): no line with id \"\(id)\" (read_sheet lists the line ids).") }
                return index
            }
            let found = sheet.edges.indices.filter { sheet.edges[$0].source == from && sheet.edges[$0].target.node == to }
            guard let first = found.first else { throw OutlineError("\(field): no line from \"\(from ?? "")\" to \"\(to ?? "")\".") }
            guard found.count == 1 else {
                let list = found.map { index -> String in
                    let edge = sheet.edges[index]
                    var parts = ["id \"\(edge.id)\""]
                    if let label = edge.label, !label.isEmpty { parts.append("label \"\(label)\"") }
                    if let anchor = edge.target.anchor { parts.append("to_element \(anchor)") }
                    if let anchor = edge.sourceAnchor { parts.append("from_element \(anchor)") }
                    if let at = edge.target.at { parts.append("to_at \(at)") }
                    if let at = edge.sourceAt { parts.append("from_at \(at)") }
                    return "{" + parts.joined(separator: ", ") + "}"
                }.joined(separator: ", ")
                throw OutlineError("\(field): there are \(found.count) lines from \"\(from ?? "")\" to \"\(to ?? "")\"; give the `id` of the one you mean: \(list). Nothing was changed.")
            }
            return first
        }
    }
    struct LinkUpdate: Equatable {
        var ref: LinkRef
        var style: LineStyle
    }
    /// Két vonal akkor „ugyanaz”, ha az iránya és mindkét végének helye (weboldal-elem, pont a dobozon belül) egyezik:
    /// ilyenből egy lehet (a szerkesztő szabálya, editor.js „Ezen az útvonalon már van kábel.”).
    static func route(_ edge: Connection) -> String? {
        guard let from = edge.source, let to = edge.target.node else { return nil }
        func place(_ anchor: String?, _ at: [Double]?) -> String { (anchor ?? "") + "|" + (at.map { $0.map { String($0) }.joined(separator: ",") } ?? "") }
        return from + ">" + to + ">" + place(edge.sourceAnchor, edge.sourceAt) + ">" + place(edge.target.anchor, edge.target.at)
    }
    /// A lap saját beállításai.
    struct Settings: Equatable {
        var description: String?
        /// Háttérszín; üres szöveg vagy `default`: a téma háttere.
        var background: String?
        /// A téma, illetve a paletta neve vagy sorszáma (`McpThemes`).
        var theme: String?
        var palette: String?
    }
    var updates: [Update] = []
    var deleteBoxes: [String] = []
    var deleteLinks: [LinkRef] = []
    var addLinks: [OutlineLink] = []
    var updateLinks: [LinkUpdate] = []
    var addJunctions: [Junction] = []
    var settings: Settings?

    init(updates: [Update] = [], deleteBoxes: [String] = [], deleteLinks: [LinkRef] = [], addLinks: [OutlineLink] = [],
         updateLinks: [LinkUpdate] = [], settings: Settings? = nil) {
        self.updates = updates; self.deleteBoxes = deleteBoxes; self.deleteLinks = deleteLinks
        self.addLinks = addLinks; self.updateLinks = updateLinks; self.settings = settings
    }

    init(arguments: [String: Any]) throws {
        func ends(_ raw: Any, _ field: String) throws -> [(item: [String: Any], from: String, to: String)] {
            guard let list = raw as? [[String: Any]], list.count <= 2 * Outline.nodeLimit else { throw OutlineError("`\(field)` must be an array of {from, to}.") }
            return try list.enumerated().map { index, item in
                guard let from = Outline.string(item["from"]), let to = Outline.string(item["to"]) else { throw OutlineError("\(field)[\(index)] needs string `from` and `to`.") }
                return (item, from, to)
            }
        }
        /// Meglévő vonalak: `id`, vagy `from` és `to`.
        func refs(_ raw: Any, _ field: String) throws -> [(item: [String: Any], ref: LinkRef)] {
            guard let list = raw as? [[String: Any]], list.count <= 2 * Outline.nodeLimit else { throw OutlineError("`\(field)` must be an array of {id} or {from, to}.") }
            return try list.enumerated().map { index, item in
                if let id = item["id"] as? String, !id.isEmpty { return (item, LinkRef(id: id)) }
                guard let from = Outline.string(item["from"]), let to = Outline.string(item["to"]) else {
                    throw OutlineError("\(field)[\(index)] needs the line's `id` (from read_sheet), or string `from` and `to`.")
                }
                return (item, LinkRef(from: from, to: to))
            }
        }
        if let raw = arguments["update"] {
            guard let list = raw as? [Any], list.count <= Outline.nodeLimit else { throw OutlineError("`update` must be an array (max \(Outline.nodeLimit) items).") }
            updates = try list.enumerated().map { index, raw in
                guard let item = raw as? [String: Any], let id = item["id"] as? String else { throw OutlineError("update[\(index)] needs a string `id` (the real box id from read_sheet).") }
                let text = item["text"] as? String
                guard (text?.count ?? 0) <= Outline.textLimit else { throw OutlineError("update[\(index)].text is longer than \(Outline.textLimit) characters.") }
                return Update(id: id, text: text, name: item["name"] as? String, comment: item["comment"] as? String, detach: item["detach"] as? Bool, color: item["color"] as? String, shape: item["shape"] as? String,
                              url: item["url"] as? String, style: try BoxStyle(item, at: "update[\(index)]"),
                              label: item["label"] as? String, labelAngle: (item["label_angle"] as? NSNumber)?.doubleValue, size: (item["size"] as? NSNumber)?.doubleValue,
                              labelAuto: item["label_auto"] as? Bool, instanceOf: item["instance_of"] as? String)
            }
        }
        if let raw = arguments["delete_boxes"] {
            guard let list = raw as? [String] else { throw OutlineError("`delete_boxes` must be an array of box ids.") }
            deleteBoxes = list
        }
        if let raw = arguments["delete_links"] { deleteLinks = try refs(raw, "delete_links").map(\.ref) }
        if let raw = arguments["add_links"] {
            addLinks = try ends(raw, "add_links").enumerated().map { index, end in
                OutlineLink(from: end.from, to: end.to, dashed: end.item["dashed"] as? Bool, style: try LineStyle(end.item, at: "add_links[\(index)]"))
            }
        }
        if let raw = arguments["add_junctions"] {
            guard let list = raw as? [[String: Any]], list.count <= 200 else { throw OutlineError("`add_junctions` must be an array of objects (max 200).") }
            addJunctions = try list.enumerated().map { index, item in
                let place = "add_junctions[\(index)]"
                guard let id = Outline.string(item["id"]), !id.isEmpty else { throw OutlineError("\(place) needs an `id`: a name of your choice that the lines in `add_links` use as `from` / `to`.") }
                func number(_ key: String) throws -> Double? {
                    guard let raw = item[key], !(raw is NSNull) else { return nil }
                    guard let value = (raw as? NSNumber)?.doubleValue, value.isFinite, abs(value) <= 100_000 else { throw OutlineError("\(place).\(key) must be a number.") }
                    return value
                }
                var line: LinkRef?
                if let raw = item["on_line"] {
                    if let id = raw as? String, !id.isEmpty { line = LinkRef(id: id) }
                    else if let ends = raw as? [String: Any], let from = Outline.string(ends["from"]), let to = Outline.string(ends["to"]) { line = LinkRef(from: from, to: to) }
                    else { throw OutlineError("\(place).on_line must be the id of a line (from read_sheet), or {from, to}.") }
                }
                let junction = Junction(id: id, x: try number("x"), y: try number("y"), label: item["label"] as? String, labelAngle: try number("label_angle"),
                                        color: item["color"] as? String, size: try number("size"), onLine: line, labelAuto: item["label_auto"] as? Bool)
                guard (junction.x == nil) == (junction.y == nil) else { throw OutlineError("\(place): give both `x` and `y`, or neither.") }
                try Self.checkJunction(label: junction.label, angle: junction.labelAngle, size: junction.size, at: place)
                return junction
            }
            guard Set(addJunctions.map(\.id)).count == addJunctions.count else { throw OutlineError("`add_junctions`: two junctions have the same `id`.") }
        }
        if let raw = arguments["update_links"] {
            updateLinks = try refs(raw, "update_links").enumerated().map { index, end in
                LinkUpdate(ref: end.ref, style: try LineStyle(end.item, at: "update_links[\(index)]"))
            }
        }
        if let raw = arguments["sheet"] {
            guard let item = raw as? [String: Any] else { throw OutlineError("`sheet` must be an object.") }
            let description = item["description"] as? String
            guard (description?.utf8.count ?? 0) <= 20_000 else { throw OutlineError("sheet.description is too long (max 20000 bytes).") }
            let value = Settings(description: description, background: item["background"] as? String,
                                 theme: Outline.string(item["theme"]), palette: Outline.string(item["palette"]))
            guard value != Settings() else { throw OutlineError("`sheet` needs at least one of: description, background, theme, palette.") }
            settings = value
        }
        guard !updates.isEmpty || !deleteBoxes.isEmpty || !deleteLinks.isEmpty || !addLinks.isEmpty || !updateLinks.isEmpty || !addJunctions.isEmpty || settings != nil else {
            throw OutlineError("Give at least one of `update`, `delete_boxes`, `delete_links`, `add_junctions`, `add_links`, `update_links`, `sheet`.")
        }
    }

    /// Az új doboz (`node`) a lap egy meglévő dobozának (`source`) példánya lesz: a forrás – ha még nem példány – csoportot
    /// kap (ő az 1.), az új doboz átveszi a közös mezőket, a helye és a megjegyzése a sajátja marad.
    static func makeInstance(_ node: inout Idea, of source: String, in sheet: inout Worksheet, others: [Idea]) throws {
        guard let index = sheet.nodes.firstIndex(where: { $0.id == source }) else { throw OutlineError("instance_of: no box with id \"\(source)\" on the sheet (use the real ids from read_sheet).") }
        let original = sheet.nodes[index]
        guard original.type == "box", original.structure == nil, original.list == nil, !sheet.nodes.contains(where: { $0.parent == source }) else {
            throw OutlineError("instance_of: \"\(source)\" cannot have instances (only plain boxes without a link and without boxes inside).")
        }
        guard !others.contains(where: { $0.parent == node.id }) else { throw OutlineError("instance_of: an instance cannot contain other boxes.") }
        if original.instance == nil { sheet.nodes[index].instance = Outline.randomID(); sheet.nodes[index].instanceNo = 1 }
        let group = sheet.nodes[index].instance!
        let numbers = (sheet.nodes + others).filter { $0.instance == group }.compactMap(\.instanceNo)
        node.instance = group
        node.instanceNo = (numbers.max() ?? 0) + 1
        node.comment = nil; node.tags = nil
        node = node.adopting(sheet.nodes[index].sharedPart(id: group))
    }

    /// A módosítás a lapon; visszaadja, hány doboz (és vonal, lapbeállítás) változott, hány doboz és hány vonal törlődött.
    /// A törölt konténerrel a tartalma is törlődik, a törölt dobozzal a vonalai is; a vonal nélkül maradt csomópont is eltűnik.
    func apply(to sheet: inout Worksheet, project: String = "") throws -> (updated: Int, boxes: Int, lines: Int, junctions: [String: String]) {
        let position = Dictionary(sheet.nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        var updated = 0
        for update in updates {
            guard let index = position[update.id] else { throw OutlineError("update: no box with id \"\(update.id)\" on the sheet (use the ids from read_sheet).") }
            var node = sheet.nodes[index]
            let place = "update \"\(update.id)\""
            if node.isJunction {
                // Csomópont: címke (és forgatása), hely, szín, átmérő, címkék (tags); más mezője nincs.
                var rest = update.style; rest.x = nil; rest.y = nil; rest.tags = nil
                guard rest == BoxStyle(), update.name == nil, update.comment == nil, update.shape == nil, update.url == nil, update.detach == nil else {
                    throw OutlineError("\(place) is a line junction, not a box: it accepts only label, label_angle, label_auto, size, color, tags, x, y. Nothing was changed.")
                }
                if let tags = update.style.tags {
                    let clean = Idea.normalizedTags(tags)
                    let wanted = Set(tags.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 })
                    guard (clean?.count ?? 0) == wanted.count else {
                        throw OutlineError("\(place): a tag is one word starting with a letter (letters, digits, - and _), e.g. \"draft\".")
                    }
                    node.tags = clean
                }
                let label = update.label ?? update.text
                try Self.checkJunction(label: label, angle: update.labelAngle, size: update.size, at: place)
                if let label { node.text = label }
                if let angle = update.labelAngle { node.angle = angle == 0 ? nil : angle }
                if let auto = update.labelAuto { node.labelAuto = auto ? true : nil }
                if let x = update.style.x { node.position.x = x }
                if let y = update.style.y { node.position.y = y }
                if let color = update.color { node.fill = try Outline.paint(color, at: place) }
                if let size = update.size { node.width = size; node.height = size }
                if node != sheet.nodes[index] { sheet.nodes[index] = node; updated += 1 }
                continue
            }
            guard update.label == nil, update.labelAngle == nil, update.size == nil, update.labelAuto == nil else { throw OutlineError("\(place): `label`, `label_angle`, `label_auto` and `size` belong to line junctions; this is a box (use `text`, `width`, `height`).") }
            let container = sheet.nodes.contains { $0.parent == node.id }
            if let size = update.style.fontSize, node.isBox { node.fontSize = size }
            if let text = update.text {
                node.text = text
                // Sima doboz a hosszabb szöveghez nő (a közepe marad); konténer és fájldoboz mérete nem változik.
                if node.type == "box", !container {
                    let needed = Outline.textSize(text, shape: node.shape.rawValue, font: node.fontSize)
                    node.width = max(node.width, needed.w); node.height = max(node.height, needed.h)
                }
            } else if update.style.fontSize != nil, node.type == "box", !container {
                // Nagyobb betűnél a doboz a szövegéhez nő.
                let needed = Outline.textSize(node.text, shape: node.shape.rawValue, font: node.fontSize)
                node.width = max(node.width, needed.w); node.height = max(node.height, needed.h)
            }
            if let name = update.name {
                guard node.isBox else { throw OutlineError("update: only plain boxes have a `name` (\"\(update.id)\").") }
                let line = name.split(whereSeparator: \.isNewline).joined(separator: " ")
                node.boxName = line.isEmpty ? nil : String(line.prefix(Idea.nameLimit))
            }
            if update.detach == true { node.instance = nil; node.instanceNo = nil }
            if let source = update.instanceOf {
                guard source != node.id else { throw OutlineError("\(place): `instance_of` must be another box.") }
                guard node.type == "box", !container, node.link == nil, node.structure == nil, node.list == nil else {
                    throw OutlineError("\(place): only a plain box without a link and without boxes inside can become an instance.")
                }
                let target = sheet.nodes.first { $0.id == source }
                if let group = node.instance, group != target?.instance {
                    throw OutlineError("\(place) is already an instance of another box; detach it first (`detach: true`), then set `instance_of`.")
                }
                if node.instance == nil {
                    // A saját mezők (hely, konténer, megjegyzés, címkék, zárolás) maradnak; a vonalak a doboz azonosítójához kötöttek.
                    let own = (comment: node.comment, tags: node.tags)
                    try Self.makeInstance(&node, of: source, in: &sheet, others: [])
                    node.comment = own.comment; node.tags = own.tags
                }
            }
            if update.url?.isEmpty == false, node.instance != nil { throw OutlineError("\(place): an instance box cannot have a link; detach it first (`detach: true`).") }
            if let comment = update.comment {
                guard node.type == "box" else { throw OutlineError("\(place): `comment` is for plain boxes; on file and preview boxes (`text_is: comment`) the comment is the `text`.") }
                guard comment.count <= Outline.captionLimit, comment.split(whereSeparator: \.isNewline).count <= 2 else {
                    throw OutlineError("\(place): `comment` is plain text under the box, at most 2 lines and \(Outline.captionLimit) characters.")
                }
                node.comment = comment.isEmpty ? nil : comment
            }
            if let color = update.color { node.fill = try Outline.paint(color, at: place) }
            if let shape = update.shape {
                guard node.isBox, Outline.shapes.contains(shape), let value = Shape(rawValue: shape) else {
                    throw OutlineError("\(place): `shape` must be one of " + Outline.shapes.joined(separator: ", ") + " (plain boxes only).")
                }
                node.shape = value
            }
            if let url = update.url {
                if url.isEmpty { if node.link?.kind == .url { node.link = nil; node.staticPreview = nil } } else {
                    let link = NodeLink(kind: .url, target: url)
                    guard link.isValid else { throw OutlineError("\(place): `url` must be an http(s) address.") }
                    node.link = link
                    node.staticPreview = true
                }
            }
            try update.style.apply(to: &node, project: project, at: place)
            if update.text != nil, Outline.isCaption(node), !node.text.isEmpty { try Outline.checkCaption(node.text, at: place) }
            // Sima doboz a szövegéhez nő, ha a rajzoló levágná (szöveg, betűméret, nagybetű, alakzat, betűtípus); megadott
            // méretnél nem.
            if node != sheet.nodes[index], node.type == "box", !container, update.style.width == nil, update.style.height == nil {
                Outline.grow(&node, theme: sheet.appearance?.theme)
            }
            if node != sheet.nodes[index] { sheet.nodes[index] = node; updated += 1 }
        }
        var doomed = Set<String>()
        for id in deleteBoxes {
            guard position[id] != nil else { throw OutlineError("delete_boxes: no box with id \"\(id)\" on the sheet.") }
            doomed.insert(id)
        }
        // A konténer tartalma is megy (minden szinten).
        var grew = !doomed.isEmpty
        while grew {
            grew = false
            for node in sheet.nodes where !doomed.contains(node.id) { if let parent = node.parent, doomed.contains(parent) { doomed.insert(node.id); grew = true } }
        }
        let before = (nodes: sheet.nodes.count, edges: sheet.edges.count)
        // Előbb mind kijelölve (a törlés közben a sorszámok változnának), aztán egyszerre törölve.
        let condemned = Set(try deleteLinks.enumerated().map { n, link in sheet.edges[try link.index(in: sheet, at: "delete_links[\(n)]")].id })
        sheet.edges.removeAll { condemned.contains($0.id) }
        // A törölt dobozok vonalai; utána a két vonalnál kevesebbel maradt csomópontok (és azok vonalai), amíg van ilyen.
        while true {
            sheet.nodes.removeAll { doomed.contains($0.id) }
            sheet.edges.removeAll { ($0.source.map(doomed.contains) ?? false) || ($0.target.node.map(doomed.contains) ?? false) }
            var degree: [String: Int] = [:]
            for edge in sheet.edges {
                if let source = edge.source { degree[source, default: 0] += 1 }
                if let target = edge.target.node, target != edge.source { degree[target, default: 0] += 1 }
            }
            let orphans = sheet.nodes.filter { $0.isJunction && degree[$0.id, default: 0] < 2 }.map(\.id)
            guard !orphans.isEmpty else { break }
            doomed.formUnion(orphans)
        }
        let deleted = (boxes: before.nodes - sheet.nodes.count, lines: before.edges - sheet.edges.count)

        for (n, change) in updateLinks.enumerated() {
            let index = try change.ref.index(in: sheet, at: "update_links[\(n)]")
            var edge = sheet.edges[index]
            try change.style.apply(to: &edge, at: "update_links[\(n)]")
            guard edge != sheet.edges[index] else { continue }
            // A vég áthelyezése nem ütközhet egy másik, ugyanoda futó vonallal.
            if let route = Self.route(edge), route != Self.route(sheet.edges[index]),
               let twin = sheet.edges.first(where: { $0.id != edge.id && Self.route($0) == route }) {
                throw OutlineError("update_links[\(n)]: line \"\(twin.id)\" already runs between the same two spots.")
            }
            sheet.edges[index] = edge; updated += 1
        }
        // Új csomópontok: előbb a pontok (a meglévő vonalat kettévágók is), aztán a rájuk futó új vonalak.
        var local: [String: String] = [:]
        var unplaced: [String] = []
        if !addJunctions.isEmpty {
            var taken = Set(sheet.nodes.map(\.id))
            var lines = Set(sheet.edges.map(\.id))
            let diameter = Self.junctionSize
            for (n, junction) in addJunctions.enumerated() {
                let place = "add_junctions[\(n)]"
                guard !taken.contains(junction.id) else { throw OutlineError("\(place): the id \"\(junction.id)\" is already a box on the sheet; choose another name.") }
                var id = "j" + Outline.randomID().prefix(15)
                while !taken.insert(id).inserted { id = "j" + Outline.randomID().prefix(15) }
                local[junction.id] = id
                var color = try junction.color.map { try Outline.paint($0, at: place) }
                var position = junction.x.flatMap { x in junction.y.map { Point(x: x, y: $0) } }
                if let line = junction.onLine {
                    // A vonal kettéválik (mint a szerkesztőben): az eleje nyíl nélkül a csomópontba fut és megtartja a
                    // címkét, a vége onnan indul az eredeti célba.
                    let index = try line.index(in: sheet, at: place + ".on_line")
                    let edge = sheet.edges[index]
                    var head = edge, tail = edge
                    head.target = ConnectionTarget(node: id); head.endArrow = false
                    var other = "e" + Outline.randomID().prefix(15)
                    while !lines.insert(other).inserted { other = "e" + Outline.randomID().prefix(15) }
                    tail.id = other; tail.source = id; tail.sourcePoint = nil; tail.sourceAnchor = nil; tail.sourceAt = nil
                    tail.startArrow = nil; tail.label = nil
                    // Circuit vonal hely megadása nélkül: a csomópont az út közepére kerül, a két fél az eddigi úton fut
                    // tovább (töréspontok és hidak szétosztva; a `viaAt` jelzi, hogy az útjuk a helyén van). Különben a két
                    // fél útját a szerkesztő vezeti újra.
                    for half in [\Connection.via, \Connection.hops] { head[keyPath: half] = nil; tail[keyPath: half] = nil }
                    head.viaAt = nil; tail.viaAt = nil; head.route = nil; tail.route = nil; head.cuts = nil; tail.cuts = nil
                    if edge.type.isRouted, position == nil, let via = edge.via, !via.isEmpty {
                        let byID = Dictionary(sheet.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                        let s = edge.source.flatMap { byID[$0] }, t = edge.target.node.flatMap { byID[$0] }
                        if let a = s?.position ?? edge.sourcePoint, let b = t?.position ?? edge.target.point {
                            let route = orthoRoute(OrthoBox(s, point: a), OrthoBox(t, point: b), via: edge.viaPoints, ends: edge.viaAt)
                            let split = splitOrthoPath(route, at: nil, hops: edge.hops ?? [])
                            position = split.at
                            // A töréspont nélküli fél egyenes; a `viaAt` jelzi, hogy az útja már a helyén van.
                            head.via = split.head.isEmpty ? nil : split.head.map { [$0.x, $0.y] }; head.viaAt = [a.x, a.y, split.at.x, split.at.y]
                            tail.via = split.tail.isEmpty ? nil : split.tail.map { [$0.x, $0.y] }; tail.viaAt = [split.at.x, split.at.y, b.x, b.y]
                            if !split.headHops.isEmpty { head.hops = split.headHops }
                            if !split.tailHops.isEmpty { tail.hops = split.tailHops }
                        }
                    }
                    sheet.edges.replaceSubrange(index...index, with: [head, tail])
                    if color == nil { color = edge.color }
                    if position == nil {
                        let ends = [edge.source, edge.target.node].compactMap { id in id.flatMap { id in sheet.nodes.first { $0.id == id }?.position } }
                        guard ends.count == 2 else { throw OutlineError("\(place): give `x` and `y` (this line has a free end, so the middle cannot be worked out).") }
                        position = Point(x: ((ends[0].x + ends[1].x) / 2).rounded(), y: ((ends[0].y + ends[1].y) / 2).rounded())
                    }
                }
                if position == nil { unplaced.append(id) }
                let size = junction.size ?? diameter
                var node = Idea(id: id, type: "junction", text: junction.label ?? "", position: position ?? Point(x: 0, y: 0), width: size, height: size)
                node.shape = .ellipse
                node.fill = color ?? "@3"
                if let angle = junction.labelAngle, angle != 0 { node.angle = angle }
                if junction.labelAuto == true { node.labelAuto = true }
                sheet.nodes.append(node)
                updated += 1
            }
        }
        if !addLinks.isEmpty {
            let addLinks = addLinks.map { link -> OutlineLink in
                var link = link
                // Csomópontba futó vonal végén alapból nincs nyíl (a nyíl a csomópontból kilépő vonal végén van).
                if link.arrow == nil, link.style.arrow == nil, sheet.nodes.first(where: { $0.id == (local[link.to] ?? link.to) })?.isJunction == true { link.arrow = "none" }
                link.from = local[link.from] ?? link.from; link.to = local[link.to] ?? link.to
                return link
            }
            let boxes = Set(sheet.nodes.map(\.id))
            var taken = Set(sheet.edges.map(\.id))
            var routes = Dictionary(sheet.edges.compactMap { edge in Self.route(edge).map { ($0, edge.id) } }, uniquingKeysWith: { first, _ in first })
            for (n, link) in addLinks.enumerated() {
                let field = "add_links[\(n)]"
                guard boxes.contains(link.from), boxes.contains(link.to) else { throw OutlineError("\(field): `from` and `to` must be ids of boxes on the sheet (from read_sheet).") }
                guard link.from != link.to else { throw OutlineError("\(field) connects \"\(link.from)\" to itself.") }
                let edge = try Outline.edge(from: link.from, to: link.to, link: link, curved: false, taken: &taken, at: field)
                // Azonos irányú második vonal csak más végponttal (másik weboldal-elem, másik pont a dobozon) jöhet létre.
                if let route = Self.route(edge) {
                    if let twin = routes[route] {
                        throw OutlineError("\(field): there is already a line from \"\(link.from)\" to \"\(link.to)\" with the same ends (id \"\(twin)\"). Change it with update_links, or give this one another to_element / from_element or to_at / from_at.")
                    }
                    routes[route] = edge.id
                }
                sheet.edges.append(edge)
                updated += 1
            }
        }
        // Hely nélkül megadott csomópont: félúton a bejövő és a kimenő vonalai túlsó végei között (elosztó: a forrás és a
        // célok közepe között); csak egyik oldalon álló szomszédoknál azok közepén.
        var pending = unplaced
        while !pending.isEmpty {
            let waiting = Set(pending)
            var placed = false
            for id in pending {
                func centre(_ ids: [String]) -> Point? {
                    let points = ids.filter { !waiting.contains($0) }.compactMap { id in sheet.nodes.first { $0.id == id }?.position }
                    guard !points.isEmpty else { return nil }
                    return Point(x: points.map(\.x).reduce(0, +) / Double(points.count), y: points.map(\.y).reduce(0, +) / Double(points.count))
                }
                let sides = [centre(sheet.edges.filter { $0.target.node == id }.compactMap(\.source)), centre(sheet.edges.filter { $0.source == id }.compactMap(\.target.node))].compactMap { $0 }
                guard !sides.isEmpty, let index = sheet.nodes.firstIndex(where: { $0.id == id }) else { continue }
                sheet.nodes[index].position = Point(x: (sides.map(\.x).reduce(0, +) / Double(sides.count)).rounded(), y: (sides.map(\.y).reduce(0, +) / Double(sides.count)).rounded())
                pending.removeAll { $0 == id }; placed = true
            }
            guard placed else { throw OutlineError("add_junctions: give `x` and `y` for the junctions (their place cannot be worked out from the lines).") }
        }
        if !local.isEmpty {
            var degree: [String: Int] = [:]
            for edge in sheet.edges {
                if let source = edge.source { degree[source, default: 0] += 1 }
                if let target = edge.target.node, target != edge.source { degree[target, default: 0] += 1 }
            }
            for (name, id) in local.sorted(by: { $0.key < $1.key }) where degree[id, default: 0] < 2 {
                throw OutlineError("add_junctions: junction \"\(name)\" has \(degree[id, default: 0]) line(s); a junction needs at least two. Connect it in `add_links` of the same call (use \"\(name)\" as `from` / `to`), or split a line with `on_line`. Nothing was saved.")
            }
        }
        if let settings {
            let old = (sheet.text, sheet.background, sheet.appearance)
            if let description = settings.description { sheet.text = description.isEmpty ? nil : description }
            if settings.theme != nil || settings.palette != nil {
                sheet.appearance = try McpThemes.resolve(theme: settings.theme, palette: settings.palette, current: sheet.appearance)
                // Ha az új témában nincs ilyen vászonszín, az alap vászonszín jön (editor.js themeSettings).
                if let stored = sheet.background, stored.hasPrefix("@"), !McpThemes.hasCanvas(stored, appearance: sheet.appearance) { sheet.background = nil }
            }
            // A vászonszínek a (most beállított) témáé.
            if let background = settings.background {
                sheet.background = background.isEmpty || background.lowercased() == "default" ? nil : try McpThemes.canvas(background, appearance: sheet.appearance)
            }
            if old.0 != sheet.text || old.1 != sheet.background || old.2 != sheet.appearance { updated += 1 }
        }
        return (updated, deleted.boxes, deleted.lines, local)
    }
}

extension Worksheet {
    /// A lap dobozainak újrarendezése (`arrange_sheet`): a méretek maradnak (a konténer a tartalmához igazodik), a fát a
    /// vonalak adják (egy doboz szülője az első rá mutató vonal forrása, ha ugyanabban a konténerben van). A rajz közepe
    /// a helyén marad. Visszaadja az elmozdított dobozok számát.
    mutating func arrange(_ layout: OutlineLayout) throws -> Int { try arrange(layout, only: nil) }

    /// A vonal szabad (dobozhoz nem kötött) vége a másik végén lévő dobozzal együtt mozdul.
    ///
    /// `only`: csak ezek a dobozok (és ami bennük van) rendeződnek, a többi a helyén marad és nem számít akadálynak; a
    /// rendezett csoport befoglaló téglalapjának bal felső sarka a helyén marad. `inside`: egy konténer tartalma
    /// rendeződik; a konténer bal felső sarka marad, a mérete a tartalmához igazodik.
    mutating func arrange(_ layout: OutlineLayout, only: Set<String>? = nil, inside: String? = nil) throws -> Int {
        guard !nodes.isEmpty else { return 0 }
        let all = Dictionary(nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        // A rendezés köre: a megnevezett dobozok a tartalmukkal, illetve a konténer tartalma (a konténer maga nem).
        var scope: Set<Int>?
        if only != nil || inside != nil {
            var chosen = Set<Int>()
            for i in nodes.indices {
                var current: Int? = i, depth = 0, first = true
                while let step = current, depth < 64 {
                    if only?.contains(nodes[step].id) == true || (!first && nodes[step].id == inside) { chosen.insert(i); break }
                    current = nodes[step].parent.flatMap { all[$0] }; depth += 1; first = false
                }
            }
            scope = chosen
        }
        let host = inside.flatMap { all[$0] }
        if let host, nodes[host].structure != nil { return 0 }
        // Helyben maradó dobozok (a megszűnt zárolt konténer öröksége, 2026-12-14): jelenleg nincs ilyen, a halmaz üres.
        var pinned = Set<Int>()
        // Struktúra-konténer (fájlból generált dobozok): a belsejét a szerkesztő rendezi; a konténer egy darabként
        // mozog, a tartalma vele együtt.
        var rigid: [Int: Int] = [:]
        for i in nodes.indices where !pinned.contains(i) {
            var current = nodes[i].parent.flatMap { all[$0] }, depth = 0
            while let step = current, depth < 64 {
                if nodes[step].structure != nil { rigid[i] = step }
                current = nodes[step].parent.flatMap { all[$0] }; depth += 1
            }
        }
        var grew = !pinned.isEmpty
        while grew {
            grew = false
            for i in nodes.indices where !pinned.contains(i) { if let parent = nodes[i].parent.flatMap({ all[$0] }), pinned.contains(parent) { pinned.insert(i); grew = true } }
        }
        // A struktúra-konténer közvetlen rendezésekor (kör: a tartalma) a konténer maga nincs a körben: nem mozdul.
        let free = nodes.indices.filter { !pinned.contains($0) && rigid[$0] == nil && scope?.contains($0) != false }
        guard !free.isEmpty else { return 0 }
        // A szabad dobozok sorszáma a rendezendő vázlatban.
        let index = Dictionary(free.enumerated().map { (nodes[$1].id, $0) }, uniquingKeysWith: { first, _ in first })
        var parent = [Int?](repeating: nil, count: free.count)
        for edge in edges {
            guard let from = edge.source.flatMap({ index[$0] }), let to = edge.target.node.flatMap({ index[$0] }), from != to,
                  parent[to] == nil, nodes[free[from]].parent == nodes[free[to]].parent else { continue }
            // Kör nem lehet: ha a forrás ősei között ott a cél, ez a vonal nem fa-él.
            var current: Int? = from, loop = false
            while let step = current { if step == to { loop = true; break }; current = parent[step] }
            if !loop { parent[to] = from }
        }
        let outline = Outline(nodes: free.enumerated().map { n, i in
            OutlineNode(id: nodes[i].id, text: nodes[i].isJunction ? "" : nodes[i].text, parent: parent[n].map { nodes[free[$0]].id },
                        inside: nodes[i].parent.flatMap { index[$0] == nil ? nil : $0 })
        }, links: layout != .layered ? [] : edges.compactMap { edge in
            // Rétegzett elrendezésnél a fán kívüli vonalak is számítanak.
            guard let from = edge.source, let to = edge.target.node, index[from] != nil, index[to] != nil else { return nil }
            return OutlineLink(from: from, to: to)
        }, layout: layout)
        let old = nodes
        // A doboz neve (fölötte) és megjegyzése (alatta) is helyet kap: rendezés után nem lóg másik dobozra.
        let placed = try outline.placement(known: []) { n in (old[free[n]].width, old[free[n]].height) } outside: { n, size in
            var probe = old[free[n]]
            probe.width = size.w; probe.height = size.h
            return Outline.outside(probe)
        }
        let was = free.map { old[$0] }
        let left = was.map { $0.position.x - $0.width / 2 }.min()!, right = was.map { $0.position.x + $0.width / 2 }.max()!
        let top = was.map { $0.position.y - $0.height / 2 }.min()!, bottom = was.map { $0.position.y + $0.height / 2 }.max()!
        var origin = (x: ((left + right - placed.outer.w) / 2).rounded(), y: ((top + bottom - placed.outer.h) / 2).rounded())
        // Részleges rendezésnél a csoport bal felső sarka marad a helyén (a lap többi része nem mozdul).
        if scope != nil { origin = (left.rounded(), top.rounded()) }
        // A helyben maradt (zárolt) dobozok kikerülése: ha a rendezett csoport rájuk esne, a csoport a kisebb eltolással
        // (jobbra vagy lefelé) melléjük kerül.
        let gap = 48.0
        for _ in 0..<32 {
            guard let hit = pinned.first(where: { i in
                guard scope?.contains(i) != false else { return false }
                let node = old[i]
                return origin.x < node.position.x + node.width / 2 + gap && origin.x + placed.outer.w > node.position.x - node.width / 2 - gap
                    && origin.y < node.position.y + node.height / 2 + gap && origin.y + placed.outer.h > node.position.y - node.height / 2 - gap
            }) else { break }
            let across = old[hit].position.x + old[hit].width / 2 + gap - origin.x, down = old[hit].position.y + old[hit].height / 2 + gap - origin.y
            if across <= down { origin.x += across.rounded(.up) } else { origin.y += down.rounded(.up) }
        }
        var moved = 0
        var shift: [String: (x: Double, y: Double)] = [:]
        for (n, i) in free.enumerated() {
            nodes[i].width = placed.size[n].w
            nodes[i].height = placed.size[n].h
            nodes[i].position = Point(x: (origin.x + placed.corner[n].x + placed.size[n].w / 2).rounded(),
                                      y: (origin.y + placed.corner[n].y + placed.size[n].h / 2).rounded())
            if nodes[i] != old[i] { moved += 1 }
            shift[nodes[i].id] = (nodes[i].position.x - old[i].position.x, nodes[i].position.y - old[i].position.y)
        }
        // A struktúra-konténer tartalma a (legkülső) konténerével együtt mozdul.
        for (i, host) in rigid where !pinned.contains(host) && scope?.contains(i) != false {
            guard let delta = shift[nodes[host].id], delta.x != 0 || delta.y != 0 else { continue }
            nodes[i].position = Point(x: nodes[i].position.x + delta.x, y: nodes[i].position.y + delta.y)
            shift[nodes[i].id] = delta
        }
        // Félig szabad vonal: a szabad vég a kötött vég dobozával együtt mozdul (mindkét végén szabad vonal marad).
        for e in edges.indices {
            if let point = edges[e].target.point, edges[e].target.node == nil, let delta = edges[e].source.flatMap({ shift[$0] }) {
                edges[e].target.point = Point(x: point.x + delta.x, y: point.y + delta.y)
            } else if let point = edges[e].sourcePoint, edges[e].source == nil, let delta = edges[e].target.node.flatMap({ shift[$0] }) {
                edges[e].sourcePoint = Point(x: point.x + delta.x, y: point.y + delta.y)
            }
        }
        // Konténer tartalmának rendezése: a konténer a bal felső sarkánál marad, és a tartalmához méreteződik (a régi
        // bal és felső belső margóval; ha az nem értelmezhető, 24-gyel).
        if let host, moved > 0 {
            let box = old[host], now = free.map { nodes[$0] }
            let corner = (x: box.position.x - box.width / 2, y: box.position.y - box.height / 2)
            let padX = left - corner.x >= 8 ? left - corner.x : 24, padY = top - corner.y >= 8 ? top - corner.y : 24
            let dx = corner.x + padX - left.rounded(), dy = corner.y + padY - top.rounded()
            if dx != 0 || dy != 0 {
                for i in nodes.indices where scope?.contains(i) == true && !pinned.contains(i) { nodes[i].position = Point(x: nodes[i].position.x + dx, y: nodes[i].position.y + dy) }
            }
            var far = (x: now.map { $0.position.x + $0.width / 2 }.max()! + dx, y: now.map { $0.position.y + $0.height / 2 }.max()! + dy)
            // A helyben maradt (zárolt) tartalom sem lóghat ki.
            for i in pinned where scope?.contains(i) == true { far.x = max(far.x, old[i].position.x + old[i].width / 2); far.y = max(far.y, old[i].position.y + old[i].height / 2) }
            let width = (far.x + padX - corner.x).rounded(.up), height = (far.y + min(padX, padY) - corner.y).rounded(.up)
            nodes[host].width = max(width, 60); nodes[host].height = max(height, 40)
            nodes[host].position = Point(x: corner.x + nodes[host].width / 2, y: corner.y + nodes[host].height / 2)
            moved += makeRoom(for: host, was: old[host], all: all, pinned: pinned)
        }
        return moved
    }

    /// A megnőtt konténer (`grown`, előtte `was`; a bal felső sarka a helyén) helyet csinál magának: a jobbra, illetve
    /// lefelé eső testvérei (a tartalmukkal) annyival arrébb kerülnek, amennyivel nőtt – a mögöttük állók is, ha
    /// útban vannak –, a külső konténere pedig megnő, hogy a tartalma beleférjen; az is helyet csinál, fölfelé haladva.
    /// A zárolt (`pinned`) doboz nem mozdul. Eredmény: az arrébb tett és a megnőtt dobozok száma.
    private mutating func makeRoom(for grown: Int, was: Idea, all: [String: Int], pinned: Set<Int>) -> Int {
        typealias Rect = (x0: Double, y0: Double, x1: Double, y1: Double)
        func rect(_ i: Int) -> Rect {
            let node = nodes[i]
            return (node.position.x - node.width / 2, node.position.y - node.height / 2, node.position.x + node.width / 2, node.position.y + node.height / 2)
        }
        func shift(_ i: Int, _ dx: Double, _ dy: Double) {
            for j in nodes.indices {
                var current: Int? = j, depth = 0
                while let step = current, depth < 64 {
                    if step == i { nodes[j].position = Point(x: nodes[j].position.x + dx, y: nodes[j].position.y + dy); break }
                    current = nodes[step].parent.flatMap { all[$0] }; depth += 1
                }
            }
        }
        var count = 0, current = grown, before: Rect = (was.position.x - was.width / 2, was.position.y - was.height / 2,
                                                         was.position.x + was.width / 2, was.position.y + was.height / 2)
        for _ in 0..<64 {
            let parent = nodes[current].parent, now = rect(current)
            let siblings = nodes.indices.filter { $0 != current && nodes[$0].parent == parent && !pinned.contains($0) }
            // Sáv: a megnőtt doboz, és amit már arrébb tettünk; ami a régi széle mögött áll és a sávba lógna, az is megy.
            for horizontal in [true, false] {
                let grow = horizontal ? now.x1 - before.x1 : now.y1 - before.y1
                guard grow > 0.5 else { continue }
                var band = [now], pushed = Set<Int>(), more = true
                while more {
                    more = false
                    for i in siblings where !pushed.contains(i) {
                        let r = rect(i)
                        let behind = horizontal ? r.x0 >= before.x1 - 1 : r.y0 >= before.y1 - 1
                        guard behind, band.contains(where: { b in horizontal ? r.y1 > b.y0 && r.y0 < b.y1 : r.x1 > b.x0 && r.x0 < b.x1 }) else { continue }
                        pushed.insert(i); band.append(r); more = true
                    }
                }
                for i in pushed { shift(i, horizontal ? grow : 0, horizontal ? 0 : grow) }
                count += pushed.count
            }
            // A külső konténer: a tartalma (24 egység szegéllyel) beleférjen; a bal felső sarka marad.
            guard let id = parent, let host = all[id], !pinned.contains(host) else { break }
            let box = rect(host), kids = nodes.indices.filter { nodes[$0].parent == id }.map(rect)
            let needX = (kids.map(\.x1).max() ?? box.x1) + 24, needY = (kids.map(\.y1).max() ?? box.y1) + 24
            guard needX > box.x1 + 0.5 || needY > box.y1 + 0.5 else { break }
            nodes[host].width = (max(box.x1, needX) - box.x0).rounded(.up); nodes[host].height = (max(box.y1, needY) - box.y0).rounded(.up)
            nodes[host].position = Point(x: box.x0 + nodes[host].width / 2, y: box.y0 + nodes[host].height / 2)
            count += 1; before = box; current = host
        }
        return count
    }

    /// A rendezés a szerkesztőnek (`/api/arrange`) és az `arrange_sheet` részleges módjának: az elrendezés neve szerint.
    package static let arrangeLayouts = OutlineLayout.allCases.map(\.rawValue)
    package mutating func arrangeBoxes(layout: String, only: Set<String>? = nil, inside: String? = nil) -> Int? {
        guard let layout = OutlineLayout(rawValue: layout) else { return nil }
        return try? arrange(layout, only: only, inside: inside)
    }
}

extension Worksheet {
}
