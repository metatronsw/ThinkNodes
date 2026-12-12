import Foundation
import ThinkMcp
import ThinkRender
import Vapor

/// A futó vezetések megszakítása (`/api/route-cancel`): a szerkesztő a kérésben egy véletlen azonosítót (`job`) küld, a
/// Megszakítás gomb ugyanazzal szól; a számolás vonalanként megnézi a jelzőt. (A Vapor a bontott kapcsolatot a kérés
/// kezelőjének nem jelzi, ezért kell külön kérés.)
final class RouteJobs: @unchecked Sendable {
    static let shared = RouteJobs()
    private let lock = NSLock()
    private var cancelled: [String: Bool] = [:]

    func begin(_ id: String) { lock.withLock { cancelled[id] = false } }
    func end(_ id: String) { lock.withLock { cancelled[id] = nil } }
    /// Csak futó munkát jelöl meg (ismeretlen azonosító nem hagy nyomot).
    func cancel(_ id: String) { lock.withLock { if cancelled[id] != nil { cancelled[id] = true } } }
    func isCancelled(_ id: String) -> Bool { lock.withLock { cancelled[id] == true } }
}

/// A `/api/route-lines` kérése (Public/editor.js routeWires): a szerkesztő pillanatnyi geometriája.
struct RouteLinesRequest: Content {
    /// Doboz: közép és méret; `dot`: csomópont; `owner`: a doboz kívüli szövege (neve, megjegyzése) – a doboz
    /// azonosítója (Worksheet.routeObstacles párja).
    struct Box: Codable {
        var id: String
        var x: Double, y: Double, w: Double, h: Double
        var parent: String?
        var dot: Bool?
        var owner: String?

        var isValid: Bool { [x, y, w, h].allSatisfy { $0.isFinite && abs($0) <= 200_000 } && w >= 0 && h >= 0 && id.utf8.count <= 132 && (owner?.utf8.count ?? 0) <= 128 }
        var obstacle: RouteObstacle {
            RouteObstacle(id: id, x0: x - w / 2, y0: y - h / 2, x1: x + w / 2, y1: y + h / 2, parent: parent, dot: dot == true, owner: owner)
        }
    }
    /// Vonalvég: a doboz (híján szabad vég), a vég helye (doboznál a közepe), `pinned`: rögzített pont (szabad vég,
    /// csomópont, a dobozon belüli szabad hely, horgony), `side`: kért oldal.
    struct End: Codable {
        var node: String?
        var x: Double, y: Double
        var pinned: Bool?
        var side: String?

        var isValid: Bool { x.isFinite && y.isFinite && abs(x) <= 200_000 && abs(y) <= 200_000 }
        var end: RouteEnd {
            RouteEnd(node: node, centre: Point(x: x, y: y), pinned: pinned == true || node == nil, sides: side.flatMap(RouteSide.init(rawValue:)).map { [$0] })
        }
    }
    struct Line: Codable {
        var id: String
        var s: End, t: End
        var width: Double?
        var via: [[Double]]?
        var at: [Double]?
        var manual: Bool?
        var bundle: String?

        var isValid: Bool {
            s.isValid && t.isValid && id.utf8.count <= 128 && Connection.validVia(via) && Connection.validViaAt(at) && (bundle?.utf8.count ?? 0) <= 256
        }
    }
    var boxes: [Box]
    var lines: [Line]
    /// Név szerint kért vonalak (a kézi jelűek is), a megváltozott dobozok régi helye (új doboznál csak az azonosító),
    /// vagy minden automatikus vonal.
    var only: [String]?
    var changed: [ChangedBox]?
    var all: Bool?
    var margin: Double?
    var spacing: Double?
    /// A kérés azonosítója a megszakításhoz (`RouteJobs`).
    var job: String?

    struct ChangedBox: Codable {
        var id: String
        var x: Double?, y: Double?, w: Double?, h: Double?
    }

    var isValid: Bool {
        boxes.allSatisfy(\.isValid) && lines.allSatisfy(\.isValid) && (changed?.count ?? 0) <= 2_000 && (only?.count ?? 0) <= 4_000
            && [margin, spacing].allSatisfy { $0?.isFinite ?? true } && (job?.utf8.count ?? 0) <= 64
    }

    /// Egy kérés legfeljebb ennyi ideig számol (másodperc).
    static let timeLimit: TimeInterval = 20

    func answer() -> RouteLinesResponse {
        var old: [String: RouteObstacle?] = [:]
        for box in changed ?? [] {
            if let x = box.x, let y = box.y, let w = box.w, let h = box.h, [x, y, w, h].allSatisfy(\.isFinite) {
                old[box.id] = RouteObstacle(id: box.id, x0: x - w / 2, y0: y - h / 2, x1: x + w / 2, y1: y + h / 2)
            } else { old[box.id] = RouteObstacle?.none }
        }
        let scene = lines.map { line in
            SceneLine(line: RouteLine(id: line.id, source: line.s.end, target: line.t.end, width: line.width ?? 2, bundle: line.bundle),
                      via: (line.via ?? []).map { Point(x: $0[0], y: $0[1]) }, ends: line.at, manual: line.manual == true)
        }
        // Időkorlát: a túl hosszú számolás magától leáll; a sorra nem került vonalak útja a régi marad (`unfinished`).
        var options = RouteOptions(margin: margin ?? 16, spacing: spacing ?? 12)
        options.deadline = Date().addingTimeInterval(Self.timeLimit)
        if let job, !job.isEmpty {
            RouteJobs.shared.begin(job)
            options.cancelled = { RouteJobs.shared.isCancelled(job) }
        }
        defer { if let job { RouteJobs.shared.end(job) } }
        let result = routeScene(obstacles: boxes.map(\.obstacle), lines: scene, explicit: Set(only ?? []), changed: old, all: all == true,
                                options: options)
        func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
        // Hidak az egész lapra, a vezetés utáni útvonalakból (az újraszámoltaké az új, a többié a küldött töréspontok).
        let sizes = Dictionary(boxes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func box(_ end: RouteLinesRequest.End) -> OrthoBox {
            guard let id = end.node, let host = sizes[id], host.dot != true, end.pinned != true else { return OrthoBox(x: end.x, y: end.y) }
            return OrthoBox(x: host.x, y: host.y, w: host.w / 2, h: host.h / 2)
        }
        let dropped = Set(result.blocked).union(result.nested)
        let hops = orthoHops(lines.compactMap { line in
            if dropped.contains(line.id) { return nil }
            let fresh = result.via[line.id]
            return HopLine(id: line.id, source: box(line.s), target: box(line.t), via: fresh ?? (line.via ?? []).map { Point(x: $0[0], y: $0[1]) },
                           ends: fresh != nil ? result.ends[line.id] : line.at, width: line.width ?? 2, bundle: line.bundle)
        })
        return RouteLinesResponse(via: result.via.mapValues { $0.map { [rounded($0.x), rounded($0.y)] } }, at: result.ends,
                                  cleared: (result.blocked + result.nested).sorted(), blocked: result.blocked, hops: hops,
                                  unfinished: result.unfinished)
    }
}

/// Válasz: az újraszámolt vonalak töréspontjai (`via`) és a végek közepe (`at` → `viaAt`); `cleared`: újraszámolt, de
/// töréspont nélkül maradó vonalak (nincs szabad út, vagy egymásba ágyazott dobozok); `blocked`: ebből az elakadtak.
struct RouteLinesResponse: Content {
    var via: [String: [[Double]]]
    var at: [String: [Double]]
    var cleared: [String]
    var blocked: [String]
    /// Hidak a lap minden derékszögű vonalára (vonal → pontok); amelyik vonal nincs benne, annak nincs hídja.
    var hops: [String: [[Double]]] = [:]
    /// Az időkorlát miatt újra nem számolt vonalak (az útjuk a régi maradt); üres, ha minden elkészült.
    var unfinished: [String] = []
}

/// A `/api/arrange` kérése: a lap (a mentés formájában), az elrendezés és a kör.
struct ArrangeRequest: Content {
    var sheet: Worksheet
    var layout: String
    var only: [String]?
    var inside: String?

    func answer() -> ArrangeResponse {
        var arranged = sheet
        var response = ArrangeResponse()
        guard arranged.arrangeBoxes(layout: layout, only: only.map(Set.init), inside: inside) != nil else { return response }
        let before = Dictionary(sheet.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for node in arranged.nodes {
            guard let old = before[node.id], old.position != node.position || old.width != node.width || old.height != node.height else { continue }
            response.boxes[node.id] = [node.position.x, node.position.y, node.width, node.height]
        }
        let lines = Dictionary(sheet.edges.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for edge in arranged.edges {
            guard let old = lines[edge.id] else { continue }
            if let point = edge.sourcePoint, old.sourcePoint != point { response.ends[edge.id, default: [:]]["source"] = [point.x, point.y] }
            if let point = edge.target.point, old.target.point != point { response.ends[edge.id, default: [:]]["target"] = [point.x, point.y] }
        }
        return response
    }
}

/// A `/api/inspect` kérése: a lap (a mentés formájában) és a vizsgálat fajtája (`check` / `outline`).
struct InspectRequest: Content {
    var sheet: Worksheet
    var kind: String
}

struct ArrangeResponse: Content {
    /// Doboz → `[x, y, szélesség, magasság]` (a doboz közepe).
    var boxes: [String: [Double]] = [:]
    /// Vonal → a szabad vég(ek) új helye (`source` / `target`).
    var ends: [String: [String: [Double]]] = [:]
}
