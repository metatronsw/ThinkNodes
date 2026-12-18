// Sima doboz arányos nagyítása Alt + sarokhúzással (fejlesztői próba, 2026-12-19): a betűméret húzás közben lép, az Alt
// felengedésével sima átméretezés, elengedés után a betűméret marad, visszavonással minden visszaáll.
// Használat: node Tests/Perf/zz-doboz-alt.mjs KIMENET [lap] [doboz]   (tesztmódú szerverrel; TN_CHROME a fej nélkülihez)
import {launch, sleep, input, openEditor, focusNode} from "./chrome.mjs";
import {writeFileSync, mkdirSync} from "node:fs";

const out = process.argv[2] ?? "/tmp/tn-doboz", sheet = process.argv[3] ?? "test/munkalapok/munkalapok", id = process.argv[4] ?? "n-egy";
mkdirSync(out, {recursive: true});
const chrome = await launch({width: 1500, height: 1000});
const io = input(chrome);
const state = label => chrome.js(`(() => { const n = __perf.node(${JSON.stringify(id)}), g = document.querySelector('[data-node="${id}"]');
  const text = g.querySelector('.node-text, text, .node-label'); return {label: ${JSON.stringify(label)}, w: n.w, h: n.h, font: text ? getComputedStyle(text).fontSize : null}; })()`);
const shot = async name => { const n = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  const clip = {x: n.x - n.w / 2 - 30, y: n.top - 30, width: n.w + 60, height: n.h + 60, scale: 1};
  writeFileSync(out + "/" + name + ".png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png", clip})).result.data, "base64")); };
try {
  await openEditor(chrome, sheet, "", 3500);
  let at = await focusNode(chrome, io, id, 1);
  const area = await chrome.js("__perf.area()");
  await io.drag([[at.x, at.y + at.h / 2 + 30], [area.cx, area.cy]], 12, {button: "right"}); await sleep(800);
  at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  await io.click(at.x + at.w / 2 + 200, at.y + at.h / 2 + 150); await sleep(800);
  console.log(JSON.stringify(await state("kezdet"))); await shot("1-kezdet");
  await io.click(at.x - at.w / 2 + 6, at.y); await sleep(800);
  const c = [at.x + at.w / 2 - 2, at.top + at.h - 2];
  await io.move(c[0] - 6, c[1] - 6); await sleep(200); await io.move(...c); await sleep(300);
  await io.down("Alt"); await sleep(150);
  await io.mouse("mousePressed", ...c, 1, "left"); await sleep(150);
  const step = async (dx, dy, n) => { for (let k = 1; k <= n; k++) { await io.mouse("mouseMoved", c[0] + dx * k / n, c[1] + dy * k / n, 1, "left"); await sleep(16); } };
  const [ddx, ddy] = (process.env.TN_DRAG ?? "160,60").split(",").map(Number);
  await step(ddx, ddy, 16); await sleep(300);
  console.log(JSON.stringify(await state("Alt, húzás közben"))); await shot("2-alt-kozben");
  await io.up("Alt"); await sleep(300);
  console.log(JSON.stringify(await state("Alt felengedve, húzás közben"))); await shot("3-sima-kozben");
  await io.down("Alt"); await sleep(300);
  console.log(JSON.stringify(await state("Alt újra")));
  await io.mouse("mouseReleased", c[0] + ddx, c[1] + ddy, 0, "left"); await io.up("Alt"); await sleep(1200);
  console.log(JSON.stringify(await state("elengedve"))); await shot("4-elengedve");
  await io.key("z", ["meta"]); await sleep(1200);
  console.log(JSON.stringify(await state("visszavonva"))); await shot("5-visszavonva");
} finally { await chrome.close(); }
