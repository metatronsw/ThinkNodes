import Foundation

/// A lap bélyegképe: minden laphoz egy, fix méretű (16 : 10) `.webp` (`.<lap>.preview[-dark].thumb.webp`), elmosás
/// nélkül. Ezt mutatja minden kártya (főoldal, oldaltérkép, Fiókom, mappalista) és a laplinkes előnézet-doboz (a
/// szerkesztőben és az előnézeti / letöltött SVG-be ágyazva). Forrása a lap 16 : 10-es előnézeti rajza (pontosan
/// kitölti), vagy a lapnak beállított előnézeti kép (középről vágva). A böngészőnek nem kell a nagy SVG-t (sok
/// beágyazott HTML-lel) feldolgoznia.
///
/// Külső eszközök: `rsvg-convert` (librsvg; Fedora: librsvg2-tools, macOS: MacPorts / Homebrew librsvg) és `cwebp`
/// (libwebp; Fedora: libwebp-tools). Ha valamelyik hiányzik vagy a konvertálás nem sikerül, a hívó az SVG-előnézetet
/// adja. A librsvg a dobozokba ágyazott HTML-t (foreignObject: táblázat, szövegfájl tartalma) nem rajzolja ki; a
/// dobozok, vonalak, címkék és a háttér látszanak.
package enum PreviewRaster {
    /// A kép mérete képpontban (16 : 10). Kicsi fájl; a nagyobb kártyák (főoldal) kicsit felnagyítják.
    package static let width = 400, height = 250
    /// Az előnézeti rajz aránya (Rendering.swift `boardSVG` `aspect`): a bélyegkép és az oldaltérkép keret aránya.
    package static let aspect = Double(width) / Double(height)
    static let quality = 75

    /// A két eszköz útvonala, ha mindkettő megvan.
    static let tools: (rsvg: String, cwebp: String)? = {
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        func find(_ name: String) -> String? {
            folders.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
        }
        guard let rsvg = find("rsvg-convert"), let cwebp = find("cwebp") else { return nil }
        return (rsvg, cwebp)
    }()

    package static var available: Bool { tools != nil }

    /// `source`: SVG-előnézet vagy kép (PNG, JPEG, GIF, SVG); `target`: a kész `.webp` (atomi cserével). A forrás
    /// középről vágva tölti ki a képet.
    @discardableResult
    package static func thumbnail(source: URL, to target: URL) -> Bool {
        guard let tools, var content = try? Data(contentsOf: source) else { return false }
        // A forrás data URI-ként a burkoló SVG-ben: nincs ideiglenes mappa, és a librsvg semmilyen más fájlt nem olvas.
        let types = ["svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif"]
        guard let type = types[source.pathExtension.lowercased()] else { return false }
        // A kész képen olvashatatlanul apró szöveg kimarad (a konvertálás idejének nagy része a szöveg).
        if type == "image/svg+xml" { content = withoutSmallText(content) }
        let href = "data:" + type + ";base64," + content.base64EncodedString()
        let wrapper = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
              <image width="\(width)" height="\(height)" preserveAspectRatio="xMidYMid slice" href="\(href)" xlink:href="\(href)"/>
            </svg>
            """
        // A WebP először egy ideiglenes névre készül a cél mellett, onnan atomi cserével kerül a helyére.
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".webp")
        defer { try? manager.removeItem(at: staged) }
        guard pipeline(tools, svg: Data(wrapper.utf8), output: staged), manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }

    /// Ennél kisebb betű (a kész bélyegképen, képpontban) nem olvasható, ezért nem rajzolódik ki: normál vastagságnál 4,
    /// félkövérnél (címsor, dobozcím) 3 képpont. Mérés és próbaképek: docs/belyegkep-szoveg-plan.md.
    package static let textLimit = 4.0, boldTextLimit = 3.0
    /// Az elhagyott sor helyén halvány sáv („greeking”): a sor színével, ekkora átlátszatlansággal, hogy a doboz ne
    /// tűnjön üresnek. A sáv szélessége a sor betűinek számából becsült (átlagos betűszélesség × betűk).
    package static let greekingOpacity = 0.4

    /// A lap előnézeti rajza (`boardSVG`) a bélyegképhez: a kész képen olvashatatlanul apró szöveg nélkül. A bélyegkép
    /// idejének nagy részét a szöveg viszi el (1000 doboznál 1,2 mp-ből 1 mp), miközben sok doboznál egy betű sem
    /// olvasható. A döntés soronként születik (a sorok felső szintű, saját helyű `tspan`-ok), a betűméretből, a
    /// csoportok nagyításából és a rajz kicsinyítéséből: a nagy betűs címsor megmarad akkor is, ha a doboz többi
    /// szövege kimarad. Más (nem a rajzolónktól származó) SVG változatlan marad: ott a betűméret stíluslapból is jöhet.
    package static func withoutSmallText(_ svg: Data, width: Int = PreviewRaster.width, height: Int = PreviewRaster.height) -> Data {
        let bytes = [UInt8](svg)
        let count = bytes.count
        struct Tag { var start = 0, end = 0, closing = false, selfClosing = false, name = 0..<0, attributes = 0..<0 }
        let lt = UInt8(ascii: "<"), gt = UInt8(ascii: ">"), slash = UInt8(ascii: "/"), quote = UInt8(ascii: "\""), apostrophe = UInt8(ascii: "'")
        func isSpace(_ byte: UInt8) -> Bool { byte == 32 || byte == 9 || byte == 10 || byte == 13 }
        // A következő elemcímke `from`-tól (megjegyzés, feldolgozási utasítás, DOCTYPE kimarad); `limit`: eddig keres.
        func nextTag(_ from: Int, _ limit: Int) -> Tag? {
            var i = from
            while i < limit {
                guard bytes[i] == lt else { i += 1; continue }
                guard i + 1 < limit else { return nil }
                let next = bytes[i + 1]
                if next == UInt8(ascii: "!") || next == UInt8(ascii: "?") {
                    let comment = i + 3 < limit && bytes[i + 2] == UInt8(ascii: "-") && bytes[i + 3] == UInt8(ascii: "-")
                    i += 2
                    while i < limit, !(bytes[i] == gt && (!comment || (bytes[i - 1] == UInt8(ascii: "-") && bytes[i - 2] == UInt8(ascii: "-")))) { i += 1 }
                    i += 1
                    continue
                }
                var tag = Tag()
                tag.start = i
                var j = i + 1
                if j < limit, bytes[j] == slash { tag.closing = true; j += 1 }
                let nameStart = j
                while j < limit, !isSpace(bytes[j]), bytes[j] != gt, bytes[j] != slash { j += 1 }
                tag.name = nameStart..<j
                let attributeStart = j
                var open: UInt8 = 0
                while j < limit, open != 0 || bytes[j] != gt {
                    if open != 0 { if bytes[j] == open { open = 0 } } else if bytes[j] == quote || bytes[j] == apostrophe { open = bytes[j] }
                    j += 1
                }
                guard j < limit else { return nil }
                tag.selfClosing = j > attributeStart && bytes[j - 1] == slash
                tag.attributes = attributeStart..<(tag.selfClosing ? j - 1 : j)
                tag.end = j + 1
                return tag
            }
            return nil
        }
        func named(_ tag: Tag, _ name: StaticString) -> Bool {
            name.withUTF8Buffer { tag.name.count == $0.count && bytes[tag.name].elementsEqual($0) }
        }
        // Egy attribútum értéke (idézőjelek nélkül).
        func value(_ tag: Tag, _ name: StaticString) -> String? {
            name.withUTF8Buffer { wanted -> String? in
                var i = tag.attributes.lowerBound
                let end = tag.attributes.upperBound
                while i < end {
                    while i < end, isSpace(bytes[i]) { i += 1 }
                    let start = i
                    while i < end, bytes[i] != UInt8(ascii: "="), !isSpace(bytes[i]) { i += 1 }
                    let key = start..<i
                    while i < end, isSpace(bytes[i]) { i += 1 }
                    guard i < end, bytes[i] == UInt8(ascii: "=") else { continue }
                    i += 1
                    while i < end, isSpace(bytes[i]) { i += 1 }
                    guard i < end, bytes[i] == quote || bytes[i] == apostrophe else { continue }
                    let mark = bytes[i]
                    i += 1
                    let from = i
                    while i < end, bytes[i] != mark { i += 1 }
                    if key.count == wanted.count, bytes[key].elementsEqual(wanted) { return String(decoding: bytes[from..<i], as: UTF8.self) }
                    i += 1
                }
                return nil
            }
        }
        func numbers(_ text: Substring) -> [Double] {
            text.split(whereSeparator: { !($0.isNumber || $0 == "." || $0 == "-" || $0 == "e" || $0 == "+") }).compactMap { Double($0) }
        }
        func number(_ text: String?) -> Double? { text.flatMap { numbers(Substring($0)).first } }
        func weight(_ text: String?) -> Double? {
            guard let text else { return nil }
            return text == "bold" || text == "bolder" ? 700 : text == "normal" || text == "lighter" ? 400 : Double(text)
        }
        // A `transform` nagyítása (scale, matrix); eltolás és forgatás nem számít.
        func zoom(_ text: String?) -> Double {
            guard let text, text.contains("scale(") || text.contains("matrix(") else { return 1 }
            var factor = 1.0
            for part in text.split(separator: ")") {
                guard let open = part.firstIndex(of: "(") else { continue }
                let n = numbers(part[part.index(after: open)...])
                if part[..<open].hasSuffix("scale"), let a = n.first { factor *= abs(a * (n.count > 1 ? n[1] : a)).squareRoot() }
                else if part[..<open].hasSuffix("matrix"), n.count >= 4 { factor *= abs(n[0] * n[3] - n[1] * n[2]).squareRoot() }
            }
            return factor
        }
        let closeText = Array("</text>".utf8)
        func textEnd(_ from: Int) -> Int? {
            var i = from
            while i + closeText.count <= count {
                if bytes[i] == lt, bytes[i + 1] == slash, bytes[i..<(i + closeText.count)].elementsEqual(closeText) { return i }
                i += 1
            }
            return nil
        }
        func blank(_ range: Range<Int>) -> Bool { range.isEmpty || bytes[range].allSatisfy(isSpace) }

        var output: [UInt8] = []
        var copied = 0, position = 0, changed = false
        var stack: [(font: Double, weight: Double, scale: Double, anchor: String, fill: String)] = []
        func drop(_ range: Range<Int>) {
            if !changed { output.reserveCapacity(count); changed = true }
            output.append(contentsOf: bytes[copied..<range.lowerBound])
            copied = range.upperBound
        }
        func insert(_ text: String, at index: Int) {
            guard !text.isEmpty else { return }
            if !changed { output.reserveCapacity(count); changed = true }
            output.append(contentsOf: bytes[copied..<index])
            copied = index
            output.append(contentsOf: Array(text.utf8))
        }
        // A betűk száma egy szakaszban (címkék nélkül; a karakterhivatkozás egy betű).
        func letters(_ range: Range<Int>) -> Int {
            var total = 0, i = range.lowerBound, inTag = false
            while i < range.upperBound {
                let byte = bytes[i]
                if inTag { if byte == gt { inTag = false } }
                else if byte == lt { inTag = true }
                else if byte == UInt8(ascii: "&") {
                    total += 1
                    while i < range.upperBound, bytes[i] != UInt8(ascii: ";") { i += 1 }
                } else if byte & 0xC0 != 0x80, !isSpace(byte) || total > 0 { total += 1 }
                i += 1
            }
            return total
        }
        func format(_ value: Double) -> String {
            let rounded = (value * 10).rounded() / 10
            return rounded == rounded.rounded() && abs(rounded) < 1e15 ? String(Int(rounded)) : String(rounded)
        }
        // Egy sor sávja: alapvonal (x, y), betűméret, igazítás, szín és a betűk száma.
        func bar(x: Double, y: Double, size: Double, weight: Double, anchor: String, fill: String, letters: Int) -> String {
            guard letters > 0, size > 0 else { return "" }
            let width = Double(letters) * size * (weight >= 600 ? 0.58 : 0.52), height = size * 0.45
            let left = anchor == "middle" ? x - width / 2 : anchor == "end" ? x - width : x
            return "<rect x=\"\(format(left))\" y=\"\(format(y - size * 0.55))\" width=\"\(format(width))\" height=\"\(format(height))\" rx=\"\(format(height / 2))\" fill=\"\(fill)\"/>"
        }
        func greeking(_ bars: [String], transform: String?) -> String {
            let joined = bars.joined()
            guard !joined.isEmpty else { return "" }
            return "<g class=\"greeking\" opacity=\"\(greekingOpacity)\"" + (transform.map { " transform=\"\($0)\"" } ?? "") + ">" + joined + "</g>"
        }
        while let tag = nextTag(position, count) {
            position = tag.end
            if tag.closing { if !stack.isEmpty { stack.removeLast() }; continue }
            var (font, bold, scale, anchor, fill) = stack.last ?? (16, 400, 1, "start", "#000")
            if let own = number(value(tag, "font-size")) { font = own }
            if let own = weight(value(tag, "font-weight")) { bold = own }
            if let own = value(tag, "text-anchor") { anchor = own }
            if let own = value(tag, "fill"), own != "none" { fill = own }
            scale *= zoom(value(tag, "transform"))
            if named(tag, "svg") {
                let box = value(tag, "viewBox").map { numbers(Substring($0)) } ?? []
                if stack.isEmpty {
                    // Csak a saját rajzolónk képe (Rendering.swift boardSVG); a kicsinyítés a kép kitöltéséből (slice).
                    guard value(tag, "class")?.contains("passive-canvas") == true, box.count == 4, box[2] > 0, box[3] > 0 else { return svg }
                    scale = max(Double(width) / box[2], Double(height) / box[3])
                } else if box.count == 4, box[2] > 0, box[3] > 0, let w = number(value(tag, "width")), let h = number(value(tag, "height")) {
                    scale *= min(w / box[2], h / box[3])
                }
            } else if stack.isEmpty { return svg }
            guard named(tag, "text"), !tag.selfClosing else {
                if !tag.selfClosing { stack.append((font, bold, scale, anchor, fill)) }
                continue
            }
            guard let end = textEnd(tag.end) else { break }
            func small(_ size: Double, _ weight: Double) -> Bool { size * scale < (weight >= 600 ? boldTextLimit : textLimit) }
            // A sorok: felső szintű `tspan`-ok (bennük a kiemelések beágyazva); `loose`: szöveg a `tspan`-okon kívül.
            typealias Line = (range: Range<Int>, size: Double, weight: Double, placed: Bool, x: Double, y: Double, anchor: String, fill: String)
            var lines: [Line] = []
            var depth = 0, loose = false, looseLetters = 0, at = tag.end
            var line: Line = (0..<0, 0, 0, false, 0, 0, anchor, fill)
            while let inner = nextTag(at, end) {
                if depth == 0, !blank(at..<inner.start) { loose = true; looseLetters += letters(at..<inner.start) }
                at = inner.end
                guard named(inner, "tspan"), !inner.selfClosing else { continue }
                if inner.closing {
                    depth -= 1
                    if depth == 0 { line.range = line.range.lowerBound..<inner.end; lines.append(line) }
                } else {
                    let size = number(value(inner, "font-size"))
                    if depth == 0 {
                        let x = number(value(inner, "x")), y = number(value(inner, "y"))
                        line = (inner.start..<inner.start, size ?? font, weight(value(inner, "font-weight")) ?? bold, x != nil && y != nil, x ?? 0, y ?? 0,
                                value(inner, "text-anchor") ?? anchor, value(inner, "fill").flatMap { $0 == "none" ? nil : $0 } ?? fill)
                    } else if let size { line.size = max(line.size, size) }
                    depth += 1
                }
            }
            if depth == 0, !blank(at..<end) { loose = true; looseLetters += letters(at..<end) }
            func barOf(_ item: Line) -> String {
                item.placed ? bar(x: item.x, y: item.y, size: item.size, weight: item.weight, anchor: item.anchor, fill: item.fill, letters: letters(item.range)) : ""
            }
            let after = end + closeText.count
            if (!loose || small(font, bold)) && lines.allSatisfy({ small($0.size, $0.weight) }) {
                drop(tag.start..<after)
                // A sorok helyén halvány sáv (a szöveg saját nagyítása / forgatása a csoportra kerül).
                var bars = lines.map(barOf)
                if loose, let x = number(value(tag, "x")), let y = number(value(tag, "y")) {
                    bars.append(bar(x: x, y: y, size: font, weight: bold, anchor: anchor, fill: fill, letters: looseLetters))
                }
                insert(greeking(bars, transform: value(tag, "transform")), at: after)
            } else {
                // A saját helyű (x és y) sor a többitől függetlenül elhagyható; a folytatólagos sor marad.
                let dropped = lines.filter { $0.placed && small($0.size, $0.weight) }
                for item in dropped { drop(item.range) }
                insert(greeking(dropped.map(barOf), transform: value(tag, "transform")), at: after)
            }
            position = end + closeText.count
        }
        guard changed else { return svg }
        output.append(contentsOf: bytes[copied...])
        return Data(output)
    }

    /// Raszterkép (PNG, JPEG, WebP) kicsinyített WebP-másolata legfeljebb `width` képpont szélesre (kisebbet nem nagyít):
    /// a lap rajzába ágyazott .web-képekhez (Model.swift `makeWebEmbed`). Csak `cwebp` kell hozzá.
    package static func shrink(source: URL, to target: URL, width: Int) -> Bool {
        guard let tools else { return false }
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".webp")
        defer { try? manager.removeItem(at: staged) }
        let wide = WebScreenshot.pixelSize(source).map { $0.width > width } ?? true
        slots.wait()
        defer { slots.signal() }
        guard run(tools.cwebp, ["-quiet", "-q", String(quality), "-m", "4"] + (wide ? ["-resize", String(width), "0"] : []) + ["-o", staged.path, "--", source.path]),
              manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }

    /// Háttérben (a kérés nem vár rá): ugyanarra a célra egyszerre csak egy konvertálás fut.
    package static func refresh(source: URL, to target: URL) {
        guard running.withLock({ $0.insert(target.path).inserted }) else { return }
        DispatchQueue.global(qos: .utility).async {
            thumbnail(source: source, to: target)
            running.withLock { _ = $0.remove(target.path) }
        }
    }
    static let running = Locked<Set<String>>([])

    /// A rajzban a laplinkes előnézet-dobozok képcímeinek (`/api/thumbnail/…`) cseréje: `images` kulcsa a cím, értéke a
    /// data URI. A kép a dobozt tölti ki (Rendering.swift `nodeSVG`: `preserveAspectRatio` slice).
    package static func replaceLinkThumbs(_ svg: String, images: [String: String]) -> String {
        guard !images.isEmpty else { return svg }
        let pattern = try! NSRegularExpression(pattern: #"href="(/api/thumbnail/[^"]*)""#)
        let source = svg as NSString
        var output = "", position = 0
        for match in pattern.matches(in: svg, range: NSRange(location: 0, length: source.length)) {
            guard let data = images[source.substring(with: match.range(at: 1))] else { continue }
            output += source.substring(with: NSRange(location: position, length: match.range.location - position))
            output += "href=\"" + data + "\""
            position = match.range.location + match.range.length
        }
        guard position > 0 else { return svg }
        return output + source.substring(from: position)
    }

    /// Egyszerre legfeljebb ennyi konvertálás fut (a többi kivárja a sorát): egy oldalnyi hiányzó kép sem terheli túl a
    /// szervert.
    static let slots = DispatchSemaphore(value: 2)

    /// A két program egymás után, ideiglenes fájlokon át (SVG → PNG → WebP), programonként legfeljebb 20 mp-ig; siker:
    /// mindkettő 0-s kilépési kóddal. Cső (pipe) nincs: egy közben indított másik folyamat örökölhetné a cső végét, és
    /// akkor a program sosem kapna fájlvéget (a konvertálás az időkorlátig elakadt).
    private static func pipeline(_ tools: (rsvg: String, cwebp: String), svg: Data, output: URL) -> Bool {
        slots.wait()
        defer { slots.signal() }
        let manager = FileManager.default
        let work = manager.temporaryDirectory.appendingPathComponent("thinknodes-raster-" + UUID().uuidString)
        let input = work.appendingPathExtension("svg"), png = work.appendingPathExtension("png")
        defer {
            try? manager.removeItem(at: input)
            try? manager.removeItem(at: png)
        }
        guard (try? svg.write(to: input)) != nil else { return false }
        // `--unlimited`: a burkoló SVG a forrást data URI-ként viszi; 10 MB fölött (beágyazott képekkel teli előnézet) a
        // librsvg XML-korlátja miatt a konvertálás különben meghiúsul.
        return run(tools.rsvg, ["--unlimited", "-w", String(width), "-h", String(height), "-f", "png", "-o", png.path, input.path])
            && run(tools.cwebp, ["-quiet", "-q", String(quality), "-m", "4", "-o", output.path, "--", png.path])
    }

    /// Egy program futtatása bemenet és kimenet nélkül, legfeljebb 20 mp-ig.
    static func run(_ program: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { return false }
        if finished.wait(timeout: .now() + 20) == .timedOut { process.terminate(); return false }
        return process.terminationReason == .exit && process.terminationStatus == 0
    }
}

/// Közösségi előnézet (Facebook, LinkedIn, X stb.: Open Graph `og:image`): a lap rajza 1200 × 630-as PNG-ként, a laphoz
/// illesztve (egészében, középre, a lap háttérszínén). Csak `rsvg-convert` kell hozzá; ha nincs, a hívó nem ad képet.
package enum SocialImage {
    package static let width = 1200, height = 630
    /// A lap rajzának helye a képen (körben 30 képpont margó).
    static let innerWidth = width - 60, innerHeight = height - 60

    static let rsvg: String? = {
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        return folders.map { $0 + "/rsvg-convert" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    package static var available: Bool { rsvg != nil }

    /// Egy SVG rajz PNG-ként, `width` képpont szélesen (az arány marad); nil, ha nincs `rsvg-convert`, vagy nem sikerült.
    /// Az MCP `view_sheet` eszköze ezzel mutatja meg a lapot a külső AI-nak. JavaScript nem fut; a dobozokba ágyazott
    /// HTML-t (táblázat, szövegfájl tartalma) a librsvg nem rajzolja ki. `height`: a kép ebbe a keretbe fér bele.
    package static func png(svg: String, width: Int, height: Int? = nil) -> Data? {
        guard let rsvg else { return nil }
        let manager = FileManager.default
        let work = manager.temporaryDirectory.appendingPathComponent("thinknodes-view-" + UUID().uuidString)
        let input = work.appendingPathExtension("svg"), output = work.appendingPathExtension("png")
        defer {
            try? manager.removeItem(at: input)
            try? manager.removeItem(at: output)
        }
        guard (try? Data(svg.utf8).write(to: input)) != nil else { return nil }
        PreviewRaster.slots.wait()
        defer { PreviewRaster.slots.signal() }
        guard PreviewRaster.run(rsvg, ["--unlimited", "-w", String(width)] + (height.map { ["-h", String($0)] } ?? []) + ["-a", "-f", "png", "-o", output.path, input.path]) else { return nil }
        return try? Data(contentsOf: output)
    }

    /// `svg`: a lap rajza; `background`: a lap háttérszíne; `target`: a kész PNG helye (atomi cserével).
    @discardableResult
    package static func render(svg: Data, background: String, to target: URL) -> Bool {
        guard let rsvg else { return false }
        let href = "data:image/svg+xml;base64," + svg.base64EncodedString()
        let color = background.range(of: #"^#[0-9a-fA-F]{3,8}$"#, options: .regularExpression) != nil ? background : "#ffffff"
        let wrapper = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
              <rect width="100%" height="100%" fill="\(color)"/>
              <image x="30" y="30" width="\(innerWidth)" height="\(innerHeight)" preserveAspectRatio="xMidYMid meet" href="\(href)" xlink:href="\(href)"/>
            </svg>
            """
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".png")
        defer { try? manager.removeItem(at: staged) }
        // A burkoló SVG ideiglenes fájlban (cső nélkül, lásd PreviewRaster `pipeline`).
        let input = manager.temporaryDirectory.appendingPathComponent("thinknodes-social-" + UUID().uuidString + ".svg")
        defer { try? manager.removeItem(at: input) }
        guard (try? Data(wrapper.utf8).write(to: input)) != nil,
              PreviewRaster.run(rsvg, ["--unlimited", "-w", String(width), "-h", String(height), "-f", "png", "-o", staged.path, input.path]),
              manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }
}

/// Egyszerű zárolt érték (a háttérben futó konvertálások nyilvántartásához).
package final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    package init(_ value: Value) { self.value = value }
    package func withLock<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}
