import Foundation
import ThinkRender
import ThinkTable

// Az MCP táblázat- és grafikoneszközeinek segédei (docs/mcp-plan.md 4.): cellák írása az AI által adott értékekből
// (ugyanazzal a beviteli szabállyal, mint a szerkesztőben a gépelés: `=` képlet, százalék, pénznem, dátum), a táblázat
// kiolvasása, a grafikon beállításai. A képleteket mindig a szerver számolja (`TableEngine`).
enum McpTable {
    static let readRows = 200, readCols = 30, readCells = 20_000
    /// Ekkora CSV fér még az eszköz válaszába; a nagyobb a letöltési címről kérhető le.
    static let inlineCSV = 400_000

    /// Az AI által adott cellaértékek beírása. `rows`: sorok a `start` cellától; `cells`: cím → érték. null / "": a
    /// cella törlése. Visszaadja a beírt cellák számát.
    @discardableResult
    static func write(_ document: inout TableDocument, rows: [[Any]], start: CellAddress, cells: [String: Any]) throws -> Int {
        var count = 0
        func set(_ address: CellAddress, _ raw: Any) throws {
            guard address.row < TableLimits.maxRows, address.col < TableLimits.maxCols else {
                throw OutlineError("The table is limited to \(TableLimits.maxRows) rows and \(TableLimits.maxCols) columns (cell \(address.name)).")
            }
            var cell = document[address] ?? TableCell()
            cell.fx = nil
            if raw is NSNull { cell.v = nil; cell.f = nil }
            else if let number = raw as? NSNumber, !(raw is String) {
                cell.f = nil
                cell.v = String(cString: number.objCType) == "c" ? .bool(number.boolValue) : .number(number.doubleValue)
            } else if let text = raw as? String {
                switch TableFormat.parseInput(text) {
                case .empty: cell.v = nil; cell.f = nil
                case .formula(let formula): cell.f = formula; cell.v = nil
                case .value(let value, let format):
                    cell.f = nil; cell.v = value
                    if let format {
                        var style = document.style(of: cell)
                        style.fmt = format
                        cell.s = document.styleIndex(style)
                    }
                }
            } else {
                throw OutlineError("Cell \(address.name): a value is a number, a string (\"=SUM(A1:A3)\" is a formula), true / false or null.")
            }
            document[address] = cell
            document.size.rows = max(document.size.rows, address.row + 1)
            document.size.cols = max(document.size.cols, address.col + 1)
            count += 1
        }
        for (r, row) in rows.enumerated() {
            for (c, value) in row.enumerated() { try set(CellAddress(row: start.row + r, col: start.col + c), value) }
        }
        for (name, value) in cells.sorted(by: { $0.key < $1.key }) {
            guard let address = CellAddress(name) else { throw OutlineError("`cells`: \"\(name)\" is not a cell address like \"B5\".") }
            try set(address, value)
        }
        guard document.cells.count <= TableLimits.maxCells else { throw OutlineError("The table would have more than \(TableLimits.maxCells) cells.") }
        return count
    }

    /// A fejlécsorok: a táblázat beállítása, és a soraik félkövérek.
    static func setHeader(_ document: inout TableDocument, rows: Int) {
        document.header = rows > 0 ? HeaderInfo(rows: rows, cols: document.header?.cols ?? 0) : (document.header?.cols ?? 0) > 0 ? HeaderInfo(rows: 0, cols: document.header?.cols ?? 0) : nil
        for row in 0..<rows {
            for col in 0..<document.size.cols {
                let address = CellAddress(row: row, col: col)
                guard var cell = document[address] else { continue }
                var style = document.style(of: cell)
                style.b = true
                cell.s = document.styleIndex(style)
                document[address] = cell
            }
        }
    }

    /// A hibás képletek (cím → hiba) a számolás után, hogy az AI javíthassa.
    static func errors(_ document: TableDocument) -> [String: String] {
        var result: [String: String] = [:]
        for (name, cell) in document.cells {
            if case .error(let code)? = cell.v { result[name] = code } else if cell.fx != nil { result[name] = "unsupported formula" }
        }
        return result
    }

    /// A táblázat az AI-nak: a megjelenített értékek soronként, és külön a képletek.
    /// `range`: csak ez a tartomány (legfeljebb `readCells` cella); nélküle az első `readRows` sor és `readCols` oszlop.
    /// Ha lefelé van még sor, `next_range` adja a következő lapot.
    static func describe(_ document: TableDocument, range: (rows: Range<Int>, cols: Range<Int>)? = nil) throws -> [String: Any] {
        let all = 0..<document.size.rows, wide = 0..<document.size.cols
        let rowSpan = (range?.rows ?? 0..<readRows).clamped(to: all), colSpan = (range?.cols ?? 0..<readCols).clamped(to: wide)
        guard rowSpan.count * colSpan.count <= readCells else {
            throw OutlineError("`range` covers more than \(readCells) cells; read it in parts, or use format \"csv\" for the whole table.")
        }
        var shown: [[String]] = [], formulas: [String: String] = [:]
        for row in rowSpan {
            var line: [String] = []
            for col in colSpan {
                let cell = document[CellAddress(row: row, col: col)]
                line.append(TableFormat.display(cell?.v, document.style(of: cell).fmt))
                if let formula = cell?.f { formulas[CellAddress(row: row, col: col).name] = "=" + formula }
            }
            shown.append(line)
        }
        var result: [String: Any] = ["name": document.name ?? "", "rows_count": document.size.rows, "columns_count": document.size.cols,
                                     "header_rows": document.header?.rows ?? 0, "rows": shown, "formulas": formulas]
        let failed = errors(document)
        if !failed.isEmpty { result["errors"] = failed }
        if !rowSpan.isEmpty, !colSpan.isEmpty {
            result["range"] = CellAddress(row: rowSpan.lowerBound, col: colSpan.lowerBound).name + ":" + CellAddress(row: rowSpan.upperBound - 1, col: colSpan.upperBound - 1).name
            if rowSpan.upperBound < document.size.rows {
                let last = min(document.size.rows, rowSpan.upperBound + max(1, rowSpan.count))
                result["next_range"] = CellAddress(row: rowSpan.upperBound, col: colSpan.lowerBound).name + ":" + CellAddress(row: last - 1, col: colSpan.upperBound - 1).name
            }
        }
        if rowSpan.count < document.size.rows || colSpan.count < document.size.cols {
            result["note"] = "Only a part of the table is shown: read more with `range` (rows continue at `next_range`), or get everything with format \"csv\"."
        }
        return result
    }

    /// A táblázatdoboz mérete a tartalomhoz (a szerkesztő alap oszlopszélességével és sormagasságával számolva).
    static func boxSize(_ document: TableDocument) -> (width: Double, height: Double) {
        let columns = (0..<document.size.cols).reduce(0.0) { $0 + (document.cols?[CellAddress.columnName($1)]?.w ?? TableHTML.defaultColumnWidth) }
        return (min(1600, max(240, 56 + columns)), min(900, max(120, 44 + Double(document.size.rows) * 26)))
    }

    /// Oszlopszélességek: az AI által adottak (`widths`: betű → képpont), a többi – ha még nincs tárolt szélessége –
    /// a leghosszabb cellájához igazodik (a levágott szöveg olvashatatlan a vásznon és a képen).
    static func fitColumns(_ document: inout TableDocument, widths: [String: Any]) throws {
        var columns = document.cols ?? [:]
        var given = Set<String>()
        for (raw, value) in widths {
            let index = try column(raw, at: "`column_widths`")
            guard let width = (value as? NSNumber)?.doubleValue, (24...1000).contains(width) else { throw OutlineError("`column_widths`: a width is a number of pixels between 24 and 1000 (column \(raw)).") }
            let name = CellAddress.columnName(index)
            columns[name] = ColumnInfo(w: width.rounded()); given.insert(name)
        }
        for col in 0..<document.size.cols {
            let name = CellAddress.columnName(col)
            guard !given.contains(name), columns[name]?.w == nil else { continue }
            var longest = 0
            for row in 0..<min(document.size.rows, 2_000) {
                let cell = document[CellAddress(row: row, col: col)]
                longest = max(longest, TableFormat.display(cell?.v, document.style(of: cell).fmt).count)
            }
            let needed = (Double(longest) * 7.6 + 22).rounded()
            if needed > TableHTML.defaultColumnWidth { columns[name] = ColumnInfo(w: min(420, needed)) }
        }
        document.cols = columns.isEmpty ? nil : columns
    }

    /// Oszlop az AI-tól: betű ("B") vagy 1-től számolt sorszám → 0-tól számolt index.
    static func column(_ raw: Any, at place: String) throws -> Int {
        if let text = raw as? String, let index = CellAddress.columnIndex(text.trimmingCharacters(in: .whitespaces)), index >= 0, index < 16384 { return index }
        if let number = raw as? NSNumber, !(raw is String), number.intValue >= 1, number.intValue <= 16384 { return number.intValue - 1 }
        throw OutlineError("\(place): a column is a letter like \"B\" (or its number, 1 = A).")
    }

    /// A grafikon beállításai az AI által adott mezőkből.
    static func chart(_ arguments: [String: Any]) throws -> ChartSettings {
        let kind = arguments["kind"] as? String ?? "bar"
        guard ChartSettings.kinds.contains(kind) else { throw OutlineError("`kind` must be one of: " + ChartSettings.kinds.sorted().joined(separator: ", ") + ".") }
        var labels: Int?
        if let raw = arguments["labels"], !(raw is NSNull) {
            labels = (raw as? String)?.lowercased() == "rows" ? -1 : try column(raw, at: "`labels`")
        }
        var values: [Int]?
        if let raw = arguments["values"], !(raw is NSNull) {
            guard let list = raw as? [Any], !list.isEmpty, list.count <= ChartSettings.maximumSeries else {
                throw OutlineError("`values` must list 1–\(ChartSettings.maximumSeries) columns, like [\"B\", \"C\"].")
            }
            values = try list.map { try column($0, at: "`values`") }
        }
        let settings = ChartSettings(kind: kind, labels: labels, values: values, header: arguments["header"] as? Bool == false ? false : nil)
        guard settings.isValid else { throw OutlineError("Invalid chart settings.") }
        return settings
    }
}
