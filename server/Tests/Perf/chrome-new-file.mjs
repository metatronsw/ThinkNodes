// Az egységes fájlböngésző (új fájl, beillesztés, link), a vászon helyi menüje és panelje, a Tulajdonságok panel (betűszín,
// letöltés, Log létrehozása) valódi Chrome-ban, valódi egérrel és billentyűkkel.
// Tesztmódú szerver kell (`--test`). Próbalapok: `test/uj_fajl`, futásonként új mappában (megmaradnak). Futtatás: node Tests/Perf/chrome-new-file.mjs [képek mappája]
import {launch, openEditor, input, sleep, BASE} from "./chrome.mjs";
import {writeFileSync} from "node:fs";

const shots = process.argv[2], stamp = Date.now().toString(36);
const chrome = await launch(), io = input(chrome), {js} = chrome;
let failed = 0;
const check = (ok, label, detail) => { console.log((ok ? "✔ " : "✘ ") + label + (ok || detail === undefined ? "" : " – " + JSON.stringify(detail))); if (!ok) failed++; };
const shot = async name => { if (shots) writeFileSync(shots + "/" + name + ".png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png"})).result.data, "base64")); };
const center = code => js(`(() => { const e = ${code}; if (!e) return null; const b = e.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; })()`);
const named = label => `[...document.querySelectorAll("button, input, select")].filter(e => e.getClientRects().length).find(e => (e.getAttribute("aria-label") ?? "") === ${JSON.stringify(label)} || e.textContent.trim() === ${JSON.stringify(label)})`;
async function press(label) { const at = await center(named(label)); if (!at) throw Error("Nincs ilyen gomb: " + label); await io.click(...at); await sleep(500); }
const type = async text => { await chrome.send("Input.insertText", {text}); await sleep(200); };
async function menu(x, y) { await io.mouse("mouseMoved", x, y); await io.mouse("mousePressed", x, y, 2, "right"); await sleep(40); await io.mouse("mouseReleased", x, y, 0, "right"); await sleep(500); }
const labels = scope => js(`[...document.querySelectorAll(${JSON.stringify(scope)})].map(e => e.getAttribute("aria-label") || e.textContent.trim())`);
// Szabad hely a vásznon (a korábbi futások dobozai a lapon maradnak): a dobozoktól és a paneltől legalább 30 px-re.
const free = () => js(`(() => { const used = [...document.querySelectorAll(".editor-canvas [data-node], .canvas-inspector")].map(e => e.getBoundingClientRect());
  for (let y = 120; y < innerHeight - 160; y += 20) for (let x = innerWidth - 420; x > 400; x -= 20) if (used.every(r => x < r.left - 30 || x > r.right + 30 || y < r.top - 60 || y > r.bottom + 60)) return [x, y];
  return null; })()`);
const status = () => js(`document.querySelector("dialog[open] .file-browser-status")?.textContent`);

try {
  // Futásonként friss próbalap a `test/uj_fajl` mappában (a mappa az első futáskor készül el).
  await openEditor(chrome, "test", "", 1500);
  const home = await js(`(async () => {
    const csrf = document.querySelector("[data-csrf]").dataset.csrf;
    const make = async (parent, name) => (await (await fetch("/api/create/" + parent, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({kind: "folder", name})})).json()).address;
    if (!(await fetch("/api/browse/test/uj_fajl")).ok) await make("test", "Új fájl");
    return (await make("test/uj_fajl", "Futás ${stamp}")).split("/").filter(Boolean).join("/");
  })()`);
  const homeName = home.split("/").at(-1);
  await chrome.open(BASE + "/open?path=" + home, `!!document.querySelector(".editor-canvas")`);
  await sleep(3000);
  // A lap dobozai a mentett fájlból (a vásznon kívüli dobozok a DOM-ban nem mindig vannak benne); `added`: az új doboz.
  const nodes = () => js(`fetch("/api/worksheet/${home}").then(r => r.json()).then(s => s.nodes)`);
  let known = new Set();
  const added = async () => { const fresh = (await nodes()).filter(n => !known.has(n.id)); known = new Set((await nodes()).map(n => n.id)); return fresh; };

  await menu(...await free());
  const main = await labels(".quick-tools-above button"), opposite = await labels(".quick-tools-opposite button");
  check(opposite.length === 1 && opposite[0] === "Ping" && !main.includes("Ping"), "a Ping külön áll", {main, opposite});
  check(main.includes("Files") && !main.some(label => /Új munkalap|Új mappa|mappa fájljai/.test(label)), "a vászonmenü gombjai", main);
  await shot("vaszonmenu");
  // A menü láthatatlan befoglaló négyzetén belül, de gombon kívül kattintva is bezárul.
  const gap = await js(`(() => { const q = document.querySelector(".quick-tools"); if (!q) return null; const all = [...q.querySelectorAll("button")].map(b => b.getBoundingClientRect()).filter(r => r.width);
    const l = Math.min(...all.map(r => r.left)), t = Math.min(...all.map(r => r.top)), R = Math.max(...all.map(r => r.right)), B = Math.max(...all.map(r => r.bottom));
    for (let y = t + 4; y < B; y += 4) for (let x = l + 4; x < R; x += 4) { const e = document.elementFromPoint(x, y); if (e && !e.closest(".quick-tools, .context-menu")) return [x, y]; } return null; })()`);
  check(!!gap, "a menü gombjai közti hely a vászoné", gap);
  if (gap) { await io.click(...gap); await sleep(500); check(await js(`!document.querySelector(".quick-tools")`), "a gombok közé kattintva a menü bezárul"); await menu(...await free()); }
  await press("Files"); await sleep(600);
  check(await js(`document.activeElement?.getAttribute("aria-label") === "Fájlnév kiterjesztés nélkül"`), "a név mezője aktív");
  const formats = await js(`[...${named("Formátum")}.options].map(o => o.value)`);
  check(formats.join() === "txt,md,csv,xml,json,js,mjs,swift,html,css,sh", "formátumok", formats);
  await type("jegyzet.txt");
  check(/Csak nevet/.test(await status() ?? "") && await js(`${named("Létrehozás")}.disabled`), "kiterjesztés nem írható be", await status());
  // Új mappa az ablakból: a tallózó belép a mappába.
  await press("Új mappa"); await sleep(400);
  await type("Próba " + stamp); await sleep(900);
  await js(`[...document.querySelectorAll("dialog[open]")].at(-1).querySelector("button[type=submit]").click()`); await sleep(1200);
  const place = await js(`document.querySelector("dialog[open] .file-browser-path").textContent`);
  check(place.includes("/proba_" + stamp), "az új mappába lép", place);
  await js(`${named("Fájlnév kiterjesztés nélkül")}.select()`); await type("jegyzet");
  await js(`(() => { const s = ${named("Formátum")}; s.value = "md"; s.dispatchEvent(new Event("change")); })()`);
  check(await status() === "jegyzet.md", "a teljes fájlnév látszik", await status());
  await shot("uj_fajl");
  await press("Létrehozás"); await sleep(2500);
  check(await js(`!document.querySelector("dialog[open]")`), "létrehozás után az ablak bezárul");
  const placed = await added();
  check(placed.length === 1, "a fájl doboza a vásznon van", placed);
  check(await js(`!document.querySelector(".canvas-status[data-level=error], .canvas-status.error")`), "nincs hibaüzenet", await js(`document.querySelector(".canvas-status")?.textContent`));
  const id = placed[0].id;
  const saved = await js(`fetch("/api/browse/${home}/proba_${stamp}").then(r => r.json()).then(l => l.entries.map(e => e.name))`);
  check(saved.includes("jegyzet.md"), "a fájl a választott mappában van", saved);

  // Újranyitva az utolsó mappában áll; ugyanaz a név ugyanott foglalt.
  await menu(...await free()); await press("Files"); await sleep(700);
  check((await js(`document.querySelector("dialog[open] .file-browser-path").textContent`)).endsWith("proba_" + stamp), "az utoljára nyitott mappában nyílik");
  await js(`${named("Fájlnév kiterjesztés nélkül")}.focus()`); await type("jegyzet");
  await js(`(() => { const s = ${named("Formátum")}; s.value = "md"; s.dispatchEvent(new Event("change")); })()`);
  check(/már van/.test(await status()), "foglalt név jelzése", await status());
  // Files: a listában kijelölt fájl → Beillesztés aktív, Létrehozás inaktív; a névmezőbe lépve fordítva.
  check(await js(`[...document.querySelectorAll("dialog[open] .file-browser-row")].find(b => b.textContent.includes("jegyzet.md")).disabled`), "a lapon lévő szöveges fájl halvány a Files panelen is");
  // Egy még nem használt fájl a lap mappájában (feljebb lépve): kijelölve beilleszthető.
  await js(`fetch("/api/attachment/${home}?name=valaszt.txt", {method: "POST", headers: {"Content-Type": "application/octet-stream", "X-CSRF-Token": document.querySelector("[data-csrf]").dataset.csrf}, body: "x"})`); await sleep(300);
  await js(`[...document.querySelectorAll("dialog[open] .file-browser-path button")].find(b => b.textContent === "${homeName}").click()`); await sleep(700);
  await js(`[...document.querySelectorAll("dialog[open] .file-browser-row")].find(b => b.textContent.includes("valaszt.txt")).click()`); await sleep(200);
  check(await js(`!${named("Beillesztés")}.disabled && ${named("Létrehozás")}.disabled`), "kijelölt fájlnál a Beillesztés aktív");
  // Vissza a próbamappába (a következő megnyitás ott folytatja).
  await js(`[...document.querySelectorAll("dialog[open] .file-browser-row")].find(b => b.textContent.trim() === "proba_${stamp}").click()`); await sleep(700);
  await js(`${named("Fájlnév kiterjesztés nélkül")}.focus()`); await sleep(100);
  await js(`${named("Fájlnév kiterjesztés nélkül")}.select()`); await type("masik");
  check(await js(`${named("Beillesztés")}.disabled && !${named("Létrehozás")}.disabled`), "a névmezőben a Létrehozás aktív");
  await press("Bezárás");

  // A doboz Tulajdonságok panelje: helye a menüben, betűszín, címke.
  await io.key("Escape"); await sleep(600);   // az új fájl azonnal szerkeszthető: előbb kilépés
  const at = await center(`document.querySelector('.editor-canvas [data-node="${id}"]')`);
  await menu(...at); await sleep(500);
  const last = await js(`(() => { const rows = new Map(); for (const b of document.querySelectorAll(".quick-tools-above button")) { const r = b.getBoundingClientRect(), y = Math.round(r.y); if (r.width) rows.set(y, [...(rows.get(y) ?? []), [r.x, b.getAttribute("aria-label")]]); }
    return [...rows].sort((a, b) => a[0] - b[0]).map(([, row]) => row.sort((a, b) => a[0] - b[0]).map(item => item[1])); })()`);
  check(last.at(-1)[0] === "Tulajdonságok", "a Tulajdonságok a legalsó sor első gombja", last);
  check(!last.flat().includes("Szövegszín színválasztó") && last.flat().includes("Kiemelés"), "betűszín nincs, kiemelés van", last);
  await shot("dobozmenu");
  await press("Tulajdonságok");
  const ink = await js(`${named("Betűszín (#rrggbb)")}.value`);
  check(/^#[0-9a-f]{6}$/i.test(ink), "a betűszín hexa kódja látszik", ink);
  await shot("tulajdonsagok");
  await io.click(...await center(named("Betűszín (#rrggbb)"))); await js(`${named("Betűszín (#rrggbb)")}.select()`);
  await type("c02"); await io.key("Enter"); await sleep(1200);
  check(await js(`${named("Betűszín (#rrggbb)")}.value`) === "#cc0022", "a beírt szín megmarad");
  const stored = async () => (await nodes()).find(n => n.id === id);
  let box = await stored();
  check(box.textCol === "#cc0022", "a szín elmentve", box);
  check(box.file.filename === "jegyzet.md" && box.file.source === home.split("/").slice(1).join("/") + "/proba_" + stamp, "a doboz a választott mappa fájljára hivatkozik", box.file);
  await press("Automatikus"); await sleep(1000);
  box = await stored();
  check(box.textCol === 1 || box.textCol === undefined, "vissza az automatikus színre", box.textCol);
  // Letöltés (a Chrome nem menti el, csak az indulását figyeljük) és Log-bejegyzés a panelről.
  const started = [];
  chrome.listeners.push(m => { if (/downloadWillBegin/.test(m.method)) started.push(m.params.suggestedFilename); });
  await chrome.send("Page.setDownloadBehavior", {behavior: "deny"});
  check((await labels(".properties-panel button")).at(-1) === "File letöltése", "a letöltés a panel legalsó sora");
  await press("File letöltése"); await sleep(1500);
  check(started[0] === "jegyzet.md", "a letöltés elindul", started);
  await press("Log létrehozása"); await sleep(500);
  await type("Próbabejegyzés " + stamp); await shot("log-letrehozasa");
  await press("Létrehozás"); await sleep(1500);
  const log = await js(`fetch("/api/track/test").then(r => r.json()).then(t => t.snapshot.tickets.find(x => x.title === "Próbabejegyzés ${stamp}"))`);
  check(log?.text?.includes("#" + id) || JSON.stringify(log ?? "").includes(id), "a bejegyzés a Logban van, hivatkozással a dobozra", log);

  // Vászonpanel: közös háttér, kétoszlopos, 32 px magas gombok; a Chat a Log mellett.
  if (!await js(`!!document.querySelector(".canvas-inspector")`)) { await js(`document.querySelector(".sidebar-open-canvas").click()`); await sleep(700); }
  const sizes = await js(`[...document.querySelectorAll(".canvas-inspector .panel-actions > .button")].map(b => { const r = b.getBoundingClientRect(); return [b.textContent.trim(), Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height), b.scrollWidth <= b.clientWidth + 1]; })`);
  check(sizes.every(b => b[4] === 32 && b[5]), "minden panelgomb 32 px magas, a felirata kifér", sizes);
  const logAt = sizes.findIndex(b => b[0].startsWith("Log")), chat = sizes[logAt - 1];
  check(chat[0] === "Chat" && chat[2] === sizes[logAt][2] && chat[3] === sizes[logAt][3], "a Chat a Log előtt, egyforma méretben", sizes);
  await shot("vaszonpanel");

  // Beillesztés: kattintásra csak kijelöl; a nem választható elem halvány; szűrés; dupla kattintásra beilleszt.
  await press("Tallózás"); await sleep(700);
  const rowOf = name => `[...document.querySelectorAll("dialog[open] .file-browser-row")].find(r => r.title.split(" – ")[0] === ${JSON.stringify(name)})`;
  check(await js(`${named("Beillesztés")}.disabled`), "kijelölés nélkül nem illeszthető be");
  check(await js(`${rowOf("jegyzet.md")}.disabled && ${rowOf("jegyzet.md")}.title.includes("már a lapon van")`), "a lapon már szereplő szöveges fájl halvány, nem választható");
  check(!await js(`!!${rowOf("jegyzet.md")}.querySelector(".file-browser-uses")`), "egy lapon szereplő fájlnál nincs lapszám");
  const order = await js(`(() => { const texts = s => [...document.querySelectorAll("dialog[open] " + s)].map(e => e.getAttribute("aria-label") || e.textContent.trim()); return [texts(".file-browser-bar > *"), texts(".file-browser-footer > button")]; })()`);
  check(order[0].join() === "Projekt,Közös könyvtár,Más projekt fájljai,Szűrés ebben a mappában,Új mappa" && order[1].join() === "Törlés,Beillesztés", "felső sor és alsó gombok rendje", order);
  await shot("beillesztes");
  await js(`document.querySelector("dialog[open] .file-browser-row:not(:disabled)").focus()`);   // a listából (a lapon lévő fájl sora halvány)
  await io.key("Backspace"); await sleep(700);
  check((await js(`document.querySelector("dialog[open] .file-browser-path").textContent`)).endsWith(homeName), "Backspace: egy szinttel feljebb");
  check(await js(`[...document.querySelectorAll("dialog[open] .file-browser-row")].filter(r => r.disabled).map(r => r.textContent.trim()).includes("${homeName}.thnode")`), "a megnyitott munkalap látszik, de nem választható");
  await js(`${named("Szűrés ebben a mappában")}.focus()`); await type("proba_" + stamp); await sleep(200);
  check(await js(`document.querySelectorAll("dialog[open] .file-browser-row").length`) === 1, "szűrés a mappában");
  await io.key("Enter"); await sleep(700);
  await io.click(...await center(rowOf("jegyzet.md")), {count: 2}); await sleep(2000);
  const inserted = await added();
  check(await js(`!!document.querySelector("dialog[open]")`) && inserted.length === 0, "a lapon lévő fájl nem illeszthető be újra (a halvány sor nem választ)", inserted);
  await press("Bezárás");

  // Közös könyvtár lapja, vissza a projektre.
  await press("Tallózás"); await sleep(500); await press("Közös könyvtár"); await sleep(500);
  check((await js(`document.querySelector("dialog[open] .file-browser-path").textContent`)).startsWith("Közös könyvtár"), "a közös könyvtár lapja");
  await press("Projekt"); await sleep(500); await press("Bezárás");
  // Publikus jog a jobb gombos menüből (a lepke a sor végén), be és ki.
  await js(`(async () => { const csrf = document.querySelector("[data-csrf]").dataset.csrf;
    await fetch("/api/attachment/${home}?name=adat.csv", {method: "POST", headers: {"Content-Type": "application/octet-stream", "X-CSRF-Token": csrf}, body: "név;érték\\nalma;3\\n"}); })()`);
  // Egy másik munkalap beillesztve link doboz lesz.
  const other = await js(`(async () => (await (await fetch("/api/create/${home}", {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": document.querySelector("[data-csrf]").dataset.csrf}, body: JSON.stringify({kind: "sheet", name: "Masik lap"})})).json()).path)()`);
  await press("Tallózás"); await sleep(700);
  const crumb = `[...document.querySelectorAll("dialog[open] .file-browser-path button")].find(b => b.textContent === "${homeName}")`;
  if (await js(`!!${crumb}`)) { await io.click(...await center(crumb)); await sleep(700); }
  check(await js(`${rowOf("adat.csv")}.querySelector(".file-browser-uses")?.textContent`) === "⌀", "a lapon sehol nem szereplő fájl jele ⌀", await js(`${rowOf("adat.csv")}.querySelector(".file-browser-uses")?.textContent`));
  check(await js(`[...document.querySelectorAll("dialog[open] .file-browser-row")].some(r => /\\.thnode$/.test(r.textContent.trim()))`), "a munkalap a .thnode kiterjesztéssel látszik");
  await io.click(...await center(rowOf("adat.csv"))); await sleep(200);
  check(await js(`!!document.querySelector("dialog[open]") && ${rowOf("adat.csv")}.getAttribute("aria-pressed") === "true" && !${named("Beillesztés")}.disabled`), "egy kattintás csak kijelöl");
  check(!(await status()).includes("adat.csv"), "a kijelölt fájl neve nem ismétlődik az alsó sorban", await status());
  check(await js(`(() => { const r = ${rowOf("adat.csv")}, m = r.querySelector(".file-browser-uses").getBoundingClientRect(); return r.getBoundingClientRect().right - m.right < 12; })()`), "a lapszám a sor végén áll");
  const open = () => js(`!!${rowOf("adat.csv")}?.querySelector('use[href$="#butterfly"]')`);
  for (const [label, expected] of [["Publikus jog hozzáadása", true], ["Publikus jog elvétele", false]]) {
    await menu(...await center(rowOf("adat.csv"))); await press(label); await sleep(700);
    check(await open() === expected, label);
  }
  await shot("beillesztes-hianyzo");
  const sheetName = decodeURIComponent(other.split("/").filter(Boolean).at(-1));
  await io.click(...await center(rowOf(sheetName))); await press("Beillesztés"); await sleep(2000);
  const linkBox = await added();
  check(linkBox.length === 1 && linkBox[0].link?.kind === "sheet" && linkBox[0].link.target.endsWith(sheetName), "a másik munkalapból link doboz lesz", linkBox);
  await shot("munkalap-link");
  // Táblázat forrása (`pick`): csak a CSV / TSV választható.
  await io.key("Enter"); await sleep(400); await type("/táblázat"); await io.key("Enter"); await sleep(700);
  await press("Projektfájlból…"); await sleep(700);
  check(await js(`!${rowOf("adat.csv")}.disabled`), "a CSV választható");
  await shot("tablazat-forras");
  await js(`${rowOf("proba_" + stamp)}.scrollIntoView({block: "center"})`); await sleep(200);
  await io.click(...await center(rowOf("proba_" + stamp))); await sleep(700);
  check(await js(`${rowOf("jegyzet.md")}?.disabled`), "más fájl halvány, nem választható", await js(`document.querySelector("dialog[open] .file-browser-path").textContent`));
  await io.click(...await center(`[...document.querySelectorAll("dialog[open] .file-browser-row")][0]`)); await sleep(700);
  await io.click(...await center(rowOf("adat.csv"))); await press("Kiválasztás"); await sleep(2500);
  const table = await added();
  check(table.length === 1 && /table/.test(JSON.stringify(table)), "táblázat a kiválasztott CSV-ből", table);
  // Link: kijelölés nélkül a mappa, hibás webcímre jelzés.
  const empty = await free();
  await io.click(...empty); await sleep(300);
  await io.click(...empty, {count: 2}); await sleep(900); await type("Linkes"); await io.key("Escape"); await sleep(900);
  const plain = (await added())[0].id;
  // Sima doboz: a példány a legalsó sor második gombja; a nagybetűs szöveg félkövér.
  const plainAt = `document.querySelector('.editor-canvas [data-node="${plain}"]')`;
  await io.key("Escape"); await sleep(300); await menu(...await center(plainAt));
  const bottom = await js(`(() => { const all = [...document.querySelectorAll(".quick-tools-above button")].map(b => [b.getBoundingClientRect(), b.getAttribute("aria-label")]).filter(([r]) => r.width), y = Math.max(...all.map(([r]) => r.y)); return all.filter(([r]) => Math.abs(r.y - y) < 2).sort((a, b) => a[0].x - b[0].x).map(([, l]) => l); })()`);
  check(bottom[0] === "Tulajdonságok" && /[Pp]éldány/.test(bottom[1]), "a példány a legalsó sor 2. gombja", bottom);
  const upper = await js(`[...document.querySelectorAll(".quick-tools-above button")].map(b => b.getAttribute("aria-label")).find(l => /nagybet/i.test(l))`);
  await press(upper); await sleep(1200); await io.key("Escape"); await sleep(400);
  const weight = await js(`(() => { const t = ${plainAt}.querySelector("text.node-text tspan"); return t && [getComputedStyle(t).fontWeight, t.textContent]; })()`);
  check((await nodes()).find(n => n.id === plain).uppercase === true && weight?.[0] === "700", "a nagybetűs szöveg félkövér", weight);
  await shot("nagybetus");
  await io.click(...await free()); await sleep(400);
  await menu(...await center(`document.querySelector('.editor-canvas [data-node="${plain}"]')`));
  await press("Tulajdonságok"); await press("+ link"); await sleep(700);
  check(/A mappa főlapja/.test(await status()) && !await js(`${named("Link")}.disabled`), "link: alapból a mappa főlapja", await status());
  await shot("link");
  await js(`${named("Külső webcím")}.focus()`); await type("pelda");
  check(/http/.test(await status()) && await js(`${named("Link")}.disabled`), "hibás webcím jelzése", await status());
  await js(`${named("Külső webcím")}.select()`); await type("https://example.org/"); await press("Link"); await sleep(1200);
  const linked = (await nodes()).find(n => n.id === plain)?.link;
  check(linked?.kind === "url" && linked.target === "https://example.org/", "a külső link elmentve", linked);
  // A ceruza a külső szerkesztőt nyitja (.md).
  await io.click(...await free()); await sleep(400);
  await menu(...await center(`document.querySelector('.editor-canvas [data-node="${id}"]')`)); await press("Szerkesztés külön ablakban"); await sleep(2500);
  check((await js("location.search")).includes("md=" + encodeURIComponent(id)), "a ceruza külön ablakban nyit", await js("location.href"));
  await shot("kulso-szerkeszto");
} catch (error) { failed++; console.log("✘ " + error.message); await shot("hiba"); }
finally { await chrome.close(); }
console.log(failed ? failed + " hibás" : "chrome-new-file.mjs: rendben");
process.exitCode = failed ? 1 : 0;
