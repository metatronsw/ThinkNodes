import Foundation
import ThinkCore
import ThinkRender

// A lap gyors ellenőrzése kép nélkül (`check_sheet`, és az író eszközök `issues` mezője; docs/mcp-kozponti-vegpont-plan.md
// 3.1): a lap geometriájából számolt hibalista JSON-ban. Pár száz token, pontos, közvetlenül javítható: olcsóbb és
// biztosabb, mint a kép (a kis átfedést a képből az AI nem látja biztosan).
//
// A vonalak útját és a feliratok helyét a rajzoló adja (DrawnGeometry): pontosan az, ami a képen látszik. A doboz neve
// és megjegyzése (occupiedTextBoxes: a fájl- és előnézetes doboz alatti megjegyzéssel), a csomópont címkéje (junctionLabelCorners) is a rajzoló mértana. Közelítés: a
// görbéket mintavételezve, a szöveg magasságát a szerkesztő betűszélességeivel becsüljük.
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
        init(left: Double, top: Double, right: Double, bottom: Double) { self.left = left; self.top = top; self.right = right; self.bottom = bottom }
        /// A pontok befoglaló téglalapja.
        init(_ points: [Point]) {
            left = points.map(\.x).min() ?? 0; right = points.map(\.x).max() ?? 0
            top = points.map(\.y).min() ?? 0; bottom = points.map(\.y).max() ?? 0
        }
        /// A négy sarok (az óramutató járásával; a képernyő tengelyeivel).
        var corners: [Point] { [Point(x: left, y: top), Point(x: right, y: top), Point(x: right, y: bottom), Point(x: left, y: bottom)] }
        /// `touching`: az érintkezés (nulla területű közös rész) is számít (befoglaló téglalapok előszűrése).
        func overlap(_ other: Rect, touching: Bool) -> Bool {
            min(right, other.right) >= max(left, other.left) && min(bottom, other.bottom) >= max(top, other.top)
        }
        func expanded(_ by: Double) -> Rect { inset(-by) }
        func inset(_ by: Double) -> Rect { var copy = self; copy.left += by; copy.top += by; copy.right -= by; copy.bottom -= by; return copy }
        func overlap(_ other: Rect) -> Double {
            max(0, min(right, other.right) - max(left, other.left)) * max(0, min(bottom, other.bottom) - max(top, other.top))
        }
        func contains(_ other: Rect, slack: Double = 0.5) -> Bool {
            other.left >= left - slack && other.right <= right + slack && other.top >= top - slack && other.bottom <= bottom + slack
        }
        func contains(_ point: Point) -> Bool { point.x > left && point.x < right && point.y > top && point.y < bottom }
    }

    /// Egyenletes rács a közeli elemek kereséséhez: a páronkénti vizsgálat így csak a szomszédokat veti össze (1000
    /// dobozos lapon a teljes összevetés másodpercekig tartana). A nagyon nagy elem (konténer, hosszú vonal) minden
    /// kérdésre jelölt.
    struct Grid {
        let cell: Double
        var buckets: [Int64: [Int]] = [:]
        var large: [Int] = []
        init(_ bounds: [Rect], cell: Double = 256) {
            self.cell = cell
            for (i, rect) in bounds.enumerated() {
                guard let range = cells(rect), (range.x1 - range.x0 + 1) * (range.y1 - range.y0 + 1) <= 64 else { large.append(i); continue }
                for x in range.x0...range.x1 { for y in range.y0...range.y1 { buckets[x << 32 &+ y, default: []].append(i) } }
            }
        }
        private func cells(_ rect: Rect) -> (x0: Int64, x1: Int64, y0: Int64, y1: Int64)? {
            let values = [rect.left, rect.right, rect.top, rect.bottom].map { ($0 / cell).rounded(.down) }
            guard values.allSatisfy({ $0.isFinite && abs($0) < 1e6 }) else { return nil }
            return (Int64(values[0]), Int64(values[1]), Int64(values[2]), Int64(values[3]))
        }
        /// A téglalap közelében lévő elemek sorszáma (növekvő, ismétlés nélkül).
        func near(_ rect: Rect) -> [Int] {
            guard let range = cells(rect), (range.x1 - range.x0 + 1) * (range.y1 - range.y0 + 1) <= 4096 else {
                return Array(Set(buckets.values.joined()).union(large)).sorted()
            }
            var found = Set(large)
            for x in range.x0...range.x1 { for y in range.y0...range.y1 { if let list = buckets[x << 32 &+ y] { found.formUnion(list) } } }
            return found.sorted()
        }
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

        let boxGrid = Grid(boxes.map { rects[$0.id]! })
        // Egymást fedő dobozok (a konténer és a benne lévő doboz nem számít).
        for (i, a) in boxes.enumerated() {
            for j in boxGrid.near(rects[a.id]!.expanded(10)) where j > i {
                let b = boxes[j]
                guard !related(a.id, b.id), wanted([a.id, b.id]) else { continue }
                let area = rects[a.id]!.inset(0.5).overlap(rects[b.id]!.inset(0.5))
                if area >= 1 { issues.append(["problem": "overlap", "boxes": [a.id, b.id], "area": area.rounded()]); continue }
                // Összeérő (10 egységnél közelebbi) dobozok: a rajzon egybefolynak, a köztük futó vonal és felirata nem látszik.
                let ra = rects[a.id]!, rb = rects[b.id]!
                let gap = max(max(ra.left, rb.left) - min(ra.right, rb.right), max(ra.top, rb.top) - min(ra.bottom, rb.bottom))
                if gap < 10 { issues.append(["problem": "too_close", "boxes": [a.id, b.id], "gap": max(0, gap).rounded()]) }
            }
        }
        // Konténerből kilógó doboz.
        for node in nodes {
            guard let parent = node.parent, let outer = rects[parent], wanted([node.id, parent]) else { continue }
            let inner = node.isJunction ? Rect(centre: node.position, width: 1, height: 1) : rects[node.id]!
            if !outer.contains(inner) { issues.append(["problem": "outside_container", "box": node.id, "container": parent]) }
        }
        // Kilógó szöveg: sima doboz, a becsült szövegmagasság a dobozénál nagyobb.
        // A rajzoló tördelése dönt (alakzat, nagybetűsítés, a téma betűje); a javasolt méret, amelyben már kifér.
        let theme = sheet.appearance?.theme
        for node in boxes where wanted([node.id]) {
            guard let size = Outline.fitting(node, theme: theme) else { continue }
            issues.append(["problem": "text_overflow", "box": node.id, "width": node.width, "height": node.height,
                           "needed_width": size.w, "needed_height": size.h])
        }
        // A rajz mértana (DrawnGeometry): a vonalak rajzolt útja (ív, hullám, zigzag, csomóponton át) és a vonalfeliratok
        // helye, pontosan úgy, ahogy a rajzoló teszi (tördelés, mód, betűméret).
        let drawn = DrawnGeometry()
        _ = renderWorksheetCanvas(sheet, siteHost: nil, showGrid: false, geometry: drawn)
        let ends = Dictionary(sheet.edges.map { ($0.id, [$0.source, $0.target.node].compactMap { $0 }) }, uniquingKeysWith: { first, _ in first })
        let paths: [(id: String, points: [Point], bounds: Rect)] = sheet.edges.compactMap { edge in
            guard let points = drawn.wires[edge.id], points.count >= 2 else { return nil }
            return (edge.id, points, Rect(points))
        }
        // Dobozon átfutó vonal (a két végpont dobozán és azok konténerein kívül).
        for path in paths {
            let own = ends[path.id] ?? []
            for j in boxGrid.near(path.bounds) {
                let box = boxes[j], rect = rects[box.id]!.inset(3)
                guard path.bounds.overlap(rect, touching: true), !own.contains(box.id), !own.contains(where: { related(box.id, $0) }),
                      wanted([path.id, box.id] + own), Self.crosses(path.points, rect.corners) else { continue }
                issues.append(["problem": "line_through_box", "line": path.id, "box": box.id])
            }
        }
        // Vonalkeresztezések (a közös végpontú vonalak nem keresztezik egymást).
        var crossings = 0
        let pathGrid = Grid(paths.map(\.bounds))
        let endSets = paths.map { Set(ends[$0.id] ?? []) }
        for (i, a) in paths.enumerated() {
            for j in pathGrid.near(a.bounds) where j > i && a.bounds.overlap(paths[j].bounds, touching: true) && endSets[i].isDisjoint(with: endSets[j]) {
                let b = paths[j]
                if Self.intersect(a.points, b.points) {
                    crossings += 1
                    if only != nil, wanted([a.id, b.id]) { issues.append(["problem": "crossing", "lines": [a.id, b.id]]) }
                }
            }
        }
        // Dobozon kívüli szövegek: a doboz neve (fölötte), megjegyzése (alatta), a csomópont címkéje és a vonalfelirat.
        struct Text { var owner: String; var part: String; var shape: [Point]; var bounds: Rect }
        var texts: [Text] = []
        for node in boxes {
            let named = nameLayout(node) != nil
            for (n, area) in occupiedTextBoxes(node).enumerated() {
                let shape = Rect(left: node.position.x + area.x0, top: node.position.y + area.y0,
                                 right: node.position.x + area.x1, bottom: node.position.y + area.y1).corners
                texts.append(Text(owner: node.id, part: n == 0 && named ? "name" : "comment", shape: shape, bounds: Rect(shape)))
            }
        }
        for node in nodes where node.isJunction {
            if let shape = junctionLabelCorners(node, in: sheet) { texts.append(Text(owner: node.id, part: "junction_label", shape: shape, bounds: Rect(shape))) }
        }
        for edge in sheet.edges {
            if let shape = drawn.wireLabels[edge.id] { texts.append(Text(owner: edge.id, part: "line_label", shape: shape, bounds: Rect(shape))) }
        }
        // A szöveg „gazdájának” dobozai: a szöveg nem ütközik velük (a név a saját dobozán és konténerein, a vonalfelirat a
        // végpontjai konténerein; a vonalfelirat a saját végpontja dobozán viszont jelzett: túl rövid a vonal).
        func hosts(_ text: Text) -> [String] { text.part == "line_label" ? ends[text.owner] ?? [] : [text.owner] }
        func ignores(_ text: Text, box: String) -> Bool {
            if text.part == "line_label" { return hosts(text).contains { $0 != box && related($0, box) } }
            return box == text.owner || related(text.owner, box)
        }
        let order = ["name", "comment", "junction_label", "line_label"]
        func report(_ text: Text, with part: String, of id: String) {
            var issue: [String: Any]
            switch text.part {
            case "line_label" where part == "box":
                issue = ["problem": "label_on_box", "line": text.owner, "box": id]
                if hosts(text).contains(id) { issue["note"] = "The line is too short for its label: move its boxes apart." }
            case "line_label" where part == "line_label": issue = ["problem": "label_overlap", "lines": [text.owner, id]]
            case "line_label": issue = ["problem": "label_overlap", "line": text.owner, "with": part, "with_id": id]
            case "junction_label": issue = ["problem": "junction_label_overlap", "junction": text.owner, "with": part, "with_id": id]
            default: issue = ["problem": text.part + "_overlap", "box": text.owner, "with": part, "with_id": id]
            }
            issues.append(issue)
        }
        let textGrid = Grid(texts.map(\.bounds))
        for (i, text) in texts.enumerated() {
            // Szöveg a dobozon.
            for j in boxGrid.near(text.bounds) {
                let box = boxes[j], rect = rects[box.id]!.inset(2)
                guard text.bounds.overlap(rect) > 0, !ignores(text, box: box.id), wanted(hosts(text) + [box.id]),
                      Self.overlap(text.shape, rect.corners) >= 4 else { continue }
                report(text, with: "box", of: box.id)
            }
            // Két szöveg egymáson (a jelentés az előrébb soroltnál: név, megjegyzés, csomópontcímke, vonalfelirat).
            for j in textGrid.near(text.bounds) where j > i {
                let other = texts[j]
                guard other.owner != text.owner || other.part != text.part else { continue }
                guard !(other.owner == text.owner && text.part != "line_label"), wanted(hosts(text) + hosts(other)),
                      text.bounds.overlap(other.bounds) > 0, Self.overlap(text.shape, other.shape) >= 4 else { continue }
                let (first, second) = order.firstIndex(of: text.part)! <= order.firstIndex(of: other.part)! ? (text, other) : (other, text)
                report(first, with: second.part, of: second.owner)
            }
        }
        // Vonal a szövegen át (név, megjegyzés, csomópontcímke, más vonal felirata). A vonal saját felirata és a végpontjai
        // dobozának neve / megjegyzése nem számít (a vonal ott megáll); a saját csomópontja címkéje igen.
        for path in paths {
            let own = ends[path.id] ?? []
            for j in textGrid.near(path.bounds) {
                let text = texts[j]
                if text.part == "line_label" ? text.owner == path.id : (text.part != "junction_label" && own.contains(text.owner)) { continue }
                guard path.bounds.overlap(text.bounds, touching: true), wanted([path.id] + own + hosts(text)),
                      Self.crosses(path.points, Self.shrunk(text.shape, by: 1)) else { continue }
                var issue: [String: Any] = ["problem": "line_through_text", "line": path.id, "text": text.part, "of": text.owner]
                if text.part == "junction_label", own.contains(text.owner) { issue["note"] = "The junction's own line runs through its label: turn the label (label_angle) or set label_auto."
                }
                issues.append(issue)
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

    /// Pont a konvex sokszög belsejében (a csúcsok bármely körüljárással).
    static func inside(_ point: Point, _ polygon: [Point]) -> Bool {
        var sign = 0.0
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            let cross = (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x)
            if abs(cross) < 1e-9 { return false }
            if sign == 0 { sign = cross } else if (cross > 0) != (sign > 0) { return false }
        }
        return true
    }

    /// Átmegy-e a vonal (törött vonal) a konvex sokszögön (belép a belsejébe).
    static func crosses(_ line: [Point], _ polygon: [Point]) -> Bool {
        guard polygon.count >= 3, abs(area(polygon)) > 0.5 else { return false }
        if line.contains(where: { inside($0, polygon) }) { return true }
        for (a, b) in zip(line, line.dropFirst()) {
            if polygon.indices.contains(where: { intersect(a, b, polygon[$0], polygon[($0 + 1) % polygon.count]) }) { return true }
        }
        return false
    }

    /// Két törött vonal metszi-e egymást.
    static func intersect(_ first: [Point], _ second: [Point]) -> Bool {
        for (a, b) in zip(first, first.dropFirst()) {
            let box = Rect([a, b])
            for (c, d) in zip(second, second.dropFirst()) where box.overlap(Rect([c, d]), touching: true) {
                if intersect(a, b, c, d) { return true }
            }
        }
        return false
    }

    /// A sokszög előjeles területe.
    static func area(_ polygon: [Point]) -> Double {
        polygon.indices.reduce(0.0) { sum, i in
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            return sum + a.x * b.y - b.x * a.y
        } / 2
    }

    /// Két konvex sokszög közös területe (Sutherland–Hodgman vágás).
    static func overlap(_ subject: [Point], _ clip: [Point]) -> Double {
        let orientation: Double = area(clip) >= 0 ? 1 : -1
        var output = subject
        for i in clip.indices {
            let a = clip[i], b = clip[(i + 1) % clip.count]
            func side(_ p: Point) -> Double { orientation * ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) }
            let input = output
            output = []
            guard !input.isEmpty else { return 0 }
            for j in input.indices {
                let current = input[j], previous = input[(j + input.count - 1) % input.count]
                let now = side(current), before = side(previous)
                if now >= 0 {
                    if before < 0 { output.append(cut(previous, current, before, now)) }
                    output.append(current)
                } else if before >= 0 {
                    output.append(cut(previous, current, before, now))
                }
            }
        }
        return output.count >= 3 ? abs(area(output)) : 0
        func cut(_ p: Point, _ q: Point, _ sp: Double, _ sq: Double) -> Point {
            let t = sp / (sp - sq)
            return Point(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)
        }
    }

    /// A konvex sokszög a középpontja felé zsugorítva (a csúcsok `by` egységgel beljebb, közelítőleg).
    static func shrunk(_ polygon: [Point], by: Double) -> [Point] {
        let cx = polygon.map(\.x).reduce(0, +) / Double(polygon.count), cy = polygon.map(\.y).reduce(0, +) / Double(polygon.count)
        return polygon.map { p in
            let dx = p.x - cx, dy = p.y - cy, length = hypot(dx, dy)
            guard length > by else { return Point(x: cx, y: cy) }
            return Point(x: p.x - dx / length * by, y: p.y - dy / length * by)
        }
    }

    /// Két szakasz valódi metszése (érintés és közös végpont nem számít).
    static func intersect(_ p1: Point, _ p2: Point, _ p3: Point, _ p4: Point) -> Bool {
        func cross(_ o: Point, _ a: Point, _ b: Point) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        let d1 = cross(p3, p4, p1), d2 = cross(p3, p4, p2), d3 = cross(p1, p2, p3), d4 = cross(p1, p2, p4)
        return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
    }
}

// Figyelmeztetések a hivatkozásokra (`warnings`; a mentést nem akadályozzák): nem létező lapra mutató link, a weboldalban
// nem található elem, hibás JSON, a weboldal külső erőforrása (a megjelenítéskor tiltott).
extension McpServer {
    /// A változott dobozok és vonalak hivatkozásai.
    func referenceWarnings(_ sheet: Worksheet, from current: Worksheet, project: String, user: User) -> [[String: Any]] {
        let was = Dictionary(current.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let wasLine = Dictionary(current.edges.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var warnings: [[String: Any]] = []
        for node in sheet.nodes where node.link != was[node.id]?.link {
            guard let link = node.link, link.kind == .sheet else { continue }
            let parts = link.target.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
            if (try? store.sheetPath(parts))?.sheet == nil {
                warnings.append(["problem": "missing_sheet", "box": node.id, "sheet": parts.joined(separator: "/"),
                                 "note": "No such sheet (yet): the link leads nowhere until it exists."])
            }
        }
        var cache: [String: Set<String>] = [:]
        func elements(_ id: String?) -> Set<String>? {
            guard let id, let box = sheet.nodes.first(where: { $0.id == id }), let link = box.link, link.kind == .web else { return nil }
            if let known = cache[link.target] { return known }
            let found = webElements(link.target, project: project, user: user)
            cache[link.target] = found
            return found
        }
        for edge in sheet.edges {
            let old = wasLine[edge.id]
            let ends = [(edge.target.anchor, edge.target.node, old?.target.anchor), (edge.sourceAnchor, edge.source, old?.sourceAnchor)]
            for (anchor, end, previous) in ends {
                // Csak az azonosító és a data-anchor ellenőrizhető biztosan (más CSS-választó a böngészőben dől el).
                guard let anchor, anchor != previous, anchor.hasPrefix("#") || anchor.hasPrefix("[data-anchor="),
                      let known = elements(end), !known.isEmpty, !known.contains(anchor) else { continue }
                warnings.append(["problem": "element_not_found", "line": edge.id, "element": anchor,
                                 "note": "The web page has no such element (read_web lists them); the line end falls back to the box."])
            }
        }
        return warnings
    }

    /// Megadott szövegszín, amelyet a rajz olvashatóra cserél (kevés a kontraszt a doboz hátterével; világos és sötét módban
    /// is megnézve): a doboz azonosítói.
    static func overriddenTextColors(_ sheet: Worksheet, from current: Worksheet) -> [String] {
        let was = Dictionary(current.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Új doboznál csak a megadott (az alapértelmezett @1-től eltérő) szín számít: a téma saját tintáját is cserélheti a
        // rajz, az nem az AI választása.
        let changed = Set(sheet.nodes.filter { $0.type == "box" && $0.textColor != (was[$0.id]?.textColor ?? "@1") }.map(\.id))
        guard !changed.isEmpty else { return [] }
        var found = Set<String>()
        for mode in ["light", "dark"] {
            for node in sheet.painted(mode: mode).nodes where changed.contains(node.id) && node.labelInk != nil { found.insert(node.id) }
        }
        return found.sorted()
    }

    /// A weboldal köthető elemei (azonosító, data-anchor) a HTML-fájljaiból (legfeljebb 10 fájl, egyenként 500 kB).
    func webElements(_ reference: String, project: String, user: User) -> Set<String> {
        guard let contents = try? store.webContents(project: project, reference: reference, user: user, unlocks: []) else { return [] }
        var pages: [[String]] = []
        func visit(_ entries: [WebContents.Entry]) {
            for entry in entries where entry.path.first != "_kepek" {
                if let children = entry.children { visit(children) }
                else if ["html", "htm"].contains((entry.path.last! as NSString).pathExtension.lowercased()), entry.size <= 500_000 { pages.append(entry.path) }
            }
        }
        visit(contents.entries)
        var found = Set<String>()
        for page in pages.prefix(10) {
            guard let html = try? store.webText(page, project: project, reference: reference, user: user, unlocks: [], limit: 500_000) else { continue }
            found.formUnion(McpWeb.elements(in: html, limit: 1000))
        }
        return found
    }

    /// Hibás JSON: a figyelmeztetés szövege, vagy nil, ha a tartalom érvényes JSON.
    static func jsonProblem(_ data: Data) -> String? {
        do { _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]); return nil } catch {
            return "The file is not valid JSON; a structure container fed by it stays empty and the editor shows an error until the file is fixed."
        }
    }

    /// A weboldal fájljaiban talált külső erőforrások (kép, szkript, stíluslap, betű, keret): megjelenítéskor tiltottak.
    static func externalResources(_ files: [(path: [String], data: Data)]) -> [[String: Any]] {
        let patterns = [#"<(?:img|script|link|iframe|source|video|audio|embed|object)\b[^>]*?\b(?:src|href|data|srcset)\s*=\s*["']?((?:https?:)?//[^"'\s>]+)"#,
                        #"url\(\s*["']?((?:https?:)?//[^"')\s]+)"#, #"@import\s+["']((?:https?:)?//[^"']+)"#]
        let expressions = patterns.compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
        var found: [[String: Any]] = []
        for file in files where ["html", "htm", "css", "svg"].contains(((file.path.last ?? "") as NSString).pathExtension.lowercased()) {
            let text = String(decoding: file.data, as: UTF8.self) as NSString
            for expression in expressions {
                for match in expression.matches(in: text as String, range: NSRange(location: 0, length: text.length)) where found.count < 10 {
                    found.append(["file": file.path.joined(separator: "/"), "url": text.substring(with: match.range(at: 1))])
                }
            }
        }
        return found
    }
}

extension McpServer {
    /// A lap fájldobozai, amelyeknek a fájlja már nincs meg (lomtárba került vagy törölték): a doboz megmarad, tartalom
    /// nélkül. A doboz saját mappáját, illetve a `source` mappát nézi; a közös könyvtár (@common) fájljait nem.
    func missingFiles(_ sheet: Worksheet, at path: WorksheetPath, user: User) -> [String] {
        var listed: [String: [(name: String, asset: String?)]] = [:]
        func files(in folder: [String]) -> [(name: String, asset: String?)]? {
            let key = folder.joined(separator: "/")
            if let known = listed[key] { return known }
            guard let place = try? WorksheetPath(folder), let listing = try? store.browse(place, user: user, unlocks: []),
                  let raw = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(listing))) as? [String: Any] else { return nil }
            let found = (raw["entries"] as? [[String: Any]] ?? []).filter { $0["kind"] as? String == "file" }
                .compactMap { entry in (entry["name"] as? String).map { (name: $0, asset: entry["asset"] as? String) } }
            listed[key] = found
            return found
        }
        var missing: [String] = []
        for node in sheet.nodes {
            guard let file = node.file, !file.isCommon else { continue }
            let folder = file.source.map { source in [path.parts[0]] + source.split(separator: "/").map(String.init) } ?? path.parts
            guard let present = files(in: folder) else { continue }
            let found = present.contains { entry in entry.asset == file.asset || entry.name == file.asset || Self.names(file, entry.name) }
            if !found { missing.append(node.id) }
        }
        return missing
    }
}

/// A szerkesztő parancsainak (/ellenőrzés, /vázlat) állapot nélküli vizsgálata a lap pillanatnyi állapotából (a
/// szerkesztő a lapot küldi, mint a rendezésnél): `check` a check_sheet jelentése, `outline` a lap szöveges vázlata
/// (export_sheet „outline” szövege). Eredmény: a válasz JSON-ja, nil ismeretlen fajtánál.
package enum SheetInspection {
    package static let kinds: Set<String> = ["check", "outline"]

    package static func answer(_ sheet: Worksheet, kind: String) -> Data? {
        let result: [String: Any]
        switch kind {
        case "check": result = SheetCheck.run(sheet, limit: 500).json
        case "outline":
            let text = sheetText(sheet)
            result = ["text": text.text, "truncated": text.truncated]
        default: return nil
        }
        return try? JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
    }
}
