// Lap áthelyezése a projekt egy másik mappájába (Server.swift /api/document, `move`; másolás: `copy`): az oldaltérképen a kártya
// áthúzása (sitemap.js) és a kártya helyi menüjének „Áthelyezés…” pontja (cards.js) használja. Utána az oldal helyben
// frissül, és alul rövid üzenet jelenik meg Visszavonás gombbal (a lap visszakerül a régi mappájába).
import {refreshPage} from "./page-updates.js";

const decode = path => path.split("/").map(part => { try { return decodeURIComponent(part); } catch { return part; } });
const folderOf = path => path.split("/").slice(0, -1).join("/");

// `path`: a lap címe (`projekt/mappa/lap`, kódolt szegmensekkel), `folder`: a célmappa címe. Visszaadja az új címet.
export async function moveSheet(path, folder, {csrf, title, undo = true} = {}) {
  const from = folderOf(path);
  if (!folder || folder === from) return null;
  try {
    const response = await fetch("/api/document/" + path, {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf ?? ""},
      body: JSON.stringify({scope: "sheet", action: "move", value: folder})});
    const result = await response.json().catch(() => ({}));
    if (!response.ok) throw Error(result.reason || "Az áthelyezés nem sikerült.");
    followShownSheet(path, result.path);
    if (!(await refreshPage())) location.reload();
    const where = folderTitle(result.folder || folder);
    if (undo) notice("Áthelyezve ide: " + where, () => moveSheet(result.path, from, {csrf, title, undo: false}));
    else notice("Visszakerült ide: " + where);
    return result.path;
  } catch (error) {
    alert((title ? title + ": " : "") + error.message);
    return null;
  }
}

// A lap másolata a célmappában (Alt + áthúzás az oldaltérképen; a saját mappájába is). A Visszavonás a másolatot a
// lomtárba teszi. Visszaadja a másolat címét.
export async function copySheet(path, folder, {csrf, title} = {}) {
  if (!folder) return null;
  try {
    const result = await documentAction(path, {scope: "sheet", action: "copy", value: folder}, csrf);
    if (!(await refreshPage())) location.reload();
    notice("Másolat ide: " + folderTitle(result.folder || folder), async () => {
      try { await documentAction(result.path, {scope: "sheet", action: "delete"}, csrf); } catch (error) { alert(error.message); return; }
      if (!(await refreshPage())) location.reload();
      notice("A másolat a lomtárba került.");
    });
    return result.path;
  } catch (error) {
    alert((title ? title + ": " : "") + error.message);
    return null;
  }
}

async function documentAction(path, body, csrf) {
  const response = await fetch("/api/document/" + path, {method: "POST",
    headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf ?? ""}, body: JSON.stringify(body)});
  const result = await response.json().catch(() => ({}));
  if (!response.ok) throw Error(result.reason || "A művelet nem sikerült.");
  return result;
}

// Az oldaltérkép megtekintője (`?sheet=`) az áthelyezett lapot mutatta: a cím az új helyére mutasson, ha az az oldal
// mappájában vagy alatta van; különben a mappa főlapja jön.
function followShownSheet(oldPath, newPath) {
  const url = new URL(location.href);
  const page = url.pathname.slice(1).replace(/\/$/, "");
  const shown = url.searchParams.get("sheet");
  if (!shown || !newPath) return;
  const oldRelative = oldPath.startsWith(page + "/") ? decode(oldPath.slice(page.length + 1)).join("/") : null;
  if (oldRelative !== shown) return;
  if (newPath.startsWith(page + "/")) url.searchParams.set("sheet", decode(newPath.slice(page.length + 1)).join("/"));
  else url.searchParams.delete("sheet");
  history.replaceState(history.state, "", url.pathname + url.search);
}

// A mappa megjelenített neve: az oldalon (fa, útvonal) talált név, hiányában a fizikai név.
function folderTitle(folder) {
  const holder = document.querySelector(`[data-drop-folder="${CSS.escape(folder)}"]`);
  const label = holder?.matches("details") ? holder.querySelector(":scope > summary a span")?.textContent : null;
  const crumb = [...document.querySelectorAll(".site-header a.crumb, .site-header span.crumb")]
    .find(element => (element.getAttribute("href") ?? location.pathname).replace(/^\//, "").replace(/\/$/, "") === folder);
  return label || crumb?.getAttribute("title") || decode(folder).at(-1);
}

let shown = null;
function notice(text, onUndo) {
  shown?.remove();
  const box = document.createElement("div");
  box.className = "sheet-move-notice panel";
  box.setAttribute("role", "status");
  const label = document.createElement("span");
  label.textContent = text;
  box.append(label);
  if (onUndo) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "button small";
    button.textContent = "Visszavonás";
    button.addEventListener("click", () => { box.remove(); onUndo(); });
    box.append(button);
  }
  document.body.append(box);
  shown = box;
  setTimeout(() => { if (shown === box) { box.remove(); shown = null; } }, 8000);
}

// Célmappa választása (a kártya „Áthelyezés…” menüpontja): a projekt mappái listában, a lap mostani mappája nem
// választható. Eredmény: a mappa címe, vagy null.
export async function chooseFolder(path, {title} = {}) {
  const project = path.split("/")[0];
  const response = await fetch("/api/move-targets/" + project, {cache: "no-store"});
  const folders = await response.json().catch(() => null);
  if (!response.ok || !Array.isArray(folders)) { alert(folders?.reason || "A mappák listája nem érhető el."); return null; }
  const current = folderOf(path);
  return new Promise(resolve => {
    const dialog = document.createElement("dialog");
    dialog.className = "name-dialog move-dialog panel";
    const form = document.createElement("form");
    form.method = "dialog";
    const heading = document.createElement("h3");
    heading.textContent = "Áthelyezés" + (title ? ": " + title : "");
    const list = document.createElement("div");
    list.className = "move-dialog-list";
    list.setAttribute("role", "radiogroup");
    list.setAttribute("aria-label", "Célmappa");
    for (const folder of folders) {
      const row = document.createElement("label");
      const input = document.createElement("input");
      Object.assign(input, {type: "radio", name: "folder", value: folder.path, disabled: folder.path === current});
      const name = document.createElement("span");
      name.textContent = folder.title + (folder.path === current ? " (itt van)" : "");
      row.append(input, name);
      list.append(row);
    }
    const actions = document.createElement("div");
    actions.className = "name-dialog-actions";
    const cancel = document.createElement("button");
    Object.assign(cancel, {type: "button", className: "button", textContent: "Mégse"});
    const ok = document.createElement("button");
    Object.assign(ok, {type: "submit", className: "button primary", textContent: "Áthelyezés", disabled: true});
    actions.append(cancel, ok);
    form.append(heading, list, actions);
    dialog.append(form);
    document.body.append(dialog);
    let result = null;
    list.addEventListener("change", () => { ok.disabled = !form.querySelector("input:checked"); });
    cancel.addEventListener("click", () => dialog.close());
    form.addEventListener("submit", () => { result = form.querySelector("input:checked")?.value ?? null; });
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result); }, {once: true});
    dialog.showModal();
  });
}
