// A helyi menü (gyors eszközök, vászonmenü) háttere: nem téglalap, hanem a gombsorok közös körvonala – a rövidebb sor
// mellett a háttér is rövidebb. A lépcső külső és belső sarka egyformán lekerekített (Tests/Editor/menu-shape.mjs).
export const menuPadding = 5;

// `rows`: a sorok téglalapjai ({left, top, right, bottom}) bármilyen sorrendben; az eredmény SVG-útvonal.
export function rowsOutline(rows, {padding = menuPadding, radius = 8} = {}) {
  const boxes = rows.filter(row => row.right > row.left && row.bottom > row.top).sort((a, b) => a.top - b.top)
    .map(row => ({left: row.left - padding, top: row.top - padding, right: row.right + padding, bottom: row.bottom + padding}));
  if (!boxes.length) return "";
  // Egy oldal töréspontjai fentről lefelé: a szélesebb sor a saját aljáig, illetve tetejéig tart.
  const side = (key, wider) => {
    const points = [[boxes[0][key], boxes[0].top]];
    for (let i = 1; i < boxes.length; i++) {
      const above = boxes[i - 1], below = boxes[i];
      if (Math.abs(above[key] - below[key]) < 1) { below[key] = above[key]; continue; }
      const y = wider(above[key], below[key]) ? above.bottom : below.top;
      points.push([above[key], y], [below[key], y]);
    }
    points.push([boxes.at(-1)[key], boxes.at(-1).bottom]);
    return points;
  };
  const corners = [...side("right", (a, b) => a > b), ...side("left", (a, b) => a < b).reverse()];
  const round = value => Math.round(value * 100) / 100;
  const parts = corners.map((corner, i) => {
    const before = corners.at(i - 1), after = corners[(i + 1) % corners.length];
    const inward = [before[0] - corner[0], before[1] - corner[1]], outward = [after[0] - corner[0], after[1] - corner[1]];
    const lengths = [Math.hypot(...inward), Math.hypot(...outward)], r = Math.min(radius, lengths[0] / 2, lengths[1] / 2);
    const at = (vector, length) => [round(corner[0] + vector[0] / length * r), round(corner[1] + vector[1] / length * r)].join(" ");
    if (r <= 0) return (i ? "L" : "M") + corner.map(round).join(" ");
    const sweep = inward[0] * outward[1] - inward[1] * outward[0] < 0 ? 1 : 0;
    return (i ? "L" : "M") + at(inward, lengths[0]) + "A" + round(r) + " " + round(r) + " 0 0 " + sweep + " " + at(outward, lengths[1]);
  });
  return parts.join("") + "Z";
}

// A blokk (.quick-tools-above, .quick-tools-opposite) hátterének igazítása a sorai mostani helyéhez.
export function fitMenuShape(block) {
  const path = block?.querySelector?.(":scope > .menu-shape > path");
  if (!path) return;
  const origin = block.getBoundingClientRect();
  const rows = [...block.querySelectorAll(":scope > .quick-tools-row")].map(row => {
    const box = row.getBoundingClientRect();
    return {left: box.left - origin.left, top: box.top - origin.top, right: box.right - origin.left, bottom: box.bottom - origin.top};
  });
  const button = parseFloat(getComputedStyle(block).getPropertyValue?.("--btn-radius"));
  path.setAttribute("d", rowsOutline(rows, {radius: button === 0 ? 0 : (button || 7) + menuPadding}));
}
