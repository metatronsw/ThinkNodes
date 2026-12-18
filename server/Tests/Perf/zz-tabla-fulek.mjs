// Munkafüzet fülsora és átméretezése valódi Chrome-ban (fejlesztői próba, 2026-12-19): a doboz képe nyugalmi (nem
// kijelölt), kijelölt és szerkesztett állapotban, valamint Alt + sarokhúzás és sima sarokhúzás közben.
// Használat: node Tests/Perf/zz-tabla-fulek.mjs KIMENETI_MAPPA [lap] [doboz]   (szerver tesztmódban a 8888-on)
import {launch, sleep, input, openEditor, focusNode} from "./chrome.mjs";
import {writeFileSync, mkdirSync} from "node:fs";

const out = process.argv[2] ?? "/tmp/tn-fulek", sheet = process.argv[3] ?? "test/munkalapok/munkalapok", id = process.argv[4] ?? "t-negyed";
const zoom = Number(process.env.TN_ZOOM ?? 2);
const only = (process.env.TN_ONLY ?? "states,scale,plain").split(",");
mkdirSync(out, {recursive: true});
const chrome = await launch({width: 1500, height: 1000});
const io = input(chrome);
const shot = async (name, rect, pad = 40) => {
  const clip = {x: rect.x - rect.w / 2 - pad, y: rect.y - rect.h / 2 - pad - 30, width: rect.w + 2 * pad, height: rect.h + 2 * pad + 60, scale: 1};
  writeFileSync(out + "/" + name + ".png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png", clip})).result.data, "base64"));
};
// A fülsor közelről (a doboz bal alsó sarka, háromszoros nagyítással).
const tabShot = async (name, rect) => {
  const clip = {x: rect.x - rect.w / 2 - 8, y: rect.y + rect.h / 2 - 40, width: 420, height: 50, scale: 3};
  writeFileSync(out + "/" + name + "-fulek.png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png", clip})).result.data, "base64"));
};
// A doboz, a tábla, a fülsor és a fülek helye (képernyő-képpont), a görgethető elemek.
const geometry = label => chrome.js(`(() => {
  const r = el => { if (!el) return null; const b = el.getBoundingClientRect(); return [+b.left.toFixed(2), +b.top.toFixed(2), +b.width.toFixed(2), +b.height.toFixed(2)]; };
  const part = document.querySelector('.node-html[data-node-part="${id}"]');
  const surface = document.querySelector('[data-node="${id}"] .node-surface');
  const note = part?.querySelector('.node-note, .table-fit-note');
  const table = part?.querySelector('table.tn-table, .tn-table-scroll table, table');
  const tabs = part?.querySelector('.sheet-tabs');
  const style = el => { if (!el) return null; const s = getComputedStyle(el); return {font: s.fontSize + " " + s.fontWeight + " " + s.fontFamily.split(",")[0], border: s.borderTopWidth + " " + s.borderTopColor}; };
  return {label: ${JSON.stringify(label)}, rest: !!part?.querySelector('img.node-rest'), surface: r(surface), note: r(note),
    noteScroll: note && [note.scrollWidth, note.clientWidth, note.scrollHeight, note.clientHeight, getComputedStyle(note).overflow],
    table: r(table), tabs: r(tabs), tabList: tabs ? [...tabs.children].map(t => { const range = document.createRange(); if (t.firstChild) range.selectNodeContents(t);
      const g = t.firstChild ? range.getBoundingClientRect() : null;
      return {text: t.textContent, rect: r(t), glyphs: g && [+g.left.toFixed(2), +g.top.toFixed(2), +g.width.toFixed(2), +g.height.toFixed(2)], ...style(t)}; }) : null,
    tabCSS: tabs ? [...tabs.children].slice(0, 2).map(t => { const c = getComputedStyle(t); return [c.borderLeftWidth, c.borderRightWidth, c.borderBottomWidth, c.paddingLeft, c.fontSize, c.height, c.lineHeight, c.letterSpacing, c.fontVariationSettings]; }) : null,
    ancestors: tabs ? (() => { const out = []; for (let el = tabs; el && out.length < 12; el = el.parentElement) { const c = getComputedStyle(el); out.push((el.className?.baseVal ?? el.className) + "|z=" + c.zoom + "|t=" + c.transform + "|wc=" + c.willChange + "|ls=" + c.letterSpacing + "|fs=" + c.fontSize); } return out; })() : null,
    allTabs: [...document.querySelectorAll('.sheet-tabs')].map(t => [t.closest('[data-node-part]')?.dataset.nodePart, r(t), t.scrollLeft, getComputedStyle(t).visibility]),
    zoomChain: (() => { const out = []; for (let el = tabs; el; el = el.parentElement) { const s = getComputedStyle(el); if (s.zoom !== "1" || s.transform !== "none") out.push(el.className + " z=" + s.zoom + " t=" + s.transform); } return out; })()};
})()`);
const corner = async () => { const n = await chrome.js(`__perf.node(${JSON.stringify(id)})`); return [n.x + n.w / 2 - 2, n.top + n.h - 2]; };
try {
  await openEditor(chrome, sheet, "", 3500);
  if (process.env.TN_DEBUG_CSS) await chrome.js(`(() => { const sheet = new CSSStyleSheet(); sheet.replaceSync(${JSON.stringify(process.env.TN_DEBUG_CSS)}); document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet]; return 1; })()`);
  let at = await focusNode(chrome, io, id, zoom);
  // A doboz a vászon közepére (jobb gombos pásztázás).
  const area = await chrome.js("__perf.area()");
  await io.drag([[at.x, at.y + at.h / 2 + 40], [area.cx, area.cy + at.h / 2 + 40]], 12, {button: "right"}); await sleep(800);
  at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(1500);
  at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  if (only.includes("states")) {
    console.log(JSON.stringify(await geometry("nyugalmi")));
    await shot("1-nyugalmi", at); await tabShot("1-nyugalmi", at);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1800);
    // A nyugalmi kép átadása (restHandover) után az élő HTML látszik.
    for (let i = 0; i < 40 && await chrome.js(`!!document.querySelector('[data-node-part="${id}"] .node-rest-handover')`); i++) await sleep(200);
    await sleep(300);
    console.log("átadás: " + await chrome.js(`!!document.querySelector('[data-node-part="${id}"] .node-rest-handover')`));
    console.log(JSON.stringify(await geometry("kijelolt")));
    await shot("2-kijelolt", at); await tabShot("2-kijelolt", at);
    await io.click(at.x - at.w / 4, at.y - at.h / 4, {count: 2}); await sleep(1800);
    console.log(JSON.stringify(await geometry("szerkesztett")));
    await shot("3-szerkesztett", at); await tabShot("3-szerkesztett", at);
    await sleep(4000); await tabShot("3b-szerkesztett-kesobb", at);
    await io.move(at.x + at.w / 2 + 250, at.y + at.h / 2 + 180); await sleep(1500); await tabShot("3c-szerkesztett-eger-kint", at);
    await io.key("Escape"); await sleep(400); await io.key("Escape"); await sleep(400);
    await io.click(at.x + at.w / 2 + 300, at.y + at.h / 2 + 200); await sleep(1500);
    console.log(JSON.stringify(await geometry("vissza nyugalmi")));
    await shot("4-nyugalmi-vissza", at); await tabShot("4-nyugalmi-vissza", at);
  }
  // Munkalapváltás: a fülek helye nem változhat; utána a nyugalmi kép és az élő fülsor egyezése; végül vissza.
  if (only.includes("switch")) {
    at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1500);
    for (let i = 0; i < 40 && await chrome.js(`!!document.querySelector('[data-node-part="${id}"] .node-rest-handover')`); i++) await sleep(200);
    const tabsNow = () => chrome.js(`[...document.querySelector('[data-node-part="${id}"] .sheet-tabs').querySelectorAll('.sheet-tab')].map(t => { const b = t.getBoundingClientRect(); return {name: t.title, active: t.classList.contains('active'), x: +b.left.toFixed(2), w: +b.width.toFixed(2), cx: b.left + b.width / 2, cy: b.top + b.height / 2}; })`);
    const before = await tabsNow(), original = before.find(t => t.active), other = before.find(t => !t.active);
    await io.click(other.cx, other.cy); await sleep(1200);
    const after = await tabsNow();
    console.log("váltás", original.name, "→", other.name, "elmozdult fülek:", JSON.stringify(after.filter((t, i) => Math.abs(t.x - before[i].x) > .01 || Math.abs(t.w - before[i].w) > .01)), "aktív:", after.find(t => t.active)?.name);
    await tabShot("5-valtva-kijelolt", at);
    await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(2000);
    await tabShot("6-valtva-nyugalmi", at);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1500);
    const back = (await tabsNow()).find(t => t.name === original.name);
    await io.click(back.cx, back.cy); await sleep(1200);
    await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(1500);
  }
  const tabNames = () => chrome.js(`[...(document.querySelector('[data-node-part="${id}"] .sheet-tabs')?.querySelectorAll('.sheet-tab') ?? [])].map(t => (t.classList.contains('active') ? '*' : '') + t.title + '@' + t.getBoundingClientRect().left.toFixed(1))`);
  // Nem kijelölt dobozon a fülre kattintás: egy kattintásra kijelöl és vált.
  if (only.includes("restclick")) {
    at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1500);
    for (let i = 0; i < 40 && await chrome.js(`!!document.querySelector('[data-node-part="${id}"] .node-rest-handover')`); i++) await sleep(200);
    const before = await tabNames();
    const second = await chrome.js(`(() => { const t = [...document.querySelector('[data-node-part="${id}"] .sheet-tabs').querySelectorAll('.sheet-tab')].find(t => !t.classList.contains('active')); const b = t.getBoundingClientRect(); return {name: t.title, x: b.left + b.width / 2, y: b.top + b.height / 2}; })()`);
    await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(1800);
    console.log("nyugalmi kép:", await chrome.js(`!!document.querySelector('[data-node-part="${id}"] img.node-rest')`), "fülek előtte:", JSON.stringify(before));
    await io.click(second.x, second.y); await sleep(1800);
    const after = await tabNames();
    console.log("egy kattintás a(z)", second.name, "fülre →", JSON.stringify(after), after.some(t => t.startsWith("*" + second.name)) ? "VÁLTOTT" : "NEM VÁLTOTT");
    // vissza
    const back = before.find(t => t.startsWith("*")).slice(1).split("@")[0];
    const b = await chrome.js(`(() => { const t = [...document.querySelector('[data-node-part="${id}"] .sheet-tabs').querySelectorAll('.sheet-tab')].find(t => t.title === ${JSON.stringify(back)}); const r = t.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()`);
    await io.click(...b); await sleep(1200);
    await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(1500);
  }
  // Fül húzása: az első fül a harmadik helyére, majd visszavonás.
  if (only.includes("dragtab")) {
    at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1500);
    for (let i = 0; i < 40 && await chrome.js(`!!document.querySelector('[data-node-part="${id}"] .node-rest-handover')`); i++) await sleep(200);
    const rects = await chrome.js(`[...document.querySelector('[data-node-part="${id}"] .sheet-tabs').querySelectorAll('.sheet-tab')].map(t => { const b = t.getBoundingClientRect(); return [b.left, b.top + b.height / 2, b.width]; })`);
    const order = () => chrome.js(`[...document.querySelector('[data-node-part="${id}"] .sheet-tabs').querySelectorAll('.sheet-tab')].map(t => t.title)`);
    const before = await order();
    await io.drag([[rects[0][0] + rects[0][2] / 2, rects[0][1]], [rects[2][0] + rects[2][2] * .75, rects[2][1]]], 12); await sleep(1500);
    const after = await order();
    console.log("húzás előtt:", JSON.stringify(before), "után:", JSON.stringify(after));
    await io.key("z", ["meta"]); await sleep(1200);
    console.log("visszavonva:", JSON.stringify(await order()));
    await io.key("Escape"); await sleep(300); await io.key("Escape"); await sleep(300);
    await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(1500);
  }
  // Képletírás közben fülre kattintva hivatkozás a másik munkalapra; utána visszavonás.
  if (only.includes("formula")) {
    at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1500);
    for (let i = 0; i < 40 && await chrome.js(`!!document.querySelector('[data-node-part="${id}"] .node-rest-handover')`); i++) await sleep(200);
    const cell = await chrome.js(`(() => { const td = document.querySelector('[data-node-part="${id}"] table.tn-table tbody tr:nth-child(3) td:nth-child(3)') ?? document.querySelector('[data-node-part="${id}"] table.tn-table tr:nth-child(3) td:nth-child(3)'); const b = td.getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]; })()`);
    // Egy kattintás a cellára, utána gépelés: a beírás új vázlatot indít (a cella szövege nem marad benne).
    // Dupla kattintás: szerkesztés; Esc: a cella vázlata elvész, a szerkesztés marad; utána gépelés új vázlatot indít.
    await io.click(...cell, {count: 2}); await sleep(800);
    await io.key("Escape"); await sleep(300);
    for (const ch of "=SUM(") { await io.key(ch); await sleep(40); }
    await sleep(300);
    console.log("vázlat:", JSON.stringify(await chrome.js(`document.querySelector('[data-node-part="${id}"] .tn-formula')?.value`)));
    const tab = await chrome.js(`(() => { const t = [...document.querySelectorAll('[data-node-part="${id}"] .sheet-tab')].find(t => !t.classList.contains('active')); const b = t.getBoundingClientRect(); return {name: t.title, x: b.left + b.width / 2, y: b.top + b.height / 2}; })()`);
    await io.click(tab.x, tab.y); await sleep(1000);
    const bar = await chrome.js(`[document.querySelector('[data-node-part="${id}"] .tn-name')?.textContent, document.querySelector('[data-node-part="${id}"] .tn-formula')?.value, document.activeElement?.className]`);
    console.log("másik munkalapon:", tab.name, JSON.stringify(bar));
    const other = await chrome.js(`(() => { const td = document.querySelector('[data-node-part="${id}"] table.tn-table tr:nth-child(2) td:nth-child(2)'); const b = td.getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]; })()`);
    await io.click(...other); await sleep(600);
    console.log("hivatkozás után:", JSON.stringify(await chrome.js(`document.querySelector('[data-node-part="${id}"] .tn-formula')?.value`)));
    await io.key("Enter"); await sleep(1200);
    const result = await chrome.js(`[document.querySelector('[data-node-part="${id}"] .sheet-tab.active')?.title, document.querySelector('[data-node-part="${id}"] .tn-formula')?.value]`);
    console.log("Enter után (aktív munkalap, képletsor):", JSON.stringify(result));
    await io.key("z", ["meta"]); await sleep(1000);
    console.log("visszavonva:", JSON.stringify(await chrome.js(`document.querySelector('[data-node-part="${id}"] .tn-formula')?.value`)));
    await io.key("Escape"); await sleep(300); await io.key("Escape"); await sleep(300);
    await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(1500);
  }
  // Húzás közbeni képek: a sarok fogása, majd lépésenként kép.
  const dragShots = async (name, alt, dx, dy) => {
    at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    await io.click(at.x - at.w / 2 + 4, at.y - at.h / 4); await sleep(1500);
    const c = await corner();
    await io.move(c[0] - 6, c[1] - 6); await sleep(200); await io.move(...c); await sleep(300);
    if (alt) { await io.down("Alt"); await sleep(200); }
    await io.mouse("mousePressed", ...c, 1, "left"); await sleep(150);
    for (let i = 1; i <= 3; i++) {
      for (let k = 1; k <= 8; k++) { await io.mouse("mouseMoved", c[0] + dx * ((i - 1) * 8 + k) / 24, c[1] + dy * ((i - 1) * 8 + k) / 24, 1, "left"); await sleep(16); }
      await sleep(250);
      const now = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
      console.log(JSON.stringify(await geometry(name + " " + i)));
      await shot(name + "-" + i, now, 60);
    }
    await io.mouse("mouseReleased", c[0] + dx, c[1] + dy, 0, "left");
    if (alt) await io.up("Alt");
    await sleep(1500);
    at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    console.log(JSON.stringify(await geometry(name + " elengedve")));
    await shot(name + "-elengedve", at, 60);
    await io.key("z", ["meta"]); await sleep(1500);
    console.log(JSON.stringify(await geometry(name + " visszavonva")));
  };
  if (only.includes("scale")) await dragShots("5-alt", true, 160, 60);
  if (only.includes("plain")) await dragShots("6-sima", false, -120, -30);
} finally { await chrome.close(); }
