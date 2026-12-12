import {displayShape, polygonVertices, capsuleVertices} from "./geometry.js?v=62";

// Positions stay in worksheet coordinates when a node changes parent.
export function ancestors(node, byID) {
  const parents = [];
  while (node.parent) {
    node = byID.get(node.parent);
    if (!node) break;
    parents.push(node);
  }
  return parents;
}

function outline(node) {
  const {x, y} = node.position;
  const w = node.width / 2, h = node.height / 2;
  const vertices = polygonVertices(node.shape, w, h);
  if (vertices) return vertices.map(([dx, dy]) => [x + dx, y + dy]);
  const shape = displayShape(node.shape);
  if (shape === "ellipse") return Array.from({length: 48}, (_, i) => {
    const angle = i * Math.PI / 24;
    return [x+w*Math.cos(angle), y+h*Math.sin(angle)];
  });
  if (shape === "capsule") return capsuleVertices(w, h).map(([dx, dy]) => [x + dx, y + dy]);
  if (shape === "rounded") {
    const r = Math.min(12, w, h);
    return [[w-r,h-r],[-w+r,h-r],[-w+r,-h+r],[w-r,-h+r]].flatMap(([cx,cy], corner) =>
      Array.from({length: 7}, (_, i) => {
        const angle = (corner + i/6) * Math.PI/2;
        return [x+cx+r*Math.cos(angle), y+cy+r*Math.sin(angle)];
      }));
  }
  return [[x-w,y-h],[x+w,y-h],[x+w,y+h],[x-w,y+h]];
}

function area(points) {
  return Math.abs(points.reduce((sum, p, i) => {
    const q = points[(i + 1) % points.length];
    return sum + p[0]*q[1] - q[0]*p[1];
  }, 0)) / 2;
}

export function overlapFraction(node, container) {
  if (Math.abs(node.position.x - container.position.x) * 2 >= node.width + container.width ||
      Math.abs(node.position.y - container.position.y) * 2 >= node.height + container.height) return 0;
  // Gyors út (2026-12-07): téglalap vagy lekerekített konténer, és a doboz befoglaló téglalapja a sarkok lekerekítésén
  // belül van – teljesen benne áll, a sokszögek vágása nem kell (csoport húzásakor dobozonként, képkockánként futott).
  const shape = displayShape(container.shape);
  if (shape !== "ellipse" && !polygonVertices(container.shape, container.width / 2, container.height / 2)) {
    const inset = shape === "capsule" ? Math.min(container.width, container.height) / 2 : shape === "rounded" ? Math.min(12, container.width / 2, container.height / 2) : 0;
    if (Math.abs(node.position.x - container.position.x) + node.width / 2 <= container.width / 2 - inset &&
        Math.abs(node.position.y - container.position.y) + node.height / 2 <= container.height / 2 - inset) return 1;
  }
  let polygon = outline(node);
  const total = area(polygon);
  const clip = outline(container);
  for (let i = 0; i < clip.length && polygon.length; i++) {
    const a = clip[i], b = clip[(i+1) % clip.length];
    const side = p => (b[0]-a[0])*(p[1]-a[1]) - (b[1]-a[1])*(p[0]-a[0]);
    const result = [];
    let previous = polygon.at(-1), previousSide = side(previous);
    for (const point of polygon) {
      const currentSide = side(point);
      if ((previousSide < 0) !== (currentSide < 0)) {
        const t = previousSide / (previousSide - currentSide);
        result.push([previous[0]+t*(point[0]-previous[0]), previous[1]+t*(point[1]-previous[1])]);
      }
      if (currentSide >= 0) result.push(point);
      previous = point;
      previousSide = currentSide;
    }
    polygon = result;
  }
  return area(polygon) / total;
}

// Rajzolási sorrend (alulról felfelé). A konténer és a teljes tartalma egy tömb: ami a konténer fölött van
// és nem a része, az a tartalmát is kitakarja. Testvérek között: előbb a konténerek, aztán a nagyobb doboz.
// A kiemelt rétegben csak a méret számít (a kisebb takarja a nagyobbat).
// `lifted`: az éppen húzott dobozok (a tartalmukkal): húzás közben minden nem kiemelt doboz fölé kerülnek, különben a
// másik konténerbe áthúzott dobozt a később rajzolt konténer eltakarná, amíg el nem engedik (addig a régi konténeré).
// `frozen`: azonosító → terület; a dobozon szerkesztett szöveg dobozát a szerkesztés kezdetekori méretével rendezi, így
// az írás közben növő doboz nem kerül át a DOM-ban más helyre (az áthelyezett elem elvesztené a fókuszt).
export function layerOrder(nodes, elevated, containers, lifted, frozen = null) {
  const area = node => frozen?.get(node.id) ?? node.width*node.height;
  const bySize = (a, b) => area(b) - area(a);
  const siblings = (a, b) => Number(containers.has(b.id)) - Number(containers.has(a.id)) || bySize(a, b);
  const lower = nodes.filter(node => !elevated.has(node.id));
  const ids = new Set(lower.map(node => node.id));
  const children = new Map();
  for (const node of lower) {
    const parent = node.parent !== node.id && ids.has(node.parent) ? node.parent : "";
    if (!children.has(parent)) children.set(parent, []);
    children.get(parent).push(node);
  }
  const ordered = [], seen = new Set();
  const stack = [...(children.get("") ?? [])].sort(siblings).reverse();
  while (stack.length) {
    const node = stack.pop();
    if (seen.has(node.id)) continue;
    seen.add(node.id);
    ordered.push(node);
    const inner = children.get(node.id);
    if (inner) stack.push(...[...inner].sort(siblings).reverse());
  }
  // Hibás (körkörös) szülőlánc esetén se tűnjön el doboz.
  if (ordered.length < lower.length) ordered.push(...lower.filter(node => !seen.has(node.id)).sort(siblings));
  const resting = lifted?.size ? ordered.filter(node => !lifted.has(node.id)).concat(ordered.filter(node => lifted.has(node.id))) : ordered;
  return resting.concat(nodes.filter(node => elevated.has(node.id)).sort(bySize));
}
