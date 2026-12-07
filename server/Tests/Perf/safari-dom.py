#!/usr/bin/env python3
"""A szerkesztő rajzolójának működési ellenőrzése Safariban (WebDriver, valódi egéresemények). A régi („svg”) rajzoló
megszűnt (2026-12-01): az összevetés helyett a működési lépések eredménye.

Lépések laponként: kirajzolás (dobozok helye, kép), találat a dobozok és vonalak közepén, kijelölés kattintással,
pásztázás (jobb gomb; mozdulat közben és utána), görgős nagyítás, a vonalak és fogantyúk találati mérete, doboz és
konténer húzása (visszavonva), táblázat
szerkesztése nagyított vásznon (cellák kattinthatók-e), szövegfájl megnyitása, a távoli dobozok elrejtése
(`content-visibility`). Nem mérés: számokat nem, csak megfelelt / nem felelt meg.

Előfeltétel: szerver tesztmódban a mérő-adatmappával, Safariban engedélyezett távoli automatizálás, a Safari ablaka
látható (takarva nem fut a requestAnimationFrame). Használat:
    python3 -u Tests/Perf/safari-dom.py [LAP ...]        (alapból: tema-*, LiquidGlass, p300, tabla)
"""
import os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause, path   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHEETS = sys.argv[1:] or ["tema-1", "tema-3", "tema-4", "tema-6", "tema-7", "tema-8", "LiquidGlass", "p300", "tabla"]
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

def probe(s, sheet):
    """Egy lap bejárása egy rajzolóval; az eredmény a két rajzoló összevetéséhez."""
    out = {}
    # `TN_PERF`: a szerkesztő változata (tnPerf JSON), pl. '{"htmlLayer":false}' – a régi foreignObject-es rajz.
    s.open(BASE + "/open?path=" + sheet, os.environ.get("TN_PERF", "{}"))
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
    out["area"] = a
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
        # A Safari WebDriver nem ad dupla kattintást (a második kattintás `detail` értéke is 1, 2026-12-07): a valódi
        # dupla kattintás kézi ellenőrzés. Tartalék: a helyi menü „Cellák szerkesztése” pontja.
        if not editing:
            s.pointer([move(n[0] + n[2] / 2, n[1] + n[3] / 2, 0), RIGHT_DOWN, pause(60), RIGHT_UP]); time.sleep(.6)
            item = s.js("const b = [...document.querySelectorAll('button, [role=menuitem]')].find(e => /Cellák szerkesztése/.test(e.textContent + ' ' + (e.getAttribute('aria-label') ?? '') + ' ' + (e.title ?? '')) && e.getBoundingClientRect().width > 0); if (!b) return null; const r = b.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2}")
            if item: click(s, item["x"], item["y"]); time.sleep(.9)
            editing = s.js("return !!document.querySelector('.tn-table.tn-editing')")
            out["tableMenu"] = True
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

def hits(sheet, label, state):
    """A látható dobozok közepén a doboz maga (vagy egy vonalvég-fogantyú) van-e felül, és a vonalak közepén a vonal."""
    nodes, edges = state["nodes"], state["edges"]
    other = [i for i, n in nodes.items() if n[4] not in (i, "fogantyú", None)]
    lost = [i for i, e in edges.items() if e[2] not in (i, "fogantyú")]
    # Átfedő dobozok és a dobozok fölött futó vonalak miatt a „más van felül” nem feltétlenül hiba: tájékoztató.
    note(sheet, "ok", "%s: %d doboz, %d vonal; a közepén más elem van felül: %d doboz (%s), %d vonal (%s)" % (
        label, len(nodes), len(edges), len(other), ", ".join(other[:4]), len(lost), ", ".join(lost[:4])))

def check(sheet, r):
    """A rajzoló működése egy lapon (a régi rajzolóval való összevetés 2026-12-01-én megszűnt)."""
    note(sheet, "ok", "elemszám: %s" % r["counts"])
    hits(sheet, "nyugalomban", r["rest"])
    for key, text in (("select", "doboz kijelölése kattintással"), ("selectEdge", "vonal kijelölése kattintással"), ("file", "szövegfájl megnyitása dupla kattintással")):
        if key in r: note(sheet, "ok" if r[key] else "hiba", text + (": rendben" if r[key] else ": nem sikerült"))
    for key, want, text in (("panDuring", (160, 90), "pásztázás közben"), ("panAfter", (160, 90), "pásztázás után"), ("panBack", (0, 0), "pásztázás vissza"),
                            ("dragDuring", (120, 80), "dobozhúzás közben"), ("dragAfter", (120, 80), "dobozhúzás után"), ("dragUndo", (0, 0), "dobozhúzás visszavonva"),
                            ("containerDuring", (100, 60), "konténerhúzás közben (a tartalmával)"), ("containerUndo", (0, 0), "konténerhúzás visszavonva")):
        if key not in r: continue
        if near(r.get(key), *want): note(sheet, "ok", "%s: elmozdulás %s" % (text, want))
        else: note(sheet, "hiba" if r.get(key) else "figyelem", "%s: várt %s, kapott %s" % (text, want, r.get(key)))
    if "panState" in r: hits(sheet, "pásztázás után", r["panState"])
    hits(sheet, "nagyítás után", r["zoom"])
    for key, text in (("hitRest", "nyugalomban"), ("hitZoom", "nagyítás után")):
        b = r[key]
        # Az elvárt méret: a vonal találati sávja 7, a vonalvég-fogantyú 10 képpont sugarú, nagyítástól függetlenül – 50%
        # nagyítás alatt viszont a tartalommal együtt kicsinyednek (app.css `.dom-canvas .wire-hit` / `.wire-handle`):
        # 14·k, illetve 20·k képpont.
        k = b["k"] or 1
        off = [name for name, want in (("band", min(7, 14 * k)), ("handle", min(10, 20 * k))) if b[name] is not None and abs(b[name] - want) > 1.5]
        note(sheet, "hiba" if off else "ok", "találati méretek %s (képpont; nagyítás %s: vonalsáv %s, fogantyú %s)" % (text, b["k"], b["band"], b["handle"]))
    hits(sheet, "a végén", r["end"])
    if "table" in r:
        t = r["table"] or {}
        good = t.get("editing") and t.get("cells", 0) > 0 and t.get("stillEditing")
        note(sheet, "ok" if good else "hiba", "táblázat szerkesztése nagyított vásznon: %s" % t)
    cull = r["cull"]
    if not cull["supported"]: note(sheet, "figyelem", "a content-visibility nincs támogatva: a távoli dobozok nem maradnak ki")
    elif cull["hiddenVisible"]: note(sheet, "hiba", "látható területen elrejtett doboz: %d" % cull["hiddenVisible"])
    else: note(sheet, "ok", "távoli dobozok elrejtve: %d / %d, látható területen egy sem" % (cull["hidden"], cull["layers"]))

def main():
    s = Safari()
    try:
        for sheet in SHEETS:
            print("== " + sheet, flush=True)
            try:
                check(sheet, probe(s, sheet))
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
