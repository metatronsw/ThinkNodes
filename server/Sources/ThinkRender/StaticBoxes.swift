import Foundation
import ThinkHighlight
import ThinkTable
import cmark_gfm
import cmark_gfm_extensions

// Önálló SVG (letöltés, előnézet, főoldali kártya): a fájldobozok, a grafikon és a megjegyzések tiszta SVG-ként
// (`<text>`, `<rect>`, `<image>`, `<clipPath>`), foreignObject és stíluslap nélkül. Így minden SVG-olvasó (böngésző
// `<img>`-ként is, librsvg, Inkscape, Figma) ugyanazt rajzolja. A méretek és színek a szerkesztő CSS-ének párjai
// (Public/app.css: .node-file, .node-note, .tn-table, .node-csv, .md-github, .node-comment, .node-audio, .node-document;
// Public/chart.js). A betűszélességet becsüljük (letterWidth); a táblázat és a CSV egyenközű, ott a „…”-os rövidítés pontos.
// A megtekintő (interaktív) oldal továbbra is a HTML-es változatot kapja (Rendering.swift fileBox, chartBox).

package let staticSans = "system-ui, -apple-system, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif"
/// A sima szövegfájl és a kódfájl betűje (app.css .node-plain, .node-code és a benne álló `code`: SF Mono, betűszélesség
/// 0,618 em, sormagasság 1,4 em). A kódé is név szerint megy: a `monospace` SVG-képben Safariban Courier, a lapon Menlo.
package let staticPlainMono = "ui-monospace, SFMono-Regular, Menlo, monospace"
/// A markdown kódrészleteinek betűje (generic monospace – Macen Menlo, 0,602 em).
package let monoAdvance = 0.602, plainMonoAdvance = 0.618
/// Az alapvonal a sor közepe alatt, a betűméret arányában (Chrome és Safari élő tartalmán mérve, 2026-12-17): a rendszerbetűé
/// és az egyenközűé. A nyugalmi kép sorai így ott állnak, ahol a kijelölt doboz sorai.
private let sansDrop = 0.375, monoDrop = 0.335
/// A szöveg- és kódfájl sorának magassága: 1,4 em, egész képpontra lefelé kerekítve (app.css .node-code, .node-plain:
/// `round(down, 1.4em, 1px)` – a Safari a tört sormagasságot egyébként is egészre vágja).
package func monoLineHeight(_ size: Double) -> Double { max(1, (size * 1.4 + 0.0001).rounded(.down)) }

/// Füzetlapon az egyenközű jegyzet (szöveg, kód, nyers .md) sorköze és vonaltávolsága: 1,6 em, egész képpontra lefelé kerekítve
/// (editor.js notebookRule; a Safari a tört sormagasságot kerekíti, a szöveg elcsúszott volna a vonalaktól).
package func notebookPitch(_ size: Double) -> Double { max(1, (size * 1.6 + 0.0001).rounded(.down)) }

/// Az egyenközű sor alapvonala a sor tetejétől, ahogy a néző böngészője számolja: a betű fölső és alsó magassága kerekítve, a maradék
/// hely fele lefelé kerekítve kerül fölé. A két böngésző más betűmagassággal dolgozik (Chrome: 0,9525 / 0,24 em, Safari: 0,9668 / 0,2109 em),
/// és a kerekítés a kijelző (Chrome), illetve a nagyított réteg (Safari, font-zoom.js) képpontjára megy; 8–64 px-es betűn mérve, 2026-12-17.
/// A szerkesztő nyugalmi képén kívül (export, bélyegkép) az arányos érték marad.
private func monoBaseline(size: Double, lineHeight: Double) -> Double {
    guard StaticRest.contentOnly else { return lineHeight / 2 + size * monoDrop }
    let zoom = StaticRest.fontZoom, grain = Double(StaticRest.webkit ? max(1, zoom) : max(1, abs(zoom)))
    let metrics = StaticRest.webkit ? (up: 0.9668, down: 0.2109) : (up: 0.9525, down: 0.24)
    let up = (size * metrics.up * grain).rounded(), down = (size * metrics.down * grain).rounded()
    return (((lineHeight * grain - up - down) / 2).rounded(.down) + up) / grain
}

/// Rövid SVG-szám: legfeljebb két tizedes, a záró nullák nélkül (a fájl mérete miatt; a rajzhoz elég pontos).
private func n(_ value: Double) -> String {
    let rounded = (value * 100).rounded() / 100
    if rounded == rounded.rounded() { return String(Int(rounded)) }
    var text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), rounded)
    while text.hasSuffix("0") { text.removeLast() }
    return text
}

// MARK: - Színek

/// `#rgb`, `#rrggbb`, `#rrggbbaa` → `#rrggbb`; más alak: nil.
package func hexColor(_ value: String?) -> String? {
    guard let value, value.hasPrefix("#"), value.dropFirst().allSatisfy(\.isHexDigit) else { return nil }
    switch value.count {
    case 4: return "#" + value.dropFirst().map { "\($0)\($0)" }.joined()
    case 7: return value.lowercased()
    case 9: return String(value.prefix(7)).lowercased()
    default: return nil
    }
}

private func channels(_ color: String) -> (Double, Double, Double)? {
    guard let hex = hexColor(color), let value = Int(hex.dropFirst(), radix: 16) else { return nil }
    return (Double((value >> 16) & 255) / 255, Double((value >> 8) & 255) / 255, Double(value & 255) / 255)
}

private func hexString(_ r: Double, _ g: Double, _ b: Double) -> String {
    "#" + [r, g, b].map { String(format: "%02x", Int((min(1, max(0, $0)) * 255).rounded())) }.joined()
}

/// CSS `color-mix(in srgb, a amount, b)`; ha valamelyik nem `#hex`, nil.
package func mixedColor(_ a: String, _ amount: Double, _ b: String) -> String? {
    guard let x = channels(a), let y = channels(b) else { return nil }
    return hexString(x.0 * amount + y.0 * (1 - amount), x.1 * amount + y.1 * (1 - amount), x.2 * amount + y.2 * (1 - amount))
}

/// CSS `color-mix(in oklab, a amount, b)` (a kódszínezés színei, CodeHighlight.colourRules).
package func oklabMix(_ a: String, _ amount: Double, _ b: String) -> String? {
    guard let x = channels(a), let y = channels(b) else { return nil }
    func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    func gamma(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
    func lab(_ c: (Double, Double, Double)) -> (Double, Double, Double) {
        let (r, g, b) = (linear(c.0), linear(c.1), linear(c.2))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }
    let p = lab(x), q = lab(y)
    let L = p.0 * amount + q.0 * (1 - amount), A = p.1 * amount + q.1 * (1 - amount), B = p.2 * amount + q.2 * (1 - amount)
    let l = pow(L + 0.3963377774 * A + 0.2158037573 * B, 3)
    let m = pow(L - 0.1055613458 * A - 0.0638541728 * B, 3)
    let s = pow(L - 0.0894841775 * A - 1.2914855480 * B, 3)
    return hexString(gamma(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                     gamma(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                     gamma(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
}

/// Sötét-e a szín (chart.js isDarkColor).
package func isDarkColor(_ color: String?) -> Bool {
    guard let c = channels(color ?? "") else { return false }
    return 0.299 * c.0 + 0.587 * c.1 + 0.114 * c.2 < 0.45
}

/// Vonal a tinta és a felület keverékéből; ha a felület nem ismert, a tinta áttetszően.
private func lineInk(_ ink: String, _ amount: Double, over paper: String?) -> String {
    if let paper, let mixed = mixedColor(ink, amount, paper) { return "stroke=\"\(mixed)\"" }
    return "stroke=\"\(escaped(ink))\" stroke-opacity=\"\(n(amount))\""
}

// MARK: - Szöveg

/// Egy szövegcsoport közös betűje, mérete és színe: a csoport elemei csak az eltérést írják ki (a fájl mérete miatt).
private struct TextDefaults {
    package var family: String
    package var size: Double
    package var color: String
    package func group(_ content: String) -> String {
        content.isEmpty ? "" : "<g font-family=\"\(family)\" font-size=\"\(n(size))\" fill=\"\(escaped(color))\" xml:space=\"preserve\" style=\"white-space:pre\">\(content)</g>"
    }
}

/// Egy `<text>` elem; `defaults`: a csoport közös tulajdonságai (ezek kimaradnak).
private func plainText(_ text: String, x: Double, y: Double, size: Double, color: String, weight: Int = 400,
                       anchor: String = "start", family: String = staticSans, extra: String = "", defaults: TextDefaults? = nil) -> String {
    let anchorAttribute = anchor == "start" ? "" : " text-anchor=\"\(anchor)\""
    let weightAttribute = weight == 400 ? "" : " font-weight=\"\(weight)\""
    var shared = ""
    if defaults?.family != family { shared += " font-family=\"\(family)\"" }
    if defaults?.size != size { shared += " font-size=\"\(n(size))\"" }
    if defaults?.color != color { shared += " fill=\"\(escaped(color))\"" }
    if defaults == nil { shared += " xml:space=\"preserve\"" }
    return "<text x=\"\(n(x))\" y=\"\(n(y))\"\(shared)\(weightAttribute)\(anchorAttribute)\(extra)>\(escaped(text))</text>"
}

/// Felület-ikon (Public/icons.svg) a megadott helyen és méretben; az önálló SVG a szimbólumokat beágyazza (inlineIcons).
private func staticIcon(_ name: String, x: Double, y: Double, size: Double, color: String, opacity: Double = 1) -> String {
    "<svg x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(size))\" height=\"\(n(size))\" viewBox=\"0 0 24 24\" color=\"\(escaped(color))\"\(opacity < 1 ? " opacity=\"\(n(opacity))\"" : "")><use href=\"/icons.svg#\(name)\"/></svg>"
}

/// Rövidítés „…”-tal a megadott szélességre (text-overflow: ellipsis).
/// A táblázat egyenközű betűvel áll (gridSVG, app.css .tn-table): minden betű `plainMonoAdvance` széles.
private func fitted(_ text: String, size: Double, available: Double) -> String {
    let advance = size * plainMonoAdvance, room = Int(((available + 1e-6) / advance).rounded(.down))
    if text.count <= room { return text }
    return room < 1 ? "" : String(text.prefix(room - 1)) + "…"
}

private func measured(_ text: String, size: Double, weight: Int = 400) -> Double { sansWidth(text, size: size, weight: weight) }

/// Sima szöveg egy sora a kirajzoláshoz (a doboz megjegyzése).
private struct StaticLine {
    package var text: String
    package var size: Double
    package var top: Double
    package var height: Double
}

/// Sima szövegsorok SVG-je; `left`, `top`: a terület bal felső sarka, `width`: a szélessége; `align`: left / center / right.
private func plainLinesSVG(_ lines: [StaticLine], left: Double, top: Double, width: Double, align: LabelAlignment, color: String) -> String {
    let defaults = TextDefaults(family: staticSans, size: lines.first?.size ?? 13, color: color)
    var texts = ""
    for line in lines where !line.text.isEmpty {
        let baseline = top + line.top + line.height / 2 + line.size * 0.35
        let (x, anchor): (Double, String)
        switch align {
        case .left: (x, anchor) = (left, "start")
        case .center: (x, anchor) = (left + width / 2, "middle")
        case .right: (x, anchor) = (left + width, "end")
        }
        texts += plainText(line.text, x: x, y: baseline, size: line.size, color: color, anchor: anchor, defaults: defaults)
    }
    return defaults.group(texts)
}

// MARK: - GitHub-nézet (.md fájldoboz)

/// A .md fájl képhivatkozásának címe a fájl címe mellett (`file`: a .md letöltési / megjelenítési címe): https cím úgy,
/// ahogy van; relatív név (alkönyvtár, `..`, lekérdezés nélkül) a .md fájl mappájából – a mellékletcímben a `name=`
/// értéke cserélődik, közös könyvtárbeli fájlnál a cím utolsó tagja. Más (data:, javascript:, abszolút útvonal): nil.
package func markdownImageAddress(_ raw: String, beside file: String) -> String? {
    let value = raw.trimmingCharacters(in: .whitespaces)
    if let url = URL(string: value), url.scheme?.lowercased() == "https", url.host != nil { return value }
    let name = value.removingPercentEncoding ?? value
    guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), !name.contains(":"), !name.hasPrefix("."), !value.contains("?"),
          !value.contains("#") else { return nil }
    if let range = file.range(of: "name=", options: .backwards), file[..<range.lowerBound].hasSuffix("&") || file[..<range.lowerBound].hasSuffix("?") {
        return String(file[..<range.upperBound]) + encodeQuery(name)
    }
    guard !file.contains("?"), let slash = file.lastIndex(of: "/") else { return nil }
    return String(file[...slash]) + (name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name)
}

/// A GitHub-nézet szövegdarabja: a formázás és (kódblokkon kívül) a lábjegyzet-hivatkozás felső indexe.
private struct GitHubRun {
    package var text: String
    package var bold = false, italic = false, code = false, link = false, strike = false, sup = false
    /// Kép helyettesítő szövege (alt): dőlt, halvány.
    package var image = false
}

/// A .md fájldoboz GitHub-nézete tiszta SVG-ben (Rendering.swift githubMarkdownHTML és app.css .md-github párja): ugyanaz a
/// cmark-gfm elemzés (táblázat, áthúzás, automatikus link, feladatlista, lábjegyzet), a CSS méreteivel: a doboz betűmérete
/// (`base`, a dobozon .node-note > .md-github: 1em),
/// 1,5-ös sorköz, blokkok alatt 16 px, címsor 24 / 16 px, h1–h2 alatt vonal, lista 2em behúzással, idézet bal sávval,
/// kódblokk háttérrel és a ThinkHighlight színeivel, táblázat kerettel és sávozással. A betűszélesség becsült (sansLetter).
/// Az eredmény elemei a tartalom tetejétől mért helyükkel; a hívó a látható részt válogatja ki (görgetés).
/// `pitch`: füzetlap
/// (app.css .paper-notebook .md-github) – minden blokk a vonalazás sorközére kerül, a sor a vonalon áll.
/// `wraps`: tördelés nélkül (`noWrap`) a sorok egyben maradnak; a `widest` a leghosszabb sor jobb széle.
/// `imageAddress`: a csak képekből álló bekezdés képei valódi képként (`<image class="md-image">`, a teljes szélességben,
/// 16:9-es, legfeljebb 400 px magas helyen, arányosan beleillesztve – a kép saját mérete itt nem ismert); a hívó adja a kép
/// címét a forrásbeli hivatkozásából (nil: a kép marad az alt szövegével). Nélküle minden kép az alt szövegével látszik.
package func githubMarkdownSVG(_ source: String, left: Double, top: Double, width: Double, ink: String, surface: String?, base: Double = 14,
                               pitch: Double? = nil, wraps: Bool = true, imageAddress: ((String) -> String?)? = nil)
    -> (pieces: [(top: Double, bottom: Double, svg: String)], height: Double, widest: Double) {
    let paper = surface ?? "#ffffff"
    let lineColor = mixedColor(ink, 0.18, paper) ?? ink, soft = mixedColor(ink, 0.07, paper) ?? paper
    let dim = mixedColor(ink, 0.65, paper) ?? ink, linkColor = oklabMix(ink, 0.35, "#0969da") ?? ink
    // Listabehúzás (2em), az idézet vonala (.25em) és belső margója (1em), app.css .md-github.
    let indent = 2 * base, bar = base * 0.25
    let lineHeight = pitch.map { $0 / base } ?? 1.5, codeSize = pitch == nil ? base * 0.85 : base
    var pieces: [(top: Double, bottom: Double, svg: String)] = []
    var y = 0.0, pending = 0.0, started = false, widest = 0.0
    var footnotes: [String: Int] = [:], definitions: [UnsafeMutablePointer<cmark_node>] = []
    /// Füzetlapon a hely a következő sorközre kerekítve, a margó egy sorköz (app.css: `> * + * { margin-top: var(--pitch) }`).
    func snap(_ value: Double) -> Double { pitch.map { ($0 * (value / $0 - 0.001).rounded(.up)) } ?? value }
    func span(_ height: Double) -> Double { pitch.map { $0 * max(1, (height / $0 - 0.001).rounded(.up)) } ?? height }

    /// A blokk eleje: a függő (összevont) margó után; a tartalom legelején nincs margó.
    func open(_ margin: Double) {
        if started { y += pitch != nil ? (max(pending, margin) > 0 ? pitch! : 0) : max(pending, margin) }
        y = snap(y); started = true; pending = 0
    }
    func text(_ node: UnsafeMutablePointer<cmark_node>) -> String { cmark_node_get_literal(node).map { String(cString: $0) } ?? "" }
    func typeName(_ node: UnsafeMutablePointer<cmark_node>) -> String { String(cString: cmark_node_get_type_string(node)) }
    func children(_ node: UnsafeMutablePointer<cmark_node>) -> [UnsafeMutablePointer<cmark_node>] {
        var result: [UnsafeMutablePointer<cmark_node>] = []
        var child = cmark_node_first_child(node)
        while let current = child { result.append(current); child = cmark_node_next(current) }
        return result
    }
    func inlines(_ node: UnsafeMutablePointer<cmark_node>, _ style: GitHubRun = GitHubRun(text: "")) -> [GitHubRun] {
        var result: [GitHubRun] = []
        for child in children(node) {
            var run = style
            switch cmark_node_get_type(child) {
            case CMARK_NODE_TEXT: run.text = text(child); result.append(run)
            case CMARK_NODE_CODE: run.text = text(child); run.code = true; result.append(run)
            case CMARK_NODE_SOFTBREAK: run.text = " "; result.append(run)
            case CMARK_NODE_LINEBREAK: run.text = "\n"; result.append(run)
            case CMARK_NODE_EMPH: run.italic = true; result += inlines(child, run)
            case CMARK_NODE_STRONG: run.bold = true; result += inlines(child, run)
            case CMARK_NODE_LINK: run.link = true; result += inlines(child, run)
            case CMARK_NODE_IMAGE: run.image = true; result += inlines(child, run)
            case CMARK_NODE_HTML_INLINE: continue
            case CMARK_NODE_FOOTNOTE_REFERENCE:
                let label = text(child)
                let number = footnotes[label] ?? (footnotes.count + 1)
                footnotes[label] = number
                run.text = String(number); run.sup = true; run.link = true; result.append(run)
            default:
                if typeName(child) == "strikethrough" { run.strike = true }
                result += inlines(child, run)
            }
        }
        return result
    }
    func runSize(_ run: GitHubRun, _ size: Double) -> Double { run.code ? size * 0.85 : run.sup ? size * 0.75 : size }
    func letter(_ character: Character, _ run: GitHubRun, _ size: Double, _ weight: Int) -> Double {
        let size = runSize(run, size), weight = run.bold ? 700 : weight
        return run.code ? size * plainMonoAdvance : (sansLetter(character, weight: weight) + sansTracking(size: size, weight: weight)) * size
    }
    /// Tördelés (white-space: normal): szavanként, a túl hosszú szó betűnként; a `\n` sortörés. A sorok darabjai a
    /// kezdő helyükkel (a beágyazott kód két oldalán .4em belső margó).
    func wrap(_ runs: [GitHubRun], limit: Double, size: Double, weight: Int) -> [[(run: GitHubRun, x: Double)]] {
        var lines: [[(run: GitHubRun, x: Double)]] = [[]], used = 0.0
        let pad = size * 0.85 * 0.4
        func append(_ piece: String, _ run: GitHubRun, _ width: Double) {
            var piece = piece, run = run
            if let last = lines[lines.count - 1].last, last.run.code == run.code, last.run.bold == run.bold, last.run.italic == run.italic,
               last.run.link == run.link, last.run.strike == run.strike, last.run.sup == run.sup, last.run.image == run.image {
                lines[lines.count - 1].removeLast()
                piece = last.run.text + piece
                run = last.run
                run.text = piece
                lines[lines.count - 1].append((run, last.x))
            } else {
                if run.code { used += pad }
                run.text = piece
                lines[lines.count - 1].append((run, used))
            }
            used += width
        }
        func newLine() { lines.append([]); used = 0 }
        for run in runs {
            if run.text == "\n" { newLine(); continue }
            // Szavak és szóközök.
            var token = "", tokenWidth = 0.0
            func flush() {
                guard !token.isEmpty else { return }
                let room = limit - (run.code ? pad : 0)
                if used + tokenWidth > room && used > 0 { newLine() }
                if tokenWidth > room {
                    var part = "", partWidth = 0.0
                    for character in token {
                        let w = letter(character, run, size, weight)
                        if used + partWidth + w > room && (used > 0 || !part.isEmpty) { append(part, run, partWidth); newLine(); part = ""; partWidth = 0 }
                        part.append(character); partWidth += w
                    }
                    append(part, run, partWidth)
                } else {
                    append(token, run, tokenWidth)
                }
                token = ""; tokenWidth = 0
            }
            for character in run.text {
                if character == " " {
                    flush()
                    if used > 0 { append(" ", run, letter(" ", run, size, weight)) }
                } else {
                    token.append(character); tokenWidth += letter(character, run, size, weight)
                }
            }
            flush()
            if run.code, let last = lines[lines.count - 1].last, last.run.code { used += pad }
        }
        return lines.map { line in
            // A sor végi szóköz nem számít.
            var line = line
            while let last = line.last, last.run.text.allSatisfy({ $0 == " " }) { line.removeLast() }
            return line
        }
    }
    /// Egy sor SVG-je: minden darab a saját helyén (`x`), a beágyazott kód háttérrel.
    func lineSVG(_ line: [(run: GitHubRun, x: Double)], x: Double, baseline: Double, size: Double, weight: Int, color: String) -> String {
        var backgrounds = "", spans = ""
        for (index, (run, offset)) in line.enumerated() {
            let size = runSize(run, size)
            // Saját hely csak a sor elején és a beágyazott kód körül (a háttere miatt): a többi szakasz az előző végén
            // folytatódik, így a becsült és a valódi betűszélesség eltérése nem hagy rést a félkövér szó előtt és után.
            var attributes = index == 0 || run.code || line[index - 1].run.code ? " x=\"\(n(x + offset))\"" : ""
            if run.bold && weight < 700 { attributes += " font-weight=\"700\"" }
            if run.italic || run.image { attributes += " font-style=\"italic\"" }
            if run.code {
                attributes += " font-family=\"\(staticPlainMono)\" font-size=\"\(n(size))\""
                let width = Double(run.text.count) * size * plainMonoAdvance
                backgrounds += "<rect x=\"\(n(x + offset - size * 0.4))\" y=\"\(n(baseline - size * 1.05))\" width=\"\(n(width + size * 0.8))\" height=\"\(n(size * 1.45))\" rx=\"6\" fill=\"\(soft)\"/>"
            }
            if run.sup { attributes += " font-size=\"\(n(size))\" dy=\"\(n(-size * 0.5))\"" }
            if run.link { attributes += " fill=\"\(escaped(linkColor))\"" } else if run.strike || run.image { attributes += " fill=\"\(escaped(dim))\"" }
            if run.strike { attributes += " text-decoration=\"line-through\"" }
            spans += "<tspan\(attributes)>\(escaped(run.text))</tspan>"
            if run.sup { spans += "<tspan dy=\"\(n(size * 0.5))\"></tspan>" }
        }
        return backgrounds + "<text y=\"\(n(baseline))\" font-family=\"\(staticSans)\" font-size=\"\(n(size))\" font-weight=\"\(weight)\" fill=\"\(escaped(color))\" xml:space=\"preserve\">\(spans)</text>"
    }
    /// Bekezdés (vagy címsor) sorai; `marker`: a listaelem jele az első sor magasságában.
    func paragraph(_ runs: [GitHubRun], x: Double, width: Double, size: Double, weight: Int, step: Double, color: String,
                   marker: ((Double) -> String)? = nil) {
        let lines = wrap(runs, limit: wraps ? max(10, width) : .infinity, size: size, weight: weight)
        for (index, line) in lines.enumerated() {
            if !wraps, let last = line.last { widest = max(widest, x + last.x + last.run.text.reduce(0) { $0 + letter($1, last.run, size, weight) }) }
            // Füzetlapon a sor alja a vonalon (a nagyobb címsor is az utolsó sorköze vonalán áll).
            let baseline = pitch.map { y + step - $0 / 2 + base * 0.35 } ?? y + step / 2 + size * sansDrop
            var svg = lineSVG(line, x: x, baseline: baseline, size: size, weight: weight, color: color)
            if index == 0, let marker { svg = marker(baseline) + svg }
            pieces.append((y, y + step, svg))
            y += step
        }
    }
    /// A listaelem jele: pötty, kör, négyzet (szint szerint), szám, vagy feladatlista-négyzet.
    var marker: ((Double) -> String)?
    /// Csak képekből álló bekezdés (a képek között legfeljebb sortörés, szóköz, a képet körülvevő link): a képek címei;
    /// nil, ha más is van benne, vagy valamelyik kép címe nem adható meg.
    func imageAddresses(_ paragraph: UnsafeMutablePointer<cmark_node>) -> [String]? {
        guard let imageAddress else { return nil }
        var result: [String] = []
        func visit(_ node: UnsafeMutablePointer<cmark_node>) -> Bool {
            for child in children(node) {
                switch cmark_node_get_type(child) {
                case CMARK_NODE_IMAGE:
                    guard let raw = cmark_node_get_url(child).map({ String(cString: $0) }), let address = imageAddress(raw) else { return false }
                    result.append(address)
                case CMARK_NODE_SOFTBREAK, CMARK_NODE_LINEBREAK: continue
                case CMARK_NODE_TEXT: if !text(child).allSatisfy(\.isWhitespace) { return false }
                case CMARK_NODE_LINK: if !visit(child) { return false }
                default: return false
                }
            }
            return true
        }
        return visit(paragraph) && !result.isEmpty ? result : nil
    }

    func blocks(_ nodes: [UnsafeMutablePointer<cmark_node>], x: Double, width: Double, color: String, tight: Bool, listDepth: Int) {
        var first = true
        for node in nodes {
            // Tárolón (idézet, listaelem) belül az első blokk felső margója nem számít.
            if first && pending < 0 { pending = 0; started = false }
            first = false
            let name = typeName(node)
            switch cmark_node_get_type(node) {
            case CMARK_NODE_PARAGRAPH:
                open(0)
                if marker == nil, let addresses = imageAddresses(node) {
                    for (index, address) in addresses.enumerated() {
                        if index > 0 { y = snap(y + 8) }
                        let height = span(min(width * 9 / 16, 400))
                        pieces.append((y, y + height, "<image class=\"md-image\" href=\"\(escaped(address))\" x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"\(n(height))\" preserveAspectRatio=\"xMinYMin meet\"/>"))
                        y += height
                    }
                    pending = tight ? 0 : 16
                    break
                }
                let take = marker; marker = nil
                paragraph(inlines(node), x: x, width: width, size: base, weight: 400, step: base * lineHeight, color: color, marker: take)
                pending = tight ? 0 : 16
            case CMARK_NODE_HEADING:
                let level = Int(cmark_node_get_heading_level(node))
                let size = base * [2, 1.5, 1.25, 1, 0.875, 0.85][max(1, min(6, level)) - 1]
                open(24)
                paragraph(inlines(node), x: x, width: width, size: size, weight: 600, step: span(size * 1.25), color: level == 6 ? dim : color)
                if level <= 2 && pitch == nil {
                    y += size * 0.3
                    pieces.append((y, y + 1, "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"1\" fill=\"\(escaped(lineColor))\"/>"))
                    y += 1
                }
                pending = 16
            case CMARK_NODE_CODE_BLOCK:
                open(0)
                marker = nil
                var literal = text(node)
                if literal.hasSuffix("\n") { literal.removeLast() }
                let info = cmark_node_get_fence_info(node).map { String(cString: $0) } ?? ""
                let word = info.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "{" }).first.map { $0.lowercased() } ?? ""
                let ext = ["javascript": "js", "markdown": "md"][word] ?? word
                // Füzetlapon a kód sorai a vonalakon (app.css: 0 8 px-es margó, a sorköz a vonalazásé).
                let inset = pitch == nil ? 16.0 : 8.0, vertical = pitch == nil ? 16.0 : 0
                let mono = monoTextSVG(literal, ext: ext, colored: !ext.isEmpty && CodeHighlight.supports(ext), left: 0, top: 0,
                                       columns: wraps ? monoColumns(width: max(10, width - 2 * inset), size: codeSize, advance: plainMonoAdvance) : .max,
                                       size: codeSize, lineHeight: pitch ?? codeSize * 1.45, ink: color,
                                       from: -1_000_000, to: 1_000_000)
                if !wraps { widest = max(widest, x + 2 * inset + (literal.split(separator: "\n").map(monoUnits).max() ?? 0) * codeSize * plainMonoAdvance) }
                let height = span(mono.height + 2 * vertical)
                pieces.append((y, y + height, "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"\(n(height))\" rx=\"\(pitch == nil ? 6 : 0)\" fill=\"\(soft)\"/>"
                    + "<g transform=\"translate(\(n(x + inset)) \(n(y + vertical)))\">\(mono.svg)</g>"))
                y += height
                pending = tight ? 0 : 16
            case CMARK_NODE_THEMATIC_BREAK:
                open(24)
                if let pitch {
                    // Füzetlapon egy sorköznyi, középen vékony vonal.
                    pieces.append((y, y + pitch, "<rect x=\"\(n(x))\" y=\"\(n(y + pitch / 2 - 0.5))\" width=\"\(n(width))\" height=\"1\" fill=\"\(escaped(color))\" fill-opacity=\"0.35\"/>"))
                    y += pitch
                } else {
                    pieces.append((y, y + bar, "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"\(n(bar))\" fill=\"\(escaped(lineColor))\"/>"))
                    y += bar
                }
                pending = 24
            case CMARK_NODE_BLOCK_QUOTE:
                open(0)
                let start = y
                pending = -1
                blocks(children(node), x: x + bar + base, width: width - bar - 2 * base, color: dim, tight: false, listDepth: listDepth)
                pieces.append((start, y, "<rect x=\"\(n(x))\" y=\"\(n(start))\" width=\"\(n(bar))\" height=\"\(n(max(0, y - start)))\" fill=\"\(escaped(lineColor))\"/>"))
                pending = 16
            case CMARK_NODE_LIST:
                open(listDepth > 0 ? 0 : 0)
                let ordered = cmark_node_get_list_type(node) == CMARK_ORDERED_LIST
                let listTight = cmark_node_get_list_tight(node) != 0
                var number = Int(cmark_node_get_list_start(node))
                for (index, item) in children(node).enumerated() {
                    if index > 0 { y = snap(y + (pitch == nil ? max(pending, base * 0.25) : 0)); pending = 0 }
                    let contentX = x + indent
                    let task = typeName(item) == "tasklist"
                    let label = String(number)
                    let size = base, depth = listDepth
                    let checked = task && cmark_gfm_extensions_get_tasklist_item_checked(item)
                    marker = { baseline in
                        if task {
                            let box = 13.0, bx = contentX - 19.6, by = baseline - size * 0.35 - box / 2 - 0.5
                            return checked
                                ? "<rect x=\"\(n(bx))\" y=\"\(n(by))\" width=\"\(n(box))\" height=\"\(n(box))\" rx=\"3\" fill=\"\(escaped(linkColor))\"/><path d=\"M\(n(bx + 3)) \(n(by + 6.8))l2.6 2.6 4.6-5.2\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
                                : "<rect x=\"\(n(bx + 0.5))\" y=\"\(n(by + 0.5))\" width=\"\(n(box - 1))\" height=\"\(n(box - 1))\" rx=\"3\" fill=\"\(escaped(paper))\" stroke=\"\(escaped(dim))\"/>"
                        }
                        if ordered {
                            return "<text x=\"\(n(contentX - size * 0.35))\" y=\"\(n(baseline))\" font-family=\"\(staticSans)\" font-size=\"\(n(size))\" fill=\"\(escaped(color))\" text-anchor=\"end\">\(label).</text>"
                        }
                        let cx = contentX - size * 0.85, cy = baseline - size * 0.3, r = size * 0.17
                        switch depth {
                        case 0: return "<circle cx=\"\(n(cx))\" cy=\"\(n(cy))\" r=\"\(n(r))\" fill=\"\(escaped(color))\"/>"
                        case 1: return "<circle cx=\"\(n(cx))\" cy=\"\(n(cy))\" r=\"\(n(r - 0.5))\" fill=\"none\" stroke=\"\(escaped(color))\"/>"
                        default: return "<rect x=\"\(n(cx - r))\" y=\"\(n(cy - r))\" width=\"\(n(r * 2))\" height=\"\(n(r * 2))\" fill=\"\(escaped(color))\"/>"
                        }
                    }
                    let itemStart = y
                    pending = -1
                    blocks(children(item), x: contentX, width: width - indent, color: color, tight: listTight, listDepth: listDepth + 1)
                    if let leftover = marker {
                        // Üres listaelem: a jel egy sor magasságában.
                        pieces.append((itemStart, itemStart + base * lineHeight, leftover(itemStart + base * lineHeight / 2 + base * sansDrop)))
                        y = max(y, itemStart + base * lineHeight)
                        marker = nil
                    }
                    number += 1
                }
                pending = listDepth > 0 ? 0 : 16
            case CMARK_NODE_FOOTNOTE_DEFINITION:
                definitions.append(node)
            case CMARK_NODE_HTML_BLOCK:
                continue
            default:
                if name == "table" {
                    open(0)
                    marker = nil
                    table(node, x: x, width: width, color: color)
                    pending = 16
                } else {
                    blocks(children(node), x: x, width: width, color: color, tight: tight, listDepth: listDepth)
                }
            }
        }
    }
    /// Táblázat (width: max-content, legfeljebb a doboz szélessége; a kilógó rész levágva): cellánként 6 / 13 px belső
    /// margó, keret, félkövér fejléc, a páros sorok sávozva, az igazítás a `:--:` jelek szerint.
    func table(_ node: UnsafeMutablePointer<cmark_node>, x: Double, width: Double, color: String) {
        let columns = Int(cmark_gfm_extensions_get_table_columns(node))
        let alignments = cmark_gfm_extensions_get_table_alignments(node)
        let rows = children(node).map { row in (header: cmark_gfm_extensions_get_table_row_is_header(row) != 0, cells: children(row).map { inlines($0) }) }
        func measure(_ runs: [GitHubRun], _ weight: Int) -> Double {
            runs.reduce(0) { total, run in total + run.text.reduce(0) { $0 + letter($1, run, base, weight) } + (run.code ? base * 0.85 * 0.8 : 0) }
        }
        var widths = [Double](repeating: 0, count: max(columns, 1))
        for row in rows { for (index, cell) in row.cells.enumerated() where index < widths.count { widths[index] = max(widths[index], measure(cell, row.header ? 600 : 400)) } }
        // Cellánként 1 px keret is (összevonva: a szomszéddal közös).
        let line = pitch == nil ? 1.0 : 0, cellPad = 26 + line
        let rowHeight = pitch ?? base * lineHeight + 12 + line
        if !wraps { widest = max(widest, x + widths.reduce(0) { $0 + $1 + cellPad }) }
        var body = 0
        for row in rows {
            var cellX = x
            var svg = ""
            if !row.header { body += 1; if body % 2 == 0 { svg += "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(widths.reduce(0) { $0 + $1 + cellPad }))\" height=\"\(n(rowHeight))\" fill=\"\(soft)\"/>" } }
            for index in 0..<widths.count {
                let cellWidth = widths[index] + cellPad
                svg += "<rect x=\"\(n(cellX + 0.5))\" y=\"\(n(y + 0.5))\" width=\"\(n(cellWidth))\" height=\"\(n(rowHeight))\" fill=\"none\" stroke=\"\(escaped(lineColor))\"/>"
                if index < row.cells.count {
                    let runs = row.cells[index], weight = row.header ? 600 : 400
                    let used = measure(runs, weight)
                    let align = alignments.map { Character(UnicodeScalar($0[index])) } ?? "l"
                    let cellLeft = cellX + 13 + line
                    let start = align == "r" ? cellLeft + widths[index] - used : align == "c" ? cellLeft + (widths[index] - used) / 2 : cellLeft
                    let row = wrap(runs, limit: .infinity, size: base, weight: weight).first ?? []
                    svg += lineSVG(row, x: start, baseline: y + (pitch == nil ? 0.5 + rowHeight / 2 + base * sansDrop : rowHeight / 2 + base * 0.35), size: base, weight: weight, color: color)
                }
                cellX += cellWidth
            }
            pieces.append((y, y + rowHeight, svg))
            y += rowHeight
        }
        y += pitch == nil ? 1 : 0
    }

    gitHubDocument(source) { document, _, _ in
        blocks(children(document), x: 0, width: width, color: ink, tight: false, listDepth: 0)
        // Lábjegyzetek: a végén, vonal alatt, kisebb betűvel, számozva (a hivatkozás sorrendjében).
        if !definitions.isEmpty {
            open(16)
            pieces.append((y, y + 1, "<rect x=\"0\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"1\" fill=\"\(escaped(lineColor))\"/>"))
            y += 9
            let ordered = definitions.map { (footnotes[text($0)] ?? Int.max, $0) }.sorted { $0.0 < $1.0 }
            for (index, (number, node)) in ordered.enumerated() {
                let label = number == Int.max ? String(index + 1) : String(number)
                let runs = children(node).flatMap { inlines($0) }.map { run -> GitHubRun in var run = run; run.text = run.text; return run }
                let size = 12.0
                started = true
                paragraph([GitHubRun(text: label + ". ")] + runs, x: 16, width: width - 16, size: size, weight: 400, step: size * lineHeight, color: dim)
            }
        }
    }
    // Minden elem a terület bal felső sarkához tolva.
    let shift = "translate(\(n(left)) \(n(top)))"
    return (pieces.map { ($0.top, $0.bottom, "<g transform=\"\(shift)\">\($0.svg)</g>") }, y, widest)
}


// MARK: - A doboz alatti rész (link, megjegyzés)

/// A doboz alatt: a link felirata és a megjegyzés (app.css .node-below, .node-link-caption, .node-comment).
/// `top`: a doboz alja; a link felirat ikonja és szövege középre zárva.
/// `lineInk`: a megjegyzés sorai egyenként kapnak színt aszerint, ami mögöttük van (`Idea.outsideInk`; konténerbe tett doboz).
package func staticBelow(_ node: Idea, top: Double, includeLink: Bool, lineInk: Bool = false) -> String {
    let comment = node.commentText.trimmingCharacters(in: .whitespacesAndNewlines)
    let link = includeLink ? node.link : nil
    guard link != nil || !comment.isEmpty else { return "" }
    let left = node.position.x - node.width / 2, width = node.width
    var y = top + 6, output = ""
    if let link {
        let caption = fitted(linkCaption(link), size: 13, available: max(10, width - 19))
        let total = 14 + 5 + measured(caption, size: 13)
        let start = node.position.x - total / 2, middle = y + 9.1
        output += staticIcon(link.kind == .url ? "website" : "link", x: start, y: middle - 7, size: 14, color: node.textColor)
            + plainText(caption, x: start + 19, y: middle + 4.5, size: 13, color: node.textColor)
        y += 18.2 + 4
    }
    if !comment.isEmpty {
        let layout = plainCommentLayout(visibleComment(node), width: width)
        // A megjegyzés mindig középre zárt.
        if lineInk {
            for line in layout.lines {
                let color = node.outsideInk(y + line.top + line.height / 2 - node.position.y) ?? node.textColor
                output += plainLinesSVG([line], left: left, top: y, width: width, align: .center, color: color)
            }
        } else {
            output += plainLinesSVG(layout.lines, left: left, top: y, width: width, align: .center, color: node.textColor)
        }
    }
    return "<g class=\"node-below\">\(output)</g>"
}

/// A megjegyzés sima szöveg (nem markdown): soronként, a doboz szélességére tördelve, 13 px-es betűvel, 1,35-ös sorközzel
/// (app.css .node-comment.plain-comment, white-space: pre-line).
private func plainCommentLayout(_ text: String, width: Double) -> (lines: [StaticLine], height: Double) {
    let size = 13.0, step = size * 1.35
    var lines: [StaticLine] = [], cursor = 0.0
    for source in text.components(separatedBy: "\n") {
        let words = source.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        let rows = wrapText(words, limit: max(10, width), width: { sansLetter($0) * size }).map(\.text)
        for row in rows.isEmpty ? [""] : rows {
            lines.append(StaticLine(text: row, size: size, top: cursor, height: step))
            cursor += step
        }
    }
    return (lines, cursor)
}

/// A doboz alatti rész magassága a kép keretéhez (link + megjegyzés).
package func staticBelowHeight(_ node: Idea, includeLink: Bool) -> Double {
    let comment = node.commentText.trimmingCharacters(in: .whitespacesAndNewlines)
    var height = includeLink && node.link != nil ? 6 + 18.2 + 4 : 6
    if !comment.isEmpty {
        height += plainCommentLayout(visibleComment(node), width: node.width).height
    }
    return height
}

// MARK: - Táblázat (.table, CSV)

/// A táblázat- vagy Excel-doboz munkafüzetének mutatott munkalapja (`file.sheet`; ismeretlennél az első).
func activeTable(_ text: String, sheet: String?) -> TableDocument? {
    activeSheets(text, sheet: sheet)?.document
}

/// A mutatott munkalap, a munkalapok neve és a mutatott helye (a fülsorhoz).
func activeSheets(_ text: String, sheet: String?) -> (document: TableDocument, names: [String], index: Int)? {
    guard let book = try? TableWorkbook.decode(Data(text.utf8)) else { return nil }
    let index = book.activeIndex(sheet)
    return (book.document(index), book.sheets.map(\.name), index)
}

/// A munkafüzet fülsorának magassága (editor.js sheetTabsHeight, app.css .sheet-tabs): a doboz betűméretével arányos
/// (13-as betűnél 26 px); egy munkalapnál nincs fülsor.
func sheetTabsHeight(_ fontSize: Double) -> Double { 2 * fontSize }

/// A fülsor (editor.js renderSheetTabs párja, a „+” nélkül; app.css .sheet-tabs): `x`, `y` a bal felső sarka. A méret a
/// betűmérettel arányos (u = betűméret / 13): 1 px felső vonal, a fülek 21 × u magasak, 2 × u közzel, 10 × u belső
/// margóval, legfeljebb 180 × u szélesek, a felirat 12 × u-s; minden fülnek 1 px kerete van (az aktívé látszik, az
/// alaprács színével); az első fül a táblázat bal szélénél kezdődik, a bal vonala a rács bal szélső vonala alatt.
private func sheetTabsSVG(_ names: [String], active: Int, x: Double, y: Double, width: Double, fontSize: Double, ink: String, paper: String?, id: String) -> String {
    let u = fontSize / 13, size = 12 * u, height = sheetTabsHeight(fontSize), tabHeight = 21 * u, radius = 5 * u, pad = 10 * u
    let surface = paper ?? "#ffffff"
    let line = mixedColor(ink, 0.22, surface) ?? ink
    let border = 1.0
    var svg = "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"\(n(height))\" fill=\"\(mixedColor(ink, 0.06, surface) ?? surface)\"/>"
        + "<path d=\"M\(n(x)) \(n(y + 0.5))H\(n(x + width))\" stroke=\"\(line)\" stroke-width=\"1\"/>"
    let clip = "sheet-tabs-" + id
    svg += "<clipPath id=\"\(clip)\"><rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(width))\" height=\"\(n(height))\"/></clipPath><g clip-path=\"url(#\(clip))\">"
    var left = x
    let top = y + 1
    for (index, name) in names.enumerated() {
        if left > x + width { break }
        let current = index == active, weight = current ? 650 : 400, first = index == 0
        let leftBorder = border
        // A szélesség minden fülnél a félkövér (aktív) feliraté, a felirat középen áll: munkalapváltáskor egyik fül sem mozdul.
        let tab = min(180 * u, measured(name, size: size, weight: 650) + 2 * pad + leftBorder + border)
        // Hosszú névnél „…” a fül tartalmában (a szerkesztő ugyanígy rövidít).
        let room = tab - 2 * pad - leftBorder - border
        var shown = name
        while shown.count > 1 && measured(shown, size: size, weight: 650) > room + 0.01 {
            shown = String(shown.dropLast(shown.hasSuffix("…") ? 2 : 1)) + "…"
        }
        if current {
            // A fül: felül nyitott, alul (az első fülnél csak jobbra) lekerekített; a keret a fül belsejében áll, mint a
            // HTML `border` (a körvonal a keret közepén fut).
            let half = border / 2, bottom = top + tabHeight - half, right = left + tab - half, l = left + half
            let r = max(0, radius - half)
            var d = "M\(n(l)) \(n(top))"
            d += first ? "V\(n(bottom))" : "V\(n(bottom - r))Q\(n(l)) \(n(bottom)) \(n(l + r)) \(n(bottom))"
            d += "H\(n(right - r))Q\(n(right)) \(n(bottom)) \(n(right)) \(n(bottom - r))V\(n(top))"
            // A kitöltés a körvonal alakja (a lekerekített sarkon nem lóg ki), a felső, nyitott oldalán egyenesen zárva.
            svg += "<path d=\"\(d)\" fill=\"\(surface)\" stroke=\"\(line)\" stroke-width=\"\(n(border))\"/>"
        }
        // A felirat a fül tartalmában (a keretek és a belső margó között), függőlegesen középen (a gomb a tartalmát középre teszi).
        // Az alapvonal: a gomb a sort (line-height: 1) a tartalmában középre teszi; Chrome-ban mérve a betűméret 0,3775-szöröse
        // a középvonal alatt (2026-12-19).
        svg += plainText(shown, x: left + tab / 2, y: top + (tabHeight - border) / 2 + size * 0.3775, size: size, color: ink, weight: weight, anchor: "middle",
                         extra: current ? "" : " fill-opacity=\"0.75\"")
        left += tab + 2 * u
    }
    return svg + "</g>"
}

private struct GridCell {
    package var text: String
    package var anchor = "start"
    package var bold = false
    package var italic = false
    package var underline = false
    package var strike = false
    package var color: String?
    package var fill: String?
    package var fixed = false
    package var border: CellBorder?
    package var shift = 0.0               // a szöveg függőleges eltolása (vastagabb felső / alsó keret, tableGrid)
}

/// Rajzolható rács: oszlopszélességek, sormagasságok, cellák (tn-table és node-csv közös rajzolója).
private struct Grid {
    package var widths: [Double]
    package var heights: [Double]
    package var headerRows: Int
    package var font: Double
    package var lineAmount: Double        // a rácsvonal: a tinta ennyi része a felülettel keverve (0: nincs rács)
    package var headerAmount: Double      // a fejléc háttere: a tinta átlátszósága
    package var ellipsis: Bool
    package var more: Int = 0             // „… további N sor”
    /// A sor celláinak száma (CSV: a rövid sor után nincs cella, így keret és fejléchát sem – mint a HTML-táblában);
    /// nil: minden sor teljes.
    package var rowLength: ((Int) -> Int)? = nil
    package var cell: (Int, Int) -> GridCell?

    package var width: Double { widths.reduce(0, +) }
    package var height: Double { heights.reduce(0, +) + (more > 0 ? 4 + font / 0.9 * 0.8 * 1.4 : 0) }
}

/// `allRows`: minden sor, mint a szerkesztő olvasó nézete és illesztett táblája (editor.js renderGridWindow, renderTableFit;
/// a nyugalmi kép 2026-12-18 óta mindig így); különben az első `TableHTML.maxPreviewRows`, utána „… további N sor”.
private func tableGrid(_ document: TableDocument, fontSize: Double, allRows: Bool = false) -> Grid {
    let rows = allRows ? document.size.rows : min(document.size.rows, TableHTML.maxPreviewRows), cols = document.size.cols
    let widths = (0..<cols).map { Double(Int(max(TableHTML.leastColumnWidth, min(document.cols?[CellAddress.columnName($0)]?.w ?? TableHTML.defaultColumnWidth, 2000)))) }
    // A sor legalább a szöveg magas (app.css .tn-table: 0,9 em betű, 1,3-es sormagasság, 2 + 2 px belső margó, 1 px keret),
    // egész képpontra felfelé kerekítve; a szerkesztő a sort kifejezetten ekkorára állítja (table-view.js leastRowHeight).
    let least = (fontSize * 0.9 * 1.3 + 5 - 1e-6).rounded(.up)
    // Összevont keretnél a cella a vonal felét magába foglalja: az 1 képpontosnál vastagabb vonal a sort magasítja (a többlet
    // egész képpontra felfelé kerekítve), és a szöveg a két vonal közötti rész közepén áll (table-view.js borderExtra, cellLines).
    let bordered = document.styles.contains { $0.border != nil }
    func lines(_ r: Int, _ c: Int) -> (top: Double, bottom: Double) {
        let own = document.style(of: document[CellAddress(row: r, col: c)]).border
        let above = r > 0 ? document.style(of: document[CellAddress(row: r - 1, col: c)]).border : nil
        let below = r + 1 < document.size.rows ? document.style(of: document[CellAddress(row: r + 1, col: c)]).border : nil
        return (max(1, lineWidth(own?.top), lineWidth(above?.bottom)), max(1, lineWidth(own?.bottom), lineWidth(below?.top)))
    }
    func rowExtra(_ r: Int) -> Double {
        guard bordered else { return 0 }
        var extra = 0.0
        for c in 0..<cols { let (top, bottom) = lines(r, c); extra = max(extra, (top - 1) / 2 + (bottom - 1) / 2) }
        return (extra - 1e-6).rounded(.up)
    }
    let heights: [Double] = (0..<rows).map { r in
        let set = Double(document.rows?[String(r + 1)]?.h ?? TableHTML.defaultRowHeight)
        return max(least + rowExtra(r), max(TableHTML.defaultRowHeight, min(set, 2000)))  // a böngésző 24 px alá nem rajzol (app.css)
    }
    let headerRows = min(document.header?.rows ?? 0, rows)
    var grid = Grid(widths: widths, heights: heights, headerRows: headerRows, font: fontSize * 0.9, lineAmount: document.grid == false ? 0 : 0.22,
                    headerAmount: 0.09, ellipsis: true) { r, c in
        let cell = document[CellAddress(row: r, col: c)]
        let style = document.style(of: cell)
        let text = TableFormat.display(cell?.v, style.fmt)
        var result = GridCell(text: text)
        switch cell?.v {
        case .number?: result.anchor = "end"
        case .bool?: result.anchor = "middle"
        case .error?: result.anchor = "middle"; result.color = "#b00020"
        default: break
        }
        if let align = style.align { result.anchor = ["left": "start", "center": "middle", "right": "end"][align] ?? result.anchor }
        result.bold = style.b == true
        result.italic = style.i == true
        result.underline = style.u == true
        result.strike = style.o == true
        if let color = hexColor(style.color) { result.color = color }
        result.fill = hexColor(style.fill)
        result.fixed = cell?.fx != nil
        result.border = style.border
        if bordered { let (top, bottom) = lines(r, c); result.shift = (top - bottom) / 4 }
        return text.isEmpty && result.fill == nil && !result.fixed && result.border == nil ? nil : result
    }
    grid.more = document.size.rows - rows
    return grid
}

/// A CSV olvasó nézete (app.css .node-csv, editor.js renderFileText): a sor magassága a szöveg sormagassága (1,3) + 2 + 2 px
/// belső margó + 1 px keret, kerekítés nélkül (a böngésző sem kerekít, hosszú fájlnál különben elcsúszna).
private func csvRowHeight(_ fontSize: Double) -> Double { fontSize * 0.9 * 1.3 + 5 }

/// Nagy CSV (a szerkesztőben csak a látható sorok vannak kirajzolva, editor.js csvColumns): az oszlop szélessége a leghosszabb cella
/// betűszámából, 3 és 40 betű között; a hosszabb szöveg „…”-tal rövidül.
private func csvGrid(_ rows: [[String]], fontSize: Double) -> Grid {
    let font = fontSize * 0.9, cols = rows.map(\.count).max() ?? 0
    var widths = Array(repeating: 0.0, count: cols)
    for row in rows {
        for (c, value) in row.enumerated() { widths[c] = max(widths[c], Double(min(40, max(3, value.utf16.count)))) }
    }
    var grid = Grid(widths: widths.map { (max(3, $0) * font * plainMonoAdvance + 13).rounded(.up) }, heights: Array(repeating: csvRowHeight(fontSize), count: rows.count),
                    headerRows: rows.isEmpty ? 0 : 1, font: font, lineAmount: 0.25, headerAmount: 0.08, ellipsis: true) { r, c in
        guard rows.indices.contains(r), rows[r].indices.contains(c), !rows[r][c].isEmpty else { return nil }
        return GridCell(text: rows[r][c])
    }
    grid.rowLength = { rows.indices.contains($0) ? rows[$0].count : 0 }
    return grid
}

/// A CSV közös görgetési helyzete (csv-scroll.js: fájlsor × 24 px, a táblázatnézet képpontjai) az olvasó nézet
/// képpontjaiban (`csvToReader` párja): a sor, amelynek fájlbeli sorszáma eléri a célt, és azon belül az arány.
private func csvReaderScroll(_ y: Double, lines: [Int], fontSize: Double, padTop: Double) -> Double {
    guard !lines.isEmpty, y > 0 else { return max(0, y) }
    let target = max(0, y) / 24, line = Int(target.rounded(.down))
    let index = lines.firstIndex { $0 >= line } ?? lines.count - 1
    let height = csvRowHeight(fontSize), top = padTop + 0.5 + Double(index) * height
    return max(0, (top + (lines[index] == line ? (target - Double(line)) * height : 0)).rounded())
}

/// A saját cellakeret vastagsága (borderStroke; nincs: 0).
private func lineWidth(_ line: BorderLine?) -> Double {
    guard let line, let w = line.w, w > 0 else { return 0 }
    return line.style == "double" ? 3 : Double(min(max(w, 1), 3))
}

private func borderStroke(_ line: BorderLine?) -> (width: Double, color: String, dash: String)? {
    guard let line, let w = line.w, w > 0 else { return nil }
    let style = line.style ?? "solid"
    let width = style == "double" ? 3.0 : Double(min(max(w, 1), 3))
    let dash = style == "dashed" ? " stroke-dasharray=\"\(n(width * 3)) \(n(width * 2))\"" : style == "dotted" ? " stroke-dasharray=\"\(n(width)) \(n(width))\"" : ""
    return (width, hexColor(line.color) ?? "#000000", dash)
}

/// A rács SVG-je a tábla saját koordinátáiban (bal felső sarok: 0, 0); csak a `view` téglalapba eső sorok és oszlopok.
private func gridSVG(_ grid: Grid, ink: String, paper: String?, view: (x: Double, y: Double, width: Double, height: Double), id gridID: String) -> String {
    var xs = [0.0], ys = [0.0]
    for w in grid.widths { xs.append(xs.last! + w) }
    for h in grid.heights { ys.append(ys.last! + h) }
    let firstCol = max(0, (xs.firstIndex { $0 > view.x } ?? xs.count) - 1)
    let lastCol = min(grid.widths.count - 1, (xs.firstIndex { $0 >= view.x + view.width } ?? xs.count) - 1)
    let firstRow = max(0, (ys.firstIndex { $0 > view.y } ?? ys.count) - 1)
    let lastRow = min(grid.heights.count - 1, (ys.firstIndex { $0 >= view.y + view.height } ?? ys.count) - 1)
    guard firstCol <= lastCol, firstRow <= lastRow else { return moreRows(grid, ink: ink, ys: ys) }
    var fills = "", borders = ""
    var texts = Array(repeating: "", count: grid.widths.count)
    // Egyenközű betű (app.css .tn-table, .node-csv, 2026-12-18); az alapvonal a sor (1,3 em) tetejétől, ahogy a böngésző számolja.
    let textDefaults = TextDefaults(family: staticPlainMono, size: grid.font, color: ink)
    let lineBox = grid.font * 1.3, drop = monoBaseline(size: grid.font, lineHeight: lineBox) - lineBox / 2
    // A sor jobb széle (rövid CSV-sornál a cellái után nincs semmi).
    func rowEnd(_ r: Int) -> Int { grid.rowLength.map { min($0(r), grid.widths.count) } ?? grid.widths.count }
    if grid.headerRows > firstRow {
        for r in firstRow..<min(grid.headerRows, lastRow + 1) {
            let end = min(rowEnd(r), lastCol + 1)
            guard end > firstCol else { continue }
            // A sor háttere a felülettel kevert, nem áttetsző szín (app.css .tn-table thead tr), a vonalakkal együtt: rács nélkül a
            // fejléccellák szegélye is ez a szín, rácsnál a vonal úgyis fölötte áll (2026-12-18).
            let fill = paper.flatMap { mixedColor(ink, grid.headerAmount, $0) }.map { "fill=\"\($0)\"" } ?? "fill=\"\(escaped(ink))\" fill-opacity=\"\(n(grid.headerAmount))\""
            fills += "<rect x=\"\(n(xs[firstCol]))\" y=\"\(n(ys[r]))\" width=\"\(n(xs[end] - xs[firstCol] + 1))\" height=\"\(n(ys[r + 1] - ys[r] + 1))\" \(fill)/>"
        }
    }
    for r in firstRow...lastRow {
        let header = r < grid.headerRows
        for c in firstCol...lastCol {
            guard let cell = grid.cell(r, c) else { continue }
            let x = xs[c], y = ys[r], w = grid.widths[c], h = grid.heights[r]
            if let fill = cell.fill { fills += "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(w))\" height=\"\(n(h))\" fill=\"\(fill)\"/>" }
            if cell.fixed { fills += "<path d=\"M\(n(x + w - 7)) \(n(y))H\(n(x + w))V\(n(y + 7))Z\" fill=\"#e39a2b\"/>" }
            if let border = cell.border {
                // A vonal közepe a rácsvonalé (ys / xs + 0,5), mint a böngésző összevont keretében.
                let (top, bottom, left, right) = (y + 0.5, y + h + 0.5, x + 0.5, x + w + 0.5)
                for (line, d) in [(border.top, "M\(n(left)) \(n(top))H\(n(right))"), (border.bottom, "M\(n(left)) \(n(bottom))H\(n(right))"),
                                  (border.left, "M\(n(left)) \(n(top))V\(n(bottom))"), (border.right, "M\(n(right)) \(n(top))V\(n(bottom))")] {
                    if let stroke = borderStroke(line) { borders += "<path d=\"\(d)\" stroke=\"\(stroke.color)\" stroke-width=\"\(n(stroke.width))\"\(stroke.dash)/>" }
                }
            }
            guard !cell.text.isEmpty else { continue }
            let weight = cell.bold ? 700 : header ? 650 : 400
            let text = grid.ellipsis ? fitted(cell.text, size: grid.font, available: w - 13) : cell.text
            guard !text.isEmpty else { continue }
            // A cella fél képponttal beljebb van (összevont keretek: a rácsvonal közepétől), mint a böngésző táblázatában.
            // A rövidített (ki nem férő) szöveg a böngészőben igazítástól függetlenül a cella elején kezdődik.
            let anchor = text == cell.text ? cell.anchor : "start"
            let tx = anchor == "end" ? x + w - 6 : anchor == "middle" ? x + w / 2 + 0.5 : x + 7
            var extra = ""
            if cell.italic { extra += " font-style=\"italic\"" }
            if cell.strike { extra += " text-decoration=\"line-through\"" }
            let baseline = y + h / 2 + 0.5 + cell.shift + drop
            texts[c] += plainText(text, x: tx, y: baseline, size: grid.font, color: cell.color ?? ink, weight: weight, anchor: anchor,
                                  family: staticPlainMono, extra: extra, defaults: textDefaults)
            // Aláhúzás: 1 px-es sáv az alapvonal alatt 2 px-re, mint a böngészőben (app.css .tn-table: text-underline-offset 2px,
            // text-decoration-thickness 1px). Az SVG-szöveg saját aláhúzását a böngésző fél képponttal máshová tette (2026-12-18).
            if cell.underline {
                let width = Double(text.count) * grid.font * plainMonoAdvance
                let left = anchor == "end" ? tx - width : anchor == "middle" ? tx - width / 2 : tx
                texts[c] += "<rect x=\"\(n(left))\" y=\"\(n(baseline + 2))\" width=\"\(n(width))\" height=\"1\" fill=\"\(escaped(cell.color ?? ink))\"/>"
            }
        }
    }
    var lines = ""
    if grid.lineAmount > 0 {
        let left = xs[firstCol], right = xs[lastCol + 1], top = ys[firstRow], bottom = ys[lastRow + 1]
        var d = ""
        if grid.rowLength == nil {
            for r in firstRow...(lastRow + 1) { d += "M\(n(left)) \(n(ys[r] + 0.5))H\(n(right))" }
            for c in firstCol...(lastCol + 1) { d += "M\(n(xs[c] + 0.5)) \(n(top))V\(n(bottom))" }
        } else {
            // Cellánkénti keret: a vízszintes vonal a fölötte és alatta lévő sor közül a hosszabbik végéig, a függőleges
            // soronként a sor celláinak jobb széléig.
            for r in firstRow...(lastRow + 1) {
                let end = min(max(r > 0 ? rowEnd(r - 1) : 0, r < grid.heights.count ? rowEnd(r) : 0), lastCol + 1)
                if end > firstCol { d += "M\(n(left)) \(n(ys[r] + 0.5))H\(n(xs[end]))" }
            }
            for r in firstRow...lastRow {
                let end = min(rowEnd(r), lastCol + 1)
                guard end >= firstCol else { continue }
                for c in firstCol...end { d += "M\(n(xs[c] + 0.5)) \(n(ys[r]))V\(n(ys[r + 1]))" }
            }
        }
        lines = "<path d=\"\(d)\" fill=\"none\" \(lineInk(ink, grid.lineAmount, over: paper))/>"
    }
    // A cellák szövege oszloponként a cella szélességére vágva (más betűvel se lógjon át a szomszédba).
    var clipped = ""
    for c in firstCol...lastCol where !texts[c].isEmpty {
        let clip = "\(gridID)-c\(c)"
        clipped += "<clipPath id=\"\(clip)\"><rect x=\"\(n(xs[c] + 1))\" y=\"\(n(ys[firstRow]))\" width=\"\(n(max(0, grid.widths[c] - 1)))\" height=\"\(n(ys[lastRow + 1] - ys[firstRow]))\"/></clipPath><g clip-path=\"url(#\(clip))\" style=\"font-variant-numeric:tabular-nums\">\(texts[c])</g>"
    }
    return fills + lines + borders + textDefaults.group(clipped) + (lastRow == grid.heights.count - 1 ? moreRows(grid, ink: ink, ys: ys) : "")
}

private func moreRows(_ grid: Grid, ink: String, ys: [Double]) -> String {
    guard grid.more > 0 else { return "" }
    let size = grid.font / 0.9 * 0.8
    return plainText("… további \(grid.more) sor", x: 0, y: ys.last! + 4 + size * 1.1, size: size, color: ink, extra: " fill-opacity=\"0.7\"")
}

// MARK: - Szöveg- és kódfájl

/// Egyenközű szöveg tördelése (white-space: pre-wrap, overflow-wrap: anywhere): szóhatáron, ha kell, betűnél.
/// Egy forrássor betűi a rajzhoz: a sor eleji és az egymás utáni szóközök nem törő szóközként (U+00A0). Az SVG-szöveg a
/// sima szóközöket összevonja és a sor elején elhagyja (Chrome-ban `xml:space` / `white-space: pre` mellett is), a
/// behúzás elveszne; a szélességük azonos.
private func monoLine(_ source: ArraySlice<Character>) -> [Character] {
    var line = Array(source)
    for at in line.indices where line[at] == " " && (at == 0 || line[at - 1] == " " || line[at - 1] == "\u{00A0}") { line[at] = "\u{00A0}" }
    return line
}

/// A szöveg oszlopszáma a tartalom szélességéből (a tördelés alapja).
private func monoColumns(width: Double, size: Double, advance: Double) -> Int { max(1, Int(width / (size * advance))) }

/// A mentett, forrássorokhoz kötött függőleges helyzetből (Public/text-scroll.js: a szöveg teteje + (forrássor + a soron
/// belüli arány) × `unit`) a rajz képpontja: a több sorba törő forrássor a teljes magasságán belül arányosan.
/// `top`: a szöveg teteje a görgethető elemben (a belső margó).
private func monoReaderY(_ text: String, columns: Int, lineHeight: Double, unit: Double, y: Double, top: Double) -> Double {
    guard y > top, unit > 0 else { return y }
    let position = (y - top) / unit, target = Int(position), fraction = position - Double(target)
    var height = 0.0, index = 0
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
        let rows = Double(max(1, monoRows(monoLine(ArraySlice(Array(line))), columns: columns).count))
        if index == target { return top + height + fraction * rows * lineHeight }
        height += rows * lineHeight
        index += 1
    }
    return top + height + (position - Double(index)) * unit
}

/// A böngésző görgetősávja a görgethető jegyzetben (app.css `.node-note::-webkit-scrollbar`): 11 px-et vesz el a szélességből.
private let noteScrollbar = 11.0

/// Törhet-e a sor a `at` helyen álló jel után (a szóközön túl): a böngészők (Chrome, Safari; 2026-12-09-én kimérve,
/// `white-space: pre-wrap`) a `-` és a `?` után törnek, ha utána nem záró írásjel áll. Ahol a két böngésző eltér (`-` után
/// `/ ! : ; ) ] } $` és ékezetes betű), ott a Safari szabálya érvényes.
private func monoBreakAfter(_ line: [Character], _ at: Int) -> Bool {
    guard at + 1 < line.count, line[at] == "-" || line[at] == "?" else { return false }
    let next = line[at + 1]
    if next == " " || next == "\t" || next == "\u{00A0}" || next == "-" || next == "?" { return false }
    if line[at] == "?" { return !"/!.,:;)]}'\"".contains(next) }
    return next.isASCII && next != "." && next != ","
}

private func monoRows(_ line: [Character], columns: Int) -> [Range<Int>] {
    guard line.count > columns, columns > 0 else { return [0..<line.count] }
    var rows: [Range<Int>] = [], start = 0
    while line.count - start > columns {
        var end = start + columns
        // A szóköz a sor végén „lóg”: a törés a sor utolsó szóköze után. A böngésző a kötőjel és a kérdőjel után is tör
        // (pl. dátum, kapcsoló, URL lekérdezése): a kettő közül a későbbi törés számít.
        let space = (start..<min(line.count, end + 1)).last(where: { line[$0] == " " || line[$0] == "\t" }).flatMap { $0 > start ? $0 : nil }
        let mark = (start..<end).last(where: { monoBreakAfter(line, $0) })
        if let mark, mark + 1 > (space ?? -1) + 1 {
            end = mark + 1
        } else if let space {
            end = space + 1
            while end < line.count, line[end] == " " { end += 1 }
        }
        rows.append(start..<end)
        start = end
    }
    rows.append(start..<line.count)
    return rows
}

/// Kódfájl, sima szöveg: egyenközű sorok, a kódnál a szakaszok színével (CodeHighlight.colourRules párja).
/// `columns`: ennyi betű fér egy sorba (`.max`: nincs tördelés); `visible`: a sorból legfeljebb ennyi betű kell (a látható rész végéig).
private func monoTextSVG(_ text: String, ext: String, colored: Bool, left: Double, top: Double, columns: Int, visible: Int = .max,
                         size: Double, lineHeight: Double, ink: String, from viewTop: Double, to viewBottom: Double,
                         family: String = staticPlainMono, advance: Double = plainMonoAdvance) -> (svg: String, height: Double) {
    // Csak annyi forrássor kell, amennyi a látható részig ér (a tördelés csak növeli a sorok számát).
    let needed = Int(viewBottom / lineHeight) + 2
    var prefixEnd = text.startIndex, count = 0
    while count < needed, let newline = text[prefixEnd...].firstIndex(of: "\n") { prefixEnd = text.index(after: newline); count += 1 }
    let source = count < needed ? text : String(text[..<prefixEnd])
    // Betűnkénti színkategória (a szakaszok bájttartományai a betűkre vetítve).
    var kinds: [CodeTokenKind?] = []
    let characters = Array(source)
    if colored, let tokens = CodeHighlight.tokens(source, ext: ext) {
        kinds = Array(repeating: nil, count: characters.count)
        var offsets: [Int] = [], offset = 0
        offsets.reserveCapacity(characters.count)
        for character in characters { offsets.append(offset); offset += character.utf8.count }
        var index = 0
        for token in tokens where token.range.lowerBound < CodeHighlight.colouredLimit {
            while index < offsets.count, offsets[index] < token.range.lowerBound { index += 1 }
            var at = index
            while at < offsets.count, offsets[at] < token.range.upperBound { kinds[at] = token.kind; at += 1 }
        }
    }
    func color(_ kind: CodeTokenKind?) -> String {
        switch kind {
        case .comment?, .punctuation?, nil: return ink
        case .string?: return oklabMix(ink, 0.35, "#2f9e44") ?? ink
        case .number?: return oklabMix(ink, 0.35, "#e8750a") ?? ink
        case .keyword?: return oklabMix(ink, 0.35, "#d6336c") ?? ink
        case .name?: return oklabMix(ink, 0.35, "#1c7ed6") ?? ink
        case .type?: return oklabMix(ink, 0.35, "#0c9aa6") ?? ink
        case .function?: return oklabMix(ink, 0.35, "#7950f2") ?? ink
        }
    }
    var output = "", y = 0.0
    let drop = monoBaseline(size: size, lineHeight: lineHeight)
    var lineStart = 0
    var breaks = characters.indices.filter { characters[$0] == "\n" }
    breaks.append(characters.count)
    for index in breaks {
        // A sor eleji és az egymás utáni szóközök nem törő szóközként (U+00A0): az SVG-szöveg a sima szóközöket
        // összevonja és a sor elején elhagyja (Chrome `xml:space` / `white-space: pre` mellett is), a behúzás elveszne.
        let line = monoLine(characters[lineStart..<index])
        for range in monoRows(line, columns: columns) {
            defer { y += lineHeight }
            guard y + lineHeight > viewTop, y < viewBottom, !range.isEmpty else { continue }
            var spans = "", piece = "", current: CodeTokenKind?? = .none
            func flush() {
                guard !piece.isEmpty, let kind = current else { return }
                let text = escaped(piece.replacingOccurrences(of: "\t", with: "    "))
                if kind == nil { spans += text }
                else {
                    let extra = kind == .comment ? " fill-opacity=\"0.55\" font-style=\"italic\"" : kind == .punctuation ? " fill-opacity=\"0.65\"" : ""
                    spans += "<tspan fill=\"\(color(kind))\"\(extra)>\(text)</tspan>"
                }
                piece = ""
            }
            for at in range.prefix(visible) {
                let kind = kinds.isEmpty ? nil : kinds[lineStart + at]
                if current == nil || current! != kind { flush(); current = .some(kind) }
                piece.append(line[at])
            }
            flush()
            // Tört sormagasságnál (füzetlap) a böngésző soronként a kijelző képpontjára teszi a betűt.
            let grain = Double(max(1, StaticRest.webkit ? StaticRest.fontZoom : abs(StaticRest.fontZoom)))
            let snapped = StaticRest.contentOnly && lineHeight != lineHeight.rounded() ? ((y + drop) * grain).rounded() / grain : y + drop
            let baseline = top + snapped
            output += "<text x=\"\(n(left))\" y=\"\(n(baseline))\">\(spans)</text>"
        }
        lineStart = index + 1
        if y > viewBottom { break }
    }
    return (TextDefaults(family: family, size: size, color: ink).group(output), y)
}

// MARK: - A fájldoboz

/// Fájlt tároló objektum önálló SVG-ben (Rendering.swift fileBox párja): felül a fájlnév, középen a tartalom, alul a
/// link és a megjegyzés. `chrome`: a doboz felülete (árnyék, kitöltés), `framed`: a keret.
/// A szerkesztő nyugalmi képe (`Model.boxDrawing`, `/api/box-svg`): a görgethető szöveg-, CSV-, táblázat- és kóddobozra
/// görgetősáv kerül, ugyanúgy, mint a kijelölt doboz élő tartalmán (app.css `.tn-sb`: 11 px-es sáv, 7 px-es hüvelyk). A
/// letöltött SVG-ben, az előnézeti képeken és a megtekintőben nincs sáv.
package enum StaticRest {
    @TaskLocal package static var scrollbars = false
    /// Csak a doboz tartalma: a felület (árnyék, kitöltés), a keret, a fájlnév és a megjegyzés nélkül. A szerkesztő ezeket
    /// maga rajzolja, a kép a tartalom helyére kerül (a kettőzött, áttetsző felület sötétítene, a keret kettőződne).
    @TaskLocal package static var contentOnly = false
    /// A néző böngészője a HTML-tartalmat ennyiszeres nagyításban rajzolja és visszakicsinyíti (font-zoom.js `fontZoom`: a Safari
    /// legkisebb betűmérete ellen); a .md doboz képe is így készül, hogy a kerekítései a kijelölt dobozéval azonosak legyenek.
    /// Negatív: csak a kijelző felbontása (Chrome, Retina: a sorok helye fél képpontra kerekül), a betűköz javítása nélkül.
    @TaskLocal package static var fontZoom = 1
    /// A néző böngészője Safari (WebKit): az egyenközű sorok alapvonala máshová esik, mint a Chrome-ban (`monoBaseline`).
    @TaskLocal package static var webkit = false
}

/// A görgetősáv hüvelyke legalább ekkora (own-scroll.js `shortest`, app.css ::-webkit-scrollbar-thumb).
private let scrollThumbMinimum = 50.0

/// Görgetősáv a tartalom területén (`area`: a görgethető elem, `total`: a teljes tartalom – 0: abban az
/// irányban nem görgethető –, `scroll`: a görgetés helye).
private func staticScrollbars(area: (x: Double, y: Double, width: Double, height: Double), total: (width: Double, height: Double),
                              scroll: (x: Double, y: Double), ink: String) -> String {
    let track = 11.0, inset = 2.0, color = "fill=\"\(escaped(ink))\" fill-opacity=\"0.45\""
    var vertical = total.height > area.height + 0.5
    let horizontal = total.width > area.width - (vertical ? track : 0) + 0.5
    if horizontal && !vertical { vertical = total.height > area.height - track + 0.5 }
    guard vertical || horizontal, area.width > 30, area.height > 30 else { return "" }
    // A hüvelyk hossza és helye (own-scroll.js measure): `length` a látható rész, `total` a teljes tartalom.
    func thumb(_ length: Double, _ total: Double, _ scroll: Double) -> (size: Double, at: Double) {
        let size = min(length, max(scrollThumbMinimum, length * length / total))
        return (size, total > length ? (length - size) * min(1, max(0, scroll / (total - length))) : 0)
    }
    var output = ""
    if vertical {
        let bar = thumb(area.height - (horizontal ? track : 0), total.height, scroll.y)
        output += "<rect x=\"\(n(area.x + area.width - track + inset))\" y=\"\(n(area.y + bar.at + inset))\" width=\"\(n(track - 2 * inset))\" height=\"\(n(bar.size - 2 * inset))\" rx=\"4\" \(color)/>"
    }
    if horizontal {
        let bar = thumb(area.width - (vertical ? track : 0), total.width, scroll.x)
        output += "<rect x=\"\(n(area.x + bar.at + inset))\" y=\"\(n(area.y + area.height - track + inset))\" width=\"\(n(bar.size - 2 * inset))\" height=\"\(n(track - 2 * inset))\" rx=\"4\" \(color)/>"
    }
    return "<g class=\"rest-scrollbars\">" + output + "</g>"
}

/// Görgethető szöveg vagy kód a nyugalmi képen, ahogy a szerkesztő jegyzete mutatja: ha a szöveg nem fér el, a
/// görgetősáv elveszi a helyét (keskenyebb tördelés), a mentett helyzet a forrássorokhoz kötött (monoReaderY), és a
/// görgetés a tartalom végéhez szorul. `scroll`: a rajz képpontja a görgethető elem tetejétől.
/// `wrap` nélkül („Disable Wrap”) a sorok nem törnek: `total` a vízszintesen is görgethető tartalom mérete, `area` a sávok által
/// szabadon hagyott rész (a doboz belső területéből), `scroll.x` a vízszintes hely.
private func monoScrolled(_ source: String, ext: String, colored: Bool, wrap: Bool, inner: Double, size: Double, lineHeight: Double, unit: Double,
                          scroll: Point, pad: (top: Double, right: Double, bottom: Double, left: Double), box: (width: Double, height: Double),
                          ink: String, family: String, advance: Double)
    -> (svg: String, total: (width: Double, height: Double), area: (width: Double, height: Double), scroll: (x: Double, y: Double)) {
    let text = tabsExpanded(source)
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    func draw(columns: Int, area: (width: Double, height: Double), total: Double, x: Double, visible: Int)
        -> (svg: String, total: (width: Double, height: Double), area: (width: Double, height: Double), scroll: (x: Double, y: Double)) {
        // A teljes magasság a görgetés szorításához (csak a sorok száma kell, rajz nélkül).
        var rows = 0
        if columns == .max { rows = lines.count } else { for line in lines { rows += max(1, monoRows(monoLine(ArraySlice(Array(line))), columns: columns).count) } }
        let full = Double(rows) * lineHeight
        let wanted = monoReaderY(text, columns: columns, lineHeight: lineHeight, unit: unit, y: max(0, scroll.y), top: pad.top)
        let sy = halfPixel(max(0, min(wanted, full + pad.top + pad.bottom - area.height)))
        let mono = monoTextSVG(text, ext: ext, colored: colored, left: 0, top: 0, columns: columns, visible: visible, size: size, lineHeight: lineHeight, ink: ink,
                               from: sy - pad.top, to: sy - pad.top + area.height, family: family, advance: advance)
        return (mono.svg, (total, full + pad.top + pad.bottom), area, (x, sy))
    }
    if wrap {
        func wrapped(_ width: Double) -> (svg: String, total: (width: Double, height: Double), area: (width: Double, height: Double), scroll: (x: Double, y: Double)) {
            draw(columns: monoColumns(width: width, size: size, advance: advance), area: box, total: 0, x: 0, visible: .max)
        }
        let wide = wrapped(inner)
        return wide.total.height > box.height + 0.5 ? wrapped(max(10, inner - noteScrollbar)) : wide
    }
    // Tördelés nélkül: a leghosszabb sor (a belső margókkal) a tartalom szélessége; a két sáv egymás helyét is elveszi.
    // A betű pontos szélessége (SF Mono: 1266 / 2048 em): hosszú sornál a kerekített 0,618 már képpontokat tévedne.
    let longest = lines.reduce(0.0) { max($0, monoUnits($1)) } * size * (advance == plainMonoAdvance ? 1266.0 / 2048 : advance)
    let width = pad.left + longest + pad.right, height = Double(lines.count) * lineHeight + pad.top + pad.bottom
    var area = box
    if height > area.height + 0.5 { area.width -= noteScrollbar }
    if width > area.width + 0.5 {
        area.height -= noteScrollbar
        if area.width == box.width, height > area.height + 0.5 { area.width -= noteScrollbar }
    }
    // Az emodzsik és a keleti írásjelek szélessége becsült: ott a böngészőben mért, jobb szélre görgetett hely kissé túl lehet rajta.
    let slack = text.unicodeScalars.contains { $0.value >= 0x2E80 } ? longest * 0.05 : 0
    let x = width > area.width + 0.5 ? halfPixel(max(0, min(scroll.x, width.rounded(.up) - area.width + slack))) : 0
    return draw(columns: .max, area: area, total: width, x: x, visible: Int((x + area.width) / (size * advance) * 1.05) + 8)
}

/// A tabulátor a következő negyedik oszlopig tartó szóköz (app.css .node-code, .node-plain `tab-size`).
private func tabsExpanded(_ text: String) -> String {
    guard text.utf8.contains(9) else { return text }
    var output = "", column = 0
    for character in text {
        if character == "\t" { let count = 4 - column % 4; output += String(repeating: " ", count: count); column += count }
        else { output.append(character); column = character == "\n" || character == "\r\n" ? 0 : column + 1 }
    }
    return output
}

/// Egy sor szélessége betűhelyekben: a kínai, japán, koreai írásjel és az emodzsi nagyjából két helyet foglal.
private func monoUnits(_ line: Substring) -> Double {
    if line.utf8.count == line.utf8.lazy.filter({ $0 < 0x80 }).count { return Double(line.utf8.count) }
    return line.reduce(0) { $0 + (($1.unicodeScalars.first?.value ?? 0) >= 0x2E80 ? 2 : 1) }
}

/// A görgetés fél képpontra kerekítve, mint az élő jegyzetben (editor.js placedTop): a böngésző sem tárol finomabbat, a Safari csak egészet.
private func halfPixel(_ value: Double) -> Double { StaticRest.webkit ? value.rounded() : (value * 2).rounded() / 2 }

/// A képdoboz képének címe a rajzban: JPEG-nél a megjelenítési változat (`display=1`). Az előnézet beágyazója
/// (Model.swift `picturesLocked`) ugyanezt a címet keresi, ezért a kettő csak együtt változhat.
package func pictureAddress(_ file: CanvasFile, url: String) -> String {
    !file.isCommon && url.hasPrefix("/api/attachment") && [".jpg", ".jpeg"].contains(where: file.asset.lowercased().hasSuffix)
        ? url + "&display=1" : url
}

/// A .md fájldoboz nyugalmi képe a szerkesztőben: ugyanaz a HTML és CSS (app.css `md-kép` szakaszai), mint az élő, kijelölt dobozé,
/// `<foreignObject>`-ben – a képet a böngésző tördeli, így a kijelölés és a szerkesztés semmit sem mozdít el. (A letöltött SVG és a
/// bélyegkép marad a tiszta SVG-s githubMarkdownSVG: ott nem lehet HTML.) A görgetési hely szkript nélkül: a tartalom a
/// görgetés helyéhez igazodik (scroll-snap, negatív scroll-margin). Pozicionált elem nem lehet benne (a Safari rossz helyre rajzolná). A képek a nyugalmi képben nem látszanak (SVG-kép nem tölthet be mást), a helyük megmarad.
enum MarkdownRest {
    /// A betűköz javítása a nagyított rétegben: méret → ezred-em (font-zoom.js `spacing`, `letterFixes` párja).
    static let spacing: [(size: Double, fix: Double)] = [(9, 43), (10, 34.1), (11, 17.6), (11.7, 2.9), (12, -2.9), (13, -14.1), (14, -24.4), (15, -28.8),
        (16, -32.2), (17, -36.7), (18, -34.6), (20, -31.7), (22, -20), (24, -4.4), (26, 2), (28, 8.3), (32, 9.3)]
    static func letterFix(_ size: Double) -> Double {
        guard let next = spacing.firstIndex(where: { $0.size >= size }) else { return spacing.last!.fix }
        if next == 0 { return spacing[0].fix }
        let (a, b) = (spacing[next - 1], spacing[next])
        return a.fix + (b.fix - a.fix) * (size - a.size) / (b.size - a.size)
    }
    private static func letterFixes(_ size: Double) -> String {
        ([("", 1.0), ("-table", 0.9)] + [2, 1.5, 1.25, 1, 0.875, 0.85].enumerated().map { ("-h\($0.offset + 1)", $0.element) }).map { name, scale in
            ";--ls\(name):" + String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), letterFix(size * scale) / 1000) + "em;--opsz\(name):\"opsz\" \(n(min(28, max(17, size * scale))))"
        }.joined()
    }
    private static let style: String = {
        let url = URL(fileURLWithPath: RenderResources.publicDirectory).appendingPathComponent("app.css")
        let css = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let parts = css.components(separatedBy: "/* md-kép */").dropFirst().map { $0.components(separatedBy: "/* md-kép vége */")[0] }
        let rules = parts.joined().replacingOccurrences(of: #"/\*[\s\S]*?\*/"#, with: "", options: .regularExpression)
        return "*{box-sizing:border-box}h1,h2,p{margin-top:0}a{text-decoration:none}img{visibility:hidden}" + rules
            + ".node-note{overflow:auto;width:100%;height:100%}"
    }()
    static func box(_ source: String, x: Double, y: Double, width: Double, height: Double, fontSize: Double, ink: String, surface: String?,
                    justified: Bool, wraps: Bool, rule: String?, dark: Bool, scroll: Point) -> String {
        // A cmark kimenete az SVG-ben XML: az érték nélküli attribútumok és a nem megengedett vezérlőkarakterek itt igazodnak.
        var html = githubMarkdownHTML(source)
        for name in ["data-footnote-ref", "data-footnotes", "data-footnote-backref"] {
            html = html.replacingOccurrences(of: " " + name + ">", with: ">").replacingOccurrences(of: " " + name + " ", with: " ")
        }
        html.unicodeScalars.removeAll { ($0.value < 0x20 && $0 != "\n" && $0 != "\t" && $0 != "\r") || $0.value == 0xFFFE || $0.value == 0xFFFF }
        let padding = rule == nil ? 8.0 : 10.0, side = rule == nil ? 10.0 : 46.0, across = wraps ? 0 : scroll.x
        var look = "color:\(ink);font-size:\(n(fontSize))px;color-scheme:\(dark ? "dark" : "light")"
        if let surface { look += ";--tn-paper:\(surface)" }
        if let rule { look += ";--paper-rule:\(rule)" }
        if scroll.y > 0 || across > 0 { look += ";scroll-snap-type:\(across > 0 ? "both" : "y") mandatory" }
        let from = scroll.y > 0 || across > 0
            ? " style=\"scroll-snap-align:start;scroll-margin-top:\(n(padding - max(0, scroll.y)))px\(across > 0 ? ";scroll-margin-left:\(n(side - across))px" : "")\"" : ""
        let zoom = Double(max(1, abs(StaticRest.fontZoom)))
        if StaticRest.fontZoom > 1 { look += letterFixes(fontSize) }
        return "<style>" + escaped(style) + "</style><g transform=\"translate(\(n(x)) \(n(y))) scale(\(1 / zoom))\"><foreignObject width=\"\(n(width * zoom))\" height=\"\(n(height * zoom))\">"
            + "<div xmlns=\"http://www.w3.org/1999/xhtml\" class=\"node-html node-file\(rule == nil ? "" : " paper-notebook")\" style=\"zoom:\(n(zoom));width:\(n(width))px;height:\(n(height))px\"><div class=\"node-note\(wraps ? "" : " no-wrap")\" style=\"\(escaped(look))\">"
            + "<div class=\"formatted-text md-github\(justified ? " justified-text" : "")\"\(from)>" + html + "</div></div></div></foreignObject></g>"
    }
}

package func staticFileBox(_ node: Idea, file: CanvasFile, url: String, download: String, text: String?, chrome: String, framed: String,
                   publicMark: String, graphics: VisualTheme.Graphics?, darkPage: Bool) -> String {
    let left = node.position.x - node.width / 2, top = node.position.y - node.height / 2
    let width = node.width, height = node.height
    let paper = paperKind(node, graphics)
    let ink = paper != nil ? (node.paperInk ?? node.textColor) : node.labelInk ?? node.textColor
    let surface = hexColor(node.fill)
    let id = escaped(node.id)
    let bare = StaticRest.contentOnly
    var output = bare ? "" : chrome + publicMark
    // Fájlnév a doboz felett (a letöltés linkje), ha látszik (`showName`; a fájl régi `showFilename` mezője nem számít).
    if !bare, node.showsName {
        let name = file.displayName(image: node.isImage)
        let shown = fitted(name, size: 13, available: max(10, width - 8 - 14.3 - 5))
        let total = 14.3 + 5 + measured(shown, size: 13)
        let start = node.position.x - total / 2, middle = top - 15
        output += "<a href=\"\(escaped(download))\" aria-label=\"Letöltés · \(escaped(name))\">"
            + staticIcon("package", x: start, y: middle - 7.15, size: 14.3, color: node.textColor)
            + plainText(shown, x: start + 19.3, y: middle + 4.5, size: 13, color: node.textColor) + "</a>"
    }
    let clipID = "file-clip-" + id
    switch node.root {
    case "image":
        // JPEG a vásznon: a megjelenítési változat (`display=1`, a szerver alap JPEG-je; editor.js displayURL, PERF.md 2026-12-14).
        let picture = pictureAddress(file, url: url)
        output += "<clipPath id=\"\(clipID)\"><rect x=\"\(n(left))\" y=\"\(n(top))\" width=\"\(n(width))\" height=\"\(n(height))\" rx=\"5\"/></clipPath>"
            + "<image href=\"\(escaped(picture))\" x=\"\(n(left))\" y=\"\(n(top))\" width=\"\(n(max(1, width)))\" height=\"\(n(max(1, height)))\" preserveAspectRatio=\"xMidYMid slice\" clip-path=\"url(#\(clipID))\"/>"
    case "audio":
        // Lejátszó (app.css .node-audio): gomb, csúszka, alatta az idő; a sor középre zárva, legfeljebb 246 px széles.
        let style = controlStyle(dark: darkPage)
        let rowWidth = min(246.4, max(60, width - 16)), x = node.position.x - rowWidth / 2, y = top + 8
        output += "<rect x=\"\(n(x + 0.5))\" y=\"\(n(y + 0.5))\" width=\"33\" height=\"37\" rx=\"7\" fill=\"\(style.fill)\" stroke=\"\(style.line)\"/>"
            + staticIcon("play", x: x + 9.08, y: y + 11.08, size: 15.84, color: style.ink)
        let trackLeft = x + 42, trackRight = x + rowWidth, middle = y + 19
        if trackRight > trackLeft + 16 {
            output += "<rect x=\"\(n(trackLeft + 0.5))\" y=\"\(n(middle - 3.5))\" width=\"\(n(trackRight - trackLeft - 1))\" height=\"7\" rx=\"3.5\" fill=\"\(mixedColor(ink, 0.08, surface ?? "#ffffff") ?? "none")\" \(lineInk(ink, 0.45, over: surface))/>"
                + "<circle cx=\"\(n(trackLeft + 8))\" cy=\"\(n(middle))\" r=\"8\" fill=\"\(style.accent)\"/>"
        }
        // Az idő: „0:00 / hossz”, ha a hossz ismert (Model textContents: a hangdoboz „szövege” a hossza másodpercben).
        let time = text.flatMap(Double.init).map { "0:00 / " + AudioDuration.clock($0) } ?? "0:00"
        output += plainText(time, x: node.position.x, y: y + 42 + 8.15 + 11.667 * 0.35, size: 11.667, color: ink, anchor: "middle")
    case "text":
        let fontSize = node.fontSize
        let grid = node.type == "table" || node.type == "csv" || node.type == "xlsx"
        // .node-note: 8 px a doboz belső margója, utána a jegyzet saját belső margója.
        let notebook = paper == "notebook"
        // Táblázat és CSV (app.css .node-grid, döntés: 2026-12-08): nincs belső margó, a táblázat bal széle és teteje a doboz kerete.
        let pad = grid ? (top: 0.0, right: 0.0, bottom: 0.0, left: 0.0)
            : notebook ? (top: 10.0, right: 14.0, bottom: 10.0, left: 46.0) : (top: 8.0, right: 20.0, bottom: 8.0, left: 10.0)
        let inset = grid ? 0.0 : 8.0
        // Munkafüzet: több munkalapnál a fülsor a doboz alján, a rács területe ennyivel kisebb (illesztett táblázatnál a
        // skálázott rétegben, staticFittedTable).
        let sheets = node.type == "table" || node.type == "xlsx" ? text.flatMap { activeSheets($0, sheet: file.sheet) } : nil
        let tabSpace = (sheets?.names.count ?? 0) > 1 && node.contentFit != true ? sheetTabsHeight(fontSize) : 0
        let box = (x: left + inset, y: top + inset, width: max(0, width - 2 * inset), height: max(0, height - 2 * inset - tabSpace))
        let inner = (width: max(10, box.width - pad.left - pad.right), height: max(0, box.height - pad.top - pad.bottom))
        let ext = (file.filename.map { ($0 as NSString).pathExtension } ?? "").lowercased()
        var body = "", contentWidth = inner.width, contentHeight = 0.0
        // A görgethető tartalom teljes mérete a belső margókkal (a nyugalmi kép görgetősávjához).
        var total: (width: Double, height: Double)? = nil
        let scroll = node.scroll ?? Point(x: 0, y: 0)
        // A görgetősáv helyzete (CSV-nél az olvasó nézet képpontjaiban).
        var shown = (x: max(0, scroll.x), y: max(0, scroll.y))
        // Füzetlap vonalai: a látható terület (a görgetősávok nélkül), mint az élő jegyzet háttere.
        var ruled = (width: box.width, height: box.height)
        // A vonalak sorköze: egyenközű jegyzetnél egész képpont, a formázott .md-nél (letöltött kép) 1,6 em.
        var rulePitch = notebookPitch(fontSize)
        // A görgetés a tartalom méretéhez szorítva (mint a böngésző).
        func clamp(_ total: Double, _ room: Double, _ value: Double) -> Double { max(0, min(value, total - room)) }
        // Egyenközű szöveg a görgetés helyén; tördelés nélkül a sávok által szabadon hagyott részre vágva (mint az élő jegyzet).
        func placeMono(_ mono: (svg: String, total: (width: Double, height: Double), area: (width: Double, height: Double), scroll: (x: Double, y: Double))) {
            shown = mono.scroll
            total = mono.total
            let bar = mono.total.height > box.height + 0.5 ? noteScrollbar : 0
            ruled = (min(box.width - bar, mono.area.width), min(box.height, mono.area.height))
            body = "<g transform=\"translate(\(n(box.x + pad.left - mono.scroll.x)) \(n(box.y + pad.top - mono.scroll.y)))\">" + mono.svg + "</g>"
            guard mono.total.width > 0 else { return }
            let areaClip = "text-area-" + id
            body = "<clipPath id=\"\(areaClip)\"><rect x=\"\(n(box.x))\" y=\"\(n(box.y))\" width=\"\(n(max(0, mono.area.width)))\" height=\"\(n(max(0, mono.area.height)))\"/></clipPath>"
                + "<g clip-path=\"url(#\(areaClip))\">" + body + "</g>"
        }
        if node.contentFit == true, let fit = staticFittedTable(node, text: text, ink: ink, surface: surface, graphics: graphics) {
            output += fit
        } else if let text {
            let preview = String(text.prefix(filePreviewLimit))
            switch node.type {
            case "table", "csv", "xlsx":
                let made: Grid?
                var scrollY = scroll.y
                if node.type == "table" || node.type == "xlsx" { made = sheets.map { tableGrid($0.document, fontSize: fontSize, allRows: true) } }
                else {
                    let lines = parseCSVLines(preview, separator: TableCSV.detectSeparator(preview, ext: ext))
                    // A szerkeszthető CSV (a táblázat korlátain belül) olvasó nézete a szerkesztő rácsa (csvGridDocument, minden
                    // sor; 2026-12-08, 300 sor fölött is 2026-12-18, editor.js renderGridWindow); a görgetés így a közös egységben van
                    // (csv-scroll.js). A rács csak a látható részt rajzolja (gridSVG `view`).
                    if lines.count <= TableLimits.maxRows, let document = csvGridDocument(text, ext: ext, fontSize: fontSize) {
                        made = tableGrid(document, fontSize: fontSize, allRows: true)
                    } else {
                        made = csvGrid(lines.map(\.cells), fontSize: fontSize)
                        scrollY = csvReaderScroll(scroll.y, lines: lines.map(\.index), fontSize: fontSize, padTop: pad.top)
                    }
                }
                if let made {
                    contentWidth = made.width + 1
                    contentHeight = made.height + 1
                    let fullWidth = contentWidth + pad.left + pad.right, fullHeight = contentHeight + pad.top + pad.bottom
                    // A böngésző görgetősávjai elveszik a látható terület egy részét (mint az élő jegyzetben).
                    var area = (width: box.width, height: box.height)
                    if fullHeight > area.height + 0.5 { area.width -= noteScrollbar }
                    if fullWidth > area.width + 0.5 {
                        area.height -= noteScrollbar
                        if area.width == box.width, fullHeight > area.height + 0.5 { area.width -= noteScrollbar }
                    }
                    let sx = clamp(fullWidth, area.width, scroll.x), sy = clamp(fullHeight, area.height, scrollY)
                    shown = (sx, sy)
                    let view = (x: sx - pad.left, y: sy - pad.top, width: area.width, height: area.height)
                    total = (fullWidth, fullHeight)
                    let areaClip = "grid-area-" + id
                    body = "<clipPath id=\"\(areaClip)\"><rect x=\"\(n(box.x))\" y=\"\(n(box.y))\" width=\"\(n(max(0, area.width)))\" height=\"\(n(max(0, area.height)))\"/></clipPath>"
                        + "<g clip-path=\"url(#\(areaClip))\"><g transform=\"translate(\(n(box.x + pad.left - sx)) \(n(box.y + pad.top - sy)))\">" + gridSVG(made, ink: ink, paper: surface, view: view, id: "grid-" + id) + "</g></g>"
                } else {
                    body = plainText("A táblázat nem olvasható.", x: box.x + pad.left, y: box.y + pad.top + 14, size: fontSize, color: ink, extra: " fill-opacity=\"0.6\"")
                }
            case "code":
                let size = (notebook ? 1 : 0.92) * fontSize, step = notebook ? notebookPitch(size) : monoLineHeight(size)
                let mono = monoScrolled(preview, ext: ext, colored: CodeHighlight.supports(ext), wrap: node.noWrap != true, inner: inner.width, size: size,
                                        lineHeight: step, unit: fontSize * (notebook ? 1 : 0.92) * 1.4, scroll: scroll, pad: pad,
                                        box: (box.width, box.height), ink: ink, family: staticPlainMono, advance: plainMonoAdvance)
                placeMono(mono)
            default:
                let markdown = ext == "md" || ext == "markdown"
                if markdown && node.rawText != true && StaticRest.contentOnly && StaticRest.scrollbars {
                    output += MarkdownRest.box(preview, x: box.x, y: box.y, width: box.width, height: box.height, fontSize: fontSize, ink: ink, surface: surface,
                                               justified: node.justified == true, wraps: node.noWrap != true, rule: notebook ? graphics?.paper?.rule ?? "#9cc3e6" : nil, dark: darkPage, scroll: scroll)
                } else if markdown && node.rawText != true {
                    // GitHub-nézet (a szerkesztő és a megtekintő .md-github nézetének tiszta SVG-s párja); füzetlapon is.
                    let free = node.noWrap == true
                    func draw(_ width: Double) -> (pieces: [(top: Double, bottom: Double, svg: String)], height: Double, widest: Double) {
                        githubMarkdownSVG(preview, left: box.x + pad.left, top: box.y + pad.top, width: width, ink: ink, surface: surface, base: fontSize,
                                          pitch: notebook ? 1.6 * fontSize : nil, wraps: !free, imageAddress: { markdownImageAddress($0, beside: url) })
                    }
                    // Ha a szöveg nem fér el, a görgetősáv elveszi a helyét (keskenyebb tördelés), mint az élő jegyzetben.
                    var layout = draw(inner.width)
                    let tall = layout.height + pad.top + pad.bottom > box.height + 0.5
                    let room = max(10, inner.width - (tall ? noteScrollbar : 0))
                    // Tördelés nélkül a tartalom a leghosszabb soráig ér (a vonalak és a kódblokkok is), és oldalra is görgethető.
                    let wide = max(room, layout.widest)
                    if wide != inner.width { layout = draw(wide) }
                    let sy = halfPixel(clamp(layout.height + pad.top + pad.bottom, box.height, scroll.y))
                    let sx = free ? halfPixel(clamp(wide, room, scroll.x)) : 0
                    shown = (sx, sy)
                    if tall { ruled.width -= noteScrollbar }
                    rulePitch = 1.6 * fontSize
                    let visible = layout.pieces.filter { $0.bottom > sy - pad.top && $0.top < sy + box.height }
                    body = "<g transform=\"translate(\(n(-sx)) \(n(-sy)))\">" + visible.map(\.svg).joined() + "</g>"
                    total = (wide > room ? wide + pad.left + pad.right : 0, layout.height + pad.top + pad.bottom)
                } else {
                    let size = (notebook ? 1 : 0.92) * fontSize, step = notebook ? notebookPitch(size) : monoLineHeight(size)
                    let mono = monoScrolled(preview, ext: markdown ? "md" : ext, colored: markdown, wrap: node.noWrap != true, inner: inner.width, size: size,
                                            lineHeight: step, unit: fontSize * (notebook ? 1 : 0.92) * 1.4, scroll: scroll, pad: pad,
                                            box: (box.width, box.height), ink: ink, family: staticPlainMono, advance: plainMonoAdvance)
                    placeMono(mono)
                }
            }
        } else {
            body = plainText("…", x: box.x + pad.left, y: box.y + pad.top + 14, size: fontSize, color: ink, extra: " fill-opacity=\"0.6\"")
        }
        if notebook, !body.isEmpty {
            // Füzetlap: a sorvonalak a jegyzet tartalomterületén (app.css .paper-notebook .node-note).
            let pitch = rulePitch, rule = graphics?.paper?.rule ?? "#9cc3e6"
            var d = "", y = box.y + pad.top + 2.5 + 0.36 * fontSize - pitch / 2 + pitch - 0.5 - shown.y.truncatingRemainder(dividingBy: pitch)
            while y < box.y + ruled.height { if y > box.y { d += "M\(n(box.x)) \(n(y))H\(n(box.x + ruled.width))" }; y += pitch }
            if !d.isEmpty { body = "<path d=\"\(d)\" stroke=\"\(escaped(rule))\" stroke-width=\"1\"/>" + body }
        }
        _ = contentWidth; _ = contentHeight
        if !body.isEmpty {
            output += "<clipPath id=\"\(clipID)\"><rect x=\"\(n(box.x))\" y=\"\(n(box.y))\" width=\"\(n(box.width))\" height=\"\(n(box.height))\" rx=\"\(grid ? 0 : 7)\"/></clipPath>"
                + "<g clip-path=\"url(#\(clipID))\">\(body)</g>"
            if StaticRest.scrollbars, let total {
                output += staticScrollbars(area: box, total: total, scroll: shown, ink: ink)
            }
        }
        if tabSpace > 0, let sheets {
            output += sheetTabsSVG(sheets.names, active: sheets.index, x: box.x, y: box.y + box.height, width: box.width, fontSize: fontSize, ink: ink, paper: surface, id: id)
        }
    default:
        // Dokumentum: ikon, kiterjesztés és a Letöltés gomb a doboz közepén (app.css .node-document).
        let ext = ((file.filename ?? file.asset) as NSString).pathExtension.uppercased()
        // A gomb (.node-download.button): 4 px belső margó, csomag ikon, 5 px köz, a felirat 13,6 px-es.
        let style = controlStyle(dark: darkPage)
        let buttonWidth = 4 + 14.96 + 5 + measured("Letöltés", size: 13.6) + 4, buttonHeight = 34.0
        let block = 32 + 2 + 19.6 + 6 + buttonHeight
        let y = node.position.y - block / 2, buttonTop = y + 59.6, buttonLeft = node.position.x - buttonWidth / 2
        output += staticIcon("package", x: node.position.x - 16, y: y, size: 32, color: ink, opacity: 0.8)
            + plainText(ext, x: node.position.x, y: y + 34 + 9.8 + 14 * 0.35, size: 14, color: ink, weight: 700, anchor: "middle")
            + "<a href=\"\(escaped(download))\" aria-label=\"Letöltés · \(escaped(file.displayName(image: false)))\">"
            + "<rect x=\"\(n(buttonLeft + 0.5))\" y=\"\(n(buttonTop + 0.5))\" width=\"\(n(buttonWidth - 1))\" height=\"\(n(buttonHeight - 1))\" rx=\"7\" fill=\"\(style.fill)\" stroke=\"\(style.line)\"/>"
            + staticIcon("package", x: buttonLeft + 4, y: buttonTop + 17 - 7.48, size: 14.96, color: style.ink)
            + plainText("Letöltés", x: buttonLeft + 4 + 14.96 + 5, y: buttonTop + 17 + 13.6 * 0.35, size: 13.6, color: style.ink) + "</a>"
    }
    return bare ? output : output + framed + staticBelow(node, top: top + height, includeLink: true)
}

/// A felület gombjainak színe (app.css .button, :root / sötét mód: --line, --ink, --accent): a szerkesztőben az oldal
/// módja (világos / sötét) adja, itt a munkalap hátterének sötétsége.
private func controlStyle(dark: Bool) -> (fill: String, line: String, ink: String, accent: String) {
    return dark ? ("#253140", "#49596d", "#e4ecf7", "#a7b8ff") : ("#ffffff", "#d8e2ef", "#202d41", "#304ccc")
}

/// „Tartalom a dobozhoz” táblázat és CSV (fittedTable párja): a tábla egyenletesen nagyítva, a doboz bal felső sarkából
/// (margó nélkül, 2026-12-08), a tábla méretére vágva.
private func staticFittedTable(_ node: Idea, text: String?, ink: String, surface: String?, graphics: VisualTheme.Graphics?) -> String? {
    guard let text else { return nil }
    let document: TableDocument
    var tabs: (names: [String], index: Int)? = nil
    switch node.type {
    case "table", "xlsx":
        guard let decoded = activeSheets(text, sheet: node.file?.sheet) else { return nil }
        document = decoded.document
        if decoded.names.count > 1 { tabs = (decoded.names, decoded.index) }
    case "csv":
        let ext = (node.file?.filename.map { ($0 as NSString).pathExtension } ?? "").lowercased()
        guard let grid = csvGridDocument(text, ext: ext, fontSize: node.fontSize) else { return nil }
        document = grid
    default:
        return nil
    }
    // A magasság a rács sormagasságaiból (nagy betűnél a sor a szöveghez nő, mint a szerkesztőben: tableHeight).
    let grid = tableGrid(document, fontSize: node.fontSize, allRows: true)
    // A fülsor a táblával együtt nagyítódik (editor.js fitTableSize): a doboz = (tábla + fülsor) × nagyítás.
    let tableHeight = grid.heights.reduce(0, +) + 1
    let size = TableHTML.size(document, maxRows: document.size.rows), width = size.width + 1, height = tableHeight + (tabs == nil ? 0 : sheetTabsHeight(node.fontSize))
    let scale = max(0.05, min(8, node.width / width, node.height / height))
    // Legfeljebb 2%-os aránykülönbségnél a tábla mindkét irányban a dobozra feszül, hézag nem marad (editor.js fitStretch, 2026-12-18).
    let sx = node.width / width, sy = node.height / height
    let stretched = max(sx, sy) / min(sx, sy) <= 1.02
    let scaling = stretched && sx != sy ? "scale(\(number(sx)) \(number(sy)))" : "scale(\(number(stretched ? sx : scale)))"
    let x = node.position.x - node.width / 2, y = node.position.y - node.height / 2
    let clip = "fit-clip-" + escaped(node.id)
    let sheetTabs = tabs.map { sheetTabsSVG($0.names, active: $0.index, x: 0, y: tableHeight, width: width, fontSize: node.fontSize, ink: ink, paper: surface,
                                            id: "fit-" + escaped(node.id)) } ?? ""
    return "<g class=\"table-fit\" transform=\"translate(\(n(x)) \(n(y))) \(scaling)\"><clipPath id=\"\(clip)\"><rect width=\"\(n(width))\" height=\"\(n(height))\"/></clipPath><g clip-path=\"url(#\(clip))\">"
        + gridSVG(grid, ink: ink, paper: surface, view: (0, 0, width, tableHeight), id: "fit-" + escaped(node.id)) + sheetTabs + "</g></g>"
}

// MARK: - Grafikon (Public/chart.js párja)

private enum ChartValue { case number(Double), text(String), bool(Bool), empty }

private func chartRows(_ source: Idea, text: String, sheet: String?) -> [[ChartValue]]? {
    if source.type == "table" || source.type == "xlsx" {
        guard let document = activeTable(text, sheet: sheet) else { return nil }
        // Kiírt típusok: a kétszintű lezárás típusának kikövetkeztetése lassú volt (TODO „Fordítási idő”).
        return (0..<document.size.rows).map { (r: Int) -> [ChartValue] in
            (0..<document.size.cols).map { (c: Int) -> ChartValue in
                switch document[CellAddress(row: r, col: c)]?.v {
                case .number(let value)?: .number(value)
                case .text(let value)?: .text(value)
                case .bool(let value)?: .bool(value)
                default: .empty
                }
            }
        }
    }
    let part = String(text.prefix(2_000_000))
    let ext = (source.file?.filename ?? source.file?.asset ?? "").split(separator: ".").last.map(String.init) ?? ""
    return csvEditorRows(part, separator: TableCSV.detectSeparator(part, ext: ext)).map { $0.map { .text($0) } }
}

private func jsString(_ value: Double) -> String {
    if value == value.rounded(), abs(value) < 1e21 { return String(Int64(value)) }
    return "\(value)"
}

private func chartText(_ value: ChartValue) -> String {
    switch value {
    case .number(let v): jsString(v)
    case .text(let t): t
    case .bool(let b): b ? "true" : "false"
    case .empty: ""
    }
}

private func filled(_ value: ChartValue?) -> Bool {
    switch value {
    case nil, .empty?: false
    case .text(let t)?: !t.isEmpty
    default: true
    }
}

/// Szám a cellából: magyar és angol írásmóddal is (chart.js toNumber).
private func chartNumber(_ value: ChartValue?) -> Double? {
    switch value {
    case .number(let v)?: return v.isFinite ? v : nil
    case .text(let source)?:
        var text = source.filter { !$0.isWhitespace && $0 != "\u{00A0}" && $0 != "\u{202F}" }
        guard !text.isEmpty else { return nil }
        if text.hasSuffix("%") { text.removeLast() }
        let body = text.drop { $0 == "-" || $0 == "+" }
        guard text.count - body.count <= 1, !body.isEmpty, body.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }),
              body.contains(where: \.isNumber) else { return nil }
        let dots = text.filter { $0 == "." }.count, commas = text.filter { $0 == "," }.count
        if dots > 0 && commas > 0 {
            let decimal: Character = text.lastIndex(of: ".")! > text.lastIndex(of: ",")! ? "." : ","
            text = text.filter { $0 != (decimal == "." ? "," : ".") }
            if text.filter({ $0 == decimal }).count > 1 { return nil }
            text = text.replacingOccurrences(of: String(decimal), with: ".")
        } else if commas == 1 { text = text.replacingOccurrences(of: ",", with: ".") }
        else if commas > 1 { text = text.replacingOccurrences(of: ",", with: "") }
        else if dots > 1 { text = text.replacingOccurrences(of: ".", with: "") }
        if text.hasPrefix("+") { text.removeFirst() }
        guard let number = Double(text), number.isFinite else { return nil }
        return number
    default: return nil
    }
}

/// Magyar számformátum (Intl.NumberFormat("hu-HU")): nem törhető szóközzel tagolva (öt jegytől), tizedesvessző.
package func huNumber(_ value: Double, digits: Int = 2) -> String {
    let factor = pow(10, Double(digits))
    let rounded = (abs(value) * factor).rounded(.toNearestOrAwayFromZero) / factor
    let negative = value < 0 && rounded > 0
    let whole = rounded.rounded(.down)
    var fraction = String(format: "%.\(digits)f", rounded - whole).dropFirst(2).description
    while fraction.hasSuffix("0") { fraction.removeLast() }
    var integer = String(Int64(whole))
    if integer.count >= 5 {
        var grouped = ""
        for (index, character) in integer.reversed().enumerated() {
            if index > 0 && index % 3 == 0 { grouped.append("\u{00A0}") }
            grouped.append(character)
        }
        integer = String(grouped.reversed())
    }
    return (negative ? "-" : "") + integer + (fraction.isEmpty ? "" : "," + fraction)
}

/// Rövid alak (Intl compact): E, M, Mrd, B.
private func huCompact(_ value: Double) -> String {
    let units: [(Double, String)] = [(1e12, "B"), (1e9, "Mrd"), (1e6, "M"), (1e3, "E")]
    for (size, unit) in units where abs(value) >= size {
        return huNumber(value / size, digits: 1) + "\u{00A0}" + unit
    }
    return huNumber(value, digits: 1)
}

private let chartPalette = (light: ["#2a78d6", "#eb6834", "#1baf7a", "#eda100", "#e87ba4", "#008300", "#6250d6", "#e34948"],
                            dark: ["#3987e5", "#d95926", "#199e70", "#c98500", "#d55181", "#0ca30c", "#9085e9", "#e66767"])

/// d3-array tickSpec / ticks / tickIncrement és a lineáris skála nice() párja.
private func tickSpec(_ start: Double, _ stop: Double, _ count: Double) -> (Double, Double, Double) {
    let step = (stop - start) / max(0, count), power = floor(log10(step)), error = step / pow(10, power)
    let factor: Double = error >= sqrt(50) ? 10 : error >= sqrt(10) ? 5 : error >= sqrt(2) ? 2 : 1
    var i1: Double, i2: Double, inc: Double
    if power < 0 {
        inc = pow(10, -power) / factor
        i1 = (start * inc).rounded(); i2 = (stop * inc).rounded()
        if i1 / inc < start { i1 += 1 }
        if i2 / inc > stop { i2 -= 1 }
        inc = -inc
    } else {
        inc = pow(10, power) * factor
        i1 = (start / inc).rounded(); i2 = (stop / inc).rounded()
        if i1 * inc < start { i1 += 1 }
        if i2 * inc > stop { i2 -= 1 }
    }
    if i2 < i1 && 0.5 <= count && count < 2 { return tickSpec(start, stop, count * 2) }
    return (i1, i2, inc)
}

private func ticks(_ start: Double, _ stop: Double, _ count: Double) -> [Double] {
    guard count > 0 else { return [] }
    if start == stop { return [start] }
    let (i1, i2, inc) = tickSpec(start, stop, count)
    guard i2 >= i1 else { return [] }
    // Kiírt típusokkal: a vegyes ternary egy zárójelben másodpercekig tartott a típusellenőrzésben.
    return (0...Int(i2 - i1)).map { (step: Int) -> Double in
        let index: Double = i1 + Double(step)
        return inc < 0 ? index / -inc : index * inc
    }
}

private func niceDomain(_ low: Double, _ high: Double, _ count: Double) -> (Double, Double) {
    var start = low, stop = high, previous: Double?
    for _ in 0..<10 {
        let step = tickSpec(start, stop, count).2
        if step == previous { return (start, stop) }
        if step > 0 { start = floor(start / step) * step; stop = ceil(stop / step) * step }
        else if step < 0 { start = ceil(start * step) / step; stop = floor(stop * step) / step }
        else { break }
        previous = step
    }
    return (start, stop)
}

private func r2(_ value: Double) -> String { n((value * 100).rounded() / 100) }
private func chartWidth(_ text: String, _ size: Double = 11) -> Double { Double(text.count) * size * 0.56 }
private func chartFit(_ text: String, _ width: Double, _ size: Double = 11) -> String {
    let room = max(1, Int(floor(width / (size * 0.56))))
    return text.count <= room ? text : room < 3 ? "" : String(text.prefix(room - 1)) + "…"
}

/// A grafikon SVG-je (chart.js chartSVG): `width` × `height` méretű beágyazott `<svg>`, a tinta a doboz szövegszíne.
private func chartSVG(_ rows: [[ChartValue]]?, _ chart: ChartSettings, width rawWidth: Double, height rawHeight: Double,
                      ink: String, surface: String?, dark: Bool) -> String {
    let width = max(40, rawWidth.rounded()), height = max(30, rawHeight.rounded())
    let separator = surface ?? (dark ? "#1a1a19" : "#ffffff")
    func wrap(_ inner: String, _ label: String) -> String {
        "<svg width=\"\(n(width))\" height=\"\(n(height))\" viewBox=\"0 0 \(n(width)) \(n(height))\" role=\"img\" aria-label=\"\(escaped(label))\" font-family=\"\(staticSans)\">\(inner)</svg>"
    }
    func message(_ text: String) -> String {
        wrap("<text x=\"\(r2(width / 2))\" y=\"\(r2(height / 2))\" text-anchor=\"middle\" font-size=\"12\" fill=\"\(escaped(ink))\" fill-opacity=\"0.7\">\(escaped(chartFit(text, width - 12, 12)))</text>", text)
    }
    guard let rows else { return message("A táblázat nem olvasható.") }
    let kinds = ["bar": "Oszlop", "line": "Vonal", "pie": "Kör", "scatter": "Pont"]
    let kind = kinds[chart.kind] != nil ? chart.kind : "bar"
    let scatter = kind == "scatter"
    // Oszlopok (chartColumns).
    let header = chart.header != false && rows.count > 1
    let body = (header ? Array(rows.dropFirst()) : rows).filter { $0.contains(where: filled) }
    let count = rows.prefix(5000).map(\.count).max() ?? 0
    struct Column { var index: Int; var name: String; var numeric: Bool; var used: Int }
    var columns: [Column] = []
    for c in 0..<count {
        var numbers = 0, used = 0
        for row in body where filled(c < row.count ? row[c] : nil) {
            used += 1
            if chartNumber(row[c]) != nil { numbers += 1 }
        }
        let title = header && filled(c < rows[0].count ? rows[0][c] : nil) ? chartText(rows[0][c]).trimmingCharacters(in: .whitespaces) : ""
        var letters = "", n = c + 1
        while n > 0 { letters = String(UnicodeScalar(UInt8(65 + (n - 1) % 26))) + letters; n = (n - 1) / 26 }
        columns.append(Column(index: c, name: title.isEmpty ? letters : title, numeric: numbers > 0 && numbers * 2 >= used, used: used))
    }
    // Adatok (chartData).
    let valid = { (index: Int) in index >= 0 && index < columns.count }
    var labelColumn: Int? = chart.labels.flatMap { valid($0) ? $0 : nil }
    if chart.labels == nil {
        let numeric = columns.filter(\.numeric)
        labelColumn = (scatter ? numeric.first : columns.first { !$0.numeric && $0.used > 0 } ?? (numeric.count > 1 ? numeric[0] : nil))?.index
    }
    if scatter, let label = labelColumn, !columns[label].numeric { labelColumn = columns.first(where: \.numeric)?.index }
    let limit = kind == "pie" ? 1 : scatter ? 3 : 8
    let chosen = (chart.values ?? []).filter { valid($0) && columns[$0].numeric && $0 != labelColumn }
    var unique: [Int] = []
    for index in chosen where !unique.contains(index) { unique.append(index) }
    let valueColumns = Array((unique.isEmpty ? columns.filter { $0.numeric && $0.index != labelColumn }.map(\.index) : unique).prefix(limit))
    let rowLimit = ["bar": 200, "pie": 200, "line": 5000, "scatter": 5000][kind] ?? 200
    let used = Array(body.prefix(rowLimit))
    func at(_ row: [ChartValue], _ c: Int) -> ChartValue? { c < row.count ? row[c] : nil }
    let labels = used.enumerated().map { index, row in labelColumn.map { filled(at(row, $0)) ? chartText(row[$0]) : "" } ?? String(index + 1) }
    let labelName = labelColumn.map { columns[$0].name } ?? ""
    let xs: [Double?]? = scatter && labelColumn != nil ? used.map { chartNumber(at($0, labelColumn!)) } : nil
    let series = valueColumns.map { index in (name: columns[index].name, values: used.map { chartNumber(at($0, index)) }) }
    guard !series.isEmpty, !labels.isEmpty else { return message("Nincs ábrázolható számoszlop.") }
    let colors = dark ? chartPalette.dark : chartPalette.light
    let name = (kinds[kind] ?? "") + "diagram: " + series.map(\.name).joined(separator: ", ")
    let faint = { (amount: Double) in "fill=\"\(escaped(ink))\" fill-opacity=\"\(n(amount))\"" }

    if kind == "pie" {
        let item = series[0]
        var slices = labels.enumerated().compactMap { index, label -> (label: String, value: Double)? in
            guard let value = item.values[index], value > 0 else { return nil }
            return (label.isEmpty ? String(index + 1) : label, value)
        }
        guard !slices.isEmpty else { return message("A kördiagramhoz pozitív számok kellenek.") }
        if slices.count > 8 {
            let kept = Set(slices.indices.sorted { slices[$0].value > slices[$1].value }.prefix(7))
            let rest = slices.indices.filter { !kept.contains($0) }.reduce(0) { $0 + slices[$1].value }
            slices = slices.indices.filter { kept.contains($0) }.map { slices[$0] } + [("Egyéb", rest)]
        }
        let total = slices.reduce(0) { $0 + $1.value }
        let share = { (value: Double) in huNumber(value / total * 100, digits: 1) + "%" }
        let beside = width >= height * 1.25 && width >= 260
        let rowHeight = 16.0, count = Double(slices.count)
        let keyWidth = beside ? min(width * 0.5, (slices.map { chartWidth($0.label + "  " + share($0.value)) }.max() ?? 0) + 26) : width - 12
        let keyHeight = beside ? 0 : min(count * rowHeight + 4, height * 0.45)
        let shown = beside ? slices.count : max(0, Int(floor((keyHeight - 4) / rowHeight)))
        let plotWidth = beside ? width - keyWidth - 8 : width, plotHeight = height - keyHeight
        let radius = min(plotWidth, plotHeight) / 2 - 6
        guard radius >= 12 else { return message("Kevés a hely a grafikonhoz.") }
        var svg = "<g transform=\"translate(\(r2(plotWidth / 2)) \(r2(plotHeight / 2)))\">"
        var angle = 0.0
        for (index, slice) in slices.enumerated() {
            let sweep = slice.value / total * 2 * .pi, end = angle + sweep
            let path: String
            if slices.count == 1 {
                path = "M0,\(r2(-radius))A\(r2(radius)),\(r2(radius)),0,1,1,0,\(r2(radius))A\(r2(radius)),\(r2(radius)),0,1,1,0,\(r2(-radius))Z"
            } else {
                path = "M\(r2(radius * sin(angle))),\(r2(-radius * cos(angle)))A\(r2(radius)),\(r2(radius)),0,\(sweep > .pi ? 1 : 0),1,\(r2(radius * sin(end))),\(r2(-radius * cos(end)))L0,0Z"
            }
            svg += "<path d=\"\(path)\" fill=\"\(colors[index % colors.count])\" stroke=\"\(escaped(separator))\" stroke-width=\"\(slices.count > 1 ? 2 : 0)\" stroke-linejoin=\"round\"><title>\(escaped(slice.label + ": " + huNumber(slice.value) + " (" + share(slice.value) + ")"))</title></path>"
            angle = end
        }
        svg += "</g>"
        let keyX = beside ? plotWidth + 4 : 6, keyY = beside ? max(4, (height - count * rowHeight) / 2) : plotHeight + 2
        for (index, slice) in slices.prefix(shown).enumerated() {
            let y = keyY + Double(index) * rowHeight, percent = share(slice.value)
            svg += "<rect x=\"\(r2(keyX))\" y=\"\(r2(y + 1))\" width=\"10\" height=\"10\" rx=\"2\" fill=\"\(colors[index % colors.count])\"/>"
                + "<text x=\"\(r2(keyX + 14))\" y=\"\(r2(y + 10))\" font-size=\"11\" \(faint(0.85))>\(escaped(chartFit(slice.label, keyWidth - 22 - chartWidth(percent) - 8))) <tspan fill-opacity=\"0.6\">\(escaped(percent))</tspan></text>"
        }
        return wrap(svg, name)
    }

    // Jelmagyarázat két vagy több sorozatnál (legend).
    var keySVG = "", keyHeight = 0.0
    if series.count >= 2 {
        var x = 0.0, y = 0.0
        for (index, item) in series.enumerated() {
            let label = chartFit(item.name, min(160, width - 8 - 18)), size = 18 + chartWidth(label) + 12
            if x > 0 && x + size > width - 8 { x = 0; y += 16 }
            keySVG += "<rect x=\"\(r2(x))\" y=\"\(n(y + 2))\" width=\"10\" height=\"10\" rx=\"2\" fill=\"\(colors[index])\"/>"
                + "<text x=\"\(r2(x + 14))\" y=\"\(n(y + 11))\" font-size=\"11\" \(faint(0.85))>\(escaped(label))</text>"
            x += size
        }
        keyHeight = y + 22
    }
    let values = series.flatMap(\.values).compactMap { $0 }
    guard var low = values.min(), var high = values.max() else { return message("Nincs ábrázolható számoszlop.") }
    if kind == "bar" || (low >= 0 && low < high * 0.5) { low = min(0, low) }
    if kind == "bar" { high = max(0, high) }
    if low == high { low -= 1; high += 1 }
    let top = 6 + keyHeight, bottom = height - 22
    let yCount = max(2, floor((bottom - top) / 34))
    let domain = niceDomain(low, high, yCount)
    let y = { (value: Double) in bottom + (value - domain.0) / (domain.1 - domain.0) * (top - bottom) }
    let yTicks = ticks(domain.0, domain.1, yCount)
    let big = max(abs(domain.0), abs(domain.1)) >= 10000
    let tickText = { (value: Double) in big ? huCompact(value) : huNumber(value) }
    let left = min(width * 0.3, (yTicks.map { chartWidth(tickText($0)) }.max() ?? 0) + 10), right = width - 8
    guard right - left >= 30, bottom - top >= 24 else { return message("Kevés a hely a grafikonhoz.") }
    var svg = "<g transform=\"translate(4 0)\">\(keySVG)</g>"
    for tick in yTicks {
        svg += "<line x1=\"\(r2(left))\" x2=\"\(r2(right))\" y1=\"\(r2(y(tick)))\" y2=\"\(r2(y(tick)))\" stroke=\"\(escaped(ink))\" stroke-opacity=\"\(tick == 0 ? "0.45" : "0.14")\"/>"
            + "<text x=\"\(r2(left - 5))\" y=\"\(r2(y(tick) + 3.5))\" text-anchor=\"end\" font-size=\"11\" \(faint(0.7))>\(escaped(tickText(tick)))</text>"
    }
    func tip(_ seriesName: String, _ label: String, _ value: Double) -> String {
        "<title>\(escaped((series.count > 1 || label.isEmpty ? seriesName + (label.isEmpty ? "" : " · ") : "") + label + ": " + huNumber(value)))</title>"
    }
    func axisLabel(_ x: Double, _ text: String) -> String {
        "<text x=\"\(r2(x))\" y=\"\(n(bottom + 14))\" text-anchor=\"middle\" font-size=\"11\" \(faint(0.7))>\(escaped(text))</text>"
    }
    if scatter {
        let present = (xs ?? []).compactMap { $0 }
        guard var from = present.min(), var to = present.max() else { return message("A pontdiagram x tengelyéhez számoszlop kell.") }
        if from == to { from -= 1; to += 1 }
        let xCount = max(2, floor((right - left) / 70))
        let xDomain = niceDomain(from, to, xCount)
        let x = { (value: Double) in left + 6 + (value - xDomain.0) / (xDomain.1 - xDomain.0) * (right - left - 12) }
        let wide = max(abs(xDomain.0), abs(xDomain.1)) >= 1_000_000
        for tick in ticks(xDomain.0, xDomain.1, xCount) { svg += axisLabel(x(tick), wide ? huCompact(tick) : huNumber(tick)) }
        for (s, item) in series.enumerated() {
            for (i, value) in item.values.enumerated() {
                guard let value, let px = xs?[i] else { continue }
                svg += "<circle cx=\"\(r2(x(px)))\" cy=\"\(r2(y(value)))\" r=\"4\" fill=\"\(colors[s])\" fill-opacity=\"0.8\" stroke=\"\(escaped(separator))\" stroke-width=\"1\">"
                    + tip(item.name, (labelName.isEmpty ? "x " : labelName + " ") + huNumber(px), value) + "</circle>"
            }
        }
        return wrap(svg, name)
    }
    let total = Double(labels.count)
    let longest = min(90, max(labels.map { chartWidth($0) }.max() ?? 0, 8))
    let every = max(1, Int(ceil(total * (longest + 8) / (right - left))))
    let labelRoom = (right - left) / ceil(total / Double(every)) - 6
    if kind == "bar" {
        let step = (right - left) / max(1, total - 0.25 + 0.24), start = left + (right - left - step * (total - 0.25)) * 0.5
        let bandwidth = step * 0.75
        let slot = bandwidth / Double(series.count), bar = max(1, min(24, slot - (slot > 4 ? 2 : 0)))
        let zero = y(max(domain.0, min(0, domain.1)))
        for (i, label) in labels.enumerated() {
            let band = start + step * Double(i)
            for (s, item) in series.enumerated() {
                guard let value = item.values[i], value != 0 else { continue }
                let bx = band + Double(s) * slot + (slot - bar) / 2, y1 = y(value)
                let radius = min(4, bar / 2, abs(y1 - zero)), up: Double = y1 < zero ? 1 : -1
                let d = "M\(r2(bx)),\(r2(zero))V\(r2(y1 + up * radius))Q\(r2(bx)),\(r2(y1)) \(r2(bx + radius)),\(r2(y1))H\(r2(bx + bar - radius))Q\(r2(bx + bar)),\(r2(y1)) \(r2(bx + bar)),\(r2(y1 + up * radius))V\(r2(zero))Z"
                svg += "<path d=\"\(d)\" fill=\"\(colors[s])\">\(tip(item.name, label, value))</path>"
            }
            if i % every == 0 { svg += axisLabel(band + bandwidth / 2, chartFit(label, labelRoom)) }
        }
        return wrap(svg, name)
    }
    let step = (right - left) / max(1, total - 1 + 1), start = left + (right - left - step * (total - 1)) * 0.5
    let x = { (index: Int) in start + step * Double(index) }
    let dots = labels.count <= 60
    for (s, item) in series.enumerated() {
        var d = "", open = false
        for (i, value) in item.values.enumerated() {
            guard let value else { open = false; continue }
            d += (open ? "L" : "M") + "\(r2(x(i))),\(r2(y(value)))"
            open = true
        }
        svg += "<path d=\"\(d)\" fill=\"none\" stroke=\"\(colors[s])\" stroke-width=\"2\" stroke-linejoin=\"round\" stroke-linecap=\"round\"/>"
        for (i, value) in item.values.enumerated() {
            guard let value else { continue }
            svg += "<circle cx=\"\(r2(x(i)))\" cy=\"\(r2(y(value)))\" r=\"\(dots ? "3.5" : "3")\" fill=\"\(colors[s])\"\(dots ? " stroke=\"\(escaped(separator))\" stroke-width=\"1.5\"" : " fill-opacity=\"0\"")>\(tip(item.name, labels[i], value))</circle>"
        }
    }
    for (i, label) in labels.enumerated() where i % every == 0 { svg += axisLabel(x(i), chartFit(label, labelRoom)) }
    return wrap(svg, name)
}

/// Grafikon doboz önálló SVG-ben (chartBox párja): a rajz a doboz tartalomterületén (8 px belső margó), alatta a megjegyzés.
package func staticChartBox(_ node: Idea, source: Idea?, sourceText: String?, chrome: String) -> String {
    let left = node.position.x - node.width / 2, top = node.position.y - node.height / 2
    let ink = node.labelInk ?? node.textColor
    let surface = node.resolvedBackgroundMode == .free ? nil : hexColor(node.fill)
    let dark = surface.map { isDarkColor($0) } ?? (hexColor(ink) != nil && !isDarkColor(ink))
    var content: String
    if let source {
        let rows = sourceText.flatMap { chartRows(source, text: $0, sheet: node.chart?.sheet) }
        content = chartSVG(rows, node.chart ?? ChartSettings(kind: "bar"), width: node.width - 16, height: node.height - 16, ink: ink, surface: surface, dark: dark)
        let width = max(40, (node.width - 16).rounded()), height = max(30, (node.height - 16).rounded())
        content = content.replacingOccurrences(of: "<svg width=", with: "<svg x=\"\(n(node.position.x - width / 2))\" y=\"\(n(node.position.y - height / 2))\" width=")
    } else {
        content = plainText("Köss be egy táblázatot.", x: node.position.x, y: node.position.y + 4.5, size: 14, color: ink, anchor: "middle", extra: " fill-opacity=\"0.6\"")
    }
    _ = left; _ = top
    if StaticRest.contentOnly { return content }
    return chrome + content + staticBelow(node, top: node.position.y + node.height / 2, includeLink: false)
}

// MARK: - Ikonok beágyazása

/// A felület ikonjai (Public/icons.svg) szimbólumonként, egyszer beolvasva.
private let iconSymbols: [String: String] = {
    let url = URL(fileURLWithPath: RenderResources.publicDirectory).appendingPathComponent("icons.svg")
    guard let sprite = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
    var result: [String: String] = [:]
    var rest = sprite[...]
    while let start = rest.range(of: "<symbol id=\""), let end = rest.range(of: "</symbol>", range: start.upperBound..<rest.endIndex) {
        let id = rest[start.upperBound...].prefix { $0 != "\"" }
        result[String(id)] = String(rest[start.lowerBound..<end.upperBound])
        rest = rest[end.upperBound...]
    }
    return result
}()

/// Önálló SVG: a `/icons.svg#név` hivatkozások helyett a fájlba ágyazott szimbólumok (`#név`).
package func inlineIcons(_ svg: String) -> String {
    var result = svg, symbols: [String] = []
    var names = Set<String>(), search = svg[...]
    while let range = search.range(of: "href=\"/icons.svg#") {
        let name = search[range.upperBound...].prefix { $0 != "\"" }
        names.insert(String(name))
        search = search[range.upperBound...]
    }
    for name in names.sorted() {
        guard let symbol = iconSymbols[name] else { continue }
        symbols.append(symbol)
        result = result.replacingOccurrences(of: "href=\"/icons.svg#\(name)\"", with: "href=\"#\(name)\"")
    }
    if !symbols.isEmpty, let defs = result.range(of: "<defs>") { result.insert(contentsOf: symbols.joined(), at: defs.upperBound) }
    return result
}

// MARK: - Betűszélesség

/// A rendszerbetű (Macen SF Pro Text, 12 px-en Chrome-ban mérve) betűszélessége ezredem-ben 400, 600 és 700 vastagságnál. Az önálló
/// SVG feliratainak és Markdown-szövegének tördeléséhez (a táblázat egyenközű, 2026-12-18: fitted).
private let sansWidths: [Character: (Int, Int, Int)] = [
    " ": (281, 266, 258), "!": (311, 341, 356), "\"": (478, 539, 569), "#": (630, 658, 671), "$": (630, 658, 671), "%": (925, 999, 1036),
    "&": (711, 733, 745), "'": (297, 331, 348), "(": (382, 413, 429), ")": (382, 413, 429), "*": (472, 480, 484), "+": (630, 658, 671),
    ",": (297, 331, 348), "-": (472, 480, 484), ".": (297, 331, 348), "/": (305, 325, 334), "0": (630, 667, 685), "1": (464, 496, 512),
    "2": (604, 630, 643), "3": (627, 655, 669), "4": (644, 672, 687), "5": (618, 648, 664), "6": (637, 668, 684), "7": (588, 611, 623),
    "8": (639, 675, 694), "9": (637, 668, 684), ":": (297, 331, 348), ";": (297, 331, 348), "<": (630, 658, 671), "=": (630, 658, 671),
    ">": (630, 658, 671), "?": (513, 542, 557), "@": (918, 924, 927), "A": (674, 713, 732), "B": (657, 681, 693), "C": (716, 733, 741),
    "D": (727, 740, 748), "E": (596, 613, 622), "F": (572, 589, 598), "G": (747, 756, 760), "H": (742, 770, 783), "I": (268, 301, 318),
    "J": (538, 580, 601), "K": (659, 692, 709), "L": (568, 586, 595), "M": (874, 896, 907), "N": (742, 759, 768), "O": (771, 781, 787),
    "P": (635, 661, 674), "Q": (771, 781, 787), "R": (653, 681, 694), "S": (637, 663, 675), "T": (634, 651, 660), "U": (737, 752, 760),
    "V": (674, 706, 721), "W": (968, 996, 1009), "X": (679, 712, 729), "Y": (655, 690, 708), "Z": (662, 671, 676), "[": (382, 413, 429),
    "\\": (305, 325, 334), "]": (382, 413, 429), "^": (630, 658, 671), "_": (546, 576, 590), "`": (500, 500, 500), "a": (552, 577, 590),
    "b": (614, 639, 651), "c": (560, 578, 587), "d": (614, 639, 651), "e": (571, 591, 601), "f": (362, 396, 413), "g": (609, 633, 646),
    "h": (588, 618, 632), "i": (247, 274, 287), "j": (247, 273, 287), "k": (543, 582, 602), "l": (253, 281, 295), "m": (870, 912, 932),
    "n": (583, 613, 627), "o": (591, 610, 620), "p": (610, 635, 647), "q": (609, 635, 647), "r": (390, 423, 440), "s": (514, 543, 557),
    "t": (363, 399, 417), "u": (583, 613, 627), "v": (542, 569, 583), "w": (774, 823, 847), "x": (524, 562, 581), "y": (543, 579, 597),
    "z": (539, 557, 566), "{": (382, 413, 429), "|": (259, 286, 299), "}": (382, 413, 429), "~": (630, 658, 671), "á": (552, 577, 590),
    "é": (571, 591, 601), "í": (247, 274, 287), "ó": (591, 610, 620), "ö": (591, 610, 620), "ő": (591, 610, 620), "ú": (583, 613, 627),
    "ü": (583, 613, 627), "ű": (583, 613, 627), "Á": (674, 713, 732), "É": (596, 613, 622), "Í": (268, 301, 318), "Ó": (771, 781, 787),
    "Ö": (771, 781, 787), "Ő": (771, 781, 787), "Ú": (737, 752, 760), "Ü": (737, 752, 760), "Ű": (737, 752, 760), "–": (583, 613, 627),
    "—": (874, 896, 907), "…": (805, 904, 954), "•": (472, 480, 484), "€": (630, 677, 701), "„": (459, 522, 553), "”": (459, 522, 553),
    "’": (297, 331, 348)
]

/// Egy betű szélessége em-ben a rendszerbetűvel (`weight`: 400–700, köztes vastagság arányosan).
package func sansLetter(_ letter: Character, weight: Int = 400) -> Double {
    // A nem törhető szóköz (a számok ezres elválasztója) olyan széles, mint a szóköz, a keskeny a fele (Chrome-ban mérve, 2026-12-18).
    if letter == "\u{00A0}" { return sansLetter(" ", weight: weight) }
    if letter == "\u{202F}" { return sansLetter(" ", weight: weight) / 2 }
    guard let (a, b, c) = sansWidths[letter] else { return letterWidth(letter) * 0.9 }
    let t = Double(max(400, min(700, weight)) - 400) / 300
    return (t <= 2.0 / 3 ? Double(a) + (Double(b) - Double(a)) * t * 1.5 : Double(b) + (Double(c) - Double(b)) * (t - 2.0 / 3) * 3) / 1000
}

/// A rendszerbetű betűköze a mérettől függ (SF Pro optikai mérete): a 12 px-es táblázathoz képest betűnként ennyi
/// ezredem (Chrome-ban mérve, 2026-12-17; `regular`: 400, `bold`: 700). Nélküle a címsor és a félkövér szó után álló
/// szöveg a nyugalmi képen arrébb kerülne, mint a kijelölt dobozban.
private let sansSpacing: [(size: Double, regular: Double, bold: Double)] = [
    (10, 10, 10), (11, 4.2, 4.2), (12, -1.7, -1.7), (13, -7.5, -7.6), (14, -12.4, -12.5), (15, -17.3, -17.4), (16, -21.2, -21.3),
    (17, -27.1, -27.1), (18, -29, -28.6), (20, -38.7, -36.8), (22, -45.8, -41.5), (24, -49, -42.2), (26, -49.2, -41.6), (28, -49.4, -40.9),
    (32, -50.4, -41.9), (40, -53.8, -45.3), (64, -59.7, -51.2)
]
package func sansTracking(size: Double, weight: Int = 400) -> Double {
    let t = Double(max(400, min(700, weight)) - 400) / 300
    func at(_ entry: (size: Double, regular: Double, bold: Double)) -> Double { entry.regular + (entry.bold - entry.regular) * t }
    guard let next = sansSpacing.firstIndex(where: { $0.size >= size }) else { return at(sansSpacing[sansSpacing.count - 1]) / 1000 }
    guard next > 0 else { return at(sansSpacing[0]) / 1000 }
    let a = sansSpacing[next - 1], b = sansSpacing[next]
    return (at(a) + (at(b) - at(a)) * (size - a.size) / (b.size - a.size)) / 1000
}

/// A szöveg szélessége képpontban a rendszerbetűvel.
package func sansWidth(_ text: String, size: Double, weight: Int = 400) -> Double {
    let spacing = sansTracking(size: size, weight: weight)
    return text.reduce(0) { $0 + sansLetter($1, weight: weight) + spacing } * size
}
