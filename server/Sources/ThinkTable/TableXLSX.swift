import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

// Excel-munkafüzet (.xlsx, Office Open XML) → táblázat(ok), munkalaponként egy (docs/EXCEL.md 7. fejezet,
// docs/xlsx-import-plan.md). A ZIP kicsomagolása a hívó dolga (ThinkCore TableFiles): itt csak a csomag részeinek
// XML-je kerül feldolgozásra (`part`: a csomagbeli útvonal → tartalom).
//
// Átjön: érték (szám, szöveg, logikai, hiba, dátum), a motor által ismert képlet (a megosztott képlet is), a többi
// képlet helyén a tárolt eredmény `fx` megjegyzéssel; félkövér / dőlt / aláhúzott / áthúzott, betű- és kitöltőszín
// (RGB), vízszintes igazítás, keret, számformátum (szám, pénznem, százalék, dátum / idő, tört, szöveg), oszlopszélesség,
// beállított sormagasság. Nem jön át: egyesített cellák, témaszínek, feltételes formázás, rejtett munkalap.
public enum TableXLSX {
    public struct Sheet: Sendable {
        public var name: String
        public var document: TableDocument
        public var truncated: Bool
    }

    public enum Problem: Error, Equatable { case notWorkbook, noSheets }

    /// A munkafüzet látható munkalapjai önálló táblázatként, a füzetbeli sorrendben: a más munkalapra mutató képlet helyén
    /// a tárolt érték marad (`fx`). `name`: a fájl neve kiterjesztés nélkül (a táblázat neve: a munkalap neve; ha nincs, ez).
    public static func read(name: String, part: (String) -> Data?) throws -> [Sheet] {
        try sheets(name: name, part: part).map { sheet in
            var sheet = sheet
            for (key, cell) in sheet.document.cells {
                guard let formula = cell.f, let expression = try? TableFormula.parse(formula) else { continue }
                let refs = TableFormula.references(expression)
                if refs.cells.contains(where: { $0.table != nil }) || refs.ranges.contains(where: { $0.0.table != nil }) {
                    sheet.document.cells[key]?.f = nil
                    sheet.document.cells[key]?.fx = formula
                }
            }
            TableEngine.recalculate(&sheet.document)
            return sheet
        }
    }

    /// A látható munkalapok egy munkafüzetben; a munkalapközi képletek megmaradnak. `truncated`: valamelyik munkalap a
    /// korlátoknál levágva.
    public static func workbook(name: String, part: (String) -> Data?) throws -> (workbook: TableWorkbook, truncated: Bool) {
        let sheets = try sheets(name: name, part: part)
        var book = TableWorkbook(name: name)
        var renamed: [(String, String)] = []
        var cells = 0
        for sheet in sheets.prefix(TableLimits.maxSheets) {
            cells += sheet.document.cells.count
            if cells > TableLimits.maxBookCells { break }
            let index = book.append(sheet.document, name: sheet.name)
            if book.sheets[index].name != sheet.name { renamed.append((sheet.name, book.sheets[index].name)) }
        }
        // A tiltott karakter vagy ütközés miatt átnevezett munkalapra mutató képletek követik az új nevet.
        if !renamed.isEmpty {
            for index in book.sheets.indices {
                for (key, cell) in book.sheets[index].cells {
                    guard var formula = cell.f, formula.contains("!") else { continue }
                    for (from, to) in renamed { formula = TableFormula.renameSheet(formula, from: from, to: to) }
                    book.sheets[index].cells[key]?.f = formula
                }
            }
        }
        TableEngine.recalculate(&book)
        return (book, sheets.contains(where: \.truncated) || book.sheets.count < sheets.count)
    }

    static func sheets(name: String, part: (String) -> Data?) throws -> [Sheet] {
        guard let workbookData = part("xl/workbook.xml") else { throw Problem.notWorkbook }
        let workbook = Workbook.parse(workbookData)
        let relations = Relations.parse(part("xl/_rels/workbook.xml.rels") ?? Data(), base: "xl/")
        let strings = relations.target(type: "sharedStrings").flatMap(part).map(SharedStrings.parse)
            ?? part("xl/sharedStrings.xml").map(SharedStrings.parse) ?? []
        // Témaszínek (xl/theme/theme1.xml) és az indexelt paletta: a betű-, kitöltő- és keretszín ezekre is hivatkozhat.
        let theme = (relations.target(type: "theme").flatMap(part) ?? part("xl/theme/theme1.xml")).map(XLSXPalette.themeColors) ?? []
        let styles = (relations.target(type: "styles").flatMap(part) ?? part("xl/styles.xml")).map { Styles.parse($0, theme: theme) } ?? Styles()
        var sheets: [Sheet] = []
        let names = Set(workbook.sheets.filter { $0.visible && relations.targets[$0.relation] != nil }.map { $0.name.lowercased() })
        for entry in workbook.sheets where entry.visible {
            guard let target = relations.targets[entry.relation], let data = part(target) else { continue }
            var reader = SheetReader(strings: strings, styles: styles, date1904: workbook.date1904, sheetNames: names,
                                     document: TableDocument(name: entry.name.isEmpty ? name : entry.name, rows: 1, cols: 1))
            reader.parse(data)
            sheets.append(Sheet(name: entry.name, document: reader.finished(), truncated: reader.truncated))
        }
        guard !sheets.isEmpty else { throw Problem.noSheets }
        return sheets
    }

    // MARK: Képletek

    /// A képlet átvehető-e a motorba: értelmezhető, csak ismert függvényt hív, nincs benne névre, tömbre, másik
    /// munkafüzetre és nem átvett munkalapra (`sheets`: a látható munkalapok neve kisbetűvel) mutató rész. Az Excel
    /// `_xlfn.` / `_xlws.` előtagja (újabb függvények) lekerül. nil: nem támogatott.
    static func supported(_ formula: String, sheets: Set<String> = []) -> String? {
        let text = formula.replacingOccurrences(of: "_xlfn.", with: "").replacingOccurrences(of: "_xlws.", with: "")
        // Pontosvessző (szövegben is): a lexer tizedesvesszőnek venné a vesszőt; `[`: másik munkafüzet; `{`: tömb.
        guard !text.isEmpty, !text.contains(";"), !text.contains("["), !text.contains("{"),
              let expression = try? TableFormula.parse(text) else { return nil }
        func sheet(_ table: String?) -> Bool { table.map { sheets.contains($0.lowercased()) } ?? true }
        func known(_ e: FormulaExpr) -> Bool {
            switch e {
            case .name: return false
            case .ref(let r): return sheet(r.table)
            case .range(let a, let b): return sheet(a.table) && sheet(b.table)
            case .unary(_, let x), .percent(let x): return known(x)
            case .binary(_, let a, let b): return known(a) && known(b)
            case .call(let name, let args): return TableEngine.functionNames.contains(name.uppercased()) && args.allSatisfy(known)
            default: return true
            }
        }
        return known(expression) ? text : nil
    }

    // MARK: Számformátum

    /// Az Excel számformátum-kódja (vagy beépített azonosítója) → a táblázat formátuma. nil: általános.
    static func numberFormat(id: Int, code: String?) -> NumberFormat? {
        let builtin: [Int: String] = [
            1: "0", 2: "0.00", 3: "#,##0", 4: "#,##0.00", 9: "0%", 10: "0.00%", 12: "# ?/?", 13: "# ??/??",
            14: "yyyy-mm-dd", 15: "d-mmm-yy", 16: "d-mmm", 17: "mmm-yy", 18: "h:mm AM/PM", 19: "h:mm:ss AM/PM",
            20: "h:mm", 21: "h:mm:ss", 22: "yyyy-mm-dd h:mm", 37: "#,##0 ;(#,##0)", 38: "#,##0 ;(#,##0)",
            39: "#,##0.00;(#,##0.00)", 40: "#,##0.00;(#,##0.00)", 45: "mm:ss", 46: "[h]:mm:ss", 47: "mm:ss.0", 49: "@",
        ]
        guard let source = code ?? builtin[id] else { return nil }
        if source.lowercased() == "general" { return nil }
        // Az első (pozitív) szakasz; idézett szöveg, `\x` és `[…]` külön: a pénznemjel ezekben is állhat.
        var plain = "", symbol: String?, symbolAt: Int?
        // Idézett vagy `\\`-es szövegrész: ha pénznem, a helye (a számjegyek előtt / után) számít.
        func literal(_ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if symbol == nil, ["Ft", "HUF", "€", "EUR", "$", "USD", "£", "GBP", "CHF", "Kč", "zł"].contains(trimmed) {
                symbol = trimmed; symbolAt = plain.count
            }
        }
        var characters = Array(source)[...]
        while let c = characters.popFirst() {
            switch c {
            case "\"":
                var quoted = ""
                while let d = characters.popFirst(), d != "\"" { quoted.append(d) }
                literal(quoted)
            case ";": characters = []
            case "\\": if let next = characters.popFirst() { literal(String(next)) }
            case "_", "*": _ = characters.popFirst()  // térköz / kitöltés a következő karakter szélességében
            case "[":
                var inside = ""
                while let d = characters.popFirst(), d != "]" { inside.append(d) }
                // [$€-40E], [$Ft-40E], [$-409]: pénznem; [h], [mm], [ss]: eltelt idő; [Red], [>100]: kimarad.
                let lower = inside.lowercased()
                if inside.hasPrefix("$") {
                    let text = inside.dropFirst().prefix { $0 != "-" }
                    if !text.isEmpty { symbol = String(text); symbolAt = plain.count }
                } else if let first = lower.first, "hms".contains(first), lower.allSatisfy({ $0 == first }) {
                    plain.append(first)
                }
            default: plain.append(c)
            }
        }
        let lower = plain.lowercased()
        if lower.trimmingCharacters(in: .whitespaces) == "@" { return NumberFormat(kind: "text") }
        // Dátum / idő: y, d, h, s vagy m betű (a számformátumban betű csak az E kitevő lehet).
        let letters = Set(lower.filter { $0.isLetter })
        if !letters.isDisjoint(with: ["y", "d", "h", "s", "m"]) {
            let hasDate = !letters.isDisjoint(with: ["y", "d"]) || (letters.contains("m") && !letters.contains("h") && !letters.contains("s"))
            let hasTime = letters.contains("h") || letters.contains("s")
            let time = letters.contains("s") ? "HH:mm:ss" : "HH:mm"
            let pattern = hasDate ? (hasTime ? "yyyy.MM.dd. " + time : "yyyy.MM.dd.") : time
            return NumberFormat(kind: "date", pattern: pattern)
        }
        for sign in ["€", "$", "£"] where symbol == nil {
            if let index = plain.firstIndex(where: { String($0) == sign }) { symbol = sign; symbolAt = plain.distance(from: plain.startIndex, to: index) }
        }
        guard plain.contains(where: { $0 == "0" || $0 == "#" || $0 == "?" }) else { return nil }
        if plain.contains("/") {
            let denominator = plain.split(separator: "/").last.map { $0.filter { $0 == "?" || $0 == "#" || $0 == "0" }.count } ?? 2
            return NumberFormat(kind: "fraction", dec: denominator >= 3 ? 999 : denominator == 2 ? 99 : 9)
        }
        if lower.contains("e+") || lower.contains("e-") { return nil }
        // Tizedesjegyek: a tizedespont után álló 0 / # / ? jelek száma.
        var decimals = 0
        if let point = plain.firstIndex(of: ".") {
            decimals = plain[plain.index(after: point)...].prefix { $0 == "0" || $0 == "#" || $0 == "?" }.count
        }
        decimals = min(decimals, 10)
        if plain.contains("%") { return NumberFormat(kind: "percent", dec: decimals) }
        let group = plain.contains(",")
        if let symbol {
            let digit = plain.firstIndex(where: { $0 == "0" || $0 == "#" || $0 == "?" }).map { plain.distance(from: plain.startIndex, to: $0) } ?? 0
            return NumberFormat(kind: "currency", dec: decimals, symbol: symbol, before: (symbolAt ?? Int.max) <= digit ? true : nil)
        }
        return NumberFormat(kind: "number", dec: decimals, group: group ? true : nil)
    }

    /// `FFRRGGBB` → `#rrggbb` (az átlátszóság elmarad).
    static func color(_ argb: String?) -> String? {
        guard let argb, argb.count == 8 || argb.count == 6, argb.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + argb.suffix(6).lowercased()
    }
}

// MARK: - Színek: RGB, témaszín (árnyalással), indexelt paletta

/// Az Excel színhivatkozása (`<color rgb=…/>`, `theme="4" tint="-0.25"`, `indexed="10"`) → `#rrggbb`. A rendszerszín
/// (indexed 64, 65) és az ismeretlen hivatkozás elmarad (a cella a doboz színét kapja).
struct XLSXPalette {
    var theme: [String]
    var indexed: [String]

    func color(_ a: [String: String]) -> String? {
        if let rgb = TableXLSX.color(a["rgb"]) { return rgb }
        if let index = a["theme"].flatMap(Int.init) {
            // A cellastílus témaindexe: 0 = lt1, 1 = dk1, 2 = lt2, 3 = dk2 (a témafájlban dk1, lt1, dk2, lt2 a sorrend), 4–9 kiemelő, 10–11 link.
            let order = [1, 0, 3, 2, 4, 5, 6, 7, 8, 9, 10, 11]
            guard order.indices.contains(index), theme.indices.contains(order[index]) else { return nil }
            return XLSXPalette.tinted(theme[order[index]], a["tint"].flatMap(Double.init) ?? 0)
        }
        if let index = a["indexed"].flatMap(Int.init), indexed.indices.contains(index) { return indexed[index] }
        return nil
    }

    /// A téma 12 színe a témafájl sorrendjében (dk1, lt1, dk2, lt2, accent1–6, hlink, folHlink).
    static func themeColors(_ data: Data) -> [String] {
        let names = ["dk1", "lt1", "dk2", "lt2", "accent1", "accent2", "accent3", "accent4", "accent5", "accent6", "hlink", "folHlink"]
        var found: [String: String] = [:], current: String?, inScheme = false
        Events.run(data) { events in
            events.start = { name, a in
                if name == "clrScheme" { inScheme = true; return }
                guard inScheme else { return }
                if names.contains(name) { current = name; return }
                guard let slot = current, found[slot] == nil else { return }
                if name == "srgbClr", let value = TableXLSX.color(a["val"]) { found[slot] = value }
                else if name == "sysClr", let value = TableXLSX.color(a["lastClr"]) { found[slot] = value }
            }
            events.end = { name in
                if name == "clrScheme" { inScheme = false }
                if name == current { current = nil }
            }
        }
        guard names.allSatisfy({ found[$0] != nil }) else { return [] }
        return names.map { found[$0]! }
    }

    /// A stílusfájl saját palettája (`<colors><indexedColors>`), ennek híján az Excel alapértelmezett 64 színe.
    static func indexedColors(_ data: Data) -> [String] {
        var custom: [String] = [], inside = false
        Events.run(data) { events in
            events.start = { name, a in
                if name == "indexedColors" { inside = true }
                else if inside, name == "rgbColor", let value = TableXLSX.color(a["rgb"]) { custom.append(value) }
            }
            events.end = { name in if name == "indexedColors" { inside = false } }
        }
        return custom.isEmpty ? defaultIndexed : custom
    }

    static let defaultIndexed = ["000000", "FFFFFF", "FF0000", "00FF00", "0000FF", "FFFF00", "FF00FF", "00FFFF",
        "000000", "FFFFFF", "FF0000", "00FF00", "0000FF", "FFFF00", "FF00FF", "00FFFF",
        "800000", "008000", "000080", "808000", "800080", "008080", "C0C0C0", "808080",
        "9999FF", "993366", "FFFFCC", "CCFFFF", "660066", "FF8080", "0066CC", "CCCCFF",
        "000080", "FF00FF", "FFFF00", "00FFFF", "800080", "800000", "008080", "0000FF",
        "00CCFF", "CCFFFF", "CCFFCC", "FFFF99", "99CCFF", "FF99CC", "CC99FF", "FFCC99",
        "3366FF", "33CCCC", "99CC00", "FFCC00", "FF9900", "FF6600", "666699", "969696",
        "003366", "339966", "003300", "333300", "993300", "993366", "333399", "333333"].map { "#" + $0.lowercased() }

    /// Árnyalás (Excel `tint`, −1…1): a HSL-világosság a fekete (negatív) vagy a fehér (pozitív) felé tolódik.
    static func tinted(_ hex: String, _ tint: Double) -> String {
        guard tint != 0, hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else { return hex }
        let r = Double((value >> 16) & 255) / 255, g = Double((value >> 8) & 255) / 255, b = Double(value & 255) / 255
        let high = max(r, g, b), low = min(r, g, b), delta = high - low
        var h = 0.0, s = 0.0, l = (high + low) / 2
        if delta > 0 {
            s = l > 0.5 ? delta / (2 - high - low) : delta / (high + low)
            h = high == r ? (g - b) / delta + (g < b ? 6 : 0) : high == g ? (b - r) / delta + 2 : (r - g) / delta + 4
            h /= 6
        }
        l = tint < 0 ? l * (1 + tint) : l * (1 - tint) + tint
        func channel(_ t: Double, _ p: Double, _ q: Double) -> Double {
            var t = t
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1 / 6 { return p + (q - p) * 6 * t }
            if t < 1 / 2 { return q }
            if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
            return p
        }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
        let rgb = s == 0 ? [l, l, l] : [channel(h + 1 / 3, p, q), channel(h, p, q), channel(h - 1 / 3, p, q)]
        return "#" + rgb.map { String(format: "%02x", Int(($0 * 255).rounded())) }.joined()
    }
}

// MARK: - XML (SAX, a nagy munkalap sem épül fába)

/// Esemény alapú olvasó: a nevek a névtér-előtag nélkül (`x:row` → `row`).
private final class Events: NSObject, XMLParserDelegate {
    var start: (String, [String: String]) -> Void = { _, _ in }
    var end: (String) -> Void = { _ in }
    var text: (String) -> Void = { _ in }
    weak var parser: XMLParser?

    static func run(_ data: Data, configure: (Events) -> Void) {
        let events = Events()
        configure(events)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        events.parser = parser
        parser.delegate = events
        _ = parser.parse()
    }

    func stop() { parser?.abortParsing() }

    private static func local(_ name: String) -> String {
        guard let colon = name.lastIndex(of: ":") else { return name }
        return String(name[name.index(after: colon)...])
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        start(Self.local(elementName), attributeDict)
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        end(Self.local(elementName))
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text(string) }
}

private func flag(_ value: String?) -> Bool { value == "1" || value == "true" }
private func attribute(_ attributes: [String: String], suffix: String) -> String? {
    attributes.first { $0.key == suffix || $0.key.hasSuffix(":" + suffix) }?.value
}

private struct Workbook {
    struct Entry { var name: String; var relation: String; var visible: Bool }
    var sheets: [Entry] = []
    var date1904 = false

    static func parse(_ data: Data) -> Workbook {
        var workbook = Workbook()
        Events.run(data) { events in
            events.start = { name, attributes in
                switch name {
                case "workbookPr": workbook.date1904 = flag(attributes["date1904"])
                case "sheet":
                    guard let relation = attribute(attributes, suffix: "id") else { return }
                    let state = attributes["state"] ?? "visible"
                    workbook.sheets.append(Entry(name: attributes["name"] ?? "", relation: relation, visible: state == "visible"))
                default: break
                }
            }
        }
        return workbook
    }
}

private struct Relations {
    var targets: [String: String] = [:]
    var types: [String: String] = [:]

    func target(type suffix: String) -> String? { types.first { $0.key.hasSuffix("/" + suffix) }?.value }

    static func parse(_ data: Data, base: String) -> Relations {
        var relations = Relations()
        Events.run(data) { events in
            events.start = { name, attributes in
                guard name == "Relationship", let id = attributes["Id"], let target = attributes["Target"],
                      attributes["TargetMode"] != "External" else { return }
                let path = resolved(target.hasPrefix("/") ? String(target.dropFirst()) : base + target)
                relations.targets[id] = path
                if let type = attributes["Type"] { relations.types[type] = path }
            }
        }
        return relations
    }

    /// `xl/worksheets/../x.xml` → `xl/x.xml`.
    static func resolved(_ path: String) -> String {
        var parts: [Substring] = []
        for part in path.split(separator: "/") {
            if part == ".." { _ = parts.popLast() } else if part != "." { parts.append(part) }
        }
        return parts.joined(separator: "/")
    }
}

private enum SharedStrings {
    static func parse(_ data: Data) -> [String] {
        var strings: [String] = [], current = "", collecting = false, phonetic = 0
        Events.run(data) { events in
            events.start = { name, _ in
                switch name {
                case "si": current = ""
                case "t": collecting = phonetic == 0
                case "rPh": phonetic += 1
                default: break
                }
            }
            events.end = { name in
                switch name {
                case "si": strings.append(current)
                case "t": collecting = false
                case "rPh": phonetic -= 1
                default: break
                }
            }
            events.text = { text in if collecting { current += text } }
        }
        return strings
    }
}

private struct Styles {
    struct Font { var b = false, i = false, u = false, o = false, color: String? }
    struct Format { var numFmt = 0, font = 0, fill = 0, border = 0, align: String? }
    var codes: [Int: String] = [:]
    var fonts: [Font] = []
    var fills: [String?] = []
    var borders: [CellBorder?] = []
    var formats: [Format] = []
    /// Képzett cellastílusok (xf index → stílus), a dátumformátum külön is (a 1904-es dátumrendszerhez).
    var resolved: [Int: (style: CellStyle, date: Bool)] = [:]

    static func parse(_ data: Data, theme: [String] = []) -> Styles {
        var styles = Styles()
        let palette = XLSXPalette(theme: theme, indexed: XLSXPalette.indexedColors(data))
        let colorOf = { (a: [String: String]) in palette.color(a) }
        var section = "", font = Font(), fill: String?, solid = false, border = CellBorder(), side = ""
        var format = Format()
        Events.run(data) { events in
            events.start = { name, a in
                switch name {
                case "numFmt": if let id = a["numFmtId"].flatMap(Int.init), let code = a["formatCode"] { styles.codes[id] = code }
                case "fonts", "fills", "borders", "cellXfs", "cellStyleXfs", "dxfs": section = name
                case "font": font = Font()
                case "b" where section == "fonts": font.b = a["val"].map(flag) ?? true
                case "i" where section == "fonts": font.i = a["val"].map(flag) ?? true
                case "strike" where section == "fonts": font.o = a["val"].map(flag) ?? true
                case "u" where section == "fonts": font.u = a["val"] != "none"
                case "color" where section == "fonts": font.color = colorOf(a)
                case "fill": fill = nil; solid = false
                case "patternFill": solid = a["patternType"] == "solid"
                case "fgColor" where section == "fills": if solid { fill = colorOf(a) }
                case "border": border = CellBorder()
                case "left", "right", "top", "bottom":
                    guard section == "borders" else { break }
                    side = name
                    let line: BorderLine? = switch a["style"] ?? "none" {
                    case "thin": BorderLine(w: 1)
                    case "medium": BorderLine(w: 2)
                    case "thick": BorderLine(w: 3)
                    case "double": BorderLine(w: 3, style: "double")
                    case "dotted", "hair": BorderLine(w: 1, style: "dotted")
                    case "dashed", "dashDot", "dashDotDot": BorderLine(w: 1, style: "dashed")
                    case "mediumDashed", "mediumDashDot", "mediumDashDotDot", "slantDashDot": BorderLine(w: 2, style: "dashed")
                    default: nil
                    }
                    switch name {
                    case "left": border.left = line
                    case "right": border.right = line
                    case "top": border.top = line
                    default: border.bottom = line
                    }
                case "color" where section == "borders":
                    let rgb = colorOf(a)
                    switch side {
                    case "left": border.left?.color = rgb
                    case "right": border.right?.color = rgb
                    case "top": border.top?.color = rgb
                    case "bottom": border.bottom?.color = rgb
                    default: break
                    }
                case "xf" where section == "cellXfs":
                    format = Format(numFmt: a["numFmtId"].flatMap(Int.init) ?? 0, font: a["fontId"].flatMap(Int.init) ?? 0,
                                    fill: a["fillId"].flatMap(Int.init) ?? 0, border: a["borderId"].flatMap(Int.init) ?? 0)
                case "alignment" where section == "cellXfs":
                    if let horizontal = a["horizontal"], ["left", "center", "right"].contains(horizontal) { format.align = horizontal }
                default: break
                }
            }
            events.end = { name in
                switch name {
                case "font" where section == "fonts": styles.fonts.append(font)
                case "fill" where section == "fills": styles.fills.append(fill)
                case "border" where section == "borders":
                    let empty = border.left == nil && border.right == nil && border.top == nil && border.bottom == nil
                    styles.borders.append(empty ? nil : border)
                case "left", "right", "top", "bottom": side = ""
                case "xf" where section == "cellXfs": styles.formats.append(format)
                case "fonts", "fills", "borders", "cellXfs", "cellStyleXfs", "dxfs": section = ""
                default: break
                }
            }
        }
        return styles
    }

    /// Az `s` stílusindex cellastílusa. Az alapbetű (0.) színe és a fekete betű, a fehér kitöltés elmarad (sötét témában is olvasható).
    mutating func style(_ index: Int) -> (style: CellStyle, date: Bool) {
        if let known = resolved[index] { return known }
        guard formats.indices.contains(index) else { return (CellStyle(), false) }
        let format = formats[index]
        var style = CellStyle()
        if fonts.indices.contains(format.font) {
            let font = fonts[format.font]
            style.b = font.b ? true : nil
            style.i = font.i ? true : nil
            style.u = font.u ? true : nil
            style.o = font.o ? true : nil
            if let color = font.color, color != "#000000" { style.color = color }
        }
        if fills.indices.contains(format.fill), let fill = fills[format.fill], fill != "#ffffff" { style.fill = fill }
        if borders.indices.contains(format.border) { style.border = borders[format.border] }
        style.align = format.align
        style.fmt = TableXLSX.numberFormat(id: format.numFmt, code: codes[format.numFmt])
        let result = (style, style.fmt?.kind == "date")
        resolved[index] = result
        return result
    }
}

// MARK: - Munkalap

private struct SheetReader {
    let strings: [String]
    var styles: Styles
    let date1904: Bool
    let sheetNames: Set<String>
    var document: TableDocument
    var truncated = false

    private var row = -1, col = -1, cellCount = 0, usedRows = 0, usedCols = 0
    private var cellType = "n", cellStyle = 0, value: String?, inline: String?, formula: String?
    private var formulaKind = "", formulaShared: String?, formulaRef: String?
    private var collecting: String?        // "v" | "f" | "t" (inline szöveg)
    private var phonetic = 0               // fonetikus olvasat (`rPh`) mélysége: a szövege kimarad
    private var buffer = ""
    private var shared: [String: (text: String, row: Int, col: Int)] = [:]
    private var widths: [Int: Double] = [:]

    init(strings: [String], styles: Styles, date1904: Bool, sheetNames: Set<String>, document: TableDocument) {
        self.strings = strings; self.styles = styles; self.date1904 = date1904; self.sheetNames = sheetNames; self.document = document
    }

    mutating func parse(_ data: Data) {
        // Az értékadó lezárások a `self`-et nem foghatják meg (struct): a lezárt munka egy dobozban fut.
        let box = Box(self)
        Events.run(data) { events in
            events.start = { [unowned events] name, attributes in box.value.start(name, attributes, events) }
            events.end = { [unowned events] name in box.value.end(name, events) }
            events.text = { text in if box.value.collecting != nil { box.value.buffer += text } }
        }
        self = box.value
    }

    private final class Box { var value: SheetReader; init(_ value: SheetReader) { self.value = value } }

    private mutating func start(_ name: String, _ a: [String: String], _ events: Events) {
        switch name {
        case "col":
            guard let min = a["min"].flatMap(Int.init), let max = a["max"].flatMap(Int.init), let width = a["width"].flatMap(Double.init),
                  min >= 1, min <= TableLimits.maxCols, max >= min else { return }
            // Excel-szélesség (karakter) → képpont: 7 px karakterenként + 5 px margó.
            for column in min...Swift.min(max, TableLimits.maxCols) { widths[column - 1] = (width * 7 + 5).rounded() }
        case "row":
            row = a["r"].flatMap(Int.init).map { $0 - 1 } ?? row + 1
            col = -1
            if row >= TableLimits.maxRows { truncated = true; events.stop(); return }
            if flag(a["customHeight"]), let points = a["ht"].flatMap(Double.init), points > 0 {
                var rows = document.rows ?? [:]
                rows[String(row + 1)] = RowInfo(h: (points * 4 / 3).rounded())
                document.rows = rows
            }
        case "c":
            if let reference = a["r"], let address = CellAddress(reference) { col = address.col; if address.row != row { row = address.row } }
            else { col += 1 }
            cellType = a["t"] ?? "n"
            cellStyle = a["s"].flatMap(Int.init) ?? 0
            value = nil; inline = nil; formula = nil; formulaKind = ""; formulaShared = nil; formulaRef = nil
        case "v": collecting = "v"; buffer = ""
        case "f":
            collecting = "f"; buffer = ""
            formulaKind = a["t"] ?? ""
            formulaShared = a["si"]
            formulaRef = a["ref"]
        case "t" where cellType == "inlineStr" && phonetic == 0: collecting = "t"; if inline == nil { inline = "" }; buffer = ""
        case "rPh": phonetic += 1
        default: break
        }
    }

    private mutating func end(_ name: String, _ events: Events) {
        switch name {
        case "v": value = buffer; collecting = nil
        case "f": formula = buffer; collecting = nil
        case "t" where collecting == "t": inline = (inline ?? "") + buffer; collecting = nil
        case "rPh": phonetic = max(0, phonetic - 1)
        case "c": finishCell(events)
        default: break
        }
    }

    private mutating func finishCell(_ events: Events) {
        guard row >= 0, col >= 0 else { return }
        if row >= TableLimits.maxRows { truncated = true; return }
        if col >= TableLimits.maxCols { truncated = true; return }
        var cell = TableCell()
        let (style, isDate) = styles.style(cellStyle)
        switch cellType {
        case "s": if let index = value.flatMap(Int.init), strings.indices.contains(index) { cell.v = .text(strings[index]) }
        case "str": if let value { cell.v = .text(value) }
        case "inlineStr": if let inline { cell.v = .text(inline) }
        case "b": if let value { cell.v = .bool(flag(value)) }
        case "e": if let value { cell.v = .error(value) }
        case "d": if let value, let serial = Self.isoSerial(value) { cell.v = .number(serial) }
        default:
            if let number = value.flatMap(Double.init), number.isFinite { cell.v = .number(isDate && date1904 ? number + 1462 : number) }
        }
        // Képlet: a megosztott képlet mestercellája adja a szöveget, a többi cella az eltolással kapja meg.
        var text = formula.flatMap { $0.isEmpty ? nil : $0 }
        if formulaKind == "shared", let id = formulaShared {
            if let text { shared[id] = (text, row, col) }
            else if let master = shared[id] { text = TableFormula.move(master.text, rows: row - master.row, cols: col - master.col) }
        }
        if let text {
            if formulaKind != "array" && formulaKind != "dataTable", let accepted = TableXLSX.supported(text, sheets: sheetNames) { cell.f = accepted }
            else { cell.fx = text }
        }
        if style != CellStyle() { cell.s = document.styleIndex(style) }
        // Üres, formázatlan cella nem kell; a csak formázott (kitöltés, keret) igen.
        guard cell.v != nil || cell.f != nil || cell.fx != nil || style.fill != nil || style.border != nil else { return }
        guard cellCount < TableLimits.maxCells else { truncated = true; events.stop(); return }
        document[CellAddress(row: row, col: col)] = cell
        cellCount += 1
        usedRows = max(usedRows, row + 1)
        usedCols = max(usedCols, col + 1)
    }

    /// ISO 8601 dátum (`t="d"` cella) → dátumsorszám.
    static func isoSerial(_ text: String) -> Double? {
        let parts = text.split(whereSeparator: { "-T:.Z".contains($0) }).compactMap { Int($0) }
        guard parts.count >= 3 else { return nil }
        let get = { (i: Int) in parts.count > i ? parts[i] : 0 }
        return TableFormat.serial(year: parts[0], month: parts[1], day: parts[2], hour: get(3), minute: get(4), second: get(5))
    }

    func finished() -> TableDocument {
        var document = document
        document.size = TableSize(rows: max(usedRows, 1), cols: max(usedCols, 1))
        let columns = widths.filter { $0.key < document.size.cols }
        if !columns.isEmpty {
            document.cols = Dictionary(uniqueKeysWithValues: columns.map { (CellAddress.columnName($0.key), ColumnInfo(w: $0.value)) })
        }
        document.rows = document.rows?.filter { (Int($0.key) ?? 0) <= document.size.rows }
        if document.rows?.isEmpty == true { document.rows = nil }
        // Újraszámolás a hívónál: önálló munkalapként (`read`) vagy a munkafüzetben (`workbook`).
        return document
    }
}
