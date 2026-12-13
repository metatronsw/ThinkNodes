// Jelenlét megjelenítése: a felhasználók avatarja a saját színükkel. Az avatarok fekete alakzatok
// (/icons/avatar-N.svg, benne a `#a` csoport), a színt a `fill` öröklése adja (stílus-attribútum nélkül). A vendég
// avatarja a `guest` alakzat (/icons/guest-avatar.svg). Ha a felhasználó Google-profilképe az avatar (`photo`: a szerver
// saját címe, /avatar/<név>?v=…), kerek kép a színével keretezve – de csak bejelentkezett nézőnek (a vendégnek a szerver
// nem is adja ki a képet: `usePhotos(false)`, és az ikon marad).
const ns = "http://www.w3.org/2000/svg";

let photos = true;
export function usePhotos(on) { photos = !!on; }
/// A fotó címe, ha megjeleníthető (bejelentkezett néző, a szerver saját /avatar/ címe); különben null.
export function photoAddress(photo) {
  return photos && typeof photo === "string" && /^\/avatar\/[A-Za-z0-9-]+\?v=\d+$/.test(photo) ? photo : null;
}

/// Az avatar ikonfájlja: 1…32 a választható ikonok, `guest` a vendégé (nem választható, külön fájl).
export function avatarIcon(avatar) {
  return avatar === "guest" ? "/icons/guest-avatar.svg" : "/icons/avatar-" + (avatar || 1) + ".svg";
}

export function avatarSymbol(avatar, color, className = "peer-avatar", photo = null) {
  const src = photoAddress(photo);
  if (src) {
    const image = document.createElement("img");
    image.className = className + " avatar-photo";
    image.src = src;
    image.alt = "";
    image.decoding = "async";
    image.setAttribute("aria-hidden", "true");
    if (color) image.style.setProperty("--avatar-ring", color);
    return image;
  }
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("class", className);
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("aria-hidden", "true");
  if (color) svg.setAttribute("fill", color);
  const use = document.createElementNS(ns, "use");
  use.setAttribute("href", avatarIcon(avatar) + "#a");
  svg.append(use);
  return svg;
}

/// Vendég megjelenített neve a sorszámával („Vendég 2”).
export function guestName(guest) { return guest ? "Vendég " + guest : "Vendég"; }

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
