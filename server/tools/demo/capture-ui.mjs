// A Manual lapjainak alapanyaga: a ThinkNodes felületeiről vektoros SVG (ui-snapshot.js) és a UI-elemek helye, neve,
// leírása (Public/ui-names.json, aria-label / title) és gyorsbillentyűje (docs/hotkeys.json, ikon szerint).
// Előfeltétel: futó, tesztmódú szerver a 8888-as porton, benne a Test és a ThinkDemo projekt (make-demo.py).
// Használat (a server/ mappából): node tools/demo/capture-ui.mjs [lap1,lap2…]   → .build/manual-capture/<lap>.svg|json
import {launch, sleep, BASE} from "../../Tests/Perf/chrome.mjs";
import {mkdirSync, readFileSync, writeFileSync} from "node:fs";

const OUT = new URL("../../.build/manual-capture/", import.meta.url);
mkdirSync(OUT, {recursive: true});
const snapshot = readFileSync(new URL("./ui-snapshot.js", import.meta.url), "utf8");
const names = JSON.parse(readFileSync(new URL("../../Public/ui-names.json", import.meta.url), "utf8")).items;
const manualSpec = JSON.parse(readFileSync(new URL("./manual-spec.json", import.meta.url), "utf8"));
const notesOf = Object.fromEntries(manualSpec.pages.map(p => [p.key, p.notes]));
const hotkeys = JSON.parse(readFileSync(new URL("../../docs/hotkeys.json", import.meta.url), "utf8"));
const byIcon = {};
for (const section of hotkeys) for (const row of section.rows) if (row.icon && !byIcon[row.icon])
  byIcon[row.icon] = row.keys.map(combo => combo.join(" + ")).join(" / ");

const W = 1440, H = 900;
// Lapok: cím, a ui-names.json helye (page), és ha szerkesztő, a lap JSON-ja (a vászon az exportból).
const PAGES = {
  home: {url: "/", page: "home", title: "Főoldal"},
  sitemap: {url: "/thinkdemo/?map", page: "home", title: "Oldaltérkép"},
  editor: {url: "/test/?page=kapcsolatok", page: "editor", sheet: "test/kapcsolatok", title: "Szerkesztő"},
  "editor-select": {url: "/test/?page=kapcsolatok", page: "editor", sheet: "test/kapcsolatok", title: "Szerkesztő – kijelölés és helyi menü", select: "hub", context: true},
  "editor-panel": {url: "/test/?page=kapcsolatok", page: "editor", sheet: "test/kapcsolatok", title: "Szerkesztő – vászonbeállítások", click: ".sidebar-open"},
  log: {url: "/thinkdemo/?log#1", page: "home", title: "Log"},
  chat: {url: "/thinkdemo/?chat", page: "home", title: "Chat"},
  files: {url: "/thinkdemo/?file", page: "home", title: "Fájlok"},
  admin: {url: "/admin", page: "admin", title: "Admin"},
};
const only = process.argv[2]?.split(",");
// A képre nem kerül helyi adat: a tesztfelhasználó, a helyi felhasználók, a lomtár projektjei és a helyi útvonal semleges
// mintanévre cserélődik (a DOM szövegében, a felvétel előtt).
const REPLACE = [[/\bTester\d+\b/g, "anna"], [/\bfnd\b/g, "bence"], [/\bjenci\b/g, "csilla"], [/\blaking\b/g, "dani"],
  [/\bflexpont\b/g, "regi-vazlat"], [/\bpicsa\b/g, "proba-2"], [/\btorles-proba\b/g, "archiv-2025"],
  [/\/Users\/\S*\/projects/g, "/var/lib/thinknodes/Projects"]];
const MASK = `((rules) => {
  const fix = s => rules.reduce((v, [re, to]) => v.replace(new RegExp(re, "g"), to), s);
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  for (let t = walker.nextNode(); t; t = walker.nextNode()) { const v = fix(t.textContent); if (v !== t.textContent) t.textContent = v; }
  for (const el of document.querySelectorAll("[aria-label], [title]")) for (const a of ["aria-label", "title"]) {
    const v = el.getAttribute(a); if (v && fix(v) !== v) el.setAttribute(a, fix(v));
  }
})(${JSON.stringify(REPLACE.map(([re, to]) => [re.source, to]))})`;

const COLLECT = `((page, W, H) => {
  const out = [], seen = [];
  const visible = el => { const cs = getComputedStyle(el); { const d = el.parentElement?.closest("details:not([open])"); if (d && !d.querySelector(":scope > summary")?.contains(el)) return null; } if (cs.display === "none" || cs.visibility === "hidden" || +cs.opacity < 0.1) return null;
    const r = el.getBoundingClientRect(); if (r.width < 4 || r.height < 4 || r.right < 0 || r.bottom < 0 || r.left > W || r.top > H) return null;
    if (r.width * r.height > W * H * 0.2) return null; return r; };
  const icon = el => { const u = el.querySelector?.("use"); const h = u?.getAttribute("href") || ""; return h.includes("#") ? h.split("#")[1] : null; };
  const add = (el, name, desc) => {
    const r = visible(el); if (!r) return;
    const key = [r.left, r.top, r.width, r.height].map(Math.round).join(",");
    if (seen.includes(key)) return; seen.push(key);
    out.push({name, desc: desc || "", icon: icon(el), x: r.left, y: r.top, w: r.width, h: r.height});
  };
  for (const item of NAMES) {
    if (item.page !== "all" && item.page !== page) continue;
    let els = []; try { els = [...document.querySelectorAll(item.selector)].slice(0, 3); } catch {}
    for (const el of els) add(el, item.name.split(" › ").at(-1), item.description);
  }
  for (const el of document.querySelectorAll("button, a[href], [role=button], input, select, summary")) {
    const label = (el.getAttribute("aria-label") || el.getAttribute("title") || "").trim();
    if (label && label.length < 60) add(el, label, "");
  }
  return out;
})`;

// A Manual dobozainak horgonyai (manual-spec.json): látható szöveg (a legbelső egyező elem) vagy CSS-választó helye.
const REFS = `((refs, W, H) => {
  const vis = el => { const d = el.parentElement?.closest("details:not([open])"); if (d && !d.querySelector(":scope > summary")?.contains(el)) return null; const r = el.getBoundingClientRect();
    if (r.width < 2 || r.height < 2 || r.right < 0 || r.bottom < 0 || r.left > W || r.top > H) return null; return r; };
  const starts = (el, t) => !el.closest("svg, script, style") && el.textContent.trim().startsWith(t);
  return refs.map(ref => {
    let els = [];
    if (ref.sel) { try { els = [...document.querySelectorAll(ref.sel)]; } catch {} }
    else if (ref.text) els = [...document.querySelectorAll("body *")].filter(el => starts(el, ref.text) && ![...el.children].some(c => starts(c, ref.text)));
    else return null;
    const r = els.map(vis).filter(Boolean)[ref.i || 0];
    return r ? {x: r.left, y: r.top, w: r.width, h: r.height} : null;
  });
})`;

const chrome = await launch({width: W, height: H + 120});
const {send, js} = chrome;
try {
  await send("Emulation.setDeviceMetricsOverride", {width: W, height: H, deviceScaleFactor: 1, mobile: false});
  await send("Emulation.setEmulatedMedia", {features: [{name: "prefers-color-scheme", value: "light"}, {name: "prefers-reduced-motion", value: "reduce"}]});
  for (const [key, spec] of Object.entries(PAGES)) {
    if (only && !only.includes(key)) continue;
    // A bélyegképeket a szerver az első kéréskor készíti: előre lekérjük őket, hogy a felvételen ne legyen üres kártya.
    if (!spec.sheet) {
      const html = await (await fetch(BASE + spec.url)).text();
      for (const [, src] of html.matchAll(/src="(\/api\/(?:thumbnail|project-picture)[^"]+)"/g))
        await fetch(BASE + src.replaceAll("&amp;", "&")).catch(() => null);
    }
    await chrome.open(BASE + spec.url, spec.sheet ? "document.querySelectorAll('[data-node]').length" : "document.readyState === 'complete'");
    await sleep(spec.sheet ? 3500 : 1500);
    let canvasExport = null, nodes = null;
    if (spec.sheet) {
      canvasExport = await (await fetch(BASE + "/export/svg/" + spec.sheet + "?mode=light")).text();
      const doc = await js(`fetch("/api/sheet/${spec.sheet}").then(r => r.ok ? r.json() : null).catch(() => null)`);
      const sheet = doc?.nodes ? doc : JSON.parse(readFileSync(new URL("../../../projects/" + spec.sheet + ".thnode", import.meta.url), "utf8"));
      nodes = sheet.nodes.filter(nd => nd.type === "box" && !nd.parent).map(nd => ({id: nd.id, x: nd.pos.x, y: nd.pos.y}));
    }
    if (spec.select) {
      const at = await js(`(() => { const e = document.querySelector('[data-node="${spec.select}"]'); const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()`);
      for (const type of ["mousePressed", "mouseReleased"]) await send("Input.dispatchMouseEvent", {type, x: at[0], y: at[1], button: "left", buttons: type === "mousePressed" ? 1 : 0, clickCount: 1});
      await sleep(1200);
      if (spec.context) {
        const x = at[0] + 30, y = at[1] + 10;
        for (const type of ["mousePressed", "mouseReleased"]) await send("Input.dispatchMouseEvent", {type, x, y, button: "right", buttons: type === "mousePressed" ? 2 : 0, clickCount: 1});
        await sleep(1200);
      }
    }
    if (spec.click) {
      const at = await js(`(() => { const e = document.querySelector(${JSON.stringify(spec.click)}); if (!e) return null; const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()`);
      if (at) for (const type of ["mousePressed", "mouseReleased"]) await send("Input.dispatchMouseEvent", {type, x: at[0], y: at[1], button: "left", buttons: type === "mousePressed" ? 1 : 0, clickCount: 1});
      await sleep(1500);
    }
    // A fejlesztői jelzés (debug build) nem kerül a képre.
    await js(`for (const el of document.querySelectorAll("body *")) { const cs = getComputedStyle(el); if (cs.position === "fixed" && /^debug build/i.test(el.textContent.trim())) el.style.display = "none"; }`);
    await js(MASK);
    const shot = await js(`(${snapshot.trim().replace(/;\s*$/, "")})(${JSON.stringify({canvasExport, nodes})})`);
    const marks = await js(`${COLLECT.replace("NAMES", JSON.stringify(names))}(${JSON.stringify(spec.page)}, ${W}, ${H})`);
    for (const m of marks) if (m.icon && byIcon[m.icon]) m.keys = byIcon[m.icon];
    const notes = notesOf[key] || [];
    const found = await js(`${REFS}(${JSON.stringify(notes.map(n => n.ref))}, ${W}, ${H})`);
    const anchors = notes.map((n, i) => {
      if (n.ref.pt) return {x: n.ref.pt[0], y: n.ref.pt[1], w: 0, h: 0};
      if (n.ref.rect) return {x: n.ref.rect[0], y: n.ref.rect[1], w: n.ref.rect[2], h: n.ref.rect[3]};
      if (n.ref.mark) { const m = marks.filter(m => m.name === n.ref.mark)[n.ref.i || 0]; return m ? {x: m.x, y: m.y, w: m.w, h: m.h} : null; }
      return found[i];
    });
    anchors.forEach((a, i) => { if (!a) console.log("  hiányzó horgony:", key, JSON.stringify(notes[i].ref)); });
    writeFileSync(new URL(key + ".svg", OUT), shot.svg);
    writeFileSync(new URL(key + ".json", OUT), JSON.stringify({key, title: spec.title, url: spec.url, width: shot.width, height: shot.height,
      anchors: Object.fromEntries(notes.map((n, i) => [JSON.stringify(n.ref), anchors[i]])), marks}, null, 1));
    console.log(key, Math.round(shot.svg.length / 1024) + " KB", marks.length + " jelölés");
  }
} finally {
  await chrome.close();
}
