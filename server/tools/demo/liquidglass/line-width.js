// Vonalvastagság: méret × a téma szorzója (típus és megjelenés szerint).
const base = [2, 5, 10.5];

export function lineWidth(edge, theme) {
  const scale = theme.lineScale?.[edge.type] ?? 1;
  const factor = typeof scale === "number" ? scale : scale[edge.appearance] ?? 1;
  const thick = edge.appearance === "thick" ? 2 : 1;
  return Math.min(32, base[edge.size - 1] * thick * factor);
}
