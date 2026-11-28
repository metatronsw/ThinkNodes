# Változások

## 2026-11-28

- A letöltött SVG, a munkalap előnézete és a főoldali kártya a .md fájldobozt is GitHub-nézetben rajzolja (táblázat, feladatlista, idézet, színezett kódblokk, lábjegyzet), a szerkesztővel egyezően.
- A .md fájldoboz GitHub-nézetben jelenik meg a szerkesztőben és a megtekintőben: táblázat, áthúzás, feladatlista, automatikus link, lábjegyzet, színezett kódblokkok, GitHub-szerű stílus. A sima sortörés a GitHubhoz hasonlóan szóköz (új sorhoz üres sor vagy két szóköz a sor végén kell).
- A doboz szövegének formázott megjelenítése 6000 helyett az első 10 000 karaktert dolgozza fel; a korlátot a README jelzi.
- Új kapcsoló a „Rács és megjelenítés” csoportban: „Markdown forrásnézetben”. Bekapcsolva a saját szerkesztődben a dobozok szövege és a .md fájlok színezett, egyenközű nyers szövegként látszanak; a beállítás a fiókodhoz mentődik. A megtekintő, az előnézet és a letöltött SVG mindig formázott marad.
- A doboz szövege és a .md fájl szerkesztéskor forrásnézetben látszik: egyenközű betű, egyforma méret, balra zárva, a markdown-jelek és a kiemelt részek színezve (az ismert nyelvű kódblokk a nyelv színeivel).
- Húzás közben a konténerrel együtt mozgatott vonalak a dobozok fölött maradnak (eddig alájuk kerültek).
- CSV közös görgetése: aki a CSV-t szerkesztés közben görgeti, annál a többiek – a megtekintőben is – ugyanazt a sort látják.
- Sötét módban a jelenlévők sötét színű neve is olvasható (világosabb árnyalatban).
- A szerver újraindításkor nem vár a nyitott kapcsolatokra, gyorsabban leáll.
