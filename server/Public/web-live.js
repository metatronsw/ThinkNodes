// Élő weboldal a vásznon: az élő iframe-ek és a híd (web-bridge.js) üzeneteinek kezelője
// (docs/web-elo-ablak-plan.md 5.3, 5.4). A szerkesztő (editor.js) rajzolja a csomagolókat; ez a modul az iframe-eket
// tartja számon, kézfogást küld, és csak a saját iframe-jétől jövő, helyes alakú üzenetet adja tovább.
// Nyugalomban nem dolgozik: nincs időzítője és képkocka-kérése, csak eseményre fut.

// Az iframe rögzített attribútumai. Soha nem `allow-same-origin`: a .web ugyanarról a szerverről jön, így az oldal
// elérné a szerkesztő munkamenetét. Felugró ablak, űrlapküldés és a felső ablak navigálása sincs.
export const frameAttributes = {sandbox: "allow-scripts", allow: "", referrerpolicy: "no-referrer", loading: "eager"};

// --- Helykiosztás (5.3): mely élő dobozok futnak. Tiszta függvények, a szerkesztő a nézet rögzítésekor, a kijelölés és
// a dobozok változásakor hívja – mozdulat közben nem.
export const liveLimit = 3, sleepAfter = 10000, smallestSide = 160, loadLimit = 10000;

// `candidates`: [{id, inView, screenSide, distance}] – látható-e (a látható területtel átfed), a nagyobbik oldala a
// képernyőn, távolsága a nézet közepétől. `leftAt`: Map(id → mikor esett ki a látható területről); ezt a függvény
// tartja karban. Elsőbbség: az interaktív, a kijelölt, majd a nézet közepéhez legközelebbi; a látható területről kiesett,
// még futó ablak (10 mp-ig) csak a maradék helyre fér. Eredmény: {awake: [id…], next: a legközelebbi elalvás ideje | null}.
// `selectedOnly` (alap, 2026-12-03): csak az interaktív és a kijelölt doboz kap élő ablakot, a többi a képét mutatja;
// `false`: a látható dobozok is (a régi működés, a nem kijelöltek megállítva).
export function liveSlots(candidates, {active = null, selected = new Set(), running = new Set(), leftAt = new Map(), now = 0, limit = liveLimit, selectedOnly = true} = {}) {
  const known = new Set(candidates.map(item => item.id));
  for (const id of [...leftAt.keys()]) if (!known.has(id)) leftAt.delete(id);
  const eligible = [];
  for (const item of candidates) {
    if (selectedOnly && item.id !== active && !selected.has(item.id)) { leftAt.delete(item.id); continue; }
    const large = item.screenSide >= smallestSide || item.id === active;
    if (item.inView && large) { leftAt.delete(item.id); eligible.push({...item, lingering: false}); continue; }
    // Kiesett (vagy túl kicsi lett): ha eddig futott, még 10 mp-ig megtartja az állapotát.
    if (!running.has(item.id)) { leftAt.delete(item.id); continue; }
    if (!leftAt.has(item.id)) leftAt.set(item.id, now);
    if (now - leftAt.get(item.id) < sleepAfter) eligible.push({...item, lingering: true});
    else leftAt.delete(item.id);
  }
  const rank = item => item.id === active ? 0 : item.lingering ? 3 : selected.has(item.id) ? 1 : 2;
  eligible.sort((a, b) => rank(a) - rank(b) || a.distance - b.distance || (a.id < b.id ? -1 : 1));
  const awake = eligible.slice(0, limit).map(item => item.id);
  const kept = new Set(awake);
  for (const id of [...leftAt.keys()]) if (!kept.has(id)) leftAt.delete(id);
  const next = leftAt.size ? Math.min(...leftAt.values()) + sleepAfter : null;
  return {awake, next};
}

// A horgony választója (5.4): a szerkesztő csak ilyen alakú választót fogad el az oldaltól és tárol a vonalon.
export const validSelector = value => typeof value === "string" && value.length > 0 && value.length <= 256 && !/[\u0000-\u001f\u007f]/.test(value);

const text = (value, limit) => typeof value === "string" && value.length <= limit;
const box = value => Array.isArray(value) && value.length === 4 && value.every(Number.isFinite);
const pair = value => Array.isArray(value) && value.length === 2 && value.every(Number.isFinite);
// A bejövő üzenetek alakja és mérete típusonként; ismeretlen típus és hibás alak eldobva.
const shapes = {
  ready: message => text(message.path, 2048) && text(message.title, 200),
  escape: () => true,
  delete: message => message.ctrl === undefined || typeof message.ctrl === "boolean",
  // Horgonyok helye a nézetablakban: legfeljebb 64, mindegyik téglalap vagy null (nem található).
  rects: message => pair(message.viewport) && pair(message.scroll) && message.rects && typeof message.rects === "object" &&
    Object.keys(message.rects).length <= 64 && Object.entries(message.rects).every(([selector, rect]) => validSelector(selector) && (rect === null || box(rect))),
  picked: message => message.target === null || (message.target && validSelector(message.target.selector) && text(message.target.label, 80) && box(message.target.rect)),
  nav: message => text(message.path, 2048) && pair(message.scroll),
  // Görgetés a saját sávhoz: a görgetés helye, a dokumentum teljes mérete és a nézetablak (CSS-képpont).
  metrics: message => pair(message.scroll) && pair(message.size) && pair(message.viewport),
  captured: message => text(message.error, 200) ||
    (text(message.markup, 20 << 20) && text(message.rules, 2 << 20) && pair(message.size) && pair(message.scroll) &&
      Array.isArray(message.sheets) && message.sheets.length <= 64 && message.sheets.every(item => text(item, 2048)) &&
      Array.isArray(message.inline) && message.inline.length <= 64 && message.inline.every(item => text(item, 2 << 20)) &&
      text(message.base, 2048) && (message.rects === undefined || (message.rects && typeof message.rects === "object" && Object.keys(message.rects).length <= 64 &&
        Object.entries(message.rects).every(([selector, rect]) => validSelector(selector) && (rect === null || box(rect)))))),
};

export function liveFrames({onState = () => {}, onEscape = () => {}, onDelete = () => {}, onRects = () => {}, onPicked = () => {}, onNav = () => {}, onMetrics = () => {}} = {}) {
  // azonosító → {frame, state: "loading" | "ready", path, loads, waiting: Map(type → [resolve])}
  const frames = new Map();
  const post = (entry, type, body = {}) => entry.frame.contentWindow?.postMessage({tn: 1, type, ...body}, "*");
  const hello = entry => post(entry, "hello");

  function receive(event) {
    const message = event.data;
    if (!message || message.tn !== 1 || typeof message.type !== "string") return;
    for (const [id, entry] of frames) {
      if (entry.frame.contentWindow !== event.source) continue;
      if (!shapes[message.type]?.(message)) return;
      if (message.type === "ready") { entry.state = "ready"; entry.path = message.path; onState(id, entry.state, entry); }
      if (message.type === "escape") onEscape(id);
      if (message.type === "delete") onDelete(id, message.ctrl === true);
      if (message.type === "rects") onRects(id, message);
      if (message.type === "picked") onPicked(id, message.target);
      if (message.type === "nav") { entry.path = message.path; onNav(id, message); }
      if (message.type === "metrics") onMetrics(id, message);
      const waiting = entry.waiting.get(message.type);
      if (waiting) { entry.waiting.delete(message.type); waiting.forEach(resolve => resolve(message)); }
      return;
    }
  }
  let listening = false;
  const listen = () => {
    const wanted = frames.size > 0;
    if (wanted !== listening) { window[wanted ? "addEventListener" : "removeEventListener"]("message", receive); listening = wanted; }
  };

  return {
    frames,
    // A Vue `ref` visszahívása: elem vagy null (lekerült).
    attach(id, frame) {
      const known = frames.get(id);
      if (!frame) { if (known) { clearTimeout(known.timer); frames.delete(id); listen(); onState(id, "sleep", null); } return; }
      if (known?.frame === frame) return;
      const entry = {frame, state: "loading", path: null, loads: 0, waiting: new Map(), watched: []};
      frames.set(id, entry);
      listen();
      // Minden betöltés (az oldalon belüli navigáció is) új dokumentum: új kézfogás kell, és a figyelt horgonyok is újra.
      frame.addEventListener("load", () => { entry.loads += 1; hello(entry); if (entry.watched.length) post(entry, "watch", {selectors: entry.watched}); });
      // Ha a híd 10 mp alatt nem jelentkezik (zárt .web feloldó lapja, hibaoldal, nem HTML), az ablak nem mutatható:
      // a doboz az előnézeti képre esik vissza (`failed`), újratöltésig.
      entry.timer = setTimeout(() => { if (frames.get(id) === entry && entry.state === "loading") { entry.state = "failed"; onState(id, entry.state, entry); } }, loadLimit);
      onState(id, entry.state, entry);
    },
    // Az elem lekerült a DOM-ból (csak ha még ez az elem a doboz ablaka).
    detach(id, frame) { if (frames.get(id)?.frame === frame) this.attach(id, null); },
    // Újratöltés: az aktuális aloldal (a hídon át), vagy `home` esetén a kezdőlap (az iframe címének újbóli beállítása).
    // Ha a híd nem él (betöltés alatt, hibás), mindig a kezdőlap töltődik.
    reload(id, home = false) {
      const entry = frames.get(id);
      if (!entry) return;
      if (!home && entry.state === "ready") { post(entry, "reload"); return; }
      clearTimeout(entry.timer);
      entry.state = "loading";
      entry.timer = setTimeout(() => { if (frames.get(id) === entry && entry.state === "loading") { entry.state = "failed"; onState(id, entry.state, entry); } }, loadLimit);
      onState(id, entry.state, entry);
      entry.frame.src = entry.frame.getAttribute("src");
    },
    state: id => frames.get(id)?.state ?? "sleep",
    // A figyelt horgonyok (választók) beállítása; változatlan listára nem küld.
    watch(id, selectors) {
      const entry = frames.get(id);
      if (!entry || (selectors.length === entry.watched.length && selectors.every((value, index) => value === entry.watched[index]))) return;
      entry.watched = selectors;
      post(entry, "watch", {selectors});
    },
    send(id, type, body) { const entry = frames.get(id); if (entry) post(entry, type, body); return !!entry; },
    // Kérés és a rá adott válasz (pl. capture → captured); időtúllépéskor null.
    request(id, type, reply, body, timeout = 15000) {
      const entry = frames.get(id);
      if (!entry) return Promise.resolve(null);
      return new Promise(resolve => {
        const timer = setTimeout(() => resolve(null), timeout);
        const list = entry.waiting.get(reply) ?? [];
        list.push(message => { clearTimeout(timer); resolve(message); });
        entry.waiting.set(reply, list);
        post(entry, type, body);
      });
    },
  };
}
