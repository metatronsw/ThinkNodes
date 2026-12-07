// A régi („svg”) és az új („dom”) rajzoló összevetésének lapon belüli segédei (`window.__parity`): a Safari- és a
// Chrome-ellenőrző (safari-dom.py) ugyanezt tölti be a rögzítő (recorder.js, `__perf`) után.
// Egy doboz képernyődoboza: a felülete; felület nélküli doboznál (szabad doboz, cím) a csoport elemeinek közös doboza az új
// rajzoló rögzítő pontjai (`.node-pins`: a festési egység határa) nélkül.
const box = g => {
  const surface = g.querySelector(".node-surface, .junction-surface, .node-file");
  if (surface) return surface.getBoundingClientRect();
  let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
  for (const el of g.children) { if (el.classList.contains("node-pins")) continue; const r = el.getBoundingClientRect(); if (!r.width && !r.height) continue;
    left = Math.min(left, r.left); top = Math.min(top, r.top); right = Math.max(right, r.right); bottom = Math.max(bottom, r.bottom); }
  return left > right ? g.getBoundingClientRect() : new DOMRect(left, top, right - left, bottom - top);
};
window.__parity = {
  // A látható dobozok képernyőhelye és a közepükön felül lévő elem (doboz azonosítója vagy "fogantyú"); a vonalak közepe és
  // az ott talált vonal. A vonal képernyőpontja nem a getScreenCTM-ből jön (a Safari az ősök CSS-transzformját ott nem
  // mindig számolja), hanem a vonal SVG-jének képernyődobozából és viewBox-ából; a régi rajzolónál a gyökér-SVG-nek
  // nincs viewBox-a, ott marad a CTM.
  state() {
      const a = __perf.area(), out = {nodes: {}, edges: {}, view: __perf.view()};
      const inside = (x, y) => x > a.left + 12 && x < a.right - 432 && y > a.top + 70 && y < a.bottom - 70;
      // A HTML-tartalmú doboz tartalma a doboz HTML-rétegében áll (editor.js NodeHtml, `data-node-part`): a találat az övé.
      const top = (x, y, selector, key) => { const el = document.elementFromPoint(x, y); if (el?.closest(".wire-handle")) return "fogantyú";
        const owner = el?.closest(selector === "[data-node]" ? "[data-node], [data-node-part]" : selector); return owner?.dataset[key] ?? owner?.dataset.nodePart ?? null; };
      for (const g of document.querySelectorAll("[data-node]")) {
        const r = box(g);
        const x = r.left + r.width / 2, y = r.top + r.height / 2;
        if (!r.width || !inside(x, y)) continue;
        out.nodes[g.dataset.node] = [Math.round(r.left * 10) / 10, Math.round(r.top * 10) / 10, Math.round(r.width * 10) / 10, Math.round(r.height * 10) / 10,
          top(x, y, "[data-node]", "node"), g.dataset.type];
      }
      for (const g of document.querySelectorAll("[data-edge].wire")) {
        const line = g.querySelector(".wire-hit");
        if (!line) continue;
        const length = line.getTotalLength();
        if (length < 40) continue;
        const p = line.getPointAtLength(length / 2), svg = line.ownerSVGElement, box = svg.viewBox.baseVal;
        let x, y;
        if (box && box.width) { const r = svg.getBoundingClientRect(); x = r.left + (p.x - box.x) * r.width / box.width; y = r.top + (p.y - box.y) * r.height / box.height; }
        else { const q = p.matrixTransform(line.getScreenCTM()); x = q.x; y = q.y; }
        if (!inside(x, y)) continue;
        const under = document.elementFromPoint(x, y);
        // A csomópont 13 képpontos fogható sávja (`.junction-handle`) is fogantyú: kicsinyítve a csomóponthoz kötött rövid
        // vonal közepe ezen belül esik (a vonalvég 10 képpontos fogantyúján kívül), ilyenkor nem doboz takarja a vonalat.
        out.edges[g.dataset.edge] = [Math.round(x), Math.round(y), under?.closest(".wire-handle, .junction-handle") ? "fogantyú" : under?.closest("[data-edge]")?.dataset.edge ?? (under?.closest("[data-node], [data-node-part]") ? "doboz" : null)];
      }
      return out;
  },
  // Találati méretek képernyő-képpontban: a vonal találati sávjának fél szélessége a vonal közepén és a végpont-fogantyú
  // sugara (néhány elem mediánja). Nagyítástól függetlennek kell lennie, és a két rajzolónál egyeznie.
  hitsize() {
      const a = __perf.area();
      const inside = (x, y) => x > a.left + 40 && x < a.right - 460 && y > a.top + 90 && y < a.bottom - 90;
      const screen = (el, p) => { const svg = el.ownerSVGElement, box = svg.viewBox.baseVal;
        if (box && box.width) { const r = svg.getBoundingClientRect(); return [r.left + (p.x - box.x) * r.width / box.width, r.top + (p.y - box.y) * r.height / box.height]; }
        const q = p.matrixTransform(el.getScreenCTM()); return [q.x, q.y]; };
      const bands = [], handles = [];
      for (const g of document.querySelectorAll("[data-edge].wire")) {
        const line = g.querySelector(".wire-hit"); if (!line) continue;
        const length = line.getTotalLength(); if (length < 60) continue;
        const [x, y] = screen(line, line.getPointAtLength(length / 2)), [x2, y2] = screen(line, line.getPointAtLength(length / 2 + 2));
        if (!inside(x, y)) continue;
        const d = Math.hypot(x2 - x, y2 - y) || 1, nx = -(y2 - y) / d, ny = (x2 - x) / d;
        let reach = 0;
        for (let r = 0; r <= 40; r += .5) { if (r === 0 && document.elementFromPoint(x, y)?.closest("[data-edge]") !== g) break; if (document.elementFromPoint(x + nx * r, y + ny * r)?.closest("[data-edge]") === g) reach = r; else if (r > reach + 3) break; }
        if (reach) bands.push(reach);
        if (bands.length >= 8) break;
      }
      for (const el of document.querySelectorAll(".wire-handle")) {
        const r = el.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
        if (!inside(x, y) || document.elementFromPoint(x, y) !== el) continue;
        let best = 0;
        for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { let reach = 0; for (let k = 0; k <= 60; k += .5) { if (document.elementFromPoint(x + dx * k, y + dy * k) === el) reach = k; else break; } best = Math.max(best, reach); }
        handles.push(best);
        if (handles.length >= 8) break;
      }
      const mid = list => list.length ? [...list].sort((p, q) => p - q)[Math.floor(list.length / 2)] : null;
      return {k: +__perf.view().k.toFixed(3), band: mid(bands), bands: bands.length, handle: mid(handles), handles: handles.length};
  },
  // "dom" rajzoló: a távoli dobozok elrejtése (content-visibility) – látható területen nem lehet elrejtett doboz.
  cull() {
      const a = __perf.area(), layers = [...document.querySelectorAll("svg.node-layer")];
      const hidden = layers.filter(s => getComputedStyle(s).contentVisibility === "hidden");
      const seen = hidden.filter(s => { const r = s.getBoundingClientRect(); return r.right > a.left && r.left < a.right && r.bottom > a.top && r.top < a.bottom; });
      return {supported: CSS.supports("content-visibility", "hidden"), layers: layers.length, hidden: hidden.length, hiddenVisible: seen.length};
  },
  // A saját kijelölés rajza: a kijelölt dobozok csak szerkesztőben látszó elemei (keret, fogók) osztály és képernyőhely szerint.
  decorations() {
    const out = [];
    for (const g of document.querySelectorAll("[data-node].own-selected")) for (const el of g.querySelectorAll("[data-editor-only]:not(.node-pins), [class*='selection'], [class*='resize'], [class*='handle']")) {
      const r = el.getBoundingClientRect();
      if (r.width || r.height) out.push([g.dataset.node, el.tagName.toLowerCase() + "." + String(el.getAttribute("class") ?? "").split(" ").sort().join("."), Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)]);
    }
    return out.sort((a, b) => (a[0] + a[1]).localeCompare(b[0] + b[1]) || a[2] - b[2] || a[3] - b[3]);
  },
  selected() { return {nodes: [...document.querySelectorAll("[data-node].own-selected")].map(g => g.dataset.node).sort(),
    edges: [...new Set([...document.querySelectorAll(".wire-own, .wire-own-halo")].map(el => el.closest("[data-edge]")?.dataset.edge).filter(Boolean))].sort()}; },
};
