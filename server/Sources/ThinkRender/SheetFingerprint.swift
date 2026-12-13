import Foundation

// Szinkronellenőrzés (docs/szinkron-modositasok-plan.md, 8. fázis): a lap tartalmának ujjlenyomata. A sorszámlánc
// (`from` → `rev`) a kimaradt módosítást észreveszi; ez a kód a **tartalmi** eltérést fogja meg (hibás alkalmazás,
// hibás összefésülés): a kliens a nyugtázott lapjának kódját küldi, a szerver az azonos sorszámú lapéval veti össze.
//
// A kód objektumonként készül (doboz, vonal, a lap saját mezői, a rajzolási sorrend), a lapé ezek 32 bites összege:
// egy mentés után csak a megváltozott objektumok kódja számolódik újra. Az objektum kódja a vezetéken utazó JSON-alak
// (ahogy a módosításokban megy: rövid mezőnevek, minden példány teljes doboz) **kanonikus alakjának** FNV-1a kódja.
// Kanonikus alak: a kulcsok rendezve, a `null` értékű mezők kihagyva, a számok ezredre kerekítve egészként
// (⌊x · 1000 + 0,5⌋ – a Swift és a JS számformázása így nem számít), a szövegek feloldott (nem kódolt) tartalommal.
// A kliensoldali pár: Public/sheet-patch.js (`canonical`, `sheetPrint`); a közös esetek: Tests/Fixtures/sheet-print.json.

package struct SheetFingerprint: Sendable, Equatable {
    /// A lap sorszáma, amelyhez a kód tartozik.
    package private(set) var revision: Int
    private var nodes: [String: UInt32]
    private var edges: [String: UInt32]
    private var objects: UInt32 = 0
    private var header: UInt32
    private var order: UInt32

    /// A lap kódja.
    package var code: UInt32 { objects &+ header &+ order }

    package init(_ sheet: Worksheet) {
        let encoder = JSONEncoder()
        revision = sheet.revision
        nodes = [:]
        edges = [:]
        nodes.reserveCapacity(sheet.nodes.count)
        edges.reserveCapacity(sheet.edges.count)
        for node in sheet.nodes where nodes[node.id] == nil {
            let code = Self.code("n", node, encoder)
            nodes[node.id] = code
            objects &+= code
        }
        for edge in sheet.edges where edges[edge.id] == nil {
            let code = Self.code("e", edge, encoder)
            edges[edge.id] = code
            objects &+= code
        }
        header = Self.code("s", SheetHeader(sheet), encoder)
        order = Self.order(sheet)
    }

    /// A mentés különbségének átvezetése: `sheet` a módosítás utáni lap (a sorrendhez és a sorszámhoz).
    package mutating func apply(_ patch: WorksheetPatch, result sheet: Worksheet) {
        let encoder = JSONEncoder()
        // A sorrend kódja csak akkor számolódik újra, ha a sorrend változhatott (törlés, új objektum, átrendezés).
        var reordered = patch.nodeOrder != nil || patch.edgeOrder != nil
        for id in patch.removedNodes { if let old = nodes.removeValue(forKey: id) { objects &-= old; reordered = true } }
        for id in patch.removedEdges { if let old = edges.removeValue(forKey: id) { objects &-= old; reordered = true } }
        for node in patch.nodes {
            let code = Self.code("n", node, encoder)
            if let old = nodes.updateValue(code, forKey: node.id) { objects &-= old } else { reordered = true }
            objects &+= code
        }
        for edge in patch.edges {
            let code = Self.code("e", edge, encoder)
            if let old = edges.updateValue(code, forKey: edge.id) { objects &-= old } else { reordered = true }
            objects &+= code
        }
        if let changed = patch.sheet { header = Self.code("s", changed, encoder) }
        if reordered { order = Self.order(sheet) }
        revision = sheet.revision
    }

    /// Egy objektum kódja: a fajta betűje (`n` doboz, `e` vonal, `s` a lap mezői) és a kanonikus alak.
    package static func code<Value: Encodable>(_ kind: Character, _ value: Value, _ encoder: JSONEncoder = JSONEncoder()) -> UInt32 {
        guard let data = try? encoder.encode(value) else { return 0 }
        var bytes = Array(String(kind).utf8)
        bytes.append(contentsOf: canonical(data))
        return hash(bytes)
    }

    /// A rajzolási sorrend kódja: a dobozok, majd a vonalak azonosítói a tömb sorrendjében.
    package static func order(_ sheet: Worksheet) -> UInt32 {
        var bytes: [UInt8] = [UInt8(ascii: "o")]
        bytes.reserveCapacity((sheet.nodes.count + sheet.edges.count) * 12)
        var first = true
        for node in sheet.nodes {
            if !first { bytes.append(UInt8(ascii: ",")) }
            first = false
            bytes.append(contentsOf: node.id.utf8)
        }
        bytes.append(UInt8(ascii: "|"))
        first = true
        for edge in sheet.edges {
            if !first { bytes.append(UInt8(ascii: ",")) }
            first = false
            bytes.append(contentsOf: edge.id.utf8)
        }
        return hash(bytes)
    }

    /// FNV-1a, 32 bit.
    package static func hash(_ bytes: [UInt8]) -> UInt32 {
        var value: UInt32 = 2_166_136_261
        for byte in bytes {
            value ^= UInt32(byte)
            value = value &* 16_777_619
        }
        return value
    }

    /// Egy JSON-szöveg kanonikus alakja (UTF-8). Érvénytelen JSON-nál az addig elkészült rész.
    package static func canonical(_ json: Data) -> [UInt8] {
        var scanner = Scanner(bytes: Array(json))
        var out: [UInt8] = []
        out.reserveCapacity(json.count)
        if !scanner.value(&out) { out.append(contentsOf: "null".utf8) }
        return out
    }

    /// Egymenetes JSON-olvasó, amely közvetlenül a kanonikus alakot írja. A bemenet a JSONEncoder kimenete (érvényes JSON).
    private struct Scanner {
        let bytes: [UInt8]
        var index = 0

        mutating func skipSpace() {
            while index < bytes.count, bytes[index] == 0x20 || bytes[index] == 0x0A || bytes[index] == 0x0D || bytes[index] == 0x09 { index += 1 }
        }

        /// Egy érték kanonikus alakja az `out` végére; `false`, ha az érték `null` (a hívó dönt: mezőként kimarad).
        mutating func value(_ out: inout [UInt8]) -> Bool {
            skipSpace()
            guard index < bytes.count else { return false }
            switch bytes[index] {
            case UInt8(ascii: "{"):
                index += 1
                var members: [(key: [UInt8], value: [UInt8])] = []
                while true {
                    skipSpace()
                    guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { break }
                    var key: [UInt8] = []
                    string(&key)
                    skipSpace()
                    if index < bytes.count, bytes[index] == UInt8(ascii: ":") { index += 1 }
                    var item: [UInt8] = []
                    if value(&item) { members.append((key, item)) }
                    skipSpace()
                    if index < bytes.count, bytes[index] == UInt8(ascii: ",") { index += 1 } else { break }
                }
                skipSpace()
                if index < bytes.count, bytes[index] == UInt8(ascii: "}") { index += 1 }
                // A kulcsok a tartalmuk szerint rendezve (az idézőjelek nélkül: a JS a nyers kulcsokat rendezi).
                members.sort { $0.key.dropFirst().dropLast().lexicographicallyPrecedes($1.key.dropFirst().dropLast()) }
                out.append(UInt8(ascii: "{"))
                for (position, member) in members.enumerated() {
                    if position > 0 { out.append(UInt8(ascii: ",")) }
                    out.append(contentsOf: member.key)
                    out.append(UInt8(ascii: ":"))
                    out.append(contentsOf: member.value)
                }
                out.append(UInt8(ascii: "}"))
                return true
            case UInt8(ascii: "["):
                index += 1
                out.append(UInt8(ascii: "["))
                var count = 0
                while true {
                    skipSpace()
                    guard index < bytes.count, bytes[index] != UInt8(ascii: "]") else { break }
                    if count > 0 { out.append(UInt8(ascii: ",")) }
                    count += 1
                    // Tömbben a `null` a helyén marad (az elemek sorszáma számít).
                    if !value(&out) { out.append(contentsOf: "null".utf8) }
                    skipSpace()
                    if index < bytes.count, bytes[index] == UInt8(ascii: ",") { index += 1 } else { break }
                }
                skipSpace()
                if index < bytes.count, bytes[index] == UInt8(ascii: "]") { index += 1 }
                out.append(UInt8(ascii: "]"))
                return true
            case UInt8(ascii: "\""):
                string(&out)
                return true
            case UInt8(ascii: "t"):
                index += 4
                out.append(contentsOf: "true".utf8)
                return true
            case UInt8(ascii: "f"):
                index += 5
                out.append(contentsOf: "false".utf8)
                return true
            case UInt8(ascii: "n"):
                index += 4
                return false
            default:
                let start = index
                while index < bytes.count, "+-0123456789.eE".utf8.contains(bytes[index]) { index += 1 }
                guard index > start, let number = Double(String(decoding: bytes[start..<index], as: UTF8.self)) else {
                    if index == start { index += 1 }
                    return false
                }
                let scaled = (number * 1000 + 0.5).rounded(.down)
                if abs(scaled) < 9_007_199_254_740_992 { out.append(contentsOf: String(Int64(scaled)).utf8) }
                else { out.append(UInt8(ascii: "x")) }
                return true
            }
        }

        /// Szöveg: idézőjelek között a feloldott tartalom (a JSON-kódolás eltérései – `\/`, `é` – nem számítanak).
        mutating func string(_ out: inout [UInt8]) {
            out.append(UInt8(ascii: "\""))
            index += 1
            while index < bytes.count {
                let byte = bytes[index]
                index += 1
                if byte == UInt8(ascii: "\"") { break }
                guard byte == UInt8(ascii: "\\"), index < bytes.count else { out.append(byte); continue }
                let escape = bytes[index]
                index += 1
                switch escape {
                case UInt8(ascii: "n"): out.append(0x0A)
                case UInt8(ascii: "r"): out.append(0x0D)
                case UInt8(ascii: "t"): out.append(0x09)
                case UInt8(ascii: "b"): out.append(0x08)
                case UInt8(ascii: "f"): out.append(0x0C)
                case UInt8(ascii: "u"):
                    var scalar = hex4()
                    // Helyettesítő pár: a két fél együtt egy kódpont.
                    if (0xD800...0xDBFF).contains(scalar), index + 1 < bytes.count, bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u") {
                        let saved = index
                        index += 2
                        let low = hex4()
                        if (0xDC00...0xDFFF).contains(low) { scalar = 0x10000 + ((scalar - 0xD800) << 10) + (low - 0xDC00) }
                        else { index = saved }
                    }
                    out.append(contentsOf: String(Unicode.Scalar(scalar) ?? "\u{FFFD}").utf8)
                default: out.append(escape)   // \" \\ \/
                }
            }
            out.append(UInt8(ascii: "\""))
        }

        mutating func hex4() -> UInt32 {
            var value: UInt32 = 0
            for _ in 0..<4 where index < bytes.count {
                let byte = bytes[index]
                index += 1
                let digit: UInt32
                switch byte {
                case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = UInt32(byte - UInt8(ascii: "0"))
                case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = UInt32(byte - UInt8(ascii: "a")) + 10
                case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = UInt32(byte - UInt8(ascii: "A")) + 10
                default: digit = 0
                }
                value = value << 4 | digit
            }
            return value
        }
    }
}
