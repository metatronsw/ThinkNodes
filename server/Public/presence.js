// Jelenlét megjelenítése: a felhasználók avatarja a saját színükkel. Az avatarok fekete alakzatok
// (/icons/avatar-N.svg, benne a `#a` csoport), a színt a `fill` öröklése adja (stílus-attribútum nélkül).
const ns = "http://www.w3.org/2000/svg";

export function avatarSymbol(avatar, color, className = "peer-avatar") {
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("class", className);
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("aria-hidden", "true");
  if (color) svg.setAttribute("fill", color);
  const use = document.createElementNS(ns, "use");
  use.setAttribute("href", "/icons/avatar-" + avatar + ".svg#a");
  svg.append(use);
  return svg;
}

// A saját egérmutató megosztása alapból be van kapcsolva (eszköztár gombja). Bejelentkezve a fiókhoz kötődik
// (UserPreferences.cursorShare: a szerkesztő adja át `useAccountCursorSharing`-gel, a váltást a fiókba menti);
// belépés nélkül a böngésző jegyzi meg.
const shareKey = "thinknodes:cursor-share";
let account = null;   // {on, save(on)} – bejelentkezett szerkesztőben
export function useAccountCursorSharing(on, save) {
  account = {on: on !== false, save};
  // Átállás: ebben a böngészőben korábban kikapcsolt megosztás a fiókba kerül.
  let local = false;
  try { local = localStorage.getItem(shareKey) === "off"; localStorage.removeItem(shareKey); } catch {}
  if (local && account.on) { account.on = false; save(false); }
}
export function cursorSharing() {
  if (account) return account.on;
  try { return localStorage.getItem(shareKey) !== "off"; } catch { return true; }
}
export function setCursorSharing(on) {
  if (account) { account.on = on; account.save(on); return; }
  try { if (on) localStorage.removeItem(shareKey); else localStorage.setItem(shareKey, "off"); } catch {}
}
