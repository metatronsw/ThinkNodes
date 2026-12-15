// Élő weboldal a vásznon: az élő iframe-ek és a híd (web-bridge.js) üzeneteinek kezelője
// (docs/web-elo-ablak-plan.md 5.3, 5.4). A szerkesztő (editor.js) rajzolja a csomagolókat; ez a modul az iframe-eket
// tartja számon, kézfogást küld, és csak a saját iframe-jétől jövő, helyes alakú üzenetet adja tovább.
// Nyugalomban nem dolgozik: nincs időzítője és képkocka-kérése, csak eseményre fut.

// Az iframe rögzített attribútumai. Az oldalt a szerver fejlécének `sandbox allow-scripts` direktívája tartja átlátszatlan
// originben (nem éri el a szerkesztő munkamenetét, sütijét, DOM-ját). Az attribútum `allow-same-origin`-ja ezt nem oldja
// fel, csak a Safari-hibát kerüli meg: `allow-same-origin` nélküli homokozós iframe-ben a Safari (18.6) a CSP-t nem
// érvényesíti – az oldal külső címeket is elérne (docs/web-plan.md). Védőkorlát: saját lap nem tölthető be iframe-be
// (a szerver minden más válaszára `frame-ancestors 'none'`), és ha mégis saját originű dokumentum kerülne az ablakba,
// a betöltésfigyelő (`escaped`) azonnal kiüríti. A felső ablak navigálása soha nincs. Az űrlap, a
// párbeszédablak, az új lap és a letöltés itt át van engedve, de csak akkor működik, ha a projekt beállítása szerint a
// szerver fejléce is engedi (WebPermission; a kettő közül a szigorúbb számít). A teljes képernyőt az `allow` adja (editor.js). A `name` (az oldalban
// `window.name`, aloldalra lépve is megmarad) jelzi a hídnak már betöltéskor, hogy a szerkesztőben fut: a natív
// görgetősávot rögtön elrejti (web-bridge.js hideScrollbars), mielőtt a böngésző létrehozná.
export const frameName = "tn-live";
export const frameAttributes = {sandbox: "allow-scripts allow-same-origin allow-forms allow-modals allow-popups allow-popups-to-escape-sandbox allow-downloads", allow: "", referrerpolicy: "no-referrer", loading: "eager", name: frameName};

// --- A doboz méretkorlátja (a szerver párja: DrawingModel.swift `Idea.sizeFits`). Általában 64–4096 × 40–4096; a .web
// doboz hosszú, keskeny oldalhoz tovább nyúlhat: a hosszabb oldala legfeljebb 16 000 (a WebP-kép oldala legfeljebb 16 383),
// a területe legfeljebb 4096² (az iOS-es Safari vásznának felső határa; a pillanatkép is ennyi képpont).
export const boxLimits = {width: 64, height: 40, side: 4096, webSide: 16000, webArea: 4096 * 4096};
// A javasolt méret a korláton belül. `reduce`: a területkorlátnál melyik oldal rövidül ("width" vagy "height").
// `maxWidth` / `maxHeight`: további felső korlát (pl. a kép eredeti mérete).
export function fitBoxSize(width, height, {web = false, reduce = "height", maxWidth = Infinity, maxHeight = Infinity} = {}) {
  const side = web ? boxLimits.webSide : boxLimits.side;
  const clamp = (value, low, high) => Math.min(Math.max(value, low), high);
  let w = clamp(width, boxLimits.width, Math.min(side, maxWidth)), h = clamp(height, boxLimits.height, Math.min(side, maxHeight));
  if (web && w * h > boxLimits.webArea) {
    if (reduce === "width") w = Math.max(boxLimits.width, Math.floor(boxLimits.webArea / h));
    else h = Math.max(boxLimits.height, Math.floor(boxLimits.webArea / w));
  }
  return {width: w, height: h};
}

// --- Helykiosztás (docs/web-alvo-allapot-plan.md): mely élő dobozoknak van betöltött ablaka. Tiszta függvény, a
// szerkesztő a nézet rögzítésekor, a kijelölés és a dobozok változásakor hívja – mozdulat közben nem.
export const liveLimit = 3, loadLimit = 10000;

// `candidates`: [{id, distance}] – az élő módú dobozok, távolságuk a nézet közepétől. Aktív (futó) ablakot csak az
// interaktív (`active`) és a kijelölt (`selected`) doboz kap, legfeljebb `limit`-et (az interaktív, majd a nézet
// közepéhez legközelebbi kijelöltek). A kijelölésből kikerült, már betöltött (`running`) ablak a memóriában marad
// felfüggesztve (megállítva, egér nélkül, rajzolás nélkül – a szerkesztő állítja meg és rejti el), amíg belefér a
// keretbe: legfeljebb `suspend` darab, és a betöltött ablakok becsült memóriája (`cost`: id → MB, az aktívaké is
// számít) legfeljebb `budget` MB. A legutóbb használtak maradnak (`usedAt`: Map(id → idő)); a többi passzív lesz
// (kép). Eredmény: {awake: a betöltött ablakok (elöl az aktívak), suspended: közülük a felfüggesztettek}.
export const pageCost = elements => Math.min(250, 25 + (Number(elements) || 0) * .02);   // MB: alap + 20 MB / 1000 elem
// `loadAll` (docs/web-kep-ujragondolas-plan.md): a még be nem töltött dobozok is ablakot kapnak (felfüggesztve), amíg a
// keret engedi – a legutóbb használtak, majd a nézet közepéhez legközelebbiek elöl. Passzív csak az lesz, ami nem fér be.
export function liveSlots(candidates, {active = null, selected = new Set(), running = new Set(), limit = liveLimit, suspend = 0, usedAt = new Map(),
  budget = Infinity, cost = () => 0, loadAll = false} = {}) {
  const chosen = candidates.filter(item => item.id === active || selected.has(item.id))
    .sort((a, b) => (b.id === active) - (a.id === active) || a.distance - b.distance || (a.id < b.id ? -1 : 1)).map(item => item.id);
  const awake = chosen.slice(0, limit), kept = new Set(awake);
  const distance = new Map(candidates.map(item => [item.id, item.distance]));
  const parked = candidates.map(item => item.id).filter(id => (loadAll || running.has(id)) && !kept.has(id));
  let left = budget - awake.reduce((sum, id) => sum + cost(id), 0);
  const suspended = [];
  for (const id of parked.sort((a, b) => (usedAt.get(b) ?? 0) - (usedAt.get(a) ?? 0)
      || (loadAll ? running.has(b) - running.has(a) || distance.get(a) - distance.get(b) : 0) || (a < b ? -1 : 1))) {
    // A sor elejéről fogy: ha a frissebb nem fér be, a régebbi sem marad (különben a régi kiszorítaná az újat).
    if (suspended.length >= suspend || (left -= cost(id)) < 0) break;
    suspended.push(id);
  }
  return {awake: [...awake, ...suspended], suspended};
}

// A horgony választója (5.4): a szerkesztő csak ilyen alakú választót fogad el az oldaltól és tárol a vonalon.
export const validSelector = value => typeof value === "string" && value.length > 0 && value.length <= 256 && !/[\u0000-\u001f\u007f]/.test(value);

const text = (value, limit) => typeof value === "string" && value.length <= limit;
// Művelet az oldalon (kattintás, mező értéke, billentyű, belső elem görgetése): a híd `act` üzenete és a hálózaton érkező `webAct` keret alakja ugyanaz (`path`: az oldal, ahol történt).
export const validAct = message => !!message && (message.path === undefined || text(message.path, 2048)) && (message.selector === undefined || message.selector === null || validSelector(message.selector)) && (
  (message.kind === "click" && validSelector(message.selector) && Array.isArray(message.point) && message.point.length === 2 && message.point.every(value => Number.isFinite(value) && value >= 0 && value <= 1)) ||
  (message.kind === "scroll" && validSelector(message.selector) && Array.isArray(message.to) && message.to.length === 2 && message.to.every(value => Number.isFinite(value) && value >= 0 && value <= 100000)) ||
  (message.kind === "input" && validSelector(message.selector) && text(message.value, 2000) && typeof message.checked === "boolean") ||
  (message.kind === "key" && text(message.key, 32) && text(message.code, 32) && Array.isArray(message.mods) && message.mods.length === 4 && message.mods.every(value => typeof value === "boolean")));
// Egy doboz műveleteinek naplója (docs/web-kovetes-prezentacio-nelkul-plan.md): melyik oldalon mi történt, és ebből a saját
// ablakban mennyi van már lejátszva. Új oldal (`enter`) üres naplót kezd; az újratöltött ablak (`rewind`) elölről játssza.
// Ugyanannak a mezőnek az egymás utáni értékei (és elemnek a görgetései) közül az utolsó marad. A korlát fölött a régiek elvesznek (`partial`): a
// futó ablak tovább követ, az újonnan betöltött csak a továbbiakat kapja (a szerver párja: Collaboration.swift WebLog).
export const actLimit = 200;
const sameField = (a, b) => (a?.kind === "input" || a?.kind === "scroll") && a.kind === b?.kind && a.selector === b.selector;
const actKey = act => JSON.stringify([act.kind, act.selector ?? null, act.point ?? null, act.value ?? null, act.checked ?? null, act.to ?? null, act.key ?? null, act.code ?? null, act.mods ?? null]);
export function actLog() {
  let page = null, acts = [], played = 0, partial = false;
  const reset = path => { page = path; acts = []; played = 0; partial = false; };
  return {
    get page() { return page; },
    get partial() { return partial; },
    get waiting() { return played < acts.length; },
    enter(path, fresh = false) { if (typeof path === "string" && (path !== page || fresh)) reset(path); },
    // `own`: a saját ablakban történt, ott nem kell lejátszani.
    add(act, own = false) {
      if (sameField(acts.at(-1), act)) { acts.pop(); played = Math.min(played, acts.length); }
      const current = played === acts.length;
      acts.push(act);
      if (own && current) played = acts.length;
      if (acts.length > actLimit) { acts = played ? acts.slice(played) : []; played = 0; partial = true; }
    },
    // A szerver naplója (belépéskor, újracsatlakozáskor). Igaz, ha az ablakban lejátszottak nem ennek az eleje: újra kell tölteni.
    sync(path, list, cut = false) {
      if (path !== page) reset(path);
      if (cut) { partial = true; acts = []; played = 0; return false; }
      let same = 0;
      while (same < acts.length && same < list.length && actKey(acts[same]) === actKey(list[same])) same += 1;
      const stale = !partial && same < played && !(same === played - 1 && sameField(acts[same], list[same]));
      acts = list.slice();
      played = partial ? acts.length : stale ? 0 : Math.min(played, same);
      return stale;
    },
    rewind() { played = partial ? acts.length : 0; },
    skip() { played = acts.length; },
    // A még le nem játszott műveletek, ha az ablak ugyanazon az oldalon áll; utána lejátszottnak számítanak.
    take(path) {
      if (path !== page) return [];
      const next = acts.slice(played);
      played = acts.length;
      return next;
    },
  };
}
const box = value => Array.isArray(value) && value.length === 4 && value.every(Number.isFinite);
const pair = value => Array.isArray(value) && value.length === 2 && value.every(Number.isFinite);
// A bejövő üzenetek alakja és mérete típusonként; ismeretlen típus és hibás alak eldobva.
const shapes = {
  ready: message => text(message.path, 2048) && text(message.title, 200) && (message.outside === undefined || typeof message.outside === "boolean"),
  escape: () => true,
  // Jobb klikk az oldalon: a hely a nézetablakban (CSS-képpont).
  contextmenu: message => pair(message.point),
  // Az egér helye az oldalon (CSS-képpont): a közös kurzor a weboldal fölött is mozog.
  pointer: message => pair(message.point),
  // Görgő a nem interaktív oldalon (a szerkesztő vásznáé): hely, elmozdulás, egység és módosítók.
  wheel: message => pair(message.point) && pair(message.delta) && [0, 1, 2].includes(message.mode) &&
    [message.ctrl, message.meta, message.shift].every(value => typeof value === "boolean"),
  delete: message => message.ctrl === undefined || typeof message.ctrl === "boolean",
  // Horgonyok helye a nézetablakban: legfeljebb 64, mindegyik téglalap vagy null (nem található).
  rects: message => pair(message.viewport) && pair(message.scroll) && message.rects && typeof message.rects === "object" &&
    Object.keys(message.rects).length <= 64 && Object.entries(message.rects).every(([selector, rect]) => validSelector(selector) && (rect === null || box(rect))),
  picked: message => message.target === null || (message.target && validSelector(message.target.selector) && text(message.target.label, 80) && box(message.target.rect)),
  nav: message => text(message.path, 2048) && pair(message.scroll) && (message.at === undefined || (message.at && validSelector(message.at.selector) && Number.isFinite(message.at.offset))),
  // A vezető (előadó, fogó) művelete az oldalon (kattintás, mező értéke, billentyű) – a többieknél lejátszva (`validAct`).
  act: message => validAct(message),
  // Az interaktív oldalt a felhasználó megérintette (kattintás, billentyű, mező).
  touched: () => true,
  // Munka az oldalon (kattintás, billentyű, görgő, mező; ritkítva): a szerkesztő ilyenkor nem tétlen.
  active: () => true,
  // Görgetés a saját sávhoz: a görgetés helye, a dokumentum teljes mérete és a nézetablak (CSS-képpont).
  metrics: message => pair(message.scroll) && pair(message.size) && pair(message.viewport),
  captured: message => text(message.error, 200) ||
    (text(message.markup, 20 << 20) && text(message.rules, 2 << 20) && pair(message.size) && pair(message.scroll) &&
      Array.isArray(message.sheets) && message.sheets.length <= 64 && message.sheets.every(item => text(item, 2048)) &&
      Array.isArray(message.inline) && message.inline.length <= 64 && message.inline.every(item => text(item, 2 << 20)) &&
      text(message.base, 2048) && (message.targets === undefined || (message.targets && typeof message.targets === "object" && Object.keys(message.targets).length <= 464 &&
        Object.entries(message.targets).every(([selector, rect]) => validSelector(selector) && box(rect)))) && (message.fonts === undefined || text(message.fonts, 12 << 20)) && (message.rects === undefined || (message.rects && typeof message.rects === "object" && Object.keys(message.rects).length <= 64 &&
        Object.entries(message.rects).every(([selector, rect]) => validSelector(selector) && (rect === null || box(rect)))))),
};

// Védőkorlát: a .web dokumentuma mindig átlátszatlan originű (a szerver `sandbox` fejléce), így a címe innen nem olvasható.
// Ha olvasható, az ablakba saját originű dokumentum került (fejléc nélküli saját lap) – azonnal kiürül (`about:blank`,
// amelyet a szerkesztő nyit: abban nincs idegen kód). A szerkesztő által nyitott üres lap nem számít.
export function escaped(frame) {
  let href;
  try { href = frame.contentWindow?.location.href; } catch { return false; }
  if (href === undefined || href === "about:blank") return false;
  try { frame.contentWindow.location.replace("about:blank"); } catch {}
  console.warn("Élő weboldal: saját originű lap került az ablakba, kiürítve.", href);
  return true;
}

export function liveFrames({onState = () => {}, onEscape = () => {}, onContext = () => {}, onPointer = () => {}, onWheel = () => {}, onDelete = () => {}, onRects = () => {}, onPicked = () => {}, onNav = () => {}, onMetrics = () => {}, onAct = () => {}, onTouched = () => {}, onActive = () => {}} = {}) {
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
      if (message.type === "ready") { entry.state = "ready"; entry.path = message.path; entry.outside = message.outside === true; onState(id, entry.state, entry); }
      if (message.type === "escape") onEscape(id);
      if (message.type === "contextmenu") onContext(id, message.point);
      if (message.type === "pointer") onPointer(id, message.point);
      if (message.type === "wheel") onWheel(id, message);
      if (message.type === "delete") onDelete(id, message.ctrl === true);
      if (message.type === "rects") onRects(id, message);
      if (message.type === "picked") onPicked(id, message.target);
      if (message.type === "nav") { entry.path = message.path; onNav(id, message); }
      if (message.type === "metrics") onMetrics(id, message);
      if (message.type === "act") onAct(id, message);
      if (message.type === "touched") onTouched(id);
      if (message.type === "active") onActive(id);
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
      frame.addEventListener("load", () => {
        if (escaped(frame)) {
          clearTimeout(entry.timer);
          entry.state = "failed";
          onState(id, entry.state, entry);
          return;
        }
        entry.loads += 1; hello(entry); if (entry.watched.length) post(entry, "watch", {selectors: entry.watched});
      });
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
