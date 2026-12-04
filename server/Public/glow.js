// Kijelölés glow-ja SVG-szűrővel. A Safari (WebKit) SVG elemen nem rajzolja ki a CSS drop-shadow() és
// brightness() függvényeket, a hivatkozott SVG-szűrőt (filter: url(#…)) viszont igen.
//
// A CSS drop-shadow(0 0 r c) a szabvány szerint: az alfa elmosása stdDeviation = r/2 értékkel, c színnel
// kitöltve, az eredeti alá téve. Több réteg egymásra épül (a második az első eredményének árnyéka), mint a
// CSS-ben egymás után írt szűrőknél; a brightness() az árnyékok előtt fut. sRGB-ben számol, mint a CSS.
//
// A flood-color nem a hivatkozó elem színét veszi át (a currentColor a szűrő saját helyén oldódik fel),
// ezért színenként külön szűrő kell: glowId() a fajtából és a színből képez azonosítót.

export const glowKinds = {
  // Más felhasználó kijelölése (doboz kerete, vonal): a munkalap glow-beállításából (graphics.glow, px).
  peer: glow => ({radii: [glow, glow * 2.5]}),
  // Saját kijelölés körvonala felület nélküli objektumon (Free doboz, átlátszó kép, csomópont). A doboz felülete és a
  // vonal saját kijelölése már nem használ szűrőt (editor.js: selection-own-tint, wire-own-halo).
  ownFrame: () => ({radii: [2, 6]}),
  search: () => ({radii: [6]}),
};

export function glowId(kind, color, glow = 3, margin = 1) {
  return ("glow-" + kind + "-" + (kind === "peer" ? glow + "-" : "") + color + (margin < 1 ? "-m" + Math.round(margin * 1000) : "")).replace(/[^\w-]/g, "_");
}

// A szűrőterület széle a befoglaló téglalap arányában (1 = 100% minden oldalon, a terület háromszoros). Nagy elemen ez
// túl nagy: a Safari a megengedettnél nagyobb szűrőterületű elemet egyáltalán nem rajzolja ki (pl. 1234 × 947-es .web
// doboz kijelölése). Ezért az elem méretéhez igazítva szűkebb: annyi, amennyi a glow kiterjedése, néhány lépcsőben
// (lépcsőnként egy közös szűrő). `width`, `height`: a szűrt elem mérete (felhasználói egységben, a körvonal nélkül).
const marginSteps = [1, .5, .25, .12, .06, .03, .015];
export function glowMargin(kind, glow = 3, width, height) {
  const side = Math.min(width, height);
  if (!(side > 0)) return 1;
  const need = (glowReach(kind, glow) + 4) / side;
  return marginSteps.filter(step => step >= need).at(-1) ?? 1;
}

// A szűrő leírása {tag, attrs, children} fában; a szerkesztő Vue-csomópontot, a megtekintő DOM-ot épít belőle.
// A szűrőterület a befoglaló téglalaphoz képest arányos: a kis csomópontnak (12 px) is maradjon hely a glow-nak.
// Vízszintes vagy függőleges vonal téglalapja nulla vastag, ezért a vonalak a glow csoportba láthatatlan
// helytartót kapnak (glowPadding), hogy a téglalap mindkét irányban elég nagy legyen.
export function glowFilter(kind, color, glow = 3, margin = 1) {
  const {radii, brightness} = glowKinds[kind](glow);
  const children = [];
  let input = "SourceGraphic";
  if (brightness) {
    children.push({tag: "feComponentTransfer", attrs: {in: input, result: "bright"}, children:
      ["feFuncR", "feFuncG", "feFuncB"].map(tag => ({tag, attrs: {type: "linear", slope: brightness}}))});
    input = "bright";
  }
  radii.forEach((radius, index) => {
    const step = "g" + index;
    children.push(
      {tag: "feGaussianBlur", attrs: {in: input, stdDeviation: radius / 2, result: step + "blur"}},
      {tag: "feFlood", attrs: {style: "flood-color: " + color, result: step + "color"}},
      {tag: "feComposite", attrs: {in: step + "color", in2: step + "blur", operator: "in", result: step + "shadow"}},
      {tag: "feMerge", attrs: {result: step}, children: [
        {tag: "feMergeNode", attrs: {in: step + "shadow"}},
        {tag: "feMergeNode", attrs: {in: input}},
      ]});
    input = step;
  });
  const edge = margin * 100;
  return {tag: "filter", attrs: {id: glowId(kind, color, glow, margin), x: -edge + "%", y: -edge + "%", width: 100 + 2 * edge + "%", height: 100 + 2 * edge + "%",
    "color-interpolation-filters": "sRGB"}, children};
}

// A glow legnagyobb kiterjedése (≈ 3 szórás) a vonal helytartójához.
export function glowReach(kind, glow = 3) {
  return Math.max(...glowKinds[kind](glow).radii) * 1.5;
}

export function glowVNode(h, spec) {
  return h(spec.tag, {key: spec.attrs.id, ...spec.attrs}, spec.children?.map(child => glowVNode(h, child)));
}

export function glowElement(spec) {
  const element = document.createElementNS("http://www.w3.org/2000/svg", spec.tag);
  for (const [key, value] of Object.entries(spec.attrs)) element.setAttribute(key, value);
  for (const child of spec.children ?? []) element.append(glowElement(child));
  return element;
}

// A megtekintőben: a szűrőt egyszer beteszi a vászon defs-ébe, és visszaadja a hivatkozását.
export function ensureGlow(svg, kind, color, glow) {
  const id = glowId(kind, color, glow);
  if (!svg.querySelector("#" + id)) {
    let defs = svg.querySelector(":scope > defs");
    if (!defs) svg.prepend(defs = document.createElementNS("http://www.w3.org/2000/svg", "defs"));
    defs.append(glowElement(glowFilter(kind, color, glow)));
  }
  return "url(#" + id + ")";
}
