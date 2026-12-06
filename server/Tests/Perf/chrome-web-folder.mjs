// A .web mappa az oldaltérképen (docs/web-frissites-plan.md 5.) Chrome-ban: a fában lenyitható, látszik a tartalma; egy
// fájl „Csere…” pontja a valódi fájlválasztón át cseréli (a régi nevén); átnevezés az űrlappal (szkripttel helyben),
// utána a .web lenyitva marad; új mappa, és a lomtárba tétel után az elem a projekt lomtárában van.
//   node Tests/Perf/chrome-web-folder.mjs      (tesztmódú szerver a 8888-on: thinknodes-debug-test, saját `test/webproba` próbamappa:
//   web-project.mjs – a `test` projektet nem módosítja).
// A próba .web oldalát (`mappa-proba.web`) a szerveren át hozza létre (ZIP-feltöltés), ha még nincs.
import {mkdtempSync, readFileSync, writeFileSync, existsSync, readdirSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {launch, sleep, BASE} from "./chrome.mjs";
import {PROJECT, WEB, ensureWebProject} from "./web-project.mjs";

const project = ensureWebProject();
const read = name => { try { return readFileSync(new URL(name, project), "utf8"); } catch { return null; } };
const nonce = Date.now();
const work = mkdtempSync(join(tmpdir(), "tn-web-folder-"));
const replacement = join(work, "valami-mas-nev.css");
writeFileSync(replacement, "body{color:red} /* " + nonce + " */");

const chrome = await launch();
try {
  await chrome.open(BASE + "/" + PROJECT + "/?map", "document.querySelector('#sitemap')");
  await sleep(1000);
  // A próba .web: index.html, css/stilus.css – minden futás elején ugyanígy (a korábbi futás átnevezése visszaáll).
  await chrome.js(`(async () => {
    const csrf = document.querySelector("#sitemap").dataset.csrf;
    const {zipFolder} = await import("/folder-upload.js");
    const archive = await zipFolder({files: [{path: "index.html", file: new File(["<link rel=stylesheet href=css/stilus.css><p>mappa</p>"], "index.html")},
      {path: "css/stilus.css", file: new File(["body{}"], "stilus.css")}]});
    const exists = (await fetch("/${PROJECT}/mappa-proba.web/")).status !== 404;
    await fetch(exists ? "/api/web-replace/${PROJECT}?web=${WEB("mappa-proba.web")}" : "/api/web-archive/${PROJECT}?name=mappa-proba.web.zip", {method: "POST",
      headers: {"X-CSRF-Token": csrf, "Content-Type": "application/zip"}, body: archive});
  })()`);
  await chrome.open(BASE + "/" + PROJECT + "/?map", `document.querySelector('#sitemap [data-web="${WEB("mappa-proba.web")}"]')`);
  await sleep(800);

  // Lenyitás (a summary-ra kattintva, a link mellett), és a css mappa lenyitása.
  const listed = await chrome.js(`(() => {
    const web = document.querySelector('#sitemap [data-web="${WEB("mappa-proba.web")}"] > details.tree-web');
    web.open = true;
    const css = web.querySelector('details[data-web-key="${WEB("mappa-proba.web/css")}"]');
    css.open = true;
    return {names: [...web.querySelectorAll(".file-name span, .tree-web-name > span")].map(e => e.textContent),
      link: web.querySelector('a.file-name[href$="/css/stilus.css"]')?.getAttribute("href")};
  })()`);

  // Csere: a fájl „⋯” menüje → „Csere…”, valódi egérkattintással. A fájlválasztó ablakát a próba egy kész fájllal
  // helyettesíti (a CDP-s elfogás ebben a Chrome-ban nem jelez); a választás utáni út az oldal saját kódja.
  await chrome.js(`(() => {
    const original = HTMLInputElement.prototype.click;
    HTMLInputElement.prototype.click = function () {
      if (this.type !== "file") return original.call(this);
      window.__chooserOpened = true;
      const transfer = new DataTransfer();
      transfer.items.add(new File([${JSON.stringify(readFileSync(replacement, "utf8"))}], "valami-mas-nev.css", {type: "text/css"}));
      this.files = transfer.files;
      this.dispatchEvent(new Event("change"));
    };
  })()`);
  const click = async selector => {
    const point = await chrome.js(`(() => { const element = document.querySelector(${JSON.stringify(selector)}); element.scrollIntoView({block: "center"});
      const box = element.getBoundingClientRect(); return {x: box.x + box.width / 2, y: box.y + box.height / 2}; })()`);
    await sleep(200);
    for (const type of ["mousePressed", "mouseReleased"]) await chrome.send("Input.dispatchMouseEvent", {type, x: point.x, y: point.y, button: "left", buttons: type === "mousePressed" ? 1 : 0, clickCount: 1});
    await sleep(400);
  };
  const row = `#sitemap .file-grid > li:has(a.file-name[href$="/css/stilus.css"])`;
  await click(row + " .file-actions > summary");
  await click(row + " .web-upload-open");
  const opened = await chrome.js("!!window.__chooserOpened");
  for (let i = 0; i < 20 && !read("mappa-proba.web/css/stilus.css")?.includes(String(nonce)); i++) await sleep(250);
  await sleep(800);
  const replacedText = read("mappa-proba.web/css/stilus.css"), strayName = read("mappa-proba.web/css/valami-mas-nev.css");
  const afterReplace = await chrome.js(`!!document.querySelector('#sitemap [data-web="${WEB("mappa-proba.web")}"] > details.tree-web')?.open`);

  // Átnevezés az űrlappal (szkripttel helyben), új mappa, majd lomtárba.
  const submit = async (selector, value) => chrome.js(`(() => {
    const form = document.querySelector(${JSON.stringify(selector)});
    if (!form) return false;
    if (${JSON.stringify(value)} !== null) form.querySelector('input[name="value"]').value = ${JSON.stringify(value)};
    form.requestSubmit();
    return true;
  })()`);
  const formFor = (action, path) => `#sitemap form[action="/api/web-form/${PROJECT}"]:has(input[name="action"][value="${action}"]):has(input[name="web"][value="${WEB("mappa-proba.web")}"]):has(input[name="path"][value="${path}"])`;
  const renamed = await submit(formFor("rename", "index.html"), "kezdo.html");
  for (let i = 0; i < 20 && read("mappa-proba.web/kezdo.html") === null; i++) await sleep(250);
  await sleep(1500);
  const afterRename = await chrome.js(`(() => { const web = document.querySelector('#sitemap [data-web="${WEB("mappa-proba.web")}"] > details.tree-web');
    return {open: !!web?.open, listed: !!web?.querySelector('a.file-name[href$="/kezdo.html"]')}; })()`);
  const made = await submit(formFor("mkdir", ""), "kepek");
  for (let i = 0; i < 20 && !existsSync(new URL("mappa-proba.web/kepek", project)); i++) await sleep(250);
  await sleep(1500);
  chrome.js(`window.confirm = () => true`);
  const trashed = await submit(formFor("trash", "css/stilus.css"), null);
  for (let i = 0; i < 20 && read("mappa-proba.web/css/stilus.css") !== null; i++) await sleep(250);
  await sleep(500);
  // A lomtár projektszintű: a projekt gyökerének oldaltérképén látszik.
  const trash = await chrome.js(`(async () => (await fetch("/${PROJECT.split("/")[0]}/?map&tab=set")).text())()`);

  console.log(JSON.stringify({listed, opened: !!opened, afterReplace, renamed, afterRename, made, trashed}, null, 2));
  const checks = [
    ["a .web lenyitva: a mappája és a fájljai látszanak", ["css", "index.html", "stilus.css"].every(name => listed.names.includes(name)) && listed.link === "/" + PROJECT + "/mappa-proba.web/css/stilus.css"],
    ["Csere…: a fájlválasztó nyílik, a választott fájl a régi nevén kerül a helyére", !!opened && replacedText?.includes(String(nonce)) && strayName === null],
    ["a csere után a .web lenyitva marad", afterReplace],
    ["átnevezés űrlappal: a fájl új néven, a fában is", renamed && read("mappa-proba.web/kezdo.html") !== null && read("mappa-proba.web/index.html") === null && afterRename.listed],
    ["az átnevezés után a .web lenyitva marad", afterRename.open],
    ["új mappa a .web-ben", made && existsSync(new URL("mappa-proba.web/kepek", project))],
    ["lomtárba: eltűnt, és a lomtárban a .web-beli útvonalán látszik", trashed && read("mappa-proba.web/css/stilus.css") === null && trash.includes("mappa-proba.web/css/stilus.css")],
    ["nem maradt ideiglenes feltöltés", readdirSync(new URL("mappa-proba.web/css/", project)).every(name => !name.startsWith(".tn-upload-"))],
  ];
  for (const [name, ok] of checks) console.log((ok ? "ok    " : "HIBA  ") + name);
  process.exitCode = checks.every(([, ok]) => ok) ? 0 : 1;
} finally { await chrome.close?.(); }
