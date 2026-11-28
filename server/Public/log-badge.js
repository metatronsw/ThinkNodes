// Élő Log-számlálók (docs/THINKTRACK.md, TrackRoutes.swift `/api/track-live`). Két mód:
// - főoldal (van `[data-log-total]` elem): a felhasználó postafiókjára iratkozik fel – egy üzenetben jön minden projekt,
//   ahol van új bejegyzés, és a szerver egyetlen projekt naplóját sem tölti be hozzá;
// - minden más lap: a `[data-log-badge="projekt"]` elemek projektjeire iratkozik fel.
// A `[data-log-total]` elem az összeget mutatja. A szerver csak változáskor küld,
// nyugalomban nincs forgalom és nincs időzítő. Kapcsolatvesztéskor 1, 2, 4, 5 mp-es szünetekkel próbál újra (PERF.md 9.).
// Más modul a `thinknodes-log-counts` eseményből (detail: Map projekt → {rev, unseen, direct}) olvashat, vagy a
// `logCounts`-ból; a `watchLogProject` további projektet kér (pl. a Log oldal a sajátját).
export const logCounts = new Map();
const extra = new Set();
let socket = null, subscribed = "", retry = 0, timer = null;

const csrf = () => document.querySelector('.account input[name="csrf"]')?.value ?? document.querySelector("[data-csrf]")?.dataset.csrf ?? "";
const inboxMode = () => !!document.querySelector("[data-log-total]");
const wanted = () => inboxMode() ? [] : [...new Set([...document.querySelectorAll("[data-log-badge]")].map(el => el.dataset.logBadge).concat([...extra]))].sort();

function label(count) {
  if (!count?.unseen) return "";
  return count.direct ? `${count.unseen > 99 ? "99+" : count.unseen} · ${count.direct > 99 ? "99+" : count.direct}` : String(count.unseen > 99 ? "99+" : count.unseen);
}
function title(count) {
  if (!count?.unseen) return "";
  return `${count.unseen} új bejegyzés a Logban` + (count.direct ? `, ebből ${count.direct} neked szól` : "");
}
function paint(el, count) {
  const text = label(count);
  if (el.textContent !== text) el.textContent = text;
  el.hidden = !text;
  el.classList.toggle("is-direct", !!count?.direct);
  const hint = title(count);
  if (el.title !== hint) el.title = hint;
}
function render() {
  for (const el of document.querySelectorAll("[data-log-badge]")) paint(el, logCounts.get(el.dataset.logBadge));
  const total = {unseen: 0, direct: 0};
  for (const count of logCounts.values()) { total.unseen += count.unseen; total.direct += count.direct; }
  for (const el of document.querySelectorAll("[data-log-total]")) {
    el.hidden = !total.unseen;
    const badge = el.querySelector(".log-badge");
    if (badge) paint(badge, total);
  }
  window.dispatchEvent(new CustomEvent("thinknodes-log-counts", {detail: logCounts}));
}

function subscribe() {
  const projects = wanted();
  const key = inboxMode() ? "inbox" : projects.join("\n");
  if ((!projects.length && !inboxMode()) || !csrf()) return;
  if (socket?.readyState === WebSocket.OPEN) {
    if (key !== subscribed) { socket.send(JSON.stringify({csrf: csrf(), projects, inbox: inboxMode()})); subscribed = key; }
    return;
  }
  if (socket) return;
  socket = new WebSocket((location.protocol === "https:" ? "wss://" : "ws://") + location.host + "/api/track-live");
  socket.addEventListener("open", () => {
    retry = 0;
    subscribed = inboxMode() ? "inbox" : wanted().join("\n");
    socket.send(JSON.stringify({csrf: csrf(), projects: wanted(), inbox: inboxMode()}));
  });
  socket.addEventListener("message", event => {
    let notice;
    try { notice = JSON.parse(event.data); } catch { return; }
    if (notice?.inbox && typeof notice.inbox === "object") {
      if (notice.full) logCounts.clear();
      for (const [project, count] of Object.entries(notice.inbox)) {
        if (count.unseen > 0) logCounts.set(project, {rev: logCounts.get(project)?.rev ?? 0, unseen: count.unseen, direct: count.direct});
        else logCounts.delete(project);
      }
      render();
      return;
    }
    if (typeof notice?.project !== "string") return;
    const previous = logCounts.get(notice.project);
    if (previous && previous.rev === notice.rev && previous.unseen === notice.unseen && previous.direct === notice.direct) return;
    logCounts.set(notice.project, {rev: notice.rev, unseen: notice.unseen, direct: notice.direct});
    render();
  });
  socket.addEventListener("close", event => {
    socket = null;
    subscribed = "";
    if (event.code === 1008) return; // A szerver elutasította (pl. lejárt munkamenet): nincs újrapróbálkozás.
    clearTimeout(timer);
    timer = setTimeout(subscribe, [1000, 2000, 4000, 5000][Math.min(retry++, 3)]);
  });
}

export function watchLogProject(project) {
  if (!project || extra.has(project)) return;
  extra.add(project);
  subscribe();
}

// A projektlista frissülhet (page-updates.js): az új kártyák jelvényei kapják meg a meglévő számokat, és ha új projekt
// jelent meg, a feliratkozás bővül.
window.addEventListener("thinknodes-page-updated", () => { render(); subscribe(); });
subscribe();
render();
