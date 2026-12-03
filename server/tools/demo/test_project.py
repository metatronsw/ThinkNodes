"""Test projekt: minden funkcióhoz egy önálló lap, magyarázó dobozokkal és nyilakkal; teljesítménylapok a perf mappában."""
import json, math, random
from lib import Project, table, text_height
import assets

P = "/test"  # a projekt abszolút laplink-előtagja


def group_title(s, id, x, y, w, text):
    return s.box(id, x, y, w, 44, "**" + text + "**", fill=2, backgroundMode="free", fs=17)


# ---------------------------------------------------------------- tartalomjegyzék
def index_page(f, pages):
    s = f.sheet("test", "Test – funkcióteszt", text="A ThinkNodes összes fő funkciója lapokra bontva. Minden lap egy funkciót mutat be és ad kipróbálásra; a sárga cetlik magyaráznak.")
    s.heading("hero", 960, -40, 1100, "# ThinkNodes – funkcióteszt\n\nMinden lap egy funkciót mutat be. A kártyák **laplinkek**: a hivatkozásjelre vagy **Ctrl + kattintással** nyílnak. A sárga cetlik magyaráznak, a szaggatott nyilak arra mutatnak, amiről szólnak.", fs=17)
    cols, w, h, gx, gy = 4, 360, 250, 420, 330
    for i, (name, title, caption) in enumerate(pages):
        x = 960 + (i % cols - (cols - 1) / 2) * gx
        y = 300 + (i // cols) * gy
        s.link("p-" + name, x, y, w, h, "sheet", name, caption, name=title, frame=True)
    last_y = 300 + ((len(pages) - 1) // cols) * gy
    s.link("p-perf", 960 - 1.5 * gx, last_y + gy + 40, w, h, "sheet", "perf/perf", "1000 és 300 doboz, animációk", name="Teljesítmény (mappa)")
    s.note("n-links", 960 + 0.2 * gx, last_y + gy + 40, 760,
           "**Hogyan működik a kártya?** A dobozon a céllap élő bélyegképe látszik (a szerver rajzolja). A doboz neve felül áll, "
           "a szövege (megjegyzés) alul. Új laplink: jobb kattintás a dobozon → **Link** → *Munkalap*.", targets=["p-perf"])
    return s


# ---------------------------------------------------------------- 1. összekötés
def connections(f):
    s = f.sheet("kapcsolatok", "Dobozok összekötése")
    s.heading("h", 1000, -80, 1300, "# Dobozok összekötése\n\nA vonal két doboz, csomópont vagy szabad pont között fut. **Ctrl + húzás** a dobozról új vonalat húz; a végpontja húzással áthelyezhető, jobb kattintással leválasztható.")
    # 1. sor
    group_title(s, "g1", 330, 150, 520, "Egyirányú, felirattal")
    s.box("a1", 170, 250, 200, 80, "Forrás", fill=9)
    s.box("a2", 500, 250, 200, 80, "Cél", fill=10)
    s.wire("a1", "a2", label="felirat")
    group_title(s, "g2", 1000, 150, 520, "Kétirányú")
    s.box("b1", 840, 250, 200, 80, "Kérdés", fill=9)
    s.box("b2", 1170, 250, 200, 80, "Válasz", fill=10)
    s.wire("b1", "b2", startArrow=True, color=4)
    group_title(s, "g3", 1670, 150, 520, "Nyíl nélkül (kapcsolat)")
    s.box("c1", 1510, 250, 200, 80, "Rokon", fill=9)
    s.box("c2", 1840, 250, 200, 80, "Fogalom", fill=10)
    s.wire("c1", "c2", endArrow=False, color=3)
    s.note("n1", 330, 420, 520, "A **felirat** a vonal közepén áll (legfeljebb 120 karakter). A vonal kijelölése után a panelen írható át.", ["a1"])
    s.note("n2", 1000, 420, 520, "A **nyíl az elején / végén** a vonal paneljének *Végpontok* csoportjában kapcsolható.", ["b2"])
    s.note("n3", 1670, 420, 520, "Nyíl nélkül: egyszerű összetartozás. Az irány nélküli vonal is ugyanúgy húzható, színezhető.", ["c2"])
    # 2. sor
    group_title(s, "g4", 330, 620, 520, "Szabad végpont")
    s.box("d1", 170, 760, 200, 80, "Innen indul", fill=20)
    s.edge("d1", {"x": 520, "y": 690}, color=7, label="szabad vég")
    s.edge({"x": 520, "y": 860}, "d1", color=7, type="sCurve")
    group_title(s, "g5", 1000, 620, 520, "Felirat a vonalban")
    s.box("e1", 840, 760, 200, 80, "Szenzor", fill=9)
    s.box("e2", 1170, 760, 200, 80, "Napló", fill=10)
    s.wire("e1", "e2", label="adat", labelInLine=True, size=2, color=5)
    group_title(s, "g6", 1670, 620, 520, "Vastagság és szín")
    for i, (size, color) in enumerate([(1, 4), (2, 14), (3, 16)]):
        y = 700 + i * 75
        s.box("f%da" % i, 1510, y, 170, 54, "méret %d" % size, fill=8, fs=14)
        s.box("f%db" % i, 1840, y, 170, 54, "szín %d" % color, fill=8, fs=14)
        s.wire("f%da" % i, "f%db" % i, size=size, color=color)
    s.note("n4", 330, 960, 520, "**Szabad végpont:** Ctrl + húzás üres helyre engedve. Később dobozra húzva rákötődik.", [{"x": 520, "y": 690}])
    s.note("n5", 1000, 960, 520, "**Felirat a vonalban:** a szöveg megszakítja a vonalat, mint egy csővezeték-jelölés.", ["e2"])
    s.note("n6", 1670, 960, 520, "Három vastagság (vékony, közepes, vastag) × a paletta színei. A téma `lineScale` szorzója finomít.", ["f2b"])
    # 3. sor: elágazás és konténer
    group_title(s, "g7", 420, 1150, 700, "Elágazás egy dobozból")
    s.box("hub", 200, 1450, 190, 110, "**Központ**", fill=4, textCol=0, elevated=True)
    leaves = [("Egyenes", "straight"), ("S-forma", "sCurve"), ("Villám", "zigzag"), ("Zigzag", "lightning"), ("Íves", "arc"), ("Kötél", "rope")]
    for i, (label, kind) in enumerate(leaves):
        y = 1215 + i * 95
        s.box("leaf%d" % i, 760, y, 170, 56, label, fill=[9, 10, 18, 20, 2, 8][i], fs=14)
        s.wire("hub", "leaf%d" % i, type=kind, color=[4, 5, 6, 7, 11, 14][i])
    group_title(s, "g8", 1500, 1150, 820, "Konténeren belül és kívül")
    s.box("cont", 1350, 1430, 520, 340, "## Konténer\n\nA belehúzott doboz a gyereke lesz: együtt mozognak.", fill=2, align="left", vAlign="top", container=True)
    s.box("ca", 1240, 1500, 170, 60, "Belső A", fill=9, parent="cont")
    s.box("cb", 1460, 1560, 170, 60, "Belső B", fill=10, parent="cont")
    s.box("out", 1830, 1430, 190, 80, "Külső doboz", fill=18)
    s.wire("ca", "cb", type="sCurve")
    s.wire("cb", "out", type="arc", color=14)
    s.note("n7", 420, 1800, 700, "Egy dobozból akárhány vonal indulhat. A **vonaltípus** (6 féle) a vonal panelén választható; részletesen: *Nyíltípusok* lap.", ["hub"])
    s.note("n8", 1500, 1800, 820, "Konténerbe húzott dobozokat is összeköthetsz egymással és kifelé is. A konténer mozgatásakor a vonalak követik.", ["cont"])
    s.note("tips", 1000, 2050, 1300, "### Gyorsbillentyűk\n\n- **Ctrl + húzás** dobozról: új vonal\n- **Végpont húzása**: átkötés másik dobozra\n- **Jobb kattintás a végponton**: leválasztás / újrakötés\n- **Ctrl + húzás a vonal belsején**: csomópont beszúrása (lásd: *Csomópontok*)\n- **Delete**: a kijelölt vonal törlése", fill=10)
    return s


# ---------------------------------------------------------------- 2. csomópontok
def junctions(f):
    s = f.sheet("csomopontok", "Csomópontok")
    s.heading("h", 900, -80, 1200, "# Csomópontok\n\nA csomópont a vonalak találkozási pontja: összefuttat, szétoszt, vagy megtöri a vonal útját. **Ctrl + húzás a vonal belsején** beszúr egyet.")
    group_title(s, "g1", 300, 120, 560, "Összefuttatás")
    for i in range(3):
        s.box("in%d" % i, 120, 220 + i * 100, 170, 64, ["Kód", "Teszt", "Dokumentáció"][i], fill=[9, 10, 18][i], fs=15)
        s.wire("in%d" % i, "j1", endArrow=False, color=4, type="sCurve")
    s.junction("j1", 380, 320, 16, fill=4)
    s.box("merge", 540, 320, 160, 80, "**Kiadás**", fill=4, textCol=0)
    s.wire("j1", "merge", color=4, size=2)
    group_title(s, "g2", 1000, 120, 560, "Szétosztás")
    s.box("src", 820, 320, 160, 80, "**Esemény**", fill=7, textCol=0)
    s.junction("j2", 1000, 320, 16, fill=7)
    s.wire("src", "j2", endArrow=False, color=7, size=2)
    for i in range(3):
        s.box("out%d" % i, 1180, 220 + i * 100, 170, 64, ["E-mail", "Push", "Napló"][i], fill=[20, 18, 8][i], fs=15)
        s.wire("j2", "out%d" % i, color=7, type="sCurve")
    group_title(s, "g3", 1600, 120, 520, "Útvonal törése")
    s.box("r1", 1420, 230, 150, 64, "Start", fill=10, fs=15)
    s.box("r2", 1780, 430, 150, 64, "Cél", fill=10, fs=15)
    s.box("block", 1600, 330, 150, 64, "Akadály", fill=8, fs=15)
    s.junction("k1", 1780, 230, 10, fill=5)
    s.junction("k2", 1880, 230, 10, fill=5)
    s.junction("k3", 1880, 330, 10, fill=5)
    s.wire("r1", "k1", endArrow=False, color=5)
    s.wire("k1", "k2", endArrow=False, color=5)
    s.wire("k2", "k3", endArrow=False, color=5)
    s.wire("k3", "r2", color=5)
    s.note("n1", 300, 600, 560, "Több forrás **egy pontba fut**, onnan egy vonal megy tovább. A csomópont maga is mozgatható.", ["j1"])
    s.note("n2", 1000, 600, 560, "Egy esemény **több célba ágazik**. A kétágú csomópont törlésekor a két ág egyesül.", ["j2"])
    s.note("n3", 1600, 600, 520, "Csomópontokkal a vonal **megtörhető**, így kikerüli a többi dobozt.", ["k2"])
    # Méretek és címkék
    group_title(s, "g4", 600, 820, 1100, "Átmérő, szín, címke és elforgatás")
    s.box("sa", 90, 960, 140, 64, "A", fill=9)
    prev = "sa"
    for i, (size, fill, label, angle) in enumerate([(6, 3, "6", 0), (14, 4, "14 px", -30), (28, 14, "28 px", 30), (48, 16, "48 px", 90), (72, 11, "", None)]):
        jid = "js%d" % i
        s.junction(jid, 270 + i * 190, 960, size, fill=fill, text=label, angle=angle)
        s.wire(prev, jid, endArrow=False, color=fill)
        prev = jid
    s.box("sb", 1240, 960, 140, 64, "B", fill=10)
    s.wire(prev, "sb", color=11)
    s.note("n4", 600, 1150, 1100, "Az **átmérő** 4–128 között állítható, a **szín** a palettából jön. A **címke** a csomópont mellett áll, és a középpont körül **elforgatható** (szög a panelen). Az alakot (kör, négyzet, rombusz) a téma adja.", ["js3"])
    # Konténerben
    group_title(s, "g5", 1650, 820, 560, "Csomópont konténerben")
    s.box("cont", 1650, 1040, 520, 300, "**Alrendszer**", fill=2, vAlign="top", container=True)
    s.box("ci1", 1500, 1000, 150, 56, "Bemenet", fill=9, fs=14, parent="cont")
    s.box("ci2", 1500, 1110, 150, 56, "Gyorsítótár", fill=9, fs=14, parent="cont")
    s.junction("cj", 1680, 1055, 14, fill=12)
    s.nodes[-1]["parent"] = "cont"
    s.box("ci3", 1820, 1055, 150, 56, "Kimenet", fill=10, fs=14, parent="cont")
    s.wire("ci1", "cj", endArrow=False, color=12)
    s.wire("ci2", "cj", endArrow=False, color=12)
    s.wire("cj", "ci3", color=12)
    s.note("n5", 1650, 1320, 560, "A csomópont konténerbe húzható (a konténerrel együtt mozog), de maga nem lehet konténer.", ["cont"])
    return s


# ---------------------------------------------------------------- 3. nyíltípusok
def wire_types(f):
    s = f.sheet("nyiltipusok", "Nyíltípusok")
    s.heading("h", 1000, -120, 1300, "# Nyíltípusok\n\nHat vonaltípus × négy megjelenés. A vonal kijelölése után a panel *Vonaltípus* és *Megjelenés* csoportja váltja; több kijelölt vonalon egyszerre is.")
    types = [("straight", "Egyenes"), ("sCurve", "S-forma"), ("zigzag", "Villám"), ("lightning", "Zigzag"), ("arc", "Íves"), ("rope", "Kötél")]
    looks = [("plain", "Sima"), ("thick", "Vastag"), ("dashed", "Szaggatott"), ("dotted", "Pontozott")]
    colors = [4, 5, 7, 11, 14, 16]
    for c, (look, label) in enumerate(looks):
        s.box("col-" + look, 560 + c * 380, 60, 220, 50, "**%s**\n`%s`" % (label, look), fill=8, fs=14, backgroundMode="translucent")
    for r, (kind, label) in enumerate(types):
        y = 200 + r * 170
        s.box("row-" + kind.lower(), 120, y, 210, 70, "**%s**\n`%s`" % (label, kind), fill=9, fs=15)
        for c, (look, _) in enumerate(looks):
            x = 560 + c * 380
            s.edge({"x": x - 150, "y": y + 45}, {"x": x + 150, "y": y - 45}, type=kind, appearance=look, color=colors[r])
    y0 = 1300
    group_title(s, "g-arrow", 1000, y0 - 30, 900, "Nyílvégek és méretek")
    cases = [("csak a végén", False, True), ("csak az elején", True, False), ("mindkét végén", True, True), ("nyíl nélkül", False, False)]
    for i, (label, start, end) in enumerate(cases):
        x = 330 + i * 450
        s.edge({"x": x - 170, "y": y0 + 80}, {"x": x + 170, "y": y0 + 80}, startArrow=start, endArrow=end, label=label, color=4)
    for i, size in enumerate([1, 2, 3]):
        x = 330 + i * 600
        s.edge({"x": x - 200, "y": y0 + 230}, {"x": x + 200, "y": y0 + 230}, size=size, label="méret %d" % size, color=14, type="sCurve")
    s.edge({"x": 160, "y": y0 + 380}, {"x": 900, "y": y0 + 380}, label="animált vonal", animated=True, color=5, size=2)
    s.edge({"x": 1100, "y": y0 + 380}, {"x": 1840, "y": y0 + 380}, label="felirat a vonalban", labelInLine=True, color=11, size=2, type="arc")
    s.note("n1", 120, -10, 210, "Sorok: a vonal **útja**", ["row-straight"], fs=13)
    s.note("n2", 1880, -10, 300, "Oszlopok: a vonal **megjelenése**", ["col-dotted"], fs=13)
    s.note("n3", 1000, y0 + 560, 1300, "**Tipp:** a munkalap panelén (jobb alsó nyíl) a *vonal-alapértékek* is beállíthatók: az új vonalak ezt a típust és megjelenést kapják. A témák (pl. WhiteBoard, Blueprint) saját vonalívet és töréspontokat is adhatnak (`lineArc`, `linePoints`).", [{"x": 900, "y": y0 + 380}])
    return s


# ---------------------------------------------------------------- 4. animációk
def animations(f):
    s = f.sheet("animaciok", "Animációk")
    s.heading("h", 1000, -100, 1300, "# Animációk\n\nA doboz négyféle mozgást kaphat (*Doboz → Animáció*), a vonal pedig áramló animációt (*Megjelenés → Animáció*). A vezérlősáv **Animációk leállítása** kapcsolója mindet megállítja.")
    anims = [("pulse", "Lüktet", 16, "Figyelemfelhívás: a doboz finoman ki-be nagyul."),
             ("blink", "Villog", 7, "Riasztás, hiba: a doboz halványul és visszaerősödik."),
             ("rock", "Ring", 14, "Folyamatban lévő munka: a doboz jobbra-balra billeg."),
             ("hop", "Ugrál", 5, "Új elem, „nézz ide”: a doboz kis ugrásokat tesz.")]
    for i, (anim, label, fill, desc) in enumerate(anims):
        x = 250 + i * 500
        s.box("a-" + anim, x, 170, 220, 110, "**%s**\n`%s`" % (label, anim), fill=fill, textCol=0, animation=anim, fs=18)
        s.note("n-" + anim, x, 390, 360, desc, ["a-" + anim])
    group_title(s, "g-flow", 1000, 560, 1200, "Áramló vonalak: adatfolyam")
    steps = [("Szenzor", 9), ("Szűrés", 10), ("Elemzés", 18), ("Riport", 20)]
    for i, (label, fill) in enumerate(steps):
        s.box("p%d" % i, 250 + i * 500, 700, 220, 90, "**" + label + "**", fill=fill, elevated=(i == 2))
        if i: s.wire("p%d" % (i - 1), "p%d" % i, animated=True, appearance="thick", color=[4, 5, 14][i - 1], type=["straight", "sCurve", "arc"][i - 1])
    s.junction("fan", 1750, 900, 14, fill=16)
    s.wire("p3", "fan", animated=True, endArrow=False, color=16)
    for i, label in enumerate(["Vezetőség", "Csapat", "Archívum"]):
        s.box("r%d" % i, 1300 + i * 330, 1080, 200, 64, label, fill=8, fs=15)
        s.wire("fan", "r%d" % i, animated=True, color=16, type="sCurve")
    s.note("n-flow", 450, 1010, 700, "Az **animált vonal** pontjai a vonal irányában haladnak: jól mutatja az adat vagy a munka útját. Bármelyik vonaltípussal és megjelenéssel működik.", ["p1"])
    group_title(s, "g-mix", 1000, 1280, 1200, "Kombinációk")
    s.box("m1", 300, 1420, 260, 110, "**Kiemelt + lüktet**\nárnyék és mozgás", fill=4, textCol=0, elevated=True, animation="pulse")
    s.box("m2", 760, 1420, 260, 110, "**Áttetsző + ring**", fill=11, textCol=0, backgroundMode="translucent", animation="rock")
    s.box("m3", 1220, 1420, 260, 110, "**Rombusz + ugrál**", fill=6, shape="diamond", animation="hop")
    s.box("m4", 1680, 1420, 260, 110, "**Ellipszis + villog**", fill=17, textCol=0, shape="ellipse", animation="blink")
    s.wire("m1", "m2", animated=True, color=11)
    s.wire("m2", "m3", animated=True, color=6, type="zigzag")
    s.wire("m3", "m4", animated=True, color=17, type="rope")
    s.note("n-mix", 1000, 1650, 1300, "A mozgás sebességét a téma adja (`motionSpeed`), pl. a NCurses téma kétszeres. A **Liquid Glass** témában a dobozok fényes pereme és a háttérfények is mozognak. Sok animáció teljesítményét a *Teljesítmény → Animált 300 doboz* lap méri.", ["m4"])
    s.link("to-perf", 1000, 1900, 360, 220, "sheet", "perf/animalt-300", "300 animált doboz", name="Teljesítmény: animációk")
    return s


# ---------------------------------------------------------------- 5. YouTube
def youtube(f):
    s = f.sheet("youtube", "YouTube beágyazás")
    s.heading("h", 900, -100, 1200, "# YouTube beágyazás\n\nIllessz be (Ctrl + V) vagy húzz a vászonra egy YouTube-címet: 16 : 9-es linkes doboz lesz belőle, a videó bélyegképével. A **lejátszás gombra** kattintva a videó a dobozban szól.")
    s.link("yt1", 420, 330, 640, 360, "url", "https://www.youtube.com/watch?v=aqz-KE-bpKQ", "Big Buck Bunny (Blender Foundation, nyílt film)")
    s.link("yt2", 1200, 240, 480, 270, "url", "https://youtu.be/jNQXAC9IVRw", "Az első YouTube-videó (2005)")
    s.link("yt3", 1200, 560, 320, 180, "url", "https://www.youtube.com/watch?v=aqz-KE-bpKQ", "Kikapcsolt előnézet", staticPreview=True)
    s.note("n1", 300, 650, 400, "**Lejátszás:** a gombra kattintva a beágyazott lejátszó (`youtube-nocookie.com`) indul a dobozban. A doboz jobb felső sarkánál lévő × zárja be. **Egyszerre egy videó szól**: egy másik indítása az előzőt leállítja, a hangdobozokat szünetelteti.", ["yt1"])
    s.note("n2", 1700, 240, 380, "**Rövid cím** (`youtu.be/…`), **Shorts**, **embed** és **live** cím is felismerődik.", ["yt2"])
    s.note("n3", 1700, 560, 380, "**Előnézet kikapcsolva** (`staticPreview`): a szokásos linkes doboz látszik, kattintásra új lapon nyílik a videó.", ["yt3"])
    s.note("n4", 900, 860, 1200, "**Bélyegkép:** a lap mappájában tárolódik (`.youtube/…`), csak első megjelenéskor töltődik le, és nagyobb dobozhoz nagyobb felbontásban. A letöltött SVG-be és a lap előnézetébe is bekerül, a lejátszás jellel együtt.", ["yt1"])
    group_title(s, "g-links", 900, 1060, 900, "Más külső linkek")
    s.link("l1", 600, 1170, 240, 90, "url", "https://www.swift.org", "A Swift nyelv honlapja", shape="rounded")
    s.link("l2", 900, 1170, 240, 90, "url", "https://vapor.codes", "A szerver keretrendszere", shape="rounded")
    s.link("l3", 1200, 1170, 240, 90, "url", "https://d3js.org", "Nagyítás és grafikon", shape="rounded")
    s.note("n5", 900, 1330, 900, "Külső cím esetén a doboz a webhely ikonját (favicon) és domainjét mutatja. Megnyitás: a hivatkozásjelre kattintva vagy **Ctrl + kattintással**, új lapon.", ["l2"])
    return s


# ---------------------------------------------------------------- 6. táblázat
def tables(f):
    s = f.sheet("tablazat", "Táblázatkezelés")
    s.heading("h", 1000, -120, 1300, "# Táblázatkezelés\n\nA `.tntable` fájl a vásznon szerkeszthető táblázat: képletek, cellaformátumok, keretek. A grafikon **adatvonallal** kötődik a táblázathoz vagy CSV-hez, és élőben frissül.")
    head = {"s": 1}
    money = 3
    rows = [[{"v": "Tétel", **head}, {"v": "Q1", **head}, {"v": "Q2", **head}, {"v": "Q3", **head}, {"v": "Q4", **head}, {"v": "Összesen", **head}]]
    data = [("Szerver", 120000, 120000, 135000, 140000), ("Fejlesztés", 450000, 520000, 480000, 610000),
            ("Marketing", 80000, 95000, 150000, 210000), ("Oktatás", 60000, 40000, 75000, 90000)]
    for r, (label, *vals) in enumerate(data, start=2):
        row = [{"v": label, "s": 2}] + [{"v": v, "s": money} for v in vals]
        row.append({"f": "SUM(B%d:E%d)" % (r, r), "v": sum(vals), "s": 4})
        rows.append(row)
    n = len(data) + 1
    totals = [{"v": "Összesen", "s": 5}]
    for c in "BCDEF":
        col = "BCDEF".index(c)
        value = sum(d[col + 1] for d in data) if col < 4 else sum(sum(d[1:]) for d in data)
        totals.append({"f": "SUM(%s2:%s%d)" % (c, c, n), "v": value, "s": 5})
    rows.append(totals)
    avg = [{"v": "Átlag", "s": 2}] + [{"f": "ROUND(AVERAGE(%s2:%s%d),0)" % (c, c, n), "v": round(sum(d["BCDE".index(c) + 1] for d in data) / len(data)), "s": money} for c in "BCDE"]
    rows.append(avg)
    grand = sum(sum(d[1:]) for d in data)
    share = [{"v": "Részarány", "s": 2}] + [{"f": "F%d/F%d" % (r, n + 1), "v": round(sum(data[r - 2][1:]) / grand, 4), "s": 6} for r in range(2, n + 1)]
    rows.append(share + [""])
    styles = [{}, {"b": 1, "fill": "#3e63dd", "color": "#ffffff", "align": "center"}, {"b": 1},
              {"align": "right", "fmt": {"kind": "currency", "dec": 0, "symbol": "Ft"}},
              {"b": 1, "align": "right", "fill": "#e6f4fe", "fmt": {"kind": "currency", "dec": 0, "symbol": "Ft"}},
              {"b": 1, "align": "right", "fmt": {"kind": "currency", "dec": 0, "symbol": "Ft"}, "border": {"top": {"w": 3, "style": "double"}}},
              {"i": 1, "align": "right", "fmt": {"kind": "percent", "dec": 1}}]
    budget = f.add_file("Költségvetés.tntable", table("tbl-budget", "Költségvetés", rows, styles, widths=[110, 100, 100, 100, 100, 120]))
    s.file("t-budget", "table", budget, "Költségvetés.tntable", 380, 330, 660, 300)
    q_rows = [[{"v": "Negyedév", "s": 1}] + [{"v": d[0], "s": 1} for d in data]]
    for q in range(4):
        q_rows.append(["Q%d" % (q + 1)] + [d[q + 1] for d in data])
    quarters = f.add_file("Negyedévek.tntable", table("tbl-quarters", "Negyedévek", q_rows, [{}, {"b": 1, "fill": "#3e63dd", "color": "#ffffff"}], widths=[90, 90, 100, 100, 90]))
    s.file("t-quarters", "table", quarters, "Negyedévek.tntable", 1100, 170, 500, 150, contentFit=True)
    s.chart("c-bar", 1100, 430, 520, 300, "bar", values=[1, 2, 3, 4], labels=0)
    s.wire("t-quarters", "c-bar", endArrow=False)
    pie_rows = [[{"v": "Platform", "s": 1}, {"v": "Látogató", "s": 1}], ["Asztali", 5400], ["Mobil", 3900], ["Tablet", 1100], ["Egyéb", 300]]
    pie = f.add_file("Látogatók.tntable", table("tbl-pie", "Látogatók", pie_rows, [{}, {"b": 1, "fill": "#29a383", "color": "#ffffff"}], widths=[120, 100]))
    s.file("t-pie", "table", pie, "Látogatók.tntable", 1700, 230, 280, 200, contentFit=True)
    s.chart("c-pie", 1700, 560, 340, 300, "pie", values=[1], labels=0)
    s.wire("t-pie", "c-pie", endArrow=False)
    lines = ["nap,hőmérséklet,páratartalom,szél"]
    random.seed(4)
    for d in range(1, 31):
        lines.append("%d,%.1f,%d,%.1f" % (d, 12 + 8 * math.sin(d / 5) + random.uniform(-1.5, 1.5), 55 + 20 * math.cos(d / 7) + random.randint(-5, 5), 3 + 2 * abs(math.sin(d / 3))))
    csv = f.add_file("időjárás.csv", "\n".join(lines) + "\n")
    s.file("t-csv", "csv", csv, "időjárás.csv", 380, 900, 520, 320)
    s.chart("c-line", 1000, 900, 560, 320, "line", values=[1, 3], labels=0)
    s.chart("c-scatter", 1640, 900, 440, 320, "scatter", values=[2], labels=1)
    s.wire("t-csv", "c-line", endArrow=False, type="sCurve")
    s.wire("t-csv", "c-scatter", endArrow=False, type="arc")
    s.note("n1", 380, 610, 660, "**Képletek:** `SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `ROUND`, `IF` – magyar nevekkel is (`SZUM`, `ÁTLAG`, `HA`). A szerver mentéskor újraszámol. **Formátum:** pénznem, százalék, dátum, tört; félkövér, kitöltés, dupla keret.", ["t-budget"])
    s.note("n2", 1100, 680, 520, "**Adatvonal:** a táblázat és a grafikon közti vonal két végén félkorong áll, és mindig minden objektum mögött fut. Grafikon a táblázat helyi menüjéből: *Grafikon létrehozása*.", ["c-bar"])
    s.note("n3", 2080, 230, 300, "**Tartalom a dobozhoz** (`contentFit`): a táblázat arányosan kitölti a dobozt.", ["t-pie"], fs=13)
    s.note("n4", 700, 1170, 1100, "A **CSV** is táblázatként jelenik meg, és grafikont táplálhat. Egy forrásból több grafikon is készülhet: itt egy vonaldiagram (hőmérséklet, szél) és egy pontdiagram (páratartalom). A grafikonfajta (oszlop, vonal, kör, pont) és az oszlopkiosztás a grafikon panelén állítható.", ["c-line", "c-scatter"])
    s.note("n5", 1000, 1380, 1300, "### Szerkesztés\n\n- **Dupla kattintás** a táblázaton: szerkesztési mód (képletsor, fejlécek)\n- **Enter / Tab**: következő cella · **Esc**: kilépés\n- Kijelölés húzással, másolás és beillesztés Excelből / Numbersből is\n- Az oszlopszélesség a fejléc határán húzható", fill=10)
    return s


# ---------------------------------------------------------------- 7. LiveWeb
WEB_HTML = """<!doctype html>
<html lang="hu">
<head><meta charset="utf-8"><title>Élő vezérlőpult</title><link rel="stylesheet" href="stilus.css"></head>
<body>
<header><h1>Élő vezérlőpult</h1><span id="ora">--:--:--</span></header>
<main>
  <section class="kartya" id="szamlalo-kartya">
    <h2>Számláló</h2>
    <output id="szamlalo">0</output>
    <div class="gombok"><button id="minusz">−</button><button id="plusz">+</button><button id="nulla">0</button></div>
  </section>
  <section class="kartya" id="grafikon-kartya">
    <h2>Szinuszhullám</h2>
    <canvas id="grafikon" width="360" height="160"></canvas>
  </section>
  <section class="kartya" id="lista-kartya">
    <h2>Teendők</h2>
    <form id="uj"><input id="szoveg" placeholder="Új teendő…" autocomplete="off"><button>Hozzáad</button></form>
    <ul id="lista"><li>Vászon megnyitása</li><li>Dupla kattintás a dobozon</li></ul>
  </section>
</main>
<script src="app.js"></script>
</body>
</html>
"""

WEB_CSS = """:root { color-scheme: light dark; --bg: #f5f7fb; --card: #ffffff; --ink: #1c2024; --accent: #3e63dd; }
@media (prefers-color-scheme: dark) { :root { --bg: #111318; --card: #1d2029; --ink: #edeef0; --accent: #7c9cff; } }
* { box-sizing: border-box; }
body { margin: 0; font: 15px/1.4 -apple-system, "Segoe UI", sans-serif; background: var(--bg); color: var(--ink); }
header { display: flex; justify-content: space-between; align-items: center; padding: 12px 18px; background: var(--accent); color: #fff; }
h1 { margin: 0; font-size: 20px; } h2 { margin: 0 0 8px; font-size: 15px; opacity: .75; }
#ora { font: 600 18px ui-monospace, Menlo, monospace; }
main { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 14px; padding: 14px; }
.kartya { background: var(--card); border-radius: 14px; padding: 14px; box-shadow: 0 4px 18px rgb(0 0 0 / .08); }
#szamlalo { display: block; font: 700 54px ui-monospace, Menlo, monospace; text-align: center; color: var(--accent); }
.gombok { display: flex; gap: 8px; justify-content: center; }
button { font: inherit; border: 0; border-radius: 8px; padding: 6px 14px; background: var(--accent); color: #fff; cursor: pointer; }
canvas { width: 100%; height: auto; }
form { display: flex; gap: 6px; } input { flex: 1; font: inherit; padding: 5px 8px; border-radius: 8px; border: 1px solid #8884; background: transparent; color: inherit; }
ul { padding-left: 20px; margin: 10px 0 0; }
"""

WEB_JS = """// Élő vezérlőpult: a ThinkNodes .web dobozában fut (homokozóban, csak a saját szerver erőforrásaival).
const szamlalo = document.getElementById("szamlalo");
let ertek = 0;
const kiir = () => { szamlalo.textContent = ertek; };
document.getElementById("plusz").onclick = () => { ertek++; kiir(); };
document.getElementById("minusz").onclick = () => { ertek--; kiir(); };
document.getElementById("nulla").onclick = () => { ertek = 0; kiir(); };

const ora = document.getElementById("ora");
setInterval(() => { ora.textContent = new Date().toLocaleTimeString("hu-HU"); }, 1000);

const vaszon = document.getElementById("grafikon"), g = vaszon.getContext("2d");
function rajzol(t) {
  const {width: w, height: h} = vaszon;
  g.clearRect(0, 0, w, h);
  g.lineWidth = 3; g.strokeStyle = getComputedStyle(document.documentElement).getPropertyValue("--accent");
  g.beginPath();
  for (let x = 0; x <= w; x += 4) {
    const y = h / 2 + Math.sin(x / 28 + t / 400) * h * 0.32 * Math.cos(t / 2600);
    x ? g.lineTo(x, y) : g.moveTo(x, y);
  }
  g.stroke();
  requestAnimationFrame(rajzol);
}
requestAnimationFrame(rajzol);

document.getElementById("uj").onsubmit = event => {
  event.preventDefault();
  const mezo = document.getElementById("szoveg");
  if (!mezo.value.trim()) return;
  const elem = document.createElement("li");
  elem.textContent = mezo.value.trim();
  document.getElementById("lista").append(elem);
  mezo.value = "";
};
"""

STATIC_HTML = """<!doctype html>
<html lang="hu"><head><meta charset="utf-8"><title>Statikus oldal</title>
<style>
body { margin: 0; font: 16px/1.5 Georgia, serif; background: linear-gradient(160deg, #fdf6e3, #f3e7c9); color: #3b3022; }
article { max-width: 640px; margin: 0 auto; padding: 32px 28px; }
h1 { font-size: 30px; margin: 0 0 6px; } .lead { font-style: italic; color: #7a6542; }
figure { margin: 22px 0; padding: 16px; background: #fffaf0; border-radius: 12px; box-shadow: 0 2px 10px #0001; }
</style></head>
<body><article>
<h1 id="cim">Statikus .web oldal</h1>
<p class="lead">Szkript nélküli HTML és CSS – nem kell hozzá jóváhagyás.</p>
<p>A <b>.web mappa</b> egy kis weboldal a projekten belül: <code>index.html</code>, stíluslap, képek. A dobozon az előnézeti képe látszik, kattintásra megnyílik.</p>
<figure id="abra"><svg viewBox="0 0 300 90" width="100%"><g fill="none" stroke="#b5873b" stroke-width="3"><rect x="10" y="20" width="80" height="50" rx="10"/><rect x="210" y="20" width="80" height="50" rx="10"/><path d="M90 45 H210"/></g><circle cx="150" cy="45" r="7" fill="#b5873b"/></svg>
<figcaption>Két doboz és egy vonal – HTML-ben.</figcaption></figure>
</article></body></html>
"""


def liveweb(f):
    live = f.add_web("elo-oldal", {"index.html": WEB_HTML, "stilus.css": WEB_CSS, "app.js": WEB_JS})
    static = f.add_web("statikus", {"index.html": STATIC_HTML})
    s = f.sheet("liveweb", "LiveWeb – élő weboldal")
    s.heading("h", 1000, -140, 1300, "# LiveWeb – élő weboldal a vásznon\n\nA `.web` mappa egy kis weboldal a projektben. Az **élő** dobozban (`webView: live`) az oldal fut: saját JavaScripttel (`app.js`), homokozóban, csak a saját szerver erőforrásaival.")
    s.link("web-live", 620, 380, 760, 500, "web", "elo-oldal.web", "elo-oldal.web – app.js + stilus.css", webView="live")
    s.link("web-static", 1450, 330, 460, 400, "web", "statikus.web", "statikus.web – előnézeti kép")
    s.box("ext-counter", -120, 330, 220, 80, "**Számláló**\n(`#szamlalo`)", fill=9, fs=15)
    s.box("ext-chart", -120, 560, 220, 80, "**Grafikon**\n(`#grafikon`)", fill=10, fs=15)
    s.edges.append({"id": "anchor-1", "source": "ext-counter", "target": {"node": "web-live", "anchor": "#szamlalo"}, "type": "sCurve", "appearance": "plain", "color": 4, "endArrow": True})
    s.edges.append({"id": "anchor-2", "source": "ext-chart", "target": {"node": "web-live", "anchor": "#grafikon"}, "type": "sCurve", "appearance": "plain", "color": 5, "endArrow": True})
    s.edges.append({"id": "anchor-3", "source": "web-static", "srcAnchor": "#abra", "target": {"node": "web-live", "anchor": "#lista-kartya"}, "type": "arc", "appearance": "dashed", "color": 14, "endArrow": True})
    s.note("n1", 620, 790, 760, "**Használat:** passzívan a vászoné az egér (húzható, kijelölhető). **Dupla kattintás** vagy **Enter** a kijelölt dobozon: az oldal interaktív lesz (gombok, űrlap). **Esc** vagy kattintás kívül: kilépés. Egyszerre legfeljebb 3 élő oldal fut; a képernyőről kikerült 10 mp után elalszik.", ["web-live"])
    s.note("n2", -120, 800, 300, "**Horgonyos vonalvég:** a vonal az oldal egy eleméhez köthető (`#id` vagy `data-anchor`), és görgetéskor követi.", ["ext-chart"], fs=13)
    s.note("n3", 1450, 700, 460, "Szkript nélküli oldal: nem kell jóváhagyás. A dobozon az előnézeti kép látszik; a szerkesztő készíti és tölti fel.", ["web-static"])
    s.note("n4", 1000, 1080, 1300, "### Biztonság\n\n- **Szkriptes .web csak admin jóváhagyással fut**: a jóváhagyás a mappa tartalmi ujjlenyomatához kötődik, bármely fájl változásakor újra kell.\n- A **CSP** nem enged külső (CDN) szkriptet, stílust, betűt, képet; felugró ablak nincs.\n- A projekt többi fájlja `../` hivatkozással érhető el, a közös könyvtár `/common/…` címen.", fill=20)
    return s


# ---------------------------------------------------------------- 8. média
def media(f):
    img_png = f.add_file("aurora.png", assets.aurora_png(), media=True)
    img_frac = f.add_file("fraktál.png", assets.mandelbrot_png(), media=True)
    img_logo = f.add_file("logo.svg", assets.logo_svg(), media=True)
    img_orbit = f.add_file("bolygók.svg", assets.orbit_svg(), media=True)
    melody = assets.melody()
    au_wav = f.add_file("dallam.wav", melody, media=True)
    chime = assets.m4a(assets.chime())
    au_m4a = f.add_file("csengő.m4a", chime, media=True) if chime else f.add_file("csengő.wav", assets.chime(), media=True)
    pdf = f.add_file("Ismertető.pdf", assets.pdf_from_svg(assets.leaflet_svg("ThinkNodes ismertető", [
        "Közös ötletvászon: dobozok, vonalak, fájlok.", "Swift (Vapor) szerver, Vue 3 szerkesztő.",
        "Minden fájl a vásznon élhet: kép, hang, kód, táblázat.", "Ez a PDF a média-tesztlap dokumentumdoboza."])))
    md = f.add_file("jegyzet.md", "# Jegyzet\n\nA **markdown** fájl a vásznon GitHub-nézetben jelenik meg.\n\n- [x] kép\n- [x] hang\n- [ ] videó\n\n| Típus | Doboz |\n|---|---|\n| .png | kép |\n| .wav | hang |\n\n> Dupla kattintással a helyén szerkeszthető.\n")
    txt = f.add_file("olvass-el.txt", "Sima szövegfájl.\nA sortörések megmaradnak, a szöveg tördelődik.\nDupla kattintással szerkeszthető, Esc zárja.\n")
    s = f.sheet("media", "Média támogatás")
    s.heading("h", 1000, -120, 1300, "# Média: képek, hangok, dokumentumok\n\nHúzd a fájlt a vászonra (vagy a vászon alatti **Feltöltés** gomb): a típusa szerinti doboz lesz belőle. A fájl a lap mappájába kerül, az oldaltérképről is letölthető.")
    s.file("i-aurora", "image", img_png, "aurora.png", 260, 260, 400, 250, show=False, text="PNG – generált sarki fény", elevated=True)
    s.file("i-frac", "image", img_frac, "fraktál.png", 740, 260, 400, 300, show=True, text="Fájlnév felül, megjegyzés alul")
    s.file("i-logo", "image", img_logo, "logo.svg", 1180, 260, 240, 240, show=False, text="SVG – vektoros")
    s.file("i-orbit", "image", img_orbit, "bolygók.svg", 1600, 260, 320, 320, show=False, text="SVG animációval (SMIL)")
    s.note("n-img", 740, 560, 1300, "**Kép:** PNG, JPEG, GIF, WebP, SVG (legfeljebb 12 MiB). Átméretezéskor a doboz tartja az arányt (Shift-tel szabad). A panelen: fájlnév mutatása, megjegyzés, **átlátszóság** (alfa és háttérszín), kiemelés, és **link** is tehető rá. Ctrl + C PNG-ként másolja.", ["i-frac", "i-orbit"])
    s.file("a-wav", "audio", au_wav, "dallam.wav", 300, 790, 420, 110, text="WAV – generált dallam (C-dúr)")
    s.file("a-m4a", "audio", au_m4a, "csengő.m4a" if chime else "csengő.wav", 300, 1030, 420, 110, text="AAC (M4A) – csengőhang")
    s.note("n-au", 300, 1250, 420, "**Hang:** MP3, WAV, OGG, FLAC, M4A. Lejátszás / szünet, csúszka, idő. **Egyszerre egy szól**: egy másik indítása az előzőt megállítja.", ["a-wav", "a-m4a"])
    s.file("d-pdf", "document", pdf, "Ismertető.pdf", 860, 860, 300, 160, text="Letöltés a gombbal")
    s.note("n-doc", 860, 1060, 300, "**Dokumentum** (PDF, DOCX, ZIP…): ikon a típus szerint és letöltés gomb.", ["d-pdf"], fs=13)
    s.file("t-md", "text", md, "jegyzet.md", 1330, 950, 420, 400)
    s.file("t-txt", "text", txt, "olvass-el.txt", 1780, 860, 360, 200)
    s.note("n-txt", 1780, 1110, 360, "**Szövegfájl:** a `.md` formázva, a `.txt` sima szövegként. Dupla kattintás: szerkesztés a vásznon, Esc: kész.", ["t-txt", "t-md"], fs=13)
    return s


# ---------------------------------------------------------------- 9. programozás
SWIFT_SOURCE = """import Foundation

/// Egy projekt a ThinkNodes-ban (bemutató modell a struktúra-konténerhez).
struct Projekt: Codable, Identifiable {
    let id: UUID
    var nev: String
    var tulajdonos: String = "admin"
    var lapok: [Lap] = []
    var nyilvanos = false

    /// Számított tulajdonság: a lapok száma.
    var lapszam: Int { lapok.count }
    var dobozszam: Int { lapok.reduce(0) { $0 + $1.dobozok } }

    mutating func ujLap(_ cim: String) -> Lap {
        let lap = Lap(cim: cim)
        lapok.append(lap)
        return lap
    }

    struct Lap: Codable {
        var cim: String
        var dobozok = 0
        var tema: Tema = .alap
    }

    enum Tema: String, Codable { case alap, uveg, terv }
}
"""

JSON_SOURCE = """{
  "nev": "ThinkNodes",
  "verzio": 1.23,
  "port": 8888,
  "tesztmod": false,
  "temak": ["ThinkDefault", "Liquid Glass", "Blueprint", "Minimalist", "NCurses", "WhiteBoard"],
  "szerver": {
    "keretrendszer": "Vapor",
    "nyelv": "Swift",
    "adatkonyvtar": "/var/lib/thinknodes/Projects",
    "tls": null
  },
  "korlatok": {
    "fajlmeret_mib": 12,
    "elo_web_egyszerre": 3,
    "struktura_dobozok": 600
  }
}
"""

JS_SOURCE = """// Rövid példa: a vonal hossza két doboz középpontja között.
export function vonalhossz(a, b) {
  const dx = b.pos.x - a.pos.x, dy = b.pos.y - a.pos.y;
  return Math.hypot(dx, dy);
}

export const szinek = ["#3e63dd", "#29a383", "#e54666"];
"""

CSS_SOURCE = """/* A kódfájlok színezését a szerver végzi (ThinkHighlight). */
.node.is-box:hover {
  filter: drop-shadow(0 4px 12px rgb(0 0 0 / 0.15));
  transition: filter 120ms ease-out;
}
"""


def programming(f):
    swift = f.add_file("Projekt.swift", SWIFT_SOURCE)
    js = f.add_file("konfig.json", JSON_SOURCE)
    jsf = f.add_file("vonal.js", JS_SOURCE)
    css = f.add_file("hover.css", CSS_SOURCE)
    s = f.sheet("programozas", "Programozás – Swift és JSON")
    s.heading("h", 1100, -160, 1400, "# Programozás: Swift és JSON sémája dobozokban\n\nA forrásfájl **struktúra-konténerré** alakítható: a szerkezete valódi dobozokként jelenik meg. A `.json` **kétirányú** (a dobozok szerkesztése visszaíródik), a `.swift` csak olvasható.")
    s.file("f-json", "code", js, "konfig.json", 240, 330, 440, 470)
    s.box("c-json", 900, 330, 520, 420, "", fill=2, name="konfig.json", structure={}, container=True)
    s.wire("f-json", "c-json", endArrow=False)
    s.file("f-swift", "code", swift, "Projekt.swift", 240, 1740, 460, 720)
    # A struktúra-konténer a bal felső sarkától nő (a JSON-é kb. 1200 magas lesz), ezért a Swift-konténer alá kerül.
    s.box("c-swift", 940, 1740, 560, 600, "", fill=2, name="Projekt.swift", structure={}, container=True)
    s.wire("f-swift", "c-swift", endArrow=False)
    s.note("n1", 1700, 230, 520, "**JSON → dobozok:** a doboz **neve a kulcs, szövege az érték**. Objektum `{}` és tömb `[]` konténer; a típus (`Int`, `Double`, `Bool`) halványan a név előtt, a doboz színe a típus színe. Írd át egy doboz szövegét: a JSON-fájl is frissül.", ["c-json"])
    s.note("n2", 1700, 520, 520, "**Létrehozás:** a `.json` fájl dobozán *Doboz-konténer létrehozása*; fordítva bármely konténeren *Mentés .json fájlba*. Gyors eszközök: Újragenerálás, Leválasztás, Tömb / objektum, Összecsukás.", ["c-json"])
    s.note("n3", 1750, 1600, 560, "**Swift → dobozok (csak olvasás):** a struct a konténer, a tulajdonságok dobozok (`let` / `var` jellel), a számított tulajdonság és a függvény **szaggatott keretes**, `ƒ` jellel. A halvány pontozott nyíl a képletben használt tagtól mutat a számított tulajdonság felé.", ["c-swift"])
    s.note("n4", 1750, 1930, 560, "A beágyazott struct (`Lap`) a szülő konténerében áll. Az `enum`, `static` tagok és az `init` nem jelennek meg. A kód módosításakor (a kódszerkesztő elhagyásakor) a dobozok újraépülnek.", ["c-swift"])
    group_title(s, "g-code", 1100, 2420, 900, "Kódszínezés a vásznon")
    s.file("f-js", "code", jsf, "vonal.js", 900, 2640, 440, 260)
    s.file("f-css", "code", css, "hover.css", 1400, 2640, 440, 220)
    s.note("n5", 1150, 2880, 940, "A `.json`, `.css`, `.js`, `.swift`, `.html` és `.md` fájl **színezve** jelenik meg (a szerver színez, ugyanígy az SVG-exportban is). Dupla kattintással a vásznon, egy rétegben szerkeszthető, gépelés közben is színes.", ["f-js"])
    return s


# ---------------------------------------------------------------- 10. konténerek, 11. szöveg és formák
def containers(f):
    s = f.sheet("kontenerek", "Konténerek")
    s.heading("h", 900, -120, 1200, "# Konténerek\n\nHúzz egy dobozt egy másikba: a külső **konténer** lesz, a belső a gyereke. Együtt mozognak, a konténer szövege körbefutja a tartalmat.")
    s.box("k1", 380, 300, 620, 380, "## Szövegkörbefuttatás\n\nA konténer saját szövege **kikerüli** a benne ülő dobozokat, mint egy újságcikk a képet. Kapcsoló: *Szöveg körbefuttatása a tartalom körül*. Ez a bekezdés elég hosszú ahhoz, hogy látsszon, hogyan folyik körbe a jobb oldali doboz mellett és alatta.", fill=2, align="left", vAlign="top", container=True, justified=True)
    s.box("k1a", 560, 320, 200, 120, "**Belső doboz**", fill=9, parent="k1")
    s.box("k2", 1200, 300, 560, 380, "## Zárolt tartalom\n\nA *Tartalom rögzítése* után a gyerekek nem mozdíthatók el külön.", fill=10, align="left", vAlign="top", container=True, locked=True)
    s.box("k2a", 1080, 420, 180, 70, "Rögzítve", fill=8, parent="k2")
    s.box("k2b", 1320, 420, 180, 70, "Rögzítve", fill=8, parent="k2")
    s.box("k3", 800, 960, 1100, 440, "## Egymásba ágyazás", fill=2, align="left", vAlign="top", container=True)
    s.box("k3a", 550, 1000, 480, 260, "### Modul A", fill=9, align="left", vAlign="top", container=True, parent="k3")
    s.box("k3a1", 480, 1040, 150, 56, "Osztály 1", fill=2, fs=14, parent="k3a")
    s.box("k3a2", 660, 1100, 150, 56, "Osztály 2", fill=2, fs=14, parent="k3a")
    s.box("k3b", 1080, 1000, 440, 260, "### Modul B", fill=18, align="left", vAlign="top", container=True, parent="k3")
    s.box("k3b1", 1080, 1080, 170, 56, "Szolgáltatás", fill=2, fs=14, parent="k3b")
    s.wire("k3a2", "k3b1", type="sCurve", color=4)
    s.wire("k3a1", "k3a2", color=3)
    s.note("n1", 380, 600, 620, "A kiürült konténer újra sima doboz lesz. Kiemelt (árnyékos) doboz nem lehet gyerek; konténer csak sima doboz lehet.", ["k1a"])
    s.note("n2", 1200, 600, 560, "Zárolt konténer: a tartalom egy egységként mozog, a gyerekek nem húzhatók ki.", ["k2"])
    s.note("n3", 800, 1300, 1100, "Konténer konténerben: tetszőleges mélységig. A vonalak a szintek között is futhatnak. Húzás közben a célkonténer kiemelődik.", ["k3b"])
    return s


def text_shapes(f):
    s = f.sheet("szoveg-formak", "Szöveg, formák, hátterek")
    s.heading("h", 1000, -120, 1300, "# Szöveg, formák és hátterek\n\nA doboz szövege **markdown**: címsorok, félkövér, dőlt, kód, lista, táblázat. Nyolc forma és öt háttérmód közül lehet választani.")
    s.box("md", 330, 360, 560, 520, "# Címsor 1\n## Címsor 2\n### Címsor 3\n\nSima szöveg **félkövér**, *dőlt*, `kód` és ~~áthúzott~~.\n\n- lista elem\n- másik elem\n  - beágyazott\n\n1. számozott\n2. lista\n\n> Idézet a dobozban.\n\n- [x] kész feladat\n- [ ] nyitott feladat", fill=2, align="left", vAlign="top")
    s.box("tbl", 330, 780, 560, 200, "| Billentyű | Hatás |\n|---|---|\n| Alt + dupla kattintás | szöveg szerkesztése |\n| Shift + dupla kattintás | név szerkesztése |", fill=10, align="left")
    s.note("n-md", 330, 960, 560, "Szerkesztés: **dupla kattintás** a dobozon (forrásnézetben, színezve). A félkövér / dőlt / aláhúzott gomb az egész szövegre hat a markdown fölött.", ["md"])
    shapes = ["rounded", "rectangle", "ellipse", "diamond", "triangle", "pentagon", "hexagon", "parallelogram"]
    labels = ["Lekerekített", "Téglalap", "Ellipszis", "Rombusz", "Háromszög", "Ötszög", "Hatszög", "Paralelogramma"]
    for i, (shape, label) in enumerate(zip(shapes, labels)):
        x = 850 + (i % 4) * 280
        y = 230 + (i // 4) * 190
        s.box("sh-" + shape, x, y, 200, 130, label, fill=[9, 10, 18, 20, 8, 2, 9, 10][i], shape=shape)
    modes = [("solid", "Kitöltött", 4, 0), ("translucent", "Áttetsző", 5, 1), ("empty", "Üres", 7, 1), ("free", "Szabad", 11, 1)]
    for i, (mode, label, fill, ink) in enumerate(modes):
        s.box("bg-" + mode, 850 + i * 280, 680, 200, 100, "**" + label + "**\n`" + mode + "`", fill=fill, textCol=ink, backgroundMode=mode)
    s.box("elev", 850, 880, 200, 100, "**Kiemelt**\nárnyékkal", fill=2, elevated=True)
    s.box("name", 1130, 880, 200, 100, "A doboz fölött a **neve** áll", fill=9, name="Doboz neve", fs=14)
    s.box("tags", 1410, 880, 200, 100, "Címkék: #terv #fontos", fill=18, tags=["terv", "fontos"], fs=14)
    s.box("fit", 1690, 880, 200, 100, "AutoSize: a betű a dobozhoz igazodik", fill=20, fitText=True)
    s.note("n-sh", 1270, 520, 500, "A forma a *Doboz* csoportban választható. A szöveg 9 helyre igazítható (**Ctrl + Alt + húzás**).", ["sh-hexagon"], fs=13)
    s.note("n-bg", 1270, 1080, 1060, "**Háttér:** kitöltött, áttetsző, üres (csak keret), szabad (keret és háttér nélkül). **Név** (Shift + dupla kattintás), **címkék** (a Log `#címke` keresése megtalálja), **AutoSize**.", ["bg-empty", "name", "tags"])
    return s


# ---------------------------------------------------------------- teljesítmény
def perf_grid(f, name, title, boxes, animated=False):
    s = f.sheet(name, title)
    random.seed(boxes * (3 if animated else 1))
    words = "terv mérés doboz vonal hálózat szerver adat forrás cél jegyzet ötlet vázlat modul réteg kapcsolat állapot".split()
    sentence = lambda n: " ".join(random.choice(words) for _ in range(n))
    columns = math.ceil(math.sqrt(boxes * 1.6))
    shapes = ["rounded", "rectangle", "ellipse", "rounded", "rounded", "diamond"]
    anims = ["pulse", "blink", "rock", "hop"]
    ids = []
    for i in range(boxes):
        col, row = i % columns, i // columns
        text = "# " + sentence(2) + "\n\n" + sentence(8) if i % 7 == 0 else sentence(6) if i % 3 == 0 else sentence(2)
        node = dict(id="n%05d" % i, x=col * 260 + random.uniform(-30, 30), y=row * 170 + random.uniform(-25, 25),
                    w=150 + random.randint(0, 80), h=70 + random.randint(0, 50), text=text, fill=2 + i % 6, shape=shapes[i % 6])
        extra = {}
        if i % 11 == 0: extra["elevated"] = True
        if i % 13 == 0: extra["backgroundMode"] = "translucent"
        if animated and i % 3 == 0: extra["animation"] = anims[(i // 3) % 4]
        s.box(node["id"], node["x"], node["y"], node["w"], node["h"], node["text"], fill=node["fill"], shape=node["shape"], **extra)
        ids.append(node["id"])
    types = ["straight", "sCurve", "arc"]
    for i in range(boxes):
        right, below = i + 1, i + columns
        if (i + 1) % columns and right < boxes and i % 3 != 2:
            s.wire(ids[i], ids[right], type=types[i % 3], label=sentence(1) if i % 5 == 0 else None,
                   animated=True if (animated and i % 2 == 0) or i % 17 == 0 else None)
        if below < boxes and i % 2 == 0:
            s.wire(ids[i], ids[below], type=types[(i + 1) % 3], appearance="dashed" if i % 9 == 0 else None,
                   startArrow=True if i % 4 == 0 else None, endArrow=False if i % 10 == 0 else None,
                   animated=True if animated and i % 4 == 0 else None)
    rows = math.ceil(boxes / columns)
    info = ("# %s\n\n%d doboz, %d vonal. Mérés: `node Tests/Perf/bench-test.mjs CÍMKE` (a szerver mappájából), "
            "vagy egy forgatókönyv: `node Tests/Perf/chrome-pan.mjs test/perf/%s`.") % (title, boxes, len(s.edges), name)
    s.box("info", (columns - 1) * 130, -260, 1200, None, info, fill=18, align="left", fs=18, elevated=True)
    return s


def perf_folder(p):
    f = p.folder("perf", "Teljesítmény")
    s = f.sheet("perf", "Teljesítménymérés")
    s.heading("h", 700, -60, 1100, "# Teljesítménymérés\n\nNagy lapok a szerkesztő mérésére: betöltés, üresjárat, pásztázás, nagyítás, húzás. A dobozok azonosítói (`n00000`…) a mérő-adatmappa (`p300`, `p1000`) mintáját követik, így minden Chrome-forgatókönyv fut rajtuk.")
    for i, (name, title, caption) in enumerate([("doboz-1000", "1000 doboz", "1000 doboz, ~1300 vonal"),
                                                 ("doboz-300", "300 doboz", "300 doboz, ~390 vonal"),
                                                 ("animalt-300", "Animált 300 doboz", "100 animált doboz, áramló vonalak")]):
        s.link("l-" + name, 300 + i * 400, 330, 360, 240, "sheet", name, caption, name=title)
    s.note("run", 700, 640, 1100, "### Futtatás\n\n1. Szerver tesztmódban: `server/run.sh --port:8888 --test` (méréshez release build)\n2. `node Tests/Perf/bench-test.mjs CÍMKE` – mindhárom lap: load, idle, pan, zoom, hitch, drag\n3. Eredmény: `.build/perf-results/CÍMKE-chrome.json`, összevetés: `node Tests/Perf/compare.mjs RÉGI ÚJ`\n\nSzűkítés: `TN_SHEETS=test/perf/doboz-300`, `TN_ONLY=load,pan`, `TN_RUNS=1`.", ["l-doboz-300"], fill=10)
    perf_grid(f, "doboz-1000", "1000 doboz összekötve", 1000)
    perf_grid(f, "doboz-300", "300 doboz összekötve", 300)
    perf_grid(f, "animalt-300", "Animált 300 doboz", 300, animated=True)
    p.main["perf"] = "perf"


PAGES = [("kapcsolatok", "Dobozok összekötése", "Vonalak, feliratok, szabad végpont"),
         ("csomopontok", "Csomópontok", "Összefuttatás, szétosztás, címkék"),
         ("nyiltipusok", "Nyíltípusok", "6 út × 4 megjelenés, nyílvégek"),
         ("animaciok", "Animációk", "Doboz- és vonalanimációk"),
         ("youtube", "YouTube beágyazás", "Videó a dobozban"),
         ("tablazat", "Táblázatkezelés", "Képletek, formátumok, grafikonok"),
         ("liveweb", "LiveWeb", "Élő .web oldal saját JS-sel"),
         ("media", "Média", "Kép, hang, PDF, szöveg"),
         ("programozas", "Programozás", "Swift és JSON dobozokban"),
         ("kontenerek", "Konténerek", "Egymásba ágyazás, zárolás"),
         ("szoveg-formak", "Szöveg és formák", "Markdown, 8 forma, hátterek")]


def build(root):
    p = Project(root, "test", "Test")
    f = p.folder("", "Test")
    index_page(f, PAGES)
    connections(f); junctions(f); wire_types(f); animations(f); youtube(f); tables(f)
    liveweb(f); media(f); programming(f); containers(f); text_shapes(f)
    p.main[""] = "test"
    perf_folder(p)
    p.write()
    return p, ["test/elo-oldal.web", "test/statikus.web"]
