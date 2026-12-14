#!/usr/bin/env python3
"""Emberi mozgást utánzó bejárás valódi Safariban (WebDriver) – a chrome-human.mjs párja, ugyanazzal a forgatókönyvvel
(a felhasználó leírása, 2026-12-14; a fő böngészője a Safari, 5K-s Retina kijelzőn, teljes képernyőn):
  1. munkanagyításon (100 %) több egymás utáni gyors húzás ugyanabba az irányba, a tartalom közepétől távolodva
     (szakaszos mozgás: megfog – ránt – elenged – a kéz visszamegy – újra);
  2. kicsinyítés egy lépcsővel, és azonnal visszapásztázás a másik irányba – többször, lépcsőnként (70 → 50 → 30 %);
  3. hirtelen nagyítás 500 %-ra, ott pásztázás több irányba, irányonként 3–5 képernyőnyit;
  4. kicsinyítés 100 vagy 30 %-ra, és rögtön pásztázás.
Egy húzássorozat egyetlen WebDriver-műveletlánc: az illesztő a saját ütemében játssza le, nem a lapra várva. A görgő a
lapon keltett esemény (`__perf.wheel`), ezért a nagyítás üteme a lap főszálán múlik (ha a lap áll, a görgő is késik).
A bejárás a tartalmon marad (az irányok dobozok felé visznek), és a szkript ellenőrzi, hogy a kamera valóban halad-e
(`haladás`: a kamera elmozdulása / a kéz elmozdulása húzásonként, ~1 a jó). Üres vagy hibás lapon hibával megáll.
A lapot nem módosítja (jobb gombos pásztázás és görgő).

Használat: TN_FRONT=1 python3 -u Tests/Perf/safari-human.py LAP [körök=2] [mag=1] ['tnPerf JSON'] [wheel|pinch|mix]
  TN_WINDOW=2520x1380 (alap): az ablak mérete; a Safari ablaka a futás idejére előtérbe kerül (takarva nem rajzol).
Szakaszok: zoom100, panOut, panSlow (lassabb ütemű húzások), zoomStep + panBack, zoom500, pan500, zoomOut + panAfter, rest; az „utána…” sorok a
kicsinyítés vége utáni 800 ms-ot mutatják külön. Mutatók: képkockák (rAF) p50 / p95 / max, a 33 / 50 / 100 ms
fölöttiek száma, akadás (a 17 ms fölötti rész) mp-enként, a főszál foglaltsága (25 ms fölötti kimaradások) mp-enként; a
60 ms-nál hosszabb képkockák külön, azzal, ami alattuk történt (lenyomás, felengedés, a nézet rögzítése, elemváltások).
"""
import math, os, random, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from perf import Safari, editor_url

SCENE = """
  const host = document.querySelector(".canvas-area"), t = host && host.__zoom;
  if (!host || !t) return {nodes: [], text: document.body.innerText.slice(0, 200)};
  const h = host.getBoundingClientRect();
  const nodes = [...document.querySelectorAll(".editor-canvas [data-node]")].map(e => { const b = e.getBoundingClientRect(); return [(b.left + b.width / 2 - h.left - t.x) / t.k, (b.top + b.height / 2 - h.top - t.y) / t.k]; }).filter(p => isFinite(p[0]) && isFinite(p[1]));
  return {host: [h.left, h.top], nodes, fit: t.k, area: __perf.area(), inner: [innerWidth, innerHeight], text: document.body.innerText.slice(0, 200)};
"""
RECORD = """
  window.__human = {times: [], cam: [], marks: [], beats: []}; (function tick(time) { __human.times.push(time); requestAnimationFrame(tick); })(performance.now());
  for (const type of ["mousedown", "mouseup"]) addEventListener(type, event => {
    const now = performance.now(), t = document.querySelector(".canvas-area").__zoom;
    __human.cam.push([now, type, t.x, t.y, t.k, event.clientX, event.clientY]); __human.marks.push([now, type === "mousedown" ? "lenyomás" : "felengedés"]);
  }, {capture: true, passive: true});
  // A megakadások okához: a világ elemének stílusváltása (a nézet rögzítése: `scale`), és a világ alatti elemek
  // attribútumváltásai (dobozok megjelenítése / elrejtése, szüneteltetés) darabszámmal.
  const world = document.querySelector(".world"), root = document.querySelector(".editor-workspace") ?? document.body;
  let scale = world.style.transform;
  new MutationObserver(records => {
    const now = performance.now(), names = {}; let other = 0, added = 0, removed = 0;
    for (const record of records) {
      if (record.type === "childList") { added += record.addedNodes.length; removed += record.removedNodes.length; continue; }
      const where = record.target === world ? "világ" : world.contains(record.target) ? "" : "kívül:" + (record.target.className?.baseVal ?? record.target.className ?? record.target.tagName).toString().split(" ")[0];
      if (where !== "") names[where + "@" + record.attributeName] = (names[where + "@" + record.attributeName] ?? 0) + 1; else { other++; names["@" + record.attributeName] = (names["@" + record.attributeName] ?? 0) + 1; }
    }
    if (world.style.transform !== scale) { scale = world.style.transform; __human.marks.push([now, "rögzítés"]); }
    if (other) __human.marks.push([now, "elemek " + other]);
    const detail = Object.entries(names).sort((a, b) => b[1] - a[1]).slice(0, 5).map(([name, count]) => name + "×" + count).join(" ") + (added || removed ? " +" + added + " −" + removed + " csomópont" : "");
    if (detail) __human.marks.push([now, "dom: " + detail]);
  }).observe(root, {attributes: true, childList: true, subtree: true});
  // A szkriptek ideje fajtánként (3 ms fölött): eseménykezelők (az ablak elfogó és buborékoló figyelője között minden
  // kezelő és a Vue frissítése lefut), időzítők és képkocka-visszahívások. Ami egy hosszú képkockából ezen felül marad,
  // az a böngésző saját munkája (stílus, elrendezés, festés, rétegek).
  const spans = __human.spans = [];
  for (const type of ["pointerdown", "mousedown", "pointermove", "mousemove", "pointerup", "mouseup", "wheel", "contextmenu"]) {
    let from = 0;
    addEventListener(type, () => { from = performance.now(); }, {capture: true, passive: true});
    addEventListener(type, () => { const length = performance.now() - from; if (length > 3) spans.push([from, length, type]); }, {passive: true});
  }
  // A hívás után sorba állított mikrofeladat a hívás saját mikrofeladatai (Vue-frissítés) UTÁN fut le: a kettő közti
  // idő az utómunka, ami a visszahívás idejében nem látszik (az időzítőknél és a szkriptből keltett görgőnél számít).
  const after = (from, kind) => Promise.resolve().then(() => { const length = performance.now() - from; if (length > 3) spans.push([from, length, kind + "+utómunka"]); });
  __human.after = after;
  const timer = window.setTimeout;
  window.setTimeout = (run, ms, ...rest) => timer(typeof run === "function" ? (...values) => { const from = performance.now(); try { return run(...values); } finally { const length = performance.now() - from; if (length > 3) spans.push([from, length, "időzítő(" + (ms | 0) + ")"]); after(from, "időzítő(" + (ms | 0) + ")"); } } : run, ms, ...rest);
  const frame = window.requestAnimationFrame;
  window.requestAnimationFrame = run => frame(time => { const from = performance.now(); try { return run(time); } finally { const length = performance.now() - from; if (length > 3) spans.push([from, length, "képkocka-hívás"]); after(from, "képkocka-hívás"); } });
  let last = performance.now();
  setInterval(() => { const now = performance.now(); if (now - last > 25) __human.beats.push([last, now - last]); last = now; }, 4);
  return 1;
"""
# Görgőesemények sorban, a megadott szünetekkel; a visszaadott érték a befejezés ideje (a lap órája szerint).
WHEEL = """
  const [x, y, deltas, gaps, ctrl] = arguments;
  return (async () => {
    for (let i = 0; i < deltas.length; i++) { const from = performance.now(); __perf.wheel(x, y, deltas[i], ctrl); __human.after(from, "görgő"); await new Promise(resolve => setTimeout(resolve, gaps[i])); }
    return performance.now();
  })();
"""
VIEW = "const t = document.querySelector('.canvas-area').__zoom; return [t.x, t.y, t.k]"

def wheel_zoom_step(k, direction):
    """A szerkesztő egérgörgő-lépése (editor.js wheelZoomStep): kattanásonként 10 százalékpont, kerek értékre."""
    unit = 0.1
    while unit > 1e-4 and (k <= unit * 1.0001 if direction < 0 else k < unit * 0.9999): unit /= 10
    return max(unit, round(k / unit + direction) * unit)

def run(sheet, rounds=2, seed=1, options=None, zoom_mode="mix", base="http://localhost:8888"):
    rnd = random.Random(int(seed))
    between = lambda low, high: low + (high - low) * rnd.random()
    whole = lambda low, high: rnd.randint(low, high)
    width, height = (int(v) for v in os.environ.get("TN_WINDOW", "2520x1380").split("x"))
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": width, "height": height})
        s.open(editor_url(base, sheet), options)
        time.sleep(2.5)
        scene = s.js(SCENE)
        if len(scene["nodes"]) < 2: raise RuntimeError("A lapon nincs doboz (üres lap vagy hibás lekérés): " + repr(scene.get("text")))
        nodes, area, fit, (host_left, host_top), (inner_w, inner_h) = scene["nodes"], scene["area"], scene["fit"], scene["host"], scene["inner"]
        # TN_CSS: kísérleti stílus a lapra (csak ebben az automatizált ablakban) – egy-egy rajzolási költség kizárására,
        # pl. TN_CSS='.editor-canvas img { visibility: hidden !important }'. TN_JS: ugyanígy egy kísérleti szkript (aszinkron függvény törzse).
        # A lap tartalombiztonsági szabálya (style-src 'self') a beszúrt <style> elemet letiltja, ezért a szabályok a lap
        # saját stíluslapjába kerülnek (CSSOM); a visszaadott érték a ténylegesen ÉRVÉNYES szabályok száma, a jelentésben
        # látszik (0 = a kísérlet nem hatott).
        applied = None
        if os.environ.get("TN_CSS"):
            applied = s.js("""
              const sheet = [...document.styleSheets].find(one => { try { return one.cssRules && (one.href ?? "").includes("app.css"); } catch { return false; } });
              let count = 0;
              for (const rule of arguments[0].split("}").map(part => part.trim()).filter(Boolean)) { try { sheet.insertRule(rule + "}", sheet.cssRules.length); count += 1; } catch {} }
              return count;""", os.environ["TN_CSS"])
            print("kísérleti szabályok: %s" % applied)
            if not applied: raise RuntimeError("A kísérleti stílus nem került be a lapba")
        # A TN_JS egy aszinkron függvény törzse (várhat, a visszaadott értéke a jelentésbe kerül).
        if os.environ.get("TN_JS"): print("kísérleti szkript: %s" % s.js("return (async () => { " + os.environ["TN_JS"] + " })()"))
        if os.environ.get("TN_CSS") or os.environ.get("TN_JS"): time.sleep(1.5)
        s.js(RECORD)
        now = lambda: s.js("return performance.now()")
        mid = (area["cx"], area["cy"])
        half_w, half_h = area["cx"] - area["left"] - 40, (area["bottom"] - area["top"]) / 2 - 70
        clamp = lambda p: (min(area["cx"] + half_w, max(area["cx"] - half_w, p[0])), min(area["cy"] + half_h, max(area["cy"] - half_h, p[1])))
        point = lambda p, duration: {"type": "pointerMove", "duration": int(duration), "x": max(2, min(inner_w - 3, round(p[0]))), "y": max(2, min(inner_h - 3, round(p[1])))}
        pause = lambda ms: {"type": "pause", "duration": int(ms)}
        short, long = (.35, .6), (.6, .95)
        reach = lambda d: min(1100, 2 * min(half_w / max(.01, abs(d[0])), half_h / max(.01, abs(d[1]))))
        hands = []   # (kéz útja képpontban) – a haladás ellenőrzéséhez a lap is rögzíti

        def stroke(d, size):
            """Egy húzás műveletei: a kamera a `d` irányba megy, a kéz ellenkezőleg; gyorsuló–lassuló, enyhén ívelt."""
            length = reach(d) * between(*size); jitter = lambda: between(-30, 30)
            a = clamp((mid[0] + d[0] * length / 2 + jitter(), mid[1] + d[1] * length / 2 + jitter()))
            b = clamp((mid[0] - d[0] * length / 2 + jitter(), mid[1] - d[1] * length / 2 + jitter()))
            ms, bend = length / between(2.4, 4.4), between(-.12, .12)
            via = ((a[0] + b[0]) / 2 - (b[1] - a[1]) * bend, (a[1] + b[1]) / 2 + (b[0] - a[0]) * bend)
            steps = max(4, round(ms / 16))
            actions = [point(a, between(80, 150)), {"type": "pointerDown", "button": 2}, pause(between(12, 40))]
            for i in range(1, steps + 1):
                t = i / steps; u = t * t * (3 - 2 * t); v = 1 - u
                actions.append(point((v * v * a[0] + 2 * v * u * via[0] + u * u * b[0], v * v * a[1] + 2 * v * u * via[1] + u * u * b[1]), ms / steps))
            return actions + [pause(between(4, 28)), {"type": "pointerUp", "button": 2}, pause(between(35, 130))]
        def strokes(d, count, size=long, gap=None):
            """`gap`: a húzások közti szünet (ms-tartomány) – alapból rövid (35–130 ms), a lassú ütemhez hosszabb."""
            actions = []
            for _ in range(count):
                actions += stroke(d, size)
                if gap: actions[-1] = pause(between(*gap))
            s.pointer(actions)

        centroid = (sum(p[0] for p in nodes) / len(nodes), sum(p[1] for p in nodes) / len(nodes))
        def unit(x, y):
            d = math.hypot(x, y) or 1
            return (x / d, y / d)
        edge_node = lambda angle: max(nodes, key=lambda p: (p[0] - centroid[0]) * math.cos(angle) + (p[1] - centroid[1]) * math.sin(angle))
        nearest = lambda w: min(nodes, key=lambda p: math.hypot(p[0] - w[0], p[1] - w[1]))
        view = lambda: s.js(VIEW)
        world_at = lambda p, v: ((p[0] - host_left - v[0]) / v[2], (p[1] - host_top - v[1]) / v[2])
        screen_of = lambda w, v: (host_left + v[0] + w[0] * v[2], host_top + v[1] + w[1] * v[2])
        def plan(start, to, k, most, size=long):
            d = unit(to[0] - start[0], to[1] - start[1])
            return d, max(1, min(most, int(math.hypot(to[0] - start[0], to[1] - start[1]) * k / (reach(d) * (size[0] + size[1]) / 2)))), size

        phases, windows = [], []
        def phase(name, action, start=None):
            start = now() if start is None else start
            action(); phases.append([name, start, now()])
        rest = lambda ms: phase("rest", lambda: time.sleep(ms / 1000))
        def zoom_to(at, start, target, quick):
            """Nagyítás `target` értékre az `at` pont körül; a befejezés idejét adja (a lap órája szerint)."""
            if zoom_mode == "pinch" or zoom_mode == "mix" and rnd.random() < .35:
                total, ms = -math.log2(target / start) / .02, between(320, 560) if quick else between(180, 300)
                steps = max(4, round(ms / 16))
                weights = [math.sin(math.pi * (i + .5) / steps) ** 2 for i in range(steps)]
                return s.wait(WHEEL, at[0], at[1], [total * w / sum(weights) for w in weights], [16] * steps, True)
            k, direction, deltas, gaps = start, 1 if target > start else -1, [], []
            while len(deltas) < 90 and (k < target * .999 if direction > 0 else k > target * 1.001):
                deltas.append(-direction * 120); k = wheel_zoom_step(k, direction)
                gaps.append(between(14, 32) if quick else between(45, 95))
            return s.wait(WHEEL, at[0], at[1], deltas, gaps, False)

        angle, deep = between(0, math.pi * 2), rnd.random() < .5
        for round_index in range(int(rounds)):
            # 0. Munkanagyítás: 100 % a képernyő közepéhez legközelebbi dobozon.
            v = view()
            if abs(v[2] - 1) > .05:
                at = clamp(screen_of(nearest(world_at(mid, v)), v))
                phase("zoom100", lambda: zoom_to(at, v[2], 1, True))
                rest(between(250, 500))
            # 1. Távolodó húzások a tartalom széle felé.
            v = view()
            d, count, size = plan(world_at(mid, v), edge_node(angle), v[2], whole(3, 6), short)
            phase("panOut", lambda: strokes(d, count, size))
            rest(between(120, 320))
            # 1b. Ugyanez lassabb ütemben, visszafelé: a húzások között fél–háromnegyed másodperc (a nézet közben rögzül).
            v = view()
            d, count, size = plan(world_at(mid, v), centroid, v[2], 3, short)
            phase("panSlow", lambda: strokes(d, count, size, (450, 750)))
            rest(between(120, 320))
            # 2. Lépcsős kicsinyítés, és mindegyik után azonnal vissza a másik irányba.
            for level in (.7, .5, .3):
                if level <= fit * .7: break
                angle += math.pi + between(-.6, .6)
                v = view()
                at = clamp((mid[0] + between(-80, 80), mid[1] + between(-60, 60)))
                d, count, size = plan(world_at(mid, v), edge_node(angle), level, whole(3, 6), short)
                done = [None]
                def step_zoom(): done[0] = zoom_to(at, v[2], level, False)
                phase("zoomStep", step_zoom)
                windows.append(["utánaLépcső", done[0]])
                phase("panBack", lambda: strokes(d, count, size), done[0])
                rest(between(120, 380))
            # 3. Hirtelen nagyítás 500 %-ra egy dobozon.
            v = view()
            at = clamp(screen_of(nearest(world_at(mid, v)), v))
            phase("zoom500", lambda: zoom_to(at, v[2], 5, True))
            rest(between(150, 350))
            # 4. Pásztázás több irányba, irányonként 3–5 képernyőnyit.
            for _ in range(whole(2, 3)):
                v = view()
                here, screens = world_at(mid, v), between(3, 5)
                wanted = screens * 2 * half_w / v[2]
                far = [p for p in nodes if math.hypot(p[0] - here[0], p[1] - here[1]) >= wanted * .7]
                to = rnd.choice(far) if far else max(nodes, key=lambda p: math.hypot(p[0] - here[0], p[1] - here[1]))
                d, count, size = plan(here, to, v[2], math.ceil(screens * 2 * half_w / (reach(unit(to[0] - here[0], to[1] - here[1])) * .78)))
                phase("pan500", lambda: strokes(d, count, size))
                rest(between(100, 300))
            # 5. Kicsinyítés 100 vagy 30 %-ra, és rögtön pásztázás a tartalom közepe felé.
            deep = not deep
            target = max(.3, round(fit * .75, 2)) if deep else 1
            v = view()
            at = clamp((mid[0] + between(-80, 80), mid[1] + between(-60, 60)))
            under = world_at(at, v)
            if math.hypot(centroid[0] - under[0], centroid[1] - under[1]) * target > half_w: goal = centroid
            else: angle += 2; goal = edge_node(angle)
            d, count, size = plan(under, goal, target, whole(3, 6), short)
            done = [None]
            def out_zoom(): done[0] = zoom_to(at, v[2], target, True)
            phase("zoomOut", out_zoom)
            windows.append(["utánaKicsi", done[0]])
            phase("panAfter", lambda: strokes(d, count, size), done[0])
            rest(between(500, 900))

        data = s.js("return __human")
        if os.environ.get("TN_DUMP"):
            import json
            with open(os.environ["TN_DUMP"], "w") as f: json.dump({"data": data, "phases": phases}, f)
        times, cam, marks, beats, spans = data["times"], data["cam"], data["marks"], data["beats"], data.get("spans", [])
        for name, start in windows: phases.append([name, start, start + 800])
        groups = {}
        for name, start, end in phases:
            g = groups.setdefault(name, {"gaps": [], "ms": 0})
            g["ms"] += end - start
            g["gaps"] += [times[i] - times[i - 1] for i in range(1, len(times)) if start < times[i] <= end]
            g["busy"] = g.get("busy", 0) + sum(gap for at, gap in beats if start <= at < end)
        progress = []
        for before, after in zip(cam, cam[1:]):
            if before[1] != "mousedown" or after[1] != "mouseup" or before[4] != after[4]: continue
            hx, hy = after[5] - before[5], after[6] - before[6]
            if hx * hx + hy * hy > 2500: progress.append(((after[2] - before[2]) * hx + (after[3] - before[3]) * hy) / (hx * hx + hy * hy))
        out = {"lap": sheet, "böngésző": "Safari", "ablak": "%d×%d" % (width, height), "dobozok": len(nodes), "fit": round(fit, 3), "körök": int(rounds), "mag": int(seed),
            "tnPerf": options or "(alap)", "kísérlet": os.environ.get("TN_CSS") or os.environ.get("TN_JS") or "–", "nagyítás": zoom_mode, "húzások": len(progress),
            "haladás": "átlag %.2f  legkisebb %.2f  0,8 alatt %d" % (sum(progress) / len(progress), min(progress), sum(v < .8 for v in progress)) if progress else "nincs húzás"}
        for name in ["zoom100", "panOut", "panSlow", "zoomStep", "utánaLépcső", "panBack", "zoom500", "pan500", "zoomOut", "utánaKicsi", "panAfter", "rest"]:
            if name not in groups: continue
            g = groups[name]; gaps, seconds = sorted(g["gaps"]), g["ms"] / 1000
            at = lambda values, q: values[min(len(values) - 1, int(q * len(values)))] if values else 0
            out[name] = {"s": round(seconds, 1), "kocka": len(gaps), "p50": round(at(gaps, .5), 1), "p95": round(at(gaps, .95), 1), "max": round(gaps[-1] if gaps else 0),
                "33+": sum(v > 33 for v in gaps), "50+": sum(v > 50 for v in gaps), "100+": sum(v > 100 for v in gaps),
                "akadás/s": round(sum(max(0, v - 17) for v in gaps) / seconds) if seconds else 0, "főszál/s": round(g.get("busy", 0) / seconds) if seconds else 0}
        # A 60 ms-nál hosszabb képkockák időrendben: szakasz, hossz, mennyit állt alatta a főszál, és mi történt közben
        # (lenyomás / felengedés / a nézet rögzítése / elemek attribútumváltása).
        slow = []
        for i in range(1, len(times)):
            gap = times[i] - times[i - 1]
            if gap < 60: continue
            inside = {}
            for at, what in marks:
                if times[i - 1] - 20 < at <= times[i]:
                    if what.startswith("elemek"): inside["elemek"] = inside.get("elemek", 0) + int(what.split()[1])
                    elif what.startswith("dom:"): continue
                    else: inside[what] = inside.get(what, 0) + 1
            busy = sum(min(times[i], at + length) - max(times[i - 1], at) for at, length in beats if at < times[i] and at + length > times[i - 1])
            # Mennyivel az utolsó lenyomás / felengedés után kezdődött (a nézet rögzítése a felengedés után 400 ms-mal fut).
            for what in ("lenyomás", "felengedés"):
                last = max((at for at, name in marks if name == what and at <= times[i - 1] + 5), default=None)
                if last is not None: inside[what + " óta"] = round(times[i - 1] - last)
            script = {}
            for at, length, kind in spans:
                if at < times[i] and at + length > times[i - 1]: script[kind] = script.get(kind, 0) + min(times[i], at + length) - max(times[i - 1], at)
            inside["szkript"] = round(sum(script.values()))
            for kind, length in sorted(script.items(), key=lambda item: -item[1])[:3]: inside["· " + kind] = round(length)
            slow.append("%s %d ms (főszál %d) @%d: %s" % (next((name for name, start, end in phases if start < times[i] <= end), "-"), gap, busy, times[i - 1], ", ".join("%s %d" % item for item in inside.items()) or "–"))
        out["hosszú képkockák"] = "\n  " + "\n  ".join(slow) if slow else "nincs"
        return out
    finally: s.close()

if __name__ == "__main__":
    sheet, rounds, seed, options, mode = (sys.argv[1:] + [None] * 5)[:5]
    try:
        for name, value in run(sheet, rounds or 2, seed or 1, options or None, mode or "mix").items():
            print(name.ljust(12), "  ".join(k + " " + str(v).rjust(5) for k, v in value.items()) if isinstance(value, dict) else value, flush=True)
    except Exception as error:
        print("HIBA:", error, flush=True)
