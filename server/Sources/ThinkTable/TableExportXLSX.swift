import Foundation

// Munkafüzet → Excel-munkafüzet (.xlsx, Office Open XML) részei (docs/munkalapok-plan.md 4.). A ZIP összeállítása a hívó
// dolga (ThinkCore TableFiles). A TableXLSX olvasó párja: ami onnan beolvasható, az ide visszaíródik (oda-vissza teszt:
// Tests/ThinkTableTests/XLSXTests.swift).
//
// Kiíródik: minden munkalap a sorrendjében, érték (szám, szöveg, logikai, hiba), képlet a kiszámolt értékével (az Excel
// megnyitáskor újraszámol), a rögzített értékű cella értéke, stílus (félkövér, dőlt, aláhúzott, áthúzott, betű- és
// kitöltőszín, vízszintes igazítás, keret, számformátum), oszlopszélesség, sormagasság, rácsvonalak elrejtése.
public enum TableExportXLSX {
    /// A csomag részei: csomagbeli útvonal → tartalom.
    public static func parts(_ book: TableWorkbook) -> [(path: String, data: Data)] {
        let count = book.sheets.count
        var parts: [(String, Data)] = []
        let overrides = (1...max(1, count)).map {
            "<Override PartName=\"/xl/worksheets/sheet\($0).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }.joined()
        parts.append(("[Content_Types].xml", xml("""
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\
            <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
            <Default Extension="xml" ContentType="application/xml"/>\
            <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\
            <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>\
            \(overrides)</Types>
            """)))
        parts.append(("_rels/.rels", xml("""
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
            <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\
            </Relationships>
            """)))
        let entries = book.sheets.enumerated().map { index, sheet in
            "<sheet name=\"\(escape(sheet.name))\" sheetId=\"\(index + 1)\" r:id=\"rId\(index + 1)\"/>"
        }.joined()
        parts.append(("xl/workbook.xml", xml("""
            <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" \
            xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\
            <bookViews><workbookView/></bookViews><sheets>\(entries)</sheets><calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>
            """)))
        let relations = book.sheets.indices.map {
            "<Relationship Id=\"rId\($0 + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\($0 + 1).xml\"/>"
        }.joined()
        parts.append(("xl/_rels/workbook.xml.rels", xml("""
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(relations)\
            <Relationship Id="rId\(count + 1)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>\
            </Relationships>
            """)))
        parts.append(("xl/styles.xml", xml(stylesXML(book.styles))))
        for (index, _) in book.sheets.enumerated() {
            parts.append(("xl/worksheets/sheet\(index + 1).xml", xml(sheetXML(book.document(index), styles: book.styles.count))))
        }
        return parts
    }

    // MARK: Munkalap

    static func sheetXML(_ document: TableDocument, styles: Int) -> String {
        let defaultWidth = 104.0
        var out = "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
        out += "<dimension ref=\"A1:\(CellAddress(row: max(0, document.size.rows - 1), col: max(0, document.size.cols - 1)).name)\"/>"
        out += "<sheetViews><sheetView workbookViewId=\"0\"\(document.grid == false ? " showGridLines=\"0\"" : "")/></sheetViews>"
        out += "<sheetFormatPr defaultRowHeight=\"18\"/>"
        // Oszlopszélesség: képpont → Excel-karakter (7 px karakterenként + 5 px margó; a TableXLSX olvasó fordítottja).
        out += "<cols>"
        for col in 0..<document.size.cols {
            let pixels = document.cols?[CellAddress.columnName(col)]?.w ?? defaultWidth
            out += "<col min=\"\(col + 1)\" max=\"\(col + 1)\" width=\"\(number(max(0, (pixels - 5) / 7)))\" customWidth=\"1\"/>"
        }
        out += "</cols><sheetData>"
        // Soronként a cellák oszlopsorrendben.
        var rows: [Int: [(col: Int, cell: TableCell)]] = [:]
        for (key, cell) in document.cells {
            guard let address = CellAddress(key), address.row < document.size.rows, address.col < document.size.cols else { continue }
            rows[address.row, default: []].append((address.col, cell))
        }
        let heights = document.rows ?? [:]
        let used = Set(rows.keys).union(heights.keys.compactMap { Int($0).map { $0 - 1 } })
        for row in used.sorted() where row >= 0 && row < document.size.rows {
            let height = heights[String(row + 1)]?.h.map { " ht=\"\(number($0 * 3 / 4))\" customHeight=\"1\"" } ?? ""
            out += "<row r=\"\(row + 1)\"\(height)>"
            for (col, cell) in (rows[row] ?? []).sorted(by: { $0.col < $1.col }) {
                out += cellXML(cell, at: CellAddress(row: row, col: col).name, styles: styles)
            }
            out += "</row>"
        }
        out += "</sheetData></worksheet>"
        return out
    }

    static func cellXML(_ cell: TableCell, at reference: String, styles: Int) -> String {
        let style = cell.s.flatMap { $0 > 0 && $0 < styles ? " s=\"\($0)\"" : nil } ?? ""
        let formula = cell.f.map { "<f>" + escape(excelFormula($0)) + "</f>" } ?? ""
        switch cell.v {
        case .number(let value)?:
            return "<c r=\"\(reference)\"\(style)>\(formula)<v>\(number(value.isFinite ? value : 0))</v></c>"
        case .bool(let value)?:
            return "<c r=\"\(reference)\"\(style) t=\"b\">\(formula)<v>\(value ? 1 : 0)</v></c>"
        case .error(let code)?:
            return "<c r=\"\(reference)\"\(style) t=\"e\">\(formula)<v>\(escape(code))</v></c>"
        case .text(let text)?:
            if !formula.isEmpty { return "<c r=\"\(reference)\"\(style) t=\"str\">\(formula)<v>\(escape(text))</v></c>" }
            return "<c r=\"\(reference)\"\(style) t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escape(text))</t></is></c>"
        case nil:
            if !formula.isEmpty { return "<c r=\"\(reference)\"\(style)>\(formula)</c>" }
            return style.isEmpty ? "" : "<c r=\"\(reference)\"\(style)/>"
        }
    }

    /// Az Excel 2010 után bevezetett függvények a fájlban `_xlfn.` előtaggal állnak (a TableXLSX olvasó leveszi).
    static let newerFunctions: Set<String> = ["IFS", "SWITCH", "XLOOKUP", "XMATCH", "CONCAT", "TEXTJOIN", "MAXIFS", "MINIFS", "IFNA", "XOR",
        "FILTER", "SORT", "SORTBY", "UNIQUE", "SEQUENCE", "DAYS", "ISOWEEKNUM", "STDEV.S", "STDEV.P", "VAR.S", "VAR.P", "CEILING.MATH",
        "FLOOR.MATH", "RANDARRAY", "LET", "LAMBDA", "TEXTBEFORE", "TEXTAFTER", "TEXTSPLIT", "VSTACK", "HSTACK", "TAKE", "DROP", "CHOOSECOLS",
        "CHOOSEROWS", "TOCOL", "TOROW", "WRAPROWS", "WRAPCOLS", "EXPAND", "ARRAYTOTEXT", "VALUETOTEXT", "PERCENTILE.INC", "PERCENTILE.EXC",
        "QUARTILE.INC", "QUARTILE.EXC", "MODE.SNGL", "MODE.MULT", "RANK.EQ", "RANK.AVG", "NORM.DIST", "NORM.INV", "NORM.S.DIST", "NORM.S.INV",
        "WORKDAY.INTL", "NETWORKDAYS.INTL", "AGGREGATE", "CONFIDENCE.NORM", "CONFIDENCE.T", "COVARIANCE.P", "COVARIANCE.S"]

    /// Képlet az Excel-fájlba: az újabb függvények `_xlfn.` előtagot kapnak (a szöveges literálok érintetlenek).
    static func excelFormula(_ formula: String) -> String {
        var out = "", word = "", quoted: Character? = nil
        func flush(_ next: Character?) {
            if next == "(", newerFunctions.contains(word.uppercased()) { out += "_xlfn." }
            out += word
            word = ""
        }
        for c in formula {
            if let mark = quoted {
                out.append(c)
                if c == mark { quoted = nil }
                continue
            }
            if c.isLetter || c.isNumber || c == "." || c == "_" { word.append(c); continue }
            flush(c)
            if c == "\"" || c == "'" { quoted = c }
            out.append(c)
        }
        flush(nil)
        return out
    }

    // MARK: Stílusok

    static func stylesXML(_ styles: [CellStyle]) -> String {
        var formats: [String: Int] = [:], formatList: [(Int, String)] = []
        var fonts: [String] = ["<font><sz val=\"11\"/><name val=\"Calibri\"/></font>"]
        var fills: [String] = ["<fill><patternFill patternType=\"none\"/></fill>", "<fill><patternFill patternType=\"gray125\"/></fill>"]
        var borders: [String] = ["<border><left/><right/><top/><bottom/><diagonal/></border>"]
        func index(_ item: String, in list: inout [String]) -> Int {
            if let at = list.firstIndex(of: item) { return at }
            list.append(item)
            return list.count - 1
        }
        var xfs: [String] = []
        for style in (styles.isEmpty ? [CellStyle()] : styles) {
            // Számformátum: beépített (0 általános, 49 szöveg) vagy saját (164-től).
            var formatID = 0
            if let format = style.fmt {
                if format.kind == "text" { formatID = 49 }
                else if let code = formatCode(format) {
                    if let known = formats[code] { formatID = known } else {
                        formatID = 164 + formats.count
                        formats[code] = formatID
                        formatList.append((formatID, code))
                    }
                }
            }
            var font = "<font>"
            if style.b == true { font += "<b/>" }
            if style.i == true { font += "<i/>" }
            if style.o == true { font += "<strike/>" }
            if style.u == true { font += "<u/>" }
            font += "<sz val=\"11\"/>"
            if let color = argb(style.color) { font += "<color rgb=\"\(color)\"/>" }
            font += "<name val=\"Calibri\"/></font>"
            let fontID = index(font, in: &fonts)
            var fillID = 0
            if let color = argb(style.fill) {
                fillID = index("<fill><patternFill patternType=\"solid\"><fgColor rgb=\"\(color)\"/><bgColor indexed=\"64\"/></patternFill></fill>", in: &fills)
            }
            var borderID = 0
            if let border = style.border {
                let side = { (name: String, line: BorderLine?) -> String in
                    guard let line else { return "<\(name)/>" }
                    let kind: String = switch (line.style ?? "solid", line.w ?? 1) {
                    case ("double", _): "double"
                    case ("dotted", _): "dotted"
                    case ("dashed", 1): "dashed"
                    case ("dashed", _): "mediumDashed"
                    case (_, 2): "medium"
                    case (_, 3...): "thick"
                    default: "thin"
                    }
                    return "<\(name) style=\"\(kind)\">" + (argb(line.color).map { "<color rgb=\"\($0)\"/>" } ?? "<color indexed=\"64\"/>") + "</\(name)>"
                }
                borderID = index("<border>" + side("left", border.left) + side("right", border.right) + side("top", border.top)
                                 + side("bottom", border.bottom) + "<diagonal/></border>", in: &borders)
            }
            var xf = "<xf numFmtId=\"\(formatID)\" fontId=\"\(fontID)\" fillId=\"\(fillID)\" borderId=\"\(borderID)\" xfId=\"0\""
            if formatID != 0 { xf += " applyNumberFormat=\"1\"" }
            if fontID != 0 { xf += " applyFont=\"1\"" }
            if fillID != 0 { xf += " applyFill=\"1\"" }
            if borderID != 0 { xf += " applyBorder=\"1\"" }
            if let align = style.align, ["left", "center", "right"].contains(align) {
                xf += " applyAlignment=\"1\"><alignment horizontal=\"\(align)\"/></xf>"
            } else { xf += "/>" }
            xfs.append(xf)
        }
        var out = "<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
        if !formatList.isEmpty {
            out += "<numFmts count=\"\(formatList.count)\">" + formatList.map { "<numFmt numFmtId=\"\($0.0)\" formatCode=\"\(escape($0.1))\"/>" }.joined() + "</numFmts>"
        }
        out += "<fonts count=\"\(fonts.count)\">" + fonts.joined() + "</fonts>"
        out += "<fills count=\"\(fills.count)\">" + fills.joined() + "</fills>"
        out += "<borders count=\"\(borders.count)\">" + borders.joined() + "</borders>"
        out += "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
        out += "<cellXfs count=\"\(xfs.count)\">" + xfs.joined() + "</cellXfs>"
        out += "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>"
        return out
    }

    /// Számformátum → Excel formátumkód (a TableXLSX `format` olvasó fordítottja); nil: általános.
    static func formatCode(_ format: NumberFormat) -> String? {
        let decimals = max(0, min(10, format.dec ?? 2))
        let fraction = decimals > 0 ? "." + String(repeating: "0", count: decimals) : ""
        switch format.kind {
        case "number":
            return (format.group == true ? "#,##0" : "0") + fraction
        case "percent":
            let digits = max(0, min(10, format.dec ?? 0))
            return "0" + (digits > 0 ? "." + String(repeating: "0", count: digits) : "") + "%"
        case "currency":
            let symbol = "\"" + (format.symbol ?? "Ft").replacingOccurrences(of: "\"", with: "") + "\""
            let body = "#,##0" + fraction
            return format.before == true ? symbol + body : body + " " + symbol
        case "date":
            // Minta: yyyy.MM.dd. HH:mm(:ss) → Excel: yyyy.mm.dd. hh:mm(:ss) (az mm az óra után perc).
            let pattern = format.pattern ?? "yyyy.MM.dd."
            return pattern.replacingOccurrences(of: "MM", with: "mm").replacingOccurrences(of: "HH", with: "hh")
        case "fraction":
            let width = (format.dec ?? 99) >= 999 ? 3 : (format.dec ?? 99) >= 99 ? 2 : 1
            let marks = String(repeating: "?", count: width)
            return "# " + marks + "/" + marks
        default:
            return nil
        }
    }

    // MARK: Segédek

    private static func xml(_ body: String) -> Data {
        Data(("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n" + body).utf8)
    }

    /// `#rrggbb` → `FFRRGGBB`.
    static func argb(_ color: String?) -> String? {
        guard let color, color.hasPrefix("#") else { return nil }
        var hex = String(color.dropFirst())
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6, hex.allSatisfy(\.isHexDigit) else { return nil }
        return "FF" + hex.uppercased()
    }

    static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            // Az XML 1.0-ban nem megengedett vezérlőkarakterek kimaradnak.
            case "\t", "\n", "\r": out.unicodeScalars.append(scalar)
            default: if scalar.value >= 0x20 { out.unicodeScalars.append(scalar) }
            }
        }
        return out
    }

    /// Szám a fájlba: egész szám tizedespont nélkül, különben a legrövidebb pontos alak.
    static func number(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return "\(value)"
    }
}
