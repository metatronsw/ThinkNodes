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

// A saját egérmutató megosztása alapból be van kapcsolva; a kikapcsolást a böngésző megjegyzi (eszköztár gombja).
const shareKey = "thinknodes:cursor-share";
export function cursorSharing() {
  try { return localStorage.getItem(shareKey) !== "off"; } catch { return true; }
}
export function setCursorSharing(on) {
  try { if (on) localStorage.removeItem(shareKey); else localStorage.setItem(shareKey, "off"); } catch {}
}
