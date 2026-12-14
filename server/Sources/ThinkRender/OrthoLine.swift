import Foundation

/// A Circuit vonal derékszögű váza (docs/kliens-vezetes-circuit-plan.md) a tárolt töréspontokból, és a rá épülő rajz
/// (ferde sarkok, hidak, közös törzs, felirat helye). A rajzoló nem keres utat (azt a szerkesztő teszi: route-core.js):
/// azt rajzolja, ami a listában van, és csak a két végét igazítja a dobozokhoz.
/// A szerkesztő párja: Public/geometry.js orthoRoute / orthoEnd (egyezniük kell; közös esetek: Tests/Fixtures/wires.json).

/// A vonalvég doboza: közép és fél méretek; szabad vég és csomópont nulla méretű.
package struct OrthoBox: Equatable, Sendable {
    package var x: Double, y: Double, w: Double, h: Double

    package init(x: Double, y: Double, w: Double = 0, h: Double = 0) { self.x = x; self.y = y; self.w = w; self.h = h }
    package init(_ node: Idea?, point: Point) {
        guard let node else { self.init(x: point.x, y: point.y); return }
        self.init(x: node.position.x, y: node.position.y, w: node.isJunction ? 0 : node.width / 2, h: node.isJunction ? 0 : node.height / 2)
    }

    package func contains(_ p: Point) -> Bool { abs(p.x - x) <= w && abs(p.y - y) <= h }
}

/// Túl közeli dobozok (geometry.js circuitTooClose, route-core.js tooClose párja; egyezniük kell): ha a két vég doboza
/// (csomópont és belső helyre kötött vég: pont) között egyik tengely mentén sincs `circuitClose`-nál nagyobb rés, a Circuit
/// vonal egyenes, mint az egymásba ágyazott dobozok között – a derékszögű váz a szűk résben hurkot vetett.
package let circuitClose = 40.0
package func circuitTooClose(_ source: Idea?, _ target: Idea?) -> Bool {
    guard let source, let target else { return false }
    let a = OrthoBox(source, point: source.position), b = OrthoBox(target, point: target.position)
    return max(abs(a.x - b.x) - a.w - b.w, abs(a.y - b.y) - a.h - b.h) < circuitClose
}

/// Előjel nullával (a JavaScript `Math.sign` párja).
private func sign(_ value: Double) -> Double { value > 0 ? 1 : value < 0 ? -1 : 0 }

/// A vég helye a doboz (téglalap) oldalán a szomszédos törésponthoz (`p`): annak merőleges vetülete. Ha a pont a doboz
/// egyik oldala elé sem esik, a vonal egy könyökkel jut el hozzá (`q`: a pont utáni töréspont, híján a másik vég).
private func orthoEnd(_ box: OrthoBox, _ p: Point, _ q: Point) -> (point: Point, elbow: Point?) {
    let dx = p.x - box.x, dy = p.y - box.y
    let overX = abs(dx) - box.w, overY = abs(dy) - box.h
    let across = overX <= 0.5, down = overY <= 0.5
    if across && (!down || overY >= overX) { return (Point(x: p.x, y: box.y + sign(dy) * box.h), nil) }
    if down { return (Point(x: box.x + sign(dx) * box.w, y: p.y), nil) }
    let level = abs(q.y - p.y) <= abs(q.x - p.x)
    let upright = level ? dx * (q.x - p.x) > 0 : dy * (q.y - p.y) <= 0
    if upright { return (Point(x: box.x, y: box.y + sign(dy) * box.h), Point(x: box.x, y: p.y)) }
    return (Point(x: box.x + sign(dx) * box.w, y: box.y), Point(x: p.x, y: box.y))
}

/// A rajzolt út: a két vég a dobozok téglalapján, köztük a töréspontok. A dobozba eső szélső töréspontok kimaradnak.
/// Töréspont nélkül: közös sávban álló dobozok között egyenes, különben Z alak a köztük lévő rés közepén törve.
/// `ends`: a két vég közepe a töréspontok számolásakor (`Connection.viaAt`); ha azóta mindkét vég ugyanannyival mozdult
/// el, a töréspontok is ennyivel tolódnak.
package func orthoRoute(_ s: OrthoBox, _ t: OrthoBox, via: [Point], ends: [Double]? = nil) -> (from: Point, points: [Point], to: Point) {
    var points = via
    if let ends, ends.count == 4, !points.isEmpty {
        let dx = s.x - ends[0], dy = s.y - ends[1]
        if (dx != 0 || dy != 0) && abs(t.x - ends[2] - dx) < 0.01 && abs(t.y - ends[3] - dy) < 0.01 {
            points = points.map { Point(x: $0.x + dx, y: $0.y + dy) }
        }
    }
    while let first = points.first, s.contains(first) { points.removeFirst() }
    while let last = points.last, t.contains(last) { points.removeLast() }
    if points.isEmpty {
        let dx = t.x - s.x, dy = t.y - s.y
        if abs(dx) - s.w - t.w >= abs(dy) - s.h - t.h {
            let sx = s.x + sign(dx) * s.w, tx = t.x - sign(dx) * t.w
            let low = max(s.y - s.h, t.y - t.h), high = min(s.y + s.h, t.y + t.h)
            if low <= high { return (Point(x: sx, y: (low + high) / 2), [], Point(x: tx, y: (low + high) / 2)) }
            let x = (sx + tx) / 2
            return (Point(x: sx, y: s.y), [Point(x: x, y: s.y), Point(x: x, y: t.y)], Point(x: tx, y: t.y))
        }
        let sy = s.y + sign(dy) * s.h, ty = t.y - sign(dy) * t.h
        let low = max(s.x - s.w, t.x - t.w), high = min(s.x + s.w, t.x + t.w)
        if low <= high { return (Point(x: (low + high) / 2, y: sy), [], Point(x: (low + high) / 2, y: ty)) }
        let y = (sy + ty) / 2
        return (Point(x: s.x, y: sy), [Point(x: s.x, y: y), Point(x: t.x, y: y)], Point(x: t.x, y: ty))
    }
    let centre = { (box: OrthoBox) in Point(x: box.x, y: box.y) }
    let first = orthoEnd(s, points[0], points.count > 1 ? points[1] : centre(t))
    let last = orthoEnd(t, points[points.count - 1], points.count > 1 ? points[points.count - 2] : centre(s))
    if let elbow = first.elbow { points.insert(elbow, at: 0) }
    if let elbow = last.elbow { points.append(elbow) }
    return (first.point, points, last.point)
}

/// A Circuit vonal feliratának helye (geometry.js labelPiece párja): a leghosszabb egyenes darab a `stretch` útján, ahol a
/// hidak (Circuit vonalon ferde szakaszon is) a szakaszt kettévágják (a híd két oldalán `radius` réssel).
package func labelPiece(_ stretch: [Point], hops: [Point], radius: Double) -> (p: Point, q: Point, length: Double) {
    var best: (p: Point, q: Point, length: Double)?
    for k in 0..<max(0, stretch.count - 1) {
        let a = stretch[k], b = stretch[k + 1]
        var pieces = [(a, b)]
        if !hops.isEmpty && abs(a.y - b.y) <= 0.5 {
            let forward = b.x >= a.x, low = min(a.x, b.x), high = max(a.x, b.x), sign: Double = forward ? 1 : -1
            let cuts = hops.filter { abs($0.y - a.y) < 0.75 && $0.x > low && $0.x < high }.map(\.x).sorted { forward ? $0 < $1 : $0 > $1 }
            if !cuts.isEmpty {
                pieces = []
                var at = a.x
                for x in cuts.map(Optional.some) + [nil] {
                    let end = x.map { $0 - sign * radius } ?? b.x
                    if (end - at) * sign > 0 { pieces.append((Point(x: at, y: a.y), Point(x: end, y: a.y))) }
                    if let x { at = x + sign * radius }
                }
            }
        }
        else if !hops.isEmpty {
            // Ferde vagy függőleges szakasz (Circuit vonal): a rajta álló hidak ugyanígy vágják.
            let length = hypot(b.x - a.x, b.y - a.y), ux = length > 0 ? (b.x - a.x) / length : 0, uy = length > 0 ? (b.y - a.y) / length : 0
            let cuts = hops.map { (t: ($0.x - a.x) * ux + ($0.y - a.y) * uy, off: abs(($0.x - a.x) * uy - ($0.y - a.y) * ux)) }
                .filter { $0.off < 0.75 && $0.t > 0 && $0.t < length }.map(\.t).sorted()
            if !cuts.isEmpty {
                pieces = []
                var at = 0.0
                func point(_ t: Double) -> Point { Point(x: a.x + ux * t, y: a.y + uy * t) }
                for t in cuts.map(Optional.some) + [nil] {
                    let end = t.map { $0 - radius } ?? length
                    if end - at > 0 { pieces.append((at == 0 ? a : point(at), t == nil ? b : point(end))) }
                    if let t { at = t + radius }
                }
            }
        }
        for (p, q) in pieces {
            let length = hypot(q.x - p.x, q.y - p.y)
            if best == nil || length > best!.length + 1e-6 { best = (p, q, length) }
        }
    }
    return best ?? (stretch.first ?? Point(x: 0, y: 0), stretch.last ?? Point(x: 0, y: 0), 0)
}

/// A köteg vonalának feliratot vivő része (geometry.js labelStretch párja): a rajzolt út (a vonal irányában) a legtávolabbi
/// elágazási ponttól a köteg nélküli végéig. `atSource`: a köteg a forrásnál van. Elágazás nélkül: a teljes út.
package func labelStretch(_ vertices: [Point], forks: [Point], atSource: Bool) -> [Point] {
    guard !forks.isEmpty, vertices.count >= 2 else { return vertices }
    var best: (at: Double, k: Int, fork: Point)?
    for fork in forks {
        var along = 0.0
        for k in 0..<(vertices.count - 1) {
            let a = vertices[k], b = vertices[k + 1], length = hypot(b.x - a.x, b.y - a.y)
            if min(a.x, b.x) - 0.75 <= fork.x && fork.x <= max(a.x, b.x) + 0.75 && min(a.y, b.y) - 0.75 <= fork.y && fork.y <= max(a.y, b.y) + 0.75 {
                let at = along + hypot(fork.x - a.x, fork.y - a.y)
                if best == nil || (atSource ? at > best!.at : at < best!.at) { best = (at, k, fork) }
                break
            }
            along += length
        }
    }
    guard let best else { return vertices }
    let part = atSource ? [best.fork] + vertices[(best.k + 1)...] : Array(vertices[...best.k]) + [best.fork]
    let length = zip(part, part.dropFirst()).reduce(0.0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    return length > 1 ? part : vertices
}

/// Közös törzs (docs/vonalvezetes-plan.md 8.) elágazási pontjai: a `paths` egy doboz egyforma megjelenésű vonalainak
/// rajzolt útjai, mind a közös doboztól indulva. Eredmény vonalanként: a pontok, ahol a vonal elválik egy társától (a
/// doboznál és a vonal végén nincs pont). A szerkesztő párja: geometry.js orthoForks.
package func orthoForks(_ paths: [[Point]]) -> [[Point]] {
    var result = [[Point]](repeating: [], count: paths.count)
    func same(_ a: Point, _ b: Point) -> Bool { abs(a.x - b.x) < 0.75 && abs(a.y - b.y) < 0.75 }
    func add(_ point: Point, to index: Int) { if !result[index].contains(where: { same($0, point) }) { result[index].append(point) } }
    for i in paths.indices {
        for j in paths.indices where j > i {
            let p = paths[i], q = paths[j]
            guard p.count > 1, q.count > 1, same(p[0], q[0]) else { continue }
            var k = 0
            while k + 1 < p.count, k + 1 < q.count, same(p[k + 1], q[k + 1]) { k += 1 }
            guard k + 1 < p.count, k + 1 < q.count else { continue }
            let ax = p[k + 1].x - p[k].x, ay = p[k + 1].y - p[k].y, bx = q[k + 1].x - q[k].x, by = q[k + 1].y - q[k].y
            let la = hypot(ax, ay), lb = hypot(bx, by)
            guard la > 0.01, lb > 0.01 else { continue }
            var point = p[k]
            if abs(ax * by - ay * bx) < 0.01 * la * lb, ax * bx + ay * by > 0 {
                // Egy irányban mennek tovább: a rövidebb szakasz végén válnak el (ha ott nem ér véget a vonal).
                if la < lb { guard k + 1 < p.count - 1 else { continue }; point = p[k + 1] }
                else { guard k + 1 < q.count - 1 else { continue }; point = q[k + 1] }
            } else if k == 0 { continue }
            add(point, to: i); add(point, to: j)
        }
    }
    return result
}

/// Közös törzs egyszeri rajzolása (docs/nagy-lap-vonalvezetes-plan.md 3.): a köteg vonalai közül a leghosszabb (a
/// „gazda”) a teljes útját rajzolja, a többi csak a saját ágát, attól a ponttól, ahol elválik a már megrajzolt
/// vonalaktól. `paths`: a köteg rajzolt útjai, mind a közös doboztól indulva. Eredmény vonalanként: a megrajzolandó ág
/// (az elágazási ponttól a vonal végéig), vagy nil, ha a vonal a teljes útját rajzolja. A szerkesztő párja:
/// geometry.js orthoTrunks.
package func orthoTrunks(_ paths: [[Point]]) -> [[Point]?] {
    var result = [[Point]?](repeating: nil, count: paths.count)
    func same(_ a: Point, _ b: Point) -> Bool { abs(a.x - b.x) < 0.75 && abs(a.y - b.y) < 0.75 }
    func length(_ path: [Point]) -> Double { zip(path, path.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }
    let lengths = paths.map(length)
    let order = paths.indices.sorted { lengths[$0] > lengths[$1] || (lengths[$0] == lengths[$1] && $0 < $1) }
    for (place, i) in order.enumerated() where place > 0 {
        let p = paths[i]
        var best: (shared: Double, path: [Point])?
        for j in order[..<place] {
            let q = paths[j]
            guard p.count > 1, q.count > 1, same(p[0], q[0]) else { continue }
            var k = 0, shared = 0.0
            while k + 1 < p.count, k + 1 < q.count, same(p[k + 1], q[k + 1]) { shared += hypot(p[k + 1].x - p[k].x, p[k + 1].y - p[k].y); k += 1 }
            // Itt elválnak (vagy az egyik véget ért: akkor a vonal vége a másik útján van, a teljes útját rajzolja).
            guard k + 1 < p.count, k + 1 < q.count else { continue }
            var cut = Array(p[k...])
            let ax = p[k + 1].x - p[k].x, ay = p[k + 1].y - p[k].y, bx = q[k + 1].x - q[k].x, by = q[k + 1].y - q[k].y
            let la = hypot(ax, ay), lb = hypot(bx, by)
            if la > 0.01, lb > 0.01, abs(ax * by - ay * bx) < 0.01 * la * lb, ax * bx + ay * by > 0 {
                // Egy irányban mennek tovább: a rövidebb szakasz végéig közös.
                if la <= lb { shared += la; cut = Array(p[(k + 1)...]) }
                else { shared += lb; cut = [q[k + 1]] + Array(p[(k + 1)...]) }
            }
            guard cut.count >= 2, shared > 0.5 else { continue }
            if best == nil || shared > best!.shared { best = (shared, cut) }
        }
        result[i] = best?.path
    }
    return result
}

/// A töréspontok (és a hidak) eltolása, ha a vonal mindkét vége ugyanannyival mozdult el a számolás óta (`ends`: a két
/// vég akkori közepe); különben nulla. Az `orthoRoute` ugyanezt a szabályt alkalmazza a töréspontokra.
package func orthoShift(_ s: OrthoBox, _ t: OrthoBox, ends: [Double]?) -> (x: Double, y: Double) {
    guard let ends, ends.count == 4 else { return (0, 0) }
    let dx = s.x - ends[0], dy = s.y - ends[1]
    return (dx != 0 || dy != 0) && abs(t.x - ends[2] - dx) < 0.01 && abs(t.y - ends[3] - dy) < 0.01 ? (dx, dy) : (0, 0)
}

/// A híd ívének sugara a vonal vastagságából (geometry.js hopRadius; egyezniük kell).
/// A vastagsággal arányosan nő: vékony vonalon 5, közepesen 9,5, vastagon ~18; 20 fölött a vastagsággal egyezően (2026-12-14).
package func hopRadius(_ lineWidth: Double) -> Double { max(5, min(lineWidth * 1.5 + 2, max(20, lineWidth))) }

/// Szaggatott / pontozott vonal hídjai sima vonallal (geometry.js hopSplit párja; egyezniük kell): az út részekre bontva –
/// `line`: a vonal az ívek nélkül (az ív helyén ugrás), `arcs`: az ívek, `dots`: pontozott vonalon az ív eleji pont.
/// Szaggatott vonalon a híd omega (Ω) alakú: az ív mindkét végéből kifelé egyenes talp indul (a vastagság kétszerese,
/// legalább `hopStub`; ha elfér), mellette a minta egy résnyi szünetével. Pontozott vonalon az ív mindkét végén pont áll: az eleji külön rajzolva, a végi a minta újrainduló
/// első pöttye. `width`: a vonal alapvastagsága. Ha az úton nincs híd: nil.
package let hopStub = 5.0
package func hopSplit(_ d: String, width: Double, dotted: Bool, number: (Double) -> String) -> (line: String, arcs: String, dots: String?)? {
    guard d.contains(" A ") else { return nil }
    let tokens = d.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    let arity = ["M": 2, "L": 2, "Q": 4, "C": 6, "A": 7]
    let stub = dotted ? 0 : max(hopStub, width * 2), gapBefore = dotted ? width * 2 : width * 2.5, gapAfter = dotted ? 0 : width * 2.5
    var line: [[String]] = [], arcs: [[String]] = [], dots: [[String]] = []
    var cur: Point?, prev: Point?, tail: (u: Point, at: Point)?
    var i = 0
    while i < tokens.count {
        let command = tokens[i]
        guard let count = arity[command], i + count < tokens.count,
              let endX = Double(tokens[i + count - 1]), let endY = Double(tokens[i + count]) else { return nil }
        let values = Array(tokens[(i + 1)...(i + count)]), end = Point(x: endX, y: endY)
        i += count + 1
        if command == "A", let at = cur {
            let span = max(hypot(end.x - at.x, end.y - at.y), 1e-9), u = Point(x: (end.x - at.x) / span, y: (end.y - at.y) / span)
            let room = prev != nil && line.last?.first == "L" ? hypot(at.x - prev!.x, at.y - prev!.y) : 0
            let before = min(stub, room), gap = min(gapBefore, room - before)
            if before + gap > 0 { line[line.count - 1] = ["L", number(at.x - u.x * (before + gap)), number(at.y - u.y * (before + gap))] }
            arcs.append(["M", number(at.x - u.x * before), number(at.y - u.y * before)])
            if before > 0 { arcs.append(["L", number(at.x), number(at.y)]) }
            arcs.append(["A"] + values)
            if dotted { dots.append(["M", number(at.x), number(at.y)]); dots.append(["l", ".01", "0"]) }
            line.append(["M", number(end.x), number(end.y)])
            tail = (u, end); prev = at; cur = end
            continue
        }
        if let open = tail, command == "L" {
            let room = hypot(end.x - open.at.x, end.y - open.at.y), after = min(stub, room), gap = min(gapAfter, room - after)
            if after > 0 { arcs.append(["L", number(open.at.x + open.u.x * after), number(open.at.y + open.u.y * after)]) }
            if after + gap > 0 {
                let start = Point(x: open.at.x + open.u.x * (after + gap), y: open.at.y + open.u.y * (after + gap))
                cur = start; line[line.count - 1] = ["M", number(start.x), number(start.y)]
            }
        }
        tail = nil
        line.append([command] + values); prev = cur; cur = end
    }
    let text = { (list: [[String]]) in list.map { $0.joined(separator: " ") }.joined(separator: " ") }
    return arcs.isEmpty ? nil : (text(line), text(arcs), dots.isEmpty ? nil : text(dots))
}

/// Egy egyenes szakasz (`a` → `b`) rajza a rá eső hidakkal: vízszintes szakaszon minden hídnál fölfelé domborodó félkör
/// (SVG `A`), a szakasz végétől legalább sugárnyira; a túl közeli hidak közül az első marad. Eredmény: az útparancsok a
/// szakasz végéig (`L …`). A szerkesztő párja: geometry.js hopRun.
/// `slanted`: Circuit vonal – a nem vízszintes szakaszon is lehet híd (slantHopRun).
package func hopRun(_ a: Point, _ b: Point, hops: [Point], radius r: Double, slanted: Bool = false, number: (Double) -> String) -> String {
    let end = "L \(number(b.x)) \(number(b.y))"
    if !hops.isEmpty && abs(a.y - b.y) > 0.5 { return slanted ? slantHopRun(a, b, hops: hops, radius: r, number: number) : end }
    guard !hops.isEmpty, abs(b.x - a.x) > 2 * r else { return end }
    let forward = b.x > a.x, low = min(a.x, b.x) + r, high = max(a.x, b.x) - r
    let on = hops.filter { abs($0.y - a.y) < 0.75 && $0.x >= low && $0.x <= high }.sorted { forward ? $0.x < $1.x : $0.x > $1.x }
    var out = "", last: Double?
    for hop in on {
        if let last, abs(hop.x - last) < 2 * r + 0.5 { continue }
        let d = forward ? r : -r
        out += "L \(number(hop.x - d)) \(number(a.y)) A \(number(r)) \(number(r)) 0 0 \(forward ? 1 : 0) \(number(hop.x + d)) \(number(a.y)) "
        last = hop.x
    }
    return out + end
}

/// Híd nem vízszintes szakaszon (Circuit vonal ferde vagy függőleges szakasza; geometry.js slantHopRun párja): a félkör a
/// felfelé (függőlegesen balra) eső oldalra domborodik; a szabályok a vízszintesével azonosak.
private func slantHopRun(_ a: Point, _ b: Point, hops: [Point], radius r: Double, number: (Double) -> String) -> String {
    let end = "L \(number(b.x)) \(number(b.y))", length = hypot(b.x - a.x, b.y - a.y)
    guard length > 2 * r else { return end }
    let ux = (b.x - a.x) / length, uy = (b.y - a.y) / length
    // Az 1-es ív a haladási iránytól balra (képernyőn) domborodik: (uy, −ux) felé. Az legyen a felső (függőlegesen a bal) oldal.
    let sweep = ux > 1e-9 || (abs(ux) <= 1e-9 && uy < 0) ? 1 : 0
    let along = hops.map { (t: ($0.x - a.x) * ux + ($0.y - a.y) * uy, off: abs(($0.x - a.x) * uy - ($0.y - a.y) * ux)) }
        .filter { $0.off < 0.75 && $0.t >= r && $0.t <= length - r }.map(\.t).sorted()
    var out = "", last: Double?
    for t in along {
        if let last, t - last < 2 * r + 0.5 { continue }
        let s0 = t - r, s1 = t + r
        out += "L \(number(a.x + ux * s0)) \(number(a.y + uy * s0)) A \(number(r)) \(number(r)) 0 0 \(sweep) \(number(a.x + ux * s1)) \(number(a.y + uy * s1)) "
        last = t
    }
    return out + end
}

/// Circuit vonal (docs/kliens-vezetes-circuit-plan.md 3.; geometry.js circuitRoute párja, egyezniük kell): a derékszögű
/// váz sarkai helyén ferde szakasz, a vízszinteshez 60°-ban. `cuts`: sarkonként a levágás a vízszintes szár felől (a
/// függőleges száron √3-szorosa); hiányzó érték: `circuitCut`. A váz egy vonalba eső pontjai kimaradnak. A levágás a
/// szárak hosszához igazodik; két összeérő, egy irányba menő ferde szakasz (Z alak) egy szakasz lesz.
package let circuitSlope = 3.0.squareRoot(), circuitCut = 40.0, circuitStub = 4.0
package func circuitCorners(_ route: (from: Point, points: [Point], to: Point)) -> [Point] {
    var out = [route.from]
    for p in route.points + [route.to] {
        let q = out[out.count - 1]
        if abs(p.x - q.x) < 0.01 && abs(p.y - q.y) < 0.01 { continue }
        if out.count >= 2 {
            let o = out[out.count - 2]
            if (abs(o.x - q.x) < 0.01 && abs(q.x - p.x) < 0.01) || (abs(o.y - q.y) < 0.01 && abs(q.y - p.y) < 0.01) { out.removeLast() }
        }
        out.append(p)
    }
    return out
}
package func circuitRoute(_ route: (from: Point, points: [Point], to: Point), cuts: [Double]?) -> (from: Point, points: [Point], to: Point) {
    let v = circuitCorners(route), n = v.count
    guard n >= 3 else { return (v[0], [], v[n - 1]) }
    var legs: [(length: Double, x: Double, y: Double, factor: Double)] = []
    for k in 0..<(n - 1) {
        let dx = v[k + 1].x - v[k].x, dy = v[k + 1].y - v[k].y, length = hypot(dx, dy)
        legs.append((length, length > 0 ? dx / length : 0, length > 0 ? dy / length : 0, abs(dy) > abs(dx) ? circuitSlope : 1))
    }
    var a: [Double] = []
    for i in 1..<(n - 1) {
        let value = cuts.flatMap { i - 1 < $0.count ? $0[i - 1] : nil }
        a.append(value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? circuitCut)
    }
    for k in legs.indices {
        let leg = legs[k], room = max(0, leg.length - (k == 0 ? circuitStub : 0) - (k == legs.count - 1 ? circuitStub : 0))
        let left = k >= 1 ? a[k - 1] : 0, right = k + 1 <= n - 2 ? a[k] : 0, used = (left + right) * leg.factor
        if used > room && used > 0 {
            let scale = room / used
            if k >= 1 { a[k - 1] *= scale }
            if k + 1 <= n - 2 { a[k] *= scale }
        }
    }
    var points: [Point] = []
    for i in 1..<(n - 1) {
        let cut = a[i - 1], before = legs[i - 1], after = legs[i], corner = v[i]
        if cut <= 0 { points.append(corner); continue }
        let p = Point(x: corner.x - before.x * cut * before.factor, y: corner.y - before.y * cut * before.factor)
        let q = Point(x: corner.x + after.x * cut * after.factor, y: corner.y + after.y * cut * after.factor)
        if let last = points.last, abs(last.x - p.x) < 0.1 && abs(last.y - p.y) < 0.1 {
            let o = points.count >= 2 ? points[points.count - 2] : v[0]
            let ax = last.x - o.x, ay = last.y - o.y, bx = q.x - p.x, by = q.y - p.y
            points.removeLast()
            if !(abs(ax * by - ay * bx) < 0.02 * hypot(ax, ay) * hypot(bx, by) && ax * bx + ay * by > 0) { points.append(p) }
            points.append(q)
        } else { points += [p, q] }
    }
    return (v[0], points, v[n - 1])
}

/// A Circuit vonal rajzolt útja (geometry.js routedPath): a váz, a sarkai helyén ferde szakasszal.
package func routedPath(_ edge: Connection, _ s: OrthoBox, _ t: OrthoBox) -> (from: Point, points: [Point], to: Point) {
    let route = orthoRoute(s, t, via: edge.viaPoints, ends: edge.viaAt)
    return circuitRoute(route, cuts: edge.cuts)
}

/// A Circuit vonal vázának kettévágása (csomópont beszúrása; geometry.js splitOrthoPath párja): a `point` a rajzolt út
/// legközelebbi szakaszára vetítve (`at`), a két fél töréspontjai (`head`: a forrástól a pontig, `tail`: onnan a célig) és
/// a hidak a két fél szerint. `point` nélkül a pont az út hossza szerinti közepe.
package func splitOrthoPath(_ route: (from: Point, points: [Point], to: Point), at point: Point?, hops: [[Double]] = [])
    -> (at: Point, head: [Point], tail: [Point], headHops: [[Double]], tailHops: [[Double]]) {
    let full = [route.from] + route.points + [route.to]
    var k = 0, at = full[0]
    if let point {
        var best = Double.infinity
        for i in 0..<(full.count - 1) {
            let a = full[i], b = full[i + 1], dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
            let t = length > 0 ? max(0, min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / length)) : 0
            let p = Point(x: a.x + t * dx, y: a.y + t * dy), d = hypot(point.x - p.x, point.y - p.y)
            if d < best { best = d; k = i; at = p }
        }
    } else {
        let lengths = zip(full, full.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var rest = lengths.reduce(0, +) / 2
        while k < lengths.count - 1 && rest > lengths[k] { rest -= lengths[k]; k += 1 }
        let a = full[k], b = full[k + 1], f = lengths[k] > 0 ? rest / lengths[k] : 0
        at = Point(x: ((a.x + (b.x - a.x) * f) * 10).rounded() / 10, y: ((a.y + (b.y - a.y) * f) * 10).rounded() / 10)
    }
    var headHops: [[Double]] = [], tailHops: [[Double]] = []
    for hop in hops where hop.count == 2 {
        let p = Point(x: hop[0], y: hop[1])
        guard let i = (0..<(full.count - 1)).first(where: { i in
            let a = full[i], b = full[i + 1]
            return min(a.x, b.x) - 0.01 <= p.x && p.x <= max(a.x, b.x) + 0.01 && min(a.y, b.y) - 0.01 <= p.y && p.y <= max(a.y, b.y) + 0.01
        }) else { continue }
        let a = full[i]
        if i < k || (i == k && hypot(p.x - a.x, p.y - a.y) < hypot(at.x - a.x, at.y - a.y)) { headHops.append(hop) } else { tailHops.append(hop) }
    }
    return (at, Array(full[1...k]), Array(full[(k + 1)..<(full.count - 1)]), headHops, tailHops)
}
