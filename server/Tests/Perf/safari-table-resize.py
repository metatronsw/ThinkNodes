"""A táblázatdoboz átméretezése valódi egérrel Safariban: összehúzás, visszahúzás a táblázatnál nagyobbra, majd vízszintesen.
Igazított („Tartalom a dobozhoz”) táblázatnál `fitAspect`: a táblázat és a doboz arányának hányadosa (1 = teljes kitöltés).
Kiírja a doboz és a táblázat méretét, és hogy a tartalom görgethető-e. A végén visszavon.
Futtatás: python3 Tests/Perf/safari-table-resize.py [lap] [doboz]   (alap: test/szerkesztes/tabla-meret, t-budget)"""
import sys, time, json
import perf
sheet = sys.argv[1] if len(sys.argv) > 1 else "test/szerkesztes/tabla-meret"
node = sys.argv[2] if len(sys.argv) > 2 else "t-budget"
SEL = '[data-node="%s"] .node-surface' % node
STATE = """const id = arguments[0], g = document.querySelector('[data-node="' + id + '"]'), s = g.querySelector('.node-surface').getBoundingClientRect();
  const k = __perf.view().k; const out = {k: Math.round(k * 1000) / 1000, box: [+(s.width / k).toFixed(2), +(s.height / k).toFixed(2)]};
  for (const n of document.querySelectorAll('.html-part .node-note')) { const t = n.querySelector('table'); if (!t) continue;
    const r = t.getBoundingClientRect(), nr = n.getBoundingClientRect();
    Object.assign(out, {note: [n.clientWidth, n.scrollWidth, n.clientHeight, n.scrollHeight], table: [t.offsetWidth, t.offsetHeight], tableVis: [+(r.width / k).toFixed(2), +(r.height / k).toFixed(2)], noteVis: [+(nr.width / k).toFixed(2), +(nr.height / k).toFixed(2)]}); }
  const fit = document.querySelector('.table-fit .tn-table');
  if (fit) { const f = fit.getBoundingClientRect(); out.fitAspect = +((f.width / f.height) / (s.width / s.height)).toFixed(3); out.ratio = +(s.width / s.height).toFixed(3); }
  return out"""
s = perf.Safari()
try:
    s.open(perf.editor_url("http://localhost:8888", sheet))
    perf.focus_on(s, SEL, 700); time.sleep(1)
    b = s.js("const b = document.querySelector(arguments[0]).getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]", SEL)
    s.pointer(perf.tap(*b)); time.sleep(1)
    print("kezdet", json.dumps(s.js(STATE, node)))
    corner = lambda: s.js("const b = document.querySelector(arguments[0]).getBoundingClientRect(); return [b.right - 2, b.bottom - 2]", SEL)
    for label, (dx, dy) in (("összehúzva", (-150, -60)), ("visszahúzva", (300, 160)), ("jobbra", (200, 0))):
        c = corner()
        s.pointer([perf.move(c[0] - 8, c[1] - 8, 0), perf.pause(200), perf.move(*c), perf.pause(300)])
        perf.drag(s, [tuple(c), (c[0] + dx, c[1] + dy)], 14); time.sleep(1)
        print(label, json.dumps(s.js(STATE, node)))
    s.js("window.dispatchEvent(new KeyboardEvent('keydown', {key: 'z', metaKey: true, bubbles: true})); return 1")
finally:
    s.close()
