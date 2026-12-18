import Foundation

// A SUM / AVERAGE / MIN / MAX / COUNT / ROUND / IF utáni függvények (docs/tabla-fuggvenyek-plan.md, numbers-functions.csv).
// JS párja: Public/table/table-engine.js (`extended`); a kettő viselkedése egyezzen (Tests/TableFixtures/formulas.json).

extension TableEngine {
    /// A motor által ismert függvények (a szerkesztő listája: table-formula.js `functions`).
    public static let functionNames: Set<String> = [
        "SUM", "AVERAGE", "MIN", "MAX", "COUNT", "ROUND", "IF",
        "AND", "OR", "NOT", "IFERROR", "ISBLANK", "ISNUMBER", "ISTEXT", "ISERROR",
        "ROUNDUP", "ROUNDDOWN", "ABS", "INT", "MOD",
        "COUNTA", "CONCATENATE", "CONCAT",
        "SUMIF", "COUNTIF", "AVERAGEIF", "SUMIFS", "COUNTIFS", "AVERAGEIFS", "MAXIFS", "MINIFS",
        "VLOOKUP", "HLOOKUP", "INDEX", "MATCH", "XLOOKUP",
        "LEFT", "RIGHT", "MID", "LEN", "TRIM", "UPPER", "LOWER",
        "YEAR", "MONTH", "DAY",
    ]

    static func extended(_ name: String, _ args: [FormulaExpr], _ context: Context) -> Value {
        switch name {
        // MARK: Logikai és információs
        case "AND", "OR":
            guard !args.isEmpty else { return .error("#VALUE!") }
            var seen = false, result = name == "AND"
            for argument in args {
                var flags: [Bool] = []
                switch asRange(argument, context) {
                case .range(let values):
                    for value in values {
                        switch value {
                        case .error: return value
                        case .bool(let flag): flags.append(flag)
                        case .number(let n): flags.append(n != 0)
                        case .text, .empty: break
                        }
                    }
                case .scalar(let value):
                    if value == .empty { continue }
                    let truth = truthValue(value)
                    guard case .bool(let flag) = truth else { return truth }
                    flags.append(flag)
                }
                for flag in flags {
                    seen = true
                    if name == "AND" { result = result && flag } else { result = result || flag }
                }
            }
            return seen ? .bool(result) : .error("#VALUE!")
        case "NOT":
            guard args.count == 1 else { return .error("#VALUE!") }
            let truth = truthValue(scalar(args[0], context))
            guard case .bool(let flag) = truth else { return truth }
            return .bool(!flag)
        case "IFERROR":
            guard args.count == 2 else { return .error("#VALUE!") }
            let value = scalar(args[0], context)
            if case .error = value { return orZero(scalar(args[1], context)) }
            return orZero(value)
        case "ISBLANK", "ISNUMBER", "ISTEXT", "ISERROR":
            guard args.count == 1 else { return .error("#VALUE!") }
            let value = scalar(args[0], context)
            switch name {
            case "ISBLANK": return .bool(value == .empty)
            case "ISNUMBER": if case .number = value { return .bool(true) }; return .bool(false)
            case "ISTEXT": return .bool(value.isText)
            default: if case .error = value { return .bool(true) }; return .bool(false)
            }

        // MARK: Számok
        case "ROUNDUP", "ROUNDDOWN":
            guard (1...2).contains(args.count) else { return .error("#VALUE!") }
            let value = number(scalar(args[0], context))
            guard case .number(let x) = value else { return value }
            var digits = 0
            if args.count == 2 {
                let d = number(scalar(args[1], context))
                guard case .number(let n) = d else { return d }
                guard n.isFinite else { return .error("#NUM!") }
                digits = Int(max(-308, min(308, n < 0 ? -floor(-n) : floor(n))))
            }
            return checked(roundToward(x, digits, up: name == "ROUNDUP"))
        case "ABS", "INT":
            guard args.count == 1 else { return .error("#VALUE!") }
            let value = number(scalar(args[0], context))
            guard case .number(let x) = value else { return value }
            return checked(name == "ABS" ? abs(x) : floor(x))
        case "MOD":
            guard args.count == 2 else { return .error("#VALUE!") }
            let a = number(scalar(args[0], context)), b = number(scalar(args[1], context))
            guard case .number(let n) = a else { return a }
            guard case .number(let d) = b else { return b }
            if d == 0 { return .error("#DIV/0!") }
            return checked(n - d * floor(n / d))

        // MARK: Darabszám, összefűzés
        case "COUNTA":
            guard !args.isEmpty else { return .error("#VALUE!") }
            var count = 0
            for argument in args {
                switch asRange(argument, context) {
                case .range(let values): count += values.filter { $0 != .empty }.count
                case .scalar: count += 1
                }
            }
            return .number(Double(count))
        case "CONCATENATE", "CONCAT":
            guard !args.isEmpty else { return .error("#VALUE!") }
            var result = ""
            for argument in args {
                let values: [Value]
                switch evaluate(argument, context) {
                case .range(let items):
                    guard name == "CONCAT" else { return .error("#VALUE!") }
                    values = items
                case .scalar(let value): values = [value]
                }
                for value in values {
                    guard case .text(let piece) = text(value) else { return value }
                    result += piece
                }
            }
            return .text(result)

        // MARK: Feltételes összesítés
        case "COUNTIF", "SUMIF", "AVERAGEIF":
            let count = name == "COUNTIF"
            guard count ? args.count == 2 : (2...3).contains(args.count) else { return .error("#VALUE!") }
            guard let range = area(args[0], context) else { return .error("#VALUE!") }
            guard let criterion = criterion(args[1], context) else { return .error("#VALUE!") }
            var target = range
            if args.count == 3 {
                guard let given = area(args[2], context) else { return .error("#VALUE!") }
                target = given.resized(rows: range.rows, cols: range.cols)
            }
            var cells: [(Int, Int)] = []
            for r in 0..<range.rows { for c in 0..<range.cols where criterion.matches(range.value(r, c, context)) { cells.append((r, c)) } }
            if count { return .number(Double(cells.count)) }
            return aggregate(name == "SUMIF" ? "SUM" : "AVERAGE", cells.map { target.value($0.0, $0.1, context) })
        case "COUNTIFS", "SUMIFS", "AVERAGEIFS", "MAXIFS", "MINIFS":
            let count = name == "COUNTIFS"
            let offset = count ? 0 : 1
            guard args.count >= 2 + offset, (args.count - offset) % 2 == 0 else { return .error("#VALUE!") }
            var target: Area?
            if !count {
                guard let given = area(args[0], context) else { return .error("#VALUE!") }
                target = given
            }
            var pairs: [(Area, Criterion)] = []
            for index in stride(from: offset, to: args.count, by: 2) {
                guard let range = area(args[index], context), let criterion = criterion(args[index + 1], context) else { return .error("#VALUE!") }
                pairs.append((range, criterion))
            }
            let rows = pairs[0].0.rows, cols = pairs[0].0.cols
            guard pairs.allSatisfy({ $0.0.rows == rows && $0.0.cols == cols }),
                  target.map({ $0.rows == rows && $0.cols == cols }) ?? true else { return .error("#VALUE!") }
            var values: [Value] = [], matched = 0
            for r in 0..<rows {
                for c in 0..<cols where pairs.allSatisfy({ $0.1.matches($0.0.value(r, c, context)) }) {
                    matched += 1
                    if let target { values.append(target.value(r, c, context)) }
                }
            }
            switch name {
            case "COUNTIFS": return .number(Double(matched))
            case "SUMIFS": return aggregate("SUM", values)
            case "AVERAGEIFS": return aggregate("AVERAGE", values)
            case "MAXIFS": return aggregate("MAX", values)
            default: return aggregate("MIN", values)
            }

        // MARK: Keresés
        case "VLOOKUP", "HLOOKUP":
            guard (3...4).contains(args.count) else { return .error("#VALUE!") }
            let key = scalar(args[0], context)
            if case .error = key { return key }
            guard let table = area(args[1], context) else { return .error("#VALUE!") }
            let indexValue = number(scalar(args[2], context))
            guard case .number(let n) = indexValue else { return indexValue }
            let index = Int(max(-1, min(1e9, n.rounded(.towardZero))))
            let vertical = name == "VLOOKUP"
            if index < 1 { return .error("#VALUE!") }
            if index > (vertical ? table.cols : table.rows) { return .error("#REF!") }
            var approximate = true
            if args.count == 4 {
                let flag = truthValue(scalar(args[3], context))
                guard case .bool(let b) = flag else { return flag }
                approximate = b
            }
            let keys = (0..<(vertical ? table.rows : table.cols)).map { vertical ? table.value($0, 0, context) : table.value(0, $0, context) }
            guard let found = approximate ? sortedPosition(key, keys, descending: false) : exactPosition(key, keys, wildcards: true) else { return .error("#N/A") }
            return orZero(vertical ? table.value(found, index - 1, context) : table.value(index - 1, found, context))
        case "INDEX":
            guard (2...3).contains(args.count) else { return .error("#VALUE!") }
            guard let table = area(args[0], context) else { return .error("#VALUE!") }
            var indices: [Int] = []
            for argument in args.dropFirst() {
                let value = number(scalar(argument, context))
                guard case .number(let n) = value else { return value }
                indices.append(Int(max(-1, min(1e9, n.rounded(.towardZero)))))
            }
            var row = indices[0], col = indices.count > 1 ? indices[1] : 0
            if indices.count == 1 && table.rows == 1 { (row, col) = (1, indices[0]) }
            if row < 0 || col < 0 { return .error("#VALUE!") }
            if row == 0 { guard table.rows == 1 else { return .error("#VALUE!") }; row = 1 }
            if col == 0 { guard table.cols == 1 else { return .error("#VALUE!") }; col = 1 }
            if row > table.rows || col > table.cols { return .error("#REF!") }
            return orZero(table.value(row - 1, col - 1, context))
        case "MATCH":
            guard (2...3).contains(args.count) else { return .error("#VALUE!") }
            let key = scalar(args[0], context)
            if case .error = key { return key }
            guard let list = area(args[1], context) else { return .error("#VALUE!") }
            guard list.rows == 1 || list.cols == 1 else { return .error("#N/A") }
            var mode = 1.0
            if args.count == 3 {
                let value = number(scalar(args[2], context))
                guard case .number(let n) = value else { return value }
                mode = n
            }
            let values = list.linear(context)
            let found = mode == 0 ? exactPosition(key, values, wildcards: true) : sortedPosition(key, values, descending: mode < 0)
            return found.map { .number(Double($0 + 1)) } ?? .error("#N/A")
        case "XLOOKUP":
            guard (3...6).contains(args.count) else { return .error("#VALUE!") }
            let key = scalar(args[0], context)
            if case .error = key { return key }
            guard let list = area(args[1], context), let results = area(args[2], context) else { return .error("#VALUE!") }
            guard list.rows == 1 || list.cols == 1 else { return .error("#VALUE!") }
            let vertical = list.cols == 1
            guard vertical ? (results.rows == list.rows && results.cols == 1) : (results.cols == list.cols && results.rows == 1) else { return .error("#VALUE!") }
            var modes = [0, 1]
            for (offset, argument) in args.dropFirst(4).enumerated() {
                let value = number(scalar(argument, context))
                guard case .number(let n) = value else { return value }
                modes[offset] = Int(max(-9, min(9, n.rounded(.towardZero))))
            }
            guard [-1, 0, 1, 2].contains(modes[0]), [-2, -1, 1, 2].contains(modes[1]) else { return .error("#VALUE!") }
            let values = list.linear(context)
            let order = modes[1] < 0 ? Array(values.indices.reversed()) : Array(values.indices)
            if let found = nearestPosition(key, values, order: order, mode: modes[0]) {
                return orZero(vertical ? results.value(found, 0, context) : results.value(0, found, context))
            }
            return args.count >= 4 ? orZero(scalar(args[3], context)) : .error("#N/A")

        // MARK: Szöveg
        case "LEFT", "RIGHT":
            guard (1...2).contains(args.count) else { return .error("#VALUE!") }
            let source = text(scalar(args[0], context))
            guard case .text(let string) = source else { return source }
            var count = 1
            if args.count == 2 {
                let value = number(scalar(args[1], context))
                guard case .number(let n) = value else { return value }
                guard n >= 0 else { return .error("#VALUE!") }
                count = Int(min(1e9, n.rounded(.towardZero)))
            }
            let scalars = Array(string.unicodeScalars)
            let piece = name == "LEFT" ? scalars.prefix(count) : scalars.suffix(count)
            return .text(String(String.UnicodeScalarView(piece)))
        case "MID":
            guard args.count == 3 else { return .error("#VALUE!") }
            let source = text(scalar(args[0], context))
            guard case .text(let string) = source else { return source }
            let a = number(scalar(args[1], context)), b = number(scalar(args[2], context))
            guard case .number(let start) = a else { return a }
            guard case .number(let length) = b else { return b }
            guard start >= 1, length >= 0 else { return .error("#VALUE!") }
            let scalars = Array(string.unicodeScalars)
            let from = Int(min(1e9, start.rounded(.towardZero))) - 1
            guard from < scalars.count else { return .text("") }
            let to = min(scalars.count, from + Int(min(1e9, length.rounded(.towardZero))))
            return .text(String(String.UnicodeScalarView(scalars[from..<to])))
        case "LEN", "TRIM", "UPPER", "LOWER":
            guard args.count == 1 else { return .error("#VALUE!") }
            let source = text(scalar(args[0], context))
            guard case .text(let string) = source else { return source }
            switch name {
            case "LEN": return .number(Double(string.unicodeScalars.count))
            case "TRIM": return .text(string.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " "))
            case "UPPER": return .text(string.uppercased())
            default: return .text(string.lowercased())
            }

        // MARK: Dátum
        case "YEAR", "MONTH", "DAY":
            guard args.count == 1 else { return .error("#VALUE!") }
            let value = number(scalar(args[0], context))
            guard case .number(let serial) = value else { return value }
            guard serial.isFinite, TableFormat.dateRange.contains(serial.rounded(.down)) else { return .error("#NUM!") }
            let (y, m, d) = TableFormat.civilFromDays(Int(serial.rounded(.down)) - TableFormat.epochOffset)
            return .number(Double(name == "YEAR" ? y : name == "MONTH" ? m : d))

        default:
            return .error("#NAME?")
        }
    }

    // MARK: Segédek

    /// Üres eredmény → 0 (a cella nem lehet üres, ha képlet van benne).
    static func orZero(_ value: Value) -> Value { value == .empty ? .number(0) : value }

    /// Logikai érték: szám ≠ 0, „TRUE” / „FALSE” (és a kiírt IGAZ / HAMIS), üres → hamis; más szöveg #VALUE!.
    static func truthValue(_ value: Value) -> Value {
        switch value {
        case .error, .bool: return value
        case .empty: return .bool(false)
        case .number(let n): return .bool(n != 0)
        case .text(let t):
            switch t.uppercased() {
            case "TRUE", "IGAZ": return .bool(true)
            case "FALSE", "HAMIS": return .bool(false)
            default: return .error("#VALUE!")
            }
        }
    }

    /// Cellahivatkozás argumentumként: egycellás tartomány (Excel).
    static func asRange(_ argument: FormulaExpr, _ context: Context) -> Argument {
        let evaluated = evaluate(argument, context)
        if case .ref = argument, case .scalar(let value) = evaluated { return .range([value]) }
        return evaluated
    }

    /// SUM / AVERAGE / MAX / MIN a tartomány számain (a szöveg és a logikai érték kimarad, a hiba továbbmegy).
    static func aggregate(_ kind: String, _ values: [Value]) -> Value {
        var numbers: [Double] = []
        for value in values {
            if case .error = value { return value }
            if case .number(let n) = value { numbers.append(n) }
        }
        switch kind {
        case "SUM": return checked(numbers.reduce(0, +))
        case "AVERAGE": return numbers.isEmpty ? .error("#DIV/0!") : checked(numbers.reduce(0, +) / Double(numbers.count))
        case "MAX": return .number(numbers.max() ?? 0)
        default: return .number(numbers.min() ?? 0)
        }
    }

    /// Kerekítés felfelé (nullától el) vagy lefelé (nulla felé). Az egészhez 15 értékes jegyen belül közeli érték az
    /// egész (Excel: `ROUNDUP(0,1+0,2; 1)` = 0,3, nem 0,4).
    static func roundToward(_ value: Double, _ digits: Int, up: Bool) -> Double {
        guard value.isFinite else { return value }
        let factor = pow(10.0, Double(abs(digits)))
        let scaled = digits >= 0 ? abs(value) * factor : abs(value) / factor
        guard scaled < 4503599627370496 else { return value }  // 2^52 fölött már egész
        let nearest = scaled.rounded()
        let whole = approximatelyEqual(scaled, nearest) ? nearest : up ? scaled.rounded(.up) : scaled.rounded(.down)
        let result = digits >= 0 ? whole / factor : whole * factor
        return value < 0 ? -result : result
    }

    // MARK: Terület (sor × oszlop)

    /// Tartomány sorokra és oszlopokra bontva (a keresőfüggvényeknek és a feltételes összesítésnek). `limit`: csak az
    /// eredeti, képletben álló terület cellái olvashatók (a függőségkövetés csak ezeket látja), a többi üres.
    struct Area {
        var table: String?
        var row: Int, col: Int, rows: Int, cols: Int
        var limitRows: Int, limitCols: Int

        func value(_ r: Int, _ c: Int, _ context: Context) -> Value {
            guard r < limitRows, c < limitCols else { return .empty }
            return context.lookup(FormulaRef(table: table, row: row + r, col: col + c), row: row + r)
        }

        func linear(_ context: Context) -> [Value] {
            rows == 1 ? (0..<cols).map { value(0, $0, context) } : (0..<rows).map { value($0, 0, context) }
        }

        /// Az összegzendő terület a feltétel területének méretére igazítva, a bal felső sarkától (Excel SUMIF).
        func resized(rows newRows: Int, cols newCols: Int) -> Area {
            Area(table: table, row: row, col: col, rows: newRows, cols: newCols, limitRows: min(rows, newRows), limitCols: min(cols, newCols))
        }
    }

    static func area(_ expr: FormulaExpr, _ context: Context) -> Area? {
        switch expr {
        case .ref(let ref):
            return Area(table: ref.table, row: ref.row ?? 0, col: ref.col, rows: 1, cols: 1, limitRows: 1, limitCols: 1)
        case .range(let a, let b):
            let size: TableSize
            if let table = a.table {
                guard let bounds = context.resolver?.bounds(table: table) else { return nil }
                size = bounds
            } else { size = context.document.size }
            let c0 = min(a.col, b.col), c1 = min(max(a.col, b.col), size.cols - 1)
            let r0 = min(a.row ?? 0, b.row ?? 0)
            let r1 = a.row == nil ? size.rows - 1 : min(max(a.row!, b.row!), size.rows - 1)
            let rows = max(0, r1 - r0 + 1), cols = max(0, c1 - c0 + 1)
            return Area(table: a.table, row: r0, col: c0, rows: rows, cols: cols, limitRows: rows, limitCols: cols)
        default:
            return nil
        }
    }

    // MARK: Feltétel (COUNTIF, SUMIF, …)

    /// `">5"`, `"<>alma"`, `"al*"`, `""` (üres), szám, logikai érték. Üres feltételcella: 0 (Excel).
    enum Criterion {
        case number(String, Double)
        case bool(String, Bool)
        case text(String, String)
        case blank(Bool)
        case error(String)

        func matches(_ value: Value) -> Bool {
            switch self {
            case .blank(let wanted):
                let empty = value == .empty || value == .text("")
                return empty == wanted
            case .error(let code):
                return value == .error(code)
            case .number(let op, let n):
                if op == "<>" { return !Criterion.number("=", n).matches(value) }
                switch value {
                case .number(let x): return holds(op, approximatelyEqual(x, n) ? 0 : x < n ? -1 : 1)
                case .text where op == "=": if case .number(let x) = TableEngine.number(value) { return approximatelyEqual(x, n) }; return false
                default: return false
                }
            case .bool(let op, let flag):
                if op == "<>" { return !Criterion.bool("=", flag).matches(value) }
                guard case .bool(let x) = value else { return false }
                return holds(op, x == flag ? 0 : !x ? -1 : 1)
            case .text(let op, let pattern):
                if op == "<>" { return !Criterion.text("=", pattern).matches(value) }
                guard case .text(let string) = value else { return false }
                if op == "=" { return wildcardMatch(pattern, string.lowercased()) }
                let s = string.lowercased()
                return holds(op, s < pattern ? -1 : s > pattern ? 1 : 0)
            }
        }

        func holds(_ op: String, _ order: Int) -> Bool {
            switch op {
            case "<": return order < 0
            case ">": return order > 0
            case "<=": return order <= 0
            case ">=": return order >= 0
            default: return order == 0
            }
        }
    }

    static func criterion(_ expr: FormulaExpr, _ context: Context) -> Criterion? {
        guard case .scalar(let value) = evaluate(expr, context) else { return nil }
        switch value {
        case .empty: return .number("=", 0)
        case .number(let n): return .number("=", n)
        case .bool(let flag): return .bool("=", flag)
        case .error(let code): return .error(code)
        case .text(let string):
            var op = "=", rest = Substring(string)
            for candidate in ["<=", ">=", "<>", "<", ">", "="] where rest.hasPrefix(candidate) {
                op = candidate; rest = rest.dropFirst(candidate.count); break
            }
            let operand = String(rest)
            if operand.isEmpty {
                if op == "=" { return .blank(true) }
                if op == "<>" { return .blank(false) }
                return .text(op, "")
            }
            if case .number(let n) = number(.text(operand)) { return .number(op, n) }
            switch operand.uppercased() {
            case "TRUE", "IGAZ": return .bool(op, true)
            case "FALSE", "HAMIS": return .bool(op, false)
            default: return .text(op, operand.lowercased())
            }
        }
    }

    /// Helyettesítő karakterek: `*` (bármennyi), `?` (egy), `~` (a következő jel betű szerint). Unicode-skalárokon,
    /// mint a JS `Array.from`.
    static func wildcardMatch(_ pattern: String, _ text: String) -> Bool {
        enum Token: Equatable { case any, one, char(Unicode.Scalar) }
        var tokens: [Token] = []
        var escaped = false
        for scalar in pattern.unicodeScalars {
            if escaped { tokens.append(.char(scalar)); escaped = false; continue }
            switch scalar {
            case "~": escaped = true
            case "*": tokens.append(.any)
            case "?": tokens.append(.one)
            default: tokens.append(.char(scalar))
            }
        }
        if escaped { tokens.append(.char("~")) }
        let chars = Array(text.unicodeScalars)
        var t = 0, c = 0, star = -1, mark = 0
        while c < chars.count {
            if t < tokens.count, tokens[t] == .one || tokens[t] == .char(chars[c]) { t += 1; c += 1 }
            else if t < tokens.count, tokens[t] == .any { star = t; mark = c; t += 1 }
            else if star >= 0 { t = star + 1; mark += 1; c = mark }
            else { return false }
        }
        while t < tokens.count, tokens[t] == .any { t += 1 }
        return t == tokens.count
    }

    // MARK: Keresés segédei

    /// Pontos egyezés: szám a számmal, szöveg a szöveggel (kis- és nagybetű nem számít, helyettesítő karakterrel), logikai a logikaival.
    static func equalsKey(_ key: Value, _ value: Value, wildcards: Bool) -> Bool {
        switch (key, value) {
        case (.number(let a), .number(let b)): return approximatelyEqual(a, b)
        case (.empty, .number(let b)): return b == 0
        case (.text(let a), .text(let b)): return wildcards ? wildcardMatch(a.lowercased(), b.lowercased()) : a.lowercased() == b.lowercased()
        case (.bool(let a), .bool(let b)): return a == b
        default: return false
        }
    }

    static func exactPosition(_ key: Value, _ values: [Value], wildcards: Bool) -> Int? {
        values.firstIndex { equalsKey(key, $0, wildcards: wildcards) }
    }

    static func sameKind(_ a: Value, _ b: Value) -> Bool {
        switch (a, b) {
        case (.number, .number), (.empty, .number), (.text, .text), (.bool, .bool): return true
        default: return false
        }
    }

    /// Rendezett lista közelítő keresése (VLOOKUP / MATCH 1: a legnagyobb, ami ≤; MATCH -1: a legkisebb, ami ≥). Csak az
    /// azonos fajtájú értékek számítanak; az első „túllépő” érték megállítja a keresést.
    static func sortedPosition(_ key: Value, _ values: [Value], descending: Bool) -> Int? {
        var found: Int?
        for (index, value) in values.enumerated() where sameKind(key, value) {
            let order = compare(value, key)
            if descending ? order >= 0 : order <= 0 { found = index } else { break }
        }
        return found
    }

    /// XLOOKUP: 0 pontos, 2 helyettesítő karakteres, -1 pontos vagy a következő kisebb, 1 pontos vagy a következő nagyobb.
    static func nearestPosition(_ key: Value, _ values: [Value], order: [Int], mode: Int) -> Int? {
        if let exact = order.first(where: { equalsKey(key, values[$0], wildcards: mode == 2) }) { return exact }
        guard mode == -1 || mode == 1 else { return nil }
        var best: Int?
        for index in order where sameKind(key, values[index]) {
            let side = compare(values[index], key)
            guard mode == -1 ? side < 0 : side > 0 else { continue }
            if let current = best {
                let better = compare(values[index], values[current])
                if mode == -1 ? better > 0 : better < 0 { best = index }
            } else { best = index }
        }
        return best
    }
}
