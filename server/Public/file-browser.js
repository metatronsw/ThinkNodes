// Egységes fájlböngésző (docs/fajlbongeszo-egysegesites-plan.md): a projekt mappáiban lépked, négy móddal. Saját, böngészőn
// belüli ablak (nem az operációs rendszer fájlválasztója): a lista a szervertől jön (/api/browse), amely csak a projekt
// fáján belül enged mozogni, így helyi szerverrel sem látszik más.
import {closeHeader} from "./panel-close.js";
import {storeAttachment} from "./canvas-files.js";
import {askName} from "./name-dialog.js";
import {mediaType} from "./node-types.js";

function element(tag, text, attrs = {}, children = []) {
  const item = document.createElement(tag);
  Object.assign(item, attrs);
  if (text) item.textContent = text;
  if (children.length) item.append(...children);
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

const iconText = (symbol, label) => [icon(symbol), element("span", label)];
const labelled = (item, label) => { item.setAttribute("aria-label", label); return item; };

// A szerver válasza JSON-ként; hibánál a szerver indoklása (vagy `problem`) a kivétel szövege.
async function answer(response, problem) {
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw Error(body.reason || problem);
  return body;
}

// A szöveg az elem (fix magasságú) dobozába: ha nem fér el, a közepéből annyi marad ki („…”), hogy elférjen. A teljes
// szöveg súgóként (title) olvasható.
function fitMiddle(box, text) {
  box.textContent = text;
  box.title = "";
  if (!text || box.scrollHeight <= box.clientHeight + 1) return;
  const cut = keep => text.slice(0, Math.ceil(keep / 2)) + "…" + text.slice(text.length - Math.floor(keep / 2));
  let low = 0, high = text.length - 1;
  while (low < high) {
    const keep = Math.ceil((low + high + 1) / 2);
    box.textContent = cut(keep);
    if (box.scrollHeight <= box.clientHeight + 1) low = keep; else high = keep - 1;
  }
  box.textContent = cut(low);
  box.title = text;
}

// A módok: `selects` – választható fajták (a többi halványan látszik); `common` – a közös könyvtár is elérhető; `removes` – a kijelölt fájl
// lomtárba tehető; `foreign` – más projekt fájlja is beilleszthető (a beillesztő másolatot tesz a lap mappájába).
const modes = {
  insert: {title: "Beillesztés a vászonra", action: "Beillesztés", selects: ["file", "web", "sheet"], common: true, removes: true, foreign: true},
  pick: {title: "Fájl kiválasztása", action: "Kiválasztás", selects: ["file"], common: true, removes: true},
  link: {title: "Link létrehozása", action: "Link", selects: ["sheet", "web"]},
  // „Files”: új szöveges fájl (név a mezőben → Létrehozás), vagy meglévő fájl / weboldal / munkalap (linkként) a listából
  // (kijelölés → Beillesztés).
  create: {title: "Files", action: "Létrehozás", selects: ["file", "web", "sheet"], common: true, foreign: true},
};
const kindIcon = {folder: "folder", sheet: "canvas-menu", web: "website", file: "file"};
const extensionOf = name => name.includes(".") ? name.split(".").pop().toLowerCase() : "";
const decoded = address => address.split("/").map(decodeURIComponent);

// Projektenként az utoljára nyitva hagyott mappa: a következő megnyitás ott folytatja (a lap bezárásáig).
const lastPlaces = new Map();

// Eredmény (Mégse esetén null):
// - `insert`: munkalapnál {kind: "sheet", name, target: "/projekt/lap"} (linkdoboz lesz belőle);
// - `insert`, `pick`: {kind: "file" | "web", name, asset, source, project, common} – `source` a mappa útvonala a projekt után
//   ("" = projekt gyökere), a közös könyvtárban "@common/…"; a `pick` csak az `extensions` kiterjesztéseit engedi;
// - `link`: {kind: "sheet", target: "/projekt/lap"} · {kind: "web", target: "mappa/nev.web"} · {kind: "url", target: "https://…"};
//   kijelölés nélkül az éppen nyitott mappa (a főlapja) a cél;
// - `create`: a létrejött szöveges fájl {name, asset, source, text}; az `extensions` a választható formátumok. Ha a listából
//   kijelölt fájlt illesztenek be („Beillesztés”), az `insert` eredménye ({kind, …}).
// `placed(elem, mappa, útvonal)`: rajta van-e a fájl / weboldal a megnyitott munkalapon (a sor végi „[n]” lapszámhoz, és a
// lapon már szereplő, újra be nem tehető fájl halvány sorához);
// `sheet`: a megnyitott munkalap útvonala (önmagára nem linkelhető).
export function openFileBrowser(path, csrf, {mode = "insert", extensions = [], placed = () => true, sheet = ""} = {}) {
  const project = path.split("/")[0], setup = modes[mode], creating = mode === "create", linking = mode === "link";
  return new Promise(resolve => {
    // `folder`: a megnyitott mappa ({path, parts, source, common, parent, manageable, entries}); `picked`: a kijelölt elem.
    let result = null, folder = null, picked = null, busy = false, turn = 0, menu = null;

    const trail = element("nav", "", {className: "file-browser-path"});
    trail.setAttribute("aria-label", "Útvonal");
    const filter = labelled(element("input", "", {type: "search", placeholder: "Szűrés", autocomplete: "off", spellcheck: false}), "Szűrés ebben a mappában");
    const newFolder = element("button", "", {type: "button", className: "button"}, iconText("folder", "Új mappa"));
    const tabs = ["Projekt", "Közös könyvtár"].map(label => element("button", label, {type: "button", className: "button"}));
    // Más projekt (beillesztéshez): a választott projekt mappái böngészhetők; a fájl másolatként kerül a lap mappájába.
    const others = setup.foreign ? labelled(element("select", "", {className: "file-browser-projects"},
      [element("option", "Más projekt…", {value: ""})]), "Más projekt fájljai") : null;
    const list = labelled(element("div", "", {className: "file-browser-list"}), "A mappa tartalma");
    list.setAttribute("role", "group");
    const name = labelled(element("input", "", {type: "text", maxLength: 120, autocomplete: "off", spellcheck: false, placeholder: "Fájlnév"}), "Fájlnév kiterjesztés nélkül");
    const format = labelled(element("select", "", {}, extensions.map(extension => element("option", "." + extension, {value: extension}))), "Formátum");
    const address = labelled(element("input", "", {type: "text", inputMode: "url", placeholder: "Vagy külső webcím (https://…)", maxLength: 2048, autocomplete: "off"}), "Külső webcím");
    const status = element("p", "", {className: "file-browser-status muted"});
    status.setAttribute("role", "status");
    const remove = element("button", "", {type: "button", className: "button danger", disabled: true, title: "A kijelölt fájl a projekt lomtárába kerül"}, iconText("trash", "Törlés"));
    const ok = element("button", setup.action, {type: "submit", className: "button primary", disabled: true});
    // „Files”: a kijelölt fájl beillesztése (ilyenkor a Létrehozás inaktív; a névmezőbe lépve fordítva).
    const paste = element("button", "Beillesztés", {type: "button", className: "button primary", disabled: true, title: "A kijelölt fájl doboza a vászonra"});
    const form = element("form", "", {method: "dialog"}, [
      element("h3", setup.title),
      element("div", "", {className: "file-browser-bar"}, [...(setup.common ? tabs : []), ...(others ? [others] : []), filter, newFolder]),
      trail,
      list,
      ...(creating ? [element("div", "", {className: "file-browser-fields"}, [name, format])] : []),
      ...(linking ? [element("div", "", {className: "file-browser-fields"}, [address])] : []),
      element("div", "", {className: "file-browser-footer"}, [...(setup.removes && csrf ? [remove] : []), status, ...(creating ? [paste] : []), ok]),
    ]);
    const dialog = labelled(element("dialog", "", {className: "panel file-browser-dialog"}, [form]), setup.title);
    dialog.tabIndex = -1;   // a mezőből Esc-kel elvett fókusz az ablakon marad

    // Az alsó sor fixen két sor magas: ami nem fér ki, annak a közepe „…” lesz (a fájlnév eleje és vége mindig látszik).
    const say = (text, error = false) => { status.classList.toggle("is-error", error); fitMiddle(status, text); };
    // A munkalap a kiterjesztésével látszik (mint a többi fájl), a .web oldal anélkül.
    const shownName = entry => entry.kind === "web" ? entry.name.replace(/\.web$/, "") : entry.kind === "sheet" ? entry.name + ".thnode" : entry.name;
    const target = entry => "/" + [...folder.parts, ...(entry ? [entry.name] : [])].join("/");
    const inserts = mode === "insert" || creating;
    // Egy lapon csak egyszer szereplő fájl (a képen kívül minden, DESIGN.md): ha már a lapon van, a sora halvány, nem választható.
    // Más projekt fájlja másolatként kerül a lapra, az mindig beilleszthető.
    const taken = entry => inserts && !folder?.foreign && entry.kind === "file" && mediaType(extensionOf(entry.name)) !== "image"
      && placed(entry, folder.source, inFolder(entry));
    const selectable = entry => !(folder?.foreign && ["web", "sheet"].includes(entry.kind)) && setup.selects.includes(entry.kind)
      && !(inserts && entry.kind === "sheet" && target(entry) === "/" + sheet) && !taken(entry)
      && (mode !== "pick" || extensions.includes(extensionOf(entry.name)));
    const removable = entry => entry?.kind === "file" && !!folder?.manageable && !folder.common && !folder.foreign;
    const filename = () => name.value.trim().normalize("NFC") + "." + format.value;
    const inFolder = entry => (folder.source ? folder.source + "/" : "") + entry.name;

    // Az alsó sáv a mostani állapothoz: mi történne a fő gombbal, vagy mi hiányzik még hozzá.
    function refresh() {
      let problem = "", hint = "", ready = !!folder && !busy;
      if (creating && picked) {
        hint = "Beillesztés: " + shownName(picked);
        ready = false;
      } else if (creating) {
        const value = name.value.trim();
        // Csak név írható be: se pont (kiterjesztés), se a fájlnévben tiltott jel.
        problem = !folder ? "" : folder.foreign ? "Más projektből csak beilleszteni lehet: jelölj ki egy fájlt."
          : !folder.manageable ? "Ebbe a mappába nincs jogod fájlt létrehozni."
          : /[.\/\\:\u0000-\u001f\u007f-\u009f]/u.test(value) ? "Csak nevet adj meg, pont és / \\ : nélkül; a formátum a listából választható."
          : value && folder.entries.some(entry => entry.kind === "file" && entry.name.normalize("NFC").toLowerCase() === filename().toLowerCase()) ? "Ilyen nevű fájl már van ebben a mappában." : "";
        hint = value ? filename() : "";
        ready &&= !!value;
      } else if (linking && address.value.trim()) {
        if (!/^https?:\/\/[^\s]+$/i.test(address.value.trim())) problem = "Adj meg egy http(s) webcímet.";
        else hint = "Külső webcím";
        ready = !busy;
      } else if (linking) hint = !folder || picked ? "" : "A mappa főlapja: " + folder.parts.at(-1);
      else ready &&= !!picked;
      say(problem || hint, !!problem);
      ok.disabled = !ready || !!problem;
      paste.disabled = !creating || busy || !picked;
      remove.disabled = busy || !removable(picked);
      newFolder.disabled = busy || !folder?.manageable || folder.common || folder.foreign;
      tabs.forEach((tab, index) => tab.setAttribute("aria-pressed", String(!!folder && !folder.foreign && folder.common === (index === 1))));
      if (others) others.value = folder?.foreign ? folder.parts[0] : "";
    }

    const rows = () => [...list.querySelectorAll("button:not(:disabled)")];
    function select(entry) {
      picked = entry;
      for (const row of list.querySelectorAll("button")) row.setAttribute("aria-pressed", String(row.entry === entry));
      if (entry) address.value = "";
      refresh();
    }
    // Mappa: belépés; más elemnél az első kattintás kijelöl, a dupla kattintás és az Enter választ.
    function rowFor(entry) {
      const enters = entry.kind === "folder", usable = enters || selectable(entry);
      // Hány lapon szerepel a projektben (a sor végén „[n]”, egy lapnál semmi, sehol: „⌀”): a többi lap a szerver indexéből (`sheets`), a
      // megnyitott lap élőben (`placed`, a még nem mentett változással együtt).
      const here = !folder.foreign && ["file", "web"].includes(entry.kind) && placed(entry, folder.source, inFolder(entry));
      const uses = typeof entry.sheets === "number" ? entry.sheets + (here ? 1 : 0) : null;
      const usage = (uses === null ? "" : uses ? " – " + uses + " lapon" + (here ? " (ezen is)" : "") : " – egyik lapon sincs")
        + (!enters && taken(entry) ? " – már a lapon van" : "");
      // A szám csak akkor áll ki, ha több lapon szerepel („[n]”), vagy egyiken sem („⌀”); egy lapnál nincs jel.
      const mark = uses === null || uses === 1 ? null : uses ? "[" + uses + "]" : "⌀";
      const row = element("button", "", {type: "button", className: "file-browser-row", disabled: !usable, title: entry.name + usage, entry},
        [...iconText(kindIcon[entry.kind], shownName(entry)), ...(entry.publicAccess ? [icon("butterfly")] : []),
          ...(mark ? [element("span", mark, {className: "file-browser-uses" + (here ? " is-here" : "")})] : [])]);
      if (enters) row.addEventListener("click", () => show(folder.path + "/" + encodeURIComponent(entry.name)));
      else if (usable) {
        row.addEventListener("click", () => select(entry));
        row.addEventListener("dblclick", () => { select(entry); finish(); });
        if (mode === "insert" && entry.kind !== "sheet" && folder.manageable && !folder.common && !folder.foreign && csrf) row.addEventListener("contextmenu", event => publicMenu(event, entry));
      }
      return row;
    }
    function draw() {
      const wanted = filter.value.trim().toLocaleLowerCase("hu");
      const entries = folder.entries.filter(entry => !wanted || shownName(entry).toLocaleLowerCase("hu").includes(wanted));
      const up = folder.parent && !wanted ? [element("button", "", {type: "button", className: "file-browser-row", title: "Egy szinttel feljebb (Backspace)"}, iconText("parent-up", ".."))] : [];
      up[0]?.addEventListener("click", () => show(folder.parent));
      list.replaceChildren(...up, ...(entries.length ? entries.map(rowFor) : [element("p", wanted ? "Nincs találat." : "Üres mappa.", {className: "muted"})]));
      if (picked && !entries.includes(picked)) picked = null;
      select(picked);
    }
    function drawPath() {
      const items = folder.parts.flatMap((part, index) => {
        const label = folder.common && index === 0 ? "Közös könyvtár" : part;
        if (index === folder.parts.length - 1) return [element("strong", label)];
        const crumb = element("button", label, {type: "button"});
        crumb.addEventListener("click", () => show(folder.parts.slice(0, index + 1).map((item, at) => folder.common && at === 0 ? item : encodeURIComponent(item)).join("/")));
        return [crumb, element("span", "/")];
      });
      trail.replaceChildren(...items);
    }

    // Egy mappa megnyitása; a régi lista az új megérkezéséig látszik (nem villan). Eredmény: sikerült-e.
    async function show(place) {
      const mine = ++turn, common = place.split("/")[0] === "@common";
      closeMenu();
      try {
        const listing = await answer(await fetch(common ? "/api/browse-common/" + place.split("/").slice(1).join("/")
          : "/api/browse/" + place + "?sheet=" + encodeURIComponent(path), {cache: "no-store"}), "A mappa nem nyitható meg.");
        if (mine !== turn) return true;
        const parts = decoded(listing.path);
        // Közös könyvtárnál a forrás maga az útvonal ("@common/…"), projektben a projekt utáni rész.
        folder = {...listing, parts, common, foreign: !common && parts[0] !== decodeURIComponent(project), source: common ? parts.join("/") : parts.slice(1).join("/")};
        picked = null;
        filter.value = "";
        if (!folder.foreign) lastPlaces.set(project, listing.path);
        const inside = list.contains(document.activeElement);
        drawPath();
        draw();
        list.scrollTop = 0;
        if (inside) rows()[0]?.focus();
        return true;
      } catch (error) {
        if (mine === turn) say(error.message, true);
        return false;
      }
    }

    // Jobb gombos menü: publikus jog ki/be (fájl: a mappa .settings.json-jában; .web: a .web mappában).
    const closeMenu = () => { menu?.remove(); menu = null; };
    function publicMenu(event, entry) {
      event.preventDefault();
      closeMenu();
      const toggle = element("button", "", {type: "button", className: "button"}, iconText("butterfly", entry.publicAccess ? "Publikus jog elvétele" : "Publikus jog hozzáadása"));
      toggle.addEventListener("click", async () => {
        closeMenu();
        const place = folder.path, next = !entry.publicAccess;
        const [url, body] = entry.kind === "web"
          ? ["/api/web-presentations/" + place, {reference: inFolder(entry), publicWeb: next}]
          : ["/api/file-public/" + place, {name: entry.asset ?? entry.name, publicAccess: next}];
        try {
          await answer(await fetch(url, {method: "PATCH", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify(body)}), "A jog módosítása sikertelen.");
          await show(place);
        } catch (error) { say(error.message, true); }
      });
      menu = element("div", "", {className: "context-menu panel file-browser-menu"}, [toggle]);
      const box = dialog.getBoundingClientRect();
      menu.style.left = (event.clientX - box.left) + "px";
      menu.style.top = (event.clientY - box.top) + "px";
      dialog.append(menu);
    }

    async function finish() {
      if (creating && picked ? paste.disabled : ok.disabled) return;
      if (creating && picked?.kind === "sheet") result = {kind: "sheet", name: picked.name, target: target(picked)};
      else if (creating && picked) result = {kind: picked.kind, name: picked.name, asset: picked.asset ?? null, source: folder.source, project: foreignProject() ?? project, common: folder.common};
      else if (creating) {
        const target = folder, full = filename();
        busy = true;
        refresh();
        try {
          // Az üres JSON-fájl is érvényes dokumentum legyen.
          const text = format.value === "json" ? "{}\n" : "", asset = await storeAttachment(new Blob([text]), target.path, csrf, full);
          result = {name: full, asset, source: target.source, text};
        } catch (error) { busy = false; refresh(); say(error.message, true); return; }
      } else if (linking) {
        const typed = address.value.trim();
        result = typed ? {kind: "url", target: typed}
          : picked?.kind === "web" ? {kind: "web", target: inFolder(picked)}
          : {kind: "sheet", target: target(picked)};
      } else if (picked.kind === "sheet") result = {kind: "sheet", name: picked.name, target: target(picked)};
      else result = {kind: picked.kind, name: picked.name, asset: picked.asset ?? null, source: folder.source, project: foreignProject() ?? project, common: folder.common};
      dialog.close();
    }

    // A kijelölt fájl a projekt lomtárába; onnan az oldaltérképen visszaállítható.
    remove.addEventListener("click", async () => {
      const entry = picked, place = folder.path;
      if (!removable(entry) || !confirm("Lomtárba helyezed: " + entry.name + "?\nA rá hivatkozó dobozok üresek maradnak, amíg vissza nem állítod.")) return;
      busy = true;
      refresh();
      try {
        await answer(await fetch("/api/folder/" + place, {method: "POST",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({action: "trash-file", name: entry.name})}), "A fájl törlése sikertelen.");
        busy = false;
        await show(place);
      } catch (error) { busy = false; refresh(); say(error.message, true); }
    });
    newFolder.addEventListener("click", async () => {
      const parent = folder.path;
      const title = await askName({heading: "Új mappa", label: "Név", kind: "folder", parent, confirm: "Létrehozás"});
      if (!title) return;
      try {
        const made = await answer(await fetch("/api/folder/" + parent, {method: "POST",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({action: "new-folder", name: title})}), "A mappa létrehozása sikertelen.");
        if (await show(made.path) && creating) name.focus();
      } catch (error) { say(error.message, true); }
    });
    tabs[0].addEventListener("click", () => show(path));
    tabs[1].addEventListener("click", () => show("@common"));
    // Más projekt: a választóban a többi olvasható projekt (a sajátot kihagyva), a listát az első megnyitáskor kéri le.
    const foreignProject = () => folder?.foreign ? encodeURIComponent(folder.parts[0]) : null;
    if (others) {
      fetch("/api/projects", {cache: "no-store"}).then(response => response.ok ? response.json() : []).then(items => {
        for (const item of items) if (item.name !== decodeURIComponent(project)) others.append(element("option", item.title || item.name, {value: item.name}));
        others.hidden = others.options.length < 2;
        refresh();
      }).catch(() => { others.hidden = true; });
      others.addEventListener("change", () => { if (others.value) show(encodeURIComponent(others.value)); else show(path); });
    }
    filter.addEventListener("input", () => { if (folder) draw(); });
    // A névmezőbe lépve a lista kijelölése megszűnik: a Létrehozás lesz a választás.
    const typing = () => { if (picked) select(null); else refresh(); };
    name.addEventListener("input", typing);
    name.addEventListener("focus", typing);
    paste.addEventListener("click", finish);
    format.addEventListener("change", refresh);
    address.addEventListener("input", () => { if (address.value.trim() && picked) { const typed = address.value; select(null); address.value = typed; } refresh(); });
    form.addEventListener("submit", event => { event.preventDefault(); finish(); });
    dialog.addEventListener("pointerdown", event => { if (menu && !menu.contains(event.target)) closeMenu(); });

    // Billentyűk: ↑ ↓ a listában, Enter belép vagy választ, Backspace egy szinttel feljebb, gépelésre szűrés; Esc bezár.
    dialog.addEventListener("keydown", event => {
      const items = rows(), at = items.indexOf(event.target), inFilter = event.target === filter;
      if (event.isComposing || event.ctrlKey || event.metaKey || event.altKey) return;
      // Esc lépcsőzetesen a szövegmezőkben (szűrés, név, webcím): 1. a beírt szöveg törlése, 2. üres mezőből a fókusz
      // elvétele, 3. (már mezőn kívül) az ablak bezárása.
      const field = [filter, name, address].includes(event.target) ? event.target : null;
      if (field && event.key === "Escape") {
        event.preventDefault();
        escaped = true;
        queueMicrotask(() => { escaped = false; });
        if (field.value) { field.value = ""; field.dispatchEvent(new Event("input")); }
        else { field.blur(); dialog.focus({preventScroll: true}); }
        return;
      }
      if (inFilter && event.key === "Enter") { event.preventDefault(); items[0]?.click(); items[0]?.focus(); }
      else if (inFilter && event.key === "ArrowDown") { event.preventDefault(); items[0]?.focus(); }
      else if (at < 0) return;
      else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        event.preventDefault();
        const next = items[at + (event.key === "ArrowDown" ? 1 : -1)];
        next?.focus();
        if (next) select(next.entry && next.entry.kind !== "folder" ? next.entry : null);
      } else if (event.key === "Enter" && event.target.entry && event.target.entry.kind !== "folder") { event.preventDefault(); select(event.target.entry); finish(); }
      else if (event.key === "Backspace") { event.preventDefault(); if (folder.parent) show(folder.parent); }
      else if (event.key.length === 1 && event.key !== " ") { event.preventDefault(); filter.value = event.key; draw(); filter.focus(); }
    });
    // Létrehozás közben az Esc sem zárja be: a kész fájl doboza különben elmaradna.
    // A mezőben kezelt Esc (törlés, fókusz elvétele) nem zárja be az ablakot.
    let escaped = false;
    dialog.addEventListener("cancel", event => { if (busy || escaped) event.preventDefault(); });
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result); }, {once: true});
    document.body.append(dialog);
    closeHeader(dialog);
    dialog.showModal();
    (creating ? name : filter).focus();
    refresh();
    const last = lastPlaces.get(project);
    (async () => {
      if (last && (setup.common || !last.startsWith("@common")) && await show(last)) return;
      show(path);
    })();
  });
}

// Törlés közös elemnél. `others`: a többi lap, ahol használják ({title, count}); `local`: dobozok száma ezen a lapon;
// `kind`: "file" (fájldoboz), "web" (.web doboz: a weboldal mappája) vagy "mixed".
// Alapból csak a doboz (a link) törlődik, a fájl / mappa marad; a lomtárba tétel külön választás.
// Válasz: "keep" | "delete" | "unlink" | null (bezárva: X, Esc, kattintás az ablakon kívül).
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
    const here = local > 1 ? "Ezen a lapon " + local + " doboz használja (a lomtárba tételnél mind törlődik)." : null;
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
        choice(upper(target) + " a lomtárba, a többi doboz üres doboz lesz", "unlink", "button danger"));
    } else {
      dialog.append(element("h3", kind === "web" ? "Weboldal törlése" : "Doboz törlése"), element("p", names.join(", ")),
        element("p", "Más lapon nincs használva." + (here ? " " + here : "")), actions);
      actions.append(choice("Csak a doboz törlődik (" + stays + ")", "keep", "button primary"),
        choice(upper(target) + " is a lomtárba kerül", "delete", "button danger"));
    }
    dialog.addEventListener("close", () => { dialog.remove(); resolve(answer); }, {once: true});
    document.body.append(dialog);
    closeHeader(dialog);
    dialog.showModal();
    // Enter: az első (kiemelt) gomb, „Csak a doboz törlődik”; Tab: a következő gomb. Bezárás: X, Esc, kattintás kívülre.
    actions.querySelector(".primary")?.focus();
  });
}
