// A lap oldala statikus előnézettel (docs/render-plan.md: a megtekintő félretéve). A vászon helyén a szerver rajza áll
// (`<img src="/api/preview/<lap>?drawing=1&v=<revízió>">`); itt csak az oldal frissítése, a teljes képernyő, a dupla
// kattintás (szerkesztés) és a lap helyi menüje van. A kártyák menüjét és az oldal gombjait a cards.js adja.
// Nincs: jelenlét, lézer, csevegés, buborék, kattintható doboz – ezek a régi megtekintőben vannak (`?viewer=live`, viewer.js).
import {fetchPage, updateSection, watchPageUpdates} from "./page-updates.js";
import {contextMenu, documentEntries} from "./cards.js";

const main = document.querySelector("#worksheet-view");
const frame = () => main.querySelector(".passive-frame");

frame().addEventListener("click", async event => {
  if (!event.target.closest(".fullscreen")) return;
  try {
    if (document.fullscreenElement) await document.exitFullscreen();
    else await frame().requestFullscreen();
  } catch (error) { alert(error.message); }
});
document.addEventListener("fullscreenchange", () => {
  for (const button of document.querySelectorAll(".passive-frame .fullscreen")) button.setAttribute("aria-pressed", String(!!document.fullscreenElement));
});
// Dupla kattintás a képen: szerkesztés (ha a lap szerkeszthető).
document.addEventListener("dblclick", event => {
  if (!event.target.closest(".passive-frame") || event.target.closest("button, a[href]")) return;
  const edit = main.querySelector("a.viewer-edit");
  if (edit) location.assign(edit.href);
});
document.addEventListener("contextmenu", event => {
  if (!event.target.closest(".passive-preview")) return;
  const entries = [];
  if (main.dataset.editable === "true") entries.push(["Szerkesztés", () => location.assign("/edit/" + main.dataset.path), "edit"]);
  const documentLink = main.querySelector("[data-current-document]");
  if (documentLink) entries.push(...documentEntries(documentLink).slice(1));
  if (entries.length) contextMenu(event, entries);
});

// Változáskor az oldal újra lekérve: az új revízió képe és a lap körüli részek cserélődnek, teljes újratöltés nélkül.
watchPageUpdates(async (signal, incoming) => {
  const {response, page} = incoming ?? await fetchPage(signal);
  if (signal?.aborted) return;
  const next = page.querySelector("#worksheet-view");
  if (response.status >= 500) throw new Error("A munkalap nem érhető el.");
  if (response.redirected || !next) { location.reload(); return; }
  if (next.dataset.editable !== main.dataset.editable || next.dataset.member !== main.dataset.member) { location.reload(); return; }
  if (Number(next.dataset.revision) < Number(main.dataset.revision)) return;
  const picture = main.querySelector(".passive-preview"), nextPicture = next.querySelector(".passive-preview");
  if (picture && nextPicture && picture.getAttribute("src") !== nextPicture.getAttribute("src")) picture.setAttribute("src", nextPicture.getAttribute("src"));
  for (const selector of [".canvas-background", "[data-current-document]", "[data-viewer-notes]", "[data-viewer-sections]", ".viewer-heading", ".viewer-credits", ".viewer-edit-slot"]) {
    updateSection(main, next, selector);
  }
  Object.assign(main.dataset, next.dataset);
  if (document.title !== page.title) document.title = page.title;
  const header = document.querySelector(".worksheet-nav"), nextHeader = page.querySelector(".worksheet-nav");
  if (header && nextHeader) for (const selector of [".header-left", ".header-parent", ".header-actions"]) updateSection(header, nextHeader, selector);
});
