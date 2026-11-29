// A szerkesztő tartalom-animációinak ellenőrzése (a lapon kiértékelve): futnak-e, a közös ütemen vannak-e
// (startTime = 0), és a futó pöttyök hol tartanak az útjukon (a szaggatás eltolása, 0 … −1).
(() => {
  const anims = document.getAnimations().filter(a => a.animationName?.startsWith("tn-"));
  const out = {db: anims.length, nevek: [...new Set(anims.map(a => a.animationName))].sort(), igazitva: anims.every(a => a.startTime === 0),
    fut: anims.filter(a => a.playState === "running").length};
  const dots = [...document.querySelectorAll(".editor-canvas .wire-dot")];
  // A pötty a vonal útjára fektetett szaggatás (editor.js animatedWire): az eltolása 0 és −1 között jár (az út hossza 1).
  out.pottyok = dots.map(dot => Math.round(parseFloat(getComputedStyle(dot).strokeDashoffset) * 100) / 100);
  return JSON.stringify(out);
})()
