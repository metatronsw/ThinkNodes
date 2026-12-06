#!/usr/bin/env python3
"""Lézer és filc Safariban (WebDriver): képkockaidők a Safariban, miközben (1) egy másik résztvevő Chrome-ból rajzol
(Tests/Perf/chrome-draw-peer.mjs), illetve (2) a Safari maga rajzol valódi egérrel. Összehasonlításul nyugalmi felvétel.
A saját rajz a végén Esc-re törlődik (a filcé is), a rajzeszköz kikapcsol.
Használat: python3 Tests/Perf/safari-draw.py [LAP=test/perf/doboz-300] [--base URL]
"""
import json, math, os, subprocess, sys, time
from perf import Safari, editor_url, move, pause, recorded, DOWN, UP

HERE = os.path.dirname(os.path.abspath(__file__))
NODE = os.path.expanduser("~/X-Code/RunTime/NodeJS/current/bin/node")

def summary(frames):
    return {k: frames.get(k) for k in ("fps", "p95", "max", "over50")}

def peer(s, sheet, kind, seconds=9):
    """A Chrome-os résztvevő rajzol; a Safari a rajzolás alatt 5 mp-et rögzít."""
    proc = subprocess.Popen([NODE, os.path.join(HERE, "chrome-draw-peer.mjs"), sheet, str(seconds), kind], stdout=subprocess.PIPE, text=True)
    line = ""
    for _ in range(80):
        line = proc.stdout.readline().strip()
        if line in ("rajzol",) or line.startswith("HIBA") or not line and proc.poll() is not None: break
    if line != "rajzol":
        proc.wait(); return {"skipped": "a Chrome-os résztvevő nem rajzol (" + line + ")"}
    time.sleep(1)
    # Látszik-e a másik rajza: a rajzoló canvas festett képpontjai (ritkított mintavétellel) a felvétel közben.
    PAINTED = """const c = document.querySelector('canvas.laser-overlay, .laser-overlay canvas'); if (!c || !c.width) return -1;
      const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 64) if (d[i]) n++; return n"""
    painted = []
    frames = recorded(s, lambda: [painted.append(s.js(PAINTED)) or time.sleep(1) for _ in range(5)], 0)
    seen = max(painted)
    proc.wait()
    return {**summary(frames), "painted": seen}

def circles(cx, cy, rounds=4):
    acts = [move(cx + 160, cy, 0), DOWN, pause(20)]
    for r in range(rounds):
        for i in range(1, 49): acts.append(move(cx + 160 * math.cos(i * math.pi / 24), cy + 110 * math.sin(i * math.pi / 24), 16))
    return acts + [pause(20), UP]

def own(s, kind):
    """A Safari maga rajzol (4 kör, valódi egérrel), majd Esc."""
    if kind == "marker":
        ok = s.js("""const b = document.querySelector('.laser-tool'); if (!b) return false;
          b.dispatchEvent(new MouseEvent('contextmenu', {bubbles: true, cancelable: true}));
          const o = document.querySelector('.draw-tools [aria-label="Filctoll"]'); if (!o) return false; o.click(); return true""")
    else:
        # Szkripttel kattint (mint a filcnél): a gomb az eszköztár alján lehet, a `move` pedig y = 880-nál vág – a valódi
        # kattintás a vászonra esett, a lézer be sem kapcsolt, és a mérés egy doboz húzását rögzítette (2026-12-06).
        ok = s.js("""const b = document.querySelector('.laser-tool'); if (!b) return false;
          if (b.getAttribute('aria-pressed') !== 'true') b.click(); return true""")
        time.sleep(.4)
    if not ok: return {"skipped": "nincs rajzeszköz"}
    if not s.js("return !!document.querySelector('.laser-overlay[data-tool]')"): return {"skipped": "a rajzeszköz nem kapcsolt be"}
    a = s.js("return __perf.area()")
    frames = recorded(s, lambda: s.pointer(circles(a["cx"], a["cy"])))
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}]}]})
    time.sleep(.5)
    # Kikapcsolás: a gomb kattintása (a kiválasztott eszköz marad, de nincs bekapcsolva).
    s.js("const b = document.querySelector('.laser-tool'); if (b?.getAttribute('aria-pressed') === 'true') b.click(); return 1"); time.sleep(.4)
    return {**summary(frames), "slow": frames.get("slow", [])[:6], "ms": frames.get("ms")}

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    base = sys.argv[sys.argv.index("--base") + 1] if "--base" in sys.argv else "http://localhost:8888"
    sheet = args[0] if args else "test/perf/doboz-300"
    s = Safari()
    out = {}
    try:
        s.open(editor_url(base, sheet))
        out["nyugalom"] = summary(recorded(s, lambda: time.sleep(4), 0))
        if "--own" not in sys.argv:
            out["másik lézere"] = peer(s, sheet, "laser")
            out["másik filce"] = peer(s, sheet, "marker")
        out["saját lézer"] = own(s, "laser")
        out["saját lézer 2"] = own(s, "laser")
        out["saját filc"] = own(s, "marker")
        for k, v in out.items(): print(k.ljust(14), json.dumps(v, ensure_ascii=False), flush=True)
    finally:
        s.close()

if __name__ == "__main__":
    main()
