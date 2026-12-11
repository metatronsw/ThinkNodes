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
