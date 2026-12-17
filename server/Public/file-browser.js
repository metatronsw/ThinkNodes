// Tallózó: a projekt mappáiban lévő fájlok és .web oldalak beillesztése.
// Saját, böngészőn belüli ablak (nem az operációs rendszer fájlválasztója): a lista a szervertől jön
// (/api/browse), amely csak a projekt fáján belül enged mozogni, így helyi szerverrel sem látszik más.
import {storeAttachment} from "./canvas-files.js";
import {askName} from "./name-dialog.js";

function element(tag, text, attrs = {}) {
  const item = document.createElement(tag);
  Object.assign(item, attrs);
  if (text) item.textContent = text;
  return item;
}

function icon(name) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", "ui-icon");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("aria-hidden", "true");
  const use = document.createElementNS("http://www.w3.org/2000/svg", "use");
  use.setAttribute("href", "/icons.svg#" + name);
  svg.append(use);
  return svg;
}

// A lista egy sora: ikon, név és az esetleges jelek.
function row(label, symbol, onClick, extra = []) {
  const button = element("button", "", {type: "button", className: "button file-browser-row"});
  button.append(icon(symbol), element("span", label), ...extra);
  button.addEventListener("click", onClick);
  return button;
}

// A szerver válasza JSON-ként; hibánál a szerver indoklása (vagy `problem`) a kivétel szövege.
async function answer(response, problem) {
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw Error(body.reason || problem);
  return body;
}

const kindIcon = {folder: "folder", web: "website", file: "file"};

// Visszaadja a választott elemet: {kind: "file" | "web", name, source} — `source` a munkalap útvonala
// a projekt után ("" = projekt gyökere). Mégse esetén null.
// Link mód (`{link: true}`): ugyanez az ablak választja ki minden link célját:
// {kind: "sheet", target: "/projekt/lap"} · {kind: "web", target: "mappa/nev.web"} · {kind: "url", target: "https://…"}.
export function openFileBrowser(path, csrf, {link = false} = {}) {
  const project = path.split("/")[0];
  return new Promise(resolve => {
    let chosen = null;
    const dialog = element("dialog", "", {className: "panel file-browser-dialog"});
    dialog.setAttribute("aria-label", "Tallózás");
    const heading = element("h3", link ? "Link – Tallózás" : "Beillesztés – Tallózás");
    const location = element("p", "", {className: "muted file-browser-path"});
    const status = element("p", "", {hidden: true});
    status.setAttribute("role", "alert");
    const list = element("div", "", {className: "file-browser-list stack"});
    const close = element("button", "Mégse", {type: "button", className: "button"});
    close.addEventListener("click", () => dialog.close());
    // Link mód: külső webcím megadása az ablak tetején.
    const external = element("form", "", {className: "file-browser-url"});
    const address = element("input", "", {type: "url", placeholder: "Külső webcím (https://…)", maxLength: 2048});
    address.setAttribute("aria-label", "Külső webcím");
    const addressButton = element("button", "", {type: "submit", className: "button"});
    addressButton.append(icon("website"), element("span", "Link"));
    external.append(address, addressButton);
    external.addEventListener("submit", event => {
      event.preventDefault();
      const value = address.value.trim();
      if (!/^https?:\/\/[^\s]+$/i.test(value)) { status.textContent = "Adj meg egy http(s) webcímet."; status.hidden = false; return; }
      chosen = {kind: "url", target: value};
      dialog.close();
    });
    dialog.append(heading, ...(link ? [external] : []), location, status, list, close);
    dialog.addEventListener("close", () => { dialog.remove(); resolve(chosen); }, {once: true});
    document.body.append(dialog);
    dialog.showModal();

    // Jobb gombos menü: publikus jog ki/be (fájl: a mappa .settings.json-jában; .web: a .web mappában).
    let menu = null;
    const closeMenu = () => { menu?.remove(); menu = null; };
    dialog.addEventListener("pointerdown", event => { if (menu && !menu.contains(event.target)) closeMenu(); });
    function contextMenu(event, entry, listing, source) {
      event.preventDefault();
      closeMenu();
      menu = element("div", "", {className: "context-menu panel file-browser-menu"});
      const label = entry.publicAccess ? "Publikus jog elvétele" : "Publikus jog hozzáadása";
      const button = element("button", "", {type: "button", className: "button"});
      button.append(icon("butterfly"), element("span", label));
      button.addEventListener("click", async () => {
        closeMenu();
        try {
          const next = !entry.publicAccess;
          const [url, body] = entry.kind === "web"
            ? ["/api/web-presentations/" + listing.path, {reference: (source ? source + "/" : "") + entry.name, publicWeb: next}]
            : ["/api/file-public/" + listing.path, {name: entry.asset ?? entry.name, publicAccess: next}];
          const response = await fetch(url, {method: "PATCH", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify(body)});
          if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason ?? "A jog módosítása sikertelen.");
          await show(listing.path);
        } catch (error) { status.textContent = error.message; status.hidden = false; }
      });
      menu.append(button);
      const box = dialog.getBoundingClientRect();
      menu.style.left = (event.clientX - box.left) + "px";
      menu.style.top = (event.clientY - box.top) + "px";
      dialog.append(menu);
    }

    // Lomtár (projektszintű): visszaállítás az eredeti helyre, illetve ürítés (végleges törlés).
    async function showTrash(back) {
      status.hidden = true;
      list.replaceChildren(element("p", "Betöltés…"));
      const endpoint = "/api/trash/" + project;
      const act = async body => {
        const response = await fetch(endpoint, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify(body)});
        if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason ?? "A lomtár művelete sikertelen.");
      };
      try {
        const response = await fetch(endpoint, {cache: "no-store"});
        if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason ?? "A lomtár nem nyitható meg.");
        const entries = await response.json();
        location.textContent = "Lomtár · " + decodeURIComponent(project);
        const rows = [row("..", "parent-up", () => show(back))];
        for (const entry of entries) {
          const label = entry.original.split("/").map(decodeURIComponent).join("/");
          rows.push(row(label + " — visszaállítás", entry.kind === "web" ? "website" : entry.kind === "folder" ? "folder" : "restore", async () => {
            if (!confirm("Visszaállítod az eredeti helyére?\n" + label)) return;
            try { await act({action: "restore", path: entry.path}); await showTrash(back); }
            catch (error) { status.textContent = error.message; status.hidden = false; }
          }));
        }
        if (entries.length) {
          const empty = element("button", "", {type: "button", className: "button danger file-browser-row"});
          empty.append(icon("trash"), element("span", "Lomtár ürítése"));
          empty.addEventListener("click", async () => {
            if (!confirm("Véglegesen törlöd a lomtár teljes tartalmát (" + entries.length + " elem)? Ez nem vonható vissza.")) return;
            try { await act({action: "empty"}); await showTrash(back); }
            catch (error) { status.textContent = error.message; status.hidden = false; }
          });
          rows.push(empty);
        } else rows.push(element("p", "A lomtár üres.", {className: "muted"}));
        list.replaceChildren(...rows);
      } catch (error) {
        list.replaceChildren(row("..", "parent-up", () => show(back)));
        status.textContent = error.message;
        status.hidden = false;
      }
    }

    async function show(sheet) {
      status.hidden = true;
      list.replaceChildren(element("p", "Betöltés…"));
      const common = sheet === "@common" || sheet.startsWith("@common/");
      try {
        const endpoint = common ? "/api/browse-common/" + sheet.split("/").slice(1).join("/") : "/api/browse/" + sheet;
        const response = await fetch(endpoint, {cache: "no-store"});
        if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason ?? "A mappa nem nyitható meg.");
        const listing = await response.json();
        const parts = listing.path.split("/").map(decodeURIComponent);
        // Közös könyvtárnál a forrás maga az útvonal ("@common/…"), projektben a projekt utáni rész.
        const source = common ? parts.join("/") : parts.slice(1).join("/");
        location.textContent = common ? "Közös könyvtár /" + parts.slice(1).join("/") : "/" + parts.join("/");
        const rows = [];
        if (link && !common) {
          rows.push(row("Link a mappára (a főlapjára): " + parts.join("/"), "link", () => {
            chosen = {kind: "sheet", target: "/" + parts.join("/")};
            dialog.close();
          }));
        }
        if (!common && !link) rows.push(row("Közös könyvtár (csak olvasható)", "package", () => show("@common")));
        if (!common && !link && listing.manageable && csrf) rows.push(row("Lomtár", "trash", () => showTrash(listing.path)));
        if (listing.parent) rows.push(row("..", "parent-up", () => show(listing.parent)));
        else if (common) rows.push(row("..", "parent-up", () => show(path)));
        for (const entry of listing.entries) {
          const mark = entry.publicAccess ? [icon("butterfly")] : [];
          if (entry.kind === "folder") {
            rows.push(row(entry.name, "folder", () => show(listing.path + "/" + encodeURIComponent(entry.name))));
          } else if (entry.kind === "sheet") {
            // A mappa lapjai: link módban választhatók (a lap címe `mappa/lapnév`); fájl tallózásakor nem látszanak.
            if (link) rows.push(row(entry.name, "link", () => { chosen = {kind: "sheet", target: "/" + [...parts, entry.name].join("/")}; dialog.close(); }));
          } else if (link && entry.kind === "file") {
            continue;   // link módban csak munkalap, .web és külső cím választható
          } else if (link && entry.kind === "web") {
            rows.push(row(entry.name.replace(/\.web$/, ""), "website", () => {
              chosen = {kind: "web", target: (source ? source + "/" : "") + entry.name};
              dialog.close();
            }, mark));
          } else if (common && entry.kind === "file") {
            rows.push(row(entry.name, "file", () => { chosen = {kind: "file", name: entry.name, source, project, common}; dialog.close(); }));
          } else {
            const item = row(entry.kind === "web" ? entry.name.replace(/\.web$/, "") : entry.name, kindIcon[entry.kind], () => {
              chosen = {kind: entry.kind, name: entry.name, asset: entry.asset ?? null, source, project, common};
              dialog.close();
            }, mark);
            if (listing.manageable && csrf) item.addEventListener("contextmenu", event => contextMenu(event, entry, listing, source));
            rows.push(item);
          }
        }
        list.replaceChildren(...(rows.length ? rows : [element("p", "Üres mappa.", {className: "muted"})]));
      } catch (error) {
        list.replaceChildren();
        status.textContent = error.message;
        status.hidden = false;
      }
    }
    show(path);
  });
}

// Új szöveges fájl: mappa választása a projektben (új mappa is készíthető), név és formátum. A név kiterjesztés nélküli,
// a formátum a listából jön (`extensions`). A létrejött fájl: {name, asset, source} – `source` a mappa útvonala a
// projekt után ("" = projekt gyökere). Mégse esetén null.
export function createFileDialog(path, csrf, extensions) {
  return new Promise(resolve => {
    let created = null, folder = null, taken = new Set(), busy = false, turn = 0;
    const dialog = element("dialog", "", {className: "panel name-dialog file-browser-dialog"});
    dialog.setAttribute("aria-label", "Új fájl létrehozása");
    const form = element("form", "", {method: "dialog", className: "stack"});
    const location = element("p", "", {className: "muted file-browser-path"});
    const newFolder = element("button", "", {type: "button", className: "button"});
    newFolder.append(icon("folder"), element("span", "Új mappa"));
    const place = element("div", "", {className: "file-create-place"});
    place.append(location, newFolder);
    const list = element("div", "", {className: "file-browser-list stack"});
    const name = element("input", "", {type: "text", maxLength: 120, autocomplete: "off", spellcheck: false, placeholder: "Fájlnév"});
    name.setAttribute("aria-label", "Fájlnév kiterjesztés nélkül");
    const format = element("select");
    format.setAttribute("aria-label", "Formátum");
    for (const extension of extensions) format.append(element("option", "." + extension, {value: extension}));
    const fields = element("div", "", {className: "file-create-name"});
    fields.append(name, format);
    const status = element("p", "", {className: "name-dialog-status muted"});
    status.setAttribute("role", "status");
    const cancel = element("button", "Mégse", {type: "button", className: "button"});
    const ok = element("button", "Létrehozás", {type: "submit", className: "button primary", disabled: true});
    const actions = element("div", "", {className: "name-dialog-actions"});
    actions.append(cancel, ok);
    form.append(element("h3", "Új fájl létrehozása"), place, list, fields, status, actions);
    dialog.append(form);

    const say = (text, error = false) => { status.textContent = text; status.classList.toggle("is-error", error); };
    const filename = () => name.value.trim().normalize("NFC") + "." + format.value;
    // Csak név írható be: se pont (kiterjesztés), se a fájlnévben tiltott jel.
    function check() {
      const value = name.value.trim();
      const problem = !folder ? "" : !folder.manageable ? "Ebbe a mappába nincs jogod fájlt létrehozni."
        : /[.\/\\:\u0000-\u001f\u007f-\u009f]/u.test(value) ? "Csak nevet adj meg, pont és / \\ : nélkül; a formátum a listából választható."
        : value && taken.has(filename().toLowerCase()) ? "Ilyen nevű fájl már van ebben a mappában." : "";
      say(problem || (folder && value ? filename() : ""), !!problem);
      newFolder.disabled = busy || !folder?.manageable;
      ok.disabled = busy || !folder || !value || !!problem;
      cancel.disabled = busy;
    }
    async function show(address) {
      const mine = ++turn;
      folder = null;
      check();
      try {
        const listing = await answer(await fetch("/api/browse/" + address, {cache: "no-store"}), "A mappa nem nyitható meg.");
        if (mine !== turn) return;
        folder = listing;
        taken = new Set(listing.entries.filter(entry => entry.kind === "file").map(entry => entry.name.normalize("NFC").toLowerCase()));
        location.textContent = "/" + listing.path.split("/").map(decodeURIComponent).join("/");
        const rows = listing.parent ? [row("..", "parent-up", () => show(listing.parent))] : [];
        for (const entry of listing.entries) {
          if (entry.kind === "folder") rows.push(row(entry.name, "folder", () => show(listing.path + "/" + encodeURIComponent(entry.name))));
          // A mappa meglévő fájljai csak tájékoztatásul látszanak.
          else if (entry.kind === "file") rows.push(Object.assign(row(entry.name, "file", () => {}), {disabled: true}));
        }
        list.replaceChildren(...(rows.length ? rows : [element("p", "Üres mappa.", {className: "muted"})]));
        check();
      } catch (error) { if (mine === turn) say(error.message, true); }
    }
    newFolder.addEventListener("click", async () => {
      const parent = folder?.path;
      if (!parent) return;
      const title = await askName({heading: "Új mappa", label: "Név", kind: "folder", parent, confirm: "Létrehozás"});
      if (!title) return;
      try {
        const result = await answer(await fetch("/api/folder/" + parent, {method: "POST",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({action: "new-folder", name: title})}), "A mappa létrehozása sikertelen.");
        await show(result.path);
        name.focus();
      } catch (error) { say(error.message, true); }
    });
    name.addEventListener("input", check);
    format.addEventListener("change", check);
    cancel.addEventListener("click", () => dialog.close());
    // Létrehozás közben az Esc sem zárja be: a kész fájl doboza különben elmaradna.
    dialog.addEventListener("cancel", event => { if (busy) event.preventDefault(); });
    form.addEventListener("submit", async event => {
      event.preventDefault();
      if (ok.disabled) return;
      const target = folder, full = filename();
      busy = true;
      check();
      try {
        // Az üres JSON-fájl is érvényes dokumentum legyen.
        const asset = await storeAttachment(new Blob([format.value === "json" ? "{}\n" : ""]), target.path, csrf, full);
        created = {name: full, asset, source: target.path.split("/").slice(1).map(decodeURIComponent).join("/")};
        dialog.close();
      } catch (error) { busy = false; check(); say(error.message, true); }
    });
    dialog.addEventListener("close", () => { dialog.remove(); resolve(created); }, {once: true});
    document.body.append(dialog);
    dialog.showModal();
    name.focus();
    show(path);
  });
}

// Törlés közös elemnél. `others`: a többi lap, ahol használják ({title, count}); `local`: dobozok száma ezen a lapon;
// `kind`: "file" (fájldoboz), "web" (.web doboz: a weboldal mappája) vagy "mixed".
// Alapból csak a doboz (a link) törlődik, a fájl / mappa marad; a lomtárba tétel külön választás.
// Válasz: "keep" | "delete" | "unlink" | null (Mégse).
export function chooseRemoval(names, others, local = 1, kind = "file") {
  return new Promise(resolve => {
    let answer = null;
    const dialog = element("dialog", "", {className: "panel removal-dialog"});
    dialog.setAttribute("aria-label", "Törlés");
    const choice = (label, value, className = "button") => {
      const button = element("button", label, {type: "button", className});
      button.addEventListener("click", () => { answer = value; dialog.close(); });
      return button;
    };
    const target = {file: "a fájl", web: "a weboldal mappája", mixed: "a fájl / mappa"}[kind] ?? "a fájl";
    const stays = {file: "a fájl marad", web: "csak a link, a weboldal marad", mixed: "a fájl / mappa marad"}[kind] ?? "a fájl marad";
    const boxes = others.reduce((sum, other) => sum + other.count, 0);
    const here = local > 1 ? "Ezen a lapon " + local + " doboz használja (mind törlődik)." : null;
    const actions = element("div", "", {className: "stack"});
    const upper = text => text[0].toUpperCase() + text.slice(1);
    if (others.length) {
      const list = element("ul");
      for (const other of others) list.append(element("li", other.title + " (" + other.count + " doboz)"));
      dialog.append(element("h3", "Még " + others.length + " további lapon használják (" + boxes + " doboz)"),
        element("p", names.join(", ")), ...(here ? [element("p", here)] : []), list, actions);
      actions.append(
        choice("Csak ez a doboz törlődik (" + stays + ")", "keep", "button primary"),
        choice(upper(target) + " a lomtárba, a többi doboz is törlődik", "delete", "button danger"),
        choice(upper(target) + " a lomtárba, a többi doboz üres doboz lesz", "unlink", "button danger"),
        choice("Mégse", null));
    } else {
      dialog.append(element("h3", kind === "web" ? "Weboldal törlése" : "Doboz törlése"), element("p", names.join(", ")),
        element("p", "Más lapon nincs használva." + (here ? " " + here : "")), actions);
      actions.append(choice("Csak a doboz törlődik (" + stays + ")", "keep", "button primary"),
        choice(upper(target) + " is a lomtárba kerül", "delete", "button danger"), choice("Mégse", null));
    }
    dialog.addEventListener("close", () => { dialog.remove(); resolve(answer); }, {once: true});
    document.body.append(dialog);
    dialog.showModal();
  });
}
