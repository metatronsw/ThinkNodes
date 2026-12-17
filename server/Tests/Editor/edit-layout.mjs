// A doboz szövege szerkesztés közben ugyanott van, mint megjelenítve: az editLabelLayout sorai (editor.js renderCodeEdit)
// a labelLayout sorai – azonos szöveg, betűméret, vízszintes hely és függőleges távolságok. Futtatás a server/ mappából,
// Node 22+.
import {assert, passed} from "./soft-assert.mjs";
const {labelLayout, editLabelLayout, labelArea} = await import("../../Public/geometry.js?v=81");
const {decodeWorksheet} = await import("../../Public/worksheet-json.js");

const note = "# Nem címsor **csillagokkal**\n\nEgy hosszabb bekezdés, amely több sorba tördelődik, `jelekkel` és [zárójelekkel](a).\n\n- első\n  - behúzott sor\n\nvége";
const box = (extra = {}) => ({id: "doboz", type: "box", text: note, shape: "rectangle", fill: 2, textCol: 1, fontSz: 14, align: "center",
  pos: {x: 0, y: 0}, w: 420, h: 360, ...extra});
const setups = {
  "alap, középre": box(), "felülre, balra": box({vAlign: "top", align: "left"}), "alulra, jobbra": box({vAlign: "bottom", align: "right"}),
  "lekerekített": box({shape: "rounded"}), "a dobozhoz illesztve": box({fitText: true}), "keret nélkül": box({backgroundMode: "free"}),
  "félkapszula": box({shape: "capsuleRight"}), "nagybetűs": box({uppercase: true}),
  "több szóköz": box({w: 200, text: "Két  szóköz,   három és    négy, majd hosszabb    sor."}),
  "hosszú szó": box({w: 200, text: "Nagyonhosszúszóamelynemférelegysorban és utána rövid"}),
  "üres sorok": box({text: "\n\n  két szóközzel\n\n\nvége"}),
};
for (const [name, node] of Object.entries(setups)) {
  const [owner] = decodeWorksheet({nodes: [node]}).nodes;
  const shown = labelLayout(owner), edited = editLabelLayout(owner, owner.text), area = labelArea(owner);
  assert.equal(edited.rows.map(row => owner.text.slice(row.from, row.to)).join(""), owner.text, name + ": a sorok a teljes szöveget adják");
  assert.equal(shown.overflow, false, name + ": a szöveg elfér");
  let top = edited.top;
  const rows = [];
  for (const row of edited.rows) {
    top += row.gap;
    const text = owner.text.slice(row.from, row.to).replace(/\s+$/, "");
    if (text.trim()) rows.push({text: owner.uppercase ? text.toLocaleUpperCase("hu") : text, size: row.size, top});
    top += row.size * 1.25;
  }
  assert.deepEqual(rows.map(row => row.text), shown.lines.map(line => line.text.replace(/\s+$/, "")), name + ": sorok");
  assert.deepEqual(rows.map(row => row.size), shown.lines.map(line => line.size), name + ": betűméret");
  for (let i = 1; i < rows.length; i++)
    assert.ok(Math.abs(rows[i].top - rows[0].top - (shown.lines[i].y - shown.lines[0].y)) < .01, name + ": a(z) " + i + ". sor távolsága");
  assert.ok(area.width > 0);
}
passed("Passed edit layout parity (" + Object.keys(setups).length + " cases).");
