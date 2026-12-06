// Jelenlévő felugró ablaka: a résztvevő gombja fölé állva (vagy billentyűzettel ráállva) kis ablak mutatja, hol van a
// felhasználó (melyik lapon, szerkeszti vagy nézi, vagy az oldaltérképen), és ha a gombja szürke, azt is, miért.
// Az adat a gomb `data-peer-info` attribútumában: `{places: [szöveg], away: szöveg?}` (JSON) – a szerkesztő (editor.js)
// és az oldaltérkép (Server.swift sitemapChatSection) is így adja. Egy ablak van, a dokumentumon delegált figyelővel:
// a gombok cseréje (Vue, az oldaltérkép szekciócseréje) után sem kell újra kötni. Érintőképernyőn nincs rámutatás:
// ott a koppintás nyitja (a következő érintésig marad), ugyanarra a gombra koppintva bezárul.
const gap = 8, margin = 8;
let popup = null, owner = null, timer = null;

function close() {
  clearTimeout(timer);
  document.removeEventListener("pointermove", orphan);
  owner = null;
  popup?.remove();
  popup = null;
}

function show(button) {
  let info;
  try { info = JSON.parse(button.dataset.peerInfo || "{}"); } catch { return; }
  close();
  owner = button;
  popup = document.createElement("div");
  popup.className = "peer-popup";
  popup.setAttribute("role", "tooltip");
  const name = button.querySelector(".participant-name, .track-person-name")?.textContent || button.dataset.mention || "";
  const title = document.createElement("strong");
  title.textContent = name;
  popup.append(title);
  // Megjeleníthető név esetén a felhasználónév (említéshez ez kell).
  if (info.user) {
    const row = document.createElement("span");
    row.className = "peer-popup-user";
    row.textContent = "@" + info.user;
    popup.append(row);
  }
  for (const line of info.places ?? []) {
    const row = document.createElement("span");
    row.textContent = line;
    popup.append(row);
  }
  if (info.away) {
    const row = document.createElement("span");
    row.className = "peer-popup-away";
    row.textContent = info.away;
    popup.append(row);
  }
  document.body.append(popup);
  // A gomb fölé (ha ott nincs hely, alá), vízszintesen a gombhoz igazítva, a képernyőn belül.
  const box = button.getBoundingClientRect(), size = popup.getBoundingClientRect();
  const top = box.top - gap - size.height >= margin ? box.top - gap - size.height : Math.min(innerHeight - margin - size.height, box.bottom + gap);
  const left = Math.max(margin, Math.min(innerWidth - margin - size.width, box.left + box.width / 2 - size.width / 2));
  popup.style.left = left + "px";
  popup.style.top = top + "px";
  document.addEventListener("pointermove", orphan, {passive: true});
}

const peerButton = target => target?.closest?.("[data-peer-info]");
document.addEventListener("pointerover", event => {
  if (event.pointerType === "touch") return;
  const button = peerButton(event.target);
  if (!button || button === owner) return;
  clearTimeout(timer);
  timer = setTimeout(() => show(button), 150);
});
document.addEventListener("pointerout", event => {
  if (event.pointerType === "touch") return;
  const button = peerButton(event.target);
  if (!button || button.contains(event.relatedTarget)) return;
  close();
});
document.addEventListener("focusin", event => { const button = peerButton(event.target); if (button?.matches(":focus-visible")) show(button); });
document.addEventListener("focusout", event => { if (peerButton(event.target) === owner) close(); });
// Érintés: a lenyomás előtt nyitott ablak gazdája (a koppintás ugyanarra a gombra zár, nem nyit újra).
let touchedOpen = null;
document.addEventListener("pointerdown", event => { touchedOpen = event.pointerType === "touch" ? owner : null; close(); }, true);
document.addEventListener("pointerup", event => {
  if (event.pointerType !== "touch") return;
  const button = peerButton(event.target);
  if (button && button !== touchedOpen) show(button);
}, true);
window.addEventListener("scroll", close, true);
// Ha a gomb kikerül a DOM-ból (a lista frissül), az ablak se maradjon árván: csak nyitott ablaknál figyel (nincs időzítő).
function orphan() { if (owner && !owner.isConnected) close(); }
