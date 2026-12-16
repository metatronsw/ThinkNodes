#!/usr/bin/env python3
"""Doboz megfogása és húzása élő .web oldal mellett Safariban (editor.js hideIdleLayers): az első mozdulattól a doboz első
megmozdulásáig eltelt idő, a húzás leghosszabb képkockája, és hogy a doboz vonala húzás közben látszik-e. Mérés: előtte szólni kell.
A dobozt a végén visszaviszi a helyére.
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-drag.py ['tnPerf JSON'] [körök=5] [KÉP FÁJL]
"""
import base64, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP, pause   # noqa: E402

PICK = """const webs = new Set([...document.querySelectorAll('.web-live[data-live]')].map(e => e.dataset.live)), ends = new Set(arguments[0]);
  const c = [...document.querySelectorAll('.world > .node-layer [data-node]')].filter(e => ends.has(e.dataset.node) && !webs.has(e.dataset.node)).map(e => ({id: e.dataset.node, b: e.getBoundingClientRect()}))
    .find(({b}) => b.width > 25 && b.height > 8 && b.top > 150 && b.bottom < 750 && b.left > 250 && b.right < 1100);
  return c && [c.id, c.b.left + c.b.width / 2, c.b.top + c.b.height / 2]"""

def main():
    import json
    options, rounds, picture = (sys.argv[1:] + [None] * 3)[:3]
    sheet = json.load(open(os.path.join(HERE, "..", "..", "..", "projects", "test", "flexpont", "kezelo_felulet.thnode"), encoding="utf-8"))
    ends = [v for e in sheet["edges"] for v in (e.get("source"), (e.get("target") or {}).get("node") if isinstance(e.get("target"), dict) else e.get("target")) if isinstance(v, str)]
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100})
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), "test/flexpont/kezelo_felulet"), options or None); time.sleep(12)
        id, x, y = s.js(PICK, ends)
        s.js("""const id = arguments[0]; window.__d = {frames: [], moves: []}; addEventListener('pointermove', e => __d.moves.push([performance.now(), e.buttons]), true); addEventListener('pointerdown', () => { __d.down = performance.now(); }, true);
          (function tick(t) { const e = document.querySelector('[data-node="' + id + '"]'), b = e.getBoundingClientRect(); __d.frames.push([performance.now(), b.left, b.top]); requestAnimationFrame(tick); })(); return 1""", id)
        print(options or "(alap)", "doboz", id, "fókusz", s.js("return document.hasFocus()"), flush=True)
        for number in range(int(rounds or 5)):
            s.js("__d.frames.length = 0; __d.moves.length = 0; return 1")
            there = [move(x + 6 * i, y + 4 * i, 16) for i in range(1, 16)]
            s.pointer([move(x, y, 60), pause(300), DOWN, pause(120)] + there); time.sleep(.3)
            if number == 0:
                print("  mozgó / kiemelt réteg húzás közben:", s.js("return [...document.querySelectorAll('.world > .wire-layer:is(.moving, .raised)')].map(e => (e.getAttribute('class').replace('world-svg wire-layer ', '')) + ': ' + getComputedStyle(e).visibility + ', vonal ' + e.querySelectorAll('g.wire').length)"), flush=True)
                if picture: open(picture, "wb").write(base64.b64decode(s.call("GET", "/screenshot")))
            s.pointer([move(x + 6 * i, y + 4 * i, 16) for i in range(14, 0, -1)] + [move(x, y, 30), pause(60), UP]); time.sleep(.6)
            first, longest, press = s.js("""const f = __d.frames, m = __d.moves.find(v => v[1] === 1), i = f.findIndex(v => v[0] > m[0] && Math.hypot(v[1] - f[0][1], v[2] - f[0][2]) > 1);
              let g = 0; for (let k = 1; k < f.length; k++) if (f[k][0] > __d.down) g = Math.max(g, f[k][0] - f[k - 1][0]);
              let p = 0; for (let k = 1; k < f.length; k++) if (f[k][0] > __d.down && f[k - 1][0] < m[0]) p = Math.max(p, f[k][0] - f[k - 1][0]);
              return [i < 0 ? -1 : f[i][0] - m[0], g, p]""")
            print("  %d. első elmozdulás %4d ms   leghosszabb képkocka %4d ms (lenyomáskor %d ms)" % (number + 1, first, longest, press), flush=True)
            s.pointer([move(400, 880, 60), DOWN, UP]); time.sleep(.8)
    finally: s.close()

if __name__ == "__main__": main()
