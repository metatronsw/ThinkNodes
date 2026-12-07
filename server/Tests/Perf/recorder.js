// A mért lapba fecskendezett képkocka-rögzítő és segédek (Tests/Perf/perf.py és a chrome-*.mjs tölti be).
// A requestAnimationFrame-időközöket rögzíti: ami 16,7 ms-nál hosszabb, az kihagyott képkocka (akadás).
// Mérőfelület: a forgatókönyvek a szerkesztő DOM-ját csak ezen a fájlon át érik el (`__perf.…`), így a rajzoló cseréjekor
// elég itt követni a változást. A feltételezett DOM-szerződés: PERF.md „DOM-szerződés”.
window.__perf = (() => {
  let frames = [], running = false, counters = {}, generation = 0, events = [], origin = 0, marks = {};
  // Idővonal: a bemeneti események és a ritka (nézet-, gyökér-) újrarajzolások ideje, hogy a hosszú képkockák okához köthetők legyenek.
  const note = name => { if (running && events.length < 400) events.push([Math.round(performance.now() - origin), name]); };
  for (const type of ["pointerdown", "pointerup", "mousedown", "mouseup", "keydown", "keyup"]) window.addEventListener(type, () => note(type), true);
  // Eseménykezelés teljes szkriptideje: az elfogási fázis elejétől a buborékolás végéig. A Vue frissítése mikrofeladat,
  // amely a szerkesztő kezelője után, az ablak buborék-figyelője előtt lefut, így az is benne van (rajzolás + DOM-írás).
  let eventStart = 0, eventTimes = [];
  for (const type of ["pointermove", "pointerdown", "pointerup"]) {
    window.addEventListener(type, () => { eventStart = performance.now(); }, true);
    window.addEventListener(type, () => { if (running) eventTimes.push(performance.now() - eventStart); });
  }
  let moves = 0;
  window.addEventListener("pointermove", () => { if (moves++ < 2) note("pointermove#" + moves); }, true);
  window.addEventListener("pointerdown", () => { moves = 0; }, true);
  // A generáció miatt egy korábbi mérés még függő rAF-hívása nem indít második hurkot.
  const loop = mine => time => { if (!running || mine !== generation) return; frames.push(time); requestAnimationFrame(loop(mine)); };
  const stats = values => {
    const sorted = [...values].sort((a, b) => a - b), at = q => sorted[Math.min(sorted.length - 1, Math.floor(q * sorted.length))] ?? 0;
    const total = values.reduce((sum, v) => sum + v, 0);
    return {frames: values.length, ms: Math.round(total), fps: values.length ? +(1000 * values.length / total).toFixed(1) : 0,
      p50: +at(.5).toFixed(1), p95: +at(.95).toFixed(1), p99: +at(.99).toFixed(1), max: +(sorted.at(-1) ?? 0).toFixed(1),
      over25: values.filter(v => v > 25).length, over50: values.filter(v => v > 50).length, over100: values.filter(v => v > 100).length,
      jank: Math.round(values.reduce((sum, v) => sum + Math.max(0, v - 17), 0))};
  };
  // Az elrendezést kikényszerítő DOM-hívások és a szerkesztő megjelölt szakaszai (editor.js `timed`) ideje, ms-ban.
  const spent = {};
  const add = (name, ms) => { spent[name] = (spent[name] ?? 0) + ms; };
  const wrap = (proto, method) => {
    const original = proto[method];
    if (!original || original.__perf) return;
    proto[method] = function (...args) { const from = performance.now(); try { return original.apply(this, args); } finally { add("dom:" + method, performance.now() - from); counters["dom:" + method] = (counters["dom:" + method] ?? 0) + 1; } };
    proto[method].__perf = true;
  };
  for (const [proto, methods] of [[Element.prototype, ["getBoundingClientRect", "getClientRects"]], [SVGGraphicsElement.prototype, ["getBBox", "getScreenCTM", "getCTM"]],
    [SVGTextContentElement.prototype, ["getComputedTextLength", "getSubStringLength"]], [SVGGeometryElement.prototype, ["getTotalLength", "getPointAtLength"]],
    [HTMLElement.prototype, ["focus"]], [SVGElement.prototype, ["focus"]], [Document.prototype, ["elementFromPoint"]]]) for (const method of methods) wrap(proto, method);
  const hit = (x, y) => document.elementFromPoint(x, y);
  // A vászon gyökere: a régi rajzolónál a vászon-SVG, a "dom" rajzolónál a látható területet kitöltő elem.
  const canvas = () => document.querySelector(".editor-canvas:not(.drag-layer)");
  const area = () => document.querySelector(".canvas-area").getBoundingClientRect();
  // A doboz HTML-rétegének (NodeHtml) eleme a doboz csoportja (`g[data-node]`) mellől.
  const partOf = (g, selector) => document.querySelector('[data-node-part="' + CSS.escape(g.dataset.node) + '"] ' + selector);
  const rectOf = el => { const b = el.getBoundingClientRect(); return {x: b.left + b.width / 2, y: b.top + b.height / 2, l: b.left, t: b.top, r: b.right, b: b.bottom, w: b.width, h: b.height}; };
  const visible = b => { const a = area(); return b.l > a.left + 10 && b.r < a.right - 10 && b.t > a.top + 60 && b.b < a.bottom - 60; };
  return {
    start() { frames = []; counters = {}; events = []; eventTimes = []; marks = {}; origin = performance.now(); for (const key in spent) delete spent[key]; running = true; requestAnimationFrame(loop(++generation)); },
    stop() { running = false; const gaps = []; for (let i = 1; i < frames.length; i++) gaps.push(frames[i] - frames[i - 1]);
      const slow = []; for (let i = 1; i < frames.length; i++) if (frames[i] - frames[i - 1] > 30) slow.push([Math.round(frames[i - 1] - origin), Math.round(frames[i] - frames[i - 1])]);
      // Jelölőnként (mark) a jelölő után befejeződő képkockák: pl. a nagyítás vége (az utolsó görgőesemény utáni rögzítés).
      const tail = {};
      for (const [name, at] of Object.entries(marks)) { const after = []; for (let i = 1; i < frames.length; i++) if (frames[i] > at) after.push(frames[i] - frames[i - 1]); tail[name] = stats(after); }
      return {...stats(gaps), slow: slow.slice(0, 60), events, tail, handlers: eventTimes.length ? stats(eventTimes) : undefined, counters, spent: Object.fromEntries(Object.entries(spent).map(([k, v]) => [k, Math.round(v)]))}; },
    mark(name) { marks[name] = performance.now(); note("mark:" + name); return 1; },
    time(name, run) { const from = performance.now(); try { return run(); } finally { add(name, performance.now() - from); } },
    count(name) { counters[name] = (counters[name] ?? 0) + 1; if (name === "view" || name === "root" || name === "scene") note(name); },
    stats,
    // A HTML-tartalmú doboz tartalma a doboz HTML-rétegében áll (editor.js NodeHtml, `data-node-part`): a találat az övé is.
    ownerId(el) { const owner = el?.closest?.("[data-node], [data-node-part]"); return owner ? owner.dataset.node ?? owner.dataset.nodePart : null; },
    // Üres vászonpont a látható területen (nincs alatta doboz vagy vonal), ahonnan pásztázni / kijelölni lehet.
    emptyPoint() {
      const a = area();
      for (let y = a.top + 120; y < a.bottom - 120; y += 23) for (let x = a.left + 120; x < a.right - 420; x += 31) {
        const target = hit(x, y);
        if (target && canvas().contains(target) && !target.closest("[data-node], [data-node-part], [data-edge], foreignObject")) return {x: Math.round(x), y: Math.round(y)};
      }
      return null;
    },
    // Látható dobozok közepe típus szerint (a kattintás valóban a dobozt éri).
    nodes(type, limit = 20) {
      const out = [];
      for (const g of document.querySelectorAll('[data-node][data-type="' + type + '"]')) {
        const b = rectOf(g.querySelector(".node-surface, .junction-surface") ?? partOf(g, ".node-file") ?? g);
        if (!visible(b)) continue;
        if (window.__perf.ownerId(hit(b.x, b.y)) !== g.dataset.node) continue;
        out.push({id: g.dataset.node, x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.w), h: Math.round(b.h)});
        if (out.length >= limit) break;
      }
      return out;
    },
    rect(selector) { const el = document.querySelector(selector); return el ? rectOf(el) : null; },
    // Kattintás-késleltetés: a lenyomástól a következő kirajzolt képkockáig eltelt idő (két rAF: az első még a régi állapotot zárja).
    latencies(events = ["pointerdown"]) {
      // js: a kezelők és a Vue-frissítés (mikrofeladat) ideje – az esemény utáni első makrofeladatig; a többi stílus, elrendezés, festés.
      const out = [], js = [];
      const channel = new MessageChannel();
      let from = 0;
      channel.port1.onmessage = () => js.push(performance.now() - from);
      const listen = e => { const start = from = performance.now(); channel.port2.postMessage(0); requestAnimationFrame(() => requestAnimationFrame(() => out.push(performance.now() - start))); };
      for (const type of events) window.addEventListener(type, listen, true);
      return {stop() { for (const type of events) window.removeEventListener(type, listen, true); return out.map(v => +v.toFixed(1)); }, js() { return js.map(v => +v.toFixed(1)); }};
    },
    // Lapon belüli, képkockánként egy bemenettel hajtott forgatókönyv (görgő, görgetés): step(i) minden rAF-ben egyszer fut.
    drive(steps, step) {
      return new Promise(resolve => {
        // js: a lépés szinkron kezelői + a Vue-frissítés (a lépés után sorba állított mikrofeladatig).
        let i = 0;
        const js = [];
        this.start();
        const tick = () => {
          if (i >= steps) { requestAnimationFrame(() => resolve({...this.stop(), js: stats(js.filter(v => v > .2))})); return; }
          const from = performance.now();
          step(i++);
          Promise.resolve().then(() => Promise.resolve()).then(() => js.push(performance.now() - from));
          requestAnimationFrame(tick);
        };
        requestAnimationFrame(tick);
      });
    },
    wheel(x, y, deltaY, ctrlKey = false) {
      // A vászon fölötti fedőelemek (pl. állapotsor) helyett mindig a vászon vagy annak egy eleme kapja az eseményt.
      // A célpont keresése (elementFromPoint) maga is ezredmásodpercekbe kerül: pontonként egyszer keressük meg.
      const key = x + "," + y;
      if (this.wheelKey !== key || !this.wheelTarget?.isConnected) { this.wheelKey = key; this.wheelTarget = hit(x, y); }
      const target = this.wheelTarget;
      (target && canvas().contains(target) ? target : canvas()).dispatchEvent(new WheelEvent("wheel", {bubbles: true, cancelable: true, view: window, clientX: x, clientY: y, deltaY, deltaMode: 0, ctrlKey}));
    },
    selectedCount() { return document.querySelectorAll("[data-node].own-selected").length; },
    // --- A Chrome-forgatókönyvek (chrome-zoom / drag / table / type / load) segédei ---
    // A nézet: nagyítás és eltolás (d3-zoom állapota a vászon gazdáján).
    view() { const t = document.querySelector(".canvas-area").__zoom; return t ? {k: t.k, x: t.x, y: t.y} : null; },
    // A vászon látható, szabad területe képernyő-koordinátában (a jobb oldali panel sávja nélkül).
    area() { const a = area(); return {left: a.left, top: a.top, right: a.right, bottom: a.bottom, cx: Math.round(a.left + (a.width - 420) / 2), cy: Math.round(a.top + a.height / 2)}; },
    // Egy doboz képernyőhelye azonosító szerint (akkor is, ha nem látszik; `hit`: a közepén valóban ő van-e felül).
    node(id) {
      const g = document.querySelector('[data-node="' + CSS.escape(id) + '"]');
      if (!g) return null;
      const b = rectOf(g.querySelector(".node-surface, .junction-surface") ?? partOf(g, ".node-file") ?? g);
      return {id, type: g.dataset.type, x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.w), h: Math.round(b.h), top: Math.round(b.t), visible: visible(b), hit: window.__perf.ownerId(hit(b.x, b.y)) === g.dataset.node};
    },
    // Az első doboz azonosítója a megadott típusból (és előtaggal), a dokumentum sorrendjében – akkor is, ha nem látszik.
    firstNode(type, prefix = "") {
      for (const g of document.querySelectorAll('[data-node][data-type="' + type + '"]')) if (g.dataset.node.startsWith(prefix)) return g.dataset.node;
      return null;
    },
    // Konténer (van gyereke) fogási pontja: a felső margója, ahol nincs gyerekdoboz. `id` nélkül az első látható.
    container(id) {
      const list = id ? [document.querySelector('[data-node="' + CSS.escape(id) + '"]')] : [...document.querySelectorAll("[data-node].has-children")];
      for (const g of list) {
        if (!g) continue;
        const b = rectOf(g.querySelector(".node-surface") ?? g), x = b.x, y = b.t + Math.min(14, b.h * .08);
        const out = {id: g.dataset.node, x: Math.round(x), y: Math.round(y), cx: Math.round(b.x), cy: Math.round(b.y), w: Math.round(b.w), h: Math.round(b.h), visible: visible(b), hit: window.__perf.ownerId(hit(x, y)) === g.dataset.node};
        if (id || (out.visible && out.hit)) return out;
      }
      return null;
    },
    // Látható, mindkét végén dobozhoz kötött vonalak a végük közelében (a hossz 12%-ánál: a szerkesztő ott a közelebbi
    // végpontot fogja meg) – a végpont áthúzásához.
    edgeEnds(limit = 6) {
      const out = [], a = area();
      for (const g of document.querySelectorAll("[data-edge].wire")) {
        const path = g.querySelector(".wire-hit");
        if (!path) continue;
        const length = path.getTotalLength();
        if (length < 60) continue;
        const p = path.getPointAtLength(length * .12).matrixTransform(path.getScreenCTM());
        if (p.x < a.left + 40 || p.x > a.right - 460 || p.y < a.top + 80 || p.y > a.bottom - 80) continue;
        if (hit(p.x, p.y)?.closest("[data-edge]") !== g) continue;
        out.push({id: g.dataset.edge, x: Math.round(p.x), y: Math.round(p.y), length: Math.round(length)});
        if (out.length >= limit) break;
      }
      return out;
    },
    // Egy doboz látható szövege (a visszavonás ellenőrzéséhez: a gépelés előtti és a visszavonás utáni összevetése).
    nodeText(id) { const g = document.querySelector('[data-node="' + CSS.escape(id) + '"]'); return g ? (g.textContent + " " + (document.querySelector('.node-html[data-node-part="' + CSS.escape(id) + '"]')?.textContent ?? "")).replace(/\s+/g, " ").trim() : null; },
    // Egy vonal alakja (a találati útja; a végpont áthúzásának visszavonása után az eredetivel kell egyeznie).
    wireShape(id) { return document.querySelector('[data-edge="' + CSS.escape(id) + '"].wire .wire-hit')?.getAttribute("d") ?? null; },
    // A fókuszban lévő szerkeszthető elem (doboz szövege, szövegfájl): van-e, és mi az.
    editable() {
      const el = document.activeElement;
      if (!el || !el.matches?.("input, textarea, [contenteditable]")) return null;
      const b = rectOf(el);
      const text = el.value ?? el.textContent ?? "";
      return {tag: el.tagName.toLowerCase(), cls: String(el.className).slice(0, 80), x: Math.round(b.x), y: Math.round(b.y), length: text.length, text: text.length > 400 ? text.slice(0, 200) + text.slice(-200) : text};
    },
    // Táblázat: a megjelenített (nem szerkesztett) doboz görgethető része, a szerkesztő görgetője és a látható cellák.
    table: {
      scroller(id) { const el = document.querySelector('[data-node="' + CSS.escape(id) + '"] .node-note, [data-node-part="' + CSS.escape(id) + '"] .node-note'); return el ? {...rectOf(el), top: el.scrollTop, range: el.scrollHeight - el.clientHeight} : null; },
      editing() { const el = document.querySelector(".tn-table-scroll"); return el ? {...rectOf(el), top: el.scrollTop, range: el.scrollHeight - el.clientHeight} : null; },
      cells(limit = 12) {
        const out = [];
        for (const td of document.querySelectorAll(".tn-table.tn-editing tbody td")) {
          const b = rectOf(td);
          if (b.w > 8 && hit(b.x, b.y) === td) out.push({x: Math.round(b.x), y: Math.round(b.y)});
          if (out.length >= limit * 5) break;
        }
        return out.filter((_, i) => i % 5 === 0);
      },
      corners() {
        const cells = [...document.querySelectorAll(".tn-table.tn-editing tbody td")].map(td => [td, rectOf(td)]).filter(([td, b]) => b.w > 8 && hit(b.x, b.y) === td);
        return cells.length < 4 ? null : [cells[0][1], cells.at(-1)[1]].map(b => ({x: Math.round(b.x), y: Math.round(b.y)}));
      },
    },
    // Egy saját kijelölésű doboz fogási pontja (a csoport húzásához), amelyik látszik és felül van.
    selectedPoint() {
      for (const g of document.querySelectorAll("[data-node].own-selected")) {
        const b = rectOf(g.querySelector(".node-surface") ?? partOf(g, ".node-file") ?? g);
        if (visible(b) && window.__perf.ownerId(hit(b.x, b.y)) === g.dataset.node) return {id: g.dataset.node, x: Math.round(b.x), y: Math.round(b.y)};
      }
      return null;
    },
    // Méretek: dobozok, vonalak és a teljes DOM elemszáma.
    counts() { return {nodes: document.querySelectorAll("[data-node]").length, edges: document.querySelectorAll("[data-edge].wire").length, elements: document.getElementsByTagName("*").length, canvas: canvas()?.getElementsByTagName("*").length ?? 0}; },
  };
})();
