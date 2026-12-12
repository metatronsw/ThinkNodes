import Foundation

/// Derékszögű vonalak automatikus vezetése (docs/vonalvezetes-plan.md 3. szakasz). Tiszta geometria: dobozok
/// (akadályok) és vonalvégek a bemenet, vonalanként töréspont-lista a kimenet. A rajzolók nem hívják: az eredmény a
/// vonal `via` mezőjébe kerül, és azt rajzolják (OrthoLine.swift, geometry.js orthoRoute).
///
/// Lépések: 1. ritka rács a dobozok margóval növelt széleiből, a szomszédos dobozok közti rések közepéből és a végek
/// helyéből; 2. vonalanként A* a rácson (hossz + törés + kereszteződés + közös sáv költsége); 3. sávkiosztás: az egy
/// sávban futó szakaszok egymás mellé kerülnek, a doboz oldalán a csatlakozási pontok szétosztva.

package enum RouteSide: String, CaseIterable, Sendable {
    case right, bottom, left, top
    /// Az oldalról kifelé mutató irány (0: +x, 1: +y, 2: −x, 3: −y).
    var direction: Int { switch self { case .right: 0; case .bottom: 1; case .left: 2; case .top: 3 } }
}

/// Akadály: egy doboz téglalapja. `dot`: csomópont (kicsi, a saját vonalai a közepébe futnak).
package struct RouteObstacle: Sendable {
    package var id: String
    package var x0: Double, y0: Double, x1: Double, y1: Double
    package var parent: String?
    package var dot: Bool
    /// A doboz, amelynek a dobozon kívüli szövege (neve, megjegyzése) ez az akadály: a saját vonalainak nem akadály.
    package var owner: String?

    package init(id: String, x0: Double, y0: Double, x1: Double, y1: Double, parent: String? = nil, dot: Bool = false, owner: String? = nil) {
        self.id = id; self.x0 = x0; self.y0 = y0; self.x1 = x1; self.y1 = y1; self.parent = parent; self.dot = dot; self.owner = owner
    }
}

/// Vonalvég. `node`: a doboz, amelyre kötődik (híján szabad vég). `centre`: a vég helye – doboznál a közepe, rögzített
/// helynél (`pinned`: szabad vég, csomópont, a dobozon belüli szabad hely) maga a pont. `sides`: a megengedett oldalak.
package struct RouteEnd: Sendable {
    package var node: String?
    package var centre: Point
    package var pinned: Bool
    package var sides: Set<RouteSide>?

    package init(node: String? = nil, centre: Point, pinned: Bool = false, sides: Set<RouteSide>? = nil) {
        self.node = node; self.centre = centre; self.pinned = pinned; self.sides = sides
    }
}

package struct RouteLine: Sendable {
    package var id: String
    package var source: RouteEnd
    package var target: RouteEnd
    package var width: Double
    /// Közös törzs (docs/vonalvezetes-plan.md 8.): az azonos jelű vonalak a szétválásig egy úton futnak.
    package var bundle: String?

    package init(id: String, source: RouteEnd, target: RouteEnd, width: Double = 2, bundle: String? = nil) {
        self.id = id; self.source = source; self.target = target; self.width = width; self.bundle = bundle
    }
}

package struct RouteOptions: Sendable {
    /// A vonalak távolsága a dobozoktól.
    package var margin: Double = 16
    /// Az egymás mellett futó vonalak távolsága.
    package var spacing: Double = 12
    /// A doboz körüli sáv, amelybe vonal nem léphet (a dobozok közti szűk résben ennyi a legkisebb távolság).
    package var clear: Double = 6
    /// Időkorlát: ha letelik, a még hátralévő vonalak nem számolódnak újra (`RouteResult.unfinished`).
    package var deadline: Date?
    /// Megszakítás kívülről (pl. a kérő bontotta a kapcsolatot): vonalanként kérdezi; `true` után ugyanúgy leáll.
    package var cancelled: (@Sendable () -> Bool)?

    package init(margin: Double = 16, spacing: Double = 12) {
        self.margin = min(80, max(8, margin)); self.spacing = min(60, max(4, spacing))
        clear = min(6, self.margin / 2)
    }
}

package struct RouteResult: Sendable {
    /// Vonalanként a töréspontok (a forrástól a cél felé).
    package var via: [String: [Point]] = [:]
    /// Vonalak, amelyeknek nem volt szabad útja (töréspont nélkül maradnak).
    package var blocked: [String] = []
    /// Egymásba ágyazott dobozok közti vonalak: egyenesen rajzolódnak, töréspont nélkül.
    package var nested: [String] = []
    /// Az időkorlát vagy a megszakítás miatt sorra nem került vonalak (a mostani útjuk marad).
    package var unfinished: [String] = []
}

/// A vonalak vezetése. `fixed`: a nem újraszámolt derékszögű vonalak rajzolt útjai (a sávkiosztás kikerüli őket).
package func routeLines(obstacles: [RouteObstacle], lines: [RouteLine], fixed: [[Point]] = [], options: RouteOptions = RouteOptions()) -> RouteResult {
    var router = LineRouter(obstacles: obstacles, lines: lines, fixed: fixed, options: options)
    return router.run()
}

private struct Heap {
    private var items: [(f: Double, g: Double, state: Int32)] = []
    var isEmpty: Bool { items.isEmpty }
    var top: Double { items[0].f }
    mutating func removeAll() { items.removeAll(keepingCapacity: true) }
    mutating func push(_ f: Double, _ g: Double, _ state: Int32) {
        items.append((f, g, state))
        var i = items.count - 1
        while i > 0 {
            let up = (i - 1) / 2
            if items[up].f < items[i].f || (items[up].f == items[i].f && items[up].g >= items[i].g) { break }
            items.swapAt(up, i); i = up
        }
    }
    mutating func pop() -> (f: Double, g: Double, state: Int32) {
        let first = items[0], last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var i = 0
            while true {
                let l = 2 * i + 1, r = l + 1
                var small = i
                if l < items.count && (items[l].f < items[small].f || (items[l].f == items[small].f && items[l].g > items[small].g)) { small = l }
                if r < items.count && (items[r].f < items[small].f || (items[r].f == items[small].f && items[r].g > items[small].g)) { small = r }
                if small == i { break }
                items.swapAt(small, i); i = small
            }
        }
        return first
    }
}

private struct LineRouter {
    let obstacles: [RouteObstacle]
    let lines: [RouteLine]
    let fixed: [[Point]]
    let options: RouteOptions
    let byID: [String: Int]
    /// Doboz → a dobozon kívüli szövegeinek akadályai.
    let texts: [String: [Int]]

    // Rács.
    var xs: [Double] = [], ys: [Double] = []
    var xWeight: [Double] = [], yWeight: [Double] = []
    var nx = 0, ny = 0
    /// Akadályok száma a rácspontban, a vízszintes (→ i+1) és a függőleges (→ j+1) rácsszakaszon.
    var nodeBlock: [Int16] = [], hBlock: [Int16] = [], vBlock: [Int16] = []
    /// A már levezetett vonalak: hány fut a rácsszakaszon, és hány megy át a ponton vízszintesen / függőlegesen.
    var hUse: [Int16] = [], vUse: [Int16] = [], hThrough: [Int16] = [], vThrough: [Int16] = []
    /// A rácsszakaszon futó közös törzsek jelei (a saját törzsével a vonal költség nélkül fut együtt).
    var bundleUse: [Int: Set<String>] = [:]
    /// Rácspont → az ott áthaladó kötegek.
    var bundleNodes: [Int: Set<String>] = [:]
    /// Köteg → a közös doboz kilépési pontja (rácspont, irány), amelyet az első vonala választott.
    var bundlePort: [String: (node: Int, direction: Int)] = [:]
    /// Köteg → a törzs rácspontjai: az első megtört vonalának a közös dobozhoz eső egyenes szakasza (a törés pontja nélkül)
    /// és annak egyenes folytatása. Itt a köteg vonala csak drágán fordulhat el: a tagok egy helyen, a törzs végén
    /// (közös elágazási oszlopban) ágaznak le, nem mindegyik a saját céljánál.
    var bundleTrunk: [String: Set<Int>] = [:]
    /// Nagy rácson (`thin`) a keresés csak a kiválasztott sávokon (és a vonal saját sávjain) fordulhat; a foglaltság és
    /// a tiltások a teljes (finom) rácson maradnak. Kis rácson minden sáv él: a keresés a régi.
    var laneX: [Bool] = [], laneY: [Bool] = []
    var thin = false
    /// A szemben álló dobozok közti rések közepe a rés szélességével (a szűk rés sávja ritkításkor is megmarad).
    var gapX: [(Double, Double)] = [], gapY: [(Double, Double)] = []
    static let thinAbove = 60_000, thinTarget = 45_000, greed = 1.2
    // A* munkaterület (vonalanként bélyeggel érvényesítve, törlés nélkül).
    var best: [Double] = [], from: [Int32] = [], stamp: [Int32] = []
    var heap = Heap()

    static let bend = 40.0, crossing = 26.0, share = 0.18
    /// A köteg törzséről nem az elágazási pontban leforduló vonal többletköltsége (`bundleTrunk`): ennyi kerülőt még megér
    /// a közös oszlop; ha a cél ennél jobban mellette van (pl. a doboz és az oszlop között), a vonal korábban fordul.
    static let forkBend = 160.0

    init(obstacles: [RouteObstacle], lines: [RouteLine], fixed: [[Point]], options: RouteOptions) {
        self.obstacles = obstacles; self.lines = lines; self.fixed = fixed; self.options = options
        byID = Dictionary(obstacles.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        var texts: [String: [Int]] = [:]
        for (index, o) in obstacles.enumerated() { if let owner = o.owner { texts[owner, default: []].append(index) } }
        self.texts = texts
    }

    // MARK: Rács

    /// Az akadály tiltott téglalapja (a doboz a `clear` sávval; a csomópont kis négyzet).
    func keepOut(_ o: RouteObstacle) -> (x0: Double, y0: Double, x1: Double, y1: Double) {
        if o.dot {
            let cx = (o.x0 + o.x1) / 2, cy = (o.y0 + o.y1) / 2, r = max(4, (o.x1 - o.x0) / 2 + 2)
            return (cx - r, cy - r, cx + r, cy + r)
        }
        return (o.x0 - options.clear, o.y0 - options.clear, o.x1 + options.clear, o.y1 + options.clear)
    }

    mutating func buildGrid() {
        let m = options.margin
        // Érték és súly: a doboz melletti sáv kicsit drágább, mint a rés közepe vagy a végek vonala (egyenlő hosszú utak
        // közül így a rés közepén törő nyer).
        var xValues: [(Double, Double)] = [], yValues: [(Double, Double)] = []
        for o in obstacles where !o.dot {
            xValues.append((o.x0 - m, 1.03)); xValues.append((o.x1 + m, 1.03))
            yValues.append((o.y0 - m, 1.03)); yValues.append((o.y1 + m, 1.03))
        }
        // A résekhez a doboz a kívüli szövegével együtt számít (a szöveg nem külön tag: a párok száma nem nő).
        let boxes = obstacles.filter { !$0.dot && $0.owner == nil }.map { box -> RouteObstacle in
            var whole = box
            for index in texts[box.id] ?? [] {
                let t = obstacles[index]
                whole.x0 = min(whole.x0, t.x0); whole.y0 = min(whole.y0, t.y0); whole.x1 = max(whole.x1, t.x1); whole.y1 = max(whole.y1, t.y1)
            }
            return whole
        }
        for line in lines {
            for end in [line.source, line.target] {
                xValues.append((end.centre.x, 1)); yValues.append((end.centre.y, 1))
            }
            let straight = straightLanes(line)
            if let x = straight.x { xValues.append((x, 1)) }
            if let y = straight.y { yValues.append((y, 1)) }
        }
        // A szemben álló dobozok közti rés közepe (a szűk résben ez az egyetlen járható sáv).
        let limit = 640.0, least = 2 * options.clear + 2
        if boxes.count <= 1500 {
            for (index, a) in boxes.enumerated() {
                for b in boxes[(index + 1)...] {
                    let overlapY = min(a.y1, b.y1) + m > max(a.y0, b.y0) - m, overlapX = min(a.x1, b.x1) + m > max(a.x0, b.x0) - m
                    if overlapY {
                        let gap = max(b.x0 - a.x1, a.x0 - b.x1)
                        if gap > least && gap < limit { let x = (b.x0 > a.x1 ? a.x1 + b.x0 : b.x1 + a.x0) / 2; xValues.append((x, 1)); gapX.append((x, gap)) }
                    }
                    if overlapX {
                        let gap = max(b.y0 - a.y1, a.y0 - b.y1)
                        if gap > least && gap < limit { let y = (b.y0 > a.y1 ? a.y1 + b.y0 : b.y1 + a.y0) / 2; yValues.append((y, 1)); gapY.append((y, gap)) }
                    }
                }
            }
        }
        // Közös törzs: a köteg dobozától minden irányban a legközelebbi társ-végig tartó rés közepe külön sáv – itt áll a
        // közös elágazási oszlop (`forkColumn`); a doboz és a cél nem szemben álló pár, ezért a fenti résközép hiányozhat.
        let byBox = Dictionary(boxes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var ahead: [String: [Double]] = [:]
        for line in lines {
            guard let bundle = line.bundle, let hubID = bundle.split(separator: "|").first.map(String.init) else { continue }
            let other = line.source.node == hubID ? line.target : line.source
            guard let hub = byBox[hubID], let id = other.node, let o = byBox[id] else { continue }
            var gaps = ahead[bundle] ?? [.infinity, .infinity, .infinity, .infinity]
            if o.x0 > hub.x1 { gaps[0] = min(gaps[0], o.x0 - hub.x1) }
            if o.y0 > hub.y1 { gaps[1] = min(gaps[1], o.y0 - hub.y1) }
            if o.x1 < hub.x0 { gaps[2] = min(gaps[2], hub.x0 - o.x1) }
            if o.y1 < hub.y0 { gaps[3] = min(gaps[3], hub.y0 - o.y1) }
            ahead[bundle] = gaps
        }
        for (bundle, gaps) in ahead {
            guard let hub = bundle.split(separator: "|").first.flatMap({ byBox[String($0)] }) else { continue }
            for (direction, gap) in gaps.enumerated() where gap.isFinite && gap > least {
                switch direction {
                case 0: xValues.append((hub.x1 + gap / 2, 1)); gapX.append((hub.x1 + gap / 2, gap))
                case 1: yValues.append((hub.y1 + gap / 2, 1)); gapY.append((hub.y1 + gap / 2, gap))
                case 2: xValues.append((hub.x0 - gap / 2, 1)); gapX.append((hub.x0 - gap / 2, gap))
                default: yValues.append((hub.y0 - gap / 2, 1)); gapY.append((hub.y0 - gap / 2, gap))
                }
            }
        }
        func merged(_ values: [(Double, Double)]) -> (coordinates: [Double], weights: [Double]) {
            var coordinates: [Double] = [], weights: [Double] = []
            for (value, weight) in values.sorted(by: { $0.0 < $1.0 || ($0.0 == $1.0 && $0.1 < $1.1) }) {
                if let last = coordinates.last, value - last < 0.5 { weights[weights.count - 1] = min(weights[weights.count - 1], weight); continue }
                coordinates.append(value); weights.append(weight)
            }
            return (coordinates, weights)
        }
        (xs, xWeight) = merged(xValues); (ys, yWeight) = merged(yValues)
        nx = xs.count; ny = ys.count
        let count = nx * ny
        nodeBlock = [Int16](repeating: 0, count: count); hBlock = nodeBlock; vBlock = nodeBlock
        hUse = nodeBlock; vUse = nodeBlock; hThrough = nodeBlock; vThrough = nodeBlock
        for o in obstacles { mark(o, 1) }
        chooseLanes()
    }

    /// Nagy rácson a keresés sávjainak ritkítása. A sűrűn, szórtan álló dobozok minden széle külön sávot ad (két doboz
    /// → négy sáv tengelyenként), a rács így a dobozszám négyzetével nő, és a keresés ezen fullad meg. A sávok közül a
    /// legszabadabbak maradnak (amelyeken a legtöbb hely járható), egymástól legalább `t` távolságra; a szűk rések
    /// közepe mindig. A vonal saját sávjai (a végei és a kilépési pontjai) keresésenként adódnak hozzá.
    mutating func chooseLanes() {
        laneX = [Bool](repeating: true, count: nx); laneY = [Bool](repeating: true, count: ny)
        thin = nx * ny > Self.thinAbove
        guard thin else { return }
        // A szabadság mérésekor a konténerek nem számítanak (a bennük futó vonalaknak nem akadályok).
        let parents = Set(obstacles.compactMap(\.parent))
        let containers = obstacles.filter { parents.contains($0.id) }
        for o in containers { mark(o, -1) }
        var freeX = [Double](repeating: 0, count: nx), freeY = [Double](repeating: 0, count: ny)
        for j in 0..<ny {
            let height = (ys[min(j + 1, ny - 1)] - ys[max(j - 1, 0)]) / 2
            for i in 0..<nx where nodeBlock[j * nx + i] == 0 {
                freeX[i] += height; freeY[j] += (xs[min(i + 1, nx - 1)] - xs[max(i - 1, 0)]) / 2
            }
        }
        for o in containers { mark(o, 1) }
        func pick(_ values: [Double], _ free: [Double], _ gaps: [(Double, Double)], _ t: Double) -> [Bool] {
            var kept = [Bool](repeating: false, count: values.count)
            for (value, gap) in gaps where gap < 2 * options.margin + 4 { kept[index(value, in: values)] = true }
            let order = values.indices.sorted { free[$0] > free[$1] || (free[$0] == free[$1] && $0 < $1) }
            for i in order where !kept[i] && free[i] > 0 {
                var near = false, k = i - 1
                while k >= 0, values[i] - values[k] < t { if kept[k] { near = true; break }; k -= 1 }
                k = i + 1
                while !near, k < values.count, values[k] - values[i] < t { if kept[k] { near = true }; k += 1 }
                if !near { kept[i] = true }
            }
            return kept
        }
        var t = options.spacing
        while true {
            laneX = pick(xs, freeX, gapX, t); laneY = pick(ys, freeY, gapY, t)
            let cells = laneX.lazy.filter { $0 }.count * laneY.lazy.filter { $0 }.count
            if cells <= Self.thinTarget || t >= 48 { break }
            t *= 1.3
        }
    }

    /// Két egymással szemben álló doboz közös sávjának közepe (ha van): ezen a vonalon egyenes vonal köti össze őket,
    /// akkor is, ha a közepük nincs egy vonalban.
    func straightLanes(_ line: RouteLine) -> (x: Double?, y: Double?) {
        guard !line.source.pinned, !line.target.pinned, let a = host(line.source), let b = host(line.target) else { return (nil, nil) }
        func middle(_ a0: Double, _ a1: Double, _ b0: Double, _ b1: Double) -> Double? {
            let inset = min(8, (a1 - a0) / 4, (b1 - b0) / 4)
            let low = max(a0, b0) + inset, high = min(a1, b1) - inset
            return low <= high ? (low + high) / 2 : nil
        }
        return (middle(a.x0, a.x1, b.x0, b.x1), middle(a.y0, a.y1, b.y0, b.y1))
    }

    /// A legközelebbi rácsvonal sorszáma.
    func index(_ value: Double, in values: [Double]) -> Int {
        var low = 0, high = values.count - 1
        while low < high {
            let middle = (low + high) / 2
            if values[middle] < value { low = middle + 1 } else { high = middle }
        }
        if low > 0 && abs(values[low - 1] - value) <= abs(values[low] - value) { return low - 1 }
        return low
    }

    /// Az akadály felvétele (+1) vagy levétele (−1) a rács tiltásaiból.
    mutating func mark(_ o: RouteObstacle, _ delta: Int16) {
        let r = keepOut(o)
        // A téglalap belsejébe (szigorúan) eső rácsvonalak.
        var i0 = index(r.x0, in: xs), i1 = index(r.x1, in: xs), j0 = index(r.y0, in: ys), j1 = index(r.y1, in: ys)
        while i0 < nx && xs[i0] <= r.x0 { i0 += 1 }
        while i1 >= 0 && xs[i1] >= r.x1 { i1 -= 1 }
        while j0 < ny && ys[j0] <= r.y0 { j0 += 1 }
        while j1 >= 0 && ys[j1] >= r.y1 { j1 -= 1 }
        // Pontok a belsejében.
        if i0 <= i1 && j0 <= j1 { for j in j0...j1 { for i in i0...i1 { nodeBlock[j * nx + i] += delta } } }
        // Vízszintes szakaszok (i → i+1) a belső sorokban: amelyek nyílt szakasza belemetsz.
        if j0 <= j1 {
            let first = max(0, i0 - 1), last = min(nx - 2, i1)
            if first <= last {
                for j in j0...j1 { for i in first...last where xs[i + 1] > r.x0 && xs[i] < r.x1 { hBlock[j * nx + i] += delta } }
            }
        }
        if i0 <= i1 {
            let first = max(0, j0 - 1), last = min(ny - 2, j1)
            if first <= last {
                for i in i0...i1 { for j in first...last where ys[j + 1] > r.y0 && ys[j] < r.y1 { vBlock[j * nx + i] += delta } }
            }
        }
    }

    // MARK: Útkeresés

    /// A vonal számára nem akadály: a végeit tartalmazó konténerek, a saját csomópontjai, és a végdobozai kívüli szövege
    /// (a rajzoló a vonal végét a szövegen túl kezdi: clearOfText).
    func excluded(_ line: RouteLine) -> [Int] {
        var result: [Int] = []
        for end in [line.source, line.target] {
            guard let node = end.node, let own = byID[node] else { continue }
            result.append(contentsOf: texts[node] ?? [])
            if obstacles[own].dot { result.append(own) }
            var current = obstacles[own].parent, depth = 0
            while let id = current, let index = byID[id], depth < 64 { result.append(index); current = obstacles[index].parent; depth += 1 }
        }
        return Array(Set(result))
    }

    /// A vég doboza (ha dobozra kötött és nem csomópont).
    func host(_ end: RouteEnd) -> RouteObstacle? {
        guard let node = end.node, let index = byID[node], !obstacles[index].dot else { return nil }
        return obstacles[index]
    }

    func isAncestor(_ outer: String, of inner: String) -> Bool {
        var current = byID[inner].flatMap { obstacles[$0].parent }, depth = 0
        while let id = current, depth < 64 {
            if id == outer { return true }
            current = byID[id].flatMap { obstacles[$0].parent }; depth += 1
        }
        return false
    }

    /// A vég kilépési pontjai: (rácspont, a doboztól kifelé mutató irány, a doboz oldalán álló pont). Rögzített, doboz
    /// nélküli végnél egyetlen pont, irány nélkül (−1).
    func ports(_ end: RouteEnd, skipping: Set<Int>, straight: (x: Double?, y: Double?) = (nil, nil)) -> [(node: Int, direction: Int, side: Point)] {
        guard let box = host(end) else {
            let i = index(end.centre.x, in: xs), j = index(end.centre.y, in: ys)
            return nodeBlock[j * nx + i] > 0 ? [] : [(j * nx + i, -1, end.centre)]
        }
        let m = options.margin
        // Rögzített hely a dobozon belül: a kilépés a pont vonalában; különben a doboz közepének vonalában.
        let c = end.pinned ? end.centre : Point(x: (box.x0 + box.x1) / 2, y: (box.y0 + box.y1) / 2)
        var result: [(node: Int, direction: Int, side: Point)] = []
        // Oldalanként a közép vonalában, és (ha van) a másik véggel közös sáv vonalában is.
        var places: [(RouteSide, Point)] = []
        for side in RouteSide.allCases where end.sides?.contains(side) ?? true {
            places.append((side, c))
            if side == .right || side == .left, let y = straight.y, abs(y - c.y) > 0.5 { places.append((side, Point(x: c.x, y: y))) }
            if side == .top || side == .bottom, let x = straight.x, abs(x - c.x) > 0.5 { places.append((side, Point(x: x, y: c.y))) }
        }
        for (side, c) in places {
            let onSide: Point, exit: Point
            switch side {
            case .right: onSide = Point(x: box.x1, y: c.y); exit = Point(x: box.x1 + m, y: c.y)
            case .left: onSide = Point(x: box.x0, y: c.y); exit = Point(x: box.x0 - m, y: c.y)
            case .bottom: onSide = Point(x: c.x, y: box.y1); exit = Point(x: c.x, y: box.y1 + m)
            case .top: onSide = Point(x: c.x, y: box.y0); exit = Point(x: c.x, y: box.y0 - m)
            }
            let i = index(exit.x, in: xs), j = index(exit.y, in: ys)
            guard abs(xs[i] - exit.x) < 0.6, abs(ys[j] - exit.y) < 0.6, nodeBlock[j * nx + i] == 0 else { continue }
            // A doboztól a kilépési pontig tartó csonk nem mehet át más dobozon.
            let x0 = min(onSide.x, exit.x), x1 = max(onSide.x, exit.x), y0 = min(onSide.y, exit.y), y1 = max(onSide.y, exit.y)
            let free = obstacles.indices.allSatisfy { index in
                let o = obstacles[index]
                if o.id == box.id || skipping.contains(index) { return true }
                let r = keepOut(o)
                return !(x1 > r.x0 && x0 < r.x1 && y1 > r.y0 && y0 < r.y1)
            }
            if free { result.append((j * nx + i, side.direction, onSide)) }
        }
        return result
    }

    static let stepX = [1, 0, -1, 0], stepY = [0, 1, 0, -1]

    /// A* a rácson az `i0...i1` × `j0...j1` ablakban. Eredmény: a (finom) rácspontok sora a forrás kilépési pontjától a
    /// célig, és a két választott kilépés. Állapot: az élő sávok (`laneX` / `laneY`, a vonal saját sávjai; `all`:
    /// minden sáv) metszéspontja és az érkezés iránya; egy lépés a következő élő sávig megy, a közbeeső finom
    /// rácsszakaszok tiltását, foglaltságát és kereszteződéseit összegezve.
    mutating func search(_ number: Int32, starts: [(node: Int, direction: Int, side: Point)], goals: [(node: Int, direction: Int, side: Point)],
                         window: (i0: Int, i1: Int, j0: Int, j1: Int), bundle: String?, all: Bool = false)
        -> (path: [Int], start: (node: Int, direction: Int, side: Point), goal: (node: Int, direction: Int, side: Point))? {
        heap.removeAll()
        guard window.i0 <= window.i1, window.j0 <= window.j1 else { return nil }
        let m = options.margin
        var rankX = [Int32](repeating: -1, count: nx), rankY = [Int32](repeating: -1, count: ny)
        var ax: [Int] = [], ay: [Int] = []
        if all || !thin {
            ax = Array(window.i0...window.i1); ay = Array(window.j0...window.j1)
        } else {
            var ownX = Set<Int>(), ownY = Set<Int>()
            for end in starts + goals { ownX.insert(end.node % nx); ownY.insert(end.node / nx) }
            for i in window.i0...window.i1 where laneX[i] || ownX.contains(i) { ax.append(i) }
            for j in window.j0...window.j1 where laneY[j] || ownY.contains(j) { ay.append(j) }
        }
        for (rank, i) in ax.enumerated() { rankX[i] = Int32(rank) }
        for (rank, j) in ay.enumerated() { rankY[j] = Int32(rank) }
        let wide = ax.count, tall = ay.count
        guard wide > 0, tall > 0 else { return nil }
        // Ritkított sávokon a sávok súlya egyforma: a doboz melletti sáv 3%-os felára ott nem dönt (a ritkítás már
        // a legszabadabb sávot hagyta meg), viszont hosszú úton a becslést annyira alulmúlná, hogy a keresés szétterül.
        let even = thin && !all
        // …és a becslés kicsit túlsúlyozva (a talált út legfeljebb ennyivel drágább a legjobbnál): sok keresztezett
        // vonal között a pontos keresés minden kitérőt végigpróbálna.
        let greed = even ? Self.greed : 1
        let need = wide * tall * 4
        if best.count < need {
            let more = need - best.count
            best.append(contentsOf: repeatElement(0, count: more)); from.append(contentsOf: repeatElement(-1, count: more))
            stamp.append(contentsOf: repeatElement(-1, count: more))
        }
        func cell(_ node: Int) -> Int? {
            let ri = rankX[node % nx], rj = rankY[node / nx]
            return ri >= 0 && rj >= 0 ? Int(rj) * wide + Int(ri) : nil
        }
        let goalCells = goals.map { cell($0.node) ?? -1 }
        let goalPlaces = goals.map { (xs[$0.node % nx], ys[$0.node / nx]) }
        func estimate(_ cell: Int) -> Double {
            let x = xs[ax[cell % wide]], y = ys[ay[cell / wide]]
            var least = Double.infinity
            for goal in goalPlaces {
                let dx = abs(goal.0 - x), dy = abs(goal.1 - y)
                // Ha a cél egyik tengelyen sincs egy vonalban, legalább egy törés még kell.
                least = min(least, dx + dy + (dx > 0.5 && dy > 0.5 ? Self.bend : 0))
            }
            return least
        }
        func visit(_ state: Int, _ g: Double, _ parent: Int32) {
            if stamp[state] == number && best[state] <= g { return }
            stamp[state] = number; best[state] = g; from[state] = parent
            heap.push(g + estimate(state / 4) * greed, g, Int32(state))
        }
        for start in starts {
            guard let place = cell(start.node) else { continue }
            if start.direction < 0 { for d in 0..<4 { visit(place * 4 + d, 0, -1) } }
            else { visit(place * 4 + start.direction, m, -1) }
        }
        var found: (cost: Double, state: Int, goal: Int)?
        while !heap.isEmpty {
            if let found, heap.top >= found.cost { break }
            let item = heap.pop()
            let state = Int(item.state), place = state / 4, d = state % 4
            if stamp[state] != number || best[state] < item.g { continue }
            // Cél: a kilépési pontba a doboz felé (befelé) fordulva kell megérkezni; szemből nem lehet.
            for (index, goal) in goals.enumerated() where goalCells[index] == place {
                var total = item.g
                if goal.direction >= 0 {
                    let inward = (goal.direction + 2) % 4
                    if d == goal.direction { continue }
                    total += m + (d == inward ? 0 : Self.bend)
                }
                if found == nil || total < found!.cost { found = (total, state, index) }
            }
            let ri = place % wide, rj = place / wide, i = ax[ri], j = ay[rj]
            for nd in 0..<4 where nd != (d + 2) % 4 {
                let nri = ri + Self.stepX[nd], nrj = rj + Self.stepY[nd]
                guard nri >= 0, nri < wide, nrj >= 0, nrj < tall else { continue }
                let horizontal = nd % 2 == 0
                var cost = nd != d ? Self.bend : 0, blocked = false
                if nd != d, let bundle, bundleTrunk[bundle]?.contains(j * nx + i) == true { cost += Self.forkBend }
                if horizontal {
                    let target = ax[nri], step = target > i ? 1 : -1, weight = even ? 1 : yWeight[j]
                    var k = i
                    while k != target {
                        let next = k + step, node = j * nx + next, edge = j * nx + min(k, next)
                        if nodeBlock[node] > 0 || hBlock[edge] > 0 { blocked = true; break }
                        let length = abs(xs[next] - xs[k])
                        cost += length * weight
                        let used = hUse[edge]
                        if used > 0 {
                            // A saját törzsével (közös kötegével) futás nem kerül többe; más vonallal közös sáv igen.
                            let own = bundle.map { bundleUse[edge * 2]?.contains($0) == true } ?? false
                            cost += own ? -length * 0.05 : length * Self.share * Double(min(used, 4))
                        }
                        // A saját kötegéről leágazás nem kereszteződés.
                        if vThrough[node] > 0, !(bundle.map { bundleNodes[node]?.contains($0) == true } ?? false) { cost += Self.crossing }
                        k = next
                    }
                } else {
                    let target = ay[nrj], step = target > j ? 1 : -1, weight = even ? 1 : xWeight[i]
                    var k = j
                    while k != target {
                        let next = k + step, node = next * nx + i, edge = min(k, next) * nx + i
                        if nodeBlock[node] > 0 || vBlock[edge] > 0 { blocked = true; break }
                        let length = abs(ys[next] - ys[k])
                        cost += length * weight
                        let used = vUse[edge]
                        if used > 0 {
                            let own = bundle.map { bundleUse[edge * 2 + 1]?.contains($0) == true } ?? false
                            cost += own ? -length * 0.05 : length * Self.share * Double(min(used, 4))
                        }
                        if hThrough[node] > 0, !(bundle.map { bundleNodes[node]?.contains($0) == true } ?? false) { cost += Self.crossing }
                        k = next
                    }
                }
                if blocked { continue }
                visit((nrj * wide + nri) * 4 + nd, item.g + cost, Int32(state))
            }
        }
        guard let found else { return nil }
        var corners: [Int] = [], state = Int32(found.state), seed = 0
        while state >= 0 {
            let place = Int(state) / 4
            corners.append(ay[place / wide] * nx + ax[place % wide]); seed = Int(state) % 4; state = from[Int(state)]
        }
        corners.reverse()
        // A finom rács pontjai az élő sávok közti lépések mentén (a foglaltság ezeken számol).
        var path: [Int] = [corners[0]]
        for next in corners.dropFirst() {
            var now = path[path.count - 1]
            let step = now / nx == next / nx ? (next > now ? 1 : -1) : (next > now ? nx : -nx)
            while now != next { now += step; path.append(now) }
        }
        let first = path[0]
        guard let start = starts.first(where: { $0.node == first && ($0.direction < 0 || $0.direction == seed) }) else { return nil }
        return (path, start, goals[found.goal])
    }

    /// A köteg törzse (`bundleTrunk`) egy útból, a közös doboztól indulva (`path`: finom rácspontok): az első egyenes
    /// szakasz a törés pontja nélkül, és a törés utáni egyenes folytatása az első akadályig. Egyenes (törés nélküli) útból
    /// nincs törzs: a következő megtört vonal adja.
    func trunkNodes(_ path: [Int]) -> Set<Int>? {
        guard path.count >= 3 else { return nil }
        let step = path[1] - path[0]
        var k = 1
        while k + 1 < path.count && path[k + 1] - path[k] == step { k += 1 }
        guard k + 1 < path.count else { return nil }
        var trunk = Set(path[..<k])
        let corner = path[k], horizontal = abs(step) == 1
        var node = corner + step
        while node >= 0 && node < nx * ny && (!horizontal || node / nx == corner / nx) && nodeBlock[node] == 0 {
            trunk.insert(node); node += step
        }
        return trunk
    }

    /// A köteg közös elágazási oszlopa (`bundleTrunk`): a közös doboz kilépési pontjától (`port`) a kilépés irányában a
    /// legközelebbi társ-vég (a köteg többi vonalának másik doboza) felé eső rés közepéhez legközelebbi rácsvonalig tart a
    /// törzs; ezen, és az oszlopon túli egyenes folytatásán a köteg vonala csak drágán fordulhat. Nil, ha nincs előre eső
    /// társ-vég vagy a résben nincs rácsvonal.
    func forkColumn(_ bundle: String, port: (node: Int, direction: Int), hubAtSource: Bool) -> Set<Int>? {
        guard port.direction >= 0 else { return nil }
        let horizontal = port.direction % 2 == 0
        let sign = Double(horizontal ? Self.stepX[port.direction] : Self.stepY[port.direction])
        let step = horizontal ? Self.stepX[port.direction] : Self.stepY[port.direction] * nx
        let start = horizontal ? xs[port.node % nx] : ys[port.node / nx]
        var nearest = Double.infinity
        for line in lines where line.bundle == bundle {
            let other = hubAtSource ? line.target : line.source
            let edge: Double
            if let o = host(other) { edge = horizontal ? (sign > 0 ? o.x0 : o.x1) : (sign > 0 ? o.y0 : o.y1) }
            else { edge = horizontal ? other.centre.x : other.centre.y }
            let ahead = (edge - start) * sign
            if ahead > options.margin { nearest = min(nearest, ahead) }
        }
        guard nearest.isFinite else { return nil }
        // A rés közepéhez legközelebbi rácspont a kilépés sorában (a doboztól és a céltól legalább fél margónyira).
        var trunk = Set<Int>(), node = port.node, column: Int?, best = Double.infinity
        var walked: [Int] = []
        while node >= 0 && node < nx * ny && (!horizontal || node / nx == port.node / nx) && (node == port.node || nodeBlock[node] == 0) {
            let along = ((horizontal ? xs[node % nx] : ys[node / nx]) - start) * sign
            if along >= nearest - options.margin / 2 { break }
            if along > options.margin / 2, abs(along - nearest / 2) < best { best = abs(along - nearest / 2); column = node }
            walked.append(node); node += step
        }
        guard let column else { return nil }
        for item in walked { if item == column { break }; trunk.insert(item) }
        // Az oszlopon túli egyenes folytatás az első akadályig.
        node = column + step
        while node >= 0 && node < nx * ny && (!horizontal || node / nx == column / nx) && nodeBlock[node] == 0 { trunk.insert(node); node += step }
        return trunk
    }

    /// Az `occupy` visszavonása (a köteg első vonala az oszlophoz igazodva újra keres; a jelek csak tőle valók).
    mutating func release(_ path: [Int], bundle: String) {
        for (a, b) in zip(path, path.dropFirst()) {
            let horizontal = a / nx == b / nx, edge = min(a, b)
            if horizontal { hUse[edge] -= 1; hThrough[a] -= 1; hThrough[b] -= 1 }
            else { vUse[edge] -= 1; vThrough[a] -= 1; vThrough[b] -= 1 }
            bundleUse[edge * 2 + (horizontal ? 0 : 1)]?.remove(bundle)
            bundleNodes[a]?.remove(bundle); bundleNodes[b]?.remove(bundle)
        }
    }

    /// A levezetett út felvétele a foglaltságba (a későbbi vonalak költségéhez).
    mutating func occupy(_ path: [Int], bundle: String?) {
        for (a, b) in zip(path, path.dropFirst()) {
            let horizontal = a / nx == b / nx, edge = horizontal ? min(a, b) : min(a, b)
            if horizontal { hUse[edge] += 1; hThrough[a] += 1; hThrough[b] += 1 }
            else { vUse[edge] += 1; vThrough[a] += 1; vThrough[b] += 1 }
            if let bundle {
                bundleUse[edge * 2 + (horizontal ? 0 : 1), default: []].insert(bundle)
                bundleNodes[a, default: []].insert(bundle); bundleNodes[b, default: []].insert(bundle)
            }
        }
    }

    // MARK: Sávkiosztás

    struct Segment {
        var line: Int
        var horizontal: Bool
        /// A sáv helye (vízszintes szakasznál y, függőlegesnél x), és a szakasz két vége a sáv mentén.
        var coordinate: Double
        var low: Double, high: Double
        var pinned = false
        /// A doboz oldalára kötött szakasz megengedett tartománya (az oldal hossza a sarkok nélkül).
        var limit: ClosedRange<Double>?
        var turnLow = 0.0, turnHigh = 0.0, reachLow = 0.0, reachHigh = 0.0
        var bundle: String?
    }

    struct Routed {
        var line: Int
        var points: [Point]
        var sourceHost: RouteObstacle?, targetHost: RouteObstacle?
        var skipped: [Int]
    }

    /// Egy egyenesbe eső pontok és a nulla hosszú szakaszok nélkül.
    static func simplified(_ points: [Point]) -> [Point] {
        var result: [Point] = []
        for point in points {
            if let last = result.last, abs(last.x - point.x) < 0.01, abs(last.y - point.y) < 0.01 { continue }
            if result.count >= 2 {
                let a = result[result.count - 2], b = result[result.count - 1]
                if (abs(a.x - b.x) < 0.01 && abs(b.x - point.x) < 0.01) || (abs(a.y - b.y) < 0.01 && abs(b.y - point.y) < 0.01) {
                    result[result.count - 1] = point; continue
                }
            }
            result.append(point)
        }
        return result
    }

    func segments(of route: Routed) -> [Segment] {
        let points = route.points, line = lines[route.line]
        guard points.count >= 2 else { return [] }
        let inset = 8.0
        var result: [Segment] = []
        for k in 0..<(points.count - 1) {
            let a = points[k], b = points[k + 1], horizontal = abs(a.y - b.y) < 0.01
            var segment = Segment(line: route.line, horizontal: horizontal, coordinate: horizontal ? a.y : a.x,
                                  low: horizontal ? min(a.x, b.x) : min(a.y, b.y), high: horizontal ? max(a.x, b.x) : max(a.y, b.y), bundle: line.bundle)
            func attach(_ end: RouteEnd, _ box: RouteObstacle?) {
                guard let box, !end.pinned else { segment.pinned = true; return }
                let low = horizontal ? box.y0 : box.x0, high = horizontal ? box.y1 : box.x1
                let cut = min(inset, (high - low) / 4)
                let range = (low + cut)...(high - cut)
                if let now = segment.limit {
                    let from = max(now.lowerBound, range.lowerBound), to = min(now.upperBound, range.upperBound)
                    if from <= to { segment.limit = from...to }
                } else { segment.limit = range }
            }
            if k == 0 { attach(line.source, route.sourceHost) }
            if k == points.count - 2 { attach(line.target, route.targetHost) }
            // A szomszédos szakaszok iránya és hossza a két végen (a sorrendhez).
            func turn(_ corner: Point, _ far: Point) -> (Double, Double) {
                let delta = horizontal ? far.y - corner.y : far.x - corner.x
                return (delta > 0 ? 1 : delta < 0 ? -1 : 0, abs(delta))
            }
            let along = { (p: Point) in horizontal ? p.x : p.y }
            let before = k > 0 ? turn(a, points[k - 1]) : (0, 0), after = k < points.count - 2 ? turn(b, points[k + 2]) : (0, 0)
            if along(a) <= along(b) { (segment.turnLow, segment.reachLow) = before; (segment.turnHigh, segment.reachHigh) = after }
            else { (segment.turnLow, segment.reachLow) = after; (segment.turnHigh, segment.reachHigh) = before }
            result.append(segment)
        }
        return result
    }

    /// A sávban szabad tartomány a `coordinate` körül a `low...high` szakaszon (a dobozok tiltott sávjai között).
    func corridor(horizontal: Bool, coordinate: Double, low: Double, high: Double) -> (Double, Double) {
        var least = coordinate - 2000, most = coordinate + 2000
        for o in obstacles where !o.dot {
            let r = keepOut(o)
            let (a0, a1, c0, c1) = horizontal ? (r.x0, r.x1, r.y0, r.y1) : (r.y0, r.y1, r.x0, r.x1)
            guard a1 > low && a0 < high else { continue }
            if c0 < coordinate - 0.01 && c1 > coordinate + 0.01 { continue } // a sáv a dobozon belül fut: a vonalnak nem akadály
            if c1 <= coordinate + 0.01 { least = max(least, c1) }
            if c0 >= coordinate - 0.01 { most = min(most, c0) }
        }
        return (least, most)
    }

    func nudge(_ routes: [Routed]) -> [[Point]] {
        var all: [Segment] = [], owner: [(route: Int, index: Int)] = []
        for (r, route) in routes.enumerated() {
            for (k, segment) in segments(of: route).enumerated() { all.append(segment); owner.append((r, k)) }
        }
        // A helyükön maradó vonalak szakaszai: foglalt helyek.
        var taken: [(horizontal: Bool, coordinate: Double, low: Double, high: Double)] = []
        for path in fixed {
            for (a, b) in zip(path, path.dropFirst()) {
                if abs(a.y - b.y) < 0.01 { taken.append((true, a.y, min(a.x, b.x), max(a.x, b.x))) }
                else if abs(a.x - b.x) < 0.01 { taken.append((false, a.x, min(a.y, b.y), max(a.y, b.y))) }
            }
        }
        var coordinates = all.map(\.coordinate)
        // Sávonként: az átfedő szakaszok csoportjai.
        var lanes: [String: [Int]] = [:]
        for (index, segment) in all.enumerated() where segment.high - segment.low > 0.01 {
            lanes[(segment.horizontal ? "h" : "v") + String(Int((segment.coordinate * 2).rounded())), default: []].append(index)
        }
        for key in lanes.keys.sorted() {
            let members = lanes[key]!.sorted { all[$0].low < all[$1].low || (all[$0].low == all[$1].low && lines[all[$0].line].id < lines[all[$1].line].id) }
            var cluster: [Int] = [], reach = -Double.infinity
            func place(_ cluster: [Int]) -> [(Int, Double)] {
                guard let first = cluster.first else { return [] }
                let horizontal = all[first].horizontal, coordinate = all[first].coordinate
                let low = cluster.map { all[$0].low }.min()!, high = cluster.map { all[$0].high }.max()!
                // Közös törzs: az azonos jelű, ugyanonnan induló szakaszok egy helyet kapnak.
                var units: [[Int]] = [], unitOf: [String: Int] = [:]
                for index in cluster where !all[index].pinned {
                    if let bundle = all[index].bundle {
                        if let unit = unitOf[bundle] { units[unit].append(index); continue }
                        unitOf[bundle] = units.count
                    }
                    units.append([index])
                }
                let pinned = cluster.filter { all[$0].pinned }.map { all[$0].coordinate }
                    + taken.filter { $0.horizontal == horizontal && $0.high > low && $0.low < high && abs($0.coordinate - coordinate) < options.spacing * Double(units.count + 2) }.map(\.coordinate)
                if units.count <= 1 && pinned.isEmpty { return [] }
                guard !units.isEmpty else { return [] }
                func key(_ unit: [Int]) -> (Double, Double, Double, String) {
                    let s = all[unit[0]]
                    let first = s.turnLow + s.turnHigh
                    let second = (s.turnHigh < 0 ? s.high : s.turnHigh > 0 ? -s.high : 0) + (s.turnLow < 0 ? -s.low : s.turnLow > 0 ? s.low : 0)
                    let third = (s.turnHigh < 0 ? -s.reachHigh : s.turnHigh > 0 ? s.reachHigh : 0) + (s.turnLow < 0 ? -s.reachLow : s.turnLow > 0 ? s.reachLow : 0)
                    return (first, second, third, lines[s.line].id)
                }
                let ordered = units.sorted { key($0) < key($1) }
                var (least, most) = corridor(horizontal: horizontal, coordinate: coordinate, low: low, high: high)
                // A doboz oldalára kötött szakaszok: az oldal hosszán belül (ha a csoport tagjainak van közös tartománya).
                var common: ClosedRange<Double>?, disjoint = false
                for index in cluster { if let limit = all[index].limit {
                    if let now = common {
                        let a = max(now.lowerBound, limit.lowerBound), b = min(now.upperBound, limit.upperBound)
                        if a <= b { common = a...b } else { disjoint = true }
                    } else { common = limit }
                } }
                if let common, !disjoint { least = max(least, common.lowerBound); most = min(most, common.upperBound) }
                if most < least { least = coordinate; most = coordinate }
                let count = Double(ordered.count)
                let step = count > 1 ? min(options.spacing, (most - least) / (count - 1)) : options.spacing
                let start = min(max(coordinate - step * (count - 1) / 2, least), max(least, most - step * (count - 1)))
                // Helyek sorban; a foglalt helyek közelébe eső kimarad, amíg van hely.
                var slots: [Double] = [], position = start
                while slots.count < ordered.count && position <= most + 0.01 {
                    if !pinned.contains(where: { abs($0 - position) < step * 0.6 }) { slots.append(position) }
                    if step < 0.5 { break }
                    position += step
                }
                // Nem fért el a foglalt helyek kihagyásával: egyenletesen, a foglaltságtól függetlenül.
                if slots.count < ordered.count { slots = ordered.indices.map { start + step * Double($0) } }
                var result: [(Int, Double)] = []
                for (unit, slot) in zip(ordered, slots) { for index in unit {
                    var value = slot
                    if let limit = all[index].limit { value = min(max(value, limit.lowerBound), limit.upperBound) }
                    result.append((index, value))
                } }
                return result
            }
            var placed: [(Int, Double)] = []
            for index in members {
                if all[index].low >= reach - 0.01, !cluster.isEmpty { placed += place(cluster); cluster = [] ; reach = -Double.infinity }
                cluster.append(index); reach = max(reach, all[index].high)
            }
            placed += place(cluster)
            for (index, value) in placed { coordinates[index] = value }
        }
        // Az utak újraépítése a szakaszok új helyéből.
        var result = routes.map(\.points)
        var offset = 0
        for (r, route) in routes.enumerated() {
            let count = max(0, route.points.count - 1)
            defer { offset += count }
            guard count > 0 else { continue }
            var points = route.points
            for k in 0...count {
                let before = k > 0 ? offset + k - 1 : nil, after = k < count ? offset + k : nil
                for index in [before, after].compactMap({ $0 }) {
                    if all[index].horizontal { points[k].y = coordinates[index] } else { points[k].x = coordinates[index] }
                }
            }
            // Biztonsági ellenőrzés: az eltolt út sem mehet át dobozon; különben a rácson talált út marad.
            if clear(points, route: route) { result[r] = points }
        }
        return result
    }

    /// Az út nem megy át dobozon (a saját végei és az azokat tartalmazó konténerek kivételével).
    func clear(_ points: [Point], route: Routed) -> Bool {
        let skip = Set(route.skipped)
        for (k, (a, b)) in zip(points, points.dropFirst()).enumerated() {
            let x0 = min(a.x, b.x), x1 = max(a.x, b.x), y0 = min(a.y, b.y), y1 = max(a.y, b.y)
            for (index, o) in obstacles.enumerated() where !o.dot && !skip.contains(index) {
                if k == 0, o.id == route.sourceHost?.id { continue }
                if k == points.count - 2, o.id == route.targetHost?.id { continue }
                if x1 > o.x0 + 1 && x0 < o.x1 - 1 && y1 > o.y0 + 1 && y0 < o.y1 - 1 { return false }
            }
        }
        return true
    }

    // MARK: Futás

    mutating func run() -> RouteResult {
        var result = RouteResult()
        guard !lines.isEmpty else { return result }
        buildGrid()
        // Rövidebb vonalak előbb; azonos bemenetre azonos sorrend.
        func span(_ line: RouteLine) -> Double { abs(line.source.centre.x - line.target.centre.x) + abs(line.source.centre.y - line.target.centre.y) }
        let order = lines.indices.sorted { a, b in
            let (da, db) = (span(lines[a]), span(lines[b]))
            return da < db || (da == db && lines[a].id < lines[b].id)
        }
        var routes: [Routed] = []
        for (number, index) in order.enumerated() {
            let line = lines[index]
            // Időkorlát / megszakítás: a hátralévő vonalak útja a mostani marad.
            if options.deadline.map({ Date() >= $0 }) ?? false || options.cancelled?() == true {
                result.unfinished = order[number...].map { lines[$0].id }.sorted()
                break
            }
            if let a = line.source.node, let b = line.target.node, a == b || isAncestor(a, of: b) || isAncestor(b, of: a) { result.nested.append(line.id); continue }
            let skipped = excluded(line)
            for obstacle in skipped { mark(obstacles[obstacle], -1) }
            defer { for obstacle in skipped { mark(obstacles[obstacle], 1) } }
            let straight = straightLanes(line)
            var starts = ports(line.source, skipping: Set(skipped), straight: straight), goals = ports(line.target, skipping: Set(skipped), straight: straight)
            // Közös törzs: a köteg vonalai ugyanott hagyják el a közös dobozt, ahol az első (a legrövidebb) vonaluk.
            let hubAtSource = line.bundle.map { key in line.source.node.map { key.hasPrefix($0 + "|") } ?? false } ?? false
            if let bundle = line.bundle, let port = bundlePort[bundle] {
                if hubAtSource {
                    let same = starts.filter { $0.node == port.node && $0.direction == port.direction }
                    if !same.isEmpty { starts = same }
                } else {
                    let same = goals.filter { $0.node == port.node && $0.direction == port.direction }
                    if !same.isEmpty { goals = same }
                }
            }
            guard !starts.isEmpty, !goals.isEmpty else { result.blocked.append(line.id); continue }
            // Előbb a két vég környékén keres, csak utána az egész rácson.
            let reach = max(240, span(line) * 0.6)
            let x0 = min(line.source.centre.x, line.target.centre.x) - reach, x1 = max(line.source.centre.x, line.target.centre.x) + reach
            let y0 = min(line.source.centre.y, line.target.centre.y) - reach, y1 = max(line.source.centre.y, line.target.centre.y) + reach
            let near = (i0: xs.firstIndex { $0 >= x0 } ?? 0, i1: xs.lastIndex { $0 <= x1 } ?? nx - 1, j0: ys.firstIndex { $0 >= y0 } ?? 0, j1: ys.lastIndex { $0 <= y1 } ?? ny - 1)
            let whole = (i0: 0, i1: nx - 1, j0: 0, j1: ny - 1)
            var found = search(Int32(number * 4), starts: starts, goals: goals, window: near, bundle: line.bundle)
            if found == nil { found = search(Int32(number * 4 + 1), starts: starts, goals: goals, window: whole, bundle: line.bundle) }
            // Ritkított sávokon nincs út: a két vég környékén minden sávval (szűk hely, amelyet a ritkítás elzárt).
            if found == nil, thin { found = search(Int32(number * 4 + 2), starts: starts, goals: goals, window: near, bundle: line.bundle, all: true) }
            guard var found else { result.blocked.append(line.id); continue }
            occupy(found.path, bundle: line.bundle)
            if let bundle = line.bundle, bundlePort[bundle] == nil {
                bundlePort[bundle] = hubAtSource ? (found.start.node, found.start.direction) : (found.goal.node, found.goal.direction)
            }
            if let bundle = line.bundle, bundleTrunk[bundle] == nil {
                // A köteg első vonala: a közös oszlop a doboz és a legközelebbi társ-vég közti rés közepén (`forkColumn`);
                // az első vonal ehhez igazodva újra keres. Ha nincs ilyen rés, a törzs az első megtört vonal első szakasza.
                if let trunk = forkColumn(bundle, port: bundlePort[bundle]!, hubAtSource: hubAtSource) {
                    bundleTrunk[bundle] = trunk
                    release(found.path, bundle: bundle)
                    let port = bundlePort[bundle]!
                    let close = hubAtSource ? starts.filter { $0.node == port.node && $0.direction == port.direction } : starts
                    let into = hubAtSource ? goals : goals.filter { $0.node == port.node && $0.direction == port.direction }
                    if let again = search(Int32(number * 4 + 3), starts: close, goals: into, window: whole, bundle: bundle) { found = again }
                    occupy(found.path, bundle: bundle)
                } else if let trunk = trunkNodes(hubAtSource ? found.path : found.path.reversed()) {
                    bundleTrunk[bundle] = trunk
                }
            }
            var points = found.path.map { Point(x: xs[$0 % nx], y: ys[$0 / nx]) }
            // A doboz oldalán álló pont a rácspont vonalába igazítva: az egymáshoz fél képpontnál közelebbi rácsvonalak
            // egybeolvadnak, a csonk enélkül enyhén ferde volna (a sávkiosztás rossz irányúnak venné, és a vég elcsúszna).
            func aligned(_ end: (node: Int, direction: Int, side: Point), with point: Point) -> Point {
                end.direction % 2 == 0 ? Point(x: end.side.x, y: point.y) : Point(x: point.x, y: end.side.y)
            }
            if found.start.direction >= 0 { points.insert(aligned(found.start, with: points[0]), at: 0) }
            if found.goal.direction >= 0 { points.append(aligned(found.goal, with: points[points.count - 1])) }
            routes.append(Routed(line: index, points: Self.simplified(points), sourceHost: host(line.source), targetHost: host(line.target), skipped: skipped))
        }
        let nudged = nudge(routes)
        for (route, points) in zip(routes, nudged) {
            let line = lines[route.line]
            let path = Self.simplified(points)
            var via = Array(path.dropFirst().dropLast())
            if via.isEmpty, path.count == 2 {
                // Egyenes vonal: egy pont viszi a sáv helyét (a rajzoló ebből vetíti a két véget).
                via = [Point(x: (path[0].x + path[1].x) / 2, y: (path[0].y + path[1].y) / 2)]
            }
            result.via[line.id] = via
        }
        result.blocked.sort(); result.nested.sort()
        return result
    }
}

// MARK: - Lap szintű vezetés: mely vonalak számolódnak újra

/// Egy derékszögű vonal a lapon: a vezetéshez szükséges adatai és a mostani töréspontjai.
package struct SceneLine: Sendable {
    package var line: RouteLine
    package var via: [Point]
    /// A két vég közepe a töréspontok számolásakor (`Connection.viaAt`).
    package var ends: [Double]?
    /// Kézzel megadott töréspontok: az automatika kihagyja (csak név szerint kérve számolódik újra).
    package var manual: Bool

    package init(line: RouteLine, via: [Point] = [], ends: [Double]? = nil, manual: Bool = false) {
        self.line = line; self.via = via; self.ends = ends; self.manual = manual
    }
}

package struct SceneRouting: Sendable {
    /// Az újraszámolt vonalak töréspontjai és a végek közepe (`viaAt`).
    package var via: [String: [Point]] = [:]
    package var ends: [String: [Double]] = [:]
    /// Újraszámolt, de töréspont nélkül maradó vonalak: nincs szabad út (`blocked`), vagy egymásba ágyazott dobozok (`nested`).
    package var blocked: [String] = []
    package var nested: [String] = []
    /// Az időkorlát vagy a megszakítás miatt sorra nem került vonalak (az útjuk a régi marad).
    package var unfinished: [String] = []
}

/// A lap derékszögű vonalainak (részleges) újravezetése.
/// - `explicit`: név szerint kért vonalak (a kézi jelűek is újraszámolódnak).
/// - `changed`: a megváltozott (elmozdult, átméretezett, új, törölt) dobozok azonosítója és **régi** téglalapja (új
///   doboznál nil). Az érintett automatikus vonalak számolódnak újra: a dobozra kötöttek, az új helyén átfutók, a régi
///   helyét kikerülők, és minden vonal, amely most dobozon megy át vagy még nincs töréspontja.
/// - `all`: minden automatikus vonal.
/// A köteg érintett vonalával a köteg többi automatikus vonala is újraszámolódik: a közös kilépési pontot és elágazási
/// oszlopot csak az együtt vezetett tagok ismerik.
/// A többi derékszögű vonal a helyén marad, és foglalt sávként számít.
package func routeScene(obstacles: [RouteObstacle], lines: [SceneLine], explicit: Set<String> = [], changed: [String: RouteObstacle?] = [:],
                        all: Bool = false, options: RouteOptions = RouteOptions()) -> SceneRouting {
    let byID = Dictionary(obstacles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    func box(_ end: RouteEnd) -> OrthoBox {
        guard !end.pinned, let node = end.node, let o = byID[node], !o.dot else { return OrthoBox(x: end.centre.x, y: end.centre.y) }
        return OrthoBox(x: (o.x0 + o.x1) / 2, y: (o.y0 + o.y1) / 2, w: (o.x1 - o.x0) / 2, h: (o.y1 - o.y0) / 2)
    }
    func drawn(_ item: SceneLine) -> [Point] {
        let route = orthoRoute(box(item.line.source), box(item.line.target), via: item.via, ends: item.ends)
        return [route.from] + route.points + [route.to]
    }
    func ancestors(_ node: String?) -> Set<String> {
        var result = Set<String>(), current = node.flatMap { byID[$0]?.parent }, depth = 0
        while let id = current, depth < 64 { result.insert(id); current = byID[id]?.parent; depth += 1 }
        return result
    }
    func hits(_ path: [Point], _ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Bool {
        zip(path, path.dropFirst()).contains { a, b in max(a.x, b.x) > x0 && min(a.x, b.x) < x1 && max(a.y, b.y) > y0 && min(a.y, b.y) < y1 }
    }
    let reach = options.margin + options.spacing * 2
    let old = changed.values.compactMap { $0 }
    // A dobozok elmozdulása (régi → új közép): az együtt, ugyanannyival mozdult végű vonal töréspontjai érvényben maradnak.
    func shift(_ node: String?) -> Point? {
        guard let node, let before = changed[node] ?? nil, let now = byID[node] else { return nil }
        return Point(x: (now.x0 + now.x1 - before.x0 - before.x1) / 2, y: (now.y0 + now.y1 - before.y0 - before.y1) / 2)
    }
    var picked: [Bool] = []
    for item in lines {
        var affected = explicit.contains(item.line.id)
        if !affected && !item.manual {
            affected = all || item.via.isEmpty
            let a = item.line.source.node, b = item.line.target.node
            if !affected, a.map({ changed.keys.contains($0) }) == true || b.map({ changed.keys.contains($0) }) == true {
                let moved = (shift(a), shift(b))
                if let first = moved.0, let second = moved.1, abs(first.x - second.x) < 0.01, abs(first.y - second.y) < 0.01 {} else { affected = true }
            }
            if !affected {
                let path = drawn(item), skip = ancestors(a).union(ancestors(b))
                for o in obstacles where !o.dot && !skip.contains(o.id) && o.id != a && o.id != b && (o.owner == nil || (o.owner != a && o.owner != b)) {
                    if hits(path, o.x0 + 1, o.y0 + 1, o.x1 - 1, o.y1 - 1) { affected = true; break }
                }
                // A saját dobozán is átmehet (a doboz rácsúszott a töréspontokra): a két szélső szakasz kivételével.
                if !affected, path.count > 3 {
                    let middle = Array(path[1..<(path.count - 1)])
                    for id in [a, b].compactMap({ $0 }) { if let o = byID[id], !o.dot, hits(middle, o.x0 + 1, o.y0 + 1, o.x1 - 1, o.y1 - 1) { affected = true } }
                }
                if !affected { affected = old.contains { hits(path, $0.x0 - reach, $0.y0 - reach, $0.x1 + reach, $0.y1 + reach) } }
            }
        }
        picked.append(affected)
    }
    let hot = Set(zip(lines, picked).compactMap { $1 ? $0.line.bundle : nil })
    var chosen: [SceneLine] = [], fixed: [[Point]] = []
    for (item, affected) in zip(lines, picked) {
        if affected || (!item.manual && item.line.bundle.map(hot.contains) == true) { chosen.append(item) } else { fixed.append(drawn(item)) }
    }
    var result = SceneRouting()
    guard !chosen.isEmpty else { return result }
    let routed = routeLines(obstacles: obstacles, lines: chosen.map(\.line), fixed: fixed, options: options)
    for item in chosen {
        guard let via = routed.via[item.line.id] else { continue }
        let s = box(item.line.source), t = box(item.line.target)
        result.via[item.line.id] = via
        result.ends[item.line.id] = [s.x, s.y, t.x, t.y]
    }
    result.blocked = routed.blocked; result.nested = routed.nested; result.unfinished = routed.unfinished
    return result
}

// MARK: - Munkalap

package struct RouteSummary: Sendable {
    /// Az újraszámolt vonalak töréspontjainak száma, és a töréspont nélkül maradt vonalak.
    package var routed: [String: Int] = [:]
    package var blocked: [String] = []
    package var nested: [String] = []
    /// Az időkorlát miatt sorra nem került vonalak.
    package var unfinished: [String] = []
}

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
    /// Ennyi derékszögű vonaltól kötegel a lap magától, és ennyi egyforma vonal kell hozzá egy dobozon.
    package static let autoBundleFrom = 200, autoBundleSize = 3

    /// A lap derékszögű vonalainak kötegei (docs/nagy-lap-vonalvezetes-plan.md 3.; a szerkesztő párja: editor.js
    /// `lineBundles`). Vonal → köteg; a nem kötegelt vonal kimarad.
    /// - Vonalanként (`Connection.bundle`): `true` a forrás dobozánál kötegel, `false` sosem kötegel.
    /// - Kézi: az összefogott doboz (`bundle`) minden egyforma megjelenésű vonala (a forrás doboza az első).
    /// - Automatikus, nagy lapon (legalább `autoBundleFrom` derékszögű vonal): ha egy dobozból legalább `autoBundleSize`
    ///   egyforma megjelenésű vonal indul, vagy ennyi érkezik oda, azok egy köteg. Közös vég nélkül nincs összevonás
    ///   (nem látszana, melyik vonal hová megy), a kimenők és a bejövők külön kötegek, a kézi töréspontú vonal és a
    ///   csomópont (annak a vonalai már maguk elágazás) kimarad. Ha a vonal mindkét végén volna köteg, a nagyobbé lesz.
    package func lineBundles() -> [String: LineBundle] {
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [String: LineBundle] = [:], free: [Connection] = []
        for edge in edges where edge.type.isRouted && edge.bundle != false {
            if edge.bundle == true, let hub = edge.source, byID[hub].map({ !$0.isJunction }) == true {
                result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook, hub: hub, atSource: true)
            } else if let hub = edge.source, byID[hub]?.bundle == true { result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook, hub: hub, atSource: true) }
            else if edge.type != .circuit, let hub = edge.target.node, byID[hub]?.bundle == true { result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook, hub: hub, atSource: false) }
            else { free.append(edge) }
        }
        if result.count + free.count >= Self.autoBundleFrom { autoBundles(free, byID, into: &result) }
        // Circuit vonal: a becsatlakozó végen a rövid közös törzs csoportja (geometry.js lineBundles).
        for edge in free where edge.type == .circuit && result[edge.id] == nil && !edge.isManualRoute && edge.source != edge.target.node {
            guard edge.target.anchor == nil, edge.target.at == nil, let hub = edge.target.node, let node = byID[hub], !node.isJunction else { continue }
            result[edge.id] = LineBundle(key: hub + "|" + edge.bundleLook + "|tail", hub: hub, atSource: false, tail: true)
        }
        return result
    }

    private func autoBundles(_ free: [Connection], _ byID: [String: Idea], into result: inout [String: LineBundle]) {
        func ends(_ edge: Connection) -> (out: String?, into: String?) {
            guard !edge.isManualRoute, edge.source != edge.target.node else { return (nil, nil) }
            func hub(_ id: String?) -> String? { id.flatMap { byID[$0] }.flatMap { $0.isJunction ? nil : $0.id } }
            return (hub(edge.source).map { $0 + "|" + edge.bundleLook + "|out" }, hub(edge.target.node).map { $0 + "|" + edge.bundleLook + "|in" })
        }
        var sizes: [String: Int] = [:]
        for edge in free { let (out, into) = ends(edge); for key in [out, into] { if let key { sizes[key, default: 0] += 1 } } }
        for edge in free {
            let (out, into) = ends(edge)
            let leaving = out.map { sizes[$0] ?? 0 } ?? 0, arriving = into.map { sizes[$0] ?? 0 } ?? 0
            if let out, let hub = edge.source, leaving >= Self.autoBundleSize, leaving >= arriving { result[edge.id] = LineBundle(key: out, hub: hub, atSource: true) }
            else if let into, let hub = edge.target.node, arriving >= Self.autoBundleSize, edge.type != .circuit { result[edge.id] = LineBundle(key: into, hub: hub, atSource: false) }
        }
    }

    /// A lap dobozai akadályként (a csomópont pontként).
    /// A doboz neve (fölötte) és megjegyzése (alatta) külön akadály (`owner`: a doboz; azonosítója a dobozé `#` jellel
    /// és sorszámmal): a vonal nem fut át rajta, a doboz saját vonalai viszont igen (outsideTextBoxes).
    package var routeObstacles: [RouteObstacle] {
        var result: [RouteObstacle] = []
        result.reserveCapacity(nodes.count)
        for node in nodes {
            let x = node.position.x, y = node.position.y
            result.append(RouteObstacle(id: node.id, x0: x - node.width / 2, y0: y - node.height / 2,
                                        x1: x + node.width / 2, y1: y + node.height / 2, parent: node.parent, dot: node.isJunction))
            guard !node.isJunction else { continue }
            for (number, area) in outsideTextBoxes(node).enumerated() {
                result.append(RouteObstacle(id: node.id + "#" + String(number), x0: x + area.x0, y0: y + area.y0, x1: x + area.x1, y1: y + area.y1,
                                            parent: node.parent, owner: node.id))
            }
        }
        return result
    }

    /// A lap derékszögű vonalainak újravezetése (lásd `routeScene`); az eredmény a vonalak `via` / `viaAt` mezőjébe kerül.
    /// - `sides`: vonalanként a kért kilépő (forrás) és belépő (cél) oldal.
    /// - `bundles`: dobozok, amelyeknek az egyforma megjelenésű vonalai közös törzsön futnak.
    /// A név szerint kért (`explicit`) kézi vonalak jele törlődik.
    @discardableResult
    package mutating func routeOrthoLines(explicit: Set<String> = [], changed: [String: RouteObstacle?] = [:], all: Bool = false,
                                          sides: [String: (from: RouteSide?, to: RouteSide?)] = [:], options: RouteOptions = RouteOptions()) -> RouteSummary {
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func end(_ target: ConnectionTarget, side: RouteSide?) -> RouteEnd? {
            guard let id = target.node else {
                return target.point.map { RouteEnd(centre: $0, pinned: true) }
            }
            guard let node = byID[id] else { return nil }
            let sides = side.map { Set([$0]) }
            if node.isJunction { return RouteEnd(node: id, centre: node.position, pinned: true) }
            // Szabad hely a dobozon belül (horgony nélkül): a vég a pontban áll. Horgonyos vég helye a szerveren nem
            // mindig ismert: a doboz egészéhez kötődik.
            if target.anchor == nil, let at = target.at, at.count == 2 {
                let point = Point(x: node.position.x - node.width / 2 + at[0] * node.width, y: node.position.y - node.height / 2 + at[1] * node.height)
                return RouteEnd(node: id, centre: point, pinned: true, sides: sides)
            }
            return RouteEnd(node: id, centre: node.position, sides: sides)
        }
        var scene: [SceneLine] = []
        let bundles = lineBundles()
        for edge in edges where edge.type == .ortho {
            let wanted = sides[edge.id]
            guard let source = end(edge.origin, side: wanted?.from), let target = end(edge.target, side: wanted?.to) else { continue }
            let bundle = bundles[edge.id]?.key
            scene.append(SceneLine(line: RouteLine(id: edge.id, source: source, target: target, width: edge.lineWidth, bundle: bundle),
                                   via: edge.viaPoints, ends: edge.viaAt, manual: edge.isManualRoute))
        }
        var summary = RouteSummary()
        guard !scene.isEmpty else { return summary }
        let result = routeScene(obstacles: routeObstacles, lines: scene, explicit: explicit, changed: changed, all: all, options: options)
        let cleared = Set(result.blocked).union(result.nested)
        for index in edges.indices where edges[index].type == .ortho {
            let id = edges[index].id
            if let via = result.via[id] {
                edges[index].via = via.isEmpty ? nil : via.map { [($0.x * 100).rounded() / 100, ($0.y * 100).rounded() / 100] }
                edges[index].viaAt = via.isEmpty ? nil : result.ends[id]
                summary.routed[id] = via.count
            } else if cleared.contains(id) {
                edges[index].via = nil; edges[index].viaAt = nil
            } else { continue }
            if explicit.contains(id) { edges[index].route = nil }
        }
        summary.blocked = result.blocked; summary.nested = result.nested; summary.unfinished = result.unfinished
        writeHops()
        return summary
    }

    /// A hidak újraszámolása a lap minden derékszögű vonalára, a mostani útvonalakból (vezetés után, és ha a vonalak
    /// alakja másképp változott).
    package mutating func writeHops() {
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var lines: [HopLine] = []
        let bundles = lineBundles()
        for edge in edges where edge.type == .ortho {
            let s = edge.source.flatMap { byID[$0] }, t = edge.target.node.flatMap { byID[$0] }
            guard let a = s?.position ?? edge.sourcePoint, let b = t?.position ?? edge.target.point else { continue }
            if let s, let t, s.id == t.id { continue }
            let bundle = bundles[edge.id]?.key
            lines.append(HopLine(id: edge.id, source: OrthoBox(s, point: a), target: OrthoBox(t, point: b), via: edge.viaPoints, ends: edge.viaAt,
                                 width: edge.lineWidth, bundle: bundle))
        }
        let found = orthoHops(lines)
        // A Circuit vonal hídjait a szerkesztő számolja (Public/circuit-core.js): azok maradnak.
        for index in edges.indices where edges[index].type != .circuit && (edges[index].type == .ortho || edges[index].hops != nil) {
            edges[index].hops = edges[index].type == .ortho ? found[edges[index].id] : nil
        }
    }
}

/// Egy derékszögű vonal a hídszámításhoz: a két vég doboza, a töréspontok (a `ends` eltolási szabályával), a vastagság
/// és a köteg (a közös törzs tagjai egymáson nem hidalnak).
package struct HopLine {
    package var id: String
    package var source: OrthoBox, target: OrthoBox
    package var via: [Point]
    package var ends: [Double]?
    package var width: Double
    package var bundle: String?

    package init(id: String, source: OrthoBox, target: OrthoBox, via: [Point], ends: [Double]? = nil, width: Double = 2, bundle: String? = nil) {
        self.id = id; self.source = source; self.target = target; self.via = via; self.ends = ends; self.width = width; self.bundle = bundle
    }
}

/// Hidak (docs/vonal-athidalas-plan.md): ahol egy vonal vízszintes szakasza egy másik vonal függőleges szakaszát
/// keresztezi, a vízszintes kap hidat. Nincs híd saroknál és vonalvégnél (ott kanyar vagy csatlakozás van, nem átmenő
/// kereszteződés), és egy köteg tagjai között. Eredmény: vonal → pontok (két tizedesre, legfeljebb 64, a töréspontok
/// koordinátáiban: a `ends` szerinti eltolás levonva); a híd nélküli vonal kimarad.
package func orthoHops(_ lines: [HopLine]) -> [String: [[Double]]] {
    struct Run { var line: Int, at: Double, low: Double, high: Double }
    var across: [Run] = [], down: [Run] = []
    for (index, line) in lines.enumerated() {
        let route = orthoRoute(line.source, line.target, via: line.via, ends: line.ends)
        // Az egy vonalba eső szomszédos szakaszok egy szakasznak számítanak (az egyenes vonal közbenső pontja nem sarok).
        var path: [Point] = []
        for point in [route.from] + route.points + [route.to] {
            if path.count >= 2 {
                let p = path[path.count - 2], q = path[path.count - 1]
                if (abs(p.y - q.y) <= 0.5 && abs(q.y - point.y) <= 0.5) || (abs(p.x - q.x) <= 0.5 && abs(q.x - point.x) <= 0.5) { path.removeLast() }
            }
            path.append(point)
        }
        for (a, b) in zip(path, path.dropFirst()) {
            if abs(a.y - b.y) <= 0.5, abs(a.x - b.x) > 0.5 { across.append(Run(line: index, at: a.y, low: min(a.x, b.x), high: max(a.x, b.x))) }
            else if abs(a.x - b.x) <= 0.5, abs(a.y - b.y) > 0.5 { down.append(Run(line: index, at: a.x, low: min(a.y, b.y), high: max(a.y, b.y))) }
        }
    }
    guard !across.isEmpty, !down.isEmpty else { return [:] }
    down.sort { $0.at < $1.at }
    let columns = down.map(\.at)
    // A sarok lekerekítése (10) a függőleges szakasz végén; a vízszintesén az ív sugara is.
    let corner = 10.0
    var found: [Int: [Point]] = [:]
    for run in across {
        let radius = hopRadius(lines[run.line].width), low = run.low + radius + corner, high = run.high - radius - corner
        guard low <= high else { continue }
        // Az első függőleges szakasz, amelynek helye ≥ low (felezéses keresés).
        var first = 0, last = columns.count
        while first < last { let mid = (first + last) / 2; if columns[mid] < low { first = mid + 1 } else { last = mid } }
        var k = first
        while k < down.count, down[k].at <= high {
            let other = down[k]
            k += 1
            guard other.line != run.line, run.at >= other.low + corner, run.at <= other.high - corner else { continue }
            if let bundle = lines[run.line].bundle, bundle == lines[other.line].bundle { continue }
            found[run.line, default: []].append(Point(x: other.at, y: run.at))
        }
    }
    var result: [String: [[Double]]] = [:]
    for (index, points) in found {
        let line = lines[index]
        let shift = line.via.isEmpty ? (x: 0.0, y: 0.0) : orthoShift(line.source, line.target, ends: line.ends)
        var unique: [[Double]] = []
        for point in points.sorted(by: { $0.y != $1.y ? $0.y < $1.y : $0.x < $1.x }) {
            let pair = [((point.x - shift.x) * 100).rounded() / 100, ((point.y - shift.y) * 100).rounded() / 100]
            if unique.last != pair { unique.append(pair) }
        }
        result[line.id] = Array(unique.prefix(Connection.viaLimit))
    }
    return result
}

extension Worksheet {
    /// Módosítás utáni újravezetés (MCP, szerveroldali szerkesztés): a `before` állapothoz képest megváltozott dobozok
    /// (elmozdult, átméretezett, új, törölt) és az átkötött, új vagy automatikusra visszaállított derékszögű vonalak
    /// alapján csak az érintett vonalak útja számolódik újra. Derékszögű vonal nélküli lapon nem csinál semmit.
    @discardableResult
    package mutating func rerouteOrthoLines(after before: Worksheet, options: RouteOptions = RouteOptions()) -> RouteSummary {
        guard edges.contains(where: { $0.type == .ortho }) else { return RouteSummary() }
        let old = Dictionary(before.routeObstacles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let now = Dictionary(routeObstacles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Már a helyén lévő út (kettévágott vonal fele): a `viaAt` a mostani végek közepe (töréspont nélkül is: az egyenes
        // fél) – nem kell újravezetni; az új csomópont, amelynek minden vonala ilyen, nem számít változásnak.
        let nodeAt = Dictionary(nodes.map { ($0.id, $0.position) }, uniquingKeysWith: { first, _ in first })
        func settled(_ edge: Connection) -> Bool {
            guard edge.type == .ortho, let at = edge.viaAt, at.count == 4,
                  let a = edge.source.flatMap({ nodeAt[$0] }) ?? edge.sourcePoint, let b = edge.target.node.flatMap({ nodeAt[$0] }) ?? edge.target.point
            else { return false }
            return abs(at[0] - a.x) < 0.01 && abs(at[1] - a.y) < 0.01 && abs(at[2] - b.x) < 0.01 && abs(at[3] - b.y) < 0.01
        }
        let wasEdgeIDs = Set(before.edges.map(\.id))
        func fresh(_ edge: Connection) -> Bool { !wasEdgeIDs.contains(edge.id) || before.edges.first { $0.id == edge.id }.map { $0.target != edge.target || $0.origin != edge.origin } == true }
        var changed: [String: RouteObstacle?] = [:]
        for (id, box) in now {
            guard let was = old[id] else {
                let lines = edges.filter { $0.source == id || $0.target.node == id }
                if box.dot, !lines.isEmpty, lines.allSatisfy({ settled($0) && fresh($0) }) { continue }
                changed.updateValue(nil, forKey: id); continue
            }
            if was.x0 != box.x0 || was.y0 != box.y0 || was.x1 != box.x1 || was.y1 != box.y1 || was.parent != box.parent { changed[id] = was }
        }
        for (id, was) in old where now[id] == nil { changed[id] = was }
        let wasEdge = Dictionary(before.edges.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var explicit = Set<String>()
        for edge in edges where edge.type == .ortho && !edge.isManualRoute {
            guard let was = wasEdge[edge.id] else { if !settled(edge) { explicit.insert(edge.id) }; continue }
            if was.type != .ortho || was.isManualRoute || was.origin != edge.origin || was.target != edge.target, !settled(edge) { explicit.insert(edge.id) }
        }
        return routeOrthoLines(explicit: explicit, changed: changed, options: options)
    }
}

extension Connection {
    /// A közös törzshöz egyformának számító megjelenés (szín, méret, megjelenés, nyilak).
    package var bundleLook: String {
        [color ?? "", String(sizeIndex), appearance.rawValue, hasStartArrow ? "s" : "", hasEndArrow ? "e" : ""].joined(separator: "/")
    }
}
