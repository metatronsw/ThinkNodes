import Foundation

/// Mermaid-folyamatábra (`flowchart` / `graph`) átalakítása a lap vázlatává (`create_sheet`, `add_to_sheet` `mermaid`
/// mezője). Saját, kis értelmező: a szerver nem futtat JavaScriptet. A kimenet ugyanaz a `nodes` / `links` / `layout`
/// szerkezet, amit az AI közvetlenül is adhatna, így minden ellenőrzés és az elrendezés közös (`Outline`).
///
/// Amit ért: irány (TD, TB, BT, LR, RL), dobozok alakkal (`A[szöveg]`, `A(szöveg)`, `A([szöveg])`, `A((szöveg))`,
/// `A{szöveg}`, `A{{szöveg}}`, `A[/szöveg/]`, `A[\szöveg\]`, `A[/szöveg\]`, `A>szöveg]`, `A[[szöveg]]`, `A[(szöveg)]`),
/// vonalak (`-->`, `---`, `-.->`, `-.-`, `==>`, `===`, `<-->`, `--o`, `--x`) címkével (`-->|címke|`, `-- címke -->`),
/// láncok (`A --> B --> C`), csoportos végek (`A & B --> C`), `subgraph … end` (konténer, egymásba ágyazva is),
/// megjegyzés (`%%`). A megjelenést állító sorokat (`classDef`, `class`, `style`, `linkStyle`, `click`, `direction`)
/// kihagyja: a kinézetet a lap témája adja.
enum Mermaid {
    static let limit = 60_000

    /// A vázlat argumentumai és a kihagyott sorok (az AI-nak visszajelzésként).
    static func outline(_ source: String) throws -> (arguments: [String: Any], skipped: [String]) {
        guard source.utf8.count <= limit else { throw OutlineError("`mermaid` is too long (max \(limit) bytes).") }
        // Az ábra fajtája: az első érdemi sor első szava (fejléc és megjegyzés után).
        let rows = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        var front = false, kind = ""
        for row in rows {
            let text = row.trimmingCharacters(in: .whitespaces)
            if text == "---" { front.toggle(); continue }
            if front || text.isEmpty || text.hasPrefix("%%") { continue }
            kind = text.split(separator: " ").first.map { $0.lowercased() } ?? ""
            break
        }
        if kind == "mindmap" { return try mindmap(rows) }
        if kind == "statediagram" || kind == "statediagram-v2" { return try states(rows) }
        var parser = Parser()
        try parser.read(source)
        guard !parser.order.isEmpty else { throw OutlineError("`mermaid` has no boxes. A flowchart, mindmap or state diagram is expected, like: flowchart TD\\n  A[Start] --> B{Choice}\\n  B -->|yes| C[Done]") }
        return (parser.arguments(), parser.skipped)
    }

    /// Gondolattérkép (`mindmap`): a behúzás adja a fát; a sor `azonosító[szöveg]` (és más zárójeles alak) vagy sima szöveg.
    private static func mindmap(_ rows: [String]) throws -> (arguments: [String: Any], skipped: [String]) {
        var nodes: [[String: Any]] = [], skipped: [String] = []
        var stack: [(indent: Int, id: String)] = []
        var started = false, front = false
        // A gondolattérkép saját alakjai (a folyamatábráéi mellett): `))felhő((`, `)buborék(`.
        let forms: [(open: String, close: String, shape: String?)] = [
            ("((", "))", "ellipse"), ("))", "((", "ellipse"), ("{{", "}}", "hexagon"), ("[", "]", "rectangle"), ("(", ")", "rounded"), (")", "(", "rounded")
        ]
        for (number, raw) in rows.enumerated() {
            let text = raw.trimmingCharacters(in: .whitespaces)
            if !started, text == "---" { front.toggle(); continue }
            if front || text.isEmpty || text.hasPrefix("%%") { continue }
            if !started { started = true; continue }
            if text.hasPrefix("::icon") || text.hasPrefix(":::") { skipped.append(String(text.prefix(80))); continue }
            let indent = raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            var label = text, shape: String?
            for form in forms {
                guard let open = text.range(of: form.open), text.hasSuffix(form.close), text.count > form.open.count + form.close.count else { continue }
                let head = text[..<open.lowerBound]
                guard head.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else { continue }
                label = String(text[open.upperBound...].dropLast(form.close.count)); shape = form.shape
                break
            }
            label = Parser.clean(label)
            guard !label.isEmpty else { throw OutlineError("mermaid line \(number + 1): the mindmap node has no text.") }
            while let last = stack.last, last.indent >= indent { stack.removeLast() }
            let id = "m\(nodes.count + 1)"
            var item: [String: Any] = ["id": id, "text": label]
            if let shape, shape != "rectangle" { item["shape"] = shape }
            if let up = stack.last { item["parent"] = up.id }
            nodes.append(item)
            stack.append((indent, id))
        }
        guard !nodes.isEmpty else { throw OutlineError("`mermaid` mindmap has no nodes. Expected: mindmap\\n  root((Topic))\\n    Branch\\n      Leaf") }
        return (["layout": "radial", "nodes": nodes, "links": [[String: Any]]()], skipped)
    }

    /// Állapotdiagram (`stateDiagram`, `stateDiagram-v2`): állapotok és címkés átmenetek; az összetett állapot konténer,
    /// a `[*]` kezdő- és végpont körönként (hatókörönként) külön kis kör.
    private static func states(_ rows: [String]) throws -> (arguments: [String: Any], skipped: [String]) {
        var boxes: [String: Box] = [:], order: [String] = [], lines: [Line] = [], skipped: [String] = []
        var open: [String] = [], direction = "TD"
        var started = false, front = false, note = false
        func declare(_ id: String, text: String? = nil, shape: String? = nil) {
            if boxes[id] == nil { boxes[id] = Box(text: text, shape: shape, inside: open.last); order.append(id) }
            else {
                if let text { boxes[id]?.text = text }
                if let shape { boxes[id]?.shape = shape }
                if boxes[id]?.inside == nil, boxes[id]?.container != true, let host = open.last, host != id { boxes[id]?.inside = host }
            }
        }
        /// `[*]`: forrásként kezdőpont, célként végpont, a mostani hatókörben.
        func end(_ name: String, source: Bool) -> String {
            guard name == "[*]" else { declare(name); return name }
            let id = (source ? "start" : "end") + (open.last.map { "_" + $0 } ?? "")
            declare(id, text: source ? "●" : "◉", shape: "ellipse")
            return id
        }
        for (number, raw) in rows.enumerated() {
            var text = raw.trimmingCharacters(in: .whitespaces)
            if let cut = text.range(of: "%%") { text = text[..<cut.lowerBound].trimmingCharacters(in: .whitespaces) }
            if !started, text == "---" { front.toggle(); continue }
            if front || text.isEmpty { continue }
            if !started { started = true; continue }
            let lower = text.lowercased()
            if note { if lower == "end note" { note = false }; continue }
            if lower.hasPrefix("note ") { if !text.contains(":") { note = true }; skipped.append(String(text.prefix(80))); continue }
            if lower.hasPrefix("direction ") { direction = text.split(separator: " ").last.map { $0.uppercased() } ?? direction; continue }
            if text == "--" || lower.hasPrefix("classdef ") || lower.hasPrefix("class ") || lower.hasPrefix("style ") || lower.hasPrefix("hide ") || lower.hasPrefix("scale ") {
                if text != "--" { skipped.append(String(text.prefix(80))) }
                continue
            }
            if text == "}" {
                guard !open.isEmpty else { throw OutlineError("mermaid line \(number + 1): `}` without an opened state.") }
                open.removeLast(); continue
            }
            if lower.hasPrefix("state ") {
                var rest = String(text.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                let opens = rest.hasSuffix("{")
                if opens { rest = String(rest.dropLast()).trimmingCharacters(in: .whitespaces) }
                var id = rest, title: String?, shape: String?
                if rest.hasPrefix("\""), let close = rest.dropFirst().firstIndex(of: "\""), let alias = rest.range(of: " as ", range: close..<rest.endIndex) {
                    title = String(rest[rest.index(after: rest.startIndex)..<close]); id = String(rest[alias.upperBound...]).trimmingCharacters(in: .whitespaces)
                } else if let mark = rest.range(of: "<<") {
                    id = rest[..<mark.lowerBound].trimmingCharacters(in: .whitespaces)
                    let kind = rest[mark.upperBound...].lowercased()
                    shape = kind.hasPrefix("choice") ? "diamond" : "rectangle"
                    if !kind.hasPrefix("choice") { title = "" }
                }
                guard !id.isEmpty, !id.contains(" ") else { throw OutlineError("mermaid line \(number + 1): cannot read the state name in \"\(text.prefix(40))\".") }
                declare(id, text: title.map { $0.isEmpty ? "▬" : Parser.clean($0) }, shape: shape)
                if opens { boxes[id]?.container = true; open.append(id) }
                continue
            }
            if let arrow = text.range(of: "-->") {
                let from = text[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
                var to = text[arrow.upperBound...].trimmingCharacters(in: .whitespaces), label: String?
                if let colon = to.firstIndex(of: ":") { label = Parser.clean(String(to[to.index(after: colon)...])); to = to[..<colon].trimmingCharacters(in: .whitespaces) }
                guard !from.isEmpty, !to.isEmpty, !from.contains(" "), !to.contains(" ") else { throw OutlineError("mermaid line \(number + 1): cannot read the transition \"\(text.prefix(40))\".") }
                let source = end(from, source: true), target = end(to, source: false)
                if source != target { lines.append(Line(from: source, to: target, label: label)) }
                continue
            }
            if let colon = text.firstIndex(of: ":") {
                // `Állapot : leírás`: a leírás a doboz szövege (több sor összeadódik).
                let id = text[..<colon].trimmingCharacters(in: .whitespaces), words = Parser.clean(String(text[text.index(after: colon)...]))
                guard !id.isEmpty, !id.contains(" ") else { throw OutlineError("mermaid line \(number + 1): cannot read \"\(text.prefix(40))\".") }
                declare(id)
                let before = boxes[id]?.text
                boxes[id]?.text = (before.map { $0 + "\n" } ?? "") + words
                continue
            }
            guard !text.contains(" ") else { throw OutlineError("mermaid line \(number + 1): cannot read \"\(text.prefix(40))\" in a state diagram.") }
            declare(text)
        }
        guard open.isEmpty else { throw OutlineError("mermaid: state \"\(open.last!)\" is not closed with `}`.") }
        guard !order.isEmpty else { throw OutlineError("`mermaid` state diagram has no states. Expected: stateDiagram-v2\\n  [*] --> Idle\\n  Idle --> Running : start") }
        var parser = Parser()
        parser.direction = direction; parser.boxes = boxes; parser.order = order; parser.lines = lines
        return (parser.arguments(), skipped)
    }

    private struct Box { var text: String?; var shape: String?; var inside: String?; var container = false }
    private struct Line { var from: String; var to: String; var label: String?; var dashed = false; var thick = false; var arrow = "end" }

    private struct Parser {
        var direction = "TD"
        var boxes: [String: Box] = [:]
        var order: [String] = []
        var lines: [Line] = []
        var open: [String] = []
        var skipped: [String] = []
        var started = false

        mutating func read(_ source: String) throws {
            var front = false
            for (number, raw) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
                // Fejléc (`---` … `---`, pl. cím) az ábra előtt: kihagyva.
                if !started, raw.trimmingCharacters(in: .whitespaces) == "---" { front.toggle(); continue }
                if front { continue }
                // Egy sorban több utasítás: pontosvesszővel (a szövegeken kívül).
                for part in Self.statements(String(raw)) { try statement(part, line: number + 1) }
            }
            guard open.isEmpty else { throw OutlineError("mermaid: subgraph \"\(open.last!)\" has no `end`.") }
        }

        /// A megjegyzés (`%%`) levágása és a pontosvesszős tagolás, idézőjelen és zárójelen kívül.
        static func statements(_ line: String) -> [String] {
            var parts: [String] = [], current = "", quoted = false, depth = 0
            let letters = Array(line)
            var i = 0
            while i < letters.count {
                let letter = letters[i]
                if letter == "\"" { quoted.toggle() }
                if !quoted {
                    if letter == "%", i + 1 < letters.count, letters[i + 1] == "%" { break }
                    if "[({".contains(letter) { depth += 1 } else if "])}".contains(letter) { depth = max(0, depth - 1) }
                    if letter == ";", depth == 0 { parts.append(current); current = ""; i += 1; continue }
                }
                current.append(letter); i += 1
            }
            parts.append(current)
            return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }

        mutating func statement(_ text: String, line: Int) throws {
            let words = text.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
            let head = words[0].lowercased(), rest = words.count > 1 ? words[1].trimmingCharacters(in: .whitespaces) : ""
            if !started {
                guard head == "flowchart" || head == "graph" else {
                    throw OutlineError("mermaid line \(line): only flowcharts, mindmaps and state diagrams are understood; the first line must be `flowchart TD` (or LR, BT, RL), `mindmap` or `stateDiagram-v2`, not \"\(text.prefix(40))\".")
                }
                started = true
                if let way = rest.split(separator: " ").first.map({ String($0).uppercased() }), ["TD", "TB", "BT", "LR", "RL"].contains(way) { direction = way }
                return
            }
            switch head {
            case "subgraph":
                guard !rest.isEmpty else { throw OutlineError("mermaid line \(line): `subgraph` needs a name.") }
                // `subgraph id [Cím]`, `subgraph id["Cím"]` vagy `subgraph Cím` (ekkor a cím az azonosító is).
                var scan = Scanner(rest)
                var id = scan.identifier()
                var title: String?
                scan.spaces()
                if id != nil, scan.peek == "[" { title = try scan.bracketed(line: line)?.text }
                if id == nil || !scan.atEnd { id = "sub_" + rest.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined(); title = Self.clean(rest) }
                let key = id!.isEmpty ? "sub\(order.count)" : id!
                declare(key, text: title ?? key, shape: nil, explicit: true)
                boxes[key]?.container = true
                boxes[key]?.inside = open.last
                open.append(key)
            case "end":
                guard !open.isEmpty else { throw OutlineError("mermaid line \(line): `end` without a `subgraph`.") }
                open.removeLast()
            case "classdef", "class", "style", "linkstyle", "click", "direction", "accdescr", "acctitle", "title":
                if head != "direction" { skipped.append(String(text.prefix(80))) }
            default:
                try chain(text, line: line)
            }
        }

        /// Dobozok és vonalak lánca: `A[x] & B --> C -->|címke| D`.
        mutating func chain(_ text: String, line: Int) throws {
            var scan = Scanner(text)
            var previous = try group(&scan, line: line)
            scan.spaces()
            while !scan.atEnd {
                guard var link = scan.link() else { throw OutlineError("mermaid line \(line): cannot read \"\(scan.rest.prefix(30))\" (expected a line like -->, ---, -.-> or ==>).") }
                scan.spaces()
                // `-->|címke|` alak.
                if scan.peek == "|" { link.label = try scan.piped(line: line) }
                scan.spaces()
                let next = try group(&scan, line: line)
                for from in previous { for to in next where from != to {
                    lines.append(Line(from: from, to: to, label: link.label.map(Self.clean), dashed: link.dashed, thick: link.thick, arrow: link.arrow))
                } }
                previous = next
                scan.spaces()
            }
        }

        /// Egy vagy több (`&`-rel kötött) doboz; visszaadja az azonosítóikat.
        mutating func group(_ scan: inout Scanner, line: Int) throws -> [String] {
            var ids: [String] = []
            while true {
                scan.spaces()
                guard let id = scan.identifier() else { throw OutlineError("mermaid line \(line): a box id is expected at \"\(scan.rest.prefix(30))\".") }
                let shaped = try scan.bracketed(line: line)
                // `:::osztály` (megjelenés): kihagyva.
                if scan.rest.hasPrefix(":::") { scan.skip(3); _ = scan.identifier() }
                declare(id, text: shaped?.text, shape: shaped.flatMap { $0.shape.isEmpty ? nil : $0.shape }, explicit: shaped != nil)
                ids.append(id)
                scan.spaces()
                guard scan.peek == "&" else { break }
                scan.skip(1)
            }
            return ids
        }

        mutating func declare(_ id: String, text: String?, shape: String?, explicit: Bool) {
            if boxes[id] == nil {
                boxes[id] = Box(text: text, shape: shape, inside: open.last)
                order.append(id)
            } else if explicit {
                // Későbbi meghatározás: a szöveg és az alak felülír; a konténer az marad, ahol először állt.
                if let text { boxes[id]?.text = text }
                if let shape { boxes[id]?.shape = shape }
            }
            // Először vonalban említett, később egy subgraphon belül megadott doboz a subgraphba kerül.
            if boxes[id]?.inside == nil, boxes[id]?.container != true, let host = open.last, host != id { boxes[id]?.inside = host }
        }

        /// Szöveg tisztítása: idézőjel le, `<br>` sortörés, HTML-entitások a gyakoriak közül.
        static func clean(_ raw: String) -> String {
            var text = raw.trimmingCharacters(in: .whitespaces)
            if text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") { text = String(text.dropFirst().dropLast()) }
            if text.count >= 2, text.hasPrefix("`"), text.hasSuffix("`") { text = String(text.dropFirst().dropLast()) }
            for tag in ["<br/>", "<br />", "<br>", "<BR/>", "<BR>"] { text = text.replacingOccurrences(of: tag, with: "\n") }
            for (entity, letter) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("#quot;", "\""), ("&nbsp;", " ")] { text = text.replacingOccurrences(of: entity, with: letter) }
            return text.trimmingCharacters(in: .whitespaces)
        }

        func arguments() -> [String: Any] {
            // A fa: minden doboz szülője az első rá mutató vonal forrása, ha ugyanabban a konténerben vannak és nem
            // keletkezik kör; a többi vonal sima kapcsolat. Fordított irányú ábránál (BT, RL) a vonal célja a szülő.
            let reversed = direction == "BT" || direction == "RL"
            var parent: [String: String] = [:]
            for line in lines {
                let (up, down) = reversed ? (line.to, line.from) : (line.from, line.to)
                guard parent[down] == nil, boxes[up]?.inside == boxes[down]?.inside else { continue }
                var current: String? = up, loop = false, steps = 0
                while let step = current, steps < 1_000 { if step == down { loop = true; break }; current = parent[step]; steps += 1 }
                if !loop { parent[down] = up }
            }
            let nodes: [[String: Any]] = order.map { id in
                let box = boxes[id]!
                var item: [String: Any] = ["id": id, "text": box.text ?? id]
                if let shape = box.shape, !box.container { item["shape"] = shape }
                if let inside = box.inside { item["inside"] = inside }
                if let up = parent[id] { item["parent"] = up }
                return item
            }
            let links: [[String: Any]] = lines.map { line in
                var item: [String: Any] = ["from": line.from, "to": line.to]
                if let label = line.label, !label.isEmpty { item["label"] = String(label.replacingOccurrences(of: "\n", with: " ").prefix(200)) }
                if line.dashed { item["dashed"] = true }
                if line.thick { item["style"] = "thick" }
                if line.arrow != "end" { item["arrow"] = line.arrow }
                return item
            }
            // Lefelé tartó ábra, amelyben a fán kívül is van vonal (kör, összefutás): rétegzett elrendezés.
            let sideways = direction == "LR" || direction == "RL"
            return ["layout": sideways ? "right" : lines.count > parent.count ? "layered" : "down", "nodes": nodes, "links": links]
        }
    }

    /// Betűnkénti olvasó egy utasításon belül.
    private struct Scanner {
        private let letters: [Character]
        private var at = 0
        init(_ text: String) { letters = Array(text) }

        var atEnd: Bool { at >= letters.count }
        var peek: Character? { at < letters.count ? letters[at] : nil }
        var rest: String { String(letters[min(at, letters.count)...]) }
        mutating func skip(_ count: Int) { at = min(letters.count, at + count) }
        mutating func spaces() { while let letter = peek, letter == " " || letter == "\t" { at += 1 } }

        /// Dobozazonosító: betű, szám, aláhúzás, és belül kötőjel / pont (de vonal kezdete – `--`, `-.`, `==` – nem része).
        mutating func identifier() -> String? {
            var out = ""
            while let letter = peek {
                if letter.isLetter || letter.isNumber || letter == "_" { out.append(letter); at += 1; continue }
                if (letter == "-" || letter == "."), !out.isEmpty, at + 1 < letters.count {
                    let next = letters[at + 1]
                    if next.isLetter || next.isNumber || next == "_" { out.append(letter); at += 1; continue }
                }
                break
            }
            return out.isEmpty ? nil : out
        }

        /// A doboz alakja és szövege az azonosító után (`[…]`, `(…)`, `{…}` és változataik); nil, ha nincs.
        mutating func bracketed(line: Int) throws -> (text: String, shape: String)? {
            // Nyitó – záró – alak, a hosszabb nyitók elöl.
            let forms: [(open: String, close: String, shape: String)] = [
                ("([", "])", "capsule"), ("[[", "]]", "rectangle"), ("[(", ")]", "capsule"), ("((", "))", "ellipse"), ("{{", "}}", "hexagon"),
                ("[/", "/]", "parallelogram"), ("[\\", "\\]", "parallelogram"), ("[/", "\\]", "trapezoid"), ("[\\", "/]", "trapezoid"),
                (">", "]", "cutCorner"), ("[", "]", ""), ("(", ")", "rounded"), ("{", "}", "diamond")
            ]
            let here = rest
            for form in forms where here.hasPrefix(form.open) {
                let body = Array(here.dropFirst(form.open.count))
                // A záró jel keresése idézőjelen kívül.
                var quoted = false, index = 0, found: Int?
                let close = Array(form.close)
                while index < body.count {
                    if body[index] == "\"" { quoted.toggle() }
                    if !quoted, index + close.count <= body.count, Array(body[index..<(index + close.count)]) == close { found = index; break }
                    index += 1
                }
                guard let end = found else { continue }
                at += form.open.count + end + form.close.count
                return (Parser.clean(String(body[0..<end])), form.shape)
            }
            if let first = here.first, "[({".contains(first) { throw OutlineError("mermaid line \(line): the box text is not closed at \"\(here.prefix(30))\".") }
            return nil
        }

        /// `|címke|` a vonal után.
        mutating func piped(line: Int) throws -> String {
            at += 1
            var out = ""
            while let letter = peek, letter != "|" { out.append(letter); at += 1 }
            guard peek == "|" else { throw OutlineError("mermaid line \(line): the line label is not closed with `|`.") }
            at += 1
            return out
        }

        /// Vonal: `-->`, `---`, `-.->`, `-.-`, `==>`, `===`, `<-->`, `--o`, `--x`, hosszabbítva is (`---->`), és a
        /// szöveges címkés alak (`-- címke -->`, `-. címke .->`, `== címke ==>`).
        mutating func link() -> (dashed: Bool, thick: Bool, arrow: String, label: String?)? {
            let start = at
            var back = false
            if peek == "<" { back = true; at += 1 } else if (peek == "o" || peek == "x"), at + 1 < letters.count, letters[at + 1] == "-" || letters[at + 1] == "=" { at += 1 }
            guard let first = peek, first == "-" || first == "=" else { at = start; return nil }
            let thick = first == "="
            var dashed = false, body = 0
            while let letter = peek, letter == first || letter == "." {
                if letter == "." { dashed = true }
                body += 1; at += 1
            }
            guard body >= 2 else { at = start; return nil }
            var forward = false, label: String?
            if peek == ">" { forward = true; at += 1 }
            else if (peek == "o" || peek == "x"), at + 1 >= letters.count || letters[at + 1] == " " || letters[at + 1] == "|" { at += 1 }
            else if peek == " ", body == 2 {
                // Szöveges címke: `-- címke -->`. Csak akkor, ha utána valóban vonalvég jön.
                let saved = at
                var text = ""
                while let letter = peek {
                    if letter == first || letter == "." {
                        var probe = at, run = 0, dots = false
                        while probe < letters.count, letters[probe] == first || letters[probe] == "." { if letters[probe] == "." { dots = true }; run += 1; probe += 1 }
                        if run >= 2 {
                            at = probe
                            if dots { dashed = true }
                            if peek == ">" { forward = true; at += 1 } else if peek == "o" || peek == "x" { at += 1 }
                            label = text.trimmingCharacters(in: .whitespaces)
                            break
                        }
                    }
                    text.append(letter); at += 1
                }
                if label == nil || label!.isEmpty { at = saved; label = nil }
            }
            let arrow = back && forward ? "both" : back ? "start" : forward ? "end" : "none"
            return (dashed, thick, arrow, label)
        }
    }
}
