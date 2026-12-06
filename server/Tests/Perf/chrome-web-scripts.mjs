// Szkriptes .web jóváhagyás Chrome-ban (docs/web-plan.md C) rész), CSP bekapcsolva (chrome.mjs alapból kikapcsolja).
//   node Tests/Perf/chrome-web-scripts.mjs      (tesztmódú szerver a 8888-on: thinknodes-debug-test, `web-live` projekt)
// A próbaoldalt (projects/test/web-live/js-proba.web) minden futás újraírja egyedi tartalommal, így jóváhagyás előtt
// mindig jóváhagyásra vár.
import {mkdirSync, readFileSync, writeFileSync} from "node:fs";
import {launch, sleep, editorURL} from "./chrome.mjs";

const project = new URL("../../../projects/test/web-live/", import.meta.url);
const page = new URL("js-proba.web/", project);
mkdirSync(page, {recursive: true});
const nonce = Date.now();
writeFileSync(new URL("index.html", page), `<!doctype html><title>JS próba</title>
<style>p{margin:0;font:10px sans-serif}</style><p>static-ok ${nonce}</p>
<script>document.body.insertAdjacentHTML("beforeend", '<p>inline-ran</p>');</script>
<script src="app.js"></script>
<script src="../js-kint.js"></script>
<img src="data:," onerror="document.body.insertAdjacentHTML('beforeend', '<p>handler-ran</p>')">
`);
writeFileSync(new URL("app.js", page), `// ${nonce}
document.body.insertAdjacentHTML("beforeend", '<p>file-ran</p>');
try { eval("document.body.insertAdjacentHTML('beforeend', '<p>eval-ran</p>')"); } catch {}
`);
writeFileSync(new URL("js-kint.js", project), `document.body.insertAdjacentHTML("beforeend", '<p>outside-ran</p>');\n`);

const chrome = await launch();
try {
  await chrome.send("Page.setBypassCSP", {enabled: false});
  await chrome.open(editorURL("test/web-live/web-live")); await sleep(2500);
  const result = await chrome.js(readFileSync(new URL("./web-scripts.js", import.meta.url), "utf8"));
  console.log(JSON.stringify(result, null, 2));
  const checks = [
    ["jóváhagyás előtt a híd él", result.before.bridge && result.before.static],
    ["jóváhagyás előtt semmi nem fut (beágyazott, fájl, kezelő, eval, ../)", result.before.ran.length === 0],
    ["a jóváhagyás sikerül", result.approval.status === 200 && result.approval.body.includes("approved")],
    ["jóváhagyás után a híd él", result.after.bridge && result.after.static],
    ["jóváhagyás után fut: beágyazott, fájl, kezelő, eval", ["inline-ran", "file-ran", "handler-ran", "eval-ran"].every(m => result.after.ran.includes(m))],
    ["jóváhagyás után sem fut a .web mappán kívüli (../) szkript", !result.after.ran.includes("outside-ran")],
  ];
  for (const [name, ok] of checks) console.log((ok ? "ok    " : "HIBA  ") + name);
  process.exitCode = checks.every(([, ok]) => ok) ? 0 : 1;
} finally { await chrome.close?.(); }
