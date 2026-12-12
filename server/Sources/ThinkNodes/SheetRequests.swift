import Foundation
import ThinkMcp
import ThinkRender
import Vapor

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
