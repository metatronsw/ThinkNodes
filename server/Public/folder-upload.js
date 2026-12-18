// Teljes mappa feltöltése (ráejtés vagy „Mappa feltöltése” gomb) az oldaltérképen (sitemap.js) és a szerkesztőben
// (editor.js). A mappa a böngészőben olvasódik be (a rejtett fájlok nélkül). Ha weboldal van benne (index.html, vagy a
// gyökérben egyetlen .html), a felhasználó választ: weboldalként (.web) vagy fájlokként.
// - Weboldalként: a böngésző tömörítés nélküli ZIP-et készít belőle, és a meglévő /api/web-archive kapja (legfeljebb
//   100 MiB, 5000 fájl) – a .web mappa a cél mappájába kerül, a neve a mappa neve.
// - Fájlokként: a cél mappában új, lap nélküli almappa készül a mappa nevével (ASCII fizikai név, foglaltnál `-2`;
//   /api/folder `new-folder`), alatta a szerkezet megmarad; a fájlok egyenként töltődnek fel (12 MiB-ig /api/attachment,
//   fölötte streamelve /api/folder-upload). A .thnode fájlokból lap lesz a saját mappájában (/api/sheet-upload).

import {closeHeader} from "./panel-close.js";
const smallUpload = 12 * 1024 * 1024;
const webLimit = 100 * 1024 * 1024, webEntries = 5000;
const maxFiles = 2000, maxFolders = 300;
const hidden = name => name.startsWith(".") || name === "__MACOSX" || name === "Thumbs.db" || name === "desktop.ini";

// A ráejtett mappák (a `drop` eseményben, szinkron kell kiolvasni őket) és a mellettük ejtett sima fájlok.
export function droppedItems(dataTransfer) {
  const folders = [], files = [];
  const items = [...(dataTransfer?.items ?? [])].filter(item => item.kind === "file");
  if (!items.length || typeof items[0].webkitGetAsEntry !== "function") return {folders, files: [...(dataTransfer?.files ?? [])]};
  for (const item of items) {
    const entry = item.webkitGetAsEntry();
    if (entry?.isDirectory) folders.push(entry);
    else { const file = item.getAsFile(); if (file) files.push(file); }
  }
  return {folders, files};
}

// Mappa beolvasása: {name, files: [{path, file}], dirs: [relatív út]} – a `path` a mappán belüli út (`kepek/a.png`).
export async function readFolder(entry) {
  const result = {name: entry.name, files: [], dirs: []};
  const entries = directory => new Promise((resolve, reject) => {
    const reader = directory.createReader(), all = [];
    const next = () => reader.readEntries(batch => { if (!batch.length) resolve(all); else { all.push(...batch); next(); } }, reject);
    next();
  });
  const file = item => new Promise((resolve, reject) => item.file(resolve, reject));
  async function visit(directory, prefix) {
    for (const item of await entries(directory)) {
      if (hidden(item.name)) continue;
      const path = prefix + item.name;
      if (item.isDirectory) {
        result.dirs.push(path);
        if (result.dirs.length > maxFolders) throw Error("A mappában legfeljebb " + maxFolders + " almappa lehet.");
        await visit(item, path + "/");
      } else if (item.isFile) {
        result.files.push({path, file: await file(item)});
        if (result.files.length > maxFiles) throw Error("A mappában legfeljebb " + maxFiles + " fájl lehet.");
      }
    }
  }
  await visit(entry, "");
  return result;
}

// Mappaválasztóból (`<input webkitdirectory>`): a fájlok `webkitRelativePath` útja a mappa nevével kezdődik.
export function folderFromInput(fileList) {
  const list = [...fileList];
  if (!list.length) return null;
  const name = list[0].webkitRelativePath.split("/")[0] || "mappa";
  const result = {name, files: [], dirs: []}, dirs = new Set();
  for (const file of list) {
    const parts = (file.webkitRelativePath || file.name).split("/").slice(1);
    if (!parts.length || parts.some(hidden)) continue;
    for (let depth = 1; depth < parts.length; depth++) dirs.add(parts.slice(0, depth).join("/"));
    result.files.push({path: parts.join("/"), file});
  }
  if (result.files.length > maxFiles) throw Error("A mappában legfeljebb " + maxFiles + " fájl lehet.");
  if (dirs.size > maxFolders) throw Error("A mappában legfeljebb " + maxFolders + " almappa lehet.");
  result.dirs = [...dirs].sort((a, b) => a.split("/").length - b.split("/").length || a.localeCompare(b));
  return result;
}

// Mappaválasztó megnyitása; eredmény: a beolvasott mappa, vagy null (Mégse).
export function pickFolder() {
  return new Promise((resolve, reject) => {
    const input = document.createElement("input");
    Object.assign(input, {type: "file", hidden: true});
    input.webkitdirectory = true;
    input.addEventListener("change", () => {
      try { resolve(folderFromInput(input.files)); } catch (error) { reject(error); } finally { input.remove(); }
    });
    input.addEventListener("cancel", () => { input.remove(); resolve(null); });
    document.body.append(input);
    input.click();
  });
}

// Weboldal-e (mint a szerver WebArchive.extract): a gyökérben index.html, vagy pontosan egy .html / .htm; ha a gyökérben
// csak egyetlen mappa van, annak tartalma számít.
export function hasWebPage(folder) {
  let prefix = "";
  for (;;) {
    const rootFiles = folder.files.filter(item => item.path.startsWith(prefix) && !item.path.slice(prefix.length).includes("/"))
      .map(item => item.path.slice(prefix.length));
    if (rootFiles.some(name => name.toLowerCase() === "index.html")) return true;
    if (rootFiles.filter(name => /\.html?$/i.test(name)).length === 1) return true;
    const rootDirs = folder.dirs.filter(dir => dir.startsWith(prefix) && !dir.slice(prefix.length).includes("/"));
    if (rootFiles.length || rootDirs.length !== 1) return false;
    prefix = rootDirs[0] + "/";
  }
}

// Kérdés: weboldalként vagy fájlokként. Eredmény: "web", "files" vagy null (Mégse).
export function askFolderMode(folder) {
  return new Promise(resolve => {
    const dialog = document.createElement("dialog");
    dialog.className = "name-dialog folder-upload-dialog panel";
    const form = document.createElement("form");
    form.method = "dialog";
    const heading = document.createElement("h3");
    heading.textContent = "Mappa feltöltése: " + folder.name;
    const text = document.createElement("p");
    text.textContent = "A mappában weboldal van (" + folder.files.length + " fájl). Weboldalként feltöltve megnyitható, "
      + "élő weboldal lesz belőle; fájlokként a fájlok egy új almappába kerülnek.";
    const actions = document.createElement("div");
    actions.className = "name-dialog-actions";
    const button = (label, value, primary) => {
      const element = document.createElement("button");
      Object.assign(element, {type: "submit", value, className: "button" + (primary ? " primary" : ""), textContent: label});
      return element;
    };
    actions.append(button("Fájlokként", "files"), button("Weboldalként", "web", true));
    form.append(heading, text, actions);
    dialog.append(form);
    document.body.append(dialog);
    dialog.addEventListener("close", () => { dialog.remove(); resolve(dialog.returnValue || null); }, {once: true});
    closeHeader(dialog);
    dialog.showModal();
    actions.lastElementChild.focus();
  });
}

// Tömörítés nélküli ZIP (UTF-8 nevekkel) a mappa fájljaiból; a mappa neve nem kerül bele (a ZIP gyökere a mappa).
const crcTable = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();
function crc32(bytes) {
  let crc = 0xffffffff;
  for (let index = 0; index < bytes.length; index++) crc = crcTable[(crc ^ bytes[index]) & 0xff] ^ (crc >>> 8);
  return (crc ^ 0xffffffff) >>> 0;
}
export async function zipFolder(folder) {
  const encoder = new TextEncoder(), parts = [], central = [];
  let offset = 0;
  const header = (size, fill) => { const buffer = new ArrayBuffer(size), view = new DataView(buffer); fill(view); return new Uint8Array(buffer); };
  for (const {path, file} of folder.files) {
    const name = encoder.encode(path);
    const data = new Uint8Array(await file.arrayBuffer());
    const crc = crc32(data), size = data.length;
    // Helyi fejléc: 2.0-s verzió, 11. bit = UTF-8 név, tárolt (0) módszer.
    const local = header(30, view => {
      view.setUint32(0, 0x04034b50, true); view.setUint16(4, 20, true); view.setUint16(6, 0x0800, true);
      view.setUint16(8, 0, true); view.setUint32(10, 0, true); view.setUint32(14, crc, true);
      view.setUint32(18, size, true); view.setUint32(22, size, true); view.setUint16(26, name.length, true); view.setUint16(28, 0, true);
    });
    parts.push(local, name, data);
    central.push(header(46, view => {
      view.setUint32(0, 0x02014b50, true); view.setUint16(4, 20, true); view.setUint16(6, 20, true); view.setUint16(8, 0x0800, true);
      view.setUint16(10, 0, true); view.setUint32(12, 0, true); view.setUint32(16, crc, true);
      view.setUint32(20, size, true); view.setUint32(24, size, true); view.setUint16(28, name.length, true);
      view.setUint32(38, 0, true); view.setUint32(42, offset, true);
    }), name);
    offset += local.length + name.length + size;
  }
  const centralSize = central.reduce((sum, part) => sum + part.length, 0);
  const end = header(22, view => {
    view.setUint32(0, 0x06054b50, true); view.setUint16(8, folder.files.length, true); view.setUint16(10, folder.files.length, true);
    view.setUint32(12, centralSize, true); view.setUint32(16, offset, true);
  });
  return new Blob([...parts, ...central, end], {type: "application/zip"});
}

async function failure(response, fallback) {
  const detail = await response.json().catch(() => ({}));
  return Error(detail.reason || fallback + " (" + response.status + ")");
}

// Weboldalként: `sheet` a lap (vagy mappa) címe, amelynek mappájába a .web kerül. Eredmény: a szerver válasza
// (WebPresentationInfo: reference, title, url).
export async function uploadFolderAsWeb(folder, sheet, csrf) {
  const total = folder.files.reduce((sum, item) => sum + item.file.size, 0);
  if (total > webLimit) throw Error("Weboldalként legfeljebb 100 MiB tölthető fel (ez " + Math.ceil(total / 1048576) + " MiB).");
  if (folder.files.length > webEntries) throw Error("Weboldalként legfeljebb " + webEntries + " fájl tölthető fel.");
  const archive = await zipFolder(folder);
  const response = await fetch("/api/web-archive/" + sheet + "?name=" + encodeURIComponent(folder.name + ".zip"), {
    method: "POST", headers: {"Content-Type": "application/zip", "X-CSRF-Token": csrf ?? ""}, body: archive});
  if (!response.ok) throw await failure(response, "A weboldal feltöltése sikertelen");
  return response.json();
}

// Önálló HTML-fájl (docs/web-frissites-plan.md 2.): saját .web mappát kap (a neve a fájl neve), benne a fájl az eredeti
// nevén – így a Weboldal frissítésével az azonos nevű új változat cseréli.
export const isHTMLFile = file => /\.html?$/i.test(file?.name ?? "");
export function singlePageFolder(file) {
  return {name: file.name.replace(/\.html?$/i, "") || "weboldal", files: [{path: file.name, file}], dirs: []};
}

async function newFolder(parent, name, csrf) {
  const response = await fetch("/api/folder/" + parent, {method: "POST",
    headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf ?? ""},
    body: JSON.stringify({action: "new-folder", name})});
  if (!response.ok) throw await failure(response, "A mappa létrehozása sikertelen");
  const {path} = await response.json();
  if (!path) throw Error("A mappa létrehozása sikertelen.");
  return path;
}

// Fájlokként: `parent` a cél mappa címe (kódolt szegmensekkel). `progress(kész, összes, név)` a haladás.
// Eredmény: {folder: az új almappa címe, uploaded, failed: ["út: ok"]}. A mappák létrehozásának hibája megszakítja.
export async function uploadFolderAsFiles(folder, parent, csrf, progress = () => {}) {
  const top = await newFolder(parent, folder.name, csrf);
  const addresses = new Map([["", top]]);
  for (const dir of folder.dirs) {
    const at = dir.lastIndexOf("/");
    const base = addresses.get(at < 0 ? "" : dir.slice(0, at));
    if (!base) continue;
    addresses.set(dir, await newFolder(base, dir.slice(at + 1), csrf));
  }
  const failed = [];
  let uploaded = 0;
  for (const [index, {path, file}] of folder.files.entries()) {
    progress(index, folder.files.length, path);
    const at = path.lastIndexOf("/");
    const target = addresses.get(at < 0 ? "" : path.slice(0, at)), name = path.slice(at + 1);
    try {
      if (!target) throw Error("a mappája nem jött létre");
      const sheet = /\.thnode$/i.test(name);
      if (sheet && file.size > smallUpload) throw Error("a munkalap legfeljebb 12 MiB lehet");
      const endpoint = sheet ? "/api/sheet-upload/" : file.size <= smallUpload ? "/api/attachment/" : "/api/folder-upload/";
      const response = await fetch(endpoint + target + "?name=" + encodeURIComponent(name), {method: "POST",
        headers: {"X-CSRF-Token": csrf ?? "", "Content-Type": "application/octet-stream"}, body: file});
      if (!response.ok) throw await failure(response, "sikertelen");
      uploaded++;
    } catch (error) { failed.push(path + ": " + error.message); }
  }
  progress(folder.files.length, folder.files.length, "");
  return {folder: top, uploaded, failed};
}

// A teljes folyamat egy mappára: kérdés (ha weboldal), feltöltés. `target`: {folder: a cél mappa címe, sheet: a lap
// címe a .web-hez (alapból a mappa)}. Eredmény: {mode: "web", web} | {mode: "files", ...} | null (Mégse).
export async function uploadFolder(folder, {folder: parent, sheet = parent, csrf, progress} = {}) {
  if (!folder.files.length) throw Error("A(z) „" + folder.name + "” mappa üres.");
  const mode = hasWebPage(folder) ? await askFolderMode(folder) : "files";
  if (!mode) return null;
  if (mode === "web") return {mode, web: await uploadFolderAsWeb(folder, sheet, csrf)};
  return {mode, ...await uploadFolderAsFiles(folder, parent, csrf, progress)};
}
