"""Munkafüzet fülsora Safariban (fejlesztői próba, 2026-12-19): képernyőkép nyugalmi, kijelölt, szerkesztett állapotban,
munkalapváltás után, valamint Alt + sarokhúzás és visszavonás. A képeket és a fülsáv helyét (CSS-képpont, képpontarány)
a kimeneti mappába írja; az összevetés: Tests/Perf/zz-fulek-osszevet.mjs.
Futtatás (tesztmódú szerverrel): python3 -u Tests/Perf/zz-safari-fulek.py KIMENET [lap] [doboz]
A Safarit nem hozza előtérbe: a fókusz nélküli ablak a WebDriver egéreseményeit elveszti, ezért a kattintás, a dupla
kattintás, az Alt + sarokhúzás és a Cmd + Z a lapon belül küldött eseményekkel megy (a szerkesztő ugyanazokat kezeli)."""
import sys, os, time, json, base64
import perf

out = sys.argv[1]
sheet = sys.argv[2] if len(sys.argv) > 2 else "test/munkalapok/munkalapok"
node = sys.argv[3] if len(sys.argv) > 3 else "t-negyed"
SEL = '[data-node="%s"] .node-surface' % node
os.makedirs(out, exist_ok=True)
meta = {}

GEOMETRY = """const id = arguments[0], g = document.querySelector('[data-node="' + id + '"] .node-surface').getBoundingClientRect();
  const part = document.querySelector('.node-html[data-node-part="' + id + '"]'), tabs = part && part.querySelector('.sheet-tabs');
  const r = el => { const b = el.getBoundingClientRect(); return [+b.left.toFixed(2), +b.top.toFixed(2), +b.width.toFixed(2), +b.height.toFixed(2)]; };
  return {surface: [g.left, g.top, g.width, g.height], dpr: devicePixelRatio, rest: !!(part && part.querySelector('img.node-rest, img.node-rest-handover')),
    focus: document.hasFocus(), k: __perf.view().k, tabs: tabs ? [...tabs.querySelectorAll('.sheet-tab')].map(t => [t.textContent, ...r(t)]) : null,
    ls: tabs ? getComputedStyle(tabs).letterSpacing : null, zoom: document.querySelector('.node-file-frame') ? getComputedStyle(document.querySelector('.node-file-frame')).zoom : null}"""

def shot(s, name):
    g = s.js(GEOMETRY, node)
    with open(os.path.join(out, name + ".png"), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
    meta[name] = g
    print(name, json.dumps(g), flush=True)
    return g

# Esemény a lap (x, y) pontján álló elemre: pointer- és egéresemények, `alt`-tal Alt lenyomva.
FIRE = """const [types, x, y, alt, buttons] = arguments, target = document.elementFromPoint(x, y);
  if (!target) return null;
  for (const type of types) {
    const init = {bubbles: true, cancelable: true, composed: true, clientX: x, clientY: y, button: 0, buttons: type.endsWith('up') || type === 'click' ? 0 : buttons,
      altKey: alt, pointerId: 1, pointerType: 'mouse', isPrimary: true, detail: type === 'dblclick' ? 2 : 1, view: window};
    const event = type.startsWith('pointer') ? new PointerEvent(type, init) : new MouseEvent(type, init);
    (type === 'pointermove' || type === 'pointerup' ? (document.elementFromPoint(x, y) || target) : target).dispatchEvent(event);
  }
  return target.className && (target.className.baseVal ?? target.className)"""

def fire(s, types, x, y, alt=False, buttons=1): return s.js(FIRE, types, x, y, alt, buttons)

def click_point(s, x, y):
    fire(s, ["pointerover", "pointerdown", "mousedown", "pointerup", "mouseup", "click"], x, y); time.sleep(.4)

def empty(s):
    p = s.js("return __perf.emptyPoint()")
    click_point(s, p["x"], p["y"])

def wait_live(s):
    for _ in range(40):
        if not s.js("const p = document.querySelector('.node-html[data-node-part=\"' + arguments[0] + '\"]'); return !!(p && p.querySelector('img.node-rest-handover, img.node-rest'))", node): break
        time.sleep(.2)
    time.sleep(.4)

def tab_center(s, label):
    return s.js("""const p = document.querySelector('.node-html[data-node-part="' + arguments[0] + '"]');
      const t = p && [...p.querySelectorAll('.sheet-tab')].find(t => t.title === arguments[1] || t.textContent === arguments[1]);
      if (!t) return null; const b = t.getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]""", node, label)

def key(s, name, meta=False):
    s.js("const t = document.activeElement || document.body; for (const type of ['keydown', 'keyup']) t.dispatchEvent(new KeyboardEvent(type, {key: arguments[0], metaKey: arguments[1], bubbles: true, cancelable: true})); return 1", name, meta)
    time.sleep(.4)

s = perf.Safari()
try:
    s.open(perf.editor_url("http://localhost:8888", sheet))
    perf.focus_on(s, SEL, 700); time.sleep(1)
    empty(s); time.sleep(1.5)
    original = s.js("const n = __perf.node(arguments[0]); return n", node)
    g = shot(s, "1-nyugalmi")
    b = g["surface"]
    click_point(s, b[0] + 6, b[1] + b[3] * .3); wait_live(s)
    g = shot(s, "2-kijelolt")
    start_sheet = [t[0] for t in (g["tabs"] or []) if t][0] if g["tabs"] else None
    active = s.js("const p = document.querySelector('.node-html[data-node-part=\"' + arguments[0] + '\"]'); const t = p && p.querySelector('.sheet-tab.active'); return t ? (t.title || t.textContent) : null", node)
    print("aktív:", active, flush=True)
    x, y = b[0] + b[2] * .3, b[1] + b[3] * .3
    fire(s, ["pointerdown", "mousedown", "pointerup", "mouseup", "click"], x, y); time.sleep(.08)
    fire(s, ["pointerdown", "mousedown", "pointerup", "mouseup", "click", "dblclick"], x, y); time.sleep(1.5)
    shot(s, "3-szerkesztett")
    key(s, "Escape"); key(s, "Escape")
    empty(s); time.sleep(2)
    shot(s, "4-nyugalmi-vissza")
    # Munkalapváltás: a fülek helye nem változhat.
    click_point(s, b[0] + 6, b[1] + b[3] * .3); wait_live(s)
    before = s.js(GEOMETRY, node)["tabs"]
    names = [t[0] for t in before]
    other = next(n for n in names if n != active)
    s.js("const p = document.querySelector('.node-html[data-node-part=\"' + arguments[0] + '\"]'); [...p.querySelectorAll('.sheet-tab')].find(t => t.title === arguments[1]).click(); return 1", node, other)
    time.sleep(1.2); wait_live(s)
    g = shot(s, "5-valtva-kijelolt")
    moved = [(a[0], round(a[1] - x[1], 2), round(a[3] - x[3], 2)) for a, x in zip(g["tabs"], before) if abs(a[1] - x[1]) > .01 or abs(a[3] - x[3]) > .01]
    print("munkalapváltás – elmozdult fülek:", moved, flush=True)
    empty(s); time.sleep(2)
    shot(s, "6-valtva-nyugalmi")
    # Vissza az eredeti munkalapra (a mutatott munkalap közös adat).
    click_point(s, b[0] + 6, b[1] + b[3] * .3); wait_live(s)
    s.js("const p = document.querySelector('.node-html[data-node-part=\"' + arguments[0] + '\"]'); [...p.querySelectorAll('.sheet-tab')].find(t => t.title === arguments[1]).click(); return 1", node, active)
    time.sleep(1.2)
    # Alt + sarok: arányos nagyítás, majd visszavonás.
    corner = s.js("const b = document.querySelector(arguments[0]).getBoundingClientRect(); return [b.right - 3, b.bottom - 3]", SEL)
    print("sarok:", fire(s, ["pointerover", "pointerdown"], corner[0], corner[1], True), flush=True); time.sleep(.15)
    for i in range(1, 17):
        fire(s, ["pointermove"], corner[0] + 120 * i / 16, corner[1] + 45 * i / 16, True); time.sleep(.03)
    time.sleep(.3)
    shot(s, "7a-alt-huzas-kozben")
    fire(s, ["pointerup", "mouseup"], corner[0] + 120, corner[1] + 45, True); time.sleep(1.5)
    shot(s, "7-alt-elengedve")
    key(s, "z", True); time.sleep(2)
    after = shot(s, "8-alt-visszavonva")
    final = s.js("const n = __perf.node(arguments[0]); return n", node)
    print("doboz eredetileg:", original, "visszavonás után:", final, flush=True)
    empty(s); time.sleep(1.5)
finally:
    with open(os.path.join(out, "meta.json"), "w") as f: json.dump(meta, f)
    s.close()
