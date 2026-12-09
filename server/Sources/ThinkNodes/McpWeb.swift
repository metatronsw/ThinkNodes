import Foundation
import ThinkCore
import ThinkRender
import Vapor

// Az MCP fájl- és weboldal-eszközeinek segédei (docs/mcp-plan.md 4.): tömörítetlen ZIP az AI által írt weboldalhoz, a
// weboldal-doboz beállításai, a weboldal köthető elemeinek kigyűjtése.

/// Tömörítetlen (stored) ZIP a megadott fájlokból: az AI által szövegként adott weboldal így ugyanazon az ellenőrzött
/// úton jön létre, mint a feltöltött csomag (`importWebArchive`). A nevek UTF-8-ak (11-es jelzőbit).
enum McpZip {
    private static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 { value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
        return value
    }

    static func crc(_ data: Data) -> UInt32 {
        var value: UInt32 = 0xFFFF_FFFF
        for byte in data { value = table[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8) }
        return value ^ 0xFFFF_FFFF
    }

    static func archive(_ files: [(path: String, data: Data)]) -> Data {
        var body = Data(), directory = Data()
        func put(_ target: inout Data, _ value: UInt32, _ bytes: Int) {
            for shift in 0..<bytes { target.append(UInt8((value >> (8 * UInt32(shift))) & 0xFF)) }
        }
        for file in files {
            let name = Data(file.path.utf8), sum = crc(file.data), size = UInt32(file.data.count), offset = UInt32(body.count)
            // Közös fejlécrész: verzió, jelzők (UTF-8), módszer (0), idő, dátum (1980-01-01), CRC, méretek, névhossz, extra.
            var shared = Data()
            put(&shared, 20, 2); put(&shared, 0x0800, 2); put(&shared, 0, 2); put(&shared, 0, 2); put(&shared, 33, 2)
            put(&shared, sum, 4); put(&shared, size, 4); put(&shared, size, 4); put(&shared, UInt32(name.count), 2); put(&shared, 0, 2)
            put(&body, 0x0403_4B50, 4); body.append(shared); body.append(name); body.append(file.data)
            put(&directory, 0x0201_4B50, 4); put(&directory, 20, 2); directory.append(shared)
            put(&directory, 0, 2); put(&directory, 0, 2); put(&directory, 0, 2); put(&directory, 0, 4); put(&directory, offset, 4)
            directory.append(name)
        }
        var result = body
        result.append(directory)
        put(&result, 0x0605_4B50, 4); put(&result, 0, 2); put(&result, 0, 2)
        put(&result, UInt32(files.count), 2); put(&result, UInt32(files.count), 2)
        put(&result, UInt32(directory.count), 4); put(&result, UInt32(body.count), 4); put(&result, 0, 2)
        return result
    }
}

/// A weboldal-doboz beállításai (`place_web`, `upload_zip`).
struct McpWebBox {
    var mode = "live"
    var width = 480.0
    var height = 320.0
    /// Oldalnagyítás (0,25–2); nil: 1.
    var scale: Double?
    var page: String?
    var comment: String?

    init(mode: String? = nil, comment: String? = nil) {
        if let mode { self.mode = mode }
        self.comment = comment
    }

    init(arguments: [String: Any]) throws {
        if let raw = arguments["mode"], !(raw is NSNull) {
            guard let value = raw as? String, BoxStyle.webModes.contains(value) else { throw OutlineError("`mode` must be \"live\" or \"passive\".") }
            mode = value
        }
        func size(_ key: String, _ range: ClosedRange<Double>) throws -> Double? {
            guard let raw = arguments[key], !(raw is NSNull) else { return nil }
            guard let value = (raw as? NSNumber)?.doubleValue, range.contains(value) else {
                throw OutlineError("`\(key)` must be a number from \(Int(range.lowerBound)) to \(Int(range.upperBound)).")
            }
            return value.rounded()
        }
        if let value = try size("width", 64...Idea.webSide) { width = value }
        if let value = try size("height", 40...Idea.webSide) { height = value }
        guard width * height <= Idea.webArea else { throw OutlineError("A web page box may be up to 16000 long, but its area at most 4096 × 4096.") }
        if let zoom = try size("zoom", 25...200), zoom != 100 { scale = zoom / 100 }
        if let raw = arguments["page"] as? String, !raw.trimmingCharacters(in: .whitespaces).isEmpty {
            let value = raw.trimmingCharacters(in: .whitespaces)
            guard Idea.validWebPage(value) else { throw OutlineError("`page` must be a page inside the web page, like \"about.html\".") }
            page = value
        }
        if let raw = arguments["comment"] as? String {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { try Outline.checkCaption(value, at: "`comment`"); comment = value }
        }
    }

    func node(_ reference: String, in sheet: Worksheet) -> Idea {
        let name = (reference.split(separator: "/").last.map(String.init) ?? reference).replacingOccurrences(of: ".web", with: "")
        var node = Idea(id: UUID().uuidString.lowercased(), type: "preview", text: comment ?? name, position: McpWebBox.slot(sheet, width: width, height: height),
                        width: width, height: height, fill: "@2", textColor: "@1")
        node.link = NodeLink(kind: .web, target: reference)
        node.webView = mode == "passive" ? "plain" : "live"
        node.webScale = scale
        node.webPage = page
        node.normalizePreview()
        return node
    }

    /// Új doboz helye: a meglévő tartalomtól jobbra, a tetejéhez igazítva (üres lapon az origó).
    static func slot(_ sheet: Worksheet, width: Double, height: Double) -> Point {
        guard let right = sheet.nodes.map({ $0.position.x + $0.width / 2 }).max(), let top = sheet.nodes.map({ $0.position.y - $0.height / 2 }).min() else {
            return Point(x: 0, y: 0)
        }
        return Point(x: (right + 80 + width / 2).rounded(), y: (top + height / 2).rounded())
    }
}

enum McpWeb {
    /// A .web mappa neve az AI által adott névből, ugyanúgy, ahogy a feltöltés képzi (`WebArchive.folderName`): betű,
    /// szám, `_` és `-`; így ugyanaz a név másodszorra a meglévő oldalt találja meg.
    static func name(_ raw: String) -> String {
        var stem = raw.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        while stem.count > 4 && stem.lowercased().hasSuffix(".web") { stem = String(stem.dropLast(4)) }
        var result = ""
        for scalar in stem.unicodeScalars {
            let allowed = CharacterSet.letters.union(.decimalDigits).union(.nonBaseCharacters).contains(scalar) || scalar == "_" || scalar == "-"
            result.unicodeScalars.append(allowed ? scalar : "_")
        }
        while result.contains("__") { result = result.replacingOccurrences(of: "__", with: "_") }
        return String(result.trimmingCharacters(in: CharacterSet(charactersIn: "_-")).prefix(80))
    }

    /// Fájl útvonala a weboldalon belül (szegmensek), ellenőrizve.
    static func segments(_ raw: String, at place: String) throws -> [String] {
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        let valid = !parts.isEmpty && parts.count <= 6 && parts.allSatisfy { part in
            !part.isEmpty && part.utf8.count <= 120 && !part.hasPrefix(".") && !part.contains("\\") && !part.contains(":")
                && !part.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) && (part as NSString).pathExtension.lowercased() != "thnode"
        }
        guard valid, parts.last.map({ !($0 as NSString).pathExtension.isEmpty }) == true else {
            throw OutlineError("\(place): a file path inside the web page, like \"index.html\" or \"css/main.css\" (at most 6 levels, no hidden files).")
        }
        return parts.map(\.precomposedStringWithCanonicalMapping)
    }

    /// A HTML köthető elemei választóként: `#id` és `[data-anchor="név"]` (a szerkesztő is ezeket részesíti előnyben).
    static func elements(in html: String, limit: Int = 150) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: #"\s(id|data-anchor)\s*=\s*(?:"([^"<>]{1,80})"|'([^'<>]{1,80})')"#, options: [.caseInsensitive]) else { return [] }
        var seen: Set<String> = [], result: [String] = []
        let text = html as NSString
        for match in pattern.matches(in: html, range: NSRange(location: 0, length: text.length)) {
            let kind = text.substring(with: match.range(at: 1)).lowercased()
            let range = match.range(at: 2).location != NSNotFound ? match.range(at: 2) : match.range(at: 3)
            let value = text.substring(with: range)
            let selector = kind == "id" ? "#" + value : "[data-anchor=\"" + value + "\"]"
            guard !value.contains(" ") || kind != "id", ConnectionTarget.validAnchor(selector), seen.insert(selector).inserted else { continue }
            result.append(selector)
            if result.count >= limit { break }
        }
        return result
    }
}
