import Foundation

/// Jelölések a szövegben:
/// - `#címke`: betűvel kezdődik, utána betű, szám, `_`, `-` (legfeljebb 64 karakter); kis- és nagybetű nem számít.
/// - `#12`: hivatkozás a 12-es ticketre.
/// - `@név`: felhasználó vagy csoport (betű, szám, kötőjel).
/// - `@/lap/allap`: munkalap a projektben (`@/` a gyökérlap); utána `#doboz` vagy `@x,y` / `@x,y,nagyítás` állhat.
///   A szóközös nevek százalékos kódolással írhatók (`@/Új%20lap`).
/// Kódrészletben (`` `…` ``, ```` ``` ```` blokk) nincs jelölés; szó, cím vagy e-mail-cím belsejében sem (`a@b.hu`, `lap#x`).
public enum TrackText {
    public struct Parsed: Equatable, Sendable {
        public var tags: [String] = []
        public var mentions: [String] = []
        public var links: [TrackLink] = []
        public var refs: [Int] = []
    }

    public static let tagLimit = 64
    public static let nameLimit = 64

    /// A címke tárolt alakja (`#` nélkül, kisbetűvel), vagy nil, ha nem érvényes.
    public static func normalizedTag(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        value = value.lowercased()
        guard let first = value.first, first.isLetter, value.count <= tagLimit,
              value.allSatisfy(isTagCharacter) else { return nil }
        return value
    }

    /// Felhasználó- vagy csoportnév: betű, szám, kötőjel; legfeljebb 64 karakter.
    public static func isValidName(_ value: String) -> Bool {
        !value.isEmpty && value.count <= nameLimit && value.unicodeScalars.allSatisfy(isNameScalar)
    }

    /// `known`: az elfogadott nevek (felhasználók és csoportok); nil = minden név.
    public static func parse(_ text: String, known: Set<String>? = nil) -> Parsed {
        let chars = Array(maskedCode(text))
        var result = Parsed()
        var tags = Set<String>(), mentions = Set<String>(), links = Set<TrackLink>(), refs = Set<Int>()
        var i = 0
        func boundary(_ index: Int) -> Bool {
            guard index > 0 else { return true }
            let previous = chars[index - 1]
            return !(previous.isLetter || previous.isNumber || "_-./@:&#".contains(previous))
        }
        while i < chars.count {
            let c = chars[i]
            if c == "#", boundary(i), i + 1 < chars.count {
                var j = i + 1
                if chars[j].isASCII && chars[j].isNumber {
                    while j < chars.count, chars[j].isASCII, chars[j].isNumber { j += 1 }
                    if j == chars.count || !(chars[j].isLetter || chars[j] == "_"), let number = Int(String(chars[(i + 1)..<j])),
                       number > 0, refs.insert(number).inserted { result.refs.append(number) }
                    i = j
                    continue
                }
                if chars[j].isLetter {
                    while j < chars.count, isTagCharacter(chars[j]) { j += 1 }
                    var end = j
                    while end > i + 1, chars[end - 1] == "-" || chars[end - 1] == "_" { end -= 1 }
                    if let tag = normalizedTag(String(chars[(i + 1)..<end])), tags.count < 50, tags.insert(tag).inserted {
                        result.tags.append(tag)
                    }
                    i = j
                    continue
                }
            } else if c == "@", boundary(i), i + 1 < chars.count {
                if chars[i + 1] == "/" {
                    let (link, next) = parseLink(chars, from: i + 1)
                    if let link, links.count < 100, links.insert(link).inserted { result.links.append(link) }
                    i = max(next, i + 1)
                    continue
                }
                var j = i + 1
                while j < chars.count, chars[j].unicodeScalars.count == 1, isNameScalar(chars[j].unicodeScalars.first!) { j += 1 }
                var end = j
                while end > i + 1, chars[end - 1] == "-" { end -= 1 }
                let name = String(chars[(i + 1)..<end])
                if isValidName(name), known?.contains(name) ?? true, mentions.count < 100, mentions.insert(name).inserted {
                    result.mentions.append(name)
                }
                i = max(j, i + 1)
                continue
            }
            i += 1
        }
        return result
    }

    /// Munkalap-hivatkozás szöveges alakja (a felület ezt szúrja be).
    public static func format(_ link: TrackLink) -> String {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "#@()[]<>\"'`"))
        var value = "@/" + link.sheet.split(separator: "/").map {
            String($0).addingPercentEncoding(withAllowedCharacters: allowed) ?? String($0)
        }.joined(separator: "/")
        if let node = link.node { value += "#" + node }
        else if let x = link.x, let y = link.y {
            value += "@" + number(x) + "," + number(y) + (link.zoom.map { "," + number($0) } ?? "")
        }
        return value
    }

    // MARK: - Belső

    static func isTagCharacter(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" || c == "-" }

    /// A `@from` említések cseréje `@to`-ra (csoport átnevezése): csak a `parse` szerinti önálló említés (szóhatáron
    /// kezdődik, utána nem folytatódik névkarakterrel); kódrészletben (`maskedCode`) nem.
    public static func renamingMention(_ text: String, from: String, to: String) -> String {
        guard text.contains("@" + from) else { return text }
        let chars = Array(text), masked = Array(maskedCode(text)), needle = Array("@" + from)
        guard masked.count == chars.count else { return text }
        var result = "", i = 0
        while i < chars.count {
            let previous: Character? = i > 0 ? masked[i - 1] : nil
            let starts = masked[i] == "@" && (previous.map { !($0.isLetter || $0.isNumber || "_-./@:&#".contains($0)) } ?? true)
            if starts, i + needle.count <= chars.count, Array(chars[i..<(i + needle.count)]) == needle {
                let after = i + needle.count
                let continues = after < chars.count && chars[after].unicodeScalars.count == 1 && isNameScalar(chars[after].unicodeScalars.first!)
                    && !(chars[after] == "-" && !(after + 1 < chars.count && chars[after + 1].unicodeScalars.count == 1 && isNameScalar(chars[after + 1].unicodeScalars.first!)))
                if !continues { result += "@" + to; i = after; continue }
            }
            result.append(chars[i]); i += 1
        }
        return result
    }

    /// Munkalap-hivatkozások átírása lap vagy mappa átnevezésekor / áthelyezésekor (döntés: 2026-12-07): a `from` útvonalú
    /// lapra (vagy a `from` mappára és a benne lévőkre) mutató `@/…` hivatkozások útvonala `to` lesz; a doboz (`#doboz`) és
    /// a pont (`@x,y,zoom`) része marad. Csak a `parse` szerinti hivatkozás (szóhatáron kezdődik), kódrészletben nem.
    /// Az útvonalak a projekten belüliek, dekódolva (`TrackLink.sheet`).
    public static func renamingLink(_ text: String, from: String, to: String) -> String {
        guard !from.isEmpty, from != to, text.contains("@/") else { return text }
        let chars = Array(text), masked = Array(maskedCode(text))
        guard masked.count == chars.count else { return text }
        let stops: Set<Character> = ["#", "@", "<", ">", "(", ")", "[", "]", "\"", "'", "`", "\\"]
        var result = "", i = 0, changed = false
        while i < chars.count {
            let previous: Character? = i > 0 ? masked[i - 1] : nil
            let starts = masked[i] == "@" && i + 1 < chars.count && masked[i + 1] == "/"
                && (previous.map { !($0.isLetter || $0.isNumber || "_-./@:&#".contains($0)) } ?? true)
            guard starts else { result.append(chars[i]); i += 1; continue }
            let (link, _) = parseLink(masked, from: i + 1)
            var end = i + 1
            while end < chars.count, !masked[end].isWhitespace, !stops.contains(masked[end]) { end += 1 }
            if let link, link.node == nil, link.x == nil {
                while end > i + 2, ".,;:!?".contains(masked[end - 1]) { end -= 1 }
            }
            let sheet = link?.sheet
            let renamed: String? = sheet.flatMap { sheet in
                sheet == from ? to : sheet.hasPrefix(from + "/") ? to + sheet.dropFirst(from.count) : nil
            }
            if let renamed {
                result += format(TrackLink(sheet: renamed))
                changed = true
            } else {
                result += String(chars[i..<end])
            }
            i = max(end, i + 1)
        }
        return changed ? result : text
    }

    static func isNameScalar(_ s: Unicode.Scalar) -> Bool {
        (s.value >= 97 && s.value <= 122) || (s.value >= 65 && s.value <= 90) || (s.value >= 48 && s.value <= 57) || s == "-"
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
    }

    /// A kódrészletek helyén szóköz (a hossz és a sorok megmaradnak).
    static func maskedCode(_ text: String) -> String {
        guard text.contains("`") else { return text }
        var output = ""
        output.reserveCapacity(text.count)
        var fenced = false
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if index > 0 { output.append("\n") }
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                fenced.toggle()
                output.append(String(repeating: " ", count: line.count))
                continue
            }
            if fenced { output.append(String(repeating: " ", count: line.count)); continue }
            var inCode = false
            for c in line {
                if c == "`" { inCode.toggle(); output.append(" ") }
                else { output.append(inCode ? " " : c) }
            }
        }
        return output
    }

    private static func parseLink(_ chars: [Character], from start: Int) -> (TrackLink?, Int) {
        let stops: Set<Character> = ["#", "@", "<", ">", "(", ")", "[", "]", "\"", "'", "`", "\\"]
        var j = start
        while j < chars.count, !chars[j].isWhitespace, !stops.contains(chars[j]) { j += 1 }
        var pathEnd = j
        var link: TrackLink?
        if j < chars.count, chars[j] == "#" {
            var k = j + 1
            while k < chars.count, chars[k].isASCII, chars[k].isLowercase || chars[k].isNumber || chars[k] == "-" { k += 1 }
            var end = k
            while end > j + 1, chars[end - 1] == "-" { end -= 1 }
            if end > j + 1, end - j - 1 <= 64, let sheet = sheetPath(String(chars[start..<pathEnd])) {
                link = TrackLink(sheet: sheet, node: String(chars[(j + 1)..<end]))
                return (link, k)
            }
        } else if j < chars.count, chars[j] == "@" {
            var k = j + 1
            while k < chars.count, chars[k].isASCII, chars[k].isNumber || ".,-".contains(chars[k]) { k += 1 }
            var end = k
            while end > j + 1, ".,".contains(chars[end - 1]) { end -= 1 }
            let numbers = String(chars[(j + 1)..<end]).split(separator: ",", omittingEmptySubsequences: false).map { Double($0) }
            if (2...3).contains(numbers.count), numbers.allSatisfy({ $0?.isFinite == true }),
               let sheet = sheetPath(String(chars[start..<pathEnd])) {
                let zoom = numbers.count == 3 ? numbers[2]! : nil
                if zoom.map({ $0 > 0 && $0 <= 64 }) ?? true, abs(numbers[0]!) <= 1e7, abs(numbers[1]!) <= 1e7 {
                    return (TrackLink(sheet: sheet, x: numbers[0]!, y: numbers[1]!, zoom: zoom), end)
                }
            }
        }
        while pathEnd > start + 1, ".,;:!?".contains(chars[pathEnd - 1]) { pathEnd -= 1 }
        if let sheet = sheetPath(String(chars[start..<pathEnd])) { link = TrackLink(sheet: sheet) }
        return (link, pathEnd)
    }

    /// `/a/b%20c` → `a/b c`; nil, ha a rész `.`, `..`, üres kódolás vagy vezérlőkaraktert tartalmaz.
    static func sheetPath(_ raw: String) -> String? {
        guard raw.hasPrefix("/"), raw.utf8.count <= 1024 else { return nil }
        var parts: [String] = []
        for segment in raw.split(separator: "/") {
            guard let decoded = String(segment).removingPercentEncoding, !decoded.isEmpty, decoded != ".", decoded != "..",
                  !decoded.contains("/"), !decoded.contains("\\"),
                  decoded.rangeOfCharacter(from: .controlCharacters) == nil, decoded.count <= 255 else { return nil }
            parts.append(decoded)
        }
        guard parts.count <= 32 else { return nil }
        return parts.joined(separator: "/")
    }

    /// A lista kivonatához a markdown-jelek nélküli sima szöveg: soronkénti, egyszerű szűrő, nem
    /// markdown-elemző – a bejegyzés mentésekor egyszer fut, a lista rajzolásakor nem. Kimarad: a címsor, lista-, feladat- és
    /// idézetjel, a kódblokk kerítése, a vízszintes vonal, a táblázat elválasztó sora és függőleges vonalai, a
    /// hivatkozás-definíció; a kiemelés-, kód- és áthúzásjelek; a link és a kép jelölése (a szövegük marad); a HTML-címkék.
    public static func plainText(_ markdown: String) -> String {
        var lines: [String] = []
        var fence: Character?
        for raw in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(raw).trimmingCharacters(in: .whitespaces)
            // Kódblokk: a kerítés kimarad, a tartalma marad.
            if let first = line.first, first == "`" || first == "~", line.prefix(3).allSatisfy({ $0 == first }), line.count >= 3 {
                if fence == nil { fence = first; continue }
                if fence == first { fence = nil; continue }
            }
            if fence != nil { lines.append(line); continue }
            // Vízszintes vonal, setext aláhúzás, táblázat elválasztó sora.
            let marks = line.filter { !$0.isWhitespace }
            if marks.count >= 3, let first = marks.first, "-*_=".contains(first), marks.allSatisfy({ $0 == first }) { continue }
            if marks.contains("-"), marks.allSatisfy({ "|-:".contains($0) }), marks.contains("|") || marks.contains(":") { continue }
            // Hivatkozás-definíció: `[név]: cím`.
            if line.hasPrefix("["), line.range(of: #"^\[[^\]]+\]:\s"#, options: .regularExpression) != nil { continue }
            // Sor eleji jelek: idézet, címsor, lista, feladatlista (többszörösen is).
            for pattern in [#"^(>\s*)+"#, #"^#{1,6}(\s+|$)"#, #"^([-*+]|\d{1,9}[.)])\s+"#, #"^\[[ xX]\]\s+"#] {
                line = line.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
            line = line.replacingOccurrences(of: #"\s+#+$"#, with: "", options: .regularExpression)
            // Táblázat sora: a függőleges vonalak helyén szóköz.
            if line.hasPrefix("|") || line.hasSuffix("|") { line = line.replacingOccurrences(of: "|", with: " ") }
            lines.append(line)
        }
        var text = lines.joined(separator: " ")
        for (pattern, replacement) in [
            (#"!\[([^\]]*)\]\([^)]*\)"#, "$1"),          // kép: a helyettesítő szöveg
            (#"\[([^\]]+)\]\([^)]*\)"#, "$1"),           // link: a szövege
            (#"\[([^\]]+)\]\[[^\]]*\]"#, "$1"),          // hivatkozásos link
            (#"\[\^[^\]]+\]"#, ""),                       // lábjegyzet-hivatkozás
            (#"<(https?://[^>\s]+|[^>\s@]+@[^>\s]+)>"#, "$1"),  // autolink
            (#"</?[A-Za-z][^>]*>"#, ""),                  // HTML-címke
            (#"(\*\*|__|~~|`+)"#, ""),                    // kiemelés, kód, áthúzás
            (#"(^|[\s(])[*_](\S(?:[^*_]*\S)?)[*_](?=[\s.,;:!?)]|$)"#, "$1$2"),  // dőlt
            (#"\\([\\`*_{}\[\]()#+\-.!|>~])"#, "$1"),     // visszaperes escape
        ] {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
