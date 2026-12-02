#!/usr/bin/env python3
"""Élő weboldal Safariban (a web-live-rest.mjs párja): nyugalmi megállítás, egy kattintásos interaktív állapot, keretről
húzás és sarokméretezés, Ctrl-os vonalvég (szabad pont, oldalelem, kis elemen a közepe, nagy elemen hely, csomópont
vonalon; Ctrl nélkül a doboz széle), görgetősáv
(kijelöletlenül is) és görgő. Nem mérés: működési ellenőrzés a `web-live` próbalapon, tesztmódú szerverrel; a Safari
ablaka legyen látható. Előtte a próbalap visszaállítása:
    cp .build/perf-data/web-live/web-live.thnode ../projects/web-live/web-live.thnode
Használat: python3 -u Tests/Perf/safari-web-live-rest.py [KÉPEK MAPPÁJA]

A WebDriver egéreseményei a WebKitben keletkeznek: a macOS Ctrl + kattintás → jobb kattintás átalakítása (rendszerszint)
itt nem történik meg, ezért a Ctrl-os tételek valódi egérrel külön, szemmel is nézendők.
"""
import base64, json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "../../.build/perf-results/web-live-rest")
os.makedirs(SHOTS, exist_ok=True)
CTRL, ESC = "", ""
RIGHT_DOWN, RIGHT_UP = {"type": "pointerDown", "button": 2}, {"type": "pointerUp", "button": 2}
results = []

def note(name, ok, detail=""):
    results.append(bool(ok)); print(("  rendben  " if ok else "  HIBA     ") + name + (" – " + str(detail) if detail != "" else ""), flush=True)
def click(s, x, y, count=1):
    actions = [move(x, y, 0)]
    for _ in range(count): actions += [DOWN, pause(40), UP, pause(70)]
    s.pointer(actions); time.sleep(.6)
def key(s, value, modifier=None):
    keys = ([{"type": "keyDown", "value": modifier}] if modifier else []) + [{"type": "keyDown", "value": value}, {"type": "keyUp", "value": value}]
    if modifier: keys.append({"type": "keyUp", "value": modifier})
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "keys", "actions": keys}]}); time.sleep(.4)
def undo(s): key(s, "z", CTRL)
def drag(s, points, steps=8, button=0):
    (x0, y0), (x1, y1) = points
    down, up = ({"type": "pointerDown", "button": button}, {"type": "pointerUp", "button": button})
    s.pointer([move(x0, y0, 0), down, pause(120)] + [move(x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps, 16) for i in range(1, steps + 1)] + [pause(60), up])
def shot(s, name):
    with open(os.path.join(SHOTS, "safari-" + name + ".png"), "wb") as out: out.write(base64.b64decode(s.call("GET", "/screenshot")))
def pages(s): return s.js("return window.__pages") or {}
def frames(s, name, seconds=1.5):
    a = pages(s).get(name, {}).get("frames")
    time.sleep(seconds)
    b = pages(s).get(name, {}).get("frames")
    return None if a is None or b is None else round((b - a) / seconds)
def node(s, id): return s.js("return __perf.node(arguments[0])", id)
def selected(s): return s.js("return __webProbe.selected()")
def active(s): return s.js("return __webProbe.active()")
def rect(s, selector):
    return s.js("const b = document.querySelector(arguments[0])?.getBoundingClientRect(); return b ? {x: b.left, y: b.top, w: b.width, h: b.height} : null", selector)
def sheet(s):
    time.sleep(2.6)
    return s.wait("return fetch('/api/worksheet/web-live', {cache: 'no-store'}).then(r => r.json())")
# A Safari WebDriver görgőforrása (2026-12-02) nem a szerkesztőhöz juttatja az eseményt (a `pointer-events: none` élő
# ablakon át az iframe kapja, vagy el sem jut): a görgő a lapon kiváltott WheelEvent (__perf.wheel); a valódi görgő és a
# trackpad szemmel nézendő.
wheel_native = False
def wheel(s, x, y, delta):
    """Görgő: lapon kiváltott WheelEvent (__perf.wheel); `wheel_native`-vel a WebDriver görgőforrása."""
    global wheel_native
    if wheel_native:
        try:
            s.call("POST", "/actions", {"actions": [{"type": "wheel", "id": "wheel", "actions": [
                {"type": "scroll", "x": round(x), "y": round(y), "deltaX": 0, "deltaY": delta, "duration": 120, "origin": "viewport"}]}]})
            time.sleep(.8); return
        except RuntimeError as error:
            wheel_native = False; print("  (a görgőforrást a Safari nem ismeri, lapon belüli WheelEvent:", str(error)[:120], ")", flush=True)
    s.js("__perf.wheel(arguments[0], arguments[1], arguments[2]); return 1", x, y, delta); time.sleep(.8)

def cable(s, source, to, bind=False, watch=None):
    """Ctrl + húzás a forrásdobozról, egyetlen WebDriver-hívásban (két hívásra bontva a Safari az elengedéskor nem köt).
    `bind`: a Ctrl a végéig nyomva (kötés a dobozon belül, csomópont vonalon); nélküle a húzás közben felenged (a széle). `watch`: lapon belüli JS-kifejezés, amelyet a húzás
    alatt egy időzítő 30 ms-onként kiértékel; az eredmény az utolsó nem üres értéke (az elengedés előtti állapot)."""
    a = node(s, source) if isinstance(source, str) else source
    if watch: s.js("window.__seen = null; window.__watch = setInterval(() => { const v = (" + watch + "); if (v) window.__seen = v; }, 30); return 1")
    acts = [pause(40), move(a["x"], a["y"], 0), DOWN, pause(120)] + [move(a["x"] + (to["x"] - a["x"]) * i / 8, a["y"] + (to["y"] - a["y"]) * i / 8, 16) for i in range(1, 7)]
    keys = [{"type": "keyDown", "value": CTRL}] + [{"type": "pause"}] * (len(acts) - 1)
    if not bind: acts.append(pause(20)); keys.append({"type": "keyUp", "value": CTRL})
    acts += [move(a["x"] + (to["x"] - a["x"]) * min(1, i / 8), a["y"] + (to["y"] - a["y"]) * min(1, i / 8), 40) for i in range(7, 11)]
    acts += [move(to["x"], to["y"], 16), pause(500), UP, pause(60)]
    keys += [{"type": "pause"}] * (len(acts) - len(keys) - 1) + [{"type": "keyUp", "value": CTRL} if bind else {"type": "pause"}]
    s.pointer(acts, keys)
    time.sleep(.4)
    if not watch: return None
    return s.js("clearInterval(window.__watch); return window.__seen")

s = Safari()
try:
    s.open(BASE + "/edit/web-live", json.dumps({"renderer": "dom", "webProbe": True}))
    s.js("window.__pages = {}; window.addEventListener('message', e => { if (e.data && e.data.probe) window.__pages[e.data.probe] = e.data; }); return 1")
    time.sleep(4)

    # 1. Nyugalom és egy kattintás.
    passive = frames(s, "animalt")
    note("passzív élő ablak áll", passive is not None and passive <= 2, f"{passive} képkocka / mp")
    box = node(s, "w-animalt")
    click(s, box["x"], box["y"])
    running = frames(s, "animalt")
    note("egy kattintásra interaktív, felirat nélkül", active(s) == "w-animalt" and not s.js("return !!document.querySelector('.web-live-hint')"), f"aktív: {active(s)}")
    note("interaktívan fut", active(s) == "w-animalt" and (running or 0) > 20, f"{running} képkocka / mp")
    key(s, ESC); time.sleep(.3)
    kept = frames(s, "animalt")
    note("Esc után kijelölve fut", selected(s) == "w-animalt" and active(s) is None and (kept or 0) > 20, f"{kept} képkocka / mp")
    empty = s.js("return __perf.emptyPoint()")
    click(s, empty["x"], empty["y"])
    after = frames(s, "animalt")
    note("kijelölés nélkül újra áll", after is not None and after <= 2, f"{after} képkocka / mp")

    # 1b. A kijelölt csak pásztázás és dobozmozgatás alatt áll.
    click(s, box["x"], box["y"]); key(s, ESC)
    free = s.js("return __perf.emptyPoint()")
    s.pointer([move(free["x"], free["y"], 0), RIGHT_DOWN, pause(120)] + [move(free["x"] + 5 * i, free["y"] + 2 * i, 16) for i in range(1, 6)])
    panned = frames(s, "animalt", .8)
    s.pointer([move(free["x"] + 30, free["y"] + 12, 16), RIGHT_UP]); time.sleep(.9)
    after_pan = frames(s, "animalt")
    note("pásztázás közben a kijelölt áll, utána fut", panned is not None and panned <= 5 and (after_pan or 0) > 20 and selected(s) == "w-animalt", f"{panned} → {after_pan} képkocka / mp")
    box = node(s, "w-animalt")
    s.pointer([move(box["x"], box["y"], 0), DOWN, pause(120)] + [move(box["x"] + 6 * i, box["y"] + 3 * i, 16) for i in range(1, 6)])
    dragged = frames(s, "animalt", .8)
    s.pointer([move(box["x"] + 30, box["y"] + 14, 16), UP]); time.sleep(.7)
    after_drag = frames(s, "animalt")
    note("doboz húzása közben áll, utána fut", dragged is not None and dragged <= 5 and (after_drag or 0) > 20, f"{dragged} → {after_drag} képkocka / mp")
    undo(s); time.sleep(.3)

    # 1c. Interaktív doboz: a keretéről húzható, a sarkáról méretezhető.
    box = node(s, "w-animalt")
    click(s, box["x"], box["y"])
    frame = lambda: rect(s, '.web-live[data-live="w-animalt"]')
    r0, p0 = frame(), node(s, "w-animalt")
    if r0:
        drag(s, [(r0["x"] + r0["w"] / 2, r0["y"] + 2), (r0["x"] + r0["w"] / 2 + 40, r0["y"] + 32)]); time.sleep(.5)
        p1 = node(s, "w-animalt")
        note("interaktív doboz a keretéről húzható", active(s) is None and selected(s) == "w-animalt" and p1["x"] - p0["x"] > 20 and p1["y"] - p0["y"] > 15,
             f"elmozdulás {p1['x'] - p0['x']}, {p1['y'] - p0['y']}; aktív: {active(s)}")
        undo(s); time.sleep(.3)
        click(s, box["x"], box["y"])
        r1 = frame()
        drag(s, [(r1["x"] + 3, r1["y"] + r1["h"] - 3), (r1["x"] - 37, r1["y"] + r1["h"] + 37)]); time.sleep(.5)
        r2 = frame() or r1
        note("interaktív doboz a sarkáról méretezhető", r2["w"] - r1["w"] > 20 and r2["h"] - r1["h"] > 20, f"{round(r1['w'])}×{round(r1['h'])} → {round(r2['w'])}×{round(r2['h'])}")
        key(s, ESC); undo(s); time.sleep(.3)
    else: note("interaktív doboz kerete", False, "nincs élő ablak")

    # 2. Ctrl-os vonalvég.
    known = {edge["id"] for edge in sheet(s)["edges"]}
    click(s, box["x"], box["y"]); key(s, ESC)
    far = node(s, "tavoli")
    cable(s, "w-animalt", far)
    kiemelt = node(s, "kiemelt")
    cable(s, "folotte", {"x": kiemelt["x"] - kiemelt["w"] * .25, "y": kiemelt["y"] + kiemelt["h"] * .25}, bind=True)
    cable(s, "folotte", {"x": kiemelt["x"], "y": kiemelt["y"]})
    live = node(s, "w-animalt")
    # A számláló (`#szam`) a bal alsó sarokban: olyan pontja, amely fölött nem fut vonal (a vonal a doboz előtt számítana).
    szam = s.js("""const [x0, y0] = arguments; for (const dy of [18, 14, 22, 10]) for (const dx of [16, 12, 22, 28, 34]) {
        const x = x0 + dx, y = y0 - dy, hit = document.elementsFromPoint(x, y).find(e => e.classList.contains("wire-hit") || e.closest("[data-node]"));
        if (hit && !hit.classList.contains("wire-hit")) return {x, y}; } return null""", live["x"] - live["w"] / 2, live["y"] + live["h"] / 2)
    cable(s, "alatta", szam or {"x": live["x"] - live["w"] / 2 + 16, "y": live["y"] + live["h"] / 2 - 18}, bind=True)
    resp = node(s, "w-reszponziv")
    card_point = {"x": resp["x"] - resp["w"] / 2 + resp["w"] * .17, "y": resp["y"] - resp["h"] / 2 + resp["h"] * .33}
    preview = cable(s, "tavoli", card_point, bind=True,
                    watch="(t => t && t.node && {...t, at: t.at && [...t.at]})(__webProbe.cable()?.target)")
    created = [edge for edge in sheet(s)["edges"] if edge["id"] not in known]
    print("  (új vonalak:", json.dumps([[edge.get("source"), edge["target"]] for edge in created], ensure_ascii=False), ")", flush=True)
    find = lambda source, target: [edge for edge in created if edge.get("source") == source and edge["target"].get("node") == target]
    to_far = find("w-animalt", "tavoli")
    note("Ctrl nélkül (felengedve) a doboz széle", bool(to_far) and not to_far[0]["target"].get("at") and not to_far[0]["target"].get("anchor"), to_far and to_far[0]["target"])
    ends = find("folotte", "kiemelt")
    placed = [edge for edge in ends if edge["target"].get("at")]
    plain = [edge for edge in ends if not edge["target"].get("at") and not edge["target"].get("anchor")]
    note("Ctrl-lal szabad hely a dobozon belül", bool(placed) and abs(placed[0]["target"]["at"][0] - .25) < .05 and abs(placed[0]["target"]["at"][1] - .75) < .05, placed and placed[0]["target"])
    note("ugyanarra a dobozra Ctrl nélkül a szélére is köthető", bool(plain))
    anchored = find("alatta", "w-animalt")
    note("Ctrl-lal élő webdobozon az oldal eleme (kis elemen a közepe)", bool(anchored) and anchored[0]["target"].get("anchor") == "#szam" and anchored[0]["target"].get("at") == [.5, .5], anchored and anchored[0]["target"])
    inside = lambda at: isinstance(at, list) and len(at) == 2 and all(.05 < value < .95 for value in at)
    on_card = find("tavoli", "w-reszponziv")
    note("Ctrl-lal nagy elemen az elem és benne a hely (%)", bool(on_card) and str(on_card[0]["target"].get("anchor", "")).startswith("#kartya") and inside(on_card[0]["target"].get("at")), on_card and on_card[0]["target"])
    note("nagy elemen az előnézet is a helyre mutat", bool(preview) and str(preview.get("anchor", "")).startswith("#kartya") and inside(preview.get("at")), preview)
    shot(s, "3-vonalvegek")

    # Ctrl-lal vonal fölé ejtve: csomópont a vonalon, az új vonal abba fut.
    on_wire = s.js("""for (const hit of document.querySelectorAll("[data-edge] .wire-hit")) {
        const total = hit.getTotalLength(), m = hit.getScreenCTM();
        for (const f of [.5, .4, .6, .3, .7]) { const p = hit.getPointAtLength(total * f), q = new DOMPoint(p.x, p.y).matrixTransform(m);
          if (q.x > 20 && q.y > 60 && q.x < innerWidth - 20 && q.y < innerHeight - 60 && document.elementsFromPoint(q.x, q.y).find(e => e.classList.contains("wire-hit") || e.closest("[data-node]")) === hit)
            return {id: hit.closest("[data-edge]").dataset.edge, x: q.x, y: q.y}; } } return null""")
    blank = s.js("return __perf.emptyPoint()")
    if on_wire:
        before = sheet(s)
        cut = next(edge for edge in before["edges"] if edge["id"] == on_wire["id"])
        from_id = next(id for id in ["tavoli", "kiemelt", "folotte", "alatta"] if id != cut.get("source") and id != cut["target"].get("node"))
        start = node(s, from_id)
        seen = cable(s, {"x": start["x"], "y": start["y"] + start["h"] / 2 - 6}, on_wire, bind=True,
                     watch="__webProbe.cable()?.target.junction")
        after = sheet(s)
        joints = [n for n in after["nodes"] if n.get("type") == "junction" and not any(old["id"] == n["id"] for old in before["nodes"])]
        joint = joints[0]["id"] if joints else None
        split = next((edge for edge in after["edges"] if edge["id"] == on_wire["id"]), None)
        into = [edge for edge in after["edges"] if edge["target"].get("node") == joint or edge.get("source") == joint]
        note("Ctrl-lal vonal fölött a csomópont helye látszik", seen is not None, seen)
        note("Ctrl-lal vonalra ejtve csomópont, az új vonal abba fut", len(joints) == 1 and split and split["target"].get("node") == joint and len(into) == 3 and len(after["edges"]) == len(before["edges"]) + 2,
             f"vonalak {len(before['edges'])} → {len(after['edges'])}")
        click(s, blank["x"], blank["y"]); undo(s)
        undone = sheet(s)
        note("a csomópontos kötés visszavonva", len(undone["nodes"]) == len(before["nodes"]) and len(undone["edges"]) == len(before["edges"]))
    else: note("Ctrl-lal vonalra ejtve csomópont", False, "nincs szabad vonalszakasz a képernyőn")
    click(s, blank["x"], blank["y"])
    for _ in created: undo(s)
    left = [edge for edge in sheet(s)["edges"] if edge["id"] not in known]
    note("a próba vonalai visszavonva", not left, f"{len(left)} maradt")

    # 3. Görgetősáv: kijelöletlenül is látszik, megfogva görget és kijelöl; kijelölten a jobb szélen.
    bars = '.web-live-bars[data-live-bars="w-reszponziv"] '
    target = node(s, "w-reszponziv")
    click(s, blank["x"], blank["y"])
    loose = rect(s, bars + ".web-live-sb-y .web-live-sb-thumb")
    note("kijelöletlen dobozon is látszik a sáv", bool(loose) and selected(s) is None, loose and f"hüvelyk {round(loose['h'])}")
    grab = loose and s.js("""const x = arguments[0]; for (let y = arguments[1]; y < arguments[2]; y += 4)
        if (document.elementFromPoint(x, y)?.closest?.(".web-live-sb")) return {x, y}; return null""", loose["x"] + loose["w"] / 2, loose["y"] + 3, loose["y"] + loose["h"] - 3)
    if grab:
        start_scroll = pages(s).get("reszponziv", {}).get("scroll", 0)
        drag(s, [(grab["x"], grab["y"]), (grab["x"], grab["y"] + 40)]); time.sleep(.8)
        end_scroll = pages(s).get("reszponziv", {}).get("scroll", 0)
        note("kijelöletlen sáv húzása görget és kijelöl", end_scroll > start_scroll and selected(s) == "w-reszponziv" and active(s) is None, f"görgetés {start_scroll} → {end_scroll}")
        click(s, blank["x"], blank["y"])
    click(s, target["x"], target["y"]); key(s, ESC)
    track, thumb = rect(s, bars + ".web-live-sb-y"), rect(s, bars + ".web-live-sb-y .web-live-sb-thumb")
    note("kijelölt dobozon a sáv a jobb szélen", bool(track and thumb) and abs(track["w"] - 11) < 1, track)
    shot(s, "1-sav")
    if track and thumb:
        gx, gy = thumb["x"] + thumb["w"] / 2, thumb["y"] + thumb["h"] / 2
        drag(s, [(gx, gy), (gx, gy + 60)]); time.sleep(.8)
        moved = rect(s, bars + ".web-live-sb-y .web-live-sb-thumb")
        scroll = pages(s).get("reszponziv", {}).get("scroll", 0)
        note("a hüvelyk húzása görgeti az oldalt", bool(moved) and moved["y"] > thumb["y"] + 40 and scroll > 0, f"hüvelyk {round(thumb['y'])} → {round(moved['y']) if moved else None}, oldal görgetése {scroll}")
        still = node(s, "w-reszponziv")
        note("a doboz nem mozdult, kijelölve maradt", abs(still["x"] - target["x"]) < 1 and abs(still["y"] - target["y"]) < 1 and selected(s) == "w-reszponziv")
        shot(s, "2-gorgetve")

    # 4. Görgő: kijelölt élő dobozon az oldalt görgeti, kijelöletlenen nagyít.
    click(s, target["x"], target["y"]); key(s, ESC)
    k0, s0 = s.js("return __perf.view().k"), pages(s).get("reszponziv", {}).get("scroll")
    wheel(s, target["x"], target["y"], -300)
    k1, s1 = s.js("return __perf.view().k"), pages(s).get("reszponziv", {}).get("scroll")
    note("kijelölt élő dobozon a görgő az oldalt görgeti", active(s) is None and k1 == k0 and s1 is not None and s0 is not None and s1 < s0, f"görgetés {s0} → {s1}, nagyítás {k0} → {k1}")
    click(s, blank["x"], blank["y"])
    wheel(s, target["x"], target["y"], 120)
    k2, s2 = s.js("return __perf.view().k"), pages(s).get("reszponziv", {}).get("scroll")
    note("kijelöletlen dobozon a görgő nagyít", k2 != k1 and s2 == s1, f"nagyítás {k1} → {k2}, görgetés {s1} → {s2}")
finally:
    s.close()
print(f"{sum(results)} / {len(results)} rendben")
sys.exit(0 if all(results) else 1)
