// Az admin Felhasználók szakaszának jelenléte (2026-12-14; korábban külön „Jelenlévők” szakasz, docs/google-avatar-plan.md
// 10. pont): eseményre frissül, nem időzítve. A szakasz a változás-csatornája (`data-feed`, `data-version`,
// PageUpdates.Scope.presence) hosszú lekérdezésével vár (/api/page-changes); a szerver akkor válaszol, amikor valaki
// projektet vagy lapot vált, belép vagy kilép – ekkor jön le az új darab (`GET /admin/presence`), és ebből a
// felhasználósorok jelenléti cellái, a jelenlévők száma és a vendégek sora cserélődik (a sorok űrlapjai érintetlenek).
// Rejtett fülön nem vár; visszatéréskor azonnal frissít. A „N perce” feliratokat helyben lépteti (percenként).
let running = false, controller = null;

const section = () => document.querySelector("#users[data-feed]");
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));

async function refresh() {
  const current = section();
  if (!current) return false;
  const response = await fetch(current.dataset.refresh, {cache: "no-store", headers: {Accept: "text/html"}});
  if (!response.ok) return false;
  const template = document.createElement("template");
  template.innerHTML = (await response.text()).trim();
  const next = template.content.querySelector("#presence");
  // Az oldal közben újrarajzolódhatott (élő frissítés): a mostani szakaszban cserél.
  const target = section();
  if (!next || !target) return false;
  for (const cell of next.querySelectorAll("[data-presence-user]")) {
    target.querySelector('[data-presence-user="' + CSS.escape(cell.dataset.presenceUser) + '"]')?.replaceWith(cell.cloneNode(true));
  }
  for (const part of ["[data-presence-count]", "[data-presence-guests]"]) {
    const fresh = next.querySelector(part);
    if (fresh) target.querySelector(part)?.replaceWith(fresh.cloneNode(true));
  }
  target.dataset.feed = next.dataset.feed;
  target.dataset.version = next.dataset.version;
  tick();
  return true;
}

async function follow() {
  if (running) return;
  running = true;
  try {
    while (!document.hidden && section()) {
      const {feed, version} = section().dataset;
      controller = new AbortController();
      let response;
      try {
        response = await fetch("/api/page-changes/" + feed + "?since=" + version, {cache: "no-store", signal: controller.signal});
      } catch {
        if (document.hidden) break;
        await pause(3000);
        continue;
      }
      // 410: a csatorna lejárt (pl. a szerver újraindult) – új darab, új csatornával.
      if (response.status === 410) { if (!(await refresh().catch(() => false))) await pause(3000); continue; }
      if (!response.ok) { await pause(3000); continue; }
      const latest = (await response.text()).trim();
      if (latest !== version && !(await refresh().catch(() => false))) await pause(3000);
    }
  } finally {
    running = false;
    controller = null;
  }
}

// „Projekten kívül · N perce”: helyben számolva. 15 perc csend után a szerver már nem tartja aktívnak (Collaboration
// activityWindow), de erről nem szól: ekkor egyszer újrakéri a darabot (a sor „Nincs jelen” lesz).
const window15 = 15 * 60 * 1000;
let expiredAt = 0;
function tick() {
  let expired = false;
  for (const time of document.querySelectorAll("#users time[data-ago]")) {
    const elapsed = Date.now() - Date.parse(time.getAttribute("datetime"));
    if (elapsed >= window15) expired = true;
    const minutes = Math.floor(elapsed / 60000);
    time.textContent = minutes < 1 ? "most" : minutes + " perce";
  }
  // Legfeljebb percenként (a gép és a szerver órája eltérhet: addig a szerver még aktívnak mutatja).
  if (expired && !document.hidden && Date.now() - expiredAt > 60000) {
    expiredAt = Date.now();
    setTimeout(() => refresh().catch(() => {}), 2000);
  }
}
setInterval(tick, 60000);

document.addEventListener("visibilitychange", () => {
  if (document.hidden) { controller?.abort(); return; }
  refresh().catch(() => {}).finally(follow);
});
follow();
