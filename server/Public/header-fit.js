// A munkalap fejlécének fokozatos tömörítése görgetősáv helyett (app.css „Fejléc fokozatos tömörítése”):
// teljes → ikonos gombok → sorszámos útvonal → két sor (széles logóval) → két sor sorszámos útvonallal
// → két sor ikonos logóval. Mindkét sornak egy sorban kell maradnia.
const levels = [[], ["compact"], ["compact", "numbered"], ["compact", "stacked"], ["compact", "stacked", "numbered"],
  ["compact", "stacked", "numbered", "narrow-brand"]];
const every = [...new Set(levels.flat())];

const firstRow = ".header-left, .worksheet-close, .sidebar-open-canvas";

function singleLine(elements) {
  const tops = elements.filter(element => element.getBoundingClientRect().width > 0)
    .map(element => element.getBoundingClientRect().top);
  return !tops.length || Math.max(...tops) - Math.min(...tops) < 3;
}

// Az adott sorba tartozó gombok (a konténerek belsejében lévők is).
function buttons(children) {
  return children.flatMap(child => child.matches(".header-button, .button") ? [child] : [...child.querySelectorAll(".header-button, .button")]);
}

function overflowing(nav) {
  if (nav.scrollWidth > nav.clientWidth + 1) return true;
  const site = nav.matches(".site-header");
  // Egy soros módban minden gomb egy sorban van (a sortörés is túlcsordulásnak számít).
  if (!nav.classList.contains("stacked")) {
    const all = site ? [...nav.children] : [...nav.children].filter(child => !child.matches(".header-parent"));
    if (!singleLine(buttons(all))) return true;
  }
  if (nav.classList.contains("stacked") && site) return false;  // a főoldal két soros elrendezése mindig elfér
  if (nav.classList.contains("stacked")) {
    // Munkalap fejléce: felül menü, márka, útvonal, bezárás; a főoldalon felül márka és műveletek, alul a kereső.
    const top = site ? ".header-left, .header-actions" : firstRow;
    const first = [...nav.children].filter(child => child.matches(top));
    const second = [...nav.children].filter(child => !child.matches(top) && (site || !child.matches(".header-parent")));
    if (!singleLine(buttons(first)) || !singleLine(buttons(second))) return true;
  }
  const crumbs = nav.querySelector(".breadcrumbs");
  if (crumbs && crumbs.scrollWidth > crumbs.clientWidth + 1) return true;
  const right = nav.getBoundingClientRect().right + 1;
  return [...nav.querySelectorAll(".header-button, .button, input")].some(element => {
    const bounds = element.getBoundingClientRect();
    return bounds.width > 0 && bounds.right > right;
  });
}

function fit(nav) {
  for (const level of levels) {
    nav.classList.remove(...every);
    nav.classList.add(...level);
    if (!overflowing(nav)) return;
  }
}

function watch(nav) {
  let queued = false;
  const resize = new ResizeObserver(() => schedule()), mutation = new MutationObserver(() => schedule());
  const schedule = () => {
    if (queued) return;
    queued = true;
    requestAnimationFrame(() => {
      queued = false;
      // A lecserélt (az oldalból kikerült) fejléc figyelése megszűnik.
      if (!nav.isConnected) { resize.disconnect(); mutation.disconnect(); window.removeEventListener("resize", schedule); return; }
      fit(nav);
    });
  };
  resize.observe(nav.parentElement ?? nav);
  mutation.observe(nav, {childList: true, subtree: true, characterData: true});
  window.addEventListener("resize", schedule);
  document.fonts?.ready?.then(schedule);
  schedule();
}

const watched = new WeakSet();
function watchAll() {
  for (const nav of document.querySelectorAll(".worksheet-nav, .site-header")) {
    if (watched.has(nav)) continue;
    watched.add(nav);
    watch(nav);
  }
}
watchAll();
// Újratöltés nélküli oldalváltás (az oldaltérkép mappái között) után a fejléc új elem: azonnal az is tördelődik.
new MutationObserver(watchAll).observe(document.body, {childList: true});

// Kijelentkezéskor a böngészőben tárolt keresési előzmények törlődnek (CODEX F2): közös gépen, ugyanabban a
// böngészőprofilban a következő felhasználó ne lássa, mit keresett az előző.
document.addEventListener("submit", event => {
  if (!event.target?.matches?.('form[action="/logout"]')) return;
  try {
    for (const key of Object.keys(localStorage)) if (key.startsWith("thinknodes/search-history/")) localStorage.removeItem(key);
  } catch { /* Tárhely nélkül nincs mit törölni. */ }
}, true);
