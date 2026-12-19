// Valódi Google Chrome vezérlése CDP-n (teszt ág): külön, ideiglenes profillal indított példány (a felhasználó Chrome-ját
// és profilját nem érinti), valódi GPU-val; a takart ablak sem fojtódik vissza. CPU-mérés a példány folyamatfáján.
import {spawn, execFileSync} from "node:child_process";
import {mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from "node:fs";
import {pathToFileURL} from "node:url";
import {tmpdir} from "node:os";
import {join} from "node:path";

export const CHROME = process.env.TN_CHROME ?? "/Applications/Downloaded/Google Chrome.app/Contents/MacOS/Google Chrome";
export const sleep = ms => new Promise(r => setTimeout(r, ms));

export async function launch({width = 1600, height = 1000} = {}) {
  // Egyszerre egy próbaböngésző: ha egy korábbi futásból maradt példány (tn-chrome- profillal), nem indul új – a
  // bennragadt példányok a gépet túlterhelik és a méréseket elrontják. Ugyanazon a szkripten belül több példány (két
  // résztvevős próbák) indulhat; más esetben TN_MULTI=1 engedi.
  if (!launch.count && !process.env.TN_MULTI) {
    let running = "";
    try { running = execFileSync("pgrep", ["-f", "tn-chrome-"], {encoding: "utf8"}).trim(); } catch {}   // nincs találat: kilépési kód 1
    if (running) throw new Error("Már fut próba-Chrome (" + running.split("\n").length + " folyamat): előbb állítsd le (pkill -f tn-chrome-).");
  }
  const profile = mkdtempSync(join(tmpdir(), "tn-chrome-"));
  // TN_MIN_FONT=N: a böngésző „legkisebb betűméret” beállítása (Safari: Haladó → „Soha ne használjon N-nél kisebb betűt”).
  if (process.env.TN_MIN_FONT) {
    mkdirSync(join(profile, "Default"), {recursive: true});
    writeFileSync(join(profile, "Default", "Preferences"), JSON.stringify({webkit: {webprefs: {minimum_font_size: Number(process.env.TN_MIN_FONT), minimum_logical_font_size: Number(process.env.TN_MIN_FONT)}}}));
  }
  // Folyamatonként több példány is indulhat: mindegyik saját vezérlőportot kap.
  const port = 9300 + ((process.pid + (launch.count = (launch.count ?? 0) + 1) * 37) % 600);
  const proc = spawn(CHROME, ["--remote-debugging-port=" + port, "--user-data-dir=" + profile, "--no-first-run", "--no-default-browser-check",
    "--disable-backgrounding-occluded-windows", "--disable-renderer-backgrounding", "--disable-background-timer-throttling",
    "--window-position=40,40", "--window-size=" + width + "," + height,
    // További kapcsolók (pl. a fej nélküli Chromiumhoz: TN_CHROME=…/chrome-headless-shell TN_CHROME_ARGS="--force-device-scale-factor=2").
    ...(process.env.TN_CHROME_ARGS ?? "").split(" ").filter(Boolean), "about:blank"], {stdio: "ignore"});
  // Ha a szkript a lezárás (`close`) előtt lép ki – kivétel, megszakítás, vagy a kimenet levágása (`| head`: a lezárt
  // csatornára írva a Node kilép) –, a Chrome nem maradhat futva: a kilépéskor mindig leáll.
  // A kijelző maradjon ébren a futás alatt (macOS): alvó kijelzőnél a képkockák üteme nem a kijelzőé (a rAF több száz
  // képkocka / mp-cel futhat), a mérés nem hiteles. A gépnél mérés közben senki nem ül: 10 perc után elaludna.
  let awake = null;
  if (process.platform === "darwin") { try { awake = spawn("/usr/bin/caffeinate", ["-d", "-u", "-w", String(proc.pid)], {stdio: "ignore"}); awake.on("error", () => {}); } catch {} }
  const reap = () => { try { proc.kill("SIGKILL"); } catch {} try { awake?.kill(); } catch {} };
  process.once("exit", reap);
  for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"]) process.once(signal, () => { reap(); process.exit(1); });
  if (!launch.guarded) { launch.guarded = true; process.stdout.on("error", () => process.exit(1)); }
  let target;
  // Az első indítás (hideg gép, friss profil) fél percnél is tovább tarthat; ha a vezérlőkapu nem áll fel, a példány leáll.
  for (let i = 0; i < 240 && !target; i++) { await sleep(250); try { target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === "page"); } catch {} }
  if (!target) { proc.kill(); rmSync(profile, {recursive: true, force: true}); throw new Error("A Chrome vezérlőkapuja nem érhető el (" + CHROME + ")."); }
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise(r => ws.addEventListener("open", r));
  let seq = 0; const waiting = new Map(), listeners = [];
  ws.addEventListener("message", e => {
    const m = JSON.parse(e.data);
    if (m.id && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); }
    else if (m.method) listeners.forEach(fn => fn(m));
  });
  const send = (method, params = {}) => new Promise(r => { const id = ++seq; waiting.set(id, r); ws.send(JSON.stringify({id, method, params})); });
  const js = async code => {
    const m = await send("Runtime.evaluate", {expression: code, returnByValue: true, awaitPromise: true});
    if (m.result?.exceptionDetails) throw new Error(m.result.exceptionDetails.exception?.description ?? JSON.stringify(m.result.exceptionDetails));
    return m.result?.result?.value;
  };
  await send("Page.enable");
  // A CSP alapból érvényben marad (a .web kép és az élő ablak így ugyanúgy töltődik, mint a valódi böngészőben; kikapcsolt
  // CSP-vel az élő ablak hibára fut, a kép külső betűi eltérhetnek). A szerkesztő saját CSP-je csak `frame-ancestors`, a
  // próbák szkriptjeit nem korlátozza. `TN_NOCSP=1`: a CSP kikapcsolva (régi viselkedés).
  await send("Page.setBypassCSP", {enabled: !!process.env.TN_NOCSP});
  // A példány folyamatai: a gyökér és minden leszármazottja; típus a parancssor --type= kapcsolójából.
  const tree = () => {
    const rows = execFileSync("ps", ["-axo", "pid=,ppid=,rss=,time=,command="], {encoding: "utf8", maxBuffer: 1 << 25}).split("\n")
      .map(line => line.trim().match(/^(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s+(.*)$/)).filter(Boolean)
      .map(([, pid, ppid, rss, time, command]) => ({pid: +pid, ppid: +ppid, rss: +rss, time, command}));
    const ids = new Set([proc.pid]);
    for (let changed = true; changed;) { changed = false; for (const r of rows) if (!ids.has(r.pid) && ids.has(r.ppid)) { ids.add(r.pid); changed = true; } }
    return rows.filter(r => ids.has(r.pid)).map(r => ({...r,
      type: (r.command.match(/--type=([a-z-]+)/) ?? [, "böngésző"])[1] + (/--utility-sub-type=[\w.]*network/i.test(r.command) ? ":net" : "")}));
  };
  const cpu = () => {
    const by = {};
    for (const r of tree()) {
      const parts = r.time.replace("-", ":").split(":").map(Number);
      const seconds = parts.at(-1) + 60 * parts.at(-2) + (parts.length > 2 ? 3600 * parts.at(-3) : 0);
      by[r.type] = (by[r.type] ?? 0) + seconds;
    }
    return by;
  };
  // A címben a JSON-jelek (`?tnPerf={"…":…}`) kódolva mennek: a Chrome a kapcsos zárójelet nyersen hagyná, azt pedig a
  // szerver nem értelmezi (a szerkesztő helyett a főoldal jönne).
  const open = async (url, ready = "document.querySelectorAll('[data-node]').length") => {
    await send("Page.navigate", {url: url.replace(/[{}"<>|\\^` ]/g, encodeURIComponent)});
    for (let i = 0; i < 60; i++) { await sleep(500); try { if (await js(ready)) break; } catch {} }
  };
  // A leálló Chrome még írhat a profilba: a törlés néhányszor újrapróbálkozik, és a hibája nem takarja el a mérés eredményét.
  // Előbb üres lapra lép: a szerkesztő így szabályosan kilép a közös szerkesztésből. Hirtelen leállítva a jelenléte (és a
  // kijelölt doboza foglaltsága) még másodpercekig megmarad, és a következő futás nem tudja kijelölni ugyanazt a dobozt.
  const close = async () => { try { await Promise.race([send("Page.navigate", {url: "about:blank"}), sleep(2000)]); await sleep(400); } catch {} try { ws.close(); } catch {} proc.kill(); await sleep(500); try { rmSync(profile, {recursive: true, force: true, maxRetries: 8, retryDelay: 250}); } catch {} };
  return {send, js, cpu, tree, open, close, listeners};
}

// CPU-százalék folyamattípusonként `seconds` alatt.
export async function measure(chrome, seconds) {
  const a = chrome.cpu(), t0 = Date.now();
  await sleep(seconds * 1000);
  const b = chrome.cpu(), dt = (Date.now() - t0) / 1000;
  const per = Object.fromEntries(Object.keys(b).map(k => [k, (b[k] - (a[k] ?? 0)) / dt * 100]));
  return {total: Object.values(per).reduce((s, v) => s + v, 0), per};
}

// --- Közös segédek a forgatókönyvekhez (chrome-zoom / drag / table / type / load, bench-all) ---

export const BASE = process.env.TN_BASE ?? "http://localhost:8888";
// Közvetlenül indították-e a modult (nem importálták): `if (isMain(import.meta)) …`.
export const isMain = meta => !!process.argv[1] && pathToFileURL(process.argv[1]).href === meta.url;
const recorderSource = readFileSync(new URL("./recorder.js", import.meta.url), "utf8");
// A lap szerkesztőjének címe (docs/url-plan.md): a `/open` a lap útvonalából (`projekt/mappa` vagy `projekt/mappa/lap`) a
// mappa vagy a lap címére irányít; a `query` (pl. `?tnPerf=…` vagy `&bench=…`) kulcsai az átirányítás után is megmaradnak.
export const editorURL = (sheet, query = "", base = BASE) =>
  base + "/open?path=" + sheet.split("/").map(encodeURIComponent).join("/") + (query ? "&" + query.replace(/^[?&]/, "") : "");
// A lap szerkesztője a rögzítővel (`__perf`), `settle` ms nyugalommal.
export async function openEditor(chrome, sheet, query = "", settle = 4000) {
  await chrome.open(editorURL(sheet, query));
  await chrome.js(recorderSource + "; 1");
  await sleep(settle);
}

// Valódi bemenet CDP-n: egér (bal / jobb gomb, módosítók), görgő, billentyű, szövegbevitel.
const MODIFIERS = {alt: 1, ctrl: 2, meta: 4, shift: 8};
const KEYS = {Alt: ["AltLeft", 18], Control: ["ControlLeft", 17], Shift: ["ShiftLeft", 16], Escape: ["Escape", 27], Enter: ["Enter", 13], Backspace: ["Backspace", 8],
  ArrowLeft: ["ArrowLeft", 37], ArrowUp: ["ArrowUp", 38], ArrowRight: ["ArrowRight", 39], ArrowDown: ["ArrowDown", 40]};
export function input(chrome) {
  const {send} = chrome;
  let held = 0;
  const mouse = (type, x, y, buttons = 0, button = "left", extra = {}) => send("Input.dispatchMouseEvent", {type, x: Math.round(x), y: Math.round(y),
    button: (type === "mouseMoved" || type === "mouseWheel") && !buttons ? "none" : button, buttons, modifiers: held,
    clickCount: type === "mouseMoved" || type === "mouseWheel" ? 0 : 1, ...extra});
  const api = {
    mouse,
    move: (x, y) => mouse("mouseMoved", x, y),
    async click(x, y, {count = 1, hold = 40} = {}) {
      await mouse("mouseMoved", x, y);
      for (let i = 1; i <= count; i++) {
        await mouse("mousePressed", x, y, 1, "left", {clickCount: i}); await sleep(hold);
        await mouse("mouseReleased", x, y, 0, "left", {clickCount: i}); if (i < count) await sleep(60);
      }
    },
    // Húzás a pontokon át, szakaszonként `steps` lépésben (16 ms-onként egy esemény); `button`: "left" | "right".
    async drag(points, steps, {hold = 120, button = "left", release = 60} = {}) {
      const buttons = button === "right" ? 2 : 1;
      await mouse("mouseMoved", ...points[0]); await mouse("mousePressed", ...points[0], buttons, button); await sleep(hold);
      for (let k = 1; k < points.length; k++) {
        const [x0, y0] = points[k - 1], [x1, y1] = points[k];
        for (let i = 1; i <= steps; i++) { await mouse("mouseMoved", x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps, buttons, button); await sleep(16); }
      }
      await sleep(release); await mouse("mouseReleased", ...points.at(-1), 0, button);
    },
    wheel: (x, y, deltaY) => mouse("mouseWheel", x, y, 0, "none", {deltaX: 0, deltaY}),
    // Módosító (Alt, Control, Shift) lenyomása / felengedése: valódi billentyűesemény, és a további egéreseményekre is érvényes.
    async down(name) { held |= MODIFIERS[name === "Control" ? "ctrl" : name.toLowerCase()] ?? 0; const [code, vk] = KEYS[name]; await send("Input.dispatchKeyEvent", {type: "rawKeyDown", key: name, code, windowsVirtualKeyCode: vk, modifiers: held}); },
    async up(name) { held &= ~(MODIFIERS[name === "Control" ? "ctrl" : name.toLowerCase()] ?? 0); const [code, vk] = KEYS[name]; await send("Input.dispatchKeyEvent", {type: "keyUp", key: name, code, windowsVirtualKeyCode: vk, modifiers: held}); },
    // Egy billentyű: betű / számjegy (szöveget is beír) vagy nevesített (Escape, Enter); `modifiers`: pl. ["ctrl"].
    async key(key, modifiers = []) {
      const bits = modifiers.reduce((sum, name) => sum | MODIFIERS[name], held);
      const named = KEYS[key], text = !named && !(bits & 6) ? key : undefined;
      const common = {key, code: named?.[0] ?? (/^[a-z]$/i.test(key) ? "Key" + key.toUpperCase() : key === " " ? "Space" : ""), windowsVirtualKeyCode: named?.[1] ?? (/^[a-z0-9 ]$/i.test(key) ? key.toUpperCase().charCodeAt(0) : 0), modifiers: bits};   // az írásjel kódja különben más billentyűé (pl. `.` = Delete)
      await send("Input.dispatchKeyEvent", {type: text ? "keyDown" : "rawKeyDown", ...common, ...(text ? {text, unmodifiedText: text} : {})});
      await send("Input.dispatchKeyEvent", {type: "keyUp", ...common});
    },
  };
  return api;
}

// A nézet nagyítása `target` értékre valódi görgőeseményekkel az (x, y) képernyőpont körül: a pont alatti tartalom helyben
// marad (d3-zoom: k · 2^(−deltaY · 0,002)). Így egy távoli doboz a teljes nézetből ráközelítve a mutató alá kerül.
export async function zoomAt(chrome, io, x, y, target = 1) {
  for (let i = 0; i < 14; i++) {
    const k = (await chrome.js("__perf.view()")).k;
    if (Math.abs(k - target) < .005 * target) return k;
    const total = Math.log2(k / target) / .002, steps = Math.max(1, Math.ceil(Math.abs(total) / 120));
    for (let s = 0; s < steps; s++) { await io.wheel(x, y, total / steps); await sleep(30); }
    await sleep(700);
  }
  return (await chrome.js("__perf.view()")).k;
}
// Ráközelítés egy dobozra azonosító szerint (a teljes nézetből, ahol látszik). Eredmény: a doboz új képernyőhelye.
export async function focusNode(chrome, io, id, target = 1) {
  const at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  if (!at) return null;
  await zoomAt(chrome, io, at.x, at.y, target);
  await sleep(600);
  return chrome.js(`__perf.node(${JSON.stringify(id)})`);
}

// Rögzített szakasz: képkockaidők (és kérésre a lenyomás → képkocka késés) a `run` alatt, utána `settle` ms nyugalommal.
export async function recorded(chrome, run, {settle = 500, latency} = {}) {
  await chrome.js("__perf.start(), window.__lat = " + (latency ? "__perf.latencies(" + JSON.stringify(latency) + ")" : "null") + ", 1");
  await run();
  await sleep(settle);
  const frames = await chrome.js("__perf.stop()");
  if (latency) frames.latency = await chrome.js("window.__lat.stop()");
  return frames;
}
// Egy rögzített szakasz lapos mutatói `előtag.név` kulcsokkal (bench-all, compare).
// `latency`: a rögzített késések mediánja és maximuma; `ends`: egyetlen húzásnál a lenyomás (indulás) és a felengedés
// (elengedés) késése külön; `tail`: a jelölő utáni leghosszabb képkocka.
export function metrics(prefix, r, {latency = false, ends = false, tail} = {}) {
  if (!r || r.skipped) return {[prefix + ".skipped"]: r?.skipped ?? "nincs eredmény"};
  const out = {[prefix + ".fps"]: r.fps, [prefix + ".max"]: r.max, [prefix + ".p95"]: r.p95, [prefix + ".over25"]: r.over25, [prefix + ".over50"]: r.over50};
  if (latency && r.latency?.length) { const sorted = [...r.latency].sort((a, b) => a - b); out[prefix + ".latency"] = sorted[Math.floor(sorted.length / 2)]; out[prefix + ".latencyMax"] = sorted.at(-1); }
  if (ends && r.latency?.length) { out[prefix + ".press"] = r.latency[0]; if (r.latency.length > 1) out[prefix + ".release"] = r.latency.at(-1); }
  if (tail && r.tail?.[tail]) out[prefix + "." + tail + "Max"] = r.tail[tail].max;
  return out;
}

// A példány memóriája folyamattípusonként (MB, a `ps` rezidens mérete).
export function memory(chrome) {
  const tree = chrome.tree();
  const by = {};
  for (const r of tree) by[r.type] = (by[r.type] ?? 0) + r.rss / 1024;
  return Object.fromEntries(Object.entries(by).map(([k, v]) => [k, Math.round(v)]));
}
// A mérés környezete: böngészőverzió, ablak, képpontarány.
export async function environment(chrome) {
  const version = (await chrome.send("Browser.getVersion")).result ?? {};
  const page = await chrome.js("({width: innerWidth, height: innerHeight, dpr: devicePixelRatio, screen: [screen.width, screen.height]})");
  return {browser: version.product, userAgent: version.userAgent, ...page};
}
