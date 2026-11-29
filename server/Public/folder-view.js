// Mappalista (docs/files-plan.md 4. szakasz): a fájlok és almappák helyi menüje, feltöltés gombbal vagy ráhúzással.
// A lapkártyák menüjét (Főlap beállítása, Átnevezés, Fájlok a vászonra …) a cards.js adja.
import {contextMenu} from "./cards.js";

const main = document.querySelector(".folder-view");
const {csrf, folder} = main.dataset;
const editable = main.dataset.editable === "true", manage = main.dataset.manage === "true";
const status = main.querySelector(".folder-status");

function show(message) {
  status.textContent = message;
  status.hidden = !message;
}

async function folderAction(action, name, value) {
  const response = await fetch("/api/folder/" + folder, {method: "POST",
    headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({action, name, value})});
  const result = await response.json().catch(() => ({}));
  if (!response.ok) throw Error(result.reason || "A művelet sikertelen.");
  return result;
}

function run(task) {
  task().then(() => location.reload(), error => alert(error.message));
}

function fileEntries(item) {
  const name = item.dataset.file;
  const href = item.querySelector("a").href;
  const entries = [["Megnyitás", () => window.open(href, "_blank", "noopener"), "file"],
    ["Letöltés", () => location.assign(href + "?download"), "download"]];
  if (!editable) return entries;
  const isPublic = item.dataset.public === "true";
  entries.push(
    ["Átnevezés", () => {
      const value = window.prompt("Új fájlnév", name)?.trim();
      if (value && value !== name) run(() => folderAction("rename-file", name, value));
    }, "edit"],
    [isPublic ? "Publikus jog visszavonása" : "Publikussá tétel", () => run(() => folderAction("public-file", name, String(!isPublic))), "butterfly"],
    ["Lomtárba", () => { if (confirm("Lomtárba helyezed: " + name + "?\nA rá hivatkozó dobozok üresek maradnak, amíg vissza nem állítod.")) run(() => folderAction("trash-file", name)); }, "trash"]);
  return entries;
}

function folderEntries(item) {
  const name = item.dataset.folderEntry;
  const href = item.querySelector("a").href;
  const entries = [["Megnyitás", () => location.assign(href), "folder"]];
  if (!manage) return entries;
  entries.push(
    ["Átnevezés", () => {
      const value = window.prompt("Új mappanév", name)?.trim();
      if (!value || value === name) return;
      if (!/^[\p{L}\p{M}\p{Nd}_-]+$/u.test(value)) { alert("A név betűket, számokat, kötőjelet és aláhúzást tartalmazhat."); return; }
      run(() => folderAction("rename-folder", name, value));
    }, "edit"],
    ["Lomtárba", () => { if (confirm("Lomtárba helyezed a mappát a tartalmával együtt: " + name + "?")) run(() => folderAction("trash-folder", name)); }, "trash"]);
  return entries;
}

main.addEventListener("contextmenu", event => {
  const file = event.target.closest("[data-file]");
  const sub = event.target.closest("[data-folder-entry]");
  if (file) contextMenu(event, fileEntries(file));
  else if (sub) contextMenu(event, folderEntries(sub));
});

// Feltöltés: fájlonként a mappába, utána újratöltés. 12 MiB-ig a megszokott ellenőrzéssel (/api/attachment), nagyobb
// fájl streamelve (/api/folder-upload, legfeljebb 4 GiB).
const smallUpload = 12 * 1024 * 1024;
async function upload(files) {
  if (!editable || !files.length) return;
  const failed = [];
  for (const [index, file] of [...files].entries()) {
    show("Feltöltés: " + (index + 1) + " / " + files.length + " – " + file.name);
    try {
      const endpoint = file.size <= smallUpload ? "/api/attachment/" : "/api/folder-upload/";
      const response = await fetch(endpoint + folder + "?name=" + encodeURIComponent(file.name), {method: "POST",
        headers: {"X-CSRF-Token": csrf, "Content-Type": "application/octet-stream"}, body: file});
      if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "sikertelen");
    } catch (error) { failed.push(file.name + ": " + error.message); }
  }
  if (failed.length) { show(""); alert("Nem sikerült feltölteni:\n" + failed.join("\n")); }
  location.reload();
}

const input = main.querySelector("[data-upload-input]");
main.querySelector("[data-upload]")?.addEventListener("click", () => input.click());
input?.addEventListener("change", () => upload(input.files));
if (editable) {
  main.addEventListener("dragover", event => { if (event.dataTransfer?.types.includes("Files")) event.preventDefault(); });
  main.addEventListener("drop", event => {
    if (!event.dataTransfer?.files.length) return;
    event.preventDefault();
    upload(event.dataTransfer.files);
  });
}
