// Homokozó-próba Chrome-ban (docs/web-plan.md): a .web oldal nem ér el külső címet, nem éri el a szerkesztőt, és saját
// lapra lépve sem kap saját origint. A CSP itt BE van kapcsolva (chrome.mjs alapból kikapcsolja).
//   node Tests/Perf/chrome-web-sandbox.mjs        (szerver a 8888-on, `web-live` próbaprojekt)
import {readFileSync} from "node:fs";
import {launch, sleep, editorURL} from "./chrome.mjs";
import {verdict} from "./web-sandbox-check.mjs";

const chrome = await launch();
try {
  await chrome.send("Page.setBypassCSP", {enabled: false});
  await chrome.open(editorURL("test/web-live/web-live")); await sleep(2500);
  const result = await chrome.js(readFileSync(new URL("./web-sandbox.js", import.meta.url), "utf8"));
  process.exitCode = verdict(result) ? 0 : 1;
} finally { await chrome.close?.(); }
