import Foundation
import ThinkHighlight
import ThinkTable
import cmark_gfm
import cmark_gfm_extensions

package func escaped(_ value: String) -> String {
    value.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
        .replacingOccurrences(of: "'", with: "&#39;")
}

/// GitHub-nézet (.md fájldoboz): a GitHub saját motorja (cmark-gfm) a GFM-kiterjesztésekkel
/// (táblázat, áthúzás, automatikus link, feladatlista, lábjegyzet, veszélyes HTML-címkék szűrése), a GitHub fájlnézetének
/// szabályaival (a sima sortörés szóköz). Nyers HTML nem kerül át. Az ismert nyelvű kódblokk (json, css, js, swift, html,
/// md) a saját színezőnkkel (ThinkHighlight) színeződik; a stílus: app.css `.md-github`.
/// `hardBreaks`: a sima sortörés új sor (a GitHub hozzászólásainak szabálya; a Log bejegyzései és hozzászólásai).
package func githubMarkdownHTML(_ text: String, hardBreaks: Bool = false) -> String {
    // A jelölő két magánhasználatú karaktere a forrásban nem maradhat meg nyersen.
    let source = text.replacingOccurrences(of: "\u{E000}", with: "\u{FFFD}").replacingOccurrences(of: "\u{E001}", with: "\u{FFFD}")
    // A kódblokkok jelölője hívásonként véletlen: a forrás (karakterhivatkozással, `&#xE000;` sem) nem állíthat elő ilyet,
    // így a szövegbe írt jelölő nem sokszorozhatja meg a kódot, és attribútumba sem kerülhet (SECURITY.md H2, A1).
    let marker = "\u{E000}" + String(UInt64.random(in: 0...UInt64.max), radix: 36) + String(UInt64.random(in: 0...UInt64.max), radix: 36) + ":"
    // A színezés kerete az egész dokumentumra: az újraolvasott lépések és a színezett bájtok száma (a többi blokk színtelen).
    var steps = CodeHighlight.stepLimit(source.utf8.count), coloured = 10 * CodeHighlight.colouredLimit
    return gitHubDocument(source) { document, parser, options in
    // Kódblokkok: a tartalom helyére egyedi jelölő kerül (a HTML-kimenet nem változtatja meg), a kész HTML-ben a jelölő
    // helyére a színezett kód.
    var highlighted: [String] = []
    if let iterator = cmark_iter_new(document) {
        defer { cmark_iter_free(iterator) }
        while true {
            let event = cmark_iter_next(iterator)
            if event == CMARK_EVENT_DONE { break }
            guard event == CMARK_EVENT_ENTER, let node = cmark_iter_get_node(iterator), cmark_node_get_type(node) == CMARK_NODE_CODE_BLOCK,
                  let info = cmark_node_get_fence_info(node), let literal = cmark_node_get_literal(node) else { continue }
            let word = String(cString: info).split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "{" }).first.map { $0.lowercased() } ?? ""
            let ext = ["javascript": "js", "markdown": "md"][word] ?? word
            guard !ext.isEmpty, CodeHighlight.supports(ext) else { continue }
            let code = String(cString: literal)
            coloured -= code.utf8.count
            guard coloured >= 0, let html = CodeHighlight.html(code, ext: ext, steps: &steps) else { continue }
            cmark_node_set_literal(node, marker + "\(highlighted.count)\u{E001}")
            highlighted.append(html)
        }
    }
    guard let rendered = cmark_render_html(document, options | (hardBreaks ? CMARK_OPT_HARDBREAKS : 0),
                                           cmark_parser_get_syntax_extensions(parser)) else { return "" }
    defer { free(rendered) }
    var html = String(cString: rendered)
    if !highlighted.isEmpty {
        // Egy menetben: a jelölők mentén darabolva, minden darab elején a blokk sorszáma áll.
        let pieces = html.components(separatedBy: marker)
        html = pieces[0]
        for piece in pieces.dropFirst() {
            guard let end = piece.firstIndex(of: "\u{E001}"), let index = Int(piece[..<end]), highlighted.indices.contains(index) else { continue }
            html += highlighted[index]
            html += piece[piece.index(after: end)...]
        }
    }
    // A csak képekből álló bekezdés (`md-images`): a képek a teljes szélességben, 16:9-es, legfeljebb 400 px magas
    // helyen (app.css), mint a letöltött SVG-ben (StaticBoxes.swift githubMarkdownSVG) – a kép saját mérete egyikben sem számít.
    let range = NSRange(html.startIndex..., in: html)
    return imageParagraph.stringByReplacingMatches(in: html, range: range, withTemplate: "<p class=\"md-images\">$1</p>")
    } ?? escaped(source)
}

/// A .md külön ablakának (`?md=`) egy címsora a tartalomjegyzékben: szint (1–6), a címsor azonosítója (`md-1` …) és a
/// szövege HTML-ként (a címkék nélkül, a karakterhivatkozások megmaradnak, így beilleszthető).
package struct MarkdownHeading: Codable, Sendable, Equatable {
    package let level: Int
    package let id: String
    package let title: String
}

/// A .md fájl külön ablakban (docs/md-kulso-szerkeszto-plan.md): a GitHub-nézet (githubMarkdownHTML) a címsorokon
/// sorszámos azonosítóval, és a tartalomjegyzék a címsorokból (a forrás sorrendjében).
package func markdownDocument(_ text: String) -> (html: String, toc: [MarkdownHeading]) {
    let html = githubMarkdownHTML(text)
    var toc: [MarkdownHeading] = [], result = "", last = html.startIndex
    for match in headingTag.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
        guard let whole = Range(match.range, in: html), let level = Range(match.range(at: 1), in: html),
              let inner = Range(match.range(at: 2), in: html) else { continue }
        let id = "md-\(toc.count + 1)"
        let title = html[inner].replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        toc.append(MarkdownHeading(level: Int(html[level]) ?? 1, id: id, title: title))
        result += html[last..<whole.lowerBound] + "<h\(html[level]) id=\"\(id)\">\(html[inner])</h\(html[level])>"
        last = whole.upperBound
    }
    return (result + html[last...], toc)
}
private let headingTag = try! NSRegularExpression(pattern: #"<h([1-6])>(.*?)</h\1>"#)

/// Csak képeket (esetleg linkbe téve) és közöket / sortöréseket tartalmazó bekezdés a cmark HTML-kimenetében.
/// Minden ismétlés birtokló (`*+`, `++`), és egy szöveg csak egyféleképpen osztható fel: nincs visszalépés, az idő a
/// szöveg hosszával arányos (SECURITY.md H1).
private let imageParagraph = try! NSRegularExpression(
    pattern: #"<p>(\s*+(?:(?:<a [^>]*+>)?+<img [^>]*+>(?:</a>)?+\s*+(?:<br />\s*+)?+)++)</p>"#)

/// A GitHub-nézet elemzése (githubMarkdownHTML és a letöltött SVG githubMarkdownSVG-je közös): cmark-gfm a GFM-kiterjesztésekkel
/// és lábjegyzettel; a `body` a dokumentum gyökerét, az elemzőt és a beállításokat kapja (a hívás után felszabadulnak).
package func gitHubDocument<T>(_ source: String, _ body: (UnsafeMutablePointer<cmark_node>, UnsafeMutablePointer<cmark_parser>, Int32) -> T) -> T? {
    cmark_gfm_core_extensions_ensure_registered()
    let options = CMARK_OPT_DEFAULT | CMARK_OPT_FOOTNOTES
    guard let parser = cmark_parser_new(options) else { return nil }
    defer { cmark_parser_free(parser) }
    for name in ["table", "strikethrough", "autolink", "tagfilter", "tasklist"] {
        if let syntax = cmark_find_syntax_extension(name) { cmark_parser_attach_syntax_extension(parser, syntax) }
    }
    source.withCString { cmark_parser_feed(parser, $0, source.utf8.count) }
    guard let document = cmark_parser_finish(parser) else { return nil }
    defer { cmark_node_free(document) }
    return body(document, parser, options)
}


package func uiIcon(_ symbol: String) -> String {
    "<svg class=\"ui-icon\" aria-hidden=\"true\" viewBox=\"0 0 24 24\"><use href=\"/icons.svg#\(symbol)\"/></svg>"
}

/// Avatar a megadott színnel: a fekete alakzat (`/icons/avatar-N.svg#a`) a `fill` örökléssel színeződik (stílus-attribútum
/// nélkül, az oldal tartalombiztonsági szabálya miatt).
package func avatarSymbol(_ number: Int, color: String, classes: String = "avatar-symbol") -> String {
    "<svg class=\"\(classes)\" viewBox=\"0 0 24 24\" fill=\"\(color)\" aria-hidden=\"true\"><use href=\"/icons/avatar-\(number).svg#a\"/></svg>"
}

/// Avatar a Google-profilképpel, ha van (`photo`: a szerver saját címe, UserPhotos.address), különben az ikon. A kép SVG-ben
/// van (kör alakú vágás, a felhasználó színével keretezve): így a szín attribútum, nem stílus (az oldal CSP-je miatt).
/// `framed: false`: a fotó a teljes kört kitölti, színes keret nélkül (az ikonokkal azonos méretben; Admin Felhasználók).
package func avatarMarkup(_ number: Int, color: String, photo: String?, classes: String = "avatar-symbol", framed: Bool = true) -> String {
    guard let photo else { return avatarSymbol(number, color: color, classes: classes) }
    let clip = "ph" + String(UInt64.random(in: 0...UInt64.max), radix: 36)
    if !framed {
        return "<svg class=\"\(classes) avatar-photo-svg\" viewBox=\"0 0 24 24\" aria-hidden=\"true\"><clipPath id=\"\(clip)\"><circle cx=\"12\" cy=\"12\" r=\"12\"/></clipPath>"
            + "<image href=\"\(escaped(photo))\" x=\"0\" y=\"0\" width=\"24\" height=\"24\" preserveAspectRatio=\"xMidYMid slice\" clip-path=\"url(#\(clip))\"/></svg>"
    }
    return "<svg class=\"\(classes) avatar-photo-svg\" viewBox=\"0 0 24 24\" aria-hidden=\"true\"><clipPath id=\"\(clip)\"><circle cx=\"12\" cy=\"12\" r=\"10.5\"/></clipPath>"
        + "<circle cx=\"12\" cy=\"12\" r=\"12\" fill=\"\(escaped(color))\"/><image href=\"\(escaped(photo))\" x=\"1.5\" y=\"1.5\" width=\"21\" height=\"21\" "
        + "preserveAspectRatio=\"xMidYMid slice\" clip-path=\"url(#\(clip))\"/></svg>"
}

/// URL-lekérdezés értéke: minden nem alfanumerikus karakter százalékkódolva.
package func encodeQuery(_ value: String) -> String {
    value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
}

/// SVG-szám három tizedesjeggyel. A `String(format:locale:)` minden hívásnál ICU-számformázót hozott létre
/// (a megtekintő oldal renderelési idejének jelentős része); a C `vsnprintf` ugyanazt a `%.3f` kimenetet adja.
package func number(_ value: Double) -> String {
    var buffer = [CChar](repeating: 0, count: 48)
    let length = withVaList([value]) { vsnprintf(&buffer, buffer.count, "%.3f", $0) }
    guard length > 0, length < buffer.count else { return String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value) }
    // A kiírt hossz ismert, így a lezáró nulla nélkül dekódolható (a `String(cString:)` Swift 6.3-tól elavult).
    let text = String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    // Ha a folyamat C-locale-ja tizedesvesszőt használna, akkor is ponttal írjuk.
    let comma: Character = ","
    guard text.contains(comma) else { return text }
    return text.replacingOccurrences(of: ",", with: ".")
}

/// A paralelogramma bal felső és jobb alsó sarkának helye a fél szélesség arányában (geometry.js parallelogramCorner).
private let parallelogramCorner = 0.775

private extension Shape {
    // Clockwise vertices relative to the center, in units of half-width and half-height.
    var vertices: [(x: Double, y: Double)] {
        switch self {
        case .diamond: [(0, -1), (1, 0), (0, 1), (-1, 0)]
        case .triangle: [(0, -1), (1, 1), (-1, 1)]
        case .pentagon: [(0, -1), (1, -0.24), (0.62, 1), (-0.62, 1), (-1, -0.24)]
        case .hexagon: [(-0.5, -1), (0.5, -1), (1, 0), (0.5, 1), (-0.5, 1), (-1, 0)]
        case .parallelogram: [(-parallelogramCorner, -1), (1, -1), (parallelogramCorner, 1), (-1, 1)]
        case .trapezoid: [(-0.62, -1), (0.62, -1), (1, 1), (-1, 1)]
        case .invertedTrapezoid: [(-1, -1), (1, -1), (0.62, 1), (-0.62, 1)]
        case .invertedTriangle: [(-1, -1), (1, -1), (0, 1)]
        // A letört sarkú formák és a félkapszulák csúcsai a doboz méretétől függenek (`chamferedBox`), a kapszula nem sokszög.
        case .rounded, .rectangle, .ellipse, .chamfered, .cutCorner, .capsule, .capsuleLeft, .capsuleRight: []
        }
    }

    var labelRatios: (width: Double, height: Double, link: Double) {
        switch self {
        case .diamond: (0.50, 0.47, 0.45)
        case .ellipse: (0.72, 0.72, 0.70)
        case .triangle: (0.42, 0.42, 0.38)
        case .pentagon: (0.58, 0.58, 0.60)
        case .hexagon: (0.68, 0.76, 0.65)
        case .parallelogram: (0.80, 0.75, 0.78)
        case .chamfered: (0.90, 0.90, 0.90)
        case .cutCorner: (0.80, 0.86, 0.80)
        case .trapezoid, .invertedTrapezoid: (0.62, 0.80, 0.60)
        case .invertedTriangle: (0.42, 0.42, 0.38)
        case .capsule: (0.80, 0.88, 0.80)
        case .capsuleLeft, .capsuleRight: (0.86, 0.90, 0.86)
        case .rounded, .rectangle: (0.94, 0.94, 0.94)
        }
    }
}

/// A doboz szövegének területe (címketerület): téglalapon (lekerekített, téglalap) oldalanként `boxLabelMargin` (két oldalt
/// a szélesség, fent és lent a magasság 8%-a; struktúra-konténeren fix 10 / 12), más formán a forma aránya, oldalanként 8 / 6 egység
/// margóval. Keret nélküli dobozon (se keret, se háttér) a forma nem számít, a szöveg a dobozt oldalanként 12 egységnyi
/// margóval tölti ki; túl alacsony dobozon fent és lent annyival kevesebbel, hogy egy sor kiférjen (geometry.js labelArea).
/// `x`: a terület közepének eltolása a doboz közepétől (félkapszula: az egyenes oldalon a margó a fenti és lenti margóval egyezik).
package let freeLabelPadding = 12.0
package let labelMarginRatio = 0.08
package func boxLabelMargin(_ node: Idea) -> (x: Double, y: Double) {
    if node.list == nil && node.structure == nil { return (node.width * labelMarginRatio, node.height * labelMarginRatio) }
    let margin = node.alignment == .center ? 12.0 : 10.0
    return (margin, margin)
}
package func labelArea(_ node: Idea) -> (width: Double, height: Double, x: Double) {
    if node.backgroundMode == .free {
        let row = node.fitText == true ? 12 : node.fontSize.rounded() * 1.25
        let paddingY = min(freeLabelPadding, max(1, (node.height - row) / 2))
        return (max(12, node.width - 2 * freeLabelPadding), node.height - 2 * paddingY, 0)
    }
    if node.shape == .rounded || node.shape == .rectangle {
        let margin = boxLabelMargin(node)
        return (max(12, node.width - 2 * margin.x), node.height - 2 * margin.y, 0)
    }
    let (widthRatio, heightRatio, _) = node.shape.labelRatios
    let height = node.height * heightRatio - 12
    if node.shape == .capsuleLeft || node.shape == .capsuleRight {
        let round = node.width * 0.07 + 8, straight = node.height * 0.05 + 6, shift = (round - straight) / 2
        return (max(12, node.width - round - straight), height, node.shape == .capsuleLeft ? shift : -shift)
    }
    return (max(12, node.width * widthRatio - 16), height, 0)
}

/// Keret nélküli, a dobozhoz illesztett szöveg: a méretet és a helyet a betűk látható része adja (geometry.js inkFitted).
package func inkFitted(_ node: Idea) -> Bool { node.fitText == true && node.backgroundMode == .free }

/// A sor betűinek becsült látható kiterjedése em-ben az alapvonaltól (geometry.js inkExtent párja; pontosan egyezniük kell).
/// A kerek betű a nagybetű-, illetve x-magasság fölé és az alapvonal alá 0,02 em-mel túlnyúlik.
private func inkExtent(_ text: String) -> (top: Double, bottom: Double) {
    let roundOver = 0.02, roundTop = "OQCGS0368acegos", roundBottom = "OÓÖŐQCGSUÚÜŰJ035689abcdeoóöősuúüű"
    var top = 0.0, bottom = 0.0
    for letter in text where !letter.isWhitespace {
        let high = ("ÁÉÍÓÖŐÚÜŰ".contains(letter) ? 0.95 : "acemnorsuvwxz".contains(letter) ? 0.53 : ".,_".contains(letter) ? 0.15
            : "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".contains(letter) ? 0.71 : 0.76) + (roundTop.contains(letter) ? roundOver : 0)
        if high > top { top = high }
        let low = "gjpqyQ,;".contains(letter) ? 0.22 : roundBottom.contains(letter) ? roundOver : 0
        if low > bottom { bottom = low }
    }
    return (top, bottom)
}

/// A sorok látható részének kezdete és vége az első sor tetejétől (geometry.js inkSpan párja); `advance`: a sor teljes
/// magassága a következő sorig. Csak a nem üres sorok számítanak.
private func inkSpan(_ items: [(text: String, size: Double, gap: Double)], advance: (Int) -> Double) -> (from: Double, to: Double, height: Double)? {
    guard let first = items.firstIndex(where: { $0.text.contains { !$0.isWhitespace } }),
          let last = items.lastIndex(where: { $0.text.contains { !$0.isWhitespace } }) else { return nil }
    var before = 0.0, from = 0.0
    for index in 0..<last {
        if index == first { from = before }
        before += advance(index)
    }
    if first == last { from = before }
    let head = inkExtent(items[first].text), tail = inkExtent(items[last].text)
    let start = from + items[first].gap + items[first].size * (0.955 - head.top)
    let end = before + items[last].gap + items[last].size * (0.955 + tail.bottom)
    return (start, end, end - start)
}

private func vertices(_ shape: Shape, _ graphics: VisualTheme.Graphics?) -> [(x: Double, y: Double)] {
    if graphics?.box == shape, let contour = graphics?.contour { return contour.map { ($0.x, $0.y) } }
    return shape.vertices
}

/// A 45°-os letörés mérete (geometry.js cornerCut): `chamfered`: mind a négy sarok, kicsit; `cutCorner`: csak a jobb
/// alsó, a szélességből (a magasság csak felső korlát: függőleges nyújtáskor nem nő).
package func cornerCut(_ shape: Shape, _ x: Double, _ y: Double) -> Double {
    shape == .chamfered ? min(20, 0.35 * min(x, y)) : min(y, 0.15 * x)
}

/// A csomóponthoz kötött vonalvég (geometry.js junctionEnd): nyíl nélkül a középpont, nyíllal a kör szélén túl 2 egységgel,
/// a `border` (a kör szélének pontja a vonal felől) irányában.
package func junctionEnd(_ node: Idea, _ border: Point, arrow: Bool) -> Point {
    guard arrow else { return node.position }
    let dx = border.x - node.position.x, dy = border.y - node.position.y, length = hypot(dx, dy)
    guard length > 0 else { return node.position }
    let reach = node.width / 2 + 2
    return Point(x: node.position.x + dx / length * reach, y: node.position.y + dy / length * reach)
}

/// A csomópont címkéjének helye a középponthoz mérve (geometry.js junctionLabelPlacement): kézi szögnél ±90°-on túl a
/// szöveg megfordul (a túloldalon, jobbra zárva olvasható); automatikus módban (`labelAuto`) vízszintes, azon az oldalon
/// (jobb, bal, fent, lent), amerre a legkevesebb vonal indul (`directions`: a vonalak iránya a középpontból).
package func junctionLabelPlacement(_ node: Idea, directions: [Point]) -> (angle: Double, x: Double, y: Double, anchor: String) {
    let r = node.width / 2 + 4
    if node.labelAuto == true {
        var count = [0, 0, 0, 0] // jobb, lent, bal, fent
        for direction in directions where direction.x != 0 || direction.y != 0 {
            let quarter = Int((atan2(direction.y, direction.x) / (Double.pi / 2)).rounded())
            count[((quarter % 4) + 4) % 4] += 1
        }
        let side = [0, 2, 3, 1].reduce(0) { count[$1] < count[$0] ? $1 : $0 }
        switch side {
        case 1: return (0, 0, r + 11, "middle")
        case 2: return (0, -r, 4, "end")
        case 3: return (0, 0, -r, "middle")
        default: return (0, r, 4, "start")
        }
    }
    var angle = (node.angle ?? 0).truncatingRemainder(dividingBy: 360)
    if angle > 180 { angle -= 360 } else if angle <= -180 { angle += 360 }
    if angle > 90 || angle < -90 { return (angle > 0 ? angle - 180 : angle + 180, -r, 4, "end") }
    return (angle, r, 4, "start")
}

/// A rajz mértani adatai az ellenőrzéshez (MCP check_sheet): a vonalak rajzolt útja (a csúcstól csúcsig, a görbéken
/// mintavételezve) és a vonalfeliratok befoglaló négyszöge (a forgatott felirat négy sarka), a munkalap koordinátáiban.
/// A `renderWorksheetCanvas` tölti ki, ha megkapja; így az ellenőrzés pontosan azt látja, amit a rajz.
package final class DrawnGeometry {
    package var wires: [String: [Point]] = [:]
    package var wireLabels: [String: [Point]] = [:]
    package init() {}
}

/// Az automatikus címkéjű csomópont vonalainak iránya a középpontjából (a másik vég doboza vagy szabad pontja felé).
package func junctionDirections(_ node: Idea, in board: Worksheet) -> [Point] {
    board.edges.compactMap { edge -> Point? in
        let other: Point?
        if edge.source == node.id { other = edge.target.node.flatMap { id in board.nodes.first { $0.id == id }?.position } ?? edge.target.point }
        else if edge.target.node == node.id { other = edge.source.flatMap { id in board.nodes.first { $0.id == id }?.position } ?? edge.sourcePoint }
        else { return nil }
        return other.map { Point(x: $0.x - node.position.x, y: $0.y - node.position.y) }
    }
}

/// A csomópont címkéjének befoglaló négyszöge (négy sarok, a munkalap koordinátáiban; nodeSVG címkéjének párja: 14-es
/// betű, alapvonal a `junctionLabelPlacement` szerint, a pont körül elforgatva). Címke nélkül nil.
package func junctionLabelCorners(_ node: Idea, in board: Worksheet) -> [Point]? {
    guard node.isJunction, !node.text.isEmpty else { return nil }
    let place = junctionLabelPlacement(node, directions: node.labelAuto == true ? junctionDirections(node, in: board) : [])
    let width = textWidth(node.text, size: 14)
    let left = place.anchor == "end" ? place.x - width : place.anchor == "middle" ? place.x - width / 2 : place.x
    let top = place.y - 14 * 0.8, bottom = place.y + 14 * 0.25
    let radians = place.angle * Double.pi / 180, c = cos(radians), s = sin(radians)
    return [(left, top), (left + width, top), (left + width, bottom), (left, bottom)].map { x, y in
        Point(x: node.position.x + x * c - y * s, y: node.position.y + x * s + y * c)
    }
}

/// A vonal feliratának sortávolsága és tördelése (geometry.js wrapWireLabel párja; egyezniük kell): a `\n` mindig sortörés,
/// `maxWidth > 0` mellett a szavak a sor szélességéig férnek (egy túl hosszú szó a saját sorában marad).
package let wireLabelLineHeight = 1.25
package func wrapWireLabel(_ text: String, fontSize: Double, maxWidth: Double) -> [String] {
    var rows: [String] = []
    for paragraph in text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
        let words = paragraph.split(separator: " ").map(String.init)
        if maxWidth <= 0 || words.count < 2 { rows.append(words.joined(separator: " ")); continue }
        var row = ""
        for word in words {
            let next = row.isEmpty ? word : row + " " + word
            if !row.isEmpty && textWidth(next, size: fontSize) > maxWidth { rows.append(row); row = word } else { row = next }
        }
        rows.append(row)
    }
    while rows.count > 1, rows.last?.isEmpty == true { rows.removeLast() }
    return rows
}

/// Félkapszula körvonala (geometry.js halfCapsuleVertices): az egyik oldal félkör (sugara a magasság fele, keskeny dobozon
/// fél ellipszis), a másik egyenes; a lépésszám a görbület méretéhez igazodik.
package func halfCapsuleVertices(_ x: Double, _ y: Double, left: Bool) -> [(x: Double, y: Double)] {
    let rx = min(y, 2 * x), steps = max(12, min(48, Int((rx / 3).rounded(.up)))), cx = left ? -x + rx : x - rx
    var points: [(x: Double, y: Double)] = left ? [(x, -y), (x, y)] : [(-x, -y)]
    for i in 0...steps {
        let angle = (left ? Double.pi / 2 : -Double.pi / 2) + Double(i) * Double.pi / Double(steps)
        points.append((cx + rx * cos(angle), y * sin(angle)))
    }
    if !left { points.append((-x, y)) }
    return points.indices.filter { i in
        let next = points[(i + 1) % points.count]
        return hypot(points[i].x - next.x, points[i].y - next.y) > 1e-6
    }.map { points[$0] }
}

/// A kapszula körvonala sokszögként, `steps` szakasz félkörönként (geometry.js capsuleVertices).
package func capsuleVertices(_ x: Double, _ y: Double, steps: Int = 12) -> [(x: Double, y: Double)] {
    let r = min(x, y), a = x - r, b = y - r
    var points: [(x: Double, y: Double)] = []
    for i in 0...(2 * steps) {
        let angle = -Double.pi / 2 + Double(i) * Double.pi / Double(steps), side: Double = i <= steps ? 1 : -1
        if a >= b {
            if i == steps { points.append((a + r * cos(angle), r * sin(angle))); points.append((-a + r * cos(angle), r * sin(angle))); continue }
            points.append((side * a + r * cos(angle), r * sin(angle)))
        } else {
            let turned = angle + Double.pi / 2
            if i == steps { points.append((r * cos(turned), b + r * sin(turned))); points.append((r * cos(turned), -b + r * sin(turned))); continue }
            points.append((r * cos(turned), side * b + r * sin(turned)))
        }
    }
    // Kör (a = b = 0) esetén a félkörök végpontjai egybeesnek: az ismétlődő csúcs kimarad.
    return points.indices.filter { i in
        let next = points[(i + 1) % points.count]
        return hypot(points[i].x - next.x, points[i].y - next.y) > 1e-9
    }.map { points[$0] }
}

/// A doboz méretétől függő (nem arányos) sokszög: a téma letört sarkú doboza, a `chamfered` és a `cutCorner` forma.
private func chamferedBox(_ node: Idea, _ graphics: VisualTheme.Graphics?) -> [(x: Double, y: Double)]? {
    if node.shape == .capsuleLeft || node.shape == .capsuleRight {
        return halfCapsuleVertices(node.width / 2, node.height / 2, left: node.shape == .capsuleLeft)
    }
    if node.shape == .chamfered || node.shape == .cutCorner {
        let x = node.width / 2, y = node.height / 2, c = cornerCut(node.shape, x, y)
        return node.shape == .chamfered ? [(-x+c,-y), (x-c,-y), (x,-y+c), (x,y-c), (x-c,y), (-x+c,y), (-x,y-c), (-x,-y+c)]
            : [(-x,-y), (x,-y), (x,y-c), (x-c,y), (-x,y)]
    }
    guard node.shape == .rounded, let cut = graphics?.boxChamfer, cut > 0 else { return nil }
    let x = node.width / 2, y = node.height / 2, c = min(x, y, cut)
    return [(-x+c,-y), (x-c,-y), (x,-y+c), (x,y-c), (x-c,y), (-x+c,y), (-x,y-c), (-x,-y+c)]
}

/// A dobozon kívüli szöveg helye a doboz közepéhez mérve: a név (és a példány sorszáma) a doboz fölött, a sima doboz
/// megjegyzése alatta. A bekötött vonal vége ezek külső szélénél áll meg (geometry.js outsideTextBoxes párja).
package func outsideTextBoxes(_ node: Idea) -> [(x0: Double, x1: Double, y0: Double, y1: Double)] {
    var boxes: [(x0: Double, x1: Double, y0: Double, y1: Double)] = []
    if let name = nameLayout(node) {
        let measure = letterMeasure(size: nameFontSize, bold: true, monospace: false)
        let widest: Double = name.lines.map { line in line.reduce(0.0) { $0 + measure($1, nil) } }.max() ?? 0
        let half = widest / 2 + 3
        boxes.append((-half, half, -node.height / 2 - name.height, -node.height / 2))
    }
    if node.type == "box", !node.commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let rows = commentRows(node)
        let widest: Double = rows.map { textWidth($0, size: 13) }.max() ?? 0
        let half = widest / 2 + 3
        boxes.append((-half, half, node.height / 2, node.height / 2 + 6 + Double(rows.count) * 13 * 1.35))
    }
    return boxes
}

/// A vonalban és vízszintesen álló felirat: a nagybetű magasságának közepe ennyi betűméretnyire van az alapvonal fölött,
/// ez esik a vonal síkjába (geometry.js labelMiddle).
package let wireLabelMiddle = 0.35

/// A dobozon kívüli szöveg helye az ellenőrzésnek és a rendezésnek (McpCheck, McpOutline): `outsideTextBoxes`, és a fájl-,
/// előnézetes és grafikondoboz alatti megjegyzés (fájlnál a link sorával) – ez utóbbi a vonalvégnek nem akadály, de a
/// rajzon helyet foglal (staticBelowHeight; a megjegyzés a doboz szélességére tördelődik).
package func occupiedTextBoxes(_ node: Idea) -> [(x0: Double, x1: Double, y0: Double, y1: Double)] {
    var boxes = outsideTextBoxes(node)
    let comment = node.hasComment && !node.commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    if comment || (node.file != nil && node.link != nil) {
        boxes.append((-node.width / 2, node.width / 2, node.height / 2, node.height / 2 + staticBelowHeight(node, includeLink: node.file != nil)))
    }
    return boxes
}

/// A `point` → `toward` szakasz kezdőpontja a `node` dobozon kívüli szövegén túlra tolva (geometry.js clearOfText).
package func clearOfText(_ point: Point, toward: Point, node: Idea) -> Point {
    var start = point
    for box in outsideTextBoxes(node) {
        let dx = toward.x - start.x, dy = toward.y - start.y
        let px = start.x - node.position.x, py = start.y - node.position.y
        var enter = 0.0, exit = 1.0, hit = true
        let sides: [(p: Double, q: Double)] = [(-dx, px - box.x0), (dx, box.x1 - px), (-dy, py - box.y0), (dy, box.y1 - py)]
        for side in sides {
            if side.p == 0 { if side.q < 0 { hit = false; break }; continue }
            let r = side.q / side.p
            if side.p < 0 { if r > exit { hit = false; break }; if r > enter { enter = r } }
            else { if r < enter { hit = false; break }; if r < exit { exit = r } }
        }
        if hit, exit < 1, exit > 0 { start = Point(x: start.x + dx * exit, y: start.y + dy * exit) }
    }
    return start
}

private func borderPoint(_ idea: Idea, toward point: Point, graphics: VisualTheme.Graphics?) -> Point {
    let dx = point.x - idea.position.x
    let dy = point.y - idea.position.y
    guard dx != 0 || dy != 0 else { return idea.position }
    let scale = borderScale(idea, toward: point, graphics: graphics)
    return Point(x: idea.position.x + dx * scale, y: idea.position.y + dy * scale)
}

/// A Circuit vonal téglalapon álló vége a doboz tényleges alakjának szélére húzva (geometry.js orthoShapeEdge):
/// a vonal irányában (`toward` felé, tengelyirányban) befelé keresve. Téglalapnál a pont marad.
private func orthoShapeEdge(_ node: Idea?, _ point: Point, toward: Point, graphics: VisualTheme.Graphics?) -> Point {
    guard let node, !node.isJunction else { return point }
    func distance(_ p: Point) -> Double {
        p == node.position ? 0 : 1 / borderScale(node, toward: p, graphics: graphics)
    }
    guard distance(point) > 1.0005 else { return point }
    let level = abs(toward.y - point.y) < abs(toward.x - point.x)
    var inner = level ? Point(x: node.position.x, y: point.y) : Point(x: point.x, y: node.position.y), outer = point
    for _ in 0..<16 {
        let middle = Point(x: (inner.x + outer.x) / 2, y: (inner.y + outer.y) / 2)
        if distance(middle) <= 1 { inner = middle } else { outer = middle }
    }
    return inner
}

/// A középpontból a pont felé húzott sugár szorzója, amellyel a doboz szélét éri el (1 / a geometry.js shapeDistance).
private func borderScale(_ idea: Idea, toward point: Point, graphics: VisualTheme.Graphics?) -> Double {
    let dx = point.x - idea.position.x
    let dy = point.y - idea.position.y
    let x = dx / (idea.width / 2)
    let y = dy / (idea.height / 2)
    let chamfer = chamferedBox(idea, graphics)
    // Kiírt típusok, külön lépésekben: az egy kifejezésben álló `map … ?? …` típusellenőrzése lassú volt.
    let halfWidth: Double = idea.width / 2, halfHeight: Double = idea.height / 2
    let outline: [(x: Double, y: Double)]
    if let chamfer {
        outline = chamfer.map { (corner: (x: Double, y: Double)) -> (x: Double, y: Double) in (x: corner.x / halfWidth, y: corner.y / halfHeight) }
    } else {
        outline = vertices(idea.shape, graphics)
    }
    let scale: Double
    if outline.isEmpty, idea.shape == .capsule {
        // A középpontból induló sugár és a körvonal metszése: az egyenes szakaszon a téglalapé, a végeken a félköré.
        let w = idea.width / 2, h = idea.height / 2, wide = w >= h
        let along = wide ? abs(dx) : abs(dy), across = wide ? abs(dy) : abs(dx)
        let r = min(w, h), a = max(w, h) - r, d2 = along * along + across * across
        let inner: Double = along * along * a * a - d2 * (a * a - r * r)
        let onCap: Double = (along * a + max(0, inner).squareRoot()) / d2
        scale = across * a >= along * r ? r / across : onCap
    } else if outline.isEmpty {
        scale = 1 / (idea.shape == .ellipse ? hypot(x, y) : max(abs(x), abs(y)))
    } else {
        // Normalize each edge's linear distance to one at its boundary.
        var distance = 0.0
        for (i, a) in outline.enumerated() {
            let b = outline[(i + 1) % outline.count]
            let cross = x * (b.y - a.y) - y * (b.x - a.x)
            let boundary = a.x * b.y - a.y * b.x
            distance = max(distance, cross / boundary)
        }
        scale = 1 / distance
    }
    return scale
}

private func edgeRoute(_ type: ConnectionType, from source: Point, to target: Point) -> (command: String, points: [Point]) {
    let dx = target.x - source.x, dy = target.y - source.y
    let length = hypot(dx, dy)
    let x = (source.x + target.x) / 2, y = (source.y + target.y) / 2
    switch type {
    case .sCurve where dx != 0 && dy != 0:
        return ("C", abs(dx) >= abs(dy)
            ? [Point(x: x, y: source.y), Point(x: x, y: target.y)]
            : [Point(x: source.x, y: y), Point(x: target.x, y: y)])
    // A zigzag és a hullámvonal mindkét végén 50 egységnyi egyenes, rövid vonalon legfeljebb a hossz negyede
    // (geometry.js route): a nyílhegy a vonal irányába mutat.
    case .lightning where length > 0:
        // Zigzag (geometry.js route): a törések száma a távolsággal arányos, minden törés 108°-os, a kitérés kb. 14.
        let lead = min(50, length / 4) / length, inner = length * (1 - 2 * lead)
        let half = tan(54 * Double.pi / 180), nominal = 2 * 14 * half
        let count = max(2, min(300, Int((inner / nominal).rounded()))), step = inner / Double(count)
        let offset = step / (2 * half) / length
        func on(_ along: Double) -> Point { Point(x: source.x + dx * along, y: source.y + dy * along) }
        return ("L", [on(lead)] + (1...count).map { index in
            let along = lead + (1 - 2 * lead) * (Double(index) - 0.5) / Double(count), across = index.isMultiple(of: 2) ? -offset : offset
            return Point(x: source.x + dx * along + dy * across, y: source.y + dy * along - dx * across)
        } + [on(1 - lead)])
    case .wavy where length > 0:
        // Hullámvonal (geometry.js route): a hullámok száma a távolságtól függ; a pontok a hullámhegyek és -völgyek, a
        // rajz a sarkokat mindig lekerekíti.
        let lead = min(50, length / 4) / length, inner = length * (1 - 2 * lead)
        let count = max(2, min(80, Int((inner / 22).rounded()))), step = inner / Double(count + 1)
        let offset = min(14, step * 0.68) / length
        func on(_ along: Double) -> Point { Point(x: source.x + dx * along, y: source.y + dy * along) }
        return ("L", [on(lead)] + (1...count).map { index in
            let along = lead + (1 - 2 * lead) * Double(index) / Double(count + 1), across = index.isMultiple(of: 2) ? -offset : offset
            return Point(x: source.x + dx * along + dy * across, y: source.y + dy * along - dx * across)
        } + [on(1 - lead)])
    case .zigzag where length > 0:
        let offset = 0.028
        return ("L", [
            Point(x: source.x + dx * 0.515 - dy * offset, y: source.y + dy * 0.515 + dx * offset),
            Point(x: source.x + dx * 0.485 + dy * offset, y: source.y + dy * 0.485 - dx * offset),
        ])
    case .arc where length > 0:
        let rise = min(110, length * 0.28)
        return ("Q", [Point(x: dx == 0 ? x + rise : x, y: y - rise)])
    case .rope where dx != 0:
        return ("Q", [Point(x: x, y: y + min(330, length * 0.85))])
    default:
        return ("L", [])
    }
}

private func roundedWireCorners(_ vertices: [Point], wide: Bool, cap: Double? = nil) -> [(entry: Point, corner: Point, exit: Point)] {
    vertices.indices.dropFirst().dropLast().map { i in
        let previous = vertices[i - 1], corner = vertices[i], next = vertices[i + 1]
        let before = hypot(previous.x - corner.x, previous.y - corner.y)
        let after = hypot(next.x - corner.x, next.y - corner.y)
        let trim = min(cap ?? (wide ? 24 : 5), min(before, after) * (wide ? 0.45 : 0.22))
        func toward(_ point: Point, distance: Double) -> Point {
            let fraction = distance > 0 ? trim / distance : 0
            return Point(x: corner.x + (point.x - corner.x) * fraction, y: corner.y + (point.y - corner.y) * fraction)
        }
        return (toward(previous, distance: before), corner, toward(next, distance: after))
    }
}

private struct IdeaLabelLine {
    package var text: String
    package let size: Double
    package let weight: Int
    package let color: String
    package var runs: [MarkdownRun] = []
    package var gap: Double = 0
    package var justify = false
    package var wrapped = false
    package var indent: Double = 0
    package var code = false
    /// Becsült sorszélesség (a tördelés mérte).
    package var width: Double = 0
    /// Körbefuttatott sor helye a címketerület bal széléhez mérve (nil = a teljes szélesség).
    package var slotX: Double?
    package var slotWidth: Double?

    package var step: Double { size * 1.25 + gap }
}

private struct IdeaDrawing {
    package var node: Idea
    package let labelWidth: Double
    /// A címketerület közepének eltolása a doboz közepétől (`labelArea`).
    package var labelX: Double = 0
    package var iconSpace: Double = 0
    package var previewSpace: Double = 0
    package var available: Double = 0
    package var overflow = false
    /// A szöveg kikerüli a konténer gyermekdobozait: felülről folyik, a függőleges igazítás nem hat.
    package var flow = false
    /// Körbefuttatásnál a szöveg kezdete a címketerület tetejétől (a függőleges igazításból).
    package var flowStart: Double = 0
    package let lines: [IdeaLabelLine]
    package var extentX: Double = 0
    package var extentY: Double = 0
    /// Markdown forrásnézet (sourceLabelLines): a sorok ezek, a `lines` üres.
    package var source: SourceLabel? = nil
    /// Látható részükkel illesztett sorok (inkFitted): az első sor tetejének helye a címketerület tetejétől.
    package var inkShift: Double? = nil
}

/// Becsült betűszélesség em-ben, kalibrált értékek kis ráhagyással (geometry.js letterWidth párja; pontosan egyezniük kell).
package func letterWidth(_ letter: Character, monospace: Bool = false) -> Double {
    if monospace { return 0.62 }
    if letter == " " { return 0.28 }
    if letter == "…" { return 0.85 }
    if "ilIjf.,:;!|'`".contains(letter) { return 0.3 }
    if "tr()[]-/\"".contains(letter) { return 0.38 }
    if "MW@#%&".contains(letter) { return 0.88 }
    if letter == "m" || letter == "w" { return 0.82 }
    if ("0"..."9").contains(letter) { return 0.6 }
    let value = String(letter), lower = value.lowercased(), upper = value.uppercased()
    if lower != upper { return value == lower ? 0.55 : 0.7 }
    return 0.65
}

private let boldFactor = 1.07

/// A téma betűcsaládja rögzített szélességű-e (geometry.js isMonospaceFont).
package func isMonospaceFont(_ family: String) -> Bool {
    let first = (family.split(separator: ",").first.map(String.init) ?? family).lowercased()
    return ["mono", "menlo", "courier", "consolas"].contains { first.contains($0) }
}

/// Kis betű ráhagyása (geometry.js smallTextScale párja): a rendszerbetű kis méreten arányosan szélesebb, 16 px alatt
/// méretpontonként 1,1%; az egyenközű betűre nem vonatkozik.
package func smallTextScale(_ size: Double) -> Double { 1 + max(0, 16 - size) * 0.011 }

package func letterMeasure(size: Double, bold: Bool, monospace: Bool) -> (Character, MarkdownFormat?) -> Double {
    let scale = size * smallTextScale(size)
    return { letter, format in
        let mono = monospace || format?.code == true
        return letterWidth(letter, monospace: mono) * (mono ? size : scale) * (bold || format?.bold == true ? boldFactor : 1)
    }
}

package func textWidth(_ value: String, size: Double) -> Double {
    let measure = letterMeasure(size: size, bold: false, monospace: false)
    var width = 0.0
    for letter in value { width += measure(letter, nil) }
    return width
}

/// A doboz nevének betűmérete, sormagassága és távolsága a doboztól (geometry.js nameStyle).
package let nameFontSize = 13.0, nameLineHeight = 17.0, nameGap = 4.0

/// A doboz neve a doboz fölött (geometry.js nameLayout párja; pontosan egyezniük kell): félkövér, a doboz szélességére
/// (8 képpont ráhagyással) tördelve. Struktúra-konténernél utána halvány jel: `[]` tömb, `{}` objektum.
/// Előtte halvány jel is állhat (`nameNote`, pl. Swift-forrásnál `let` / `var` / `ƒ`).
/// Előnézetes (linkes) dobozon a doboz fölött a link felirata áll: a név fölötte, ennyivel feljebb (geometry.js previewNameLift).
package let previewNameLift = 20.0
package func nameLayout(_ node: Idea) -> (lines: [String], height: Double, marker: String?, note: String?)? {
    guard node.type == "box" || node.type == "preview" else { return nil }
    let name = (node.boxName ?? "").trimmingCharacters(in: .whitespaces)
    let noteText = (node.nameNote ?? "").trimmingCharacters(in: .whitespaces)
    let note: String? = noteText.isEmpty ? nil : noteText
    // Példány: a név után halványan [összes/sorszám] (geometry.js nameLayout).
    let marker: String? = node.list.map { $0 ? "[]" : "{}" } ?? (node.type == "box" ? node.instanceMark : nil)
    guard !name.isEmpty || marker != nil || note != nil else { return nil }
    let display = [note, name.isEmpty ? nil : name, marker].compactMap { $0 }.joined(separator: " ")
    let measure = letterMeasure(size: nameFontSize, bold: true, monospace: false)
    let rows = wrapMarkdown([MarkdownRun(text: display)], limit: max(24, node.width - 8), width: measure)
    let lines = rows.map { row in row.pieces.map(\.text).joined() }
    return (lines, Double(lines.count) * nameLineHeight + nameGap + (node.type == "preview" ? previewNameLift : 0), marker, note)
}

/// A név SVG-je a doboz csoportjában (az origó a doboz közepe).
private func nameSVG(_ node: Idea) -> String {
    guard let layout = nameLayout(node) else { return "" }
    // A név mindig középre zárt (a doboz igazítása csak a doboz saját szövegére vonatkozik; editor.js renderBoxName).
    let (x, anchor): (Double, String) = (0, "middle")
    let count = layout.lines.count
    let spans = layout.lines.enumerated().map { index, line in
        let baseline = -node.height / 2 - nameGap - Double(count - 1 - index) * nameLineHeight - 4 - (node.type == "preview" ? previewNameLift : 0)
        // Halvány részek: elöl a jel (nameNote), a végén a [] / {} jel (editor.js renderBoxName).
        let faint = { (text: String) in "<tspan class=\"node-name-marker\" opacity=\"0.5\" font-weight=\"400\">\(escaped(text))</tspan>" }
        var head = "", rest = line, tail = ""
        if index == 0, let note = layout.note, rest == note || rest.hasPrefix(note + " ") { head = faint(note); rest = String(rest.dropFirst(note.count)) }
        if index == count - 1, let marker = layout.marker, rest.hasSuffix(marker) { tail = faint(marker); rest = String(rest.dropLast(marker.count)) }
        let content = head + escaped(rest) + tail
        // Konténerben soronkénti szín: ami a sor közepe mögött van (editor.js renderBoxName).
        // Csak akkor kap saját színt, ha az eltér a szöveg egészének (vászonhoz olvasható) színétől.
        let ink = node.inkHosts == nil ? nil : node.outsideInk(baseline - nameFontSize * 0.35)
        let own = ink == nil || ink == node.canvasInk ? "" : " fill=\"\(escaped(ink!))\""
        return "<tspan x=\"\(number(x))\" y=\"\(number(baseline))\"\(own)>\(content)</tspan>"
    }.joined()
    return "<text class=\"node-name\" text-anchor=\"\(anchor)\" font-family=\"system-ui, sans-serif\" font-size=\"\(number(nameFontSize))\" font-weight=\"600\" fill=\"\(escaped(node.canvasInk ?? node.textColor))\" xml:space=\"preserve\">\(spans)</text>"
}

/// Levágja-e a rajzoló a doboz szövegét („…”, elhagyott sorok): ugyanaz a tördelés, mint a rajzon (alakzat, nagybetűsítés,
/// a téma betűtípusa). Az MCP ellenőrzése és méretezése használja; `theme`: a lap témájának azonosítója.
package func labelOverflows(_ node: Idea, theme: Int?) -> Bool {
    let graphics = theme.flatMap { id in Themes.catalog.first { $0.id == id }?.graphics }
    return ideaDrawing(node, graphics: graphics).overflow
}

/// Egysoros felirat (link, fájlnév, címke): ha nem fér el, „…”-tal rövidül (geometry.js fitCaption).
package func fitCaption(_ text: String, size: Double, available: Double) -> String {
    if textWidth(text, size: size) <= available { return text }
    let line = IdeaLabelLine(text: text, size: size, weight: 400, color: "")
    return shortenLine(line, width: available, measure: letterMeasure(size: size, bold: false, monospace: false)).text
}

private func shortenLine(_ line: IdeaLabelLine, width: Double, measure: (Character, MarkdownFormat?) -> Double) -> IdeaLabelLine {
    var result = line
    var remaining = width - measure("…", nil)
    var runs: [MarkdownRun] = []
    var used = 0.0
    for run in line.runs.isEmpty ? [MarkdownRun(text: line.text)] : line.runs {
        var prefix = ""
        for letter in run.text {
            let size = measure(letter, run.format)
            remaining -= size
            if remaining < 0 { break }
            used += size
            prefix.append(letter)
        }
        if !prefix.isEmpty { runs.append(MarkdownRun(text: prefix, format: run.format)) }
        if remaining < 0 { break }
    }
    runs.append(MarkdownRun(text: "…"))
    result.text = runs.map(\.text).joined()
    result.wrapped = false
    result.runs = runs
    result.width = used + measure("…", nil)
    return result
}

/// Címsor mérete az alapméret arányában (docs/node-types.md, Text képesség).
package func headingScale(_ level: Int?) -> Double {
    switch level ?? 3 {
    case 1: 1.6
    case 2: 1.3
    default: 1.15
    }
}

/// A link rövid felirata a dobozon: domain, munkalap-útvonal vagy .web mappa neve.
package func linkCaption(_ link: NodeLink) -> String {
    switch link.kind {
    case .url: URLComponents(string: link.target)?.host ?? link.target
    case .sheet: link.target
    case .web: link.webReference?.name ?? link.target
    }
}

/// A konténer szövegét kikerülendő gyermekdoboz: közepe a konténer közepéhez mérve, és a mérete.
package struct TextObstacle: Equatable {
    package var x: Double
    package var y: Double
    package var width: Double
    package var height: Double
    package init(x: Double, y: Double, width: Double, height: Double) { self.x = x; self.y = y; self.width = width; self.height = height }
}

/// Körbefuttatott szöveg egy sorának helye (geometry.js textSlot párja; pontosan egyezniük kell).
private func textSlot(_ obstacles: [(left: Double, right: Double, top: Double, bottom: Double)], width: Double,
                      top start: Double, height: Double, indent: Double) -> TextSlot {
    var top = start
    let least = min(width - indent, max(40, height * 2))
    for _ in 0...obstacles.count {
        let blocking = obstacles.filter { $0.top < top + height && $0.bottom > top }
        var free: [(Double, Double)] = [(indent, width)]
        for o in blocking {
            free = free.flatMap { part -> [(Double, Double)] in
                if o.right <= part.0 || o.left >= part.1 { return [part] }
                return [(part.0, min(part.1, o.left)), (max(part.0, o.right), part.1)].filter { $0.1 > $0.0 }
            }
        }
        var best: (Double, Double)?
        for part in free where best == nil || part.1 - part.0 > best!.1 - best!.0 { best = part }
        if let best, best.1 - best.0 >= least { return TextSlot(x: best.0, width: best.1 - best.0, skip: top - start) }
        if blocking.isEmpty { break }
        top = max(top + 1, blocking.map(\.bottom).min()!)
    }
    return TextSlot(x: indent, width: width - indent, skip: top - start)
}

private func ideaDrawing(_ idea: Idea, graphics: VisualTheme.Graphics? = nil, obstacles: [TextObstacle] = [], markdownSource: Bool = false) -> IdeaDrawing {
    var node = idea
    if markdownSource, let source = sourceLabelLines(idea, obstacles: obstacles) {
        return IdeaDrawing(node: node, labelWidth: source.labelWidth, available: source.labelHeight, overflow: source.overflow, lines: [],
                           extentX: node.width / 2, extentY: node.height / 2, source: source)
    }
    if node.isJunction {
        if ![.ellipse,.rectangle,.diamond].contains(node.shape) { node.shape = .ellipse }
        return IdeaDrawing(node: node, labelWidth: 0, lines: [])
    }
    guard node.isBox else { return IdeaDrawing(node: node, labelWidth: node.width, lines: []) }
    // .web doboz: az előnézeti kép tölti ki, a szöveg csak buboréksúgóban jelenik meg (geometry.js labelLayout).
    if node.fillsWithPreview {
        return IdeaDrawing(node: node, labelWidth: node.width, previewSpace: node.height,
                           overflow: node.type == "preview" ? false : !node.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, lines: [],
                           extentX: node.width / 2, extentY: node.height / 2)
    }
    let area = labelArea(node)
    let fitText = node.fitText == true
    // NAGYBETŰS: a tördelés előtt, mert a nagybetűs szöveg szélesebb (geometry.js labelLayout).
    let blocks = canvasMarkdown(node.text).map { block in
        guard node.uppercase == true else { return block }
        var upper = block
        upper.runs = block.runs.map { MarkdownRun(text: $0.text.uppercased(with: Locale(identifier: "hu")), format: $0.format) }
        return upper
    }
    let labelWidth = area.width
    let iconSpace: Double = 0  // a link felirata a doboz alatt, a dobozon kívül áll
    let previewSpace: Double = 0  // előnézet csak teljes kitöltéssel (fillsWithPreview)
    let labelHeight = area.height - iconSpace - previewSpace
    let strong = false  // a Félkövér gomb megszűnt
    let monospace = isMonospaceFont((graphics ?? VisualTheme.Graphics()).fontFamily(node.font))
    func measure(for line: IdeaLabelLine) -> (Character, MarkdownFormat?) -> Double {
        letterMeasure(size: line.size, bold: line.weight >= 700, monospace: monospace || line.code)
    }
    // Körbefuttatás: az akadályok a címketerület bal felső sarkához mérve, térközzel: fent és lent 8, két oldalt 18 képpont (geometry.js labelLayout).
    let flow = !obstacles.isEmpty
    let margin = 8.0, sideMargin = 18.0
    let blocked = obstacles.map { o in
        (left: o.x - area.x - o.width / 2 - sideMargin + labelWidth / 2, right: o.x - area.x + o.width / 2 + sideMargin + labelWidth / 2,
         top: o.y - o.height / 2 - margin + max(0, labelHeight) / 2, bottom: o.y + o.height / 2 + margin + max(0, labelHeight) / 2)
    }
    func room(_ line: IdeaLabelLine) -> Double { line.slotWidth ?? labelWidth - line.indent }

    func makeLines(base: Double, start: Double = 0) -> [IdeaLabelLine] {
        var lines: [IdeaLabelLine] = []
        var cursor = start
        for (_, block) in blocks.enumerated() {
            let heading = block.kind == .heading
            var size = heading ? base * headingScale(block.level) * (strong ? 1.1 : 1) : base
            if !fitText { size = size.rounded() }
            let weight = heading ? (strong ? 900 : 700) : (strong ? 650 : 400)
            let indent = Double(max(0, (block.indent ?? 0) - 1)) * base * 1.2
            let code = block.kind == .code
            var runs = block.runs
            if block.kind == .quote { runs.insert(MarkdownRun(text: "› "), at: 0) }
            let measure = letterMeasure(size: size, bold: weight >= 700, monospace: monospace || code)
            let blank = Double(block.blankLines ?? 0) * base * 1.25
            var first = true
            let slots: (() -> TextSlot)? = !flow ? nil : {
                let lead = first ? blank : 0
                first = false
                let slot = textSlot(blocked, width: labelWidth, top: cursor + lead, height: size * 1.25, indent: indent)
                cursor += lead + slot.skip + size * 1.25
                return slot
            }
            for (row, wrappedLine) in wrapMarkdown(runs, limit: labelWidth - indent, slots: slots, preformatted: code, width: measure).enumerated() {
                let pieces = wrappedLine.pieces
                // Ahány üres sor van a forrásban, annyi üres sor marad a dobozon is.
                let gap = (row == 0 ? blank : 0) + (wrappedLine.slot?.skip ?? 0)
                lines.append(IdeaLabelLine(text: pieces.map(\.text).joined(), size: size, weight: weight,
                                           color: node.labelInk ?? node.textColor, runs: pieces, gap: gap,
                                           justify: node.justified == true && !code && !heading,
                                           wrapped: wrappedLine.wrapped, indent: indent, code: code, width: wrappedLine.width,
                                           slotX: wrappedLine.slot?.x, slotWidth: wrappedLine.slot?.width))
            }
        }
        return lines
    }

    var lines: [IdeaLabelLine]
    let ink = inkFitted(node)
    func inkOf(_ rows: [IdeaLabelLine]) -> (from: Double, to: Double, height: Double)? {
        inkSpan(rows.map { ($0.text, $0.size, $0.gap) }) { rows[$0].step }
    }
    if fitText {
        var low = 1
        var high = Int((labelHeight / (ink ? 0.5 : 1.25)).rounded(.down))
        lines = makeLines(base: 1)
        while low <= high {
            let size = (low + high) / 2
            let candidate = makeLines(base: Double(size))
            if (ink ? (inkOf(candidate)?.height ?? 0) : candidate.reduce(0, { $0 + $1.step })) <= labelHeight &&
                candidate.allSatisfy({ $0.width <= room($0) }) {
                lines = candidate
                low = size + 1
            } else {
                high = size - 1
            }
        }
    } else {
        lines = makeLines(base: node.fontSize)
    }
    let available = max(0, labelHeight)
    // Körbefuttatás függőleges igazítással (geometry.js labelLayout): néhány lépésben közelítjük a kezdőpontot.
    let rank: Double = switch node.verticalAlignment {
    case .top: 0
    case .bottom: 1
    default: 0.5
    }
    var flowStart = 0.0
    if flow && rank > 0 && !fitText {
        func tall(_ rows: [IdeaLabelLine]) -> Double { rows.reduce(0) { $0 + $1.step } }
        for _ in 0..<3 {
            let next = max(0, ((available - tall(lines)) * rank).rounded())
            if next == flowStart { break }
            flowStart = next
            lines = makeLines(base: node.fontSize, start: flowStart)
        }
        var attempt = 0
        while attempt < 8 && flowStart > 0 && flowStart + tall(lines) > available {
            flowStart = max(0, flowStart - (flowStart + tall(lines) - available).rounded(.up))
            lines = makeLines(base: node.fontSize, start: flowStart)
            attempt += 1
        }
    }
    // A látható részükkel illesztett sorok mind kiférnek (a sorközük túlnyúlhat a dobozon).
    let inkBlock = ink ? inkOf(lines) : nil
    let inkFits = inkBlock.map { $0.height <= available } ?? false
    var visible: [IdeaLabelLine] = []
    var remaining = available - flowStart
    for line in lines {
        if !inkFits && remaining < line.step { break }
        visible.append(line)
        remaining -= line.step
    }
    let omitted = visible.count < lines.count
    var overflow = omitted
    for index in visible.indices {
        let line = visible[index]
        if line.width > room(line) || (omitted && index == visible.count - 1) {
            visible[index] = shortenLine(line, width: room(line), measure: measure(for: line))
            overflow = true
        }
    }
    return IdeaDrawing(node: node, labelWidth: labelWidth, labelX: area.x, iconSpace: iconSpace, previewSpace: previewSpace,
                       available: available, overflow: overflow, flow: flow, flowStart: flowStart, lines: visible,
                       extentX: node.width / 2, extentY: node.height / 2,
                       inkShift: inkFits ? inkBlock.map { (available - $0.height) * rank - $0.from } : nil)
}

/// Markdown forrásnézet sora: a szakaszok a színezés fajtájával (`nil` = a doboz szövegszíne).
package struct SourceLabelLine {
    package var text: String
    package var runs: [(text: String, kind: CodeTokenKind?)]
    package var x: Double
    package var y: Double
}

package struct SourceLabel {
    package var lines: [SourceLabelLine]
    package var size: Double
    package var overflow: Bool
    package var labelWidth: Double
    package var labelHeight: Double
}

/// A doboz szövege forrásnézetben (geometry.js sourceLabelLayout és editLabelLayout
/// `source` módja – pontosan egyezniük kell, a Tests/Fixtures/source-layout.json őrzi): egyenközű betű, balra zárva, a
/// markdown-jelek színezve. Szavanként tördel, a túl hosszú szót betűnként; a körbefuttatás, a „Szöveg a dobozhoz”
/// és a függőleges igazítás ugyanúgy hat, mint szerkesztéskor. `nil`: a doboz nem szöveges (előnézettel kitöltött link).
/// Jelenleg kikapcsolva: a forrásnézet csak a felhasználó saját szerkesztőjében látszik, a megtekintő, az előnézet és a
/// letöltött SVG mindig formázott (renderWorksheetCanvas `markdownSource`, alapból ki; a szerver nem kapcsolja be).
package func sourceLabelLines(_ node: Idea, obstacles: [TextObstacle]) -> SourceLabel? {
    guard node.type == "box", !node.fillsWithPreview else { return nil }
    let all = Array(node.text.unicodeScalars)
    let newline = Unicode.Scalar(10)
    let shown = all
    let area = labelArea(node)
    let labelWidth = area.width, labelHeight = max(0, area.height)
    let flow = !obstacles.isEmpty
    let margin = 8.0, sideMargin = 18.0
    let blocked = obstacles.map { o in
        (left: o.x - area.x - o.width / 2 - sideMargin + labelWidth / 2, right: o.x - area.x + o.width / 2 + sideMargin + labelWidth / 2,
         top: o.y - o.height / 2 - margin + labelHeight / 2, bottom: o.y + o.height / 2 + margin + labelHeight / 2)
    }
    struct Row { var from: Int, to: Int, x: Double, width: Double, gap: Double }
    // Forrássorok: [eleje, vége) a sortörés nélkül.
    var paragraphs: [(Int, Int)] = []
    var lineStart = 0
    for (index, scalar) in shown.enumerated() where scalar == newline { paragraphs.append((lineStart, index)); lineStart = index + 1 }
    paragraphs.append((lineStart, shown.count))

    func makeRows(_ size: Double, start: Double = 0) -> (rows: [Row], fits: Bool, height: Double) {
        let letter = 0.62 * size, step = size * 1.25, space = letter
        var rows: [Row] = [], cursor = start, fits = true
        for (from, end) in paragraphs {
            let next = end >= shown.count ? end : end + 1   // a sortörés a bekezdés utolsó sorához tartozik
            if shown[from..<end].allSatisfy(\.properties.isWhitespace) {
                rows.append(Row(from: from, to: next, x: 0, width: labelWidth, gap: 0))
                cursor += step
                continue
            }
            var row = from, used = 0.0, slot: TextSlot?
            func place() -> Double {
                guard flow else { return labelWidth }
                if slot == nil {
                    let found = textSlot(blocked, width: labelWidth, top: cursor, height: step, indent: 0)
                    slot = found
                    cursor += found.skip + step
                }
                return slot!.width
            }
            func endRow(_ to: Int) {
                let width = place()
                if used > width { fits = false }
                rows.append(Row(from: row, to: to, x: slot?.x ?? 0, width: width, gap: slot?.skip ?? 0))
                if !flow { cursor += step }
                row = to; used = 0; slot = nil
            }
            var at = from, word = 0
            func endWord(_ until: Int) {
                guard word > 0 else { return }
                let wordWidth = Double(word) * letter
                if used > 0 {
                    if used + space + wordWidth > place() { endRow(at) } else { used += space }
                }
                for index in at..<until {
                    if used > 0 && used + letter > place() { endRow(index) }
                    used += letter
                }
                word = 0
            }
            for index in from..<end {
                if shown[index].properties.isWhitespace { endWord(index) } else {
                    if word == 0 { at = index }
                    word += 1
                }
            }
            endWord(end)
            endRow(next)
        }
        return (rows, fits, rows.reduce(0) { $0 + step + $1.gap })
    }

    var size = node.fitText == true ? 1 : node.fontSize.rounded()
    var made: (rows: [Row], fits: Bool, height: Double)
    if node.fitText == true {
        var low = 1, high = Int((labelHeight / 1.25).rounded(.down))
        made = makeRows(1)
        while low <= high {
            let middle = (low + high) / 2, candidate = makeRows(Double(middle))
            if candidate.height <= labelHeight && candidate.fits { made = candidate; size = Double(middle); low = middle + 1 } else { high = middle - 1 }
        }
    } else {
        made = makeRows(size)
    }
    let rank: Double = switch node.verticalAlignment {
    case .top: 0
    case .bottom: 1
    default: 0.5
    }
    var flowStart = 0.0
    if flow && rank > 0 && node.fitText != true {
        for _ in 0..<3 {
            let next = max(0, ((labelHeight - made.height) * rank).rounded())
            if next == flowStart { break }
            flowStart = next
            made = makeRows(size, start: flowStart)
        }
        var attempt = 0
        while attempt < 8 && flowStart > 0 && flowStart + made.height > labelHeight {
            flowStart = max(0, flowStart - (flowStart + made.height - labelHeight).rounded(.up))
            made = makeRows(size, start: flowStart)
            attempt += 1
        }
    }

    // A színezés szakaszai (UTF-8 bájthatárok) a betűk sorszámára vetítve.
    let source = String(String.UnicodeScalarView(shown))
    var offsets: [Int] = [], offset = 0
    offsets.reserveCapacity(shown.count + 1)
    for scalar in shown { offsets.append(offset); offset += String(scalar).utf8.count }
    offsets.append(offset)
    var kinds = [CodeTokenKind?](repeating: nil, count: shown.count)
    var index = 0
    for token in CodeHighlight.tokens(source, ext: "md") ?? [] {
        while index < shown.count, offsets[index] < token.range.lowerBound { index += 1 }
        var at = index
        while at < shown.count, offsets[at] < token.range.upperBound { kinds[at] = token.kind; at += 1 }
    }

    let step = size * 1.25, top = -labelHeight / 2
    var cursor = flow ? flowStart : max(0, (labelHeight - made.height) * rank)
    var lines: [SourceLabelLine] = [], overflow = shown.count < all.count, lastRow: Row?
    for row in made.rows {
        let rowTop = cursor + row.gap
        if rowTop + step > labelHeight { overflow = true; break }
        cursor = rowTop + step
        lastRow = row
        let end = row.to > row.from && shown[row.to - 1] == newline ? row.to - 1 : row.to
        var runs: [(text: String, kind: CodeTokenKind?)] = []
        var at = row.from
        while at < end {
            var stop = at + 1
            while stop < end, kinds[stop] == kinds[at] { stop += 1 }
            runs.append((String(String.UnicodeScalarView(shown[at..<stop])), kinds[at]))
            at = stop
        }
        lines.append(SourceLabelLine(text: runs.map(\.text).joined(), runs: runs, x: area.x - labelWidth / 2 + row.x,
                                     y: top + rowTop + size * (1.25 / 2 + 0.33)))
    }
    // Ami nem fér ki, az lemarad: az utolsó látható sor végén „…” jelzi (a sor végi szóközök nélkül; ha a jel nem fér el
    // mellette, az utolsó betű(k) helyén). geometry.js sourceLabelLayout ugyanígy.
    if overflow, let row = lastRow, var last = lines.popLast() {
        let room = max(1, Int((row.width / (0.62 * size) + 1e-6).rounded(.down)))
        var letters = Array(last.text.unicodeScalars)
        while let tail = letters.last, tail == " " || tail == "\t" || tail == "\u{00A0}" { letters.removeLast() }
        var keep = min(letters.count, room - 1)
        var runs: [(text: String, kind: CodeTokenKind?)] = []
        for run in last.runs where keep > 0 {
            let scalars = Array(run.text.unicodeScalars)
            runs.append((String(String.UnicodeScalarView(scalars.prefix(keep))), run.kind))
            keep -= min(keep, scalars.count)
        }
        runs.append(("…", nil))
        last.runs = runs
        last.text = runs.map(\.text).joined()
        lines.append(last)
    }
    return SourceLabel(lines: lines, size: size, overflow: overflow, labelWidth: labelWidth, labelHeight: labelHeight)
}

/// Egységes vászon-osztálynév: `node is-<típus>` (+ `has-children` konténernél). Az editor.js `nodeClasses` ugyanezt adja.
package func nodeClasses(_ node: Idea, hasChildren: Bool = false) -> String {
    var classes = "node is-" + node.type
    if node.root != node.type { classes += " is-" + node.root }
    if node.link != nil { classes += " has-link" }
    if node.uppercase == true { classes += " is-uppercase" }
    if hasChildren { classes += " has-children" }
    return classes
}

extension Idea {
    /// Megjegyzés a doboz alatt: fájldoboz és előnézetes link-doboz (a `text` mező).
    package var hasComment: Bool { file != nil || type == "preview" || type == "chart" }
    /// A doboz alatti megjegyzés szövege: fájl-, előnézetes és grafikondoboznál a `text`, sima doboznál a `comment`.
    package var commentText: String { hasComment ? text : type == "box" ? comment ?? "" : "" }
    /// Táblázat és CSV: 5 px-es lekerekítésű téglalap; a grafikon adatforrása lehet.
    package var isGrid: Bool { type == "table" || type == "csv" }
}

/// A megjegyzés sorai a doboz szélességére tördelve (13 képpontos betű, a közös betűszélességekkel; geometry.js
/// commentRows párja – pontosan egyezniük kell).
package func commentRows(_ node: Idea) -> [String] {
    let limit = max(10, node.width)
    let measure: (String) -> Double = { textWidth($0, size: 13) }
    let text = node.commentText.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    var rows: [String] = []
    for source in text.components(separatedBy: "\n") {
        var line = ""
        for word in source.split(separator: " ", omittingEmptySubsequences: true) {
            let candidate = line.isEmpty ? String(word) : line + " " + word
            if line.isEmpty || measure(candidate) <= limit { line = candidate } else { rows.append(line); line = String(word) }
        }
        rows.append(line)
    }
    return rows
}

/// A doboz alatt látható megjegyzés: sima szöveg, minden tördelt sora (nincs sorkorlát).
package func visibleComment(_ node: Idea) -> String {
    commentRows(node).joined(separator: "\n")
}

private func animatedBox(_ contents: String, mode: BoxAnimation?, speed: Double) -> String {
    let duration: String
    let times: String
    let tracks: [(type: String, values: String)]
    switch mode ?? .none {
    case .none: return contents
    case .pulse:
        (duration, times, tracks) = ("2.8s", "0;.5;1", [("scale", "1;1.09;1")])
    case .blink:
        (duration, times, tracks) = ("2.4s", "0;.5;1", [("opacity", "1;.28;1")])
    case .rock:
        (duration, times, tracks) = ("4.8s", "0;.08;.19;.3;.4;.49;1", [("rotate", "0;8;-6;3;-1;0;0")])
    case .hop:
        (duration, times, tracks) = ("5.8s", "0;.06;.15;.24;.32;.4;1", [
            ("translate", "0 0;0 1;0 -17;0 0;0 -4;0 0;0 0"),
            ("scale", "1 1;1.03 .95;1.035 1.06;1.045 .96;.99 1.02;1 1;1 1"),
        ])
    }
    let splines = Array(repeating: ".33 0 .67 1", count: times.split(separator: ";").count - 1).joined(separator: ";")
    let seconds = Double(duration.dropLast()) ?? 1
    let timing = "dur=\"\(speed == 1 ? duration : number(seconds / speed) + "s")\" repeatCount=\"indefinite\" calcMode=\"spline\" keyTimes=\"\(times)\" keySplines=\"\(splines)\""
    let animations = tracks.map { type, values in
        if type == "opacity" { return "<animate attributeName=\"opacity\" values=\"\(values)\" \(timing)/>" }
        return "<animateTransform attributeName=\"transform\" type=\"\(type)\" additive=\"sum\" values=\"\(values)\" \(timing)/>"
    }.joined()
    return "<g class=\"node-motion\" data-box-animation=\"\(mode?.rawValue ?? "")\">\(animations)\(contents)</g>"
}

private func boxGeometry(_ node: Idea, graphics: VisualTheme.Graphics?) -> String {
    let x = node.width / 2, y = node.height / 2
    if let chamfer = chamferedBox(node, graphics) {
        return "polygon points=\"\(chamfer.map { "\(number($0.x)),\(number($0.y))" }.joined(separator: " "))\""
    }
    switch node.shape {
    case .rectangle, .rounded:
        return "rect x=\"\(number(-x))\" y=\"\(number(-y))\" width=\"\(number(node.width))\" height=\"\(number(node.height))\" rx=\"\(node.type == "preview" || node.isImage || node.isGrid ? "5" : node.shape == .rounded ? graphics?.boxRadius.map(number) ?? "12" : "0")\""
    case .capsule:
        return "rect x=\"\(number(-x))\" y=\"\(number(-y))\" width=\"\(number(node.width))\" height=\"\(number(node.height))\" rx=\"\(number(min(x, y)))\""
    case .ellipse:
        return "ellipse rx=\"\(number(x))\" ry=\"\(number(y))\""
    case .diamond, .triangle, .pentagon, .hexagon, .parallelogram, .trapezoid, .chamfered, .cutCorner,
         .capsuleLeft, .capsuleRight, .invertedTrapezoid, .invertedTriangle:
        let points = vertices(node.shape, graphics).map { "\(number($0.x * x)),\(number($0.y * y))" }.joined(separator: " ")
        return "polygon points=\"\(points)\""
    }
}

private func elevationShadow(_ node: Idea, geometry: String, graphics: VisualTheme.Graphics?) -> String {
    // Képnél a láthatósági mód nem számít: a Kiemelés árnyéka mindig a teljes kép alatt van.
    // Látványcsomag (liquid): minden kitöltött doboz alatt puha árnyék, a Kiemelés erősebb (editor.js liquidShadow).
    // Kép alatt csak a Kiemelés vet árnyékot.
    if graphics?.effects == "liquid" {
        guard !node.isJunction, node.isImage ? node.elevated == true : node.resolvedBackgroundMode != .free else { return "" }
        let lift: Double = node.elevated == true ? 2 : 1
        return "<rect class=\"fx-shadow\" x=\"\(number(-node.width / 2 - 14 * lift))\" y=\"\(number(-node.height / 2 - 2))\" width=\"\(number(node.width + 28 * lift))\" height=\"\(number(node.height + 4 + 26 * lift))\" fill=\"url(#fx-shadow)\"\(node.elevated == true ? "" : " fill-opacity=\".6\"") pointer-events=\"none\" aria-hidden=\"true\"/>"
    }
    // Szöveges képernyő (terminal): csak a Kiemelés alatt kemény, elmosás nélküli árnyék (editor.js terminalShadow).
    if graphics?.effects == "terminal" {
        guard node.elevated == true, !node.isJunction, node.isImage || node.resolvedBackgroundMode != .free else { return "" }
        return "<\(geometry) class=\"tui-shadow\" transform=\"translate(14 14)\" fill=\"#000\" pointer-events=\"none\" aria-hidden=\"true\"/>"
    }
    guard node.elevated == true, node.isImage || node.resolvedBackgroundMode != .free else { return "" }
    // Szabadkézi doboz: az árnyék a rajz kitöltésének alakja (editor.js elevationShadow).
    if sketchedBox(node, graphics), let sketch = boxSketch(node, graphics) {
        return "<g class=\"node-shadow\" pointer-events=\"none\" aria-hidden=\"true\"><path d=\"\(sketch.fill)\" transform=\"translate(10 16)\" fill=\"#11172b\" fill-opacity=\".28\"/></g>"
    }
    // A kitöltött doboz árnyéka a kitöltés alakja (nincs clipPath: gyorsabb mozgatás).
    return """
        <g class="node-shadow" pointer-events="none" aria-hidden="true">
          <\(geometry) transform="translate(12 28)" fill="#11172b" fill-opacity="\(number(graphics?.shadowOpacity ?? 0.44))"/>
        </g>
        """
}

/// Sötét-e a munkalap háttere (a látványcsomag fényei ehhez igazodnak; a szerkesztőben az oldal módja dönt).
private func darkBackground(_ board: Worksheet) -> Bool {
    let hex = board.backgroundColor.dropFirst()
    guard hex.count == 6, let value = Int(hex, radix: 16) else { return false }
    // Külön, kiírt típusú lépésekben: egy kifejezésben a vegyes Int / Double műveletek típusellenőrzése másodpercekig tartott.
    let red = Double(value >> 16 & 255), green = Double(value >> 8 & 255), blue = Double(value & 255)
    let luminance: Double = 0.2126 * red + 0.7152 * green + 0.0722 * blue
    return luminance < 128
}

/// A liquid látványcsomag definíciói (editor.js liquidDefinitions párja): perem, csillogás, árnyék, a háttér három
/// fényfoltja (a paletta 4., 5. és 7. színe) és a ping glow-szűrője.
private func liquidAccent(_ board: Worksheet, _ id: Int) -> String {
    let palette = Themes.catalog.first { $0.id == board.appearance?.theme }?.palettes.first { $0.id == board.appearance?.palette }
    let color = palette?.color(id)
    return (darkBackground(board) ? color?.dark ?? color?.light : color?.light ?? color?.dark) ?? "#5b8cff"
}

private func liquidDefinitions(_ board: Worksheet) -> String {
    let dark = darkBackground(board)
    func accent(_ id: Int) -> String { liquidAccent(board, id) }
    func stops(_ list: [(Int, String, Double)]) -> String {
        list.map { "<stop offset=\"\($0.0)%\" stop-color=\"\($0.1)\" stop-opacity=\"\(number($0.2))\"/>" }.joined()
    }
    let blobs = [4, 5, 7].enumerated().map { index, id in
        "<radialGradient id=\"fx-aurora-\(index)\">" + stops([(0, accent(id), dark ? 0.34 : 0.3), (55, accent(id), dark ? 0.12 : 0.1), (100, accent(id), 0)]) + "</radialGradient>"
    }.joined()
    return "<linearGradient id=\"fx-rim\" x2=\"60%\" y2=\"100%\">"
        + stops(dark ? [(0, "#fff", 0.62), (32, "#fff", 0.14), (68, "#fff", 0.06), (100, "#fff", 0.36)]
                     : [(0, "#fff", 0.98), (32, "#fff", 0.5), (68, "#8791b4", 0.26), (100, "#fff", 0.82)])
        + "</linearGradient><radialGradient id=\"fx-sheen\" cx=\"22%\" cy=\"-12%\" r=\"105%\">"
        + stops(dark ? [(0, "#fff", 0.24), (42, "#fff", 0.07), (72, "#fff", 0)] : [(0, "#fff", 0.62), (42, "#fff", 0.2), (72, "#fff", 0)])
        + "</radialGradient><radialGradient id=\"fx-shadow\">"
        + stops(dark ? [(52, "#000", 0.5), (78, "#000", 0.2), (100, "#000", 0)] : [(52, "#1a2452", 0.3), (78, "#1a2452", 0.11), (100, "#1a2452", 0)])
        + "</radialGradient>" + blobs
        + "<filter id=\"fx-glow\" x=\"-50%\" y=\"-50%\" width=\"200%\" height=\"200%\" color-interpolation-filters=\"sRGB\"><feGaussianBlur stdDeviation=\"5\" result=\"blur\"/><feMerge><feMergeNode in=\"blur\"/><feMergeNode in=\"blur\"/><feMergeNode in=\"SourceGraphic\"/></feMerge></filter>"
}

/// A háttér álló fényfoltjai (a szerkesztőben lassan úsznak: app.css .canvas-aurora).
private func liquidAurora(originX: Double, originY: Double, width: Double, height: Double) -> String {
    let spots: [(Double, Double, Double)] = [(0.18, 0.2, 0.62), (0.84, 0.3, 0.56), (0.5, 0.92, 0.66)]
    return "<g class=\"fx-aurora\" pointer-events=\"none\" aria-hidden=\"true\">" + spots.enumerated().map { index, spot in
        "<ellipse cx=\"\(number(originX + width * spot.0))\" cy=\"\(number(originY + height * spot.1))\" rx=\"\(number(width * spot.2))\" ry=\"\(number(height * spot.2))\" fill=\"url(#fx-aurora-\(index))\"/>"
    }.joined() + "</g>"
}

/// Kép és előnézetes doboz kerete (editor.js frameOutline): a doboz színével, a beállított vastagsággal, a tartalom felett.
private func frameOutline(_ node: Idea) -> String {
    guard node.hasFrame else { return "" }
    return "<rect class=\"node-frame-outline\" x=\"\(number(-node.width / 2))\" y=\"\(number(-node.height / 2))\" width=\"\(number(node.width))\" height=\"\(number(node.height))\" rx=\"5\" fill=\"none\" stroke=\"\(escaped(node.fill))\" stroke-width=\"\(number(node.frameWidth ?? node.defaultFrameWidth))\" pointer-events=\"none\"/>"
}

/// Szabadkézi rajz a dobozhoz (sketch.js; editor.js boxSketch). A sokszög a téma alakjából, a többi a doboz méretéből.
private func boxSketch(_ node: Idea, _ graphics: VisualTheme.Graphics?) -> (fill: String, strokes: [String])? {
    guard let sketch = graphics?.sketch else { return nil }
    // Ágakra bontva (`??` + `? :` + `map` egy kifejezésben a típusellenőrzést másodpercekig tartotta).
    let polygon: [(x: Double, y: Double)]
    if let chamfered = chamferedBox(node, graphics) {
        polygon = chamfered
    } else if node.shape == .capsule {
        polygon = capsuleVertices(node.width / 2, node.height / 2, steps: 5)
    } else {
        polygon = vertices(node.shape, graphics).map { (point: (x: Double, y: Double)) -> (x: Double, y: Double) in
            (point.x * node.width / 2, point.y * node.height / 2)
        }
    }
    let outline = sketchOutline(node.shape, width: node.width, height: node.height, vertices: polygon)
    return SketchPen.paths(seed: sketchSeed(node.id), outline: outline, rough: sketch.roughness ?? 1.2, passes: sketch.passes ?? 2)
}
private func sketchedBox(_ node: Idea, _ graphics: VisualTheme.Graphics?) -> Bool {
    graphics?.sketch != nil && !node.isJunction && !node.isImage && node.type != "preview" && paperKind(node, graphics) == nil
}

/// A legkisebb elfogadott kontraszt (WCAG-arány) a doboz szövege és a felülete között; alatta a szöveg a téma
/// tintájának jobban olvasható változatát kapja (editor.js boxInk).
package let minimumTextContrast = 3.0
/// Az automatikus betűszín határa: ennél kisebb kontrasztnál a téma tintájának jobban olvasható változata.
package let automaticTextContrast = 4.5

/// `#rrggbb` relatív fénysűrűsége (WCAG); más alakú színnél nil.
package func relativeLuminance(_ color: String) -> Double? {
    guard color.count == 7, color.hasPrefix("#"), let value = Int(color.dropFirst(), radix: 16) else { return nil }
    return [(value >> 16) & 255, (value >> 8) & 255, value & 255].enumerated().reduce(0.0) { sum, item in
        let srgb = Double(item.element) / 255
        let linear = srgb <= 0.04045 ? srgb / 12.92 : pow((srgb + 0.055) / 1.055, 2.4)
        return sum + linear * [0.2126, 0.7152, 0.0722][item.offset]
    }
}

package func contrastRatio(_ first: String, _ second: String) -> Double? {
    guard let a = relativeLuminance(first), let b = relativeLuminance(second) else { return nil }
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
}

/// `top` szín `alpha` átlátszatlansággal `bottom` fölött (mindkettő `#rrggbb`).
package func blendedColor(_ top: String, over bottom: String, alpha: Double) -> String? {
    guard top.count == 7, bottom.count == 7, let a = Int(top.dropFirst(), radix: 16), let b = Int(bottom.dropFirst(), radix: 16) else { return nil }
    return "#" + [16, 8, 0].map { shift in
        let channel = Double((a >> shift) & 255) * alpha + Double((b >> shift) & 255) * (1 - alpha)
        return String(format: "%02x", Int(channel.rounded()))
    }.joined()
}

/// A doboz kitöltésének átlátszatlansága a téma szerint (boxSurface, sketchSurface; editor.js boxFillOpacity).
package func boxFillOpacity(_ node: Idea, _ graphics: VisualTheme.Graphics?) -> Double {
    if node.resolvedBackgroundMode == .canvas { return 1 }
    if sketchedBox(node, graphics) { return graphics?.frame?.fillOpacity ?? 0.18 }
    if let opacity = graphics?.frame?.fillOpacity { return opacity }
    if graphics?.effects == "liquid" { return 0.64 }
    if graphics?.glass == true { return 0.66 }
    return 1
}

/// Olvasható szövegszín a doboz felületén (editor.js boxInk): ha a beállított szín kontrasztja a felülettel (a kitöltés
/// a vászon fölött, a téma átlátszatlanságával) `minimumTextContrast` alatt van, a jelöltek (a téma tintájának nappali
/// és esti változata) közül a jobban olvasható. Csak a dobozon álló szövegre: sima doboz, előnézeti kép nélkül,
/// kitöltött háttérrel. `background`: a vászon színe; `under`: ami a doboz alatt látszik (konténerbe tett doboznál a
/// konténer látott színe, Worksheet.painted), nélküle a vászon. nil: nem kell változtatni.
/// `stored`: a tárolt szín – az automatikus (a téma tintája, `@1`) szigorúbb határral igazodik a dobozhoz, a kézzel
/// megadott #rrggbb pontosan úgy jelenik meg, ahogy megadták. A fájldobozokra (kép nélkül) és a grafikonra is érvényes.
package func labelInk(_ node: Idea, stored: String? = nil, background: String, under: String? = nil, graphics: VisualTheme.Graphics?, candidates: [String]) -> String? {
    guard (node.type == "box" && !node.fillsWithPreview) || (node.file != nil && !node.isImage) || node.type == "chart" else { return nil }
    let automatic = stored == "@1" || stored?.lowercased() == "#182335"
    // Kézzel megadott #rrggbb, vagy Keret nélküli dobozon bármilyen választott szín: pontosan úgy látszik.
    if !automatic, let stored, stored.hasPrefix("#") || node.resolvedBackgroundMode == .free { return nil }
    let surface = visibleBoxSurface(node, background: background, under: under ?? background, graphics: graphics)
    if automatic, graphics?.ink == "tonal", node.resolvedBackgroundMode == .solid, node.paperInk == nil { return tonalInk(surface) }
    guard let current = contrastRatio(node.textColor, surface), current < (automatic ? automaticTextContrast : minimumTextContrast) else { return nil }
    let best = candidates.compactMap { color in contrastRatio(color, surface).map { (color, $0) } }.max { $0.1 < $1.1 }
    return best.flatMap { $0.1 > current ? $0.0 : nil }
}

/// A doboz látott színe (editor.js visibleSurface): vászonszínű felületnél a vászon, Keret nélkül az alatta lévő felület
/// (`under`: a konténer látott színe vagy a vászon), különben a kitöltés az alatta lévő felület fölött a téma átlátszatlanságával.
package func visibleBoxSurface(_ node: Idea, background: String, under: String, graphics: VisualTheme.Graphics?) -> String {
    switch node.resolvedBackgroundMode {
    case .canvas: return background
    case .free: return under
    default: return blendedColor(node.fill, over: under, alpha: boxFillOpacity(node, graphics)) ?? node.fill
    }
}

/// A doboz színével azonos árnyalatú, sötétebb vagy világosabb betűszín (graphics.ink = "tonal", editor.js tonalInk): a
/// felület színe feketével (világos felületen), illetve fehérrel keverve, amíg a kontraszt el nem éri a 6:1-et.
package func tonalInk(_ surface: String) -> String? {
    guard let dark = contrastRatio("#000000", surface), let light = contrastRatio("#ffffff", surface) else { return nil }
    let target = dark >= light ? "#000000" : "#ffffff"
    for step in 10..<20 {
        if let ink = blendedColor(target, over: surface, alpha: Double(step) / 20), (contrastRatio(ink, surface) ?? 0) >= 6 { return ink }
    }
    return target
}

/// Az automatikus vonalszín (editor.js automaticWire): a téma vonalszíne, ha a vásznon legalább 2:1 a kontrasztja, különben
/// a jelöltek (a vonalszín és a tinta nappali / esti változata) közül a legjobban látható.
package func wireInk(_ color: String, background: String, candidates: [String]) -> String {
    guard let current = contrastRatio(color, background), current < 2 else { return color }
    return canvasInk(background: background, candidates: candidates) ?? color
}

/// A vászon előtt álló szöveg színe (editor.js canvasInk): a jelöltek (a téma tintájának nappali és esti változata) közül
/// a vászon színéhez jobban olvasható.
package func canvasInk(background: String, candidates: [String]) -> String? {
    candidates.compactMap { color in contrastRatio(color, background).map { (color, $0) } }.max { $0.1 < $1.1 }?.0
}

/// Cetli és füzetlap (editor.js paperSurface). A cetli színe a `fill`-ben érkezik (Worksheet.painted).
/// Ismétlődő textúrák (graphics.textures; editor.js textureDefinitions / GridLayer): a minták a defs-ben, a módhoz tartozó
/// képpel (data URL: a fájl a betöltéskor beolvasva, Themes.catalog) és átlátszatlansággal (a kép a mintán belül
/// áttetsző, így a felület csak hivatkozik rá). A vászoné a vászon origójához igazítva ismétlődik; a papíré a lap saját
/// koordinátáiban (a lappal együtt mozog).
private func textureDefinitions(_ graphics: VisualTheme.Graphics?, dark: Bool) -> String {
    guard let textures = graphics?.textures else { return "" }
    let size = number(textures.size ?? 256)
    func pattern(_ id: String, _ layer: VisualTheme.Graphics.Textures.Layer?) -> String {
        let image = layer.flatMap { layer in textures.embedded[layer.image].map { "<image href=\"\($0)\" width=\"\(size)\" height=\"\(size)\" preserveAspectRatio=\"none\" opacity=\"\(number(layer.opacity ?? 1))\"/>" } } ?? ""
        return "<pattern id=\"\(id)\" patternUnits=\"userSpaceOnUse\" width=\"\(size)\" height=\"\(size)\">\(image)</pattern>"
    }
    return (textures.canvas != nil ? pattern("worksheet-texture", textures.canvasLayer(dark: dark)) : "")
        + (textures.paper != nil ? pattern("tn-texture-paper", textures.paper) : "")
}

/// A papírfelület textúrája (`kind`: "paper"), ha a téma ad ilyet; `shape` az elem neve és alakja.
private func textureFill(_ kind: String, shape: String, _ graphics: VisualTheme.Graphics?) -> String {
    guard graphics?.textures?.paper != nil else { return "" }
    return "<\(shape) class=\"tn-texture\" fill=\"url(#tn-texture-\(kind))\" pointer-events=\"none\" aria-hidden=\"true\"/>"
}

private func paperSurface(_ node: Idea, kind: String, graphics: VisualTheme.Graphics?) -> String {
    let x = node.width / 2, y = node.height / 2, quiet = " pointer-events=\"none\" aria-hidden=\"true\""
    if kind == "sticky" {
        let c = min(26, 0.14 * min(node.width, node.height)), tape = min(96, node.width * 0.36)
        let tilt = Int(sketchSeed(node.id) % 9) - 4
        // A kitöltés 84%-os sötétebb változata, csatornánként (kiírt típusú lépésekben a gyors típusellenőrzésért).
        let fillValue = Int(node.fill.dropFirst(), radix: 16) ?? 0
        let shade = "#" + [16, 8, 0].map { (shift: Int) -> String in
            let channel = Double(fillValue >> shift & 255)
            let darker: Double = (channel * 0.84 + 0.5).rounded(.down)
            return String(format: "%02x", Int(darker))
        }.joined()
        return "<path class=\"paper-shadow\" d=\"M\(number(-x + 5)) \(number(-y + 8))L\(number(x + 4)) \(number(-y + 10))L\(number(x + 3)) \(number(y - c + 6))L\(number(x - c + 5)) \(number(y + 7))Q0 \(number(y + 12)) \(number(-x + 3)) \(number(y + 5))Z\" fill=\"#000\" fill-opacity=\".2\"\(quiet)/>"
            + "<path class=\"node-surface paper-sheet\" d=\"M\(number(-x)) \(number(-y))H\(number(x))V\(number(y - c))L\(number(x - c)) \(number(y))H\(number(-x))Z\" fill=\"\(escaped(node.fill))\" stroke=\"#000\" stroke-opacity=\".08\" stroke-width=\"1\"/>"
            + textureFill("paper", shape: "path d=\"M\(number(-x)) \(number(-y))H\(number(x))V\(number(y - c))L\(number(x - c)) \(number(y))H\(number(-x))Z\"", graphics)
            + "<path class=\"paper-curl\" d=\"M\(number(x)) \(number(y - c))L\(number(x - c)) \(number(y))Q\(number(x - c * 0.78)) \(number(y - c * 0.55)) \(number(x - c * 0.9)) \(number(y - c * 0.9))Q\(number(x - c * 0.55)) \(number(y - c * 0.78)) \(number(x)) \(number(y - c))Z\" fill=\"\(shade)\"\(quiet)/>"
            + "<rect class=\"paper-tape\" x=\"\(number(-tape / 2))\" y=\"\(number(-y - 11))\" width=\"\(number(tape))\" height=\"22\" transform=\"rotate(\(tilt) 0 \(number(-y)))\" fill=\"#fffdf2\" fill-opacity=\".6\" stroke=\"#000\" stroke-opacity=\".07\"\(quiet)/>"
    }
    let count = max(2, min(8, Int((node.height / 110 + 0.5).rounded(.down))))
    let holes = (0..<count).map { i in
        "<circle class=\"paper-hole\" cx=\"\(number(-x + 15))\" cy=\"\(number(-y + node.height * (Double(i) + 0.5) / Double(count)))\" r=\"5\" fill=\"#000\" fill-opacity=\".24\"\(quiet)/>"
    }.joined()
    return "<rect class=\"paper-shadow\" x=\"\(number(-x + 3))\" y=\"\(number(-y + 5))\" width=\"\(number(node.width))\" height=\"\(number(node.height))\" rx=\"3\" fill=\"#000\" fill-opacity=\".18\"\(quiet)/>"
        + "<rect class=\"node-surface paper-sheet\" x=\"\(number(-x))\" y=\"\(number(-y))\" width=\"\(number(node.width))\" height=\"\(number(node.height))\" rx=\"3\" fill=\"\(escaped(graphics?.paper?.sheet ?? "#fbf9f1"))\" stroke=\"#000\" stroke-opacity=\".1\" stroke-width=\"1\"/>"
        + textureFill("paper", shape: "rect x=\"\(number(-x))\" y=\"\(number(-y))\" width=\"\(number(node.width))\" height=\"\(number(node.height))\" rx=\"3\"", graphics)
        + "<path class=\"paper-margin\" d=\"M\(number(-x + 34)) \(number(-y))V\(number(y))\" stroke=\"\(escaped(graphics?.paper?.margin ?? "#e2747c"))\" stroke-width=\"1.4\"\(quiet)/>" + holes
}

/// Szabadkézi doboz (editor.js sketchSurface): a szabályos alak a kattintható felület (láthatatlan), fölötte a rajz.
private func sketchSurface(_ node: Idea, geometry: String, sketch: (fill: String, strokes: [String]), graphics: VisualTheme.Graphics?,
                           stroke: String) -> String {
    let quiet = " pointer-events=\"none\" aria-hidden=\"true\""
    let width = (graphics?.frame?.width ?? 1.6) * (node.file != nil ? 2 : 1), tint = graphics?.frame?.fillOpacity ?? 0.18
    let opacity = node.resolvedBackgroundMode == .canvas ? 1 : tint
    let hit = "<\(geometry) class=\"node-surface\" fill=\"\(escaped(node.fill))\" fill-opacity=\"0\" stroke=\"none\"/>"
    let base = node.sketchBase.map { "<path class=\"sketch-base\" d=\"\(sketch.fill)\" fill=\"\(escaped($0))\"\(quiet)/>" } ?? ""
    let fill = base + "<path class=\"sketch-fill\" d=\"\(sketch.fill)\" fill=\"\(escaped(node.fill))\" fill-opacity=\"\(number(opacity))\"\(quiet)/>"
    guard stroke != "none" else { return hit + fill }
    let strokes = sketch.strokes.enumerated().map { pass, d in
        "<path class=\"sketch-stroke\" d=\"\(d)\" fill=\"none\" stroke=\"\(stroke)\" stroke-width=\"\(number(pass > 0 ? width * 0.8 : width))\" stroke-opacity=\"\(pass > 0 ? ".72" : "1")\" stroke-linecap=\"round\" stroke-linejoin=\"round\"\(quiet)/>"
    }.joined()
    return hit + fill + strokes
}

/// Szöveges képernyő (terminal) belső kerete egyetlen path-ként, a doboz szélétől beljebb (editor.js terminalFrame):
/// lekerekített doboz: egy vonal kerek sarkokkal (╭─╮), a doboz szögletes marad; téglalap: dupla vonal (╔═╗); ellipszis és
/// sokszög: dupla vonal a forma beljebb tolt másával (a sokszög oldalai párhuzamosan, egyforma távolságra).
package func terminalFrame(_ node: Idea, _ graphics: VisualTheme.Graphics?) -> String {
    let x = node.width / 2, y = node.height / 2, outer = min(5, x / 4, y / 4), inner = outer + min(4, x / 6, y / 6)
    switch node.shape {
    case .rounded:
        let i = (outer + inner) / 2, r = min(9, (x - i) / 2, (y - i) / 2), a = -x + i, b = x - i, c = -y + i, d = y - i
        let arc = "A\(number(r)) \(number(r)) 0 0 1 "
        return "M\(number(a + r)) \(number(c))H\(number(b - r))" + arc + "\(number(b)) \(number(c + r))V\(number(d - r))" + arc
            + "\(number(b - r)) \(number(d))H\(number(a + r))" + arc + "\(number(a)) \(number(d - r))V\(number(c + r))" + arc + "\(number(a + r)) \(number(c))Z"
    case .ellipse:
        return [outer, inner].map { i in
            let rx = number(x - i), ry = number(y - i), arc = "A\(rx) \(ry) 0 1 0 "
            return "M-\(rx) 0" + arc + "\(rx) 0" + arc + "-\(rx) 0Z"
        }.joined()
    case .capsule:
        return [outer, inner].map { i in
            let w = x - i, t = y - i, r = min(w, t), a = w - r, b = t - r, arc = "A\(number(r)) \(number(r)) 0 0 1 "
            return w >= t ? "M\(number(-a)) \(number(-r))H\(number(a))" + arc + "\(number(a)) \(number(r))H\(number(-a))" + arc + "\(number(-a)) \(number(-r))Z"
                : "M\(number(r)) \(number(-b))V\(number(b))" + arc + "\(number(-r)) \(number(b))V\(number(-b))" + arc + "\(number(r)) \(number(-b))Z"
        }.joined()
    case .diamond, .triangle, .pentagon, .hexagon, .parallelogram, .trapezoid, .chamfered, .cutCorner,
         .capsuleLeft, .capsuleRight, .invertedTrapezoid, .invertedTriangle:
        let points = chamferedBox(node, graphics) ?? vertices(node.shape, graphics).map { (x: $0.x * x, y: $0.y * y) }
        return [outer, inner].map { "M" + insetPolygon(points, $0).map { "\(number($0.x)) \(number($0.y))" }.joined(separator: "L") + "Z" }.joined()
    case .rectangle:
        return [outer, inner].map { i in "M\(number(-x + i)) \(number(-y + i))H\(number(x - i))V\(number(y - i))H\(number(-x + i))Z" }.joined()
    }
}

/// Konvex, a középpontot (0, 0) tartalmazó sokszög befelé tolt mása: minden oldal `distance` távolságra, párhuzamosan
/// (editor.js insetPolygon).
package func insetPolygon(_ points: [(x: Double, y: Double)], _ distance: Double) -> [(x: Double, y: Double)] {
    let lines = points.indices.map { i -> (px: Double, py: Double, ex: Double, ey: Double) in
        let p = points[i], q = points[(i + 1) % points.count], ex = q.x - p.x, ey = q.y - p.y
        let length = max(hypot(ex, ey), 1e-9)
        // Kiírt típusú részlépések: egy kifejezésben (`… > 0 ? 1 : -1`) a típusellenőrzés másodpercekig tartott.
        let side: Double = ey * (p.x + q.x) - ex * (p.y + q.y)
        let flip: Double = side > 0 ? 1 : -1
        let px: Double = p.x - flip * ey / length * distance, py: Double = p.y + flip * ex / length * distance
        return (px, py, ex, ey)
    }
    return lines.indices.map { i -> (x: Double, y: Double) in
        let a = lines[(i + lines.count - 1) % lines.count], b = lines[i]
        let cross: Double = a.ex * b.ey - a.ey * b.ex
        guard abs(cross) > 1e-9 else { return (b.px, b.py) }
        let t: Double = ((b.px - a.px) * b.ey - (b.py - a.py) * b.ex) / cross
        return (a.px + a.ex * t, a.py + a.ey * t)
    }
}

private func boxSurface(_ node: Idea, geometry: String, graphics: VisualTheme.Graphics?) -> String {
    let mode = node.resolvedBackgroundMode
    guard mode != .free else { return "" }
    if let kind = paperKind(node, graphics) { return paperSurface(node, kind: kind, graphics: graphics) }
    // A kép mindig háttér nélkül, a saját átlátszóságával jelenik meg (a régi alfa- és háttérbeállítások nem hatnak).
    // Vászonszín módban (canvas) a kép alatt a munkalap háttérszíne áll (a szín a `fill`-ben érkezik, lásd renderWorksheetCanvas).
    if node.isImage { return (mode == .canvas ? "<\(geometry) class=\"node-surface\" fill=\"\(escaped(node.fill))\" stroke=\"none\"/>" : "") }
    let image = node.isImage
    // Látványcsomag (liquid): áttetsző felület, fénylő perem és csillogás (editor.js shape).
    let liquid = graphics?.effects == "liquid" && mode == .solid
    let glass = !liquid && graphics?.glass == true && mode == .solid && !image
    let fill = node.fill
    // A téma kerete (editor.js shape): vastagság, a doboz saját színe, a felület átlátszatlansága, fényudvar.
    let frame = graphics?.frame
    let themed = frame?.color == "fill"
    // Fájldoboz kerete kétszer olyan vastag, mint a sima dobozé (editor.js surfaceFrameWidth).
    let frameWidth = (frame?.width ?? 1.6) * (node.file != nil ? 2 : 1)
    // Szövegfájl- és táblázatdoboz kerete kikapcsolható (frame: false).
    // A téma kerete is elhagyható (graphics.frame.kind "none").
    let frameless = node.type == "preview" || frame?.hidden == true
    let stroke = frameless ? "none" : image ? "none" : themed ? escaped(node.surfaceBorder ?? node.fill) : glass ? "url(#glass-rim)" : liquid ? "url(#fx-rim)" : escaped(node.border)
    let width = frameWidth == 1.6 ? "1.6" : number(frameWidth)
    // Számított érték (Swift-forrás, `computed`): szaggatott keret (editor.js boxShape).
    let dash = node.computed == true ? " stroke-dasharray=\"7 5\"" : ""
    let opacity = frame?.fillOpacity.flatMap { mode == .solid ? $0 : nil }
    let effect = opacity.map { " fill-opacity=\"\(number($0))\"" } ?? (glass ? " fill-opacity=\".66\"" : liquid ? " fill-opacity=\".64\"" : "")
    let halo = (frame?.halo).flatMap { $0 > 0 && stroke != "none" ? "<\(geometry) class=\"node-halo\" fill=\"none\" stroke=\"\(stroke)\" stroke-width=\"\(number(frameWidth * 3))\" stroke-opacity=\"\(number($0))\" stroke-linejoin=\"round\" pointer-events=\"none\" aria-hidden=\"true\"/>" : nil } ?? ""
    if sketchedBox(node, graphics), let sketch = boxSketch(node, graphics) {
        return sketchSurface(node, geometry: geometry, sketch: sketch, graphics: graphics, stroke: stroke)
    }
    // Szöveges képernyő (terminal): a sima doboz kerete dupla vonal a szöveg színében, a
    // felületnek nincs körvonala (editor.js shape, terminalFrame).
    if graphics?.effects == "terminal", node.type == "box", node.file == nil, stroke != "none" {
        let color = escaped(node.labelInk ?? node.textColor)
        return "<\(geometry) class=\"node-surface\" fill=\"\(escaped(fill))\" stroke=\"none\" stroke-width=\"\(width)\"\(effect)/>"
            + "<path class=\"tui-frame\" d=\"\(terminalFrame(node, graphics))\" fill=\"none\" stroke=\"\(color)\" stroke-width=\"\(number(frameWidth))\"\(dash) pointer-events=\"none\" aria-hidden=\"true\"/>"
    }
    let surface = halo + "<\(geometry) class=\"node-surface\" fill=\"\(escaped(fill))\" stroke=\"\(stroke)\" stroke-width=\"\(width)\"\(dash)\(effect)/>"
    if liquid { return surface + "<\(geometry) class=\"fx-sheen\" fill=\"url(#fx-sheen)\" pointer-events=\"none\" aria-hidden=\"true\"/>" }
    return surface + (glass ? "<\(geometry) fill=\"url(#glass-sheen)\" pointer-events=\"none\" aria-hidden=\"true\"/>" : "")
}

/// Link jel a doboz alján középen: ikon + rövid felirat (docs/node-types.md, link képesség).
private func linkMarker(_ link: NodeLink, node: Idea, bottom: Double, width: Double, siteHost: String?) -> String {
    let caption = linkCaption(link)
    let available = max(12, width - 22)
    // Egysoros felirat: ha nem fér el, „…”-tal rövidül (nincs tördelés, nincs összenyomás).
    let shown = textWidth(fitCaption(caption, size: 13, available: available), size: 13)
    let icon = link.kind == .web ? WorksheetLink.globe : link.worksheetLink?.iconPath(siteHost: siteHost) ?? WorksheetLink.chain
    // .web: JavaScript az oldalon – ikon a link ikonja előtt (editor.js renderLinkMarker párja).
    let scripts = link.kind == .web ? node.webScripts : nil
    let js: Double = scripts == nil ? 0 : 18
    let left = -(shown + 18 + js) / 2
    let scriptMark = scripts.map { state in
        "<svg class=\"web-scripts-mark\" data-state=\"\(escaped(state))\" x=\"\(number(left))\" y=\"\(number(bottom - 14))\" width=\"14\" height=\"14\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"\(state == "pending" ? "#d9822b" : escaped(node.textColor))\" stroke-width=\"1.7\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"m8 7-5 5 5 5m8-10 5 5-5 5M14 4l-4 16\"/></svg>"
    } ?? ""
    return """
        <g class="node-link" data-link-kind="\(link.kind.rawValue)" pointer-events="none">\(scriptMark)<svg x="\(number(left + js))" y="\(number(bottom - 14))" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="\(escaped(node.textColor))" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="\(icon)"/></svg><text x="\(number(left + js + 18))" y="\(number(bottom - 2))" font-family="\(staticSans)" font-size="13" fill="\(escaped(node.textColor))">\(escaped(fitCaption(caption, size: 13, available: available)))</text></g>
        """
}

/// A YouTube-doboz lejátszás jele: sötét, áttetsző kör fehér háromszöggel a doboz közepén (editor.js renderVideoControl).
package func videoPlayMark(width: Double, height: Double) -> String {
    let r = min(34, max(14, min(width, height) * 0.16))
    let a = r * 0.42
    return "<g class=\"video-play\" pointer-events=\"none\"><circle r=\"\(number(r))\" fill=\"#000\" fill-opacity=\".6\"/><path d=\"M\(number(-a * 0.7)) \(number(-a))L\(number(a * 1.05)) 0L\(number(-a * 0.7)) \(number(a))Z\" fill=\"#fff\"/></g>"
}

private func nodeSVG(_ drawing: IdeaDrawing, siteHost: String?, graphics: VisualTheme.Graphics?, preview: String? = nil,
                     video: Bool = false, labelDirections: [Point] = []) -> String {
    let node = drawing.node
    if node.isJunction {
        let r = node.width / 2
        let x = node.position.x, y = node.position.y
        let place = junctionLabelPlacement(node, directions: labelDirections)
        let anchor = place.anchor == "start" ? "" : " text-anchor=\"\(place.anchor)\""
        let label = node.text.isEmpty ? "" : """
            <g class="node-label-turn" transform="translate(\(number(x)) \(number(y))) rotate(\(number(place.angle)))"><text class="node-label" x="\(number(place.x))" y="\(number(place.y))"\(anchor) font-family="system-ui, sans-serif" font-size="14" fill="\(escaped(node.textColor))">\(escaped(node.text))</text></g>
            """
        if node.shape == .rectangle {
            return "<rect x='\(number(x-r))' y='\(number(y-r))' width='\(number(2*r))' height='\(number(2*r))' fill='\(escaped(node.fill))'/>" + label
        }
        if node.shape == .diamond {
            return "<path d='M \(number(x)) \(number(y-r)) l \(number(r)) \(number(r)) l \(number(-r)) \(number(r)) l \(number(-r)) \(number(-r)) Z' fill='\(escaped(node.fill))'/>" + label
        }
        return """
            <circle cx="\(number(x))" cy="\(number(y))" r="\(number(r))" fill="\(escaped(node.fill))"/>\(label)
            """
    }
    let width = node.width
    let height = node.height
    let x = width / 2
    let y = height / 2
    let geometry = boxGeometry(node, graphics: graphics)
    let labelWidth = drawing.labelWidth
    let aligned: Double = switch node.verticalAlignment {
    case .top: 0
    case .bottom: 1
    default: 0.5
    }
    let rank = aligned
    let strong = false  // a Félkövér/Dőlt/Aláhúzott gombok megszűntek; a markdown formázás marad
    let extra = drawing.available - drawing.lines.reduce(0) { $0 + $1.step }
    var offset = -(drawing.available + drawing.iconSpace + drawing.previewSpace) / 2 + drawing.previewSpace
    // Markdown forrásnézet: balra zárt, egyenközű sorok, a szakaszok a kódszínezés osztályaival (app.css .md-source).
    let sourceSpans = drawing.source.map { source in
        let color = escaped(node.labelInk ?? node.textColor)
        return source.lines.map { line in
            let content = line.runs.map { run in run.kind.map { "<tspan class=\"hl-\($0.rawValue)\">\(escaped(run.text))</tspan>" } ?? escaped(run.text) }.joined()
            return "<tspan text-anchor=\"start\" x=\"\(number(line.x))\" y=\"\(number(line.y))\" fill=\"\(color)\" color=\"\(color)\" font-size=\"\(number(source.size))\" font-weight=\"400\">\(content)</tspan>"
        }.joined()
    }
    let spans = sourceSpans ?? drawing.lines.map { line in
        let top = offset + (drawing.flow ? drawing.flowStart : drawing.inkShift ?? extra * rank)
        let textX: Double
        let anchor: String
        let left = drawing.labelX - labelWidth / 2 + (line.slotX ?? line.indent)
        let span = line.slotWidth ?? labelWidth - line.indent
        switch line.justify || line.indent > 0 ? .left : node.alignment {
        case .left: (textX, anchor) = (left, "start")
        case .right: (textX, anchor) = (line.slotWidth == nil ? drawing.labelX + labelWidth / 2 : left + span, "end")
        case .center: (textX, anchor) = (line.slotWidth == nil ? drawing.labelX : left + span / 2, "middle")
        }
        var style = ""
        // Sorkizárás: csak a tördelt (nem bekezdés-záró) sorok érnek a doboz mindkét széléig; a rövid sor balra zárt marad.
        if line.justify && line.wrapped && line.text.contains(" ") && line.width < span {
            // A szóközöket a böngésző tágítja (Public/justify.js); JavaScript nélkül a sor balra zárt marad.
            style += " data-justify=\"\(number(span))\""
        }
        let baseline = top + line.gap + line.size * (1.25 / 2 + 0.33)
        offset += line.step
        let content = line.runs.map { run in
            let format = run.format
            var attributes = ""
            if format.bold {
                attributes += " font-weight=\"\(strong ? 900 : 700)\""
                if strong { attributes += " font-size=\"\(number(line.size * 1.1))\"" }
            }
            if format.italic { attributes += " font-style=\"italic\"" }
            if format.code { attributes += " font-family=\"monospace\" xml:space=\"preserve\"" }
            let decoration = [format.link ? "underline" : nil, format.strike == true ? "line-through" : nil].compactMap { $0 }
            if !decoration.isEmpty { attributes += " text-decoration=\"\(decoration.joined(separator: " "))\"" }
            return attributes.isEmpty ? escaped(run.text) : "<tspan\(attributes)>\(escaped(run.text))</tspan>"
        }.joined()
        return """
            <tspan text-anchor="\(anchor)"\(style) x="\(number(textX))" y="\(number(baseline))" fill="\(escaped(line.color))" font-size="\(number(line.size))" font-weight="\(line.weight)">\(content)</tspan>
            """
    }.joined()
    let inset = node.shape.labelRatios.link
    // Előnézetes doboz: a link felirata a doboz felett (mint a fájlnév), a megjegyzés alatta.
    let marker = node.link.map { linkMarker($0, node: node, bottom: node.type == "preview" ? -y - 6 : y + 20, width: node.width, siteHost: siteHost) } ?? ""
    // Kikapcsolt előnézetnél (`staticPreview`) a szöveg a dobozban van, alatta nem ismétlődik.
    let hasNoteBelow = node.type == "preview" && node.fillsWithPreview && !node.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    var local = node
    local.position = Point(x: 0, y: 0)
    // Sima doboz megjegyzése (`comment`): a vászon előtt áll, ezért a vászonhoz olvasható színnel (editor.js renderBoxComment).
    let hasBoxNote = node.type == "box" && !node.commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    if hasBoxNote { local.textColor = node.canvasInk ?? node.textColor }
    let noteBelow = !(hasNoteBelow || hasBoxNote) ? "" : staticBelow(local, top: y, includeLink: false, lineInk: hasBoxNote && node.inkHosts != nil)
    let previewImage = preview.map { url in
        if node.fillsWithPreview {
            // Teljes kitöltés a doboz alakjára vágva; .web-nél az arányt a doboz határozza meg.
            let clip = "web-clip-" + node.id
            // A doboz saját pillanatképe (`/api/web-snapshot`) kész kép: nem kap méretet.
            let url = node.link?.kind != .web || url.hasPrefix("/api/web-snapshot/") ? url
                : url + (webPreviewBoxSize(width: width, height: height).map { "?w=\($0.width)&h=\($0.height)" } ?? "")
            return "<clipPath id=\"\(escaped(clip))\"><\(geometry)/></clipPath><image class=\"node-link-preview node-site-preview\" href=\"\(escaped(url))\" x=\"\(number(-x))\" y=\"\(number(-y))\" width=\"\(number(max(1, width)))\" height=\"\(number(max(1, height)))\" preserveAspectRatio=\"\(url.contains("kind=plain") ? "xMidYMin" : "xMidYMid") slice\" clip-path=\"url(#\(escaped(clip)))\" pointer-events=\"none\"/>"
        }
        let top = -y * inset + 6, previewHeight = drawing.previewSpace - 6
        return "<image class=\"node-link-preview\" href=\"\(escaped(url))\" x=\"\(number(-x * inset + 6))\" y=\"\(number(top))\" width=\"\(number(max(1, node.width * inset - 12)))\" height=\"\(number(max(1, previewHeight)))\" preserveAspectRatio=\"xMidYMid meet\" pointer-events=\"none\"/>"
    } ?? ""
    // YouTube-doboz: lejátszás jel a kép közepén (editor.js renderVideoControl párja).
    let playMark = video ? videoPlayMark(width: width, height: height) : ""
    let publicMark = node.link?.kind == .web && node.webPublic == true
        ? "<svg class=\"ui-icon web-public-mark\" x=\"-10\" y=\"\(number(-y - (node.type == "preview" ? 44 : 26)))\" width=\"20\" height=\"20\" viewBox=\"0 0 24 24\" color=\"\(escaped(node.textColor))\" pointer-events=\"none\"><use href=\"/icons.svg#butterfly\"/></svg>" : ""
    // GitHub-nézet (`node.github`): a doboz szövege a .md fájldoboz nézetével (sima sortöréssel), a szövegterület bal felső
    // sarkától, a dobozra vágva (editor.js renderGitHubLabel párja).
    let labelText: String
    if node.github == true, node.type == "box", !node.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let area = gitHubLabelArea(node)
        let layout = githubMarkdownSVG(node.text, left: area.x, top: area.y, width: area.width, ink: node.labelInk ?? node.textColor,
                                       surface: hexColor(node.fill), base: node.fontSize, hardBreaks: true)
        let clip = "github-clip-" + node.id
        labelText = "<clipPath id=\"\(escaped(clip))\"><rect x=\"\(number(area.x))\" y=\"\(number(area.y))\" width=\"\(number(area.width))\" height=\"\(number(area.height))\"/></clipPath>"
            + "<g class=\"node-github\" clip-path=\"url(#\(escaped(clip)))\" pointer-events=\"none\">" + layout.pieces.filter { $0.top < area.height }.map(\.svg).joined() + "</g>"
    } else {
        labelText = "<text class=\"node-text\(drawing.source == nil ? "" : " md-source")\" text-rendering=\"geometricPrecision\" font-family=\"\(escaped((graphics ?? VisualTheme.Graphics()).fontFamily(node.font)))\" xml:space=\"preserve\" pointer-events=\"none\">\(spans)</text>"
    }
    let contents = """
        \(elevationShadow(node, geometry: geometry, graphics: graphics))
        \(boxSurface(node, geometry: geometry, graphics: graphics))
        \(previewImage)\(playMark)\(frameOutline(node))\(labelText)
        \(marker)\(noteBelow)\(publicMark)\(nameSVG(node))
        """
    return """
        <g aria-label="\(escaped(node.name))" transform="translate(\(number(node.position.x)) \(number(node.position.y)))">
          \(animatedBox(contents, mode: node.animation, speed: graphics?.motionSpeed ?? 1))
        </g>
        """
}

/// A GitHub-nézetű doboz szövegterülete a doboz közepéhez képest (editor.js renderGitHubLabel párja): a doboz
/// címketerülete (`labelArea`), középre zárva.
func gitHubLabelArea(_ node: Idea) -> (x: Double, y: Double, width: Double, height: Double) {
    let area = labelArea(node)
    let width = max(10, area.width), height = max(0, area.height)
    return (area.x - width / 2, -height / 2, width, height)
}

private func wireArrowLength(_ width: Double) -> Double {
    min(width * 6.75, 13.5 + (width - 2) * 2)
}

private func taperedWireArc(_ edge: Connection, from: Point, control: Point, to: Point)
    -> (startLength: Double, endLength: Double, outline: String, expanded: String?) {
    let span = hypot(to.x - from.x, to.y - from.y)
    let arrowLength = min(wireArrowLength(edge.strokeWidth), span * 0.4)
    func trim(_ tip: Point, arrow: Bool) -> (base: Point, length: Double) {
        let dx = control.x - tip.x, dy = control.y - tip.y
        let distance = hypot(dx, dy)
        guard arrow && distance > 0 else { return (tip, 0) }
        let length = min(arrowLength, distance)
        return (Point(x: tip.x + dx * length / distance, y: tip.y + dy * length / distance), length)
    }
    let (start, startLength) = trim(from, arrow: edge.hasStartArrow)
    let (end, endLength) = trim(to, arrow: edge.hasEndArrow)
    func sample(_ t: Double) -> Point {
        let u = 1 - t
        return Point(x: u*u*start.x + 2*u*t*control.x + t*t*end.x,
                     y: u*u*start.y + 2*u*t*control.y + t*t*end.y)
    }
    let steps = 32
    var previous = start
    var lengths = [0.0]
    for i in 1...steps {
        let point = sample(Double(i) / Double(steps))
        lengths.append(lengths[i - 1] + hypot(point.x - previous.x, point.y - previous.y))
        previous = point
    }
    let halfWidth = min(edge.strokeWidth, span * 0.3) / 2
    var segment = 1
    let sections = (0...steps).map { i -> (point: Point, x: Double, y: Double) in
        let progress = Double(i) / Double(steps)
        let distance = progress * lengths[steps]
        while segment < steps && lengths[segment] < distance { segment += 1 }
        let length = lengths[segment] - lengths[segment - 1]
        let t = length > 0 ? (Double(segment - 1) + (distance - lengths[segment - 1]) / length) / Double(steps) : progress
        let dx = (1 - t) * (control.x - start.x) + t * (end.x - control.x)
        let dy = (1 - t) * (control.y - start.y) + t * (end.y - control.y)
        let tangent = hypot(dx, dy)
        let weight = edge.hasStartArrow && edge.hasEndArrow ? abs(2 * progress - 1)
            : edge.hasStartArrow ? 1 - progress : progress
        let offset = tangent > 0 ? halfWidth * (0.25 + 0.75 * weight) / tangent : 0
        return (sample(t), -dy * offset, dx * offset)
    }
    func outline(_ scale: Double) -> String {
        func side(_ direction: Double) -> [String] {
            sections.map { point, x, y in
                "\(number(point.x + x * scale * direction)) \(number(point.y + y * scale * direction))"
            }
        }
        return "M " + (side(1) + side(-1).reversed()).joined(separator: " L ") + " Z"
    }
    return (startLength, endLength, outline(1), nil)
}

/// A vonal animációja: szaggatott / pontozott vonal mintája halad, sima vonalon egy kis pötty fut
/// végig örök ismétléssel a nyíl irányában (két nyílnál oda-vissza); `path`: a vonal útja (editor.js animatedWire).
private func wireAnimation(_ edge: Connection, from: Point, to: Point, path: String) -> (stroke: String, shaft: String, dot: String) {
    let color = escaped(edge.strokeColor)
    guard edge.animated == true else { return (color, "", "") }
    let width = edge.strokeWidth
    let reverse = edge.hasStartArrow && !edge.hasEndArrow
    let roundTrip = edge.hasStartArrow && edge.hasEndArrow
    if edge.appearance == .dashed || edge.appearance == .dotted {
        let shift = width * (edge.appearance == .dotted ? 8 : 6) * (reverse ? 1 : -1)
        let values = "0;" + number(shift) + (roundTrip ? ";0" : "")
        return (color, "<animate attributeName=\"stroke-dashoffset\" values=\"\(values)\" dur=\"\(roundTrip ? "3.2s" : "1.6s")\" repeatCount=\"indefinite\"/>", "")
    }
    let dx = to.x - from.x, dy = to.y - from.y
    guard dx != 0 || dy != 0 else { return (color, "", "") }
    let radius = max(3, edge.lineWidth * 1.3)
    let seconds = min(12, max(1.5, hypot(dx, dy) / 140)) * (roundTrip ? 2 : 1)
    let keys = roundTrip ? "keyPoints=\"0;1;0\" keyTimes=\"0;0.5;1\"" : "keyPoints=\"\(reverse ? "1;0" : "0;1")\" keyTimes=\"0;1\""
    let dot = "<circle class=\"wire-dot\" r=\"\(number(radius))\" fill=\"\(color)\" stroke=\"none\" pointer-events=\"none\">"
        + "<animateMotion path=\"\(path)\" dur=\"\(number(seconds))s\" calcMode=\"linear\" \(keys) repeatCount=\"indefinite\"/></circle>"
    return (color, "", dot)
}

/// A CSV olvasó nézetének korlátja (sor × oszlop); a szerkesztő ugyanennyit mutat (editor.js parseCSV).
package let csvPreviewRows = 5000, csvPreviewColumns = 100

/// Egyszerű CSV/TSV feldolgozás a táblázatnézethez (idézőjeles mezők, legfeljebb csvPreviewRows × csvPreviewColumns).
package func parseCSV(_ source: String, separator: Character = ",") -> [[String]] {
    parseCSVLines(source, separator: separator).map(\.cells)
}

/// A CSV sorai a fájlbeli sorszámukkal (`index`; az üres sorok kimaradnak, mint az editor.js `parseCSV`-jében, ahol a sor
/// `index` tulajdonsága ugyanez): a nyugalmi kép a közös görgetési helyzetet (csv-scroll.js) ezzel számolja át.
package func parseCSVLines(_ source: String, separator: Character = ",") -> [(index: Int, cells: [String])] {
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
    var iterator = source.makeIterator()
    while let character = iterator.next(), rows.count < csvPreviewRows {
        if quoted {
            if character == "\"" {
                if let next = iterator.next() {
                    if next == "\"" { field.append("\"") }
                    else {
                        quoted = false
                        if next == separator { row.append(field); field = "" }
                        else if next.isNewline { row.append(field); field = ""; rows.append(Array(row.prefix(csvPreviewColumns))); row = [] }
                        else { field.append(next) }
                    }
                } else { quoted = false }
            } else { field.append(character) }
        } else if character == "\"" && field.isEmpty {
            quoted = true
        } else if character == separator {
            row.append(field); field = ""
        } else if character.isNewline {
            row.append(field); field = ""
            rows.append(Array(row.prefix(csvPreviewColumns))); row = []
        } else { field.append(character) }
    }
    if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(Array(row.prefix(csvPreviewColumns))) }
    return rows.enumerated().filter { !($0.element.count == 1 && $0.element[0].isEmpty) }.map { (index: $0.offset, cells: $0.element) }
}

/// Kódfájl színezett HTML-je (ThinkHighlight modul) a tartalom szerint gyorsítótárazva: a színezés csak a fájl
/// változásakor készül újra. `nil`: a kiterjesztéshez nincs nyelv, a szöveg színezetlenül jelenik meg.
package func highlightedCode(_ text: String, ext: String) -> String? {
    guard CodeHighlight.supports(ext) else { return nil }
    return RenderedTables.code.html(for: ext.lowercased() + "\u{0}" + text) { CodeHighlight.html(text, ext: ext) ?? escaped(text) }
}

/// A fájl vásznon megjelenő eleje (karakter); a szerkesztő ugyanennyit mutat (editor.js renderFileText).
package let filePreviewLimit = 1_000_000

/// Kész HTML-darabok kis tára a forrásszöveg szerint (a legutóbb használt néhány).
package final class RenderedTables: @unchecked Sendable {
    /// Színezett kódfájlok (highlightedCode).
    package static let code = RenderedTables()
    private let lock = NSLock()
    private var entries: [String: String] = [:]
    private var order: [String] = []      // a legrégebben használt elöl
    private var bytes = 0
    private let maximumEntries = 32, maximumBytes = 48 * 1024 * 1024

    package func html(for text: String, render: () -> String) -> String {
        lock.lock()
        if let known = entries[text] {
            if let index = order.firstIndex(of: text) { order.append(order.remove(at: index)) }
            lock.unlock()
            return known
        }
        lock.unlock()
        let html = render()     // zár nélkül: a nagy táblázat rajzolása ne tartsa fel a többi kérést
        lock.lock()
        defer { lock.unlock() }
        if entries[text] == nil {
            entries[text] = html
            order.append(text)
            bytes += text.utf8.count + html.utf8.count
            while order.count > maximumEntries || (bytes > maximumBytes && order.count > 1) {
                let oldest = order.removeFirst()
                if let removed = entries.removeValue(forKey: oldest) { bytes -= oldest.utf8.count + removed.utf8.count }
            }
        }
        return html
    }
}

/// A fájl tartalmának címe. Közös fájl a projekt másik lapjáról: a tulajdonos lap címén töltődik be.
package func attachmentAddress(_ file: CanvasFile, base: String) -> String {
    var fileBase = base
    if let source = file.source {
        let project: String = base.split(separator: "/").first.map(String.init) ?? ""
        let folders: [String] = source.split(separator: "/").map { WorksheetPath.encodeSegment(String($0)) }
        fileBase = "/" + ([project] + folders).joined(separator: "/")
    }
    return file.commonURL ?? "/api/attachment" + fileBase + "?inline=1&name=" + encodeQuery(file.asset)
}

/// Grafikon (docs/node-types.md): önálló objektum, az adatát a vonallal bekötött táblázat vagy CSV fájlja adja.
/// Szkript nélkül (SVG-export, előnézeti kép) és bekötött
/// táblázat nélkül a doboz üres.
private func chartBox(_ node: Idea, source: Idea?, sourceText: String?, graphics: VisualTheme.Graphics?) -> String {
    let geometry = boxGeometry(node, graphics: graphics)
    let chrome = elevationShadow(node, geometry: geometry, graphics: graphics) + boxSurface(node, geometry: geometry, graphics: graphics)
    return staticChartBox(node, source: source, sourceText: sourceText,
                          chrome: chrome.isEmpty ? "" : "<g transform=\"translate(\(number(node.position.x)) \(number(node.position.y)))\">\(chrome)</g>")
}

/// Összecsukott konténer (`collapsed`, struktúra-konténer) nézete: a leszármazottai kimaradnak, a rájuk mutató vonalak a
/// legközelebbi látható ősre (az összecsukott konténerre) futnak; ha egy vonal mindkét vége ugyanoda kerülne, kimarad
/// (editor.js hiddenNodes, displayEdge).
package func collapsedView(_ board: Worksheet) -> Worksheet {
    let collapsed = board.nodes.filter { $0.collapsed == true }.map(\.id)
    guard !collapsed.isEmpty else { return board }
    var children: [String: [String]] = [:]
    for node in board.nodes { if let parent = node.parent { children[parent, default: []].append(node.id) } }
    var hidden = Set<String>(), stack = collapsed
    while let id = stack.popLast() {
        for child in children[id] ?? [] where hidden.insert(child).inserted { stack.append(child) }
    }
    guard !hidden.isEmpty else { return board }
    let parents = Dictionary(board.nodes.map { ($0.id, $0.parent) }, uniquingKeysWith: { first, _ in first })
    func visible(_ id: String?) -> String? {
        var current = id
        while let value = current, hidden.contains(value) { current = parents[value] ?? nil }
        return current
    }
    var view = board
    view.nodes.removeAll { hidden.contains($0.id) }
    view.edges = board.edges.compactMap { edge in
        let source = visible(edge.source), target = visible(edge.target.node)
        guard source != edge.source || target != edge.target.node else { return edge }
        if let source, let target, source == target { return nil }
        var moved = edge
        moved.source = source
        if edge.target.node != nil { moved.target.node = target }
        return moved
    }
    return view
}

/// Adatvonal: táblázatot (vagy CSV-t) és grafikont, illetve struktúra-forrást (.json) és struktúra-konténert összekötő
/// vonal. Nem tárolt tulajdonság, a két végpont adja; nyíl helyett a két végén félkorong áll (geometry.js isDataLink,
/// plugTransform).
package func isDataLink(_ edge: Connection, nodes: [String: Idea]) -> Bool {
    guard let a = edge.source.flatMap({ nodes[$0] }), let b = edge.target.node.flatMap({ nodes[$0] }) else { return false }
    return (a.type == "chart" && b.isGrid) || (b.type == "chart" && a.isGrid)
        || (a.structure != nil && b.isStructureSource) || (b.structure != nil && a.isStructureSource)
}

/// A doboz `toward` felé eső oldalának közepe (geometry.js sideMidpoint).
private func sideMidpoint(_ node: Idea, toward: Point) -> Point {
    let dx = (toward.x - node.position.x) / (node.width / 2), dy = (toward.y - node.position.y) / (node.height / 2)
    return abs(dx) >= abs(dy)
        ? Point(x: node.position.x + (dx < 0 ? -1 : 1) * node.width / 2, y: node.position.y)
        : Point(x: node.position.x, y: node.position.y + (dy < 0 ? -1 : 1) * node.height / 2)
}

/// A félkorong helye: a lapos oldala a doboz oldalára simul, a domború a vonal felé néz (geometry.js plugTransform).
private func plugMarkup(_ end: String, node: Idea, tip: Point, width: Double, color: String) -> String {
    let dx = (tip.x - node.position.x) / (node.width / 2), dy = (tip.y - node.position.y) / (node.height / 2)
    let normal = abs(dx) >= abs(dy) ? Point(x: dx < 0 ? -1 : 1, y: 0) : Point(x: 0, y: dy < 0 ? -1 : 1)
    let angle = atan2(-normal.y, -normal.x) * 180 / Double.pi
    let size = max(16, width * 6)
    return "<path class=\"wire-arrow wire-plug\" data-arrow-end=\"\(end)\" data-plug=\"\" d=\"M0 -.5A.5 .5 0 0 0 0 .5Z\" transform=\"translate(\(number(tip.x)) \(number(tip.y))) rotate(\(number(angle))) scale(\(number(size)))\" fill=\"\(color)\" stroke=\"none\" pointer-events=\"none\"/>"
}

/// CSV → mezők soronként, pontosan úgy, mint a szerkesztő (table-csv.js parseCSVRows): a záró üres sorok is sorok, csak a
/// fájl végi sorvég nem nyit újat. (A TableCSV.rows az importhoz a záró üres sorokat elhagyja, ezért itt nem az kell.)
package func csvEditorRows(_ text: String, separator: Character) -> [[String]] {
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, wasQuoted = false
    var characters = Array(text)[...]
    while let character = characters.popFirst() {
        if quoted {
            if character == "\"" {
                if characters.first == "\"" { field.append("\""); characters.removeFirst() } else { quoted = false }
            } else { field.append(character) }
        } else if character == "\"" && field.isEmpty && !wasQuoted { quoted = true; wasQuoted = true }
        else if character == separator { row.append(field); field = ""; wasQuoted = false }
        else if character == "\n" || character == "\r" || character == "\r\n" {
            if character == "\r" && characters.first == "\n" { characters.removeFirst() }
            row.append(field); field = ""; wasQuoted = false; rows.append(row); row = []
        } else { field.append(character) }
    }
    if !field.isEmpty || !row.isEmpty || wasQuoted { row.append(field); rows.append(row) }
    return rows
}

/// A CSV táblázatdokumentuma (editor.js csvDocument párja): szöveges cellák formázás nélkül, alaprács, egy fejlécsor, az
/// oszlopszélesség az első 300 sor leghosszabb mezője (13 px-es betűvel mérve, +20, 48 és 420 között). A szerkesztő ezt
/// szerkeszti, és ezzel rajzolja a „Tartalom a dobozhoz” nézetet; nil, ha a CSV nagyobb a táblázat korlátainál.
package func csvGridDocument(_ text: String, ext: String) -> TableDocument? {
    let rows = csvEditorRows(text, separator: TableCSV.detectSeparator(text, ext: ext))
    let cols = max(1, rows.map(\.count).max() ?? 0)
    guard rows.count <= TableLimits.maxRows, cols <= TableLimits.maxCols else { return nil }
    var document = TableDocument(rows: max(1, rows.count), cols: cols)
    document.grid = true
    document.header = HeaderInfo(rows: 1, cols: 0)
    var widths = Array(repeating: 0.0, count: cols)
    for (r, row) in rows.enumerated() {
        for (c, value) in row.enumerated() {
            if !value.isEmpty { document[CellAddress(row: r, col: c)] = TableCell(v: .text(value)) }
            if r < 300 { widths[c] = max(widths[c], textWidth(value, size: 13)) }
        }
    }
    document.cols = Dictionary(uniqueKeysWithValues: widths.enumerated().map {
        (CellAddress.columnName($0.offset), ColumnInfo(w: min(max($0.element + 20, 48), 420).rounded()))
    })
    return document
}

/// Fájlt tároló objektum (szöveg, kép, hang, dokumentum): tiszta SVG, foreignObject és stíluslap nélkül (StaticBoxes.swift).
/// `exported`: a letöltés linkje él (a fájl a szerver címén érhető el).
private func fileBox(_ node: Idea, file: CanvasFile, base: String, exported: Bool, text: String?,
                     graphics: VisualTheme.Graphics?, darkPage: Bool = false) -> String {
    let geometry = boxGeometry(node, graphics: graphics)
    let chrome = elevationShadow(node, geometry: geometry, graphics: graphics) + boxSurface(node, geometry: geometry, graphics: graphics)
    let translated = chrome.isEmpty ? "" : "<g transform=\"translate(\(number(node.position.x)) \(number(node.position.y)))\">\(chrome)</g>"
    let outline = frameOutline(node)
    let top = node.position.y - node.height / 2 - 30
    // Publikus fájl: pillangó ikon a fájlnév-sor fölött középen.
    let publicMark = node.webPublic == true
        ? "<svg class=\"ui-icon web-public-mark\" x=\"\(number(node.position.x - 10))\" y=\"\(number(top - 24))\" width=\"20\" height=\"20\" viewBox=\"0 0 24 24\" color=\"\(escaped(node.textColor))\" pointer-events=\"none\"><use href=\"/icons.svg#butterfly\"/></svg>" : ""
    return staticFileBox(node, file: file, url: attachmentAddress(file, base: base),
                         download: exported ? file.commonURL ?? "/api/box-file" + base + "?id=" + encodeQuery(node.id) : "",
                         text: text, chrome: translated, framed: outline.isEmpty ? "" : "<g transform=\"translate(\(number(node.position.x)) \(number(node.position.y)))\">\(outline)</g>",
                         publicMark: publicMark, graphics: graphics, darkPage: darkPage)
}

/// `frame`: a kép területe a munkalap koordinátáiban (egy doboz önálló rajzához, WorksheetStore.boxDrawing); ilyenkor a
/// vászon háttere és rácsa nem rajzolódik (átlátszó), a kép pontosan ezt a területet mutatja.
/// `aspect`: a kép szélesség / magasság aránya (az előnézet: 16 : 10); a tartalom közepén marad, a vászon háttere a
/// kibővített területet is kitölti. nil: a tartalomhoz igazodik.
/// Élő .web dobozok tárolt horgony-helyei (docs/web-elo-ablak-plan.md 5.5): doboz → választó → [x, y, szélesség,
/// magasság] a doboz méretéhez viszonyított arányokban (0–1, a bal felső saroktól). A pillanatkép vagy az előnézet
/// kísérő fájljából jön; ami hiányzik, annál a vonal a doboz széléhez csatlakozik.
package typealias WebAnchors = [String: [String: [Double]]]

/// Horgonyos vonalvég ál-doboza: a horgony téglalapja a dobozra vágva (geometry.js anchorBox párja). Ha a horgony
/// teljesen a dobozon kívül esik (kigörgetett elem), a doboz szélének hozzá legközelebbi pontja.
package func anchorBox(_ node: Idea, ratios: [Double]?) -> Idea {
    guard let ratios, ratios.count == 4, ratios.allSatisfy(\.isFinite) else { return node }
    let left = node.position.x - node.width / 2, top = node.position.y - node.height / 2
    func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double { min(max(value, low), high) }
    let x0 = clamp(left + ratios[0] * node.width, left, left + node.width)
    let x1 = clamp(left + (ratios[0] + ratios[2]) * node.width, left, left + node.width)
    let y0 = clamp(top + ratios[1] * node.height, top, top + node.height)
    let y1 = clamp(top + (ratios[1] + ratios[3]) * node.height, top, top + node.height)
    return Idea(id: node.id, position: Point(x: (x0 + x1) / 2, y: (y0 + y1) / 2), width: max(1, x1 - x0), height: max(1, y1 - y0), shape: .rectangle)
}

/// Görgethető tartalmú dobozba (szövegfájl, kód, CSV, táblázat, passzív .web) kötött vég: a horgony `@x,y` – a hely a
/// tartalomban (a doboz bal felső sarkától, a doboz egységében, a görgetéssel együtt). A doboz mentett görgetésével a
/// doboz téglalapjához mért arány (pontnyi hely); a dobozból kigörgetett hely a dobozon kívül esik (editor.js contentRect).
package func contentAnchorRatios(_ node: Idea, _ anchor: String) -> [Double]? {
    guard anchor.hasPrefix("@"), node.width > 0, node.height > 0 else { return nil }
    let parts = anchor.dropFirst().split(separator: ",").compactMap { Double($0) }
    guard parts.count == 2, parts.allSatisfy(\.isFinite) else { return nil }
    return [(parts[0] - (node.scroll?.x ?? 0)) / node.width, (parts[1] - (node.scroll?.y ?? 0)) / node.height, 0, 0]
}

package func boardSVG(_ board: Worksheet, siteHost: String? = nil, assetBase: String? = nil, linkBase: String? = nil,
              mode: String? = nil, frame: (x: Double, y: Double, width: Double, height: Double)? = nil, aspect: Double? = nil,
              fileText: (Idea) -> String? = { _ in nil }, anchors: WebAnchors = [:], grid: Bool = true, only: Set<String>? = nil) -> String {
    inlineIcons(renderWorksheetCanvas(board.painted(mode: mode), siteHost: siteHost, assetBase: assetBase, linkBase: linkBase,
                                      frame: frame, aspect: aspect, fileText: fileText, anchors: anchors, showGrid: grid, only: only))
}

/// - Parameter fileText: szövegfájl-objektum (`text`, `code`, `csv`) tartalma; a vásznon csak az eleje jelenik meg.
/// `markdownSource`: a markdown-szövegek forrásnézetben. Kikapcsolva (alapból ki, a szerver nem kapcsolja be): a megtekintő,
/// az előnézet és a letöltött SVG mindig formázott; a forrásnézet csak a felhasználó saját szerkesztőjében látszik.
/// `linkBase`: a lap mappájának címe (`WorksheetPath.folderURL`), ehhez viszonyulnak a relatív laplinkek; nélküle a
/// `assetBase` (a mappa főlapjánál ugyanaz). A lap interaktív rajza (a megtekintőé) a megtekintővel megszűnt (2026-12-03):
/// ez az önálló SVG (letöltés, előnézet, bélyegkép).
package func renderWorksheetCanvas(_ board: Worksheet, siteHost: String?, assetBase: String? = nil, linkBase: String? = nil,
                           frame: (x: Double, y: Double, width: Double, height: Double)? = nil, aspect: Double? = nil,
                           fileText: (Idea) -> String? = { _ in nil }, markdownSource: Bool = false,
                           anchors: WebAnchors = [:], showGrid: Bool = true, only: Set<String>? = nil,
                           geometry: DrawnGeometry? = nil) -> String {
    let graphics = Themes.catalog.first { $0.id == board.appearance?.theme }?.graphics
    // Vászonszín háttérmód: a doboz felülete a munkalap háttérszínét kapja (editor.js surfaceColor); a papír (cetli) kivétel.
    // Összecsukott konténer: a tartalma nem rajzolódik, a vonalai a konténerhez futnak (collapsedView).
    var board = collapsedView(board.rankedInstances())
    // Textúrás / effektes vásznon (Liquid Glass fényfoltjai, a téma textúrája) a felület átlátszó: a vászon (és ami a doboz
    // mögött van) átlátszik rajta (editor.js seeThrough; döntés 2026-12-14: nincs takaró maszk, a vászonmásolat megszűnt).
    // A fájl- és grafikondoboz (HTML-felület) a vászon színét kapja.
    let textured = graphics?.effects == "liquid" || graphics?.sketch != nil
    for index in board.nodes.indices where board.nodes[index].backgroundMode == .canvas && paperKind(board.nodes[index], graphics) == nil {
        let node = board.nodes[index]
        if textured, node.file == nil || node.isImage, node.type != "chart", !node.isJunction {
            board.nodes[index].surfaceBorder = automaticBorder(board.backgroundColor)
            board.nodes[index].fill = "none"
        } else {
            board.nodes[index].fill = board.backgroundColor
        }
    }
    // Kiemelt szabadkézi doboz: az áttetsző tónus alá tábla színű alap kerül, hogy az árnyéka ne látsszon át.
    if graphics?.sketch != nil { for index in board.nodes.indices where board.nodes[index].elevated == true { board.nodes[index].sketchBase = board.backgroundColor } }
    // Vonalméret: a méret alapvastagsága a téma vonaltípusonkénti szorzójával (geometry.js edgePaint).
    for index in board.edges.indices { board.edges[index].width = board.edges[index].scaledWidth(graphics?.lineScale) }
    // Szövegkörbefuttatás: a konténer szövege kikerüli a közvetlen gyermekdobozait; alapból be, `textFlow: false` kapcsolja ki.
    let parents = Set(board.nodes.compactMap(\.parent))
    let flowing = Set(board.nodes.filter { $0.textFlow != false && $0.isBox && parents.contains($0.id) }.map(\.id))
    var obstacles: [String: [TextObstacle]] = [:]
    if !flowing.isEmpty {
        let places = Dictionary(board.nodes.map { ($0.id, $0.position) }, uniquingKeysWith: { first, _ in first })
        for child in board.nodes where !child.isJunction {
            guard let parent = child.parent, flowing.contains(parent), let center = places[parent] else { continue }
            obstacles[parent, default: []].append(TextObstacle(x: child.position.x - center.x, y: child.position.y - center.y,
                                                               width: child.width, height: child.height))
        }
    }
    // A dobozok elrendezése (a szöveg tördelése) a darab-gyorsítótárból, ha a doboz és a rajzát befolyásoló adatok nem változtak.
    let fragments = FragmentCache.shared
    var drawings = board.nodes.map { node in
        let blocking = obstacles[node.id] ?? []
        return fragments.drawing(node, graphics: graphics, obstacles: blocking, markdownSource: markdownSource) {
            ideaDrawing(node, graphics: graphics, obstacles: blocking, markdownSource: markdownSource)
        }
    }
    let renderedIdeas = drawings.map(\.node)
    let nodes = Dictionary(uniqueKeysWithValues: renderedIdeas.map { ($0.id, $0) })
    // Adatvonalak: nyíl nélkül, félkoronggal; a grafikon forrása a bekötött táblázat (több közül az utolsó vonalé).
    var dataLinks = Set<String>(), chartSources: [String: Idea] = [:]
    for index in board.edges.indices where isDataLink(board.edges[index], nodes: nodes) {
        let edge = board.edges[index]
        dataLinks.insert(edge.id)
        board.edges[index].startArrow = false
        board.edges[index].endArrow = false
        if let a = edge.source.flatMap({ nodes[$0] }), let b = edge.target.node.flatMap({ nodes[$0] }) {
            if a.type == "chart" { chartSources[a.id] = b } else if b.type == "chart" { chartSources[b.id] = a }
        }
    }
    // `only`: csak ezek a dobozok rajzolódnak ki, vonal nélkül (egy doboz önálló rajza: a grafikon nyugalmi képéhez az
    // adatforrás doboza és a vonala csak adatként kell, a képbe nem kerül).
    if let only {
        drawings = drawings.filter { only.contains($0.node.id) }
        board.edges = []
    }
    // A kép kerete a tartalom tényleges széleihez igazodik (nem az origó köré szimmetrikus).
    var bounds = (minX: Double.infinity, minY: Double.infinity, maxX: -Double.infinity, maxY: -Double.infinity)
    func include(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) {
        bounds = (min(bounds.minX, x - rx), min(bounds.minY, y - ry), max(bounds.maxX, x + rx), max(bounds.maxY, y + ry))
    }
    for drawing in drawings {
        let node = drawing.node
        var extentX = max(node.width/2, drawing.extentX)
        var extentY = max(node.height/2, drawing.extentY)
        if node.isBox {
            switch node.animation ?? .none {
            case .pulse: (extentX, extentY) = (extentX * 1.09, extentY * 1.09)
            case .rock: (extentX, extentY) = (extentX + extentY * 0.14, extentY + extentX * 0.14)
            case .hop: (extentX, extentY) = (extentX * 1.045, extentY * 1.06 + 17)
            case .none, .blink: break
            }
        }
        let padding: Double = node.elevated == true ? 84 : 40
        include(node.position.x, node.position.y, extentX + padding, extentY + padding)
        if node.isJunction && !node.text.isEmpty {
            let reach = node.width / 2 + 4 + textWidth(node.text, size: 14)
            include(node.position.x, node.position.y, reach + 40, reach + 40)
        }
        if node.file != nil {
            // A fájlnév a doboz felett, a link és a megjegyzés alatta áll.
            include(node.position.x, node.position.y - node.height / 2 - 30, node.width / 2 + padding, padding)
            if node.link != nil || !node.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                include(node.position.x, node.position.y + node.height / 2 + 60, node.width / 2 + padding, padding)
                include(node.position.x, node.position.y + node.height / 2 + staticBelowHeight(node, includeLink: true), node.width / 2 + padding, padding)
            }
        } else if node.link != nil {
            include(node.position.x, node.position.y + node.height / 2 + 20, node.width / 2 + padding, padding)
        } else if node.type == "box", !node.commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Sima doboz megjegyzése a doboz alatt.
            include(node.position.x, node.position.y + node.height / 2 + staticBelowHeight(node, includeLink: false), node.width / 2 + padding, padding)
        }
        // A doboz neve a doboz felett.
        if let name = nameLayout(node) {
            include(node.position.x, node.position.y - node.height / 2 - name.height, node.width / 2 + padding, padding)
        }
    }
    var elevated = Set(renderedIdeas.filter { $0.elevated == true }.map(\.id))
    if !elevated.isEmpty {
        let children = Dictionary(grouping: renderedIdeas, by: \.parent)
        var parents = Array(elevated)
        while let parent = parents.popLast() {
            for child in children[parent, default: []] where elevated.insert(child.id).inserted {
                parents.append(child.id)
            }
        }
    }
    // Konténer: az a doboz, amiben éppen van másik objektum (editor.js containerIDs).
    let containers = Set(renderedIdeas.compactMap(\.parent))
    // A konténer és a teljes tartalma egy tömb a sorrendben: ami a konténer fölött van és nem a része,
    // az a tartalmát is kitakarja. Testvérek között: előbb a konténerek, aztán a nagyobb doboz.
    // Kiemelt rétegben csak a méret számít (a kisebb takarja a nagyobbat), a konténer-szabály ott nem hat.
    let bySize: (IdeaDrawing, IdeaDrawing) -> Bool = { $0.node.width * $0.node.height > $1.node.width * $1.node.height }
    let siblings: (IdeaDrawing, IdeaDrawing) -> Bool = { a, b in
        let outerA = containers.contains(a.node.id), outerB = containers.contains(b.node.id)
        return outerA != outerB ? outerA : bySize(a, b)
    }
    let lower = drawings.filter { !elevated.contains($0.node.id) }
    let lowerIDs = Set(lower.map(\.node.id))
    let inner = Dictionary(grouping: lower) { drawing -> String in
        guard let parent = drawing.node.parent, parent != drawing.node.id, lowerIDs.contains(parent) else { return "" }
        return parent
    }
    var ordered: [IdeaDrawing] = []
    var placed = Set<String>()
    var stack = Array(inner["", default: []].sorted(by: siblings).reversed())
    while let drawing = stack.popLast() {
        guard placed.insert(drawing.node.id).inserted else { continue }
        ordered.append(drawing)
        stack.append(contentsOf: inner[drawing.node.id, default: []].sorted(by: siblings).reversed())
    }
    ordered += lower.filter { !placed.contains($0.node.id) }.sorted(by: siblings)
    ordered += drawings.filter { elevated.contains($0.node.id) }.sorted(by: bySize)
    // A horgonyos vonalak rétege (editor.js anchoredSlot): saját sorszám a dobozokén túl; a rajzban a Kiemelt dobozok előtti
    // réteg után, az első Kiemelt doboz előtt áll (elevatedStart).
    let elevatedStart = ordered.firstIndex { elevated.contains($0.node.id) } ?? ordered.count
    let anchoredWireLayer = ordered.count + 1
    // A vonalak rétegéhez (editor.js wireLayers): dobozonként az ősei (konténerei) közül a rétegsorrendben legmagasabb sorszáma.
    var orderIndex: [String: Int] = [:]
    for (index, drawing) in ordered.enumerated() where orderIndex[drawing.node.id] == nil { orderIndex[drawing.node.id] = index }
    var ancestorReach: [String: Int] = [:]
    for drawing in ordered {
        var best = -1, parent = drawing.node.parent, steps = 0
        while let id = parent, steps < 64, let node = nodes[id] {
            best = max(best, orderIndex[id] ?? -1)
            parent = node.parent
            steps += 1
        }
        ancestorReach[drawing.node.id] = best
    }
    func isInside(_ node: Idea?, _ outer: Idea?) -> Bool {
        guard let outer else { return false }
        var parent = node?.parent
        while let id = parent {
            if id == outer.id { return true }
            parent = nodes[id]?.parent
        }
        return false
    }
    var definitions: [String] = []
    // Oda-vissza kötés (A → B és B → A): mindkét vonal a saját haladási irányához képest jobbra tolódik (a két doboz
    // eltolt helyéből számolva), így egymás mellett futnak; az eltolás a két vonal vastagságával és nyílhegyével nő
    // (geometry.js edgeGeometry, pairShift).
    var routes: [String: Double] = [:]
    for edge in board.edges {
        guard let from = edge.source, let to = edge.target.node else { continue }
        routes[from + ">" + to] = max(routes[from + ">" + to] ?? 0, edge.lineWidth)
    }
    // Közös törzs: az összefogott doboz (`bundle`) egyforma megjelenésű Circuit vonalainak elágazási pontjai
    // (OrthoLine.swift orthoForks; a szerkesztőben editor.js wireForkPoints).
    // A törzs egyszer rajzolódik: a köteg nem-gazda vonalai csak a saját águkat rajzolják (`trunks`: az ág útja az
    // elágazástól, OrthoLine.swift orthoTrunks). A kötegek: LineBundles.swift lineBundles (kézi és automatikus).
    var forks: [String: [Point]] = [:], trunks: [String: (atSource: Bool, path: [Point])] = [:]
    let bundles = board.lineBundles()
    if !bundles.isEmpty {
        var groups: [String: [(id: String, atSource: Bool, path: [Point])]] = [:]
        for edge in board.edges where edge.type.isRouted {
            guard let bundle = bundles[edge.id] else { continue }
            let atSource = bundle.atSource
            let s = edge.source.flatMap { nodes[$0] }, t = edge.target.node.flatMap { nodes[$0] }
            guard let a = s?.position ?? edge.sourcePoint, let b = t?.position ?? edge.target.point else { continue }
            let route = routedPath(edge, OrthoBox(s, point: a), OrthoBox(t, point: b))
            let path = [route.from] + route.points + [route.to]
            groups[bundle.key, default: []].append((edge.id, atSource, atSource ? path : Array(path.reversed())))
        }
        for group in groups.values where group.count > 1 {
            let found = orthoForks(group.map(\.path)), cut = orthoTrunks(group.map(\.path))
            for (n, item) in group.enumerated() {
                if !found[n].isEmpty { forks[item.id] = found[n] }
                if let path = cut[n] { trunks[item.id] = (item.atSource, path) }
            }
        }
    }
    let edges = board.edges.compactMap { original -> (layer: Int, markup: String, label: String, ends: [String])? in
        var edge = original
        var sourceNode = edge.source.flatMap { nodes[$0] }
        var targetNode = edge.target.node.flatMap { nodes[$0] }
        // Horgonyos vonalnál az oda-vissza pár eltolása nem kell (geometry.js / editor.js wireGeometry).
        let anchored = ((edge.sourceAnchor != nil || edge.sourceAt != nil) && sourceNode != nil)
            || ((edge.target.anchor != nil || edge.target.at != nil) && targetNode != nil)
        if !anchored, !edge.type.isRouted, let from = sourceNode, let to = targetNode, from.id != to.id, let partner = routes[to.id + ">" + from.id],
           !dataLinks.contains(edge.id), !isInside(to, from), !isInside(from, to) {
            let across = to.position.x - from.position.x, down = to.position.y - from.position.y
            let length = (across * across + down * down).squareRoot()
            if length > 0 {
                // A nyílhegy hossza (geometry.js arrowLength); a fél szélessége a fél hossza.
                func arrow(_ width: Double) -> Double { min(width * 6.75, 13.5 + (width - 2) * 2) }
                func reach(_ own: Double, _ other: Double) -> Double { arrow(own) / 2 + other / 2 + 4 }
                let gap = max(12, reach(edge.lineWidth, partner), reach(partner, edge.lineWidth)) / 2
                let shift = Point(x: -down / length * gap, y: across / length * gap)
                sourceNode?.position = Point(x: from.position.x + shift.x, y: from.position.y + shift.y)
                targetNode?.position = Point(x: to.position.x + shift.x, y: to.position.y + shift.y)
            }
        }
        // Horgonyos vég: a doboz helyett a horgony téglalapja, ha van tárolt helye.
        let nesting = (sourceNode, targetNode)
        // Szabad helyre (CTRL) kötött vég: egy pontnyi ál-doboz a dobozon belül; horgony mellett (nagy weboldal-elem) az
        // elem téglalapján belül, és csak ha az elem helye ismert (különben a vég az elem, híján a doboz széléhez kötődik).
        func place(_ node: Idea?, anchor: String?, at: [Double]?) -> Idea? {
            guard let node else { return nil }
            var box = node
            if let anchor {
                guard let ratios = contentAnchorRatios(node, anchor) ?? anchors[node.id]?[anchor] else { return node }
                // A hely a teljes elem téglalapjában számít, és csak utána szorul a dobozra (geometry.js anchoredBox):
                // a dobozból kilógó elemen így ott a vég, ahová a szerkesztőben a mutató húzta.
                if let at, at.count == 2, ratios.count == 4 {
                    return anchorBox(node, ratios: [ratios[0] + at[0] * ratios[2], ratios[1] + at[1] * ratios[3], 0, 0])
                }
                box = anchorBox(node, ratios: ratios)
            }
            return at.map { anchorBox(box, ratios: [$0[0], $0[1], 0, 0]) } ?? box
        }
        sourceNode = place(sourceNode, anchor: edge.sourceAnchor, at: edge.sourceAt)
        targetNode = place(targetNode, anchor: edge.target.anchor, at: edge.target.at)
        guard let source = sourceNode?.position ?? edge.sourcePoint,
              let target = targetNode?.position ?? edge.target.point else { return nil }
        let command: String
        var points: [Point]
        let rise = edge.type == .straight ? graphics?.lineArc ?? 0 : 0
        func arcControl(_ from: Point, _ to: Point) -> Point {
            Point(x: (from.x + to.x) / 2 + (to.y - from.y) * rise * 2,
                  y: (from.y + to.y) / 2 - (to.x - from.x) * rise * 2)
        }
        let custom = graphics?.line == edge.type ? graphics?.linePoints : nil
        let targetInside = isInside(nesting.1, nesting.0)
        let sourceInside = isInside(nesting.0, nesting.1)
        // Circuit vonal (egymásba ágyazott és túl közeli dobozok között egyenes: circuitTooClose): a tárolt derékszögű váz
        // (OrthoLine.swift), a sarkai helyén ferde szakasz (circuitRoute), éles sarkokkal.
        let tooClose = edge.type.isRouted && circuitTooClose(sourceNode, targetNode)
        let circuit = edge.type == .circuit && !targetInside && !sourceInside && !tooClose
        let ortho = edge.type.isRouted && !targetInside && !sourceInside && !tooClose
            ? routedPath(edge, OrthoBox(sourceNode, point: source), OrthoBox(targetNode, point: target)) : nil
        // Közös törzs: a köteg nem-gazda vonala az elágazási ponttól rajzol (a közös végén nyílhegy nélkül); a horgonyos
        // végű vonal a teljes útját rajzolja.
        let trunk = ortho != nil && !anchored ? trunks[edge.id] : nil
        let forkStart = trunk.flatMap { $0.atSource ? $0.path[0] : nil }, forkEnd = trunk.flatMap { $0.atSource ? nil : $0.path[0] }
        if forkStart != nil { edge.startArrow = false }
        if forkEnd != nil { edge.endArrow = false }
        if let ortho {
            command = "L"
            points = ortho.points
            if let trunk { let inner = Array(trunk.path.dropFirst().dropLast()); points = trunk.atSource ? inner : inner.reversed() }
        } else if let bends = custom {
            let dx = target.x-source.x, dy = target.y-source.y
            command = "L"
            points = bends.map { Point(x: source.x+dx*$0.x-dy*$0.y, y: source.y+dy*$0.x+dx*$0.y) }
        } else if rise > 0, source != target {
            command = "Q"
            points = [arcControl(source, target)]
        } else { (command, points) = edgeRoute(edge.type, from: source, to: target) }
        let multiBend = (edge.type == .lightning || edge.type == .wavy) && custom == nil
        let centeredDirection = Point(x: source.x + 1, y: source.y)
        var beginning: Point
        var ending: Point
        if let ortho {
            beginning = orthoShapeEdge(sourceNode, ortho.from, toward: points.first ?? forkEnd ?? ortho.to, graphics: graphics)
            ending = orthoShapeEdge(targetNode, ortho.to, toward: points.last ?? forkStart ?? ortho.from, graphics: graphics)
            if let from = nesting.0, let to = nesting.1 {
                beginning = clearOfText(beginning, toward: points.first ?? ending, node: from)
                ending = clearOfText(ending, toward: points.last ?? beginning, node: to)
            }
            if let forkStart { beginning = forkStart }
            if let forkEnd { ending = forkEnd }
        } else if dataLinks.contains(edge.id), let sourceNode, let targetNode {
            // Adatvonal: mindig a doboz másik doboz felé eső oldalának közepéhez csatlakozik.
            beginning = sideMidpoint(sourceNode, toward: target)
            ending = sideMidpoint(targetNode, toward: source)
        } else if targetInside, let sourceNode, let targetNode {
            beginning = borderPoint(sourceNode, toward: source == target ? centeredDirection : target, graphics: graphics)
            ending = borderPoint(targetNode, toward: beginning, graphics: graphics)
        } else if sourceInside, let sourceNode, let targetNode {
            ending = borderPoint(targetNode, toward: source == target ? centeredDirection : source, graphics: graphics)
            beginning = borderPoint(sourceNode, toward: ending, graphics: graphics)
        } else {
            beginning = sourceNode.map { borderPoint($0, toward: multiBend ? target : points.first ?? target, graphics: graphics) } ?? source
            ending = targetNode.map { borderPoint($0, toward: multiBend ? source : points.last ?? source, graphics: graphics) } ?? target
            // Dobozon kívüli szöveg (név, megjegyzés): a mindkét végén bekötött vonal a szöveg külső szélénél áll meg.
            if let from = nesting.0, let to = nesting.1 {
                beginning = clearOfText(beginning, toward: multiBend ? ending : points.first ?? ending, node: from)
                ending = clearOfText(ending, toward: multiBend ? beginning : points.last ?? beginning, node: to)
            }
        }
        // Csomópont: a nyíl nélküli vég a középpontig fut (a pötty takarja, rés nélkül), a nyílhegy csúcsa a kör szélétől
        // 2 egységre áll (geometry.js junctionEnd).
        // (Circuit vonalnál a vég a csomópont közepe: az irányt a szomszédos töréspont adja.)
        if let sourceNode, sourceNode.isJunction, forkStart == nil { beginning = junctionEnd(sourceNode, ortho != nil ? points.first ?? ending : beginning, arrow: edge.startArrow == true) }
        if let targetNode, targetNode.isJunction, forkEnd == nil { ending = junctionEnd(targetNode, ortho != nil ? points.last ?? beginning : ending, arrow: edge.endArrow ?? true) }
        if multiBend { points = edgeRoute(edge.type, from: beginning, to: ending).points }
        if command == "Q", rise > 0 { points[0] = arcControl(beginning, ending) }
        let vertices = [beginning] + points + [ending]
        // A hullámvonal sarkai mindig lekerekítettek (ettől hullám); a villám és a zigzag csak a téma kérésére.
        let cornerCap: Double? = ortho != nil ? 10 : nil
        let roundedLine = command == "L" && !points.isEmpty && !circuit && (ortho != nil || (edge.type == .wavy && custom == nil)
            || (graphics?.roundedWires == true && (edge.type == .lightning || edge.type == .zigzag)))
        // Nagy lekerekítés csak a hosszú szakaszokon; a villám és a sűrű törésű Zigzag kicsit (geometry.js wide).
        let wideCorners = edge.type != .zigzag && !(edge.type == .lightning && custom == nil)
        let corners = roundedLine ? roundedWireCorners(vertices, wide: wideCorners, cap: cornerCap) : []
        func pair(_ point: Point) -> String { "\(number(point.x)) \(number(point.y))" }
        // A vonal a nyílhegy talpáig tart, nem a csúcsáig (editor.js wireDrawing, geometry.js wireArrow): vastag vonal
        // különben kilógna a nyílhegy mellett. Két nyílhegy rövid, egyenes vonalon legfeljebb a fél hosszig ér.
        let arrowLength = wireArrowLength(edge.strokeWidth)
        let headLimit = !points.isEmpty || !(edge.hasStartArrow && edge.hasEndArrow)
            ? Double.infinity : hypot(ending.x - beginning.x, ending.y - beginning.y) / 2
        func head(_ tip: Point, _ toward: Point, _ shown: Bool) -> (length: Double, base: Point) {
            let distance = hypot(toward.x - tip.x, toward.y - tip.y)
            let length = min(arrowLength, distance, headLimit)
            guard shown, distance > 0 else { return (length, tip) }
            // A vonal 1 egységgel a nyílhegy alá lóg (geometry.js wireArrow): a talpánál nem marad rés.
            let reach = max(0, length - 1)
            return (length, Point(x: tip.x + (toward.x - tip.x) * reach / distance, y: tip.y + (toward.y - tip.y) * reach / distance))
        }
        let startHead = head(beginning, points.first ?? ending, edge.hasStartArrow)
        let endHead = head(ending, points.last ?? beginning, edge.hasEndArrow)
        let lineCorners = corners.isEmpty ? corners
            : roundedWireCorners([startHead.base] + points + [endHead.base], wide: wideCorners, cap: cornerCap)
        // Hidak (docs/vonal-athidalas-plan.md): a tárolt pontoknál a vízszintes szakasz ívvel lép át a keresztező vonalon.
        var jumps: [Point] = []
        if let ortho, !edge.hopPoints.isEmpty {
            let shift = orthoShift(OrthoBox(sourceNode, point: source), OrthoBox(targetNode, point: target), ends: ortho.points.isEmpty ? nil : edge.viaAt)
            jumps = edge.hopPoints.map { Point(x: $0.x + shift.x, y: $0.y + shift.y) }
        }
        let segments: String
        if jumps.isEmpty {
            segments = lineCorners.isEmpty
                ? command + " " + (points + [endHead.base]).map(pair).joined(separator: " ")
                : lineCorners.map { "L \(pair($0.entry)) Q \(pair($0.corner)) \(pair($0.exit))" }.joined(separator: " ") + " L " + pair(endHead.base)
        } else {
            let radius = hopRadius(edge.lineWidth)
            var at = startHead.base, parts: [String] = []
            // Az egy vonalba eső közbenső pont nem sarok: kimarad, hogy a híd a helyére is kerülhessen (geometry.js path).
            var bends: [Point] = []
            for (k, point) in points.enumerated() {
                let before = bends.last ?? startHead.base, after = k + 1 < points.count ? points[k + 1] : endHead.base
                let level = abs(before.y - point.y) <= 0.5 && abs(point.y - after.y) <= 0.5, upright = abs(before.x - point.x) <= 0.5 && abs(point.x - after.x) <= 0.5
                if !level && !upright { bends.append(point) }
            }
            let jumpCorners = corners.isEmpty || bends.isEmpty ? [] : roundedWireCorners([startHead.base] + bends + [endHead.base], wide: wideCorners, cap: cornerCap)
            if jumpCorners.isEmpty {
                for point in bends + [endHead.base] { parts.append(hopRun(at, point, hops: jumps, radius: radius, slanted: circuit, number: number)); at = point }
            } else {
                for bend in jumpCorners {
                    parts.append(hopRun(at, bend.entry, hops: jumps, radius: radius, number: number) + " Q \(pair(bend.corner)) \(pair(bend.exit))")
                    at = bend.exit
                }
                parts.append(hopRun(at, endHead.base, hops: jumps, radius: radius, number: number))
            }
            segments = parts.joined(separator: " ")
        }
        let drawing = "M \(pair(startHead.base)) \(segments)"
        let taper = custom == nil && (edge.type == .arc || rise > 0)
            && edge.appearance == .plain && (edge.hasStartArrow || edge.hasEndArrow)
            ? taperedWireArc(edge, from: beginning, control: points.first ?? arcControl(beginning, ending), to: ending) : nil
        for point in vertices { include(point.x, point.y, 40, 40) }
        let color = escaped(edge.strokeColor)
        let motion = wireAnimation(edge, from: beginning, to: ending, path: drawing)
        let label = edge.label.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let inlineLabel = (edge.labelInLine == true || edge.labelFlat == true) && label != nil
        let gapID = "wire-gap-" + edge.id
        let marker = "arrow-" + edge.id
        // Rövid, kétnyilas vonalon a nyílhegyek kisebbek a szokottnál: ilyenkor külön rajzolt nyílhegy kell (a jelölő mérete fix).
        let usesMarkers = taper == nil && !inlineLabel && headLimit >= arrowLength
        var markers = ""
        if usesMarkers && ((edge.hasStartArrow && sourceNode != nil) || (edge.hasEndArrow && targetNode != nil)) {
            // A vonal 1 egységgel a nyílhegy alá lóg (`head`): a jelölő ugyanennyivel hátrébb áll (refX), a csúcsa a helyén marad.
            definitions.append("""
                <marker id="\(marker)" color="\(color)" markerUnits="userSpaceOnUse" markerWidth="\(number(arrowLength))" markerHeight="\(number(arrowLength))" viewBox="0 0 10 10" refX="\(number(arrowLength > 1 ? 10 / arrowLength : 0))" refY="5" orient="auto-start-reverse" overflow="visible"><path d="M 1 0 L -9 -5 L -9 5 Z" transform="translate(9 5)" fill="currentColor"></path></marker>
                """)
        }
        if usesMarkers && edge.hasStartArrow && sourceNode != nil { markers += " marker-start=\"url(#\(marker))\"" }
        if usesMarkers && edge.hasEndArrow && targetNode != nil { markers += " marker-end=\"url(#\(marker))\"" }
        // Lekerekített vonalvég (a nyílhegy alatti nem látszik); a szaggatott mintája szögletes marad (geometry.js edgePaint).
        switch edge.appearance {
        case .plain:
            markers += " stroke-linecap=\"round\""
        case .dashed:
            markers += " stroke-dasharray=\"\(number(edge.strokeWidth * 3.5)) \(number(edge.strokeWidth * 2.5))\""
        case .dotted:
            markers += " stroke-linecap=\"round\" stroke-dasharray=\"0 \(number(edge.strokeWidth * 8))\""
        }
        var heads = ""
        func arrow(_ end: String, tip: Point, toward: Point, length: Double) -> String {
            let angle = atan2(tip.y-toward.y, tip.x-toward.x)*180/Double.pi
            return """
                <path class="wire-arrow" data-arrow-end="\(end)" d="M0 0L-1 -.5V.5Z" transform="translate(\(number(tip.x)) \(number(tip.y))) rotate(\(number(angle))) scale(\(number(length)))" fill="\(color)" stroke="none" pointer-events="none"/>
                """
        }
        if edge.hasStartArrow && (sourceNode == nil || !usesMarkers) {
            heads += arrow("source", tip: beginning, toward: points.first ?? ending, length: taper?.startLength ?? startHead.length)
        }
        if edge.hasEndArrow && (targetNode == nil || !usesMarkers) {
            heads += arrow("target", tip: ending, toward: points.last ?? beginning, length: taper?.endLength ?? endHead.length)
        }
        if dataLinks.contains(edge.id), let sourceNode, let targetNode {
            heads += plugMarkup("source", node: sourceNode, tip: beginning, width: edge.strokeWidth, color: color)
            heads += plugMarkup("target", node: targetNode, tip: ending, width: edge.strokeWidth, color: color)
        }
        let lineWidth = edge.lineWidth
        let shaft = motion.shaft.isEmpty ? "/>" : ">\(motion.shaft)</path>"
        // Szabadkézi téma: a vonal második, kissé elcsúsztatott, halványabb húzása (editor.js renderEdge, sketch.js sketchShift).
        func secondPass(_ d: String, clip: String, filled: Bool = false) -> String {
            guard let sketch = graphics?.sketch else { return "" }
            let shift = sketchShiftText(sketchSeed(edge.id), rough: sketch.roughness ?? 1.2)
            if filled {
                return "<path class=\"wire-sketch\" d=\"\(d)\" fill=\"\(motion.stroke)\" fill-opacity=\".4\" stroke=\"none\" transform=\"translate(\(shift))\" pointer-events=\"none\" aria-hidden=\"true\"\(clip)/>"
            }
            return "<path class=\"wire-sketch\" d=\"\(d)\" stroke=\"\(motion.stroke)\" stroke-opacity=\".5\" stroke-width=\"\(number(edge.lineWidth))\" transform=\"translate(\(shift))\" pointer-events=\"none\" aria-hidden=\"true\"\(clip)/>"
        }
        func wirePath(gap: Bool = false) -> String {
            let clip = gap ? " clip-path=\"url(#\(gapID))\"" : ""
            if let taper {
                // Lüktető kúpos vonal: a kitöltés köré rajzolt, azonos színű körvonal vastagodik (a szerkesztő CSS-animációjával
                // azonos látvány, editor.js animatedWire; a korábbi `d`-animációt a Safari CSS-ben nem tudja).
                let grow = edge.pulseWidth - edge.lineWidth
                let pulsing = taper.expanded != nil && grow > 0
                let animation = pulsing
                    ? " stroke=\"\(motion.stroke)\" stroke-width=\"0\" stroke-linejoin=\"round\"><animate attributeName=\"stroke-width\" values=\"0;\(number(grow));0\" dur=\"3s\" repeatCount=\"indefinite\"/></path>"
                    : " stroke=\"none\"/>"
                let fill = "<path class=\"wire-line\" data-wire-taper=\"\" d=\"\(taper.outline)\" fill=\"\(motion.stroke)\"\(clip)\(animation)"
                return "<g class=\"wire\" fill=\"none\">\(fill)\(secondPass(taper.outline, clip: clip, filled: true))\(heads)\(motion.dot)</g>"
            }
            // Szaggatott / pontozott vonal hídjai (átugró ívei) sima vonallal: a minta csak az ívek közötti részen fut.
            let gate = edge.appearance == .plain ? nil : hopSplit(drawing, width: edge.strokeWidth, dotted: edge.appearance == .dotted, number: number)
            var gates = gate.map { "<path class=\"wire-gate\" d=\"\($0.arcs)\" stroke=\"\(motion.stroke)\" stroke-width=\"\(number(edge.strokeWidth))\" stroke-linecap=\"\(edge.appearance == .dotted ? "round" : "butt")\" pointer-events=\"none\"\(clip)/>" } ?? ""
            // Pontozott vonal: az ív eleji pont (a végi a minta újrainduló első pöttye).
            if let dots = gate?.dots { gates += "<path class=\"wire-gate\" d=\"\(dots)\" stroke=\"\(motion.stroke)\" stroke-width=\"\(number(lineWidth))\" stroke-linecap=\"round\" pointer-events=\"none\"\(clip)/>" }
            let stroke = "<path class=\"wire-line\" d=\"\(gate?.line ?? drawing)\" stroke=\"\(motion.stroke)\" stroke-width=\"\(number(lineWidth))\"\(markers)\(clip)\(shaft)" + gates
            // Az elágazásnál nincs pötty (a köteg ágai pötty nélkül válnak el; editor.js renderEdge).
            return "<g class=\"wire\" fill=\"none\" stroke-linecap=\"round\">\(heads)\(stroke)\(secondPass(drawing, clip: clip))\(motion.dot)</g>"
        }
        // Vonalak rétege (editor.js wireLayers): a vonal a dobozok alatt fut (nem halad át dobozon, nem takarja a doboz
        // szövegét, nevét, megjegyzését), csak a végei dobozainak ősei (konténerei) fölött: a legmagasabb ilyen doboz után.
        // Ős nélkül a legalsó rétegben. A data-connection (táblázat ↔ grafikon adatvonal) és a szabad végű vonal (legalább
        // az egyik vége a vásznon áll) mindig a legalsó rétegben.
        // A doboz belsejébe, rögzített helyre mutató vég (.web doboz eleme – `anchor` –, vagy a dobozon belüli szabad hely –
        // `at` –, akkor is, ha a másik vége a vásznon áll): a vonal annak a doboznak a fölött is, közvetlenül utána (döntés
        // 2026-12-14: „saját doboza után”; a külön horgonyos réteg, anchoredWireLayer, üres marad).
        // Kigörgetett horgony (a tárolt helye teljesen a dobozon kívül esik): a vonal a .web doboz mögé kerül, hogy ne
        // fusson át a weboldal képén (editor.js sunkEdges párja).
        let anchoredEnd = edge.sourceAnchor != nil || edge.target.anchor != nil
            || (edge.source != nil && edge.sourceAt != nil) || (edge.target.node != nil && edge.target.at != nil)
        let freeEnded = (edge.source == nil || edge.target.node == nil) && !anchoredEnd
        func sunkLayer(_ node: String?, _ anchor: String?) -> Int? {
            guard let node, let anchor, let r = nodes[node].flatMap({ contentAnchorRatios($0, anchor) }) ?? anchors[node]?[anchor], r.count == 4,
                  r[0] + r[2] <= 0 || r[0] >= 1 || r[1] + r[3] <= 0 || r[1] >= 1 else { return nil }
            return ordered.firstIndex { $0.node.id == node }
        }
        // A belsejébe mutató vég doboza fölött is (döntés 2026-12-14: „saját doboza után”, editor.js wireLayers `inner`).
        func inner(_ node: String?, _ anchor: String?, _ at: [Double]?) -> Int {
            guard let node, anchor != nil || at != nil else { return -1 }
            return orderIndex[node] ?? -1
        }
        let resting = 1 + max(edge.source.flatMap { ancestorReach[$0] } ?? -1, edge.target.node.flatMap { ancestorReach[$0] } ?? -1,
                              inner(edge.source, edge.sourceAnchor, edge.sourceAt), inner(edge.target.node, edge.target.anchor, edge.target.at))
        let sunk = [sunkLayer(edge.source, edge.sourceAnchor), sunkLayer(edge.target.node, edge.target.anchor)].compactMap { $0 }.min()
        let wireLayer = dataLinks.contains(edge.id) || freeEnded ? 0 : min(resting, sunk ?? resting)
        // A vonal útja mintavételezve (a felirat helyéhez, és az ellenőrzésnek: DrawnGeometry).
        func sampled() -> [Point] {
            if !corners.isEmpty {
                return [beginning] + corners.flatMap { bend in
                    (0...8).map { i in
                        let t = Double(i) / 8, u = 1 - t
                        return Point(x: bend.entry.x*u*u + bend.corner.x*2*u*t + bend.exit.x*t*t,
                                     y: bend.entry.y*u*u + bend.corner.y*2*u*t + bend.exit.y*t*t)
                    }
                } + [ending]
            }
            if command == "L" { return vertices }
            return (0...32).map { i in
                let t = Double(i) / 32, u = 1 - t
                let weights = command == "Q" ? [u*u, 2*u*t, t*t] : [u*u*u, 3*u*u*t, 3*u*t*t, t*t*t]
                return zip(vertices, weights).reduce(Point(x: 0, y: 0)) { sum, pair in
                    Point(x: sum.x + pair.0.x * pair.1, y: sum.y + pair.0.y * pair.1)
                }
            }
        }
        if let geometry { geometry.wires[edge.id] = sampled() }
        let ends = [edge.source, edge.target.node].compactMap { $0 }
        guard let label else { return (wireLayer, wirePath(), "", ends) }
        let samples = sampled()
        let lengths = zip(samples, samples.dropFirst()).map { hypot($1.x-$0.x, $1.y-$0.y) }
        var remaining = lengths.reduce(0,+)/2
        var i = 0
        while i < lengths.count-1 && remaining > lengths[i] {
            remaining -= lengths[i]
            i += 1
        }
        let a = samples[i], b = samples[i+1], fraction = lengths[i] == 0 ? 0 : remaining/lengths[i]
        var center = Point(x: a.x+(b.x-a.x)*fraction, y: a.y+(b.y-a.y)*fraction)
        var angle = atan2(b.y-a.y,b.x-a.x) * 180 / Double.pi
        var labelSpan = lengths.reduce(0, +)
        if edge.type == .wavy || edge.type == .lightning, custom == nil {
            // Hullámvonal és Zigzag: a felirat a hullám nélküli, egyenes vonalhoz igazodik (a két vég közti szakasz közepén, annak
            // irányában és hosszával), nem a hullám helyi ívéhez (geometry.js measure).
            center = Point(x: (beginning.x + ending.x) / 2, y: (beginning.y + ending.y) / 2)
            angle = atan2(ending.y - beginning.y, ending.x - beginning.x) * 180 / Double.pi
            labelSpan = hypot(ending.x - beginning.x, ending.y - beginning.y)
        }
        if ortho != nil {
            // Circuit vonal: a felirat a leghosszabb egyenes szakasz közepén áll, annak irányában (geometry.js measure);
            // köteg tagjánál csak az elágazás utáni részen (labelStretch).
            let split = anchored ? nil : forks[edge.id].flatMap { points in bundles[edge.id].map { (points, $0.atSource) } }
            // A hidak a szakaszt kettévágják: a felirat a leghosszabb hídmentes darabra kerül (labelPiece).
            let stretch = split.map { labelStretch(vertices, forks: $0.0, atSource: $0.1) } ?? vertices
            let piece = labelPiece(stretch, hops: jumps, radius: hopRadius(edge.lineWidth))
            labelSpan = piece.length
            let p = piece.p, q = piece.q
            center = Point(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
            angle = atan2(q.y - p.y, q.x - p.x) * 180 / Double.pi
        }
        if angle > 90 { angle -= 180 }
        if angle < -90 { angle += 180 }
        // A felirat elrendezése (geometry.js wireLabelLayout; egyezniük kell): sima, többsoros szöveg, középre igazítva. A
        // vonal fölött a vonal irányába forgatva (sor ≤ a vonal 90%-a), a vonalban forgatva, kivágással (sor ≤ 80%), vízszintesen
        // a vonal közepén, téglalap alakú kivágással (csak a `\n` tör).
        // A felirat a vonal saját vastagságával nő (a pontozott vonal kétszeres rajzvastagsága nélkül), korláttal (geometry.js
        // edgePaint labelSize; egyezniük kell).
        let fontSize = min(22, 12 + edge.strokeWidth)
        let lineHeight = fontSize * wireLabelLineHeight
        let pathLength = labelSpan
        func widest(_ rows: [String]) -> Double { rows.map { textWidth($0, size: fontSize) }.max() ?? 0 }
        func centred(_ rows: [String]) -> [Double] { rows.indices.map { (Double($0) - Double(rows.count - 1) / 2) * lineHeight } }
        let reach = (vertices.map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 0) + 40 + 2 * lineWidth
        let flat = edge.labelFlat == true
        let radians = (flat ? 0 : angle) * Double.pi / 180
        let cosine = cos(radians), sine = sin(radians)
        let transform = flat ? "translate(\(pair(center)))" : "translate(\(pair(center))) rotate(\(number(angle)))"
        func alongLabel(_ point: Point) -> Double {
            abs((point.x - center.x) * cosine + (point.y - center.y) * sine)
        }
        func clearance(_ half: Double) -> Double {
            samples.reduce(0.0) { offset, point in
                let x = point.x - center.x, y = point.y - center.y
                return abs(x * cosine + y * sine) <= half ? min(offset, y * cosine - x * sine) : offset
            }
        }
        var rows: [String], baselines: [Double], clip: String?
        let room = min(alongLabel(beginning), alongLabel(ending)), gapPadding = min(8, max(2, room / 5))
        if flat {
            rows = wrapWireLabel(label, fontSize: fontSize, maxWidth: 0)
            let hx = widest(rows) / 2 + 6, hy = Double(rows.count) * lineHeight / 2 + 3, extent = reach + hx + hy
            clip = "M \(number(-extent)) \(number(-extent)) H \(number(extent)) V \(number(extent)) H \(number(-extent)) Z M \(number(-hx)) \(number(-hy)) H \(number(hx)) V \(number(hy)) H \(number(-hx)) Z"
            baselines = centred(rows).map { $0 + wireLabelMiddle * fontSize }
        } else if inlineLabel {
            // A vonalban kért felirat mindig a vonal síkjában marad (rövid vonalon is).
            rows = wrapWireLabel(label, fontSize: fontSize, maxWidth: 0.8 * pathLength)
            let gap = number(widest(rows) / 2 + gapPadding), extent = number(reach)
            clip = "M -\(extent) -\(extent) H -\(gap) V \(extent) H -\(extent) Z M \(gap) -\(extent) H \(extent) V \(extent) H \(gap) Z"
            baselines = centred(rows).map { $0 + wireLabelMiddle * fontSize }
        } else {
            // A vonal fölött: az utolsó sor alapvonala a vonal fölött, a többi fölötte.
            rows = wrapWireLabel(label, fontSize: fontSize, maxWidth: 0.9 * pathLength)
            let base = clearance(widest(rows) / 2) - lineWidth / 2 - 10 - (fontSize - 14) / 4
            baselines = rows.indices.map { base - Double(rows.count - 1 - $0) * lineHeight }
            clip = nil
        }
        let hasGap = clip != nil
        if let clip {
            definitions.append("<clipPath id=\"\(gapID)\"><path d=\"\(clip)\" transform=\"\(transform)\" clip-rule=\"evenodd\"/></clipPath>")
        }
        // A vonalban és vízszintesen álló felirat alapvonala számolt (a nagybetű közepe a vonalon, `wireLabelMiddle`), nem
        // `dominant-baseline: central`: a Safari és a librsvg a tspan-re nem örökíti (geometry.js wireLabelLayout).
        let lifted = hasGap ? wireLabelMiddle * fontSize : 0
        let half = widest(rows) / 2, middle = ((baselines.first ?? 0) + (baselines.last ?? 0)) / 2 - lifted
        if let geometry {
            // A felirat befoglaló négyszöge: középre zárt sorok; `central` jelzésnél az alapvonal a sor közepe.
            let top = (baselines.first ?? 0) - lifted - (hasGap ? lineHeight / 2 : fontSize * 0.8)
            let bottom = (baselines.last ?? 0) - lifted + (hasGap ? lineHeight / 2 : fontSize * 0.25)
            geometry.wireLabels[edge.id] = [(-half, top), (half, top), (half, bottom), (-half, bottom)].map { x, y in
                Point(x: center.x + x * cosine - y * sine, y: center.y + x * sine + y * cosine)
            }
        }
        let padding = max(28, fontSize + 12) + Double(rows.count - 1) * lineHeight / 2
        include(center.x - sine * middle, center.y + cosine * middle, abs(cosine) * half + abs(sine) * padding + padding, abs(sine) * half + abs(cosine) * padding + padding)
        let spans = zip(rows, baselines).map { "<tspan x=\"0\" y=\"\(number($0.1))\">\(escaped($0.0))</tspan>" }.joined()
        return (wireLayer, wirePath(gap: hasGap), """
            <text class="wire-label" transform="\(transform)" font-family="system-ui, sans-serif" font-size="\(number(fontSize))" font-weight="400" text-anchor="middle" stroke="none" fill="\(color)">\(spans)</text>
            """, ends)
    }
    let base = assetBase ?? ""
    let project = base.split(separator: "/").first.flatMap { $0.removingPercentEncoding }
    let path = (linkBase.map { "/" + $0 } ?? assetBase).flatMap { base in
        try? WorksheetPath(base.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) })
    }
    /// A link célja (href) és előnézete: .web mappánál a prezentáció, munkalapnál a céllap képe.
    func target(_ link: NodeLink) -> (href: String, preview: String?)? {
        switch link.kind {
        case .web:
            guard let project, let url = link.webReference?.url(in: project) else { return nil }
            return (url, url + "_tn-preview")
        case .sheet:
            guard let path, let sheet = link.worksheetLink, let href = sheet.destination(from: path) else { return nil }
            return (href, "/api/thumbnail" + (sheet.targetPath(from: path).map { "/" + $0.url } ?? ""))
        case .url:
            guard let path, let href = link.worksheetLink?.destination(from: path) else { return nil }
            return (href, "/api/link-preview?url=" + encodeQuery(link.target))
        }
    }
    // A doboz kész rajza a darab-gyorsítótárból: a kulcs a rajzot befolyásoló minden adat (a doboz, a téma, a fájl- és
    // adatforrás-szöveg, a címek alapja, a lap sötétsége, a konténerség és a nyugalmi kép változata).
    let dark = darkBackground(board)
    let renderContext = [siteHost ?? "", assetBase ?? "\u{1}", linkBase ?? "\u{1}", dark ? "d" : "l",
                         StaticRest.scrollbars ? "s" : "", StaticRest.contentOnly ? "c" : ""].joined(separator: "|")
    func render(_ drawing: IdeaDrawing) -> String {
        let node = drawing.node
        let text = node.file != nil && (node.isTextFile || node.root == "audio") ? fileText(node) : nil
        let chart = node.type == "chart" ? chartSources[node.id] : nil
        let chartText = chart.flatMap(fileText)
        // Az automatikus címkéjű csomópont rajza a szomszédai helyétől is függ: nem a gyorsítótárból (olcsó rajz).
        if node.isJunction, node.labelAuto == true { return renderFresh(drawing, text: nil, chartText: nil) }
        return fragments.markup(drawing.node, context: renderContext, graphics: graphics, obstacles: obstacles[node.id] ?? [], markdownSource: markdownSource,
                                hasChildren: containers.contains(node.id), text: text, chart: chart, chartText: chartText) {
            renderFresh(drawing, text: text, chartText: chartText)
        }
    }
    func junctionDirections(_ node: Idea) -> [Point] { ThinkRender.junctionDirections(node, in: board) }
    func renderFresh(_ drawing: IdeaDrawing, text: String?, chartText: String?) -> String {
        let node = drawing.node
        let destination = node.link.flatMap(target)
        let graphic: String
        if let file = node.file {
            graphic = fileBox(node, file: file, base: base, exported: assetBase != nil, text: text, graphics: graphics, darkPage: dark)
        } else if node.type == "chart" {
            graphic = chartBox(node, source: chartSources[node.id], sourceText: chartText, graphics: graphics)
        } else {
            // YouTube-videóra mutató külső link: a lap mappájában tárolt bélyegkép, rajta lejátszás jel (YouTube.swift).
            let video = node.link?.kind == .url ? node.link.flatMap { YouTube.videoID($0.target) } : nil
            // .web doboz pillanatképe (a lap mappájában) megelőzi a .web mappa saját képét (docs/web-elo-ablak-plan.md 5.7).
            // Készített kép híján a kézzel feltöltött tartalékkép (`webManual`).
            // Kép mód: a teljes oldal képe, a tetejétől (a görgetés helye a rajzban nem érvényesül).
            let plain = node.webView != "live" ? node.webPlain.map { "/api/web-snapshot" + base + "?id=" + encodeQuery(node.id) + "&kind=plain&v=" + $0 } : nil
            let snapshot = node.link?.kind != .web ? nil : plain ?? node.webSnapshot.map { "/api/web-snapshot" + base + "?id=" + encodeQuery(node.id) + "&v=" + $0 }
                ?? node.webManual.map { "/api/web-snapshot" + base + "?id=" + encodeQuery(node.id) + "&kind=manual&v=" + $0 }
            let preview = video.map { YouTube.thumbURL(base: base, id: $0, width: node.width, height: node.height) } ?? snapshot ?? destination?.preview
            graphic = nodeSVG(drawing, siteHost: siteHost, graphics: graphics, preview: node.fillsWithPreview ? preview : nil,
                              video: video != nil && node.fillsWithPreview,
                              labelDirections: node.isJunction && node.labelAuto == true ? junctionDirections(node) : [])
        }
        let classes = nodeClasses(node, hasChildren: containers.contains(node.id))
        // Önálló SVG: a külső link kattintható (új lapon nyílik); a belső címek a fájlon kívül nem élnének.
        if node.link?.kind == .url, case .website(let href)? = node.link?.worksheetLink {
            return "<a href=\"\(escaped(href))\" target=\"_blank\" rel=\"noopener noreferrer\" class=\"\(classes)\">\(graphic)</a>"
        }
        return "<g class=\"\(classes)\">\(graphic)</g>"
    }
    let wiresByLayer = Dictionary(grouping: edges, by: \.layer)
    // Egy vonalréteg: előbb a vonalak, utánuk a feliratuk (más vonal nem takarja ki a feliratot; editor.js WireLayer).
    func layerMarkup(_ index: Int) -> [String] {
        let list = wiresByLayer[index, default: []]
        return list.map(\.markup) + list.map(\.label).filter { !$0.isEmpty }
    }
    var scene: [String] = []
    // A csomópontok (pötty és címke) a vonalaik fölött, a dobozok alatt (editor.js junctionPlacement): a hozzájuk kötött
    // vonalak legfelső rétege után, de legalább a konténereik után, a következő doboz előtt.
    var junctionSlot: [String: Int] = [:]
    for drawing in ordered where drawing.node.isJunction { junctionSlot[drawing.node.id] = (ancestorReach[drawing.node.id] ?? -1) + 1 }
    for wire in edges {
        let position = wire.layer == anchoredWireLayer ? elevatedStart : wire.layer
        for id in wire.ends { if let slot = junctionSlot[id], position > slot { junctionSlot[id] = position } }
    }
    var junctions: [Int: [String]] = [:]
    for drawing in ordered where drawing.node.isJunction { junctions[junctionSlot[drawing.node.id] ?? 0, default: []].append(render(drawing)) }
    // A Kiemeltek előtti helyen a horgonyos réteg az ott álló többi vonal után jön.
    func wires(_ index: Int) {
        scene.append(contentsOf: layerMarkup(index))
        if index == elevatedStart { scene.append(contentsOf: layerMarkup(anchoredWireLayer)) }
    }
    for (index, drawing) in ordered.enumerated() {
        wires(index)
        scene.append(contentsOf: junctions[index, default: []])
        if !drawing.node.isJunction { scene.append(render(drawing)) }
    }
    wires(ordered.count)
    scene.append(contentsOf: junctions[ordered.count, default: []])
    if bounds.minX > bounds.maxX { bounds = (-360, -240, 360, 240) }
    // Legalább 720 × 480-as kép, a tartalom közepére igazítva.
    let centerX = (bounds.minX + bounds.maxX) / 2, centerY = (bounds.minY + bounds.maxY) / 2
    // Megadott keretnél (egy doboz önálló rajza) a kép területe a keret.
    var spanX = frame?.width ?? max(720, bounds.maxX - bounds.minX), spanY = frame?.height ?? max(480, bounds.maxY - bounds.minY)
    // Megadott arány (előnézet): a rövidebb irány bővül, a tartalom középen marad.
    if frame == nil, let aspect, aspect > 0 {
        if spanX / spanY < aspect { spanX = spanY * aspect } else { spanY = spanX / aspect }
    }
    let originX = frame?.x ?? centerX - spanX / 2, originY = frame?.y ?? centerY - spanY / 2
    let width = number(spanX)
    let height = number(spanY)
    let step = board.gridSpacing ?? 32
    let liquid = graphics?.effects == "liquid"
    let glass = graphics?.glass == true
    let grid: String
    // `showGrid: false` (előnézeti képek, bélyegképek): nincs háttérrács – kis képen csak zaj, és a kép rajzolását lassítja.
    switch showGrid ? graphics?.grid : "none" {
    case "drafting":
        let size = number(step * 5)
        func gridLine(_ index: Int) -> String {
            let at = number((Double(index) + 0.5) * step)
            return "M0 \(at) H\(size) M\(at) 0 V\(size)"
        }
        grid = """
            <pattern id="draft-grid" x="\(number(-step / 2))" y="\(number(-step / 2))" width="\(size)" height="\(size)" patternUnits="userSpaceOnUse">
              <path d="\((1...4).map(gridLine).joined(separator: " "))" stroke="#789bb0" stroke-opacity=".08" fill="none"/>
              <path d="\(gridLine(0))" stroke="#789bb0" stroke-opacity=".22" fill="none"/>
            </pattern>
            """
    case "lines":
        let size = number(step)
        grid = """
            <pattern id="draft-grid" width="\(size)" height="\(size)" patternUnits="userSpaceOnUse"><path d="M \(size) 0 H 0 V \(size)" stroke="#789BB0" stroke-opacity=".22" fill="none"/></pattern>
            """
    case _ where glass && showGrid:
        let halfStep = number(step / 2)
        let size = number(step)
        grid = """
            <pattern id="draft-grid" x="-\(halfStep)" y="-\(halfStep)" width="\(size)" height="\(size)" patternUnits="userSpaceOnUse">
              <circle cx="\(halfStep)" cy="\(halfStep)" r="1" fill="#a397bf" fill-opacity=".24"/>
            </pattern>
            """
    default:
        grid = ""
    }
    let glassDefinitions = liquid ? liquidDefinitions(board) : glass ? """
        <linearGradient id="glass-rim" x2="25%" y2="100%">
          <stop offset="0%" stop-color="#f4eeff" stop-opacity=".93"/>
          <stop offset="40%" stop-color="#b39bd8" stop-opacity=".72"/>
          <stop offset="76%" stop-color="#6e5a98" stop-opacity=".62"/>
          <stop offset="100%" stop-color="#ab91df" stop-opacity=".78"/>
        </linearGradient>
        <linearGradient id="glass-sheen" x2="0%" y2="100%">
          <stop offset="0%" stop-color="#fff" stop-opacity=".30"/>
          <stop offset="34%" stop-color="#fff" stop-opacity=".08"/>
          <stop offset="58%" stop-color="#fff" stop-opacity="0"/>
          <stop offset="100%" stop-color="#a58ade" stop-opacity=".17"/>
        </linearGradient>
        """ : ""
    func backdrop(_ fill: String) -> String {
        "<rect x=\"\(number(originX))\" y=\"\(number(originY))\" width=\"\(width)\" height=\"\(height)\" fill=\"\(fill)\"/>"
    }
    // Önálló SVG (letöltés, előnézeti kép): nincs mellette stíluslap, ezért a színezett kódfájlok színszabályai és a
    // kód alapformája (egyenközű betű, tördelés) beágyazva kerülnek a fájlba. A megtekintő oldalon az app.css adja.
    // Önálló SVG-ben a füzetlap sorvonalai (app.css .paper-notebook) is beágyazva.
    // A vászon háttere (szín és textúra). Vászonszínű dobozok textúrás vásznon: a háttér mintaként, a doboz helyéhez igazítva.
    let canvasArt = backdrop(escaped(board.backgroundColor))
        + (graphics?.textures?.canvas != nil ? backdrop("url(#worksheet-texture)") : "")
        + (liquid ? liquidAurora(originX: originX, originY: originY, width: spanX, height: spanY) : "")
    let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" class="canvas passive-canvas"\(liquid ? " data-effects=\"liquid\" style=\"--fx-accent: \(liquidAccent(board, 4))\"" : "") role="img" aria-label="\(escaped(board.title))" width="\(width)" height="\(height)" viewBox="\(number(originX)) \(number(originY)) \(width) \(height)">
          <title>\(escaped(board.title))</title>
          <defs>\(textureDefinitions(graphics, dark: darkBackground(board)))\(definitions.joined())\(grid)\(glassDefinitions)</defs>
          \(frame == nil ? canvasArt : "")
          \(grid.isEmpty || frame != nil ? "" : backdrop("url(#draft-grid)"))
          \(scene.joined(separator: "\n"))
        </svg>
        """
    return svg
}

package func worksheetMarkdown(_ worksheet: Worksheet) -> String {
    func inline(_ text: String) -> String {
        let syntax = "\\`*_{}[]<>()#+-.!|"
        return text.map { syntax.contains($0) ? "\\" + String($0) : String($0) }.joined()
    }
    var sections = ["# \(inline(worksheet.title))\n"]
    if let text = worksheet.text, !text.isEmpty { sections.append(text) }
    for node in worksheet.nodes where !node.isJunction {
        if node.file != nil {
            sections.append("## \(inline(node.name))\n")
            if !node.text.isEmpty { sections.append(node.text) }
        } else if !node.text.isEmpty {
            sections.append(node.text)
        }
    }
    if !worksheet.edges.isEmpty {
        sections.append("## Kapcsolatok\n")
        let names = Dictionary(uniqueKeysWithValues: worksheet.nodes.map { ($0.id, inline($0.name)) })
        func endpoint(_ endpoint: ConnectionTarget) -> String {
            // Horgonyos vég (élő .web doboz eleme): a doboz neve után a választó.
            if let id = endpoint.node, let name = names[id] {
                let place = endpoint.at.map { $0.map { String(Int(($0 * 100).rounded())) + "%" }.joined(separator: " · ") }
                let selector = endpoint.anchor.map { "`" + $0.replacingOccurrences(of: "`", with: "'") + "`" }
                let parts = [selector, place].compactMap { $0 }
                return parts.isEmpty ? name : name + " › " + parts.joined(separator: " · ")
            }
            return endpoint.point.map { "(\(number($0.x)), \(number($0.y)))" } ?? ""
        }
        for edge in worksheet.edges {
            let description = edge.label.flatMap { $0.isEmpty ? nil : inline($0) } ?? edge.type.label
            let arrow = edge.hasStartArrow ? (edge.hasEndArrow ? "↔" : "←") : (edge.hasEndArrow ? "→" : "—")
            sections.append("- \(endpoint(edge.origin)) \(arrow) \(endpoint(edge.target)) · \(description)")
        }
    }
    return sections.joined(separator: "\n\n") + "\n"
}


/// Darab-gyorsítótár (docs/export-darabokbol-plan.md): a dobozok elrendezése (`ideaDrawing`) és kész rajza (`render`) a
/// letöltött SVG, az előnézet és a nyugalmi kép között közösen. A változatlan doboz nem rajzolódik újra; a vonalak, a
/// sorrend és a keret minden kérésnél frissen készül. A találat a bemenetek egyezésén múlik (a tárolt doboz `==` az
/// újjal, a téma, a szövegek és a környezet), így elavult rajz nem kerülhet ki. Folyamatonként egy, zárral védve; a
/// méret a rajzok összhossza szerint korlátozott (64 MB, a legrégebben használtak mennek ki).
package final class FragmentCache: @unchecked Sendable {
    package static let shared = FragmentCache()
    private struct DrawingEntry {
        let node: Idea, graphics: VisualTheme.Graphics?, obstacles: [TextObstacle], markdownSource: Bool
        let drawing: IdeaDrawing
        var used: UInt64
    }
    private struct MarkupEntry {
        let node: Idea, context: String, graphics: VisualTheme.Graphics?, obstacles: [TextObstacle], markdownSource: Bool, hasChildren: Bool
        let text: String?, chart: Idea?, chartText: String?
        let markup: String
        var used: UInt64
    }
    private let lock = NSLock()
    private var drawings: [String: DrawingEntry] = [:]
    private var markups: [String: MarkupEntry] = [:]
    private var clock: UInt64 = 0
    private var bytes = 0
    private let limit = 64 << 20
    package private(set) var hits = 0, misses = 0

    fileprivate func drawing(_ node: Idea, graphics: VisualTheme.Graphics?, obstacles: [TextObstacle], markdownSource: Bool,
                             make: () -> IdeaDrawing) -> IdeaDrawing {
        let key = node.id
        lock.lock()
        clock += 1
        if var entry = drawings[key], entry.node == node, entry.markdownSource == markdownSource, entry.obstacles == obstacles,
           entry.graphics == graphics {
            entry.used = clock
            drawings[key] = entry
            lock.unlock()
            return entry.drawing
        }
        lock.unlock()
        let made = make()
        lock.lock()
        clock += 1
        if drawings[key] == nil, drawings.count >= 20_000 { drawings.removeAll(keepingCapacity: true) }
        drawings[key] = DrawingEntry(node: node, graphics: graphics, obstacles: obstacles, markdownSource: markdownSource, drawing: made, used: clock)
        lock.unlock()
        return made
    }

    fileprivate func markup(_ node: Idea, context: String, graphics: VisualTheme.Graphics?, obstacles: [TextObstacle], markdownSource: Bool, hasChildren: Bool,
                            text: String?, chart: Idea?, chartText: String?, make: () -> String) -> String {
        // Egy dobozhoz változatonként (letöltés, előnézet, nyugalmi kép) külön rajz.
        let key = context + "|" + node.id
        lock.lock()
        clock += 1
        if var entry = markups[key], entry.node == node, entry.hasChildren == hasChildren, entry.markdownSource == markdownSource,
           entry.obstacles == obstacles, entry.graphics == graphics, entry.text == text, entry.chart == chart, entry.chartText == chartText {
            entry.used = clock
            markups[key] = entry
            hits += 1
            lock.unlock()
            return entry.markup
        }
        misses += 1
        lock.unlock()
        let made = make()
        lock.lock()
        clock += 1
        if let old = markups[key] { bytes -= old.markup.utf8.count }
        markups[key] = MarkupEntry(node: node, context: context, graphics: graphics, obstacles: obstacles, markdownSource: markdownSource, hasChildren: hasChildren,
                                   text: text, chart: chart, chartText: chartText, markup: made, used: clock)
        bytes += made.utf8.count
        if bytes > limit { evict() }
        lock.unlock()
        return made
    }

    /// A legrégebben használt rajzok törlése, amíg a méret a korlát háromnegyede alá nem csökken (zárral hívva).
    private func evict() {
        for (key, entry) in markups.sorted(by: { $0.value.used < $1.value.used }) {
            if bytes <= limit * 3 / 4 { break }
            bytes -= entry.markup.utf8.count
            markups[key] = nil
        }
    }

    package func clear() {
        lock.lock(); defer { lock.unlock() }
        drawings.removeAll(); markups.removeAll(); bytes = 0
    }
}
