import {avatarSymbol, guestName} from "./presence.js?v=3";

// Ping hangja: rövid, csengő kéthangú szinuszjel (Public/ping.wav; a korábbi Web Audio-hanggal azonos paraméterekkel
// előállítva). Teszt ág: a Web Audio hangkörnyezete (new AudioContext) Chrome-ban 250–290 ms-ig szinkron blokkolta a
// főszálat (első lenyomás: első kijelölés / pásztázás akadása); a médiaelem lejátszása nem a főszálon indul. A böngésző a
// lapon egyszer már megtörtént felhasználói művelet után enged hangot; addig a lejátszás csendben elmarad.
let sound;
export function playPingSound() {
  sound ??= new Audio("/ping.wav");
  sound.currentTime = 0;
  sound.play().catch(() => {});
}

// Ping a lapon: a `world` (a vászon világkonténere) legfelső, saját rétegében, minden doboz, vonal és élő weboldal fölött.
// A réteg nem vág le semmit (a doboz elemében a táguló keret a ráhagyás szélén levágódott), és a ping végén eltűnik.
// `point`: a közepe a lap koordinátáiban; `color`: a küldő színe, nélküle a régi narancs.
export function flashPing(world, point, width = 24, height = 24, color = "#f58a16") {
  if (!world || !point) return;
  const create = name => document.createElementNS("http://www.w3.org/2000/svg", name);
  const layer = create("svg"), frame = create("rect");
  layer.setAttribute("class", "ping-layer");
  layer.setAttribute("aria-hidden", "true");
  layer.setAttribute("data-editor-only", "");
  Object.assign(layer.style, {left: point.x + "px", top: point.y + "px"});
  for (const [key, value] of Object.entries({class: "node-ping", x: -width / 2, y: -height / 2, width, height, rx: Math.min(12, width / 2),
    fill: "none", stroke: color, "stroke-width": 4})) frame.setAttribute(key, value);
  frame.style.setProperty("--ping-color", color);
  layer.append(frame);
  world.append(layer);
  frame.addEventListener("animationend", () => layer.remove(), {once: true});
}

// Képernyőn kívüli ping: a látható terület (`bounds`, képernyő-koordinátában) szélén nyíl mutat a ping felé, a küldő
// színével és avatarjával; a pinggel együtt halványul el. `locate()`: a ping helye a képernyőn (DOMRect), kattintáskor
// is újra lekérdezve; `jump(rect, bounds)`: a nézet odaigazítása. Ha a ping közepe jól láthatóan a területen belül
// van (a széleitől legalább `margin` pixelre), nem rajzol semmit; a szélén épp csak belógó vagy a panel alá eső ping is nyilat kap.
export function pingOffscreen(locate, bounds, {color, name, avatar, photo, guest}, jump, margin = 24) {
  const target = locate();
  if (!target || !bounds || bounds.width <= 0 || bounds.height <= 0) return null;
  const tx = (target.left + target.right) / 2, ty = (target.top + target.bottom) / 2;
  if (tx >= bounds.left + margin && tx <= bounds.right - margin && ty >= bounds.top + margin && ty <= bounds.bottom - margin) return null;
  const cx = bounds.left + bounds.width / 2, cy = bounds.top + bounds.height / 2;
  const dx = tx - cx, dy = ty - cy;
  const inset = 40;
  const reach = Math.min(Math.max(1, bounds.width / 2 - inset) / Math.abs(dx || 1e-9), Math.max(1, bounds.height / 2 - inset) / Math.abs(dy || 1e-9));
  const arrow = document.createElement("button");
  arrow.type = "button";
  arrow.className = "ping-arrow";
  if (guest) name = guestName(guest);
  arrow.title = (name ? name + " pingelt" : "Ping") + " – ugrás oda";
  arrow.setAttribute("aria-label", arrow.title);
  arrow.style.left = cx + dx * reach + "px";
  arrow.style.top = cy + dy * reach + "px";
  arrow.style.setProperty("--ping-color", color || "#f58a16");
  const pointer = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  pointer.setAttribute("class", "ping-arrow-pointer");
  pointer.setAttribute("viewBox", "-30 -30 60 60");
  pointer.setAttribute("aria-hidden", "true");
  pointer.innerHTML = '<path d="M29 0 17-9.5V9.5z" stroke="white" stroke-width="2" stroke-linejoin="round"/>';
  pointer.style.transform = "rotate(" + Math.atan2(dy, dx) + "rad)";
  arrow.append(pointer);
  if (avatar || guest) arrow.append(avatarSymbol(guest ? "guest" : avatar, color, "ping-arrow-avatar", guest ? null : photo));
  arrow.addEventListener("animationend", () => arrow.remove(), {once: true});
  arrow.addEventListener("click", () => {
    arrow.remove();
    const now = locate();
    if (now) jump(now, bounds);
  });
  (document.fullscreenElement ?? document.body).append(arrow);
  return arrow;
}

// A látható terület: az elem téglalapja az ablakra vágva; a megadott, fölötte lévő oldalpanelek (pl. a jobb oldali
// tulajdonságpanel) által takart sáv levonva.
export function visibleBounds(element, panels = []) {
  const rect = element?.getBoundingClientRect();
  if (!rect) return null;
  let left = Math.max(rect.left, 0), top = Math.max(rect.top, 0);
  let right = Math.min(rect.right, innerWidth), bottom = Math.min(rect.bottom, innerHeight);
  for (const panel of panels) {
    const p = panel?.getBoundingClientRect();
    if (!p || !p.width || !p.height || p.bottom <= top || p.top >= bottom) continue;
    if (p.left > (left + right) / 2 && p.left < right) right = p.left;
    else if (p.right < (left + right) / 2 && p.right > left) left = p.right;
  }
  return new DOMRect(left, top, Math.max(0, right - left), Math.max(0, bottom - top));
}
