#!/usr/bin/env python3
"""Vizuális próbalapok a vonalvezetéshez (projects/test/vizualis): különböző elrendezések, több vonaltípussal.

A lapokat a Chrome-próba (Tests/Perf/chrome-vizualis.mjs) nyitja meg: a szerkesztő vezeti a Circuit vonalakat, a próba
képet készít és géppel ellenőriz. Minden futás a vezetetlen (via / cuts nélküli) állapotot írja vissza.
Futtatás: python3 Tests/Perf/make-vizualis.py
"""
import json, math, os, random

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "..", "projects", "test", "vizualis")
TYPES = ["circuit", "straight", "sCurve", "arc", "rope", "zigzag", "wavy", "lightning"]
LOOKS = ["plain", "dashed", "dotted"]


def box(i, text, x, y, w=150, h=64, **extra):
    node = {"id": i, "type": "box", "text": text, "shape": "rounded", "fill": 2, "textCol": 1, "fontSz": 15, "align": "center",
            "pos": {"x": x, "y": y}, "w": w, "h": h}
    node.update(extra)
    return node


def junction(i, x, y):
    return {"id": i, "type": "junction", "shape": "ellipse", "text": "", "fill": 4, "textCol": 1, "fontSz": 14, "pos": {"x": x, "y": y}, "w": 10, "h": 10}


class Sheet:
    def __init__(self, title):
        self.title, self.nodes, self.edges = title, [], []

    def add(self, *nodes):
        self.nodes.extend(nodes)

    def link(self, s, t, kind="circuit", **extra):
        # Két doboz között egy vonal (a szerver az azonos végű második vonalat elutasítja).
        pair = tuple(sorted((s, t)))
        if pair in getattr(self, "pairs", set()):
            return {"target": {}}
        self.pairs = getattr(self, "pairs", set()) | {pair}
        edge = {"id": "e%d" % (len(self.edges) + 1), "source": s, "target": {"node": t}, "type": kind, "appearance": "plain", "endArrow": True}
        edge.update({key: value for key, value in extra.items() if value is not None})
        self.edges.append(edge)
        return edge

    def save(self, name):
        os.makedirs(ROOT, exist_ok=True)
        data = {"schemaVersion": 3, "revision": 1, "title": self.title, "nodes": self.nodes, "edges": self.edges}
        with open(os.path.join(ROOT, name + ".thnode"), "w") as f:
            json.dump(data, f, ensure_ascii=False, indent=1, sort_keys=True)
        print("%-10s %3d doboz %3d vonal" % (name, len(self.nodes), len(self.edges)))


def fa():
    s = Sheet("Fa: szintek, Circuit és keresztkötések")
    s.add(box("root", "Gyökér", 0, 0, 200, 70, fill=4))
    for c in range(4):
        cx = (c - 1.5) * 520
        s.add(box("c%d" % c, "Ág %d" % (c + 1), cx, 260))
        s.link("root", "c%d" % c, label="ág %d" % (c + 1) if c % 2 == 0 else None)
        for g in range(3):
            gid = "c%dg%d" % (c, g)
            s.add(box(gid, "Levél %d.%d" % (c + 1, g + 1), cx + (g - 1) * 170, 520, 140, 56, fill=3))
            s.link("c%d" % c, gid, appearance=LOOKS[g % 3])
    # Keresztkötések más típussal.
    s.link("c0g2", "c1g0", "sCurve", appearance="dashed", color=3)
    s.link("c2g2", "c3g0", "straight", color=4, label="kereszt")
    s.link("c1g1", "c2g1", "circuit", color=5, label="szomszéd")
    s.link("c3g2", "root", "circuit", appearance="dotted", label="vissza")
    s.save("fa")


def csillag():
    s = Sheet("Csillag: sok befutó és induló vonal egy dobozon")
    s.add(box("hub", "Központ", 0, 0, 220, 120, fill=4))
    n = 14
    for k in range(n):
        a = 2 * math.pi * k / n
        x, y = math.cos(a) * 620, math.sin(a) * 420
        s.add(box("s%d" % k, "Forrás %d" % (k + 1), round(x), round(y)))
        look = LOOKS[k % 3] if k % 4 else "plain"
        extra = {"size": 2} if k % 7 == 3 else {}
        if k % 5 == 4:
            extra["label"] = "be %d" % (k + 1)
        s.link("s%d" % k, "hub", appearance=look, **extra)
    for k in range(4):
        a = 2 * math.pi * (k + .5) / 4
        s.add(box("o%d" % k, "Cél %d" % (k + 1), round(math.cos(a) * 1050), round(math.sin(a) * 640), fill=3))
        s.link("hub", "o%d" % k, color=3, label="ki 1" if k == 0 else None)
    s.save("csillag")


def racs():
    s = Sheet("Rács: szomszédok minden vonaltípussal")
    cols, rows = 5, 4
    for r in range(rows):
        for c in range(cols):
            s.add(box("r%dc%d" % (r, c), "%s%d" % ("ABCD"[r], c + 1), c * 300, r * 220))
    k = 0
    for r in range(rows):
        for c in range(cols):
            if c + 1 < cols:
                s.link("r%dc%d" % (r, c), "r%dc%d" % (r, c + 1), TYPES[k % len(TYPES)], appearance=LOOKS[(k // 8) % 3]); k += 1
            if r + 1 < rows:
                s.link("r%dc%d" % (r, c), "r%dc%d" % (r + 1, c), TYPES[k % len(TYPES)]); k += 1
    # Hosszú, sok dobozt kerülő Circuit vonalak.
    s.link("r0c0", "r3c4", label="átló")
    s.link("r3c0", "r0c4", appearance="dashed")
    s.link("r1c1", "r2c3", color=3)
    s.link("r2c1", "r1c3", color=3)
    s.save("racs")


def szuk():
    s = Sheet("Szűk rések: Circuit vonalak keskeny folyosókban")
    xs = [0, 190, 380, 570, 760]
    for r in range(3):
        for c, x in enumerate(xs):
            s.add(box("n%d%d" % (r, c), "%d.%d" % (r + 1, c + 1), x, r * 120, 150, 70))
    s.add(box("bal", "Bal", -420, 120, 140, 80, fill=4), box("jobb", "Jobb", 1180, 120, 140, 80, fill=4))
    for r in range(3):
        s.link("bal", "n%d0" % r)
        s.link("n%d4" % r, "jobb", label="kifut" if r == 1 else None)
    s.link("bal", "jobb", label="keresztben", appearance="dashed")
    s.link("n00", "n24", color=3)
    s.link("n20", "n04", color=3, label="átlós")
    s.link("n11", "n13", "straight", color=5)
    s.link("n01", "n22", "sCurve", appearance="dotted")
    s.save("szuk")


def kontener():
    s = Sheet("Konténerek és csomópontok")
    s.add(box("k1", "Konténer A", 0, 0, 560, 360, container=True, vAlign="top", align="left", fill=2))
    s.add(box("k1a", "A1", -150, 20, 150, 64, parent="k1", fill=9), box("k1b", "A2", 150, 20, 150, 64, parent="k1", fill=9),
          box("k1c", "A3", 0, 120, 150, 64, parent="k1", fill=9))
    s.add(box("k2", "Konténer B", 900, 100, 480, 320, container=True, vAlign="top", align="left", fill=10))
    s.add(box("k2a", "B1", 800, 140, 150, 64, parent="k2", fill=8), box("k2b", "B2", 1000, 220, 150, 64, parent="k2", fill=8))
    s.add(box("kint", "Kint", 450, 520, 160, 64, fill=4), box("m1", "Bemenet 1", -300, 560), box("m2", "Bemenet 2", -300, 700),
          box("m3", "Bemenet 3", -300, 840), junction("j", 60, 700), box("ki", "Kimenet", 450, 760, 160, 64, fill=3))
    s.link("k1a", "k1b")
    s.link("k1c", "k2a", label="át")
    s.link("k1b", "k2b", appearance="dashed")
    s.link("kint", "k1", color=3)
    s.link("kint", "k2a", color=3)
    s.link("k2b", "kint", "sCurve")
    for m in ("m1", "m2", "m3"):
        s.link(m, "j", endArrow=False)
    s.link("j", "ki", label="össze")
    s.save("kontener")


def vegyes():
    s = Sheet("Vegyes: minden vonaltípus három megjelenéssel")
    for r, kind in enumerate(TYPES):
        y = r * 260
        for c, (look, extra) in enumerate([("plain", {}), ("dashed", {"size": 2, "startArrow": True}), ("dotted", {"size": 3, "color": 3})]):
            x = c * 760
            a, b = "t%d%da" % (r, c), "t%d%db" % (r, c)
            s.add(box(a, kind, x, y, 130, 56), box(b, LOOKS[c], x + 420, y + (0 if c == 0 else 50), 130, 56, fill=3))
            s.link(a, b, kind, appearance=look, label=kind if c == 0 else None, **extra)
    s.save("vegyes")


def kivetelek():
    s = Sheet("Kivételek: szabad hely, kézi út, csomópont, kikapcsolt törzs")
    s.add(box("cel", "Cél", 0, 0, 260, 160, fill=4))
    s.add(box("a", "Szabad helyre", -600, -260), box("b", "Kézi út", -600, 0), box("c", "Kikapcsolt törzs", -600, 260),
          box("d", "Sima 1", 600, -220), box("e", "Sima 2", 600, 220), junction("j", 0, 400), box("f", "Csomópontból", -300, 520),
          box("g", "Összefogott", 0, -480, 180, 70, bundle=True), box("g1", "G1", 500, -620), box("g2", "G2", 500, -480), box("g3", "G3", 500, -340))
    s.link("a", "cel")["target"]["at"] = [.2, .25]
    s.link("b", "cel", route="manual", via=[[-300, 0], [-300, 40]])
    s.link("c", "cel", bundle=False)
    s.link("d", "cel")
    s.link("e", "cel")
    s.link("f", "j", endArrow=False)
    s.link("j", "cel")
    for t in ("g1", "g2", "g3"):
        s.link("g", t)
    s.link("g", "cel", label="le")
    s.save("kivetelek")


def formak():
    s = Sheet("Dobozformák: az oldal közepe különböző formákon")
    shapes = ["ellipse", "diamond", "hexagon", "capsule", "cutCorner", "chamfered", "rectangle", "rounded"]
    s.add(box("mid", "Közép", 0, 0, 240, 140, shape="ellipse", fill=4))
    for k, shape in enumerate(shapes):
        a = 2 * math.pi * k / len(shapes)
        s.add(box("f%d" % k, shape, round(math.cos(a) * 560), round(math.sin(a) * 380), 160, 80, shape=shape))
        if k % 2:
            s.link("f%d" % k, "mid", appearance=LOOKS[k % 3])
        else:
            s.link("mid", "f%d" % k, color=3)
    s.link("f0", "f4", "circuit", appearance="dashed", label="szemben")
    s.save("formak")


def nagy():
    s = Sheet("Nagy lap: 120 doboz, Circuit vonalak")
    rnd = random.Random(11)
    cols, rows = 12, 10
    for r in range(rows):
        for c in range(cols):
            s.add(box("b%d-%d" % (r, c), "%d.%d" % (r + 1, c + 1), c * 260 + rnd.randint(-30, 30), r * 190 + rnd.randint(-20, 20), 130, 56))
    for r in range(rows):
        for c in range(cols):
            for _ in range(1 + (rnd.random() < .35)):
                rr = min(rows - 1, max(0, r + rnd.randint(-2, 2))); cc = min(cols - 1, max(0, c + rnd.randint(-3, 3)))
                if (rr, cc) != (r, c):
                    s.link("b%d-%d" % (r, c), "b%d-%d" % (rr, cc), appearance=LOOKS[rnd.randrange(3)] if rnd.random() < .2 else "plain")
    for hub in ("b2-3", "b6-8", "b8-2"):
        r, c = map(int, hub[1:].split("-"))
        for _ in range(6):
            rr = min(rows - 1, max(0, r + rnd.randint(-3, 3))); cc = min(cols - 1, max(0, c + rnd.randint(-4, 4)))
            if (rr, cc) != (r, c):
                s.link("b%d-%d" % (rr, cc), hub)
    s.save("nagy")


if __name__ == "__main__":
    for make in (fa, csillag, racs, szuk, kontener, vegyes, kivetelek, formak, nagy):
        make()
