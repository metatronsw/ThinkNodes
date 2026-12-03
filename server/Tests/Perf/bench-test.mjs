// A Test projekt teljesítménylapjai (test/perf: doboz-1000, doboz-300, animalt-300) a bench-all.mjs forgatókönyveivel
// (load, idle, pan, zoom, hitch, drag); az eredmény: .build/perf-results/CÍMKE-chrome.json, összevetés: compare.mjs.
// Használat: node Tests/Perf/bench-test.mjs CÍMKE [?query]
//   TN_SHEETS / TN_ONLY / TN_RUNS / TN_PAN_MAX / TN_KEEP ugyanúgy, mint a bench-all.mjs-nél.
// A lapokat a tools/demo/make-demo.py állítja elő; a szerver szerveridő-mérése (server) itt alapból kimarad, mert az a
// mérő-adatmappa p1000-es projektjeire szól. Kb. 15 perc (3 lap, 2 futás); hiteles méréshez a PERF.md feltételei kellenek.
process.env.TN_SHEETS ??= "test/perf/doboz-1000,test/perf/doboz-300,test/perf/animalt-300";
process.env.TN_ONLY ??= "load,idle,pan,zoom,hitch,drag";
await import("./bench-all.mjs");
