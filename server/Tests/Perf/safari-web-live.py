#!/usr/bin/env python3
"""Élő weboldal a vásznon – kockázati próba Safariban (docs/web-elo-ablak-plan.md 1. fázis; a web-live-probe.mjs párja).
Nem mérés: működési ellenőrzés. A `web-live` próbalapon fut (make-data.mjs), szerver tesztmódban a mérő-adatmappával;
a Safari ablaka legyen látható. Használat: python3 -u Tests/Perf/safari-web-live.py [KÉPEK MAPPÁJA]
"""
import base64, json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "../../.build/perf-results/web-live")
os.makedirs(SHOTS, exist_ok=True)
results = []
def note(name, ok, detail=""):
    results.append((name, ok)); print(("  rendben  " if ok else "  HIBA     ") + name + (" – " + str(detail) if detail else ""), flush=True)
def click(s, x, y, count=1):
    actions = [move(x, y, 0)]
    for _ in range(count): actions += [DOWN, pause(40), UP, pause(70)]
    s.pointer(actions); time.sleep(.5)
def shot(s, name):
    with open(os.path.join(SHOTS, "safari-" + name + ".png"), "wb") as out: out.write(base64.b64decode(s.call("GET", "/screenshot")))
PAGES = "return window.__pages"
RECT = "const b = document.querySelector('.web-live[data-live=\"' + arguments[0] + '\"]')?.getBoundingClientRect(); return b ? {x: b.left, y: b.top, w: b.width, h: b.height} : null"
# Időkorláttal: a hívás akkor se várjon a végtelenségig, ha a híd nem válaszol.
SNAP = "__webProbe.delay = 600; return Promise.race([__webProbe.snapshot(arguments[0]), new Promise(done => setTimeout(() => done({error: 'időtúllépés'}), 20000))])"

s = Safari()
try:
    s.open(BASE + "/edit/web-live", json.dumps({"renderer": "dom", "webProbe": True}))
    s.js("window.__pages = {}; window.__sources = new Map(); window.addEventListener('message', e => { if (e.data && e.data.probe) { window.__pages[e.data.probe] = e.data; window.__sources.set(e.source, e.data); } }); return 1")
    time.sleep(3)
    states = s.js("return __webProbe.states()")
    note("a 3-as korlát: három oldal fut és betöltött, a híd jelentkezett", len(states) == 3 and all(v["state"] == "ready" for v in states.values()), sorted(states))
    shot(s, "1-nyugalom")
    # A kattintás pontja a dobozon, a rajta átfutó vonalaktól távol; a kijelölt doboz biztosan helyet kap a futók között.
    node = s.js("return __perf.node('w-reszponziv')"); k = s.js("return __perf.view().k")
    px, py = node["x"] + 150 * k, node["y"] + 70 * k
    click(s, px, py); time.sleep(1.2)
    selected = s.js("return __perf.selectedCount()")
    box = s.js(RECT, "w-reszponziv")
    note("a csomagoló a dobozon áll", bool(box) and abs(box["x"] + box["w"] / 2 - node["x"]) < 2 and abs(box["w"] - 420 * k) < 2, box and "%d×%d, nagyítás %.2f" % (box["w"], box["h"], k))
    # Az első kattintás már interaktívvá tette (dupla kattintás nem kell).
    active = s.js("return __webProbe.active()")
    click(s, box["x"] + 214 * k, box["y"] + 24 * k); time.sleep(.6)
    page = (s.js(PAGES) or {}).get("reszponziv") or {}
    note("passzív: kijelölés; interaktív: kattintás a gombon", selected == 1 and active == "w-reszponziv" and page.get("last") == "szamlalo",
         "kijelölve %s, aktív %s, kattintott elem: %s" % (selected, active, page.get("last")))
    shot(s, "2-interaktiv")
    click(s, box["x"] + 120 * k, box["y"] + 24 * k); time.sleep(1.5)
    state = s.js("return __webProbe.states()")["w-reszponziv"]
    note("navigáció aloldalra az iframe-ben", (state.get("path") or "").endswith("masik.html"), state)
    empty = s.js("return __perf.emptyPoint()")
    click(s, empty["x"], empty["y"])
    note("kilépés: kattintás kívül", s.js("return __webProbe.active()") is None)
    over = s.js("return __perf.node('folotte')")
    note("más doboz takarja az élő ablakot", over["hit"] is True)
    # Horgonyos vonal: a híd jelenti a gomb helyét, és a vonal útja eltér a doboz széléhez futótól.
    anchors = s.js("return __webProbe.anchors('w-reszponziv')") or {}
    note("horgony: a gomb helye megérkezett az oldalból", isinstance((anchors.get("rects") or {}).get("#szamlalo"), list), (anchors.get("rects") or {}).get("#szamlalo"))
    # Az előnézeteket a szerkesztő készíti és tölti fel (Safariban a beágyazott képekre várva).
    previews = {}
    for _ in range(30):
        previews = s.js("return __webProbe.previews()") or {}
        if len(previews) >= 4 and all(p.get("version") for p in previews.values()): break
        time.sleep(1.5)
    note("a szerkesztő elkészítette és feltöltötte az előnézeteket", len(previews) >= 4 and all(p.get("version") for p in previews.values()), {k: v.get("version") for k, v in previews.items()})
    click(s, px, py); time.sleep(2.5)
    version = s.wait("return Promise.race([__webProbe.takeSnapshot('w-reszponziv'), new Promise(done => setTimeout(() => done('időtúllépés'), 20000))])")
    time.sleep(1.2)
    status = s.wait("return fetch('/api/web-snapshot/web-live?id=w-reszponziv').then(async r => ({status: r.status, size: (await r.blob()).size}))")
    note("pillanatkép az élő ablakból", isinstance(version, str) and version.startswith("s") and status.get("status") == 200 and status.get("size", 0) > 2000, {"version": version, "kép": status})
    shot(s, "3-pillanatkep-doboz")
    s.wait("return __webProbe.dropSnapshot('w-reszponziv')"); time.sleep(1)
    for name in s.js("return __webProbe.awake()"):
        result = s.wait(SNAP, name)
        note("pillanatkép: " + name, not result.get("error") and not result.get("tainted") and result.get("imageKB", 0) > 0, result)
        time.sleep(.4); shot(s, "4-pillanatkep-" + name)
    s.js("""window.__hidden = {};
      const make = (name, style) => { const f = document.createElement("iframe"); f.setAttribute("sandbox", "allow-scripts"); f.src = "/web-live/animalt.web/";
        Object.assign(f.style, {position: "fixed", width: "360px", height: "240px", border: "0", pointerEvents: "none"}, style); document.body.appendChild(f); window.__hidden[name] = f; };
      make("átlátszó, a vászon alatt", {left: "200px", top: "200px", opacity: "0", zIndex: "-1"});
      make("képernyőn kívül", {left: "-5000px", top: "0"});
      make("visibility: hidden", {left: "200px", top: "200px", visibility: "hidden"}); return 1""")
    time.sleep(3)
    SAMPLE = "return Object.fromEntries(Object.entries(window.__hidden).map(([name, f]) => { const d = window.__sources.get(f.contentWindow); return [name, d ? [d.frames, d.ticks] : null]; }))"
    first = s.js(SAMPLE); time.sleep(3); second = s.js(SAMPLE)
    for name in first:
        if first[name] and second[name]: print("  %-28s %d képkocka / mp, %.1f időzítő / mp (várt: ~60 és 4)" % (name, (second[name][0] - first[name][0]) / 3, (second[name][1] - first[name][1]) / 3), flush=True)
        else: print("  %-28s nem töltött be / nem jelentett" % name, flush=True)
    key = "átlátszó, a vászon alatt"
    note("rejtett iframe: az átlátszó, vászon alatti változat fut", bool(first[key] and second[key]) and second[key][0] - first[key][0] > 60)
finally:
    s.close()
    failed = [name for name, ok in results if not ok]
    print("\n%d / %d rendben%s" % (len(results) - len(failed), len(results), "; hibás: " + "; ".join(failed) if failed else ""), flush=True)
