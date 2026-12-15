// Lassú csoportos húzás egyszerűsítése (docs/csoport-huzasa-plan.md, 2026-12-15). Ha egy nagy csoport húzása nem éri el a
// ~30 képkocka/mp-et, a csoport bélyegképszerű rajza (dobozfelület, szövegsávok, vonalak) egyetlen vászonra kerül, és csak
// azt tolja a grafikus kártya; az eredeti elemek a húzás végéig rejtve maradnak. A csoportból kilógó vonalak egyenesek.

// Mikor lassú a húzás: az utolsó `count` mozduló képkocka átlaga a határ fölött van. Az indulás első képkockái (egyszeri
// munka) és a háttérbe tett lap szünetei nem számítanak.
export function dragPace({limit = 36, count = 5, skip = 2} = {}) {
  const times = [];
  let seen = 0;
  return interval => {
    if (!(interval > 0) || interval > 1500 || ++seen <= skip) return false;
    times.push(interval);
    if (times.length > count) times.shift();
    return times.length === count && times.reduce((sum, value) => sum + value, 0) / count > limit;
  };
}

// A kirajzolt terület (munkalap-koordináta): a csoport befoglalója, a látható terület köré oldalanként egy képernyőnyire
// vágva; a vászon felbontása legfeljebb `most` képpont oldalanként. null: nincs mit rajzolni.
export function ghostFrame(bounds, visible, scale, most = 4096) {
  const width = visible[2] - visible[0], height = visible[3] - visible[1];
  const left = Math.max(bounds[0], visible[0] - width), top = Math.max(bounds[1], visible[1] - height);
  const right = Math.min(bounds[2], visible[2] + width), bottom = Math.min(bounds[3], visible[3] + height);
  if (!(right > left && bottom > top)) return null;
  const ratio = Math.min(scale, most / (right - left), most / (bottom - top));
  return {left, top, ratio, width: Math.max(1, Math.ceil((right - left) * ratio)), height: Math.max(1, Math.ceil((bottom - top) * ratio))};
}

function shapePath(element) {
  const number = name => Number(element.getAttribute(name)) || 0, path = new Path2D();
  if (element.localName === "rect") {
    const radius = Math.min(number("rx") || number("ry"), number("width") / 2, number("height") / 2);
    if (radius && path.roundRect) path.roundRect(number("x"), number("y"), number("width"), number("height"), radius);
    else path.rect(number("x"), number("y"), number("width"), number("height"));
  } else if (element.localName === "ellipse" || element.localName === "circle") {
    path.ellipse(number("cx"), number("cy"), number("rx") || number("r"), number("ry") || number("r"), 0, 0, Math.PI * 2);
  } else if (element.localName === "polygon") {
    const points = (element.getAttribute("points") ?? "").trim().split(/[\s,]+/).map(Number);
    for (let i = 0; i + 1 < points.length; i += 2) path.lineTo(points[i], points[i + 1]);
    path.closePath();
  } else return new Path2D(element.getAttribute("d") ?? "");
  return path;
}

// Vásznon használható szín: a változó és a színátmenet helyett a számított, illetve a tartalék szín.
function flatColor(element, name, fallback) {
  let value = element.getAttribute(name) ?? "";
  if (!/^(#|rgb|hsl)/.test(value)) value = getComputedStyle(element)[name] ?? "";
  return !value || value === "none" || value.startsWith("url") ? fallback : value;
}

// `host`: a rajzoló gyökere; `boxes`: {group: g[data-node], x, y} a rétegsorrendben; `wires`: a belső vonalak g.wire elemei;
// `loose`: {from, to, fromMoves, toMoves, color} a csoportból kilógó vonalak; `bounds`: a csoport befoglalója.
const mostLines = 120;
export function dragGhost(host, {boxes, wires, loose, bounds, view, center, size, outline}) {
  const visible = [-view.x / view.k - center[0], -view.y / view.k - center[1], (size.width - view.x) / view.k - center[0], (size.height - view.y) / view.k - center[1]];
  const frame = ghostFrame(bounds, visible, view.k);
  const root = document.createElement("div");
  root.className = "drag-ghost";
  root.setAttribute("aria-hidden", "true");
  // A kilógó vonalak: 1 képpont széles csíkok, amelyeket a grafikus kártya nyújt és forgat (egy képernyőnyi vászon
  // képkockánkénti újrafestése Safariban ~5 ms volt). Nagyon sok kilógó vonalból csak az első `mostLines` látszik.
  const lines = loose.slice(0, mostLines).map(line => {
    const bar = document.createElement("i");
    bar.style.background = line.color;
    root.append(bar);
    return {...line, bar};
  });
  const sheet = document.createElement("canvas");
  if (frame) {
    sheet.width = frame.width; sheet.height = frame.height; sheet.className = "drag-ghost-sheet"; root.append(sheet);
    const pen = sheet.getContext("2d"), r = frame.ratio;
    const world = (x = 0, y = 0) => pen.setTransform(r, 0, 0, r, (x - frame.left) * r, (y - frame.top) * r);
    world();
    pen.lineCap = pen.lineJoin = "round";
    for (const wire of wires) {
      const line = wire.querySelector(".wire-line");
      if (!line?.getAttribute("d")) continue;
      pen.strokeStyle = flatColor(line, "stroke", flatColor(line, "fill", "#888"));
      pen.lineWidth = Math.max(1 / r, Number(line.getAttribute("stroke-width")) || 2);
      pen.stroke(new Path2D(line.getAttribute("d")));
    }
    for (const {group, x, y} of boxes) {
      const surface = group.querySelector(".node-surface, .junction-surface");
      world(x, y);
      if (surface) {
        const path = shapePath(surface);
        pen.globalAlpha = 1;
        pen.fillStyle = flatColor(surface, "fill", "#8886");
        pen.fill(path);
        pen.strokeStyle = outline; pen.lineWidth = 1.5 / r; pen.stroke(path);
      }
      for (const bars of group.querySelectorAll(".node-text-bars")) {
        pen.fillStyle = flatColor(bars, "fill", "#888");
        pen.globalAlpha = Number(bars.getAttribute("fill-opacity")) || .4;
        pen.fill(new Path2D(bars.getAttribute("d") ?? ""));
      }
      pen.globalAlpha = 1;
    }
  }
  host.append(root);
  return {
    root,
    place(dx, dy, now) {
      const k = now.k;
      if (frame) sheet.style.transform = "matrix(" + [k / frame.ratio, 0, 0, k / frame.ratio,
        k * (frame.left + dx + center[0]) + now.x, k * (frame.top + dy + center[1]) + now.y].join(",") + ")";
      for (const {from, to, fromMoves, toMoves, bar} of lines) {
        const x = k * (from.x + (fromMoves ? dx : 0) + center[0]) + now.x, y = k * (from.y + (fromMoves ? dy : 0) + center[1]) + now.y;
        const w = k * (to.x + (toMoves ? dx : 0) + center[0]) + now.x - x, h = k * (to.y + (toMoves ? dy : 0) + center[1]) + now.y - y;
        bar.style.transform = "translate(" + x + "px," + y + "px) rotate(" + Math.atan2(h, w) + "rad) scaleX(" + Math.hypot(w, h) + ")";
      }
    },
    end() { root.remove(); },
  };
}
