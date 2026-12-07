// Csak olvasható szerkesztő vendégként (belépés nélkül), valódi Chrome-ban (CDP): a szervernek normál (nem teszt)
// módban kell futnia (`run.sh --port:8888`; tesztmódban minden böngésző admin), a Test projekt vendégnek olvasható.
// Ellenőrzi: táblázat, CSV és kódfájl görgetése görgővel, előnézetes doboz (laplink) követése dupla kattintással,
// keresés a lapon (Enter); belépés nélkül nincs lézer- és filcgomb (2026-12-07; `laser.button`: false). A lapfájlok módosítási
// ideje nem változhat.
// Használat: node Tests/Perf/chrome-guest.mjs
import {statSync} from "node:fs";
import {launch, sleep, input, openEditor, isMain} from "./chrome.mjs";

const PROJECT = new URL("../../../projects/test/", import.meta.url).pathname;
const stamps = () => ["gorgetes/tipusok", "programozas", "test"].map(s => statSync(PROJECT + s + ".thnode").mtimeMs);

// A doboz görgethető belső elemeinek görgetési helyzete (a legnagyobb görgethető tartalmú elemé).
const scrollOf = (chrome, id) => chrome.js(`(() => {
  const g = document.querySelector('[data-node="${id}"]');
  if (!g) return null;
  const list = [...g.querySelectorAll("*")].filter(el => el.scrollHeight > el.clientHeight + 4 || el.scrollWidth > el.clientWidth + 4);
  const el = list.sort((a, b) => (b.scrollHeight - b.clientHeight) - (a.scrollHeight - a.clientHeight))[0];
  return el ? {top: el.scrollTop, left: el.scrollLeft, cls: el.className?.baseVal ?? el.className} : {top: null};
})()`);

async function scrollCheck(chrome, io, id, out, key) {
  const at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  if (!at?.visible) { out[key] = "nem látszik"; return; }
  const before = await scrollOf(chrome, id), view = await chrome.js("__perf.view()");
  // Előbb kattintás a dobozra (vendégként kijelöl), aztán görgő a közepén.
  await io.click(at.x, at.y); await sleep(300);
  for (let i = 0; i < 6; i++) { await io.wheel(at.x, at.y, 120); await sleep(60); }
  await sleep(500);
  const after = await scrollOf(chrome, id), viewAfter = await chrome.js("__perf.view()");
  out[key] = {before: before && [before.left, before.top], after: after && [after.left, after.top], element: after?.cls, canvasMoved: JSON.stringify(view) !== JSON.stringify(viewAfter)};
}

export async function run() {
  const guest = await launch(), second = await launch({width: 1400, height: 900});
  const out = {}, errors = [], before = stamps();
  for (const c of [guest, second]) {
    await c.send("Runtime.enable");
    c.listeners.push(m => { if (m.method === "Runtime.exceptionThrown") errors.push(m.params.exceptionDetails?.exception?.description?.split("\n")[0]); });
  }
  try {
    // Az első kattintást a friss lap elnyelheti (a próba-Chrome sajátja): egy üres kattintás előtte.
    const io = input(guest);
    // A görgethető dobozok próbalapja (`test/gorgetes/tipusok`): szöveg, Markdown, kód, táblázat, CSV.
    await openEditor(guest, "test/gorgetes/tipusok");
    out.readonly = await guest.js("document.querySelector('#editor')?.dataset.readonly");
    await io.click(5, 300); await sleep(200);
    for (const id of ["t-md", "t-txt", "f-swift", "t-budget", "t-csv"]) await scrollCheck(guest, io, id, out, "scroll." + id);

    // Keresés: Enter a vásznon, gépelés, találatok.
    const empty = await guest.js("__perf.emptyPoint()");
    if (empty) { await io.click(empty.x, empty.y); await sleep(200); }
    await io.key("Enter"); await sleep(400);
    out["search.focused"] = await guest.js("document.activeElement?.type === 'search'");
    for (const ch of "Projekt") { await io.key(ch); await sleep(40); }
    await sleep(600);
    out["search.results"] = await guest.js(`(() => {
      const panel = document.querySelector('input[type=search]')?.closest('form, div, section');
      const hits = document.querySelectorAll('.search-hit, [data-search-hit], .is-search-hit, .search-results li');
      return {hits: hits.length, value: document.querySelector('input[type=search]')?.value, text: (panel?.textContent ?? '').trim().slice(0, 120)};
    })()`);
    await io.key("Escape"); await sleep(300);

    // Laplink követése: dupla kattintás az előnézetes dobozon.
    await openEditor(guest, "test/test");
    await io.click(5, 300); await sleep(200);
    const link = await guest.js(`(() => { for (const g of document.querySelectorAll('[data-node^="p-"]')) { const n = __perf.node(g.dataset.node); if (n?.visible && n.hit) return n; } return null; })()`);
    out["link.from"] = link?.id;
    if (link?.visible) {
      await io.click(link.x, link.y, {count: 2}); await sleep(2500);
      out["link.url"] = await guest.js("location.pathname + location.search");
    } else out["link.url"] = "nem látszik";

    // Lézer: a második vendég ugyanazt a lapot nézi, a WebSocket-üzeneteit figyeljük.
    await openEditor(guest, "test/test");
    await openEditor(second, "test/test");
    let received = 0;
    await second.send("Network.enable");
    second.listeners.push(m => { if (m.method === "Network.webSocketFrameReceived" && /"laser"/.test(m.params.response?.payloadData ?? "")) received++; });
    const sent = {n: 0};
    await guest.send("Network.enable");
    guest.listeners.push(m => { if (m.method === "Network.webSocketFrameSent" && /"laser"/.test(m.params.response?.payloadData ?? "")) sent.n++; });
    await io.click(5, 300); await sleep(200);
    const tool = await guest.js(`(() => { const b = document.querySelector(".laser-tool"); if (!b) return null; const r = b.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2, w: r.width}; })()`);
    out["laser.button"] = !!tool?.w;
    if (tool?.w) {
      await io.click(tool.x, tool.y); await sleep(400);
      out["laser.active"] = await guest.js(`document.querySelector(".laser-overlay")?.getAttribute("data-tool")`);
      const p = await guest.js("__perf.emptyPoint()") ?? {x: 500, y: 500};
      await io.drag([[p.x, p.y], [p.x + 250, p.y + 120], [p.x + 400, p.y]], 25);
      await sleep(1200);
      out["laser.sent"] = sent.n;
      out["laser.received"] = received;
      await io.key("Escape");
    }
    await sleep(500);
    out.unchanged = JSON.stringify(stamps()) === JSON.stringify(before);
    out.errors = errors;
    return out;
  } finally {
    await second.close();
    await guest.close();
  }
}

if (isMain(import.meta)) console.log(JSON.stringify(await run(), null, 2));
