import Foundation

/// Derékszögű vonal (`ConnectionType.ortho`, docs/vonalvezetes-plan.md) rajzolt útja a tárolt töréspontokból.
/// A rajzoló nem keres utat: azt rajzolja, ami a listában van, és csak a két végét igazítja a dobozokhoz.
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
package func hopRadius(_ lineWidth: Double) -> Double { max(5, lineWidth) }

/// Egy egyenes szakasz (`a` → `b`) rajza a rá eső hidakkal: vízszintes szakaszon minden hídnál fölfelé domborodó félkör
/// (SVG `A`), a szakasz végétől legalább sugárnyira; a túl közeli hidak közül az első marad. Eredmény: az útparancsok a
/// szakasz végéig (`L …`). A szerkesztő párja: geometry.js hopRun.
package func hopRun(_ a: Point, _ b: Point, hops: [Point], radius r: Double, number: (Double) -> String) -> String {
    let end = "L \(number(b.x)) \(number(b.y))"
    guard !hops.isEmpty, abs(a.y - b.y) <= 0.5, abs(b.x - a.x) > 2 * r else { return end }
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
