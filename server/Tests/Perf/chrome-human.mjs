// Emberi mozgást utánzó bejárás valódi Chrome-ban (CDP) – a felhasználó leírása szerint (2026-12-14):
//   1. munkanagyításon (100 %) több egymás utáni gyors húzás ugyanabba az irányba, a tartalom közepétől távolodva
//      (szakaszos mozgás: megfog – ránt – elenged – a kéz visszamegy – újra; nem folyamatos görgetés);
//   2. kicsinyítés egy lépcsővel, és azonnal visszapásztázás a másik irányba – ez többször, lépcsőnként (70 → 50 → 30 %);
//   3. hirtelen nagyítás 500 %-ra, ott pásztázás több irányba, irányonként 3–5 képernyőnyit;
//   4. kicsinyítés 100 vagy 30 %-ra, és rögtön (a görgő után 30–90 ms-mal) pásztázás.
// A kéz nem vár a lapra: az egér- és görgőesemények rögzített ütemben mennek ki (nem a lap visszaigazolására várva), így
// a lap lassulása a bemenet késésében (`késés`) és a képkockák kimaradásában látszik, nem a mozdulat lelassulásában.
// A bejárás a tartalmon marad (az irányok dobozok felé visznek, a húzások száma a távolságból adódik), és a szkript
// ellenőrzi, hogy a kamera valóban halad-e: húzásonként a kamera elmozdulása / a kéz elmozdulása (`haladás`, ~1 a jó).
// Üres vagy hibás lapon (nincs doboz) hibával megáll. A lapot nem módosítja: csak jobb gombos pásztázás és görgő.
//
// Használat: node Tests/Perf/chrome-human.mjs LAP [körök=2] [mag=1] ['tnPerf JSON'] [wheel|pinch|mix]
//   TN_TRACE=1   nyomkövetés: a 50 ms-nál hosszabb képkockák alatt futó legnagyobb feladatok szálanként (LASSÚ sorok)
//   TN_SHOTS=MAPPA   képernyőképek a mappába (indulás, 500 %, vég) – a működés szemmel ellenőrzéséhez, méréshez ne
// Szakaszok: zoom100 (munkanagyításra), panOut (távolodó húzások), panSlow (lassabb ütemű húzások), zoomStep + panBack (lépcsős kicsinyítés és azonnali
// visszapásztázás), zoom500, pan500, zoomOut + panAfter (kicsinyítés és azonnali pásztázás), rest (szünetek).
// Mutatók: képkockák (rAF) p50 / p95 / max és a 33 / 50 / 100 ms fölöttiek száma, akadás (a 17 ms fölötti rész) mp-enként,
// a bemenet késése (az esemény keletkezése és a kezelése között) p95 / max.
import {writeFileSync, mkdirSync} from "node:fs";
import {join} from "node:path";
import {launch, sleep, input, openEditor, isMain} from "./chrome.mjs";

// Rögzített magú véletlen (mulberry32): ugyanaz a mag ugyanazt a bejárást adja.
function random(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
// A szerkesztő egérgörgő-lépése (editor.js wheelZoomStep): kattanásonként 10 százalékpont, kerek értékre.
function wheelZoomStep(k, direction) {
  let unit = 0.1;
  while (unit > 1e-4 && (direction < 0 ? k <= unit * 1.0001 : k < unit * 0.9999)) unit /= 10;
  return Math.max(unit, Math.round(k / unit + direction) * unit);
}

export async function run(sheet, {rounds = 2, seed = 1, options = "", zoomMode = "mix", shots = process.env.TN_SHOTS ?? ""} = {}) {
  // Az ablak mérete: a felhasználó 5K-s Retina kijelzőjén (2560 × 1440 pont) teljes képernyőn dolgozik – a kisebb
  // próbaablak 2,5-szer kevesebb képpontot rajzolna. `TN_WINDOW=1600x1000` a régi, kis ablak.
  const [width, height] = (process.env.TN_WINDOW ?? "2520x1380").split("x").map(Number);
  const chrome = await launch({width, height});
  const rnd = random(Number(seed)), between = (low, high) => low + (high - low) * rnd(), whole = (low, high) => Math.floor(between(low, high + 1));
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, options ? "tnPerf=" + encodeURIComponent(options) : "", 5000);
    // A lap állapota induláskor: a dobozok világ-koordinátái (a teljes lap látszik, minden doboz mérhető).
    const scene = await chrome.js(`(() => { const host = document.querySelector(".canvas-area"), t = host?.__zoom;
      if (!host || !t) return {nodes: [], text: document.body.innerText.slice(0, 200)};
      const h = host.getBoundingClientRect();
      const nodes = [...document.querySelectorAll(".editor-canvas [data-node]")].map(e => { const b = e.getBoundingClientRect(); return [(b.left + b.width / 2 - h.left - t.x) / t.k, (b.top + b.height / 2 - h.top - t.y) / t.k]; }).filter(p => isFinite(p[0]) && isFinite(p[1]));
      return {host: [h.left, h.top], nodes, fit: t.k, area: __perf.area(), text: document.body.innerText.slice(0, 200)}; })()`);
    if (scene.nodes.length < 2) throw new Error("A lapon nincs doboz (üres lap vagy hibás lekérés): " + JSON.stringify(scene.text));
    const {nodes, area, fit} = scene, [hostLeft, hostTop] = scene.host;
    const shot = async name => { if (!shots) return; mkdirSync(shots, {recursive: true}); writeFileSync(join(shots, name + ".jpg"), Buffer.from((await chrome.send("Page.captureScreenshot", {format: "jpeg", quality: 55})).result.data, "base64")); };
    await shot("1-indulas");
    // A lap órája ↔ a szkript órája (a szakaszhatárok a szkript órájában készülnek, visszaigazolásra várás nélkül).
    let offset = 0, best = Infinity;
    for (let i = 0; i < 6; i++) { const a = performance.now(), p = await chrome.js("performance.now()"), b = performance.now(); if (b - a < best) { best = b - a; offset = p - (a + b) / 2; } }
    const pageNow = () => performance.now() + offset;
    // Rögzítés a lapon: képkockák, hosszú feladatok, a bemenet késése, és a kamera állása minden lenyomáskor / felengedéskor.
    await chrome.js(`window.__human = {times: [], long: [], input: [], cam: []}; (function tick(time) { __human.times.push(time); requestAnimationFrame(tick); })(performance.now());
      try { new PerformanceObserver(list => { for (const entry of list.getEntries()) __human.long.push([entry.startTime, entry.duration]); }).observe({entryTypes: ["longtask"]}); } catch {}
      for (const type of ["mousedown", "mousemove", "mouseup", "wheel"]) addEventListener(type, event => {
        const now = performance.now(); __human.input.push([now, now - event.timeStamp]);
        if (type === "mousedown" || type === "mouseup") { const t = document.querySelector(".canvas-area").__zoom; __human.cam.push([now, type, t.x, t.y, t.k, event.clientX, event.clientY]); }
      }, {capture: true, passive: true}); 1`);
    // TN_TRACE=1: nyomkövetés.
    const tracing = !!process.env.TN_TRACE, events = [], threads = new Map(), reporters = [], names = new Map(), explore = process.env.TN_TRACE === "explore";
    let traced, sync = null, syncPid = null;
    if (tracing) {
      chrome.listeners.push(m => {
        if (m.method === "Tracing.dataCollected") for (const e of m.params.value) {
          if (e.ph === "M" && e.name === "thread_name") threads.set(e.pid + "/" + e.tid, e.args?.name);
          else if (e.name === "human-sync") { sync ??= e.ts; syncPid ??= e.pid; }
          else if (e.name === "PipelineReporter") reporters.push(e);
          else if (e.ph === "X" && e.dur > 4000) events.push(e);
          if (explore) names.set(e.cat + " · " + e.name + " · " + e.ph, (names.get(e.cat + " · " + e.name + " · " + e.ph) ?? 0) + 1);
        } else if (m.method === "Tracing.tracingComplete") traced?.();
      });
      await chrome.send("Tracing.start", {traceConfig: {includedCategories: ["devtools.timeline", "disabled-by-default-devtools.timeline", "blink", "blink.user_timing", "cc", "viz", "gpu", "benchmark"]}, transferMode: "ReportEvents"});
    }
    const syncAt = await chrome.js("(performance.mark('human-sync'), performance.now())");

    // ── A kéz: események rögzített ütemben, visszaigazolásra várás nélkül ──
    const pending = [];
    const fire = (type, x, y, buttons = 0, button = "left", extra = {}) => { pending.push(io.mouse(type, x, y, buttons, button, extra).catch(() => {})); };
    const settle = () => Promise.all(pending.splice(0));
    const until = async time => { const wait = time - performance.now(); if (wait > 0) await sleep(wait); };
    const mid = [area.cx, area.cy], halfW = area.cx - area.left - 40, halfH = (area.bottom - area.top) / 2 - 70;
    const clamp = ([x, y]) => [Math.min(area.cx + halfW, Math.max(area.cx - halfW, x)), Math.min(area.cy + halfH, Math.max(area.cy - halfH, y))];
    let cursor = [...mid];
    // A mutató odavitele (gomb nélkül), néhány lépésben.
    const glide = async (to, ms = between(80, 150)) => {
      const from = cursor, steps = Math.max(2, Math.round(ms / 16)), start = performance.now();
      for (let i = 1; i <= steps; i++) { await until(start + ms * i / steps); fire("mouseMoved", from[0] + (to[0] - from[0]) * i / steps, from[1] + (to[1] - from[1]) * i / steps); }
      cursor = [...to];
    };
    // Mekkora húzás fér el a képernyőn a `dir` irányban.
    const short = [.35, .6], long = [.6, .95];
    const reach = dir => Math.min(1100, 2 * Math.min(halfW / Math.max(.01, Math.abs(dir[0])), halfH / Math.max(.01, Math.abs(dir[1]))));
    // Egy húzás a jobb gombbal: a kamera a `dir` irányba megy, a kéz ellenkezőleg; gyorsuló–lassuló, enyhén ívelt mozdulat.
    // `size`: a húzás hossza a képernyőn elférő út arányában (rövid rántás: [.35, .6], nagy húzás: [.6, .95]).
    const stroke = async (dir, size) => {
      const length = reach(dir) * between(...size), jitter = () => between(-30, 30);
      const from = clamp([mid[0] + dir[0] * length / 2 + jitter(), mid[1] + dir[1] * length / 2 + jitter()]);
      const to = clamp([mid[0] - dir[0] * length / 2 + jitter(), mid[1] - dir[1] * length / 2 + jitter()]);
      await glide(from);
      const ms = length / between(2.4, 4.4), bend = between(-.12, .12), via = [(from[0] + to[0]) / 2 - (to[1] - from[1]) * bend, (from[1] + to[1]) / 2 + (to[0] - from[0]) * bend];
      fire("mousePressed", ...from, 2, "right");
      const start = performance.now() + between(12, 40), steps = Math.max(4, Math.round(ms / 8));
      for (let i = 1; i <= steps; i++) {
        await until(start + ms * i / steps);
        const t = i / steps, u = t * t * (3 - 2 * t), v = 1 - u;
        fire("mouseMoved", v * v * from[0] + 2 * v * u * via[0] + u * u * to[0], v * v * from[1] + 2 * v * u * via[1] + u * u * to[1], 2, "right");
      }
      await sleep(between(4, 28));
      fire("mouseReleased", ...to, 0, "right");
      cursor = [...to];
      return length;
    };
    // Több húzás egymás után ugyanabba az irányba, rövid szünetekkel (a kéz közben visszamegy).
    // `gap`: a húzások közti szünet (ms-tartomány) – alapból rövid, a lassú ütemhez hosszabb.
    const strokes = async (dir, count, size = long, gap = [35, 130]) => { for (let i = 0; i < count; i++) { await stroke(dir, size); await sleep(between(...gap)); } };
    // Nagyítás `target` értékre a mutató körül: egérgörgő (kattanások) vagy csippentés (Ctrl + finom görgő).
    const zoomTo = async (from, target, quick) => {
      const pinch = zoomMode === "pinch" || zoomMode === "mix" && rnd() < .35;
      if (pinch) {
        const total = -Math.log2(target / from) / .02, ms = quick ? between(320, 560) : between(180, 300), steps = Math.max(4, Math.round(ms / 16)), start = performance.now();
        let sum = 0; const weights = Array.from({length: steps}, (_, i) => { const w = Math.sin(Math.PI * (i + .5) / steps) ** 2; sum += w; return w; });
        for (let i = 0; i < steps; i++) { await until(start + 16 * i); fire("mouseWheel", ...cursor, 0, "none", {deltaX: 0, deltaY: total * weights[i] / sum, modifiers: 2}); }
        return target;
      }
      let k = from; const direction = target > from ? 1 : -1;
      for (let i = 0; i < 90 && (direction > 0 ? k < target * .999 : k > target * 1.001); i++) {
        fire("mouseWheel", ...cursor, 0, "none", {deltaX: 0, deltaY: -direction * 120});
        k = wheelZoomStep(k, direction);
        await sleep(quick ? between(14, 32) : between(45, 95));
      }
      return k;
    };

    // ── A tartalom: irányok a dobozok felé ──
    const centroid = [nodes.reduce((s, p) => s + p[0], 0) / nodes.length, nodes.reduce((s, p) => s + p[1], 0) / nodes.length];
    const unit = (x, y) => { const d = Math.hypot(x, y) || 1; return [x / d, y / d]; };
    // A tartalom széle egy szögben: az a doboz, amelyik a középponttól abba az irányba a legmesszebb van.
    const edgeNode = angle => nodes.reduce((bestNode, p) => (p[0] - centroid[0]) * Math.cos(angle) + (p[1] - centroid[1]) * Math.sin(angle) > (bestNode[0] - centroid[0]) * Math.cos(angle) + (bestNode[1] - centroid[1]) * Math.sin(angle) ? p : bestNode, nodes[0]);
    const view = async () => { await settle(); return chrome.js(`(() => { const t = document.querySelector(".canvas-area").__zoom; return [t.x, t.y, t.k]; })()`); };
    // A képernyőpont alatti világpont és egy világpont képernyőhelye adott nézetben.
    const worldAt = ([x, y], [tx, ty, k]) => [(x - hostLeft - tx) / k, (y - hostTop - ty) / k];
    const screenOf = ([x, y], [tx, ty, k]) => [hostLeft + tx + x * k, hostTop + ty + y * k];
    // Hány húzás kell `from` világpontból `to` felé `k` nagyításon (a célnál nem megy tovább: a tartalmon marad).
    const plan = (from, to, k, most, size = long) => { const dir = unit(to[0] - from[0], to[1] - from[1]); return {dir, size, count: Math.max(1, Math.min(most, Math.floor(Math.hypot(to[0] - from[0], to[1] - from[1]) * k / (reach(dir) * (size[0] + size[1]) / 2))))}; };

    const phases = [], windows = [];
    const phase = async (name, action) => { const from = pageNow(); await action(); phases.push([name, from, pageNow()]); };
    const rest = ms => phase("rest", () => sleep(ms));
    const nearest = point => nodes.reduce((bestNode, p) => Math.hypot(p[0] - point[0], p[1] - point[1]) < Math.hypot(bestNode[0] - point[0], bestNode[1] - point[1]) ? p : bestNode, nodes[0]);

    fire("mouseMoved", ...mid); await settle();
    let angle = between(0, Math.PI * 2), deep = rnd() < .5;
    for (let round = 0; round < Number(rounds); round++) {
      // 0. Munkanagyítás: 100 % a képernyő közepéhez legközelebbi dobozon.
      let now = await view(), k = now[2];
      if (Math.abs(k - 1) > .05) {
        await glide(clamp(screenOf(nearest(worldAt(mid, now)), now)));
        await phase("zoom100", async () => { k = await zoomTo(k, 1, true); });
        await rest(between(250, 500));
      }
      // 1. Távolodó húzások a tartalom széle felé.
      now = await view(); k = now[2];
      let step = plan(worldAt(mid, now), edgeNode(angle), k, whole(3, 6), short);
      await phase("panOut", () => strokes(step.dir, step.count, step.size));
      await rest(between(120, 320));
      // 1b. Ugyanez lassabb ütemben, visszafelé: a húzások között fél–háromnegyed másodperc (a nézet közben rögzül).
      now = await view(); k = now[2];
      step = plan(worldAt(mid, now), centroid, k, 3, short);
      await phase("panSlow", () => strokes(step.dir, step.count, step.size, [450, 750]));
      await rest(between(120, 320));
      // 2. Lépcsős kicsinyítés, és mindegyik után azonnal vissza a másik irányba.
      for (const level of [.7, .5, .3]) {
        if (level <= fit * .7) break;   // kis lapon ennél kisebbre nem megy a nagyítás
        angle += Math.PI + between(-.6, .6);
        now = await view(); k = now[2];
        // A mutató alatti pont a kicsinyítés alatt helyben marad: az irány innen előre kiszámolható (nincs várakozás a lapra).
        step = plan(worldAt(mid, now), edgeNode(angle), level, whole(3, 6), short);
        await glide(clamp([mid[0] + between(-80, 80), mid[1] + between(-60, 60)]));
        await phase("zoomStep", async () => { k = await zoomTo(k, level, false); });
        windows.push(["utánaLépcső", pageNow()]);
        await sleep(between(30, 90));
        await phase("panBack", () => strokes(step.dir, step.count, step.size));
        await rest(between(120, 380));
      }
      // 3. Hirtelen nagyítás 500 %-ra egy dobozon.
      now = await view(); k = now[2];
      await glide(clamp(screenOf(nearest(worldAt(mid, now)), now)));
      await phase("zoom500", async () => { k = await zoomTo(k, 5, true); });
      await rest(between(150, 350));
      if (round === 0) await shot("2-500-szazalek");
      // 4. Pásztázás több irányba, irányonként 3–5 képernyőnyit (a legmesszebb lévő dobozok felé, ha nincs elég távoli).
      for (let i = 0, legs = whole(2, 3); i < legs; i++) {
        now = await view(); k = now[2];
        const here = worldAt(mid, now), screens = between(3, 5), wanted = screens * 2 * halfW / k;
        const far = nodes.filter(p => Math.hypot(p[0] - here[0], p[1] - here[1]) >= wanted * .7);
        const to = far.length ? far[Math.floor(rnd() * far.length)] : nodes.reduce((bestNode, p) => Math.hypot(p[0] - here[0], p[1] - here[1]) > Math.hypot(bestNode[0] - here[0], bestNode[1] - here[1]) ? p : bestNode, nodes[0]);
        step = plan(here, to, k, Math.ceil(screens * 2 * halfW / (reach(unit(to[0] - here[0], to[1] - here[1])) * .78)));
        await phase("pan500", () => strokes(step.dir, step.count));
        await rest(between(100, 300));
      }
      // 5. Kicsinyítés 100 vagy 30 %-ra, és rögtön pásztázás a tartalom közepe felé.
      deep = !deep;
      const target = deep ? Math.max(.3, +(fit * .75).toFixed(2)) : 1;
      now = await view(); k = now[2];
      await glide(clamp([mid[0] + between(-80, 80), mid[1] + between(-60, 60)]));
      const under = worldAt(cursor, now);
      const goal = Math.hypot(centroid[0] - under[0], centroid[1] - under[1]) * target > halfW ? centroid : edgeNode(angle += 2);
      step = plan(under, goal, target, whole(3, 6), short);
      await phase("zoomOut", async () => { k = await zoomTo(k, target, true); });
      windows.push(["utánaKicsi", pageNow()]);
      await sleep(between(30, 90));
      await phase("panAfter", () => strokes(step.dir, step.count, step.size));
      await rest(between(500, 900));
    }
    await settle();
    await shot("3-veg");

    // ── Kiértékelés ──
    const {times, long: longTasks, input: inputs, cam} = await chrome.js("__human");
    // Az „utána” ablakok: a kicsinyítés vége utáni 800 ms (az azonnali pásztázás eleje) külön is.
    for (const [name, from] of windows) phases.push([name, from, from + 800]);
    const groups = {};
    for (const [name, from, to] of phases) {
      const g = groups[name] ??= {gaps: [], ms: 0, long: 0, delay: []};
      g.ms += to - from;
      for (let i = 1; i < times.length; i++) if (times[i] > from && times[i] <= to) g.gaps.push(times[i] - times[i - 1]);
      for (const [start, duration] of longTasks) if (start >= from && start < to) g.long += duration;
      for (const [at, delay] of inputs) if (at >= from && at < to) g.delay.push(delay);
    }
    // Haladás: húzásonként a kamera elmozdulása a kéz elmozdulásának irányában / a kéz útja (1: együtt mozog).
    const progress = [];
    for (let i = 1; i < cam.length; i++) {
      const [, type0, x0, y0, k0, cx0, cy0] = cam[i - 1], [, type1, x1, y1, k1, cx1, cy1] = cam[i];
      if (type0 !== "mousedown" || type1 !== "mouseup" || k0 !== k1) continue;
      const hx = cx1 - cx0, hy = cy1 - cy0, hand = hx * hx + hy * hy;
      if (hand > 2500) progress.push(((x1 - x0) * hx + (y1 - y0) * hy) / hand);
    }
    const out = {lap: sheet, ablak: width + "×" + height, dobozok: nodes.length, fit: +fit.toFixed(3), körök: Number(rounds), mag: Number(seed), tnPerf: options || "(alap)", nagyítás: zoomMode,
      húzások: progress.length, haladás: progress.length ? "átlag " + (progress.reduce((s, v) => s + v, 0) / progress.length).toFixed(2) + "  legkisebb " + Math.min(...progress).toFixed(2) + "  0,8 alatt " + progress.filter(v => v < .8).length : "nincs húzás"};
    if (tracing) {
      const complete = new Promise(resolve => { traced = resolve; }); await chrome.send("Tracing.end"); await complete;
      const shift = sync == null ? null : sync / 1000 - syncAt, wrapper = /RunTask|ThreadController|SequenceManager|TaskGraphRunner|ThreadPool|Scheduler::|MessageLoop|SimpleWatcher/;
      out.slow = [];
      if (explore) {
        console.log([...names].filter(([name]) => /benchmark|viz|gpu|frame/i.test(name)).sort((a, b) => b[1] - a[1]).slice(0, 70).map(([name, count]) => count + "  " + name).join("\n"));
        console.log("PipelineReporter minták:", JSON.stringify(reporters.slice(200, 204)).slice(0, 2500));
      }
      for (let i = 1; i < times.length && shift != null; i++) {
        const gap = times[i] - times[i - 1];
        if (gap < 50) continue;
        const from = times[i - 1] + shift, to = times[i] + shift, name = phases.find(([, a, b]) => times[i] > a && times[i] <= b)?.[0] ?? "-";
        const inside = events.map(e => [Math.min(to, (e.ts + e.dur) / 1000) - Math.max(from, e.ts / 1000), e]).filter(([overlap, e]) => overlap > 4 && !wrapper.test(e.name))
          .sort((a, b) => b[0] - a[0]).slice(0, 9).map(([overlap, e]) => (threads.get(e.pid + "/" + e.tid) ?? "?").replace(/^Cr/, "").slice(0, 14) + ":" + e.name + " " + Math.round(overlap));
        out.slow.push("rAF " + name + " " + Math.round(gap) + " ms @" + Math.round(times[i - 1]) + " ← " + inside.join(" | "));
      }
    }
    // A ténylegesen megjelenített képkockák (a Chrome kompozitorának saját nyilvántartása, PipelineReporter). Egy képkocka
    // „áll”, ha kimaradt (DROPPED), vagy megjelent ugyan, de a lap új állása nélkül (PRESENTED_PARTIAL: a kompozitor
    // rajzolt, a főszál frissítése – itt a pásztázás új helyzete – nem került bele). Szakaszonként: hány képkocka állt
    // (`állt`), a leghosszabb egybefüggő állás (`fagyás`, ms), és hány jelent meg hiányzó csempével (`hiányos`).
    // A rAF-ütem ezt nem mutatja: a főszál időben fut, de az eredménye késve (vagy nem) jut a képernyőre.
    const shown = {};
    if (tracing && sync != null) {
      const shift = sync / 1000 - syncAt, wrapper = /RunTask|ThreadController|SequenceManager|TaskGraphRunner|ThreadPool|Scheduler::|MessageLoop|SimpleWatcher/;
      const list = reporters.filter(e => e.ph === "b" && e.pid === syncPid && e.args?.frame_reporter).map(e => [e.ts / 1000 - shift, e.args.frame_reporter]).sort((a, b) => a[0] - b[0]);
      // (A „nem kellett frissíteni” állapot – STATE_NO_UPDATE_DESIRED, a húzások közti szünetekben – nem állás.)
      const stale = f => f.state === "STATE_DROPPED" || f.state === "STATE_PRESENTED_PARTIAL";
      const states = {}; for (const [, f] of list) states[f.state] = (states[f.state] ?? 0) + 1;
      out.állapotok = Object.entries(states).map(([name, count]) => name.replace("STATE_", "") + " " + count).join("  ");
      for (const [name, from, to] of phases) {
        const g = shown[name] ??= {n: 0, stale: 0, dropped: 0, checker: 0, freeze: 0};
        let streak = 0;
        for (const [at, f] of list) {
          if (at < from || at >= to) continue;
          g.n++;
          if (stale(f)) { g.stale++; streak++; g.freeze = Math.max(g.freeze, streak); } else streak = 0;
          if (f.state === "STATE_DROPPED") g.dropped++;
          if (f.checkerboarded_needs_raster || f.checkerboarded_needs_record || f.has_missing_content) g.checker++;
        }
      }
      // A 50 ms-nál hosszabb állások és ami alattuk a szálakon futott (ÁLL sorok).
      for (let i = 0; i < list.length; i++) {
        if (!stale(list[i][1])) continue;
        let j = i; while (j + 1 < list.length && stale(list[j + 1][1]) && list[j + 1][0] - list[j][0] < 40) j++;
        if (j - i + 1 >= 3) {
          const from = list[i][0] + shift, to = list[j][0] + 16.7 + shift, name = phases.find(([, a, b]) => list[i][0] >= a && list[i][0] < b)?.[0] ?? "-";
          const inside = events.map(e => [Math.min(to, (e.ts + e.dur) / 1000) - Math.max(from, e.ts / 1000), e]).filter(([overlap, e]) => overlap > 4 && !wrapper.test(e.name))
            .sort((a, b) => b[0] - a[0]).slice(0, 10).map(([overlap, e]) => (threads.get(e.pid + "/" + e.tid) ?? "?").replace(/^Cr/, "").slice(0, 14) + ":" + e.name + " " + Math.round(overlap));
          out.slow.push("ÁLL " + name + " " + Math.round(to - from) + " ms @" + Math.round(list[i][0]) + " ← " + inside.join(" | "));
        }
        i = j;
      }
    }
    const order = ["zoom100", "panOut", "panSlow", "zoomStep", "utánaLépcső", "panBack", "zoom500", "pan500", "zoomOut", "utánaKicsi", "panAfter", "rest"];
    for (const name of order.filter(name => groups[name])) {
      const g = groups[name], sorted = [...g.gaps].sort((a, b) => a - b), at = (list, q) => list[Math.min(list.length - 1, Math.floor(q * list.length))] ?? 0;
      const delays = [...g.delay].sort((a, b) => a - b), jank = g.gaps.reduce((sum, v) => sum + Math.max(0, v - 17), 0);
      out[name] = {s: +(g.ms / 1000).toFixed(1), kocka: g.gaps.length, p50: +at(sorted, .5).toFixed(1), p95: +at(sorted, .95).toFixed(1), max: +(sorted.at(-1) ?? 0).toFixed(0),
        "33+": g.gaps.filter(v => v > 33).length, "50+": g.gaps.filter(v => v > 50).length, "100+": g.gaps.filter(v => v > 100).length,
        "akadás/s": Math.round(jank / (g.ms / 1000)), "késésP95": +at(delays, .95).toFixed(0), "késésMax": +(delays.at(-1) ?? 0).toFixed(0),
        ...(shown[name] ? {"│ képkocka": shown[name].n, "állt": shown[name].stale, "fagyás": Math.round(shown[name].freeze * 16.7), kiesett: shown[name].dropped, "hiányos": shown[name].checker} : {})};
    }
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, rounds = 2, seed = 1, options = "", zoomMode = "mix"] = process.argv.slice(2);
  try {
    const out = await run(sheet, {rounds, seed, options, zoomMode});
    for (const line of out.slow ?? []) console.log("LASSÚ", line);
    delete out.slow;
    for (const [name, value] of Object.entries(out)) console.log(name.padEnd(12), typeof value === "object" ? Object.entries(value).map(([k, v]) => k + " " + String(v).padStart(5)).join("  ") : value);
  } catch (error) { console.log("HIBA:", error.stack ?? error.message); }
  process.exit(0);
}
