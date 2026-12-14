import Foundation
import ThinkRender

/// Egymásra tett dobozok befoglalása (2026-12-14): ha az AI egy dobozt egy nagyobb dobozra tesz (vagy nagyobb dobozt tesz
/// meglévő dobozok fölé), a kisebb a nagyobb tartalma lesz – mint a szerkesztőben a ráhúzásnál (editor.js dropParent és
/// capturableChildren). Szabály: a befogadó legalább akkora mindkét irányban, az egyikben nagyobb, és a doboz több mint fele
/// rajta áll (az átfedés a befoglaló téglalapokkal számol; a szerkesztő az alakzattal); a legkisebb ilyen doboz nyer.
/// Csak a hívásban új vagy elmozdult / átméretezett dobozok, és a beléjük eső dobozok számítanak; a már meglévő
/// tartalmazás nem bomlik fel (dobozt konténerből kivenni nem kell befoglalás). Befogadó nem lehet példány, csomópont, vagy
/// zárolt konténer (illetve ami zárolt konténerben áll); Kiemelt doboz és zárolt konténer tartalma nem kerül át.
enum McpContain {
    struct Move: Equatable { var box: String; var container: String }

    static func overlapFraction(_ node: Idea, _ host: Idea) -> Double {
        let left = max(node.position.x - node.width / 2, host.position.x - host.width / 2)
        let right = min(node.position.x + node.width / 2, host.position.x + host.width / 2)
        let top = max(node.position.y - node.height / 2, host.position.y - host.height / 2)
        let bottom = min(node.position.y + node.height / 2, host.position.y + host.height / 2)
        guard right > left, bottom > top, node.width > 0, node.height > 0 else { return 0 }
        return (right - left) * (bottom - top) / (node.width * node.height)
    }

    static func fits(_ node: Idea, inside host: Idea) -> Bool {
        host.width >= node.width && host.height >= node.height && (host.width > node.width || host.height > node.height)
            && overlapFraction(node, host) > 0.5
    }

    /// A lap befoglalásainak frissítése `before` után; az eredmény az áthelyezett dobozok listája (doboz → új konténere).
    @discardableResult
    static func adopt(_ sheet: inout Worksheet, before: Worksheet) -> [Move] {
        let old = Dictionary(before.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func moved(_ node: Idea) -> Bool {
            guard let was = old[node.id] else { return true }
            return was.position != node.position || was.width != node.width || was.height != node.height || was.parent != node.parent
        }
        let touched = sheet.nodes.filter(moved)
        guard !touched.isEmpty else { return [] }
        var index: [String: Int] = [:]
        for (i, node) in sheet.nodes.enumerated() where index[node.id] == nil { index[node.id] = i }
        func node(_ id: String) -> Idea? { index[id].map { sheet.nodes[$0] } }
        func lineage(_ id: String) -> [String] {
            var result: [String] = [], current = node(id)
            while let parent = current?.parent, result.count < 64, !result.contains(parent) {
                result.append(parent)
                current = node(parent)
            }
            return result
        }
        func locked(_ id: String) -> Bool { node(id)?.locked == true || lineage(id).contains { node($0)?.locked == true } }
        func receives(_ host: Idea) -> Bool {
            (host.isBox || host.type == "preview") && host.instance == nil && !locked(host.id)
        }
        // Az érintett dobozok, és ami beléjük esik (a ráhelyezett nagyobb doboz befogja őket).
        var affected = Set(touched.map(\.id))
        for host in touched where receives(host) {
            for other in sheet.nodes where other.id != host.id && fits(other, inside: host) { affected.insert(other.id) }
        }
        let hosts = sheet.nodes.filter(receives).sorted { $0.width * $0.height < $1.width * $1.height }
        let parents = Set(sheet.nodes.compactMap(\.parent))
        var moves: [Move] = []
        // Nagyobbtól a kisebb felé: a konténer előbb kerül a helyére, mint a tartalma.
        func area(_ id: String) -> Double { node(id).map { $0.width * $0.height } ?? 0 }
        for id in affected.sorted(by: { area($0) != area($1) ? area($0) > area($1) : $0 < $1 }) {
            guard let child = node(id), child.elevated != true, !lineage(id).contains(where: { node($0)?.locked == true }) else { continue }
            guard let host = hosts.first(where: { host in
                host.id != id && (!child.isJunction || parents.contains(host.id)) && fits(child, inside: host)
                    && !lineage(host.id).contains(id)
            }) else { continue }
            guard host.id != child.parent else { continue }
            // A meglévő konténerét csak a benne álló, kisebb dobozért hagyja el (konténerből ki nem vesz).
            if let current = child.parent, let was = node(current), fits(child, inside: was),
               !lineage(host.id).contains(current) { continue }
            sheet.nodes[index[id]!].parent = host.id
            moves.append(Move(box: id, container: host.id))
        }
        // A befogadó tárolt jelzője (editor.js syncContainerFlags): a régi konténer jelzője marad (üres konténer is lehet).
        for move in moves { if let i = index[move.container] { sheet.nodes[i].container = true } }
        return moves
    }
}
