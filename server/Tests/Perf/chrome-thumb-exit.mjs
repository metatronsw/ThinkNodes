// A lap elhagyása után az oldaltérkép kártyája magától az új bélyegképre vált-e (nem csak újratöltéskor).
// A szerkesztő nyitva (A), közben egy másik kliens ment (a bélyegkép így elavul és várakozik), majd A az oldaltérképre lép.
// Futtatás tesztmódú szerverrel: node Tests/Perf/chrome-thumb-exit.mjs [projekt/mappa/lap]
import {launch, sleep, openEditor, BASE} from "./chrome.mjs";
const sheet = process.argv[2] ?? "test/webteszt-meres/g9";
const [folder, page] = [sheet.split("/").slice(0, -1).join("/"), sheet.split("/").at(-1)];
const t0 = Date.now(), log = (...a) => console.log(((Date.now() - t0) / 1000).toFixed(1).padStart(5), ...a);
const chrome = await launch();
try {
  await openEditor(chrome, sheet, "", 2000);
  log("szerkesztő nyitva");
  // Mentés egy második kliensként (a szerkesztő sütijével, a lapon belülről).
  const saved = await chrome.js(`(async () => {
    const csrf = document.querySelector("[data-csrf]")?.dataset.csrf;
    const client = [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join("");
    const headers = {"Content-Type": "application/json", "X-CSRF-Token": csrf, "X-Worksheet-Client": client};
    const presence = action => fetch("/api/presence/${sheet}", {method: "POST", headers, body: JSON.stringify({action})});
    await presence("select");
    const board = await (await fetch("/api/worksheet/${sheet}")).json();
    board.nodes[0].pos.x += 1;
    const r = await fetch("/api/worksheet/${sheet}", {method: "PUT", headers: {...headers, "If-Match": '"' + board.revision + '"'}, body: JSON.stringify(board)});
    await presence("leave");
    return r.status;
  })()`);
  log("mentés", saved);
  await sleep(1000);
  await chrome.open(BASE + "/" + folder + "/?map&page=" + page, "document.querySelector('#sitemap')");
  const src = () => chrome.js(`[...document.querySelectorAll('img[src*="/api/thumbnail/${sheet}"]')].map(i => i.getAttribute("src").split("v=")[1]).join(",")`);
  const first = await src();
  log("oldaltérkép, kép:", first);
  for (let i = 0; i < 20; i++) {
    await sleep(1000);
    const now = await src();
    if (now !== first) { log("ÁTVÁLTOTT:", now); break; }
    if (i === 19) log("20 mp alatt nem váltott");
  }
} finally { await chrome.close(); }
