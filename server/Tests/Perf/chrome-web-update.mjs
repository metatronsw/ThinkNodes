// Weboldal frissítése Chrome-ban (docs/web-frissites-plan.md): két szerkesztő ugyanazon a lapon; az egyikből fájl-
// összefésülés és teljes csere (ZIP), a másik a WebSocketen `webUpdated` jelzést kap; önálló HTML saját .web-et kap; a
// .web doboz gyors eszközei között ott a Weboldal frissítése gomb.
//   node Tests/Perf/chrome-web-update.mjs      (tesztmódú szerver a 8888-on: thinknodes-debug-test, saját `test/webproba/liveweb` lap:
//   web-project.mjs – a `test` projektet nem módosítja).
// A próba .web oldalait (`frissites-proba.web`, `csere-proba.web`) a szerveren át hozza létre (ZIP-feltöltés).
import {readFileSync, readdirSync} from "node:fs";
import {launch, sleep, editorURL} from "./chrome.mjs";
import {PROJECT, WEB, ensureWebProject} from "./web-project.mjs";

const project = ensureWebProject();
const nonce = Date.now();
const a = await launch(), b = await launch();
try {
  for (const chrome of [a, b]) { await chrome.send("Page.setBypassCSP", {enabled: false}); await chrome.open(editorURL(PROJECT + "/liveweb")); }
  await sleep(3000);
  // B figyeli a WebSocket-kereteket.
  const frames = [];
  await b.send("Network.enable");
  b.listeners.push(message => { if (message.method === "Network.webSocketFrameReceived") frames.push(message.params.response.payloadData); });

  const api = await a.js(`(async () => {
    const csrf = document.querySelector("#editor").dataset.csrf, path = "${PROJECT}/liveweb";
    const {zipFolder} = await import("/folder-upload.js");
    for (const name of ["frissites-proba", "csere-proba"]) if ((await fetch("/${PROJECT}/" + name + ".web/")).status === 404) {
      const first = await zipFolder({files: [{path: "index.html", file: new File(["<p>első</p>"], "index.html")}]});
      await fetch("/api/web-archive/" + path + "?name=" + name + ".web.zip", {method: "POST", headers: {"X-CSRF-Token": csrf, "Content-Type": "application/zip"}, body: first});
    }
    const merge = await fetch("/api/web-file/" + path + "?web=${WEB("frissites-proba.web")}&name=index.html", {method: "POST",
      headers: {"X-CSRF-Token": csrf, "Content-Type": "application/octet-stream"},
      body: '<!doctype html><title>Közös kép</title><p>összefésülve ${nonce}</p>'});
    const merged = await merge.json();
    const archive = await zipFolder({files: [{path: "oldal/index.html", file: new File(['<!doctype html><p>cserélve ${nonce}</p><img src="kep.png">'], "index.html")},
      {path: "oldal/kep.png", file: new File(["nem-igazi-kep"], "kep.png")}]});
    const replace = await fetch("/api/web-replace/" + path + "?web=${WEB("csere-proba.web")}", {method: "POST",
      headers: {"X-CSRF-Token": csrf, "Content-Type": "application/zip"}, body: archive});
    const replaced = await replace.json().catch(() => ({}));
    const {importFile} = await import("/canvas-files.js");
    const single = await importFile(new File(['<!doctype html><p>egyedül ${nonce}</p>'], "egyedul-proba.html", {type: "text/html"}), path, csrf);
    return {merge: merge.status, merged, replace: replace.status, replaced, single};
  })()`);
  await sleep(1500);
  const updates = frames.filter(text => text.includes("webUpdated")).map(text => JSON.parse(text));

  // Gyors eszközök: a doboz kijelölése, majd jobb klikk (a felirat alatt, a dobozon belül).
  const point = await a.js(`(() => { const caption = [...document.querySelectorAll(".node-link")].find(e => e.closest('[data-node="web-static"]'));
    const box = (caption ?? document.querySelector('[data-node="web-static"]')).getBoundingClientRect(); return {x: box.x + box.width / 2, y: box.y + box.height + 60}; })()`);
  const mouse = (type, button, buttons) => a.send("Input.dispatchMouseEvent", {type, x: point.x, y: point.y, button, buttons, clickCount: 1});
  await mouse("mousePressed", "left", 1); await mouse("mouseReleased", "left", 0); await sleep(600);
  await mouse("mousePressed", "right", 2); await mouse("mouseReleased", "right", 0); await sleep(800);
  const tool = await a.js(`!!document.querySelector('[data-tool="web-update"]')`);

  const read = name => { try { return readFileSync(new URL(name, project), "utf8"); } catch { return null; } };
  console.log(JSON.stringify({api, updates, tool}, null, 2));
  const checks = [
    ["fájl-összefésülés: 200, a fájl a helyén", api.merge === 200 && read("frissites-proba.web/index.html")?.includes("összefésülve " + nonce)],
    ["a másik szerkesztő webUpdated jelzést kapott", updates.some(frame => frame.webUpdated === "/" + PROJECT + "/frissites-proba.web/")],
    ["teljes csere ZIP-ből: az új tartalom a helyén (a közös gyökérmappa nélkül)", api.replace === 200 && read("csere-proba.web/index.html")?.includes("cserélve " + nonce) && read("csere-proba.web/kep.png") === "nem-igazi-kep"],
    ["önálló HTML: saját .web, eredeti fájlnéven", /^egyedul-proba(-\d+)?\.web$/.test((api.single?.link?.target ?? "").slice(WEB("").length)) && read(api.single.link.target.slice(WEB("").length) + "/egyedul-proba.html")?.includes("egyedül " + nonce)],
    ["a .web doboz gyors eszközei között: Weboldal frissítése", tool],
    ["nem maradt ideiglenes feltöltés", readdirSync(project).every(name => !name.startsWith(".tn-upload-"))],
  ];
  for (const [name, ok] of checks) console.log((ok ? "ok    " : "HIBA  ") + name);
  process.exitCode = checks.every(([, ok]) => ok) ? 0 : 1;
} finally { await a.close?.(); await b.close?.(); }
