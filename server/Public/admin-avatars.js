import {fetchPage, updateSection, watchPageUpdates} from "./page-updates.js";
import {closeOutside} from "./panel-close.js";

// Avatarválasztó: kívülre kattintva is bezárul (DESIGN.md „Felugró panelek: bezárás”).
document.addEventListener("click", event => {
  const button = event.target.closest("button[data-avatar-dialog]");
  const dialog = button && document.getElementById(button.dataset.avatarDialog);
  if (!dialog) return;
  if (!dialog.dataset.closeOutside) { dialog.dataset.closeOutside = "1"; closeOutside(dialog); }
  dialog.showModal();
});

// Törölt projektek: a végleges törlés gombja csak a „Végleg” négyzet bejelölése után használható.
document.addEventListener("change", event => {
  const box = event.target.closest?.("input[data-enables=purge]");
  const button = box?.form?.querySelector("button[data-purge]");
  if (button) button.disabled = !box.checked;
});

// AI-tokenek: a „Mind kijelölése” négyzet az összes felhasználó összes tokenjét jelöli (vagy veszi le).
document.addEventListener("change", event => {
  const all = event.target.closest?.("input[data-check-all]");
  if (!all) return;
  for (const box of document.querySelectorAll(`input[type=checkbox][name="${all.dataset.checkAll}"]`)) box.checked = all.checked;
});

// Kitöltés alatt álló űrlap (CODEX működési hiba): ha a felhasználó gépelt vagy választott valamit, de még nem küldte el,
// egy másik admin változtatása miatti élő frissítés nem cserélheti le a panelt (elveszne a módosítás); a frissítés a
// beküldés (az oldal újratöltése) után, vagy a következő változásnál jön.
const editedForms = new WeakSet();
// A `form` attribútummal kötött mező (AI-tokenek jelölőnégyzete) az űrlapján kívül áll: a mező űrlapja számít.
const markEdited = event => {
  const form = event.target.closest?.(".admin-shell form") ?? (event.target.form?.closest(".admin-shell") ? event.target.form : null);
  if (form) editedForms.add(form);
};
document.addEventListener("input", markEdited);
document.addEventListener("change", markEdited);
document.addEventListener("submit", event => editedForms.delete(event.target), true);

watchPageUpdates(async (signal, incoming) => {
  const {response, page} = incoming ?? await fetchPage(signal);
  if (signal.aborted) return;
  if (response.status >= 500) throw Error("Az oldal nem érhető el.");
  if (response.redirected || !page.querySelector(".admin-shell")) { location.reload(); return; }
  if (!response.ok) throw Error("A beállítások nem érhetők el.");
  const current = document.querySelector(".admin-shell");
  const passwordFields = [...current.querySelectorAll("input[type=password]")];
  const focused = document.activeElement;
  const typing = current.contains(focused) && focused.matches?.("input, select, textarea");
  if (passwordFields.some(field => field.value) || typing || [...current.querySelectorAll("form")].some(form => editedForms.has(form))) {
    throw Error("A beállítási űrlap szerkesztés alatt áll.");
  }
  updateSection(document, page, ".admin-shell");
});
