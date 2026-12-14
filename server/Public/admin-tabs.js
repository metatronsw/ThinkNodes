// Beállítások (admin) oldal fülei (Server.swift adminPage, 2026-12-14). Szkript nélkül minden fül látszik egymás alatt, a
// fülsor ugrólinkként működik; szkripttel egyszerre egy fül látszik (`html.admin-tabbed`, `.admin-tab.is-active`).
// Melyik fül: a cím horgonya (a fül maga, vagy bármely benne lévő elem – a régi horgonyok, pl. `#users`,
// `#project-permissions`, `#admin-messages` is a tartalmazó fület nyitják), különben a legutóbb választott (a lap
// munkamenetében), különben az első. Az élő frissítés és az újratöltés nélküli űrlapküldés a teljes tartalmat cseréli:
// utána (`thinknodes-page-updated`) a választott fül marad.
const storageKey = "thinknodes-admin-tab";

function remembered() {
  try { return sessionStorage.getItem(storageKey); } catch { return null; }
}

function remember(id) {
  try { sessionStorage.setItem(storageKey, id); } catch {}
}

function hashTarget() {
  const id = decodeURIComponent(location.hash.slice(1));
  return id ? document.getElementById(id) : null;
}

function show(id, {focus = false} = {}) {
  const panels = [...document.querySelectorAll(".admin-shell .admin-tab")];
  if (!panels.length) return;
  const panel = panels.find(item => item.id === id) ?? panels[0];
  document.documentElement.classList.add("admin-tabbed");
  for (const item of panels) item.classList.toggle("is-active", item === panel);
  for (const link of document.querySelectorAll(".admin-tabs .admin-tab-link")) {
    const active = link.getAttribute("href") === "#" + panel.id;
    if (active) link.setAttribute("aria-current", "page"); else link.removeAttribute("aria-current");
  }
  remember(panel.id);
  if (focus) panel.querySelector("h2")?.focus?.({preventScroll: true});
}

function apply() {
  const target = hashTarget();
  const panel = target?.closest?.(".admin-tab");
  show(panel?.id ?? remembered());
  // Belső horgonynál (pl. `#mcp-endpoint`) az elem a megnyitott fülben látszódjon.
  if (target && panel && target !== panel) target.scrollIntoView({block: "start"});
}

document.addEventListener("click", event => {
  const link = event.target.closest?.(".admin-tabs .admin-tab-link");
  if (!link || event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  const id = link.getAttribute("href").slice(1);
  // A cím a fület mutatja (újratöltés, könyvjelző), görgetés nélkül.
  history.replaceState(history.state, "", "#" + id);
  show(id);
});

// Nyilakkal a fülsorban: előző / következő fül.
document.addEventListener("keydown", event => {
  const link = event.target.closest?.(".admin-tabs .admin-tab-link");
  if (!link || (event.key !== "ArrowRight" && event.key !== "ArrowLeft")) return;
  const links = [...document.querySelectorAll(".admin-tabs .admin-tab-link")];
  const next = links[(links.indexOf(link) + (event.key === "ArrowRight" ? 1 : links.length - 1)) % links.length];
  event.preventDefault();
  next.focus();
  next.click();
});

window.addEventListener("hashchange", apply);
window.addEventListener("thinknodes-page-updated", () => show(remembered()));
apply();
