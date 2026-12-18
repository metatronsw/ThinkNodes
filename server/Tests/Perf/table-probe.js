// Táblázatdoboz mérése a lapon belül (safari-tablazat.py, chrome-tablazat.mjs): a doboz, a táblázat, a fejlécsávok és a
// görgetősávok helye képernyő-képpontban, és a hézagok / elcsúszások. `__table.state(id)` a pillanatnyi állapot.
window.__table = (() => {
  const part = id => document.querySelector('[data-node-part="' + CSS.escape(id) + '"]');
  // A nagyított rétegben (font-zoom.js) a régi WebKit-zoom a téglalapot a zoom nélküli egységben adja: visszaszorozva.
  const legacy = (() => { const probe = document.createElement("div"); probe.style.cssText = "position:absolute;left:-9999px;top:0;width:100px;height:1px;zoom:2";
    document.body.append(probe); const w = probe.getBoundingClientRect().width; probe.remove(); return Math.abs(w - 100) < Math.abs(w - 200); })();
  const r = el => { if (!el) return null; const raw = el.getBoundingClientRect(), layer = legacy && el.closest?.("[data-font-zoom]"), z = layer ? parseFloat(getComputedStyle(layer).zoom) || 1 : 1;
    const b = new DOMRect(raw.x * z, raw.y * z, raw.width * z, raw.height * z);
    return {l: +b.left.toFixed(2), t: +b.top.toFixed(2), r: +b.right.toFixed(2), b: +b.bottom.toFixed(2), w: +b.width.toFixed(2), h: +b.height.toFixed(2)}; };
  const visible = el => el && el.getClientRects().length && getComputedStyle(el).visibility !== "hidden";
  function state(id) {
    const root = part(id), group = document.querySelector('[data-node="' + CSS.escape(id) + '"]');
    const surface = group?.querySelector(".node-surface");
    const editor = root?.querySelector(".tn-table-editor") ?? document.querySelector(".tn-table-editor");
    const fit = document.querySelector('.table-fit') && root?.querySelector(".table-fit-note");
    const note = root?.querySelector(".node-note"), file = root?.querySelector(".node-file");
    const scroller = editor?.querySelector(".tn-table-scroll") ?? note;
    const table = editor ? editor.querySelector(".tn-table-scroll table.tn-table") : (fit ?? note)?.querySelector("table.tn-table, table.node-csv");
    // A doboz helye: a HTML-rész (a felület SVG-téglalapja táblázatnál a kívül álló kerettel nagyobb, editor.js outsideFrame).
    const box = r(file) ?? r(surface);
    const out = {selected: !!group?.classList.contains("own-selected"), editing: !!editor, image: !!root?.querySelector(".node-rest, .node-rest-handover"),
      box, file: r(file), note: r(note), table: r(table), scroller: scroller && {...r(scroller), cw: scroller.clientWidth, ch: scroller.clientHeight, sw: scroller.scrollWidth, sh: scroller.scrollHeight, top: scroller.scrollTop, left: scroller.scrollLeft,
        overflow: getComputedStyle(scroller).overflow, own: scroller.classList.contains("own-scroll"),
        nativeX: scroller.offsetHeight - scroller.clientHeight - (parseFloat(getComputedStyle(scroller).borderTopWidth) || 0) - (parseFloat(getComputedStyle(scroller).borderBottomWidth) || 0),
        nativeY: scroller.offsetWidth - scroller.clientWidth - (parseFloat(getComputedStyle(scroller).borderLeftWidth) || 0) - (parseFloat(getComputedStyle(scroller).borderRightWidth) || 0)}};
    // A doboz és a rács közötti hézag (csak ahol a táblázat kisebb, mint a látható terület): jobbra és lent.
    if (box && table && scroller) {
      // A látható terület a görgetősávok helye (átlátszó szegély, own-scroll.js) nélkül.
      const frame = r(scroller), cs = getComputedStyle(scroller), grid = out.table;
      // A görgetés CSS-képpontban, a téglalapok a képernyőn (nagyítva): átszámolva.
      const zoomed = frame.h / (scroller.offsetHeight || frame.h) || 1;
      const view = {...frame, r: frame.r - (parseFloat(cs.borderRightWidth) || 0), b: frame.b - (parseFloat(cs.borderBottomWidth) || 0)};
      out.gap = {right: +(Math.min(box.r, view.r) - grid.r).toFixed(2), bottom: +(Math.min(box.b, view.b) - grid.b).toFixed(2), left: +(grid.l + scroller.scrollLeft * zoomed - box.l).toFixed(2), top: +(grid.t + scroller.scrollTop * zoomed - box.t).toFixed(2)};
    }
    // Saját görgetősávok (own-scroll.js) és a böngésző sávja.
    out.bars = [...(root?.querySelectorAll(".note-bars i, .tn-bars i") ?? [])].filter(visible).map(el => ({cls: el.className, ...r(el)}));
    const cell = table?.querySelector("tbody td:not([colspan]), thead th");
    if (cell) { const s = getComputedStyle(cell); out.font = {size: s.fontSize, line: s.lineHeight, family: s.fontFamily.slice(0, 40), weight: s.fontWeight, h: +cell.getBoundingClientRect().height.toFixed(3),
      spacing: s.letterSpacing, opsz: s.fontVariationSettings, zoom: s.zoom};
      // Az első adatcella szövegének helye a doboz bal felső sarkához képest (a képi eltérések okának kereséséhez).
      const body = table.querySelector("tbody tr:not(.tn-spacer):not(.csv-spacer) td"), text = body && [...body.childNodes].find(n => n.nodeType === 3 && n.textContent.trim()) || body?.querySelector("span, div")?.firstChild;
      if (text && box) { const range = document.createRange(); range.selectNodeContents(text); const t = range.getBoundingClientRect(), z = legacy && body.closest("[data-font-zoom]") ? parseFloat(getComputedStyle(body.closest("[data-font-zoom]")).zoom) || 1 : 1;
        out.text = {x: +(t.left * z - box.l).toFixed(3), y: +(t.top * z - box.t).toFixed(3), w: +(t.width * z).toFixed(3), h: +(t.height * z).toFixed(3), what: text.textContent.slice(0, 12)}; } }
    // A sorok teteje és a táblázat mérete a táblázat bal felső sarkához képest (állapotonként ugyanannyi kell legyen).
    if (table && out.table) out.rows = [...table.querySelectorAll("tr:not(.tn-spacer):not(.csv-spacer)")].slice(0, 40).map(tr => +(r(tr).t - out.table.t).toFixed(2));
    // Ablakozott (csak a látható sorokat rajzoló) nézetben a sorrend állapotonként más sort jelent: a sorszám (data-row)
    // szerinti hely, a doboz közepén látszó sorokból.
    if (table && out.table && box) out.rowAt = Object.fromEntries([...table.querySelectorAll("tr[data-row]")].map(tr => [tr.dataset.row, r(tr)])
      .filter(([, t]) => t.t > box.t + 4 && t.b < box.b - 4).slice(0, 30).map(([k, t]) => [k, +(t.t - out.table.t).toFixed(2)]));
    out.name = [...(root?.querySelectorAll(".node-file-name") ?? [])].some(visible);
    if (editor) {
      const cols = [...editor.querySelectorAll(".tn-colstrip th")].map(r), rows = [...editor.querySelectorAll(".tn-rowstrip tr:not(.tn-spacer) th")].map(r);
      const firstRow = [...(table?.querySelectorAll("tbody tr:not(.tn-spacer)")[0]?.children ?? [])].map(r);
      const bodyRows = [...(table?.querySelectorAll("tbody tr:not(.tn-spacer)") ?? [])].map(tr => r(tr.firstElementChild));
      const strip = r(editor.querySelector(".tn-colstrip")), side = r(editor.querySelector(".tn-rowstrip")), bar = r(editor.querySelector(".tn-formula-bar"));
      const view = r(scroller);
      // Az oszlopfejlécek bal / jobb széle a rács oszlopaihoz, a sorfejlécek teteje a rács soraihoz (csak a látható részen).
      const inX = c => c.r > view.l + 1 && c.l < view.r - 1, inY = c => c.b > view.t + 1 && c.t < view.b - 1;
      out.colShift = Math.max(0, ...cols.map((c, i) => firstRow[i] && inX(firstRow[i]) ? Math.max(Math.abs(c.l - firstRow[i].l), Math.abs(c.r - firstRow[i].r)) : 0)).toFixed(2);
      out.rowShift = Math.max(0, ...rows.map((c, i) => bodyRows[i] && inY(bodyRows[i]) ? Math.max(Math.abs(c.t - bodyRows[i].t), Math.abs(c.b - bodyRows[i].b)) : 0)).toFixed(2);
      out.strips = {cols: strip, rows: side, formula: bar, colGap: strip && box ? +(box.t - strip.b).toFixed(2) : null, rowGap: side && box ? +(box.l - side.r).toFixed(2) : null,
        colEnd: strip && view ? +(strip.r - view.r).toFixed(2) : null, rowEnd: side && view ? +(side.b - view.b).toFixed(2) : null,
        add: [...editor.querySelectorAll(".tn-grow")].map(el => ({cls: el.className, ...r(el)}))};
      out.active = r(table?.querySelector("td.active"));
      out.draft = !!editor.querySelector(".tn-cell-input");
    }
    return out;
  }
  return {state};
})();
