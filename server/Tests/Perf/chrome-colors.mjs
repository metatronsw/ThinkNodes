// Színkezelés valódi Chrome-ban: a színválasztó (vászon ikon, automatikus szín, 5×5-ös rács), a Keret nélkül a szöveg
// színével, a vászonszínek, és minden téma világos / sötét módban (képek).
// Tesztmódú szerver kell (`--test`). Próbalapok: `test/szinek`, futásonként új mappában (megmaradnak).
// Futtatás: node Tests/Perf/chrome-colors.mjs [képek mappája]
import {launch, openEditor, input, sleep, BASE} from "./chrome.mjs";
import {readFileSync, writeFileSync} from "node:fs";

const shots = process.argv[2], stamp = Date.now().toString(36);
const chrome = await launch(), io = input(chrome), {js} = chrome;
let failed = 0;
const check = (ok, label, detail) => { console.log((ok ? "✔ " : "✘ ") + label + (ok || detail === undefined ? "" : " – " + JSON.stringify(detail))); if (!ok) failed++; };
const shot = async name => { if (shots) writeFileSync(shots + "/" + name + ".png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png"})).result.data, "base64")); };
const center = code => js(`(() => { const e = ${code}; if (!e) return null; const b = e.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; })()`);
const named = label => `[...document.querySelectorAll("button, input, select")].filter(e => e.getClientRects().length).find(e => (e.getAttribute("aria-label") ?? "") === ${JSON.stringify(label)} || e.textContent.trim() === ${JSON.stringify(label)})`;
async function press(label) { const at = await center(named(label)); if (!at) throw Error("Nincs ilyen gomb: " + label); await io.click(...at); await sleep(400); }
const choose = async (label, value) => { await js(`(() => { const s = document.querySelector('select[aria-label="${label}"]'); s.value = "${value}"; s.dispatchEvent(new Event("change", {bubbles: true})); })()`); await sleep(900); };
const display = async value => { await chrome.send("Emulation.setEmulatedMedia", {features: [{name: "prefers-color-scheme", value}]}); await sleep(600); };

const theme = JSON.parse(readFileSync(new URL("../../Public/themes/ThinkDefault.json", import.meta.url), "utf8"));
try {
  await display("light");
  await openEditor(chrome, "test", "", 1500);
  const folder = await js(`(async () => {
    const csrf = document.querySelector("[data-csrf]").dataset.csrf;
    const make = async (parent, name) => (await (await fetch("/api/create/" + parent, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({kind: "folder", name})})).json()).address;
    if (!(await fetch("/api/browse/test/szinek")).ok) await make("test", "Színek");
    return (await make("test/szinek", "Futás ${stamp}")).split("/").filter(Boolean).join("/");
  })()`);
  const home = folder + "/" + folder.split("/").at(-1);   // a mappa főlapja, kifejezett címmel
  // A lap tartalma közvetlenül a szervernek: a paletta rácsa, vászonszínű és Keret nélküli doboz, vonal, csomópont.
  const ids = theme.palettes[0].colors.map(c => c.id), cell = index => index < 4 ? [index + 1, 0] : [(index - 4) % 5, 1 + Math.floor((index - 4) / 5)];
  const box = (id, x, y, text, more = {}) => ({id, type: "box", text, position: {x, y}, width: 150, height: 60, shape: "rounded", fill: 2, textColor: 1, fontSize: 16, alignment: "center", ...more});
  const nodes = ids.map((id, index) => { const [c, r] = cell(index); return box("c" + id, c * 170 - 340, r * 80 - 160, "Szín " + id, {fill: id}); });
  nodes.push(box("canvas", -340, -160, "Vászon", {fill: 0}), box("free", -340, 260, "Szabad szöveg", {backgroundMode: "free", fill: 5}),
    box("target", 340, 260, "Cél", {fill: 9}), {...box("dot", 0, 260, "", {fill: 3}), type: "junction", width: 20, height: 20});
  const edges = [{id: "e1", source: "free", target: {node: "dot"}, type: "straight", appearance: "plain", color: 3, endArrow: true},
    {id: "e2", source: "dot", target: {node: "target"}, type: "straight", appearance: "plain", color: 7, endArrow: true}];
  const {encodeWorksheet} = await import("../../Public/worksheet-json.js");
  const current = await js(`fetch("/api/worksheet/${home}").then(r => r.json())`);
  const saved = await js(`(async () => { const csrf = document.querySelector("[data-csrf]").dataset.csrf;
    const client = [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join("");
    const headers = {"Content-Type": "application/json", "X-CSRF-Token": csrf, "X-Worksheet-Client": client};
    const presence = action => fetch("/api/presence/${home}", {method: "POST", headers, body: JSON.stringify({action})});
    await presence("select");
    const r = await fetch("/api/worksheet/${home}", {method: "PUT", headers: {...headers, "If-Match": '"${current.revision}"'}, body: ${JSON.stringify(JSON.stringify(encodeWorksheet({...current, nodes, edges})))}});
    await presence("leave");
    return [r.status, (await r.text()).slice(0, 300)]; })()`);
  check(saved[0] === 200, "a próbalap mentve", saved);
  await chrome.open(BASE + "/open?path=" + home, `!!document.querySelector(".editor-canvas")`);
  await sleep(3000);
  const at = id => center(`document.querySelector('.editor-canvas [data-node="${id}"]')`);
  async function menu(id) {
    await chrome.send("Input.dispatchKeyEvent", {type: "keyDown", key: "Escape", code: "Escape", windowsVirtualKeyCode: 27}); await sleep(300);
    const [x, y] = await at(id);
    await io.mouse("mouseMoved", x, y); await io.mouse("mousePressed", x, y, 2, "right"); await sleep(40); await io.mouse("mouseReleased", x, y, 0, "right"); await sleep(700);
  }
  const swatches = () => js(`[...document.querySelectorAll(".color-presets > button")].filter(e => e.getClientRects().length).map(e => { const b = e.getBoundingClientRect(); return [e.getAttribute("aria-label"), Math.round(b.x), Math.round(b.y), getComputedStyle(e.querySelector(".palette-tile")).backgroundColor]; })`);
  const stored = async id => (await js(`fetch("/api/worksheet/${home}").then(r => r.json())`)).nodes.find(n => n.id === id);
  const field = (node, long, short) => node[long] ?? node[short];

  await menu("c9"); await press("Háttér színválasztó");
  let list = await swatches();
  check(list.length === 25 && list[0][0] === "A vászon színe", "vászon + 24 szín", list.map(i => i[0]));
  check(new Set(list.map(i => i[1])).size === 5 && new Set(list.map(i => i[2])).size === 5, "5×5-ös rács", list);
  check(list[0][3] === "rgb(249, 249, 251)", "az első gomb a vászon színe", list[0]);
  await shot("valaszto-doboz");
  await press("A vászon színe"); await sleep(1500);
  check(field(await stored("c9"), "fill") === 0, "vászonszínű doboz", await stored("c9"));

  await menu("c7"); await press("Keret nélkül");
  await press("Szöveg színválasztó");
  list = await swatches();
  check(list[0][0] === "Automatikus szín" && list.length === 25, "Keret nélkül: a szöveg színe", list.map(i => i[0]));
  await press("Indigó"); await sleep(1500);
  let node = await stored("c7");
  check(node.backgroundMode === "free" || node.bgMode === "free" || JSON.stringify(node).includes('"free"'), "a háttér nem jön vissza", node);
  check(field(node, "textColor", "textCol") === 15 && node.fill === 7, "a szöveg színe változott, a kitöltés nem", node);
  await shot("valaszto-szoveg");
  await press("Keret nélkül"); await sleep(1500);
  node = await stored("c7");
  check(!JSON.stringify(node).includes('"free"') && node.fill === 7 && (field(node, "textColor", "textCol") ?? 1) === 1, "a háttér a korábbi színével, automatikus betűszínnel", node);
  await menu("dot"); await press("Szín színválasztó");
  check((await swatches())[0][0] === "Automatikus szín", "csomópont: automatikus szín");
  await shot("valaszto-csomopont");
  await chrome.send("Input.dispatchKeyEvent", {type: "keyDown", key: "Escape", code: "Escape", windowsVirtualKeyCode: 27}); await sleep(300);

  if (!await js(`!!document.querySelector(".canvas-inspector")`)) { await js(`document.querySelector(".sidebar-open-canvas").click()`); await sleep(600); }
  await press("Megjelenés");
  await press("Munkalap háttérszíne színválasztó");
  check((await swatches()).map(i => i[0]).join() === theme.canvases.map(c => c.name).join(), "a négy vászonszín", await swatches());
  await press("Zsálya");
  check(await js(`getComputedStyle(document.querySelector(".canvas-area")).backgroundColor`) === "rgb(244, 248, 244)", "a vászon színe vált");
  await shot("vaszonszin");
  for (const [id, palette] of [[1, 1], [1, 11], [1, 10], [3], [4], [6], [8]]) {
    await choose("Téma", id);
    if (palette) await choose("Paletta", palette);
    const popup = value => js(`document.querySelector(".appearance-popup-column").style.visibility = "${value}"`);
    await popup("hidden");
    for (const mode of ["light", "dark"]) { await display(mode); await shot("tema-" + id + "-" + (palette ?? 1) + "-" + mode); }
    await popup("");
    await display("light");
  }
  // A téma nélküli vászonszín (Zsálya) más témában az alapra vált.
  check((await js(`fetch("/api/worksheet/${home}").then(r => r.json())`)).background == null, "témaváltáskor az alap vászonszín");
  // Kattintás az üres vászonra: a vászonpanel és a Megjelenés ablak bezárul.
  const open = () => js(`[".canvas-inspector", ".appearance-popup-column"].filter(s => document.querySelector(s)).length`);
  check(await open() === 2, "mindkét panel nyitva");
  for (const type of ["mousePressed", "mouseReleased"]) await chrome.send("Input.dispatchMouseEvent", {type, x: 1300, y: 750, button: "left", buttons: type === "mousePressed" ? 1 : 0, clickCount: 1});
  await sleep(500);
  check(await open() === 0, "a vászonra kattintva mindkettő bezárul", await open());
} catch (error) { failed++; console.log("✘ " + (error.stack ?? error)); }
finally { await chrome.close?.(); console.log(failed ? failed + " hiba" : "chrome-colors.mjs: rendben"); process.exit(failed ? 1 : 0); }
