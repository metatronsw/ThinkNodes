// Előadás követése vendégként, valódi Chrome-ban (CDP), 2026-12-07. Működési ellenőrzés, nem mérés.
// A szervernek tesztmódban kell futnia (`run.sh --port:8888 --test`): az előadó tesztfelhasználó (admin), a követő a
// `tn-test-guest=1` sütivel belépés nélküli vendég (Server.swift sessionInfo). Az előadó „Kötelező követés” módban indítja
// az előadást és pásztáz; a vendég nézete követi. Ellenőrzi még: a vendég csak olvasó (nincs Előadás gomb), és az előadás
// leállítása után a vendég nézete szabad (nem ugrik vissza).
// A lapot egyik böngésző sem módosítja (a lapfájl módosítási ideje nem változhat).
// Használat: node Tests/Perf/chrome-guest-present.mjs [LAP=test/test]
import {statSync} from "node:fs";
import {launch, sleep, input, openEditor, BASE, isMain} from "./chrome.mjs";

const buttonAt = (chrome, pattern) => chrome.js(`(() => {
  const re = new RegExp(${JSON.stringify(pattern)});
  const b = [...document.querySelectorAll("button, [role=button]")].find(el => re.test((el.getAttribute("aria-label") ?? "") + " " + (el.title ?? "") + " " + el.textContent) && el.getBoundingClientRect().width > 0);
  if (!b) return null; const r = b.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2};
})()`);

export async function run(sheet = "test/test", {log = console.log} = {}) {
  const file = new URL("../../../projects/" + sheet + ".thnode", import.meta.url).pathname;
  const stamp = () => { try { return statSync(file).mtimeMs; } catch { return null; } };
  const before = stamp();
  const presenter = await launch(), guest = await launch({width: 1400, height: 900});
  const checks = {};
  try {
    const host = new URL(BASE).hostname;
    await guest.send("Network.enable");
    await guest.send("Network.setCookie", {name: "tn-test-guest", value: "1", domain: host, path: "/"});
    await openEditor(presenter, sheet);
    await openEditor(guest, sheet);
    checks.guestReadOnly = await guest.js(`!!document.querySelector(".read-only, [data-read-only], .readonly-badge") || /Csak olvasható/.test(document.body.innerText)`);
    checks.guestNoPresentButton = !(await buttonAt(guest, "^Előadás|Előadás indítása|Prezentáció"));
    checks.presenterPresentButton = !!(await buttonAt(presenter, "^Előadás|Előadás indítása|Prezentáció"));
    const io = input(presenter);
    const start = await buttonAt(presenter, "^Előadás|Előadás indítása|Prezentáció");
    if (start) {
      await io.click(start.x, start.y); await sleep(600);
      const forced = await buttonAt(presenter, "Kötelező követés");
      checks.forcedChoice = !!forced;
      if (forced) { await io.click(forced.x, forced.y); await sleep(2500); }
    }
    const view0 = await guest.js("__perf.view()");
    const empty = await presenter.js("__perf.emptyPoint()");
    checks.emptyPoint = !!empty;
    if (empty) {
      await io.drag([[empty.x, empty.y], [empty.x + 360, empty.y + 200]], 30, {button: "right"});
      await sleep(1500);
    }
    const view1 = await guest.js("__perf.view()");
    const presenterView = await presenter.js("__perf.view()");
    checks.guestMoved = Math.round(Math.hypot(view1.x - view0.x, view1.y - view0.y));
    checks.guestFollows = checks.guestMoved > 100;
    // A két nézet középpontja egyezik-e (a vendég ablaka kisebb, a középpont a mérvadó).
    checks.views = {guest: view1, presenter: presenterView};
    const stop = await buttonAt(presenter, "Befejezés|Előadás vége|Leállítás");
    checks.stopped = !!stop;
    if (stop) { await io.click(stop.x, stop.y); await sleep(1200); }
    // Leállítás után a vendég szabadon pásztázhat.
    const gio = input(guest), free = await guest.js("__perf.emptyPoint()");
    if (free) {
      const at = await guest.js("__perf.view()");
      await gio.drag([[free.x, free.y], [free.x - 200, free.y - 120]], 20, {button: "right"});
      await sleep(1200);
      const after = await guest.js("__perf.view()");
      checks.guestFreeAfterStop = Math.hypot(after.x - at.x, after.y - at.y) > 50;
    }
    checks.sheetUnchanged = stamp() === before;
  } finally {
    await guest.close();
    await presenter.close();
  }
  const ok = checks.guestNoPresentButton && checks.presenterPresentButton && checks.forcedChoice && checks.guestFollows
    && checks.stopped && checks.guestFreeAfterStop !== false && checks.sheetUnchanged;
  for (const [key, value] of Object.entries(checks)) log(key.padEnd(24), JSON.stringify(value));
  log("\nEredmény: " + (ok ? "MEGFELELT" : "NEM FELELT MEG"));
  return {checks, ok};
}

if (isMain(import.meta)) {
  const {ok} = await run(process.argv[2]);
  process.exit(ok ? 0 : 1);
}
