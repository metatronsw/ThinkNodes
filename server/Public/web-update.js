// Meglévő .web oldal frissítése (docs/web-frissites-plan.md 1.): teljes csere ZIP-ből vagy mappából (a régi változat a
// lomtárba kerül), illetve fájlok összefésülése (azonos nevű fájl cseréje, új fájl a gyökérbe). Szerver:
// /api/web-replace, /api/web-file (WebUpdate.swift). A doboz linkje, a .web neve és publikus joga marad.
import {closeHeader} from "./panel-close.js";
import {hasWebPage, pickFolder, zipFolder} from "./folder-upload.js";

const webLimit = 100 * 1024 * 1024, webEntries = 5000;

// Kérdés: hogyan frissüljön. Eredmény: "zip", "folder", "files" vagy null (Mégse).
function askMode(title) {
  return new Promise(resolve => {
    const dialog = document.createElement("dialog");
    dialog.className = "name-dialog folder-upload-dialog panel";
    const form = document.createElement("form");
    form.method = "dialog";
    const heading = document.createElement("h3");
    heading.textContent = "Weboldal frissítése: " + title;
    const text = document.createElement("p");
    text.textContent = "ZIP vagy mappa: a weboldal teljes tartalma cserélődik, a régi változat a lomtárba kerül. "
      + "Fájlok: az azonos nevű fájlok cserélődnek, az újak bekerülnek, a többi marad. A doboz, a név és a publikus jog nem változik.";
    const actions = document.createElement("div");
    actions.className = "name-dialog-actions";
    const button = (label, value, primary) => {
      const element = document.createElement("button");
      Object.assign(element, {type: "submit", value, className: "button" + (primary ? " primary" : ""), textContent: label});
      return element;
    };
    actions.append(button("Fájlok…", "files"), button("Mappa…", "folder"), button("ZIP…", "zip", true));
    form.append(heading, text, actions);
    dialog.append(form);
    document.body.append(dialog);
    dialog.addEventListener("close", () => { dialog.remove(); resolve(dialog.returnValue || null); }, {once: true});
    closeHeader(dialog);
    dialog.showModal();
    actions.lastElementChild.focus();
  });
}

// Fájlválasztó; eredmény: a választott fájlok (üres: Mégse).
function pickFiles({accept = "", multiple = false} = {}) {
  return new Promise(resolve => {
    const input = document.createElement("input");
    Object.assign(input, {type: "file", hidden: true, accept, multiple});
    input.addEventListener("change", () => { resolve([...input.files]); input.remove(); });
    input.addEventListener("cancel", () => { resolve([]); input.remove(); });
    document.body.append(input);
    input.click();
  });
}

async function failure(response, fallback) {
  const detail = await response.json().catch(() => ({}));
  return Error(detail.reason || fallback + " (" + response.status + ")");
}

const endpoint = (kind, path, reference, name, dir) => "/api/" + kind + "/" + path + "?web=" + encodeURIComponent(reference)
  + (name ? "&name=" + encodeURIComponent(name) : "") + (dir == null ? "" : "&dir=" + encodeURIComponent(dir));

// Teljes csere egy ZIP-pel (Blob). Eredmény: a szerver válasza ({url, reference, scripts}).
export async function replaceWeb(path, csrf, reference, archive) {
  if (archive.size > webLimit) throw Error("A ZIP legfeljebb 100 MiB lehet.");
  const response = await fetch(endpoint("web-replace", path, reference), {method: "POST",
    headers: {"Content-Type": "application/zip", "X-CSRF-Token": csrf ?? ""}, body: archive});
  if (!response.ok) throw await failure(response, "A weboldal cseréje sikertelen");
  return response.json();
}

// Egy fájl összefésülése. `dir`: a .web egy mappája ("": a gyökér) – oda kerül, keresés nélkül; `name`: más néven (csere
// az oldaltérképen). Eredmény: a szerver válasza ({url, reference, scripts, file}).
export async function writeWebFile(path, csrf, reference, file, {dir = null, name = file.name} = {}) {
  if (file.size > webLimit) throw Error(file.name + ": egy fájl legfeljebb 100 MiB lehet.");
  const response = await fetch(endpoint("web-file", path, reference, name, dir), {method: "POST",
    headers: {"Content-Type": "application/octet-stream", "X-CSRF-Token": csrf ?? ""}, body: file});
  if (!response.ok) throw await failure(response, file.name + ": a feltöltés sikertelen");
  return response.json();
}

// A teljes folyamat: kérdés, választás, feltöltés. `progress(szöveg)`: állapotjelzés. Eredmény: null (Mégse), vagy
// {result, failed: [hibaüzenet]} – `result` az utolsó sikeres válasz.
export async function updateWeb({path, csrf, reference, title, progress = () => {}}) {
  const mode = await askMode(title);
  if (!mode) return null;
  if (mode === "zip") {
    const [file] = await pickFiles({accept: ".zip,application/zip"});
    if (!file) return null;
    progress("Weboldal cseréje: " + file.name);
    return {result: await replaceWeb(path, csrf, reference, file), failed: []};
  }
  if (mode === "folder") {
    const folder = await pickFolder();
    if (!folder) return null;
    if (!hasWebPage(folder)) throw Error("A mappában nincs weboldal (index.html, vagy egyetlen .html a gyökérben).");
    const total = folder.files.reduce((sum, item) => sum + item.file.size, 0);
    if (total > webLimit) throw Error("Weboldalként legfeljebb 100 MiB tölthető fel (ez " + Math.ceil(total / 1048576) + " MiB).");
    if (folder.files.length > webEntries) throw Error("Weboldalként legfeljebb " + webEntries + " fájl tölthető fel.");
    progress("Weboldal cseréje: " + folder.name);
    return {result: await replaceWeb(path, csrf, reference, await zipFolder(folder)), failed: []};
  }
  const files = await pickFiles({multiple: true});
  if (!files.length) return null;
  let result = null;
  const failed = [];
  for (const [index, file] of files.entries()) {
    progress("Feltöltés: " + (index + 1) + " / " + files.length + " – " + file.name);
    try { result = await writeWebFile(path, csrf, reference, file); } catch (error) { failed.push(error.message); }
  }
  return {result, failed};
}
