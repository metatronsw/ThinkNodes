// A doboz húzásának indulási késése valódi Chrome-ban: a lenyomástól (pointerdown) az első olyan képkockáig, amelyen a
// doboz már elmozdult; mellette a kijelölés megjelenésének késése (a doboz `own-selected` jelzője) kattintásnál.
// A felhasználó azonnal húz: a lenyomás után 16 ms-onként érkezik egy mozdulat. Csak a ténylegesen elmozdult dobozok
// számítanak (rögzített konténer tartalma nem mozdítható). `TN_LAG=ms`: mesterséges hálózati késés a foglalás
// (`/api/presence`) kérésére – így látszik, mennyit vár a húzás a szerverre. `TN_HOLD=ms`: ennyi ideig tartja lenyomva
// a gombot az első mozdulat előtt (emberi húzás: a megfogás és az elindulás között jellemzően 80–200 ms telik el); ilyenkor
// a késést az első mozdulattól is méri (`moveFromFirst`).
// `TN_KIND=preview`: ilyen típusú dobozokat húz (alap: `box`; a .web doboz `preview`). `TN_SELECTED=1`: a doboz a húzás
// előtt kijelölve (kattintás, majd várakozás – az élő .web doboz ilyenkor aktív).
// Használat: node Tests/Perf/chrome-dragdelay.mjs [LAP] [?query] [darab]
import {launch, sleep, input, openEditor, isMain} from "./chrome.mjs";

export async function run(sheet = "p300", query = "", count = 6, {lag = Number(process.env.TN_LAG ?? 0), hold = Number(process.env.TN_HOLD ?? 0), log = () => {}} = {}) {
  const chrome = await launch();
  const {js, send} = chrome;
  const median = values => { const sorted = [...values].sort((a, b) => a - b); return sorted.length ? sorted[Math.floor((sorted.length - 1) / 2)] : null; };
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    // Mesterséges késés a foglalásra: a kérés a megadott idő után megy tovább a szerverhez.
    if (lag) {
      await send("Fetch.enable", {patterns: [{urlPattern: "*/api/presence/*"}]});
      chrome.listeners.push(m => { if (m.method === "Fetch.requestPaused") setTimeout(() => send("Fetch.continueRequest", {requestId: m.params.requestId}), lag); });
    }
    // A lapon: a lenyomás ideje és az első képkocka, amelyen a doboz elmozdult / kijelöltnek látszik.
    await js(`window.__delay = {watch(id) {
      const g = document.querySelector('[data-node="' + CSS.escape(id) + '"]'), start = g.getBoundingClientRect();
      const state = this.state = {press: null, moved: null, selected: null, first: null};
      window.addEventListener("pointermove", () => { if (state.press !== null && state.first === null) state.first = performance.now(); }, {capture: true});
      window.addEventListener("pointerdown", () => { state.press = performance.now(); }, {capture: true, once: true});
      const tick = () => {
        if (state.press !== null) {
          const now = g.getBoundingClientRect();
          if (state.moved === null && Math.hypot(now.left - start.left, now.top - start.top) >= 2) { state.moved = performance.now() - state.press; state.fromFirst = performance.now() - (state.first ?? state.press); }
          if (state.selected === null && g.classList.contains("own-selected")) state.selected = performance.now() - state.press;
        }
        if (!state.done) requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    }}; 1`);
    const kind = process.env.TN_KIND ?? "box", preselect = !!process.env.TN_SELECTED;
    const boxes = (await js(`__perf.nodes(${JSON.stringify(kind)}, 90)`)).slice(-(count + 8));
    const moved = [], selected = [], fromFirst = [];
    for (const found of boxes) {
      if (moved.length >= count) break;
      // Az élő .web doboz közepe az oldalé (a kattintás a weboldalhoz megy): a keret 6 px-es felső sávjánál fogva (app.css .web-live-edge).
      const b = kind === "preview" ? {...found, y: found.y - found.h / 2 + 3} : found;
      const empty = await js("__perf.emptyPoint()"); await io.click(empty.x, empty.y); await sleep(700);
      if (preselect) { await io.click(b.x, b.y); await sleep(1500); }
      await js(`__delay.watch(${JSON.stringify(b.id)}), 1`);
      await io.mouse("mouseMoved", b.x, b.y); await sleep(250);
      await io.mouse("mousePressed", b.x, b.y, 1);
      if (hold) await sleep(hold);
      for (let i = 1; i <= 16; i++) { await io.mouse("mouseMoved", b.x + 7 * i, b.y + 4 * i, 1); await sleep(16); }
      await sleep(500 + lag);
      const state = await js("__delay.state.done = true, __delay.state");
      for (let i = 15; i >= 0; i--) { await io.mouse("mouseMoved", b.x + 7 * i, b.y + 4 * i, 1); await sleep(16); }
      await sleep(150); await io.mouse("mouseReleased", b.x, b.y, 0); await sleep(900 + lag);
      if (state.moved !== null) { moved.push(state.moved); fromFirst.push(state.fromFirst); if (state.selected !== null) selected.push(state.selected); }
    }
    const round = value => value === null ? null : Math.round(value);
    const out = {"dragdelay.move": round(median(moved)), "dragdelay.moveMax": round(Math.max(...moved)), "dragdelay.select": round(median(selected)), "dragdelay.count": moved.length, "dragdelay.moveFromFirst": round(median(fromFirst))};
    log(`${sheet} ${query}${lag ? " (+" + lag + " ms hálózat)" : ""}: lenyomás → mozduló doboz ${out["dragdelay.move"]} ms (max ${out["dragdelay.moveMax"]}), → kijelöltnek látszik ${out["dragdelay.select"]} ms | ${moved.length} húzás`);
    if (hold) log(`  (${hold} ms tartás után) első mozdulat → mozduló doboz ${out["dragdelay.moveFromFirst"]} ms`);
    return out;
  } finally { await chrome.close(); }
}
if (isMain(import.meta)) { const [sheet, query, count] = process.argv.slice(2); await run(sheet, query, count ? Number(count) : undefined, {log: console.log}); }
