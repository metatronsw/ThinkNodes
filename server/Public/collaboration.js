import {longFrame, shortFrame} from "./frame-keys.js?v=2";
// Reapply only local field edits onto an acknowledged server revision. Entity arrays
// use stable IDs so independent insertions, removals and edits can arrive together.
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
function mergeFields(base, local, remote) {
  if (equal(base, local)) return remote;
  if (local == null || typeof local !== "object" || Array.isArray(local) || !base || !remote) return local;
  const result = {...remote};
  for (const key of new Set([...Object.keys(base), ...Object.keys(local)])) {
    if (!equal(base[key], local[key])) {
      if (local[key] === undefined) delete result[key];
      else result[key] = mergeFields(base[key], local[key], remote[key]);
    }
  }
  return result;
}
function mergeEdge(before, edited, latest) {
  const edge = {...mergeFields(before, edited, latest)};
  if (before.source !== edited.source || !equal(before.sourcePoint, edited.sourcePoint)) {
    edge.source = edited.source;
    edge.sourcePoint = edited.sourcePoint;
  }
  // A forrásvég horgonya (élő .web doboz eleme) és szabad helye (SHIFT) a forrással együtt változik.
  if (before.source !== edited.source || before.sourceAnchor !== edited.sourceAnchor || !equal(before.sourceAt, edited.sourceAt)) {
    if (edited.sourceAnchor && edge.source) edge.sourceAnchor = edited.sourceAnchor; else delete edge.sourceAnchor;
    if (edited.sourceAt && edge.source) edge.sourceAt = edited.sourceAt; else delete edge.sourceAt;
  }
  if (!equal(before.target, edited.target)) edge.target = edited.target;
  return edge;
}

// --- Szűkített összefésülés (a fogadó oldal gyors útja; docs/szinkron-modositasok-plan.md) ---
// A legtöbb megérkező különbség néhány MEGLÉVŐ doboz vagy vonal mezőit módosítja (mozgatás, méret, szöveg, szín). Ilyenkor
// a teljes lap összefésülése (rebaseWorksheet: minden dobozra két JSON-összevetés, ezer dobozon 20–30 ms) fölösleges:
// elég az érintett objektumokat összefésülni. `scopedChange` megmondja, szűkíthető-e a `base` → `remote` változás az
// `nodes` / `edges` azonosítóira: a két lap dobozai és vonalai ugyanazok, ugyanabban a sorrendben; a lap saját mezői
// egyeznek; az érintett doboz szülője és fajtája, az érintett vonal végei nem változtak (így a teljes összefésülés
// lapszintű javításai – megszűnt végpont, ismétlődő útvonal, szülőlánc, árva csomópont – nem léphetnek működésbe).
// Eredmény: az érintett objektumok listája ({list, before, after}), vagy null (a teljes összefésülés kell).
// `trusted`: a hívó tudja, hogy a megadottakon kívül semmi nem változott (a saját mentés válasza: az elküldött lap és a
// mentett lap a mentés különbségén kívül tartalomra egyezik) – ekkor a többi objektumnál csak az azonosító számít.
export function scopedChange(base, remote, nodes, edges, trusted = false) {
  const scope = [];
  for (const [list, ids] of [["nodes", nodes], ["edges", edges]]) {
    const before = base[list] ?? [], after = remote[list] ?? [];
    if (before.length !== after.length) return null;
    for (let i = 0; i < before.length; i++) {
      const b = before[i], r = after[i];
      if (b === r) continue;
      if (b.id !== r.id) return null;
      if (!ids?.has(b.id)) { if (trusted) continue; return null; }
      if (list === "nodes") {
        if (b.parent !== r.parent || b.type !== r.type) return null;
      } else if (b.source !== r.source || !equal(b.target, r.target) || !equal(b.sourcePoint, r.sourcePoint)
                 || b.sourceAnchor !== r.sourceAnchor || !equal(b.sourceAt, r.sourceAt)) return null;
      scope.push({list, before: b, after: r});
    }
  }
  for (const key of new Set([...Object.keys(base), ...Object.keys(remote)])) {
    if (key !== "nodes" && key !== "edges" && key !== "revision" && !equal(base[key], remote[key])) return null;
  }
  return scope;
}
// Egy objektum összefésülése: a helyi (még nem mentett) mezőmódosítások a szerver új változatára épülnek.
export const rebaseEntity = (list, before, edited, latest) => list === "edges" ? mergeEdge(before, edited, latest) : {...mergeFields(before, edited, latest)};
// A szűkített összefésülés eredménye lapként (a helyi lap másolata, az érintett objektumok összefésülve; a helyben
// törölt objektum törölt marad). A szerkesztő helyben, objektumonként alkalmazza (editor.js adoptLatest); ez a
// változat a tesztek összevetéséhez való: ugyanazt adja, mint a rebaseWorksheet.
export function rebaseScoped(local, remote, scope) {
  const result = {...local, revision: remote.revision, nodes: local.nodes.slice(), edges: local.edges.slice()};
  for (const {list, before, after} of scope) {
    const index = result[list].findIndex(item => item.id === before.id);
    if (index >= 0) result[list][index] = rebaseEntity(list, before, result[list][index], after);
  }
  return result;
}

export function rebaseWorksheet(base, local, remote) {
  const {nodes, edges, ...fields} = base;
  const {nodes: localNodes, edges: localEdges, ...localFields} = local;
  const result = mergeFields(fields, localFields, {...remote});
  function entities(before, edited, latest, merge = mergeFields) {
    const old = new Map(before.map(item => [item.id, item]));
    const ours = new Map(edited.map(item => [item.id, item]));
    const merged = latest.filter(item => !old.has(item.id) || ours.has(item.id)).map(item =>
      old.has(item.id) ? merge(old.get(item.id), ours.get(item.id), item) : item);
    const ids = new Set(merged.map(item => item.id));
    return merged.concat(edited.filter(item => !old.has(item.id) && !ids.has(item.id)));
  }
  result.revision = remote.revision;
  result.nodes = entities(nodes, localNodes, remote.nodes).map(node => ({...node}));
  result.edges = entities(edges, localEdges, remote.edges, mergeEdge).map(edge => ({...edge}));
  const present = new Map(result.nodes.map(n => [n.id, n]));
  const lastKnown = new Map([...nodes, ...localNodes, ...remote.nodes].map(n => [n.id, n]));
  // A concurrent deletion can race with an attachment or a container drop.
  // Keep the wire at its last known location and the surviving child on the board.
  const pairs = new Set();
  for (const edge of result.edges) {
    if (edge.source && !present.has(edge.source)) {
      edge.sourcePoint = lastKnown.get(edge.source).position;
      delete edge.source;
    }
    if (!edge.source) { delete edge.sourceAnchor; delete edge.sourceAt; }
    // Ugyanarra a dobozra több vonal is mehet, ha más elemhez (horgonyhoz) vagy más szabad helyre kötött – ezek nem
    // ismétlődő útvonalak.
    const pair = edge.source && edge.target.node ? JSON.stringify([edge.source, edge.sourceAnchor ?? null, edge.sourceAt ?? null,
      edge.target.node, edge.target.anchor ?? null, edge.target.at ?? null]) : null;
    if (edge.target.node && (!present.has(edge.target.node) || edge.target.node === edge.source || pairs.has(pair))) {
      edge.target = {point: lastKnown.get(edge.target.node).position};
    } else if (pair) pairs.add(pair);
  }
  for (const node of result.nodes) {
    if (!node.parent) continue;
    const visited = new Set([node.id]);
    let parent = node.parent;
    while (parent) {
      if (visited.has(parent) || present.get(parent)?.type !== "box") {
        delete node.parent;
        break;
      }
      visited.add(parent);
      parent = present.get(parent).parent;
    }
  }
  const attached = new Set(result.edges.flatMap(edge => [edge.source, edge.target.node]));
  result.nodes = result.nodes.filter(n => n.type !== "junction" || attached.has(n.id));
  return result;
}

// Lemondott (más által átvett) dobozok: a lista ezeken a helyeken a `base` állapotát kapja (a helyben törölt visszakerül, a
// `base`-ben nem lévő kiesik). Így a félbehagyott helyi módosításuk elvész, a következő összefésülésben (rebaseWorksheet)
// nem marad rajtuk helyi eltérés, és az átvevő módosítása érvényesül.
export function forfeitNodes(list, base, ids) {
  if (!ids?.size || !base?.nodes) return list;
  const stored = new Map(base.nodes.filter(node => ids.has(node.id)).map(node => [node.id, node]));
  const clone = node => JSON.parse(JSON.stringify(node));
  const result = list.flatMap(node => !ids.has(node.id) ? [node] : stored.has(node.id) ? [clone(stored.get(node.id))] : []);
  const present = new Set(list.map(node => node.id));
  for (const [id, node] of stored) if (!present.has(id)) result.push(clone(node));
  return result;
}

// `onRestart`: a szerver frissítés miatt leállni készül (a hosszú lekérdezés `restarting`-gal válaszol). A szerkesztő ilyenkor
// azonnal elküldi a mentetlen változásait; utána a kapcsolat „ready”-t jelez (a szerver legfeljebb néhány mp-et vár erre),
// és az `onError` a frissítésről szóló hibával hívódik, amíg az új szerver nem válaszol (más `server` azonosítóval).
// A koordináták tizedre kerekítve mennek (Collaboration.swift `tenth`): a legnagyobb nagyításnál is képpont alatti eltérés,
// a végleges hely a mentésből jön.
const tenth = value => Math.round(value * 10) / 10;
function roundedMotion(frame) {
  const result = {...frame};
  if (frame.delta) result.delta = {x: tenth(frame.delta.x), y: tenth(frame.delta.y)};
  if (frame.rect) result.rect = frame.rect.map(tenth);
  return result;
}
// A gyakori keretek rövid kulcsokkal mennek (frame-keys.js); a webes keretek (webNav, webAct) nem.
const encoded = frame => JSON.stringify(shortFrame(frame));
export function liveConnection(path, csrf, onState, onError, {editing = false, onMotion, onCursor, onCells, onScroll, onWire, onLaser, onPresent, onChat, onPeople, onInvite, onWeb, onRestart, onMoved, onPatch, onHold, onTyping, pollFields, rate = 100} = {}) {
  const client = Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, "0")).join("");
  const headers = {"Content-Type": "application/json", "X-CSRF-Token": csrf, "X-Worksheet-Client": client};
  let controller;
  let socket;
  let audience = false;
  let nextFrame = 0;
  let timer;
  let pending;
  let cursorPoint, cursorAnchor = null, cursorMarquee = null;
  // Nem nézi a lapot (rejtett fül, vagy másik ablak van fókuszban): a többiek szürkén látják. Minden hosszú lekérdezés
  // viszi, változáskor külön „status” kérés is megy. A beágyazott keret (pl. webes előnézet) fókusza nem számít távollétnek.
  let away = false, awayWatch;
  const isAway = () => document.hidden || !document.hasFocus();
  function checkAway() {
    const next = isAway();
    if (next === away) return;
    away = next;
    request("status", {away}).catch(() => {});
  }
  // Tevékenység (egér, billentyű, görgetés, érintés a lapon): legfeljebb 10 mp-enként egy jelzés a WebSocketen. A szerver
  // ebből tudja, hogy aki egy dobozt fog, csinál-e valamit; 1 perc tétlenség után a doboza átvehető.
  let lastActivity = 0;
  function noteActivity() {
    const now = performance.now();
    if (now - lastActivity < 10000 || socket?.readyState !== 1) return;
    lastActivity = now;
    socket.send('{"active":true}');
  }
  function watchAway() {
    if (awayWatch) return;
    awayWatch = new AbortController();
    const options = {signal: awayWatch.signal};
    window.addEventListener("focus", checkAway, options);
    window.addEventListener("blur", () => setTimeout(checkAway), options);
    document.addEventListener("visibilitychange", checkAway, options);
    const passive = {...options, passive: true, capture: true};
    for (const type of ["pointermove", "pointerdown", "keydown", "wheel", "touchstart", "input"]) window.addEventListener(type, noteActivity, passive);
    away = isAway();
  }
  // `anchor`: húzás közben a mutató a húzott dobozhoz / vonalvéghez / sarokhoz kötött (mouse.js `anchor`).
  // `marquee`: a kijelölő téglalap kezdőpontja ([x, y] vagy érintő módban [x, y, 1]), a mutatóval egy keretben.
  function cursor(point, anchor = null, marquee = null) {
    if (!onCursor) return;
    cursorPoint = point;
    cursorAnchor = anchor;
    cursorMarquee = marquee;
    const shown = point && {x: tenth(point.x), y: tenth(point.y)};
    const held = anchor && point ? {...anchor, ...(anchor.grip ? {grip: anchor.grip.map(tenth)} : {})} : {};
    const marked = marquee && point && !anchor ? {marquee: [tenth(marquee[0]), tenth(marquee[1]), ...marquee.slice(2)]} : {};
    if (socket?.readyState === 1) socket.send(encoded({mouse: true, point: shown, ...held, ...marked}));
  }
  function openSocket() {
    if (socket || !onMotion || !window.WebSocket) return;
    const url = new URL("/api/motion/" + path, location.href);
    url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
    const opened = socket = new WebSocket(url);
    opened.onopen = () => { opened.send(client); if (cursorPoint) cursor(cursorPoint, cursorAnchor, cursorMarquee); };
    opened.onmessage = event => { if (socket !== opened) return;
      const frame = longFrame(JSON.parse(event.data));
      if (frame.moved) onMoved?.(frame.moved);   // a lapot áthelyezték / átnevezték: az új címe
      else if (frame.patch) onPatch?.(frame.patch);   // más mentésének különbsége (sheet-patch.js)
      else if (frame.hold) onHold?.(frame);   // más résztvevő foglalása változott (kijelölt, elengedett)
      else if (frame.cursor) onCursor?.(frame);
      else if (frame.laser) onLaser?.(frame);
      else if (frame.present) onPresent?.(frame);
      else if (frame.chat) onChat?.(frame.chat);
      else if (frame.projectPeople) onPeople?.(frame.projectPeople);
      else if (frame.invite || frame.inviteAnswer || frame.inviteClosed) onInvite?.(frame);   // meghívás a munkalapra
      else if (frame.cells) onCells?.(frame);
      else if (frame.webUpdated) onWeb?.(frame);   // .web tartalma frissült (WebUpdate)
      else if (frame.webNav) onWeb?.(frame);   // a webNav-ban is van `scroll`: előbb ez
      else if (frame.webAct) onWeb?.(frame);   // az előadó / a dobozt fogó művelete az élő oldalon (kattintás, mező, billentyű)
      else if (frame.webLog) onWeb?.(frame);   // az élő oldalak mostani állapota (belépéskor)
      else if (frame.webRendering) onWeb?.(frame);   // egy .web doboz képe készül (élőből passzívba váltás)
      else if (frame.video) onWeb?.(frame);   // YouTube közös lejátszása (indítás, megállítás, tekerés)
      else if (frame.scroll) onScroll?.(frame);
      else if (frame.wire) onWire?.(frame);   // más szerkesztő éppen húzott vonala
      else if (frame.typing) onTyping?.(frame);   // más éppen gépelt szövege (nem mentés)
      else onMotion(frame); };
    opened.onclose = () => {
      if (socket === opened) { socket = null; onMotion(null); onCursor?.(null); onCells?.(null); onLaser?.(null); onChat?.(null); onWire?.(null); }
    };
  }
  // Cellakijelölés a fogott táblázatban (csak a kijelölés; a gépelt szöveg nem megy át). `range`: null = nincs.
  // A gyors változásokból (húzás, nyilak) csak az utolsó megy ki, legfeljebb 80 ms-onként.
  let cellFrame = null, cellTimer = null;
  function cells(node, range) {
    cellFrame = {cells: true, node, range};
    if (cellTimer != null) return;
    cellTimer = setTimeout(() => {
      cellTimer = null;
      const frame = cellFrame;
      cellFrame = null;
      if (frame && socket?.readyState === 1) socket.send(encoded(frame));
    }, range ? 80 : 0);
  }
  // Görgetési helyzet a fogott dobozban, élőben a többieknek: csak az utolsó érték megy ki, a mozgás ütemében (`rate`,
  // alapból 100 ms; a fogadó a két üzenet között simít – editor.js receiveScroll). Szünet után az első azonnal megy.
  let scrollFrame = null, scrollTimer = null, scrollSent = -Infinity;
  function scroll(node, x, y) {
    scrollFrame = {scroll: true, node, x, y};
    if (scrollTimer != null) return;
    scrollTimer = setTimeout(() => {
      scrollTimer = null;
      const frame = scrollFrame;
      scrollFrame = null;
      scrollSent = performance.now();
      if (frame && socket?.readyState === 1) socket.send(encoded(frame));
    }, Math.max(0, scrollSent + rate - performance.now()));
  }
  // Éppen húzott vonal (új vonal vagy áthelyezett vonalvég) a többieknek: a két vég ({node, anchor, at} vagy {point}),
  // a mozgás ütemében (`rate`) csak az utolsó; `null`: a húzás véget ért (azonnal megy).
  let wireFrame = null, wireTimer = null, wireSent = -Infinity;
  function wire(ends, commit = false) {
    if (!ends) {
      if (wireTimer != null) { clearTimeout(wireTimer); wireTimer = null; }
      // Elkészült vonalnál a még el nem küldött utolsó helyzet előbb megy (a többiek a végső helyén látják).
      if (commit && wireFrame && socket?.readyState === 1) socket.send(encoded(wireFrame));
      wireFrame = null; wireSent = -Infinity;
      if (socket?.readyState === 1) socket.send(encoded(commit ? {wire: false, commit: true} : {wire: false}));
      return;
    }
    wireFrame = {wire: true, ...ends};
    if (wireTimer != null) return;
    wireTimer = setTimeout(() => {
      wireTimer = null;
      const frame = wireFrame;
      wireFrame = null;
      wireSent = performance.now();
      if (frame && socket?.readyState === 1) socket.send(encoded(frame));
    }, Math.max(0, wireSent + rate - performance.now()));
  }
  // Élő weboldal (docs/web-elo-ablak-plan.md): előadás közben a vezető aloldala / görgetése
  // (`{webNav: doboz, path, scroll}`). Átmeneti üzenet, a szerver ellenőrzi és továbbítja.
  function web(frame) {
    if (socket?.readyState === 1) socket.send(JSON.stringify(frame));
  }
  function sendPending() {
    timer = null;
    const frame = pending;
    pending = null;
    if (!frame || socket?.readyState !== 1 || socket.bufferedAmount > 4096) return;
    socket.send(encoded(roundedMotion(frame)));
    nextFrame = performance.now() + rate;
  }
  function motion(frame) {
    if (!audience || socket?.readyState !== 1) return;
    pending = frame;
    if (timer == null) timer = setTimeout(sendPending, Math.max(0, nextFrame - performance.now()));
  }
  function flushMotion() {
    clearTimeout(timer);
    sendPending();
  }
  // Gépelt szöveg élőben (nem mentés): a szerkesztett doboz / vonal szövegmezőjének eltérése a mentett szövegtől
  // ({node | edge, key, at, cut, add, size, sum}; Collaboration.swift TypingFrame). A `typing` kulcs áll elöl (a szerver
  // erről ismeri fel). false: most nem küldhető (nincs kapcsolat) – a hívó ilyenkor ment.
  function typing(frame) {
    if (socket?.readyState !== 1) return false;
    if (audience) socket.send(encoded({typing: true, ...frame}));
    return true;
  }
  function endMotion(node, revision) {
    clearTimeout(timer);
    timer = null;
    pending = null;
    if (socket?.readyState === 1 && audience) socket.send(encoded({node, revision}));
  }
  // A húzott csoport (csoportzár) mozgásának vége: a többieknél a közös eltolás megszűnik.
  function endGroupMotion(revision) {
    clearTimeout(timer);
    timer = null;
    pending = null;
    if (socket?.readyState === 1 && audience) socket.send(encoded({grab: true, revision}));
  }
  // Minden kérés időkorlátos (docs/szinkron-modositasok-plan.md, 3b fázis): egy válasz nélkül maradt kérés ne állítsa
  // meg a szerkesztő sorát (kijelölés, mentés). A hosszú lekérdezés a szerveren 12 mp-ig vár, a korlátja ezért 30 mp.
  async function request(action, fields, options = {}) {
    const limit = new AbortController();
    const timer = setTimeout(() => limit.abort(Object.assign(new Error("A szerver nem válaszol, újrapróbálkozás…"), {name: "TimeoutError"})),
      action === "poll" ? 30000 : 10000);
    const outer = options.signal, cancel = () => limit.abort(outer.reason);
    outer?.addEventListener("abort", cancel, {once: true});
    try {
      const response = await fetch("/api/presence/" + path, {method: "POST", headers,
        body: JSON.stringify({action, ...fields}), ...options, signal: limit.signal});
      if (!response.ok) {
        const detail = await response.json().catch(() => ({}));
        throw Object.assign(new Error(detail.reason || "A munkalap nem érhető el."), {status: response.status});
      }
      return await response.json();
    } finally {
      clearTimeout(timer);
      outer?.removeEventListener("abort", cancel);
    }
  }
  // A leálló szerver azonosítója a frissítés alatt (amíg ez válaszol, a kapcsolat nem él újra).
  let restartFrom = null;
  const restartError = () => new Error("A szerver frissítés miatt újraindul, rövidesen újra elérhető…");
  async function restart(signal) {
    try { await onRestart?.(); } catch {}
    if (signal.aborted) return;
    request("ready", {}).catch(() => {});
    onError(restartError());
  }
  async function start() {
    controller?.abort();
    const active = controller = new AbortController();
    let since, failures = 0;
    while (!active.signal.aborted) {
      try {
        watchAway();
        // `pollFields`: a hívó kísérő mezői a hosszú lekérdezéshez (szinkronellenőrzés: a lap kódja, editor.js syncFields).
        const state = await request("poll", {since, editing, away, ...(pollFields?.() ?? {})}, {signal: active.signal});
        if (active.signal.aborted) return;
        if (state.restarting || (restartFrom && state.server === restartFrom)) {
          if (!restartFrom) {
            restartFrom = state.server;
            await restart(active.signal);
          }
          // Leállás közben a szerver azonnal válaszol: másodpercenként nézzük, mikor szűnik meg (utána az új szerver jön).
          await new Promise(resolve => setTimeout(resolve, 1000));
          since = undefined;
          continue;
        }
        restartFrom = null;
        audience = state.participants.length > 1;
        openSocket();
        await onState(state);
        since = state.version;
        failures = 0;
      } catch (error) {
        if (active.signal.aborted) return;
        // Frissítés alatt a szerver nem érhető el: a hibaüzenet a frissítésről szól. Ha már válaszol (hibakóddal), az az új szerver.
        if (restartFrom && error.status) restartFrom = null;
        onError(restartFrom ? restartError() : error);
        if ([401, 403, 404, 423].includes(error.status)) return;
        // Kapcsolat nélkül fokozatosan ritkuló újrapróbálkozás (1, 2, 4, 5 mp): offline állapotban kevesebb kérés és munka.
        await new Promise(resolve => setTimeout(resolve, Math.min(5000, 1000 * 2 ** failures++)));
        since = undefined;
      }
    }
  }
  function stop() {
    controller?.abort();
    awayWatch?.abort();
    awayWatch = null;
    clearTimeout(timer);
    timer = null;
    pending = null;
    cursorPoint = null;
    onMotion?.(null);
    onCursor?.(null);
    onLaser?.(null);
    socket?.close();
    socket = null;
    request("leave", {}, {keepalive: true}).catch(() => {});
  }
  // Lézer pointer vonásának pontjai (laser.js); kapcsolat nélkül elvesznek, csak a helyi rajz látszik.
  function laser(frame) {
    if (socket?.readyState === 1) socket.send(encoded(frame));
  }
  // Előadás: a keret az előadótól a WebSocketen megy (munkalap-koordinátában: [x, y, szélesség, magasság]).
  function present(rect) {
    if (socket?.readyState === 1) socket.send(encoded({present: true, rect}));
  }
  // A szerver újraindulása után (a munkamenet memóriában volt) új CSRF-token jár; a kapcsolat ezt veszi át, újratöltés nélkül.
  const setToken = token => { headers["X-CSRF-Token"] = token; };
  return {client, start, stop, activity: noteActivity, cursor, cells, scroll, wire, web, laser, present, setToken,
    presentStart: mode => request("present", {mode}), presentStop: () => request("unpresent", {}),
    // Előadás: lapváltás az előadótól (a szerver a többiek WebSocketjén küldi tovább; a követők a címre lépnek).
    presentGoto: target => request("present-goto", {target}), motion, flushMotion, endMotion, endGroupMotion, typing, ping: target => request("ping", target), snapshot: () => request("poll", {editing, away}),
    checkpoint: (action, revision, checkpointRevision) => request(action, {revision, checkpointRevision}),
    viewSelect: node => request("view-select", {node}),
    // `slim`: a válasz csak a saját sort hozza (a többiek foglalásai a `hold` keretekből ismertek).
    select: (node, edge) => request("select", {node, edge, slim: true}),
    // Többes kijelölés dobozai (csak tájékoztató: az MCP `selections` látja, nem foglal).
    group: (nodes, edges) => request("group", edges?.length ? {nodes, edges} : {nodes}),
    // Csoportzár a húzás idejére (5. fázis): a többes kijelölés dobozainak lefoglalása; üres lista: elengedés. Ha
    // bármelyiket más fogja, a kérés 423-mal elutasítva.
    // `edges`: a csoporttal húzott szabad végű vonalak (nem foglal: a többieknél a csoport eltolásával mozognak).
    grab: (nodes, edges) => request("grab", edges?.length ? {nodes, edges} : {nodes}),
    // Válasz a kijelölés elkérésére (MCP `request_selection`): true átadja, false elutasítja.
    answerHandover: (handover, answer) => request("handover", {handover, answer})};
}
