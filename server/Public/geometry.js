// A sorrend a formaválasztóé (négyesével egy sor): szögletesek, kerekek, ferde oldalúak, sokszögek.
export const shapes = {
  rounded: "Lekerekített",
  chamfered: "Letört sarkú",
  cutCorner: "Levágott sarkú",
  rectangle: "Téglalap",
  capsule: "Kapszula",
  capsuleLeft: "Csak bal oldalt kerek",
  capsuleRight: "Csak jobb oldalt kerek",
  ellipse: "Ellipszis",
  trapezoid: "Trapéz",
  invertedTrapezoid: "Fordított trapéz",
  parallelogram: "Paralelogramma",
  diamond: "Rombusz",
  triangle: "Háromszög",
  invertedTriangle: "Fordított háromszög",
  pentagon: "Ötszög",
  hexagon: "Hatszög",
};

// A paralelogramma bal felső és jobb alsó sarkának helye a fél szélesség arányában (Rendering.swift parallelogramCorner);
// az átméretező fogó is itt áll (editor.js nodeHandles).
export const parallelogramCorner = .775;
// Clockwise vertices in a box with half-width and half-height of one.
const polygons = {
  diamond: [[0,-1], [1,0], [0,1], [-1,0]],
  triangle: [[0,-1], [1,1], [-1,1]],
  pentagon: [[0,-1], [1,-.24], [.62,1], [-.62,1], [-1,-.24]],
  hexagon: [[-.5,-1], [.5,-1], [1,0], [.5,1], [-.5,1], [-1,0]],
  parallelogram: [[-parallelogramCorner,-1], [1,-1], [parallelogramCorner,1], [-1,1]],
  trapezoid: [[-.62,-1], [.62,-1], [1,1], [-1,1]],
  invertedTrapezoid: [[-1,-1], [1,-1], [.62,1], [-.62,1]],
  invertedTriangle: [[-1,-1], [1,-1], [0,1]],
};
// A letört sarkú formák sarka mindig 45°-os, ezért a csúcsok a doboz méretétől függenek (Rendering.swift cornerCut):
// `chamfered`: mind a négy sarok, kis letöréssel; `cutCorner`: csak a jobb alsó, jelentősen.
// A `cutCorner` letörése a szélességből jön (a magasság csak felső korlát): függőleges nyújtáskor nem nő.
export function cornerCut(shape, x, y) {
  return shape === "chamfered" ? Math.min(20, .35 * Math.min(x, y)) : Math.min(y, .15 * x);
}
// Félkapszula (`capsuleLeft` / `capsuleRight`): az egyik oldala félkör (sugara a magasság fele; keskeny dobozon fél
// ellipszis, legfeljebb a teljes szélességig), a másik egyenes. Sokszögként, a görbület méretéhez igazított lépésekkel
// (Rendering.swift halfCapsuleVertices párja).
export function halfCapsuleVertices(x, y, left) {
  const rx = Math.min(y, 2 * x), steps = Math.max(12, Math.min(48, Math.ceil(rx / 3))), points = [];
  const cx = left ? -x + rx : x - rx;
  if (left) points.push([x, -y], [x, y]); else points.push([-x, -y]);
  for (let i = 0; i <= steps; i++) {
    const angle = (left ? Math.PI / 2 : -Math.PI / 2) + i * Math.PI / steps;
    points.push([cx + rx * Math.cos(angle), y * Math.sin(angle)]);
  }
  if (!left) points.push([-x, y]);
  return points.filter(([px, py], i) => { const [qx, qy] = points[(i + 1) % points.length]; return Math.hypot(px - qx, py - qy) > 1e-6; });
}
// A kapszula félköreinek sugara (a rövidebb oldal fele).
export const capsuleRadius = (x, y) => Math.min(x, y);
// A kapszula körvonala sokszögként (ahol sokszög kell: szabadkézi rajz, konténer); `steps` szakasz félkörönként.
export function capsuleVertices(x, y, steps = 12) {
  const r = Math.min(x, y), a = x - r, b = y - r, points = [];
  for (let i = 0; i <= 2 * steps; i++) {
    const angle = -Math.PI / 2 + i * Math.PI / steps, side = i <= steps ? 1 : -1;
    // Fekvő: jobb és bal félkör; álló: alsó és felső (a szög negyeddel elforgatva).
    if (a >= b) { if (i === steps) { points.push([a + r * Math.cos(angle), r * Math.sin(angle)], [-a + r * Math.cos(angle), r * Math.sin(angle)]); continue; }
      points.push([side * a + r * Math.cos(angle), r * Math.sin(angle)]); }
    else { const turned = angle + Math.PI / 2;
      if (i === steps) { points.push([r * Math.cos(turned), b + r * Math.sin(turned)], [r * Math.cos(turned), -b + r * Math.sin(turned)]); continue; }
      points.push([r * Math.cos(turned), side * b + r * Math.sin(turned)]); }
  }
  // Kör (a = b = 0) esetén a félkörök végpontjai egybeesnek: az ismétlődő csúcs kimarad.
  return points.filter(([px, py], i) => { const [qx, qy] = points[(i + 1) % points.length]; return Math.hypot(px - qx, py - qy) > 1e-9; });
}

// The viewer receives resolved geometry from the server. The editor supplies its reactive theme.
let currentGraphics = () => ({});
// A téma alapértelmezett betűtípusai (Theme.swift defaultFonts).
const defaultFonts = ["system-ui, sans-serif", "Georgia, 'Times New Roman', serif", "'Chalkboard SE', 'Comic Sans MS', cursive"];
export function useWorksheetGeometry(readGraphics) { currentGraphics = readGraphics; }
export function displayShape(shape) { return shape === "rounded" ? currentGraphics().box ?? shape : shape; }
function verticesFor(shape) {
  const graphics = currentGraphics();
  return graphics.box === shape && graphics.contour
    ? graphics.contour.map(({x,y}) => [x,y]) : polygons[shape];
}
export function polygonVertices(shape, halfWidth, halfHeight) {
  shape = displayShape(shape);
  const chamfer = currentGraphics().boxChamfer;
  if (shape === "rounded" && chamfer > 0) {
    const x = halfWidth, y = halfHeight, cut = Math.min(x, y, chamfer);
    return [[-x+cut,-y], [x-cut,-y], [x,-y+cut], [x,y-cut], [x-cut,y], [-x+cut,y], [-x,y-cut], [-x,-y+cut]];
  }
  if (shape === "chamfered") {
    const x = halfWidth, y = halfHeight, cut = cornerCut(shape, x, y);
    return [[-x+cut,-y], [x-cut,-y], [x,-y+cut], [x,y-cut], [x-cut,y], [-x+cut,y], [-x,y-cut], [-x,-y+cut]];
  }
  if (shape === "cutCorner") {
    const x = halfWidth, y = halfHeight, cut = cornerCut(shape, x, y);
    return [[-x,-y], [x,-y], [x,y-cut], [x-cut,y], [-x,y]];
  }
  if (shape === "capsuleLeft" || shape === "capsuleRight") return halfCapsuleVertices(halfWidth, halfHeight, shape === "capsuleLeft");
  if (Object.hasOwn(polygons, shape)) return verticesFor(shape).map(([x, y]) => [x * halfWidth, y * halfHeight]);
}

const labelRatios = {
  diamond: [.50, .47, .45],
  ellipse: [.72, .72, .70],
  triangle: [.42, .42, .38],
  pentagon: [.58, .58, .60],
  hexagon: [.68, .76, .65],
  parallelogram: [.80, .75, .78],
  chamfered: [.90, .90, .90],
  cutCorner: [.80, .86, .80],
  trapezoid: [.62, .80, .60],
  invertedTrapezoid: [.62, .80, .60],
  invertedTriangle: [.42, .42, .38],
  capsule: [.80, .88, .80],
  capsuleLeft: [.86, .90, .86],
  capsuleRight: [.86, .90, .86],
};
export const shapeLabelRatios = shape => labelRatios[displayShape(shape)] ?? [.94, .94, .94];
// Téglalap alakú dobozon (lekerekített, téglalap) a szöveg margója a doboz méretével arányos: két oldalt a szélesség,
// fent és lent a magasság 8%-a (2026-12-16; Rendering.swift boxLabelMargin). Kivétel a struktúra-konténer (`list`,
// `structure`): a magas konténer arányos felső margója a címét a tartalmára tolná, ott a margó marad fix.
export const labelMarginRatio = .08;
export const containerLabelMargin = node => (node.alignment ?? "center") === "center" ? 12 : 10;
export const boxLabelMargin = node => {
  if (node.list == null && !node.structure) return {x: node.width * labelMarginRatio, y: node.height * labelMarginRatio};
  const margin = containerLabelMargin(node);
  return {x: margin, y: margin};
};
// A doboz szövegének területe (címketerület): téglalapon oldalanként `boxLabelMargin`, más formán a forma aránya,
// oldalanként 8 / 6 egység margóval. Keret nélküli dobozon
// (`backgroundMode: "free"`: se keret, se háttér) a forma nem számít, a szöveg a dobozt oldalanként 12 egységnyi
// margóval tölti ki (Rendering.swift labelArea párja). Túl alacsony dobozon a fenti és lenti margó annyival kisebb, hogy
// egy sor még kiférjen – különben a szöveg eltűnne.
export const freeLabelPadding = 12;
const freePaddingY = node => Math.min(freeLabelPadding, Math.max(1, (node.height - (node.fitText ? 12 : Math.round(node.fontSize ?? 16) * 1.25)) / 2));
// Félkapszula: az egyenes oldalon a szöveg ugyanolyan messze van a doboz szélétől, mint fent és lent; a kerek oldalon a
// forma aránya szerint. A címketerület közepe ezért eltolódik a doboz közepétől (`x`).
const isHalfCapsule = shape => shape === "capsuleLeft" || shape === "capsuleRight";
const halfCapsuleInsets = (width, height) => ({round: width * .07 + 8, straight: height * .05 + 6});
// A labelArea fordítottja: mekkora doboz kell, hogy a szöveg területe legalább ekkora legyen (editor.js: új doboz növekedése).
export function boxSizeForLabel(node, width, height) {
  if (node.backgroundMode === "free") return {width: width + 2 * freeLabelPadding, height: height + 2 * freeLabelPadding};
  if (!labelRatios[displayShape(node.shape)]) return {width: width / (1 - 2 * labelMarginRatio), height: height / (1 - 2 * labelMarginRatio)};
  const [widthRatio, heightRatio] = shapeLabelRatios(node.shape);
  if (isHalfCapsule(displayShape(node.shape))) return {width: (width + 14 + node.height * .05) / .93, height: (height + 12) / heightRatio};
  return {width: (width + 16) / widthRatio, height: (height + 12) / heightRatio};
}
// `x`: a terület közepének eltolása a doboz közepétől.
export function labelArea(node) {
  if (node.backgroundMode === "free") return {width: Math.max(12, node.width - 2 * freeLabelPadding), height: node.height - 2 * freePaddingY(node), x: 0};
  if (!labelRatios[displayShape(node.shape)]) {
    const margin = boxLabelMargin(node);
    return {width: Math.max(12, node.width - 2 * margin.x), height: node.height - 2 * margin.y, x: 0};
  }
  const [widthRatio, heightRatio] = shapeLabelRatios(node.shape);
  const shape = displayShape(node.shape), height = node.height * heightRatio - 12;
  if (isHalfCapsule(shape)) {
    const {round, straight} = halfCapsuleInsets(node.width, node.height), shift = (round - straight) / 2;
    return {width: Math.max(12, node.width - round - straight), height, x: shape === "capsuleLeft" ? shift : -shift};
  }
  return {width: Math.max(12, node.width * widthRatio - 16), height, x: 0};
}

// Keret nélküli, a dobozhoz illesztett szöveg (`fitText`): a méretet és a helyet nem a sormagasság (1,25 em), hanem a
// betűk látható része adja, így a szöveg a dobozt valóban kitölti (pl. egy „A” 12 egységre a doboz szélétől).
export const inkFitted = node => !!node.fitText && node.backgroundMode === "free";
// A sor betűinek becsült látható kiterjedése em-ben az alapvonaltól: `top` fölötte, `bottom` alatta (Rendering.swift
// inkExtent párja; pontosan egyezniük kell). Ékezetes nagybetű 0,95; kisbetű ékezet és szár nélkül 0,53; pont, vessző,
// aláhúzás 0,15; nagybetű és számjegy 0,71 (a rendszerbetű nagybetű-magassága); más (szár, ékezet, jel) 0,76. Lelógó szár
// (g j p q y Q , ;) 0,22. A kerek betű (O, C, S, a, o …) a nagybetű-, illetve x-magasság fölé és az alapvonal alá
// kissé túlnyúlik (`roundOver`, 0,02): enélkül az „O” alja kilógott a dobozból, szerkesztéskor levágódott.
const roundOver = 0.02;
const roundTop = "OQCGS0368acegos", roundBottom = "OÓÖŐQCGSUÚÜŰJ035689abcdeoóöősuúüű";
function inkExtent(text) {
  let top = 0, bottom = 0;
  for (const letter of text) {
    if (/\s/.test(letter)) continue;
    const high = ("ÁÉÍÓÖŐÚÜŰ".includes(letter) ? 0.95 : "acemnorsuvwxz".includes(letter) ? 0.53 : ".,_".includes(letter) ? 0.15
      : /[A-Z0-9]/.test(letter) ? 0.71 : 0.76) + (roundTop.includes(letter) ? roundOver : 0);
    if (high > top) top = high;
    const low = "gjpqyQ,;".includes(letter) ? 0.22 : roundBottom.includes(letter) ? roundOver : 0;
    if (low > bottom) bottom = low;
  }
  return {top, bottom};
}
// A sorok látható részének kezdete (`from`) és vége (`to`) az első sor tetejétől; `advance(sor)`: a sor teljes
// magassága a következő sorig. Csak a nem üres sorok számítanak. Nincs látható sor: null.
function inkSpan(items, advance) {
  let first = -1, last = -1;
  items.forEach((item, index) => { if (/\S/.test(item.text)) { if (first < 0) first = index; last = index; } });
  if (first < 0) return null;
  let before = 0, from = 0;
  for (let index = 0; index < last; index++) {
    if (index === first) from = before;
    before += advance(items[index]);
  }
  if (first === last) from = before;
  const head = inkExtent(items[first].text), tail = inkExtent(items[last].text);
  const start = from + (items[first].gap ?? 0) + items[first].size * (0.955 - head.top);
  const end = before + (items[last].gap ?? 0) + items[last].size * (0.955 + tail.bottom);
  return {from: start, to: end, height: end - start};
}

export function automaticBorder(fill) {
  return "#" + [1, 3, 5].map(i => Math.floor(parseInt(fill.slice(i, i+2), 16)*2/3).toString(16).padStart(2,"0")).join("");
}

export const paper = "#f5f8fc";
export const defaultGridSpacing = 32;

export function automaticGridColor(background) {
  const rgb = [1, 3, 5].map(i => parseInt(background.slice(i, i + 2), 16));
  const darker = rgb.map(channel => Math.round(channel / 2));
  const lighter = rgb.map(channel => Math.round((channel + 255) / 2));
  const luminance = color => color.reduce((sum, channel, index) => {
    const srgb = channel / 255;
    const linear = srgb <= .04045 ? srgb / 12.92 : ((srgb + .055) / 1.055) ** 2.4;
    return sum + linear * [.2126, .7152, .0722][index];
  }, 0);
  const base = luminance(rgb) + .05;
  const best = base / (luminance(darker) + .05) >= (luminance(lighter) + .05) / base ? darker : lighter;
  return "#" + best.map(channel => channel.toString(16).padStart(2, "0")).join("");
}

export const cableColor = "#526982";
export const limit = (value, min, max) => Math.min(max, Math.max(min, value));

export function shapeGeometry(shape, width, height, padding = 0) {
  shape = displayShape(shape);
  const x = width / 2 + padding, y = height / 2 + padding;
  if (shape === "ellipse") return ["ellipse", {rx: x, ry: y}];
  const vertices = polygonVertices(shape, x, y);
  if (vertices) return ["polygon", {points: vertices.map(vertex => vertex.join(",")).join(" ")}];
  return ["rect", {x: -x, y: -y, width: 2*x, height: 2*y,
    rx: shape === "capsule" ? capsuleRadius(x, y) : shape === "rounded" ? (currentGraphics().boxRadius ?? 12) + padding : 0}];
}

export function selectionOutline(shape, width, height) {
  const padding = 10;
  const vertices = polygonVertices(shape, width / 2, height / 2);
  if (!vertices) return shapeGeometry(shape, width, height, padding);

  // Uniform scaling preserves the angles. The closest edge sets the minimum gap.
  const nearestEdge = Math.min(...vertices.map(([x, y], index) => {
    const [nextX, nextY] = vertices[(index + 1) % vertices.length];
    return Math.abs(x * nextY - y * nextX) / Math.hypot(nextX - x, nextY - y);
  }));
  const scale = 1 + padding / nearestEdge;
  return shapeGeometry(shape, width * scale, height * scale);
}

export function shapeDistance(node, point, padding = 0) {
  const w = node.width / 2 + padding, h = node.height / 2 + padding;
  const dx = point.x - node.position.x, dy = point.y - node.position.y;
  const x = dx / w, y = dy / h;
  const shape = node.type === "junction" ? currentGraphics().junction ?? "ellipse" : displayShape(node.shape);
  if (shape === "ellipse") return Math.hypot(x, y);
  const vertices = polygonVertices(shape, w, h);
  if (vertices) {
    // Each edge gives a linear distance from the center, normalized to one at the edge.
    return Math.max(...vertices.map(([ax, ay], i) => {
      const [bx, by] = vertices[(i + 1) % vertices.length];
      return (dx * (by - ay) - dy * (bx - ax)) / (ax * by - ay * bx);
    }));
  }
  if (shape === "capsule") {
    // A középpontból induló sugár és a körvonal metszése: az egyenes szakaszon a téglalapé, a végeken a félköré.
    const along = w >= h ? Math.abs(dx) : Math.abs(dy), across = w >= h ? Math.abs(dy) : Math.abs(dx);
    const r = Math.min(w, h), a = Math.max(w, h) - r, d2 = along * along + across * across;
    if (!d2) return 0;
    if (across * a >= along * r) return across / r;
    return d2 / (along * a + Math.sqrt(Math.max(0, along * along * a * a - d2 * (a * a - r * r))));
  }
  return Math.max(Math.abs(x), Math.abs(y));
}

export function borderPoint(node, toward) {
  const ratio = shapeDistance(node, toward);
  if (!ratio) return node.position;
  return {
    x: node.position.x + (toward.x - node.position.x) / ratio,
    y: node.position.y + (toward.y - node.position.y) / ratio,
  };
}

// A választható vonaltípusok (a sorrend a választóké is; a Circuit az utolsó).
export const lineTypes = {straight: "Egyenes", sCurve: "S-forma", arc: "Íves", rope: "Kötél", zigzag: "Villám", wavy: "Hullámos", lightning: "Zigzag", circuit: "Circuit"};
// Az automatikusan vezetett (töréspontos) vonaltípus: a Circuit (DrawingModel.swift ConnectionType.isRouted).
export const isRoutedType = type => type === "circuit";
export const lineAppearances = {plain: "Sima", dashed: "Szaggatott", dotted: "Pontozott"};
export const maximumLineWidth = 32;

// Vonalméret: minden vonalnak három mérete van (1 vékony – alapértelmezett, 2 közepes, 3 vastag). A vastagság a méret
// alapvastagsága szorozva a téma vonaltípusonkénti szorzójával (graphics.lineScale: vonaltípus neve → szorzó, híján 1);
// a vastag megjelenés mindig kétszeres (Model.swift Connection.scaledWidth; egyezniük kell). A régi egyedi vastagság
// (`width`) a legközelebbi méretre vált.
export const lineBaseWidths = [2, 5, 10.5];
export function lineSize(edge) {
  const size = edge.size ?? (edge.width == null || edge.width <= 3.5 ? 1 : edge.width <= 7.5 ? 2 : 3);
  return Math.min(3, Math.max(1, Math.round(size) || 1));
}
export function edgePaint(edge) {
  // A „vastag” megjelenés megszűnt (2026-12-10): a régi érték sima vonalként rajzolódik (a szerver beolvasáskor átírja).
  const appearance = edge.appearance === "thick" ? "plain" : edge.appearance ?? "plain";
  const color = edge.color ?? cableColor;
  // A téma szorzója vonaltípusonként egy szám, vagy megjelenésenként külön szám (Theme.swift LineScale).
  const scale = currentGraphics().lineScale?.[edge.type ?? "straight"] ?? 1;
  const width = Math.min(maximumLineWidth, lineBaseWidths[lineSize(edge) - 1]
    * (typeof scale === "number" ? scale : scale[appearance] ?? 1));
  const lineWidth = Math.min(maximumLineWidth, width * (appearance === "dotted" ? 2 : 1));
  const dash = appearance === "dashed" ? `${width * 3.5} ${width * 2.5}`
    : appearance === "dotted" ? `0 ${width * 8}` : undefined;
  return {color, width, lineWidth, dash,
    // A felirat a vonal saját vastagságával nő (a pontozott kétszerese nélkül), korláttal (Rendering.swift; egyezniük kell).
    labelSize: Math.min(22, 12 + width),
    labelWeight: 400,
    // Lekerekített vég (a nyílhegy alatti vég nem látszik); a szaggatott mintája szögletes marad.
    linecap: appearance === "dashed" ? "butt" : "round",
    startArrow: edge.startArrow ?? false, endArrow: edge.endArrow ?? true};
}


// Horgonyos vonalvég (élő .web doboz egy eleme, docs/web-elo-ablak-plan.md 5.5): a doboz helyett egy ál-doboz, a horgony
// téglalapja (`rect`: {x, y, width, height} a munkalap koordinátáiban, bal felső sarokkal). A dobozból kilógó rész
// levágva; ha a horgony teljesen kívül esik (kigörgetett elem), a doboz szélének hozzá legközelebbi pontja.
// A Rendering.swift anchorBox párja.
export function anchorBox(node, rect) {
  if (!node || !rect || ![rect.x, rect.y, rect.width, rect.height].every(Number.isFinite)) return node;
  const left = node.position.x - node.width / 2, top = node.position.y - node.height / 2;
  const clamp = (value, low, high) => Math.min(Math.max(value, low), high);
  const x0 = clamp(rect.x, left, left + node.width), x1 = clamp(rect.x + rect.width, left, left + node.width);
  const y0 = clamp(rect.y, top, top + node.height), y1 = clamp(rect.y + rect.height, top, top + node.height);
  return {id: node.id, type: "box", shape: "rectangle", position: {x: (x0 + x1) / 2, y: (y0 + y1) / 2},
    width: Math.max(1, x1 - x0), height: Math.max(1, y1 - y0)};
}

// Szabad helyre (SHIFT + elengedés) kötött vég: egy pontnyi ál-doboz a dobozon belül, `at`: [x, y] arány a doboz
// méretéhez (0–1, a bal felső saroktól). A Rendering.swift `anchorBox(node, ratios: [x, y, 0, 0])` párja.
export function placedBox(node, at) {
  if (!node || !Array.isArray(at) || at.length !== 2) return node;
  return anchorBox(node, {x: node.position.x - node.width / 2 + at[0] * node.width, y: node.position.y - node.height / 2 + at[1] * node.height, width: 0, height: 0});
}

// Horgonyos vég (élő / passzív .web oldaleleme): ál-doboz a horgony téglalapjából; `at` mellett (nagy elem, a mutató
// helye az elemen belül) a pont a **teljes** elem téglalapjában számít, és csak ezután szorul a dobozra. A szerkesztő
// az arányt a teljes elemhez méri (editor.js placeWithinPicked); ha a dobozra vágott téglalapban számolna, a dobozból
// kilógó (görgetett, széles) elemen a vég messze kerülne a mutatótól (2026-12-09). Rendering.swift `place` a párja.
export function anchoredBox(node, rect, at) {
  if (!node || !rect || ![rect.x, rect.y, rect.width, rect.height].every(Number.isFinite)) return node;
  if (!Array.isArray(at) || at.length !== 2) return anchorBox(node, rect);
  return anchorBox(node, {x: rect.x + at[0] * rect.width, y: rect.y + at[1] * rect.height, width: 0, height: 0});
}

export function edgeEndpoint(edge, end) {
  return end === "source" ? {node: edge.source, point: edge.sourcePoint, ...(edge.sourceAnchor ? {anchor: edge.sourceAnchor} : {}),
    ...(edge.sourceAt ? {at: edge.sourceAt} : {})} : edge.target;
}

function route(type, source, target) {
  const dx = target.x - source.x, dy = target.y - source.y;
  const length = Math.hypot(dx, dy);
  const x = (source.x + target.x) / 2, y = (source.y + target.y) / 2;
  switch (type) {
    case "sCurve":
      if (dx && dy) return {command: "C", points: Math.abs(dx) >= Math.abs(dy)
        ? [{x, y: source.y}, {x, y: target.y}]
        : [{x: source.x, y}, {x: target.x, y}]};
      break;
    // A zigzag és a hullámvonal mindkét végén 50 egységnyi egyenes (a nyílhegy a vonal irányába mutat; rövid vonalon
    // legfeljebb a hossz negyede): a törések a kettő között vannak, előttük és utánuk egy-egy pont a vonalon
    // (Rendering.swift edgeRoute párja).
    // Zigzag: a törések száma a távolsággal arányos (kb. 38 egységenként egy), minden törés (a csúcsszög) 108°-os, a
    // kitérés kb. 14 egység; a lépés a hosszhoz igazodik, a kitérés vele együtt. Az első és az utolsó törés fél lépésre
    // van az egyenes végektől, így a szakaszok ott is ugyanolyan meredekek.
    case "lightning":
      if (length) {
        const lead = Math.min(50, length / 4) / length, inner = length * (1 - 2 * lead);
        const half = Math.tan(54 * Math.PI / 180), nominal = 2 * 14 * half;
        const count = Math.max(2, Math.min(300, Math.round(inner / nominal))), step = inner / count;
        const offset = step / (2 * half) / length, on = along => ({x: source.x + dx * along, y: source.y + dy * along});
        return {command: "L", points: [on(lead), ...Array.from({length: count}, (_, i) => {
          const along = lead + (1 - 2 * lead) * (i + .5) / count, across = i % 2 ? -offset : offset;
          return {x: source.x + dx * along + dy * across, y: source.y + dy * along - dx * across};
        }), on(1 - lead)]};
      }
      break;
    case "wavy":
      // Hullámvonal: a hullámok száma a távolságtól függ (kb. 44 egységenként egy teljes hullám, rövid vonalon egyetlen
      // hullám). A pontok a hullámhegyek és -völgyek; a rajz a sarkokat mindig lekerekíti (edgeGeometry), ettől lesz
      // hullám a tört vonalból. Rendering.swift edgeRoute a párja (egyezniük kell).
      if (length) {
        const lead = Math.min(50, length / 4) / length, inner = length * (1 - 2 * lead);
        const count = Math.max(2, Math.min(80, Math.round(inner / 22))), step = inner / (count + 1);
        const offset = Math.min(14, step * .68) / length, on = along => ({x: source.x + dx * along, y: source.y + dy * along});
        return {command: "L", points: [on(lead), ...Array.from({length: count}, (_, i) => {
          const along = lead + (1 - 2 * lead) * (i + 1) / (count + 1), across = i % 2 ? -offset : offset;
          return {x: source.x + dx * along + dy * across, y: source.y + dy * along - dx * across};
        }), on(1 - lead)]};
      }
      break;
    case "zigzag":
      if (length) {
        const offset = .028;
        return {command: "L", points: [
          {x: source.x + dx * .515 - dy * offset, y: source.y + dy * .515 + dx * offset},
          {x: source.x + dx * .485 + dy * offset, y: source.y + dy * .485 - dx * offset},
        ]};
      }
      break;
    case "arc":
      if (length) {
        const rise = Math.min(110, length * .28);
        return {command: "Q", points: [{x: dx ? x : x + rise, y: y - rise}]};
      }
      break;
    case "rope":
      if (dx) return {command: "Q", points: [{x, y: y + Math.min(330, length * .85)}]};
      break;
  }
  return {command: "L", points: []};
}

function arcControl(from, to, rise) {
  return {x: (from.x + to.x) / 2 + (to.y - from.y) * rise * 2,
    y: (from.y + to.y) / 2 - (to.x - from.x) * rise * 2};
}

// `wide`: igaz (24-es sugár), hamis (5-ös), vagy szám: a lekerekítés legnagyobb sugara.
function roundedCorners(start, bends, end, wide) {
  const vertices = [start, ...bends, end];
  const cap = typeof wide === "number" ? wide : wide ? 24 : 5;
  return bends.map((corner, i) => {
    const neighbors = [vertices[i], vertices[i + 2]];
    const distances = neighbors.map(point => Math.hypot(point.x - corner.x, point.y - corner.y));
    const trim = Math.min(cap, Math.min(...distances) * (wide ? .45 : .22));
    const edges = neighbors.map((point, index) => {
      const fraction = distances[index] ? trim / distances[index] : 0;
      return {x: corner.x + (point.x - corner.x) * fraction, y: corner.y + (point.y - corner.y) * fraction};
    });
    return [edges[0], corner, edges[1]];
  });
}

// A Circuit vonal derékszögű váza (docs/kliens-vezetes-circuit-plan.md). Az út: a forrásvég, a tárolt töréspontok (`via`),
// a célvég. A rajzoló nem keres utat: azt rajzolja, ami a listában van, és csak a két végét igazítja a dobozokhoz.
// Rendering.swift / OrthoLine.swift orthoRoute a párja (egyezniük kell).
// A vég doboza: közép és fél méretek; szabad vég és csomópont nulla méretű.
// A Circuit vonal vázának kettévágása a `point` pontban (csomópont beszúrása): a rajzolt út (`from`, töréspontok, `to`)
// legközelebbi szakaszára vetített pont (`at`), és a két fél töréspontjai (`head`: a forrástól a pontig, `tail`: onnan
// a célig) – így a két fél pontosan az eddigi úton fut. `hops`: a vonal hídjai a két fél szerint szétosztva.
export function splitOrthoPath(route, point, hops = []) {
  const full = [route.from, ...route.points, route.to];
  let best = Infinity, k = 0, at = full[0];
  for (let i = 0; i + 1 < full.length; i++) {
    const a = full[i], b = full[i + 1], dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy;
    const t = length ? Math.max(0, Math.min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / length)) : 0;
    const p = {x: a.x + t * dx, y: a.y + t * dy}, d = Math.hypot(point.x - p.x, point.y - p.y);
    if (d < best) { best = d; k = i; at = p; }
  }
  // A hidak helye a szakasz sorszáma és a szakaszon mért távolság szerint.
  const place = p => {
    for (let i = 0; i + 1 < full.length; i++) {
      const a = full[i], b = full[i + 1];
      if (Math.min(a.x, b.x) - .01 <= p.x && p.x <= Math.max(a.x, b.x) + .01 && Math.min(a.y, b.y) - .01 <= p.y && p.y <= Math.max(a.y, b.y) + .01)
        return i < k || (i === k && Math.hypot(p.x - a.x, p.y - a.y) < Math.hypot(at.x - a.x, at.y - a.y)) ? "head" : "tail";
    }
    return null;
  };
  const split = {at, head: full.slice(1, k + 1), tail: full.slice(k + 1, -1), headHops: [], tailHops: []};
  for (const hop of hops) { const side = place({x: hop[0], y: hop[1]}); if (side) split[side + "Hops"].push(hop); }
  return split;
}
export function orthoBox(node, point) {
  if (!node) return {x: point.x, y: point.y, w: 0, h: 0};
  const dot = node.type === "junction";
  return {x: node.position.x, y: node.position.y, w: dot ? 0 : node.width / 2, h: dot ? 0 : node.height / 2};
}
// Túl közeli dobozok (2026-12-14): ha a két vég doboza (csomópont és belső helyre kötött vég: pont) között egyik tengely
// mentén sincs `circuitClose`-nál nagyobb rés, a Circuit vonal egyenes, mint az egymásba ágyazott dobozok között – a
// derékszögű váz a szűk résben (a végek egyenes kilépése nem fér el) hurkot vetett. Átfedő dobozokra is igaz. Párja:
// route-core.js tooClose, OrthoLine.swift circuitTooClose (egyezniük kell).
export const circuitClose = 40;
export function circuitTooClose(sourceNode, targetNode) {
  if (!sourceNode || !targetNode) return false;
  const a = orthoBox(sourceNode), b = orthoBox(targetNode);
  return Math.max(Math.abs(a.x - b.x) - a.w - b.w, Math.abs(a.y - b.y) - a.h - b.h) < circuitClose;
}
const orthoInside = (box, p) => Math.abs(p.x - box.x) <= box.w && Math.abs(p.y - box.y) <= box.h;
// A vég helye a doboz (téglalap) oldalán a szomszédos törésponthoz (`p`): annak merőleges vetülete. Ha a pont a doboz
// egyik oldala elé sem esik (átlósan áll, pl. a doboz mozgatása közben), a vonal egy könyökkel (`elbow`) jut el hozzá:
// a doboz oldalának közepéről indul (`q`: a pont utáni töréspont, híján a másik vég).
function orthoEnd(box, p, q) {
  const dx = p.x - box.x, dy = p.y - box.y;
  const overX = Math.abs(dx) - box.w, overY = Math.abs(dy) - box.h;
  const across = overX <= .5, down = overY <= .5;
  if (across && (!down || overY >= overX)) return {point: {x: p.x, y: box.y + Math.sign(dy) * box.h}};
  if (down) return {point: {x: box.x + Math.sign(dx) * box.w, y: p.y}};
  // Két könyök lehetséges: függőleges kilépés (a pontba vízszintesen érkezik) vagy vízszintes kilépés. Az a jó, amelyik a
  // következő szakasz egyenes folytatása (egy töréssel kevesebb), kivéve ha így a vonal visszafordulna önmagára.
  const level = Math.abs(q.y - p.y) <= Math.abs(q.x - p.x);
  const upright = level ? dx * (q.x - p.x) > 0 : dy * (q.y - p.y) <= 0;
  if (upright) return {point: {x: box.x, y: box.y + Math.sign(dy) * box.h}, elbow: {x: box.x, y: p.y}};
  return {point: {x: box.x + Math.sign(dx) * box.w, y: box.y}, elbow: {x: p.x, y: box.y}};
}
// `via`: [[x, y], …]. Eredmény: {from, points, to} – a két vég a dobozok téglalapján, köztük a rajzolt töréspontok.
// A dobozba eső szélső töréspontok kimaradnak (a doboz rájuk húzódott). Töréspont nélkül: ha a két doboz egymás mellett
// (vagy alatt) közös sávban áll, egyenes; különben Z alak a köztük lévő rés közepén törve.
// `ends`: a két vég közepe a töréspontok számolásakor (`viaAt`: [forrás x, y, cél x, y]); ha azóta mindkét vég
// ugyanannyival mozdult el (csoport, konténer mozgatása), a töréspontok is ennyivel tolódnak.
// Közös törzs elágazási pontjai (a szerver párja: OrthoLine.swift orthoForks): a `paths` egy doboz egyforma megjelenésű
// vonalainak rajzolt útjai, mind a közös doboztól indulva. Eredmény vonalanként: a pontok, ahol a vonal elválik egy
// társától (a doboznál és a vonal végén nincs pont).
export function orthoForks(paths) {
  const result = paths.map(() => []);
  const same = (a, b) => Math.abs(a.x - b.x) < .75 && Math.abs(a.y - b.y) < .75;
  const add = (point, index) => { if (!result[index].some(other => same(other, point))) result[index].push(point); };
  for (let i = 0; i < paths.length; i++) for (let j = i + 1; j < paths.length; j++) {
    const p = paths[i], q = paths[j];
    if (p.length < 2 || q.length < 2 || !same(p[0], q[0])) continue;
    let k = 0;
    while (k + 1 < p.length && k + 1 < q.length && same(p[k + 1], q[k + 1])) k++;
    if (k + 1 >= p.length || k + 1 >= q.length) continue;
    const ax = p[k + 1].x - p[k].x, ay = p[k + 1].y - p[k].y, bx = q[k + 1].x - q[k].x, by = q[k + 1].y - q[k].y;
    const la = Math.hypot(ax, ay), lb = Math.hypot(bx, by);
    if (la <= .01 || lb <= .01) continue;
    let point = p[k];
    if (Math.abs(ax * by - ay * bx) < .01 * la * lb && ax * bx + ay * by > 0) {
      // Egy irányban mennek tovább: a rövidebb szakasz végén válnak el (ha ott nem ér véget a vonal).
      if (la < lb) { if (k + 1 >= p.length - 1) continue; point = p[k + 1]; }
      else { if (k + 1 >= q.length - 1) continue; point = q[k + 1]; }
    } else if (k === 0) continue;
    add(point, i); add(point, j);
  }
  return result;
}

// A köteg vonalának feliratot vivő része (OrthoLine.swift labelStretch párja): a rajzolt út (`vertices`, a vonal irányában)
// a legtávolabbi elágazási ponttól a köteg nélküli végéig – a közös törzsön a felirat nem tudná, melyik vonalé. `atSource`:
// a köteg a forrásnál van (különben a célnál). Elágazás nélkül, vagy ha a pont a vonal végén van: a teljes út.
export function labelStretch(vertices, forks, atSource) {
  if (!forks?.length || vertices.length < 2) return vertices;
  let best = null;
  for (const fork of forks) {
    let along = 0;
    for (let k = 0; k + 1 < vertices.length; k++) {
      const a = vertices[k], b = vertices[k + 1], length = Math.hypot(b.x - a.x, b.y - a.y);
      if (Math.min(a.x, b.x) - .75 <= fork.x && fork.x <= Math.max(a.x, b.x) + .75 && Math.min(a.y, b.y) - .75 <= fork.y && fork.y <= Math.max(a.y, b.y) + .75) {
        const at = along + Math.hypot(fork.x - a.x, fork.y - a.y);
        if (!best || (atSource ? at > best.at : at < best.at)) best = {at, k, fork};
        break;
      }
      along += length;
    }
  }
  if (!best) return vertices;
  const part = atSource ? [best.fork, ...vertices.slice(best.k + 1)] : [...vertices.slice(0, best.k + 1), best.fork];
  let length = 0;
  for (let k = 0; k + 1 < part.length; k++) length += Math.hypot(part[k + 1].x - part[k].x, part[k + 1].y - part[k].y);
  return length > 1 ? part : vertices;
}

// A Circuit vonal feliratának helye (OrthoLine.swift labelPiece párja): a leghosszabb egyenes darab a `stretch` útján,
// ahol a hidak (`hops`; Circuit vonalon ferde szakaszon is) a szakaszt kettévágják (a híd két oldalán `radius` réssel) – így a
// felirat (a vonalban állónak a kivágása is) nem esik kereszteződésre. Eredmény: a darab két vége és hossza.
export function labelPiece(stretch, hops, radius) {
  let best = null;
  for (let k = 0; k + 1 < stretch.length; k++) {
    const a = stretch[k], b = stretch[k + 1];
    let pieces = [[a, b]];
    if (hops?.length && Math.abs(a.y - b.y) <= .5) {
      const forward = b.x >= a.x, low = Math.min(a.x, b.x), high = Math.max(a.x, b.x);
      const cuts = hops.filter(hop => Math.abs(hop.y - a.y) < .75 && hop.x > low && hop.x < high).map(hop => hop.x).sort((p, q) => forward ? p - q : q - p);
      if (cuts.length) {
        pieces = [];
        let at = a.x;
        const sign = forward ? 1 : -1;
        for (const x of [...cuts, null]) {
          const end = x === null ? b.x : x - sign * radius;
          if ((end - at) * sign > 0) pieces.push([{x: at, y: a.y}, {x: end, y: a.y}]);
          if (x !== null) at = x + sign * radius;
        }
      }
    } else if (hops?.length) {
      // Ferde vagy függőleges szakasz (Circuit vonal): a rajta álló hidak ugyanígy vágják.
      const length = Math.hypot(b.x - a.x, b.y - a.y), ux = length ? (b.x - a.x) / length : 0, uy = length ? (b.y - a.y) / length : 0;
      const cuts = hops.map(hop => ({t: (hop.x - a.x) * ux + (hop.y - a.y) * uy, off: Math.abs((hop.x - a.x) * uy - (hop.y - a.y) * ux)}))
        .filter(item => item.off < .75 && item.t > 0 && item.t < length).map(item => item.t).sort((p, q) => p - q);
      if (cuts.length) {
        pieces = [];
        let at = 0;
        const point = t => ({x: a.x + ux * t, y: a.y + uy * t});
        for (const t of [...cuts, null]) {
          const end = t === null ? length : t - radius;
          if (end - at > 0) pieces.push([at === 0 ? a : point(at), t === null ? b : point(end)]);
          if (t !== null) at = t + radius;
        }
      }
    }
    for (const [p, q] of pieces) {
      const length = Math.hypot(q.x - p.x, q.y - p.y);
      if (!best || length > best.length + 1e-6) best = {p, q, length};
    }
  }
  return best ?? {p: stretch[0], q: stretch[stretch.length - 1], length: 0};
}

// Közös törzs egyszeri rajzolása (OrthoLine.swift orthoTrunks párja): a köteg leghosszabb vonala (a „gazda”) a teljes
// útját rajzolja, a többi csak a saját ágát, attól a ponttól, ahol elválik a már megrajzolt vonalaktól. `paths`: a köteg
// rajzolt útjai, mind a közös doboztól indulva. Eredmény vonalanként: a megrajzolandó ág (az elágazástól a vonal
// végéig), vagy null, ha a vonal a teljes útját rajzolja.
export function orthoTrunks(paths) {
  const result = paths.map(() => null);
  const same = (a, b) => Math.abs(a.x - b.x) < .75 && Math.abs(a.y - b.y) < .75;
  const lengths = paths.map(path => {
    let sum = 0;
    for (let k = 0; k + 1 < path.length; k++) sum += Math.hypot(path[k + 1].x - path[k].x, path[k + 1].y - path[k].y);
    return sum;
  });
  const order = paths.map((_, i) => i).sort((a, b) => lengths[b] - lengths[a] || a - b);
  order.forEach((i, place) => {
    if (!place) return;
    const p = paths[i];
    let best = null;
    for (const j of order.slice(0, place)) {
      const q = paths[j];
      if (p.length < 2 || q.length < 2 || !same(p[0], q[0])) continue;
      let k = 0, shared = 0;
      while (k + 1 < p.length && k + 1 < q.length && same(p[k + 1], q[k + 1])) { shared += Math.hypot(p[k + 1].x - p[k].x, p[k + 1].y - p[k].y); k++; }
      // Itt elválnak (vagy az egyik véget ért: akkor a vonal vége a másik útján van, a teljes útját rajzolja).
      if (k + 1 >= p.length || k + 1 >= q.length) continue;
      let cut = p.slice(k);
      const ax = p[k + 1].x - p[k].x, ay = p[k + 1].y - p[k].y, bx = q[k + 1].x - q[k].x, by = q[k + 1].y - q[k].y;
      const la = Math.hypot(ax, ay), lb = Math.hypot(bx, by);
      if (la > .01 && lb > .01 && Math.abs(ax * by - ay * bx) < .01 * la * lb && ax * bx + ay * by > 0) {
        // Egy irányban mennek tovább: a rövidebb szakasz végéig közös.
        if (la <= lb) { shared += la; cut = p.slice(k + 1); }
        else { shared += lb; cut = [q[k + 1], ...p.slice(k + 1)]; }
      }
      if (cut.length < 2 || shared <= .5) continue;
      if (!best || shared > best.shared) best = {shared, path: cut};
    }
    result[i] = best?.path ?? null;
  });
  return result;
}

// A köteg megjelenés-kulcsa: csak az egyforma megjelenésű vonalak futnak közös törzsön (LineBundles.swift bundleLook).
export const bundleLook = edge => [edge.color ?? "", lineSize(edge), edge.appearance ?? "plain", edge.startArrow ? "s" : "", edge.endArrow ?? true ? "e" : ""].join("/");
// Automatikus közös törzs (döntés 2026-12-14): a doboz, amelyből legalább ennyi (10-nél több) vonal indul, úgy kötegel,
// mintha a kapcsolója be volna kapcsolva; a lap méretétől független (korábban 200 Circuit vonaltól, dobozonként 3).
export const autoBundleFrom = 11;
// A lap kötegei (a szerver párja: LineBundles.swift lineBundles; egyezniük kell: Tests/Fixtures/bundles.json).
// Eredmény: vonal → {key, hub, atSource}; a nem kötegelt vonal kimarad. `nodes`: Map (azonosító → doboz).
// - Kézi: az összefogott doboz (`bundle`) minden egyforma megjelenésű vonala (a forrás doboza az első).
// - Automatikus: ha egy dobozból legalább `autoBundleFrom` (10-nél több) vonal indul, a doboz egyforma megjelenésű
//   kimenő vonalai egy-egy köteg, mint a bekapcsolt dobozé. A kézi töréspontú vonal, a hurok és a csomópont kimarad
//   (és nem is számít bele).
// - Circuit vonal (docs/oldal-kozep-torzs-plan.md): a becsatlakozó végen nincs (hosszú) köteg; helyette a doboz minden
//   egyforma megjelenésű, oda befutó vonala egy rövid közös törzs csoportja (`tail: true`, jel: „doboz|kinézet|tail”).
//   A törzset csak a rajzolók fogják össze (bundleShape); az útkereső nem köteg, hanem `tail` jelként kapja.
export function lineBundles(edges, nodes) {
  const result = new Map(), free = [];
  for (const edge of edges) {
    // Vonalanként (`bundle`): true – a forrás dobozánál kötegel (a doboz kapcsolója nélkül is), false – sosem.
    if (!isRoutedType(edge.type) || edge.bundle === false) continue;
    const s = nodes.get(edge.source);
    if (edge.bundle === true && s && s.type !== "junction") result.set(edge.id, {key: s.id + "|" + bundleLook(edge), hub: s.id, atSource: true});
    else if (s?.bundle) result.set(edge.id, {key: s.id + "|" + bundleLook(edge), hub: s.id, atSource: true});
    else free.push(edge);
  }
  autoBundles(free, nodes, result);
  for (const edge of free) {
    if (result.has(edge.id) || edge.route === "manual" || edge.source === edge.target?.node) continue;
    if (edge.target?.anchor || edge.target?.at) continue;
    const t = nodes.get(edge.target?.node);
    if (t && t.type !== "junction") result.set(edge.id, {key: t.id + "|" + bundleLook(edge) + "|tail", hub: t.id, atSource: false, tail: true});
  }
  return result;
}
function autoBundles(free, nodes, result) {
  const hub = edge => {
    if (edge.route === "manual" || edge.source === edge.target?.node) return null;
    const node = edge.source ? nodes.get(edge.source) : null;
    return node && node.type !== "junction" ? node.id : null;
  };
  const leaving = new Map();
  for (const edge of free) { const id = hub(edge); if (id) leaving.set(id, (leaving.get(id) ?? 0) + 1); }
  for (const edge of free) {
    const id = hub(edge);
    if (id && leaving.get(id) >= autoBundleFrom) result.set(edge.id, {key: id + "|" + bundleLook(edge) + "|out", hub: id, atSource: true});
  }
}
// Egy köteg alakja (`members`: [{edge, atSource}], a lap sorrendjében): tagonként az elágazási pontok (`forks`: ahol a
// vonal elválik egy társától) és a nem-gazda tagok ága (`trunks`: {atSource, path}, orthoTrunks). `mark`: az utak
// lenyomata (változatlan utaknál a hívó megtarthatja az előző eredményt). A szerver párja: Rendering.swift.
export function bundleShape(members, nodes) {
  const paths = [], ids = [], sides = [], forks = new Map(), trunks = new Map(), splits = new Map();
  let mark = "";
  for (const {edge, atSource} of members) {
    const s = nodes.get(edge.source), t = nodes.get(edge.target.node), a = s?.position ?? edge.sourcePoint, b = t?.position ?? edge.target.point;
    if (!a || !b) continue;
    const route = routedPath(edge, orthoBox(s, a), orthoBox(t, b)), path = [route.from, ...route.points, route.to];
    if (!atSource) path.reverse();
    paths.push(path); ids.push(edge.id); sides.push(atSource);
    mark += edge.id + (atSource ? ">" : "<") + path.map(point => point.x + "," + point.y).join(" ") + ";";
  }
  if (paths.length > 1) {
    const found = orthoForks(paths), cut = orthoTrunks(paths);
    ids.forEach((id, n) => {
      if (found[n].length) { forks.set(id, found[n]); splits.set(id, {atSource: sides[n], forks: found[n]}); }
      if (cut[n]) trunks.set(id, {atSource: sides[n], path: cut[n]});
    });
  }
  return {forks, trunks, splits, mark};
}

export function orthoRoute(s, t, via, ends) {
  let points = (via ?? []).map(([x, y]) => ({x, y}));
  if (ends?.length === 4 && points.length) {
    const dx = s.x - ends[0], dy = s.y - ends[1];
    if ((dx || dy) && Math.abs(t.x - ends[2] - dx) < .01 && Math.abs(t.y - ends[3] - dy) < .01) {
      points = points.map(p => ({x: p.x + dx, y: p.y + dy}));
    }
  }
  while (points.length && orthoInside(s, points[0])) points.shift();
  while (points.length && orthoInside(t, points.at(-1))) points.pop();
  if (!points.length) {
    const dx = t.x - s.x, dy = t.y - s.y;
    if (Math.abs(dx) - s.w - t.w >= Math.abs(dy) - s.h - t.h) {
      const sx = s.x + Math.sign(dx) * s.w, tx = t.x - Math.sign(dx) * t.w;
      const low = Math.max(s.y - s.h, t.y - t.h), high = Math.min(s.y + s.h, t.y + t.h);
      if (low <= high) return {from: {x: sx, y: (low + high) / 2}, points: [], to: {x: tx, y: (low + high) / 2}};
      const x = (sx + tx) / 2;
      return {from: {x: sx, y: s.y}, points: [{x, y: s.y}, {x, y: t.y}], to: {x: tx, y: t.y}};
    }
    const sy = s.y + Math.sign(dy) * s.h, ty = t.y - Math.sign(dy) * t.h;
    const low = Math.max(s.x - s.w, t.x - t.w), high = Math.min(s.x + s.w, t.x + t.w);
    if (low <= high) return {from: {x: (low + high) / 2, y: sy}, points: [], to: {x: (low + high) / 2, y: ty}};
    const y = (sy + ty) / 2;
    return {from: {x: s.x, y: sy}, points: [{x: s.x, y}, {x: t.x, y}], to: {x: t.x, y: ty}};
  }
  const first = orthoEnd(s, points[0], points[1] ?? t), last = orthoEnd(t, points.at(-1), points.at(-2) ?? s);
  if (first.elbow) points.unshift(first.elbow);
  if (last.elbow) points.push(last.elbow);
  return {from: first.point, points, to: last.point};
}
// Circuit vonal (docs/kliens-vezetes-circuit-plan.md 3.): a derékszögű váz (orthoRoute) sarkai helyén ferde szakasz,
// a vízszinteshez 60°-ban. `cuts`: sarkonként a levágás a vízszintes szár felől (a függőleges száron √3-szorosa);
// hiányzó érték: `circuitCut`. A váz egy vonalba eső pontjai kimaradnak, a sarkok sorrendje ezután számít. A levágás
// a szárak hosszához igazodik (a vég mellett `circuitStub` egyenes marad; két sarok közös szárán együtt sem több a
// szár hosszánál). Ha két szomszédos sarok ferde szakasza egy egyenesbe esik és összeér (Z alak), egy szakasz lesz
// belőlük. OrthoLine.swift circuitRoute a párja (egyezniük kell).
export const circuitSlope = Math.sqrt(3), circuitCut = 40, circuitStub = 4;
export function circuitCorners(route) {
  const all = [route.from, ...route.points, route.to], out = [all[0]];
  for (let k = 1; k < all.length; k++) {
    const p = all[k], q = out[out.length - 1];
    if (Math.abs(p.x - q.x) < .01 && Math.abs(p.y - q.y) < .01) continue;
    if (out.length >= 2) {
      const o = out[out.length - 2];
      if ((Math.abs(o.x - q.x) < .01 && Math.abs(q.x - p.x) < .01) || (Math.abs(o.y - q.y) < .01 && Math.abs(q.y - p.y) < .01)) out.pop();
    }
    out.push(p);
  }
  return out;
}
export function circuitRoute(route, cuts) {
  const v = circuitCorners(route), n = v.length;
  if (n < 3) return {from: v[0], points: [], to: v[n - 1] ?? v[0]};
  const legs = [];
  for (let k = 0; k + 1 < n; k++) {
    const dx = v[k + 1].x - v[k].x, dy = v[k + 1].y - v[k].y, length = Math.hypot(dx, dy);
    legs.push({length, x: length ? dx / length : 0, y: length ? dy / length : 0, factor: Math.abs(dy) > Math.abs(dx) ? circuitSlope : 1});
  }
  const a = [];
  for (let i = 1; i < n - 1; i++) {
    const value = cuts?.[i - 1];
    a.push(typeof value === "number" && Number.isFinite(value) && value >= 0 ? value : circuitCut);
  }
  // A szárak: a rájuk eső levágások együtt sem hosszabbak a szárnál (a két szélsőn a vég melletti egyenes marad).
  for (let k = 0; k < legs.length; k++) {
    const leg = legs[k], room = Math.max(0, leg.length - (k === 0 ? circuitStub : 0) - (k === legs.length - 1 ? circuitStub : 0));
    const left = k >= 1 ? a[k - 1] : 0, right = k + 1 <= n - 2 ? a[k] : 0, used = (left + right) * leg.factor;
    if (used > room && used > 0) {
      const scale = room / used;
      if (k >= 1) a[k - 1] *= scale;
      if (k + 1 <= n - 2) a[k] *= scale;
    }
  }
  const points = [];
  for (let i = 1; i < n - 1; i++) {
    const cut = a[i - 1], before = legs[i - 1], after = legs[i], corner = v[i];
    if (cut <= 0) { points.push(corner); continue; }
    const p = {x: corner.x - before.x * cut * before.factor, y: corner.y - before.y * cut * before.factor};
    const q = {x: corner.x + after.x * cut * after.factor, y: corner.y + after.y * cut * after.factor};
    const last = points[points.length - 1];
    if (last && Math.abs(last.x - p.x) < .1 && Math.abs(last.y - p.y) < .1) {
      // Összeér az előző sarok ferde szakaszával: ha egy irányba mennek (Z alak), a közös pont kimarad.
      const o = points[points.length - 2] ?? v[0];
      const ax = last.x - o.x, ay = last.y - o.y, bx = q.x - p.x, by = q.y - p.y;
      if (Math.abs(ax * by - ay * bx) < .02 * Math.hypot(ax, ay) * Math.hypot(bx, by) && ax * bx + ay * by > 0) points.pop();
      else points.pop(), points.push(p);
      points.push(q);
    } else points.push(p, q);
  }
  return {from: v[0], points, to: v[n - 1]};
}
// A Circuit vonal rajzolt útja: a váz, a sarkai helyén ferde szakasszal.
export function routedPath(edge, s, t) {
  return circuitRoute(orthoRoute(s, t, edge.via, edge.viaAt), edge.cuts);
}
// A téglalap oldalán álló vég a doboz tényleges alakjának szélére húzva (ellipszis, rombusz, …): a vonal irányában
// (`toward` felé, tengelyirányban) befelé keresve. Téglalapnál a pont marad.
function orthoShapeEdge(node, point, toward) {
  if (!node || node.type === "junction" || shapeDistance(node, point) <= 1.0005) return point;
  const level = Math.abs(toward.y - point.y) < Math.abs(toward.x - point.x);
  let inner = level ? {x: node.position.x, y: point.y} : {x: point.x, y: node.position.y}, outer = point;
  for (let i = 0; i < 16; i++) {
    const middle = {x: (inner.x + outer.x) / 2, y: (inner.y + outer.y) / 2};
    if (shapeDistance(node, middle) <= 1) inner = middle; else outer = middle;
  }
  return inner;
}

// Oda-vissza kötés (A → B és B → A): a két vonal ne fedje egymást. Mindkettő a saját haladási irányához képest jobbra
// tolódik (a két doboz ennyivel eltolt helyéből számolva), így egymás mellett, párhuzamosan futnak, és a csatlakozási
// pontjaik is egymás mellé kerülnek. Az eltolás a két vonal vastagságával nő, hogy vastag vonalak se érjenek össze, és
// egyik nyílhegye se lógjon rá a másik vonalra: a két középvonal távolsága az egyik nyílhegy fél szélessége (a nyílhegy
// fél hossza) + a másik vonal fél vastagsága + 4 képpont, a két irány közül a nagyobb, de legalább 12. Két 2-es vonalnál
// 12, két 12-esnél 27, két 24-esnél 45 képpont. (Rendering.swift ugyanígy számol.)
export function pairShift(width, partner) {
  const reach = (own, other) => arrowLength(own) / 2 + other / 2 + 4;
  return Math.max(12, reach(width, partner), reach(partner, width)) / 2;
}
// A lap vonalainak útvonalai ("forrás>cél" → a vonal vastagsága); ebből derül ki, van-e egy vonalnak ellenirányú párja.
export function wireRoutes(edges) {
  const routes = new Map();
  for (const edge of edges) {
    if (!edge.source || !edge.target?.node) continue;
    const route = edge.source + ">" + edge.target.node;
    routes.set(route, Math.max(routes.get(route) ?? 0, edgePaint(edge).lineWidth));
  }
  return routes;
}
// Az ellenirányú pár vastagsága, vagy 0, ha a vonalnak nincs párja.
export const reverseWidth = (edge, routes) => edge.source && edge.target?.node && edge.source !== edge.target.node
  ? routes.get(edge.target.node + ">" + edge.source) ?? 0 : 0;

// `paired`: az ellenirányú pár vastagsága (0 = nincs pár).
// A dobozon kívüli szöveg helye a doboz közepéhez mérve: a név (és a példány sorszáma) a doboz fölött, a sima doboz
// megjegyzése alatta; null, ha nincs ilyen. A bekötött vonal vége ezek külső szélénél áll meg (clearOfText), hogy a
// nyílhegy ne rajzolódjon a szövegre. Rendering.swift outsideTextBoxes párja.
const outsideTexts = new WeakMap();
export function outsideTextBoxes(node) {
  if (!node || (!node.name && !node.instance && node.list == null && !node.nameNote && !node.comment)) return null;
  // A doboz helyben is módosulhat: a tárolt eredmény csak változatlan szövegnél és méretnél érvényes.
  const key = [node.type, node.name, node.nameNote, node.comment, node.width, node.height, node.instance && node.no, node.list].join("\u0001");
  const known = outsideTexts.get(node);
  if (known?.key === key) return known.boxes;
  const boxes = [];
  const name = nameLayout(node);
  if (name) {
    const half = Math.max(...name.lines.map(line => textWidth(line, nameStyle.size, {bold: true}))) / 2 + 3;
    boxes.push({x0: -half, x1: half, y0: -node.height / 2 - name.height, y1: -node.height / 2});
  }
  if (node.type === "box" && node.comment?.trim()) {
    const rows = commentRows(node);
    const half = Math.max(...rows.map(row => textWidth(row, 13))) / 2 + 3;
    boxes.push({x0: -half, x1: half, y0: node.height / 2, y1: node.height / 2 + 6 + rows.length * 13 * 1.35});
  }
  const result = boxes.length ? boxes : null;
  outsideTexts.set(node, {key, boxes: result});
  return result;
}
// A `point` → `toward` szakasz kezdőpontja a szövegtéglalapokon túlra tolva (ahol a szakasz kilép belőlük).
export function clearOfText(point, toward, boxes, centre) {
  if (!boxes) return point;
  let start = point;
  for (const box of boxes) {
    const dx = toward.x - start.x, dy = toward.y - start.y;
    const px = start.x - centre.x, py = start.y - centre.y;
    let enter = 0, exit = 1, hit = true;
    for (const [p, q] of [[-dx, px - box.x0], [dx, box.x1 - px], [-dy, py - box.y0], [dy, box.y1 - py]]) {
      if (p === 0) { if (q < 0) { hit = false; break; } continue; }
      const r = q / p;
      if (p < 0) { if (r > exit) { hit = false; break; } if (r > enter) enter = r; }
      else { if (r < enter) { hit = false; break; } if (r < exit) exit = r; }
    }
    if (hit && exit < 1 && exit > 0) start = {x: start.x + dx * exit, y: start.y + dy * exit};
  }
  return start;
}

// `texts`: a két vég dobozon kívüli szövege ({source, target}: outsideTextBoxes és a doboz közepe); csak mindkét végén
// bekötött vonalnál adja a hívó.
// A csomóponthoz kötött vonalvég: nyíl nélkül a középpont, nyíllal a kör szélén túl 2 egységgel, a `border` irányában.
export function junctionEnd(node, border, arrow) {
  if (!arrow) return node.position;
  const dx = border.x - node.position.x, dy = border.y - node.position.y, length = Math.hypot(dx, dy);
  if (!length) return node.position;
  const reach = node.width / 2 + 2;
  return {x: node.position.x + dx / length * reach, y: node.position.y + dy / length * reach};
}
// A csomópont címkéjének helye a középponthoz mérve (Rendering.swift junctionLabelPlacement): kézi szögnél ±90°-on túl a
// szöveg megfordul (a túloldalon, jobbra zárva olvasható); automatikus módban (`labelAuto`) vízszintes, azon az oldalon
// (jobb, bal, fent, lent), amerre a legkevesebb vonal indul (`directions`: a vonalak iránya a középpontból).
export function junctionLabelPlacement(node, directions = []) {
  const r = node.width / 2 + 4;
  if (node.labelAuto) {
    const count = [0, 0, 0, 0]; // jobb, lent, bal, fent
    for (const {x, y} of directions) if (x || y) count[((Math.round(Math.atan2(y, x) / (Math.PI / 2)) % 4) + 4) % 4]++;
    const side = [0, 2, 3, 1].reduce((best, i) => count[i] < count[best] ? i : best, 0);
    return [{angle: 0, x: r, y: 4, anchor: "start"}, {angle: 0, x: 0, y: r + 11, anchor: "middle"},
      {angle: 0, x: -r, y: 4, anchor: "end"}, {angle: 0, x: 0, y: -r, anchor: "middle"}][side];
  }
  let angle = (node.angle ?? 0) % 360;
  if (angle > 180) angle -= 360; else if (angle <= -180) angle += 360;
  if (angle > 90 || angle < -90) return {angle: angle > 0 ? angle - 180 : angle + 180, x: -r, y: 4, anchor: "end"};
  return {angle, x: r, y: 4, anchor: "start"};
}
// A töréspontok (és a hidak) eltolása, ha a vonal mindkét vége ugyanannyival mozdult el a számolás óta (OrthoLine.swift
// orthoShift; az orthoRoute ugyanezt alkalmazza a töréspontokra).
function orthoShift(s, t, ends) {
  if (ends?.length !== 4) return null;
  const dx = s.x - ends[0], dy = s.y - ends[1];
  return (dx || dy) && Math.abs(t.x - ends[2] - dx) < .01 && Math.abs(t.y - ends[3] - dy) < .01 ? {x: dx, y: dy} : null;
}
// Hidak (docs/vonal-athidalas-plan.md): a híd ívének sugara, és egy egyenes szakasz (`a` → `b`) rajza a rá eső hidakkal –
// vízszintes szakaszon minden hídnál fölfelé domborodó félkör, a szakasz végétől legalább sugárnyira; a túl közeli hidak
// közül az első marad (OrthoLine.swift hopRadius, hopRun; egyezniük kell).
// A sugár a vonal vastagságával arányosan nő (2026-12-14-ig max(5, vastagság) volt: vastag vonalon az ív belső széle
// épp a keresztezett vonalig ért, a híd nem látszott): vékony vonalon 5, közepesen 9,5, vastagon ~18. 20 fölött már csak
// a vastagsággal egyezően nő (pontozott vastag vonal: a pöttyök átmérője a vastagság kétszerese).
export const hopRadius = lineWidth => Math.max(5, Math.min(lineWidth * 1.5 + 2, Math.max(20, lineWidth)));
// Szaggatott / pontozott vonal hídjai sima vonallal (2026-12-14): az út részekre bontva – `line`: a vonal az ívek nélkül
// (az ív helyén ugrás, a minta az ív után újraindul), `arcs`: az ívek, `dots`: pontozott vonalon az ív eleji pont.
// Szaggatott vonalon a híd omega (Ω) alakú: az ív mindkét végéből kifelé egyenes talp indul (a vastagság kétszerese,
// legalább `hopStub`; ha elfér), mellette a minta egy résnyi szünetével, hogy a talp ne olvadjon össze a szaggatással. Pontozott vonalon az ív mindkét végén pont áll: az
// eleji külön rajzolva (előtte résnyi szünet, hogy a minta pöttye ne lógjon bele), a végi a minta újrainduló első pöttye.
// `width`: a vonal alapvastagsága (edgePaint `width`). Ha az úton nincs híd: null. (OrthoLine.swift hopSplit párja.)
export const hopStub = 5;
export function hopSplit(d, width, dotted = false) {
  if (!d.includes(" A ")) return null;
  const tokens = d.split(/\s+/).filter(Boolean), arity = {M: 2, L: 2, Q: 4, C: 6, A: 7};
  const stub = dotted ? 0 : Math.max(hopStub, width * 2), gapBefore = dotted ? width * 2 : width * 2.5, gapAfter = dotted ? 0 : width * 2.5;
  const line = [], arcs = [], dots = [];
  let cur = null, prev = null, tail = null;
  for (let i = 0; i < tokens.length;) {
    const command = tokens[i], count = arity[command];
    if (count == null) return null;
    const values = tokens.slice(i + 1, i + 1 + count), end = {x: Number(values[count - 2]), y: Number(values[count - 1])};
    i += count + 1;
    if (command === "A" && cur) {
      const span = Math.hypot(end.x - cur.x, end.y - cur.y) || 1, u = {x: (end.x - cur.x) / span, y: (end.y - cur.y) / span};
      const room = prev && line.at(-1)?.[0] === "L" ? Math.hypot(cur.x - prev.x, cur.y - prev.y) : 0;
      const before = Math.min(stub, room), gap = Math.min(gapBefore, room - before);
      if (before + gap > 0) line[line.length - 1] = ["L", cur.x - u.x * (before + gap), cur.y - u.y * (before + gap)];
      arcs.push(["M", cur.x - u.x * before, cur.y - u.y * before], ...(before ? [["L", cur.x, cur.y]] : []), ["A", ...values]);
      if (dotted) dots.push(["M", cur.x, cur.y], ["l", .01, 0]);
      line.push(["M", end.x, end.y]);
      tail = {u, at: end}; prev = cur; cur = end;
      continue;
    }
    if (tail && command === "L") {
      const room = Math.hypot(end.x - tail.at.x, end.y - tail.at.y), after = Math.min(stub, room), gap = Math.min(gapAfter, room - after);
      if (after) arcs.push(["L", tail.at.x + tail.u.x * after, tail.at.y + tail.u.y * after]);
      if (after + gap > 0) { cur = {x: tail.at.x + tail.u.x * (after + gap), y: tail.at.y + tail.u.y * (after + gap)}; line[line.length - 1] = ["M", cur.x, cur.y]; }
    }
    tail = null;
    line.push([command, ...values]); prev = cur; cur = end;
  }
  const text = list => list.map(item => item.join(" ")).join(" ");
  return arcs.length ? {line: text(line), arcs: text(arcs), dots: dots.length ? text(dots) : null} : null;
}
function hopRun(a, b, hops, r, slanted = false) {
  const end = `L ${b.x} ${b.y}`;
  if (hops.length && Math.abs(a.y - b.y) > .5) return slanted ? slantHopRun(a, b, hops, r) : end;
  if (!hops.length || Math.abs(b.x - a.x) <= 2 * r) return end;
  const forward = b.x > a.x, low = Math.min(a.x, b.x) + r, high = Math.max(a.x, b.x) - r, d = forward ? r : -r;
  let out = "", last = null;
  for (const hop of hops.filter(hop => Math.abs(hop.y - a.y) < .75 && hop.x >= low && hop.x <= high).sort((p, q) => forward ? p.x - q.x : q.x - p.x)) {
    if (last !== null && Math.abs(hop.x - last) < 2 * r + .5) continue;
    out += `L ${hop.x - d} ${a.y} A ${r} ${r} 0 0 ${forward ? 1 : 0} ${hop.x + d} ${a.y} `;
    last = hop.x;
  }
  return out + end;
}

// Híd nem vízszintes szakaszon (Circuit vonal ferde vagy függőleges szakasza): a félkör a felfelé (függőlegesen balra)
// eső oldalra domborodik; a szabályok a vízszintesével azonosak (OrthoLine.swift hopRun).
function slantHopRun(a, b, hops, r) {
  const end = `L ${b.x} ${b.y}`, length = Math.hypot(b.x - a.x, b.y - a.y);
  if (length <= 2 * r) return end;
  const ux = (b.x - a.x) / length, uy = (b.y - a.y) / length;
  // Az 1-es ív a haladási iránytól balra (képernyőn) domborodik: (uy, −ux) felé. Az legyen a felső (függőlegesen a bal) oldal.
  const sweep = ux > 1e-9 || (Math.abs(ux) <= 1e-9 && uy < 0) ? 1 : 0;
  const along = hops.map(hop => ({t: (hop.x - a.x) * ux + (hop.y - a.y) * uy, off: Math.abs((hop.x - a.x) * uy - (hop.y - a.y) * ux)}))
    .filter(item => item.off < .75 && item.t >= r && item.t <= length - r).sort((p, q) => p.t - q.t);
  let out = "", last = null;
  for (const {t} of along) {
    if (last !== null && t - last < 2 * r + .5) continue;
    const s0 = t - r, s1 = t + r;
    out += `L ${a.x + ux * s0} ${a.y + uy * s0} A ${r} ${r} 0 0 ${sweep} ${a.x + ux * s1} ${a.y + uy * s1} `;
    last = t;
  }
  return out + end;
}

// `plain`: hidak nélkül (a szerkesztő LowPerformance módja). `trunk`: közös törzs nem-gazda vonala – csak a saját ágát
// rajzolja (`{atSource, path}`: az ág útja az elágazástól, orthoTrunks; Rendering.swift `trunks`).
export function edgeGeometry(edge, findNode, nested = 0, paired = 0, texts = null, plain = false, trunk = null, split = null) {
  let sourceNode = findNode(edge.source);
  let targetNode = findNode(edge.target.node);
  if (paired && !nested && sourceNode && targetNode && !isRoutedType(edge.type) && !isDataLink(edge, findNode)) {
    const across = targetNode.position.x - sourceNode.position.x, down = targetNode.position.y - sourceNode.position.y;
    const length = Math.hypot(across, down);
    if (length > 0) {
      const gap = pairShift(edgePaint(edge).lineWidth, paired);
      const shift = {x: -down / length * gap, y: across / length * gap};
      sourceNode = {...sourceNode, position: {x: sourceNode.position.x + shift.x, y: sourceNode.position.y + shift.y}};
      targetNode = {...targetNode, position: {x: targetNode.position.x + shift.x, y: targetNode.position.y + shift.y}};
    }
  }
  const source = sourceNode?.position ?? edge.sourcePoint;
  const target = targetNode?.position ?? edge.target.point;
  const graphics = currentGraphics();
  const type = edge.type === "straight" ? graphics.line ?? "straight" : edge.type;
  const dx = target.x-source.x, dy = target.y-source.y;
  const rise = type === "straight" ? graphics.lineArc : 0;
  const custom = type === graphics.line && graphics.linePoints;
  // Circuit vonal (egymásba ágyazott és túl közeli dobozok között egyenes: circuitTooClose): a tárolt derékszögű váz
  // (orthoRoute), a sarkai helyén ferde szakasz (circuitRoute), éles sarkokkal.
  const circuit = type === "circuit" && !nested && !circuitTooClose(sourceNode, targetNode);
  const ortho = circuit ? routedPath(edge, orthoBox(sourceNode, source), orthoBox(targetNode, target)) : null;
  const inner = ortho && trunk ? trunk.path.slice(1, -1) : null;
  const forkStart = inner && trunk.atSource ? trunk.path[0] : null, forkEnd = inner && !trunk.atSource ? trunk.path[0] : null;
  const {command, points: routed} = ortho ? {command: "L", points: inner ? (trunk.atSource ? inner : inner.reverse()) : ortho.points} : custom
    ? {command: "L", points: graphics.linePoints.map(p => ({x: source.x+dx*p.x-dy*p.y, y: source.y+dy*p.x+dx*p.y}))}
    : rise && (dx || dy) ? {command: "Q", points: [arcControl(source, target, rise)]} : route(type, source, target);
  const multiBend = (type === "lightning" || type === "wavy") && !custom;
  let from = source, to = target;
  const centered = source.x === target.x && source.y === target.y;
  const centeredDirection = {x: source.x + 1, y: source.y};
  if (nested > 0) {
    from = borderPoint(sourceNode, centered ? centeredDirection : target);
    to = borderPoint(targetNode, from);
  } else if (nested < 0) {
    to = borderPoint(targetNode, centered ? centeredDirection : source);
    from = borderPoint(sourceNode, to);
  } else if (ortho) {
    from = orthoShapeEdge(sourceNode, ortho.from, routed[0] ?? forkEnd ?? ortho.to);
    to = orthoShapeEdge(targetNode, ortho.to, routed.at(-1) ?? forkStart ?? ortho.from);
  } else {
    if (sourceNode) from = borderPoint(sourceNode, multiBend ? target : routed[0] ?? target);
    if (targetNode) to = borderPoint(targetNode, multiBend ? source : routed.at(-1) ?? source);
  }
  // Adatvonal (táblázat ↔ grafikon): mindig a doboz másik doboz felé eső oldalának közepéhez csatlakozik.
  if (sourceNode && targetNode && !ortho && isDataLink(edge, findNode)) {
    from = sideMidpoint(sourceNode, target);
    to = sideMidpoint(targetNode, source);
  }
  if (texts && sourceNode && targetNode) {
    if (texts.source) from = clearOfText(from, multiBend ? to : routed[0] ?? to, texts.source.boxes, texts.source.centre);
    if (texts.target) to = clearOfText(to, multiBend ? from : routed.at(-1) ?? from, texts.target.boxes, texts.target.centre);
  }
  if (forkStart) from = forkStart;
  if (forkEnd) to = forkEnd;
  // Csomópont: a nyíl nélküli vég a középpontig fut (a pötty takarja, rés nélkül), a nyílhegy csúcsa a kör szélétől 2
  // egységre áll (Rendering.swift junctionEnd).
  // (Circuit vonalnál a vég a csomópont közepe: az irányt a szomszédos töréspont adja.)
  if (sourceNode?.type === "junction" && !forkStart) from = junctionEnd(sourceNode, ortho ? routed[0] ?? to : from, edge.startArrow ?? false);
  if (targetNode?.type === "junction" && !forkEnd) to = junctionEnd(targetNode, ortho ? routed.at(-1) ?? from : to, edge.endArrow ?? true);
  const points = multiBend ? route(type, from, to).points : routed;
  if (command === "Q" && rise) points[0] = arcControl(from, to, rise);
  const sourceToward = points[0] ?? to;
  const targetToward = points.at(-1) ?? from;
  const pair = p => `${p.x} ${p.y}`;
  // A hullámvonal sarkai mindig lekerekítettek (ettől hullám); a villám és a zigzag csak a téma kérésére.
  const wavy = type === "wavy" && !custom;
  const rounded = command === "L" && points.length && !circuit && (wavy || graphics.roundedWires && ["zigzag", "lightning"].includes(type));
  // Nagy lekerekítés (24) csak a hosszú szakaszokon; a villám és a sűrű törésű Zigzag kicsit (5) kap, különben a
  // lekerekített csúcsok összeérnének, és a Zigzag hullámnak látszana (Rendering.swift a párja).
  const wide = type !== "zigzag" && !(type === "lightning" && !custom);
  const corners = rounded ? roundedCorners(from, points, to, wide) : [];
  // Hidak: a tárolt pontoknál a vízszintes szakasz ívvel lép át a keresztező vonalon.
  let jumps = null, jumpRadius = 0;
  if (ortho && !plain && edge.hops?.length) {
    const shift = ortho.points.length ? orthoShift(orthoBox(sourceNode, source), orthoBox(targetNode, target), edge.viaAt) : null;
    jumps = edge.hops.map(([x, y]) => ({x: x + (shift?.x ?? 0), y: y + (shift?.y ?? 0)}));
    jumpRadius = hopRadius(edgePaint(edge).lineWidth);
  }
  const path = (start, end) => {
    if (jumps) {
      let at = start;
      const parts = [], bends = [];
      // Az egy vonalba eső közbenső pont nem sarok: kimarad, hogy a híd a helyére is kerülhessen (Rendering.swift).
      points.forEach((point, k) => {
        const before = bends.at(-1) ?? start, after = points[k + 1] ?? end;
        const level = Math.abs(before.y - point.y) <= .5 && Math.abs(point.y - after.y) <= .5, upright = Math.abs(before.x - point.x) <= .5 && Math.abs(point.x - after.x) <= .5;
        if (!level && !upright) bends.push(point);
      });
      if (!rounded || !bends.length) for (const point of [...bends, end]) { parts.push(hopRun(at, point, jumps, jumpRadius, circuit)); at = point; }
      else {
        for (const [entry, corner, exit] of roundedCorners(start, bends, end, wide)) {
          parts.push(`${hopRun(at, entry, jumps, jumpRadius)} Q ${pair(corner)} ${pair(exit)}`);
          at = exit;
        }
        parts.push(hopRun(at, end, jumps, jumpRadius));
      }
      return `M ${pair(start)} ${parts.join(" ")}`;
    }
    if (!rounded) return `M ${pair(start)} ${command} ${[...points, end].map(pair).join(" ")}`;
    const bends = roundedCorners(start, points, end, wide);
    return `M ${pair(start)} ${bends.map(([entry, corner, exit]) =>
      `L ${pair(entry)} Q ${pair(corner)} ${pair(exit)}`).join(" ")} L ${pair(end)}`;
  };
  const vertices = [from, ...points, to];
  let metrics;
  function measure() {
    if (metrics) return metrics;
    const samples = rounded ? [from, ...corners.flatMap(corner => Array.from({length: 9}, (_, i) => {
      const t = i / 8, u = 1 - t;
      const [a, b, c] = corner;
      return {x: a.x*u*u + b.x*2*u*t + c.x*t*t, y: a.y*u*u + b.y*2*u*t + c.y*t*t};
    })), to] : command === "L" ? vertices : Array.from({length: 33}, (_, i) => {
      const t = i / 32, u = 1 - t;
      const weights = command === "Q" ? [u*u, 2*u*t, t*t] : [u**3, 3*u*u*t, 3*u*t*t, t**3];
      return {x: vertices.reduce((v,p,j) => v+p.x*weights[j],0), y: vertices.reduce((v,p,j) => v+p.y*weights[j],0)};
    });
    const lengths = samples.slice(1).map((p,i) => Math.hypot(p.x-samples[i].x,p.y-samples[i].y));
    const length = lengths.reduce((sum,n) => sum+n,0);
    let remaining = length/2;
    let index = 0;
    while (index < lengths.length-1 && remaining > lengths[index]) remaining -= lengths[index++];
    const a = samples[index], b = samples[index+1], fraction = lengths[index] ? remaining/lengths[index] : 0;
    const labelPosition = {x: a.x+(b.x-a.x)*fraction, y: a.y+(b.y-a.y)*fraction};
    let angle = Math.atan2(b.y-a.y,b.x-a.x) * 180 / Math.PI;
    let span = length;
    if (multiBend) {
      // Hullámvonal és Zigzag: a felirat a hullám nélküli, egyenes vonalhoz igazodik (a két vég közti szakasz közepén, annak
      // irányában és hosszával), nem a hullám helyi ívéhez. A vonal fölötti felirat magassága (labelClearance) a hullám
      // kitérését is számolja. Rendering.swift a párja.
      labelPosition.x = (from.x + to.x) / 2; labelPosition.y = (from.y + to.y) / 2;
      angle = Math.atan2(to.y - from.y, to.x - from.x) * 180 / Math.PI;
      span = Math.hypot(to.x - from.x, to.y - from.y);
    }
    if (ortho) {
      // Circuit vonal: a felirat a leghosszabb egyenes szakasz közepén áll, annak irányában (nem a sarkon); köteg
      // tagjánál csak az elágazás utáni részen (`split`: {atSource, forks}, labelStretch).
      // A hidak a szakaszt kettévágják: a felirat a leghosszabb hídmentes darabra kerül (labelPiece).
      const stretch = split ? labelStretch(vertices, split.forks, split.atSource) : vertices;
      const {p, q, length: piece} = labelPiece(stretch, jumps, jumpRadius);
      span = piece;
      labelPosition.x = (p.x + q.x) / 2; labelPosition.y = (p.y + q.y) / 2;
      angle = Math.atan2(q.y - p.y, q.x - p.x) * 180 / Math.PI;
    }
    if (angle > 90) angle -= 180;
    if (angle < -90) angle += 180;
    return metrics = {length, labelPosition, angle, samples, span};
  }
  const arc = !custom && (type === "arc" || rise > 0) ? points[0] ?? arcControl(from, to, 0) : null;
  return {from, to, sourceToward, targetToward, bent: points.length > 0, boundsPoints: vertices, command, corners,
    arc,
    get length() { return measure().length; },
    get labelPosition() { return measure().labelPosition; },
    get angle() { return measure().angle; },
    // A felirat rendelkezésére álló hossz: a vonal hossza, Circuit vonalon a feliratot vivő szakaszé.
    get labelSpan() { return measure().span; },
    labelClearance(halfWidth) {
      const {samples, labelPosition, angle} = measure();
      const radians = angle * Math.PI / 180;
      const cos = Math.cos(radians), sin = Math.sin(radians);
      return samples.reduce((offset, point) => {
        const x = point.x - labelPosition.x, y = point.y - labelPosition.y;
        return Math.abs(x * cos + y * sin) <= halfWidth ? Math.min(offset, y * cos - x * sin) : offset;
      }, 0);
    },
    path, d: path(from, to)};
}

export function edgeInRectangle({boundsPoints, command, corners}, box, touching) {
  const epsilon = 1e-8;
  const minX = box.x-epsilon, minY = box.y-epsilon;
  const right = box.x+box.width+epsilon, bottom = box.y+box.height+epsilon;
  const inside = p => p.x >= minX && p.x <= right && p.y >= minY && p.y <= bottom;
  // Clip a segment to the two axis intervals, including contact at either boundary.
  function intersects(a, b) {
    let start = 0, end = 1;
    for (const [axis, min, max] of [["x",minX,right],["y",minY,bottom]]) {
      const delta = b[axis] - a[axis];
      if (!delta) {
        if (a[axis] < min || a[axis] > max) return false;
      } else {
        const first = (min-a[axis])/delta, last = (max-a[axis])/delta;
        start = Math.max(start, Math.min(first,last));
        end = Math.min(end, Math.max(first,last));
        if (start > end) return false;
      }
    }
    return true;
  }
  if (corners?.length) {
    const parts = corners.flatMap((curve, i) => [[i ? corners[i - 1][2] : boundsPoints[0], curve[0]], curve]);
    parts.push([corners.at(-1)[2], boundsPoints.at(-1)]);
    const matches = points => points.length === 2
      ? touching ? intersects(...points) : points.every(inside) : visit(points, 0);
    return touching ? parts.some(matches) : parts.every(matches);
  }
  if (command === "L") return touching
    ? boundsPoints.some((p,i) => i > 0 && intersects(boundsPoints[i-1],p)) : boundsPoints.every(inside);

  // Subdivide only Bézier portions whose control hull straddles the rectangle.
  function visit(points, depth) {
    if (points.every(inside)) return true;
    if (points.every(p => p.x < minX) || points.every(p => p.x > right) ||
        points.every(p => p.y < minY) || points.every(p => p.y > bottom)) return false;
    const first = points[0], last = points.at(-1);
    if (touching && (inside(first) || inside(last))) return true;
    if (!touching && (!inside(first) || !inside(last))) return false;
    if (depth === 24) return touching ? intersects(first, last) : true;
    const left = [first], rightHalf = [last];
    let row = points;
    while (row.length > 1) {
      row = row.slice(1).map((p,i) => ({x: (p.x+row[i].x)/2, y: (p.y+row[i].y)/2}));
      left.push(row[0]);
      rightHalf.unshift(row.at(-1));
    }
    return touching ? visit(left, depth+1) || visit(rightHalf, depth+1)
      : visit(left, depth+1) && visit(rightHalf, depth+1);
  }
  return visit(boundsPoints, 0);
}

// A vonal feliratának sortávolsága (a betűméret szorzója) és tördelése: a `\n` mindig sortörés, `maxWidth` mellett a
// szavak a sor szélességéig férnek (egy túl hosszú szó a saját sorában marad). Rendering.swift wrapWireLabel párja.
export const wireLabelLineHeight = 1.25;
export function wrapWireLabel(text, fontSize, maxWidth) {
  const rows = [];
  for (const paragraph of String(text).replace(/\r/g, "").split("\n")) {
    const words = paragraph.split(" ").filter(Boolean);
    if (!maxWidth || words.length < 2) { rows.push(words.join(" ")); continue; }
    let row = "";
    for (const word of words) {
      const next = row ? row + " " + word : word;
      if (row && textWidth(next, fontSize) > maxWidth) { rows.push(row); row = word; } else row = next;
    }
    rows.push(row);
  }
  while (rows.length > 1 && !rows.at(-1)) rows.pop();
  return rows;
}
// A vonal feliratának elrendezése (Rendering.swift párja; egyezniük kell). Sima szöveg, mindig középre igazítva, három mód:
// - a vonal fölött (alap): a vonal irányába forgatva, a sor legfeljebb a vonal hosszának 90%-a, a sorok fölfelé épülnek;
// - a vonalban (`inline`): a vonal irányába forgatva, a vonal a felirat helyén ki van vágva, a sor legfeljebb a vonal 80%-a;
//   ha egy szó sem fér el a vonalban, a felirat a vonal fölé kerül;
// - vízszintesen (`flat`): a vonal közepén, nem forgatva, a vonal a felirat téglalapjában ki van vágva; csak a `\n` tör.
// `rows`: a sorok szövege és alapvonala a transzformált rendszerben. A vonalban és vízszintesen álló felirat sorai a
// vonalra középre zártak: a nagybetű magasságának közepe (`labelMiddle` × betűméret az alapvonal fölött) esik a vonal
// síkjába. Az alapvonal számolt, nem `dominant-baseline: central` (a Safari a tspan-re nem örökíti, ott az alapvonal
// ült a vonalon).
export const labelMiddle = .35;
// A vonal feliratának helyigénye a vezetéshez és a rendezéshez (docs/kliens-vezetes-circuit-plan.md 8.): `w` a leghosszabb
// sor szélessége (tördelés nélkül, csak `\n`), `h` a sorok magassága, `mode`: "inline" (a vonalban), "flat" (vízszintesen)
// vagy "above" (a vonal fölött). Felirat nélkül null.
export function wireLabelExtent(edge) {
  const label = edge.label?.trim();
  if (!label) return null;
  const fontSize = edgePaint(edge).labelSize, rows = wrapWireLabel(label, fontSize, 0);
  return {w: Math.max(0, ...rows.map(row => textWidth(row, fontSize))), h: rows.length * fontSize * wireLabelLineHeight,
    mode: edge.labelFlat ? "flat" : edge.labelInLine ? "inline" : "above"};
}
export function wireLabelLayout(geometry, label, paint, inline, flat = false) {
  const {labelPosition: center, angle, from, to, boundsPoints} = geometry;
  const {labelSize: fontSize, labelWeight: fontWeight, lineWidth} = paint;
  const lineHeight = fontSize * wireLabelLineHeight, length = geometry.labelSpan ?? geometry.length;
  const widest = rows => Math.max(0, ...rows.map(row => textWidth(row, fontSize)));
  const centred = rows => rows.map((text, i) => ({text, y: (i - (rows.length - 1) / 2) * lineHeight + labelMiddle * fontSize}));
  const reach = () => Math.max(...boundsPoints.map(point => Math.hypot(point.x - center.x, point.y - center.y))) + 40 + 2 * lineWidth;
  if (flat) {
    const rows = wrapWireLabel(label, fontSize, 0), width = widest(rows), height = rows.length * lineHeight;
    const hx = width / 2 + 6, hy = height / 2 + 3, extent = reach() + hx + hy;
    const clip = `M ${-extent} ${-extent} H ${extent} V ${extent} H ${-extent} Z M ${-hx} ${-hy} H ${hx} V ${hy} H ${-hx} Z`;
    return {transform: `translate(${center.x} ${center.y})`, rows: centred(rows), fontSize, fontWeight, width, height, clip};
  }
  const transform = `translate(${center.x} ${center.y}) rotate(${angle})`;
  const above = () => {
    const rows = wrapWireLabel(label, fontSize, .9 * length), width = widest(rows);
    const base = geometry.labelClearance(width / 2) - lineWidth / 2 - 10 - (fontSize - 14) / 4;
    return {transform, rows: rows.map((text, i) => ({text, y: base - (rows.length - 1 - i) * lineHeight})), fontSize, fontWeight,
      width, height: rows.length * lineHeight};
  };
  if (!inline) return above();
  const radians = angle * Math.PI / 180;
  const cosine = Math.cos(radians), sine = Math.sin(radians);
  const distanceAlongLabel = point => Math.abs((point.x - center.x) * cosine + (point.y - center.y) * sine);
  const room = Math.min(distanceAlongLabel(from), distanceAlongLabel(to));
  const padding = Math.min(8, Math.max(2, room / 5));
  const rows = wrapWireLabel(label, fontSize, .8 * length), width = widest(rows);
  // A vonalban kért felirat mindig a vonal síkjában marad (rövid vonalon is: a vonal a felirat alatt megszakad); a
  // betűarányokat nem nyomjuk össze.
  const gap = width / 2 + padding, extent = reach();
  const clip = `M ${-extent} ${-extent} H ${-gap} V ${extent} H ${-extent} Z M ${gap} ${-extent} H ${extent} V ${extent} H ${gap} Z`;
  return {transform, rows: centred(rows), fontSize, fontWeight, width, height: rows.length * lineHeight, clip};
}

export function arrowLength(width) {
  return Math.min(width * 6.75, 13.5 + (width - 2) * 2);
}

export function arrowTransform(tip, toward, length) {
  const angle = Math.atan2(tip.y-toward.y,tip.x-toward.x)*180/Math.PI;
  return `translate(${tip.x} ${tip.y}) rotate(${angle}) scale(${length})`;
}

// Adatvonal: táblázatot (vagy CSV-t) és grafikont, illetve struktúra-forrást (.json) és struktúra-konténert összekötő vonal. Nem tárolt
// tulajdonság, a két végpont adja (Rendering.swift isDataLink). Nyíl helyett mindkét végén félkorong áll.
export const isGridType = type => type === "table" || type === "csv";
// Struktúra-forrás: szövegfájl-doboz a struktúra-konténer forrásformátumával (structure-boxes.js `formats`: .json, .swift). Model.swift Idea.isStructureSource párja.
export const structureSourcePattern = /\.(json|swift)$/i;
export const isStructureFileNode = node => Boolean(node?.file) && (node.type === "code" || node.type === "text")
  && structureSourcePattern.test(node.file.filename ?? node.file.asset ?? "");
export function isDataLink(edge, node) {
  const a = node(edge.source), b = node(edge.target?.node);
  return Boolean(a && b) && ((a.type === "chart" && isGridType(b.type)) || (b.type === "chart" && isGridType(a.type))
    || (Boolean(a.structure) && isStructureFileNode(b)) || (Boolean(b.structure) && isStructureFileNode(a)));
}
// A félkorong az egységnyi nyíl koordinátáiban (a csúcs az origó): a lapos oldala a doboz oldalára simul, a domború
// a vonal felé néz. A doboznak azt az oldalát követi, amelyiken a végpont van, nem a vonal irányát.
// A doboz `toward` felé eső oldalának közepe (Rendering.swift sideMidpoint).
export function sideMidpoint(node, toward) {
  const dx = (toward.x - node.position.x) / (node.width / 2), dy = (toward.y - node.position.y) / (node.height / 2);
  return Math.abs(dx) >= Math.abs(dy)
    ? {x: node.position.x + (dx < 0 ? -1 : 1) * node.width / 2, y: node.position.y}
    : {x: node.position.x, y: node.position.y + (dy < 0 ? -1 : 1) * node.height / 2};
}
export const plugPath = "M0 -.5A.5 .5 0 0 0 0 .5Z";
export const plugSize = width => Math.max(16, width * 6);
export function plugTransform(node, tip, width) {
  const dx = (tip.x - node.position.x) / (node.width / 2), dy = (tip.y - node.position.y) / (node.height / 2);
  const normal = Math.abs(dx) >= Math.abs(dy) ? {x: dx < 0 ? -1 : 1, y: 0} : {x: 0, y: dy < 0 ? -1 : 1};
  return arrowTransform(tip, {x: tip.x + normal.x, y: tip.y + normal.y}, plugSize(width));
}

export function wireArrow(tip, toward, width, visible, limit = Infinity) {
  const dx = toward.x - tip.x, dy = toward.y - tip.y;
  const distance = Math.hypot(dx, dy);
  const length = Math.min(arrowLength(width), distance, limit);
  // A vonal 1 egységgel a nyílhegy alá lóg (különben a talpánál fél-egy képpontos rés látszik); a nyílhegy helye nem változik.
  const ratio = visible && distance ? Math.max(0, length - 1) / distance : 0;
  return {visible, transform: arrowTransform(tip, toward, length),
    base: {x: tip.x + dx * ratio, y: tip.y + dy * ratio}};
}

// A vonal két nyílhegye és a vonal rövidített végpontjai: a vonal a nyílhegy talpáig (`base`) tart, nem a csúcsáig.
// Két nyílhegy rövid, egyenes vonalon legfeljebb a fél hosszig ér. A szerkesztő és a megtekintő közös számítása;
// a szerveroldali párja: Rendering.swift (`head`).
export function wireHeads({from, to, sourceToward, targetToward, bent}, {width, startArrow, endArrow}) {
  const limit = bent || !(startArrow && endArrow) ? Infinity : Math.hypot(to.x - from.x, to.y - from.y) / 2;
  return {source: wireArrow(from, sourceToward, width, startArrow, limit),
    target: wireArrow(to, targetToward, width, endArrow, limit)};
}

export function taperedArc({from, to, arc}, {width, dash, startArrow, endArrow}) {
  if (!arc || dash || !(startArrow || endArrow)) return null;
  const span = Math.hypot(to.x - from.x, to.y - from.y);
  const source = wireArrow(from, arc, width, startArrow, span * .4);
  const target = wireArrow(to, arc, width, endArrow, span * .4);
  const start = source.base, end = target.base;
  const sample = t => {
    const u = 1 - t;
    return {x: u*u*start.x + 2*u*t*arc.x + t*t*end.x, y: u*u*start.y + 2*u*t*arc.y + t*t*end.y};
  };
  const steps = 32;
  let previous = start;
  const lengths = [0];
  for (let i = 1; i <= steps; i++) {
    const point = sample(i / steps);
    lengths.push(lengths[i - 1] + Math.hypot(point.x - previous.x, point.y - previous.y));
    previous = point;
  }
  let segment = 1;
  const sections = Array.from({length: steps + 1}, (_, i) => {
    const progress = i / steps;
    const distance = progress * lengths[steps];
    while (segment < steps && lengths[segment] < distance) segment++;
    const length = lengths[segment] - lengths[segment - 1];
    const t = length ? (segment - 1 + (distance - lengths[segment - 1]) / length) / steps : progress;
    const dx = (1 - t) * (arc.x - start.x) + t * (end.x - arc.x);
    const dy = (1 - t) * (arc.y - start.y) + t * (end.y - arc.y);
    const tangent = Math.hypot(dx, dy) || 1;
    const weight = startArrow && endArrow ? Math.abs(2 * progress - 1) : startArrow ? 1 - progress : progress;
    const radius = Math.min(width, span * .3) / 2 * (.25 + .75 * weight);
    return {point: sample(t), x: -dy / tangent * radius, y: dx / tangent * radius};
  });
  function outline(scale = 1) {
    const side = direction => sections.map(({point, x, y}) =>
      `${point.x + x * scale * direction} ${point.y + y * scale * direction}`);
    return "M " + [...side(1), ...side(-1).reverse()].join(" L ") + " Z";
  }
  return {outline, ends: {source, target}};
}

// Becsült betűszélesség em-ben; a böngészőben mért rendszer-, talpas és kézírásos betűkhöz kalibrálva,
// kis ráhagyással (Rendering.swift letterWidth párja; a két oldalnak pontosan egyeznie kell).
function letterWidth(letter, monospace = false) {
  if (monospace) return 0.62;
  if (letter === " ") return 0.28;
  if (letter === "…") return 0.85;
  if ("ilIjf.,:;!|'`".includes(letter)) return 0.3;
  if ("tr()[]-/\"".includes(letter)) return 0.38;
  if ("MW@#%&".includes(letter)) return 0.88;
  if (letter === "m" || letter === "w") return 0.82;
  if (letter >= "0" && letter <= "9") return 0.6;
  const lower = letter.toLowerCase(), upper = letter.toUpperCase();
  if (lower !== upper) return letter === lower ? 0.55 : 0.7;
  return 0.65;
}
const boldFactor = 1.07;
// A téma betűcsaládja rögzített szélességű-e (az első megnevezett család alapján).
export function isMonospaceFont(family) {
  return /mono|menlo|courier|consolas/i.test(String(family ?? "").split(",")[0]);
}
// Kis betű ráhagyása: a rendszerbetű (SF) kis méreten arányosan szélesebb (méretfüggő betűköz; Chrome-ban mérve
// 16 → 10 px között kb. 6,5%), a becslés pedig méretfüggetlen – 16 px alatt méretpontonként 1,1% ráhagyás, különben a
// kisebb betűméretre váltott, addig tördelt szöveg egy sorba kerülne és kilógna a dobozból. Rendering.swift
// smallTextScale párja; az egyenközű betűre nem vonatkozik.
const smallTextScale = size => 1 + Math.max(0, 16 - size) * 0.011;
function letterMeasure(size, bold, monospace) {
  const scale = size * smallTextScale(size);
  return (letter, format) => {
    const mono = monospace || !!format?.code;
    return letterWidth(letter, mono) * (mono ? size : scale) * (bold || format?.bold ? boldFactor : 1);
  };
}
// Egyszerű (formázatlan) szöveg sorainak száma `width` szélességre tördelve, a dobozszöveg tördelőjével és betűbecslőjével
// (labelLayout párja): soronként a forrás sortörései, üres sor is egy sor. A struktúra-konténer dobozméretéhez.
function wrappedRows(text, size, width, {monospace = false} = {}) {
  const measure = letterMeasure(Math.round(size), false, monospace);
  let rows = 0;
  for (const line of String(text ?? "").split("\n")) rows += Math.max(1, wrapRuns([{text: line}], width, false, measure).length);
  return rows;
}
function textWidth(value, size, {bold = false, monospace = false} = {}) {
  const measure = letterMeasure(size, bold, monospace);
  let width = 0;
  for (const letter of value) width += measure(letter);
  return width;
}


// A doboz neve (`name`, docs/node-types.md „Név”) a doboz fölött, mint a fájlnév: félkövér, a doboz szélességére
// (8 képpont ráhagyással) tördelve, a szöveg igazításával. Struktúra-konténernél utána halvány jel: `[]` tömb, `{}`
// objektum (`list`). Rendering.swift nameLayout párja; pontosan egyezniük kell (Tests/Fixtures/text-flow.json).
export const nameStyle = {size: 13, line: 17, gap: 4};
// Előtte halvány jel is állhat (`nameNote`, pl. Swift-forrásnál `let` / `var` / `ƒ`).
// Előnézetes (linkes) dobozon a doboz fölött a link felirata áll: a név fölötte, `lift` képponttal feljebb
// (Rendering.swift nameLayout).
export const previewNameLift = 20;
// `rank`: példány jele: {total, rank} – hány példány van, és ez hányadik (a szerkesztő számolja; null: nincs jel).
// Alapértelmezése a tárolt `no`-ból becsült jel: csak helyfoglaláshoz (rendezés, a lap határa).
const roughRank = node => node?.instance && node.no ? {total: node.no, rank: node.no} : null;
export function nameLayout(node, rank = roughRank(node)) {
  if (node?.type !== "box" && node?.type !== "preview") return null;
  const name = (node.name ?? "").trim(), note = (node.nameNote ?? "").trim() || null;
  // Példány: a név után halványan [összes/sorszám] (Rendering.swift nameLayout).
  const marker = node.list != null ? (node.list ? "[]" : "{}") : node.type === "box" && rank ? "[" + rank.total + "/" + rank.rank + "]" : null;
  if (!name && !marker && !note) return null;
  const display = [note, name, marker].filter(Boolean).join(" ");
  const rows = wrapRuns([{text: display, format: undefined}], Math.max(24, node.width - 8), false, letterMeasure(nameStyle.size, true, false));
  const lines = rows.map(row => row.pieces.map(piece => piece.text).join(""));
  const lift = node.type === "preview" ? previewNameLift : 0;
  return {lines, height: lines.length * nameStyle.line + nameStyle.gap + lift, marker, note, lift};
}

// Tördelés becsült szélesség szerint: `width(betű, formátum)` adja egy betű szélességét, `limit` a sor szélessége.
// Alapértelmezésben minden betű 1 széles, így `limit` oszlopszám (CanvasMarkdown.swift wrapMarkdown párja).
// `limit`: a sor szélessége, vagy függvény, amely soronként ad helyet ({x, width, skip}; lásd textSlot) – ekkor a sor
// a kapott helyet a `slot` mezőben viszi tovább.
// A szavak közti szóközök mind megmaradnak (két szóköz két szóköz széles, mint szerkesztéskor); a sor elején és a
// tördelés helyén álló szóközök elmaradnak.
function wrapRuns(runs, limit, preformatted, width = () => 1) {
  const rows = [];
  let line = [];
  let word = [];
  let used = 0;
  let lastFormat;
  const flowing = typeof limit === "function";
  let slot = null;
  // A sor helyét az első tartalma előtt (legkésőbb a lezárásakor) kérjük el, soronként egyszer.
  const cap = () => flowing ? (slot ??= limit()).width : limit;

  function endLine(wrapped = false) {
    if (line.length) {
      if (flowing) { cap(); rows.push({pieces: line, wrapped, width: used, slot}); slot = null; }
      else rows.push({pieces: line, wrapped, width: used});
    }
    line = [];
    used = 0;
    lastFormat = undefined;
  }

  function append(letter, format, size) {
    if (line.length && lastFormat === format) line.at(-1).text += letter;
    else line.push({text: letter, format});
    lastFormat = format;
    used += size;
  }

  let spaces = 0;   // a szó előtti szóközök száma
  function endWord() {
    if (!word.length) return;
    let wordWidth = 0;
    for (const [, , size] of word) wordWidth += size;
    if (used > 0) {
      const gap = width(" ", undefined) * Math.max(1, spaces);
      if (used + gap + wordWidth > cap()) endLine(true);
      else append(" ".repeat(Math.max(1, spaces)), undefined, gap);
    }
    for (const [letter, format, size] of word) {
      if (used > 0 && used + size > cap()) endLine(true);
      append(letter, format, size);
    }
    word = [];
    spaces = 0;
  }

  for (const run of runs) {
    for (const letter of run.text) {
      if (preformatted) {
        if (letter === "\n") {
          if (!line.length) line.push({text: "", format: run.format});
          endLine();
        } else {
          const size = width(letter, run.format);
          if (used > 0 && used + size > cap()) endLine(true);
          append(letter, run.format, size);
        }
      } else if (letter === "\n") {
        endWord();
        endLine();
        spaces = 0;
      } else if (/\s/.test(letter)) {
        endWord();
        spaces++;
      } else {
        word.push([letter, run.format, width(letter, run.format)]);
      }
    }
  }
  endWord();
  endLine();
  return rows;
}

// Körbefuttatott szöveg egy sorának helye (Rendering.swift textSlot párja; pontosan egyezniük kell). A címketerület
// `width` széles, a sor `top`-tól `height` magas; az akadályok a címketerület bal felső sarkához mért téglalapok. A sor a
// legszélesebb szabad szakaszt kapja; ha az túl keskeny, lejjebb csúszik az útban lévő akadály alá (`skip`).
export function textSlot(obstacles, width, top, height, indent) {
  const start = top;
  const least = Math.min(width - indent, Math.max(40, height * 2));
  for (let attempt = 0; attempt <= obstacles.length; attempt++) {
    const blocking = obstacles.filter(o => o.top < top + height && o.bottom > top);
    let free = [[indent, width]];
    for (const o of blocking) {
      free = free.flatMap(([a, b]) => o.right <= a || o.left >= b ? [[a, b]]
        : [[a, Math.min(b, o.left)], [Math.max(a, o.right), b]].filter(([from, to]) => to > from));
    }
    let best = null;
    for (const part of free) if (!best || part[1] - part[0] > best[1] - best[0]) best = part;
    if (best && best[1] - best[0] >= least) return {x: best[0], width: best[1] - best[0], skip: top - start};
    if (!blocking.length) break;
    top = Math.max(top + 1, Math.min(...blocking.map(o => o.bottom)));
  }
  return {x: indent, width: width - indent, skip: top - start};
}

function shortenLine(line, width, measure) {
  let remaining = width - measure("…", undefined);
  const runs = [];
  let used = 0;
  for (const run of line.runs ?? [{text: line.text}]) {
    let prefix = "";
    for (const letter of run.text) {
      const size = measure(letter, run.format);
      remaining -= size;
      if (remaining < 0) break;
      used += size;
      prefix += letter;
    }
    if (prefix) runs.push({...run, text: prefix});
    if (remaining < 0) break;
  }
  runs.push({text: "…"});
  return {...line, text: runs.map(run => run.text).join(""), runs: line.runs ? runs : undefined, wrapped: false,
    width: used + measure("…", undefined)};
}

// Egysoros felirat (link, fájlnév, címke): ha nem fér el, „…”-tal rövidül. Nincs tördelés, nincs összenyomás.
export function fitCaption(text, size, available) {
  const measure = letterMeasure(size, false, false);
  if (textWidth(text, size) <= available) return text;
  return shortenLine({text, size}, available, measure).text;
}

// Címsor mérete az alapméret arányában (Rendering.swift headingScale).
export const headingScale = level => ({1: 1.6, 2: 1.3}[level] ?? 1.15);

// Doboz szövegének elrendezése; a Rendering.swift ideaDrawing/nodeSVG párja (docs/node-types.md, Text képesség).
// `obstacles`: a konténer szövegét kikerülendő gyermekdobozok ({x, y, width, height}; x, y a doboz közepéhez mérve).
export function labelLayout(node, blocks = [], obstacles = []) {
  // NAGYBETŰS: a tördelés előtt, mert a nagybetűs szöveg szélesebb (Rendering.swift ideaDrawing).
  if (node.uppercase) blocks = blocks.map(block => ({...block, runs: block.runs.map(run => ({...run, text: run.text.toLocaleUpperCase("hu")}))}));
  if (node.type !== "box" && node.type !== "preview") return {width: node.width, height: node.height, lines: []};
  // .web doboz: az előnézeti kép tölti ki, a szöveg csak buboréksúgóban jelenik meg (Rendering.swift ideaDrawing).
  // Linkes doboz előnézettel (Rendering.swift fillsWithPreview): .web mindig, munkalap/külső link ha nincs kikapcsolva.
  if (node.link && (node.link.kind === "web" || !node.staticPreview)) return {width: node.width, height: node.height, extentX: node.width / 2, extentY: node.height / 2,
    overflow: node.type === "preview" ? false : Boolean(node.text?.trim()), lines: [], labelWidth: node.width, iconSpace: 0, previewSpace: node.height, webPreview: true};
  const width = node.width, height = node.height;
  const area = labelArea(node), labelWidth = area.width;
  const iconSpace = 0;  // a link felirata a doboz alatt, a dobozon kívül áll
  const previewSpace = 0;  // előnézet csak teljes kitöltéssel
  const labelHeight = area.height - iconSpace - previewSpace;
  const strong = false;  // a Félkövér gomb megszűnt
  const fonts = currentGraphics().fonts ?? defaultFonts;
  const monospace = isMonospaceFont(fonts[Math.min(Math.max((node.font ?? 1) - 1, 0), fonts.length - 1)]);
  const measureFor = line => letterMeasure(line.size, line.weight >= 700, monospace || line.code);
  // Körbefuttatás: az akadályok a címketerület bal felső sarkához mérve, térközzel (fent és lent 8, két oldalt 18 képpont).
  const flow = obstacles.length > 0;
  const margin = 8, sideMargin = 18;
  const blocked = obstacles.map(o => ({
    left: o.x - area.x - o.width / 2 - sideMargin + labelWidth / 2, right: o.x - area.x + o.width / 2 + sideMargin + labelWidth / 2,
    top: o.y - o.height / 2 - margin + Math.max(0, labelHeight) / 2, bottom: o.y + o.height / 2 + margin + Math.max(0, labelHeight) / 2,
  }));
  const room = line => line.slotWidth ?? labelWidth - line.indent;

  // `start`: körbefuttatásnál a szöveg kezdete a címketerület tetejétől (függőleges igazítás).
  function makeLines(base, start = 0) {
    const lines = [];
    let cursor = start;
    blocks.forEach((block, index) => {
      const heading = block.kind === "heading";
      let size = heading ? base * headingScale(block.level) * (strong ? 1.1 : 1) : base;
      if (!node.fitText) size = Math.round(size);
      const weight = heading ? (strong ? 900 : 700) : (strong ? 650 : 400);
      const indent = Math.max(0, (block.indent ?? 0) - 1) * base * 1.2;
      const code = block.kind === "code";
      const runs = block.kind === "quote" ? [{text: "› "}, ...block.runs] : block.runs;
      const measure = letterMeasure(size, weight >= 700, monospace || code);
      const blank = (block.blankLines ?? 0) * base * 1.25;
      let first = true;
      const limit = !flow ? labelWidth - indent : () => {
        const lead = first ? blank : 0;
        first = false;
        const slot = textSlot(blocked, labelWidth, cursor + lead, size * 1.25, indent);
        cursor += lead + slot.skip + size * 1.25;
        return slot;
      };
      wrapRuns(runs, limit, code, measure).forEach(({pieces, wrapped, width, slot}, row) => {
        // Ahány üres sor van a forrásban, annyi üres sor marad a dobozon is.
        const gap = (row === 0 ? blank : 0) + (slot?.skip ?? 0);
        // Címsor sosem sorkizárt: a vízszintes igazítást (bal / közép / jobb) követi, sorkizárt szövegű dobozban is.
        lines.push({justify: node.justified && !code && !heading, wrapped, runs: pieces, text: pieces.map(piece => piece.text).join(""),
          size, weight, indent, code, width, color: node.textColor, step: size * 1.25 + gap, gap,
          slotX: slot?.x, slotWidth: slot?.width});
      });
    });
    return lines;
  }

  let lines;
  const ink = inkFitted(node), inkOf = rows => inkSpan(rows, line => line.step);
  if (node.fitText) {
    let low = 1, high = Math.floor(labelHeight / (ink ? 0.5 : 1.25));
    lines = makeLines(1);
    while (low <= high) {
      const size = Math.floor((low + high) / 2);
      const candidate = makeLines(size);
      if ((ink ? (inkOf(candidate)?.height ?? 0) : candidate.reduce((sum, line) => sum + line.step, 0)) <= labelHeight &&
          candidate.every(line => line.width <= room(line))) {
        lines = candidate;
        low = size + 1;
      } else high = size - 1;
    }
  } else lines = makeLines(node.fontSize ?? 16);

  const available = Math.max(0, labelHeight);
  const rank = {top: 0, bottom: 1}[node.verticalAlignment] ?? 0.5;
  // Körbefuttatás függőleges igazítással: a sorok helye a kezdőponttól függ (más magasságban más dobozok vannak útban),
  // ezért néhány lépésben közelítünk: a szöveg ott kezdődjön, ahonnan a magassága szerint középre / alulra kerül.
  // (Rendering.swift ideaDrawing ugyanígy számol.) Szövegillesztésnél (fitText) a szöveg felül kezdődik.
  let flowStart = 0;
  if (flow && rank > 0 && !node.fitText) {
    const tall = rows => rows.reduce((sum, line) => sum + line.step, 0);
    // 1. A kezdőpont közelítése: onnan induljon, ahonnan a saját magassága szerint középre / alulra kerül.
    for (let attempt = 0; attempt < 3; attempt++) {
      const next = Math.max(0, Math.round((available - tall(lines)) * rank));
      if (next === flowStart) break;
      flowStart = next;
      lines = makeLines(node.fontSize ?? 16, flowStart);
    }
    // 2. Ha lejjebb kezdve több akadály kerül útba és a szöveg kilógna, annyival feljebb kezdődik, amennyivel kilóg.
    for (let attempt = 0; attempt < 8 && flowStart > 0 && flowStart + tall(lines) > available; attempt++) {
      flowStart = Math.max(0, flowStart - Math.ceil(flowStart + tall(lines) - available));
      lines = makeLines(node.fontSize ?? 16, flowStart);
    }
  }
  // A látható részükkel illesztett sorok mind kiférnek (a sorközük túlnyúlhat a dobozon).
  const inkBlock = ink ? inkOf(lines) : null, inkFits = !!inkBlock && inkBlock.height <= available;
  const visible = [];
  let remaining = available - flowStart;
  for (const line of lines) {
    if (!inkFits && remaining < line.step) break;
    visible.push(line);
    remaining -= line.step;
  }
  const omitted = visible.length < lines.length;
  let overflow = omitted;
  for (let i = 0; i < visible.length; i++) {
    const line = visible[i];
    if (line.width > room(line) || (omitted && i === visible.length - 1)) {
      visible[i] = shortenLine(line, room(line), measureFor(line));
      overflow = true;
    }
  }
  const extra = available - visible.reduce((sum, line) => sum + line.step, 0);
  let offset = -(available + iconSpace + previewSpace) / 2 + previewSpace;
  const positioned = visible.map(line => {
    const top = offset + (flow ? flowStart : inkFits ? (available - inkBlock.height) * rank - inkBlock.from : extra * rank);
    const y = top + (line.gap ?? 0) + line.size * (1.25 / 2 + 0.33);
    offset += line.step;
    const align = line.justify || line.indent > 0 ? "left" : node.alignment ?? "center";
    const left = -labelWidth / 2 + (line.slotX ?? line.indent), span = room(line);
    const x = area.x + (line.slotWidth === undefined ? (align === "left" ? left : align === "right" ? labelWidth / 2 : 0)
      : align === "left" ? left : align === "right" ? left + span : left + span / 2);
    // Sorkizárás: csak a tördelt (nem bekezdés-záró) sorok érnek a doboz mindkét széléig; a rövid sor balra zárt marad.
    const justifyWidth = line.justify && line.wrapped && line.text.includes(" ") && line.width < room(line)
      ? room(line) : undefined;
    return {...line, x, y, anchor: {left: "start", center: "middle", right: "end"}[align], justifyWidth};
  });
  return {width, height, extentX: width / 2, extentY: height / 2, overflow, lines: positioned, labelWidth, iconSpace, previewSpace};
}

// Doboz szövegének elrendezése a dobozon szerkesztéshez (editor.js renderCodeEdit): a nyers szöveg sorai ugyanazzal a
// tördeléssel, betűmérettel, körbefuttatással és függőleges igazítással, mint megjelenítéskor (labelLayout), de
// - minden karakter megmarad (a sor végi szóköz és a sortörés az előző sorhoz tartozik), így a sorok a forrás
//   [from, to) szakaszai, és összefűzve a teljes szöveget adják;
// - nincs csonkítás: a dobozból kilógó sorok is megvannak (szerkesztéskor a szöveg görgethető);
// - a markdown jelölés nyersen látszik; a betű a megjelenítésé (a doboz betűtípusa, alapmérete), a címsor (`#`) sora a
//   megjelenítés címsorméretén, félkövéren (headingScale), a kerítéses kódblokk sora egyenközű betűvel.
// Eredmény: {size, labelWidth, labelHeight, fixed, top, rows: [{from, to, x, width, gap, size, weight, code}]}; `top`: az első
// sor távolsága a címketerület tetejétől, `x` / `width`: a sor helye a címketerületen belül, `gap`: a sor fölötti térköz,
// `size` / `weight` / `code`: a sor betűje.
// `source`: forrásnézet (a „Markdown forrásnézetben” beállítás; Rendering.swift sourceLabelLines párja): egyenközű,
// egyforma méretű betű, a tárolt betűk (nagybetűsítés nélkül).
export function editLabelLayout(node, text = "", obstacles = [], {source = false} = {}) {
  const area = labelArea(node), labelWidth = area.width, labelHeight = Math.max(0, area.height);
  const fonts = currentGraphics().fonts ?? defaultFonts;
  const rawSource = source;
  const monospace = source || isMonospaceFont(fonts[Math.min(Math.max((node.font ?? 1) - 1, 0), fonts.length - 1)]);
  const flow = obstacles.length > 0;
  const margin = 8, sideMargin = 18;
  const blocked = obstacles.map(o => ({
    left: o.x - area.x - o.width / 2 - sideMargin + labelWidth / 2, right: o.x - area.x + o.width / 2 + sideMargin + labelWidth / 2,
    top: o.y - o.height / 2 - margin + labelHeight / 2, bottom: o.y + o.height / 2 + margin + labelHeight / 2,
  }));
  const upper = letter => node.uppercase && !source ? letter.toLocaleUpperCase("hu") : letter;

  function makeRows(base, start = 0) {
    const rows = [];
    let cursor = start, fits = true, from = 0, fence = false;
    for (const source of text.split("\n")) {
      const end = from + source.length, last = end >= text.length;
      const next = last ? end : end + 1;   // a sortörés a bekezdés utolsó sorához tartozik
      // A sor betűje: címsor (1–6 `#` és szóköz) nagyobb és félkövér, a kerítéses kódblokk egyenközű (labelLayout).
      const fenceLine = !source.match(/^ {0,3}(```|~~~)/) ? false : (fence = !fence, true);
      const code = !rawSource && (fence || fenceLine), level = rawSource || code ? 0 : source.match(/^ {0,3}(#{1,6})(?=[ \t]|$)/)?.[1].length ?? 0;
      const size = level ? (node.fitText ? base * headingScale(level) : Math.round(base * headingScale(level))) : base;
      const weight = level ? 700 : 400;
      const measure = letterMeasure(size, weight >= 700, monospace || code), step = size * 1.25, space = measure(" ");
      const letterSize = letter => { let total = 0; for (const part of upper(letter)) total += measure(part); return total; };
      if (!source.trim()) {
        // Üres sor: helyet foglal, de nem kerül ki semmit (labelLayout: a blokk előtti üres sorok).
        rows.push({from, to: next, x: 0, width: labelWidth, gap: 0, used: 0, size, weight, code, step, blank: true});
        cursor += step;
        from = next;
        continue;
      }
      let row = from, used = 0, slot = null;
      const place = () => {
        if (!flow) return labelWidth;
        if (!slot) { slot = textSlot(blocked, labelWidth, cursor, step, 0); cursor += slot.skip + step; }
        return slot.width;
      };
      const endRow = to => {
        const width = place();
        if (used > width) fits = false;
        rows.push({from: row, to, x: slot?.x ?? 0, width, gap: slot?.skip ?? 0, used, size, weight, code, step});
        if (!flow) cursor += step;
        row = to; used = 0; slot = null;
      };
      // Szavanként, a wrapRuns szabályai szerint; `at`: a szó kezdete a forrásban.
      let at = from, word = [], wordWidth = 0, spaces = 0;
      const endWord = () => {
        if (!word.length) return;
        if (used > 0) {
          // A szavak közti összes szóköz számít (wrapRuns), egy összegként.
          const gap = space * Math.max(1, spaces);
          if (used + gap + wordWidth > place()) endRow(at);
          else used += gap;
        }
        let index = at;
        for (const [letter, size] of word) {
          if (used > 0 && used + size > place()) endRow(index);
          used += size;
          index += letter.length;
        }
        word = []; wordWidth = 0; spaces = 0;
      };
      let index = from;
      for (const letter of source) {
        if (/\s/.test(letter)) { endWord(); spaces++; }
        else {
          if (!word.length) at = index;
          const size = letterSize(letter);
          word.push([letter, size]);
          wordWidth += size;
        }
        index += letter.length;
      }
      endWord();
      endRow(next);
      from = next;
    }
    // A szöveg végi üres sorok (pl. a záró sortörés után) nem számítanak a magasságba: a megjelenítés sem rajzolja
    // őket, így szerkesztésbe lépve a szöveg nem ugrik fel (és illesztett dobozban a betű sem kisebb). Csupa üres sornál
    // (üres szöveg) a kurzor sora számít.
    let counted = rows.length;
    while (counted > 0 && rows[counted - 1].blank) counted--;
    if (!counted) counted = rows.length;
    return {rows, fits, height: rows.slice(0, counted).reduce((sum, line) => sum + line.step + line.gap, 0)};
  }

  let size = node.fitText ? 1 : Math.round(node.fontSize ?? 16), made;
  // Keret nélküli illesztett szöveg: a betűk látható részével (labelLayout, inkSpan); forrásnézetben nem.
  const ink = inkFitted(node) && !rawSource;
  const inkOf = result => inkSpan(result.rows.map(row => ({text: upper(text.slice(row.from, row.to)), size: row.size, gap: row.gap, step: row.step})),
    row => row.step + row.gap);
  if (node.fitText) {
    let low = 1, high = Math.floor(labelHeight / (ink ? 0.5 : 1.25));
    made = makeRows(1);
    while (low <= high) {
      const middle = Math.floor((low + high) / 2), candidate = makeRows(middle);
      // Látható betű nélkül (üres vagy csak szóköz): a sormagasság számít, különben a méret a keresés felső határára
      // (a doboz kétszerese) ugrana, és az üres sor kurzora messze túlnyúlna a dobozon.
      const inked = ink && inkOf(candidate);
      if ((inked ? inked.height : candidate.height) <= labelHeight && candidate.fits) { made = candidate; size = middle; low = middle + 1; }
      else high = middle - 1;
    }
  } else made = makeRows(size);
  const rank = {top: 0, bottom: 1}[node.verticalAlignment] ?? 0.5;
  // Körbefuttatás függőleges igazítással: a kezdőpont közelítése, mint a labelLayoutban.
  let flowStart = 0;
  if (flow && rank > 0 && !node.fitText) {
    for (let attempt = 0; attempt < 3; attempt++) {
      const next = Math.max(0, Math.round((labelHeight - made.height) * rank));
      if (next === flowStart) break;
      flowStart = next;
      made = makeRows(size, flowStart);
    }
    for (let attempt = 0; attempt < 8 && flowStart > 0 && flowStart + made.height > labelHeight; attempt++) {
      flowStart = Math.max(0, flowStart - Math.ceil(flowStart + made.height - labelHeight));
      made = makeRows(size, flowStart);
    }
  }
  // Látható részükkel illesztett sorok: a felső sor teteje lehet a címketerület fölött is (a sorköz túlnyúlik), `top` negatív.
  // `fixed`: a betűk mind kiférnek, a szerkesztő nem görgethető (a sorközök túlnyúlása nem görgetnivaló; editor.js
  // renderCodeEdit).
  const inkBlock = ink ? inkOf(made) : null, inkFits = !!inkBlock && inkBlock.height <= labelHeight;
  return {size, labelWidth, labelHeight, labelX: area.x, fixed: inkFits, top: flow ? flowStart : inkFits ? (labelHeight - inkBlock.height) * rank - inkBlock.from : Math.max(0, (labelHeight - made.height) * rank),
    rows: made.rows.map(({from, to, x, width, gap, size, weight, code}) => ({from, to, x, width, gap, size, weight, code}))};
}

// Markdown forrásnézet a vásznon (Rendering.swift sourceLabelLines párja, egyezésüket a
// Tests/Fixtures/source-layout.json őrzi): a szerkesztéskor látott sorok (editLabelLayout `source` módja) álló szövegként,
// balra zárva, egyenközű betűvel; a sorok szakaszai a színezés fajtáját viszik (`kind`, a `hl-` osztály betűje).
// `tokens`: a teljes szöveg színezési szakaszai (Public/highlight markdown nyelve). Ami nem fér ki, lemarad (`overflow`).
// `null`: a doboz nem szöveges (előnézettel kitöltött linkes doboz, nem doboz) – ott a rendes elrendezés marad.
export function sourceLabelLayout(node, text = "", obstacles = [], tokens = []) {
  if (node.type !== "box" || (node.link && (node.link.kind === "web" || !node.staticPreview))) return null;
  const shown = text;
  const made = editLabelLayout(node, shown, obstacles, {source: true});
  const step = made.size * 1.25, top = -made.labelHeight / 2;
  const lines = [];
  let cursor = made.top, overflow = shown !== text, token = 0, lastRow = null;
  for (const row of made.rows) {
    const rowTop = cursor + row.gap;
    if (rowTop + step > made.labelHeight) { overflow = true; break; }
    cursor = rowTop + step;
    lastRow = row;
    const end = row.to > row.from && shown[row.to - 1] === "\n" ? row.to - 1 : row.to;
    const runs = [];
    while (token < tokens.length && tokens[token].end <= row.from) token++;
    for (let at = row.from, index = token; at < end;) {
      const next = tokens[index];
      if (!next || next.start >= end) { runs.push({text: shown.slice(at, end)}); break; }
      if (next.start > at) { runs.push({text: shown.slice(at, next.start)}); at = next.start; continue; }
      const stop = Math.min(next.end, end);
      runs.push({text: shown.slice(at, stop), kind: next.kind});
      at = stop;
      if (next.end <= end) index++;
    }
    lines.push({text: shown.slice(row.from, end), runs, x: made.labelX - made.labelWidth / 2 + row.x, y: top + rowTop + made.size * (1.25 / 2 + 0.33),
      anchor: "start", size: made.size, weight: 400, gap: row.gap, step: step + row.gap, source: true});
  }
  // Ami nem fér ki, az lemarad: az utolsó látható sor végén „…” jelzi (a sor végi szóközök nélkül; ha a jel nem fér el
  // mellette, az utolsó betű(k) helyén). Rendering.swift sourceLabelLines ugyanígy.
  if (overflow && lines.length && lastRow) {
    const last = lines.at(-1), room = Math.max(1, Math.floor(lastRow.width / (0.62 * made.size) + 1e-6));
    let keep = Math.min(Array.from(last.text.replace(/[ \t\u00a0]+$/, "")).length, room - 1);
    const runs = [];
    for (const run of last.runs) {
      if (keep <= 0) break;
      const letters = Array.from(run.text), part = letters.slice(0, keep).join("");
      keep -= Math.min(keep, letters.length);
      runs.push(run.kind ? {text: part, kind: run.kind} : {text: part});
    }
    runs.push({text: "…"});
    last.runs = runs;
    last.text = runs.map(run => run.text).join("");
  }
  return {width: node.width, height: node.height, extentX: node.width / 2, extentY: node.height / 2, overflow, lines,
    labelWidth: made.labelWidth, iconSpace: 0, previewSpace: 0, source: true};
}

// A link rövid felirata a dobozon (Rendering.swift linkCaption).
export function linkCaption(link) {
  if (link.kind === "url") { try { return new URL(link.target).host; } catch { return link.target; } }
  if (link.kind === "web") return link.target.split("/").at(-1).replace(/\.web$/, "");
  return link.target;
}

export {textWidth, wrapRuns, wrappedRows};

// Megjegyzés (fájl-, előnézetes, grafikon- és .web doboz) a doboz alatt: sima szöveg, a doboz szélességére tördelve
// (13 képpontos betű, a közös betűszélességekkel; Rendering.swift commentRows). Minden sora látszik (nincs sorkorlát, nincs
// buboréksúgó).
// A megjegyzés szövege: fájl-, előnézetes és grafikondoboznál a `text`, sima doboznál (`type: "box"`) a `comment`
// (Rendering.swift Idea.commentText).
export const commentText = node => (node.file || node.type === "preview" || node.type === "chart" ? node.text : node.type === "box" ? node.comment : "") ?? "";
export function commentRows(node) {
  const limit = Math.max(10, node.width ?? 176), rows = [];
  for (const source of commentText(node).replace(/\r\n?/g, "\n").trim().split("\n")) {
    let line = "";
    for (const word of source.split(" ").filter(Boolean)) {
      const candidate = line ? line + " " + word : word;
      if (!line || textWidth(candidate, 13) <= limit) line = candidate;
      else { rows.push(line); line = word; }
    }
    rows.push(line);
  }
  return rows;
}
// A doboz alatt látható megjegyzés sorai: mind.
export const visibleComment = commentRows;
