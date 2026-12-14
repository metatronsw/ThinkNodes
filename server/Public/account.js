// Fiókom oldal (Server.swift accountPage). Szkript nélkül is teljes: a beállító gombok (Profilom, Jelszó) a `?tab=pro` /
// `?tab=pw` címre visznek, ahol az ablak nyitva jön, a „Bezárás” a `/account`-ra. Szkripttel:
// - a gombok felugró (modális) ablakot nyitnak, a bezárás gomb és az Esc zárja;
// - ha a szerver nyitva adja az ablakot (pl. hibás jelszónál, az újratöltés nélküli küldés után), modálissá válik;
// - a Log-kártyákon a nevek színe (a stílus-attribútumot az oldal szabálya tiltja, ezért szkript teszi rá).
function paintPeople() {
  for (const name of document.querySelectorAll(".account-page .track-person-name[data-color]")) name.style.color = name.dataset.color;
}
function upgradeDialogs() {
  for (const dialog of document.querySelectorAll("dialog.account-dialog[open]")) {
    if (dialog.matches(":modal")) continue;
    dialog.close();
    dialog.showModal();
  }
}
document.addEventListener("click", event => {
  const opener = event.target.closest?.("[data-dialog]");
  if (opener && event.button === 0 && !event.ctrlKey && !event.metaKey && !event.shiftKey) {
    const dialog = document.getElementById(opener.dataset.dialog);
    if (dialog) { event.preventDefault(); dialog.showModal(); }
    return;
  }
  const closer = event.target.closest?.("[data-dialog-close]");
  if (closer) { event.preventDefault(); closer.closest("dialog")?.close(); }
});
// Kattintás az ablakon kívül (a háttérre): bezárja.
document.addEventListener("click", event => {
  if (event.target instanceof HTMLDialogElement && event.target.matches(".account-dialog")) {
    const box = event.target.getBoundingClientRect();
    if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) event.target.close();
  }
});
window.addEventListener("thinknodes-page-updated", () => { upgradeDialogs(); paintPeople(); });
upgradeDialogs();
paintPeople();
