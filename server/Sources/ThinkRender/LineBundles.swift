import Foundation

/// A Circuit vonalak kötegei (közös törzs): melyik vonal melyik törzsbe tartozik. A vezetést a szerkesztő végzi
/// (Public/route-core.js, circuit-core.js); a szerver ebből rajzolja a közös törzset (Rendering.swift) és ezt mutatja
/// az MCP (`bundle_lines`, read_sheet). A szerkesztő párja: geometry.js `lineBundles` (Tests/Fixtures/bundles.json).

/// Egy vonal kötege (közös törzse): a jel (`key`: az útkereső ezzel fogja össze), a közös doboz, és hogy az a vonal
/// forrása-e.
package struct LineBundle: Sendable, Equatable {
    package var key: String
    package var hub: String
    package var atSource: Bool
    /// Rövid közös törzs (Circuit vonal becsatlakozó vége, docs/oldal-kozep-torzs-plan.md): csak a rajzolók fogják össze.
    package var tail = false
}

extension Worksheet {
    /// Automatikus közös törzs (döntés 2026-12-14): a doboz, amelyből legalább ennyi (10-nél több) vonal indul, úgy
    /// kötegel, mintha a kapcsolója be volna kapcsolva; a lap méretétől független (geometry.js autoBundleFrom).
    package static let autoBundleFrom = 11

    /// A lap Circuit vonalainak kötegei (docs/nagy-lap-vonalvezetes-plan.md 3.; a szerkesztő párja: editor.js
    /// `lineBundles`). Vonal → köteg; a nem kötegelt vonal kimarad.
    /// - Vonalanként (`Connection.bundle`): `true` a forrás dobozánál kötegel, `false` sosem kötegel.
    /// - Kézi: az összefogott doboz (`bundle`) minden egyforma megjelenésű vonala (a forrás doboza az első).
    /// - Automatikus: ha egy dobozból legalább `autoBundleFrom` (10-nél több) vonal indul, a doboz egyforma megjelenésű
    ///   kimenő vonalai egy-egy köteg, mint a bekapcsolt dobozé. A kézi töréspontú vonal, a hurok és a csomópont (annak
    ///   a vonalai már maguk elágazás) kimarad, és nem is számít bele.
    package func lineBundles() -> [String: LineBundle] {
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [String: LineBundle] = [:], free: [Connection] = []
        for edge in edges where edge.type.isRouted && edge.bundle != false {
            if edge.bundle == true, let hub = edge.source, byID[hub].map({ !$0.isJunction }) == true {
                result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook, hub: hub, atSource: true)
            } else if let hub = edge.source, byID[hub]?.bundle == true { result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook, hub: hub, atSource: true) }
            else { free.append(edge) }
        }
        autoBundles(free, byID, into: &result)
        // Circuit vonal: a becsatlakozó végen a rövid közös törzs csoportja (geometry.js lineBundles).
        for edge in free where result[edge.id] == nil && !edge.isManualRoute && edge.source != edge.target.node {
            guard edge.target.anchor == nil, edge.target.at == nil, let hub = edge.target.node, let node = byID[hub], !node.isJunction else { continue }
            result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook + "|tail", hub: hub, atSource: false, tail: true)
        }
        return result
    }

    private func autoBundles(_ free: [Connection], _ byID: [String: Idea], into result: inout [String: LineBundle]) {
        func hub(_ edge: Connection) -> String? {
            guard !edge.isManualRoute, edge.source != edge.target.node else { return nil }
            return edge.source.flatMap { byID[$0] }.flatMap { $0.isJunction ? nil : $0.id }
        }
        var leaving: [String: Int] = [:]
        for edge in free { if let id = hub(edge) { leaving[id, default: 0] += 1 } }
        for edge in free {
            guard let id = hub(edge), leaving[id, default: 0] >= Self.autoBundleFrom else { continue }
            result[edge.id] = LineBundle(key: id + "|" + edge.bundleLook + "|out", hub: id, atSource: true)
        }
    }
}

extension Connection {
    /// A közös törzshöz egyformának számító megjelenés (szín, méret, megjelenés, nyilak).
    package var bundleLook: String {
        [color ?? "", String(sizeIndex), appearance.rawValue, hasStartArrow ? "s" : "", hasEndArrow ? "e" : ""].joined(separator: "/")
    }
}
