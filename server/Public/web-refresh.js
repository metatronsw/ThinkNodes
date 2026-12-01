// Letöltés előtt az elavult .web előnézetek frissítése a lapoldalon (docs/web-elo-ablak-plan.md 5.8 b).
// A letöltés (`/export/svg/…`) a szerveren tárolt előnézeti képeket ágyazza be; a képeket a kliens készíti. Ha a
// felhasználó szerkesztheti a lapot, a kattintáskor előbb elkészülnek az elavult képek (dobozonként legfeljebb 15 mp),
// utána indul a letöltés. Hiba vagy időtúllépés esetén a letöltés a meglévő képpel megy. Szkript nélkül a link
// közvetlenül letölt (a szerver a meglévő képet vagy a helyettesítő kártyát ágyazza be).
import {capturePage} from "./web-snapshot.js";

const csrf = () => document.querySelector('input[name="csrf"]')?.value ?? document.querySelector("[data-csrf]")?.dataset.csrf ?? "";
let running = false;

function notice(text) {
  let box = document.querySelector(".web-refresh-notice");
  if (!text) { box?.remove(); return; }
  if (!box) {
    box = document.createElement("div");
    box.className = "web-refresh-notice";
    box.setAttribute("role", "status");
    document.body.appendChild(box);
  }
  box.textContent = text;
}

async function refresh(sheet) {
  let stale = [];
  try {
    const response = await fetch("/api/web-stale/" + sheet, {cache: "no-store"});
    if (response.ok) stale = await response.json();
  } catch { return false; }
  let failed = false;
  for (const [index, item] of stale.entries()) {
    notice("Előnézetek frissítése (" + (index + 1) + "/" + stale.length + ")…");
    const image = await capturePage(item.href, {width: item.width, height: item.height, scale: item.scale, anchors: item.anchors ?? [], timeout: 15000});
    if (image.error) { failed = true; continue; }
    try {
      const response = await fetch("/api/web-preview?target=" + encodeURIComponent(item.href) + "&w=" + item.width + "&h=" + item.height + "&s=" + item.scale, {method: "PUT",
        headers: {"Content-Type": image.type, "X-CSRF-Token": csrf(), "X-ThinkNodes-Anchors": encodeURIComponent(JSON.stringify(image.anchors))}, body: image.blob});
      if (!response.ok) failed = true;
    } catch { failed = true; }
  }
  return failed;
}

document.addEventListener("click", event => {
  const link = event.target.closest?.('a[href^="/export/svg/"]');
  if (!link || running || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  const sheet = new URL(link.href).pathname.slice("/export/svg/".length);
  event.preventDefault();
  running = true;
  refresh(sheet).then(failed => {
    notice(failed ? "Néhány előnézet nem frissült; a letöltés a meglévő képpel készül." : "");
    if (failed) setTimeout(() => notice(""), 4000);
  }).finally(() => {
    running = false;
    location.assign(link.href);
  });
});
