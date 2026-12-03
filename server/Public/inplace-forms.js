// Űrlapok újratöltés nélkül (fokozatos javítás). Az űrlapok JavaScript nélkül is teljesek: a böngésző elküldi őket, a
// szerver átirányít (vagy hibánál a teljes oldalt adja), és az oldal újratöltődik. Szkripttel ugyanez a kérés `fetch`-csel
// megy, és a válaszként kapott oldalból csak a megadott rész cserélődik – a görgetés, a többi rész és a lenyitott elemek
// maradnak. Ha a válasz nem várt (más oldal, hálózati hiba), a böngésző a szokott módon tölti be.
//
// Automatikusan: egy `data-inplace="szelektor, szelektor"` tárolón belüli POST-űrlapoknál a válaszoldal felsorolt részei
// cserélődnek (Beállítások / admin, Fiókom). Más oldal (oldaltérkép) a `submitInPlace`-t a saját cseréjével hívja.
import {updateSection} from "./page-updates.js";

const busy = new WeakSet();

/// `apply(page, response)`: a válaszoldal beillesztése; `false`: nem illeszthető (a böngésző betölti a válasz címét).
export async function submitInPlace(event, apply) {
  const form = event.target, submitter = event.submitter;
  event.preventDefault();
  if (busy.has(form)) return;
  busy.add(form);
  if (submitter) submitter.disabled = true;
  try {
    // A küldő gomb neve és értéke is az űrlap része (pl. action=restore, avatar=7), mint a böngésző saját küldésénél.
    let data;
    try { data = new FormData(form, submitter); } catch { data = new FormData(form); }
    if (submitter?.name && !data.has(submitter.name)) data.append(submitter.name, submitter.value);
    // A cím és a metódus attribútumból: a `form.action` / `form.method` tulajdonságot egy ilyen nevű mező eltakarja.
    const response = await fetch(new URL(form.getAttribute("action") || location.href, location.href), {method: "POST", body: new URLSearchParams(data), cache: "no-store",
      headers: {"Content-Type": "application/x-www-form-urlencoded", "Accept": "text/html"}});
    const type = response.headers.get("content-type") ?? "";
    if (!type.includes("text/html")) {
      // A szerver hibája JSON-ként (Abort): a szövege.
      const result = await response.json().catch(() => ({}));
      alert(result.reason || "A művelet nem sikerült.");
      return;
    }
    const page = new DOMParser().parseFromString(await response.text(), "text/html");
    if (!apply(page, response)) { location.assign(response.url); return; }
    // A cím a válaszé (pl. `?map&tab=set&team=+név`), a horgony nélkül: az újratöltés ugyanezt az állapotot mutatja.
    if (response.redirected && response.url !== location.href.split("#")[0]) history.replaceState(history.state, "", response.url);
    // A visszajelzés (siker / hiba) a képernyőolvasónak és a szemnek is: a cserélt részben az első ilyen elem.
    document.querySelector("[data-inplace] [role=alert], [data-inplace] [role=status]:not(:empty)")?.scrollIntoView?.({block: "nearest"});
  } catch {
    alert("A kérés nem sikerült; ellenőrizd a kapcsolatot, és próbáld újra.");
  } finally {
    busy.delete(form);
    if (submitter?.isConnected) submitter.disabled = false;
  }
}

/// POST-űrlap-e (attribútumból: a `form.method` tulajdonságot egy `method` nevű mező eltakarhatja).
export const isPost = form => (form.getAttribute("method") || "get").toLowerCase() === "post";

/// A felsorolt részek cseréje a válaszoldalból; `false`, ha valamelyik hiányzik belőle (más oldal jött).
export function replaceSections(page, selectors) {
  if (!selectors.every(selector => page.querySelector(selector))) return false;
  for (const selector of selectors) updateSection(document, page, selector);
  return true;
}

document.addEventListener("submit", event => {
  const form = event.target;
  if (!(form instanceof HTMLFormElement) || event.defaultPrevented || !isPost(form)) return;
  const host = form.closest("[data-inplace]");
  if (!host) return;
  const selectors = host.dataset.inplace.split(",").map(selector => selector.trim()).filter(Boolean);
  submitInPlace(event, page => replaceSections(page, selectors));
});
