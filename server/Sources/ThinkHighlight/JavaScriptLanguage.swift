/// JavaScript és JSX: megjegyzés, szöveg, sablonszöveg (`${…}` beágyazással), reguláris kifejezés, szám, kulcsszó,
/// nagybetűs név (osztály), függvényhívás, pont utáni tulajdonság, objektumkulcs, írásjelek; JSX-ben elemek.
///
/// A `/` jelről a megelőző szakasz dönti el, hogy osztás vagy reguláris kifejezés kezdete: érték (név, szám, szöveg,
/// nem vezérlő `)`, `]`, objektumot záró `}`) után osztás, egyébként (írásjel, kulcsszó, `if (…)`, blokk vége, sor
/// eleje) reguláris kifejezés. Objektumban a `{` / `,` utáni `név:` kulcsként (tulajdonság) színeződik.
struct JavaScriptLanguage: CodeLanguage {
    var extensions = ["js", "mjs", "cjs"]
    /// JSX: érték helyén a `<` után elem (`<Név …>…</Név>`).
    var jsx = false

    static let jsx = JavaScriptLanguage(extensions: ["jsx"], jsx: true)

    private static let keywords: Set<String> = [
        "async", "await", "break", "case", "catch", "class", "const", "continue", "debugger", "default", "delete", "do", "else",
        "export", "extends", "finally", "for", "from", "function", "if", "import", "in", "instanceof", "let", "new", "of", "return",
        "static", "switch", "throw", "try", "typeof", "var", "void", "while", "with", "yield",
    ]
    /// Érték jellegű kulcsszavak: utánuk a `/` osztás.
    private static let values: Set<String> = ["false", "Infinity", "NaN", "null", "super", "this", "true", "undefined"]
    /// Ezek után a `(…)` vezérlő zárójel: a `)` után nem érték áll (`if (x) /re/.test(y)`).
    private static let controls: Set<String> = ["if", "while", "for", "with"]
    /// Ezek után a `{` objektum (érték), nem blokk.
    private static let objectAfterWord: Set<String> = ["return", "yield", "await", "typeof", "case", "in", "of", "new", "delete", "void", "throw", "default", "extends"]
    private static let objectAfterPunctuation: Set<UInt8> = Set("(,=:[?!&|+-*%<>~^".utf8)
    /// Egymásba ágyazott sablonszövegek és JSX-elemek legnagyobb mélysége (e fölött a tartalom sima szöveg): a rekurzió korlátja.
    private static let maximumDepth = 24

    func scan(_ scanner: inout CodeScanner) {
        code(&scanner, depth: 0)
    }

    /// Kód olvasása a végéig, illetve `depth > 0` esetén a sablonszöveg `${`-ját záró `}` jelig (a jelet nem lépi át).
    private func code(_ scanner: inout CodeScanner, depth: Int) {
        // Nyitott `{` jelek: igaz, ha objektum (utána a `}` érték, és a `név:` kulcs), hamis, ha blokk.
        var braces: [Bool] = []
        // Nyitott `(` jelek: igaz, ha vezérlő (`if (…)`).
        var parentheses: [Bool] = []
        // Érték áll-e közvetlenül előttünk (ekkor a `/` osztás).
        var afterValue = false
        // Az utolsó jelentős szakasz: írásjel (`punctuation`) vagy kulcsszó (`word`).
        var punctuation: UInt8 = 0, word = "", previousPunctuation: UInt8 = 0
        while !scanner.atEnd {
            let byte = scanner.current, start = scanner.position
            if byte.isSpace { scanner.position += 1; continue }
            if byte == UInt8(ascii: "/") && scanner.peek() == UInt8(ascii: "/") { scanner.scanLineComment(); continue }
            if byte == UInt8(ascii: "/") && scanner.peek() == UInt8(ascii: "*") { scanner.scanBlockComment(); continue }
            if byte == UInt8(ascii: "#") && start == 0 && scanner.peek() == UInt8(ascii: "!") { scanner.scanLineComment(); continue }
            let lastPunctuation = punctuation, lastWord = word
            punctuation = 0; word = ""
            switch byte {
            case UInt8(ascii: "\""), UInt8(ascii: "'"):
                scanner.scanString()
                afterValue = true
            case UInt8(ascii: "`"):
                template(&scanner, depth: depth)
                afterValue = true
            case UInt8(ascii: "/") where !afterValue && regularExpression(&scanner):
                afterValue = true
            case UInt8(ascii: "<") where jsx && !afterValue && depth < Self.maximumDepth
                && (isNameStart(scanner.peek()) || scanner.peek() == UInt8(ascii: ">")) && element(&scanner, depth: depth + 1):
                afterValue = true
            case _ where byte.isDigit || (byte == UInt8(ascii: ".") && scanner.peek().isDigit):
                number(&scanner)
                afterValue = true
            case _ where isNameStart(byte):
                scanner.skipWhile { $0.isWord || $0 == UInt8(ascii: "$") }
                let name = String(decoding: scanner.bytes[start..<scanner.position], as: UTF8.self)
                let member = start > 0 && scanner.bytes[start - 1] == UInt8(ascii: ".") && !(start > 1 && scanner.bytes[start - 2] == UInt8(ascii: "."))
                afterValue = true
                if !member, braces.last == true, lastPunctuation == UInt8(ascii: "{") || lastPunctuation == UInt8(ascii: ","),
                   scanner.nextSignificant == UInt8(ascii: ":") {
                    scanner.mark(.name, from: start)
                } else if !member, Self.keywords.contains(name) {
                    scanner.mark(.keyword, from: start)
                    afterValue = false
                    word = name
                } else if !member, Self.values.contains(name) {
                    scanner.mark(.keyword, from: start)
                } else if byte >= 65 && byte <= 90 {
                    scanner.mark(.type, from: start)
                } else if scanner.nextSignificant == UInt8(ascii: "(") {
                    scanner.mark(.function, from: start)
                } else if member {
                    scanner.mark(.name, from: start)
                }
            default:
                afterValue = false
                switch byte {
                case UInt8(ascii: "("): parentheses.append(Self.controls.contains(lastWord))
                case UInt8(ascii: ")"): afterValue = !(parentheses.popLast() ?? false)
                case UInt8(ascii: "]"): afterValue = true
                case UInt8(ascii: "{"):
                    let arrow = lastPunctuation == UInt8(ascii: ">") && previousPunctuation == UInt8(ascii: "=")
                    braces.append(!arrow && (Self.objectAfterWord.contains(lastWord) || Self.objectAfterPunctuation.contains(lastPunctuation)))
                case UInt8(ascii: "}"):
                    if depth > 0 && braces.isEmpty { return }
                    afterValue = braces.popLast() == true
                default: break
                }
                scanner.position += 1
                scanner.mark(.punctuation, from: start)
                previousPunctuation = lastPunctuation
                punctuation = byte
            }
        }
    }

    /// JSX-elem: `<Név attribútum="…" {…}>gyerekek</Név>`, töredék (`<>…</>`) és önzáró (`<Név />`) alakban; a `{…}`
    /// belseje kód. Ha a nyitó címke nincs lezárva, nem JSX (`false`, a pozíció változatlan).
    private func element(_ scanner: inout CodeScanner, depth: Int) -> Bool {
        guard scanner.mayTry else { return false }
        let saved = scanner.checkpoint()
        guard openTag(&scanner, depth: depth) else {
            scanner.spend(scanner.position - saved.position)
            scanner.restore(saved)
            return false
        }
        if scanner.position >= 2 && scanner.bytes[scanner.position - 2] == UInt8(ascii: "/") { return true }
        while !scanner.atEnd {
            let byte = scanner.current
            if byte == UInt8(ascii: "{") {
                let open = scanner.position
                scanner.position += 1
                scanner.mark(.punctuation, from: open)
                code(&scanner, depth: depth)
                if scanner.current == UInt8(ascii: "}") {
                    let close = scanner.position
                    scanner.position += 1
                    scanner.mark(.punctuation, from: close)
                }
            } else if byte == UInt8(ascii: "<") && scanner.peek() == UInt8(ascii: "/") {
                let close = scanner.position
                scanner.position += 2
                scanner.mark(.punctuation, from: close)
                let name = scanner.position
                scanner.skipWhile(isTagName)
                scanner.mark(.type, from: name)
                scanner.skipWhile { $0.isSpace }
                if scanner.current == UInt8(ascii: ">") {
                    let end = scanner.position
                    scanner.position += 1
                    scanner.mark(.punctuation, from: end)
                }
                return true
            } else if !(byte == UInt8(ascii: "<") && depth < Self.maximumDepth
                        && (isNameStart(scanner.peek()) || scanner.peek() == UInt8(ascii: ">")) && element(&scanner, depth: depth + 1)) {
                scanner.position += 1
            }
        }
        return true
    }

    private func isTagName(_ byte: UInt8) -> Bool {
        byte.isWord || byte == UInt8(ascii: "$") || byte == UInt8(ascii: ".") || byte == UInt8(ascii: "-") || byte == UInt8(ascii: ":")
    }

    /// A nyitó címke a `>` vagy `/>` jelig; `false`, ha nincs lezárva.
    private func openTag(_ scanner: inout CodeScanner, depth: Int) -> Bool {
        var start = scanner.position
        scanner.position += 1
        scanner.mark(.punctuation, from: start)
        start = scanner.position
        scanner.skipWhile(isTagName)
        scanner.mark(.type, from: start)
        while !scanner.atEnd {
            let byte = scanner.current
            start = scanner.position
            if byte == UInt8(ascii: ">") || (byte == UInt8(ascii: "/") && scanner.peek() == UInt8(ascii: ">")) {
                scanner.position += byte == UInt8(ascii: ">") ? 1 : 2
                scanner.mark(.punctuation, from: start)
                return true
            }
            if byte.isSpace { scanner.position += 1 }
            else if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") { scanner.scanString() }
            else if byte == UInt8(ascii: "=") { scanner.position += 1; scanner.mark(.punctuation, from: start) }
            else if byte == UInt8(ascii: "{") {
                scanner.position += 1
                scanner.mark(.punctuation, from: start)
                code(&scanner, depth: depth)
                guard scanner.current == UInt8(ascii: "}") else { return false }
                let close = scanner.position
                scanner.position += 1
                scanner.mark(.punctuation, from: close)
            } else if isNameStart(byte) {
                scanner.skipWhile { $0.isWord || $0 == UInt8(ascii: "-") || $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: "$") }
                scanner.mark(.name, from: start)
            } else { return false }
        }
        return false
    }

    private func isNameStart(_ byte: UInt8) -> Bool {
        byte.isLetter || byte == UInt8(ascii: "_") || byte == UInt8(ascii: "$") || byte >= 0x80
    }

    /// Szám: tizedes, hexadecimális (0x…), kitevő (1e-5), elválasztó (1_000), BigInt (10n).
    private func number(_ scanner: inout CodeScanner) {
        let start = scanner.position
        let prefixed = scanner.current == UInt8(ascii: "0") && scanner.peek().isLetter
        while !scanner.atEnd {
            let byte = scanner.current
            if byte.isWord || (byte == UInt8(ascii: ".") && scanner.peek().isDigit) { scanner.position += 1 }
            else if !prefixed, byte == UInt8(ascii: "+") || byte == UInt8(ascii: "-"), scanner.peek(-1) | 0x20 == UInt8(ascii: "e"), scanner.peek().isDigit { scanner.position += 1 }
            else { break }
        }
        scanner.mark(.number, from: start)
    }

    /// `/…/flags` a sor végéig; ha a sorban nincs záró `/`, nem reguláris kifejezés (`false`, a pozíció változatlan).
    private func regularExpression(_ scanner: inout CodeScanner) -> Bool {
        guard scanner.mayTry else { return false }
        let start = scanner.position
        var index = start + 1, inClass = false
        while index < scanner.end {
            let byte = scanner.bytes[index]
            if byte == UInt8(ascii: "\n") { break }
            if byte == UInt8(ascii: "\\") { index += 2; continue }
            if byte == UInt8(ascii: "[") { inClass = true }
            else if byte == UInt8(ascii: "]") { inClass = false }
            else if byte == UInt8(ascii: "/") && !inClass {
                scanner.position = index + 1
                scanner.skipWhile { $0.isLetter }
                scanner.mark(.string, from: start)
                return true
            }
            index += 1
        }
        scanner.spend(index - start)
        return false
    }

    /// Sablonszöveg: a szövegrészek szövegként, a `${…}` belseje kódként.
    private func template(_ scanner: inout CodeScanner, depth: Int) {
        var start = scanner.position
        scanner.position += 1
        while !scanner.atEnd {
            let byte = scanner.current
            if byte == UInt8(ascii: "\\") { scanner.position = min(scanner.position + 2, scanner.end); continue }
            if byte == UInt8(ascii: "`") { scanner.position += 1; break }
            if byte == UInt8(ascii: "$"), scanner.peek() == UInt8(ascii: "{"), depth < Self.maximumDepth {
                scanner.mark(.string, from: start)
                let open = scanner.position
                scanner.position += 2
                scanner.mark(.punctuation, from: open)
                code(&scanner, depth: depth + 1)
                if scanner.current == UInt8(ascii: "}") {
                    let close = scanner.position
                    scanner.position += 1
                    scanner.mark(.punctuation, from: close)
                }
                start = scanner.position
                continue
            }
            scanner.position += 1
        }
        scanner.mark(.string, from: start)
    }
}
