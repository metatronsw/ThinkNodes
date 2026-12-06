// Második résztvevő a távoli mozgatás próbáihoz: valódi Chrome megnyitja a lapot, vár, majd egy dobozt oda-vissza húz
// (a doboz a végén a helyén marad). A fogadó oldalt más szkript figyeli (pl. safari-web-states.py).
//   node Tests/Perf/remote-drag.mjs [LAP=test/web-live/web-live] [DOBOZ=folotte] [VÁRAKOZÁS ms=6000] [KÖRÖK=2]
import {launch, sleep, input, BASE, editorURL} from "./chrome.mjs";
import {readFileSync} from "node:fs";
const [sheet = "test/web-live/web-live", box = "folotte", wait = "6000", rounds = "2"] = process.argv.slice(2);
const chrome = await launch(), io = input(chrome);
try {
  await chrome.open(editorURL(sheet));
  await chrome.js(readFileSync(new URL("./recorder.js", import.meta.url), "utf8") + "; 1");
  await sleep(Number(wait));
  const node = await chrome.js(`__perf.node(${JSON.stringify(box)})`);
  if (!node) throw new Error("nincs ilyen doboz: " + box);
  const x = node.x, y = node.y - node.h / 2 + 12;
  await io.mouse("mouseMoved", x, y); await io.mouse("mousePressed", x, y, 1); await sleep(150);
  for (let round = 0; round < Number(rounds); round++) {
    for (let i = 1; i <= 60; i++) { await io.mouse("mouseMoved", x + 4 * i, y + 1.5 * i, 1); await sleep(16); }
    if (!round) console.log("húzás közben:", JSON.stringify(await chrome.js(`(n => [Math.round(n.x), Math.round(n.y)])(__perf.node(${JSON.stringify(box)}))`)), "induláskor:", Math.round(node.x), Math.round(node.y));
    for (let i = 59; i >= 0; i--) { await io.mouse("mouseMoved", x + 4 * i, y + 1.5 * i, 1); await sleep(16); }
  }
  await sleep(100); await io.mouse("mouseReleased", x, y, 0); await sleep(1500);
  console.log("húzás kész");
} catch (error) { console.log("HIBA:", error.message); } finally { await chrome.close(); }
