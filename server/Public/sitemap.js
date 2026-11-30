// A mappa oldaltérképe (Server.swift sitemapPage; docs/sitemap-plan.md). Az oldal szkript nélkül is teljes: itt csak a
// fokozatos javítás van – a jobb oldali megtekintő keret (`<noscript><iframe>`) helyén sima kép, az oldal részei
// változáskor teljes újratöltés nélkül cserélődnek, és a kártyák helyi menüje (cards.js).
import {fetchPage, updateSection, watchPageUpdates, restartPageUpdates} from "./page-updates.js";
import {isPost, submitInPlace} from "./inplace-forms.js";
import "./cards.js";

let main = document.querySelector("#sitemap");

// A megtekintő képe: a szerver rajza a revízióval címezve; a link a lap címe (szerkesztő).
function mountView(source = main) {
  const frame = main.querySelector(".sitemap-frame"), from = source.querySelector(".sitemap-frame");
  if (!frame || !from) return;
  for (const key of ["viewSrc", "viewHref", "viewTitle", "viewRatio"]) frame.dataset[key] = from.dataset[key] ?? "";
  // A keret magassága a rajz méretarányából (a szerver adja; a kép betöltése után a valódi arány).
  const sizer = frame.querySelector(".sitemap-sizer");
  if (sizer && frame.dataset.viewRatio) sizer.setAttribute("viewBox", "0 0 " + frame.dataset.viewRatio);
  let link = frame.querySelector("a.sitemap-picture");
  if (!link) {
    link = document.createElement("a");
    link.className = "sitemap-picture";
    link.append(document.createElement("img"));
    frame.append(link);
  }
  const image = link.firstElementChild;
  link.href = frame.dataset.viewHref;
  link.title = "Megnyitás";
  image.alt = frame.dataset.viewTitle;
  if (image.getAttribute("src") !== frame.dataset.viewSrc) image.setAttribute("src", frame.dataset.viewSrc);
  image.onload = () => {
    const ratio = image.naturalWidth / image.naturalHeight;
    if (sizer && ratio > 0 && Number.isFinite(ratio)) sizer.setAttribute("viewBox", "0 0 1000 " + Math.round(1000 / Math.min(3, Math.max(1 / 3, ratio))));
  };
  const background = frame.querySelector(".canvas-background rect"), next = from.querySelector(".canvas-background rect");
  if (background && next) background.setAttribute("fill", next.getAttribute("fill"));
}
mountView();

// A Log sorainál a szerző nevének színe (a Log oldalán is szkript teszi rá: a stílus-attribútum tiltott).
function paintPeople() { for (const name of main.querySelectorAll(".track-person-name[data-color]")) name.style.color = name.dataset.color; }
paintPeople();

// Az oldal részeinek cseréje egy lekért oldalból (változáskor, illetve a mutatott lap váltásakor).
const sections = ["[data-current-document]", ".viewer-heading", "[data-sitemap-log]", "[data-sitemap-tree]", ".sitemap-view-head",
  ".sitemap-view-foot", ".sitemap-notes", "[data-sitemap-files]", "[data-sitemap-settings]"];
function adopt(page) {
  const next = page.querySelector("#sitemap");
  if (!next) return false;
  // Más szerkezetű jobb oldal (a megtekintő keret megjelent vagy megszűnt: jelszavas / üres mappa): a nézet egészében
  // cserélődik (a <noscript> nélkül, a képet a mountView teszi ki); a lap leírása megjelenik / eltűnik a keret alatt.
  // Így a lapváltás sosem tölti újra az oldalt.
  const view = main.querySelector("[data-sitemap-view]"), nextView = next.querySelector("[data-sitemap-view]");
  if (!view || !nextView) return false;
  if (!!nextView.querySelector(".sitemap-frame") !== !!view.querySelector(".sitemap-frame")) {
    for (const element of nextView.querySelectorAll("noscript")) element.remove();
    view.replaceWith(nextView);
  } else {
    const notes = view.querySelector(".sitemap-notes"), nextNotes = nextView.querySelector(".sitemap-notes");
    if (notes && !nextNotes) notes.remove();
    else if (!notes && nextNotes) view.append(nextNotes);
  }
  // A Szerkesztők kezelése panel nyitva marad, ha a felhasználó lenyitotta (az élő frissítés nem csukja be).
  const editorsOpen = main.querySelector("[data-editor-manager]")?.open;
  for (const selector of sections) updateSection(main, next, selector);
  const editors = main.querySelector("[data-editor-manager]");
  if (editors && editorsOpen) editors.open = true;
  mountView(next);
  paintPeople();
  Object.assign(main.dataset, next.dataset);
  if (document.title !== page.title) document.title = page.title;
  return true;
}

// Kattintás egy lap kártyájára: az lesz a jobb oldalon mutatott lap (helyben, újratöltés nélkül); a már kijelölt lapra
// kattintva, illetve bármelyikre duplán kattintva a szerkesztő nyílik meg. Szkript nélkül ugyanezt a kártya címe adja
// (első kattintás: megtekintés, második: szerkesztő).
const cardOf = event => event.target.closest?.("#sitemap .tree-sheet > a.sub-preview[data-path]");
const plainClick = event => event.button === 0 && !event.ctrlKey && !event.metaKey && !event.shiftKey && !event.altKey;
let selecting = null;
document.addEventListener("click", async event => {
  const card = cardOf(event);
  if (!card || !plainClick(event)) return;
  event.preventDefault();
  const item = card.parentElement;
  if (item.classList.contains("is-current")) { location.assign("/" + card.dataset.path); return; }
  // Azonnali jelzés (a dupla kattintás második kattintása már a kijelöltre érkezik), majd az oldal részeinek cseréje.
  for (const other of main.querySelectorAll(".tree-sheet.is-current")) other.classList.remove("is-current");
  item.classList.add("is-current");
  const address = card.href, turn = selecting = {};
  try {
    const response = await fetch(address, {cache: "no-store"});
    if (turn !== selecting) return;
    const page = new DOMParser().parseFromString(await response.text(), "text/html");
    if (!response.ok || response.redirected || !adopt(page)) { location.assign(address); return; }
    history.replaceState(null, "", address);
  } catch { location.assign(address); }
});
document.addEventListener("dblclick", event => {
  const card = cardOf(event);
  if (card) { event.preventDefault(); location.assign("/" + card.dataset.path); }
});

// Változáskor az oldal újra lekérve, a részei helyben cserélve. A megtekintő keretét nem cseréljük (a lekért lapban a
// `<noscript>` tartalma élő elemként érkezne): csak a kép címe frissül.
watchPageUpdates(async (signal, incoming) => {
  const {response, page} = incoming ?? await fetchPage(signal);
  if (signal?.aborted) return;
  if (response.status >= 500) throw new Error("Az oldal nem érhető el.");
  const next = page.querySelector("#sitemap");
  if (response.redirected || !next) { location.reload(); return; }
  if (next.dataset.editable !== main.dataset.editable || next.dataset.member !== main.dataset.member) { location.reload(); return; }
  if (!adopt(page)) { location.reload(); return; }
  const header = document.querySelector(".worksheet-nav"), nextHeader = page.querySelector(".worksheet-nav");
  if (header && nextHeader) for (const selector of [".header-left", ".header-parent", ".header-actions"]) updateSection(header, nextHeader, selector);
});

// Mappaváltás újratöltés nélkül: a fa mappái, a fájlok útvonala, a fejléc útvonala és Fel gombja egy másik mappa
// oldaltérképére visznek. Szkripttel az oldal lekérve, a fő rész és a fejléc helyben cserélődik (a változásfigyelés az új
// mappára iratkozik át, a cím az előzményekbe kerül); szkript nélkül ugyanezek sima linkek. Ha a cél nem oldaltérkép
// (pl. belépés, jelszó), a böngésző rendesen megnyitja.
const folderLink = event => {
  const link = event.target.closest?.("a[href]");
  if (!link || link.target || link.origin !== location.origin) return null;
  return link.matches("#sitemap .tree-folder > summary > a, #sitemap a.file-path, .worksheet-nav a.crumb, .worksheet-nav a.nav-up") ? link : null;
};
let navigating = null;
async function openFolder(address, push) {
  const turn = navigating = {};
  try {
    const response = await fetch(address, {cache: "no-store"});
    if (turn !== navigating) return;
    const page = new DOMParser().parseFromString(await response.text(), "text/html");
    const next = page.querySelector("#sitemap");
    if (!response.ok || response.redirected || !next) { location.assign(address); return; }
    // A lekért lapban a <noscript> tartalma élő elemként érkezne (a megtekintő keret): kimarad, a képet a mountView teszi ki.
    for (const element of next.querySelectorAll("noscript")) element.remove();
    main.replaceWith(next);
    main = next;
    mountView();
    paintPeople();
    const header = document.querySelector(".worksheet-nav"), nextHeader = page.querySelector(".worksheet-nav");
    if (header && nextHeader) header.replaceWith(nextHeader);
    const meta = document.querySelector('meta[name="thinknodes-updates"]'), nextMeta = page.querySelector('meta[name="thinknodes-updates"]');
    if (meta && nextMeta) meta.replaceWith(nextMeta);
    for (const [name, value] of [["og:title"], ["og:image"], ["og:url"], ["og:description"]].map(([p]) => [p, page.querySelector(`meta[property="${p}"]`)])) {
      const current = document.querySelector(`meta[property="${name}"]`);
      if (current && value) current.replaceWith(value); else if (current) current.remove();
    }
    document.title = page.title;
    if (push) history.pushState({sitemap: true}, "", address);
    scrollTo(0, 0);
    restartPageUpdates();
  } catch { location.assign(address); }
}
document.addEventListener("click", event => {
  const link = folderLink(event);
  if (!link || !plainClick(event)) return;
  event.preventDefault();
  openFolder(link.href, true);
});
window.addEventListener("popstate", () => openFolder(location.href, false));

// A Projekt beállítások űrlapjai (beállító gombok, jelszó, Szerkesztők kezelése): JavaScript nélkül sima űrlapok (a
// szerver ide irányít vissza); szkripttel újratöltés nélkül mennek, és a válaszoldalból az oldal részei cserélődnek.
document.addEventListener("submit", event => {
  const form = event.target;
  if (!(form instanceof HTMLFormElement) || event.defaultPrevented || !isPost(form) || !form.closest("#sitemap [data-sitemap-settings]")) return;
  submitInPlace(event, page => adopt(page));
});
