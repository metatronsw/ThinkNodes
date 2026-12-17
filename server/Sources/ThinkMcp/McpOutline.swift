import Foundation
import ThinkRender

// MCP vázlat → dobozok és vonalak (docs/mcp-plan.md). A külső AI nem a .thnode formátumot és nem koordinátákat ír,
// hanem egy kis, stabil vázlatot (dobozok szöveggel, fa-szülő, konténer, feliratos nyilak); a méretet és a helyet ez a
// fájl számolja. Csak Foundation + ThinkRender: a lapmodell változását a fordító itt jelzi, a külső formátum marad.

/// A vázlat hibája: a szöveg az AI-nak szól (angolul, hogy javítani tudja a hívást).
struct OutlineError: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}

struct OutlineNode: Equatable {
    var id: String
    var text: String
    /// Fa-szülő: vonal (nyíl) a szülőtől ide; az elrendezés ebből épít fát.
    var parent: String?
    /// Konténer: ez a doboz a megadott dobozon belül van.
    var inside: String?
    var name: String?
    var color: String?
    var shape: String?
    var url: String?
    /// További megjelenés (betű, igazítás, animáció, méret…; McpStyle.swift).
    var style = BoxStyle()
}

struct OutlineLink: Equatable {
    var from: String
    var to: String
    var label: String?
    /// `end` (alap), `none`, `both`.
    var arrow: String?
    var dashed: Bool?
    /// További megjelenés (vonalfajta, vastagság, szín, animáció; McpStyle.swift).
    var style = LineStyle()
}

enum OutlineLayout: String, CaseIterable {
    /// Fa felülről lefelé.
    case down
    /// Fa balról jobbra (gondolattérkép).
    case right
    /// Szigorú rács: egyforma cellák, a dobozok a cellák közepén (nincs fa).
    case grid
    /// Sugaras: a gyökér középen, a gyermekei körülötte gyűrűkben.
    case radial
    /// Játékos: laza, szabálytalan csoportok (a gyermekek a szülőjük körül szórva), ívelt vonalakkal.
    case playful
    /// Rétegzett: folyamat felülről lefelé, minden vonal (a `links` is) számít; a visszamutató vonal (kör) nem húzza
    /// szét az ábrát. Körkörös folyamatokhoz, állapotgépekhez, hálókhoz.
    case layered
}

struct Outline: Equatable {
    var nodes: [OutlineNode]
    var links: [OutlineLink] = []
    var layout: OutlineLayout = .down

    static let nodeLimit = 500
    static let textLimit = 4_000
    /// A dobozszínek nevei → a téma palettájának sorszáma (a ThinkDefault „Pasztell” palettája szerint; a többi téma
    /// ugyanezeket a sorszámokat használja, a hiányzókat a paletta `aliases` listája pótolja). A 0 a vászon színe.
    static let colors: [String: Int] = [
        "default": 2, "lightblue": 2, "blue": 9, "green": 10, "yellow": 18, "pink": 20, "gray": 8, "white": 0, "canvas": 0,
        "rose": 25, "peach": 21, "lightgreen": 22, "lightcyan": 23, "lavender": 24,
        "red": 7, "magenta": 16, "orange": 14, "gold": 6, "grass": 17, "teal": 5, "cyan": 12, "azure": 4, "indigo": 15,
        "violet": 11, "purple": 11, "silver": 26, "graphite": 3, "ink": 1
    ]
    /// Megszűnt palettaszínek (régi lapokon): a név, amelyen az AI látja.
    static let formerColors = [13: "magenta", 19: "violet"]
    static let shapes = ["rounded", "rectangle", "ellipse", "diamond", "triangle", "pentagon", "hexagon", "parallelogram", "chamfered", "cutCorner", "trapezoid", "capsule",
                                "capsuleLeft", "capsuleRight", "invertedTrapezoid", "invertedTriangle"]

    /// A `tools/call` argumentumaiból (JSON-objektum); a hibák az AI-nak szólnak.
    init(arguments: [String: Any]) throws {
        guard let rawNodes = arguments["nodes"] as? [Any], !rawNodes.isEmpty else { throw OutlineError("`nodes` must be a non-empty array.") }
        guard rawNodes.count <= Self.nodeLimit else { throw OutlineError("At most \(Self.nodeLimit) nodes per call; split the content into several sheets.") }
        nodes = try rawNodes.enumerated().map { index, raw in
            guard let item = raw as? [String: Any] else { throw OutlineError("nodes[\(index)] must be an object.") }
            guard let id = Self.string(item["id"]), !id.isEmpty, id.count <= 64 else { throw OutlineError("nodes[\(index)].id must be a non-empty string (max 64 characters).") }
            let text = Self.string(item["text"]) ?? ""
            guard text.count <= Self.textLimit else { throw OutlineError("nodes[\(index)].text is longer than \(Self.textLimit) characters.") }
            return OutlineNode(id: id, text: text, parent: Self.string(item["parent"]), inside: Self.string(item["inside"]),
                               name: Self.string(item["name"]), color: Self.string(item["color"]), shape: Self.string(item["shape"]),
                               url: Self.string(item["url"]), style: try BoxStyle(item, at: "nodes[\(index)]"))
        }
        if let rawLinks = arguments["links"] {
            guard let list = rawLinks as? [Any], list.count <= 2 * Self.nodeLimit else { throw OutlineError("`links` must be an array (max \(2 * Self.nodeLimit) items).") }
            links = try list.enumerated().map { index, raw in
                guard let item = raw as? [String: Any], let from = Self.string(item["from"]), let to = Self.string(item["to"]) else {
                    throw OutlineError("links[\(index)] needs string `from` and `to`.")
                }
                return OutlineLink(from: from, to: to, dashed: item["dashed"] as? Bool, style: try LineStyle(item, at: "links[\(index)]"))
            }
        }
        if let raw = arguments["layout"] {
            guard let name = raw as? String, let value = OutlineLayout(rawValue: name) else {
                throw OutlineError("`layout` must be one of: " + OutlineLayout.allCases.map(\.rawValue).joined(separator: ", ") + ".")
            }
            layout = value
        }
    }

    init(nodes: [OutlineNode], links: [OutlineLink] = [], layout: OutlineLayout = .down) {
        self.nodes = nodes; self.links = links; self.layout = layout
    }

    /// Szöveg vagy szám (az AI néha számot ad azonosítónak).
    static func string(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? NSNumber, !(value is Bool) { return number.stringValue }
        return nil
    }
}

/// A vázlatból készült dobozok és vonalak; `ids`: a vázlat azonosítója → a lapon kapott azonosító.
struct OutlineDrawing {
    var nodes: [Idea]
    var edges: [Connection]
    var ids: [String: String]
}

extension Outline {
    private static let siblingGap = 32.0, levelGap = 80.0, rootGap = 64.0, gridGap = 40.0, padding = 24.0

    /// - `existing`: a lap meglévő dobozai (hozzáadáskor): a vonalak vége és a konténer (`inside`) rájuk is mutathat a
    ///   valódi azonosítójukkal; az új dobozok a meglévők mellé (jobbra) kerülnek.
    /// - `theme`: a lap témájának azonosítója (a dobozok méretezéséhez: a téma betűje szélesebb is lehet).
    func drawing(existing: [Idea] = [], existingEdges: [Connection] = [], project: String = "", theme: Int? = nil) throws -> OutlineDrawing {
        let known = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var index: [String: Int] = [:]
        for (i, node) in nodes.enumerated() {
            guard index.updateValue(i, forKey: node.id) == nil else { throw OutlineError("Duplicate node id: \"\(node.id)\".") }
            guard known[node.id] == nil else { throw OutlineError("Node id \"\(node.id)\" is already used on the sheet; choose another id for the new node.") }
        }
        // Új azonosítók (a lap szabálya: kisbetű, szám, kötőjel).
        var taken = Set(known.keys)
        var ids: [String: String] = [:]
        for node in nodes {
            var id = Self.randomID()
            while !taken.insert(id).inserted { id = Self.randomID() }
            ids[node.id] = id
        }

        let placed = try placement(known: Set(known.keys)) { i in
            var own = Self.textSize(nodes[i].text, shape: nodes[i].shape, font: nodes[i].style.fontSize ?? 16)
            if let width = nodes[i].style.width { own.w = width }
            if let height = nodes[i].style.height { own.h = height }
            // Megadott méret nélkül a rajzoló tördelése dönt: ha így is levágná a szöveget (rombusz, nagybetűs, nagy betű,
            // a téma betűje), a doboz nő.
            guard nodes[i].style.width == nil, nodes[i].style.height == nil else { return own }
            let long = nodes[i].text.count > 160 || nodes[i].text.contains("\n- ") || nodes[i].text.hasPrefix("- ")
            var probe = Idea(id: "probe", text: nodes[i].text, position: Point(x: 0, y: 0), width: own.w, height: own.h,
                             shape: nodes[i].shape.flatMap(Shape.init(rawValue:)) ?? .rounded, fill: "@2", textColor: "@1",
                             alignment: long ? .left : .center)
            var style = nodes[i].style
            style.x = nil; style.y = nil; style.width = nil; style.height = nil
            try? style.apply(to: &probe, project: project, at: "")
            Self.grow(&probe, theme: theme)
            return (probe.width, probe.height)
        } outside: { i, size in
            // A doboz neve fölötte (a doboz szélességére tördelve): annyi hely kell fölötte.
            let name = nodes[i].name?.split(whereSeparator: \.isNewline).joined(separator: " ")
            return Self.outside(Idea(id: "probe", position: Point(x: 0, y: 0), width: size.w, height: size.h,
                                     boxName: name.map { String($0.prefix(Idea.nameLimit)) }))
        }
        let children = placed.children, size = placed.size
        // Új lapon a rajz közepe az origó; meglévő lapon a meglévő dobozoktól jobbra, a tetejükhöz igazítva.
        var origin = (x: -placed.outer.w / 2, y: -placed.outer.h / 2)
        if !existing.isEmpty {
            let right = existing.map { $0.position.x + $0.width / 2 }.max() ?? 0
            let topEdge = existing.map { $0.position.y - $0.height / 2 }.min() ?? 0
            origin = (right + 120, topEdge)
        }
        origin = (origin.x.rounded(), origin.y.rounded())
        let corner = placed.corner.map { (x: origin.x + $0.x, y: origin.y + $0.y) }

        var ideas: [Idea] = []
        for (i, node) in nodes.enumerated() {
            let container = !children[i].isEmpty
            let long = node.text.count > 160 || node.text.contains("\n- ") || node.text.hasPrefix("- ")
            var shape = Shape.rounded
            if let name = node.shape, !container {
                guard Self.shapes.contains(name), let value = Shape(rawValue: name) else { throw OutlineError("Unknown shape \"\(name)\" on \"\(node.id)\". Use: " + Self.shapes.joined(separator: ", ") + ".") }
                shape = value
            }
            var fill = container ? "@0" : "@2"
            if let name = node.color { fill = try Self.paint(name, at: "\"\(node.id)\"") }
            var link: NodeLink?
            if let url = node.url, !url.isEmpty {
                let value = NodeLink(kind: .url, target: url)
                guard value.isValid else { throw OutlineError("`url` of \"\(node.id)\" must be an http(s) address.") }
                link = value
            }
            var name = node.name?.split(whereSeparator: \.isNewline).joined(separator: " ")
            if let value = name { name = value.isEmpty ? nil : String(value.prefix(Idea.nameLimit)) }
            var parent = node.inside.flatMap { ids[$0] }
            if parent == nil, let inside = node.inside, let host = known[inside] {
                guard host.type == "box", host.instance == nil, host.link == nil, host.structure == nil, host.list == nil else {
                    throw OutlineError("`inside` of \"\(node.id)\": box \"\(inside)\" cannot hold other boxes (only a plain box without a link that is not an instance).")
                }
                parent = inside
            }
            var idea = Idea(id: ids[node.id]!, text: node.text,
                            position: Point(x: (corner[i].x + size[i].w / 2).rounded(), y: (corner[i].y + size[i].h / 2).rounded()),
                            width: size[i].w, height: size[i].h, shape: shape, fill: fill, textColor: "@1",
                            alignment: long && !container ? .left : .center, verticalAlignment: container ? .top : nil,
                            link: link, parent: parent, container: container ? true : nil, boxName: name)
            // A helyet és a méretet az elrendezés adta (a megadott méret már benne van); a többi megjelenés a dobozra kerül.
            // Linkes dobozon a szöveg látszik (nem az előnézet), hacsak a vázlat mást nem kér (`preview`).
            if link != nil { idea.staticPreview = true }
            var style = node.style
            style.x = nil; style.y = nil; style.width = nil; style.height = nil
            try style.apply(to: &idea, project: project, at: "\"\(node.id)\"")
            ideas.append(idea)
        }

        // Vonalak: a fa-szülők, aztán a szabad nyilak; ugyanarra az útvonalra csak egy vonal mehet.
        var pairs = Set(existingEdges.compactMap { edge in edge.source.flatMap { from in edge.target.node.map { from + ">" + $0 } } })
        var edges: [Connection] = []
        var edgeIDs = Set(existingEdges.map(\.id))
        func resolve(_ id: String, _ field: String) throws -> String {
            if let own = ids[id] { return own }
            if known[id] != nil { return id }
            throw OutlineError("\(field) points to unknown node \"\(id)\".")
        }
        func connect(_ link: OutlineLink, curved: Bool, field: String) throws {
            let source = try resolve(link.from, field), target = try resolve(link.to, field)
            guard source != target else { throw OutlineError("\(field) connects \"\(link.from)\" to itself.") }
            // Ugyanaz az út (irány és a két vég helye) csak egyszer; más weboldal-elemre vagy pontra mehet második vonal.
            let edge = try Self.edge(from: source, to: target, link: link, curved: curved, taken: &edgeIDs, at: field)
            guard pairs.insert(SheetEdit.route(edge) ?? source + ">" + target).inserted else { return }
            edges.append(edge)
        }
        // Játékos elrendezésben a fa vonalai íveltek.
        // Fa-elrendezésben a konténerbe futó (és onnan induló) vonal a konténer szélének közepéhez kötődik: a közepe felé
        // tartó vonal a nagy konténereknél más konténereken menne át.
        let side: (to: [Double], from: [Double])? = layout == .right ? ([0, 0.5], [1, 0.5]) : layout == .down || layout == .layered ? ([0.5, 0], [0.5, 1]) : nil
        // Ha a szülő–gyerek párra a hívó külön vonalat is adott (címkével, stílussal), a fa vonala azt a megjelenést kapja
        // (különben a külön vonal ugyanarra az útra esne, és elveszne).
        let explicit = Dictionary(links.map { ($0.from + ">" + $0.to, $0) }, uniquingKeysWith: { first, _ in first })
        var drawnAsTree = Set<String>()
        for (i, node) in nodes.enumerated() {
            guard let parent = node.parent else { continue }
            var link = explicit[parent + ">" + node.id] ?? OutlineLink(from: parent, to: node.id)
            if explicit[parent + ">" + node.id] != nil { drawnAsTree.insert(parent + ">" + node.id) }
            if let side {
                if !children[i].isEmpty, link.style.toAt == nil, link.style.toElement == nil { link.style.toAt = side.to }
                if let source = index[parent], !children[source].isEmpty, link.style.fromAt == nil, link.style.fromElement == nil { link.style.fromAt = side.from }
            }
            try connect(link, curved: layout == .playful, field: "`parent` of \"\(node.id)\"")
        }
        // A fa vonalaként már megrajzolt külön vonal nem készül el másodszor (a konténer szélére kötött fa-vonal útja más).
        for (i, link) in links.enumerated() where !(drawnAsTree.contains(link.from + ">" + link.to) && explicit[link.from + ">" + link.to] == link) {
            try connect(link, curved: false, field: "links[\(i)]")
        }
        return OutlineDrawing(nodes: ideas, edges: edges, ids: ids)
    }

    /// Új vonal két (már a lap azonosítójával adott) doboz közé; `taken`: a lap vonalazonosítói.
    static func edge(from source: String, to target: String, link: OutlineLink, curved: Bool, taken: inout Set<String>, at field: String) throws -> Connection {
        var id = "e" + randomID().prefix(15)
        while !taken.insert(id).inserted { id = "e" + randomID().prefix(15) }
        var edge = Connection(id: id, source: source, target: ConnectionTarget(node: target), type: curved ? .sCurve : .straight)
        var style = link.style
        if style.label == nil { style.label = link.label }
        if style.arrow == nil { style.arrow = link.arrow }
        if style.appearance == nil, link.dashed == true { style.appearance = .dashed }
        try style.apply(to: &edge, at: field)
        return edge
    }

    /// A dobozok mérete és helye (bal felső sarok; a rajz bal felső sarka az origó), a konténerek tartalmával együtt.
    struct Placement {
        var size: [(w: Double, h: Double)]
        var corner: [(x: Double, y: Double)]
        var children: [[Int]]
        var outer: (w: Double, h: Double)
    }

    /// A dobozon kívüli szöveg helyigénye (a doboz neve fölötte, a megjegyzése alatta): ennyi hely kell a doboz fölött és
    /// alatt, és legalább ilyen széles sáv (a doboznál szélesebb név vagy megjegyzés).
    typealias Outside = (top: Double, bottom: Double, width: Double)

    /// A doboz nevének és megjegyzésének helyigénye a rajzoló mértanával (occupiedTextBoxes: a fájl- és előnézetes doboz
    /// alatti megjegyzéssel együtt).
    static func outside(_ node: Idea) -> Outside {
        var result: Outside = (0, 0, 0)
        for area in occupiedTextBoxes(node) {
            result.top = max(result.top, -node.height / 2 - area.y0)
            result.bottom = max(result.bottom, area.y1 - node.height / 2)
            result.width = max(result.width, area.x1 - area.x0)
        }
        return result
    }

    /// - `known`: a lapon már meglévő dobozok azonosítói (a `parent` rájuk is mutathat; `inside` nem).
    /// - `leaf`: a nem konténer doboz mérete.
    /// - `outside`: a doboz (konténer is) neve és megjegyzése a doboz mérete mellett; az elrendezés ezzel a nagyobb
    ///   helyigénnyel számol, a `corner` a doboz saját bal felső sarka marad.
    func placement(known: Set<String>, leaf: (Int) -> (w: Double, h: Double),
                   outside: (Int, (w: Double, h: Double)) -> Outside = { _, _ in (0, 0, 0) }) throws -> Placement {
        let index = Dictionary(nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Konténerek: gyermeklista.
        var children = [[Int]](repeating: [], count: nodes.count)
        var top: [Int] = []
        for (i, node) in nodes.enumerated() {
            guard let inside = node.inside else { top.append(i); continue }
            if let container = index[inside] {
                guard container != i else { throw OutlineError("Node \"\(node.id)\" cannot be inside itself.") }
                children[container].append(i)
            } else if known.contains(inside) {
                // Meglévő doboz a konténer: az új doboz a többivel együtt kap helyet, a hívó teszi a konténerbe.
                top.append(i)
            } else {
                throw OutlineError("`inside` of \"\(node.id)\" points to unknown node \"\(inside)\".")
            }
        }
        // Körök: a konténerláncon és a fa-szülők láncán.
        for (i, node) in nodes.enumerated() {
            var seen: Set<Int> = [i], current = i
            while let next = nodes[current].inside.flatMap({ index[$0] }) {
                guard seen.insert(next).inserted else { throw OutlineError("`inside` forms a cycle at node \"\(node.id)\".") }
                current = next
            }
            seen = [i]; current = i
            while let next = nodes[current].parent.flatMap({ index[$0] }) {
                guard seen.insert(next).inserted else { throw OutlineError("`parent` forms a cycle at node \"\(node.id)\".") }
                current = next
            }
            if let parent = node.parent, index[parent] == nil, !known.contains(parent) {
                throw OutlineError("`parent` of \"\(node.id)\" points to unknown node \"\(parent)\".")
            }
        }
        // Méretek (belülről kifelé) és helyek.
        var size = [(w: Double, h: Double)](repeating: (0, 0), count: nodes.count)
        // A helyigény (a doboz a nevével és megjegyzésével) és benne a doboz bal felső sarka.
        var foot = [(w: Double, h: Double)](repeating: (0, 0), count: nodes.count)
        var inset = [(x: Double, y: Double)](repeating: (0, 0), count: nodes.count)
        func reserve(_ i: Int) {
            let extra = outside(i, size[i])
            let width = max(size[i].w, extra.width)
            foot[i] = (width, size[i].h + extra.top + extra.bottom)
            inset[i] = ((width - size[i].w) / 2, extra.top)
        }
        var innerOffset = [(x: Double, y: Double)](repeating: (0, 0), count: nodes.count)
        var innerPlace = [[Int: (x: Double, y: Double)]](repeating: [:], count: nodes.count)
        func measure(_ i: Int) throws {
            let node = nodes[i]
            guard !children[i].isEmpty else { size[i] = leaf(i); reserve(i); return }
            let own = Self.textSize(node.text, font: node.style.fontSize ?? 16)
            for child in children[i] { try measure(child) }
            let inner = arrange(children[i], size: foot)
            let header = node.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : own.h - 12
            let width = max(inner.size.w + 2 * Self.padding, own.w)
            let height = header + inner.size.h + 2 * Self.padding
            guard width <= 4096, height <= 4096 else { throw OutlineError("Container \"\(node.id)\" is too large; split its content into several containers or sheets.") }
            size[i] = (width, height)
            innerOffset[i] = ((width - inner.size.w) / 2, header + Self.padding)
            innerPlace[i] = inner.place
            reserve(i)
        }
        for i in top { try measure(i) }
        let outer = arrange(top, size: foot)
        var corner = [(x: Double, y: Double)](repeating: (0, 0), count: nodes.count)
        // `at`: a helyigény bal felső sarka; a doboz ettől `inset`-tel beljebb.
        func settle(_ i: Int, _ at: (x: Double, y: Double)) {
            let box = (x: at.x + inset[i].x, y: at.y + inset[i].y)
            corner[i] = box
            for child in children[i] {
                let place = innerPlace[i][child] ?? (0, 0)
                settle(child, (box.x + innerOffset[i].x + place.x, box.y + innerOffset[i].y + place.y))
            }
        }
        for i in top { settle(i, outer.place[i] ?? (0, 0)) }
        return Placement(size: size, corner: corner, children: children, outer: outer.size)
    }

    private typealias Group = (size: (w: Double, h: Double), place: [Int: (x: Double, y: Double)])

    /// Egy csoport (a legfelső szint vagy egy konténer tartalma) elrendezése: a tagok bal felső sarka a csoport bal felső
    /// sarkához képest, és a csoport mérete. A csoporton belüli fa-szülők adják a fát (`grid`-nél nincs fa).
    private func arrange(_ members: [Int], size: [(w: Double, h: Double)]) -> Group {
        guard !members.isEmpty else { return ((0, 0), [:]) }
        let inGroup = Set(members)
        let byID = Dictionary(nodes.indices.map { (nodes[$0].id, $0) }, uniquingKeysWith: { first, _ in first })
        var kids: [Int: [Int]] = [:]
        var roots: [Int] = []
        for i in members {
            if layout != .grid, let parent = nodes[i].parent.flatMap({ byID[$0] }), inGroup.contains(parent) { kids[parent, default: []].append(i) }
            else { roots.append(i) }
        }
        switch layout {
        case .grid: return grid(members, size: size, strict: true)
        case .playful: return scatter(members, roots: roots, kids: kids, size: size) ?? grid(members, size: size, strict: false)
        case .radial: return kids.isEmpty ? grid(members, size: size, strict: false) : radial(members, roots: roots, kids: kids, size: size) ?? tree(roots, kids: kids, size: size)
        case .down, .right: return kids.isEmpty ? grid(members, size: size, strict: false) : tree(roots, kids: kids, size: size)
        case .layered:
            // A csoport tagjai közti minden vonal: a fa-szülők és a külön vonalak.
            var arrows: [(from: Int, to: Int)] = []
            for (parent, below) in kids { for child in below { arrows.append((parent, child)) } }
            for link in links { if let from = byID[link.from], let to = byID[link.to], from != to, inGroup.contains(from), inGroup.contains(to) { arrows.append((from, to)) } }
            return arrows.isEmpty ? grid(members, size: size, strict: false) : layers(members, arrows: arrows, size: size)
        }
    }

    /// Rétegzett elrendezés: a visszamutató vonalak (körök) kihagyásával minden doboz a leghosszabb odavezető út szerinti
    /// rétegbe kerül; a rétegeken belüli sorrendet a szomszéd rétegek súlypontja adja (kevesebb kereszteződés); a doboz
    /// a fölötte lévő szomszédai közepe alá igyekszik.
    private func layers(_ members: [Int], arrows: [(from: Int, to: Int)], size: [(w: Double, h: Double)]) -> Group {
        var out: [Int: [Int]] = [:]
        for arrow in arrows where !(out[arrow.from]?.contains(arrow.to) ?? false) { out[arrow.from, default: []].append(arrow.to) }
        // Visszamutató vonalak: mélységi bejárás a tagok sorrendjében; ami egy éppen bejárt dobozra mutat, kimarad.
        var state: [Int: Int] = [:], forward: [(from: Int, to: Int)] = []
        func visit(_ i: Int) {
            state[i] = 1
            for next in out[i] ?? [] {
                if state[next] == 1 { continue }
                forward.append((i, next))
                if state[next] == nil { visit(next) }
            }
            state[i] = 2
        }
        let targets = Set(arrows.map(\.to))
        for i in members where !targets.contains(i) && state[i] == nil { visit(i) }
        for i in members where state[i] == nil { visit(i) }
        // Réteg: a leghosszabb út hossza (a bejárás utáni vonalak körmentesek).
        var above: [Int: [Int]] = [:], below: [Int: [Int]] = [:]
        for arrow in forward { above[arrow.to, default: []].append(arrow.from); below[arrow.from, default: []].append(arrow.to) }
        var rank: [Int: Int] = [:]
        func level(_ i: Int) -> Int {
            if let known = rank[i] { return known }
            let value = (above[i] ?? []).map { level($0) + 1 }.max() ?? 0
            rank[i] = value
            return value
        }
        for i in members { _ = level(i) }
        var rows = [[Int]](repeating: [], count: (rank.values.max() ?? 0) + 1)
        for i in members { rows[rank[i]!].append(i) }
        // Sorrend a rétegen belül: a szomszéd réteg szerinti súlypont, lefelé és fölfelé felváltva.
        var spot: [Int: Double] = [:]
        for row in rows { for (n, i) in row.enumerated() { spot[i] = Double(n) } }
        func sweep(_ row: Int, by near: [Int: [Int]]) {
            var weight: [Int: Double] = [:]
            for i in rows[row] {
                let neighbours = near[i] ?? []
                weight[i] = neighbours.isEmpty ? spot[i]! : neighbours.reduce(0) { $0 + spot[$1]! } / Double(neighbours.count)
            }
            let sorted = rows[row].enumerated().sorted { (weight[$0.element]!, $0.offset) < (weight[$1.element]!, $1.offset) }.map(\.element)
            rows[row] = sorted
            for (n, i) in sorted.enumerated() { spot[i] = Double(n) }
        }
        for _ in 0..<4 {
            for row in rows.indices.dropFirst() { sweep(row, by: above) }
            for row in rows.indices.dropLast().reversed() { sweep(row, by: below) }
        }
        // Helyek: a doboz a fölötte lévő szomszédai közepe alá igyekszik, a sorban az előző után.
        var centre: [Int: Double] = [:], top: [Int: Double] = [:]
        var y = 0.0
        for row in rows {
            var cursor = -Double.infinity, packed = 0.0
            for i in row {
                let neighbours = above[i] ?? []
                let wish = neighbours.isEmpty ? packed + size[i].w / 2 : neighbours.reduce(0) { $0 + centre[$1]! } / Double(neighbours.count)
                let x = max(wish, cursor + size[i].w / 2)
                centre[i] = x; top[i] = y
                cursor = x + size[i].w / 2 + Self.siblingGap
                packed = cursor
            }
            y += (row.map { size[$0].h }.max() ?? 0) + Self.levelGap
        }
        let left = members.map { centre[$0]! - size[$0].w / 2 }.min() ?? 0, right = members.map { centre[$0]! + size[$0].w / 2 }.max() ?? 0
        var place: [Int: (x: Double, y: Double)] = [:]
        for i in members { place[i] = (centre[i]! - size[i].w / 2 - left, top[i]!) }
        return ((right - left, y - Self.levelGap), place)
    }

    /// Rács: közel négyzetes. Szigorúan minden cella egyforma (a legszélesebb és a legmagasabb doboz szerint); különben
    /// soronként a legmagasabb, oszloponként a legszélesebb elemhez igazítva.
    private func grid(_ members: [Int], size: [(w: Double, h: Double)], strict: Bool) -> Group {
        var place: [Int: (x: Double, y: Double)] = [:]
        let columns = members.count <= 3 ? members.count : Int(Double(members.count).squareRoot().rounded(.up))
        var widths = [Double](repeating: 0, count: columns), heights: [Double] = []
        for (n, i) in members.enumerated() {
            widths[n % columns] = max(widths[n % columns], size[i].w)
            if n % columns == 0 { heights.append(0) }
            heights[n / columns] = max(heights[n / columns], size[i].h)
        }
        if strict {
            widths = [Double](repeating: widths.max() ?? 0, count: widths.count)
            heights = [Double](repeating: heights.max() ?? 0, count: heights.count)
        }
        var lefts: [Double] = [], tops: [Double] = [], x = 0.0, y = 0.0
        for width in widths { lefts.append(x); x += width + Self.gridGap }
        for height in heights { tops.append(y); y += height + Self.gridGap }
        for (n, i) in members.enumerated() {
            let column = n % columns, row = n / columns
            place[i] = (lefts[column] + (widths[column] - size[i].w) / 2, tops[row] + (heights[row] - size[i].h) / 2)
        }
        return ((x - Self.gridGap, y - Self.gridGap), place)
    }

    /// Fa: mélység-irányban szintenként a legnagyobb elem ad helyet; szélesség-irányban a részfák a körvonaluk szerint
    /// tolódnak össze (szintenként csak akkora hely kell, amekkorát ott a két szomszédos részfa valóban elfoglal, így egy
    /// keskeny részfa a szomszédja szélesebb szintje alá / fölé csúszhat). A szülő a gyerekei közepe fölött áll.
    private func tree(_ roots: [Int], kids: [Int: [Int]], size: [(w: Double, h: Double)]) -> Group {
        var place: [Int: (x: Double, y: Double)] = [:]
        let across = layout == .right
        func breadth(_ i: Int) -> Double { across ? size[i].h : size[i].w }
        func depth(_ i: Int) -> Double { across ? size[i].w : size[i].h }
        var levels: [Double] = []
        func measure(_ i: Int, _ level: Int) {
            if levels.count <= level { levels.append(0) }
            levels[level] = max(levels[level], depth(i))
            for child in kids[i] ?? [] { measure(child, level + 1) }
        }
        for root in roots { measure(root, 0) }
        typealias Contour = [(lo: Double, hi: Double)]
        /// A testvérek egymás mellé tétele: mindegyik a lehető legközelebb az előzőkhöz. Visszaadja a helyüket (az első
        /// közepéhez mérve) és az együttes körvonalukat.
        func pack(_ contours: [Contour], gap: Double) -> (offsets: [Double], merged: Contour) {
            var offsets: [Double] = [], merged: Contour = []
            for contour in contours {
                var offset = 0.0
                if !merged.isEmpty {
                    offset = -Double.infinity
                    for level in 0..<min(merged.count, contour.count) { offset = max(offset, merged[level].hi + gap - contour[level].lo) }
                }
                offsets.append(offset)
                for (level, span) in contour.enumerated() {
                    if level < merged.count { merged[level] = (min(merged[level].lo, span.lo + offset), max(merged[level].hi, span.hi + offset)) }
                    else { merged.append((span.lo + offset, span.hi + offset)) }
                }
            }
            return (offsets, merged)
        }
        var shift: [Int: [Double]] = [:]
        /// A részfa körvonala szintenként, a gyökere közepéhez mérve.
        func shape(_ i: Int) -> Contour {
            let half = breadth(i) / 2
            let below = kids[i] ?? []
            guard !below.isEmpty else { return [(-half, half)] }
            let packed = pack(below.map(shape), gap: Self.siblingGap)
            let middle = (packed.offsets[0] + packed.offsets[packed.offsets.count - 1]) / 2
            shift[i] = packed.offsets.map { $0 - middle }
            return [(-half, half)] + packed.merged.map { ($0.lo - middle, $0.hi - middle) }
        }
        let whole = pack(roots.map(shape), gap: Self.rootGap)
        let low = whole.merged.map(\.lo).min() ?? 0, high = whole.merged.map(\.hi).max() ?? 0
        var starts: [Double] = [], offset = 0.0
        for level in levels { starts.append(offset); offset += level + Self.levelGap }
        func put(_ i: Int, _ centre: Double, _ level: Int) {
            let a = centre - breadth(i) / 2, d = starts[level]
            place[i] = across ? (d, a) : (a, d)
            for (n, child) in (kids[i] ?? []).enumerated() { put(child, centre + (shift[i]?[n] ?? 0), level + 1) }
        }
        for (n, root) in roots.enumerated() { put(root, whole.offsets[n] - low, 0) }
        let wide = high - low, deep = offset - Self.levelGap
        return (across ? (deep, wide) : (wide, deep), place)
    }

    /// Sugaras: gyökerenként egy kör – a gyökér középen, a szintek gyűrűkön, a szögtartomány a levelek számával arányos.
    private func radial(_ members: [Int], roots: [Int], kids: [Int: [Int]], size: [(w: Double, h: Double)]) -> Group? {
        func diagonal(_ i: Int) -> Double { (size[i].w * size[i].w + size[i].h * size[i].h).squareRoot() }
        var centre: [Int: (x: Double, y: Double)] = [:]
        var left = 0.0
        for root in roots {
            var weight: [Int: Double] = [:]
            func weigh(_ i: Int) -> Double {
                let below = kids[i] ?? []
                weight[i] = below.isEmpty ? 1 : below.map(weigh).reduce(0, +)
                return weight[i]!
            }
            _ = weigh(root)
            var levels: [[Int]] = [], frontier = [root]
            while !frontier.isEmpty { levels.append(frontier); frontier = frontier.flatMap { kids[$0] ?? [] } }
            var radius = [0.0]
            for level in 1..<max(1, levels.count) {
                let inner: Double = levels[level - 1].map(diagonal).max() ?? 0
                let outer: Double = levels[level].map(diagonal).max() ?? 0
                let step: Double = inner / 2 + outer / 2 + 48
                var ring = 0.0
                for i in levels[level] { ring += diagonal(i) + 28 }
                radius.append(max(radius[level - 1] + step, ring / (2 * Double.pi)))
            }
            var local: [Int: (x: Double, y: Double)] = [:]
            func put(_ i: Int, _ level: Int, _ from: Double, _ to: Double) {
                let angle = (from + to) / 2
                local[i] = level == 0 ? (0, 0) : (radius[level] * cos(angle), radius[level] * sin(angle))
                var start = from
                for child in kids[i] ?? [] {
                    let share = (to - from) * weight[child]! / weight[i]!
                    put(child, level + 1, start, start + share)
                    start += share
                }
            }
            put(root, 0, -.pi / 2, 1.5 * .pi)
            let minX = local.map { $0.value.x - size[$0.key].w / 2 }.min() ?? 0
            let maxX = local.map { $0.value.x + size[$0.key].w / 2 }.max() ?? 0
            for (i, point) in local { centre[i] = (point.x - minX + left, point.y) }
            left += maxX - minX + 2 * Self.rootGap
        }
        return separated(members, centre: centre, size: size)
    }

    /// Játékos: a gyökerek laza spirálon, a gyermekek a szülőjük körül véletlen irányban és távolságra szórva; utána a
    /// fedések szétcsúsznak. A „véletlen” a doboz-azonosítókból számolt mag, így ugyanaz a vázlat ugyanúgy rajzolódik.
    private func scatter(_ members: [Int], roots: [Int], kids: [Int: [Int]], size: [(w: Double, h: Double)]) -> Group? {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        for i in members { for scalar in nodes[i].id.unicodeScalars { seed = (seed ^ UInt64(scalar.value)) &* 0x0000_0100_0000_01B3 } }
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        func diagonal(_ i: Int) -> Double { (size[i].w * size[i].w + size[i].h * size[i].h).squareRoot() }
        let average = members.map(diagonal).reduce(0, +) / Double(members.count)
        var centre: [Int: (x: Double, y: Double)] = [:]
        for (n, root) in roots.enumerated() {
            // Aranyszög-spirál: a gyökerek egyenletesen, de nem rácsban terülnek szét.
            let angle = Double(n) * 2.399_963 + random() * 0.6
            let distance = (average + 90) * 1.5 * Double(n).squareRoot()
            centre[root] = (distance * cos(angle), distance * sin(angle) * 0.75)
            var frontier = [root]
            while !frontier.isEmpty {
                var next: [Int] = []
                for parent in frontier {
                    let below = kids[parent] ?? []
                    let turn = random() * 2 * .pi
                    for (k, child) in below.enumerated() {
                        let angle = turn + 2 * .pi * (Double(k) + random() * 0.5) / Double(below.count)
                        let distance = (diagonal(parent) + diagonal(child)) / 2 + 36 + random() * 70
                        let from = centre[parent]!
                        centre[child] = (from.x + distance * cos(angle), from.y + distance * sin(angle) * 0.8)
                        next.append(child)
                    }
                }
                frontier = next
            }
        }
        return separated(members, centre: centre, size: size)
    }

    /// A középpontokból a csoport: az egymást fedő (vagy túl közeli) dobozok szétcsúsznak; nil, ha nem sikerült.
    /// Kis csoportnál minden pár sorra kerül körönként; `separateByGridFrom` doboz fölött csak a közeli párok (térbeli
    /// rács a kör eleji helyekből): 1000 dobozon a teljes páros bejárás 400 körrel percekig tartott (2026-12-11).
    /// A rács elavulhat a körön belül (a dobozok közben csúsznak), de a kör csak akkor „tiszta”, ha semmi nem mozdult,
    /// akkor pedig a rács pontos volt.
    private static let separateByGridFrom = 200
    private func separated(_ members: [Int], centre start: [Int: (x: Double, y: Double)], size: [(w: Double, h: Double)]) -> Group? {
        let count = members.count
        guard count > 0 else { return nil }
        var xs = [Double](repeating: 0, count: count), ys = xs
        for (n, i) in members.enumerated() {
            guard let point = start[i] else { return nil }
            xs[n] = point.x; ys[n] = point.y
        }
        let w = members.map { size[$0].w }, h = members.map { size[$0].h }
        let margin = 26.0
        // Egy pár: ha fedik egymást, a kisebb átfedés irányában szétcsúsznak; igaz, ha mozdultak.
        func push(_ a: Int, _ b: Int) -> Bool {
            let dx = xs[b] - xs[a], dy = ys[b] - ys[a]
            let overX = (w[a] + w[b]) / 2 + margin - abs(dx), overY = (h[a] + h[b]) / 2 + margin - abs(dy)
            guard overX > 0, overY > 0 else { return false }
            if overX < overY {
                let push = overX / 2 + 0.5, way = dx < 0 ? -1.0 : 1.0
                xs[a] -= way * push; xs[b] += way * push
            } else {
                let push = overY / 2 + 0.5, way = dy < 0 ? -1.0 : 1.0
                ys[a] -= way * push; ys[b] += way * push
            }
            return true
        }
        // Nagy csoport túl sűrű kiindulásból (játékos szórás: ezer doboz néhány doboznyi helyen) a szétcsúsztatással nem
        // terül szét 400 kör alatt: előbb a középpontok a közepük körül akkorára nyúlnak, hogy a dobozok elférjenek.
        if count >= Self.separateByGridFrom {
            var need = 0.0
            for n in 0..<count { need += (w[n] + margin) * (h[n] + margin) }
            let have = max(1, (xs.max()! - xs.min()!) * (ys.max()! - ys.min()!))
            let stretch = (need * 2 / have).squareRoot()
            if stretch > 1 {
                let midX = xs.reduce(0, +) / Double(count), midY = ys.reduce(0, +) / Double(count)
                for n in 0..<count { xs[n] = midX + (xs[n] - midX) * stretch; ys[n] = midY + (ys[n] - midY) * stretch }
            }
        }
        struct Cell: Hashable { var x: Int, y: Int }
        let cellW = (w.max() ?? 0) + margin + 1, cellH = (h.max() ?? 0) + margin + 1
        var clean = false
        for _ in 0..<400 where !clean {
            clean = true
            if count < Self.separateByGridFrom {
                for a in 0..<count { for b in (a + 1)..<count where push(a, b) { clean = false } }
                continue
            }
            var grid: [Cell: [Int]] = [:]
            var cells = [Cell](repeating: Cell(x: 0, y: 0), count: count)
            for n in 0..<count {
                cells[n] = Cell(x: Int((xs[n] / cellW).rounded(.down)), y: Int((ys[n] / cellH).rounded(.down)))
                grid[cells[n], default: []].append(n)
            }
            var near: [Int] = []
            for a in 0..<count {
                near.removeAll(keepingCapacity: true)
                for dx in -1...1 { for dy in -1...1 {
                    for b in grid[Cell(x: cells[a].x + dx, y: cells[a].y + dy)] ?? [] where b > a { near.append(b) }
                } }
                near.sort()
                for b in near where push(a, b) { clean = false }
            }
        }
        guard clean else { return nil }
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        for n in 0..<count {
            minX = min(minX, xs[n] - w[n] / 2); maxX = max(maxX, xs[n] + w[n] / 2)
            minY = min(minY, ys[n] - h[n] / 2); maxY = max(maxY, ys[n] + h[n] / 2)
        }
        var place: [Int: (x: Double, y: Double)] = [:]
        for (n, i) in members.enumerated() { place[i] = (xs[n] - w[n] / 2 - minX, ys[n] - h[n] / 2 - minY) }
        return ((maxX - minX, maxY - minY), place)
    }

    /// A doboz mérete a szövegéből: szavanként tördelve a rendszerbetű mért szélességeivel (a szerkesztő a dobozban
    /// ugyanígy tördel; a becslés szándékosan bő, hogy a szöveg ne lógjon ki).
    static func textSize(_ text: String, shape: String? = nil, font base: Double = 16) -> (w: Double, h: Double) {
        let limit = (text.count > 160 ? 380.0 : 250.0) * max(1, base / 16)
        var widest = 0.0, height = 0.0
        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            var scale = 1.0
            if line.hasPrefix("#") { scale = 1.4; line = String(line.drop { $0 == "#" || $0 == " " }) }
            line = line.replacingOccurrences(of: #"[*_`~]"#, with: "", options: .regularExpression)
            let font = base * scale
            var rows = 1, row = 0.0
            let space = sansWidth(" ", size: font, weight: 600)
            for word in line.split(separator: " ") {
                let width = min(limit, sansWidth(String(word), size: font, weight: 600))
                if row > 0, row + space + width > limit { rows += 1; widest = max(widest, row); row = width }
                else { row += (row > 0 ? space : 0) + width }
            }
            widest = max(widest, row)
            height += Double(rows) * font * 1.4
        }
        var width = max(96, (widest * 1.06 + 40).rounded(.up)), tall = max(48, (height + 28).rounded(.up))
        // Nem téglalap alakban a szöveg helye kisebb.
        if let shape, shape != "rounded", shape != "rectangle" { width = (width * 1.35).rounded(.up); tall = (tall * 1.5).rounded(.up) }
        return (min(4096, width), min(4096, tall))
    }

    /// A doboz mérete, amelyben a rajzoló már nem vágja le a szöveget: a becslés után a valódi tördeléssel ellenőrizve,
    /// lépésenként (10 %) nő mindkét irányban, legfeljebb háromszorosára. `nil`: így is kifér (vagy nem sima doboz).
    static func fitting(_ node: Idea, theme: Int?) -> (w: Double, h: Double)? {
        guard node.type == "box", node.file == nil, !node.fillsWithPreview, node.fitText != true,
              !node.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, labelOverflows(node, theme: theme) else { return nil }
        var probe = node
        for step in 1...20 {
            let factor = 1 + Double(step) * 0.1
            probe.width = min(4096, (node.width * factor).rounded(.up)); probe.height = min(4096, (node.height * factor).rounded(.up))
            if !labelOverflows(probe, theme: theme) { break }
        }
        return (probe.width, probe.height)
    }

    /// A vázlat dobozának mérete: a becslést a rajzoló tördelése igazítja (alakzat, nagybetűsítés, a téma betűje).
    static func grow(_ idea: inout Idea, theme: Int?) {
        if let size = fitting(idea, theme: theme) { idea.width = size.w; idea.height = size.h }
    }

    static func randomID() -> String {
        UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    }
}
