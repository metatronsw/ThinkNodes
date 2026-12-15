/// Markdown: a szerkesztő forrásnézete (böngészőbeli párja:
/// Public/highlight/markdown.js, ugyanazzal a felépítéssel és nevekkel). Soronként olvas, nem teljes CommonMark-elemzés:
/// a tévedés legfeljebb rossz szín.
///
/// Színek: `punctuation` a formázó jelek (halvány), `keyword` a címsor, `number` a lista- és idézetjel, `function` a
/// kiemelt szöveg, `string` a kód, `name` a link szövege, `type` a cím (URL) és a HTML-címke, `comment` a HTML-megjegyzés.
/// Ismert nyelvű kódblokk belsejét a nyelv saját színezője színezi.
struct MarkdownLanguage: CodeLanguage {
    let extensions = ["md", "markdown"]

    /// Kódblokk nyelve az információs szó szerint (kisbetűsen).
    private static let fenceLanguages: [String: any CodeLanguage] = [
        "json": JSONLanguage(), "css": CSSLanguage(), "js": JavaScriptLanguage(), "javascript": JavaScriptLanguage(), "mjs": JavaScriptLanguage(), "jsx": JavaScriptLanguage.jsx,
        "swift": SwiftLanguage(), "html": HTMLLanguage(), "xml": HTMLLanguage.xml, "svg": HTMLLanguage.xml,
    ]

    func scan(_ scanner: inout CodeScanner) {
        while scanner.position < scanner.end {
            let start = scanner.position, stop = Self.lineEnd(scanner, start)
            if let fence = Self.openingFence(scanner, start, stop) {
                Self.codeBlock(&scanner, fence, start, stop)
                continue
            }
            Self.line(&scanner, start, stop)
            scanner.position = min(stop + 1, scanner.end)
        }
    }

    private struct Fence { var unit: UInt8, length: Int, at: Int, info: String }

    private static let newline = UInt8(ascii: "\n"), space = UInt8(ascii: " "), tab = UInt8(ascii: "\t"), cr = UInt8(ascii: "\r")
    private static let hash = UInt8(ascii: "#"), gt = UInt8(ascii: ">"), lt = UInt8(ascii: "<"), star = UInt8(ascii: "*"), underscore = UInt8(ascii: "_")
    private static let plus = UInt8(ascii: "+"), minus = UInt8(ascii: "-"), dot = UInt8(ascii: "."), rparen = UInt8(ascii: ")"), lparen = UInt8(ascii: "(")
    private static let lbracket = UInt8(ascii: "["), rbracket = UInt8(ascii: "]"), bang = UInt8(ascii: "!"), backtick = UInt8(ascii: "`")
    private static let tilde = UInt8(ascii: "~"), pipe = UInt8(ascii: "|"), backslash = UInt8(ascii: "\\"), colon = UInt8(ascii: ":")
    private static let equals = UInt8(ascii: "="), slash = UInt8(ascii: "/"), at = UInt8(ascii: "@"), x = UInt8(ascii: "x"), bigX = UInt8(ascii: "X")
    private static let h = UInt8(ascii: "h"), lbrace = UInt8(ascii: "{")
    /// A cím végéről levágott írásjelek (GFM autolink); a `)` csak pár nélkül.
    private static let trailing: Set<UInt8> = Set(".,:;!?*_~'\"".utf8)

    private static func isBlank(_ unit: UInt8) -> Bool { unit == space || unit == tab || unit == cr }
    /// ASCII írásjel (CommonMark: ezek elé tehető `\`).
    private static func isPunctuation(_ unit: UInt8) -> Bool {
        (33...47).contains(unit) || (58...64).contains(unit) || (91...96).contains(unit) || (123...126).contains(unit)
    }
    /// Bájt a megadott helyen, a forrás határain kívül 0 (a JS-ben `scanner.unit`).
    private static func unit(_ scanner: CodeScanner, _ index: Int) -> UInt8 {
        index >= 0 && index < scanner.bytes.count ? scanner.bytes[index] : 0
    }

    /// `kind` szakasz a [from, to) részen (az olvasó ott áll meg).
    private static func put(_ scanner: inout CodeScanner, _ kind: CodeTokenKind, _ from: Int, _ to: Int) {
        guard to > from else { return }
        scanner.position = to
        scanner.mark(kind, from: from)
    }

    private static func lineEnd(_ scanner: CodeScanner, _ from: Int) -> Int {
        var index = from
        while index < scanner.end, unit(scanner, index) != newline { index += 1 }
        return index
    }
    /// Legfeljebb három szóköz átlépése.
    private static func indent(_ scanner: CodeScanner, _ from: Int, _ stop: Int) -> Int {
        var index = from
        while index < stop, index - from < 3, unit(scanner, index) == space { index += 1 }
        return index
    }
    private static func skipBlanks(_ scanner: CodeScanner, _ from: Int, _ stop: Int) -> Int {
        var index = from
        while index < stop, isBlank(unit(scanner, index)) { index += 1 }
        return index
    }
    /// Az utolsó nem üres egység utáni hely a [from, stop) részen.
    private static func trimEnd(_ scanner: CodeScanner, _ from: Int, _ stop: Int) -> Int {
        var index = stop
        while index > from, isBlank(unit(scanner, index - 1)) { index -= 1 }
        return index
    }
    private static func run(_ scanner: CodeScanner, _ from: Int, _ stop: Int, _ byte: UInt8) -> Int {
        var index = from
        while index < stop, unit(scanner, index) == byte { index += 1 }
        return index - from
    }

    /// Kerítés (```` ``` ```` vagy `~~~`, legalább három); `nil`, ha a sor nem az.
    private static func openingFence(_ scanner: CodeScanner, _ start: Int, _ stop: Int) -> Fence? {
        let at = indent(scanner, start, stop), byte = unit(scanner, at)
        guard byte == backtick || byte == tilde else { return nil }
        let length = run(scanner, at, stop, byte)
        guard length >= 3 else { return nil }
        let infoStart = skipBlanks(scanner, at + length, stop)
        var infoEnd = infoStart
        if byte == backtick, (at + length..<max(at + length, stop)).contains(where: { unit(scanner, $0) == backtick }) { return nil }
        while infoEnd < stop, !isBlank(unit(scanner, infoEnd)), unit(scanner, infoEnd) != lbrace { infoEnd += 1 }
        return Fence(unit: byte, length: length, at: at, info: String(decoding: scanner.bytes[infoStart..<infoEnd], as: UTF8.self).lowercased())
    }
    /// Záró kerítés: a nyitó jelből legalább ugyanannyi, utána csak üres egység. A jelek eleje, vagy -1.
    private static func closingFence(_ scanner: CodeScanner, _ fence: Fence, _ start: Int, _ stop: Int) -> Int {
        let at = indent(scanner, start, stop), length = run(scanner, at, stop, fence.unit)
        if length < fence.length || skipBlanks(scanner, at + length, stop) < stop { return -1 }
        return at
    }

    private static func codeBlock(_ scanner: inout CodeScanner, _ fence: Fence, _ start: Int, _ stop: Int) {
        put(&scanner, .punctuation, fence.at, trimEnd(scanner, fence.at, stop))
        let contentStart = min(stop + 1, scanner.end)
        var line = contentStart, closing = -1, closingAt = -1, closingStop = scanner.end
        while line < scanner.end {
            let end = lineEnd(scanner, line), at = closingFence(scanner, fence, line, end)
            if at >= 0 { closing = line; closingAt = at; closingStop = end; break }
            line = end + 1
        }
        let contentEnd = closing >= 0 ? closing : scanner.end
        if let language = fenceLanguages[fence.info], contentEnd > contentStart {
            scanner.position = contentStart
            scanner.scan(language, until: contentEnd)
        } else {
            // A záró sortörés nem része a kódnak.
            put(&scanner, .string, contentStart, contentEnd > contentStart && unit(scanner, contentEnd - 1) == newline ? contentEnd - 1 : contentEnd)
        }
        if closing >= 0 { put(&scanner, .punctuation, closingAt, trimEnd(scanner, closingAt, closingStop)) }
        scanner.position = closing >= 0 ? min(closingStop + 1, scanner.end) : scanner.end
    }

    /// Vízszintes vonal (`***`, `- - -`, `___`) vagy setext aláhúzás (`===`): a jelek vége, vagy -1.
    private static func ruleEnd(_ scanner: CodeScanner, _ start: Int, _ stop: Int) -> Int {
        let at = indent(scanner, start, stop), byte = unit(scanner, at)
        if byte == equals {
            let length = run(scanner, at, stop, equals)
            return skipBlanks(scanner, at + length, stop) == stop ? at + length : -1
        }
        guard byte == star || byte == minus || byte == underscore else { return -1 }
        var count = 0
        for index in at..<max(at, stop) {
            let next = unit(scanner, index)
            if next == byte { count += 1 } else if !isBlank(next) { return -1 }
        }
        return count >= 3 ? trimEnd(scanner, at, stop) : -1
    }

    /// Táblázat elválasztó sora (`|---|:--:|`): csak `|`, `-`, `:` és szóköz, van benne `-` és `|` vagy `:`.
    private static func isTableDelimiter(_ scanner: CodeScanner, _ from: Int, _ stop: Int) -> Bool {
        var dash = false, edge = false
        for index in from..<max(from, stop) {
            let byte = unit(scanner, index)
            if byte == minus { dash = true } else if byte == pipe || byte == colon { edge = true } else if !isBlank(byte) { return false }
        }
        return dash && edge
    }

    private static func line(_ scanner: inout CodeScanner, _ start: Int, _ stop: Int) {
        if skipBlanks(scanner, start, stop) == stop { return }
        let rule = ruleEnd(scanner, start, stop)
        if rule >= 0 { put(&scanner, .punctuation, indent(scanner, start, stop), rule); return }
        // Idézet: egymás után több `>` is állhat.
        var index = start
        while true {
            let at = indent(scanner, index, stop)
            guard unit(scanner, at) == gt else { break }
            put(&scanner, .number, at, at + 1)
            index = at + 1
            if index < stop, unit(scanner, index) == space || unit(scanner, index) == tab { index += 1 }
        }
        let at = indent(scanner, index, stop), byte = unit(scanner, at)
        // Címsor: 1–6 `#`, utána szóköz vagy a sor vége; a záró `#`-sor halvány.
        if byte == hash {
            let level = run(scanner, at, stop, hash), after = at + level
            if level <= 6, after == stop || isBlank(unit(scanner, after)) {
                put(&scanner, .punctuation, at, after)
                let textStart = skipBlanks(scanner, after, stop), textEnd = trimEnd(scanner, textStart, stop)
                var closing = textEnd
                while closing > textStart, unit(scanner, closing - 1) == hash { closing -= 1 }
                if closing == textStart || (closing < textEnd && !isBlank(unit(scanner, closing - 1))) { closing = textEnd }
                put(&scanner, .keyword, textStart, trimEnd(scanner, textStart, closing))
                put(&scanner, .punctuation, closing, textEnd)
                return
            }
        }
        var body = at
        // Listajel: `-`, `*`, `+`, vagy 1–9 számjegy `.` / `)` jellel, utána szóköz vagy a sor vége; feladatlista: `[ ]`, `[x]`.
        var marker = -1
        if byte == minus || byte == star || byte == plus {
            marker = at + 1
        } else if byte.isDigit {
            var end = at
            while end < stop, end - at < 9, unit(scanner, end).isDigit { end += 1 }
            if end < stop, unit(scanner, end) == dot || unit(scanner, end) == rparen { marker = end + 1 }
        }
        if marker > at, marker == stop || isBlank(unit(scanner, marker)) {
            put(&scanner, .number, at, marker)
            body = skipBlanks(scanner, marker, stop)
            let box = unit(scanner, body + 1)
            if unit(scanner, body) == lbracket, box == space || box == x || box == bigX, unit(scanner, body + 2) == rbracket, body + 2 < stop,
               body + 3 == stop || isBlank(unit(scanner, body + 3)) {
                put(&scanner, .number, body, body + 3)
                body += 3
            }
        } else if isTableDelimiter(scanner, at, stop) {
            put(&scanner, .punctuation, at, trimEnd(scanner, at, stop))
            return
        } else if byte == lbracket {
            // Hivatkozás-definíció: `[név]: cím "cím"`.
            let close = bracketEnd(scanner, at, stop)
            if close > 0, unit(scanner, close + 1) == colon {
                put(&scanner, .punctuation, at, at + 1)
                put(&scanner, .name, at + 1, close)
                put(&scanner, .punctuation, close, close + 2)
                let target = skipBlanks(scanner, close + 2, stop)
                var end = target
                while end < stop, !isBlank(unit(scanner, end)) { end += 1 }
                put(&scanner, .type, target, end)
                inline(&scanner, end, stop)
                return
            }
        }
        inline(&scanner, body, stop)
    }

    /// A `[` párja ugyanabban a sorban (egymásba ágyazott zárójelekkel, `\` védi a következő egységet); -1, ha nincs.
    private static func bracketEnd(_ scanner: CodeScanner, _ open: Int, _ stop: Int) -> Int {
        matchingEnd(scanner, open, stop, lbracket, rbracket)
    }
    /// A `(` párja (cím zárójelekkel), -1, ha nincs.
    private static func parenEnd(_ scanner: CodeScanner, _ open: Int, _ stop: Int) -> Int {
        matchingEnd(scanner, open, stop, lparen, rparen)
    }
    private static func matchingEnd(_ scanner: CodeScanner, _ open: Int, _ stop: Int, _ opening: UInt8, _ closing: UInt8) -> Int {
        var depth = 0, index = open
        while index < stop {
            let byte = unit(scanner, index)
            if byte == backslash { index += 1 } else if byte == opening { depth += 1 } else if byte == closing {
                depth -= 1
                if depth == 0 { return index }
            }
            index += 1
        }
        return -1
    }

    /// Link vagy kép a `[` (képnél a `!`) helyén: a feldolgozott rész vége.
    private static func link(_ scanner: inout CodeScanner, _ start: Int, _ open: Int, _ stop: Int) -> Int {
        guard scanner.mayTry else { return open + 1 }
        let close = bracketEnd(scanner, open, stop)
        guard close >= 0 else { scanner.spend(stop - open); return open + 1 }
        let after = close + 1
        if unit(scanner, after) == lparen {
            let end = parenEnd(scanner, after, stop)
            guard end >= 0 else { scanner.spend(stop - open); return open + 1 }
            put(&scanner, .punctuation, start, open + 1)
            put(&scanner, .name, open + 1, close)
            put(&scanner, .punctuation, close, after + 1)
            let target = skipBlanks(scanner, after + 1, end)
            var targetEnd = target
            if unit(scanner, target) == lt {
                while targetEnd < end, unit(scanner, targetEnd) != gt { targetEnd += 1 }
                targetEnd = min(targetEnd + 1, end)
            } else {
                while targetEnd < end, !isBlank(unit(scanner, targetEnd)) { targetEnd += 1 }
            }
            put(&scanner, .type, target, targetEnd)
            put(&scanner, .punctuation, end, end + 1)
            return end + 1
        }
        if unit(scanner, after) == lbracket {
            let reference = bracketEnd(scanner, after, stop)
            guard reference >= 0 else { scanner.spend(stop - open); return open + 1 }
            put(&scanner, .punctuation, start, open + 1)
            put(&scanner, .name, open + 1, close)
            put(&scanner, .punctuation, close, after + 1)
            put(&scanner, .type, after + 1, reference)
            put(&scanner, .punctuation, reference, reference + 1)
            return reference + 1
        }
        scanner.spend(close - open)
        return open + 1
    }

    /// Kiemelés (`*`, `_`, `**`, `__`, `***`) vagy áthúzás (`~~`) a nyitó jelsor helyén: a feldolgozott rész vége.
    private static func emphasis(_ scanner: inout CodeScanner, _ start: Int, _ stop: Int, _ byte: UInt8) -> Int {
        let length = run(scanner, start, stop, byte), open = start + length
        if (byte == tilde && length != 2) || length > 3 { return open }
        // Nyitó jel: utána nem szóköz; `_` szó belsejében nem nyit.
        if open >= stop || isBlank(unit(scanner, open)) { return open }
        if byte == underscore, start > 0, unit(scanner, start - 1).isWord { return open }
        guard scanner.mayTry else { return open }
        var index = open + 1
        while index < stop {
            let next = unit(scanner, index)
            if next == backslash { index += 2; continue }
            if next != byte { index += 1; continue }
            let closeLength = run(scanner, index, stop, byte)
            if closeLength >= length, !isBlank(unit(scanner, index - 1)),
               !(byte == underscore && unit(scanner, index + length).isWord && index + length < stop) {
                put(&scanner, .punctuation, start, open)
                put(&scanner, byte == tilde ? .punctuation : .function, open, index)
                put(&scanner, .punctuation, index, index + length)
                return index + length
            }
            index += closeLength
        }
        scanner.spend(stop - open)
        return open
    }

    /// `<` helyén: autolink (`<https://…>`, `<név@hely>`), HTML-megjegyzés vagy -címke. A feldolgozott rész vége.
    private static func angle(_ scanner: inout CodeScanner, _ start: Int, _ stop: Int) -> Int {
        if scanner.starts(with: "<!--", at: start) {
            guard scanner.mayTry else { return start + 1 }
            var index = start + 4
            while index + 3 <= stop {
                if scanner.starts(with: "-->", at: index) { put(&scanner, .comment, start, index + 3); return index + 3 }
                index += 1
            }
            scanner.spend(stop - start)
            return start + 1
        }
        var end = start + 1
        while end < stop, unit(scanner, end) != gt, unit(scanner, end) != lt { end += 1 }
        guard end < stop, unit(scanner, end) == gt else { return start + 1 }
        let first = unit(scanner, start + 1)
        var spaced = false, colonAt = -1, mail = false
        for index in start + 1..<end {
            let byte = unit(scanner, index)
            if isBlank(byte) { spaced = true } else if byte == colon, colonAt < 0 { colonAt = index } else if byte == at { mail = true }
        }
        var scheme = colonAt > start + 2 && first.isLetter
        if scheme {
            for index in start + 1..<colonAt {
                let byte = unit(scanner, index)
                if !(byte.isLetter || byte.isDigit || byte == plus || byte == dot || byte == minus) { scheme = false; break }
            }
        }
        if !spaced, scheme || mail {
            put(&scanner, .punctuation, start, start + 1)
            put(&scanner, .type, start + 1, end)
            put(&scanner, .punctuation, end, end + 1)
            return end + 1
        }
        if first.isLetter || (first == slash && unit(scanner, start + 2).isLetter) {
            put(&scanner, .type, start, end + 1)
            return end + 1
        }
        return start + 1
    }

    /// Csupasz cím (`https://…`, GFM autolink): a vége a szóközig vagy `<`-ig, a végéről levágott írásjelek nélkül.
    private static func bareURL(_ scanner: inout CodeScanner, _ start: Int, _ stop: Int) -> Int {
        var end = start
        while end < stop, !isBlank(unit(scanner, end)), unit(scanner, end) != lt { end += 1 }
        // A nyitó és záró zárójelek különbsége a [start, end) részen; a levágott írásjelek közt csak `)` változtat rajta.
        var balance = 0
        for index in start..<end { balance += unit(scanner, index) == lparen ? 1 : unit(scanner, index) == rparen ? -1 : 0 }
        while end > start {
            let last = unit(scanner, end - 1)
            if last == rparen {
                // A záró zárójel csak akkor marad, ha a címben van nyitó párja.
                if balance >= 0 { break }
                balance += 1
            } else if !trailing.contains(last) { break }
            end -= 1
        }
        let head = scanner.starts(with: "https://", at: start) ? 8 : 7
        if end <= start + head { return start + head }
        put(&scanner, .type, start, end)
        return end
    }

    private static func inline(_ scanner: inout CodeScanner, _ from: Int, _ stop: Int) {
        var index = from
        while index < stop {
            let byte = unit(scanner, index)
            if byte == backslash {
                if index + 1 < stop, isPunctuation(unit(scanner, index + 1)) { put(&scanner, .punctuation, index, index + 1); index += 2 } else { index += 1 }
            } else if byte == backtick {
                // Beágyazott kód: a nyitó jelsorral pontosan egyező hosszú záró jelsorig, ugyanabban a sorban.
                let length = run(scanner, index, stop, backtick)
                var close = -1, next = scanner.mayTry ? index + length : stop
                while next < stop {
                    guard unit(scanner, next) == backtick else { next += 1; continue }
                    let closeLength = run(scanner, next, stop, backtick)
                    if closeLength == length { close = next; break }
                    next += closeLength
                }
                guard close >= 0 else { scanner.spend(stop - index); index += length; continue }
                put(&scanner, .punctuation, index, index + length)
                put(&scanner, .string, index + length, close)
                put(&scanner, .punctuation, close, close + length)
                index = close + length
            } else if byte == star || byte == underscore || byte == tilde {
                index = emphasis(&scanner, index, stop, byte)
            } else if byte == bang, unit(scanner, index + 1) == lbracket, index + 1 < stop {
                index = link(&scanner, index, index + 1, stop)
            } else if byte == lbracket {
                index = link(&scanner, index, index, stop)
            } else if byte == lt {
                index = angle(&scanner, index, stop)
            } else if byte == pipe {
                put(&scanner, .punctuation, index, index + 1)
                index += 1
            } else if byte == h, scanner.starts(with: "https://", at: index) || scanner.starts(with: "http://", at: index),
                      index == from || !unit(scanner, index - 1).isWord {
                index = bareURL(&scanner, index, stop)
            } else {
                index += 1
            }
        }
    }
}
