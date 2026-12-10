import Foundation
import ThinkRender

// A lap gyors ellenőrzése kép nélkül (`check_sheet`, és az író eszközök `issues` mezője; docs/mcp-kozponti-vegpont-plan.md
// 3.1): a lap geometriájából számolt hibalista JSON-ban. Pár száz token, pontos, közvetlenül javítható: olcsóbb és
// biztosabb, mint a kép (a kis átfedést a képből az AI nem látja biztosan).
//
// Közelítések: a vonal a két végpont doboza közti egyenes (a görbe vonal ettől eltérhet); a felirat a vonal közepén
// ül; a szöveg magasságát a szerkesztő betűszélességeivel becsüljük (a Markdown jelek nélkül).
enum SheetCheck {
    /// Egy téglalap (bal, felső, jobb, alsó).
    struct Rect {
        var left, top, right, bottom: Double
        init(_ node: Idea) {
            left = node.position.x - node.width / 2; right = node.position.x + node.width / 2
            top = node.position.y - node.height / 2; bottom = node.position.y + node.height / 2
        }
        init(centre: Point, width: Double, height: Double) {
            left = centre.x - width / 2; right = centre.x + width / 2; top = centre.y - height / 2; bottom = centre.y + height / 2
        }
        func inset(_ by: Double) -> Rect { var copy = self; copy.left += by; copy.top += by; copy.right -= by; copy.bottom -= by; return copy }
        func overlap(_ other: Rect) -> Double {
            max(0, min(right, other.right) - max(left, other.left)) * max(0, min(bottom, other.bottom) - max(top, other.top))
        }
        func contains(_ other: Rect, slack: Double = 0.5) -> Bool {
            other.left >= left - slack && other.right <= right + slack && other.top >= top - slack && other.bottom <= bottom + slack
        }
        func contains(_ point: Point) -> Bool { point.x > left && point.x < right && point.y > top && point.y < bottom }
    }

    /// Az ellenőrzés eredménye: a hibák (legfeljebb `limit`), a vonalkeresztezések száma és a hibák teljes száma.
    struct Report {
        var issues: [[String: Any]]
        var crossings: Int
        var total: Int
        var json: [String: Any] {
            var out: [String: Any] = ["issues": issues, "crossings": crossings, "ok": total == 0]
            if total > issues.count { out["more_issues"] = total - issues.count }
            return out
        }
    }

    /// - `only`: csak ezeket a dobozokat / vonalakat érintő hibák (az író eszközök válaszához); nil: mind.
    static func run(_ sheet: Worksheet, only: Set<String>? = nil, limit: Int = 60) -> Report {
        let nodes = sheet.nodes
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var issues: [[String: Any]] = []
        func wanted(_ ids: [String]) -> Bool { only.map { set in ids.contains(where: set.contains) } ?? true }
        func ancestors(_ id: String) -> Set<String> {
            var seen = Set<String>(), current = byID[id]?.parent
            while let next = current, !seen.contains(next) { seen.insert(next); current = byID[next]?.parent }
            return seen
        }
        let lineage = Dictionary(nodes.map { ($0.id, ancestors($0.id)) }, uniquingKeysWith: { first, _ in first })
        func related(_ a: String, _ b: String) -> Bool { lineage[a]?.contains(b) == true || lineage[b]?.contains(a) == true }
        let boxes = nodes.filter { !$0.isJunction }
        let rects = Dictionary(boxes.map { ($0.id, Rect($0)) }, uniquingKeysWith: { first, _ in first })

        // Egymást fedő dobozok (a konténer és a benne lévő doboz nem számít).
        for (i, a) in boxes.enumerated() {
            for b in boxes[(i + 1)...] where !related(a.id, b.id) && wanted([a.id, b.id]) {
                let area = rects[a.id]!.inset(0.5).overlap(rects[b.id]!.inset(0.5))
                if area >= 1 { issues.append(["problem": "overlap", "boxes": [a.id, b.id], "area": area.rounded()]) }
            }
        }
        // Konténerből kilógó doboz.
        for node in nodes {
            guard let parent = node.parent, let outer = rects[parent], wanted([node.id, parent]) else { continue }
            let inner = node.isJunction ? Rect(centre: node.position, width: 1, height: 1) : rects[node.id]!
            if !outer.contains(inner) { issues.append(["problem": "outside_container", "box": node.id, "container": parent]) }
        }
        // Kilógó szöveg: sima doboz, a becsült szövegmagasság a dobozénál nagyobb.
        for node in boxes where node.isBox && !node.text.isEmpty && wanted([node.id]) {
            let needed = textHeight(node.text, width: node.width, font: node.fontSize, bold: node.bold == true, shaped: ![.rounded, .rectangle, .chamfered, .cutCorner, .capsule].contains(node.shape))
            if needed > node.height + 6 { issues.append(["problem": "text_overflow", "box": node.id, "height": node.height, "needed_height": needed]) }
        }
        // Vonalak: a két doboz közti egyenes szakasz (a dobozok szélétől).
        var segments: [(id: String, from: String, to: String, a: Point, b: Point)] = []
        for edge in sheet.edges {
            guard let source = edge.source.flatMap({ byID[$0] }), let target = edge.target.node.flatMap({ byID[$0] }) else { continue }
            let a = border(of: source, towards: target.position), b = border(of: target, towards: source.position)
            segments.append((edge.id, source.id, target.id, a, b))
        }
        // Dobozon átfutó vonal (a két végpont dobozán és azok konténerein kívül).
        for segment in segments {
            for box in boxes where box.id != segment.from && box.id != segment.to && !related(box.id, segment.from) && !related(box.id, segment.to) {
                guard wanted([segment.id, box.id, segment.from, segment.to]), crosses(segment.a, segment.b, rects[box.id]!.inset(3)) else { continue }
                issues.append(["problem": "line_through_box", "line": segment.id, "box": box.id])
            }
        }
        // Vonalkeresztezések (a közös végpontú vonalak nem keresztezik egymást).
        var crossings = 0
        for (i, s) in segments.enumerated() {
            for t in segments[(i + 1)...] where Set([s.from, s.to]).isDisjoint(with: [t.from, t.to]) {
                if intersect(s.a, s.b, t.a, t.b) {
                    crossings += 1
                    if only != nil, wanted([s.id, t.id]) { issues.append(["problem": "crossing", "lines": [s.id, t.id]]) }
                }
            }
        }
        // Egymásra lógó vonalfeliratok, és dobozra lógó felirat.
        let labels: [(id: String, rect: Rect, ends: Set<String>)] = sheet.edges.compactMap { edge in
            guard let text = edge.label, !text.isEmpty, let segment = segments.first(where: { $0.id == edge.id }) else { return nil }
            let width = min(240, sansWidth(text, size: 13, weight: 400) + 10)
            let rows = max(1, (sansWidth(text, size: 13, weight: 400) + 10) / 240).rounded(.up)
            let centre = Point(x: (segment.a.x + segment.b.x) / 2, y: (segment.a.y + segment.b.y) / 2)
            return (edge.id, Rect(centre: centre, width: width, height: 18 * rows), [segment.from, segment.to])
        }
        for (i, a) in labels.enumerated() {
            for b in labels[(i + 1)...] where wanted([a.id, b.id]) && a.rect.overlap(b.rect) >= 4 {
                issues.append(["problem": "label_overlap", "lines": [a.id, b.id]])
            }
            for box in boxes where !a.ends.contains(box.id) && !a.ends.contains(where: { related($0, box.id) }) && wanted([a.id, box.id]) {
                if a.rect.overlap(rects[box.id]!.inset(2)) >= 4 { issues.append(["problem": "label_on_box", "line": a.id, "box": box.id]) }
            }
        }
        // Elszigetelt doboz: van vonal a lapon, de ehhez a dobozhoz egy sem fut, és nincs konténerben, és nem konténer.
        if !sheet.edges.isEmpty {
            var linked = Set<String>()
            for edge in sheet.edges { if let s = edge.source { linked.insert(s) }; if let t = edge.target.node { linked.insert(t) } }
            let containers = Set(nodes.compactMap(\.parent))
            let lonely = boxes.filter { !linked.contains($0.id) && $0.parent == nil && !containers.contains($0.id) && wanted([$0.id]) }.map(\.id)
            if !lonely.isEmpty { issues.append(["problem": "isolated", "boxes": Array(lonely.prefix(30))]) }
        }
        return Report(issues: Array(issues.prefix(limit)), crossings: crossings, total: issues.count)
    }

    /// A szöveg becsült magassága adott dobozszélességnél (a doboz belső margójával együtt).
    static func textHeight(_ text: String, width: Double, font base: Double, bold: Bool, shaped: Bool) -> Double {
        let inner = max(20, (shaped ? width / 1.35 : width) - 32)
        var height = 0.0
        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            var scale = 1.0, weight = bold ? 600 : 400
            if line.hasPrefix("#") {
                let level = line.prefix { $0 == "#" }.count
                scale = level == 1 ? 1.5 : level == 2 ? 1.3 : 1.15; weight = 600
                line = String(line.drop { $0 == "#" || $0 == " " })
            }
            line = line.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            line = line.replacingOccurrences(of: #"[*_`~]"#, with: "", options: .regularExpression)
            let font = base * scale
            let space = sansWidth(" ", size: font, weight: weight)
            var rows = 1, row = 0.0
            for word in line.split(separator: " ") {
                let w = sansWidth(String(word), size: font, weight: weight)
                if row > 0, row + space + w > inner { rows += Int((w / inner).rounded(.down)) + 1; row = w.truncatingRemainder(dividingBy: inner) }
                else if row == 0, w > inner { rows += Int((w / inner).rounded(.down)); row = w.truncatingRemainder(dividingBy: inner) }
                else { row += (row > 0 ? space : 0) + w }
            }
            height += Double(rows) * font * 1.3
        }
        let total = height + 20
        return (shaped ? total * 1.4 : total).rounded(.up)
    }

    /// A doboz szélének pontja a középpontjából egy másik pont felé (téglalappal közelítve).
    static func border(of node: Idea, towards point: Point) -> Point {
        let dx = point.x - node.position.x, dy = point.y - node.position.y
        guard !node.isJunction, dx != 0 || dy != 0 else { return node.position }
        let scale = min(abs(dx) > 0 ? (node.width / 2) / abs(dx) : .infinity, abs(dy) > 0 ? (node.height / 2) / abs(dy) : .infinity)
        guard scale < 1 else { return node.position }
        return Point(x: node.position.x + dx * scale, y: node.position.y + dy * scale)
    }

    /// Átmegy-e a szakasz a téglalapon (belép a belsejébe).
    static func crosses(_ a: Point, _ b: Point, _ rect: Rect) -> Bool {
        guard rect.right > rect.left, rect.bottom > rect.top else { return false }
        if rect.contains(a) || rect.contains(b) { return true }
        let corners = [Point(x: rect.left, y: rect.top), Point(x: rect.right, y: rect.top), Point(x: rect.right, y: rect.bottom), Point(x: rect.left, y: rect.bottom)]
        return (0..<4).contains { intersect(a, b, corners[$0], corners[($0 + 1) % 4]) }
    }

    /// Két szakasz valódi metszése (érintés és közös végpont nem számít).
    static func intersect(_ p1: Point, _ p2: Point, _ p3: Point, _ p4: Point) -> Bool {
        func cross(_ o: Point, _ a: Point, _ b: Point) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        let d1 = cross(p3, p4, p1), d2 = cross(p3, p4, p2), d3 = cross(p1, p2, p3), d4 = cross(p1, p2, p4)
        return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
    }
}
