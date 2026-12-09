export async function fetchPage(signal) {
  const response = await fetch(location.href, {cache: "no-store", signal});
  return {
    response,
    page: new DOMParser().parseFromString(await response.text(), "text/html"),
  };
}

// A képek (bélyegképek, előnézetek) megtartása egy rész cseréjekor: az új példány minden `<img>`-je helyére a régi, már
// kirajzolt elem kerül, ha ugyanarra a képre mutat (a cím `?v=` nélküli része egyezik). Így a cserénél nem villan (az új
// `<img>` a dekódolásáig üres, és a `no-cache` miatt mindegyik újra kérdez a szervertől: a lista egésze egyszerre villant).
// Ha a kép változata (`?v=`) más, a megtartott elem csak az új címet kapja: a böngésző a régi képet mutatja, amíg az új
// be nem töltődik – az sem villan.
const imageKey = img => (img.getAttribute("src") ?? "").split("?")[0];
// A cím a megjelenítési mód (`mode=`, site-mode.js) nélkül: a megtartott kép módja a lapé, a szerver HTML-je nem hordozza.
const withoutMode = source => {
  const url = new URL(source, location.href);
  url.searchParams.delete("mode");
  return url.pathname + url.search;
};
export function keepImages(existing, replacement) {
  const old = new Map();
  for (const img of existing.querySelectorAll("img[src]")) {
    const key = imageKey(img);
    if (!old.has(key)) old.set(key, []);
    old.get(key).push(img);
  }
  if (!old.size) return;
  for (const img of replacement.querySelectorAll("img[src]")) {
    const kept = old.get(imageKey(img))?.shift();
    if (!kept) continue;
    for (const {name, value} of img.attributes) if (name !== "src" && kept.getAttribute(name) !== value) kept.setAttribute(name, value);
    for (const {name} of [...kept.attributes]) if (!img.hasAttribute(name)) kept.removeAttribute(name);
    const source = img.getAttribute("src");
    img.replaceWith(kept);
    if (withoutMode(kept.getAttribute("src")) !== withoutMode(source)) kept.setAttribute("src", source);
  }
}

// Helyben igazítás (morph): a régi rész csomópontjai maradnak, csak az eltérő attribútumok, szövegek és csomópontok
// változnak. A teljes csere minden kártyát új elemre cserélt: a bélyegkép-keretek (`.preview-frame`, saját rajzolási
// réteg) újak lettek, és minden kép újra kirajzolódott – egyetlen megváltozott lap miatt is villant az egész lista.
// Az elemek párosítása kulccsal (lap útvonala, üzenet / ticket, nyitható elem kulcsa, mappa, azonosító, link – vagy az első gyereké, pl. a
// kártya `<li>`-je), kulcs nélkül a helyük szerint (azonos elemnév). A lenyíló elemek (`<details>`) nyitott / csukott
// állapotát nem írja felül (a felhasználóé), a nyitott felugró menüt egészében érintetlenül hagyja (lásd `liveAttribute`). A kép címe csak
// akkor íródik át, ha a megjelenítési mód (`mode=`) nélkül is más: a böngésző a régi képet mutatja az új betöltéséig.
const keyAttributes = ["data-path", "data-id", "data-ticket", "data-web-key", "data-drop-folder", "data-web", "id", "href"];
const ownKey = element => { for (const name of keyAttributes) { const value = element.getAttribute(name); if (value) return name + "=" + value; } return null; };
function keyOf(node) {
  if (node.nodeType !== 1) return null;
  const own = ownKey(node);
  if (own) return own;
  const child = node.firstElementChild?.matches("details.file-actions") ? node.firstElementChild.nextElementSibling : node.firstElementChild;
  const inner = child ? ownKey(child) : null;
  return inner ? node.tagName + ">" + inner : null;
}
// A szkript saját, a szerver HTML-jében nem szereplő elemei (`data-client-only`, pl. a Chat oldal kijelölősávja): a helyükön
// maradnak, a párosítás átlép rajtuk.
const clientOnly = node => node?.nodeType === 1 && node.hasAttribute("data-client-only");
const openPopup = element => element.tagName === "DETAILS" && element.open && element.matches(".file-actions, .new-item");
// A böngészőben kezelt attribútumok: a lenyíló elem és az ablak nyitottsága (a felhasználóé), a stílus (a szerver HTML-jében
// a CSP miatt nincs; szkript teszi rá, pl. a nevek színe), a csak szkripttel látszó elemek `hidden`-je (revealScripted).
const liveAttribute = (element, name) => (name === "open" && (element.tagName === "DETAILS" || element.tagName === "DIALOG"))
  || name === "style" || (name === "hidden" && element.hasAttribute("data-needs-script"));
function morphAttributes(from, to) {
  for (const {name} of [...from.attributes]) {
    if (to.hasAttribute(name) || liveAttribute(from, name)) continue;
    from.removeAttribute(name);
  }
  for (const {name, value} of to.attributes) {
    if (liveAttribute(from, name)) continue;
    const current = from.getAttribute(name);
    if (current === value) continue;
    if (name === "src" && from.tagName === "IMG" && current && withoutMode(current) === withoutMode(value)) continue;
    from.setAttribute(name, value);
  }
}
export function morph(from, to) {
  if (openPopup(from) || from.isEqualNode(to)) return;
  morphAttributes(from, to);
  // Űrlapmezőnél a beírt érték a felhasználóé; a sablon (`<template>`) tartalmát egészében cseréli.
  if (from.tagName === "TEMPLATE") { from.content.replaceChildren(...[...to.content.childNodes].map(node => document.importNode(node, true))); return; }
  const keyed = new Map();
  for (const child of from.children) { const key = keyOf(child); if (key && !keyed.has(key)) keyed.set(key, child); }
  let cursor = from.firstChild;
  const skipClient = () => { while (clientOnly(cursor)) cursor = cursor.nextSibling; };
  skipClient();
  for (const next of [...to.childNodes]) {
    const key = keyOf(next);
    let match = null;
    if (key) {
      match = keyed.get(key) ?? null;
      keyed.delete(key);
    } else if (cursor && cursor.nodeType === next.nodeType && (cursor.nodeType !== 1 || (cursor.tagName === next.tagName && !keyOf(cursor)))) {
      match = cursor;
    }
    if (!match) { from.insertBefore(document.importNode(next, true), cursor); continue; }
    if (match === cursor) { cursor = cursor.nextSibling; skipClient(); }
    else from.insertBefore(match, cursor);
    if (match.nodeType === 1) morph(match, next);
    else if (match.nodeValue !== next.nodeValue) match.nodeValue = next.nodeValue;
  }
  while (cursor) { const after = cursor.nextSibling; if (!clientOnly(cursor)) cursor.remove(); cursor = after; }
}

let pageUpdated = false;
// `inPlace`: helyben igazítás (morph) csere helyett – a sok képet mutató részeknél (kártyák, fa). Az űrlapos részeknél
// (beállítások, csevegés) marad a csere: ott a beküldés után friss, üres mezők kellenek.
export function updateSection(current, incoming, selector, {inPlace = false} = {}) {
  const existing = current.querySelector(selector);
  const replacement = incoming.querySelector(selector);
  if (!existing || !replacement || existing.isEqualNode(replacement)) return;
  if (inPlace) morph(existing, replacement);
  else {
    keepImages(existing, replacement);
    existing.replaceWith(replacement);
  }
  if (pageUpdated) return;
  pageUpdated = true;
  queueMicrotask(() => {
    pageUpdated = false;
    window.dispatchEvent(new Event("thinknodes-page-updated"));
  });
}

// Azonnali frissítés (pl. egy menüművelet után): ugyanaz, mint egy élő változáskor – az oldal újra lekérve, a részei
// helyben cserélve. `false`: az oldal nem figyel változásra (a hívó újratölt).
let manualRefresh = null;
export async function refreshPage() {
  if (!manualRefresh) return false;
  await manualRefresh();
  return true;
}

// Frissítés után a szerver más változata fut (a `thinknodes-updates` meta `data-build` értéke más): a lapon még a régi
// JS fut, ezért újra kell tölteni. Alapból azonnal újratölt, de ha éppen egy beviteli mezőben gépelnek, megvárja, amíg
// elhagyják. A szerkesztő saját kezelőt ad (`onNewBuild`): előbb ment, és csak szerkesztésen kívül tölt újra.
let newBuildHandler = null;
export function onNewBuild(handler) { newBuildHandler = handler; }
function reloadWhenIdle() {
  const active = document.activeElement;
  if (active?.matches?.("input, textarea, select, [contenteditable]:not([contenteditable=false])")) {
    active.addEventListener("blur", () => setTimeout(reloadWhenIdle), {once: true});
    return;
  }
  location.reload();
}
let reloading = false;
function newBuild() {
  if (reloading) return;
  reloading = true;
  (newBuildHandler ?? reloadWhenIdle)();
}

// `quiet` (ms): a változás után ennyi csendet vár a frissítéssel (a közben érkező változások egybeolvadnak), de
// legfeljebb `maxWait` ms-ig – szerkesztés közben így nem minden mentés hoz új oldalt.
// Nyugalmi állapotban (az előző változás óta több mint `maxWait` telt el) az első változás ennyi csendet vár.
const calmQuiet = 500;
export function watchPageUpdates(onChange, {quiet = 0, maxWait = 0} = {}) {
  const meta = document.querySelector('meta[name="thinknodes-updates"]');
  if (!meta?.dataset?.id) return;
  manualRefresh = async () => {
    const signal = new AbortController().signal;
    await onChange(signal, await fetchPage(signal));
  };
  const build = meta.dataset.build;
  let {id} = meta.dataset;
  let since = meta.content;
  let controller;
  let lastChange = 0;

  async function start() {
    controller?.abort();
    controller = new AbortController();
    const {signal} = controller;
    let failures = 0;
    while (!signal.aborted) {
      try {
        const response = await fetch("/api/page-changes/" + id + "?since=" + since, {cache: "no-store", signal});
        if (response.status === 410) {
          const current = await fetchPage(signal);
          const replacement = current.page.querySelector('meta[name="thinknodes-updates"]');
          if (!replacement) {
            await onChange(signal, current);
            return;
          }
          await onChange(signal, current);
          if (build && replacement.dataset.build && replacement.dataset.build !== build) newBuild();
          if (signal.aborted) return;
          id = replacement.dataset.id;
          since = replacement.content;
          failures = 0;
        } else {
          if (!response.ok) throw Error("A frissítések nem érhetők el.");
          const version = await response.text();
          failures = 0;
          if (!signal.aborted && version !== since) {
            // Nyugalomból jövő egyetlen változás (pl. a lap elhagyása után elkészült bélyegkép) rövid várakozással jön;
            // folyamatos változás (szerkesztés) alatt a teljes ritkítás (`quiet`, legfeljebb `maxWait`).
            const calm = Date.now() - lastChange > Math.max(maxWait, quiet);
            lastChange = Date.now();
            const latest = quiet > 0 ? await settle(version, signal, calm ? Math.min(quiet, calmQuiet) : quiet) : version;
            if (signal.aborted) return;
            await onChange(signal);
            if (signal.aborted) return;
            since = latest;
          }
        }
      } catch (error) {
        // Kapcsolat nélkül fokozatosan ritkuló újrapróbálkozás (1, 2, 4, 5 mp): offline állapotban kevesebb kérés és munka.
        if (!signal.aborted) await new Promise(resolve => setTimeout(resolve, Math.min(5000, 1000 * 2 ** failures++)));
        continue;
      }
    }
  }

  // Csendre várás: újabb változás a `quiet` időn belül újraindítja, a `maxWait` lejártáig. Az utolsó látott változatot adja.
  async function settle(version, signal, pause = quiet) {
    const deadline = Date.now() + maxWait;
    while (!signal.aborted) {
      const wait = Math.min(pause, deadline - Date.now());
      if (wait <= 0) break;
      const poll = new AbortController(), stop = () => poll.abort();
      signal.addEventListener("abort", stop, {once: true});
      const timer = setTimeout(stop, wait);
      try {
        const response = await fetch("/api/page-changes/" + id + "?since=" + version, {cache: "no-store", signal: poll.signal});
        const next = response.ok ? await response.text() : version;
        if (next === version) break;
        version = next;
      } catch { break; }
      finally { clearTimeout(timer); signal.removeEventListener("abort", stop); }
    }
    return version;
  }

  window.addEventListener("pagehide", () => controller?.abort());
  window.addEventListener("pageshow", event => { if (event.persisted) start(); });
  // Újratöltés nélküli oldalváltás után (pl. az oldaltérkép mappái között): a dokumentum új feliratkozására vált.
  resubscribe = () => {
    const current = document.querySelector('meta[name="thinknodes-updates"]');
    if (!current?.dataset?.id) { controller?.abort(); return; }
    id = current.dataset.id;
    since = current.content;
    start();
  };
  start();
}
let resubscribe = () => {};
export function restartPageUpdates() { resubscribe(); }
