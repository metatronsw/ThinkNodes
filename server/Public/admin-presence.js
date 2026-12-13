// Az admin „Jelenlévők” szakasza (docs/google-avatar-plan.md, 10. pont): eseményre frissül, nem időzítve. A szakasz
// a változás-csatornája (`data-feed`, `data-version`, PageUpdates.Scope.presence) hosszú lekérdezésével vár
// (/api/page-changes); a szerver akkor válaszol, amikor valaki projektet vagy lapot vált, belép vagy kilép – ekkor
// jön le az új szakasz. Rejtett fülön nem vár; visszatéréskor azonnal frissít. A „N perce” feliratokat helyben
// lépteti (percenként), ehhez nem kérdez.
const window15 = 15 * 60 * 1000;
let running = false, controller = null;

const section = () => document.querySelector("#presence[data-feed]");
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));

async function refresh() {
  const current = section();
  if (!current) return false;
  const response = await fetch(current.dataset.refresh, {cache: "no-store", headers: {Accept: "text/html"}});
  if (!response.ok) return false;
  const template = document.createElement("template");
  template.innerHTML = (await response.text()).trim();
  const next = template.content.querySelector("#presence");
  if (!next) return false;
  // Az oldal közben újrarajzolódhatott (élő frissítés): a mostani szakaszt cseréli.
  section()?.replaceWith(next);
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
      // 410: a csatorna lejárt (pl. a szerver újraindult) – új szakasz, új csatornával.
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

// „Projekten kívül · N perce”: helyben számolva; 15 perc után a sor eltűnik (mint a szerveren).
function tick() {
  for (const time of document.querySelectorAll("#presence time[data-ago]")) {
    const elapsed = Date.now() - Date.parse(time.getAttribute("datetime"));
    if (elapsed >= window15) { time.closest(".presence-row")?.remove(); continue; }
    const minutes = Math.floor(elapsed / 60000);
    time.textContent = minutes < 1 ? "most" : minutes + " perce";
  }
}
setInterval(tick, 60000);

document.addEventListener("visibilitychange", () => {
  if (document.hidden) { controller?.abort(); return; }
  refresh().catch(() => {}).finally(follow);
});
follow();
