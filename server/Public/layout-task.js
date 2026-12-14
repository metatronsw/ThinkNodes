// A háttérszál feladatai egy helyen (layout-worker.js hívja; háttérszál nélküli környezetben – tesztek – a szerkesztő
// közvetlenül): `route`: a vonalak vezetése (route-core.js), majd a Circuit vonalak ferdítése és a kapuk (circuit-core.js);
// `arrange`: a dobozok rendezése (arrange-core.js).
import {routeLinesRequest} from "./route-core.js?v=10";
import {arrangeRequest} from "./arrange-core.js?v=10";
import {finishCircuit} from "./circuit-core.js?v=14";

export function layoutTask(kind, request, hooks = {}) {
  if (kind === "arrange") return arrangeRequest(request, hooks) ?? {boxes: {}, ends: {}};
  if (kind === "route") return finishCircuit(request, routeLinesRequest(request, hooks));
  throw new Error("ismeretlen feladat: " + kind);
}
