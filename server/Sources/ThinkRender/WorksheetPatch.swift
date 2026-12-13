import Foundation

// Módosításalapú szinkron (docs/szinkron-modositasok-plan.md, 1. fázis): két lap különbsége és annak alkalmazása.
// Objektumszintű: a megváltozott doboz és vonal a teljes új alakjával megy, a törölt az azonosítójával; a lap saját
// mezői (cím, szöveg, megjelenés, háttér, rács) együtt egy egység (`sheet`). A kliensoldali pár: Public/sheet-patch.js;
// a közös esetek: Tests/Fixtures/sheet-patch.json (Swift: WorksheetPatchTests, JS: Tests/Editor/sheet-patch.mjs).

/// A lap saját (nem doboz és nem vonal) mezői: a módosításban egy egységként mennek.
package struct SheetHeader: Codable, Equatable, Sendable {
    package var appearance: Appearance?
    package var title: String
    package var text: String?
    package var textJustified: Bool?
    @OptionalPaint package var background: String? = nil
    package var gridSpacing: Double?

    private enum CodingKeys: String, CodingKey {
        case appearance, title, text, textJustified, background
        case gridSpacing = "gridStep"
    }

    package init(_ sheet: Worksheet) {
        appearance = sheet.appearance
        title = sheet.title
        text = sheet.text
        textJustified = sheet.textJustified
        gridSpacing = sheet.gridSpacing
        background = sheet.background
    }
}

/// Két lap különbsége. A sorszámot (`revision`), a létrehozót és a sémát nem viszi: azokat a szerver kezeli.
package struct WorksheetPatch: Codable, Equatable, Sendable {
    /// A küldő által adott azonosító: az ismételt küldés (időtúllépés után) felismeréséhez.
    package var id: String?
    /// Kliens → szerver: a lapsorszám, amelyre a küldő építette.
    package var base: Int?
    /// Szerver → kliens: a módosítás `from` sorszámú lapból `rev` sorszámút csinál.
    package var from: Int?
    package var rev: Int?
    package var sheet: SheetHeader?
    /// Új vagy megváltozott dobozok / vonalak, a teljes alakjukkal; az újak ebben a sorrendben kerülnek a lap végére.
    package var nodes: [Idea] = []
    package var edges: [Connection] = []
    package var removedNodes: [String] = []
    package var removedEdges: [String] = []
    /// A teljes sorrend (a tömbsorrend a rajzolási sorrend): csak akkor, ha nem az „eddigiek a helyükön, az újak a végén”.
    package var nodeOrder: [String]?
    package var edgeOrder: [String]?

    package init() {}

    /// Nincs benne változás (a kísérő mezők – azonosító, sorszámok – nem számítanak).
    package var isEmpty: Bool {
        sheet == nil && nodes.isEmpty && edges.isEmpty && removedNodes.isEmpty && removedEdges.isEmpty
            && nodeOrder == nil && edgeOrder == nil
    }

    /// Az érintett dobozok / vonalak (módosított, új és törölt): az ütközés objektumonként dől el.
    /// Az érintett objektumok (módosított, új, törölt): a mentés ellenőrzése és összevetése ezekre szűkíthető.
    package var touched: ChangedObjects { ChangedObjects(nodes: touchedNodes, edges: touchedEdges) }
    package var touchedNodes: Set<String> { Set(nodes.map(\.id)).union(removedNodes) }
    package var touchedEdges: Set<String> { Set(edges.map(\.id)).union(removedEdges) }

    private enum CodingKeys: String, CodingKey {
        case id, base, from, rev, sheet, nodes, edges, removedNodes, removedEdges, nodeOrder, edgeOrder
    }

    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decodeIfPresent(String.self, forKey: .id)
        base = try fields.decodeIfPresent(Int.self, forKey: .base)
        from = try fields.decodeIfPresent(Int.self, forKey: .from)
        rev = try fields.decodeIfPresent(Int.self, forKey: .rev)
        sheet = try fields.decodeIfPresent(SheetHeader.self, forKey: .sheet)
        nodes = try fields.decodeIfPresent([Idea].self, forKey: .nodes) ?? []
        edges = try fields.decodeIfPresent([Connection].self, forKey: .edges) ?? []
        removedNodes = try fields.decodeIfPresent([String].self, forKey: .removedNodes) ?? []
        removedEdges = try fields.decodeIfPresent([String].self, forKey: .removedEdges) ?? []
        nodeOrder = try fields.decodeIfPresent([String].self, forKey: .nodeOrder)
        edgeOrder = try fields.decodeIfPresent([String].self, forKey: .edgeOrder)
    }

    /// Az üres listák kimaradnak: egy doboz elmozdítása csak azt az egy dobozt viszi.
    package func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encodeIfPresent(id, forKey: .id)
        try fields.encodeIfPresent(base, forKey: .base)
        try fields.encodeIfPresent(from, forKey: .from)
        try fields.encodeIfPresent(rev, forKey: .rev)
        try fields.encodeIfPresent(sheet, forKey: .sheet)
        if !nodes.isEmpty { try fields.encode(nodes, forKey: .nodes) }
        if !edges.isEmpty { try fields.encode(edges, forKey: .edges) }
        if !removedNodes.isEmpty { try fields.encode(removedNodes, forKey: .removedNodes) }
        if !removedEdges.isEmpty { try fields.encode(removedEdges, forKey: .removedEdges) }
        try fields.encodeIfPresent(nodeOrder, forKey: .nodeOrder)
        try fields.encodeIfPresent(edgeOrder, forKey: .edgeOrder)
    }

    /// A `new` lap különbsége az `old`-hoz képest: `between(old, new).applied(to: old)` tartalma a `new`-val egyezik.
    /// `among`: a hívó tudja, hogy a két lap legfeljebb ezekben a (meglévő) objektumokban tér el – csak ezek
    /// hasonlítódnak össze (az új és a törölt objektumok, a sorrend és a lap mezői ettől függetlenül mindig).
    package static func between(_ old: Worksheet, _ new: Worksheet, among scope: ChangedObjects? = nil) -> WorksheetPatch {
        var patch = WorksheetPatch()
        if SheetHeader(old) != SheetHeader(new) { patch.sheet = SheetHeader(new) }
        (patch.nodes, patch.removedNodes, patch.nodeOrder) = changes(old.nodes, new.nodes, id: \.id, only: scope?.nodes)
        (patch.edges, patch.removedEdges, patch.edgeOrder) = changes(old.edges, new.edges, id: \.id, only: scope?.edges)
        return patch
    }

    /// A módosítás alkalmazása. Sosem hibázik: a hiányzó törlendő kimarad, az ismeretlen azonosítójú új elemként kerül a
    /// végére (az érvényességet a hívó ellenőrzi a kész lapon: `Worksheet.validate`). A sorszám nem változik.
    package func applied(to sheet: Worksheet) -> Worksheet {
        var result = sheet
        if let header = self.sheet {
            result.appearance = header.appearance
            result.title = header.title
            result.text = header.text
            result.textJustified = header.textJustified
            result.background = header.background
            result.gridSpacing = header.gridSpacing
        }
        result.nodes = Self.merged(sheet.nodes, changed: nodes, removed: removedNodes, order: nodeOrder, id: \.id)
        result.edges = Self.merged(sheet.edges, changed: edges, removed: removedEdges, order: edgeOrder, id: \.id)
        return result
    }

    private static func changes<Item: Equatable>(_ old: [Item], _ new: [Item], id: KeyPath<Item, String>, only: Set<String>? = nil)
        -> (changed: [Item], removed: [String], order: [String]?) {
        // A leggyakoribb eset (mozgatás, átírás): ugyanazok az objektumok ugyanabban a sorrendben – csak a megadottak
        // hasonlítódnak össze, szótár és halmaz nélkül.
        if let only, old.count == new.count, zip(old, new).allSatisfy({ $0[keyPath: id] == $1[keyPath: id] }) {
            guard !only.isEmpty else { return ([], [], nil) }
            return (zip(old, new).filter { only.contains($1[keyPath: id]) && $0 != $1 }.map { $1 }, [], nil)
        }
        let oldIDs = old.map { $0[keyPath: id] }
        let order = new.map { $0[keyPath: id] }
        let kept = Set(order)
        let known: Set<String>, changed: [Item]
        if let only {
            // Csak a megadott objektumok tartalma hasonlítódik össze (a többi a hívó szerint változatlan); az új mindig megy.
            known = Set(oldIDs)
            let before = Dictionary(old.filter { only.contains($0[keyPath: id]) }.map { ($0[keyPath: id], $0) }, uniquingKeysWith: { first, _ in first })
            changed = new.filter { item in
                let key = item[keyPath: id]
                return only.contains(key) ? before[key] != item : !known.contains(key)
            }
        } else {
            let before = Dictionary(old.map { ($0[keyPath: id], $0) }, uniquingKeysWith: { first, _ in first })
            known = Set(oldIDs)
            changed = new.filter { before[$0[keyPath: id]] != $0 }
        }
        let removed = oldIDs.filter { !kept.contains($0) }
        // A sorrend külön csak akkor megy, ha nem a magától adódó: a megmaradtak a régi sorrendben, utánuk az újak.
        let implied = oldIDs.filter { kept.contains($0) } + order.filter { !known.contains($0) }
        return (changed, removed, implied == order ? nil : order)
    }

    private static func merged<Item>(_ items: [Item], changed: [Item], removed: [String], order: [String]?,
                                     id: KeyPath<Item, String>) -> [Item] {
        // Ugyanaz az azonosító kétszer: az utolsó érvényes. Ami törölt és módosított is: módosított (új elemként a végére).
        var pending = Dictionary(changed.map { ($0[keyPath: id], $0) }, uniquingKeysWith: { _, last in last })
        let gone = Set(removed)
        var result: [Item] = []
        result.reserveCapacity(items.count + changed.count)
        for item in items where !gone.contains(item[keyPath: id]) {
            result.append(pending.removeValue(forKey: item[keyPath: id]) ?? item)
        }
        for item in changed {
            if let added = pending.removeValue(forKey: item[keyPath: id]) { result.append(added) }
        }
        guard let order else { return result }
        // A felsoroltak a megadott sorrendben; ami nincs a listában (közben más adta hozzá), a végén, a maga sorrendjében.
        let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let listed = result.filter { rank[$0[keyPath: id]] != nil }.sorted { rank[$0[keyPath: id]]! < rank[$1[keyPath: id]]! }
        return listed + result.filter { rank[$0[keyPath: id]] == nil }
    }
}

/// Egy lap megváltozott (módosított, új vagy törölt) objektumainak azonosítói: amit a hívó nem sorol fel, az egy már
/// érvényes, tárolt laphoz képest biztosan változatlan (`Worksheet.validate(changedOnly:)`, `WorksheetPatch.between(_:_:among:)`).
package struct ChangedObjects: Sendable, Equatable {
    package var nodes: Set<String>
    package var edges: Set<String>
    package init(nodes: Set<String> = [], edges: Set<String> = []) {
        self.nodes = nodes
        self.edges = edges
    }
}
