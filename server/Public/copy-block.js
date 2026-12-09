// Másolható kódblokk (`.copy-block`, pl. az új MCP-token a Fiók oldalon, Mcp.swift): a fejléc jobb szélén „Másolás” gomb.
// Szkript nélkül a gomb rejtve marad; a szöveg egy kattintással kijelölhető (user-select: all), és kézzel másolható.
async function writeText(text) {
  if (navigator.clipboard?.writeText) return navigator.clipboard.writeText(text);
  // Nem biztonságos környezet (pl. http a helyi hálón): nincs vágólap-API.
  const field = document.createElement("textarea");
  field.value = text;
  document.body.append(field);
  field.select();
  try {
    if (!document.execCommand("copy")) throw Error("copy refused");
  } finally { field.remove(); }
}

for (const button of document.querySelectorAll(".copy-block [data-copy]")) button.hidden = false;

document.addEventListener("click", async event => {
  const button = event.target.closest?.(".copy-block [data-copy]");
  if (!button) return;
  const text = button.closest(".copy-block").querySelector(".copy-block-text")?.textContent ?? "";
  const label = button.querySelector("[data-copy-label]");
  clearTimeout(button.copyTimer);
  try {
    await writeText(text);
    button.dataset.copied = "true";
    if (label) label.textContent = "Kimásolva";
  } catch {
    button.dataset.copied = "false";
    if (label) label.textContent = "Nem sikerült – jelöld ki kézzel";
  }
  button.copyTimer = setTimeout(() => {
    delete button.dataset.copied;
    if (label) label.textContent = "Másolás";
  }, 2000);
});
