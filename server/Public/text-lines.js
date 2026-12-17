// Szöveg helyett vonalak (tnPerf.textLines; docs/kicsinyites-akadas-plan.md): a doboz tördelt soraiból soronként egy
// sáv, egyetlen útvonalként (dobozonként egy elem, soronként egy téglalap). A sáv magassága és helye a bélyegkép-rajzolóé
// (Sources/ThinkCore/PreviewRaster.swift `bar`: 0,45 betűmagasság, az alapvonal fölött 0,55-tel); a szélessége a sor ismert
// szélessége, ennek híján a betűk számából becsült. Üres sornak nincs sávja.
export const textLinesOpacity = .4;
const short = value => Number(value.toFixed(1));

export function textLinesPath(lines) {
  let path = "";
  for (const line of lines ?? []) {
    const text = line.text ?? "", trimmed = text.trim();
    if (!trimmed || !(line.size > 0)) continue;
    // A sor eleji behúzás a szöveg része, a sáv utána kezdődik (egy szóköz kb. 0,28 betűmagasság).
    const lead = (text.length - text.trimStart().length) * line.size * .28;
    const full = line.justifyWidth ?? line.width ?? Array.from(trimmed).length * line.size * .52 + lead, width = Math.max(1, full - lead);
    const left = (line.anchor === "middle" ? line.x - full / 2 : line.anchor === "end" ? line.x - full : line.x) + lead;
    path += "M" + short(left) + " " + short(line.y - line.size * .55) + "h" + short(width) + "v" + short(line.size * .45) + "h" + short(-width) + "z";
  }
  return path;
}
