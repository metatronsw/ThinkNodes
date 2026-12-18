import Foundation
#if canImport(FoundationXML)
import FoundationXML // Linuxon az XMLParser külön modulban van (macOS-en a Foundation része).
#endif
import ThinkTable
import ThinkTrack

// A rajzmodell: a munkalap, a dobozok és a vonalak adatai, az útvonal és az érvényesítés –
// Vapor nélkül, hogy a szerver és később a natív (iOS) kliens ugyanebből rajzoljon. A szerveroldali kiegészítések
// (Content-megfelelés, a hibák HTTP-állapota) a ThinkCore-ban vannak (RenderBridge.swift).

/// A rajzmodell és a rajzolás hibája. A szerver HTTP-hibává alakítja (ThinkCore: `RenderError: AbortError`).
package struct RenderError: Error, Sendable {
    package enum Kind: Sendable { case invalid, notFound, tooLarge }
    package let kind: Kind
    package let reason: String
    package init(_ kind: Kind, reason: String = "") { self.kind = kind; self.reason = reason }
}

package struct Point: Codable, Equatable, Sendable {
    package var x: Double
    package var y: Double

    package var isValid: Bool {
        x.isFinite && y.isFinite && abs(x) <= 100_000 && abs(y) <= 100_000
    }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(x: Double, y: Double) {
        self.x = x; self.y = y
    }
}

package func automaticBorder(_ fill: String) -> String {
    guard let rgb = Int(fill.dropFirst(), radix: 16) else { return "#526982" }
    // Kézi hex-írás: a String(format:) dobozonként, sokszor hívva drága volt.
    let digits = Array("0123456789abcdef")
    var result = "#"
    for channel in [(rgb >> 16) * 2 / 3, ((rgb >> 8) & 255) * 2 / 3, (rgb & 255) * 2 / 3] {
        result.append(digits[channel >> 4]); result.append(digits[channel & 15])
    }
    return result
}

package enum Shape: String, Codable, Sendable {
    case rounded, rectangle, ellipse, diamond
    case triangle, pentagon, hexagon, parallelogram
    /// Téglalap 45°-ban letört sarkokkal; téglalap, amelynek csak a jobb alsó sarka van (jelentősen) letörve; trapéz
    /// (a teteje rövidebb az aljánál); kapszula (a két rövidebb oldala félkör).
    case chamfered, cutCorner, trapezoid, capsule
    /// Félkapszula: csak a bal, illetve csak a jobb oldala félkör; fordított (a talpán álló helyett csúcsával lefelé
    /// mutató) trapéz és háromszög.
    case capsuleLeft, capsuleRight, invertedTrapezoid, invertedTriangle
}

package enum LabelAlignment: String, Codable, Sendable {
    case left, center, right
}

package enum VerticalAlignment: String, Codable, Sendable { case top, middle, bottom }

/// Objektum hivatkozása (`link` képesség): külső cím, munkalap vagy .web mappa.
package enum NodeLinkKind: String, Codable, Sendable { case url, sheet, web }

package struct NodeLink: Codable, Equatable, Sendable {
    package var kind: NodeLinkKind
    package var target: String

    package var worksheetLink: WorksheetLink? { kind == .web ? nil : WorksheetLink(target) }
    package var webReference: WebPresentationReference? { kind == .web ? try? WebPresentationReference(target) : nil }

    package var isValid: Bool {
        switch (kind, WorksheetLink(target)) {
        case (.url, .website?), (.sheet, .worksheet?): true
        case (.web, _): webReference != nil
        default: false
        }
    }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(kind: NodeLinkKind, target: String) {
        self.kind = kind; self.target = target
    }
}

/// Nagy szövegfájl határa (docs/node-types.md, text típus): e fölött a vásznon csak az eleje látszik, és a tartalom
/// nem az oldalsávon, hanem külön ablakban szerkeszthető. A kliens párja: editor.js `largeTextLimit`.
package let largeTextLimit = 256 * 1024

/// A fájlt tároló objektumok (`text`, `code`, `csv`, `image`, `audio`, `document`) fájlja.
package struct CanvasFile: Codable, Equatable, Sendable {
    package var asset: String
    /// Másik munkalap mappájában lévő fájl a projekten belül: a munkalap útvonala a projekt után
    /// ("" = a projekt gyökere). nil: a saját lap mappája. A mentés csak a saját mappás fájlokat kezeli.
    package var source: String?
    package var filename: String?
    package var showFilename: Bool?
    package var fileExtension: String?
    package var alphaEnabled: Bool?
    @OptionalPaint package var alphaBackground: String? = nil
    /// Szövegfájl változásszámlálója: mentés után nő, a többi kliens ebből tudja, hogy újra kell tölteni.
    package var rev: Int?
    /// Táblázat és csak nézhető Excel-doboz: a mutatott munkalap azonosítója (`sh-…`); nil vagy ismeretlen: az első.
    package var sheet: String?

    /// Közös könyvtár (Public/common): minden projekt olvashatja, senki nem módosíthatja.
    package static let common = "@common"

    package static func validSource(_ source: String) -> Bool {
        if source == common { return true }
        let path = source.hasPrefix(common + "/") ? String(source.dropFirst(common.count + 1)) : source
        if path.isEmpty { return true }
        var segments: [String] = ["project"]
        segments.append(contentsOf: path.split(separator: "/", omittingEmptySubsequences: false).map(String.init))
        return (try? WorksheetPath(segments)) != nil
    }

    /// A szövegtartalom kulcsa (WorksheetStore.fileTexts): a forrással együtt, mert két lap mappájában lehet
    /// azonos nevű fájl, és egy lapon mindkettőre mutathat doboz.
    package var textKey: String { source.map { $0 + "\u{0}" + asset } ?? asset }

    package var isCommon: Bool { source == Self.common || source?.hasPrefix(Self.common + "/") == true }

    /// Közös könyvtárbeli fájl címe (`/common/...`), nyilvános statikus fájlként.
    package var commonURL: String? {
        guard isCommon, let source else { return nil }
        var segments: [String] = ["common"]
        segments.append(contentsOf: source.split(separator: "/").dropFirst().map { WorksheetPath.encodeSegment(String($0)) })
        segments.append(encodeWebAsset(asset))
        return "/" + segments.joined(separator: "/")
    }

    /// A fájlt tároló mappa (főlapjának) útvonala; `own` a doboz saját lapja. Közös könyvtárnál nil.
    package func sheet(from own: WorksheetPath) -> WorksheetPath? {
        guard !isCommon else { return nil }
        guard let source else { return own.folderMain }
        var segments: [String] = [own.parts[0]]
        if !source.isEmpty { segments.append(contentsOf: source.split(separator: "/").map(String.init)) }
        return try? WorksheetPath(segments)
    }

    package var imageStem: String {
        filename ?? (asset as NSString).deletingPathExtension
    }

    /// Megjelenített fájlnév; képnél a tárolt tő + kiterjesztés.
    package func displayName(image: Bool) -> String {
        if image {
            let ext = fileExtension ?? (asset as NSString).pathExtension
            return ext.isEmpty ? imageStem : imageStem + "." + ext
        }
        return filename ?? asset
    }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(asset: String, source: String? = nil, filename: String? = nil, showFilename: Bool? = nil, fileExtension: String? = nil, alphaEnabled: Bool? = nil, alphaBackground: String? = nil, rev: Int? = nil) {
        self.asset = asset; self.source = source; self.filename = filename; self.showFilename = showFilename; self.fileExtension = fileExtension; self.alphaEnabled = alphaEnabled; self.alphaBackground = alphaBackground; self.rev = rev
    }
}

package func validImageStem(_ value: String) -> Bool {
    !value.isEmpty && value.utf8.count <= 200 && !value.hasPrefix(".")
        && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
        && !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || "/\\:".unicodeScalars.contains($0) }
}

package func canvasAssetType(_ name: String) -> String? {
    let parts = name.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 2, let id = UUID(uuidString: String(parts[0])),
          id.uuidString.lowercased() == parts[0] else { return nil }
    return canvasMediaTypes[String(parts[1])]
}

private final class SVGDocument: NSObject, XMLParserDelegate {
    private var hasSVGRoot = false

    package static func matches(_ bytes: Data) -> Bool {
        let document = SVGDocument()
        let parser = XMLParser(data: bytes)
        parser.shouldProcessNamespaces = true
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = document
        return parser.parse() && document.hasSVGRoot
    }

    package func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        guard !hasSVGRoot else { return }
        hasSVGRoot = elementName == "svg" && namespaceURI == "http://www.w3.org/2000/svg"
        if !hasSVGRoot { parser.abortParsing() }
    }

    package func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }

    package func parser(_ parser: XMLParser, foundExternalEntityDeclarationWithName name: String, publicID: String?, systemID: String?) {
        parser.abortParsing()
    }
}

package func matchesMediaHeader(_ bytes: Data, type: String) -> Bool {
    switch type {
    case "image/png": return bytes.starts(with: [137,80,78,71,13,10,26,10])
    case "image/jpeg": return bytes.starts(with: [255,216,255])
    case "image/gif": return bytes.starts(with: "GIF87a".utf8) || bytes.starts(with: "GIF89a".utf8)
    case "image/webp": return bytes.starts(with: "RIFF".utf8) && bytes.dropFirst(8).starts(with: "WEBP".utf8)
    case "image/svg+xml": return SVGDocument.matches(bytes)
    case "audio/mpeg":
        return bytes.starts(with: "ID3".utf8) || (bytes.count >= 4 && bytes[0] == 255 && bytes[1] & 0xe6 == 0xe2)
    case "audio/wav": return bytes.starts(with: "RIFF".utf8) && bytes.dropFirst(8).starts(with: "WAVE".utf8)
    case "audio/ogg": return bytes.starts(with: "OggS".utf8)
    case "audio/flac": return bytes.starts(with: "fLaC".utf8)
    case "audio/mp4": return bytes.dropFirst(4).starts(with: "ftyp".utf8)
    case "audio/aac":
        return bytes.starts(with: "ID3".utf8) || (bytes.count >= 2 && bytes[0] == 255 && bytes[1] & 0xf6 == 0xf0)
    default: return false
    }
}

package let canvasMediaTypes = ["png": "image/png", "jpg": "image/jpeg", "gif": "image/gif", "webp": "image/webp",
                        "svg": "image/svg+xml", "mp3": "audio/mpeg", "wav": "audio/wav", "ogg": "audio/ogg",
                        "flac": "audio/flac", "m4a": "audio/mp4", "aac": "audio/aac"]

/// Streamelt (nagy) feltöltés: ismert típusnál a fájl eleje (fejléce) egyezzen a kiterjesztéssel.
package func matchesUploadHeader(_ header: Data, extension ext: String) -> Bool { matchesAttachmentType(header, extension: ext) }

/// Csatolt (nem média) fájl ellenőrzése: szöveges típusnál a tartalom legyen szöveg, ismert bináris formátumnál a fejléc egyezzen.
package func matchesAttachmentType(_ bytes: Data, extension ext: String) -> Bool {
    if let mime = canvasMediaTypes[ext == "jpeg" ? "jpg" : ext] {
        return matchesMediaHeader(bytes, type: mime)
    }
    switch ext {
    case "pdf": return bytes.starts(with: "%PDF-".utf8)
    case "zip", "docx", "xlsx", "pptx":
        return bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]) || bytes.starts(with: [0x50, 0x4b, 0x05, 0x06])
    default: return ext != "thnode"
    }
}

package enum BoxAnimation: String, Codable, Sendable {
    case none, pulse, blink, rock, hop
}

package enum BoxBackgroundMode: String, Codable, Sendable {
    /// canvas: a háttér a munkalap háttérszíne, a vászon rácsa nélkül. Tárolva nem fordul elő (betöltéskor 0. színű
    /// kitöltés lesz belőle); a rajzolás jelzi vele a 0. színű, kitöltött dobozt (Worksheet.painted).
    /// A megszűnt `empty` (üres) és `translucent` (áttetsző) mód betöltéskor ismeretlen érték: kitöltött lesz belőle.
    /// `free`: Keret nélkül – se háttér, se keret, a szöveg szabadon a vásznon (a Kiemelés nem vet árnyékot).
    case solid, free, canvas
}

/// A grafikon (`chart` típusú objektum) beállítása (Public/chart.js). Az adat a vonallal bekötött táblázatból jön.
package struct ChartSettings: Codable, Equatable, Sendable {
    package static let kinds: Set<String> = ["bar", "line", "pie", "scatter"]
    package static let maximumSeries = 8

    package var kind: String
    /// A kategóriák (pontdiagramnál az x értékek) oszlopa; nil: automatikus, -1: a sorok sorszáma.
    package var labels: Int?
    /// Az értékoszlopok; nil: minden számoszlop.
    package var values: [Int]?
    /// false: az első sor is adat (nincs fejlécsor).
    package var header: Bool?
    /// A munkafüzet munkalapja (azonosító, docs/munkalapok-plan.md); nil vagy ismeretlen: az első munkalap. A grafikon nem
    /// követi a táblázat dobozán mutatott munkalapot.
    package var sheet: String?

    package var isValid: Bool {
        Self.kinds.contains(kind) && (labels.map { (-1..<16384).contains($0) } ?? true) && (sheet.map { !$0.isEmpty && $0.count <= 64 } ?? true)
            && (values.map { !$0.isEmpty && $0.count <= Self.maximumSeries && $0.allSatisfy((0..<16384).contains) } ?? true)
    }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(kind: String, labels: Int? = nil, values: [Int]? = nil, header: Bool? = nil, sheet: String? = nil) {
        self.kind = kind; self.labels = labels; self.values = values; self.header = header; self.sheet = sheet
    }
}

/// Struktúra-konténer beállítása (Public/structure-boxes.js): a vonallal bekötött forrásfájllal (.json) kétirányúan
/// összekötött dobozok konténere. A dobozok valódi dobozok: a név (`Idea.boxName`) a kulcs, a szöveg az érték, a
/// konténer `list` jelzője dönti el, hogy objektum vagy tömb. A szinkront a szerkesztő végzi.
package struct StructureSettings: Codable, Equatable, Sendable {
    /// A forrás ujjlenyomata az utolsó szinkronkor (structure-boxes.js textDigest); nil: még nem generált.
    package var digest: String?
    /// A dobozokból képzett JSON ujjlenyomata az utolsó szinkronkor: ha eltér, a dobozok változtak, és a forrás frissül.
    package var boxes: String?
    /// A forrás nézete: nil – a forrás formátuma (.json, .swift); `schema` – a .json JSON Schema-nézete, csak olvasás
    /// (Public/schema-boxes.js, docs/json-schema-plan.md 1. lépés).
    package var kind: String?

    package var isValid: Bool { (digest.map(validSlug) ?? true) && (boxes.map(validSlug) ?? true) && (kind == nil || kind == "schema") }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(digest: String? = nil, boxes: String? = nil, kind: String? = nil) {
        self.digest = digest; self.boxes = boxes; self.kind = kind
    }
}

package struct Idea: Codable, Equatable, Sendable {
    package var id: String
    /// Típus a regiszterből (`Public/node-types.json`): box, text, code, csv, image, audio, document, junction.
    package var type = "box"
    /// box: sima szöveg; junction: címke; fájltípusok: megjegyzés.
    package var text = ""
    package var file: CanvasFile?
    package var position: Point
    package var width: Double = 176
    package var height: Double = 80
    package var shape: Shape = .rounded
    @StoredPaint package var fill = "#dce9ff"
    package var backgroundMode: BoxBackgroundMode?
    package var resolvedBackgroundMode: BoxBackgroundMode { backgroundMode ?? .solid }
    package var animation: BoxAnimation?
    @StoredPaint package var textColor = "#182335"
    package var border: String { surfaceBorder ?? automaticBorder(fill) }
    package var fitText: Bool?
    package var fontSize: Double = 16
    package var bold: Bool?
    package var italic: Bool?
    package var underline: Bool?
    /// A téma három betűtípusa közül a választott (1 = alap; nil = 1).
    package var font: Int?
    package var justified: Bool?
    package var alignment: LabelAlignment = .center
    package var verticalAlignment: VerticalAlignment?
    package var link: NodeLink?
    /// junction: a címke elforgatása fokban a középpont körül (±90° fölött a szöveg megfordul, hogy olvasható maradjon).
    package var angle: Double?
    /// junction: automatikus címkehely – vízszintes címke azon az oldalon, ahol a legkevesebb vonal fut (az `angle` ilyenkor
    /// nem számít).
    package var labelAuto: Bool?
    package var parent: String?
    /// box: konténer jelző. Konténer az a doboz, amiben éppen van másik objektum; a szerkesztő a jelzőt ehhez igazítja
    /// mentéskor, a rajzolás és az ellenőrzés viszont a tényleges szülő–gyermek kapcsolatból dolgozik (a jelző lehet elavult).
    package var container: Bool?
    /// konténer: szövegkörbefuttatás, alapból bekapcsolva (nil vagy true); false kapcsolja ki. A konténer saját szövege felülről folyik, és soronként kikerüli a közvetlen
    /// gyermekdobozokat (geometry.js labelLayout, Rendering.swift ideaDrawing); a gyermekek helye kézi marad.
    /// A fájlban `textFlow`; a 2026-11-25-i első változat `autoLayout` néven írta, azt a név olvasáskor még elfogadjuk.
    package var textFlow: Bool?
    package var elevated: Bool?
    /// Fájldoboz: a fájlnév látszik-e a doboz fölött; hiányzik = a típus alapértéke (`defaultShowName`).
    package var showName: Bool?
    /// .md fájldoboz: true = a formázott nézet helyett a Markdown-forrás látszik (színezve, egyenközűen; „Nyers nézet”).
    package var rawText: Bool?
    /// Szöveg- és kódfájl doboza: true = a hosszú sorok nem törnek, a doboz vízszintesen is görgethető („Disable Wrap”). A formázott
    /// .md nézetre nem hat, csak a nyers nézetére (`unwrapped`).
    package var noWrap: Bool?
    /// Munkalap- és külső link: true = nincs előnézet, a doboz szövege látszik. .web dobozon nincs (olvasáskor eldobva).
    package var staticPreview: Bool?
    /// .web doboz: a mappa publikus (pillangó ikon a doboz felett); az igazság a .web mappa .settings.json-ja.
    package var webPublic: Bool?
    /// .web doboz: a mappában JavaScript vagy külső hivatkozás van (ikon a link neve előtt): `"approved"` = a projekt
    /// beállítása mindet engedi, `"pending"` = valamit nem enged. Olvasáskor a szerver tölti ki (`WebScripts`), nem tárolt igazság.
    package var webScripts: String?
    /// .web doboz megjelenése: `"live"` = élő weboldal a szerkesztő új rajzolójában (docs/web-elo-ablak-plan.md);
    /// hiányzik = előnézeti kép. Más érték olvasáskor eldobva.
    package var webView: String?
    /// .web doboz oldalnagyítása (0,25–2); hiányzik = 1. Az élő oldalra és az előnézetre is érvényes.
    package var webScale: Double?
    /// Élő .web közös használata (docs/web-kovetes-prezentacio-nelkul-plan.md): `true` = a doboz fogójának műveletei mindenkinél
    /// látszanak, `false` = saját állapot; hiányzik = automatikus (közös, külső szkriptű oldalnál saját).
    package var webShared: Bool?
    /// .web doboz saját pillanatképének változata (a kép a lap mappájában: `.tn-web/<doboz>.webp`); hiányzik = nincs.
    package var webSnapshot: String?
    /// .web doboz kézzel feltöltött tartalékképének változata (`_kepek/<lap>~<doboz>~kezi.*`); hiányzik = nincs.
    package var webManual: String?
    /// Kép mód (`webView: "plain"`): a teljes oldal görgethető képének változata (`_kepek/<lap>~<doboz>~teljes.*`).
    package var webPlain: String?
    /// Élő .web ablak közös állapota (2026-12-07): a megnyitott aloldal a .web címéhez képest (pl. `aloldal.html?x=1`;
    /// hiányzik = a nyitólap) és a görgetése (a lap CSS-képpontjában). Az ablak elengedésekor és a lap elhagyásakor
    /// mentődik; betöltéskor mindenkinél ide nyílik (a passzív kép `scroll`-ja más egységben van, ezért külön mező).
    package var webPage: String?
    package var webScroll: Point?
    /// Text NAGYBETŰS megjelenítése (doboz szövege, doboz alatti Text, szövegfájl); a tárolt szöveg nem változik.
    package var uppercase: Bool?
    /// Kép és előnézetes doboz kerete: kép alapból ki (true = be), előnézet alapból be (false = ki); színe a doboz színe.
    package var frame: Bool?
    /// A keret vastagsága (nil = 1,6, mint minden doboz kerete).
    package var frameWidth: Double?
    /// Táblázatdoboz: a tartalom arányos (torzítás nélküli) nagyítással a dobozhoz igazodik (editor.js tableFitZoom); a tárolt oszlopszélességek és sormagasságok nem változnak.
    package var contentFit: Bool?
    /// Papírfelület (téma `paper`) szövegszíne; nem tárolt mező, a `Worksheet.painted` tölti ki (Rendering.swift fileBox).
    package var paperInk: String? = nil
    /// A doboz szövegének olvasható színe, ha a beállított szín a felületen nem elég kontrasztos; nem tárolt mező,
    /// a `Worksheet.painted` tölti ki (Rendering.swift labelInk).
    package var labelInk: String? = nil
    /// A vászon előtt álló szöveg (a doboz neve, a fájlnév, a megjegyzés, a link felirata) olvasható színe: világos
    /// vásznon sötét, sötéten világos; nem tárolt mező, a `Worksheet.painted` tölti ki (Rendering.swift canvasInk).
    package var canvasInk: String? = nil
    /// Konténerbe tett doboznál a doboz közepe fölött / alatt álló konténerek (a legbelső elöl) függőleges sávja a doboz
    /// közepéhez mérve, és az azon olvasható tinta: a név és a megjegyzés sorai ebből kapnak színt (`outsideInk`). Nem
    /// tárolt mező; csak annál a doboznál van kitöltve, amelynek van a dobozon kívül álló szövege (`Worksheet.painted`).
    package var inkHosts: [InkHost]? = nil
    package struct InkHost: Equatable, Sendable { package var top: Double; package var bottom: Double; package var ink: String }
    /// A doboz közepétől `dy` távolságra álló sor színe: a legbelső konténeré, amelybe beleesik, különben a vászoné.
    package func outsideInk(_ dy: Double) -> String? {
        guard let hosts = inkHosts else { return canvasInk }
        return hosts.first { dy >= $0.top && dy <= $0.bottom }?.ink ?? canvasInk
    }
    /// Kiemelt szabadkézi doboz alapszíne (a tábla színe); nem tárolt mező, a renderWorksheetCanvas tölti ki.
    package var sketchBase: String? = nil
    /// Vászonszínű felület textúrás vásznon: a keret színe a vászonszínből (a kitöltés ilyenkor mintára mutat);
    /// nem tárolt mező, a renderWorksheetCanvas tölti ki.
    package var surfaceBorder: String? = nil
    /// Görgethető tartalom (szövegfájl, CSV, táblázat) mentett görgetési helyzete képpontban: minden résztvevő és a
    /// megtekintő is ezt látja. Az állítja, aki a dobozt kijelölve görget.
    package var scroll: Point?
    /// Grafikon (`chart` típus) beállítása: fajta, kategória- és értékoszlopok.
    package var chart: ChartSettings?
    /// Struktúra-konténer (sima doboz): a bekötött forrásfájllal való szinkron állapota.
    package var structure: StructureSettings?
    /// Doboz neve (a fájlban `name`): a doboz fölött áll, mint a fájlnév, tördelve, a szöveg igazításával (nameLayout).
    /// Struktúra-konténerben a JSON-kulcs. Legfeljebb 255 karakter, egy bekezdés (sortörés nélkül).
    package var boxName: String?
    /// Struktúra-konténerben a konténer fajtája: true = tömb, false = objektum; nil = nem struktúra része.
    package var list: Bool?
    /// A név előtt halványan álló jel (pl. Swift-forrásnál `let`, `var`, `ƒ`); legfeljebb 24 karakter, csak dobozon.
    package var nameNote: String?
    /// Számított érték (Swift-forrás számított változója): szaggatott keret; csak dobozon.
    package var computed: Bool?
    /// Buboréksúgó (pl. a JSON Schema `description` szövege): a szerkesztőben a doboz fölé állva látszik, a vásznon nem
    /// foglal helyet; legfeljebb 2000 karakter, csak dobozon.
    package var hint: String?
    /// Struktúra-konténerben kézzel beállított szélesség (átméretezés): a konténer ehhez igazítja az oszlopai számát, a
    /// doboz szövege ehhez tördel (Public/structure-boxes.js). 64–4096; csak dobozon.
    package var layoutWidth: Double?
    /// Struktúra-konténerben kézzel beállított magasság: a doboz / konténer legalább ilyen magas marad. 40–4096; csak dobozon.
    package var layoutHeight: Double?
    /// Összecsukott (struktúra-)konténer: csak a neve és az összegzése látszik; a tartalma nem rajzolódik, a rá mutató vonalak
    /// a konténerhez futnak (Rendering.swift collapsedView). Csak dobozon.
    package var collapsed: Bool?
    /// Közös törzs (docs/vonalvezetes-plan.md 8.): a doboz egyforma megjelenésű Circuit vonalai a szétválásig egy
    /// úton futnak. Csak látvány: a vonalak külön vonalak maradnak.
    package var bundle: Bool?
    /// Címkék (`#címke`): a naplóbejegyzések ezen keresztül is a dobozhoz köthetők. Tárolt alak:
    /// `#` nélkül, kisbetűvel (ThinkTrack `TrackText.normalizedTag`); legfeljebb 32, a vásznon nem látszanak.
    package var tags: [String]?
    /// Sima doboz (`type == "box"`) megjegyzése a doboz alatt: sima szöveg, ugyanazzal a rajzzal, mint a fájldoboz
    /// megjegyzése (ott a `text` mező az; Rendering.swift `commentText`). Linkes (előnézetes) dobozon nem látszik.
    package var comment: String?
    /// Példány (docs/instance-plan.md): a csoport azonosítója. A csoport tagjai ugyanazon a lapon állnak, a közös mezőik
    /// (minden, ami nem saját: `Idea.keepingOwn`) egyeznek; a lapfájlban a közös rész csoportonként egyszer áll
    /// (`Worksheet` kódolása). Csak sima dobozon (`type == "box"`), gyermek és struktúra nélkül.
    package var instance: String?
    /// A példány sorszáma a csoportban (a fájlban `no`); létrehozás után nem változik.
    package var instanceNo: Int?
    /// Hány tagja van a csoportnak: csak megjelenítéshez, nem tárolt mező (`Worksheet.rankedInstances` tölti ki).
    package var instanceTotal: Int? = nil
    /// A név után látszó jel: `[összes/sorszám]`; csak a `rankedInstances` után, legalább két példánynál.
    package var instanceMark: String? { instanceTotal.flatMap { total in instanceNo.map { "[\(total)/\($0)]" } } }
    /// A bekapcsolható keret alapvastagsága (editor.js defaultFrameWidth).
    package var defaultFrameWidth: Double { isImage ? 3.2 : 1.6 }
    package var hasFrame: Bool { isImage ? frame == true : type == "preview" && frame != false }
    /// Az élő .web ablak aloldala (`webPage`): a .web címéhez képest relatív, kifelé nem mutathat.
    package static func validWebPage(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 2048 && !value.hasPrefix("/") && !value.contains("..") && !value.contains("\\")
            && !value.contains("://") && !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
    }

    /// A pillanatkép változata: rövid, betűkből, számokból és kötőjelből álló jel (címbe és fájlnévbe kerül).
    package static func validWebSnapshot(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 40 && value.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || $0 == 45 }
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, text, file, fitText, shape, fill, backgroundMode, animation, bold, italic, underline, font, justified, link
        case angle, labelAuto, parent, container, textFlow, elevated, showName, rawText, noWrap, staticPreview, webPublic, webScripts, webView, webScale, webShared, webSnapshot, webManual, webPlain, webPage, webScroll, uppercase, frame, frameWidth, scroll, chart, contentFit
        case structure, list, nameNote, computed, hint, layoutWidth, layoutHeight, collapsed, bundle, tags, comment, instance
        case instanceNo = "no"
        case boxName = "name"
        case position = "pos", width = "w", height = "h", textColor = "textCol"
        case fontSize = "fontSz", alignment = "align", verticalAlignment = "vAlign"
    }

    package var root: String { NodeTypes.root(type) }
    /// A fájlnév alapból képnél és hangnál rejtett, minden más fájlnál látszik (editor.js defaultShowName).
    package var defaultShowName: Bool { file != nil && root != "image" && root != "audio" }
    package var showsName: Bool { file != nil && (showName ?? defaultShowName) }
    /// Linkes doboz előnézettel: a kép kitölti a dobozt, a szöveg buboréksúgóban (geometry.js labelLayout).
    /// .web-nél mindig; munkalap- és külső linknél, ha az előnézet nincs kikapcsolva (`staticPreview`).
    package var fillsWithPreview: Bool {
        guard let link else { return false }
        return link.kind == .web || staticPreview != true
    }
    package var isJunction: Bool { root == "junction" }
    package var isBox: Bool { root == "box" }
    package var isImage: Bool { root == "image" }
    package var isTextFile: Bool { root == "text" }
    /// Struktúra-konténer forrása: .json vagy .swift szövegfájl-doboz (geometry.js isStructureFileNode).
    package var isStructureSource: Bool {
        guard let file, type == "code" || type == "text" else { return false }
        return ["json", "swift"].contains(((file.filename ?? file.asset) as NSString).pathExtension.lowercased())
    }
    package func has(_ trait: String) -> Bool { NodeTypes.has(type, trait) }

    /// Rövid név (kereső, akadálymentes felirat, listák): fájlnév, illetve a szöveg első sora formázójelek nélkül.
    package var name: String {
        if let file { return file.displayName(image: isImage) }
        if let boxName, !boxName.trimmingCharacters(in: .whitespaces).isEmpty { return String(boxName.prefix(120)) }
        return plainFirstLine(text)
    }
    /// A doboz nevének legnagyobb hossza (karakter).
    package static let nameLimit = 255

    /// A doboz méretkorlátja (a kliens párja: Public/web-live.js `boxLimits`): 64–4096 × 40–4096. A .web doboz hosszú,
    /// keskeny oldalhoz tovább nyúlhat: a hosszabb oldala legfeljebb 16 000, a területe legfeljebb 4096².
    package static let webSide = 16_000.0, webArea = 4096.0 * 4096.0
    package static func sizeFits(width: Double, height: Double, web: Bool) -> Bool {
        guard width.isFinite, height.isFinite else { return false }
        return web ? (64...webSide).contains(width) && (40...webSide).contains(height) && width * height <= webArea
            : (64...4096).contains(width) && (40...4096).contains(height)
    }

    /// Érvényes, ismétlés nélküli címkék (legfeljebb 32); üres lista helyett nil.
    package static func normalizedTags(_ raw: [String]?) -> [String]? {
        var result: [String] = []
        for tag in (raw ?? []).compactMap(TrackText.normalizedTag) where !result.contains(tag) && result.count < 32 { result.append(tag) }
        return result.isEmpty ? nil : result
    }

    package var isValid: Bool {
        guard NodeTypes.isKnown(type), validSlug(id), position.isValid, text.utf8.count <= 100_000,
              isJunction ? (4...128).contains(width) && height == width : Self.sizeFits(width: width, height: height, web: link?.kind == .web),
              elevated != true || (parent == nil && !isJunction),
              frameWidth.map({ (0.5...32).contains($0) }) ?? true,
              scroll.map({ $0.isValid && $0.x >= 0 && $0.y >= 0 }) ?? true,
              chart.map({ $0.isValid && type == "chart" }) ?? true,
              structure.map({ $0.isValid && type == "box" }) ?? true, list == nil || type == "box",
              boxName.map({ root == "box" && $0.count <= Self.nameLimit && !$0.contains(where: \.isNewline) }) ?? true,
              nameNote.map({ type == "box" && $0.count <= 24 && !$0.contains(where: \.isNewline) }) ?? true, computed == nil || type == "box",
              hint.map({ type == "box" && $0.count <= 2000 }) ?? true,
              layoutWidth.map({ type == "box" && $0.isFinite && (64...4096).contains($0) }) ?? true,
              layoutHeight.map({ type == "box" && $0.isFinite && (40...4096).contains($0) }) ?? true, collapsed == nil || type == "box",
              tags.map({ Idea.normalizedTags($0) == $0 }) ?? true,
              comment.map({ root == "box" && file == nil && $0.utf8.count <= 100_000 }) ?? true,
              instance.map({ validSlug($0) && type == "box" && structure == nil && list == nil && container != true && (instanceNo ?? 0) >= 1 }) ?? (instanceNo == nil),
              (1...10000).contains(fontSize), fontSize.rounded() == fontSize, (1...3).contains(font ?? 1),
              [fill, textColor, border].allSatisfy(validColor),
              link.map({ $0.isValid && has("link") }) ?? true,
              angle.map({ $0.isFinite && isJunction }) ?? true, labelAuto == nil || isJunction, container != true || isBox,
              !isJunction || (text.count <= 120 && !text.contains("\n")) else { return false }
        guard let kind = NodeTypes.fileKind(type) else { return file == nil }
        guard let file, validImageStem(file.asset), file.filename.map(validImageStem) ?? true,
              file.fileExtension.map({ !$0.isEmpty && !$0.contains(".") && validImageStem($0) }) ?? true,
              (file.rev ?? 0) >= 0, file.sheet.map({ (type == "table" || type == "xlsx") && !$0.isEmpty && $0.count <= 64 }) ?? true, file.alphaBackground.map(validColor) ?? true,
              file.source.map(CanvasFile.validSource) ?? true else { return false }
        switch kind {
        case "media":
            // Közös (másik lapról vagy tallózóból beillesztett) fájl valódi névvel is hivatkozhat.
            let byName = file.source != nil ? canvasMediaTypes[(file.asset as NSString).pathExtension.lowercased()] : nil
            return (canvasAssetType(file.asset) ?? byName)?.hasPrefix(root + "/") == true
        default:
            return canvasAssetType(file.asset) == nil && (file.asset as NSString).pathExtension.lowercased() != "thnode"
        }
    }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(id: String, type: String = "box", text: String = "", file: CanvasFile? = nil, position: Point, width: Double = 176, height: Double = 80, shape: Shape = .rounded, fill: String = "#dce9ff", backgroundMode: BoxBackgroundMode? = nil, animation: BoxAnimation? = nil, textColor: String = "#182335", fitText: Bool? = nil, fontSize: Double = 16, bold: Bool? = nil, italic: Bool? = nil, underline: Bool? = nil, font: Int? = nil, justified: Bool? = nil, alignment: LabelAlignment = .center, verticalAlignment: VerticalAlignment? = nil, link: NodeLink? = nil, angle: Double? = nil, parent: String? = nil, container: Bool? = nil, textFlow: Bool? = nil, elevated: Bool? = nil, webPublic: Bool? = nil, webView: String? = nil, webScale: Double? = nil, webSnapshot: String? = nil, uppercase: Bool? = nil, frame: Bool? = nil, frameWidth: Double? = nil, contentFit: Bool? = nil, paperInk: String? = nil, labelInk: String? = nil, sketchBase: String? = nil, surfaceBorder: String? = nil, scroll: Point? = nil, chart: ChartSettings? = nil, structure: StructureSettings? = nil, boxName: String? = nil, list: Bool? = nil, nameNote: String? = nil, computed: Bool? = nil, layoutWidth: Double? = nil, layoutHeight: Double? = nil, collapsed: Bool? = nil, tags: [String]? = nil, comment: String? = nil, instance: String? = nil, instanceNo: Int? = nil) {
        self.id = id; self.type = type; self.text = text; self.file = file; self.position = position; self.width = width; self.height = height; self.shape = shape; self.fill = fill; self.backgroundMode = backgroundMode; self.animation = animation; self.textColor = textColor; self.fitText = fitText; self.fontSize = fontSize; self.bold = bold; self.italic = italic; self.underline = underline; self.font = font; self.justified = justified; self.alignment = alignment; self.verticalAlignment = verticalAlignment; self.link = link; self.angle = angle; self.parent = parent; self.container = container; self.textFlow = textFlow; self.elevated = elevated; self.webPublic = webPublic; self.webView = webView; self.webScale = webScale; self.webSnapshot = webSnapshot; self.uppercase = uppercase; self.frame = frame; self.frameWidth = frameWidth; self.contentFit = contentFit; self.paperInk = paperInk; self.labelInk = labelInk; self.sketchBase = sketchBase; self.surfaceBorder = surfaceBorder; self.scroll = scroll; self.chart = chart; self.structure = structure; self.boxName = boxName; self.list = list; self.nameNote = nameNote; self.computed = computed; self.layoutWidth = layoutWidth; self.layoutHeight = layoutHeight; self.collapsed = collapsed; self.tags = tags; self.comment = comment; self.instance = instance; self.instanceNo = instanceNo
    }
}

/// A szöveg első nem üres sora (a doboz rövid neve).
package func plainFirstLine(_ text: String) -> String {
    let line = text.split(whereSeparator: \.isNewline).first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
    return String(String(line).trimmingCharacters(in: .whitespaces).prefix(120))
}

package enum ConnectionType: String, Codable, CaseIterable, Sendable {
    case straight, sCurve, zigzag, lightning, arc, rope, wavy
    /// Áramköri vonal (docs/kliens-vezetes-circuit-plan.md): derékszögű váz (`Connection.via`), a sarkai helyén ferde,
    /// a vízszinteshez 60°-os szakasszal (`Connection.cuts`); derékszög nincs. Az útját a szerkesztő számolja. Egyedül
    /// ez használ töréspontokat. A régi „ortho” (derékszögű) vonal beolvasáskor ez lesz (a szerkesztő újravezeti).
    case circuit

    /// Az automatikusan vezetett (töréspontos) vonaltípus.
    package var isRouted: Bool { self == .circuit }

    package init(from decoder: any Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let type = name == "ortho" ? .circuit : ConnectionType(rawValue: name) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Ismeretlen vonaltípus: \(name)"))
        }
        self = type
    }

    package var label: String {
        switch self {
        case .straight: "Egyenes"
        case .sCurve: "S-forma"
        case .zigzag: "Villám"
        case .lightning: "Zigzag"
        case .arc: "Íves"
        case .rope: "Kötél"
        case .wavy: "Hullámos"
        case .circuit: "Circuit"
        }
    }
}

/// A vonal megjelenése. A „vastag” (`thick`) 2026-12-10-én megszűnt: beolvasáskor sima vonal lesz, eggyel nagyobb mérettel.
package enum ConnectionAppearance: String, Codable, CaseIterable, Sendable {
    case plain, dashed, dotted
}

package struct ConnectionTarget: Equatable, Codable, Sendable {
    package var node: String?
    package var point: Point?
    /// Élő .web doboz egy elemére kötött vég: az elem CSS-választója az oldalon (docs/web-elo-ablak-plan.md 5.5).
    /// Csak `node` mellett érvényes; a hely az oldalból (élő) vagy a tárolt horgony-helyekből jön, híján a doboz széle.
    package var anchor: String?
    /// Szabadon elhelyezett vég a dobozon belül (SHIFT + elengedés): a hely a doboz méretéhez mért arány, `[x, y]`
    /// (0–1, a bal felső saroktól); mozgatáskor és átméretezéskor arányosan követi a dobozt. Csak `node` mellett érvényes.
    /// Horgony mellett (nagy weboldal-elemre CTRL-lel kötött vég) az arány az elem téglalapján belül értendő; ha az elem
    /// helye nem ismert, a hely nem számít (a vég az elemhez, híján a doboz széléhez kötődik).
    package var at: [Double]?

    package func isValid(in nodeIDs: Set<String>) -> Bool {
        if let node {
            return point == nil && nodeIDs.contains(node) && anchor.map(Self.validAnchor) != false
                && at.map(Self.validAt) != false
        }
        return anchor == nil && at == nil && point?.isValid == true
    }

    /// A szabad hely: két véges szám 0 és 1 között.
    package static func validAt(_ value: [Double]) -> Bool {
        value.count == 2 && value.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 }
    }

    /// A horgony választója: nem üres, legfeljebb 256 karakter, vezérlőkarakter nélkül. A 2026 eleji kísérleti
    /// formátum égtáj-horgonyai (`n`, `sw`, …) nem választók: eldobva, a vég a doboz egészéhez kötődik.
    package static func validAnchor(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 256 && !value.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
            && !["n", "ne", "e", "se", "s", "sw", "w", "nw", "c"].contains(value)
    }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(node: String? = nil, point: Point? = nil, anchor: String? = nil, at: [Double]? = nil) {
        self.node = node; self.point = point; self.anchor = anchor; self.at = at
    }
}

extension ConnectionTarget {
    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        node = try? fields.decode(String.self, forKey: .node)
        point = try? fields.decode(Point.self, forKey: .point)
        // Érvénytelen horgony eldobva: a vég a doboz egészéhez kötődik.
        let selector = try? fields.decode(String.self, forKey: .anchor)
        anchor = node != nil && selector.map(Self.validAnchor) == true ? selector : nil
        // Érvénytelen szabad hely eldobva: a vég a doboz (vagy a horgony-elem) széléhez kötődik.
        let place = try? fields.decode([Double].self, forKey: .at)
        at = node != nil && place.map(Self.validAt) == true ? place : nil
    }
}

package struct Connection: Equatable, Codable, Sendable {
    package var id: String
    package var source: String?
    package var sourcePoint: Point?
    /// A forrásvég horgonya (`ConnectionTarget.anchor` párja); csak `source` mellett érvényes.
    package var sourceAnchor: String?
    /// A forrásvég szabad helye a dobozon belül (`ConnectionTarget.at` párja); JSON-kulcsa `srcAt`.
    package var sourceAt: [Double]?
    package var target: ConnectionTarget
    package var type: ConnectionType = .straight
    package var appearance: ConnectionAppearance = .plain
    package var animated: Bool?
    @OptionalPaint package var color: String? = nil
    /// Vonalméret: 1 (vékony, alapértelmezett), 2 (közepes), 3 (vastag). A tényleges vastagság a méret alapértéke
    /// (`baseWidths`) szorozva a téma vonaltípusonkénti szorzójával (`Graphics.lineScale`, geometry.js edgePaint). Az egyedi vastagság
    /// (régi `w` mező) megszűnt.
    package var size: Int?
    /// A témából feloldott vonalvastagság (nem tárolt mező; renderWorksheetCanvas tölti ki).
    package var width: Double?
    package var startArrow: Bool?
    package var endArrow: Bool?
    package var label: String?
    package var labelInLine: Bool?
    /// A felirat vízszintesen a vonal közepén (nem forgatva), a vonal a helyén megszakad; csak a `\n` tör sort.
    package var labelFlat: Bool?
    /// A váz töréspontjai (`[[x, y], …]`, lapkoordináta, a forrástól a cél felé): csak Circuit vonalon. Nem önálló
    /// objektumok: a vonal egy vonal marad, a pontok csak a rajzolt utat adják. A szerkesztő útkeresője írja (route-core.js).
    package var via: [[Double]]?
    /// A két vég (doboz vagy szabad pont) közepe a töréspontok számolásakor: `[forrás x, y, cél x, y]`. Ha azóta mindkét
    /// vég ugyanannyival mozdult el (csoport, konténer mozgatása), a rajzoló a töréspontokat is ennyivel tolja.
    package var viaAt: [Double]?
    /// `"manual"`: a töréspontokat kézzel (MCP) adták meg, az automatikus vezetés kihagyja; híján automatikus.
    package var route: String?
    /// Hidak (docs/vonal-athidalas-plan.md): a pontok, ahol a vonal ívvel lép át egy másik Circuit vonalon (`[[x, y], …]`,
    /// a töréspontokkal egy koordinátákban: a `viaAt` eltolása rájuk is áll). Csak rajz; a szerkesztő írja
    /// (circuit-core.js).
    package var hops: [[Double]]?
    package var hopPoints: [Point] { type.isRouted ? (hops ?? []).map { Point(x: $0[0], y: $0[1]) } : [] }
    /// Circuit vonal: a váz sarkainak levágása a sarkok sorrendjében (a vízszintes szár felőli rész hossza; a függőleges
    /// száron ennek √3-szorosa). Hiányzó érték: alap levágás (OrthoLine.swift circuitRoute). A szerkesztő útkeresője írja.
    package var cuts: [Double]?
    /// Közös törzs vonalanként (a szerkesztő `/törzs` parancsa): `true` – a forrás dobozánál az egyforma megjelenésű
    /// társaival közös törzsön indul (a doboz kapcsolója nélkül is), `false` – soha nem kötegelt (a doboz kapcsolója és az
    /// automatikus kötegelés sem fogja össze); híján a doboz kapcsolója és az automatikus szabály dönt.
    package var bundle: Bool?

    package static let viaLimit = 64
    package static func validVia(_ value: [[Double]]?) -> Bool {
        guard let value else { return true }
        return value.count <= viaLimit && value.allSatisfy { $0.count == 2 && Point(x: $0[0], y: $0[1]).isValid }
    }
    package static func validViaAt(_ value: [Double]?) -> Bool {
        guard let value else { return true }
        return value.count == 4 && value.allSatisfy { $0.isFinite && abs($0) <= 100_000 }
    }
    package var viaPoints: [Point] { type.isRouted ? (via ?? []).map { Point(x: $0[0], y: $0[1]) } : [] }
    package var isManualRoute: Bool { type.isRouted && route == "manual" }
    package static func validCuts(_ value: [Double]?) -> Bool {
        guard let value else { return true }
        return value.count <= viaLimit && value.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 100_000 }
    }

    /// A felirat: sima, többsoros szöveg (a `\n` sortörés, más vezérlőkarakter nem), legfeljebb `labelLimit` UTF-16 egység.
    package static let labelLimit = 300
    package static func validLabel(_ value: String?) -> Bool {
        guard let value else { return true }
        return value.utf16.count <= labelLimit && !value.unicodeScalars.contains { $0 != "\n" && CharacterSet.controlCharacters.contains($0) }
    }

    private enum CodingKeys: String, CodingKey {
        case id, source, target, type, appearance, animated, color, size, startArrow, endArrow, label, labelInLine, labelFlat, via, viaAt, route, hops, cuts, bundle
        case sourcePoint = "srcPt", sourceAnchor = "srcAnchor", sourceAt = "srcAt"
    }

    package var origin: ConnectionTarget { ConnectionTarget(node: source, point: sourcePoint, anchor: sourceAnchor, at: sourceAt) }
    package var strokeColor: String { color ?? "#526982" }
    package static let maximumWidth: Double = 32
    /// A három méret alapvastagsága (geometry.js lineBaseWidths; egyezniük kell).
    package static let baseWidths: [Double] = [2, 5, 10.5]
    package var sizeIndex: Int { min(3, max(1, size ?? 1)) - 1 }
    /// A vastagság a téma szorzójával (`scale`: vonaltípus neve → szorzó, akár megjelenésenként; híján 1).
    package func scaledWidth(_ scale: [String: LineScale]?) -> Double {
        min(Self.maximumWidth, Self.baseWidths[sizeIndex] * (scale?[type.rawValue]?.factor(appearance) ?? 1))
    }
    package var strokeWidth: Double { width ?? scaledWidth(nil) }
    package var lineWidth: Double { min(Self.maximumWidth, strokeWidth * (appearance == .dotted ? 2 : 1)) }
    package var pulseWidth: Double { min(Self.maximumWidth, lineWidth * 1.45) }
    package var hasStartArrow: Bool { startArrow ?? false }
    package var hasEndArrow: Bool { endArrow ?? true }

    /// Tagonkénti konstruktor (kifejezetten megírva: más modulból a fordító által készített nem érhető el).
    package init(id: String, source: String? = nil, sourcePoint: Point? = nil, sourceAnchor: String? = nil, sourceAt: [Double]? = nil, target: ConnectionTarget, type: ConnectionType = .straight, appearance: ConnectionAppearance = .plain, animated: Bool? = nil, color: String? = nil, size: Int? = nil, width: Double? = nil, startArrow: Bool? = nil, endArrow: Bool? = nil, label: String? = nil, labelInLine: Bool? = nil) {
        self.id = id; self.source = source; self.sourcePoint = sourcePoint; self.sourceAnchor = sourceAnchor; self.sourceAt = sourceAt; self.target = target; self.type = type; self.appearance = appearance; self.animated = animated; self.color = color; self.size = size; self.width = width; self.startArrow = startArrow; self.endArrow = endArrow; self.label = label; self.labelInLine = labelInLine
    }
}

extension Connection {
    private enum LegacyKey: String, CodingKey { case style, w }
    private enum LegacyStyle: String, Decodable { case arrow, both, solid, dashed, rope }

    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try? decoder.container(keyedBy: LegacyKey.self).decodeIfPresent(LegacyStyle.self, forKey: .style)
        id = (try? fields.decode(String.self, forKey: .id)) ?? "line-\(decoder.codingPath.last?.intValue ?? 0)"
        source = (try? fields.decode(String.self, forKey: .source))
        sourcePoint = (try? fields.decode(Point.self, forKey: .sourcePoint))
        let anchor = try? fields.decode(String.self, forKey: .sourceAnchor)
        sourceAnchor = source != nil && anchor.map(ConnectionTarget.validAnchor) == true ? anchor : nil
        let place = try? fields.decode([Double].self, forKey: .sourceAt)
        sourceAt = source != nil && place.map(ConnectionTarget.validAt) == true ? place : nil
        target = (try? fields.decode(ConnectionTarget.self, forKey: .target)) ?? ConnectionTarget()
        if target.node == nil && target.point == nil { target.point = Point(x: 0, y: 0) }
        if source == nil && sourcePoint == nil { sourcePoint = Point(x: 0, y: 0) }
        type = (try? fields.decode(ConnectionType.self, forKey: .type)) ?? (legacy == .rope ? .rope : .straight)
        let storedAppearance = try? fields.decode(String.self, forKey: .appearance)
        appearance = storedAppearance.flatMap(ConnectionAppearance.init(rawValue:)) ?? (legacy == .dashed ? .dashed : .plain)
        animated = try? fields.decode(Bool.self, forKey: .animated)
        color = (try? fields.decode(StoredPaint.self, forKey: .color).wrappedValue)
        // Régi egyedi vastagság (`w`): a legközelebbi méretre vált (az eddigi alapértelmezett 2 a vékony).
        let oldWidth = try? decoder.container(keyedBy: LegacyKey.self).decodeIfPresent(Double.self, forKey: .w)
        size = (try? fields.decode(Int.self, forKey: .size)) ?? oldWidth.map { $0 <= 3.5 ? 1 : $0 <= 7.5 ? 2 : 3 }
        // A megszűnt vastag megjelenés (kétszeres vastagság): sima vonal, eggyel nagyobb mérettel.
        if storedAppearance == "thick" { size = min(3, (size ?? 1) + 1) }
        if size == 1 { size = nil }
        startArrow = (try? fields.decode(Bool.self, forKey: .startArrow)) ?? (legacy == .both ? true : nil)
        endArrow = (try? fields.decode(Bool.self, forKey: .endArrow)) ?? (legacy == .rope || legacy == .solid ? false : nil)
        label = (try? fields.decode(String.self, forKey: .label))
        labelInLine = try? fields.decode(Bool.self, forKey: .labelInLine)
        labelFlat = (try? fields.decode(Bool.self, forKey: .labelFlat)) == true ? true : nil
        bundle = try? fields.decode(Bool.self, forKey: .bundle)
        // Töréspont és kézi jel csak Circuit vonalon; érvénytelen lista eldobva (a vonal alapalakban rajzolódik).
        if type.isRouted {
            let points = try? fields.decode([[Double]].self, forKey: .via)
            via = points.flatMap { !$0.isEmpty && Self.validVia($0) ? $0 : nil }
            let ends = try? fields.decode([Double].self, forKey: .viaAt)
            viaAt = via != nil ? ends.flatMap { Self.validViaAt($0) ? $0 : nil } : nil
            route = (try? fields.decode(String.self, forKey: .route)) == "manual" ? "manual" : nil
            let jumps = try? fields.decode([[Double]].self, forKey: .hops)
            hops = jumps.flatMap { !$0.isEmpty && Self.validVia($0) ? $0 : nil }
            if type == .circuit {
                let cut = try? fields.decode([Double].self, forKey: .cuts)
                cuts = cut.flatMap { !$0.isEmpty && Self.validCuts($0) ? $0 : nil }
            }
        }
    }
}

package struct Worksheet: Codable, Sendable, Equatable {
    package var appearance: Appearance?
    package var schemaVersion = Worksheet.currentSchema
    package var revision = 1
    package var resetRevision: Int?
    package var title: String
    package var text: String?
    package var textJustified: Bool?
    @OptionalPaint package var background: String? = nil
    package var gridSpacing: Double?
    package var creator: String?
    package var nodes: [Idea] = []
    package var edges: [Connection] = []

    // A memberwise inicializáló pontos mása: modulhatáron túl (ThinkNodes) a szintetizált `internal` maradna.
    package init(appearance: Appearance? = nil, schemaVersion: Int = Worksheet.currentSchema, revision: Int = 1,
                 resetRevision: Int? = nil, title: String, text: String? = nil,
                 textJustified: Bool? = nil, background: String? = nil, gridSpacing: Double? = nil,
                 creator: String? = nil, nodes: [Idea] = [], edges: [Connection] = []) {
        self.appearance = appearance
        self.schemaVersion = schemaVersion
        self.revision = revision
        self.resetRevision = resetRevision
        self.title = title
        self.text = text
        self.textJustified = textJustified
        self.background = background
        self.gridSpacing = gridSpacing
        self.creator = creator
        self.nodes = nodes
        self.edges = edges
    }

    private enum CodingKeys: String, CodingKey {
        case appearance, schemaVersion, revision, resetRevision, title, text, textJustified, background
        case creator, nodes, edges, instances
        case gridSpacing = "gridStep"
    }

    /// 3: egységes objektumtípusok (docs/node-types.md). Régebbi munkalapot nem töltünk be, migráció nincs.
    package static let currentSchema = 3

    package var backgroundColor: String { background ?? "#f5f8fc" }

    private var junctionDegrees: [String: Int] {
        var counts: [String: Int] = [:]
        for edge in edges {
            if let source = edge.source { counts[source, default: 0] += 1 }
            if let target = edge.target.node, target != edge.source { counts[target, default: 0] += 1 }
        }
        return counts
    }

    private var duplicateConnections: [Int] {
        var pairs = Set<[String]>()
        return edges.indices.filter { i in
            guard let from = edges[i].source, let to = edges[i].target.node else { return false }
            // Horgonyos vég (élő .web doboz eleme): ugyanarra a dobozra több vonal is mehet, ha más elemhez kötött.
            // Ugyanígy a szabad helyre (SHIFT) kötött vég: más helyre mutató vonal nem ismétlődő útvonal.
            func place(_ at: [Double]?) -> String { at.map { $0.map { String($0) }.joined(separator: ",") } ?? "" }
            return !pairs.insert([from, edges[i].sourceAnchor ?? "", place(edges[i].sourceAt), to, edges[i].target.anchor ?? "", place(edges[i].target.at)]).inserted
        }
    }

    /// `changedOnly`: a lap egy már érvényes (tárolt) lapból készült, és legfeljebb ezek az objektumai változtak – az
    /// objektumonkénti (csak magától az objektumtól függő) ellenőrzés csak rajtuk fut; a lap egészét érintő szabályok
    /// (egyedi azonosítók, vonalvégek, ismétlődő útvonal, példánycsoportok, csomópontok, konténerlánc) mindig.
    package func validate(changedOnly scope: ChangedObjects? = nil) throws {
        // Változatlan vonalak között nincs új ismétlődő útvonal (a tárolt lap érvényes volt).
        guard scope?.edges.isEmpty == true || duplicateConnections.isEmpty else {
            throw RenderError(.invalid, reason: "Ezen az útvonalon már van kábel.")
        }
        if let appearance {
            guard let theme = Themes.catalog.first(where: { $0.id == appearance.theme }),
                  theme.palettes.contains(where: { $0.id == appearance.palette }) else {
                throw RenderError(.invalid, reason: "Érvénytelen munkalaptéma, paletta vagy mód.")
            }
        }
        let nodeIDs = Set(nodes.map(\.id))
        guard schemaVersion == Worksheet.currentSchema, revision > 0, revision < Int.max, validTitle(title),
              (text?.utf8.count ?? 0) <= 100_000, validColor(backgroundColor),
              (6...160).contains(gridSpacing ?? 32),
              nodes.count <= 2_000, edges.count <= 4_000,
              nodeIDs.count == nodes.count, scope?.edges.isEmpty == true || Set(edges.map(\.id)).count == edges.count,
              nodes.allSatisfy({ node in (scope.map { !$0.nodes.contains(node.id) } ?? false) || node.isValid }), edges.allSatisfy({ edge in
                  // A vonalvégek a dobozoktól függnek (törölt doboz): minden vonalon; a többi a vonal saját adata.
                  guard edge.origin.isValid(in: nodeIDs) && edge.target.isValid(in: nodeIDs) else { return false }
                  if let scope, !scope.edges.contains(edge.id) { return true }
                  return validSlug(edge.id)
                      && (edge.source == nil || edge.source != edge.target.node)
                      && validColor(edge.strokeColor) && (1...3).contains(edge.size ?? 1)
                      && Connection.validLabel(edge.label) && Connection.validVia(edge.via) && Connection.validViaAt(edge.viaAt)
                      && (edge.viaAt == nil || edge.via != nil)
                      && (edge.type.isRouted || (edge.via == nil && edge.route == nil && edge.hops == nil)) && (edge.route == nil || edge.route == "manual")
                      && Connection.validVia(edge.hops) && Connection.validCuts(edge.cuts) && (edge.cuts == nil || edge.type == .circuit)
              })
        else {
            throw RenderError(.invalid, reason: "Érvénytelen munkalapadat.")
        }
        let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        // Példány: nincs gyermeke, a sorszáma a csoportban egyedi, a csoport közös mezői egyeznek.
        var groups: [String: (shared: Idea, numbers: Set<Int>)] = [:]
        for node in nodes {
            if let parent = node.parent, byID[parent]?.instance != nil {
                throw RenderError(.invalid, reason: "Példány dobozba nem tehető másik doboz.")
            }
            guard let group = node.instance, let number = node.instanceNo else { continue }
            let part = node.sharedPart(id: group)
            if var known = groups[group] {
                guard known.shared == part, known.numbers.insert(number).inserted else {
                    throw RenderError(.invalid, reason: "Érvénytelen példánycsoport.")
                }
                groups[group] = known
            } else { groups[group] = (part, [number]) }
        }
        let degrees = junctionDegrees
        var checked = Set<String>()
        for node in nodes {
            if node.isJunction && degrees[node.id, default: 0] < 2 {
                throw RenderError(.invalid, reason: "A csomóponthoz legalább két vonal szükséges.")
            }
            var path = Set<String>()
            var current = node
            while let id = current.parent, !checked.contains(current.id) {
                guard path.insert(current.id).inserted, let parent = byID[id], parent.isBox else {
                    throw RenderError(.invalid, reason: "Érvénytelen konténerkapcsolat.")
                }
                current = parent
            }
            checked.formUnion(path)
        }
    }
}


package func validSlug(_ value: String) -> Bool {
    !value.isEmpty && value.utf8.count <= 64 && value.utf8.allSatisfy {
        (97...122).contains($0) || (48...57).contains($0) || $0 == 45
    }
}

private func validTitle(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.count <= 120
        && !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
}

private func validComment(_ value: String?) -> Bool {
    guard let value else { return true }
    return value.utf16.count <= 500 && !value.unicodeScalars.contains {
        CharacterSet.controlCharacters.contains($0)
    }
}

private func validColor(_ value: String) -> Bool {
    paintID(value) != nil || value.utf8.count == 7 && value.first == "#" && value.dropFirst().utf8.allSatisfy {
        (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
    }
}

/// Egy munkalap helye: a mappa (`parts`, a projekttel kezdve) és benne a lapfájl neve
/// kiterjesztés nélkül (`sheet`). Egy mappában több lap lehet. A lap címe (`url`) mindig `mappa/lapnév`, a főlapé is:
/// állandó, a főlap váltása nem változtatja. A mappa címe csak a főlapra irányít (a projekt beállítása szerint, ennek
/// hiányában a legrégebbi lap). Az `init(_:)` a mappa maga (`sheet == nil`, „a mappa főlapja”): a lapfájlt a tároló a
/// lemez alapján keresi meg. A címből a `WorksheetStore.sheetPath` dönti el, hogy az utolsó szegmens almappa vagy lap.
package struct WorksheetPath: Sendable {
    /// A lapot tartalmazó mappa útvonala (projekt, almappák).
    package let parts: [String]
    /// A lapfájl neve kiterjesztés nélkül; nil: a mappa főlapja, még feloldatlanul.
    package let sheet: String?
    /// A mappa főlapja-e (a mappa címe erre irányít).
    package let isMain: Bool
    /// Megjelenített név (letöltési fájlnév, új lap címe): a lap neve, feloldatlan főlapnál a mappáé.
    package let name: String
    /// Kanonikus cím a gyökér után, kódolt szegmensekkel: lapnál `mappa/lapnév`, feloldatlan főlapnál a mappa címe.
    package let url: String

    /// Az első szegmensként foglalt nevek: a szerver saját címei (az `mcp` a központi MCP-végpont), és a `common` (a közös könyvtár statikus címe, `/common/...`).
    private static let reserved = ["account", "admin", "api", "common", "export", "login", "logout", "health", "mcp", "open", "vendor"]

    /// A mappa útvonala kódolt szegmensekkel, perjelek nélkül a két végén (`projekt/sub`); API-címekhez és azonosítónak.
    package var folderURL: String { parts.map(Self.encodeSegment).joined(separator: "/") }

    // Oldalcímek (docs/url-plan.md): az útvonalban csak a mappa (perjellel a végén), a lapot a `?page=` jelöli. Query
    // nélkül a szerkesztő jön be; `?map`: oldaltérkép, `?log`: a projekt naplója, `?file`: a projekt fájllistája.

    /// A mappa címe: `/projekt/sub/` (a mappa főlapjának szerkesztője).
    package var folderAddress: String { "/" + folderURL + "/" }
    /// A lap `?page=` értéke: nil a főlapnál (és a feloldatlan főlapnál) – annak a címe a mappa címe.
    package var pageValue: String? { isMain ? nil : sheet.map(Self.encodeSegment) }
    /// A lap a szerkesztőben: `/projekt/sub/` (főlap) vagy `/projekt/sub/?page=lap`.
    package var address: String { folderAddress + (pageValue.map { "?page=" + $0 } ?? "") }
    /// A lap mappájának oldaltérképe, a lap kijelölve: `/projekt/sub/?map` vagy `/projekt/sub/?map&page=lap`.
    package var mapAddress: String { folderAddress + "?map" + (pageValue.map { "&page=" + $0 } ?? "") }
    /// A projekt naplója: `/projekt/?log`.
    package var logAddress: String { "/" + Self.encodeSegment(parts[0]) + "/?log" }
    /// A projekt csevegése teljes oldalon: `/projekt/?chat`.
    package var chatAddress: String { "/" + Self.encodeSegment(parts[0]) + "/?chat" }
    /// A projekt fájllistája: `/projekt/?file`.
    package var filesAddress: String { "/" + Self.encodeSegment(parts[0]) + "/?file" }
    /// A mappa főlapja (feloldatlanul).
    package var folderMain: WorksheetPath { sheet == nil ? self : (try? WorksheetPath(parts)) ?? self }

    /// A mappa főlapja (a lapfájlt a tároló keresi meg).
    package init(_ raw: [String]) throws {
        let parts = raw.map(\.precomposedStringWithCanonicalMapping)
        try Self.check(parts)
        self.parts = parts
        self.sheet = nil
        self.isMain = true
        self.name = parts.last!
        self.url = parts.map(Self.encodeSegment).joined(separator: "/")
    }

    /// A mappa egy megnevezett lapja; `main`: ez a mappa főlapja.
    package init(folder raw: [String], sheet rawSheet: String, main: Bool) throws {
        let parts = raw.map(\.precomposedStringWithCanonicalMapping)
        let sheet = rawSheet.precomposedStringWithCanonicalMapping
        let segments = parts + [sheet]
        try Self.check(segments)
        guard Self.validSegment(sheet) else { throw RenderError(.notFound, reason: "Érvénytelen munkalapútvonal.") }
        self.parts = parts
        self.sheet = sheet
        self.isMain = main
        self.name = sheet
        self.url = segments.map(Self.encodeSegment).joined(separator: "/")
    }

    private static func check(_ segments: [String]) throws {
        guard let first = segments.first, segments.count <= 12,
              !reserved.contains(first.lowercased()),
              segments.allSatisfy(validSegment)
        else { throw RenderError(.notFound, reason: "Érvénytelen munkalapútvonal.") }
    }

    /// Mappa- és lapfájlnév (fizikai név) a megadott névből (új vagy átnevezett projekt, mappa, munkalap): csak ASCII –
    /// kisbetű, számjegy, `-` és `_`; az ékezetes betű ékezet nélkül (`á` → `a`, `ő` → `o`), a szóközök (egymás után
    /// többé is) egy `_`, minden más jel kimarad. Így a címekben soha nincs százalékos kódolás. Legfeljebb 180 karakter;
    /// használható betű nélkül üres szöveg. A megjelenített név (cím) a megadott név marad (DocumentPolicy.title, a lap címe).
    package static func slug(_ name: String) -> String {
        let folded = name.precomposedStringWithCanonicalMapping
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var result = "", space = false
        for scalar in folded.unicodeScalars {
            if scalar.properties.isWhitespace { space = !result.isEmpty; continue }
            guard scalar.isASCII, CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_" else { continue }
            if space { result += "_"; space = false }
            result.unicodeScalars.append(scalar)
            if result.count >= 180 { break }
        }
        return result.lowercased()
    }

    package static func validSegment(_ part: String) -> Bool {
        !part.isEmpty && part.utf8.count <= 180 && part.unicodeScalars.allSatisfy {
            CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
                || CharacterSet.nonBaseCharacters.contains($0) || $0 == "-" || $0 == "_"
        }
    }

    package static func encodeSegment(_ segment: String) -> String {
        segment.utf8.map { byte in
            switch byte {
            case 48...57, 65...90, 97...122, 45, 95: String(UnicodeScalar(byte))
            default: String(format: "%%%02X", byte)
            }
        }.joined()
    }
}


extension Idea {
    /// A csomópont (pötty) legkisebb átmérője; a szerkesztő választható méretei: 10, 20, 30 (editor.js junctionSizes).
    package static let junctionMinimum = 10.0
    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(String.self, forKey: .id)
        type = try fields.decode(String.self, forKey: .type)
        text = (try? fields.decode(String.self, forKey: .text)) ?? ""
        file = try fields.decodeIfPresent(CanvasFile.self, forKey: .file)
        position = (try? fields.decode(Point.self, forKey: .position)) ?? Point(x: 0, y: 0)
        let junction = NodeTypes.root(type) == "junction"
        // A csomópont legkisebb átmérője 10 (2026-12-14-ig 5 is lehetett: a régi lapok kisebb csomópontja betöltéskor megnő).
        let decodedWidth = (try? fields.decode(Double.self, forKey: .width)) ?? (junction ? 12 : 176)
        width = junction ? max(Idea.junctionMinimum, decodedWidth) : decodedWidth
        let decodedHeight = (try? fields.decode(Double.self, forKey: .height)) ?? (junction ? width : 80)
        height = junction ? max(Idea.junctionMinimum, decodedHeight) : decodedHeight
        shape = (try? fields.decode(Shape.self, forKey: .shape)) ?? .rounded
        fill = (try? fields.decode(StoredPaint.self, forKey: .fill).wrappedValue) ?? "#dce9ff"
        // Ismeretlen mód (pl. a megszűnt "blurred") kitöltött háttérként töltődik be.
        backgroundMode = (try? fields.decodeIfPresent(String.self, forKey: .backgroundMode)).flatMap { $0 }.flatMap(BoxBackgroundMode.init(rawValue:))
        // A régi, külön „vászonszín” háttérmód helyett a paletta 0. színe (a téma vászonszíne) a vászonszínű felület.
        if backgroundMode == .canvas { backgroundMode = nil; fill = "@0" }
        animation = try? fields.decode(BoxAnimation.self, forKey: .animation)
        textColor = (try? fields.decode(StoredPaint.self, forKey: .textColor).wrappedValue) ?? "#182335"
        fitText = try? fields.decode(Bool.self, forKey: .fitText)
        fontSize = (try? fields.decode(Double.self, forKey: .fontSize)) ?? 16
        bold = try? fields.decode(Bool.self, forKey: .bold)
        italic = try? fields.decode(Bool.self, forKey: .italic)
        underline = try? fields.decode(Bool.self, forKey: .underline)
        font = try? fields.decode(Int.self, forKey: .font)
        justified = try? fields.decode(Bool.self, forKey: .justified)
        alignment = (try? fields.decode(LabelAlignment.self, forKey: .alignment)) ?? .center
        verticalAlignment = try? fields.decode(VerticalAlignment.self, forKey: .verticalAlignment)
        link = try fields.decodeIfPresent(NodeLink.self, forKey: .link)
        angle = try? fields.decode(Double.self, forKey: .angle)
        labelAuto = (try? fields.decode(Bool.self, forKey: .labelAuto)) == true ? true : nil
        parent = try? fields.decode(String.self, forKey: .parent)
        container = try? fields.decode(Bool.self, forKey: .container)
        enum FormerKey: String, CodingKey { case autoLayout }
        textFlow = (try? fields.decode(Bool.self, forKey: .textFlow))
            ?? (try? decoder.container(keyedBy: FormerKey.self).decode(Bool.self, forKey: .autoLayout))
        elevated = try? fields.decode(Bool.self, forKey: .elevated)
        showName = try? fields.decode(Bool.self, forKey: .showName)
        rawText = try? fields.decode(Bool.self, forKey: .rawText)
        noWrap = try? fields.decode(Bool.self, forKey: .noWrap)
        // .web dobozon nincs előnézet-kapcsoló (a képet a böngésző készíti): a régi érték eldobva.
        staticPreview = (try? fields.decodeIfPresent(NodeLink.self, forKey: .link))?.kind == .web ? nil
            : try? fields.decode(Bool.self, forKey: .staticPreview)
        webPublic = try? fields.decode(Bool.self, forKey: .webPublic)
        webScripts = (try? fields.decode(String.self, forKey: .webScripts)).flatMap { ["approved", "pending"].contains($0) ? $0 : nil }
        // Az élő nézet mezői csak .web linken és érvényes értékkel maradnak meg.
        let web = (try? fields.decodeIfPresent(NodeLink.self, forKey: .link))?.kind == .web
        let view = try? fields.decode(String.self, forKey: .webView)
        webView = web && (view == "live" || view == "plain") ? view : nil
        let plain = try? fields.decode(String.self, forKey: .webPlain)
        webPlain = web && plain.map(Self.validWebSnapshot) == true ? plain : nil
        let scale = try? fields.decode(Double.self, forKey: .webScale)
        webScale = web && scale.map({ $0.isFinite && $0 >= 0.25 && $0 <= 2 && $0 != 1 }) == true ? scale : nil
        webShared = web ? try? fields.decode(Bool.self, forKey: .webShared) : nil
        let snapshot = try? fields.decode(String.self, forKey: .webSnapshot)
        webSnapshot = web && snapshot.map(Self.validWebSnapshot) == true ? snapshot : nil
        let manual = try? fields.decode(String.self, forKey: .webManual)
        webManual = web && manual.map(Self.validWebSnapshot) == true ? manual : nil
        let page = try? fields.decode(String.self, forKey: .webPage)
        webPage = web && page.map(Self.validWebPage) == true ? page : nil
        let webScrolled = try? fields.decode(Point.self, forKey: .webScroll)
        webScroll = web && webScrolled.map({ $0.isValid && $0.x >= 0 && $0.y >= 0 }) == true ? webScrolled : nil
        uppercase = try? fields.decode(Bool.self, forKey: .uppercase)
        frame = try? fields.decode(Bool.self, forKey: .frame)
        frameWidth = try? fields.decode(Double.self, forKey: .frameWidth)
        contentFit = (try? fields.decode(Bool.self, forKey: .contentFit)) == true ? true : nil
        scroll = try? fields.decode(Point.self, forKey: .scroll)
        chart = try? fields.decode(ChartSettings.self, forKey: .chart)
        structure = try? fields.decode(StructureSettings.self, forKey: .structure)
        boxName = (try? fields.decode(String.self, forKey: .boxName)).flatMap { $0.isEmpty ? nil : $0 }
        list = try? fields.decode(Bool.self, forKey: .list)
        nameNote = (try? fields.decode(String.self, forKey: .nameNote)).flatMap { $0.isEmpty ? nil : $0 }
        computed = (try? fields.decode(Bool.self, forKey: .computed)) == true ? true : nil
        hint = (try? fields.decode(String.self, forKey: .hint)).flatMap { $0.isEmpty ? nil : $0 }
        layoutWidth = try? fields.decode(Double.self, forKey: .layoutWidth)
        layoutHeight = try? fields.decode(Double.self, forKey: .layoutHeight)
        collapsed = (try? fields.decode(Bool.self, forKey: .collapsed)) == true ? true : nil
        bundle = (try? fields.decode(Bool.self, forKey: .bundle)) == true ? true : nil
        tags = Idea.normalizedTags(try? fields.decode([String].self, forKey: .tags))
        comment = (try? fields.decode(String.self, forKey: .comment)).flatMap { $0.isEmpty ? nil : $0 }
        instance = try? fields.decode(String.self, forKey: .instance)
        instanceNo = instance == nil ? nil : try? fields.decode(Int.self, forKey: .instanceNo)
        normalizePreview()
    }

    /// Előnézetes link-doboz (`preview`): minden linkes doboz ez, mindig téglalap (5 px lekerekítés), animáció nélkül.
    /// A régi, linkes `box` betöltéskor átáll; link nélkül a `preview` visszaáll `box`-ra.
    package mutating func normalizePreview() {
        if type == "box", link != nil { type = "preview" }
        if type == "preview", link == nil { type = "box" }
        if type == "preview" { shape = .rectangle; animation = nil }
    }
}

extension Worksheet {
    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        appearance = try fields.decodeIfPresent(Appearance.self, forKey: .appearance)
        schemaVersion = (try? fields.decode(Int.self, forKey: .schemaVersion)) ?? 0
        revision = (try? fields.decode(Int.self, forKey: .revision)) ?? 1
        resetRevision = try? fields.decode(Int.self, forKey: .resetRevision)
        title = (try? fields.decode(String.self, forKey: .title)) ?? "Munkalap"
        text = try? fields.decode(String.self, forKey: .text)
        textJustified = try? fields.decode(Bool.self, forKey: .textJustified)
        background = try? fields.decode(StoredPaint.self, forKey: .background).wrappedValue
        gridSpacing = try? fields.decode(Double.self, forKey: .gridSpacing)
        creator = try? fields.decode(String.self, forKey: .creator)
        if schemaVersion != Worksheet.currentSchema {
            throw RenderError(.invalid, reason: "Régi formátumú vagy ismeretlen sémájú munkalap.")
        }
        nodes = try fields.decode([Idea].self, forKey: .nodes)
        edges = fields.contains(.edges) ? try fields.decode([Connection].self, forKey: .edges) : []
        // Példányok: a fájlban a közös rész csoportonként egyszer áll (`instances`); a memóriában minden példány teljes doboz.
        if fields.contains(.instances) {
            let shared = Dictionary((try fields.decode([Idea].self, forKey: .instances)).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for index in nodes.indices {
                guard let group = nodes[index].instance else { continue }
                if let source = shared[group] { nodes[index] = nodes[index].adopting(source) }
                // Csoport nélküli jelölés (sérült fájl): a doboz önálló lesz.
                else { nodes[index].instance = nil; nodes[index].instanceNo = nil }
            }
        } else {
            for index in nodes.indices where nodes[index].instance != nil { nodes[index].instance = nil; nodes[index].instanceNo = nil }
        }
    }

    /// Példány nélküli lap: a megszokott alak. Példányokkal: a közös rész az `instances` listában (a csoport első tagjából,
    /// `id` = a csoport azonosítója), a példány dobozában csak a saját mezői.
    package func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encodeIfPresent(appearance, forKey: .appearance)
        try fields.encode(schemaVersion, forKey: .schemaVersion)
        try fields.encode(revision, forKey: .revision)
        try fields.encodeIfPresent(resetRevision, forKey: .resetRevision)
        try fields.encode(title, forKey: .title)
        try fields.encodeIfPresent(text, forKey: .text)
        try fields.encodeIfPresent(textJustified, forKey: .textJustified)
        try fields.encode(_background, forKey: .background)
        try fields.encodeIfPresent(gridSpacing, forKey: .gridSpacing)
        try fields.encodeIfPresent(creator, forKey: .creator)
        guard nodes.contains(where: { $0.instance != nil }) else {
            try fields.encode(nodes, forKey: .nodes)
            try fields.encode(edges, forKey: .edges)
            return
        }
        var shared: [Idea] = [], seen = Set<String>()
        for node in nodes { if let group = node.instance, seen.insert(group).inserted { shared.append(node.sharedPart(id: group)) } }
        try fields.encode(shared, forKey: .instances)
        var list = fields.nestedUnkeyedContainer(forKey: .nodes)
        for node in nodes {
            if node.instance == nil { try list.encode(node) } else { try list.encode(InstanceMember(node)) }
        }
        try fields.encode(edges, forKey: .edges)
    }

    /// A példánycsoportok egyeztetése mentés előtt (docs/instance-plan.md 5.): a tárolt laphoz (`previous`) mérve a
    /// csoport megváltozott tagjának közös mezői a csoport minden tagjára átkerülnek. Ha két tag eltérően változott,
    /// hiba (a szerkesztő ilyet nem küld). A hiányzó vagy ismétlődő sorszám új számot kap (a legnagyobb + 1).
    package mutating func syncInstances(from previous: Worksheet?) throws {
        guard nodes.contains(where: { $0.instance != nil }) else { return }
        var members: [String: [Int]] = [:], order: [String] = []
        for index in nodes.indices {
            guard let group = nodes[index].instance else { continue }
            if members[group] == nil { order.append(group) }
            members[group, default: []].append(index)
        }
        var stored: [String: Idea] = [:]
        for node in previous?.nodes ?? [] { if let group = node.instance, stored[group] == nil { stored[group] = node.sharedPart(id: group) } }
        for group in order {
            let indices = members[group]!
            let parts = indices.map { nodes[$0].sharedPart(id: group) }
            let changed = parts.filter { $0 != stored[group] }
            if let source = changed.first ?? (stored[group] == nil ? parts.first : nil) {
                guard changed.allSatisfy({ $0 == source }) || stored[group] == nil else {
                    throw RenderError(.invalid, reason: "A példány két másolata eltérően változott; a módosítás nem menthető.")
                }
                for index in indices { nodes[index] = nodes[index].adopting(source) }
            }
            var used = Set<Int>(), highest = indices.compactMap { nodes[$0].instanceNo }.max() ?? 0
            for index in indices {
                if let number = nodes[index].instanceNo, number >= 1, used.insert(number).inserted { continue }
                highest += 1
                nodes[index].instanceNo = highest
                used.insert(highest)
            }
        }
    }
}

extension Worksheet {
    /// A lap megjelenítéshez: a példányok `instanceNo` mezője a név után látszó sorszám (a doboz helye a csoportjában a
    /// tárolt sorszám, vagyis a létrehozás sorrendjében: mindig 1..N); egyedül maradt példányon nincs (nincs jel).
    /// A tárolt sorszám csak a sorrendet adja, törléskor nem íródik át (editor.js instanceRanks).
    package func rankedInstances() -> Worksheet {
        var members: [String: [Int]] = [:]
        for (index, node) in nodes.enumerated() { if let group = node.instance { members[group, default: []].append(index) } }
        guard !members.isEmpty else { return self }
        var result = self
        for indices in members.values {
            let ordered = indices.sorted { (nodes[$0].instanceNo ?? 0, $0) < (nodes[$1].instanceNo ?? 0, $1) }
            for (rank, index) in ordered.enumerated() {
                result.nodes[index].instanceNo = ordered.count > 1 ? rank + 1 : nil
                result.nodes[index].instanceTotal = ordered.count > 1 ? ordered.count : nil
            }
        }
        return result
    }
}

/// A példány doboza a lapfájlban: csak a saját mezői (a többi a csoport közös részéből jön).
private struct InstanceMember: Encodable {
    var id: String, type: String, instance: String?, no: Int?, pos: Point, parent: String?, elevated: Bool?
    var tags: [String]?, comment: String?
    init(_ node: Idea) {
        id = node.id; type = node.type; instance = node.instance; no = node.instanceNo; pos = node.position; parent = node.parent
        elevated = node.elevated; tags = node.tags; comment = node.comment
    }
}

extension Idea {
    /// A csoport közös része: a doboz a saját mezői nélkül (`id` = a csoport azonosítója). Két példány közös mezői akkor
    /// egyeznek, ha ez a két érték egyenlő. A saját mezők listája itt és az `adopting`-ban áll (a kliens párja:
    /// Public/instances.js `ownKeys`); minden más mező – a később bevezetettek is – közös.
    package func sharedPart(id group: String) -> Idea {
        var part = self
        part.id = group
        part.position = Point(x: 0, y: 0)
        part.parent = nil; part.elevated = nil; part.tags = nil; part.comment = nil
        part.instance = nil; part.instanceNo = nil
        return part
    }

    /// A közös rész (`shared`) átvétele: a doboz saját mezői maradnak, minden más a csoportból jön.
    package func adopting(_ shared: Idea) -> Idea {
        var result = shared
        result.id = id; result.position = position
        result.parent = parent; result.elevated = elevated; result.tags = tags; result.comment = comment
        result.instance = instance; result.instanceNo = instanceNo
        return result
    }
}

extension Point {
    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        x = (try? fields.decode(Double.self, forKey: .x)) ?? 0
        y = (try? fields.decode(Double.self, forKey: .y)) ?? 0
    }
}

