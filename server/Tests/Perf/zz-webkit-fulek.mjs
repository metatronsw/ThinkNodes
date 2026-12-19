// Fej nélküli WebKit (a Safari motorja; Playwright 1.48 WebKit 18, ~/X-Code/RunTime/WebKit) – fejlesztői próba, 2026-12-19.
// Ugyanaz, mint a zz-tabla-fulek.mjs (Chrome) és a zz-doboz-alt.mjs, ablak nélkül, a fókusz elvétele nélkül:
//   állapotok: a fülsáv képe nyugalmi, kijelölt, szerkesztett állapotban (összevetve), fülváltás, kattintás a nem kijelölt
//   doboz fülére, fül húzása (és visszavonás), hivatkozás másik munkalapra képletírás közben (és visszavonás), Alt + sarok a
//   táblázaton és a sima dobozon (és visszavonás).
// Használat: PLAYWRIGHT_BROWSERS_PATH=~/X-Code/RunTime/WebKit/browsers node Tests/Perf/zz-webkit-fulek.mjs KIMENET [lap] [doboz] [sima doboz]
// (tesztmódú szerverrel a 8888-on). TN_ONLY: a részek vesszővel (alap: mind).
import {createRequire} from "node:module";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";
import {decode, compare} from "./png-compare.mjs";

const require = createRequire(process.env.HOME + "/X-Code/RunTime/WebKit/package.json");
const {webkit} = require("playwright-core");
const out = process.argv[2] ?? "/tmp/tn-webkit", sheet = process.argv[3] ?? "test/munkalapok/munkalapok";
const id = process.argv[4] ?? "t-negyed", box = process.argv[5] ?? "n-egy";
const only = (process.env.TN_ONLY ?? "states,switch,restclick,dragtab,formula,scale,plain").split(",");
mkdirSync(out, {recursive: true});
const sleep = ms => new Promise(r => setTimeout(r, ms));
const recorder = readFileSync(new URL("./recorder.js", import.meta.url), "utf8");

const browser = await webkit.launch({headless: true});
const page = await browser.newPage({viewport: {width: 1500, height: 950}, deviceScaleFactor: 2});
const js = (fn, arg) => page.evaluate(fn, arg);
const results = [];
const report = (label, ok, detail = "") => { results.push({label, ok}); console.log((ok ? "✔ " : "✘ ") + label + (detail ? " – " + detail : "")); };
try {
  await page.goto("http://localhost:8888/open?path=" + sheet.split("/").map(encodeURIComponent).join("/"));
  await page.waitForSelector("[data-node]", {timeout: 20000});
  await sleep(2500);
  await page.evaluate(recorder + "; 1");
  const node = name => js(n => __perf.node(n), name);
  const area = () => js(() => __perf.area());
  // Ráközelítés 1-es nagyításra és a doboz a vászon közepére (görgő, jobb gombos pásztázás).
  async function focus(name) {
    for (let i = 0; i < 12; i++) {
      const k = (await js(() => __perf.view())).k, at = await node(name);
      if (Math.abs(k - 1) < .005) break;
      await page.mouse.move(at.x, at.y);
      await page.mouse.wheel(0, Math.log2(k) / .002 / 3);
      await sleep(400);
    }
    // Pásztázás lépésenként (legfeljebb 500 × 350), mindig üres vászonpontból: a távoli doboz is a közepére kerül.
    for (let step = 0; step < 12; step++) {
      const at = await node(name), a = await area();
      const dx = a.cx - at.x, dy = a.cy - at.y;
      if (Math.abs(dx) < 30 && Math.abs(dy) < 30) break;
      const p = await js(() => __perf.emptyPoint());
      if (!p) break;
      const mx = Math.max(-500, Math.min(500, dx)), my = Math.max(-350, Math.min(350, dy));
      await page.mouse.move(p.x, p.y); await page.mouse.down({button: "right"});
      for (let i = 1; i <= 10; i++) { await page.mouse.move(p.x + mx * i / 10, p.y + my * i / 10); await sleep(16); }
      await page.mouse.up({button: "right"}); await sleep(500);
    }
    return node(name);
  }
  const deselect = async at => { await page.mouse.click(at.x + at.w / 2 + 220, at.y + at.h / 2 + 160); await sleep(1500); };
  const select = async at => {
    await page.mouse.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1200);
    for (let i = 0; i < 40 && await js(n => !!document.querySelector('[data-node-part="' + n + '"] .node-rest-handover'), id); i++) await sleep(200);
    await sleep(300);
  };
  const tabs = () => js(n => [...(document.querySelector('[data-node-part="' + n + '"] .sheet-tabs')?.querySelectorAll('.sheet-tab') ?? [])].map(t => {
    const b = t.getBoundingClientRect(); return {name: t.title, active: t.classList.contains("active"), x: +b.left.toFixed(2), w: +b.width.toFixed(2), cx: b.left + b.width / 2, cy: b.top + b.height / 2};
  }), id);
  // Képkivágás a látható területen belül.
  const inside = clip => { const x = Math.max(0, clip.x), y = Math.max(0, clip.y);
    return {x, y, width: Math.max(1, Math.min(1500, clip.x + clip.width) - x), height: Math.max(1, Math.min(950, clip.y + clip.height) - y)}; };
  // A fülsáv képe a doboz keretén belül (a kijelölés kerete nem számít): az alsó 34 képpont (2× képpontaránnyal).
  const band = async (name, at) => {
    const clip = inside({x: at.x - at.w / 2 + 4, y: at.y + at.h / 2 - 36, width: Math.min(at.w - 8, 440), height: 32});
    const file = out + "/" + name + "-fulek.png";
    await page.screenshot({path: file, clip});
    return decode(readFileSync(file));
  };

  let at = await focus(id);
  await deselect(at);
  at = await node(id);

  if (only.includes("states")) {
    const rest = await band("1-nyugalmi", at);
    await select(at);
    const selected = await band("2-kijelolt", at), live = await tabs();
    await page.mouse.dblclick(at.x - at.w / 4, at.y - at.h / 4); await sleep(1500);
    const edited = await band("3-szerkesztett", at), editTabs = await tabs();
    await page.keyboard.press("Escape"); await sleep(300); await page.keyboard.press("Escape"); await sleep(300);
    await deselect(at);
    const back = await band("4-nyugalmi-vissza", at);
    const c1 = compare(rest, selected, 8), c2 = compare(rest, edited, 8), c3 = compare(rest, back, 8);
    console.log("fülsáv eltérés – kijelölt:", JSON.stringify(c1), "szerkesztett:", JSON.stringify(c2), "vissza:", JSON.stringify(c3));
    report("fülsáv: nyugalmi ↔ kijelölt (eltolás nélkül, < 3%)", c1.shift[0] === 0 && c1.shift[1] === 0 && c1.differing < 3);
    report("fülsáv: nyugalmi ↔ szerkesztett (legfeljebb 1 képpont eltolás, < 6%)", Math.abs(c2.shift[0]) <= 1 && Math.abs(c2.shift[1]) <= 1 && c2.left < 6);
    report("fülek helye kijelölt és szerkesztett állapotban azonos", JSON.stringify(live.map(t => [t.x, t.w])) === JSON.stringify(editTabs.map(t => [t.x, t.w])));
  }
  if (only.includes("switch")) {
    await select(at);
    const before = await tabs(), other = before.find(t => !t.active), original = before.find(t => t.active);
    await page.mouse.click(other.cx, other.cy); await sleep(1200);
    const after = await tabs();
    report("fülváltás: egyik fül sem mozdul", after.every((t, i) => Math.abs(t.x - before[i].x) < .01 && Math.abs(t.w - before[i].w) < .01));
    report("fülváltás: a kattintott fül aktív", after.find(t => t.active)?.name === other.name);
    const back = after.find(t => t.name === original.name);
    await page.mouse.click(back.cx, back.cy); await sleep(1000);
    await deselect(at);
  }
  if (only.includes("restclick")) {
    await select(at);
    const before = await tabs(), other = before.find(t => !t.active), original = before.find(t => t.active);
    await deselect(at);
    const resting = await js(n => !!document.querySelector('[data-node-part="' + n + '"] img.node-rest'), id);
    await page.mouse.click(other.cx, other.cy); await sleep(1800);
    const after = await tabs();
    report("nem kijelölt doboz: egy kattintás a fülre vált" + (resting ? "" : " (nem nyugalmi képen indult!)"), after.find(t => t.active)?.name === other.name);
    const back = after.find(t => t.name === original.name);
    await page.mouse.click(back.cx, back.cy); await sleep(1000);
    await deselect(at);
  }
  if (only.includes("dragtab")) {
    await select(at);
    const before = await tabs();
    const from = [before[0].cx, before[0].cy], to = [before[2].x + before[2].w * .75, before[2].cy];
    await page.mouse.move(...from); await page.mouse.down();
    for (let i = 1; i <= 12; i++) { await page.mouse.move(from[0] + (to[0] - from[0]) * i / 12, from[1]); await sleep(16); }
    await page.mouse.up(); await sleep(1500);
    const after = (await tabs()).map(t => t.name);
    const expected = [before[1].name, before[2].name, before[0].name, ...before.slice(3).map(t => t.name)];
    report("fül húzása: a harmadik helyre kerül", JSON.stringify(after) === JSON.stringify(expected), JSON.stringify(after));
    await page.keyboard.press("Meta+z"); await sleep(1200);
    report("fül húzása: visszavonható", JSON.stringify((await tabs()).map(t => t.name)) === JSON.stringify(before.map(t => t.name)));
    await page.keyboard.press("Escape"); await sleep(300); await page.keyboard.press("Escape"); await sleep(300);
    await deselect(at);
  }
  if (only.includes("formula")) {
    await select(at);
    const cell = await js(n => { const td = document.querySelector('[data-node-part="' + n + '"] table.tn-table tr:nth-child(3) td:nth-child(3)'); const b = td.getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]; }, id);
    await page.mouse.dblclick(...cell); await sleep(800);
    await page.keyboard.press("Escape"); await sleep(300);
    await page.keyboard.type("=SUM(", {delay: 40}); await sleep(300);
    const home = await js(n => document.querySelector('[data-node-part="' + n + '"] .tn-name')?.textContent, id);
    const other = (await tabs()).find(t => !t.active);
    await page.mouse.click(other.cx, other.cy); await sleep(1000);
    const bar = await js(n => [document.querySelector('[data-node-part="' + n + '"] .tn-name')?.textContent, document.querySelector('[data-node-part="' + n + '"] .tn-formula')?.value], id);
    report("képletírás közben fülváltás: a vázlat megmarad, a név a kiinduló cella", bar[1] === "=SUM(" && bar[0]?.endsWith("!" + home), JSON.stringify(bar));
    const target = await js(n => { const td = document.querySelector('[data-node-part="' + n + '"] table.tn-table tr:nth-child(2) td:nth-child(2)'); const b = td.getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]; }, id);
    await page.mouse.click(...target); await sleep(600);
    const formula = await js(n => document.querySelector('[data-node-part="' + n + '"] .tn-formula')?.value, id);
    report("hivatkozás munkalap-előtaggal", formula === "=SUM(" + (/^[\p{L}_][\p{L}\p{N}_.]*$/u.test(other.name) ? other.name : "'" + other.name + "'") + "!B2", formula);
    await page.keyboard.press("Enter"); await sleep(1200);
    const done = await js(n => [document.querySelector('[data-node-part="' + n + '"] .sheet-tab.active')?.title, document.querySelector('[data-node-part="' + n + '"] .tn-name')?.textContent], id);
    report("Enter: vissza a kiinduló munkalapra", done[0] !== other.name, JSON.stringify(done));
    await page.keyboard.press("Meta+z"); await sleep(1000);
    await page.keyboard.press("Escape"); await sleep(300); await page.keyboard.press("Escape"); await sleep(300);
    await deselect(at);
  }
  // Alt + sarok: arányos nagyítás, elengedés, visszavonás (`name`: a doboz).
  async function altScale(name, dx, dy, label) {
    let b = await focus(name);
    await deselect(b);
    b = await node(name);
    await page.mouse.click(b.x - b.w / 2 + 6, b.y); await sleep(1000);
    const start = await node(name), corner = [start.x + start.w / 2 - 2, start.top + start.h - 2];
    await page.mouse.move(corner[0] - 6, corner[1] - 6); await sleep(200); await page.mouse.move(...corner); await sleep(300);
    await page.keyboard.down("Alt"); await sleep(150);
    await page.mouse.down(); await sleep(150);
    for (let i = 1; i <= 16; i++) { await page.mouse.move(corner[0] + dx * i / 16, corner[1] + dy * i / 16); await sleep(16); }
    await sleep(300);
    const during = await node(name);
    await page.screenshot({path: out + "/" + label + "-kozben.png", clip: inside({x: during.x - during.w / 2 - 20, y: during.top - 40, width: during.w + 40, height: during.h + 80})});
    await page.mouse.up(); await page.keyboard.up("Alt"); await sleep(1500);
    const released = await node(name);
    await page.screenshot({path: out + "/" + label + "-elengedve.png", clip: inside({x: released.x - released.w / 2 - 20, y: released.top - 40, width: released.w + 40, height: released.h + 80})});
    const ratio = (during.w / start.w) / (during.h / start.h);
    report(label + ": arányos húzás közben (arány " + ratio.toFixed(3) + ")", Math.abs(ratio - 1) < .03);
    report(label + ": elengedéskor nem ugrik (" + during.w + "×" + during.h + " → " + released.w + "×" + released.h + ")", Math.abs(released.w - during.w) <= 3 && Math.abs(released.h - during.h) <= 3);
    await page.keyboard.press("Meta+z"); await sleep(1500);
    const undone = await node(name);
    report(label + ": visszavonás (" + undone.w + "×" + undone.h + ")", Math.abs(undone.w - start.w) <= 1 && Math.abs(undone.h - start.h) <= 1);
    await deselect(undone);
  }
  if (only.includes("scale")) await altScale(id, 140, 50, "5-tablazat");
  if (only.includes("plain")) { await altScale(box, 140, 40, "6-doboz-nagyitas"); await altScale(box, -150, -40, "7-doboz-kicsinyites"); }
} catch (error) {
  console.error("HIBA:", error.message);
  results.push({label: "futás", ok: false});
} finally {
  await browser.close();
}
const failed = results.filter(r => !r.ok).length;
console.log(failed ? failed + " ellenőrzés hibás" : "minden ellenőrzés rendben (" + results.length + ")");
