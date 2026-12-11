import Foundation

/// A lap vonalai mint gráf: segédfüggvények az MCP-hez (és később a konzolhoz, a szerkesztő helyi menüjéhez):
/// egy doboz bekötött vonalai, a legrövidebb út két doboz között, a két doboz közti vonalak
/// (docs/nagy-lap-vonalvezetes-plan.md 5. pont). Állapot nélküliek: csak a lap adataiból számolnak.
///
/// A csomópont (junction) nem doboz: a rajta átmenő vonalak egy kapcsolatnak számítanak (A → csomópont → B egy lépés),
/// ezért a bejárás átmegy rajta. Csak dobozra kötött vonalvég számít (a szabad végű vonal nem köt össze semmit).
package enum LineDirection: String, CaseIterable, Sendable {
    /// A dobozból kiinduló vonalak.
    case outgoing = "out"
    /// A dobozba érkező vonalak.
    case incoming = "in"
    case both
}

/// Út két doboz között: a dobozok (az elsővel és az utolsóval, csomópontok nélkül) és a bejárt vonalak sorban.
package struct LinePath: Equatable, Sendable {
    package var boxes: [String]
    package var lines: [String]
}

extension Worksheet {
    /// A vonalak szomszédsági listái: dobozonként a kimenő és a bejövő vonalak (csak dobozra kötött mindkét végű vonal).
    private func lineGraph() -> (outgoing: [String: [Connection]], incoming: [String: [Connection]]) {
        var outgoing: [String: [Connection]] = [:], incoming: [String: [Connection]] = [:]
        for edge in edges {
            guard let source = edge.source, let target = edge.target.node else { continue }
            outgoing[source, default: []].append(edge)
            incoming[target, default: []].append(edge)
        }
        return (outgoing, incoming)
    }

    private func junctionIDs() -> Set<String> { Set(nodes.lazy.filter(\.isJunction).map(\.id)) }

    /// A dobozok bekötött vonalai. `direction`: kimenő, bejövő vagy mindkettő. `between`: csak a megadott dobozok
    /// egymás közti vonalai. Csomóponton át a vonal folytatása is a dobozé (A → csomópont → B: mindkét szakasz), a
    /// `between` szűrésnél csak az a folytatás, amely egy megadott dobozba ér. A sorrend a lap vonalainak sorrendje.
    package func lines(of boxes: Set<String>, direction: LineDirection = .both, between: Bool = false) -> [Connection] {
        let graph = lineGraph(), junctions = junctionIDs()
        var picked = Set<String>()
        // Egy irányban: a dobozból induló vonalak, csomóponton át tovább. `reach`: a csomópontból elérhető-e elfogadott
        // doboz (between mellett a halmaz egy doboza; különben bármi, a zsákutca csomópont is).
        func walk(_ next: [String: [Connection]], _ far: (Connection) -> String?) {
            for box in boxes where !junctions.contains(box) {
                var known: [String: Bool] = [:]
                func reach(_ junction: String) -> Bool {
                    if let done = known[junction] { return done }
                    known[junction] = false
                    var any = !between && (next[junction] ?? []).isEmpty
                    for edge in next[junction] ?? [] {
                        guard let end = far(edge) else { continue }
                        let ok = junctions.contains(end) ? reach(end) : (!between || boxes.contains(end))
                        if ok { picked.insert(edge.id); any = true }
                    }
                    known[junction] = any
                    return any
                }
                for edge in next[box] ?? [] {
                    guard let end = far(edge) else { continue }
                    if junctions.contains(end) ? reach(end) : (!between || boxes.contains(end)) { picked.insert(edge.id) }
                }
            }
        }
        if direction != .incoming { walk(graph.outgoing) { $0.target.node } }
        if direction != .outgoing { walk(graph.incoming) { $0.source } }
        return edges.filter { picked.contains($0.id) }
    }

    /// A vonalak két dobozvége csomópontokon át (vonalazonosító szerint): csomópontba futó végnél a csomópontból tovább
    /// vezető vonalak túlsó dobozai (A → csomópont → B és → C vonalnál A-ból nézve B és C). Közvetlen vonalnál a két vége.
    package func boxEnds(of lines: [Connection]) -> [String: (from: [String], to: [String])] {
        let graph = lineGraph(), junctions = junctionIDs()
        func ends(_ start: String?, _ next: [String: [Connection]], _ far: (Connection) -> String?) -> [String] {
            guard let start else { return [] }
            var result: [String] = [], seen: Set<String> = [], queue = [start]
            while let id = queue.popLast() {
                guard seen.insert(id).inserted else { continue }
                guard junctions.contains(id) else { result.append(id); continue }
                for item in next[id] ?? [] { if let end = far(item) { queue.append(end) } }
            }
            return result.sorted()
        }
        var result: [String: (from: [String], to: [String])] = [:]
        for edge in lines { result[edge.id] = (ends(edge.source, graph.incoming) { $0.source }, ends(edge.target.node, graph.outgoing) { $0.target.node }) }
        return result
    }

    /// A legrövidebb út(ak) `from` és `to` doboz között, a lépések száma a közbeeső dobozokkal együtt (csomópont nem
    /// lépés). `directed`: csak a vonalak irányában (a nyíl iránya a rajzon mindegy: a `from` → `to` a vonal adata).
    /// Több egyforma hosszú útnál mind, legfeljebb `limit` darab; `maxSteps` lépésnél hosszabbat nem keres.
    /// Üres lista: nincs ilyen út.
    package func paths(from start: String, to goal: String, directed: Bool = true, maxSteps: Int = 50, limit: Int = 10) -> [LinePath] {
        guard start != goal, limit > 0 else { return [] }
        let graph = lineGraph(), junctions = junctionIDs()
        typealias Step = (edge: Connection, node: String)
        func steps(_ id: String) -> [Step] {
            var result = (graph.outgoing[id] ?? []).compactMap { edge in edge.target.node.map { (edge, $0) } }
            if !directed { result += (graph.incoming[id] ?? []).compactMap { edge in edge.source.map { (edge, $0) } } }
            return result
        }
        // 0–1 súlyú szélességi keresés: dobozba lépés 1, csomópontba 0.
        var distance: [String: Int] = [start: 0]
        var deque: [String] = [start], head = 0, front: [String] = []
        while head < deque.count || !front.isEmpty {
            let id = front.popLast() ?? { defer { head += 1 }; return deque[head] }()
            let here = distance[id]!
            if id == goal || here > maxSteps { continue }
            for step in steps(id) {
                let cost = junctions.contains(step.node) ? 0 : 1
                let next = here + cost
                if let known = distance[step.node], known <= next { continue }
                distance[step.node] = next
                if cost == 0 { front.append(step.node) } else { deque.append(step.node) }
            }
        }
        guard let length = distance[goal], length <= maxSteps else { return [] }
        // Az utak visszafejtése a céltól: csak a távolságot pontosan tartó lépések; csomópontkörben egy úton egy
        // csomópont egyszer.
        var reverse: [String: [Step]] = [:]
        for edge in edges {
            guard let source = edge.source, let target = edge.target.node else { continue }
            reverse[target, default: []].append((edge, source))
            if !directed { reverse[source, default: []].append((edge, target)) }
        }
        var found: [LinePath] = []
        var nodesOnPath: [String] = [goal], linesOnPath: [String] = []
        func back(_ id: String) {
            guard found.count < limit else { return }
            if id == start {
                found.append(LinePath(boxes: nodesOnPath.reversed().filter { !junctions.contains($0) }, lines: linesOnPath.reversed()))
                return
            }
            let here = distance[id]!
            for step in reverse[id] ?? [] {
                guard let before = distance[step.node], before + (junctions.contains(id) ? 0 : 1) == here, !nodesOnPath.contains(step.node) else { continue }
                nodesOnPath.append(step.node); linesOnPath.append(step.edge.id)
                back(step.node)
                nodesOnPath.removeLast(); linesOnPath.removeLast()
            }
        }
        back(goal)
        return found
    }
}
