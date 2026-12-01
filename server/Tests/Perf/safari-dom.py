#!/usr/bin/env python3
"""A szerkesztő rajzolójának működési ellenőrzése Safariban (WebDriver, valódi egéresemények). A régi („svg”) rajzoló
megszűnt (2026-12-01): az összevető lépések önmagukkal vetnek össze, a működési lépések érvényesek.

Lépések laponként: kirajzolás (dobozok helye, kép), találat a dobozok és vonalak közepén, kijelölés kattintással,
pásztázás (jobb gomb; mozdulat közben és utána), görgős nagyítás, a vonalak és fogantyúk találati mérete, doboz és
konténer húzása (visszavonva), táblázat
szerkesztése nagyított vásznon (cellák kattinthatók-e), szövegfájl megnyitása, a távoli dobozok elrejtése
(`content-visibility`). Nem mérés: számokat nem, csak egyezést / eltérést ad.

Előfeltétel: szerver tesztmódban a mérő-adatmappával, Safariban engedélyezett távoli automatizálás, a Safari ablaka
látható (takarva nem fut a requestAnimationFrame). Használat:
    python3 -u Tests/Perf/safari-dom.py [LAP ...]        (alapból: tema-*, LiquidGlass, p300, tabla)
    TN_SHOTS=MAPPA   a képernyőképek (LAP-svg.png, LAP-dom.png) ide mentve
"""
import base64, json, os, struct, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause, path   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHEETS = sys.argv[1:] or ["tema-1", "tema-3", "tema-4", "tema-6", "tema-7", "tema-8", "LiquidGlass", "p300", "tabla"]
SHOTS = os.environ.get("TN_SHOTS")
RIGHT_DOWN, RIGHT_UP = {"type": "pointerDown", "button": 2}, {"type": "pointerUp", "button": 2}

# A lapon belüli segédek (dobozhelyek, találatok, találati méretek) a Chrome-ellenőrzővel közösek: Tests/Perf/parity.js.
PARITY = open(os.path.join(HERE, "parity.js"), encoding="utf-8").read()
STATE = "return __parity.state()"
# Ugyanez időkorláttal: takart ablaknál a rAF nem fut, a hívás ne várjon a végtelenségig.
FRAMES_SAFE = "return new Promise(done => { let n = 0; const from = performance.now(); const tick = () => { n++; if (performance.now() - from < 400) requestAnimationFrame(tick); }; requestAnimationFrame(tick); setTimeout(() => done(n), 700); })"
# Álló animációk a képi összevetéshez (a beszúrt <style>-t a CSP tiltja: CSSOM).
STILL = """
  const sheet = [...document.styleSheets].find(s => { try { return s.cssRules.length > 0; } catch { return false; } });
  sheet.insertRule("*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important}", sheet.cssRules.length);
  sheet.insertRule(".canvas-people,.canvas-aurora,.participants{visibility:hidden!important}", sheet.cssRules.length);
  return 1;
"""
CULL = "return __parity.cull()"

notes = []   # (lap, súlyosság, szöveg)
def note(sheet, level, text):
    notes.append((sheet, level, text)); print("   %s %s" % ({"hiba": "✗", "figyelem": "!", "ok": "✓"}[level], text), flush=True)

def state(s): return s.wait(STATE)
def shift(before, after, ids):
    """A megadott dobozok elmozdulása (dx, dy) a két állapot között; None, ha valamelyik hiányzik."""
    out = [(round(after["nodes"][i][0] - before["nodes"][i][0]), round(after["nodes"][i][1] - before["nodes"][i][1])) for i in ids if i in before["nodes"] and i in after["nodes"]]
    return out or None
def near(moves, dx, dy, slack=2): return bool(moves) and all(abs(x - dx) <= slack and abs(y - dy) <= slack for x, y in moves)
def click(s, x, y, count=1):
    actions = [move(x, y, 0)]
    for _ in range(count): actions += [DOWN, pause(40), UP, pause(70)]
    s.pointer(actions); time.sleep(.5)
def undo(s):
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "keys", "actions": [{"type": "keyDown", "value": ""}, {"type": "keyDown", "value": "z"}, {"type": "keyUp", "value": "z"}, {"type": "keyUp", "value": ""}]}]})
    time.sleep(.7)
def escape(s):
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "keys", "actions": [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}]}]})
    time.sleep(.5)

HITSIZE = "return __parity.hitsize()"
WHEEL = """
  const a = __perf.area(), delta = arguments[0];
  return new Promise(done => { let i = 0; const tick = () => { if (i++ < 8) { __perf.wheel(a.cx, a.cy, delta); setTimeout(tick, 20); } else done(1); }; tick(); });
"""
def wheel(s, delta):
    """Nyolc görgőlépés a látható terület közepén (időzítővel, nem a képkocka-ütemmel: takart ablaknál sem akad el)."""
    s.wait(WHEEL, delta)
def alive(s, where):
    """Fut-e még a képkocka-ütem (látszik-e az ablak); ha nem, a lap ellenőrzése megszakad."""
    if not s.wait(FRAMES_SAFE): raise RuntimeError("0 képkocka (%s): a Safari ablaka takarásba került." % where)

def pixels(s, name):
    """Képernyőkép negyed felbontáson (sips), nyers képpontokként: (szélesség, magasság, bájtok soronként felülről)."""
    data = base64.b64decode(s.call("GET", "/screenshot"))
    folder = SHOTS or tempfile.mkdtemp(prefix="tn-safari-dom-")
    os.makedirs(folder, exist_ok=True)
    png, bmp = os.path.join(folder, name + ".png"), os.path.join(folder, name + ".bmp")
    with open(png, "wb") as f: f.write(data)
    subprocess.run(["sips", "-s", "format", "bmp", "-Z", "800", png, "--out", bmp], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    raw = open(bmp, "rb").read()
    offset, width, height, depth = struct.unpack_from("<I", raw, 10)[0], *struct.unpack_from("<ii", raw, 18), struct.unpack_from("<H", raw, 28)[0]
    os.remove(bmp)
    if not SHOTS: os.remove(png); os.rmdir(folder)
    step, row = depth // 8, (width * depth // 8 + 3) & ~3
    rows = [raw[offset + i * row: offset + i * row + width * step] for i in range(abs(height))]
    if height > 0: rows.reverse()
    return width, abs(height), step, rows

def differing(a, b, area):
    """Az eltérő képpontok aránya a vászonterületen (csatornánként 24-nél nagyobb különbség)."""
    width, height, step, rows_a = a
    rows_b = b[3]
    if (width, height) != (b[0], b[1]): return None
    x0, x1, y0, y1 = int(area[0] * width), int(area[1] * width), int(area[2] * height), int(area[3] * height)
    bad = total = 0
    for y in range(y0, y1):
        ra, rb = rows_a[y], rows_b[y]
        if ra == rb: total += x1 - x0; continue
        for x in range(x0, x1):
            i = x * step
            total += 1
            if abs(ra[i] - rb[i]) > 24 or abs(ra[i + 1] - rb[i + 1]) > 24 or abs(ra[i + 2] - rb[i + 2]) > 24: bad += 1
    return bad / max(1, total)

def probe(s, sheet, renderer):
    """Egy lap bejárása egy rajzolóval; az eredmény a két rajzoló összevetéséhez."""
    out = {}
    s.open(BASE + "/edit/" + sheet, json.dumps({"renderer": renderer}))
    s.js(PARITY + "; return 1")
    out["frames"] = s.wait(FRAMES_SAFE)
    for _ in range(2):   # takart ablak: még kétszer előtérbe hozzuk
        if out["frames"]: break
        subprocess.run(["open", "-a", "Safari"]); time.sleep(1.5)
        out["frames"] = s.wait(FRAMES_SAFE)
    if not out["frames"]:
        front = subprocess.run("lsappinfo info -only name \"$(lsappinfo front)\"", shell=True, capture_output=True, text=True).stdout.strip()
        raise RuntimeError("0 képkocka: a Safari ablaka nem látszik (a lap állapota: %s; elöl: %s) – zárolt képernyőn vagy takarva nem fut a requestAnimationFrame." % (s.js("return document.visibilityState"), front or "?"))
    out["counts"] = s.js("return __perf.counts()")
    s.js(STILL); time.sleep(.6)
    a = s.js("const r = document.querySelector('.canvas-area').getBoundingClientRect(); return [r.left / innerWidth, (r.right - 430) / innerWidth, (r.top + 70) / innerHeight, (r.bottom - 70) / innerHeight]")
    out["area"], out["image"] = a, pixels(s, sheet + "-" + renderer)
    rest = out["rest"] = state(s)
    out["hitRest"] = s.js(HITSIZE)
    ids = list(rest["nodes"])[:12]
    # Kijelölés: az első doboz, amelynek a közepén ő van felül; majd egy vonal.
    box = next(((i, n) for i, n in rest["nodes"].items() if n[4] == i and n[5] == "box"), None) or next(((i, n) for i, n in rest["nodes"].items() if n[4] == i), None)
    if box:
        i, n = box
        click(s, n[0] + n[2] / 2, n[1] + n[3] / 2)
        out["select"] = s.js("return [...document.querySelectorAll('[data-node].own-selected')].map(g => g.dataset.node)") == [i]
    edge = next(((i, e) for i, e in rest["edges"].items() if e[2] == i), None)
    if edge:
        click(s, edge[1][0], edge[1][1])
        out["selectEdge"] = s.js("return document.querySelectorAll('.wire-own, .wire-own-halo').length") > 0
    empty = s.js("return __perf.emptyPoint()")
    if empty: click(s, empty["x"], empty["y"])
    # Pásztázás a jobb gombbal: mozdulat közben (a gomb lenyomva marad) és a rögzítés után.
    empty = s.js("return __perf.emptyPoint()")
    if empty:
        x, y = empty["x"], empty["y"]
        before = state(s)
        s.pointer([move(x, y, 0), RIGHT_DOWN, pause(120)] + path([(x, y), (x + 160, y + 90)], 16))
        time.sleep(.3)
        out["panDuring"] = shift(before, state(s), ids)
        s.pointer([pause(30), RIGHT_UP]); time.sleep(.8)
        out["panAfter"] = shift(before, state(s), ids)
        out["panState"] = state(s)
        s.pointer([move(x + 160, y + 90, 0), RIGHT_DOWN, pause(120)] + path([(x + 160, y + 90), (x, y)], 16) + [pause(40), RIGHT_UP]); time.sleep(.8)
        out["panBack"] = shift(before, state(s), ids)
    # Doboz húzása (visszavonva).
    now = state(s)
    box = next(((i, n) for i, n in now["nodes"].items() if n[4] == i and n[5] == "box"), None)
    if box:
        i, n = box
        x, y = n[0] + n[2] / 2, n[1] + min(n[3] / 2, 14)
        s.pointer([move(x, y, 0), DOWN, pause(120)] + path([(x, y), (x + 120, y + 80)], 16))
        time.sleep(.3)
        out["dragDuring"] = shift(now, state(s), [i])
        s.pointer([pause(30), UP]); time.sleep(.8)
        out["dragAfter"] = shift(now, state(s), [i])
        undo(s)
        out["dragUndo"] = shift(now, state(s), [i])
    # Konténer húzása a tartalmával (visszavonva): a gyerekek a konténerrel együtt mozognak.
    c = s.js("return __perf.container()")
    if c:
        now = state(s)
        kids = s.js("const root = document.querySelector('[data-node=\"' + CSS.escape(arguments[0]) + '\"]').getBoundingClientRect(); return Object.entries(arguments[1]).filter(([id, n]) => id !== arguments[0] && n[0] >= root.left && n[1] >= root.top && n[0] + n[2] <= root.right && n[1] + n[3] <= root.bottom).map(([id]) => id).slice(0, 6)", c["id"], now["nodes"])
        s.pointer([move(c["x"], c["y"], 0), DOWN, pause(120)] + path([(c["x"], c["y"]), (c["x"] + 100, c["y"] + 60)], 16))
        time.sleep(.3)
        out["containerDuring"] = shift(now, state(s), [c["id"]] + kids)
        s.pointer([pause(30), UP]); time.sleep(.8)
        undo(s)
        out["containerUndo"] = shift(now, state(s), [c["id"]] + kids)
        out["containerKids"] = len(kids)
    empty = s.js("return __perf.emptyPoint()")
    if empty: click(s, empty["x"], empty["y"])
    alive(s, "a húzások után")
    # Görgős nagyítás a látható terület közepén (a lapon belüli görgőeseményekkel), majd a rögzített állapot.
    wheel(s, -40)
    time.sleep(.9)
    zoomed = out["zoom"] = state(s)
    out["cull"] = s.js(CULL)
    out["hitZoom"] = s.js(HITSIZE)
    # Táblázat a nagyított vásznon: dupla kattintás → szerkesztés, a cellák kattinthatók-e (a találat a cella).
    table = next(((i, n) for i, n in zoomed["nodes"].items() if n[5] == "table" and n[4] == i), None)
    if table:
        i, n = table
        click(s, n[0] + n[2] / 2, n[1] + n[3] / 2, 2); time.sleep(.9)
        editing = s.js("return !!document.querySelector('.tn-table.tn-editing')")
        cells = s.js("return __perf.table.cells(12)") if editing else []
        out["table"] = {"editing": editing, "cells": len(cells)}
        if cells:
            click(s, cells[len(cells) // 2]["x"], cells[len(cells) // 2]["y"])
            out["table"]["stillEditing"] = s.js("return !!document.querySelector('.tn-table.tn-editing')")
        escape(s); escape(s)
        empty = s.js("return __perf.emptyPoint()")
        if empty: click(s, empty["x"], empty["y"])
    # Szövegfájl: dupla kattintás → szerkeszthető mező kap fókuszt.
    file = next(((i, n) for i, n in zoomed["nodes"].items() if n[5] in ("file", "text") and n[4] == i), None)
    if file:
        i, n = file
        click(s, n[0] + n[2] / 2, n[1] + n[3] / 2, 2); time.sleep(.9)
        out["file"] = bool(s.js("return __perf.editable()"))
        escape(s); escape(s)
        empty = s.js("return __perf.emptyPoint()")
        if empty: click(s, empty["x"], empty["y"])
    # Vissza a kiinduló nagyításra (a nézet a lapba mentődik).
    wheel(s, 40)
    time.sleep(.9)
    out["end"] = state(s)
    alive(s, "a lap végén")
    out["types"] = sorted({str(n[5]) for n in rest["nodes"].values()})
    return out

def same_places(sheet, label, a, b, slack=1.5):
    """A két rajzoló dobozhelyei és találatai ugyanabban az állapotban."""
    ids = set(a["nodes"]) & set(b["nodes"])
    only = set(a["nodes"]) ^ set(b["nodes"])
    off = [i for i in ids if any(abs(a["nodes"][i][k] - b["nodes"][i][k]) > slack for k in range(4))]
    hits = [i for i in ids if a["nodes"][i][4] != b["nodes"][i][4] and "fogantyú" not in (a["nodes"][i][4], b["nodes"][i][4])]
    handles = [i for i in ids if a["nodes"][i][4] != b["nodes"][i][4] and "fogantyú" in (a["nodes"][i][4], b["nodes"][i][4])]
    edges = set(a["edges"]) & set(b["edges"])
    edge_off = [i for i in edges if abs(a["edges"][i][0] - b["edges"][i][0]) > 3 or abs(a["edges"][i][1] - b["edges"][i][1]) > 3]
    edge_hits = [i for i in edges if a["edges"][i][2] != b["edges"][i][2] and "fogantyú" not in (a["edges"][i][2], b["edges"][i][2])]
    handles += [i for i in edges if a["edges"][i][2] != b["edges"][i][2] and "fogantyú" in (a["edges"][i][2], b["edges"][i][2])]
    text = "%s: %d doboz, %d vonal" % (label, len(ids), len(edges))
    problems = []
    if only: problems.append("csak az egyik rajzolónál látható doboz: %d (%s)" % (len(only), ", ".join(sorted(only)[:4])))
    if off: problems.append("eltérő dobozhely: %d (%s)" % (len(off), ", ".join("%s svg %s ↔ dom %s" % (i, a["nodes"][i][:4], b["nodes"][i][:4]) for i in off[:3])))
    if hits: problems.append("eltérő találat a doboz közepén: %d (%s)" % (len(hits), ", ".join("%s svg→%s dom→%s" % (i, a["nodes"][i][4], b["nodes"][i][4]) for i in hits[:4])))
    if edge_off: problems.append("eltérő vonalközép: %d (%s)" % (len(edge_off), ", ".join("%s svg %s ↔ dom %s" % (i, a["edges"][i][:2], b["edges"][i][:2]) for i in edge_off[:3])))
    if edge_hits: problems.append("eltérő találat a vonal közepén: %d (%s)" % (len(edge_hits), ", ".join("%s svg→%s dom→%s" % (i, a["edges"][i][2], b["edges"][i][2]) for i in edge_hits[:4])))
    if problems: note(sheet, "hiba", text + " – " + "; ".join(problems))
    else: note(sheet, "ok", text + " – a helyek és a találatok egyeznek")
    # Kicsinyített nézetben a Safari a régi rajzolónál a vonalvég-fogantyút a nagyítással arányosan kisebbnek találja (az
    # új rajzolónál és a Chrome-ban állandó, 10 képpont sugarú): az apró dobozok közepén ezért más lehet felül.
    if handles: note(sheet, "figyelem", "%s: %d helyen csak az egyik rajzolónál van vonalvég-fogantyú felül (%s)" % (label, len(handles), ", ".join(handles[:4])))

def compare(sheet, svg, dom):
    if svg["counts"]["nodes"] != dom["counts"]["nodes"] or svg["counts"]["edges"] != dom["counts"]["edges"]:
        note(sheet, "hiba", "eltérő elemszám: svg %s ↔ dom %s" % (svg["counts"], dom["counts"]))
    same_places(sheet, "nyugalomban", svg["rest"], dom["rest"])
    ratio = differing(svg["image"], dom["image"], dom["area"])
    if ratio is None: note(sheet, "figyelem", "a két kép mérete eltér, nincs képi összevetés")
    else: note(sheet, "ok" if ratio < .03 else "hiba", "képi eltérés (negyed felbontáson): %.2f%%" % (100 * ratio))
    for key, text in (("select", "doboz kijelölése kattintással"), ("selectEdge", "vonal kijelölése kattintással"), ("file", "szövegfájl megnyitása dupla kattintással")):
        if key in dom or key in svg:
            good = dom.get(key)
            note(sheet, "ok" if good else ("hiba" if svg.get(key) else "figyelem"), text + (": rendben" if good else ": nem sikerült (svg: %s, dom: %s)" % (svg.get(key), dom.get(key))))
    for key, want, text in (("panDuring", (160, 90), "pásztázás közben"), ("panAfter", (160, 90), "pásztázás után"), ("panBack", (0, 0), "pásztázás vissza"),
                            ("dragDuring", (120, 80), "dobozhúzás közben"), ("dragAfter", (120, 80), "dobozhúzás után"), ("dragUndo", (0, 0), "dobozhúzás visszavonva"),
                            ("containerDuring", (100, 60), "konténerhúzás közben (a tartalmával)"), ("containerUndo", (0, 0), "konténerhúzás visszavonva")):
        if key not in dom and key not in svg: continue
        good, reference = near(dom.get(key), *want), near(svg.get(key), *want)
        if good: note(sheet, "ok", "%s: elmozdulás %s" % (text, want))
        else: note(sheet, "hiba" if reference else "figyelem", "%s: várt %s, dom %s, svg %s" % (text, want, dom.get(key), svg.get(key)))
    if "panState" in svg and "panState" in dom: same_places(sheet, "pásztázás után", svg["panState"], dom["panState"])
    same_places(sheet, "nagyítás után", svg["zoom"], dom["zoom"])
    for key, text in (("hitRest", "nyugalomban"), ("hitZoom", "nagyítás után")):
        a, b = svg[key], dom[key]
        # Az elvárt méret állandó (sáv 7, fogantyú 10 képpont); a régi rajzoló Safariban kicsinyítve ettől eltér (lásd fent).
        off = [name for name, want in (("band", 7), ("handle", 10)) if b[name] is not None and abs(b[name] - want) > 1.5]
        sizes = "nagyítás %s: vonalsáv svg %s ↔ dom %s, fogantyú svg %s ↔ dom %s" % (b["k"], a["band"], b["band"], a["handle"], b["handle"])
        note(sheet, "hiba" if off else "ok", "találati méretek %s (képpont; %s)" % (text, sizes))
    same_places(sheet, "a végén", svg["end"], dom["end"])
    if "table" in dom or "table" in svg:
        t, r = dom.get("table") or {}, svg.get("table") or {}
        good = t.get("editing") and t.get("cells", 0) > 0 and t.get("stillEditing")
        note(sheet, "ok" if good else ("hiba" if r.get("cells", 0) > 0 else "figyelem"), "táblázat szerkesztése nagyított vásznon: dom %s, svg %s" % (t, r))
    cull = dom["cull"]
    if not cull["supported"]: note(sheet, "figyelem", "a content-visibility nincs támogatva: a távoli dobozok nem maradnak ki")
    elif cull["hiddenVisible"]: note(sheet, "hiba", "látható területen elrejtett doboz: %d" % cull["hiddenVisible"])
    else: note(sheet, "ok", "távoli dobozok elrejtve: %d / %d, látható területen egy sem" % (cull["hidden"], cull["layers"]))

def main():
    s = Safari()
    try:
        for sheet in SHEETS:
            print("== " + sheet, flush=True)
            try:
                results = {}
                # A régi („svg”) rajzoló 2026-12-01-én megszűnt: egy bejárás van, az összevető lépések (helyek, találatok,
                # kép) önmagával vetik össze – a működési lépések (kijelölés, pásztázás, húzás, táblázat, fájl) érvényesek.
                print("   … bejárás", flush=True)
                results["dom"] = results["svg"] = probe(s, sheet, "dom")
                compare(sheet, results["svg"], results["dom"])
            except Exception as error:   # egy lap hibája nem állítja meg a többit
                note(sheet, "hiba", "megszakadt: " + str(error)[:300])
                if os.environ.get("TN_DEBUG"): import traceback; traceback.print_exc()
                if "0 képkocka" in str(error): break
    finally:
        try: s.js("localStorage.removeItem('tnPerf'); return 1")
        except Exception: pass
        s.close()
    bad = [n for n in notes if n[1] == "hiba"]
    print("\nÖsszesen: %d lap, %d hiba, %d figyelmeztetés" % (len(SHEETS), len(bad), len([n for n in notes if n[1] == "figyelem"])))
    for sheet, _, text in bad: print("  ✗ %s: %s" % (sheet, text))
    return 1 if bad else 0

if __name__ == "__main__": sys.exit(main())
