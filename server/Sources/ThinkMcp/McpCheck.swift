import Foundation
import ThinkCore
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
            // A vonal saját végpontjának doboza is takarhatja (túl közel a két doboz, a felirat nem fér el köztük).
            for box in boxes where !a.ends.contains(where: { $0 != box.id && related($0, box.id) }) && wanted([a.id, box.id]) {
                guard a.rect.overlap(rects[box.id]!.inset(2)) >= 4 else { continue }
                var issue: [String: Any] = ["problem": "label_on_box", "line": a.id, "box": box.id]
                if a.ends.contains(box.id) { issue["note"] = "The line is too short for its label: move its boxes apart." }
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
