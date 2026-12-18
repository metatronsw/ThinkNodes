import Foundation

// Táblázat doboz adatmodellje (docs/EXCEL.md, 3. fejezet; docs/munkalapok-plan.md). A JavaScript párja: Public/table/table-document.js.
// A fájl (`.table`) JSON munkafüzet: közös stílusok és munkalapok; a cellák ritkán, "A1" kulccsal, a stílusok indexelve.
// A `TableDocument` egy munkalap munkapéldánya a munkafüzet stílusaival (a motor, a rajz és a szerkesztés ezen dolgozik).

public enum TableLimits {
    public static let maxRows = 1000
    public static let maxCols = 100
    /// Munkalaponként.
    public static let maxCells = 50_000
    public static let maxBookCells = 200_000
    public static let maxSheets = 50
    public static let maxSheetName = 31
    public static let maxBytes = 10 * 1024 * 1024
}

/// Cella értéke: szám, szöveg, logikai érték vagy hiba (`#DIV/0!` …). JSON: szám / szöveg / bool / {"err": "…"}.
public enum CellValue: Equatable, Sendable, Codable {
    case number(Double)
    case text(String)
    case bool(Bool)
    case error(String)

    private struct ErrorBox: Codable { var err: String }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        // A leggyakoribb típus elöl: minden sikertelen próba egy eldobott hiba (a megtekintő idejének nagy része ez volt).
        // A JSON-típusok nem fedik egymást (szöveg, szám, logikai), így a sorrend az eredményt nem változtatja.
        if let value = try? container.decode(String.self) { self = .text(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else { self = .error(try container.decode(ErrorBox.self).err) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let value): try container.encode(value.isFinite ? value : 0)
        case .text(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .error(let code): try container.encode(ErrorBox(err: code))
        }
    }
}

/// Cellakeret egy oldala: vastagság (1–3), szín, stílus (solid, dashed, dotted, double).
public struct BorderLine: Codable, Equatable, Sendable {
    public var w: Int?
    public var color: String?
    public var style: String?
    public init(w: Int? = nil, color: String? = nil, style: String? = nil) { self.w = w; self.color = color; self.style = style }
}

public struct CellBorder: Codable, Equatable, Sendable {
    public var top: BorderLine?
    public var right: BorderLine?
    public var bottom: BorderLine?
    public var left: BorderLine?
    public init(top: BorderLine? = nil, right: BorderLine? = nil, bottom: BorderLine? = nil, left: BorderLine? = nil) {
        self.top = top; self.right = right; self.bottom = bottom; self.left = left
    }
}

/// Számformátum (docs/EXCEL.md 3. fejezet): general, number, currency, percent, date, text.
public struct NumberFormat: Codable, Equatable, Sendable {
    public var kind: String
    public var dec: Int?
    public var group: Bool?
    public var symbol: String?
    public var before: Bool?
    public var pattern: String?
    public init(kind: String, dec: Int? = nil, group: Bool? = nil, symbol: String? = nil, before: Bool? = nil, pattern: String? = nil) {
        self.kind = kind; self.dec = dec; self.group = group; self.symbol = symbol; self.before = before; self.pattern = pattern
    }
}

/// Cellastílus. Bool helyett 0/1 is olvasható (a fájlban `"b": 1`).
public struct CellStyle: Codable, Equatable, Sendable {
    public var b: Bool?
    public var i: Bool?
    public var u: Bool?
    /// Áthúzott (korábban felülvonás volt; a fájlbeli kulcs maradt).
    public var o: Bool?
    public var color: String?
    public var fill: String?
    public var align: String?
    public var fmt: NumberFormat?
    public var border: CellBorder?

    public init(b: Bool? = nil, i: Bool? = nil, u: Bool? = nil, o: Bool? = nil, color: String? = nil, fill: String? = nil,
                align: String? = nil, fmt: NumberFormat? = nil, border: CellBorder? = nil) {
        self.b = b; self.i = i; self.u = u; self.o = o; self.color = color; self.fill = fill; self.align = align; self.fmt = fmt; self.border = border
    }

    enum CodingKeys: String, CodingKey { case b, i, u, o, color, fill, align, fmt, border }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func flag(_ key: CodingKeys) -> Bool? {
            if let value = try? c.decode(Bool.self, forKey: key) { return value ? true : nil }
            if let value = try? c.decode(Int.self, forKey: key) { return value != 0 ? true : nil }
            return nil
        }
        b = flag(.b); i = flag(.i); u = flag(.u); o = flag(.o)
        color = try? c.decode(String.self, forKey: .color)
        fill = try? c.decode(String.self, forKey: .fill)
        align = try? c.decode(String.self, forKey: .align)
        fmt = try? c.decode(NumberFormat.self, forKey: .fmt)
        border = try? c.decode(CellBorder.self, forKey: .border)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if b == true { try c.encode(1, forKey: .b) }
        if i == true { try c.encode(1, forKey: .i) }
        if u == true { try c.encode(1, forKey: .u) }
        if o == true { try c.encode(1, forKey: .o) }
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(fill, forKey: .fill)
        try c.encodeIfPresent(align, forKey: .align)
        try c.encodeIfPresent(fmt, forKey: .fmt)
        try c.encodeIfPresent(border, forKey: .border)
    }
}

/// Egy cella: érték (`v`), képlet (`f`, `=` nélkül), stílusindex (`s`), importált, nem támogatott képlet (`fx`).
public struct TableCell: Codable, Equatable, Sendable {
    public var v: CellValue?
    public var f: String?
    public var s: Int?
    public var fx: String?
    public init(v: CellValue? = nil, f: String? = nil, s: Int? = nil, fx: String? = nil) { self.v = v; self.f = f; self.s = s; self.fx = fx }
    var isEmpty: Bool { v == nil && f == nil && (s ?? 0) == 0 && fx == nil }
}

public struct TableSize: Codable, Equatable, Sendable {
    public var rows: Int
    public var cols: Int
    public init(rows: Int, cols: Int) { self.rows = rows; self.cols = cols }
}

public struct ColumnInfo: Codable, Equatable, Sendable { public var w: Double? ; public init(w: Double? = nil) { self.w = w } }
public struct RowInfo: Codable, Equatable, Sendable { public var h: Double? ; public init(h: Double? = nil) { self.h = h } }
public struct HeaderInfo: Codable, Equatable, Sendable {
    public var rows: Int
    public var cols: Int
    public init(rows: Int = 0, cols: Int = 0) { self.rows = rows; self.cols = cols }
    /// Bármelyik mező hiányozhat (a szerkesztő is így olvassa).
    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        rows = try fields.decodeIfPresent(Int.self, forKey: .rows) ?? 0
        cols = try fields.decodeIfPresent(Int.self, forKey: .cols) ?? 0
    }
}

public struct TableDocument: Codable, Equatable, Sendable {
    public var id: String
    public var name: String?
    public var size: TableSize
    public var cols: [String: ColumnInfo]?
    public var rows: [String: RowInfo]?
    public var header: HeaderInfo?
    public var grid: Bool?
    public var styles: [CellStyle]
    public var cells: [String: TableCell]
    // Nincs forrásfájl-hivatkozás: az importált táblázat független másolat (docs/EXCEL.md, 2026-11-24-i döntés).
    // A régi fájlok `source` / `edited` mezőjét a dekódoló figyelmen kívül hagyja, a következő mentés elhagyja.

    public init(id: String = TableDocument.newID(), name: String? = nil, rows: Int = 10, cols: Int = 5) {
        self.id = id
        self.name = name
        self.size = TableSize(rows: rows, cols: cols)
        self.styles = [CellStyle()]
        self.cells = [:]
        self.grid = true
    }

    public static func newID() -> String { "tbl-" + UUID().uuidString.prefix(8).lowercased() }

    public subscript(address: CellAddress) -> TableCell? {
        get { cells[address.name] }
        set {
            if let newValue, !newValue.isEmpty { cells[address.name] = newValue } else { cells[address.name] = nil }
        }
    }

    public func style(of cell: TableCell?) -> CellStyle {
        guard let index = cell?.s, styles.indices.contains(index) else { return CellStyle() }
        return styles[index]
    }

    /// Stílus indexe; ha még nincs ilyen, hozzáadja.
    public mutating func styleIndex(_ style: CellStyle) -> Int {
        if style == CellStyle() { return 0 }
        if let index = styles.firstIndex(of: style) { return index }
        styles.append(style)
        return styles.count - 1
    }

    public enum Problem: Error, Equatable { case invalidFormat, tooLarge, invalidAddress(String) }
}

/// Munkalap a fájlban: a munkafüzet stílusai nélkül.
public struct TableSheet: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var size: TableSize
    public var cols: [String: ColumnInfo]?
    public var rows: [String: RowInfo]?
    public var header: HeaderInfo?
    public var grid: Bool?
    public var cells: [String: TableCell]

    public init(id: String = TableWorkbook.newSheetID(), name: String, size: TableSize = TableSize(rows: 10, cols: 5),
                cols: [String: ColumnInfo]? = nil, rows: [String: RowInfo]? = nil, header: HeaderInfo? = nil, grid: Bool? = true,
                cells: [String: TableCell] = [:]) {
        self.id = id; self.name = name; self.size = size; self.cols = cols; self.rows = rows; self.header = header; self.grid = grid
        self.cells = cells
    }

    enum CodingKeys: String, CodingKey { case id, name, size, cols, rows, header, grid, cells }

    /// A hiányzó azonosító és név a dekódoláskor pótlódik (`TableWorkbook.decode`).
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        size = try c.decodeIfPresent(TableSize.self, forKey: .size) ?? TableSize(rows: 1, cols: 1)
        cols = try c.decodeIfPresent([String: ColumnInfo].self, forKey: .cols)
        rows = try c.decodeIfPresent([String: RowInfo].self, forKey: .rows)
        header = try c.decodeIfPresent(HeaderInfo.self, forKey: .header)
        grid = try c.decodeIfPresent(Bool.self, forKey: .grid)
        cells = try c.decodeIfPresent([String: TableCell].self, forKey: .cells) ?? [:]
    }
}

/// Munkafüzet (`.table`): közös stílusok, egy vagy több munkalap (docs/munkalapok-plan.md).
public struct TableWorkbook: Codable, Equatable, Sendable {
    public var format = "thinknodes-table"
    public var version = 2
    public var id: String
    public var name: String?
    public var styles: [CellStyle]
    public var sheets: [TableSheet]

    public init(id: String = TableDocument.newID(), name: String? = nil, styles: [CellStyle] = [CellStyle()], sheets: [TableSheet] = []) {
        self.id = id; self.name = name; self.styles = styles.isEmpty ? [CellStyle()] : styles; self.sheets = sheets
    }

    /// Egymunkalapos munkafüzet egy táblázatból.
    public init(_ document: TableDocument, sheet: String = TableWorkbook.defaultSheetName(1)) {
        self.init(id: document.id, name: document.name, styles: document.styles)
        sheets = [TableWorkbook.sheet(from: document, id: TableWorkbook.newSheetID(), name: sheet)]
    }

    public static func newSheetID() -> String { "sh-" + UUID().uuidString.prefix(8).lowercased() }
    public static func defaultSheetName(_ number: Int) -> String { "Munka\(number)" }

    static func sheet(from document: TableDocument, id: String, name: String) -> TableSheet {
        TableSheet(id: id, name: name, size: document.size, cols: document.cols, rows: document.rows, header: document.header,
                   grid: document.grid, cells: document.cells)
    }

    /// A munkalap munkapéldánya a munkafüzet stílusaival.
    public func document(_ index: Int) -> TableDocument {
        let sheet = sheets[index]
        var document = TableDocument(id: id, name: name, rows: sheet.size.rows, cols: sheet.size.cols)
        document.cols = sheet.cols; document.rows = sheet.rows; document.header = sheet.header; document.grid = sheet.grid
        document.styles = styles; document.cells = sheet.cells
        return document
    }

    /// A munkapéldány visszaírása. Ha a stílusai a munkafüzetéből bővültek (`document(_:)` után), azok lesznek a közösek;
    /// más stíluslistánál a cellák stílusa átszámozódik.
    public mutating func setDocument(_ document: TableDocument, at index: Int) {
        let old = sheets[index]
        if document.styles.starts(with: styles) {
            styles = document.styles
            sheets[index] = TableWorkbook.sheet(from: document, id: old.id, name: old.name)
        } else {
            sheets[index] = TableWorkbook.sheet(from: remapped(document), id: old.id, name: old.name)
        }
    }

    /// Új munkalap egy táblázatból (a stílusai a közösek közé kerülnek); a név foglaltnál sorszámot kap.
    @discardableResult
    public mutating func append(_ document: TableDocument, name: String, id: String = TableWorkbook.newSheetID()) -> Int {
        sheets.append(TableWorkbook.sheet(from: remapped(document), id: id, name: uniqueName(name)))
        return sheets.count - 1
    }

    /// A táblázat cellái a munkafüzet stílusindexeivel.
    mutating func remapped(_ document: TableDocument) -> TableDocument {
        var result = document
        var map: [Int: Int] = [:]
        for (key, cell) in document.cells {
            guard let s = cell.s, s != 0 else { continue }
            let target: Int
            if let known = map[s] { target = known } else {
                target = document.styles.indices.contains(s) ? styleIndex(document.styles[s]) : 0
                map[s] = target
            }
            result.cells[key]?.s = target == 0 ? nil : target
        }
        result.styles = styles
        return result
    }

    public mutating func styleIndex(_ style: CellStyle) -> Int {
        if style == CellStyle() { return 0 }
        if let index = styles.firstIndex(of: style) { return index }
        styles.append(style)
        return styles.count - 1
    }

    /// Munkalap azonosító vagy név (kis- és nagybetű nélkül) szerint; nil: nincs ilyen.
    public func sheetIndex(_ key: String?) -> Int? {
        guard let key, !key.isEmpty else { return nil }
        if let index = sheets.firstIndex(where: { $0.id == key }) { return index }
        let lower = key.lowercased()
        return sheets.firstIndex { $0.name.lowercased() == lower }
    }

    /// A doboz munkalapja: az azonosító szerinti, különben az első.
    public func activeIndex(_ key: String?) -> Int { sheetIndex(key) ?? 0 }

    public var cellCount: Int { sheets.reduce(0) { $0 + $1.cells.count } }

    /// Érvényes munkalapnév: 1–31 karakter, nincs benne `! ' [ ] : * ? / \`, nem kezdődik és nem végződik szóközzel.
    public static func validSheetName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= TableLimits.maxSheetName && !name.contains(where: { "!'[]:*?/\\".contains($0) || $0.isNewline })
            && name.trimmingCharacters(in: .whitespaces) == name
    }

    /// Egyedi név (kis- és nagybetű nélkül): foglaltnál „Név 2”, „Név 3” …; érvénytelen névből „MunkaN”.
    public func uniqueName(_ wanted: String, except: Int? = nil) -> String {
        var base = String(wanted.filter { !"!'[]:*?/\\".contains($0) && !$0.isNewline }.trimmingCharacters(in: .whitespaces).prefix(TableLimits.maxSheetName))
        let taken = Set(sheets.enumerated().filter { $0.offset != except }.map { $0.element.name.lowercased() })
        if base.isEmpty {
            var number = sheets.count + 1
            while taken.contains(TableWorkbook.defaultSheetName(number).lowercased()) { number += 1 }
            return TableWorkbook.defaultSheetName(number)
        }
        if !taken.contains(base.lowercased()) { return base }
        var number = 2
        while true {
            let suffix = " \(number)"
            base = String(base.prefix(TableLimits.maxSheetName - suffix.count))
            if !taken.contains((base + suffix).lowercased()) { return base + suffix }
            number += 1
        }
    }

    /// Beolvasás és ellenőrzés (formátum, korlátok, címek). A hiányzó vagy ismétlődő azonosító és név pótlódik.
    public static func decode(_ data: Data) throws -> TableWorkbook {
        guard data.count <= TableLimits.maxBytes else { throw TableDocument.Problem.tooLarge }
        // Előbb a fejléc: a régi (1-es verziójú, munkalapok nélküli) fájl is „nem táblázat”, nem dekódolási hiba.
        struct Header: Decodable { var format: String?; var version: Int? }
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard header.format == "thinknodes-table", (header.version ?? 0) >= 2 else { throw TableDocument.Problem.invalidFormat }
        var book = try JSONDecoder().decode(TableWorkbook.self, from: data)
        guard !book.sheets.isEmpty else { throw TableDocument.Problem.invalidFormat }
        guard book.sheets.count <= TableLimits.maxSheets, book.cellCount <= TableLimits.maxBookCells else { throw TableDocument.Problem.tooLarge }
        if book.styles.isEmpty { book.styles = [CellStyle()] }
        var ids = Set<String>()
        let sheets = book.sheets
        book.sheets = []
        for var sheet in sheets {
            guard sheet.cells.count <= TableLimits.maxCells else { throw TableDocument.Problem.tooLarge }
            if sheet.id.isEmpty || ids.contains(sheet.id) { sheet.id = newSheetID() }
            ids.insert(sheet.id)
            sheet.name = validSheetName(sheet.name) && book.sheetIndex(sheet.name) == nil ? sheet.name : book.uniqueName(sheet.name)
            sheet.size.rows = min(max(sheet.size.rows, 1), TableLimits.maxRows)
            sheet.size.cols = min(max(sheet.size.cols, 1), TableLimits.maxCols)
            for key in sheet.cells.keys {
                guard let address = CellAddress(key), address.row < TableLimits.maxRows, address.col < TableLimits.maxCols else {
                    throw TableDocument.Problem.invalidAddress(key)
                }
                sheet.size.rows = max(sheet.size.rows, address.row + 1)
                sheet.size.cols = max(sheet.size.cols, address.col + 1)
            }
            book.sheets.append(sheet)
        }
        return book
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

/// Cellacím: 0-tól számolt sor és oszlop. Név: "A1", "AB12".
public struct CellAddress: Hashable, Sendable, Comparable {
    public var row: Int
    public var col: Int
    public init(row: Int, col: Int) { self.row = row; self.col = col }

    public init?(_ name: String) {
        var letters = 0, index = name.startIndex, sawLetter = false
        while index < name.endIndex, let ascii = name[index].asciiValue, (65...90).contains(ascii) || (97...122).contains(ascii) {
            letters = letters * 26 + Int((ascii & 0xDF) - 64)
            sawLetter = true
            index = name.index(after: index)
            if letters > 16384 { return nil }
        }
        guard sawLetter, let row = Int(name[index...]), row >= 1, name[index...].allSatisfy(\.isASCII), name[index...].first != "+" else { return nil }
        self.init(row: row - 1, col: letters - 1)
    }

    public var name: String { Self.columnName(col) + String(row + 1) }

    public static func columnName(_ col: Int) -> String {
        var n = col + 1, result = ""
        while n > 0 { let r = (n - 1) % 26; result = String(UnicodeScalar(UInt8(65 + r))) + result; n = (n - 1) / 26 }
        return result
    }

    public static func columnIndex(_ letters: String) -> Int? {
        var value = 0
        for character in letters.uppercased() {
            guard let ascii = character.asciiValue, (65...90).contains(ascii) else { return nil }
            value = value * 26 + Int(ascii - 64)
            if value > 16384 { return nil }
        }
        return value > 0 ? value - 1 : nil
    }

    public static func < (a: CellAddress, b: CellAddress) -> Bool { (a.row, a.col) < (b.row, b.col) }
}
