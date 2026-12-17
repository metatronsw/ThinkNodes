"""A ThinkDemo Manual mappája: minden fő felületről egy lap, a felület vektoros képével (capture-ui.mjs) és körülötte
magyarázó dobozokkal; a nyilak a gombokat keretező kiemelésekre mutatnak. A szövegek a manual-spec.json-ban vannak,
a gombok helye a .build/manual-capture/<lap>.json „anchors” listájában. Külön lap a gyorsbillentyűk táblázata.
"""
import json, os, re
from lib import table, text_height

HERE = os.path.dirname(os.path.abspath(__file__))
CAPTURE = os.path.join(HERE, "../../.build/manual-capture")
HOTKEYS = os.path.join(HERE, "../../docs/hotkeys.json")

NOTE_W, ROW_W, GAP = 260, 230, 20
RING, NOTE_FILL, ACCENT = 14, 18, 14   # paletta: Narancs keret és vonal, Méz pasztell cetli


def spread(items, lo, hi, gap):
    """1D elrendezés: items = [(ideális középpont, méret)], átfedés nélkül, a lehető legközelebb az ideálishoz."""
    order = sorted(range(len(items)), key=lambda i: items[i][0])
    clusters = []  # [tagok, kezdőpont]
    for i in order:
        clusters.append([[i], items[i][0] - items[i][1] / 2])
        while len(clusters) > 1:
            a, b = clusters[-2], clusters[-1]
            a_len = sum(items[j][1] for j in a[0]) + gap * (len(a[0]) - 1)
            if a[1] + a_len + gap <= b[1]: break
            members = a[0] + b[0]
            # A klaszter kezdete: a tagok ideális kezdőpontjainak átlaga (a klaszteren belüli eltolással).
            offsets, acc = [], 0
            for j in members:
                offsets.append(acc); acc += items[j][1] + gap
            start = sum(items[j][0] - items[j][1] / 2 - off for j, off in zip(members, offsets)) / len(members)
            clusters[-2:] = [[members, start]]
    pos = {}
    for members, start in clusters:
        acc = start
        for j in members:
            pos[j] = acc + items[j][1] / 2; acc += items[j][1] + gap
    # Határok: ha kilóg, eltolás (egyszerű, a sor egészét tolja).
    if pos:
        first = min(pos[j] - items[j][1] / 2 for j in pos); last = max(pos[j] + items[j][1] / 2 for j in pos)
        shift = max(0, lo - first) - max(0, last - hi)
        for j in pos: pos[j] += shift
    return [pos[i] for i in range(len(items))]


def note_text(note):
    head = "**" + note["title"] + "**"
    if note.get("keys"): head += "\n`" + note["keys"] + "`"
    return head + "\n" + note["text"]


def manual_page(folder, page, capture):
    s = folder.sheet(page["sheet"], page["title"], theme=1, palette=1)
    W, H = (capture["width"], capture["height"]) if capture else (1440, 900)
    # A horgonyok a hivatkozás (ref) JSON-alakja szerint (capture-ui.mjs), így a cetlik sorrendje szabadon változhat.
    found = (capture or {}).get("anchors") or {}
    anchors = [found.get(json.dumps(note["ref"], ensure_ascii=False, separators=(",", ":"))) if isinstance(found, dict) else None
               for note in page["notes"]]
    for i, note in enumerate(page["notes"]):
        ref = note["ref"]
        if "pt" in ref: anchors[i] = {"x": ref["pt"][0], "y": ref["pt"][1], "w": 0, "h": 0}
        if "rect" in ref: anchors[i] = dict(zip("xywh", ref["rect"]))
    svg = open(os.path.join(CAPTURE, page["key"] + ".svg"), encoding="utf-8").read() if capture else None
    # Kivágás nagyítva (pl. a helyi menü): a kép viewBox-a a kivágott rész, a horgonyok átszámolva.
    if page.get("crop"):
        x0, y0, cw, ch = page["crop"]
        k = page.get("scale", 1)
        W, H = round(cw * k), round(ch * k)
        if svg:
            svg = re.sub(r'^<svg([^>]*?) width="[^"]*" height="[^"]*" viewBox="[^"]*"',
                         lambda m: '<svg%s width="%d" height="%d" viewBox="%g %g %g %g"' % (m.group(1), W, H, x0, y0, cw, ch), svg, count=1)
        anchors = [a and {"x": (a["x"] - x0) * k, "y": (a["y"] - y0) * k, "w": a["w"] * k, "h": a["h"] * k} for a in anchors]
        anchors = [a if a and -5 <= a["x"] + a["w"] / 2 <= W + 5 and -5 <= a["y"] + a["h"] / 2 <= H + 5 else None for a in anchors]

    # A felület képe „képernyő” kerettel.
    s.box("frame", W / 2, H / 2, W + 36, H + 36, "", fill=1, shape="rounded")
    if capture:
        asset = folder.add_file(page["key"] + ".svg", svg, media=True)
        s.file("screen", "image", asset, page["key"] + ".svg", W / 2, H / 2, W, H, show=False)

    # Oldalak: fent/lent a fejléc és a lábléc elemei, oldalt a többi (a közelebbi szél felé).
    sides = {"top": [], "bottom": [], "left": [], "right": []}
    for i, (note, a) in enumerate(zip(page["notes"], anchors)):
        if not a: continue
        cx, cy = a["x"] + a["w"] / 2, a["y"] + a["h"] / 2
        if note.get("side"): side = note["side"]
        elif cy < 80: side = "top"
        elif cy > H - 80: side = "bottom"
        else: side = "left" if cx < page.get("split", W / 2) else "right"
        sides[side].append((i, note, a, cx, cy))

    def marker(i, a, side):
        """Nagyobb elemen keret, kis gombon (ahol a keretek egymásba lógnának) pont a gomb széle mellett, a cetli felőli
        oldalon. A pontnak (csomópont) két vonal kell: a második a kép mögött fut (szabad végű vonal mindig a dobozok
        mögött van), így nem látszik."""
        if a["w"] >= 56 or a["w"] == 0:
            w, h = max(64, a["w"] + 8), max(40, a["h"] + 8)
            return s.box("ring-%d" % i, a["x"] + a["w"] / 2, a["y"] + a["h"] / 2, round(w), round(h), "", fill=RING,
                         backgroundMode="empty", frameWidth=3, shape="rounded")
        cx, cy = a["x"] + a["w"] / 2, a["y"] + a["h"] / 2
        x, y = {"top": (cx, a["y"] + 4), "bottom": (cx, a["y"] + a["h"] - 4),
                "left": (a["x"] + 4, cy), "right": (a["x"] + a["w"] - 4, cy)}[side]
        dot = s.junction("dot-%d" % i, round(x), round(y), size=12, fill=RING)
        s.edge(dot, {"x": W / 2, "y": H / 2}, color=ACCENT, endArrow=False, appearance="plain")
        return dot

    def place(i, note, a, x, y, w, side):
        nid = "note-%d" % i
        s.box(nid, round(x), round(y), w, None, note_text(note), fill=NOTE_FILL, fs=14, align="left")
        s.edge(nid, marker(i, a, side), color=ACCENT, size=2)

    top_y = 0
    for side in ("top", "bottom"):
        group = sides[side]
        if not group: continue
        heights = [text_height(note_text(n), ROW_W, 14) for _, n, *_ in group]
        xs = spread([(g[3], ROW_W) for g in group], -NOTE_W - 140, W + NOTE_W + 140, GAP)
        tallest = max(heights)
        for (i, note, a, cx, cy), x, h in zip(group, xs, heights):
            y = -90 - tallest / 2 if side == "top" else H + 90 + tallest / 2
            place(i, note, a, x, y, ROW_W, side)
        if side == "top": top_y = -90 - tallest
    for side in ("left", "right"):
        group = sides[side]
        if not group: continue
        heights = [text_height(note_text(n), NOTE_W, 14) for _, n, *_ in group]
        # Azonos magasságú horgonyoknál a felső cetli a távolabbi elemre mutat, így a nyilak nem keresztezik egymást.
        lean = -1e-3 if side == "left" else 1e-3
        ys = spread([(g[4] + lean * g[3], h) for g, h in zip(group, heights)], top_y + 40, H + 400, GAP + 6)
        x = -110 - NOTE_W / 2 if side == "left" else W + 110 + NOTE_W / 2
        for (i, note, a, cx, cy), y in zip(group, ys):
            place(i, note, a, x, y, NOTE_W, side)

    intro = "# " + page["title"] + "\n\n" + page["intro"]
    h = text_height(intro, W, 18)
    s.heading("title", W / 2, top_y - 70 - h / 2, W, intro, fs=18)
    return s


def hotkeys_page(folder):
    s = folder.sheet("gyorsbillentyuk", "Gyorsbillentyűk", theme=1, palette=1)
    sections = json.load(open(HOTKEYS, encoding="utf-8"))
    intro = ("# Gyorsbillentyűk\n\nA szerkesztő összes billentyűje és egérmozdulata (forrás: docs/hotkeys.json). "
             "A ⌘ a Mac, a Ctrl a többi rendszer jele; a „/” vagylagos, a „+” együtt nyomandó.")
    s.heading("title", 1730, -140, 3460, intro, fs=18)
    styles = [{}, {"b": 1, "fill": "#3e63dd", "color": "#ffffff"}, {"b": 1}, {"color": "#60646c", "i": 1}]
    x = 0
    for n, section in enumerate(sections):
        rows = [[{"v": "Billentyű", "s": 1}, {"v": "Művelet", "s": 1}, {"v": "Hol", "s": 1}]]
        for r in section["rows"]:
            rows.append([{"v": " / ".join(" + ".join(c) for c in r["keys"]), "s": 2}, r["action"], {"v": r.get("where", ""), "s": 3}])
        name = "Billentyűk %d – %s.tntable" % (n + 1, section["title"])
        asset = folder.add_file(name, table("tbl-keys-%d" % n, section["title"], rows, styles, widths=[300, 230, 260]))
        h = round(24.5 * len(rows) + 56)
        s.file("keys-%d" % n, "table", asset, name, x + 410, 40 + h / 2, 820, h, show=True, text=section["title"])
        x += 870
    return s


def build(p):
    spec = json.load(open(os.path.join(HERE, "manual-spec.json"), encoding="utf-8"))
    folder = p.folder("manual", "Manual")
    index = folder.sheet("manual", "Manual – kezelési útmutató", theme=1, palette=10)
    p.main["manual"] = "manual"
    pages = []
    for page in spec["pages"]:
        path = os.path.join(CAPTURE, page["key"] + ".json")
        capture = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else None
        manual_page(folder, page, capture)
        pages.append(page)
    hotkeys_page(folder)

    index.heading("title", 1000, -60, 1900,
                  "# Manual\n\nA ThinkNodes minden fő felülete egy-egy lapon: a felület valódi képe (generált SVG), körülötte "
                  "a gombok magyarázata és gyorsbillentyűje. A teljes, szöveges útmutató a főoldal **Útmutató** gombja alatt "
                  "(utmutato.html) található.", fs=18)
    entries = [(pg["sheet"], pg["title"]) for pg in pages] + [("gyorsbillentyuk", "Gyorsbillentyűk")]
    for n, (sheet, title) in enumerate(entries):
        col, row = n % 4, n // 4
        index.link("p-" + sheet, 175 + col * 550, 290 + row * 400, 500, 320, "sheet", sheet, title)
    index.box("flow", 1000, 290 + ((len(entries) + 3) // 4) * 400 - 140, 1900, None,
                     "**Ajánlott sorrend:** Főoldal → Oldaltérkép → Szerkesztő (vászon, helyi menü, vászonbeállítások) → Log → Chat → "
                     "Fájlok → Admin. A gyorsbillentyűk lapja nyomtatható puskának is.", fill=2, fs=16)
