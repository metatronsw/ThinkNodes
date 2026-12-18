import Foundation
import Crypto
import ThinkTrack
#if canImport(FoundationXML)
import FoundationXML
#endif
import ThinkTable
import Vapor
@_exported import ThinkRender

package struct UserPreferences: Content {
    var snap = false
    var showGrid = true
    package var avatar: Int?
    /// A felhasználó színe (#rrggbb, kisbetűvel); csak az admin állítja. `nil` = automatikus (`SiteSettings.color(for:)`).
    package var color: String?
    package var theme: String?
    /// A markdown-szövegek megjelenése a felhasználó saját szerkesztőjében: `source` =
    /// forrásnézet (színezett, egyenközű nyers szöveg); `nil` = formázott. A megtekintő, az előnézet és a letöltött SVG
    /// mindig formázott; a munkalapot nem érinti.
    package var markdownView: String?
    /// A saját egérmutató megosztása (a fiókhoz kötve, minden böngészőben): `false` = kikapcsolva; `nil` = be.
    package var cursorShare: Bool?
    /// Megjeleníthető név (Fiókom; a felhasználónév mellett látszik, pl. a jelenlévők között). Az azonosítás (említés,
    /// Log, jogok) a felhasználónévvel megy. `nil` = nincs.
    package var displayName: String?
    /// A Google-profilkép az avatar (UserPhotos.swift): a kép letöltésének ideje (másodperc 1970 óta; a kép címében a
    /// gyorsítótár-törő érték). `nil` = nincs fotó, az `avatar` ikon látszik.
    package var photo: Double?
    /// A felhasználó a Google-profilkép helyett ikont választott (2026-12-14): a belépés nem teszi vissza a képet, csak a
    /// Fiókom „Google-profilkép” gombja. `nil` = a Google-fiókhoz kötött felhasználó avatarja magától a profilképe.
    package var photoOff: Bool?
    /// Adminnál: az admin oldal utolsó megnyitása (másodperc 1970 óta). Az addig beérkezett JavaScript-jóváhagyási kérelmek
    /// olvasottak: nem számítanak a fejléc piros jelvényébe (a Projekt engedélyek szekció továbbra is mutatja őket).
    package var adminSeen: Double?

    // A memberwise inicializáló pontos mása (modulhatár).
    package init(snap: Bool = false, showGrid: Bool = true, avatar: Int? = nil, color: String? = nil, theme: String? = nil,
                 markdownView: String? = nil, cursorShare: Bool? = nil, displayName: String? = nil) {
        self.snap = snap
        self.showGrid = showGrid
        self.avatar = avatar
        self.color = color
        self.theme = theme
        self.markdownView = markdownView
        self.cursorShare = cursorShare
        self.displayName = displayName
    }
}

/// A választható avatarok száma (`Public/icons/avatar-1…N.svg`, fekete alakzatok; a felület színezi őket).
package let avatarCount = 32

/// A felhasználói színek alappalettája: globális, témától független, világos és sötét háttéren is látszik. Ebből kap
/// automatikusan színt, akinek az admin nem adott meg sajátot (és a vendég); az admin ettől eltérő #hex színt is adhat.
package let userPalette = [
    "#e5484d", "#e54d2e", "#f76b15", "#cc4e00", "#ab6400", "#9e6c00", "#978365", "#ad7f58",
    "#a18072", "#5c7c2f", "#46a758", "#30a46c", "#218358", "#29a383", "#12a594", "#027864",
    "#00a2c7", "#00749e", "#0090ff", "#0d74ce", "#3e63dd", "#5b5bd6", "#6e56cf", "#6550b9",
    "#8e4ec6", "#ab4aba", "#953ea3", "#d6409f", "#e93d82", "#cb1d63", "#e54666", "#8b8d98",
]

/// `#rrggbb` alakú szín egységesítve (kisbetűvel); érvénytelen bemenetre `nil`.
package func normalizedUserColor(_ raw: String) -> String? {
    let color = raw.trimmingCharacters(in: .whitespaces).lowercased()
    guard color.utf8.count == 7, color.hasPrefix("#"),
          color.utf8.dropFirst().allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
    return color
}

package func previewType(_ url: URL) -> String? {
    let ext = url.pathExtension.lowercased()
    let type = canvasMediaTypes[ext == "jpeg" ? "jpg" : ext]
    return type?.hasPrefix("image/") == true ? type : nil
}

package struct SiteSettings: Codable, Sendable {
    package var requireLogin = false
    package var preferences: [String: UserPreferences]?
    var users: [User]?
    /// Hozzáférés-kérés Google-fiókkal: a szabály (`nil` = kikapcsolva), a függő kérelmek és az elutasított címek.
    package var googleAccess: GoogleAccess?
    var accessRequests: [AccessRequest]?
    var rejectedGoogle: [String]?
    /// .web képek szerveres raszterezése (HeadlessChrome, ServerRaster.swift): az Admin kapcsolója; hiányzik = ki.
    /// Bekapcsolva is csak az Admin által engedélyezett projektekben fut (`DocumentPolicy.serverRaster`).
    package var serverRaster: Bool?
    /// A szerveres raszterezés korlátai (Admin panel): összesen ennyi Chrome-folyamat, projektenként ennyi várakozó kép;
    /// hiányzik = alapérték (ServerRaster.processLimit / queueLimit).
    package var rasterProcesses: Int?
    package var rasterQueue: Int?

    // A memberwise inicializáló pontos mása (modulhatár).
    package init(requireLogin: Bool = false, preferences: [String: UserPreferences]? = nil, users: [User]? = nil,
                 googleAccess: GoogleAccess? = nil) {
        self.requireLogin = requireLogin
        self.preferences = preferences
        self.users = users
        self.googleAccess = googleAccess
    }

    /// A felhasználó színe: az admin által beállított, különben automatikus. Az automatikus színt a saját színnel nem
    /// rendelkező fiókok név szerinti sorrendben kapják a paletta még szabad színeiből (körbe járva), így két fiók csak
    /// akkor kap automatikusan azonos színt, ha elfogyott a paletta. Fiókon kívüli névre (tesztfelhasználó) a név
    /// alapján választ.
    package func color(for name: String) -> String {
        if let color = preferences?[name]?.color { return color }
        let accounts = (users ?? []).map(\.name)
        let taken = Set(accounts.compactMap { preferences?[$0]?.color })
        // A paletta árnyalat szerint rendezett; az automatikus kiosztás 13-as lépésközzel halad rajta (32-höz relatív prím,
        // így minden színt érint), hogy az egymás utáni fiókok jól megkülönböztethető színt kapjanak.
        let spread = userPalette.indices.map { userPalette[$0 * 13 % userPalette.count] }
        let free = spread.filter { !taken.contains($0) }
        let pool = free.isEmpty ? spread : free
        let automatic = accounts.filter { preferences?[$0]?.color == nil }.sorted()
        let index = automatic.firstIndex(of: name) ?? name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
        return pool[index % pool.count]
    }
}

/// Kérhet-e hozzáférést egy még ismeretlen Google-fiók, és mely e-mail-domainekről (üres lista = bármelyikről).
package struct GoogleAccess: Codable, Sendable, Equatable {
    package var requests = false
    package var domains: [String] = []

    package init(requests: Bool = false, domains: [String] = []) {
        self.requests = requests
        self.domains = domains
    }

    /// Szóközzel vagy vesszővel tagolt domainlista (pl. „ceg.hu, @masik.com”) egységes alakban.
    package static func domains(from text: String) throws -> [String] {
        let items = text.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" })
            .map { $0.hasPrefix("@") ? String($0.dropFirst()) : String($0) }
        guard items.count <= 50, items.allSatisfy({ item in
            item.utf8.count <= 253 && item.contains(".") && !item.hasPrefix(".") && !item.hasSuffix(".")
                && item.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 }
        }) else { throw Abort(.unprocessableEntity, reason: "Az e-mail-domainek listája érvénytelen (példa: ceg.hu, masik.com).") }
        return Array(Set(items)).sorted()
    }

    func allows(_ email: String) -> Bool {
        guard requests else { return false }
        guard !domains.isEmpty else { return true }
        return email.split(separator: "@").last.map { domains.contains(String($0)) } ?? false
    }
}

/// Adminisztrátoroknak szóló, elintézendő jelzés: a fejléc Admin gombján jelvényként (összesített darabszám),
/// az adminoldal tetején listaként jelenik meg. Új fajta jelzéshez új `Kind` és egy új ág kell a
/// `WorksheetStore.adminMessages()` függvényben; a megjelenítés közös.
package struct AdminMessage: Sendable, Equatable {
    package enum Kind: String, Sendable {
        /// Elbírálásra váró hozzáférés-kérelmek (Google-fiókkal).
        case accessRequests
        /// .web oldalak olyan projektben, amelynek az engedélyéről még nincs döntés (`WebScripts`).
        case webScripts
        /// Kevés a szabad hely az adatmappa lemezén (SystemAlerts).
        case lowDisk
        /// Sikertelen mentés(ek) a legutóbbi nyugtázás óta (SystemAlerts).
        case saveFailures
    }
    package var kind: Kind
    /// Hány elintézendő tétel van ebből a fajtából (ennyivel nő a jelvény).
    package var count: Int
    package var text: String
    /// Hová visz a jelzés (az adminoldalon belüli horgony vagy útvonal).
    package var link: String
}

/// Függő hozzáférés-kérelem: a Google által igazolt e-mail-cím és a kért felhasználónév.
package struct AccessRequest: Codable, Sendable, Equatable {
    package var email: String
    package var name: String
    /// A beadás ideje (másodperc 1970 óta).
    package var date: Double
    /// A Google-profilkép címe (a belépéskor kapott, ellenőrzött cím): jóváhagyáskor a fiók avatarja lesz.
    package var picture: String? = nil
}

package enum AccessRequestState: Sendable, Equatable {
    /// Ez a cím nem kérhet hozzáférést (kikapcsolva, vagy a domain nem engedélyezett).
    case closed
    case open
    case pending(AccessRequest)
    case rejected
}

package enum Role: String, Codable, Sendable {
    case editor, admin, guest
}

package struct User: Codable, Sendable {
    package var name: String
    package var role: Role
    package var passwordHash: String
    package var avatar: Int?
    /// A felhasználó színe (#rrggbb); a beállításokból töltődik (`SiteSettings.color(for:)`), nem tárolódik a fiókkal.
    package var color: String?
    /// Megjeleníthető név (`UserPreferences.displayName`); a beállításokból töltődik, nem tárolódik a fiókkal.
    package var displayName: String?
    /// A fiókhoz rendelt Google-fiók e-mail-címe (kisbetűs); ezzel a fiókkal jelszó nélkül is be lehet lépni.
    package var google: String?
    /// A Google-fiók állandó azonosítója (az ID token `sub` mezője): az első Google-belépéskor rögzül. Ha a cím később
    /// más Google-fiókhoz kerül (pl. megszűnt munkahelyi cím újraosztása), az a fiókba nem léphet be.
    package var googleSubject: String?
    /// A Google-profilkép címe (az ID token `picture` mezője, `*.googleusercontent.com`): minden Google-belépéskor
    /// frissül. Önmagában nem jelenti, hogy a kép le van töltve (`photo`).
    package var googlePicture: String?
    /// A fotó letöltésének ideje (`UserPreferences.photo`); a beállításokból töltődik, nem tárolódik a fiókkal.
    package var photo: Double?
    /// Adminnak szóló, elintézendő jelzések száma (`AdminMessage`); kérésenként számolódik, nem tárolódik.
    package var adminMessages = 0

    private enum CodingKeys: String, CodingKey { case name, role, passwordHash, avatar, google, googleSubject = "googleSub", googlePicture }

    // A memberwise inicializáló pontos mása (modulhatár).
    package init(name: String, role: Role, passwordHash: String, avatar: Int? = nil, google: String? = nil, googleSubject: String? = nil) {
        self.name = name
        self.role = role
        self.passwordHash = passwordHash
        self.avatar = avatar
        self.google = google
        self.googleSubject = googleSubject
    }
}

/// A Google-fiók e-mail-címe egységes alakban (szóközök nélkül, kisbetűvel); üres bemenetre `nil`.
package func normalizedGoogleEmail(_ raw: String) throws -> String? {
    let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if email.isEmpty { return nil }
    let parts = email.split(separator: "@", omittingEmptySubsequences: false)
    guard email.utf8.count <= 254, parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
          !email.contains(where: { $0.isWhitespace || $0 == "," || $0 == "<" || $0 == ">" || $0 == "\"" }) else {
        throw Abort(.unprocessableEntity, reason: "A Google-fiók e-mail-címe érvénytelen.")
    }
    return email
}

/// Új felhasználónév leghosszabb hossza (karakter). A korábban létrehozott, hosszabb nevek érvényesek maradnak.
package let userNameLimit = 12

/// Felhasználónév: ékezet nélküli kis- és nagybetű, szám, kötőjel; legfeljebb 64 bájt (a régi, hosszabb nevek miatt –
/// új névnél `checkNewUserName` a 12 karakteres korlátot is nézi).
package func validUserName(_ value: String) -> Bool {
    !value.isEmpty && value.utf8.count <= 64 && value.utf8.allSatisfy {
        (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45
    }
}

/// Új felhasználónév ellenőrzése (fiók létrehozása, hozzáférés-kérés): betű, szám, kötőjel, legfeljebb 12 karakter.
package func checkNewUserName(_ value: String) throws {
    guard validUserName(value) else {
        throw Abort(.unprocessableEntity, reason: "A felhasználónév ékezet nélküli betűket, számokat és kötőjelet tartalmazhat.")
    }
    guard value.count <= userNameLimit else {
        throw Abort(.unprocessableEntity, reason: "A felhasználónév legfeljebb \(userNameLimit) karakter lehet.")
    }
}

/// Két felhasználónév kis- és nagybetűtől függetlenül azonos-e (a nevek egyedisége és a bejelentkezés így számol).
package func sameUserName(_ a: String, _ b: String) -> Bool {
    a.caseInsensitiveCompare(b) == .orderedSame
}

package func isTesterName(_ value: String) -> Bool {
    guard value.hasPrefix("Tester"), let number = Int(value.dropFirst(6)), number > 0 else { return false }
    return value == "Tester" + String(number)
}

package struct DocumentPolicy: Codable, Sendable, Equatable {
    package var hidden: Bool?
    /// Csak a projekt beállításában: a projekt a főoldalon elöl, rögzítve (mindenkinek), mint a Log rögzített ticketjei.
    package var pinned: Bool?
    package var frozen: Bool?
    package var owner: String?
    var editors: [String]?
    package var guestReadable: Bool?
    package var passwordHash: String?
    var mediaFiles: [String: String]?
    var archivedFiles: [String: String]?
    var worksheets: [String: PageSettings]?
    /// A mappa publikus fájljai (fájlnév): bejelentkezés nélkül is letölthetők.
    var publicFiles: [String]?
    /// Csak a projekt beállításában: mappánként a főlap neve (kulcs: a mappa útvonala a projekt után, "" = a projekt
    /// gyökere; érték: a lapfájl neve kiterjesztés nélkül). Ahol nincs megadva, a mappa legrégebbi lapja a főlap.
    var mainSheets: [String: String]?
    /// A mappa (projekt) megjelenített neve – ékezettel, nagybetűvel, szóközzel; a fizikai (könyvtár)neve ASCII
    /// (WorksheetPath.slug). Hiányában a fizikai név látszik (régi vagy kézzel bemásolt mappa).
    package var title: String?
    /// Csak a projekt beállításában: a projekt .web képei a szerveren készülnek (HeadlessChrome, docs/szerver-raszter-plan.md).
    /// Csak az Admin állítja; a szerverszintű kapcsoló (`SiteSettings.serverRaster`) nélkül hatástalan.
    package var serverRaster: Bool?
    /// Csak a projekt beállításában: mit tehet a projekt minden .web oldala (`WebPermission` nevek). nil: még nincs döntés –
    /// semmi nem megengedett, és az Admin teendői közt látszik, ha volna mit. Csak az Admin állítja; projektcsomaggal nem jön át.
    var webAllow: [String]?
    /// A korábbi (1.96) egyetlen kapcsoló; olvasáskor még számít, íráskor a `webAllow` váltja le.
    var webScripts: Bool?
    /// A fenti kettő együtt.
    package var webPermissions: WebPermission.Set? {
        get { WebScripts.allowed(names: webAllow, legacy: webScripts) }
        set { webAllow = newValue.map(WebPermission.names); webScripts = nil }
    }
    /// Csak a projekt beállításában: a külső AI (MCP, docs/mcp-kozponti-vegpont-plan.md) nem érheti el a projektet.
    /// nil: elérheti (alapból be); a projekt létrehozója és az admin kapcsolja (`ai` művelet).
    package var mcpOff: Bool?
}

/// Tallózó: egy munkalap mappájának tartalma (csak a projekten belül).
package struct BrowseListing: Content {
    package struct Entry: Content {
        package let name: String
        let kind: String        // "folder", "sheet", "file", "web"
        let publicAccess: Bool
        /// Kép/hang belső azonosítója (a mappa mediaFiles táblájából), ha van; a doboz ezzel hivatkozik rá.
        package var asset: String? = nil
        /// Fájlnál és .web-nél: hány lapon szerepel a projektben (UsageIndex.swift; a kérés `sheet` lapja nélkül).
        package var sheets: Int? = nil
    }
    let path: String            // munkalap-útvonal, pl. "projekt/allap"
    let parent: String?         // a szülő munkalap útvonala; a projekt gyökerénél nil
    package let manageable: Bool
    var entries: [Entry]
}

/// A lomtárba tett lap beállításai (`.<lap>.trash.json` a lapfájl mellett a lomtárban): visszaállításkor a lap újra főlap
/// lesz (ha az volt, és közben nem lett más kifejezett főlap), és megkapja a laponkénti beállításait (létrehozás ideje,
/// rejtés, zárolás).
/// Közös elem (fájl, .web) lomtárba tételekor egy másik lapon törölt (`delete`) vagy üres dobozzá alakított (`unlink`)
/// dobozok, eredeti alakjukban, és a törléskor velük eltűnt vonalak: a lomtárban az elem mellett, visszaállításhoz.
package struct ReleasedSheet: Codable, Sendable, Equatable {
    package let sheet: String
    package let mode: String
    package let nodes: [Idea]
    package let edges: [Connection]

    package init(sheet: String, mode: String, nodes: [Idea], edges: [Connection]) {
        self.sheet = sheet; self.mode = mode; self.nodes = nodes; self.edges = edges
    }
}

struct TrashedSheetInfo: Codable {
    var main: Bool?
    var page: PageSettings?
}

package struct PageSettings: Codable, Sendable, Equatable {
    package var hidden = false
    package var frozen: Bool?
    /// A lap létrehozásának ideje: főlap-beállítás hiányában a mappa legrégebbi lapja a főlap. Régi lapnál nincs
    /// (a legrégebbinek számít).
    package var created: Date?
}

package struct DocumentAccess: Sendable {
    package var readable = false
    package var editable = false
    package var manageable = false
    /// Hozzáadhat és eltávolíthat szerkesztőket a projektben: csak az admin és a projekt létrehozója (tulajdonosa).
    package var invitable = false
    var listed = false
    package var locked = false
    package var hidden = false
    package var projectRule = DocumentPolicy()
    package var sheetRule = DocumentPolicy()
    package var editorNames: [String] = []
    package var protectedByPassword = false
    package var frozen = false
    var passwordRequired = false
    /// A lap mappájának fájljait kezelheti (feltöltés, átnevezés, áthelyezés): mint az `editable`, de a lap saját
    /// zárolása (laponkénti zárolás, a régi mappaszintű is) nem számít – csak a projekté és a felsőbb mappáké.
    package var filesEditable = false

    /// Miért nem szerkesztheti (és nem tölthet fel fájlt) a felhasználó: a hibaüzenetekhez és a csak olvasható szerkesztő
    /// jelzéséhez, hogy a felhasználó tudja, mi a teendő. Szerkesztési jognál nil.
    package func editDenial(user: User?) -> String? {
        guard !editable else { return nil }
        if locked { return "A projekt jelszóval védett: előbb oldd fel a jelszóval." }
        if frozen, readable, let user, editorNames.contains(user.name) {
            return "A lap szerkesztése zárolva van (Szerkesztés zárolása): csak a projekt létrehozója és az admin módosíthatja."
        }
        let owner = projectRule.owner.map { " (" + $0 + ")" } ?? ""
        guard let user else {
            return "Belépés nélkül ezt a projektet csak olvashatod: módosítani és fájlt feltölteni a projekt szerkesztői tudnak. Ha szerkesztő vagy, jelentkezz be."
        }
        if user.role == .guest {
            return "Vendégfiókkal ezt a projektet csak olvashatod: módosítani és fájlt feltölteni a projekt szerkesztői tudnak."
        }
        return "Nem vagy ennek a projektnek a szerkesztője, ezért csak olvashatod: módosítani és fájlt feltölteni a szerkesztők tudnak. Szerkesztési jogot a projekt létrehozójától\(owner) vagy az admintól kérhetsz."
    }
}

package struct DocumentAction: Content {
    package var scope: String
    package var action: String
    var value: String?
    var filename: String? = nil

    package init(scope: String, action: String, value: String? = nil, filename: String? = nil) {
        self.scope = scope
        self.action = action
        self.value = value
        self.filename = filename
    }
}

package final class WorksheetStore: @unchecked Sendable {
    let root: URL
    /// A data könyvtár (gyorsítótárakhoz, pl. a külső link-előnézetekhez).
    package var dataRoot: URL { root }
    package var dataDirectoryPath: String { root.path }
    /// Szkriptes .web oldalak jóváhagyása (`WebScripts`).
    package let webScripts: WebScripts
    /// A .web oldalak megfigyelt `../` függőségei (az oldal változatához).
    package let webDependencies: WebDependencies
    /// Rendszerjelzések az adminnak: kevés lemezterület, sikertelen mentés (SystemAlerts.swift).
    package let alerts: SystemAlerts
    package let testMode: Bool
    private var testerCount = 0
    /// Dobozok önálló rajzainak gyorsítótára (boxDrawing), tartalmi kulcs szerint.
    private var boxDrawings: [String: String] = [:]
    private var boxDrawingOrder: [String] = []

    package func nextTester() -> String {
        lock.keepingLive { testerCount += 1; return "Tester" + String(testerCount) }
    }

    let files = FileManager.default
    /// A tároló zárja. A `withLock` a művelet előtt kiírja a függő élő lapokat (lásd „Élő lap és napló”), így a tároló
    /// minden művelete a lemezen is a mostani állapotot találja; a közös szerkesztés forró útjai (`keepingLive`) nem.
    let lock = StoreLock()

    let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    package init(root: URL, testMode: Bool = false) throws {
        self.testMode = testMode
        self.root = root.standardizedFileURL.resolvingSymlinksInPath()
        try files.createDirectory(at: self.root, withIntermediateDirectories: true)
        webScripts = WebScripts(root: self.root)
        webDependencies = WebDependencies(root: self.root)
        alerts = SystemAlerts(root: self.root)
        lock.entering = { [unowned self] function in self.flushPending(for: function) }
        lock.preparing = { [unowned self] in self.flushOutside() }
    }

    func folder(_ path: WorksheetPath) throws -> URL {
        var url = root
        for part in path.parts {
            // A mappa jelzése nélkül a Foundation minden hozzáfűzésnél a lemezen nézi meg, mappa-e (getattrlist):
            // egy projekt lapjainak bejárásakor ez volt a „nincs lapon” jelölés idejének jó része.
            url.appendPathComponent(part, isDirectory: true)
            try checkName(url)
        }
        return url
    }

    func checkName(_ url: URL) throws {
        try rejectLink(url)
        // A pontos nevű bejegyzés megvan a (megjegyzett) mappalistában: létezik és a neve egyezik – nem kell a lemez.
        let parent = url.deletingLastPathComponent()
        if (try? directoryEntries(parent))?.contains(url.lastPathComponent) == true { return }
        if exists(url), try !directoryEntries(parent).contains(url.lastPathComponent) {
            throw Abort(.notFound)
        }
    }

    // MARK: Olvasási menet
    // Egy csak olvasó művelet (főoldal, lapszámlálás, oldaltérkép, a projekt lapjainak bejárása) a tároló zárja alatt
    // ugyanazokat a mappákat sokszor listázza: laponként a főlap kikereséséhez (`mainSheetLocked` → `sheetNamesLocked`)
    // és az útvonal minden szintjén a név ellenőrzéséhez (`checkName`). 1161 lapos adatmappán a főoldal ideje ~95%-ban
    // ez volt (PERF.md „Szerver, 2. kör”). A menet idejére a mappák tartalma, a lapnevek és a főlapok megmaradnak; a
    // menet a zár alatt fut, közben a tároló nem ír, ezért nem avulhat el. Menet nélkül minden hívás a lemezt nézi.
    final class Scan {
        var entries: [String: Set<String>] = [:]
        var sheetNames: [String: [String]] = [:]
        var mains: [String: String?] = [:]
        /// A beállítás- és lapfájlok dátuma és mérete (a gyorsítótár érvényessége), és hogy az út hivatkozás-e.
        var stamps: [String: (modified: Date?, size: Int?)?] = [:]
        var links: [String: Bool] = [:]
        /// Létezik-e az út (`checkName`: egy projekt lapjainak bejárásakor ugyanazok a mappák laponként újra).
        var exists: [String: Bool] = [:]
        /// A mappák szabálylánca (`context`): a lapszámlálás laponként kérte, és minden szinten a lemezt nézte.
        var chains: [String: (chain: [URL], rules: [URL: DocumentPolicy])] = [:]
    }
    /// A mappalisták a menetek között is (a mappa ideje szerint érvényesen): kérésenként minden útszint szülőmappája
    /// listázódott a közös zár alatt (`checkName`), a lapé a főlap kikereséséhez is – a Fedorán (1000 dobozos lap,
    /// 10 résztvevő) a `sheetPath` így 12,7 ms-ig tartotta a zárat, és kilépéskor a kérések 50–153 ms-ot vártak rá.
    /// Az előnézetek folyamatban lévő rajzolása (a tárolt kép útja szerint).
    let previewDraws = InFlight()
    /// Tesztekhez: a záron kívüli előnézet-rajzolás után, a kiírás előtt hívódik (a lap közben változhat).
    let previewDrawn = Locked<(@Sendable () -> Void)?>(nil)
    let listings = (entries: DirectoryListings<Set<String>>(), names: DirectoryListings<[String]>(), folders: DirectoryListings<[String]>(),
                    links: DirectoryListings<Set<String>>())

    /// A mappa nem rejtett, nem hivatkozás almappái (név szerint; a mappa idejéhez kötve megjegyezve): a lapok bejárása
    /// (főoldal lapszámai, listák) mappánként ezt kérte a közös zár alatt, a fájlok tulajdonságaival együtt.
    func childDirectories(_ directory: URL) throws -> [URL] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        return try listings.folders.value(directory.path) {
            try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]).compactMap { entry in
                let info = try entry.resourceValues(forKeys: keys)
                return info.isDirectory == true && info.isSymbolicLink != true ? entry.lastPathComponent : nil
            }
        }.map { directory.appendingPathComponent($0, isDirectory: true) }
    }
    /// A menet szálanként él (a szál szótárában): csak a menetet futtató – a zárat tartó – szál látja. Korábban közös
    /// mező volt, és a zár nélkül hívott olvasók (főoldal: `projectPictureDate`, `lastEdited` → `folder` → `checkName`)
    /// egy másik szál menetébe írtak: adatverseny, a release szerver összeomlott (EXC_BAD_ACCESS a `directoryEntries`-ben).
    private let scanKey = "thinknodes.scan." + UUID().uuidString
    private var scan: Scan? {
        get { Thread.current.threadDictionary[scanKey] as? Scan }
        set { Thread.current.threadDictionary[scanKey] = newValue }
    }

    /// Csak olvasó művelet a zár alatt, megjegyzett mappalistákkal (egymásba ágyazva a külső menet érvényes).
    func scanning<T>(_ body: () throws -> T) rethrows -> T {
        if scan != nil { return try body() }
        scan = Scan()
        defer { scan = nil }
        return try body()
    }

    /// Létezik-e az út (menetben megjegyezve).
    private func exists(_ url: URL) -> Bool {
        let key = url.path
        if let known = scan?.exists[key] { return known }
        let found = files.fileExists(atPath: key)
        scan?.exists[key] = found
        return found
    }

    private func directoryEntries(_ directory: URL) throws -> Set<String> {
        let key = directory.path
        if let known = scan?.entries[key] { return known }
        let found = try listings.entries.value(key) { Set(try files.contentsOfDirectory(atPath: key)) }
        scan?.entries[key] = found
        return found
    }

    /// A lap fájlja. Feloldatlan főlapnál (`sheet == nil`) a mappa főlapja; ha a mappában nincs lap, a mappával azonos
    /// nevű `.thnode` (ezen a néven jön létre az új mappa első lapja).
    func worksheetURL(_ path: WorksheetPath) throws -> URL {
        let directory = try folder(path)
        let sheet = path.sheet ?? mainSheetLocked(path.parts) ?? path.name
        let url = directory.appendingPathComponent(sheet + ".thnode", isDirectory: false)
        try checkName(url)
        return url
    }

    /// A lap fájlnevének töve (a feloldatlan főlapnál a lemezen talált).
    func sheetName(_ path: WorksheetPath) throws -> String {
        try path.sheet ?? worksheetURL(path).deletingPathExtension().lastPathComponent
    }

    /// URL-szegmensekből a lap: ha a teljes út mappa, annak főlapja; különben az utolsó
    /// szegmens a szülőmappa `<név>.thnode` lapja. Nem létező célnál a mappa (feloldatlan) főlapja marad, a hívó a
    /// szokott módon 404-et ad.
    package func sheetPath(_ raw: [String]) throws -> WorksheetPath {
        let path = try WorksheetPath(raw)
        // Kérésenként fut, csak olvas (a lap fájlját nem): az élő lapot nem kell kiírni előtte.
        return lock.keepingLive { resolvedLocked(path) }
    }

    /// A kérés `**` részéből a lap; a lemezt a thread poolon nézi (az event loop nem várakozik fájlműveletre).
    package func sheetPath(_ req: Request) async throws -> WorksheetPath {
        let raw = req.parameters.getCatchall()
        return try await req.application.threadPool.runIfActive { try self.sheetPath(raw) }
    }

    /// Mint a `sheetPath(_:)`, de csak a lap kifejezett címét (`mappa/lapnév`) fogadja el: a mentés és a visszaállítás
    /// így soha nem írhat egy mappacímen át más lapot (pl. ha közben más lett a főlap). Mappacímnél 409.
    package func exactSheetPath(_ req: Request) async throws -> WorksheetPath {
        let raw = req.parameters.getCatchall().map(\.precomposedStringWithCanonicalMapping)
        let path = try await sheetPath(req)
        guard let sheet = path.sheet, raw == path.parts + [sheet] else {
            throw Abort(.conflict, reason: "A lap címe megváltozott; töltsd újra az oldalt.")
        }
        return path
    }

    /// Kanonikus címből (`WorksheetPath.url`, pl. a használati listából) a lap.
    package func sheetPath(url: String) throws -> WorksheetPath {
        try sheetPath(url.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) })
    }

    func resolvedLocked(_ path: WorksheetPath) -> WorksheetPath {
        guard path.sheet == nil, let directory = try? folder(path) else { return path }
        var isDirectory: ObjCBool = false
        if files.fileExists(atPath: directory.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue, let main = mainSheetLocked(path.parts) else { return path }
            return (try? WorksheetPath(folder: path.parts, sheet: main, main: true)) ?? path
        }
        guard path.parts.count > 1 else { return path }
        let parent = Array(path.parts.dropLast())
        guard let parentDirectory = try? folder(WorksheetPath(parent)),
              isSheetFile(parentDirectory.appendingPathComponent(path.name + ".thnode")) else { return path }
        return (try? WorksheetPath(folder: parent, sheet: path.name, main: mainSheetLocked(parent) == path.name)) ?? path
    }

    /// Megnevezett lap: a kanonikus alakkal (főlapnál a mappa címe).
    func namedSheetLocked(_ folder: [String], _ sheet: String) throws -> WorksheetPath {
        try WorksheetPath(folder: folder, sheet: sheet, main: mainSheetLocked(folder) == sheet)
    }

    /// A mappa lapjainak neve (a `.thnode` fájlok töve), ábécérendben.
    func sheetNamesLocked(_ folder: [String]) -> [String] {
        let key = folder.joined(separator: "/")
        if let known = scan?.sheetNames[key] { return known }
        guard let path = try? WorksheetPath(folder), let directory = try? self.folder(path) else { return [] }
        // A mappa idejéhez kötve a menetek között is megmarad (`listings`): a lapnevek a mappa tartalmából jönnek, és a
        // fájl fajtájának változása (lap helyett hivatkozás vagy mappa) is a mappa tartalmának változása.
        let names = listings.names.value(directory.path) {
            ((try? files.contentsOfDirectory(atPath: directory.path)) ?? [])
                .filter { !$0.hasPrefix(".") && ($0 as NSString).pathExtension == "thnode" }
                .map { ($0 as NSString).deletingPathExtension.precomposedStringWithCanonicalMapping }
                .filter { WorksheetPath.validSegment($0) && isSheetFile(directory.appendingPathComponent($0 + ".thnode", isDirectory: false)) }
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
        scan?.sheetNames[key] = names
        return names
    }

    func isSheetFile(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
        return info.isRegularFile == true && info.isSymbolicLink != true
    }

    /// A projekt beállítása (gyorsítótárból); nincs vagy olvashatatlan: nil.
    func projectPolicyLocked(_ project: String) -> DocumentPolicy? {
        guard let path = try? WorksheetPath([project]), let directory = try? folder(path),
              let url = try? settingsURL(directory), files.fileExists(atPath: url.path) else { return nil }
        return try? readPolicy(url)
    }

    /// A mappa főlapjának neve: a projekt beállítása (`mainSheets`), ennek hiányában a legrégebbi nem rejtett lap
    /// (ha minden lap rejtett, a legrégebbi). A lap ideje a rögzített létrehozási idő (`PageSettings.created`); ennek
    /// hiányában (kézzel bemásolt vagy régi lap) a fájl létrehozási, illetve módosítási ideje. nil: a mappában nincs lap.
    func mainSheetLocked(_ folder: [String]) -> String? {
        let key = folder.joined(separator: "/")
        if let known = scan?.mains[key] { return known }
        let main = findMainSheetLocked(folder)
        scan?.mains[key] = .some(main)
        return main
    }

    private func findMainSheetLocked(_ folder: [String]) -> String? {
        let names = sheetNamesLocked(folder)
        guard let first = names.first else { return nil }
        if names.count == 1 { return first }
        let policy = projectPolicyLocked(folder[0])
        let prefix = folder.dropFirst().joined(separator: "/")
        if let chosen = policy?.mainSheets?[prefix], names.contains(chosen) { return chosen }
        let pages = policy?.worksheets ?? [:]
        func page(_ name: String) -> PageSettings? { pages[(prefix.isEmpty ? "" : prefix + "/") + name + ".thnode"] }
        // A mappa útja egyszer (laponként a `folder` minden szintet újra ellenőrizne).
        let directory = (try? WorksheetPath(folder)).flatMap { try? self.folder($0) }
        func created(_ name: String) -> Date {
            if let date = page(name)?.created { return date }
            let values = try? directory?.appendingPathComponent(name + ".thnode", isDirectory: false).resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            return values?.creationDate ?? values?.contentModificationDate ?? .distantPast
        }
        let visible = names.filter { page($0)?.hidden != true }
        let dates = Dictionary(uniqueKeysWithValues: names.map { ($0, created($0)) })
        // A `min` az egyenlők közül az elsőt adja: azonos időpontnál az ábécérend dönt.
        return (visible.isEmpty ? names : visible).min { dates[$0]! < dates[$1]! } ?? first
    }

    func settingsURL(_ directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(".settings.json", isDirectory: false)
        try rejectLink(url)
        return url
    }

    package struct Context {
        var chain: [URL]
        var rules: [URL: DocumentPolicy]
        let key: String
        let folderPath: String
        var project: URL { chain[0] }
        var directory: URL { chain[chain.count-1] }
        var local: DocumentPolicy { rules[directory]! }
        var page: PageSettings { rules[project]?.worksheets?[key] ?? PageSettings() }
        mutating func setPage(_ page: PageSettings?) {
            var pages = rules[project]?.worksheets ?? [:]
            pages[key] = page
            rules[project]?.worksheets = pages
        }
    }

    func context(_ path: WorksheetPath) throws -> Context {
        let file = try worksheetURL(path)
        let parts = path.parts
        let key = (Array(parts.dropFirst()) + [file.lastPathComponent]).joined(separator: "/")
        // A mappa szabálylánca a menetben mappánként egyszer (egy mappa minden lapja ugyanazt kapja).
        let folderKey = parts.joined(separator: "/")
        if let known = scan?.chains[folderKey] {
            return try Context(chain: known.chain, rules: known.rules, key: key, folderPath: WorksheetPath(parts).url)
        }
        var chain: [URL] = [], rules: [URL: DocumentPolicy] = [:]
        var directory = root
        for part in parts {
            // A mappa jelzésével: jelzés nélkül a Foundation a lemezen nézi meg, mappa-e (getattrlist).
            directory.appendPathComponent(part, isDirectory: true)
            let url = try settingsURL(directory)
            // A projektnek kell beállításfájl; az almappának nem (kézzel bemásolt mappa): üres szabály, a jogok öröklődnek.
            var rule: DocumentPolicy
            if files.fileExists(atPath: url.path) { rule = try readPolicy(url) }
            else {
                var isDirectory: ObjCBool = false
                guard !chain.isEmpty, files.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue,
                      (try? rejectLink(directory)) != nil else { throw Abort(.notFound) }
                rule = DocumentPolicy()
            }
            // Régi allapjelszó: már nem érvényes, a következő mentéskor kikerül a fájlból.
            if !chain.isEmpty { rule.passwordHash = nil }
            rules[directory] = rule
            chain.append(directory)
        }
        scan?.chains[folderKey] = (chain, rules)
        return try Context(chain: chain, rules: rules, key: key, folderPath: WorksheetPath(parts).url)
    }

    func persist(_ next: Context, previous: Context) throws {
        var written: [URL] = []
        do {
            for directory in next.chain where next.rules[directory] != previous.rules[directory] {
                try write(next.rules[directory]!, to: settingsURL(directory))
                written.append(directory)
            }
        } catch {
            for directory in written.reversed() { try write(previous.rules[directory]!, to: settingsURL(directory)) }
            throw error
        }
    }

    func accessLocked(_ ctx: Context, user: User?, unlocks: Set<String>) -> DocumentAccess {
        let projectRule = ctx.rules[ctx.project]!
        let names = Set((projectRule.editors ?? []) + [projectRule.owner].compactMap { $0 })
        let admin = user?.role == .admin
        let member = user.map { $0.role == .editor && names.contains($0.name) } == true
        let owner = member && user?.name == projectRule.owner
        // Kötelező belépésnél a névtelen látogató semmit sem olvashat és szerkeszthet. Itt, központilag, hogy minden
        // művelet (fájl publikálása, lomtárba helyezése stb.) megkapja, ne csak az, amelyik külön ellenőrzi.
        // Olvashatatlan beállításfájlnál zárva marad.
        let anonymousBlocked = user == nil && ((try? readSettings().requireLogin) ?? true)
        let publicProject = projectRule.guestReadable == true && !anonymousBlocked
        let readable = admin || member || publicProject
        // A publikus projektet a vendég (belépés nélkül vagy vendégfiókkal) csak olvassa: a szerkesztő csak olvasható
        // módban nyílik meg neki. Írni csak az admin és a projekt tagja tud.
        let editable = admin || member
        // Jelszó csak a projekten van; az allapok és a .web prezentációk ezt öröklik.
        let protected = projectRule.passwordHash != nil
        let locked = projectRule.passwordHash.map { !admin && !owner && !unlocks.contains($0) } ?? false
        var frozen = false, outerFrozen = false
        for directory in ctx.chain {
            let value = ctx.rules[directory]!.frozen == true
            frozen = frozen || value
            if directory == ctx.project || directory != ctx.directory { outerFrozen = outerFrozen || value }
        }
        let page = ctx.page
        frozen = frozen || page.frozen == true
        var menu = ctx.local
        menu.hidden = page.hidden
        menu.frozen = ctx.local.frozen == true || page.frozen == true ? true : nil
        menu.passwordHash = projectRule.passwordHash
        menu.owner = projectRule.owner
        menu.guestReadable = projectRule.guestReadable
        menu.pinned = projectRule.pinned
        return DocumentAccess(readable: readable && !locked, editable: editable && !locked && (!frozen || admin || owner),
            manageable: (admin || member) && !locked, invitable: (admin || owner) && !locked, listed: readable && !page.hidden,
            locked: readable && locked, hidden: page.hidden, projectRule: menu, sheetRule: menu,
            editorNames: names.sorted(), protectedByPassword: protected, frozen: frozen, passwordRequired: locked,
            filesEditable: editable && !locked && (!outerFrozen || admin || owner))
    }

    package func access(_ path: WorksheetPath, sheet: Worksheet, user: User?, unlocks: Set<String> = []) throws -> DocumentAccess {
        try lock.keepingLive { try accessLocked(context(path), user: user, unlocks: unlocks) }
    }

    /// Szerkesztheti-e a felhasználó a lapot (zárolt lapnál 423, olvashatatlannál 401 / 403). A nagy feltöltések
    /// útvonalai a törzs beolvasása előtt hívják (CODEX B7).
    package func requireEditable(_ path: WorksheetPath, user: User?, unlocks: Set<String>) throws {
        try lock.keepingLive {
            let access = accessLocked(try context(path), user: user, unlocks: unlocks)
            try authorize(access, user: user)
            guard access.editable else { throw Abort(.forbidden, reason: access.editDenial(user: user) ?? "Nincs jogod ehhez a művelethez.") }
        }
    }

    func authorize(_ access: DocumentAccess, user: User?) throws {
        if access.locked { throw Abort(.locked, reason: "Ehhez a munkalaphoz jelszó szükséges.") }
        if !access.readable { throw Abort(user == nil ? .unauthorized : .forbidden) }
    }

    package func unlock(_ path: WorksheetPath, password: String, user: User?, attachment: String? = nil) throws -> [String] {
        let candidates = try lock.withLock {
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: []).locked else { throw Abort(.forbidden) }
            return [ctx.rules[ctx.project]?.passwordHash].compactMap { $0 }
        }
        // A bcrypt lassú; a záron kívül fut, hogy közben a többi kérés haladhasson.
        let hashes = try candidates.filter { try Bcrypt.verify(password, created: $0) }
        guard !hashes.isEmpty else { throw Abort(.forbidden) }
        return hashes
    }

    /// Lapok listája a látható (nem rejtett, olvasható) lapokkal, mappa szerint, a főlap elöl (a főoldalon az admin és a
    /// létrehozó a rejtett projekteket is kapja):
    /// - `parent` nélkül: minden lap (`rootsOnly`: csak a projektek főlapja);
    /// - `parent`-tel: a lap mappájának többi lapja és az almappák főlapja (`recursive`: az almappák minden lapja).
    /// Mint a `list(user:childrenOf:recursive: true)` darabszáma, de a lapfájlok beolvasása nélkül (a főoldal kártyáinak
    /// lapszámához): csak a nevek és a jogok számítanak. Nagy projektnél a beolvasás és a JSON-értelmezés volt a főoldal
    /// készítési idejének nagy része (2026-12-01).
    package func childSheetCount(_ parent: WorksheetPath, user: User?, unlocks: Set<String> = []) throws -> Int {
        let key = "count|" + parent.url + "|" + memoUser(user, unlocks)
        return try projectMemo.value(key, folders: memoFolders(parent.parts[0])) { try childSheetCountUncached(parent, user: user, unlocks: unlocks) }
    }

    private func childSheetCountUncached(_ parent: WorksheetPath, user: User?, unlocks: Set<String>) throws -> Int {
        // Csak neveket és jogokat olvas: az élő lapokat nem kell előtte kiírni.
        try lock.keepingLive { try scanning {
            var count = 0
            func counted(_ folder: [String], _ names: [String]) -> Int {
                names.reduce(0) { total, name in
                    guard let path = try? namedSheetLocked(folder, name), let ctx = try? context(path),
                          accessLocked(ctx, user: user, unlocks: unlocks).listed else { return total }
                    return total + 1
                }
            }
            // Mappánként megjegyezve (a mappa, az ősei, ezek beállításfájlja és a gyökér beállításai idejével): a projekt
            // egy mappájának változása (pl. a szerkesztett lap naplója, előnézete) csak azt a mappát számoltatja újra.
            let who = memoUser(user, unlocks)
            func visit(_ directory: URL, _ parts: [String]) throws {
                for entry in try childDirectories(directory) {
                    guard entry.pathExtension != "web", let folder = try? WorksheetPath(parts + [entry.lastPathComponent]) else { continue }
                    let tally = projectMemo.value("folder-count|" + folder.url + "|" + who, folders: memoChain(folder.parts)) { () -> FolderTally in
                        guard let ctx = try? context(folder) else { return FolderTally(count: 0, readable: false, found: false) }
                        return FolderTally(count: counted(folder.parts, sheetNamesLocked(folder.parts)),
                                           readable: accessLocked(ctx, user: user, unlocks: unlocks).readable, found: true)
                    }
                    guard tally.found else { continue }
                    count += tally.count
                    if tally.readable { try visit(entry, folder.parts) }
                }
            }
            let ctx = try context(parent)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            let own = try sheetName(parent)
            count += counted(parent.parts, sheetNamesLocked(parent.parts).filter { $0 != own })
            try visit(ctx.directory, parent.parts)
            return count
        } }
    }

    package func list(user: User?, childrenOf parent: WorksheetPath? = nil, rootsOnly: Bool = false, recursive: Bool = false, unlocks: Set<String> = []) throws -> [(path: WorksheetPath, worksheet: Worksheet)] {
        // A főoldal projektlistája (a projektek főlapja) gyorsítótárból: a gyökér és a projektmappák ideje jelzi a változást.
        guard parent == nil, rootsOnly else { return try listUncached(user: user, childrenOf: parent, rootsOnly: rootsOnly, recursive: recursive, unlocks: unlocks) }
        return try projectMemo.value("roots|" + memoUser(user, unlocks), folders: memoRootFolders()) {
            try listUncached(user: user, childrenOf: nil, rootsOnly: true, recursive: false, unlocks: unlocks)
        }
    }

    private func listUncached(user: User?, childrenOf parent: WorksheetPath?, rootsOnly: Bool, recursive: Bool, unlocks: Set<String>) throws -> [(path: WorksheetPath, worksheet: Worksheet)] {
        // A lapokat a `read` adja (az élő lapot a memóriából): az élő lapokat nem kell előtte kiírni.
        try lock.keepingLive { try scanning {
            var result: [(path: WorksheetPath, worksheet: Worksheet)] = []
            func add(_ folder: [String], _ names: [String]) {
                for name in names {
                    guard let path = try? namedSheetLocked(folder, name), let ctx = try? context(path) else { continue }
                    // A főoldalon (`rootsOnly`) a rejtett projektet az admin és a létrehozó (meghívási jog) is látja – a
                    // kártyán a „Rejtett” jelvénnyel; másnak és máshol rejtett marad.
                    let rights = accessLocked(ctx, user: user, unlocks: unlocks)
                    guard rights.listed || (rootsOnly && rights.hidden && rights.readable && rights.invitable),
                          let sheet = try? read(worksheetURL(path)) else { continue }
                    result.append((path, sheet))
                }
            }
            func visit(_ directory: URL, _ parts: [String]) throws {
                for entry in try childDirectories(directory) {
                    guard entry.pathExtension != "web",
                          let folder = try? WorksheetPath(parts + [entry.lastPathComponent]), let ctx = try? context(folder) else { continue }
                    let names = sheetNamesLocked(folder.parts)
                    let main = mainSheetLocked(folder.parts)
                    let all = parent == nil ? !rootsOnly : recursive
                    add(folder.parts, all ? names : names.filter { $0 == main })
                    let readable = accessLocked(ctx, user: user, unlocks: unlocks).readable
                    if readable && !rootsOnly && (recursive || parent == nil) { try visit(entry, folder.parts) }
                }
            }
            if let parent {
                let ctx = try context(parent)
                try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
                let own = try sheetName(parent)
                add(parent.parts, sheetNamesLocked(parent.parts).filter { $0 != own })
                try visit(ctx.directory, parent.parts)
            } else { try visit(root, []) }
            return result.sorted { a, b in
                if a.path.parts != b.path.parts { return a.path.parts.lexicographicallyPrecedes(b.path.parts) }
                if a.path.isMain != b.path.isMain { return a.path.isMain }
                return (a.path.sheet ?? "").localizedStandardCompare(b.path.sheet ?? "") == .orderedAscending
            }
        } }
    }

    package func settings() throws -> SiteSettings {
        try lock.keepingLive { try readSettings() }
    }

    package func savePreferences(_ prefs: UserPreferences, for name: String) throws {
        guard prefs.avatar.map({ (1...avatarCount).contains($0) }) ?? true,
              prefs.theme.map(validSlug) ?? true,
              prefs.markdownView.map({ $0 == "source" }) ?? true else { throw Abort(.badRequest) }
        try lock.withLock {
            var settings = try readSettings()
            var entries = settings.preferences ?? [:]
            var updated = prefs
            if updated.cursorShare == true { updated.cursorShare = nil }
            updated.avatar = entries[name]?.avatar
            updated.color = entries[name]?.color
            updated.displayName = entries[name]?.displayName
            updated.photoOff = entries[name]?.photoOff
            updated.adminSeen = entries[name]?.adminSeen
            entries[name] = updated
            settings.preferences = entries
            try saveSiteSettings(settings)
        }
    }

    /// A megjeleníthető név legnagyobb hossza (karakter).
    package static let displayNameLimit = 60

    /// Megjeleníthető név (Fiókom): a szóközök összevonva, vezérlőkarakter nélkül, legfeljebb `displayNameLimit` karakter;
    /// üres = törlés.
    package func assignDisplayName(_ raw: String, to name: String) throws {
        let cleaned = raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        let text = String(String.UnicodeScalarView(cleaned)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard text.count <= Self.displayNameLimit else { throw Abort(.unprocessableEntity, reason: "A név legfeljebb \(Self.displayNameLimit) karakter lehet.") }
        try lock.withLock {
            var settings = try readSettings()
            guard settings.users?.contains(where: { $0.name == name }) == true else { throw Abort(.badRequest) }
            var entries = settings.preferences ?? [:]
            entries[name, default: UserPreferences()].displayName = text.isEmpty || text == name ? nil : text
            settings.preferences = entries
            try saveSiteSettings(settings)
        }
    }

    package func assignAvatar(_ avatar: Int, to name: String) throws {
        try lock.withLock {
            var settings = try readSettings()
            guard (1...avatarCount).contains(avatar), settings.users?.contains(where: { $0.name == name }) == true else { throw Abort(.badRequest) }
            var entries = settings.preferences ?? [:]
            entries[name, default: UserPreferences()].avatar = avatar
            // Ikon választásával a fotó megszűnik (a fájl is törlődik); a következő belépés sem kapcsolja vissza (`photoOff`).
            let hadPhoto = entries[name]?.photo != nil
            entries[name]?.photo = nil
            if hadPhoto { entries[name]?.photoOff = true }
            settings.preferences = entries
            try saveSiteSettings(settings)
            if hadPhoto { removePhotoFile(name) }
        }
    }

    /// `color`: #rrggbb, vagy `nil` = vissza az automatikus színre.
    package func assignColor(_ color: String?, to name: String) throws {
        let normalized = color.flatMap(normalizedUserColor)
        if color != nil && normalized == nil { throw Abort(.badRequest) }
        try lock.withLock {
            var settings = try readSettings()
            guard settings.users?.contains(where: { $0.name == name }) == true else { throw Abort(.badRequest) }
            var entries = settings.preferences ?? [:]
            entries[name, default: UserPreferences()].color = normalized
            settings.preferences = entries
            try saveSiteSettings(settings)
        }
    }

    package func setSettings(_ settings: SiteSettings) throws {
        try lock.withLock {
            try rejectLink(settingsFile)
            var next = settings
            let existing = try readSettings()
            next.users = existing.users
            next.preferences = existing.preferences
            // A kérelmek megmaradnak; a kérés szabálya csak akkor változik, ha a hívó megadta.
            next.accessRequests = existing.accessRequests
            next.rejectedGoogle = existing.rejectedGoogle
            next.googleAccess = settings.googleAccess ?? existing.googleAccess
            next.serverRaster = existing.serverRaster
            next.rasterProcesses = existing.rasterProcesses
            next.rasterQueue = existing.rasterQueue
            try saveSiteSettings(next)
        }
    }

    package func open(_ path: WorksheetPath, user: User?, createOnly: Bool = false, unlocks: Set<String> = []) throws -> Worksheet {
        try lock.withLock { try openLocked(path, user: user, createOnly: createOnly, unlocks: unlocks) }
    }

    package enum NewItem: String, Sendable { case project, folder, sheet }

    /// A megjelenített név egységes alakja: a szóközök összevonva, legfeljebb 120 karakter.
    package static func displayName(_ raw: String) -> String {
        String(raw.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
    }

    /// A szülőmappa foglalt nevei (könyvtárak és lapfájlok töve, kisbetűvel) és egy név érvényessége (foglalt cím, pl.
    /// `admin`, a projekt alatt `log`). `current`: átnevezésnél a saját mostani név – az nem számít foglaltnak.
    private func takenNamesLocked(_ kind: NewItem, in parent: [String], current: String?) throws -> (taken: Set<String>, valid: (String) -> Bool) {
        let directory = parent.isEmpty ? root : try folder(WorksheetPath(parent))
        var taken = Set(((try? files.contentsOfDirectory(atPath: directory.path)) ?? []).map {
            ($0.lowercased().hasSuffix(".thnode") ? String($0.dropLast(7)) : $0).precomposedStringWithCanonicalMapping.lowercased()
        })
        if let current { taken.remove(current.precomposedStringWithCanonicalMapping.lowercased()) }
        let valid: (String) -> Bool = { name in
            kind == .sheet ? (try? WorksheetPath(folder: parent, sheet: name, main: false)) != nil : (try? WorksheetPath(parent + [name])) != nil
        }
        return (taken, valid)
    }

    /// Név ellenőrzése még a jóváhagyás előtt (a névadó párbeszédablak, Public/name-dialog.js): a fizikai név, és szabad-e.
    /// Létrehozásnál (`current` nil) foglalt névnél a sorszámos alakot adja (`nev-2`), és szabadnak jelzi; átnevezésnél a
    /// foglalt név hiba (a felhasználó változtathat rajta). Joga annak van, aki a szülőmappát olvashatja.
    package func checkName(_ kind: NewItem, in parent: [String], name raw: String, current: String?, user: User?, unlocks: Set<String> = []) throws
        -> (name: String, available: Bool, reason: String?) {
        let base = WorksheetPath.slug(raw)
        guard (kind == .project) == parent.isEmpty else { throw Abort(.badRequest) }
        return try lock.withLock {
            if parent.isEmpty {
                guard let user, user.role != .guest else { throw Abort(.forbidden) }
            } else {
                let ctx = try context(WorksheetPath(parent))
                try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            }
            guard !base.isEmpty else { return (base, false, "A névben nincs betű vagy számjegy.") }
            let (taken, valid) = try takenNamesLocked(kind, in: parent, current: current)
            if current != nil {
                if taken.contains(base) { return (base, false, "Ebben a mappában már van ilyen nevű lap vagy mappa: " + base) }
                if !valid(base) { return (base, false, "Ez a név foglalt (a rendszer saját címe): " + base) }
                return (base, true, nil)
            }
            let name = try freeName(base, taken: taken, valid: valid)
            return (name, true, name == base ? nil : "Már van ilyen nevű; sorszámot kap: " + name)
        }
    }

    private func freeName(_ base: String, taken: Set<String>, valid: (String) -> Bool) throws -> String {
        func candidate(_ number: Int) -> String {
            guard number > 1 else { return base }
            let suffix = "-\(number)"
            var stem = base
            while stem.utf8.count + suffix.utf8.count > 180 { stem.removeLast() }
            return stem + suffix
        }
        var number = 1
        while taken.contains(candidate(number)) || !valid(candidate(number)) {
            number += 1
            guard number < 1000 else { throw Abort(.conflict, reason: "Ilyen nevű munkalapból vagy mappából túl sok van.") }
        }
        return candidate(number)
    }

    /// Új projekt, mappa vagy munkalap a megadott névből: a név (ékezettel, szóközzel is) a megjelenített név lesz – a lap
    /// címe, mappánál és projektnél a beállításfájl `title` mezője is –, a fizikai név pedig az ASCII alakja
    /// (`WorksheetPath.slug`). Ha már van ilyen nevű lap vagy mappa, sorszámot kap: `nev-2`, `nev-3` … Eredmény: az új lap útvonala.
    package func createNamed(_ kind: NewItem, in parent: [String], name rawName: String, user: User?, unlocks: Set<String> = []) throws -> WorksheetPath {
        let title = Self.displayName(rawName)
        let base = WorksheetPath.slug(title)
        guard !base.isEmpty else { throw Abort(.badRequest, reason: "A névben nincs betű vagy számjegy.") }
        guard (kind == .project) == parent.isEmpty else { throw Abort(.badRequest) }
        return try lock.withLock {
            let (taken, valid) = try takenNamesLocked(kind, in: parent, current: nil)
            let name = try freeName(base, taken: taken, valid: valid)
            let path = kind == .sheet ? try WorksheetPath(folder: parent, sheet: name, main: false) : try WorksheetPath(parent + [name])
            _ = try openLocked(path, user: user, createOnly: true, unlocks: unlocks, title: title)
            return kind == .sheet ? path : try namedSheetLocked(path.parts, name)
        }
    }

    /// Lap nélküli almappa (mappa feltöltése, Public/folder-upload.js): a megadott név a megjelenített név (a mappa
    /// beállításfájljának `title` mezője), a fizikai név az ASCII alakja, foglaltnál sorszámmal (`nev-2`). Joga annak van,
    /// aki a mappába fájlt tölthet fel. Eredmény: az új mappa útvonala.
    package func createSubfolder(_ parent: WorksheetPath, named rawName: String, user: User?, unlocks: Set<String>) throws -> WorksheetPath {
        let title = Self.displayName(rawName)
        let base = WorksheetPath.slug(title)
        guard !base.isEmpty else { throw Abort(.badRequest, reason: "A névben nincs betű vagy számjegy.") }
        guard !parent.parts.contains(where: { $0.lowercased().hasSuffix(".web") }) else {
            throw Abort(.badRequest, reason: "Prezentáció mappájába nem kerülhet mappa.")
        }
        return try lock.withLock {
            _ = try folderContextLocked(parent, user: user, unlocks: unlocks, manage: false)
            let directory = try folder(parent)
            var isDirectory: ObjCBool = false
            guard files.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else { throw Abort(.notFound) }
            let (taken, valid) = try takenNamesLocked(.folder, in: parent.parts, current: nil)
            let name = try freeName(base, taken: taken, valid: valid)
            let path = try WorksheetPath(parent.parts + [name])
            let entry = try folder(path)
            try files.createDirectory(at: entry, withIntermediateDirectories: false)
            do { try writeFolderTitle(entry, title) } catch {
                try? files.removeItem(at: entry)
                throw error
            }
            return path
        }
    }

    /// A mappák megjelenített neve az útvonal mentén (projekt, almappák): a beállításfájl `title` mezője, hiányában a
    /// fizikai név. A fejléc útvonala és az oldaltérkép ezt mutatja.
    package func folderTitles(_ parts: [String]) -> [String] {
        lock.keepingLive {
            var directory = root
            return parts.map { part in
                directory = directory.appendingPathComponent(part)
                guard let url = try? settingsURL(directory), files.fileExists(atPath: url.path), let rule = try? readPolicy(url) else { return part }
                return rule.title.flatMap { $0.isEmpty ? nil : $0 } ?? part
            }
        }
    }

    /// A mappa megjelenített nevének írása (a mappa saját beállításfájljába; ha nincs, létrejön).
    func writeFolderTitle(_ directory: URL, _ title: String) throws {
        let url = try settingsURL(directory)
        var rule = files.fileExists(atPath: url.path) ? try readPolicy(url) : DocumentPolicy()
        rule.title = title
        try write(rule, to: url)
    }

    private func openLocked(_ path: WorksheetPath, user: User?, createOnly: Bool, unlocks: Set<String>, imported: Worksheet? = nil, title: String? = nil) throws -> Worksheet {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        let entry = try folder(path)
        if let url = try? worksheetURL(path), files.fileExists(atPath: url.path) {
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            if createOnly { throw Abort(.conflict) }
            return try reconcile(context: ctx, url: url, path: path)
        }
        if let name = path.sheet {
            return try createSheetLocked(path, name: name, user: user, unlocks: unlocks, imported: imported, title: title)
        }
        // Lap nélküli (pl. kiürült) mappa: az első lapja a mappa nevét kapja.
        var isDirectory: ObjCBool = false
        if files.fileExists(atPath: entry.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return try createSheetLocked(WorksheetPath(folder: path.parts, sheet: path.name, main: true), name: path.name,
                                         user: user, unlocks: unlocks, imported: imported)
        }
        if path.parts.count == 1 {
            guard let user else { throw Abort(.unauthorized) }
            guard user.role != .guest else { throw Abort(.forbidden) }
        }
        var policy = path.parts.count == 1 ? DocumentPolicy(owner: user?.name, guestReadable: false) : DocumentPolicy()
        var importSource: (URL, DocumentPolicy)?
        var sheet = imported ?? Worksheet(appearance: Appearance(), title: String((title ?? path.name).prefix(120)))
        sheet.creator = user?.name ?? "Vendég"
        if path.parts.count > 1 {
            let parent = try WorksheetPath(Array(path.parts.dropLast()))
            // A szülőmappa főlapjának megjelenését örökli; lap nélküli szülőmappánál az alapot.
            let parentSheet: Worksheet?
            if createOnly {
                parentSheet = try? read(worksheetURL(parent))
            } else {
                parentSheet = try openLocked(parent, user: user, createOnly: false, unlocks: unlocks)
            }
            let ctx = try context(parent)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            if imported == nil {
                sheet.appearance = parentSheet?.appearance ?? Appearance()
                sheet.background = parentSheet?.background
                sheet.gridSpacing = parentSheet?.gridSpacing
            } else {
                importSource = (try worksheetURL(parent), ctx.local)
            }
        }
        guard !files.fileExists(atPath: entry.path),
              !files.fileExists(atPath: entry.appendingPathExtension("thnode").path) else { throw Abort(.conflict) }
        try files.createDirectory(at: entry, withIntermediateDirectories: false)
        do {
            if let (source, metadata) = importSource {
                policy = try copyReferencedAttachments(in: sheet, from: source, metadata: metadata, to: entry)
            }
            if let title { policy.title = title }
            try write(policy, to: settingsURL(entry))
            let url = try worksheetURL(path)
            try write(sheet, to: url)
            try recordCreatedLocked(path)
            return try read(url)
        } catch {
            try files.removeItem(at: entry)
            throw error
        }
    }

    /// Új, megnevezett lap egy meglévő mappában (`Lapnev.thnode`); a mappa főlapjának megjelenését örökli.
    private func createSheetLocked(_ path: WorksheetPath, name: String, user: User?, unlocks: Set<String>,
                                   imported: Worksheet?, title: String? = nil) throws -> Worksheet {
        let folderPath = path.folderMain
        let directory = try folder(folderPath)
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else { throw Abort(.notFound) }
        let ctx = try context(path)
        let access = accessLocked(ctx, user: user, unlocks: unlocks)
        try authorize(access, user: user)
        guard access.editable else { throw Abort(.forbidden) }
        let url = try worksheetURL(path)
        guard !files.fileExists(atPath: url.path), !files.fileExists(atPath: directory.appendingPathComponent(name).path) else {
            throw Abort(.conflict, reason: "Ilyen nevű munkalap vagy mappa már van ebben a mappában.")
        }
        var sheet = imported ?? Worksheet(appearance: Appearance(), title: String((title ?? name).prefix(120)))
        sheet.creator = user?.name ?? "Vendég"
        if imported == nil, let main = try? read(worksheetURL(folderPath)) {
            sheet.appearance = main.appearance ?? Appearance()
            sheet.background = main.background
            sheet.gridSpacing = main.gridSpacing
        }
        try write(sheet, to: url)
        do { try recordCreatedLocked(path) } catch {
            try? files.removeItem(at: url)
            throw error
        }
        return try read(url)
    }

    /// A lapfájl ideje (létrehozás, ennek hiányában módosítás), ha a lapnak nincs rögzített létrehozási ideje. Mentéskor a
    /// fájl újraíródik, ezért ez csak tartalék: a több lapos mappák lapjai rögzített időt kapnak (`recordCreatedLocked`).
    func sheetFileDate(_ folder: [String], _ name: String) -> Date {
        guard let path = try? WorksheetPath(folder), let directory = try? self.folder(path) else { return .distantPast }
        let values = try? directory.appendingPathComponent(name + ".thnode", isDirectory: false).resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return values?.creationDate ?? values?.contentModificationDate ?? .distantPast
    }

    /// A lap létrehozásának ideje a projekt beállításában (`PageSettings.created`): ebből adódik a mappa főlapja, ha a
    /// projekt nem jelöl ki másikat. A mappa többi, idő nélküli lapja (régi vagy kézzel bemásolt lap) a fájlja mostani
    /// idejét kapja, hogy egy későbbi mentés (a fájl újraírása) ne tegye őket „fiatalabbá”. `path` nélkül csak ez utóbbi.
    func recordCreatedLocked(_ path: WorksheetPath?, folder: [String]? = nil) throws {
        guard let parts = path?.parts ?? folder, let project = (try? WorksheetPath([parts[0]])).flatMap({ try? context($0) }) else { return }
        var next = project
        var pages = project.rules[project.project]?.worksheets ?? [:]
        let prefix = parts.dropFirst().joined(separator: "/")
        let own = try path.map { try sheetName($0) }
        for name in sheetNamesLocked(parts) {
            let key = (prefix.isEmpty ? "" : prefix + "/") + name + ".thnode"
            if name == own { pages[key, default: PageSettings()].created = Date() }
            else if pages[key]?.created == nil { pages[key, default: PageSettings()].created = sheetFileDate(parts, name) }
        }
        guard pages != (project.rules[project.project]?.worksheets ?? [:]) else { return }
        next.rules[project.project]?.worksheets = pages
        try persist(next, previous: project)
    }

    /// A lap előnézeti rajza (önálló SVG). A rajz 16 : 10-es (`PreviewRaster.aspect`; a vászon háttere kitölti). A laplinkes előnézet-dobozok (a céllap képe
    /// a dobozban) a rajzba a céllap bélyegképével kerülnek (PreviewRaster `thumbnail`): az előnézet önálló kép, külső
    /// címet nem tölt be. A már elkészült
    /// bélyegkép megy; a hiányzó vagy elavult a zár nélkül készül el (kérésenként legfeljebb `thumbnailBatch`), és csak
    /// azonos projektbeli vagy belépés nélkül is olvasható céllapé (a gyorsítótárazott rajzot a lap minden olvasója kapja).
    /// A rajz gyorsítótára akkor érvényes, ha újabb a lapnál, a céllapoknál és a bélyegképeiknél is.
    /// `detail`: mekkora képekkel (a kimenet mérete szerint). A tárolt rajz (`.stored`) a bélyegképé, kis képekkel; a
    /// többi kérésre a képdobozos lap külön rajzolódik (nem tárolódik), a kép nélküli lapé ugyanaz a tárolt rajz.
    package func preview(_ path: WorksheetPath, user: User?, unlocks: Set<String> = [], mode: String? = nil, detail: PictureDetail = .document) throws -> String {
        let first = try previewStep(path, access: (user, unlocks), mode: mode, generate: true, detail: detail)
        if let result = first.preview { return result }
        for link in first.pending.prefix(Self.thumbnailBatch) { makeThumbnail(link, mode: mode) }
        for image in first.webPending.prefix(Self.thumbnailBatch) { makeWebEmbed(image) }
        return try previewStep(path, access: (user, unlocks), mode: mode, generate: false, detail: detail).preview!
    }

    /// Mint a `preview`, de a kész (akár több tíz MB-os) rajzot nem olvassa be: csak gondoskodik róla, hogy a gyorsítótár
    /// friss legyen – a bélyegkép és a közösségi kép forrásához (ezek a fájlból dolgoznak).
    private func ensurePreview(_ path: WorksheetPath, user: User?, unlocks: Set<String> = [], mode: String? = nil) throws {
        let first = try previewStep(path, access: (user, unlocks), mode: mode, generate: true, content: false)
        if first.preview != nil { return }
        for link in first.pending.prefix(Self.thumbnailBatch) { makeThumbnail(link, mode: mode) }
        for image in first.webPending.prefix(Self.thumbnailBatch) { makeWebEmbed(image) }
        _ = try previewStep(path, access: (user, unlocks), mode: mode, generate: false, content: false)
    }

    /// Egy kérés legfeljebb ennyi bélyegképet (és ennyi kicsinyített .web-képet) készít (a többi a következő kéréseknél;
    /// addig a kicsinyítendő kép helyén az 1,5 MB alatti eredeti, vagy az üres keret).
    static let thumbnailBatch = 8

    /// Laplinkes előnézet-doboz célja: a rajzban szereplő cím, a céllap, a lapfájl és a bélyegkép helye.
    struct LinkThumb {
        let href: String, target: WorksheetPath, sheetFile: URL, thumb: URL
    }

    /// A sikertelen bélyegkép-készítések ideje: 10 percig nem próbálja újra, és a rajz nem vár rá.
    private let failedThumbs = Locked<[String: Date]>([:])
    /// A szerver nyilvános mappája (a közös könyvtár, `common/` helye): az előnézet a `@common` képeit is beágyazza.
    package let publicDirectory = Locked<String?>(nil)
    /// A szerkesztési szünetre várakozó bélyegképek (a lap címe → a lap és a tervezett idő; `scheduleThumbnail`).
    private let pendingThumbs = Locked<[String: (path: WorksheetPath, due: Date, urgent: Bool)]>([:])
    private let thumbnailMadeHandler = Locked<(@Sendable (WorksheetPath) -> Void)?>(nil)
    /// Az élő lap teljes kiírásának feltételei: ennyi csend után (mp), folyamatos szerkesztésnél legkésőbb ennyi idő
    /// múlva (mp), illetve ekkora naplónál (sor, bájt). A teljes írás drága (a tároló közös zárja alatt fut), ezért ritka:
    /// a módosítások a naplóban addig is lemezen vannak; a szoba bezárása és a leállás mindig kiírja a lapot.
    package var liveIdle: TimeInterval = 300
    package var liveMaxAge: TimeInterval = 600
    package var liveMaxLines = 500
    package var liveMaxBytes = 1 << 20
    private let sheetOccupiedHandler = Locked<(@Sendable (String) -> Bool)?>(nil)
    /// A felhasználó említés-gyűjteménye megváltozott (Chat.swift `saveMentions`): a fejléc jelvényéhez (TrackLive).
    let mentionsChangedHandler = Locked<(@Sendable (String) -> Void)?>(nil)
    private let sheetMovedHandler = Locked<(@Sendable (TrackProject, String, String) -> Void)?>(nil)
    /// Lap vagy mappa új helyre került (átnevezés, áthelyezés): a projekt, a régi és az új útvonal a projekten belül
    /// (dekódolva, `/`-rel; mint a Log `@/…` hivatkozásai). A zár elengedése után hívódik (TrackLive: a Log átírja).
    package var sheetMoved: (@Sendable (TrackProject, String, String) -> Void)? {
        get { sheetMovedHandler.withLock { $0 } }
        set { sheetMovedHandler.withLock { $0 = newValue } }
    }
    private let releasedRestoredHandler = Locked<(@Sendable ([ReleasedSheet], User?, Set<String>) -> Void)?>(nil)
    /// Lomtárba tett közös elem visszakerült (lomtárból visszaállítva, vagy a doboz visszavonásával): a többi lapon akkor
    /// törölt / üres dobozzá alakított dobozok (`ReleasedSheet`) visszaállítandók. A zár elengedése után hívódik; a
    /// szerver közös szerkesztésen át menti őket (a nyitott szerkesztők is megkapják).
    package var releasedRestored: (@Sendable ([ReleasedSheet], User?, Set<String>) -> Void)? {
        get { releasedRestoredHandler.withLock { $0 } }
        set { releasedRestoredHandler.withLock { $0 = newValue } }
    }
    func announceReleased(_ sheets: [ReleasedSheet], user: User?, unlocks: Set<String>) {
        guard !sheets.isEmpty, let handler = releasedRestoredHandler.withLock({ $0 }) else { return }
        handler(sheets, user, unlocks)
    }
    /// A lomtárba tett elem kísérő jegyzete: mellette, rejtve (a lomtár listája nem mutatja).
    static func releasedNote(_ trashed: URL) -> URL {
        trashed.deletingLastPathComponent().appendingPathComponent("." + trashed.lastPathComponent + ".released.json")
    }
    /// A jegyzet felírása a lomtárba tételkor (ha a többi lapon változott doboz).
    func writeReleasedNote(_ sheets: [ReleasedSheet], trashed: URL) {
        let note = Self.releasedNote(trashed)
        guard !sheets.isEmpty, (try? rejectLink(note)) != nil, let data = try? JSONEncoder().encode(sheets) else { return }
        try? data.write(to: note, options: .atomic)
    }
    /// A jegyzet kivétele a visszaállításkor (zár alatt): beolvasva és törölve.
    func takeReleasedNote(_ trashed: URL) -> [ReleasedSheet] {
        let note = Self.releasedNote(trashed)
        guard (try? rejectLink(note)) != nil, let data = try? Data(contentsOf: note) else { return [] }
        try? files.removeItem(at: note)
        return (try? JSONDecoder().decode([ReleasedSheet].self, from: data)) ?? []
    }
    /// A félretett dobozok visszahelyezése egy lapra (a szerver hívja a visszaállításkor). Törölt doboz: újra a lapra (a
    /// vonalaival, ha a végeik megvannak), ha közben nem került vissza; üres dobozzá alakított: ha a helyettesítő
    /// (fájl és link nélküli) doboz még megvan, az eredeti áll a helyére (a helyettesítő helyén). Igaz, ha változott.
    package static func restoreReleased(_ record: ReleasedSheet, into board: inout Worksheet) -> Bool {
        var changed = false
        var ids = Set(board.nodes.map(\.id))
        for original in record.nodes {
            if let index = board.nodes.firstIndex(where: { $0.id == original.id }) {
                let present = board.nodes[index]
                guard record.mode == "unlink", present.file == nil, present.link == nil, present.type == "box" else { continue }
                var restored = original
                restored.position = present.position
                restored.parent = present.parent
                board.nodes[index] = restored
                changed = true
            } else if record.mode == "delete" {
                var restored = original
                if let parent = restored.parent, !ids.contains(parent) { restored.parent = nil }
                board.nodes.append(restored)
                ids.insert(restored.id)
                changed = true
            }
        }
        let edgeIDs = Set(board.edges.map(\.id))
        for edge in record.edges where !edgeIDs.contains(edge.id) {
            guard edge.source.map(ids.contains) != false, edge.target.node.map(ids.contains) != false else { continue }
            board.edges.append(edge)
            changed = true
        }
        return changed
    }
    /// A Log-hivatkozások útvonala: a lap mappája a projekt után, majd a lap neve (mappánál nil).
    static func logPath(_ parts: [String], sheet: String?) -> String {
        (Array(parts.dropFirst()) + [sheet].compactMap { $0 }).joined(separator: "/")
    }
    func announceMove(_ moved: (TrackProject, String, String)?) {
        guard let moved, moved.1 != moved.2, let handler = sheetMovedHandler.withLock({ $0 }) else { return }
        handler(moved.0, moved.1, moved.2)
    }
    private func thumbFailed(_ thumb: URL) -> Bool {
        failedThumbs.withLock { $0[thumb.path].map { Date().timeIntervalSince($0) < 600 } ?? false }
    }

    /// `access`: nil = a jogot a hívó már ellenőrizte (bélyegkép készítése). `generate`: hiányzó bélyegképeknél a rajz
    /// helyett a listájukat adja (a hívó a zár nélkül elkészíti őket, majd újra kéri).
    private func previewStep(_ path: WorksheetPath, access: (user: User?, unlocks: Set<String>)?, mode: String?,
                             generate: Bool, content: Bool = true, detail: PictureDetail = .stored) throws -> (preview: String?, pending: [LinkThumb], webPending: [WebImage]) {
        var missing: (project: String, ids: [String])?
        defer { if let missing, !missing.ids.isEmpty { missingWebPictures?(path, missing.project, missing.ids) } }
        // A rajzolás (boardSVG) a közös záron kívül fut: nagy lapnál több száz ms (Fedora, 1000 doboz: 268–502 ms,
        // 2026-12-13), és a zár alatt közben minden kérés várt. A zár alatt csak a rajz bemenete gyűlik össze (`job`),
        // majd a kész rajzba a képek beágyazása és a tárolt előnézet kiírása megy rövid zár alatt.
        struct Job {
            let sheet: Worksheet, url: URL, cache: URL, metadata: DocumentPolicy, links: [LinkThumb], webImages: [WebImage]
            let texts: [String: String], anchors: WebAnchors, modified: Date?, pictures: [Picture], stored: Bool
        }
        var job: Job?
        let ready: (preview: String?, pending: [LinkThumb], webPending: [WebImage])? = try lock.withLock {
            let settings = try readSettings()
            if let access, settings.requireLogin && access.user == nil { throw Abort(.unauthorized) }
            let url = try worksheetURL(path)
            let ctx = try context(path)
            if let access { try authorize(accessLocked(ctx, user: access.user, unlocks: access.unlocks), user: access.user) }
            let sheet = resolvedFileNames(try read(url), metadata: ctx.local, at: path, project: ctx.project)
            let cache = previewCache(url, path: path, mode: mode, ext: "svg")
            try rejectLink(cache)
            // Bélyegkép: azonos projekt, vagy belépés nélkül is olvasható céllap.
            let links = linkThumbsLocked(sheet, path: path, mode: mode) { target in
                target.project == ctx.project || (!settings.requireLogin && self.accessLocked(target, user: nil, unlocks: []).readable)
            }
            let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
            let wanted = links.filter { PreviewRaster.available && !thumbFailed($0.thumb) }
            // .web dobozok képe (pillanatkép vagy a .web mappa saját képe): a kép a lap nélkül is változhat, ezért a
            // beágyazott fájl ideje is a frissesség része.
            let webImages = webImagesLocked(sheet, url: url, path: path)
            missing = (path.parts[0], sheet.nodes.filter { $0.type == "preview" && $0.link?.kind == .web && $0.webSnapshot == nil && $0.webPlain == nil && $0.webManual == nil }.map(\.id))
            // Képdoboz nélkül a rajz minden kimenetnek ugyanaz; képdobozzal csak a bélyegképé a tárolt.
            let stored = detail.isStored || !sheet.nodes.contains { $0.isImage && $0.file != nil }
            if stored, let modified = date(url), let cached = date(cache), cached > modified && cached > Themes.renderEpoch,
               links.allSatisfy({ date($0.sheetFile).map { $0 < cached } ?? true }),
               wanted.allSatisfy({ date($0.thumb).map { $0 < cached } ?? false }),
               webImages.allSatisfy({ !$0.needsEmbed && ($0.used.flatMap(date).map { $0 < cached } ?? true) }),
               previewSourcesLocked(sheet, url: url).allSatisfy({ date($0).map { $0 < cached } ?? true }) {
                return (content ? try String(contentsOf: cache, encoding: .utf8) : "", [], [])
            }
            if generate {
                let pending = wanted.filter { link in
                    guard let made = date(link.thumb) else { return true }
                    return made <= Themes.renderEpoch || (date(link.sheetFile).map { made <= $0 } ?? false)
                }
                let webPending = webImages.filter(\.needsEmbed)
                if !pending.isEmpty || !webPending.isEmpty { return (nil, pending, webPending) }
            }
            job = Job(sheet: sheet, url: url, cache: cache, metadata: ctx.local, links: links, webImages: webImages,
                      texts: textContents(sheet, url: url, metadata: ctx.local, project: path),
                      anchors: webAnchorsLocked(sheet, at: path), modified: date(url),
                      pictures: picturesLocked(sheet, url: url, metadata: ctx.local, path: path, area: detail.area), stored: stored)
            return nil
        }
        if let ready { return ready }
        guard let job else { return (nil, [], []) }
        // Ugyanarra a képre egyszerre egy rajzolás: a közben érkező kérés megvárja, majd a tárolt képet nézi meg újra
        // (ha a lap közben nem változott, kész; ha a rajzolás nem sikerült vagy a lap változott, maga rajzol).
        guard !job.stored || previewDraws.begin(job.cache.path) else {
            missing = nil
            return try previewStep(path, access: access, mode: mode, generate: generate, content: content, detail: detail)
        }
        defer { if job.stored { previewDraws.finish(job.cache.path) } }
        let drawn = boardSVG(job.sheet, assetBase: "/" + path.url, linkBase: path.folderURL, mode: mode, aspect: PreviewRaster.aspect,
                             fileText: { $0.file.flatMap { job.texts[$0.textKey] } }, anchors: job.anchors, grid: false)
        previewDrawn.withLock { $0 }?()
        // A képdobozok képei a zár nélkül: a nagy fotóból itt készülhet kisebb változat.
        let pictures = pictureData(job.pictures, scale: detail.scale(drawing: drawn))
        return try lock.keepingLive {
            // Az előnézet önálló kép (<img>, librsvg): a dobozok képei beágyazva, mert külső címet egyik sem tölt be.
            let svg = embeddedImages(Self.replacingHrefs(drawn, with: pictures.data), used: pictures.bytes, sheet: job.sheet, url: job.url, metadata: job.metadata, path: path, thumbs: job.links, webImages: job.webImages)
            guard job.stored else { return (svg, [], []) }
            try rejectLink(job.cache)
            try Data(svg.utf8).write(to: job.cache, options: .atomic)
            // A lap a rajzolás alatt megváltozott: a kiírt előnézet már régi. Az ideje a kiolvasott lapé lesz (nem
            // újabb a lapnál), így a következő kérés újrarajzolja – a kiírás pillanatával frissnek látszana.
            // Új URL-példány: az URL megjegyzi az erőforrás-értékeit, a `job.url` a rajzolás előtti időt adná vissza.
            let now = try? URL(fileURLWithPath: job.url.path).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            // Ugyanígy újrarajzolandó, ha egy nagy fotó kisebb változata még nem készült el.
            if now != job.modified || pictures.waiting {
                try? files.setAttributes([.modificationDate: job.modified ?? .distantPast], ofItemAtPath: job.cache.path)
            }
            return (svg, [], [])
        }
    }

    /// Az előnézet-dobozok később letöltődő képei (`embeddedImages`): a külső link tárolt előnézete (`.link-previews/`
    /// JSON-ja) és a YouTube-bélyegkép. Ha a rajz óta letöltődött, a tárolt előnézet elavult.
    private func previewSourcesLocked(_ sheet: Worksheet, url: URL) -> [URL] {
        let folder = root.appendingPathComponent(".link-previews", isDirectory: true)
        return sheet.nodes.compactMap { node -> URL? in
            guard node.fillsWithPreview, let link = node.link, link.kind == .url else { return nil }
            if let id = YouTube.videoID(link.target) {
                return YouTube.file(in: url.deletingLastPathComponent(), id: id, size: YouTube.thumbSize(width: node.width, height: node.height))
            }
            let key = SHA256.hash(data: Data(link.target.utf8)).map { String(format: "%02x", $0) }.joined()
            return folder.appendingPathComponent(key + ".json")
        }
    }

    /// A lap laplinkes előnézet-dobozai (a céllap bélyegképével kitöltve): céllaponként egy, legfeljebb 32;
    /// `allowed`: a céllap képe beágyazható-e.
    private func linkThumbsLocked(_ sheet: Worksheet, path: WorksheetPath, mode: String?, allowed: (Context) -> Bool) -> [LinkThumb] {
        guard let base = try? WorksheetPath(path.parts) else { return [] }
        var result: [LinkThumb] = [], seen = Set<String>(), checked: [String: (WorksheetPath, URL)?] = [:]
        for node in sheet.nodes where node.fillsWithPreview && node.link?.kind == .sheet {
            guard result.count < 32, let raw = node.link?.worksheetLink?.targetPath(from: base) else { continue }
            // A rajzoló (Rendering.swift `target`) ugyanígy képzi a címet.
            let href = escaped("/api/thumbnail/" + raw.url)
            guard seen.insert(href).inserted else { continue }
            if checked[href] == nil {
                checked[href] = .some({ () -> (WorksheetPath, URL)? in
                    let target = resolvedLocked(raw)
                    guard target.url != path.url, let file = try? worksheetURL(target), files.fileExists(atPath: file.path),
                          let ctx = try? context(target), allowed(ctx) else { return nil }
                    return (target, file)
                }())
            }
            guard let (target, file) = checked[href] ?? nil else { continue }
            result.append(LinkThumb(href: href, target: target, sheetFile: file, thumb: thumbnailFile(file, path: target, mode: mode)))
        }
        return result
    }

    /// A céllap bélyegképe (zár nélkül fut; a céllap rajza a meglévő bélyegképekkel készül, így nincs körbehivatkozás).
    /// `links`: a céllap saját laplinkes bélyegképei is elkészülnek előbb (az időzített készítésnél; laplinkes
    /// beágyazásnál nem, így nincs körbehivatkozás).
    private func makeThumbnail(_ link: LinkThumb, mode: String?, links: Bool = false) {
        guard PreviewRaster.available, !thumbFailed(link.thumb),
              PreviewRaster.running.withLock({ $0.insert(link.thumb.path).inserted }) else { return }
        defer { PreviewRaster.running.withLock { _ = $0.remove(link.thumb.path) } }
        var made = false
        if links, let first = try? previewStep(link.target, access: nil, mode: mode, generate: true, content: false), first.preview == nil {
            for inner in first.pending.prefix(Self.thumbnailBatch) where inner.thumb != link.thumb { makeThumbnail(inner, mode: mode) }
            // A .web-képek kicsinyített másolata is (mint a `preview`-ban): nélküle a nagy (1,5 MB fölötti, pl. Safari
            // PNG-) pillanatkép helyén a rajzban szerveres cím maradt, amelyet a bélyegkép-rajzoló nem tölt be – a doboz
            // üres volt a bélyegképen, és a kép frissnek számított, így többé nem is készült újra (2026-12-09).
            for image in first.webPending.prefix(Self.thumbnailBatch) { makeWebEmbed(image) }
        }
        if (try? previewStep(link.target, access: nil, mode: mode, generate: false, content: false))?.preview != nil,
           let source = lock.withLock({ (try? worksheetURL(link.target)).map { previewCache($0, path: link.target, mode: mode, ext: "svg") } }),
           (try? rejectLink(link.thumb)) != nil {
            made = PreviewRaster.thumbnail(source: source, to: link.thumb)
        }
        if !made { failedThumbs.withLock { $0[link.thumb.path] = Date() } }
    }

    /// A letöltött SVG laplinkes előnézet-dobozainak bélyegképe (cím → data URI; PreviewRaster `replaceLinkThumbs`): a kérő által olvasható céllapoké; a hiányzó
    /// vagy elavult bélyegkép itt készül el. Üres, ha nincs hozzá eszköz (ilyenkor a hívó a régi módon ágyaz be).
    package func linkThumbnails(_ path: WorksheetPath, sheet: Worksheet, user: User?, unlocks: Set<String>, mode: String?) -> [String: String] {
        guard PreviewRaster.available else { return [:] }
        let links: [LinkThumb] = lock.withLock {
            let login = (try? readSettings().requireLogin) ?? true
            return linkThumbsLocked(sheet, path: path, mode: mode) { target in
                !(login && user == nil) && self.accessLocked(target, user: user, unlocks: unlocks).readable
            }
        }
        let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        var result: [String: String] = [:], total = 0
        for (index, link) in links.enumerated() {
            if let made = date(link.thumb), made > Themes.renderEpoch, date(link.sheetFile).map({ made > $0 }) ?? true {
                // friss
            } else if index < Self.thumbnailBatch * 2 { makeThumbnail(link, mode: mode) }
            guard let data = try? Data(contentsOf: link.thumb), total + data.count <= 8_000_000 else { continue }
            total += data.count
            result[link.href] = "data:image/webp;base64," + data.base64EncodedString()
        }
        return result
    }

    /// Egy doboz önálló rajza: a lap rajzolója csak ezzel a dobozzal (grafikonnál az
    /// adatforrásával és az adatvonalával), a doboz saját területére vágva, átlátszó háttérrel. A szerkesztő a tartalmas
    /// dobozok (táblázat, szöveg-, kód-, CSV-fájl, grafikon) nyugalmi képeként teszi ki; ugyanaz a rajz, mint az exportban.
    /// `tag`: a rajz tartalmi kulcsa (a doboz tulajdonságai, a fájl szövege, a megjelenés, a mód) – ETag és a
    /// darab-gyorsítótár kulcsa; a változatlan doboz nem rajzolódik újra.
    package func boxDrawing(_ path: WorksheetPath, node id: String, user: User?, unlocks: Set<String> = [], mode: String? = nil, raw: Bool = false, fontZoom: Int = 1, webkit: Bool = false) throws -> (svg: String, tag: String) {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let url = try worksheetURL(path)
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            let sheet = resolvedFileNames(try read(url), metadata: ctx.local, at: path, project: ctx.project)
            guard let node = sheet.nodes.first(where: { $0.id == id }) else { throw Abort(.notFound) }
            var piece = sheet
            // Grafikon: az adatforrás a hozzá kötött doboz (a vonal jelöli ki), ezért a vonalai és a túlsó végük is kell.
            piece.edges = node.type == "chart" ? sheet.edges.filter { $0.origin.node == id || $0.target.node == id } : []
            var kept = Set(piece.edges.flatMap { [$0.origin.node, $0.target.node].compactMap { $0 } } + [id])
            // A befoglaló konténerek is kellenek: a betűszín a doboz alatt látszó felülethez igazodik (Rendering.swift labelInk).
            let parents = Dictionary(sheet.nodes.compactMap { item in item.parent.map { (item.id, $0) } }, uniquingKeysWith: { first, _ in first })
            var host = parents[id]
            while let current = host, kept.insert(current).inserted { host = parents[current] }
            piece.nodes = sheet.nodes.filter { kept.contains($0.id) }
            // A néző saját beállítása (Markdown forrásnézetben): a .md doboz képe is a forrás.
            if raw { for index in piece.nodes.indices where piece.nodes[index].id == id { piece.nodes[index].rawText = true } }
            piece.text = nil
            let texts = textContents(piece, url: url, metadata: ctx.local, project: path)
            // Tartalmi kulcs: a megmaradt dobozok és vonalak, a fájlszövegek, a megjelenés, a mód és a rajzolás alapja (Themes.renderEpoch).
            var hasher = SHA256()
            hasher.update(data: (try? JSONEncoder().encode(piece)) ?? Data())
            for key in texts.keys.sorted() { hasher.update(data: Data((key + "\u{0}" + (texts[key] ?? "") + "\u{0}").utf8)) }
            hasher.update(data: Data("\(mode ?? "")|\(Themes.renderEpoch.timeIntervalSince1970)|sav6|\(fontZoom)|\(webkit)".utf8))
            let tag = hasher.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
            if let cached = boxDrawings[tag] { return (cached, tag) }
            let frame = (x: node.position.x - node.width / 2, y: node.position.y - node.height / 2, width: max(1, node.width), height: max(1, node.height))
            // A nyugalmi kép a szerkesztőé: a görgethető tartalmon görgetősáv (StaticRest).
            let svg = StaticRest.$scrollbars.withValue(true) { StaticRest.$contentOnly.withValue(true) { StaticRest.$fontZoom.withValue(fontZoom) { StaticRest.$webkit.withValue(webkit) {
                boardSVG(piece, assetBase: "/" + path.url, linkBase: path.folderURL, mode: mode, frame: frame, fileText: { $0.file.flatMap { texts[$0.textKey] } },
                         only: [id])
            } } } }
            // Darab-gyorsítótár: legfeljebb 256 rajz, a legrégebbi esik ki.
            if boxDrawingOrder.count >= 256 { boxDrawings[boxDrawingOrder.removeFirst()] = nil }
            boxDrawings[tag] = svg
            boxDrawingOrder.append(tag)
            return (svg, tag)
        }
    }

    /// Az előnézet gyorsítótár-fájlja a lap mellett: `.<lap>.preview.<ext>`, sötét módban `.<lap>.preview-dark.<ext>`
    /// (svg: a rajz, webp: a főoldali kártya képe). Verziószám nem kell: a fájl csak akkor érvényes, ha újabb a lapnál és
    /// a szerver indulásánál (a rajzolás minden változása új build és újraindítás).
    private func previewCache(_ url: URL, path: WorksheetPath, mode: String?, ext: String) -> URL {
        url.deletingLastPathComponent().appendingPathComponent("." + url.deletingPathExtension().lastPathComponent + ".preview" + (mode == "dark" ? "-dark" : "") + "." + ext)
    }

    /// A lap bélyegképének helye: `.<lap>.preview.thumb.webp`, sötét módban `.<lap>.preview-dark.thumb.webp`.
    private func thumbnailFile(_ url: URL, path: WorksheetPath, mode: String?) -> URL {
        previewCache(url, path: path, mode: mode, ext: "thumb.webp")
    }

    /// A lap bélyegképe (PreviewRaster): a kártyák és a laplinkes dobozok képe, a 16 : 10-es előnézeti rajzból. Hiányzónál elkészül; elavultnál a meglévő megy azonnal (a főoldal nem vár a
    /// ~1 mp-es konvertálásra), az új a háttérben készül. nil: nincs hozzá eszköz, vagy nem sikerült – ilyenkor a hívó az
    /// előnézetet adja.
    package func thumbnail(_ path: WorksheetPath, user: User?, unlocks: Set<String> = [], mode: String? = nil) throws -> URL? {
        guard PreviewRaster.available else { return nil }
        try ensurePreview(path, user: user, unlocks: unlocks, mode: mode)
        let (source, target, sheet) = try lock.withLock { () throws -> (URL, URL, URL) in
            let url = try worksheetURL(path)
            let target = thumbnailFile(url, path: path, mode: mode)
            try rejectLink(target)
            return (previewCache(url, path: path, mode: mode, ext: "svg"), target, url)
        }
        let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        guard let made = date(target) else { return PreviewRaster.thumbnail(source: source, to: target) ? target : nil }
        if let from = date(source), let changed = date(sheet), made > from, made > changed, made > Themes.renderEpoch { return target }
        // Szerkesztés közben a szünetre időzített készítés hozza az újat; addig a meglévő megy.
        if pendingThumbs.withLock({ $0[path.url] != nil }) { return target }
        if occupied(path) { scheduleThumbnail(path); return target }
        PreviewRaster.refresh(source: source, to: target)
        return target
    }

    /// A bélyegkép kérésének eredménye (a kérést nem tartja fel a készítés): kész (esetleg elavult – ilyenkor az új a
    /// háttérben készül), készül (a háttérsorban; a hívó helyettesítő képet ad, és az elkészülte után a `thumbnailMade`
    /// figyelő ébreszti a lapot mutató oldalakat), vagy nincs (nincs eszköz / nem sikerült: a hívó az előnézetet adja).
    package enum ThumbnailState { case ready(URL), pending, unavailable }

    /// Mint a `thumbnail`, de várakozás nélkül: a hiányzó bélyegkép a háttérsorban (`thumbnailQueue`, egyszerre legfeljebb
    /// kettő) készül, így sok egyszerre kért kártya sem foglalja le a szerver munkaszálait (PERF.md, 2026-12-01).
    package func thumbnailState(_ path: WorksheetPath, user: User?, unlocks: Set<String> = [], mode: String? = nil) throws -> ThumbnailState {
        guard PreviewRaster.available else { return .unavailable }
        let (sheetFile, preview, target) = try lock.withLock { () throws -> (URL, URL, URL) in
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            try authorize(accessLocked(context(path), user: user, unlocks: unlocks), user: user)
            let url = try worksheetURL(path)
            let target = thumbnailFile(url, path: path, mode: mode)
            try rejectLink(target)
            return (url, previewCache(url, path: path, mode: mode, ext: "svg"), target)
        }
        let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        if let made = date(target) {
            let fresh = date(preview).map { made > $0 } ?? false && date(sheetFile).map { made > $0 } ?? false && made > Themes.renderEpoch
            // Elavult kép: a háttérben újra készül – kivéve, ha valaki bent van a lapon (akkor a régi marad a kilépésig).
            if !fresh && !pendingThumbs.withLock({ $0[path.url] != nil }) {
                // Ha valaki bent van (pl. a lapról épp kilépő szerkesztő oldaltérképe kéri a kilépés feldolgozása előtt), a
                // kép a szoba kiürülésekor készül el (`flushThumbnail`) – várakozás nélkül mentés nélküli látogatás után sosem
                // készült újra, a kártya a régi képet mutatta az újratöltésig (2026-12-09).
                if occupied(path) { scheduleThumbnail(path) } else { queueThumbnail(path, sheetFile: sheetFile, target: target, mode: mode) }
            }
            return .ready(target)
        }
        if thumbFailed(target) { return .unavailable }
        queueThumbnail(path, sheetFile: sheetFile, target: target, mode: mode)
        return .pending
    }

    /// A háttérben készülő bélyegképek sora (a már sorban lévő cél nem kerül be újra).
    private static let thumbnailQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "ThinkNodes.thumbnails"
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .utility
        return queue
    }()
    private static let queuedThumbs = Locked<Set<String>>([])

    private func queueThumbnail(_ path: WorksheetPath, sheetFile: URL, target: URL, mode: String?) {
        guard Self.queuedThumbs.withLock({ $0.insert(target.path).inserted }) else { return }
        Self.thumbnailQueue.addOperation { [weak self] in
            defer { _ = Self.queuedThumbs.withLock { $0.remove(target.path) } }
            guard let self else { return }
            self.makeThumbnail(LinkThumb(href: "", target: path, sheetFile: sheetFile, thumb: target), mode: mode, links: true)
            if self.files.fileExists(atPath: target.path) { self.thumbnailMade?(path) }
        }
    }

    // MARK: A projekt saját képe

    /// A projekt saját képe (Projekt beállítások): a projekt mappájának egy képéből a bélyegkép méretére (16 : 10, középről
    /// vágva) átméretezett önálló másolat, `.project-thumb.webp` a projekt mappájában. Ha van, a főoldal és a Fiókom kártyája
    /// ezt mutatja a főlap bélyegképe helyett; a forráskép utána törölhető.
    private func projectPictureFile(_ project: String) throws -> URL {
        let url = try folder(WorksheetPath([project])).appendingPathComponent(".project-thumb.webp")
        try rejectLink(url)
        return url
    }

    /// A projekt saját képének választható forrásai: a projekt mappájának képei (PNG, JPEG, GIF, SVG).
    package static let pictureTypes: Set<String> = ["png", "jpg", "jpeg", "gif", "svg"]

    /// Kezelési joggal: a projekt saját képének beállítása a projekt mappájának `name` nevű képéből, nil: vissza az
    /// automatikusra (a főlap bélyegképe; a másolat törlődik).
    package func setProjectPicture(_ project: String, file name: String?, user: User?, unlocks: Set<String>) throws {
        let (source, target) = try lock.withLock { () throws -> (URL?, URL) in
            let path = try WorksheetPath([project])
            let ctx = try context(path)
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            try authorize(access, user: user)
            guard access.manageable else { throw Abort(.forbidden) }
            let target = try projectPictureFile(project)
            guard let name else { return (nil, target) }
            guard Self.pictureTypes.contains((name as NSString).pathExtension.lowercased()),
                  let file = try attachments(at: worksheetURL(path), named: name, metadata: ctx.local).first else { throw Abort(.notFound) }
            return (file, target)
        }
        guard let source else {
            if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
            return
        }
        guard PreviewRaster.available else { throw Abort(.serviceUnavailable, reason: "A képkonvertáló eszköz nincs telepítve.") }
        guard PreviewRaster.thumbnail(source: source, to: target) else { throw Abort(.unprocessableEntity, reason: "A kép nem alakítható át.") }
    }

    /// A projekt saját képe (olvasási joggal), ha van.
    package func projectPicture(_ project: String, user: User?, unlocks: Set<String>) throws -> URL? {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            try authorize(accessLocked(context(WorksheetPath([project])), user: user, unlocks: unlocks), user: user)
            let file = try projectPictureFile(project)
            return files.fileExists(atPath: file.path) ? file : nil
        }
    }

    /// A projekt saját képének ideje (a kártya képcíméhez), jogellenőrzés nélkül; nil: nincs saját kép.
    package func projectPictureDate(_ project: String) -> Date? {
        projectMemo.value("picture|" + project, folders: [memoDirectory([project]), memoDirectory([project]) + "/.project-thumb.webp"]) { projectPictureDateUncached(project) }
    }

    private func projectPictureDateUncached(_ project: String) -> Date? {
        guard let file = try? projectPictureFile(project) else { return nil }
        return try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// A projekt mappájának képei, amelyekből saját kép választható (kezelési joggal; különben üres).
    package func projectPictureSources(_ project: String, user: User?, unlocks: Set<String>) -> [String] {
        lock.withLock {
            guard let path = try? WorksheetPath([project]), let ctx = try? context(path),
                  accessLocked(ctx, user: user, unlocks: unlocks).manageable,
                  let all = try? attachments(at: worksheetURL(path), named: nil, metadata: ctx.local) else { return [] }
            return all.map(\.lastPathComponent).filter { Self.pictureTypes.contains(($0 as NSString).pathExtension.lowercased()) }
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    /// A lap bélyegképének változata (a világos és a sötét változat közül a frissebb fájlidejének másodperce, 0: még
    /// egyik sincs) – a kártyák képcímében, hogy az elkészült új kép után a böngésző újra kérje (zár alatt hívandó). Csak a
    /// világos változat idejével a sötét módú oldal az áthelyezett / új lap helyettesítő (üres) képén ragadt: az elkészült
    /// sötét kép a címet nem változtatta meg.
    func thumbnailStampLocked(_ path: WorksheetPath) -> Int {
        // A bélyegkép a lap mappájában készül (`.<lap>.preview…`): a mappa ideje jelzi a változást.
        projectMemo.value("thumb|" + path.url, folders: [memoDirectory(path.parts)]) { thumbnailStampUncached(path) }
    }

    private func thumbnailStampUncached(_ path: WorksheetPath) -> Int {
        guard let url = try? worksheetURL(path) else { return 0 }
        let dates = [nil, "dark"].compactMap { mode in
            try? thumbnailFile(url, path: path, mode: mode).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
        return dates.max().map { Int($0.timeIntervalSince1970) } ?? 0
    }

    package func thumbnailStamp(_ path: WorksheetPath) -> Int {
        lock.keepingLive { thumbnailStampLocked(path) }
    }

    /// Új bélyegkép elkészülte után (időzített készítés): a szerver ezzel ébreszti a lapot mutató oldalakat (PageUpdates),
    /// hogy a kártyák az új képet kérjék.
    /// Bent van-e valaki a lapon (Collaboration: a lap szobájának résztvevői; a lap címe a kulcs). Amíg igen, a lap
    /// bélyegképe nem készül újra (a kártyákon a régi marad); a szoba kiürülésekor `flushThumbnail` készíti el. Csak a
    /// tároló zárján kívül hívható (a Collaboration a saját zárja alatt hívja a tárolót).
    package var sheetOccupied: (@Sendable (String) -> Bool)? {
        get { sheetOccupiedHandler.withLock { $0 } }
        set { sheetOccupiedHandler.withLock { $0 = newValue } }
    }
    private func occupied(_ path: WorksheetPath) -> Bool { sheetOccupied?(path.url) ?? false }

    package var thumbnailMade: (@Sendable (WorksheetPath) -> Void)? {
        get { thumbnailMadeHandler.withLock { $0 } }
        set { thumbnailMadeHandler.withLock { $0 = newValue } }
    }

    /// A lap rajzában kép nélküli .web dobozok (nincs pillanatkép, passzív kép és kézi kép): a szerveres renderelő
    /// (Server.swift) ilyenkor magától elkészíti a képet, ha a projektben engedélyezett (docs/szerver-raszter-plan.md, 5. döntés).
    private let missingWebPicturesHandler = Locked<(@Sendable (WorksheetPath, String, [String]) -> Void)?>(nil)
    package var missingWebPictures: (@Sendable (WorksheetPath, String, [String]) -> Void)? {
        get { missingWebPicturesHandler.withLock { $0 } }
        set { missingWebPicturesHandler.withLock { $0 = newValue } }
    }
    /// A projekt tulajdonosa (a hívó a nevéből keresi ki a fiókot): az automatikus szerveres kép az ő jogával készül.
    package func projectOwner(_ project: String) -> String? {
        lock.withLock {
            guard !project.isEmpty, !project.hasPrefix("."), !project.contains("/"),
                  let url = try? settingsURL(root.appendingPathComponent(project, isDirectory: true)),
                  files.fileExists(atPath: url.path) else { return nil }
            return (try? readPolicy(url))?.owner
        }
    }

    /// A lap szobája kiürült (Collaboration: az utolsó résztvevő is elhagyta a lapot): a várakozó bélyegkép most, a szünet
    /// kivárása nélkül elkészül, és a kártyák (főoldal, oldaltérkép) frissülnek.
    package func flushThumbnail(_ key: String) {
        guard pendingThumbs.withLock({ $0[key] != nil }) else { return }
        runScheduledThumbnail(key, force: true)
    }

    /// Ennyi csend (mentés nélküli idő) után készül el a szerkesztett lap bélyegképe.
    package static let thumbnailPause: TimeInterval = 30

    /// A lap mentése után (Collaboration): a bélyegkép csak akkor készül el, ha a lapon már senki nincs bent (a szoba
    /// kiürülésekor azonnal: `flushThumbnail`); ha a mentés szoba nélkül jött, `thumbnailPause` csend után. Csak a már meglévő változatok (világos / sötét) készülnek újra; a még
    /// sosem kért a lekéréskor készül. A konvertálások közös sora (PreviewRaster `slots`) korlátozza a terhelést.
    /// `urgent`: a lap képe látványosan változott (új / törölt .web pillanatkép): a bélyegkép `urgentThumbnailPause` múlva
    /// akkor is elkészül, ha valaki bent van a lapon, és a közben jövő mentések nem halasztják.
    package func scheduleThumbnail(_ path: WorksheetPath, after pause: TimeInterval = thumbnailPause, urgent: Bool = false) {
        guard PreviewRaster.available else { return }
        let wait = urgent ? min(pause, Self.urgentThumbnailPause) : pause
        let due = pendingThumbs.withLock { pending -> Date in
            var due = Date().addingTimeInterval(wait)
            if let known = pending[path.url], known.urgent { due = min(due, known.due) }
            pending[path.url] = (path, due, urgent || pending[path.url]?.urgent == true)
            return due
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + max(0, due.timeIntervalSinceNow) + 0.05) { [weak self] in self?.runScheduledThumbnail(path.url) }
    }
    package static let urgentThumbnailPause: TimeInterval = 3

    /// Az időzített bélyegkép: ha közben újabb mentés jött, a későbbi időzítés készíti (`force`: most azonnal).
    private func runScheduledThumbnail(_ key: String, force: Bool = false) {
        let job: (path: WorksheetPath, urgent: Bool)? = pendingThumbs.withLock { pending in
            guard let entry = pending[key], force || entry.due <= Date() else { return nil }
            return (entry.path, entry.urgent)
        }
        guard let (path, urgent) = job else { return }
        // Amíg valaki bent van a lapon, a kép vár (a várakozás megmarad: a szoba kiürülése készíti el) – kivéve a sürgőset.
        if !force && !urgent && occupied(path) { return }
        pendingThumbs.withLock { _ = $0.removeValue(forKey: key) }
        for mode in [nil, "dark"] as [String?] {
            guard let (file, target) = lock.withLock({ () -> (URL, URL)? in
                guard let url = try? worksheetURL(path) else { return nil }
                return (url, thumbnailFile(url, path: path, mode: mode))
            }), files.fileExists(atPath: target.path) else { continue }
            makeThumbnail(LinkThumb(href: "", target: path, sheetFile: file, thumb: target), mode: mode, links: true)
        }
        thumbnailMade?(path)
    }

    /// Közösségi előnézet (Open Graph): a lap rajza 1200 × 630-as PNG-ként (`.<lap>.social.png`), **csak belépés nélkül is
    /// olvasható (publikus) lapra** – a jogot névtelen látogatóként nézi, a kérő fiókjától függetlenül, mert a közösségi
    /// oldalak a képet belépés nélkül kérik le és teszik közzé. Újrakészül, ha a lap, a rajz vagy a szerver indulása újabb.
    /// nil: nem publikus, vagy nincs hozzá eszköz.
    package func socialImage(_ path: WorksheetPath) throws -> URL? {
        guard SocialImage.available else { return nil }
        try ensurePreview(path, user: nil)
        let (stored, target, sheet, background) = try lock.withLock { () throws -> (URL, URL, URL, String) in
            let url = try worksheetURL(path)
            let target = previewCache(url, path: path, mode: nil, ext: "png").deletingLastPathComponent()
                .appendingPathComponent("." + url.deletingPathExtension().lastPathComponent + ".social.png")
            try rejectLink(target)
            return (previewCache(url, path: path, mode: nil, ext: "svg"), target, url, try read(url).painted(mode: nil).backgroundColor)
        }
        let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        if let made = date(target), let from = date(stored), let changed = date(sheet), made > from, made > changed, made > Themes.renderEpoch { return target }
        // A tárolt rajz képei a bélyegképhez valók: ide a nagyobb kép méretéhez illők kellenek.
        let svg = try preview(path, user: nil, detail: .fitted(width: SocialImage.innerWidth, height: SocialImage.innerHeight))
        return SocialImage.render(svg: Data(svg.utf8), background: background, to: target) ? target : nil
    }

    /// A projekt létrehozásának (a projektmappa létrehozása, ennek hiányában a legrégebbi lap rögzített ideje) és utolsó
    /// szerkesztésének ideje (Projekt beállítások összesítője).
    package func projectDates(_ project: String) -> (created: Date?, edited: Date?) {
        let directory = (try? WorksheetPath([project])).flatMap { try? folder($0) }
        let created = directory.flatMap { try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate }
            ?? lock.withLock { projectPolicyLocked(project)?.worksheets?.values.compactMap(\.created).min() }
        return (created, lastEdited(project: project))
    }

    /// Olvashatja-e a felhasználó a projektet (pl. az oldaltérkép jelenlétéhez).
    /// A lapot olvashatja-e a felhasználó (meghívás a munkalapra): a projekt jelszavát nem nézi (a jelszavas projektben a
    /// címzett a megnyitáskor adja meg, ha még nem tette).
    package func sheetReadable(_ path: WorksheetPath, user: User?) -> Bool {
        lock.withLock {
            if (try? readSettings().requireLogin) != false && user == nil { return false }
            guard let ctx = try? context(path) else { return false }
            return accessLocked(ctx, user: user, unlocks: []).readable
        }
    }

    package func projectReadable(_ project: String, user: User?, unlocks: Set<String>) -> Bool {
        lock.withLock {
            if (try? readSettings().requireLogin) != false && user == nil { return false }
            guard let path = try? WorksheetPath([project]), let ctx = try? context(path) else { return false }
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            return access.readable && !access.locked
        }
    }

    /// A projekt legutóbb módosított lapjának ideje (a lapfájlok módosítási ideje; a rejtett mappák – mentett állapotok,
    /// lomtár – és fájlok kimaradnak). nil: nincs lapja.
    package func lastEdited(project: String) -> Date? {
        projectMemo.value("edited|" + project, folders: memoFolders(project)) { lastEditedUncached(project: project) }
    }

    private func lastEditedUncached(project: String) -> Date? {
        guard let path = try? WorksheetPath([project]), let directory = try? folder(path),
              let walker = files.enumerator(at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
        else { return nil }
        var latest: Date?
        for case let url as URL in walker where url.pathExtension == "thnode" {
            guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
            if latest.map({ date > $0 }) ?? true { latest = date }
        }
        return latest
    }

    /// Belépés nélkül is olvasható-e a lap (publikus projekt, jelszó nélkül, nem kötelező a belépés): a közösségi előnézet
    /// (Open Graph címkék) csak ilyenkor kerül az oldalra.
    package func publiclyReadable(_ path: WorksheetPath) -> Bool {
        lock.keepingLive {
            guard (try? readSettings().requireLogin) == false, let ctx = try? context(path) else { return false }
            return accessLocked(ctx, user: nil, unlocks: []).readable
        }
    }

    /// YouTube-doboz bélyegképe (YouTube.swift): a tárolt fájl helye a lap mappájában, és hogy megvan-e már. Csak olyan
    /// videóhoz, amelyre a lap valamelyik doboza linkel (idegen azonosítóval nem lehet a mappába letöltetni).
    package func youtubeThumbnail(_ path: WorksheetPath, id: String, size: String, user: User?, unlocks: Set<String> = []) throws -> (file: URL, exists: Bool) {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            guard YouTube.isValid(id), ["mq", "max"].contains(size) else { throw Abort(.badRequest) }
            let url = try worksheetURL(path)
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            let sheet = try read(url)
            guard sheet.nodes.contains(where: { $0.link?.kind == .url && $0.link.flatMap { YouTube.videoID($0.target) } == id }) else {
                throw Abort(.notFound)
            }
            let folder = url.deletingLastPathComponent().appendingPathComponent(".youtube", isDirectory: true)
            try rejectLink(folder)
            let file = YouTube.file(in: url.deletingLastPathComponent(), id: id, size: size)
            try rejectLink(file)
            return (file, FileManager.default.fileExists(atPath: file.path))
        }
    }

    // MARK: .web doboz pillanatképe (docs/web-elo-ablak-plan.md 5.7)

    /// A lap mappájának rejtett tára (`.tn-web/<lap>~<doboz>`): a beágyazáshoz kicsinyített másolatok; 2026-12-04-ig
    /// a pillanatképek is itt voltak (innen költöznek: `webSnapshotBase`).
    private func sheetCacheBase(_ sheet: URL, node: String) -> URL {
        sheet.deletingLastPathComponent().appendingPathComponent(".tn-web", isDirectory: true)
            .appendingPathComponent(sheet.deletingPathExtension().lastPathComponent + "~" + node)
    }
    /// A .web mappa almappája a rá mutató dobozok képeinek (docs/web-kep-ujragondolas-plan.md 3.): látható fájlok, a
    /// .web címén át kívülről is linkelhetők (`/projekt/oldal.web/_kepek/<lap>~<doboz>.webp`), az oldaltérképen törölhetők.
    static let webSnapshotFolder = "_kepek"
    /// A .web mappa helye a lemezen (a betűk tükrözéséhez, WebFonts); nil, ha nincs meg.
    package func webDirectory(project: String, reference raw: String) -> URL? {
        guard let reference = try? WebPresentationReference(raw) else { return nil }
        return lock.withLock { webFolder(reference, project: project) }
    }
    private func webFolder(_ reference: WebPresentationReference, project: String) -> URL? {
        var directory = try? webDirectory(project, in: root)
        for folder in reference.folders { directory = directory.flatMap { try? webDirectory(folder, in: $0) } }
        return directory.flatMap { try? webDirectory(reference.name + ".web", in: $0) }
    }
    /// A doboz képének közös neve (kiterjesztés nélkül): `<.web mappa>/_kepek/<lap>~<doboz>`; nil, ha a doboz nem .web
    /// linkes vagy a mappa nincs meg. A régi helyről (`.tn-web/`) az első használatkor átköltözik. A zárat a hívó tartja.
    /// A doboz képeinek fajtái: a készített kép (pillanatkép), a kézzel feltöltött tartalék (`~kezi`: akkor látszik, ha
    /// az oldal nem töltődött be, vagy nincs készített kép) és a teljes oldal képe a kép módhoz (`~teljes`, `webView: plain`).
    package enum WebPicture: String, Sendable {
        case shot = "", manual, plain
        var suffix: String { self == .manual ? "~kezi" : self == .plain ? "~teljes" : "" }
        var mark: String { self == .manual ? "m" : self == .plain ? "p" : "s" }
        /// A kép mellé tárolt elemhelyek legnagyobb száma (a kép módban minden köthető elem helye kell).
        var anchorLimit: Int { self == .plain ? 400 : 64 }
    }
    private func webSnapshotBase(_ sheet: URL, node: Idea, project: String, kind: WebPicture = .shot) -> URL? {
        guard validSlug(node.id), let reference = node.link?.webReference, let web = webFolder(reference, project: project) else { return nil }
        let base = web.appendingPathComponent(Self.webSnapshotFolder, isDirectory: true)
            .appendingPathComponent(sheet.deletingPathExtension().lastPathComponent + "~" + node.id + kind.suffix)
        if kind != .shot { return base }
        let old = sheetCacheBase(sheet, node: node.id)
        if webSnapshotImage(base) == nil, let image = webSnapshotImage(old), (try? rejectLink(base.deletingLastPathComponent())) != nil {
            try? files.createDirectory(at: base.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? files.moveItem(at: image, to: base.appendingPathExtension(image.pathExtension))) != nil {
                try? files.removeItem(at: snapshotSide(base, "json"))
                try? files.moveItem(at: old.appendingPathExtension("json"), to: snapshotSide(base, "json"))
            }
        }
        return base
    }
    /// A kép kísérőfájlja (horgonyhelyek, ideiglenes fájl): rejtett, a kép mellett (`_kepek/.<lap>~<doboz>.json`).
    private func snapshotSide(_ base: URL, _ ext: String) -> URL {
        base.deletingLastPathComponent().appendingPathComponent("." + base.lastPathComponent + "." + ext)
    }
    private static let snapshotTypes = ["webp": "image/webp", "png": "image/png"]
    private func webSnapshotImage(_ base: URL) -> URL? {
        Self.snapshotTypes.keys.sorted().map { base.appendingPathExtension($0) }.first { files.fileExists(atPath: $0.path) }
    }
    private func removeWebSnapshotFiles(_ base: URL) {
        for ext in Self.snapshotTypes.keys { try? files.removeItem(at: base.appendingPathExtension(ext)) }
        try? files.removeItem(at: snapshotSide(base, "json"))
        removeWebSnapshotParts(base)
    }
    /// A passzív kép további szeletei: `<alap>-<n>.webp|png` (n = 1…); az első szelet maga az alapkép.
    /// A további szeletek a képek mappájának rejtett `.slices` almappájában vannak (az oldaltérképen nem látszanak).
    package static let webTileSide = 4096, webTileLimit = 64, webSliceFolder = ".slices"
    private func webSnapshotPart(_ base: URL, _ part: Int) -> URL {
        part == 0 ? base : base.deletingLastPathComponent().appendingPathComponent(Self.webSliceFolder, isDirectory: true)
            .appendingPathComponent(base.lastPathComponent + "-" + String(part))
    }
    private func removeWebSnapshotParts(_ base: URL) {
        // Csak a passzív kép alapnevén (`…~teljes`): más képnél a `<doboz>-1` egy másik doboz azonosítója lehet.
        guard base.lastPathComponent.hasSuffix(WebPicture.plain.suffix) else { return }
        let folder = base.deletingLastPathComponent().appendingPathComponent(Self.webSliceFolder, isDirectory: true), prefix = base.lastPathComponent + "-"
        for entry in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where entry.hasPrefix(prefix) {
            let rest = entry.dropFirst(prefix.count).split(separator: ".", maxSplits: 1)
            if rest.count == 2, Int(rest[0]) != nil, Self.snapshotTypes[String(rest[1])] != nil { try? files.removeItem(at: folder.appendingPathComponent(entry)) }
        }
    }
    /// A lap dobozainak képei a lap új nevére (átnevezés) vagy másolatként (lapmásolat): `<régi>~<doboz>.*` → `<új>~<doboz>.*`.
    private func carryWebSnapshots(_ sheet: Worksheet, project: String, from old: String, to name: String, copy: Bool) {
        var seen = Set<String>()
        for node in sheet.nodes {
            guard let reference = node.link?.webReference, let web = webFolder(reference, project: project) else { continue }
            let images = web.appendingPathComponent(Self.webSnapshotFolder, isDirectory: true)
            guard seen.insert(images.path).inserted else { continue }
            // A képek és a passzív kép további szeletei (`.slices`).
            for folder in [images, images.appendingPathComponent(Self.webSliceFolder, isDirectory: true)] {
            for entry in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] {
                let hidden = entry.hasPrefix("."), plain = hidden ? String(entry.dropFirst()) : entry
                guard plain.hasPrefix(old + "~") else { continue }
                let to = folder.appendingPathComponent((hidden ? "." : "") + name + String(plain.dropFirst(old.count)))
                guard !files.fileExists(atPath: to.path) else { continue }
                if copy { try? files.copyItem(at: folder.appendingPathComponent(entry), to: to) }
                else { try? files.moveItem(at: folder.appendingPathComponent(entry), to: to) }
            }
            }
        }
    }

    /// Jogosultság és a doboz ellenőrzése: a lapot olvashatja (íráshoz: szerkesztheti), és a doboz .web linkes.
    private func webSnapshotLocation(_ path: WorksheetPath, node: String, user: User?, unlocks: Set<String>, writing: Bool, kind: WebPicture = .shot) throws -> URL {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        let url = try worksheetURL(path)
        let access = accessLocked(try context(path), user: user, unlocks: unlocks)
        try authorize(access, user: user)
        if writing { guard access.editable else { throw Abort(.forbidden) } }
        guard validSlug(node), let box = try read(url).nodes.first(where: { $0.id == node && $0.link?.kind == .web }),
              let base = webSnapshotBase(url, node: box, project: path.parts[0], kind: kind) else { throw Abort(.notFound) }
        try rejectLink(base.deletingLastPathComponent())
        return base
    }

    /// Pillanatkép mentése: WebP vagy PNG, mint a .web doboz: a hosszabb oldala legfeljebb 16 000, a területe legfeljebb
    /// 4096² képpont (Idea.sizeFits; Public/web-snapshot.js rasterize). Eredmény: a változat (a doboz
    /// `webSnapshot` mezőjébe kerül; a kliens menti a lappal).
    /// `kind`: `.manual` – kézzel feltöltött tartalékkép (`webManual` mező; horgonyhelye nincs); `.plain` – a teljes oldal
    /// képe (`webPlain` mező), mellette az oldal köthető elemeinek helye.
    /// Passzív kép szeletekben (`kind: .plain`): `part` 0 a fő kép – ez törli a régi szeleteket, és a kísérőbe írja a
    /// szeletek magasságát (`tiles`, az első a fő képé); a további szeletek (`part` 1…) utána jönnek. Egy szelet
    /// legfeljebb 4096 × 4096 képpont.
    package func storeWebSnapshot(_ path: WorksheetPath, node: String, image: Data, anchors: [String: [Double]], user: User?, unlocks: Set<String>, kind: WebPicture = .shot,
                                  part: Int = 0, tiles: [Int] = [], columns: [Int] = [], span: Double = 1, server: Bool = false) throws -> String {
        try lock.withLock {
            guard part == 0 || (kind == .plain && (1..<Self.webTileLimit).contains(part)) else { throw Abort(.badRequest) }
            let whole = try webSnapshotLocation(path, node: node, user: user, unlocks: unlocks, writing: true, kind: kind)
            // További szelet csak meglévő fő kép mellé, a kísérőben bejelentett helyre.
            if part > 0 {
                guard webSnapshotImage(whole) != nil, let data = try? Data(contentsOf: snapshotSide(whole, "json")),
                      let stored = try? JSONDecoder().decode(WebScreenshot.Companion.self, from: data),
                      part < (stored.tiles?.count ?? 1) * (stored.columns?.count ?? 1) else { throw Abort(.conflict) }
            }
            let base = webSnapshotPart(whole, part)
            let png = image.starts(with: [0x89, 0x50, 0x4e, 0x47])
            let webp = image.count > 12 && image[image.startIndex..<image.startIndex + 4].elementsEqual("RIFF".utf8)
            guard png || webp else { throw Abort(.unsupportedMediaType, reason: "A pillanatkép WebP vagy PNG kép lehet.") }
            try files.createDirectory(at: base.deletingLastPathComponent(), withIntermediateDirectories: true)
            let file = base.appendingPathExtension(png ? "png" : "webp")
            let draft = snapshotSide(base, "tmp-" + UUID().uuidString)
            try image.write(to: draft)
            defer { try? files.removeItem(at: draft) }
            guard let pixels = WebScreenshot.pixelSize(draft), (1...Int(Idea.webSide)).contains(pixels.width), (1...Int(Idea.webSide)).contains(pixels.height),
                  Double(pixels.width * pixels.height) <= Idea.webArea else {
                throw Abort(.unprocessableEntity, reason: "Érvénytelen pillanatkép.")
            }
            if kind == .plain {
                guard pixels.width <= Self.webTileSide, pixels.height <= Self.webTileSide else { throw Abort(.unprocessableEntity, reason: "A képszelet legfeljebb 4096 × 4096 képpont.") }
            }
            if part > 0 {
                try rejectLink(base.deletingLastPathComponent())
                try files.createDirectory(at: base.deletingLastPathComponent(), withIntermediateDirectories: true)
                for ext in Self.snapshotTypes.keys { try? files.removeItem(at: base.appendingPathExtension(ext)) }
                try files.moveItem(at: draft, to: file)
                return ""
            }
            // A szeletrács bejelentett sormagasságai és oszlopszélességei: az első a fő képé; érvénytelen rács esetén egy szelet.
            let side = { (list: [Int], first: Int) in list.count >= 1 && list[0] == first && list.allSatisfy { (1...Self.webTileSide).contains($0) } }
            let rows = tiles.isEmpty ? [pixels.height] : tiles, cols = columns.isEmpty ? [pixels.width] : columns
            let grid = kind == .plain && side(rows, pixels.height) && side(cols, pixels.width) && rows.count * cols.count > 1 && rows.count * cols.count <= Self.webTileLimit
            removeWebSnapshotFiles(base)
            try files.moveItem(at: draft, to: file)
            if kind != .manual {
                try JSONEncoder().encode(WebScreenshot.Companion(width: grid ? cols.reduce(0, +) : pixels.width, height: grid ? rows.reduce(0, +) : pixels.height,
                                                                 anchors: WebScreenshot.Companion.cleaned(anchors, limit: kind.anchorLimit),
                                                                 tiles: grid && rows.count > 1 ? rows : nil, columns: grid && cols.count > 1 ? cols : nil,
                                                                 span: kind == .plain && span.isFinite && span > 1.001 && span <= 64 ? span : nil, server: server ? true : nil))
                    .write(to: snapshotSide(base, "json"), options: .atomic)
            }
            return kind.mark + String(Int(Date().timeIntervalSince1970 * 1000))
        }
    }

    /// A pillanatkép fájlja és típusa (nincs: 404).
    package func webSnapshot(_ path: WorksheetPath, node: String, user: User?, unlocks: Set<String>, kind: WebPicture = .shot, part: Int = 0) throws -> (file: URL, type: String) {
        try lock.withLock {
            guard part == 0 || (kind == .plain && (1..<Self.webTileLimit).contains(part)) else { throw Abort(.notFound) }
            let base = webSnapshotPart(try webSnapshotLocation(path, node: node, user: user, unlocks: unlocks, writing: false, kind: kind), part)
            guard let file = webSnapshotImage(base), let type = Self.snapshotTypes[file.pathExtension] else { throw Abort(.notFound) }
            return (file, type)
        }
    }

    /// A pillanatkép horgony-helyei (a kép kísérője).
    package func webSnapshotAnchors(_ path: WorksheetPath, node: String, user: User?, unlocks: Set<String>) throws -> [String: [Double]] {
        try webSnapshotCompanion(path, node: node, user: user, unlocks: unlocks).anchors
    }
    /// A kép kísérője: a kép mérete és az elemhelyek (a kép módban ebből számol a szerkesztő).
    package func webSnapshotCompanion(_ path: WorksheetPath, node: String, user: User?, unlocks: Set<String>, kind: WebPicture = .shot) throws -> WebScreenshot.Companion {
        try lock.withLock {
            let base = try webSnapshotLocation(path, node: node, user: user, unlocks: unlocks, writing: false, kind: kind)
            // Kép nélkül 404: a szerkesztő ebből tudja, hogy a képet törölték (új készül).
            guard webSnapshotImage(base) != nil else { throw Abort(.notFound) }
            return (try? Data(contentsOf: snapshotSide(base, "json"))).flatMap { try? JSONDecoder().decode(WebScreenshot.Companion.self, from: $0) }
                ?? WebScreenshot.Companion(width: 0, height: 0)
        }
    }

    package func removeWebSnapshot(_ path: WorksheetPath, node: String, user: User?, unlocks: Set<String>, kind: WebPicture = .shot) throws {
        try lock.withLock { removeWebSnapshotFiles(try webSnapshotLocation(path, node: node, user: user, unlocks: unlocks, writing: true, kind: kind)) }
    }

    /// A lap .web dobozainak tárolt horgony-helyei a rajzolónak (export, előnézet, lapoldal): a doboz pillanatképéé (más megosztott
    /// kép nincs). Csak olyan dobozhoz, amelyre horgonyos vonal fut. A zárat a hívó tartja (`locked`),
    /// vagy kívülről hívható (`webAnchors`).
    func webAnchorsLocked(_ sheet: Worksheet, at path: WorksheetPath) -> WebAnchors {
        let anchored = Set(sheet.edges.flatMap { [$0.sourceAnchor != nil ? $0.source : nil, $0.target.anchor != nil ? $0.target.node : nil] }.compactMap { $0 })
        guard !anchored.isEmpty, let url = try? worksheetURL(path) else { return [:] }
        var result: WebAnchors = [:]
        for node in sheet.nodes where anchored.contains(node.id) {
            if node.webSnapshot != nil, let base = webSnapshotBase(url, node: node, project: path.parts[0]), let data = try? Data(contentsOf: snapshotSide(base, "json")),
               let stored = try? JSONDecoder().decode(WebScreenshot.Companion.self, from: data) {
                result[node.id] = stored.anchors
            }
        }
        return result
    }
    package func webAnchors(_ sheet: Worksheet, at path: WorksheetPath) -> WebAnchors {
        lock.withLock { webAnchorsLocked(sheet, at: path) }
    }

    /// A letöltött bélyegkép mentése (atomi írással; a mappa szükség szerint létrejön).
    package func storeYouTubeThumbnail(_ data: Data, at file: URL) throws {
        try lock.withLock {
            let folder = file.deletingLastPathComponent()
            try rejectLink(folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        }
    }

    /// Egy képdoboz képe az előnézetben: a rajzban álló címe, a fájlja és a dobozai mérete a vásznon (`width` × `height`).
    private struct Picture { let href: String, file: URL, type: String; var boxes: [(width: Double, height: Double)] }

    /// A lap látható képdobozainak képei, címenként egyszer; a közös könyvtáré is (`publicDirectory`; ha nincs megadva,
    /// kimaradnak). `area`: csak az ezt a területet érintő dobozoké.
    private func picturesLocked(_ sheet: Worksheet, url: URL, metadata: DocumentPolicy, path: WorksheetPath, area: PictureDetail.Area?) -> [Picture] {
        let common = publicDirectory.withLock { $0 }
        var result: [Picture] = [], places: [String: Int] = [:]
        for node in collapsedView(sheet).nodes where node.isImage {
            guard let source = node.file, area?.touches(node) ?? true else { continue }
            let href = escaped(pictureAddress(source, url: attachmentAddress(source, base: "/" + path.url)))
            if let known = places[href] {
                if known >= 0 { result[known].boxes.append((node.width, node.height)) }
                continue
            }
            places[href] = -1
            let located: URL? = source.isCommon ? common.flatMap { CommonLibrary.file(source, publicDirectory: $0) }
                : source.source == nil ? try? attachments(at: url, named: source.asset, metadata: metadata).first
                : source.sheet(from: path).flatMap { try? sharedFile($0, named: source.asset) }
            guard let file = located, let type = previewType(file) ?? previewType(URL(fileURLWithPath: source.filename ?? source.asset)) else { continue }
            places[href] = result.count
            result.append(Picture(href: href, file: file, type: type, boxes: [(node.width, node.height)]))
        }
        return result
    }

    /// Az előnézetbe ágyazott képdoboz-képek együttes mérete, és ezen belül egy kép legnagyobb mérete.
    static let pictureBudget = 4_500_000, pictureLimit = 1_500_000
    /// Az előnézet-dobozok képei data URI-ként (cím → adat). Minden képből a legkisebb kész méretszint (DisplayImage)
    /// megy, amely a kimeneten látszó méretét eléri (`scale`: a kimenet képpontja a vászon egységére); ha nincs ilyen, az
    /// eredeti. Ha ezek együtt nem férnek a keretbe, a képek egyenlő részt kapnak, és a nagyobbakból kisebb szint megy.
    /// A hiányzó szintek a háttérsoron készülnek, addig az eredeti megy; amelyik eredeti nem fér bele, annak a szintjei
    /// itt készülnek el, legfeljebb ~10 mp-ig (`waiting`: ami azután is hiányzik, ahhoz az előnézetet később újra kell
    /// rajzolni). Záron kívül hívandó.
    private func pictureData(_ pictures: [Picture], scale: Double) -> (data: [String: String], bytes: Int, waiting: Bool) {
        func size(_ file: URL) -> Int { (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }
        let originals = pictures.map { size($0.file) }
        let part = min(Self.pictureLimit, Self.pictureBudget / max(1, pictures.count))
        let share = originals.reduce(0, +) <= Self.pictureBudget ? Self.pictureLimit : part
        let deadline = Date().addingTimeInterval(10)
        // Képenként a választható fájlok növekvő sorrendben (a végén az eredeti), és a választott helye.
        struct Choice { let href: String; var files: [(url: URL, type: String, bytes: Int)]; var index: Int }
        var choices: [Choice] = [], waiting = false
        for (picture, original) in zip(pictures, originals) where original > 0 {
            var choice = Choice(href: picture.href, files: [(picture.file, picture.type, original)], index: 0)
            if DisplayImage.handles(picture.file) {
                var done = DisplayImage.ready(picture.file, root: root)
                if done == nil, original > share, Date() < deadline {
                    DisplayImage.prepare(picture.file, root: root)
                    done = DisplayImage.ready(picture.file, root: root)
                }
                if let done {
                    let wanted = picture.boxes.map { DisplayImage.wanted(done.info, width: $0.width * scale, height: $0.height * scale) }.max() ?? 0
                    let levels = done.info.levels.sorted().compactMap { level -> (level: Int, url: URL, type: String, bytes: Int)? in
                        let file = done.folder.appendingPathComponent("\(level).\(done.info.ext)"), bytes = size(file)
                        guard bytes > 0, let type = previewType(file) else { return nil }
                        return (level, file, type, bytes)
                    }
                    choice.files = levels.map { ($0.url, $0.type, $0.bytes) } + choice.files
                    choice.index = levels.firstIndex { $0.level >= wanted } ?? levels.count
                } else {
                    DisplayImage.enqueue(picture.file, root: root)
                    if original > share { waiting = true }
                }
            }
            choices.append(choice)
        }
        let fits = choices.reduce(0) { $0 + $1.files[$1.index].bytes } <= Self.pictureBudget
        var data: [String: String] = [:], total = 0
        for var choice in choices {
            while choice.index > 0, choice.files[choice.index].bytes > (fits ? Self.pictureLimit : part) { choice.index -= 1 }
            let file = choice.files[choice.index]
            guard file.bytes <= Self.pictureLimit, total + file.bytes <= Self.pictureBudget, let content = try? Data(contentsOf: file.url) else { continue }
            total += content.count
            data[choice.href] = "data:\(file.type);base64,\(content.base64EncodedString())"
        }
        return (data, total, waiting)
    }

    /// A `href="…"` értékek cseréje egy menetben (`images`: cím → új érték).
    private static func replacingHrefs(_ svg: String, with images: [String: String]) -> String {
        guard !images.isEmpty else { return svg }
        let marker = "href=\""
        var output = "", rest = svg[...]
        while let start = rest.range(of: marker), let end = rest[start.upperBound...].firstIndex(of: "\"") {
            output += rest[..<start.upperBound]
            let address = String(rest[start.upperBound..<end])
            output += images[address] ?? address
            rest = rest[end...]
        }
        return output + rest
    }

    /// Az előnézet (önálló SVG) többi képe data URI-ként a hivatkozásuk helyén (a képdobozoké már benne van:
    /// `pictureData`, `used` bájt); képenként legfeljebb 1,5 MB, a képdobozokkal együtt összesen 6 MB.
    private func embeddedImages(_ svg: String, used: Int, sheet: Worksheet, url: URL, metadata: DocumentPolicy, path: WorksheetPath,
                                thumbs: [LinkThumb] = [], webImages: [WebImage] = []) -> String {
        var result = svg, total = used, done = Set<String>()
        // Laplinkes előnézet-dobozok: a céllap meglévő bélyegképe (ha még nincs, a cím marad).
        var linkImages: [String: String] = [:]
        for link in thumbs {
            guard let data = try? Data(contentsOf: link.thumb), total + data.count <= 6_000_000 else { continue }
            total += data.count
            linkImages[link.href] = "data:image/webp;base64," + data.base64EncodedString()
        }
        result = PreviewRaster.replaceLinkThumbs(result, images: linkImages)
        // A .md fájldobozok GitHub-nézetének képei (StaticBoxes.swift markdownImageAddress: a .md mellett lévő kép a
        // mellékletcímen, a `name=` értékével).
        for node in sheet.nodes {
            guard let source = node.file, !source.isCommon,
                  ["md", "markdown"].contains(URL(fileURLWithPath: source.filename ?? source.asset).pathExtension.lowercased()) else { continue }
            let address = attachmentAddress(source, base: "/" + path.url)
            guard let range = address.range(of: "name=", options: .backwards) else { continue }
            let marker = "href=\"" + escaped(String(address[..<range.upperBound]))
            var rest = result[...], names: [String] = []
            while let start = rest.range(of: marker), let end = rest[start.upperBound...].firstIndex(of: "\"") {
                names.append(String(rest[start.upperBound..<end]))
                rest = rest[end...]
            }
            for encoded in names {
                let href = String(marker.dropFirst(6)) + encoded
                guard done.insert(href).inserted, let name = encoded.replacingOccurrences(of: "&amp;", with: "&").removingPercentEncoding,
                      !name.contains("/"), !name.hasPrefix(".") else { continue }
                var picture = source
                picture.asset = name
                picture.filename = nil
                let located: URL? = source.source == nil ? try? attachments(at: url, named: name, metadata: metadata).first
                    : picture.sheet(from: path).flatMap { try? sharedFile($0, named: name) }
                guard let file = located, let type = previewType(file),
                      let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 1_500_000, total + size <= 6_000_000,
                      let data = try? Data(contentsOf: file) else { continue }
                total += size
                result = result.replacingOccurrences(of: "href=\"\(href)\"", with: "href=\"data:\(type);base64,\(data.base64EncodedString())\"")
            }
        }
        // YouTube-dobozok bélyegképe: a lap mappájában tárolt kép (ha már letöltődött; különben a hivatkozás marad).
        for node in sheet.nodes where node.fillsWithPreview {
            guard node.link?.kind == .url, let id = node.link.flatMap({ YouTube.videoID($0.target) }) else { continue }
            let href = escaped(YouTube.thumbURL(base: "/" + path.url, id: id, width: node.width, height: node.height))
            let file = YouTube.file(in: url.deletingLastPathComponent(), id: id, size: YouTube.thumbSize(width: node.width, height: node.height))
            guard done.insert(href).inserted, result.contains("href=\"\(href)\""),
                  let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, total + size <= 6_000_000,
                  let data = try? Data(contentsOf: file) else { continue }
            total += size
            result = result.replacingOccurrences(of: "href=\"\(href)\"", with: "href=\"data:image/jpeg;base64,\(data.base64EncodedString())\"")
        }
        // Külső link előnézete: a szerver tárolt link-előnézetének képe (ThinkNodes LinkPreview.swift: `.link-previews/`,
        // a cím SHA-256-jával); ha még nincs letöltve, vagy kép helyett kártya, a cím marad.
        for node in sheet.nodes where node.fillsWithPreview {
            guard let link = node.link, link.kind == .url, YouTube.videoID(link.target) == nil else { continue }
            let href = escaped("/api/link-preview?url=" + encodeQuery(link.target))
            guard done.insert(href).inserted, result.contains("href=\"\(href)\"") else { continue }
            struct Stored: Decodable { let image: String? }
            let folder = root.appendingPathComponent(".link-previews", isDirectory: true)
            let key = SHA256.hash(data: Data(link.target.utf8)).map { String(format: "%02x", $0) }.joined()
            guard let stored = (try? Data(contentsOf: folder.appendingPathComponent(key + ".json"))).flatMap({ try? JSONDecoder().decode(Stored.self, from: $0) }),
                  let image = stored.image, !image.contains("/"), !image.hasPrefix(".") else { continue }
            let file = folder.appendingPathComponent(image)
            guard let type = previewType(file), let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= 1_500_000, total + size <= 6_000_000, let data = try? Data(contentsOf: file) else { continue }
            total += size
            result = result.replacingOccurrences(of: "href=\"\(href)\"", with: "href=\"data:\(type);base64,\(data.base64EncodedString())\"")
        }
        // .web dobozok képe: a kicsinyített WebP-másolat, vagy (ha nem kell / nem készíthető) az eredeti, ha elég kicsi.
        // A szeletelt passzív kép előbb szeletekre bomlik (a szeletek előtagja a záró idézőjelig tart).
        result = plainTileImages(result, sheet: sheet, url: url, path: path)
        for image in webImages {
            guard let file = image.used, let type = previewType(file),
                  let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= Self.webEmbedLimit, total + size <= 6_000_000,
                  result.contains("href=\"" + image.prefix), let data = try? Data(contentsOf: file) else { continue }
            total += size
            let value = "data:\(type);base64,\(data.base64EncodedString())"
            // A szelet címe pontos (az előtag a záró idézőjellel együtt).
            result = image.prefix.hasSuffix("\"") ? result.replacingOccurrences(of: "href=\"" + image.prefix, with: "href=\"" + value + "\"")
                : Self.replacingPrefixedHrefs(result, prefix: image.prefix, with: value)
        }
        return result
    }

    /// Minden `href="<előtag>…"` érték cseréje (a cím többi része – méret, változat – bármi lehet).
    private static func replacingPrefixedHrefs(_ svg: String, prefix: String, with value: String) -> String {
        let marker = "href=\"" + prefix
        var output = "", rest = svg[...]
        while let start = rest.range(of: marker), let end = rest[start.upperBound...].firstIndex(of: "\"") {
            output += rest[..<start.lowerBound] + "href=\"" + value
            rest = rest[end...]
        }
        return output + rest
    }

    // MARK: .web képek beágyazása a lap rajzába (server/docs/sitemap-web-preview-plan.md)

    /// Egy .web doboz képe a rajzban: a cím előtagja (escapelve, ahogy a rajzoló írja), a forrásfájl és a kicsinyített
    /// WebP-másolat (`.tn-web/<lap>~<doboz>.embed.webp`) a doboz szélességének kétszeresére.
    struct WebImage {
        let prefix: String, source: URL?, embed: URL, width: Int
        /// A forrás nagy (a rajzot fölöslegesen hízlalná), és van eszköz a kicsinyítéshez.
        let shrink: Bool
        /// A kicsinyített másolat hiányzik vagy régebbi a forrásnál (és legutóbb nem hiúsult meg).
        let needsEmbed: Bool
        /// A beágyazandó fájl: kicsinyítéskor a másolat, különben a forrás.
        let used: URL?
    }
    /// Szeletelt passzív kép (`webPlain`, több sor vagy oszlop): a szeletek helye a dobozban, ahogy a szerkesztő rácsa
    /// mutatja (Public/editor.js `renderPlain`): a tartalom a doboz szélességének `span`-szorosa, a bal felső saroktól.
    struct PlainGrid {
        let rows: [Int], columns: [Int], width: Int, span: Double
        /// A `width` × `height` méretű dobozban látszó szeletek: sorszám (sorfolytonos) és hely a doboz bal felső sarkától.
        func visible(width box: Double, height: Double) -> [(part: Int, x: Double, y: Double, width: Double, height: Double)] {
            let scale = box * span / Double(max(1, width))
            var result: [(part: Int, x: Double, y: Double, width: Double, height: Double)] = []
            var top = 0.0
            for (row, tall) in rows.enumerated() {
                guard top < height else { break }
                var left = 0.0
                for (column, wide) in columns.enumerated() {
                    guard left < box else { break }
                    result.append((row * columns.count + column, left, top, Double(wide) * scale, Double(tall) * scale))
                    left += Double(wide) * scale
                }
                top += Double(tall) * scale
            }
            return result
        }
    }

    /// A passzív kép szeletrácsa (`nil`: nincs passzív kép, vagy egyetlen szelet).
    private func plainGridLocked(_ node: Idea, url: URL, project: String) -> (grid: PlainGrid, base: URL)? {
        guard node.webView != "live", node.webPlain != nil, node.link?.kind == .web,
              let base = webSnapshotBase(url, node: node, project: project, kind: .plain),
              let data = try? Data(contentsOf: snapshotSide(base, "json")),
              let stored = try? JSONDecoder().decode(WebScreenshot.Companion.self, from: data) else { return nil }
        let rows = stored.tiles ?? [stored.height], columns = stored.columns ?? [stored.width]
        guard rows.count * columns.count > 1 else { return nil }
        return (PlainGrid(rows: rows, columns: columns, width: stored.width, span: max(1, stored.span ?? 1)), base)
    }

    /// A letöltött SVG-hez (Server.swift `export/svg`): a szeletelt passzív képek szeletekre bontva (`plainTileImages`).
    package func plainTiles(_ svg: String, sheet: Worksheet, path: WorksheetPath) -> String {
        lock.withLock {
            guard let url = try? worksheetURL(path) else { return svg }
            return plainTileImages(svg, sheet: sheet, url: url, path: path)
        }
    }

    /// A rajzban a szeletelt passzív kép egyetlen (fő szeletet mutató) `<image>` eleme helyett a látható szeletek, a
    /// doboz alakjára vágva; a címük `&part=N` (a fő szeleté `&part=0`), ezeket az `embeddedImages` cseréli adatra.
    private func plainTileImages(_ svg: String, sheet: Worksheet, url: URL, path: WorksheetPath) -> String {
        var result = svg
        for node in sheet.nodes where node.fillsWithPreview {
            guard let version = node.webPlain, let (grid, _) = plainGridLocked(node, url: url, project: path.parts[0]) else { continue }
            let href = escaped("/api/web-snapshot/" + path.url + "?id=" + encodeQuery(node.id) + "&kind=plain&v=" + version)
            guard let hit = result.range(of: "href=\"" + href + "\""), let open = result[..<hit.lowerBound].range(of: "<image ", options: .backwards),
                  let close = result[hit.upperBound...].range(of: "/>") else { continue }
            let element = String(result[open.lowerBound..<close.upperBound])
            func attribute(_ name: String) -> String? {
                guard let start = element.range(of: " " + name + "=\"") else { return nil }
                return element[start.upperBound...].split(separator: "\"", maxSplits: 1).first.map(String.init)
            }
            guard let x = attribute("x").flatMap(Double.init), let y = attribute("y").flatMap(Double.init),
                  let width = attribute("width").flatMap(Double.init), let height = attribute("height").flatMap(Double.init) else { continue }
            let clip = attribute("clip-path").map { " clip-path=\"" + $0 + "\"" } ?? ""
            let tiles = grid.visible(width: width, height: height).map { tile in
                "<image class=\"node-link-preview node-site-preview\" href=\"" + href + "&amp;part=" + String(tile.part) + "\" x=\"" + number(x + tile.x)
                    + "\" y=\"" + number(y + tile.y) + "\" width=\"" + number(max(0.01, tile.width)) + "\" height=\"" + number(max(0.01, tile.height))
                    + "\" preserveAspectRatio=\"none\"/>"
            }.joined()
            result.replaceSubrange(open.lowerBound..<close.upperBound, with: "<g" + clip + " pointer-events=\"none\">" + tiles + "</g>")
        }
        return result
    }

    /// Ekkora forrás fölött készül kicsinyített másolat; beágyazni legfeljebb `webEmbedLimit` méretű fájlt lehet.
    static let webShrinkAbove = 400_000, webEmbedLimit = 1_500_000
    static let shrinkableTypes: Set<String> = ["png", "jpg", "jpeg", "webp"]

    private func webImagesLocked(_ sheet: Worksheet, url: URL, path: WorksheetPath) -> [WebImage] {
        let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        let project = path.parts[0]
        var result: [WebImage] = []
        for node in sheet.nodes where node.fillsWithPreview && node.link?.kind == .web {
            guard result.count < 32, let reference = node.link?.webReference, validSlug(node.id) else { continue }
            let base = sheetCacheBase(url, node: node.id)
            let prefix: String, source: URL?
            if node.webView != "live", let version = node.webPlain {
                prefix = escaped("/api/web-snapshot/" + path.url + "?id=" + encodeQuery(node.id) + "&kind=plain&v=" + version)
                source = webSnapshotBase(url, node: node, project: project, kind: .plain).flatMap(webSnapshotImage)
            } else if let version = node.webSnapshot {
                // A rajzoló (Rendering.swift) ugyanígy képzi a címet: `/api/web-snapshot/<lap>?id=<doboz>&v=<változat>`.
                prefix = escaped("/api/web-snapshot/" + path.url + "?id=" + encodeQuery(node.id) + "&v=" + version)
                source = webSnapshotBase(url, node: node, project: project).flatMap(webSnapshotImage)
            } else if let version = node.webManual {
                prefix = escaped("/api/web-snapshot/" + path.url + "?id=" + encodeQuery(node.id) + "&kind=manual&v=" + version)
                source = webSnapshotBase(url, node: node, project: project, kind: .manual).flatMap(webSnapshotImage)
            } else {
                // A .web mappa saját képe (`<.web címe>_tn-preview?w=…&h=…`, WebScreenshot.find).
                prefix = escaped(reference.url(in: project) + "_tn-preview")
                var directory = try? webDirectory(project, in: root)
                for folder in reference.folders { directory = directory.flatMap { try? webDirectory(folder, in: $0) } }
                source = directory.flatMap { try? webDirectory(reference.name + ".web", in: $0) }.flatMap(webPreviewSource)
            }
            // Szeletelt passzív kép: a doboz látható szeletei külön képek (`&part=N`), mindegyik a látott méret kétszeresére.
            if node.webView != "live", let version = node.webPlain, let (grid, plainBase) = plainGridLocked(node, url: url, project: project) {
                for tile in grid.visible(width: node.width, height: node.height) where result.count < 64 {
                    let source = webSnapshotImage(webSnapshotPart(plainBase, tile.part))
                    let embed = base.appendingPathExtension("part-\(tile.part).embed.webp")
                    let wide = min(1600, max(64, Int((tile.width * 2).rounded())))
                    let size = source.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0
                    let shrink = source != nil && size > Self.webShrinkAbove / 4 && PreviewRaster.available
                        && Self.shrinkableTypes.contains(source!.pathExtension.lowercased()) && (try? rejectLink(base.deletingLastPathComponent())) != nil
                    let current = shrink && (date(embed).map { made in source.flatMap(date).map { $0 < made } ?? false } ?? false)
                    result.append(WebImage(prefix: escaped("/api/web-snapshot/" + path.url + "?id=" + encodeQuery(node.id) + "&kind=plain&v=" + version
                                                           + "&part=" + String(tile.part)) + "\"",
                                           source: source, embed: embed, width: wide, shrink: shrink, needsEmbed: shrink && !current && !thumbFailed(embed),
                                           used: shrink ? (current ? embed : (size <= Self.webEmbedLimit ? source : nil)) : source))
                }
                continue
            }
            let embed = base.appendingPathExtension("embed.webp")
            let width = min(1600, max(256, Int((node.width * 2).rounded())))
            let size = source.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0
            let shrink = source != nil && size > Self.webShrinkAbove && PreviewRaster.available
                && Self.shrinkableTypes.contains(source!.pathExtension.lowercased()) && (try? rejectLink(base.deletingLastPathComponent())) != nil
            let current = shrink && (date(embed).map { made in source.flatMap(date).map { $0 < made } ?? false } ?? false)
            let needsEmbed = shrink && !current && !thumbFailed(embed)
            result.append(WebImage(prefix: prefix, source: source, embed: embed, width: width, shrink: shrink, needsEmbed: needsEmbed,
                                   used: shrink ? (current ? embed : (size <= Self.webEmbedLimit ? source : nil)) : source))
        }
        return result
    }

    /// A .web előnézeti képének forrása (`WebScreenshot.imageFile`: a feltöltött kép, a névvel keresett, végül bármely kép),
    /// megjegyezve: a keresés (könyvtárlistázás, szükség esetén mappabejárás) csak akkor fut újra, ha a .web mappa vagy a
    /// szülőmappája (ahová a feltöltött kép kerül) megváltozott. A lapkártyák bélyegképének minden kérése így csak néhány
    /// fájlidőt kérdez le. (Mély almappában lecserélt tartalékkép a .web mappájának következő változásáig nem látszik.)
    private func webPreviewSource(_ directory: URL) -> URL? {
        let date = { (file: URL) in try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        let stamp = [date(directory.deletingLastPathComponent()), date(directory)]
        if let known = webSources.withLock({ $0[directory.path] }), known.stamp == stamp { return known.source }
        let source = WebScreenshot.imageFile(in: directory)
        webSources.withLock { $0[directory.path] = (stamp, source) }
        return source
    }
    private let webSources = Locked<[String: (stamp: [Date?], source: URL?)]>([:])

    /// A kicsinyített másolat elkészítése (a záron kívül; sikertelenségnél 10 percig nem próbálja újra).
    private func makeWebEmbed(_ image: WebImage) {
        guard let source = image.source,
              PreviewRaster.running.withLock({ $0.insert(image.embed.path).inserted }) else { return }
        defer { PreviewRaster.running.withLock { _ = $0.remove(image.embed.path) } }
        try? files.createDirectory(at: image.embed.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !PreviewRaster.shrink(source: source, to: image.embed, width: image.width) { failedThumbs.withLock { $0[image.embed.path] = Date() } }
    }

    /// Szövegfájl-objektumok tartalma (asset → szöveg) a vászon rendereléséhez; legfeljebb 200 KB fájlonként.
    /// Hangdoboznál a „szöveg” a hang hossza másodpercben (AudioDuration; az önálló SVG lejátszója mutatja).
    private func textContents(_ sheet: Worksheet, url: URL, metadata: DocumentPolicy, project: WorksheetPath? = nil,
                              commonDirectory: String? = nil) -> [String: String] {
        var result: [String: String] = [:]
        for node in sheet.nodes where node.isTextFile || node.root == "audio" {
            guard let source = node.file, result[source.textKey] == nil else { continue }
            let asset = source.asset
            // Közös könyvtár (Public/common): bárki olvashatja; a projekt fájljai a tulajdonos lap mappájából.
            let located: URL? = source.isCommon ? commonDirectory.flatMap { CommonLibrary.file(source, publicDirectory: $0) }
                : source.source == nil ? try? attachments(at: url, named: asset, metadata: metadata).first
                : project.flatMap({ source.sheet(from: $0) }).flatMap({ try? sharedFile($0, named: asset) })
            guard let file = located else { continue }
            if node.root == "audio" {
                if let seconds = AudioDuration.seconds(of: file) { result[source.textKey] = String(seconds) }
                continue
            }
            // Csak nézhető Excel-doboz: a munkalap táblázat-JSON-ként (a táblázat dobozéval azonos rajzolás).
            if node.type == "xlsx" {
                if let json = try? TableFiles.sheetJSON(file, sheet: source.sheet ?? 0) { result[source.textKey] = String(decoding: json, as: UTF8.self) }
                continue
            }
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? handle.close() }
            // A táblázat JSON-ja csak egészben olvasható; a többi szövegfájlnak elég az eleje.
            let bytes = (try? handle.read(upToCount: node.type == "table" ? TableLimits.maxBytes : 200_000)) ?? Data()
            result[source.textKey] = String(decoding: bytes, as: UTF8.self)
        }
        return result
    }

    package func fileTexts(_ path: WorksheetPath, sheet: Worksheet, user: User?, unlocks: Set<String>,
                           commonDirectory: String? = nil) throws -> [String: String] {
        try lock.withLock {
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            return textContents(sheet, url: try worksheetURL(path), metadata: ctx.local, project: path, commonDirectory: commonDirectory)
        }
    }

    package func pageExists(_ path: WorksheetPath) -> Bool {
        lock.withLock {
            guard let url = try? worksheetURL(path) else { return false }
            return files.fileExists(atPath: url.path)
        }
    }

    package func load(_ path: WorksheetPath, user: User?, unlocks: Set<String> = []) throws -> Worksheet {
        // A fájl olvasása és értelmezése a közös zár előtt (ha még nincs a gyorsítótárban): a zár alatt csak a jog és
        // a kész lap átadása marad.
        if let url = lock.keepingLive({ try? worksheetURL(path) }) { warm(url) }
        return try lock.keepingLive {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            return try reconcile(context: ctx, url: worksheetURL(path), path: path)
        }
    }

    /// `deferred`: a lap nem íródik ki azonnal (élő lap a memóriában; a hívó a különbséget a naplóba fűzi: `appendJournal`,
    /// vagy teljes írást kér: `flushLive`). Csak a közös szerkesztés nyitott szobájából (Collaboration.updateLocked),
    /// a lap saját (szoba-) zárja alatt hívva. Ilyenkor a mentés nehéz, tisztán számító része – a példányok egyeztetése és
    /// a lap ellenőrzése – a tároló zárja NÉLKÜL fut: a közös zár alatt előtte csak a jog és a sorszám ellenőrzése, utána
    /// a rögzítés történik, így egy nagy lap mentése nem tartja fel a többi lap kéréseit. Ha a két rész között a lap
    /// megváltozott (a szobát megkerülő írás), a kérés 412-t kap.
    /// `touched`: a hívó tudja, hogy a beküldött lap a mostanihoz képest legfeljebb ezekben az objektumokban változott
    /// (különbségként feltöltött mentés) – az objektumonkénti ellenőrzés és az összevetés csak rajtuk (és a szerver által
    /// kezelt dobozokon: példány, fájl, link) fut. `diff`: a mentett lap különbsége a mentés előttihez képest.
    package func update(_ path: WorksheetPath, worksheet: Worksheet, user: User?, restoring: Bool = false, unlocks: Set<String> = [],
                deferred: Bool = false, touched: ChangedObjects? = nil, diff: ((WorksheetPatch) -> Void)? = nil,
                checkSelection: (Worksheet) throws -> Void = { _ in }) throws -> Worksheet {
        var released: [ReleasedSheet] = []
        func checkLinks() throws {
            for node in worksheet.nodes {
                if let link = node.link, !link.isValid || (link.worksheetLink != nil && link.worksheetLink?.destination(from: path) == nil) {
                    throw Abort(.unprocessableEntity, reason: "Érvénytelen link. Adj meg egy munkalapútvonalat, .web mappát vagy HTTP(S) webcímet.")
                }
            }
        }
        /// A beküldött lap mentésre kész alakja (tisztán számító; a tároló állapotához nem nyúl).
        func normalized(_ current: Worksheet, scope: inout ChangedObjects?) throws -> Worksheet {
            var updated = worksheet
            if current.appearance != nil && updated.appearance == nil { throw Abort(.unprocessableEntity) }
            // A szerkesztő még a közben törölt témát küldheti: mentéskor is az alaptémára vált (Theme.swift repairAppearance).
            updated.repairAppearance()
            updated.creator = current.creator
            updated.revision = current.revision + 1
            updated.resetRevision = restoring ? updated.revision : current.resetRevision
            // Példányok: a megváltozott tag közös mezői a csoport többi tagjára (docs/instance-plan.md).
            try updated.syncInstances(from: current)
            // Amit a szerver kezel vagy betöltéskor kiegészít (példányok egyeztetése; fájl- és linkdobozok feloldott
            // mezői: `resolvedFileNames`), az a felsoroltakon túl is eltérhet a tárolt laptól: ezek is ellenőrizendők.
            if scope != nil {
                for node in updated.nodes where node.instance != nil || node.file != nil || node.link != nil { scope?.nodes.insert(node.id) }
            }
            try updated.validate(changedOnly: scope)
            updated.schemaVersion = Worksheet.currentSchema
            return updated
        }
        var prepared: (base: Worksheet, updated: Worksheet)?
        var change: WorksheetPatch?
        // Érint-e a mentés fájlt vagy .web képet (átnevezés, lomtárból visszahozott fájl, törlendő pillanatkép).
        var fileWork = true
        var trace = SaveTrace()
        defer { if deferred { trace.report("tároló " + path.url) } }
        if deferred && !restoring {
            let current = try lock.keepingLive { () throws -> Worksheet in
                if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
                let ctx = try context(path)
                let current = try read(worksheetURL(path))
                guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
                guard worksheet.revision == current.revision else {
                    throw Abort(.preconditionFailed, reason: "A munkalapot közben más módosította. A helyi változtatásaid megmaradtak.")
                }
                return current
            }
            trace.mark("zár alatt: jog, sorszám")
            // Innen a tároló zárja nélkül (a lap zárja a hívónál): foglalások, linkek, példányok, ellenőrzés, összevetés.
            try checkSelection(current)
            try checkLinks()
            trace.mark("foglalások, linkek")
            var scope = touched
            let updated = try normalized(current, scope: &scope)
            trace.mark("példányok, ellenőrzés")
            if let scope {
                change = WorksheetPatch.between(current, updated, among: scope)
                trace.mark("összevetés")
                if let change {
                    func bound(_ node: Idea) -> Bool { node.file != nil || node.webSnapshot != nil || node.webManual != nil || node.webPlain != nil }
                    let ids = change.touchedNodes
                    fileWork = change.nodes.contains(where: bound) || (!ids.isEmpty && current.nodes.contains { ids.contains($0.id) && bound($0) })
                }
                if auditScopedSaves {
                    let full = WorksheetPatch.between(current, updated)
                    if full != change || (try? updated.validate()) == nil { scopedMismatches.withLock { $0 += 1 } }
                }
            }
            prepared = (current, updated)
        }
        let result = try lock.run(keepingLive: deferred) { () throws -> Worksheet in
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            var next = ctx
            let current = try read(worksheetURL(path))
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            guard worksheet.revision == current.revision else {
                throw Abort(.preconditionFailed, reason: "A munkalapot közben más módosította. A helyi változtatásaid megmaradtak.")
            }
            var updated: Worksheet
            if let prepared {
                updated = prepared.updated
                if !fileWork {
                    // Fájlt és .web képet nem érintő mentés (a szokásos eset): a zár alatt csak a rögzítés marad.
                    let url = try worksheetURL(path)
                    if !holdLive(updated, at: url) { try write(updated, to: url) }
                    return updated
                }
                released += restoreArchivedShared(worksheet, previous: current, at: path, user: user, unlocks: unlocks)
            } else {
                try checkSelection(current)
                try checkLinks()
                released += restoreArchivedShared(worksheet, previous: current, at: path, user: user, unlocks: unlocks)
                var whole: ChangedObjects?
                updated = try normalized(current, scope: &whole)
            }
            let url = try worksheetURL(path)
            let directory = ctx.directory
            var metadata = ctx.local
            var media = metadata.mediaFiles ?? [:]
            var archived = metadata.archivedFiles ?? [:]
            func sourceOf(_ ref: String) throws -> URL? {
                try attachments(at: url, named: ref, metadata: metadata).first
            }
            let previous = Dictionary(uniqueKeysWithValues: current.nodes.map { ($0.id, $0) })
            let currentRefs = Set(current.nodes.compactMap { $0.file?.source == nil ? $0.file?.asset : nil })
            var renames: [String: String] = [:]
            for index in updated.nodes.indices {
                let node = updated.nodes[index]
                guard let file = node.file, file.source == nil else { continue }
                let old = previous[node.id]
                let ref = file.asset
                guard let filename = file.filename, filename != old?.file?.filename else { continue }
                let source = try sourceOf(ref)
                guard let source else {
                    if archived[ref] == nil { throw Abort(.notFound, reason: "A fájl nem található.") }
                    continue
                }
                let ext = source.pathExtension
                let name = node.isImage ? filename + (ext.isEmpty ? "" : "." + ext) : filename
                guard (name as NSString).pathExtension == ext else {
                    throw Abort(.unprocessableEntity, reason: "A fájl kiterjesztése nem változtatható meg.")
                }
                if let prior = renames.updateValue(name, forKey: ref), prior != name {
                    throw Abort(.unprocessableEntity, reason: "Egy fájlhoz csak egy név tartozhat.")
                }
                updated.nodes[index].file?.asset = ref
            }
            let nextRefs = Set(updated.nodes.compactMap { $0.file?.source == nil ? $0.file?.asset : nil })
            var moved: [(from: URL, to: URL)] = []
            func move(_ source: URL, _ destination: URL) throws {
                try files.moveItem(at: source, to: destination)
                moved.append((source, destination))
            }
            var restoredFromTrash: [URL] = []
            do {
                for ref in nextRefs.subtracting(currentRefs).sorted() {
                    guard let archivedName = archived[ref] else { continue }
                    let source = try projectTrashPath(archivedName, project: ctx.project, createParents: false)
                    let name = media[ref] ?? ref
                    let destination = try unusedAttachment(name, in: directory, metadata: nil)
                    try move(source, destination)
                    restoredFromTrash.append(source)
                    archived.removeValue(forKey: ref)
                }
                for (ref, name) in renames.sorted(by: { $0.key < $1.key }) {
                    guard let source = try sourceOf(ref), source.lastPathComponent != name else { continue }
                    let destination = directory.appendingPathComponent(name)
                    let caseOnly = source.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
                    if caseOnly, files.fileExists(atPath: destination.path),
                       try !files.contentsOfDirectory(atPath: directory.path).contains(name) {
                        let intermediate = directory.appendingPathComponent(".rename-" + UUID().uuidString)
                        try move(source, intermediate)
                        try move(intermediate, destination)
                    } else {
                        _ = try unusedAttachment(name, in: directory, metadata: metadata, status: .unprocessableEntity)
                        try move(source, destination)
                    }
                    media[ref] = name
                    // A publikus jog a fájl új nevével marad érvényben.
                    if var names = metadata.publicFiles, let index = names.firstIndex(of: source.lastPathComponent) {
                        names[index] = name
                        metadata.publicFiles = names.sorted()
                        next.rules[directory] = metadata
                    }
                }
                for index in updated.nodes.indices {
                    let node = updated.nodes[index]
                    guard node.file?.source == nil, let ref = node.file?.asset, let name = renames[ref] else { continue }
                    updated.nodes[index].file?.filename = node.isImage ? (name as NSString).deletingPathExtension : name
                }
                // A doboz törlése a fájlt nem viszi lomtárba: a fájl a mappában marad, a
                // lomtárba tétel külön, kifejezett művelet (trashTarget).
                if media != (metadata.mediaFiles ?? [:]) || archived != (metadata.archivedFiles ?? [:]) {
                    metadata.mediaFiles = media.isEmpty ? nil : media
                    metadata.archivedFiles = archived.isEmpty ? nil : archived
                    next.rules[directory] = metadata
                }
                if prepared == nil { try updated.validate() }
                else if !renames.isEmpty {
                    // Átnevezett fájl: a név a rá hivatkozó többi dobozban is megváltozott – teljes ellenőrzés és összevetés.
                    try updated.validate()
                    change = nil
                }
                try persist(next, previous: ctx)
                if deferred && !restoring && holdLive(updated, at: url) {
                    // Az élő lap a memóriában érvényes; a lemezre a napló sora, majd a teljes írás viszi.
                } else {
                    do { try write(updated, to: url) }
                    catch { try persist(ctx, previous: next); throw error }
                }
                // .web pillanatképek takarítása: a törölt doboz és a kikerült `webSnapshot` mező képe törlődik.
                let kept = Set(updated.nodes.filter { $0.webSnapshot != nil }.map(\.id))
                for node in current.nodes where node.webSnapshot != nil && !kept.contains(node.id) {
                    if let base = webSnapshotBase(url, node: node, project: path.parts[0]) { removeWebSnapshotFiles(base) }
                    try? files.removeItem(at: sheetCacheBase(url, node: node.id).appendingPathExtension("embed.webp"))
                }
                for (kind, field) in [(WebPicture.manual, \Idea.webManual), (.plain, \Idea.webPlain)] {
                    let still = Set(updated.nodes.filter { $0[keyPath: field] != nil }.map(\.id))
                    for node in current.nodes where node[keyPath: field] != nil && !still.contains(node.id) {
                        if let base = webSnapshotBase(url, node: node, project: path.parts[0], kind: kind) { removeWebSnapshotFiles(base) }
                        try? files.removeItem(at: sheetCacheBase(url, node: node.id).appendingPathExtension("embed.webp"))
                    }
                }
            } catch {
                for move in moved.reversed() { try files.moveItem(at: move.to, to: move.from) }
                throw error
            }
            for source in restoredFromTrash { released += takeReleasedNote(source) }
            return updated
        }
        trace.mark("zár alatt: rögzítés")
        noteSheetSaved(path, result)
        announceReleased(released, user: user, unlocks: unlocks)
        if let diff, let prepared { diff(change ?? WorksheetPatch.between(prepared.base, result)) }
        return result
    }

    /// Tesztekhez: a szűkített (csak az érintett objektumokra futó) mentésnél a teljes összevetés és ellenőrzés is lefut;
    /// ha más eredményt adna, a számláló nő.
    package var auditScopedSaves = false
    package let scopedMismatches = Locked(0)

    /// A „password” művelet hash-ét a hívó a zárakon kívül számolja ki (`passwordHash(for:)`).
    package static func passwordHash(for operation: DocumentAction) throws -> String? {
        guard operation.action == "password" else { return nil }
        let password = operation.value ?? ""
        guard password.utf8.count <= 72 else { throw Abort(.badRequest) }
        return password.isEmpty ? nil : try Bcrypt.hash(password)
    }

    package func manage(_ path: WorksheetPath, operation: DocumentAction, user: User, unlocks: Set<String>, passwordHash: String? = nil) throws -> WorksheetPath? {
        var moved: (TrackProject, String, String)?
        let result = try manageLocked(path, operation: operation, user: user, unlocks: unlocks, passwordHash: passwordHash, moved: &moved)
        announceMove(moved)
        return result
    }

    private func manageLocked(_ path: WorksheetPath, operation: DocumentAction, user: User, unlocks: Set<String>, passwordHash: String?,
                              moved: inout (TrackProject, String, String)?) throws -> WorksheetPath? {
        try lock.withLock {
            let ctx = try context(path)
            let rights = accessLocked(ctx, user: user, unlocks: unlocks)
            guard rights.manageable else { throw Abort(.forbidden) }
            guard ["sheet", "project"].contains(operation.scope) else { throw Abort(.badRequest) }
            var next = ctx
            var page = ctx.page
            switch operation.action {
            case "hide": page.hidden.toggle()
            case "pin":
                guard operation.scope == "project", path.parts.count == 1 else { throw Abort(.badRequest, reason: "Csak a projekt rögzíthető a főoldalon.") }
                // A főoldali rögzítés mindenkinek látszik: csak a projekt létrehozója és az admin rögzíthet (döntés: 2026-12-06).
                guard rights.invitable else { throw Abort(.forbidden, reason: "A projektet csak a létrehozója és az admin rögzítheti a főoldalon.") }
                next.rules[ctx.project]?.pinned = ctx.rules[ctx.project]?.pinned == true ? nil : true
            case "raster":
                // Szerveres .web-raszterezés a projektben: a szerveren JavaScript fut, ezért csak az Admin engedélyezheti
                // (döntés: 2026-12-09).
                guard operation.scope == "project", path.parts.count == 1 else { throw Abort(.badRequest) }
                guard user.role == .admin else { throw Abort(.forbidden, reason: "A szerveres raszterezést csak az Admin engedélyezheti.") }
                next.rules[ctx.project]?.serverRaster = ctx.rules[ctx.project]?.serverRaster == true ? nil : true
            case "scripts":
                // Mit tehetnek a projekt .web oldalai (`WebPermission` nevek vesszővel; üres: semmit): csak az Admin engedélyezheti.
                guard operation.scope == "project", path.parts.count == 1 else { throw Abort(.badRequest) }
                guard user.role == .admin else { throw Abort(.forbidden, reason: "A JavaScript használatát csak az Admin engedélyezheti.") }
                guard let names = operation.value?.split(separator: ",").map(String.init),
                      names.allSatisfy({ WebPermission(rawValue: $0) != nil }) else { throw Abort(.badRequest) }
                next.rules[ctx.project]?.webPermissions = WebPermission.parse(names)
            case "ai":
                // Külső AI (MCP) hozzáférése a projekthez: a projekt létrehozója és az admin kapcsolja (döntés 2026-12-10).
                guard operation.scope == "project", path.parts.count == 1 else { throw Abort(.badRequest) }
                guard rights.invitable else { throw Abort(.forbidden, reason: "Az AI-hozzáférést csak a projekt létrehozója és az admin kapcsolhatja.") }
                next.rules[ctx.project]?.mcpOff = ctx.rules[ctx.project]?.mcpOff == true ? nil : true
            case "freeze" where operation.scope == "project" && path.parts.count == 1:
                // A projekt zárolása: az egész projekt (minden mappa, minden lap).
                next.rules[ctx.project]?.frozen = ctx.rules[ctx.project]?.frozen == true ? nil : true
            case "freeze":
                // Laponként (egy mappában több lap lehet); a régi, mappaszintű zárolást a feloldás is törli.
                if ctx.local.frozen == true || page.frozen == true {
                    if ctx.directory != ctx.project { next.rules[ctx.directory]?.frozen = nil }
                    page.frozen = nil
                } else { page.frozen = true }
            case "password":
                guard path.parts.count == 1 else {
                    throw Abort(.badRequest, reason: "Jelszót csak a projekt kaphat; az allapok a projekt jelszavát használják.")
                }
                let password = operation.value ?? ""
                guard password.utf8.count <= 72 else { throw Abort(.badRequest) }
                // Előre számolt hash hiányában (pl. tesztekből hívva) itt számolódik ki.
                next.rules[ctx.directory]?.passwordHash = password.isEmpty ? nil : try passwordHash ?? Bcrypt.hash(password)
            case "mode" where path.parts.count == 1:
                guard let mode = operation.value, ["public", "internal"].contains(mode) else { throw Abort(.badRequest) }
                next.rules[ctx.directory]?.guestReadable = mode == "public"
            case "grant", "revoke":
                guard path.parts.count == 1, let name = operation.value else { throw Abort(.badRequest) }
                // Meghívni csak a saját (általa létrehozott) projektbe lehet; az admin bármelyikbe. A meghívott fiók
                // szerepköre nem változik: szerkesztő szerepkört csak admin adhat (adminoldal), ezért csak ilyen fiók hívható meg.
                guard rights.invitable else {
                    throw Abort(.forbidden, reason: "Szerkesztőt csak a projekt létrehozója vagy adminisztrátor adhat hozzá és távolíthat el.")
                }
                var editors = Set(ctx.local.editors ?? [])
                if operation.action == "grant" {
                    guard try readUsers().contains(where: { $0.name == name && $0.role == .editor }) else {
                        throw Abort(.badRequest, reason: "A projekthez szerkesztő szerepkörű fiókot adhatsz hozzá.")
                    }
                    if name != ctx.local.owner { editors.insert(name) }
                } else { editors.remove(name) }
                next.rules[ctx.project]?.editors = editors.sorted()
            case "main":
                // A lap legyen a mappája főlapja (a projekt beállításában).
                let name = try sheetName(path)
                var mains = next.rules[ctx.project]?.mainSheets ?? [:]
                mains[path.parts.dropFirst().joined(separator: "/")] = name
                next.rules[ctx.project]?.mainSheets = mains
                next.setPage(page)
                try persist(next, previous: ctx)
                return try WorksheetPath(folder: path.parts, sheet: name, main: true)
            case "move":
                guard operation.scope == "sheet" else { throw Abort(.badRequest) }
                let old = try sheetName(path)
                let target = try relocateSheet(path, ctx, to: operation.value ?? "", user: user, unlocks: unlocks)
                if let sheet = target.sheet {
                    moved = (TrackProject(key: path.parts[0], directory: ctx.project), Self.logPath(path.parts, sheet: old), Self.logPath(target.parts, sheet: sheet))
                }
                return target
            case "copy":
                guard operation.scope == "sheet" else { throw Abort(.badRequest) }
                return try copySheet(path, ctx, to: operation.value ?? "", user: user, unlocks: unlocks)
            case "rename", "delete":
                // Átnevezés: a megadott név a megjelenített név, a fizikai név annak ASCII alakja (WorksheetPath.slug).
                let name = operation.action == "rename" ? Self.displayName(operation.value ?? "") : nil
                if let name, WorksheetPath.slug(name).isEmpty { throw Abort(.badRequest, reason: "A névben nincs betű vagy számjegy.") }
                // A projektkártya (főoldal) a projektmappát nevezi át / teszi lomtárba; minden más a lapfájlt.
                if operation.scope == "project" && path.parts.count == 1 && path.isMain { return try moveProject(path, ctx, name: name) }
                let old = try sheetName(path)
                let target = try moveSheet(path, ctx, name: name)
                if let target, let sheet = target.sheet {
                    moved = (TrackProject(key: path.parts[0], directory: ctx.project), Self.logPath(path.parts, sheet: old), Self.logPath(target.parts, sheet: sheet))
                }
                return target
            default: throw Abort(.badRequest)
            }
            next.setPage(page)
            try persist(next, previous: ctx)
            return path
        }
    }

    /// A projektmappa átnevezése (`name`: a megjelenített név; a mappa fizikai neve az ASCII alakja) vagy a gyökér
    /// lomtárába tétele (nil).
    private func moveProject(_ path: WorksheetPath, _ ctx: Context, name: String?) throws -> WorksheetPath? {
        let source = ctx.project
        let destination: URL
        let renamed = try name.map { try WorksheetPath([WorksheetPath.slug($0)]) }
        if let renamed, let name {
            if renamed.url == path.folderURL { try writeFolderTitle(source, name); return renamed }
            destination = try folder(renamed)
            let caseOnly = renamed.name.caseInsensitiveCompare(path.parts[0]) == .orderedSame
            guard caseOnly || !files.fileExists(atPath: destination.path) else { throw Abort(.conflict, reason: "Már van ilyen nevű projekt: " + renamed.name) }
            if caseOnly {
                let intermediate = root.appendingPathComponent(".rename-" + UUID().uuidString)
                try files.moveItem(at: source, to: intermediate)
                try files.moveItem(at: intermediate, to: destination)
            } else {
                try files.moveItem(at: source, to: destination)
            }
            try? writeFolderTitle(destination, name)
            renameMentionedProject(from: path.parts[0], to: renamed.name)
            return renamed
        } else {
            let trash = root.appendingPathComponent(".trash")
            try rejectLink(trash)
            try files.createDirectory(at: trash, withIntermediateDirectories: true)
            destination = trash.appendingPathComponent(UUID().uuidString + "-" + source.lastPathComponent)
        }
        try files.moveItem(at: source, to: destination)
        return renamed
    }

    /// A lap kísérő fájljai a mappájában (a mappához viszonyított útvonal): mentett állapotok, előnézet.
    private func sheetCompanions(_ sheet: String) -> [String] {
        [".version/" + sheet]
            + [".preview.svg", ".preview-dark.svg", ".preview.thumb.webp", ".preview-dark.thumb.webp"].map { "." + sheet + $0 }
    }

    /// Egy lap átnevezése (`name`; a mappa neve nem változik) vagy lomtárba tétele (nil) a kísérő fájljaival együtt.
    /// A laponkénti beállítás és a főlap-jelölés az új névvel megy tovább; törlésnél a főlap-jelölés megszűnik.
    private func moveSheet(_ path: WorksheetPath, _ ctx: Context, name displayName: String?) throws -> WorksheetPath? {
        // A fizikai név a megjelenített név ASCII alakja; a lap címe a megjelenített név lesz (a végén).
        let name = displayName.map(WorksheetPath.slug)
        let file = try worksheetURL(path)
        guard files.fileExists(atPath: file.path) else { throw Abort(.notFound) }
        let directory = ctx.directory
        let old = file.deletingPathExtension().lastPathComponent
        let folderKey = path.parts.dropFirst().joined(separator: "/")
        var settings = ctx.rules[ctx.project]!
        var pages = settings.worksheets ?? [:]
        let page = pages.removeValue(forKey: ctx.key)
        var mains = settings.mainSheets ?? [:]
        let explicitMain = mains[folderKey] == old
        var moves: [(from: URL, to: URL)] = []
        func move(_ from: URL, _ to: URL) throws {
            try rejectLink(from)
            try rejectLink(to)
            try files.moveItem(at: from, to: to)
            moves.append((from, to))
        }
        var renamed: WorksheetPath?
        do {
            if let name {
                renamed = try WorksheetPath(folder: path.parts, sheet: name, main: false)
                if name == old { try retitleSheet(file, displayName ?? name); return path }
                let target = directory.appendingPathComponent(name + ".thnode")
                let caseOnly = name.caseInsensitiveCompare(old) == .orderedSame
                guard caseOnly || (!files.fileExists(atPath: target.path) && !files.fileExists(atPath: directory.appendingPathComponent(name).path))
                else { throw Abort(.conflict, reason: "Ilyen nevű munkalap vagy mappa már van ebben a mappában.") }
                if caseOnly {
                    let intermediate = directory.appendingPathComponent(".rename-" + UUID().uuidString)
                    try move(file, intermediate)
                    try move(intermediate, target)
                } else {
                    try move(file, target)
                }
                for (from, to) in zip(sheetCompanions(old), sheetCompanions(name)) {
                    let source = directory.appendingPathComponent(from)
                    let destination = directory.appendingPathComponent(to)
                    guard files.fileExists(atPath: source.path), caseOnly || !files.fileExists(atPath: destination.path) else { continue }
                    if caseOnly {
                        let intermediate = directory.appendingPathComponent(".rename-" + UUID().uuidString)
                        try move(source, intermediate)
                        try move(intermediate, destination)
                    } else { try move(source, destination) }
                }
                // A .web dobozok képei (a .web mappák `_kepek` almappájában) az új lapnévre.
                if let sheet = try? read(target) { carryWebSnapshots(sheet, project: path.parts[0], from: old, to: name, copy: false) }
                if let page { pages[(folderKey.isEmpty ? "" : folderKey + "/") + name + ".thnode"] = page }
                if explicitMain { mains[folderKey] = name }
            } else {
                let trashed = try trashDestination(file, in: ctx)
                try move(file, trashed)
                // A kísérő fájlok a lomtárban a lapfájl mellé kerülnek; visszaállításkor vele jönnek (restoreTrash).
                for companion in sheetCompanions(old) {
                    let source = directory.appendingPathComponent(companion)
                    let destination = trashed.deletingLastPathComponent().appendingPathComponent(companion)
                    guard files.fileExists(atPath: source.path), !files.fileExists(atPath: destination.path) else { continue }
                    try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try move(source, destination)
                }
                // A főlap-jelölés és a laponkénti beállítások a lap mellé (visszaállításkor visszakerülnek: restoreTrash).
                let info = TrashedSheetInfo(main: explicitMain ? true : nil, page: page)
                if info.main != nil || info.page != nil {
                    let note = trashed.deletingLastPathComponent().appendingPathComponent("." + old + ".trash.json")
                    if (try? rejectLink(note)) != nil { try? JSONEncoder().encode(info).write(to: note, options: .atomic) }
                }
                if explicitMain { mains.removeValue(forKey: folderKey) }
            }
            settings.worksheets = pages.isEmpty ? nil : pages
            settings.mainSheets = mains.isEmpty ? nil : mains
            try write(settings, to: settingsURL(ctx.project))
        } catch {
            for item in moves.reversed() { try? files.moveItem(at: item.to, to: item.from) }
            throw error
        }
        guard let name else { return nil }
        try? retitleSheet(directory.appendingPathComponent(name + ".thnode"), displayName ?? name)
        return (try? namedSheetLocked(path.parts, name)) ?? renamed
    }

    /// Lap áthelyezése a projekt egy másik mappájába (`target`: a mappa útvonala a projekttel, `/`-rel; az oldaltérkép
    /// áthúzása és a kártya „Áthelyezés…” menüpontja). A lap a kísérő fájljaival (mentett állapotok, előnézetek, a
    /// .web dobozok pillanatképei) és a laponkénti beállításaival költözik; foglalt névnél sorszámot kap (`nev-2`).
    /// A lap saját mappás fájljai a régi mappában maradnak: a dobozaik onnan hivatkoznak rájuk (`source`), a relatív
    /// laplinkjei az új helyről mutatnak ugyanoda. A régi cím az újra irányít (átnevezési napló). A célmappa főlapja nem
    /// változik: az áthelyezett főlap elveszti a főlap jellegét (lap nélküli célmappában egyetlen lapként főlap lesz). A régi
    /// mappa főlapja ilyenkor a következő legrégebbi lap; ha nem marad lapja, a mappa címe az oldaltérképe (Fájlok a
    /// szokott olvasási szabállyal), szerkesztő ott nem nyílik; a lap nélküli projekt a főoldalon mappakártya.
    private func relocateSheet(_ path: WorksheetPath, _ ctx: Context, to raw: String, user: User, unlocks: Set<String>) throws -> WorksheetPath {
        let target = try sheetTargetFolder(path, raw, verb: "helyezhető át")
        guard target.parts != path.parts else { return path }
        let targetDirectory = try folder(target)
        _ = try folderContextLocked(target, user: user, unlocks: unlocks, manage: true)
        let old = try sheetName(path)
        let file = try worksheetURL(path)
        guard files.fileExists(atPath: file.path) else { throw Abort(.notFound) }
        let (taken, valid) = try takenNamesLocked(.sheet, in: target.parts, current: nil)
        let name = try freeName(old, taken: taken, valid: valid)
        let sourceKey = path.parts.dropFirst().joined(separator: "/"), targetKey = target.parts.dropFirst().joined(separator: "/")
        var settings = ctx.rules[ctx.project]!
        var pages = settings.worksheets ?? [:]
        var mains = settings.mainSheets ?? [:]
        // A célmappa főlapja maradjon az, ami volt (a főlap a legrégebbi lap: az érkező lehet régebbi nála).
        if let main = mainSheetLocked(target.parts), mains[targetKey] != main { mains[targetKey] = main }
        if mains[sourceKey] == old { mains.removeValue(forKey: sourceKey) }
        if let page = pages.removeValue(forKey: ctx.key) { pages[(targetKey.isEmpty ? "" : targetKey + "/") + name + ".thnode"] = page }
        var moves: [(from: URL, to: URL)] = []
        func move(_ from: URL, _ to: URL) throws {
            try rejectLink(from)
            try rejectLink(to)
            try files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: from, to: to)
            moves.append((from, to))
        }
        let destination = targetDirectory.appendingPathComponent(name + ".thnode")
        do {
            try move(file, destination)
            var companions = Array(zip(sheetCompanions(old), sheetCompanions(name)))
            companions.append(("." + old + ".social.png", "." + name + ".social.png"))
            let snapshots = ctx.directory.appendingPathComponent(".tn-web", isDirectory: true)
            for entry in (try? files.contentsOfDirectory(atPath: snapshots.path)) ?? [] where entry.hasPrefix(old + "~") {
                companions.append((".tn-web/" + entry, ".tn-web/" + name + entry.dropFirst(old.count)))
            }
            for (from, to) in companions {
                let source = ctx.directory.appendingPathComponent(from), moved = targetDirectory.appendingPathComponent(to)
                guard files.fileExists(atPath: source.path), !files.fileExists(atPath: moved.path) else { continue }
                try move(source, moved)
            }
            // A lap tartalma: a saját mappás fájlok a régi mappából, a relatív laplinkek az új helyről.
            var sheet = try read(destination)
            if name != old { carryWebSnapshots(sheet, project: path.parts[0], from: old, to: name, copy: false) }
            rebase(&sheet, from: path, old, to: target, name)
            sheet.revision += 1
            try write(sheet, to: destination)
            settings.worksheets = pages.isEmpty ? nil : pages
            settings.mainSheets = mains.isEmpty ? nil : mains
            try write(settings, to: settingsURL(ctx.project))
        } catch {
            for item in moves.reversed() { try? files.moveItem(at: item.to, to: item.from) }
            throw error
        }
        return try namedSheetLocked(target.parts, name)
    }

    /// Áthelyezés / másolás célmappája (`raw`: a mappa útvonala a projekttel, `/`-rel): a projekten belül, nem prezentáció
    /// mappája, létező mappa.
    private func sheetTargetFolder(_ path: WorksheetPath, _ raw: String, verb: String) throws -> WorksheetPath {
        let parts = raw.split(separator: "/").map { (String($0).removingPercentEncoding ?? String($0)).precomposedStringWithCanonicalMapping }
        let target = try WorksheetPath(parts)
        guard target.parts[0] == path.parts[0] else { throw Abort(.badRequest, reason: "Lap csak a projekten belül \(verb).") }
        guard !target.parts.contains(where: { $0.lowercased().hasSuffix(".web") }) else { throw Abort(.badRequest, reason: "Prezentáció mappájába nem kerülhet lap.") }
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: try folder(target).path, isDirectory: &isDirectory), isDirectory.boolValue else { throw Abort(.notFound, reason: "Nincs ilyen mappa.") }
        return target
    }

    /// Másik mappába kerülő lap tartalma (áthelyezés, másolás): a saját mappás fájlok a régi mappából (`source`), a
    /// relatív laplinkek az új helyről mutatnak ugyanoda (a lap önmagára mutató linkje az új lapra).
    private func rebase(_ sheet: inout Worksheet, from path: WorksheetPath, _ old: String, to target: WorksheetPath, _ name: String) {
        let sourceKey = path.parts.dropFirst().joined(separator: "/"), targetKey = target.parts.dropFirst().joined(separator: "/")
        for index in sheet.nodes.indices {
            if target.parts != path.parts, var canvasFile = sheet.nodes[index].file, !canvasFile.isCommon {
                if canvasFile.source == nil { canvasFile.source = sourceKey } else if canvasFile.source == targetKey { canvasFile.source = nil }
                sheet.nodes[index].file = canvasFile
            }
            guard let link = sheet.nodes[index].link, link.kind == .sheet, case .worksheet(let value)? = WorksheetLink(link.target),
                  !value.hasPrefix("/") || value == "/.." || value.hasPrefix("/../") else { continue }
            let resolved = WorksheetLink.resolve(value, from: path.parts)
            let relinked = WorksheetLink.relative(from: target.parts, to: resolved == path.parts + [old] ? target.parts + [name] : resolved)
            if WorksheetLink(relinked) != nil { sheet.nodes[index].link?.target = relinked }
        }
    }

    /// Lap másolata (az oldaltérképen Alt + áthúzás): új lap a célmappában (a saját mappájában is) a lap mostani
    /// tartalmával, foglalt névnél sorszámmal (`nev-2`); a létrehozója a másoló, a revíziója 1. A mentett állapotok, a
    /// csevegés és a laponkénti beállítások nem jönnek; a .web dobozok pillanatképei igen. A célmappa főlapja nem változik.
    private func copySheet(_ path: WorksheetPath, _ ctx: Context, to raw: String, user: User, unlocks: Set<String>) throws -> WorksheetPath {
        let target = try sheetTargetFolder(path, raw, verb: "másolható")
        let targetDirectory = try folder(target)
        _ = try folderContextLocked(target, user: user, unlocks: unlocks, manage: true)
        let old = try sheetName(path)
        let file = try worksheetURL(path)
        guard files.fileExists(atPath: file.path) else { throw Abort(.notFound) }
        var sheet = try read(file)
        let (taken, valid) = try takenNamesLocked(.sheet, in: target.parts, current: nil)
        let name = try freeName(old, taken: taken, valid: valid)
        rebase(&sheet, from: path, old, to: target, name)
        sheet.revision = 1
        sheet.resetRevision = nil
        var settings = ctx.rules[ctx.project]!
        let targetKey = target.parts.dropFirst().joined(separator: "/")
        // A célmappa főlapja maradjon az, ami volt (a másolat újabb, de a főlap rögzítése a beállításban egyértelmű).
        if let main = mainSheetLocked(target.parts), settings.mainSheets?[targetKey] != main {
            settings.mainSheets = (settings.mainSheets ?? [:]).merging([targetKey: main]) { $1 }
            try write(settings, to: settingsURL(ctx.project))
        }
        let copy = try WorksheetPath(folder: target.parts, sheet: name, main: false)
        _ = try openLocked(copy, user: user, createOnly: true, unlocks: unlocks, imported: sheet)
        if name != old { carryWebSnapshots(sheet, project: path.parts[0], from: old, to: name, copy: true) }
        let snapshots = ctx.directory.appendingPathComponent(".tn-web", isDirectory: true)
        for entry in (try? files.contentsOfDirectory(atPath: snapshots.path)) ?? [] where entry.hasPrefix(old + "~") {
            let to = targetDirectory.appendingPathComponent(".tn-web/" + name + entry.dropFirst(old.count))
            guard !files.fileExists(atPath: to.path) else { continue }
            try? files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? files.copyItem(at: snapshots.appendingPathComponent(entry), to: to)
        }
        return try namedSheetLocked(target.parts, name)
    }

    /// A lap címe az átnevezéskor megadott név (a lapfájlban, új revízióval; a nyitott szerkesztőket a közös szerkesztés
    /// a művelet után lezárja).
    private func retitleSheet(_ url: URL, _ title: String) throws {
        var sheet = try read(url)
        guard sheet.title != title else { return }
        sheet.title = String(title.prefix(120))
        sheet.revision += 1
        try write(sheet, to: url)
    }

    /// Visszavonás után visszakerülő közös fájldoboz (másik lap mappájának fájlja): ha a fájl közben lomtárba került
    /// (a tulajdonos mappa `archivedFiles` listája szerint), visszaáll a helyére. A saját mappás fájlokat a mentés kezeli.
    private func restoreArchivedShared(_ worksheet: Worksheet, previous: Worksheet, at path: WorksheetPath, user: User?, unlocks: Set<String>) -> [ReleasedSheet] {
        var released: [ReleasedSheet] = []
        func key(_ file: CanvasFile) -> String? {
            guard let source = file.source, !file.isCommon else { return nil }
            return source + "\u{0}" + file.asset
        }
        let known = Set(previous.nodes.compactMap { $0.file.flatMap(key) })
        var handled = Set<String>()
        for node in worksheet.nodes {
            guard let file = node.file, let id = key(file), !known.contains(id), handled.insert(id).inserted,
                  let owner = file.sheet(from: path), owner.url != path.folderURL,
                  let ctx = try? context(owner), accessLocked(ctx, user: user, unlocks: unlocks).editable,
                  let relative = ctx.local.archivedFiles?[file.asset],
                  let url = try? worksheetURL(owner),
                  (try? attachments(at: url, named: file.asset, metadata: ctx.local).isEmpty) == true,
                  let source = try? projectTrashPath(relative, project: ctx.project, createParents: false),
                  files.fileExists(atPath: source.path),
                  let destination = try? unusedAttachment(ctx.local.mediaFiles?[file.asset] ?? file.asset, in: ctx.directory, metadata: nil)
            else { continue }
            var next = ctx
            var metadata = ctx.local
            metadata.archivedFiles?.removeValue(forKey: file.asset)
            if metadata.archivedFiles?.isEmpty == true { metadata.archivedFiles = nil }
            next.rules[ctx.directory] = metadata
            do {
                try files.moveItem(at: source, to: destination)
                do { try persist(next, previous: ctx); released += takeReleasedNote(source) }
                catch { try? files.moveItem(at: destination, to: source) }
            } catch { continue }
        }
        return released
    }

    /// Olvasáskor a doboz a tulajdonos lap mappájának aktuális állapotát kapja: a fájl valódi nevét (átnevezés után
    /// a többi lapon is), és a publikus jogot (`webPublic`, a pillangó ikon) – fájlnál a tulajdonos mappa
    /// `publicFiles` listájából, .web hivatkozásnál a .web mappa beállításából. `path` nélkül csak a saját mappa nevei.
    private func resolvedFileNames(_ sheet: Worksheet, metadata: DocumentPolicy, at path: WorksheetPath? = nil, project: URL? = nil) -> Worksheet {
        var result = sheet
        var owners: [String: DocumentPolicy?] = [:]
        var webs: [String: Bool] = [:]
        var scripts: [String: String?] = [:]
        func owner(of file: CanvasFile) -> DocumentPolicy? {
            guard let source = file.source else { return metadata }
            guard let path, !file.isCommon, let sheet = file.sheet(from: path) else { return nil }
            if let known = owners[source] { return known }
            let found = sheet.url == path.folderURL ? metadata : (try? context(sheet))?.local
            owners[source] = .some(found)
            return found
        }
        for index in sheet.nodes.indices {
            let node = sheet.nodes[index]
            if let file = node.file {
                guard let policy = owner(of: file) else { continue }
                if let name = policy.mediaFiles?[file.asset] {
                    result.nodes[index].file?.filename = node.isImage ? (name as NSString).deletingPathExtension : name
                    if node.isImage { result.nodes[index].file?.fileExtension = (name as NSString).pathExtension }
                }
                if path != nil { result.nodes[index].webPublic = isPublic(file.asset, metadata: policy) ? true : nil }
            } else if let project, let reference = node.link?.webReference {
                let key = reference.relativePath
                let directory = project.appendingPathComponent(key, isDirectory: true)
                let open = webs[key] ?? (((try? webPolicy(at: directory)) ?? nil)?.guestReadable == true)
                webs[key] = open
                result.nodes[index].webPublic = open ? true : nil
                // JavaScript a .web mappában: jóváhagyott vagy jóváhagyásra vár (WebScripts; a bejárás gyorsítótárazott).
                let state = scripts[key] ?? (files.fileExists(atPath: directory.path)
                    ? webScripts.status(of: directory, path: project.lastPathComponent + "/" + key).state?.rawValue : nil)
                scripts[key] = .some(state)
                result.nodes[index].webScripts = state
            }
        }
        return result
    }

    private func copyReferencedAttachments(in sheet: Worksheet, from source: URL, metadata: DocumentPolicy, to folder: URL) throws -> DocumentPolicy {
        let refs = Set(sheet.nodes.compactMap { $0.file?.source == nil ? $0.file?.asset : nil })
        var copied = Set<String>()
        var media: [String: String] = [:]
        for ref in refs.sorted() {
            guard let file = try attachments(at: source, named: ref, metadata: metadata).first else { continue }
            let name = file.lastPathComponent
            if copied.insert(name).inserted { try files.copyItem(at: file, to: folder.appendingPathComponent(name)) }
            if name != ref { media[ref] = name }
        }
        return DocumentPolicy(mediaFiles: media.isEmpty ? nil : media)
    }

    /// Olvasáskor a doboz a tulajdonos mappa aktuális állapotát kapja (fájlnév, publikus jog; `resolvedFileNames`).
    /// A mappába tett fájl nem kerül magától a vászonra: a mappa fájljai a lapoktól
    /// függetlenek, egy mappában több lap is lehet.
    private func reconcile(context ctx: Context, url: URL, path: WorksheetPath) throws -> Worksheet {
        resolvedFileNames(try read(url), metadata: ctx.local, at: path, project: ctx.project)
    }

    package func importWorksheet(_ bytes: Data, named name: String, at path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> WorksheetPath {
        try lock.withLock {
            guard bytes.count <= 12 * 1024 * 1024 else { throw Abort(.payloadTooLarge) }
            guard (name as NSString).pathExtension.lowercased() == "thnode",
                  var sheet = try? Worksheet.decodeFile(bytes) else {
                throw Abort(.unprocessableEntity, reason: "Érvénytelen ThinkNodes munkalapfájl.")
            }
            sheet.revision = 1
            sheet.resetRevision = nil
            try sheet.validate()
            let target = try WorksheetPath(path.parts + [(name as NSString).deletingPathExtension])
            _ = try openLocked(target, user: user, createOnly: true, unlocks: unlocks, imported: sheet)
            return target
        }
    }

    /// Munkalapfájl (`.thnode`, a lap „ThinkNodes” letöltése) feltöltése új lapként a mappába (az oldaltérkép „Lap
    /// feltöltése” gombja és a ráejtett fájl). A lap neve a fájlnévből jön, foglaltnál sorszámmal (`nev-2`); a lap új
    /// revízióval, a feltöltő mint létrehozó kerül be. A hivatkozott csatolmányokat a fájl nem tartalmazza.
    package func uploadSheet(_ bytes: Data, named filename: String, in folder: [String], user: User?, unlocks: Set<String>) throws -> WorksheetPath {
        guard bytes.count <= 12 * 1024 * 1024 else { throw Abort(.payloadTooLarge, reason: "A munkalapfájl legfeljebb 12 MiB lehet: " + filename) }
        guard (filename as NSString).pathExtension.lowercased() == "thnode" else {
            throw Abort(.unsupportedMediaType, reason: "Csak .thnode munkalapfájl tölthető fel lapként: " + filename)
        }
        struct Version: Decodable { let schemaVersion: Int }
        if let version = try? JSONDecoder().decode(Version.self, from: bytes), version.schemaVersion > Worksheet.currentSchema {
            throw Abort(.unprocessableEntity, reason: "A lap újabb ThinkNodes-verzióval készült, frissítsd a szervert: " + filename)
        }
        guard var sheet = try? Worksheet.decodeFile(bytes) else { throw Abort(.unprocessableEntity, reason: "Érvénytelen munkalapfájl: " + filename) }
        sheet.schemaVersion = Worksheet.currentSchema
        sheet.revision = 1
        sheet.resetRevision = nil
        do { try sheet.validate() } catch { throw Abort(.unprocessableEntity, reason: "Érvénytelen munkalapfájl: " + filename) }
        let base = WorksheetPath.slug((filename as NSString).deletingPathExtension)
        guard !base.isEmpty else { throw Abort(.badRequest, reason: "A fájlnévben nincs betű vagy számjegy: " + filename) }
        if sheet.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sheet.title = String((filename as NSString).deletingPathExtension.prefix(120)) }
        return try lock.withLock {
            let (taken, valid) = try takenNamesLocked(.sheet, in: folder, current: nil)
            let name = try freeName(base, taken: taken, valid: valid)
            let path = try WorksheetPath(folder: folder, sheet: name, main: false)
            _ = try openLocked(path, user: user, createOnly: true, unlocks: unlocks, imported: sheet)
            return path
        }
    }

    /// Weboldal-csomag (.zip) feltöltése a munkalap mappájába `név.web` néven; a hivatkozást adja vissza.
    package func importWebArchive(_ bytes: Data, named filename: String, at path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> WebPresentationInfo {
        guard bytes.count <= WebArchive.maximumArchive else { throw Abort(.payloadTooLarge, reason: "A ZIP legfeljebb 100 MiB lehet.") }
        guard bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]) else { throw Abort(.unsupportedMediaType, reason: "A fájl nem ZIP.") }
        let directory: URL = try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            return ctx.directory
        }
        // A kicsomagolás lassú lehet, ezért a záron kívül, rejtett ideiglenes mappában fut.
        let token = ".tn-upload-" + UUID().uuidString
        let archive = directory.appendingPathComponent(token + ".zip"), staging = directory.appendingPathComponent(token)
        defer { try? files.removeItem(at: archive); try? files.removeItem(at: staging) }
        try bytes.write(to: archive, options: .withoutOverwriting)
        let site = try WebArchive.extract(archive, into: staging)
        return try lock.withLock {
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            let folders = Array(path.parts.dropFirst())
            let base = WebArchive.folderName(filename)
            for attempt in 1...999 {
                let name = attempt == 1 ? base : base + "-" + String(attempt)
                guard let reference = try? WebPresentationReference((folders + [name + ".web"]).joined(separator: "/")) else {
                    throw Abort(.unprocessableEntity, reason: "Érvénytelen mappanév.")
                }
                let target = ctx.directory.appendingPathComponent(name + ".web")
                try rejectLink(target)
                if files.fileExists(atPath: target.path) { continue }
                try files.moveItem(at: site, to: target)
                let url = reference.url(in: path.parts[0])
                return WebPresentationInfo(reference: reference.relativePath, title: reference.name, url: url, preview: url + "_tn-preview",
                    manageable: true, publicWeb: false)
            }
            throw Abort(.conflict, reason: "Nincs szabad mappanév.")
        }
    }

    /// A .web mappa átnevezése (a mappa a saját .settings.json-jával együtt mozog); az új hivatkozást adja vissza.
    package func renameWeb(_ old: String, to newName: String, in path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> String {
        try lock.withLock {
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            let project = path.parts[0]
            let reference = try WebPresentationReference(old)
            guard let web = try webContext(project: project, reference: reference, user: user, unlocks: unlocks),
                  web.access.readable || web.manageable else { throw Abort(.notFound) }
            let name = newName.trimmingCharacters(in: .whitespaces)
            guard name == WebArchive.folderName(name + ".zip"),
                  let renamed = try? WebPresentationReference((reference.folders + [name + ".web"]).joined(separator: "/")) else {
                throw Abort(.badRequest, reason: "A név csak betűt, számot, „_” és „-” jelet tartalmazhat.")
            }
            if renamed.name == reference.name { return reference.relativePath }
            let target = web.directory.deletingLastPathComponent().appendingPathComponent(name + ".web")
            try rejectLink(target)
            let names = try files.contentsOfDirectory(atPath: target.deletingLastPathComponent().path)
            let caseOnly = names.contains(target.lastPathComponent) == false &&
                target.lastPathComponent.lowercased() == web.directory.lastPathComponent.lowercased()
            guard caseOnly || !files.fileExists(atPath: target.path) else {
                throw Abort(.conflict, reason: "Ilyen nevű weboldal már létezik.")
            }
            try files.moveItem(at: web.directory, to: target)
            // A régi néven tárolt előnézeti képek elavultak.
            let parent = target.deletingLastPathComponent()
            for name in names where name.hasPrefix("." + web.directory.lastPathComponent + WebScreenshot.marker) {
                try? files.removeItem(at: parent.appendingPathComponent(name))
            }
            return renamed.relativePath
        }
    }

    private func projectTrashPath(_ relative: String, project: URL, createParents: Bool) throws -> URL {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !parts.isEmpty, parts.allSatisfy({ $0 != "." && $0 != ".." && !$0.isEmpty && !$0.contains("\\") }) else {
            throw Abort(.badRequest)
        }
        var directory = project.appendingPathComponent(".trash", isDirectory: true)
        for part in [""] + parts.dropLast() {
            if !part.isEmpty { directory.appendPathComponent(part, isDirectory: true) }
            try rejectLink(directory)
            if createParents && !files.fileExists(atPath: directory.path) {
                try files.createDirectory(at: directory, withIntermediateDirectories: false)
            }
        }
        let result = directory.appendingPathComponent(parts.last!)
        try rejectLink(result)
        return result
    }

    func trashDestination(_ source: URL, in ctx: Context) throws -> URL {
        let projectParts = ctx.project.resolvingSymlinksInPath().pathComponents
        let sourceParts = source.resolvingSymlinksInPath().pathComponents
        guard sourceParts.starts(with: projectParts), sourceParts.count > projectParts.count else { throw Abort(.badRequest) }
        let relative = sourceParts.dropFirst(projectParts.count).joined(separator: "/")
        let direct = try projectTrashPath(relative, project: ctx.project, createParents: true)
        if !files.fileExists(atPath: direct.path) { return direct }
        return try projectTrashPath(".versions/" + UUID().uuidString + "/" + relative, project: ctx.project, createParents: true)
    }

    /// A .web mappán belüli elem lomtárhelye (docs/web-frissites-plan.md 5.): mindig `.versions/<UUID>/…` alatt, és a
    /// .web mappája ott `.tn-web-part` jelölést kap (benne a kivett elem útvonala) – a lomtár listája így nem egész
    /// weboldalként, hanem a kivett elemként mutatja (visszaállítható az élő .web-be).
    func webPartTrashDestination(_ source: URL, web: URL, in ctx: Context) throws -> URL {
        let projectParts = ctx.project.resolvingSymlinksInPath().pathComponents
        let sourceParts = source.resolvingSymlinksInPath().pathComponents
        let webParts = web.resolvingSymlinksInPath().pathComponents
        guard webParts.starts(with: projectParts), sourceParts.starts(with: webParts), sourceParts.count > webParts.count else {
            throw Abort(.badRequest)
        }
        let base = ".versions/" + UUID().uuidString + "/"
        let destination = try projectTrashPath(base + sourceParts.dropFirst(projectParts.count).joined(separator: "/"),
                                               project: ctx.project, createParents: true)
        let marker = try projectTrashPath(base + (webParts.dropFirst(projectParts.count) + [Self.webPartMarker]).joined(separator: "/"),
                                          project: ctx.project, createParents: false)
        // A jelölés a kivett elem útvonala a .web-en belül (a lomtár listája ezt az egy elemet mutatja).
        try Data(sourceParts.dropFirst(webParts.count).joined(separator: "/").utf8).write(to: marker)
        return destination
    }

    /// A lomtárban a .web-ből kivett elemek tárolójának jele (lásd `webPartTrashDestination`).
    static let webPartMarker = ".tn-web-part"

    func unusedAttachment(_ name: String, in directory: URL, metadata: DocumentPolicy?,
                                  status: HTTPStatus = .conflict) throws -> URL {
        guard validImageStem(name) else { throw Abort(.badRequest, reason: "Érvénytelen fájlnév.") }
        try rejectLink(directory)
        let destination = directory.appendingPathComponent(name)
        try rejectLink(destination)
        let collides = files.fileExists(atPath: destination.path) || metadata?.mediaFiles?[name] != nil
        let reservesWorksheet = destination.pathExtension.lowercased() == "thnode"
        guard !collides, !reservesWorksheet else {
            throw Abort(status, reason: "Ilyen nevű fájl vagy munkalap már létezik.")
        }
        return destination
    }

    package func storeMedia(_ bytes: Data, type: String, imageName: String? = nil, filename: String? = nil,
                    at path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> String {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            guard let ext = canvasMediaTypes.first(where: { $0.value == type })?.key,
                  !bytes.isEmpty, bytes.count <= 12 * 1024 * 1024 else { throw Abort(.badRequest) }
            let ctx = try context(path)
            _ = try read(worksheetURL(path))
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            guard access.editable else { throw Abort(.forbidden) }
            guard matchesMediaHeader(bytes, type: type) else {
                throw Abort(.unsupportedMediaType, reason: "A fájl tartalma eltér a megadott típustól.")
            }
            let asset = UUID().uuidString.lowercased() + "." + ext
            let name = filename ?? imageName.map { $0 + "." + ext } ?? asset
            let suffix = (name as NSString).pathExtension.lowercased()
            guard canvasMediaTypes[suffix == "jpeg" ? "jpg" : suffix] == type else {
                throw Abort(.badRequest, reason: "Érvénytelen médiafájlnév.")
            }
            let worksheet = try worksheetURL(path)
            let directory = ctx.directory
            var metadata = ctx.local
            let destination = try unusedAttachment(name, in: directory, metadata: metadata)
            guard try attachments(at: worksheet, named: name, metadata: metadata).isEmpty else {
                throw Abort(.conflict, reason: "Ilyen nevű fájl már létezik.")
            }
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try bytes.write(to: destination, options: .atomic)
            if name != asset {
                var media = metadata.mediaFiles ?? [:]
                media[asset] = name
                metadata.mediaFiles = media
                do { try write(metadata, to: settingsURL(directory)) }
                catch { try? files.removeItem(at: destination); throw error }
            }
            return asset
        }
    }

    @discardableResult
    package func storeAttachment(_ bytes: Data, named name: String, at path: WorksheetPath, user: User?, unlocks: Set<String>, replaceText: Bool = false) throws -> String {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            // Lap nélküli mappába is (mappalista): a jogot a mappa adja.
            let ctx = try context(path)
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            guard access.editable else { throw Abort(.forbidden, reason: access.editDenial(user: user) ?? "Nincs jogod fájlt feltölteni.") }
            guard validImageStem(name), canvasAssetType(name) == nil else {
                throw Abort(.badRequest, reason: "Érvénytelen fájlnév.")
            }
            guard bytes.count <= 12 * 1024 * 1024 else {
                throw Abort(.payloadTooLarge, reason: "A fájl legfeljebb 12 MiB lehet.")
            }
            let ext = (name as NSString).pathExtension.lowercased()
            // Táblázat: ellenőrzés és szerveres újraszámolás mentés előtt (docs/EXCEL.md).
            let bytes = ext == TableFiles.fileExtension ? try TableFiles.normalized(bytes) : bytes
            guard replaceText || matchesAttachmentType(bytes, extension: ext) else {
                throw Abort(.unsupportedMediaType, reason: "A fájltípus nem támogatott, vagy a tartalom eltér a kiterjesztéstől.")
            }
            let worksheet = try worksheetURL(path)
            let directory = ctx.directory
            var metadata = ctx.local
            if replaceText {
                guard let existing = try attachments(at: worksheet, named: name, metadata: metadata).first,
                      canvasMediaTypes[existing.pathExtension.lowercased()] == nil, NodeTypes.isPlainText(bytes),
                      NodeTypes.isPlainText(try Data(contentsOf: existing)) else { throw Abort(.badRequest) }
                // A név lehet azonosító (`file-…`); a táblázatot a tényleges fájlnév ismeri fel.
                let bytes = existing.pathExtension.lowercased() == TableFiles.fileExtension && ext != TableFiles.fileExtension
                    ? try TableFiles.normalized(bytes) : bytes
                try bytes.write(to: existing, options: .atomic)
                return name
            }
            let destination = try unusedAttachment(name, in: directory, metadata: metadata)
            guard try attachments(at: worksheet, named: name, metadata: metadata).isEmpty else {
                throw Abort(.conflict, reason: "Ilyen nevű melléklet már létezik.")
            }
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            let asset = "file-" + UUID().uuidString.lowercased()
            var media = metadata.mediaFiles ?? [:]
            media[asset] = name
            metadata.mediaFiles = media
            try bytes.write(to: destination, options: .atomic)
            do { try write(metadata, to: settingsURL(directory)) }
            catch { try? files.removeItem(at: destination); throw error }
            return asset
        }
    }

    package enum BoxFile { case disk(URL) }

    package func boxFile(_ path: WorksheetPath, id: String, user: User?, unlocks: Set<String>) throws -> BoxFile {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            let url = try worksheetURL(path)
            guard let node = try read(url).nodes.first(where: { $0.id == id }), let file = node.file else {
                throw Abort(.notFound)
            }
            if file.source != nil {
                // Közös fájl a projekt másik lapjáról: annak a lapnak a jogai érvényesek.
                guard let owner = file.sheet(from: path) else { throw Abort(.notFound) }
                let ownerContext = try context(owner)
                try authorize(accessLocked(ownerContext, user: user, unlocks: unlocks), user: user)
                guard let shared = try sharedFile(owner, named: file.asset) else { throw Abort(.notFound) }
                return .disk(shared)
            }
            guard let source = try attachments(at: url, named: file.asset, metadata: ctx.local).first else { throw Abort(.notFound) }
            return .disk(source)
        }
    }

    func isPublic(_ name: String, metadata: DocumentPolicy) -> Bool {
        let filename = metadata.mediaFiles?[name] ?? name
        return metadata.publicFiles?.contains(filename) == true
    }

    /// Publikus jog ki/be egy fájlon (a lap mappájában, fájlnév szerint); a lap szerkesztői állíthatják.
    package func setFilePublic(_ name: String, publicAccess: Bool, in path: WorksheetPath, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            guard let file = try attachments(at: worksheetURL(path), named: name, metadata: ctx.local).first else { throw Abort(.notFound) }
            var next = ctx
            var metadata = ctx.local
            var names = Set(metadata.publicFiles ?? [])
            if publicAccess { names.insert(file.lastPathComponent) } else { names.remove(file.lastPathComponent) }
            metadata.publicFiles = names.isEmpty ? nil : names.sorted()
            next.rules[ctx.directory] = metadata
            try persist(next, previous: ctx)
        }
    }

    /// Közösen használható elem: egy lap mappájában lévő fájl (valódi fájlnévvel) vagy .web mappa (projekt-relatív hivatkozás).
    package enum SharedTarget: Hashable {
        case file(owner: String, name: String)   // owner: a tulajdonos lap URL-útvonala
        case web(reference: String)
    }

    package struct Usage: Content {
        package let sheet: String       // munkalap URL-útvonala
        package let title: String
        package let nodes: [String]
    }

    /// A projekt összes munkalapja.
    /// A projekt minden lapja, minden mappában (a lap nélküli mappák almappáiban is).
    /// A projekt mappái (a projekt gyökere is), mélységi sorrendben, a megjelenített nevük útvonalával – a lap
    /// „Áthelyezés…” ablakának listája. Csak a projekt kezelőjének (a lap áthelyezéséhez ez kell).
    package func projectFolders(_ project: String, user: User?, unlocks: Set<String>) throws -> [(path: WorksheetPath, titles: [String])] {
        let root = try WorksheetPath([project])
        try lock.withLock { _ = try folderContextLocked(root, user: user, unlocks: unlocks, manage: true) }
        var result: [WorksheetPath] = []
        lock.withLock {
            func visit(_ parts: [String]) {
                guard result.count < 500, let folder = try? WorksheetPath(parts), let directory = try? self.folder(folder) else { return }
                result.append(folder)
                let entries = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                               options: [.skipsHiddenFiles])) ?? []
                for entry in entries.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                    guard let info = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                          info.isDirectory == true, info.isSymbolicLink != true, entry.pathExtension.lowercased() != "web", parts.count < 11 else { continue }
                    visit(parts + [entry.lastPathComponent.precomposedStringWithCanonicalMapping])
                }
            }
            visit([project])
        }
        return result.map { ($0, folderTitles($0.parts)) }
    }

    func projectSheetsLocked(_ project: String) -> [WorksheetPath] {
        var result: [WorksheetPath] = []
        func visit(_ parts: [String]) {
            guard let folder = try? WorksheetPath(parts), let directory = try? self.folder(folder) else { return }
            result += sheetNamesLocked(parts).compactMap { try? namedSheetLocked(parts, $0) }
            let entries = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                           options: [.skipsHiddenFiles])) ?? []
            for entry in entries {
                guard let info = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                      info.isDirectory == true, info.isSymbolicLink != true, entry.pathExtension != "web", parts.count < 11 else { continue }
                visit(parts + [entry.lastPathComponent])
            }
        }
        visit([project])
        return result
    }

    /// Egy doboz által használt közös elem (a közös könyvtár nem számít).
    func targetLocked(of node: Idea, at sheet: WorksheetPath) -> SharedTarget? {
        if let link = node.link, link.kind == .web { return .web(reference: link.target) }
        guard let file = node.file, let owner = file.sheet(from: sheet) else { return nil }
        let media = (try? context(owner))?.local.mediaFiles
        return .file(owner: owner.url, name: media?[file.asset] ?? file.asset)
    }

    /// Mely lapok mely dobozai használják az elemet a projektben.
    private func usageLocked(_ target: SharedTarget, project: String) -> [Usage] {
        usageIndexLocked(project)[target] ?? []
    }

    /// A projekt összes közös elemének használata egyszerre (elem → lapok dobozai), kérések között megjegyezve
    /// (`ProjectMemo`: a projekt mappáinak ideje szerint; a lapok atomi írása a mappa idejét is változtatja). Korábban
    /// minden kérés (és törlésnél minden törölt fájl) a projekt összes lapját bejárta.
    private func usageIndexLocked(_ project: String) -> [SharedTarget: [Usage]] {
        projectMemo.value("usage|" + project, folders: memoFolders(project)) {
            scanning {
                var index: [SharedTarget: [Usage]] = [:]
                for sheet in projectSheetsLocked(project) {
                    guard let board = try? read(worksheetURL(sheet)) else { continue }
                    var found: [SharedTarget: [String]] = [:], order: [SharedTarget] = []
                    for node in board.nodes {
                        guard let target = targetLocked(of: node, at: sheet) else { continue }
                        if found[target] == nil { order.append(target) }
                        found[target, default: []].append(node.id)
                    }
                    for target in order { index[target, default: []].append(Usage(sheet: sheet.url, title: board.title, nodes: found[target]!)) }
                }
                return index
            }
        }
    }

    /// A projekt lapjain használt fájlok (`<mappa-URL>/<fájlnév>`): dobozként a vásznon, vagy a lap beállított előnézeti
    /// képeként. Az oldaltérkép ezzel jelöli a letölthető fájlok közül azokat, amelyek egyik lapon sincsenek rajta.
    package func linkedFiles(project: String) -> Set<String> {
        var result = ownLinkedFiles(project)
        // Más projekt lapjáról abszolút linkkel használt fájl sem „nincs lapon” (2026-12-07): a többi projekt használata
        // (projektenként megjegyezve) ennek a projektnek a fájljaira szűrve.
        let prefix = WorksheetPath.encodeSegment(project) + "/"
        let others = ((try? files.contentsOfDirectory(atPath: root.path)) ?? []).filter { !$0.hasPrefix(".") && $0 != project }
        for other in others where (try? WorksheetPath([other])) != nil {
            var isFolder: ObjCBool = false
            guard files.fileExists(atPath: root.appendingPathComponent(other).path, isDirectory: &isFolder), isFolder.boolValue else { continue }
            for used in ownLinkedFiles(other) where used.hasPrefix(prefix) || used == WorksheetPath.encodeSegment(project) { result.insert(used) }
        }
        return result
    }

    private func ownLinkedFiles(_ project: String) -> Set<String> {
        projectMemo.value("linked|" + project, folders: memoFolders(project)) { linkedFilesUncached(project: project) }
    }

    private func linkedFilesUncached(project: String) -> Set<String> {
        lock.withLock { scanning {
            var result = Set<String>(), media: [String: [String: String]] = [:]
            func mediaFiles(_ owner: WorksheetPath) -> [String: String] {
                if let known = media[owner.folderURL] { return known }
                let found = (try? context(owner))?.local.mediaFiles ?? [:]
                media[owner.folderURL] = found
                return found
            }
            for sheet in projectSheetsLocked(project) {
                guard let board = try? read(worksheetURL(sheet)) else { continue }
                for node in board.nodes {
                    // A szerver fájljára mutató webcím (abszolút link, más projektből is, pl. `https://…/proj/al/x.pdf`):
                    // a fájl használatban van. A gazdagép nem számít (a szerver címét nem ismeri); csak létező fájlnál jelent valamit.
                    if let link = node.link, link.kind == .url, let address = URLComponents(string: link.target) {
                        let parts = address.path.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }
                        if parts.count >= 2, let name = parts.last, name.contains("."), !parts.contains(where: { $0.hasPrefix(".") }) {
                            result.insert(parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/") + "/" + name)
                        }
                    }
                    guard let file = node.file, !file.isCommon, let owner = file.sheet(from: sheet) else { continue }
                    result.insert(owner.folderURL + "/" + (mediaFiles(owner)[file.asset] ?? file.asset))
                }
            }
            return result
        } }
    }

    /// A .web tartalma változott (csere, fájl, átnevezés, lomtár; zár alatt hívandó): az őt mutató lapok bélyegképe
    /// újra készül – a kártyán a .web saját képe (`preview.png`) a lapfájl változása nélkül is frissül.
    func scheduleWebThumbnailsLocked(reference: String, project: String) {
        for sheet in projectSheetsLocked(project) {
            guard let board = try? read(worksheetURL(sheet)),
                  board.nodes.contains(where: { node in
                      guard let link = node.link, link.kind == .web else { return false }
                      return link.target == reference || (try? WebPresentationReference(link.target))?.relativePath == reference
                  }) else { continue }
            scheduleThumbnail(sheet, urgent: true)
        }
    }

    /// A lap mappájában tárolt fájl (`asset`) használata a projekt lapjain: a tartalma változásakor ezek dobozai frissülnek.
    package func fileUsage(asset: String, at owner: WorksheetPath) -> [Usage] {
        lock.withLock {
            let name = (try? context(owner))?.local.mediaFiles?[asset] ?? asset
            // A tulajdonos lap címe kétféle alakban állhat (a doboz forrásából mappacím, a kérésből a feloldott főlap).
            let forms = Set([owner.url, owner.parts.joined(separator: "/"), resolvedLocked(owner).url])
            let index = usageIndexLocked(owner.parts[0])
            var merged: [String: Usage] = [:], order: [String] = []
            for form in forms.sorted() {
                for usage in index[.file(owner: form, name: name)] ?? [] {
                    if let known = merged[usage.sheet] {
                        merged[usage.sheet] = Usage(sheet: usage.sheet, title: usage.title, nodes: known.nodes + usage.nodes)
                    } else { merged[usage.sheet] = usage; order.append(usage.sheet) }
                }
            }
            return order.compactMap { merged[$0] }
        }
    }

    /// .web hivatkozás használata a projekt lapjain (átnevezéskor ezek linkjei frissülnek).
    package func webUsage(_ reference: String, project: String) -> [Usage] {
        lock.withLock { usageLocked(.web(reference: reference), project: project) }
    }

    /// A doboz közös elemének használata (a projektben bárhol); `node` a saját lap egy doboza.
    package func usage(of nodeID: String, in path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> [Usage] {
        try lock.withLock {
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            guard let node = try read(worksheetURL(path)).nodes.first(where: { $0.id == nodeID }),
                  let target = targetLocked(of: node, at: path) else { return [] }
            return usageLocked(target, project: path.parts[0])
        }
    }

    /// A doboz közös elemét a lomtárba teszi (fájl a tulajdonos lap mappájából, vagy .web mappa).
    /// `released`: a többi lapon közben törölt / üres dobozzá alakított dobozok – a lomtárban a fájl mellé kerülnek, és
    /// visszaállításkor (lomtárból vagy visszavonással) visszaállnak (döntés: 2026-12-07).
    package func trashTarget(of nodeID: String, in path: WorksheetPath, user: User?, unlocks: Set<String>, released: [ReleasedSheet] = []) throws {
        let target: SharedTarget? = try lock.withLock {
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            guard let node = try read(worksheetURL(path)).nodes.first(where: { $0.id == nodeID }) else { throw Abort(.notFound) }
            return targetLocked(of: node, at: path)
        }
        switch target {
        case .web(let reference): try trashWeb(reference, in: path, user: user, unlocks: unlocks, released: released)
        case .file(let ownerURL, let name):
            try lock.withLock {
                let owner = try WorksheetPath(ownerURL.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) })
                let ownerContext = try context(owner)
                guard accessLocked(ownerContext, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
                let source = ownerContext.directory.appendingPathComponent(name)
                try rejectLink(source)
                guard files.fileExists(atPath: source.path) else { return }
                let destination = try trashDestination(source, in: ownerContext)
                try files.moveItem(at: source, to: destination)
                writeReleasedNote(released, trashed: destination)
                // A lomtárbeli hely feljegyzése: ha a doboz visszavonással visszakerül, a mentés visszaállítja a fájlt.
                let media = ownerContext.local.mediaFiles ?? [:]
                let references = media.filter { $0.value == name }.keys.sorted()
                let relative = String(destination.path.dropFirst(ownerContext.project.path.count + "/.trash/".count))
                var next = ownerContext
                var metadata = ownerContext.local
                var archived = metadata.archivedFiles ?? [:]
                for reference in references.isEmpty ? [name] : references { archived[reference] = relative }
                metadata.archivedFiles = archived
                next.rules[ownerContext.directory] = metadata
                try? persist(next, previous: ownerContext)
            }
        case nil: return
        }
    }

    /// Törölt projekt a gyökér lomtárában (`.trash/<UUID>-<név>`); a projekt a saját beállításaival együtt kerül oda.
    package struct DeletedProject: Sendable, Equatable {
        package let id: String      // a lomtárbeli mappa neve
        package let name: String    // az eredeti projektnév
        package let date: Date?     // a mappa utolsó módosítása (tájékoztató)
    }

    private func deletedProjectURL(_ id: String) throws -> URL {
        guard !id.isEmpty, !id.hasPrefix("."), !id.contains("/"), !id.contains("\\") else { throw Abort(.badRequest) }
        let trash = root.appendingPathComponent(".trash", isDirectory: true)
        try rejectLink(trash)
        let url = trash.appendingPathComponent(id, isDirectory: true)
        try rejectLink(url)
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { throw Abort(.notFound) }
        return url
    }

    private static func deletedProjectName(_ id: String) -> String {
        let prefix = String(id.prefix(36))
        return id.count > 37 && UUID(uuidString: prefix) != nil ? String(id.dropFirst(37)) : id
    }

    /// A gyökér lomtárában lévő törölt projektek, név szerint. Csak adminisztrátornak (a hívó ellenőrzi).
    package func deletedProjects() -> [DeletedProject] {
        lock.withLock {
            let trash = root.appendingPathComponent(".trash", isDirectory: true)
            guard (try? rejectLink(trash)) != nil else { return [] }
            let entries = (try? files.contentsOfDirectory(at: trash, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey])) ?? []
            return entries.compactMap { entry -> DeletedProject? in
                guard let info = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]),
                      info.isDirectory == true, info.isSymbolicLink != true, !entry.lastPathComponent.hasPrefix(".") else { return nil }
                let id = entry.lastPathComponent.precomposedStringWithCanonicalMapping
                return DeletedProject(id: id, name: Self.deletedProjectName(id), date: info.contentModificationDate)
            }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        }
    }

    /// Törölt projekt visszaállítása az eredeti nevén, vagy – ha `newName` meg van adva (pl. mert az eredeti közben foglalt
    /// lett) – új néven: ekkor a megadott név a megjelenített név, a mappa neve az ASCII alakja, a projekt abszolút laplinkjei
    /// (`/regi/...`) az új névre íródnak, és a régi cím az újra irányít. Foglalt vagy érvénytelen névnél hiba.
    @discardableResult
    package func restoreProject(_ id: String, as newName: String? = nil) throws -> WorksheetPath {
        try lock.withLock {
            let source = try deletedProjectURL(id)
            let original = Self.deletedProjectName(source.lastPathComponent.precomposedStringWithCanonicalMapping)
            let title = newName.map(Self.displayName).flatMap { $0.isEmpty ? nil : $0 }
            let name = title.map(WorksheetPath.slug) ?? original
            guard !name.isEmpty, let path = try? WorksheetPath([name]) else {
                throw Abort(.conflict, reason: title == nil ? "A projekt neve (\(original)) már nem használható: adj meg új nevet."
                                                           : "Ez a név nem használható projektnévként.")
            }
            let destination = root.appendingPathComponent(name, isDirectory: true)
            guard !files.fileExists(atPath: destination.path) else {
                throw Abort(.conflict, reason: "Már van „\(name)” nevű projekt: adj meg másik nevet.")
            }
            guard files.fileExists(atPath: source.appendingPathComponent(".settings.json").path) else {
                throw Abort(.conflict, reason: "A lomtárbeli mappa nem ThinkNodes-projekt.")
            }
            // A régi név csak akkor irányít az újra, ha szabad (nem egy azóta létrejött projekté).
            let originalFree = !files.fileExists(atPath: root.appendingPathComponent(original).path)
            try files.moveItem(at: source, to: destination)
            if let title {
                try? writeFolderTitle(destination, title)
                if name != original {
                    // A projekt nincs nyitva (a lomtárban volt): a laplinkek közvetlenül íródnak, új revízióval.
                    for (sheetPath, var sheet) in folderLinkUpdatesLocked(project: name, from: [original], to: [name]) {
                        sheet.revision += 1
                        try? write(sheet, to: worksheetURL(sheetPath))
                    }
                    // Az említések csak akkor követik, ha a régi név szabad (különben egy másik, azóta létrejött
                    // projekté).
                    if originalFree { renameMentionedProject(from: original, to: name) }
                }
            }
            return path
        }
    }

    /// Törölt projekt végleges törlése; `id` nélkül a gyökér lomtárának minden törölt projektje.
    package func purgeDeletedProjects(_ id: String? = nil) throws {
        try lock.withLock {
            if let id { try files.removeItem(at: try deletedProjectURL(id)); return }
            let trash = root.appendingPathComponent(".trash", isDirectory: true)
            try rejectLink(trash)
            for entry in (try? files.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil)) ?? []
            where !entry.lastPathComponent.hasPrefix(".") {
                try files.removeItem(at: entry)
            }
        }
    }

    /// A projekt lomtára (`projekt/.trash`): az elemek az eredeti, projekt-relatív helyükkel.
    package struct TrashEntry: Content {
        package let path: String        // a lomtáron belüli relatív útvonal
        package let original: String    // eredeti hely a projektben
        package let kind: String        // "file", "web", "folder"
    }

    private func trashRoot(_ project: String, user: User?, unlocks: Set<String>) throws -> (URL, Context) {
        let ctx = try context(try WorksheetPath([project]))
        guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
        let trash = ctx.project.appendingPathComponent(".trash", isDirectory: true)
        try rejectLink(trash)
        return (trash, ctx)
    }

    /// Lomtár tartalma: fájlok, .web mappák és törölt munkalapok (mappák) az eredeti helyükkel.
    package func trashContents(_ project: String, user: User?, unlocks: Set<String>) throws -> [TrashEntry] {
        try lock.withLock {
            let (trash, _) = try trashRoot(project, user: user, unlocks: unlocks)
            var result: [TrashEntry] = []
            func original(_ relative: [String]) -> String {
                // `.versions/<UUID>/…`: ugyanaz a hely többször törölve.
                (relative.first == ".versions" ? Array(relative.dropFirst(2)) : relative).joined(separator: "/")
            }
            func visit(_ directory: URL, _ relative: [String]) {
                let entries = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []
                for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                    let name = entry.lastPathComponent
                    guard let info = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]), info.isSymbolicLink != true,
                          name != ".DS_Store", !(name.hasPrefix(".") && name != ".versions") else { continue }
                    let path = relative + [name]
                    if info.isDirectory == true {
                        if entry.pathExtension == "web" {
                            // Egy .web-ből kivett elem tárolója (`webPartTrashDestination`): a jelölésben álló elem.
                            let marker = entry.appendingPathComponent(Self.webPartMarker)
                            if (try? rejectLink(marker)) != nil, let data = try? Data(contentsOf: marker) {
                                let parts = String(decoding: data, as: UTF8.self).split(separator: "/").map(String.init)
                                var item = entry
                                for part in parts { item.appendPathComponent(part) }
                                if !parts.isEmpty, parts.allSatisfy({ !$0.hasPrefix(".") && !$0.contains("\\") }),
                                   (try? rejectLink(item)) != nil, let kind = try? item.resourceValues(forKeys: [.isDirectoryKey]) {
                                    let itemPath = path + parts
                                    result.append(.init(path: itemPath.joined(separator: "/"), original: original(itemPath), kind: kind.isDirectory == true ? "folder" : "file"))
                                }
                                continue
                            }
                            result.append(.init(path: path.joined(separator: "/"), original: original(path), kind: "web"))
                        } else if files.fileExists(atPath: entry.appendingPathComponent(".settings.json").path)
                                    || files.fileExists(atPath: entry.appendingPathComponent(name + ".thnode").path) {
                            result.append(.init(path: path.joined(separator: "/"), original: original(path), kind: "folder"))
                        } else if path.count < 14 {
                            visit(entry, path)
                        }
                    } else {
                        result.append(.init(path: path.joined(separator: "/"), original: original(path), kind: "file"))
                    }
                }
            }
            visit(trash, [])
            return result
        }
    }

    /// Végleges törlés a projekt lomtárából (kezelési joggal): az elem, lapnál a kísérő fájljai és a félretett beállításai.
    package func purgeTrash(_ project: String, path: String, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let (trash, ctx) = try trashRoot(project, user: user, unlocks: unlocks)
            guard accessLocked(ctx, user: user, unlocks: unlocks).manageable else { throw Abort(.forbidden) }
            let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") }) else { throw Abort(.badRequest) }
            var source = trash
            for part in parts { source.appendPathComponent(part); try rejectLink(source) }
            guard files.fileExists(atPath: source.path) else { throw Abort(.notFound) }
            if source.pathExtension == "thnode" {
                let sheet = source.deletingPathExtension().lastPathComponent
                for companion in sheetCompanions(sheet) + ["." + sheet + ".trash.json"] {
                    let item = source.deletingLastPathComponent().appendingPathComponent(companion)
                    guard (try? rejectLink(item)) != nil, files.fileExists(atPath: item.path) else { continue }
                    try? files.removeItem(at: item)
                }
            }
            try files.removeItem(at: source)
            forgetArchived(in: project) { $0 == path }
        }
    }

    /// Visszaállítás az eredeti helyre (ha a szülőmappa létezik és a hely szabad).
    /// Visszatérés: ha a visszaállított elem egy .web oldalon belül van (vagy maga a .web), annak a .web-nek a címe és a
    /// szkriptállapota – a nyitott szerkesztők élő ablakának frissítéséhez (`webUpdated`).
    @discardableResult
    package func restoreTrash(_ project: String, path: String, user: User?, unlocks: Set<String>) throws -> (url: String, scripts: String?)? {
        var released: [ReleasedSheet] = []
        let result = try lock.withLock { () throws -> (url: String, scripts: String?)? in
            let (trash, ctx) = try trashRoot(project, user: user, unlocks: unlocks)
            let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") }) else { throw Abort(.badRequest) }
            var source = trash
            for part in parts { source.appendPathComponent(part); try rejectLink(source) }
            guard files.fileExists(atPath: source.path) else { throw Abort(.notFound) }
            let target = parts.first == ".versions" ? Array(parts.dropFirst(2)) : parts
            guard !target.isEmpty else { throw Abort(.badRequest) }
            var destination = ctx.project
            for part in target { destination.appendPathComponent(part); try rejectLink(destination) }
            guard files.fileExists(atPath: destination.deletingLastPathComponent().path) else {
                throw Abort(.conflict, reason: "Az eredeti mappa már nem létezik.")
            }
            guard !files.fileExists(atPath: destination.path) else { throw Abort(.conflict, reason: "Az eredeti helyen már van ilyen nevű elem.") }
            try files.moveItem(at: source, to: destination)
            released = takeReleasedNote(source)
            // Lomtárba tett lap: a kísérő fájljai (mentett állapotok, csevegés, előnézet) mellette vannak, vele jönnek vissza.
            if destination.pathExtension == "thnode" {
                let sheet = destination.deletingPathExtension().lastPathComponent
                for companion in sheetCompanions(sheet) {
                    let from = source.deletingLastPathComponent().appendingPathComponent(companion)
                    let to = destination.deletingLastPathComponent().appendingPathComponent(companion)
                    guard (try? rejectLink(from)) != nil, (try? rejectLink(to)) != nil,
                          files.fileExists(atPath: from.path), !files.fileExists(atPath: to.path) else { continue }
                    try? files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? files.moveItem(at: from, to: to)
                }
                // A lomtárba tételkor félretett főlap-jelölés és laponkénti beállítások (TrashedSheetInfo).
                let note = source.deletingLastPathComponent().appendingPathComponent("." + sheet + ".trash.json")
                if (try? rejectLink(note)) != nil, let data = try? Data(contentsOf: note),
                   let info = try? JSONDecoder().decode(TrashedSheetInfo.self, from: data), var settings = ctx.rules[ctx.project] {
                    let key = target.joined(separator: "/"), folderKey = target.dropLast().joined(separator: "/")
                    if let page = info.page { settings.worksheets = (settings.worksheets ?? [:]).merging([key: page]) { $1 } }
                    if info.main == true, settings.mainSheets?[folderKey] == nil {
                        settings.mainSheets = (settings.mainSheets ?? [:]).merging([folderKey: sheet]) { $1 }
                    }
                    try write(settings, to: settingsURL(ctx.project))
                    try? files.removeItem(at: note)
                }
            }
            forgetArchived(in: project) { $0 == path }
            guard let webIndex = target.firstIndex(where: { $0.hasSuffix(".web") }),
                  let reference = try? WebPresentationReference(target[...webIndex].joined(separator: "/")) else { return nil }
            let directory = ctx.project.appendingPathComponent(reference.relativePath)
            let state = webScripts.status(of: directory, path: webPath(project, reference), maxAge: 0).state?.rawValue
            return (reference.url(in: project), state)
        }
        announceReleased(released, user: user, unlocks: unlocks)
        return result
    }

    /// Lomtár ürítése: végleges törlés. A lapok visszavonási hivatkozásai (archivedFiles) is törlődnek,
    /// kivéve azokat a fájlokat, amelyekre a lap valamelyik mentett állapota (`.version`) még hivatkozik:
    /// ezek a lomtárban maradnak, hogy a verzió visszaállításakor visszakerülhessenek.
    package func emptyTrash(_ project: String, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let (trash, _) = try trashRoot(project, user: user, unlocks: unlocks)
            let kept = versionProtectedTrashLocked(project)
            func clear(_ directory: URL, _ relative: [String]) throws {
                for entry in (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
                    let path = relative + [entry.lastPathComponent]
                    let joined = path.joined(separator: "/")
                    if kept.contains(joined) { continue }
                    let isLink = (try? entry.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
                    if !isLink, kept.contains(where: { $0.hasPrefix(joined + "/") }) {
                        try clear(entry, path)
                    } else {
                        try files.removeItem(at: entry)
                    }
                }
            }
            try clear(trash, [])
            forgetArchived(in: project) { !kept.contains($0) }
        }
    }

    /// A lomtárban lévő (archivedFiles) fájlok közül azok relatív útvonala, amelyekre valamelyik lap
    /// valamelyik mentett állapota még hivatkozik (zár alatt).
    private func versionProtectedTrashLocked(_ project: String) -> Set<String> {
        var kept = Set<String>()
        for sheet in projectSheetsLocked(project) {
            guard let ctx = try? context(sheet), let archived = ctx.local.archivedFiles, !archived.isEmpty,
                  let directory = try? versionFolder(sheet) else { continue }
            var refs = Set<String>()
            for entry in versionFiles(directory) {
                guard let data = try? Data(contentsOf: entry.url), let version = try? Worksheet.decodeFile(data) else { continue }
                for node in version.nodes { if let file = node.file, file.source == nil { refs.insert(file.asset) } }
            }
            for (ref, relative) in archived where refs.contains(ref) { kept.insert(relative) }
        }
        return kept
    }

    /// A lomtárra mutató visszavonási hivatkozások törlése a projekt lapjainak házirendjéből (zár alatt).
    private func forgetArchived(in project: String, where matches: (String) -> Bool) {
        for sheet in projectSheetsLocked(project) {
            guard let ctx = try? context(sheet), let archived = ctx.local.archivedFiles else { continue }
            let kept = archived.filter { !matches($0.value) }
            guard kept.count != archived.count else { continue }
            var next = ctx
            var metadata = ctx.local
            metadata.archivedFiles = kept.isEmpty ? nil : kept
            next.rules[ctx.directory] = metadata
            try? persist(next, previous: ctx)
        }
    }

    /// Másik lap mappájában lévő fájl (zár alatt hívandó).
    func sharedFile(_ owner: WorksheetPath, named name: String) throws -> URL? {
        let ctx = try context(owner)
        return try attachments(at: worksheetURL(owner), named: name, metadata: ctx.local).first
    }

    /// Tallózó: a munkalap mappájában lévő almappák (munkalapok), fájlok és .web oldalak.
    /// Csak a projekt fáján belül mozoghat: a WorksheetPath nem enged `..`-t, a linkeket a rejectLink kizárja.
    /// `counts`: a fájlok és .web oldalak lapszáma is (a szerkesztő fájlböngészője; a többi hívó csak a listát vagy a jogot nézi).
    package func browse(_ path: WorksheetPath, user: User?, unlocks: Set<String>, except: WorksheetPath? = nil, counts withCounts: Bool = false) throws -> BrowseListing {
        var listing = try browseLocked(path, user: user, unlocks: unlocks)
        guard withCounts else { return listing }
        // Előfordulás a projekt lapjain (a záron kívül: az index első betöltése maga zárol). `except`: a kliens saját lapja.
        let shared = listing.entries.filter { $0.kind == "file" || $0.kind == "web" }
        if !shared.isEmpty {
            let skip = except.flatMap { sheet in sheet.parts.first == path.parts.first ? sheet.url : nil }
            let counts = sheetCounts(in: path, entries: shared.map { ($0.name, $0.kind == "web") }, except: skip)
            for index in listing.entries.indices where listing.entries[index].kind == "file" || listing.entries[index].kind == "web" {
                listing.entries[index].sheets = counts[listing.entries[index].name]
            }
        }
        return listing
    }

    private func browseLocked(_ path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> BrowseListing {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            try authorize(access, user: user)
            let directory = ctx.directory
            try rejectLink(directory)
            let publicFiles = Set(ctx.local.publicFiles ?? [])
            var entries: [BrowseListing.Entry] = []
            let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
            for url in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
                let info = try url.resourceValues(forKeys: Set(keys))
                guard info.isSymbolicLink != true else { continue }
                let name = url.lastPathComponent
                if info.isDirectory == true {
                    if url.pathExtension == "web" {
                        let publicWeb = (try? webPolicy(at: url))??.guestReadable == true
                        entries.append(.init(name: name, kind: "web", publicAccess: publicWeb))
                    } else if (try? WorksheetPath(path.parts + [name])) != nil {
                        // Minden almappa (a kézzel bemásolt, beállításfájl nélküli is): a tallózó végigjárható.
                        entries.append(.init(name: name, kind: "folder", publicAccess: false))
                    }
                } else if info.isRegularFile == true, url.pathExtension.lowercased() != "thnode", validImageStem(name) {
                    let ref = ctx.local.mediaFiles?.first(where: { $0.value == name })?.key
                    entries.append(.init(name: name, kind: "file", publicAccess: publicFiles.contains(name), asset: ref))
                }
            }
            // A mappa lapjai (a főlap is): a link tallózásakor választhatók (file-browser.js).
            for sheet in sheetNamesLocked(path.parts) {
                guard let sheetPath = try? namedSheetLocked(path.parts, sheet), let sheetContext = try? context(sheetPath),
                      accessLocked(sheetContext, user: user, unlocks: unlocks).listed else { continue }
                entries.append(.init(name: sheet, kind: "sheet", publicAccess: false))
            }
            let order = ["folder": 0, "sheet": 1, "web": 2, "file": 3]
            entries.sort { (order[$0.kind]!, $0.name.lowercased()) < (order[$1.kind]!, $1.name.lowercased()) }
            let parent = path.parts.count > 1 ? (try? WorksheetPath(Array(path.parts.dropLast())))?.url : nil
            return BrowseListing(path: path.folderURL, parent: parent, manageable: access.editable, entries: entries)
        }
    }

    package func contents(_ path: WorksheetPath, user: User?, unlocks: Set<String>, named name: String? = nil) throws -> [URL] {
        try lock.withLock {
            let url = try worksheetURL(path)
            let ctx = try context(path)
            // A jogot a mappa adja, a lapnak nem kell léteznie: a lap nélküli mappa fájljai is betölthetők (a máshonnan rá
            // hivatkozó dobozok nem ürülnek ki, ha a mappa utolsó lapját törlik).
            var isDirectory: ObjCBool = false
            guard files.fileExists(atPath: url.deletingLastPathComponent().path, isDirectory: &isDirectory), isDirectory.boolValue else {
                throw Abort(.notFound)
            }
            if let name, isPublic(name, metadata: ctx.local) {
                // Publikus fájl: bárki letöltheti, bejelentkezés és jelszó nélkül is.
                return try attachments(at: url, named: name, metadata: ctx.local)
            }
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            try authorize(access, user: user)
            return try attachments(at: url, named: name, metadata: ctx.local)
        }
    }

    func attachments(at url: URL, named name: String?, metadata: DocumentPolicy?) throws -> [URL] {
        let directory = url.deletingLastPathComponent()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let entries: [URL]
        if let name {
            let filename = metadata?.mediaFiles?[name] ?? name
            guard validImageStem(filename), URL(fileURLWithPath: filename).pathExtension.lowercased() != "thnode" else { return [] }
            entries = [directory.appendingPathComponent(filename)]
        } else {
            entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        }
        return try entries.filter { file in
            guard !file.lastPathComponent.hasPrefix("."), file.pathExtension.lowercased() != "thnode",
                  files.fileExists(atPath: file.path) else { return false }
            let info = try file.resourceValues(forKeys: keys)
            return info.isRegularFile == true && info.isSymbolicLink != true
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    // MARK: Mentett állapotok (verziók)
    // Minden lap a saját mappájában, a `.version/<lap>` alkönyvtárban tárolja:
    // `0001_20261123-142530.thnode` (sorszám, UTC időbélyeg). Nincs darabszám-korlát.

    package struct VersionEntry: Content {
        let number: Int
        let created: Date
        package let user: String?
    }

    package struct VersionList: Content {
        package let versions: [VersionEntry]
        let changed: Bool
    }

    private func versionFolder(_ path: WorksheetPath) throws -> URL {
        let parent = try folder(path).appendingPathComponent(".version")
        try rejectLink(parent)
        let url = parent.appendingPathComponent(try sheetName(path))
        try rejectLink(url)
        return url
    }

    private func versionFiles(_ directory: URL) -> [(number: Int, url: URL)] {
        let names = (try? files.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.compactMap { name -> (Int, URL)? in
            guard name.hasSuffix(".thnode"), let number = Int(name.prefix { $0.isNumber }), number > 0 else { return nil }
            return (number, directory.appendingPathComponent(name))
        }.sorted { $0.0 < $1.0 }
    }

    private static let versionStamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    private func versionEntry(_ number: Int, _ url: URL) -> VersionEntry {
        let stem = url.deletingPathExtension().lastPathComponent
        let parts = stem.split(separator: "_", maxSplits: 2).map(String.init)
        let created = parts.count > 1 ? Self.versionStamp.date(from: parts[1]) : nil
        return VersionEntry(number: number,
                            created: created ?? ((try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast),
                            user: parts.count > 2 ? parts[2].removingPercentEncoding : nil)
    }

    private func sameContent(_ a: Worksheet, _ b: Worksheet) -> Bool {
        var a = a, b = b
        a.revision = 0; b.revision = 0
        a.resetRevision = nil; b.resetRevision = nil
        a.schemaVersion = 0; b.schemaVersion = 0
        return a == b
    }

    private func editableContext(_ path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> Context {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        let ctx = try context(path)
        guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
        return ctx
    }

    package func versions(_ path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> VersionList {
        try lock.withLock {
            _ = try editableContext(path, user: user, unlocks: unlocks)
            let list = versionFiles(try versionFolder(path))
            let current = try read(worksheetURL(path))
            let changed = try list.last.map { !sameContent(try Worksheet.decodeFile(Data(contentsOf: $0.url)), current) } ?? true
            return VersionList(versions: list.reversed().map { versionEntry($0.number, $0.url) }, changed: changed)
        }
    }

    /// A lap aktuális (lemezen lévő) állapotát új sorszámú másolatként menti.
    package func saveVersion(_ path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> VersionEntry {
        try lock.withLock {
            _ = try editableContext(path, user: user, unlocks: unlocks)
            let directory = try versionFolder(path)
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            let number = (versionFiles(directory).last?.number ?? 0) + 1
            let now = Date()
            var name = String(format: "%04d", number) + "_" + Self.versionStamp.string(from: now)
            if let author = user?.name { name += "_" + WorksheetPath.encodeSegment(author) }
            let url = directory.appendingPathComponent(name + ".thnode")
            let data = try Data(contentsOf: worksheetURL(path))
            try data.write(to: url, options: .withoutOverwriting)
            return versionEntry(number, url)
        }
    }

    /// Egy mentett állapot tartalma; a visszaállítást a hívó a szokásos mentéssel végzi (`restoring: true`).
    package func version(_ path: WorksheetPath, number: Int, user: User?, unlocks: Set<String>) throws -> Worksheet {
        try lock.withLock {
            _ = try editableContext(path, user: user, unlocks: unlocks)
            guard let entry = versionFiles(try versionFolder(path)).first(where: { $0.number == number }) else {
                throw Abort(.notFound, reason: "A mentett állapot nem található.")
            }
            return try Worksheet.decodeFile(Data(contentsOf: entry.url))
        }
    }

    package func archive(_ path: WorksheetPath, expected: Int) throws {
        try lock.withLock {
            let ctx = try context(path)
            guard try read(worksheetURL(path)).revision == expected else { throw Abort(.preconditionFailed) }
            // A projekt főlapja (admin, DELETE /api/worksheet): a teljes projekt; minden más lap: csak a lap.
            _ = path.parts.count == 1 && path.isMain ? try moveProject(path, ctx, name: nil) : try moveSheet(path, ctx, name: nil)
        }
    }

    package func allUsers() throws -> [User] {
        try lock.withLock { try readUsers().sorted { $0.name < $1.name } }
    }

    /// `ignoringCase`: pontos egyezés híján a kis- és nagybetűtől független egyezés (bejelentkezés: `gabor` → `Gabor`).
    package func user(named name: String, ignoringCase: Bool = false) throws -> User? {
        try lock.keepingLive {
            let settings = try readSettings()
            var user = settings.users?.first { $0.name == name }
            if user == nil && ignoringCase { user = settings.users?.first { sameUserName($0.name, name) } }
            if let found = user?.name {
                user?.avatar = settings.preferences?[found]?.avatar
                user?.photo = settings.preferences?[found]?.photo
                user?.displayName = settings.preferences?[found]?.displayName
                user?.color = settings.color(for: found)
            }
            return user
        }
    }

    /// A felhasználó saját jelszavának cseréje. A jelenlegi jelszó kell (Google-fiókhoz kötött fióknál elhagyható: ott a
    /// jelszó addig véletlen érték volt). A régi jelszóval indult többi munkamenet ezzel érvénytelen lesz
    /// (`authenticatedUser`: a munkamenet a jelszó hash-ével azonosít). Hibás jelenlegi jelszónál 403.
    package func changeOwnPassword(name: String, current: String?, newHash: String) throws -> User {
        // A bcrypt-ellenőrzés a záron kívül fut (lassú); a csere előtt a hash-t újra összeveti.
        guard let user = try user(named: name) else { throw Abort(.notFound) }
        if user.google == nil || !(current ?? "").isEmpty {
            guard let current, (1...72).contains(current.utf8.count), try Bcrypt.verify(current, created: user.passwordHash) else {
                throw Abort(.forbidden, reason: "A jelenlegi jelszó hibás.")
            }
        }
        return try lock.withLock {
            var users = try readUsers()
            guard let index = users.firstIndex(where: { $0.name == name }), users[index].passwordHash == user.passwordHash else {
                throw Abort(.conflict, reason: "A fiók közben megváltozott; próbáld újra.")
            }
            users[index].passwordHash = newHash
            try writeUsers(users)
            var updated = users[index]
            updated.avatar = user.avatar
            updated.color = user.color
            return updated
        }
    }

    /// Saját Google-fiók összekötése (Fiókom): `email` a Google-től igazolt cím. Ha a cím már másik fiókhoz tartozik: 409.
    package func linkOwnGoogle(name: String, email raw: String, subject: String? = nil) throws -> User {
        guard let email = try normalizedGoogleEmail(raw) else { throw Abort(.badRequest) }
        return try lock.withLock {
            var users = try readUsers()
            guard let index = users.firstIndex(where: { $0.name == name }) else { throw Abort(.notFound) }
            if users.contains(where: { $0.name != name && ($0.google == email || (subject != nil && $0.googleSubject == subject)) }) {
                throw Abort(.conflict, reason: "A(z) \(email) Google-fiók már egy másik felhasználóhoz tartozik.")
            }
            let changed = users[index].google != email
            users[index].google = email
            users[index].googleSubject = subject
            if changed { users[index].googlePicture = nil }
            try writeUsers(users)
            if changed { try clearPhotoLocked(name) }
            return users[index]
        }
    }

    /// Saját Google-fiók leválasztása (Fiókom): a jelenlegi jelszó kell, hogy a fiók jelszóval belépve megmaradjon
    /// (Google-lal létrehozott fióknak addig nincs ismert jelszava). Hibás jelszónál 403.
    package func unlinkOwnGoogle(name: String, current: String) throws -> User {
        guard let user = try user(named: name) else { throw Abort(.notFound) }
        guard (1...72).contains(current.utf8.count), try Bcrypt.verify(current, created: user.passwordHash) else {
            throw Abort(.forbidden, reason: "A jelszó hibás. Ha nincs jelszavad, előbb állíts be egyet (Jelszó módosítása).")
        }
        return try lock.withLock {
            var users = try readUsers()
            guard let index = users.firstIndex(where: { $0.name == name }) else { throw Abort(.notFound) }
            users[index].google = nil
            users[index].googleSubject = nil
            users[index].googlePicture = nil
            try writeUsers(users)
            try clearPhotoLocked(name)
            return users[index]
        }
    }

    /// A Google-fiók e-mail-címe alapján keresi a fiókot (a cím egy fiókhoz tartozhat).
    /// A Google-belépés fiókja. `subject`: az ID token `sub` mezője (a Google-fiók állandó azonosítója). Ha a fióknál már
    /// rögzítve van, csak ugyanaz az azonosító léphet be (a cím másé lett: nincs fiók); ha még nincs, most rögzül. Az
    /// azonosítóval talált fiók címe a Google által most igazolt címre frissül (a Google-fiók címe megváltozhat).
    package func user(google email: String, subject: String? = nil) throws -> User? {
        guard let email = try? normalizedGoogleEmail(email) else { return nil }
        let subject = subject.flatMap { $0.isEmpty ? nil : $0 }
        return try lock.withLock {
            var settings = try readSettings()
            var users = settings.users ?? []
            let index: Int
            if let subject, let found = users.firstIndex(where: { $0.googleSubject == subject }) {
                index = found
                // A Google-fiók címe megváltozott: a fiók az új, igazolt címet kapja (ha az nem másé).
                if users[index].google != email, !users.contains(where: { $0.name != users[index].name && $0.google == email }) {
                    users[index].google = email
                    try writeUsers(users)
                }
            } else if let found = users.firstIndex(where: { $0.google == email }) {
                index = found
                if let subject {
                    // A címhez már másik Google-fiók tartozott: ez nem léphet be helyette.
                    guard users[index].googleSubject == nil else { return nil }
                    users[index].googleSubject = subject
                    try writeUsers(users)
                }
            } else { return nil }
            settings.users = users
            var user = users[index]
            user.avatar = settings.preferences?[user.name]?.avatar
            user.photo = settings.preferences?[user.name]?.photo
            user.displayName = settings.preferences?[user.name]?.displayName
            user.color = settings.color(for: user.name)
            return user
        }
    }

    /// `google`: `nil` = a hozzárendelt Google-fiók változatlan; `.some(nil)` vagy üres szöveg = leválasztás;
    /// e-mail-cím = hozzárendelés. Új fiók jelszó nélkül csak Google-fiókkal hozható létre (ekkor a jelszavas
    /// belépés egy véletlen, senki által nem ismert jelszó miatt nem használható, amíg az admin nem ad jelszót).
    package func setUser(name: String, role: Role, passwordHash: String?, google: String?? = nil, initialOnly: Bool = false) throws {
        guard validUserName(name) else {
            throw Abort(.unprocessableEntity, reason: "A felhasználónév ékezet nélküli betűket, számokat és kötőjelet tartalmazhat.")
        }
        let requested = try google.map { try $0.flatMap(normalizedGoogleEmail) }
        try lock.withLock {
            var users = try readUsers()
            if initialOnly && !users.isEmpty { throw Abort(.conflict) }
            let existing = users.first { $0.name == name }
            // Új fiók: legfeljebb 12 karakter, és kis- és nagybetűtől függetlenül sem egyezhet meglévő névvel.
            if existing == nil {
                try checkNewUserName(name)
                if users.contains(where: { sameUserName($0.name, name) }) {
                    throw Abort(.conflict, reason: "Ez a felhasználónév (kis- és nagybetűtől függetlenül) már foglalt.")
                }
            }
            if existing == nil, trackGroupNamesLocked().contains(where: { sameUserName($0, name) }) {
                throw Abort(.unprocessableEntity, reason: "Ilyen nevű csoport van egy projekt Logjában; válassz más felhasználónevet.")
            }
            let email = requested ?? existing?.google
            if let email, users.contains(where: { $0.name != name && $0.google == email }) {
                throw Abort(.conflict, reason: "Ez a Google-fiók már egy másik felhasználóhoz tartozik.")
            }
            guard let hash = try passwordHash ?? existing?.passwordHash
                    ?? (email == nil ? nil : Bcrypt.hash(Data([UInt8].random(count: 32)).base64EncodedString())) else {
                throw Abort(.unprocessableEntity, reason: "Az új fiókhoz jelszót vagy Google-fiókot kell megadni.")
            }
            users.removeAll { $0.name == name }
            // Az azonosító csak változatlan címnél marad meg (új címnél az első belépés rögzíti).
            let subject = email != nil && email == existing?.google ? existing?.googleSubject : nil
            var updated = User(name: name, role: role, passwordHash: hash, google: email, googleSubject: subject)
            let sameGoogle = email != nil && email == existing?.google
            updated.googlePicture = sameGoogle ? existing?.googlePicture : nil
            users.append(updated)
            try writeUsers(users)
            // Leválasztott vagy másik Google-fiók: a régi fiók képe nem maradhat.
            if existing?.google != nil, !sameGoogle { try clearPhotoLocked(name) }
        }
    }

    // MARK: Adminisztrátori jelzések

    /// Az admin oldal megnyitása: az eddig beérkezett JavaScript-jóváhagyási kérelmek olvasottak (`UserPreferences.adminSeen`).
    package func markAdminSeen(_ name: String, now: Date = Date()) throws {
        try lock.withLock {
            var settings = try readSettings()
            guard settings.users?.contains(where: { $0.name == name }) == true else { return }
            var entries = settings.preferences ?? [:]
            entries[name, default: UserPreferences()].adminSeen = now.timeIntervalSince1970
            settings.preferences = entries
            try saveSiteSettings(settings)
        }
    }

    /// Az adminokra váró teendők, fajtánként egy jelzés (ami nem áll fenn, az nincs a listában). `viewer`: a néző admin – a
    /// JavaScript-kérelmek közül csak az admin oldal utolsó megnyitása óta érkezettek számítanak (`markAdminSeen`).
    package func adminMessages(for viewer: String? = nil, now: Date = Date()) throws -> [AdminMessage] {
        let settings = try lock.keepingLive { try readSettings() }
        var messages: [AdminMessage] = []
        let pending = liveRequests(settings, now: now).count
        if pending > 0 {
            messages.append(AdminMessage(kind: .accessRequests, count: pending,
                                         text: "\(pending) hozzáférési kérelem vár elbírálásra", link: "/admin#access-requests"))
        }
        let seen = viewer.flatMap { settings.preferences?[$0]?.adminSeen } ?? 0
        let scripts = webScripts.pending().filter { $0.date > seen }.count
        if scripts > 0 {
            messages.append(AdminMessage(kind: .webScripts, count: scripts,
                                         text: "\(scripts) weboldal projektjének engedélye nincs beállítva (JavaScript, külső elérés)", link: "/admin#project-permissions"))
        }
        if let disk = alerts.disk(now: now), SystemAlerts.isLow(disk) {
            messages.append(AdminMessage(kind: .lowDisk, count: 1, text: "Kevés a szabad lemezterület: \(SystemAlerts.describe(disk))", link: "/admin#system"))
        }
        let failures = alerts.saveFailures.count
        if failures > 0 {
            // A lista a szinkronjelzéseket is hordozza (SystemAlerts.recordNotice): a szöveg azt nevezi meg, ami benne van.
            let notices = alerts.saveFailures.filter(\.notice).count
            let text = notices == 0 ? "\(failures) sikertelen mentés" : notices == failures ? "\(failures) szinkronjelzés" : "\(failures) mentési hiba és szinkronjelzés"
            messages.append(AdminMessage(kind: .saveFailures, count: failures, text: text, link: "/admin#system"))
        }
        return messages
    }

    // MARK: Hozzáférés-kérés Google-fiókkal

    /// Ennyi ideig él egy elbírálatlan kérelem, és ennyi függő kérelem lehet egyszerre.
    static let accessRequestLifetime: Double = 30 * 24 * 3600
    static let accessRequestLimit = 50

    private func liveRequests(_ settings: SiteSettings, now: Date) -> [AccessRequest] {
        (settings.accessRequests ?? []).filter { $0.date > now.timeIntervalSince1970 - Self.accessRequestLifetime }
    }

    private func requestState(_ email: String, in settings: SiteSettings, now: Date) -> AccessRequestState {
        guard settings.googleAccess?.allows(email) == true else { return .closed }
        if settings.rejectedGoogle?.contains(email) == true { return .rejected }
        if let request = liveRequests(settings, now: now).first(where: { $0.email == email }) { return .pending(request) }
        return .open
    }

    package func accessRequestState(email: String, now: Date = Date()) throws -> AccessRequestState {
        guard let email = try? normalizedGoogleEmail(email) else { return .closed }
        return try lock.withLock { requestState(email, in: try readSettings(), now: now) }
    }

    /// A függő kérelmek (a legrégebbi elöl) és az elutasított címek az adminoldalhoz.
    package func accessRequests(now: Date = Date()) throws -> (pending: [AccessRequest], rejected: [String]) {
        try lock.withLock {
            let settings = try readSettings()
            return (liveRequests(settings, now: now).sorted { $0.date < $1.date }, (settings.rejectedGoogle ?? []).sorted())
        }
    }

    /// Kérelem beadása a Google által igazolt címmel; címenként egy kérelem él (az új a régit váltja).
    package func requestAccess(email raw: String, name: String, picture: String? = nil, now: Date = Date()) throws {
        guard let email = try normalizedGoogleEmail(raw) else { throw Abort(.badRequest) }
        try checkNewUserName(name)
        try lock.withLock {
            var settings = try readSettings()
            let users = settings.users ?? []
            guard !users.contains(where: { $0.google == email }) else { throw Abort(.conflict, reason: "Ehhez a Google-fiókhoz már tartozik fiók.") }
            switch requestState(email, in: settings, now: now) {
            case .closed: throw Abort(.forbidden, reason: "Ezzel a Google-fiókkal nem kérhető hozzáférés.")
            case .rejected: throw Abort(.forbidden, reason: "A kérelmedet az adminisztrátor elutasította.")
            case .open, .pending: break
            }
            guard !users.contains(where: { sameUserName($0.name, name) }) else {
                throw Abort(.unprocessableEntity, reason: "Ez a felhasználónév már foglalt, válassz másikat.")
            }
            var requests = liveRequests(settings, now: now).filter { $0.email != email }
            guard requests.count < Self.accessRequestLimit else {
                throw Abort(.tooManyRequests, reason: "Most túl sok kérelem vár elbírálásra. Próbáld később, vagy szólj az adminisztrátornak.")
            }
            requests.append(AccessRequest(email: email, name: name, date: now.timeIntervalSince1970, picture: picture))
            settings.accessRequests = requests
            try saveSiteSettings(settings)
        }
    }

    /// Jóváhagyás: új fiók jön létre a megadott névvel és szerepkörrel (jelszó nélkül, csak Google-belépéssel),
    /// vagy ha a név egy meglévő, Google-fiók nélküli felhasználóé, a cím hozzá kapcsolódik (a szerepköre marad).
    /// Válasz: a kérelem Google-profilképének címe (ha volt), hogy a hívó letölthesse.
    @discardableResult
    package func approveAccess(email raw: String, name: String, role: Role, now: Date = Date()) throws -> String? {
        guard let email = try normalizedGoogleEmail(raw) else { throw Abort(.badRequest) }
        guard validUserName(name) else {
            throw Abort(.unprocessableEntity, reason: "A felhasználónév ékezet nélküli betűket, számokat és kötőjelet tartalmazhat.")
        }
        return try lock.withLock {
            var users = try readUsers()
            guard let request = liveRequests(try readSettings(), now: now).first(where: { $0.email == email }) else {
                throw Abort(.notFound, reason: "A kérelem már nem található.")
            }
            guard !users.contains(where: { $0.google == email }) else { throw Abort(.conflict, reason: "Ehhez a Google-fiókhoz már tartozik fiók.") }
            if let index = users.firstIndex(where: { $0.name == name }) {
                guard users[index].google == nil else {
                    throw Abort(.conflict, reason: "Ehhez a felhasználóhoz már másik Google-fiók tartozik.")
                }
                users[index].google = email
            } else {
                try checkNewUserName(name)
                guard !users.contains(where: { sameUserName($0.name, name) }) else {
                    throw Abort(.conflict, reason: "Ez a felhasználónév (kis- és nagybetűtől függetlenül) már foglalt.")
                }
                guard !trackGroupNamesLocked().contains(where: { sameUserName($0, name) }) else {
                    throw Abort(.unprocessableEntity, reason: "Ilyen nevű csoport van egy projekt Logjában; válassz más felhasználónevet.")
                }
                let hash = try Bcrypt.hash(Data([UInt8].random(count: 32)).base64EncodedString())
                users.append(User(name: name, role: role, passwordHash: hash, google: email))
            }
            try writeUsers(users)
            return request.picture
        }
    }

    /// Elutasítás: a kérelem törlődik, és a cím nem kérhet újra, amíg az admin fel nem oldja.
    package func rejectAccess(email raw: String) throws {
        guard let email = try normalizedGoogleEmail(raw) else { throw Abort(.badRequest) }
        try lock.withLock {
            var settings = try readSettings()
            settings.accessRequests?.removeAll { $0.email == email }
            var rejected = (settings.rejectedGoogle ?? []).filter { $0 != email }
            rejected.append(email)
            settings.rejectedGoogle = Array(rejected.suffix(500))
            try saveSiteSettings(settings)
        }
    }

    /// Az elutasítás feloldása: a cím újra kérhet hozzáférést.
    package func forgetRejectedAccess(email raw: String) throws {
        guard let email = try normalizedGoogleEmail(raw) else { throw Abort(.badRequest) }
        try lock.withLock {
            var settings = try readSettings()
            settings.rejectedGoogle?.removeAll { $0 == email }
            try saveSiteSettings(settings)
        }
    }

    package func removeUser(named name: String) throws {
        try lock.withLock {
            let users = try readUsers()
            guard users.contains(where: { $0.name == name }) else { throw Abort(.notFound) }
            let remaining = users.filter { $0.name != name }
            guard remaining.contains(where: { $0.role == .admin }) else { throw Abort(.unprocessableEntity) }
            var changed: [(URL, DocumentPolicy)] = []
            func removeMemberships(in directory: URL) throws {
                let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
                let entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
                for folder in entries {
                    let info = try folder.resourceValues(forKeys: keys)
                    guard info.isDirectory == true, info.isSymbolicLink != true else { continue }
                    let file = try settingsURL(folder)
                    guard files.fileExists(atPath: file.path) else { continue }
                    let previous = try JSONDecoder().decode(DocumentPolicy.self, from: Data(contentsOf: file))
                    var next = previous
                    if next.owner == name { next.owner = nil }
                    next.editors?.removeAll { $0 == name }
                    if next != previous {
                        try write(next, to: file)
                        changed.append((file, previous))
                    }
                    try removeMemberships(in: folder)
                }
            }
            do {
                try removeMemberships(in: root)
                try writeUsers(remaining)
                try? clearPhotoLocked(name)
            } catch {
                for (file, previous) in changed.reversed() { try write(previous, to: file) }
                throw error
            }
        }
    }

    private var settingsFile: URL { root.appendingPathComponent(".settings.json") }

    /// A szerveres raszterezés szerverszintű kapcsolója (Admin panel).
    /// Indításkor: a tárolt korlátok érvényesítése a renderelőn.
    package func applyRasterLimits() {
        lock.withLock {
            let settings = try? readSettings()
            ServerRaster.shared.setLimits(processes: settings?.rasterProcesses, queue: settings?.rasterQueue)
        }
    }
    package func setServerRaster(_ on: Bool, processes: Int? = nil, queue: Int? = nil) throws {
        try lock.withLock {
            try rejectLink(settingsFile)
            var next = try readSettings()
            next.serverRaster = on ? true : nil
            // A korlátok: az alapérték nem tárolódik; érvénytelen érték a határok közé kerül.
            if let processes { let value = min(ServerRaster.processCeiling, max(1, processes)); next.rasterProcesses = value == ServerRaster.processLimit ? nil : value }
            if let queue { let value = min(ServerRaster.queueCeiling, max(1, queue)); next.rasterQueue = value == ServerRaster.queueLimit ? nil : value }
            ServerRaster.shared.setLimits(processes: next.rasterProcesses, queue: next.rasterQueue)
            try saveSiteSettings(next)
        }
    }

    /// A szerveres raszterezés állapota egy projektben: `site` – a szerverszintű kapcsoló, `project` – az Admin engedélye.
    /// A projekt bejelentkezés nélkül is olvasható-e: a vendég olvashatja, nincs jelszava, és az oldal nem kér belépést.
    /// Ilyenkor a fájljai és weboldalai `set_public` nélkül is bárkinek megnyílnak (az MCP jelzi az AI-nak).
    package func projectOpenToGuests(_ project: String) -> Bool {
        lock.withLock {
            guard (try? readSettings().requireLogin) == false,
                  !project.isEmpty, !project.hasPrefix("."), !project.contains("/"), !project.contains("\\"),
                  let url = try? settingsURL(root.appendingPathComponent(project, isDirectory: true)),
                  files.fileExists(atPath: url.path), let rule = try? readPolicy(url) else { return false }
            return rule.guestReadable == true && rule.passwordHash == nil
        }
    }

    package func serverRaster(project: String) -> (site: Bool, project: Bool) {
        lock.keepingLive {
            let site = (try? readSettings().serverRaster) == true
            guard !project.isEmpty, !project.hasPrefix("."), !project.contains("/"), !project.contains("\\"),
                  let url = try? settingsURL(root.appendingPathComponent(project, isDirectory: true)),
                  files.fileExists(atPath: url.path), let rule = try? readPolicy(url) else { return (site, false) }
            return (site, rule.serverRaster == true)
        }
    }

    /// A külső AI (MCP) elérheti-e a projektet (a projekt beállítása; alapból igen). Nem létező projektnél hamis.
    package func mcpEnabled(project: String) -> Bool {
        lock.keepingLive {
            guard !project.isEmpty, !project.hasPrefix("."), !project.contains("/"), !project.contains("\\"),
                  let url = try? settingsURL(root.appendingPathComponent(project, isDirectory: true)),
                  files.fileExists(atPath: url.path), let rule = try? readPolicy(url) else { return false }
            return rule.mcpOff != true
        }
    }

    /// Az Admin panel listája: minden projekt (fizikai név, megjelenített név) és az engedélyei (szerveres kép, JavaScript).
    package func rasterProjects() -> [(name: String, title: String, allowed: Bool, web: WebPermission.Set?)] {
        lock.withLock {
            let names = ((try? files.contentsOfDirectory(atPath: root.path)) ?? []).filter { name in
                guard !name.hasPrefix("."), !name.hasPrefix("_") else { return false }
                var folder: ObjCBool = false
                return files.fileExists(atPath: root.appendingPathComponent(name).path, isDirectory: &folder) && folder.boolValue
            }
            return names.map { name in
                let url = root.appendingPathComponent(name).appendingPathComponent(".settings.json")
                let rule = files.fileExists(atPath: url.path) ? try? readPolicy(url) : nil
                return (name, rule?.title ?? name, rule?.serverRaster == true, rule?.webPermissions)
            }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }

    func readSettings() throws -> SiteSettings {
        try rejectLink(settingsFile)
        guard files.fileExists(atPath: settingsFile.path) else { return SiteSettings() }
        return try cached(settingsFile, in: &settingsCache) { try JSONDecoder().decode(SiteSettings.self, from: $0) }
    }

    // MARK: Memóriabeli gyorsítótár
    // A munkalapok, a mappánkénti házirendek és a webhely-beállítások dekódolt (és validált) példánya a fájl
    // módosítási ideje és mérete szerint érvényes. Az adatkönyvtárat egyelőre csak a szerver írja; ha kézzel
    // módosul, a megváltozott időbélyeg miatt újraolvasódik. A tárolón keresztüli írás azonnal érvényteleníti.
    // Minden hozzáférés a tároló zárja alatt történik.
    private struct FileStamp: Equatable { let modified: Date?; let size: Int? }
    private var sheetCache: [String: (stamp: FileStamp, value: Worksheet)] = [:]
    private var liveSheets: [String: LiveSheet] = [:]
    private var policyCache: [String: (stamp: FileStamp, value: DocumentPolicy)] = [:]
    private var settingsCache: [String: (stamp: FileStamp, value: SiteSettings)] = [:]
    /// Kérések közötti gyorsítótár projektenként (ProjectMemo).
    let projectMemo = ProjectMemo()
    /// Fájlok előfordulása a projekt lapjain (UsageIndex.swift).
    let usageBook = UsageBook()

    private func stamp(_ url: URL) -> FileStamp? {
        if let known = scan?.stamps[url.path] { return known.map { FileStamp(modified: $0.modified, size: $0.size) } }
        let found = Self.plainStamp(url)
        scan?.stamps[url.path] = .some(found.map { (modified: $0.modified, size: $0.size) })
        return found
    }

    /// A fájl bélyege a tároló állapota nélkül (zár nélkül is hívható).
    private static func plainStamp(_ url: URL) -> FileStamp? {
        // lstat: az attributesOfItem a kiterjesztett attribútumokat is beolvasná (listxattr / getxattr) – laponként fölösleges.
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        #if canImport(Darwin)
        let time = info.st_mtimespec
        #else
        let time = info.st_mtim
        #endif
        return FileStamp(modified: Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1e9), size: Int(info.st_size))
    }

    /// Lapfájl beolvasása a gyorsítótárba a közös zár NÉLKÜL: a fájl olvasása, a JSON értelmezése és a lap ellenőrzése
    /// (nagy lapnál több tíz – terhelt gépen több száz – ms) így nem tartja fel a többi kérést; a zár csak a
    /// gyorsítótár megnézésére és a beírásra kell. Ha a lap élő, már bent van, közben megváltozott, vagy napló áll
    /// mellette (annak visszajátszása a zár alatti olvasás dolga: `recoverJournal`), nem történik semmi – a zár alatti
    /// `read` ugyanazt adja, csak lassabban. Hívja: a lap betöltése (`load`) a zár előtt, és az indulás utáni
    /// előmelegítés (`warmSheets`).
    func warm(_ url: URL) {
        let key = url.standardizedFileURL.path
        let journal = journalFile(url)
        guard let before = Self.plainStamp(url), !FileManager.default.fileExists(atPath: journal.path) else { return }
        let missing = lock.keepingLive { liveSheets[key] == nil && sheetCache[key]?.stamp != before }
        guard missing, let data = try? Data(contentsOf: url), let sheet = try? Worksheet.decodeFile(data),
              sheet.schemaVersion == Worksheet.currentSchema, (try? sheet.validate()) != nil else { return }
        lock.keepingLive {
            guard liveSheets[key] == nil, sheetCache[key]?.stamp != before, Self.plainStamp(url) == before,
                  !FileManager.default.fileExists(atPath: journal.path) else { return }
            if sheetCache.count > 1_000 { sheetCache.removeAll() }
            sheetCache[key] = (before, sheet)
        }
    }

    /// Indulás után, háttérszálon: az adatmappa minden lapja a gyorsítótárba kerül (`warm`), hogy az újraindulás utáni
    /// első oldalbetöltések – az oldaltérkép, a főoldal, a lapok megnyitása; újraindulás után minden nyitott lap magától
    /// újratölt – ne a közös zár alatt olvassák és értelmezzék a lapokat (2026-12-13: a Fedora-próbán egy mentés
    /// 638 ms-ot várt emiatt a közös zárra, 45 mp-cel az újraindulás után). Legfeljebb 1000 lap (a gyorsítótár kerete).
    package func warmSheets() {
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return }
        var count = 0
        for case let url as URL in walker {
            // A .web mappák (weboldal-csomagok) belsejében nincs lap: a bejárásuk fölösleges.
            if url.pathExtension == "web" { walker.skipDescendants(); continue }
            guard url.pathExtension == "thnode" else { continue }
            warm(url)
            count += 1
            if count >= 1_000 { break }
        }
    }

    private func cached<Value>(_ url: URL, in cache: inout [String: (stamp: FileStamp, value: Value)],
                               decode: (Data) throws -> Value) throws -> Value {
        let key = url.standardizedFileURL.path
        let current = stamp(url)
        if let current, let hit = cache[key], hit.stamp == current { return hit.value }
        let value = try decode(Data(contentsOf: url))
        if cache.count > 1_000 { cache.removeAll() }
        if let current { cache[key] = (current, value) }
        return value
    }

    private func invalidate(_ url: URL) {
        let key = url.standardizedFileURL.path
        sheetCache.removeValue(forKey: key)
        policyCache.removeValue(forKey: key)
        settingsCache.removeValue(forKey: key)
    }

    func readPolicy(_ url: URL) throws -> DocumentPolicy {
        try cached(url, in: &policyCache) { try JSONDecoder().decode(DocumentPolicy.self, from: $0) }
    }

    func readUsers() throws -> [User] {
        try readSettings().users ?? []
    }

    func writeUsers(_ users: [User]) throws {
        guard users.contains(where: { $0.role == .admin }) else {
            throw Abort(.unprocessableEntity, reason: "Legalább egy adminisztrátori fióknak meg kell maradnia.")
        }
        var settings = try readSettings()
        settings.users = users
        // Amelyik Google-fiók már egy felhasználóé, ahhoz nem tartozhat függő kérelem vagy elutasítás.
        let linked = Set(users.compactMap(\.google))
        settings.accessRequests?.removeAll { linked.contains($0.email) }
        settings.rejectedGoogle?.removeAll { linked.contains($0) }
        try saveSiteSettings(settings)
    }

    func saveSiteSettings(_ settings: SiteSettings) throws {
        invalidate(settingsFile)
        defer { invalidate(settingsFile) }
        try encoder.encode(settings).write(to: settingsFile, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settingsFile.path)
    }

    func read(_ url: URL) throws -> Worksheet {
        let key = url.standardizedFileURL.path
        if let live = liveSheets[key] {
            // Az élő lap addig érvényes, amíg a fájlja az, amire épült; kívülről módosított fájlnál a külső változat nyer.
            if stamp(url) == live.base { return live.value }
            abandonLive(key, url: url)
        } else if sheetCache[key] == nil {
            recoverJournal(url)
        }
        guard exists(url) else { throw Abort(.notFound, reason: "A munkalap nem található.") }
        return try cached(url, in: &sheetCache) { data in
            let worksheet = try Worksheet.decodeFile(data)
            guard worksheet.schemaVersion == Worksheet.currentSchema else {
                throw Abort(.unprocessableEntity, reason: "Régi formátumú munkalap (\(worksheet.schemaVersion). verzió). Az új objektumtípusok miatt nem tölthető be; törölhető.")
            }
            try worksheet.validate()
            return worksheet
        }
    }

    func write(_ value: some Encodable, to url: URL) throws {
        // Írásnál az olvasási menet megjegyzett adatai elavulhatnak (a menet csak olvasó műveletekre való; biztonsági háló).
        if scan != nil { scan = Scan() }
        invalidate(url)
        defer { invalidate(url) }
        do { try (encoder.encode(value) + Data([10])).write(to: url, options: .atomic) }
        catch { alerts.recordSaveFailure(url, error); throw error }
        // A teljes írás az élő lapot és a naplóját fölöslegessé teszi (a kiírt érték az élő lapból készült).
        if liveSheets.removeValue(forKey: url.standardizedFileURL.path) != nil { try? files.removeItem(at: journalFile(url)) }
    }

    // MARK: Élő lap és napló (docs/szinkron-modositasok-plan.md, 4. fázis)
    // Nyitott szobában a mentés nem írja ki a teljes lapot: az új lap a memóriában érvényes (`liveSheets`, a `read` ezt
    // adja), a különbsége pedig egy sorként a lap melletti naplóba kerül (`.<lap>.thnode.journal`). A teljes írás
    // (`flushLive`) csak szükség esetén történik meg: a szoba bezárásakor, leálláskor, nagy naplónál, hosszú szünet
    // (`liveIdle`) vagy hosszú folyamatos szerkesztés (`liveMaxAge`) után, és a tároló minden más (nem forró) művelete
    // előtt (StoreLock.withLock) – így a fájlokkal dolgozó műveletek (másolás, áthelyezés, export, bélyegkép) mindig a
    // mostani állapotot találják. Összeomlás után az első olvasás a naplót a fájlra játssza (`recoverJournal`).
    // Az élő lapok nyilvántartása a tároló zárja alatt változik; a napló sorának fájlírása azon kívül (`appendJournal`).
    private struct LiveSheet {
        var value: Worksheet
        /// A lapfájl bélyege, amire az élő lap épül (a napló első sora is ezt rögzíti).
        let base: FileStamp
        let since = Date()
        var touched = Date()
        var lines = 0
        var bytes = 0
        /// A szünetet figyelő időzítő esedékessége (laponként egy időzítő él; nil: nincs).
        var watch: Date?
    }

    private func journalFile(_ url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".journal")
    }

    /// A napló első sora: melyik fájlállapotra épül (méret, módosítási idő, lapsorszám).
    private struct JournalHeader: Codable {
        var journal = 1
        let revision: Int
        let size: Int?
        let modified: Double?
    }

    /// Az élő lap rögzítése a memóriában (mentés a fájl kiírása nélkül). false: nem lehet (nincs fájl), a hívó kiírja.
    private func holdLive(_ sheet: Worksheet, at url: URL) -> Bool {
        let key = url.standardizedFileURL.path
        if scan != nil { scan = Scan() }
        if liveSheets[key] != nil {
            liveSheets[key]?.value = sheet
            liveSheets[key]?.touched = Date()
            return true
        }
        guard let base = stamp(url) else { return false }
        liveNote("hold \(url.lastPathComponent) rev \(sheet.revision)")
        liveSheets[key] = LiveSheet(value: sheet, base: base)
        return true
    }

    /// Az élő lap utolsó mentésének különbsége a naplóba (a `deferred` mentés után a hívó hívja). Ha a napló nem írható,
    /// vagy túl nagyra nőtt, a teljes lap íródik ki.
    ///
    /// A sor kódolása és a fájlírás a tároló zárja NÉLKÜL történik (a hívó a lap saját zárját tartja, így egy lap sorai
    /// nem keverednek): a közös zár alatt csak a nyilvántartás frissül. Ha közben egy másik művelet a teljes lapot kiírta
    /// (és a naplót törölte), a sor fölösleges: a kiírt lap már tartalmazza.
    package func appendJournal(_ path: WorksheetPath, patch: WorksheetPatch) {
        // A lap saját mezőinek változása (cím, háttér, téma: ritka) azonnal a fájlba kerül: a listák és az oldaltérkép a
        // fájl (a mappa) változásából veszik észre.
        guard let from = patch.from, patch.sheet == nil else { return flushLive(path) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let line = try? encoder.encode(patch) + Data([10]) else { return flushLive(path) }
        // 1. A zár alatt: a nyilvántartás; nagyra nőtt vagy régi naplónál a teljes írás (utána, a záron kívül).
        var full = false
        let step = lock.keepingLive { () -> (journal: URL, header: Data?)? in
            guard let url = try? worksheetURL(path) else { return nil }
            let key = url.standardizedFileURL.path
            guard var live = liveSheets[key] else { return nil }
            guard live.value.revision == patch.rev else { full = true; return nil }
            var header: Data?
            if live.lines == 0 {
                header = (try? JSONEncoder().encode(JournalHeader(revision: from, size: live.base.size, modified: live.base.modified?.timeIntervalSince1970))).map { $0 + Data([10]) }
                guard header != nil else { full = true; return nil }
            }
            live.lines += 1
            live.bytes += line.count + (header?.count ?? 0)
            live.touched = Date()
            let due = live.touched.addingTimeInterval(liveIdle)
            let watch = live.watch.map { due < $0 } ?? true
            if watch { live.watch = due }
            liveSheets[key] = live
            if live.lines >= liveMaxLines || live.bytes >= liveMaxBytes || Date().timeIntervalSince(live.since) >= liveMaxAge {
                full = true
                return nil
            }
            if watch { watchIdle(key, due: due) }
            return (journalFile(url), header)
        }
        guard let step else { if full { flushLive(path) }; return }
        // 2. A zár nélkül: a sor a naplófájl végére (az első sor előtt a fejléc, új fájlba).
        do {
            if let header = step.header { try header.write(to: step.journal, options: .atomic) }
            let handle = try FileHandle(forWritingTo: step.journal)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        } catch {
            // Nem írható napló: a teljes lap íródik ki (ha közben már kiíródott, nincs teendő).
            flushLive(path)
        }
    }

    /// Egy lap teljes kiírása, ha van függő (csak a naplóban lévő) módosítása.
    package func flushLive(_ path: WorksheetPath) {
        guard let key = lock.keepingLive({ (try? worksheetURL(path))?.standardizedFileURL.path }) else { return }
        flushOutside(only: key)
        // Ami így nem sikerült (közben új mentés jött, vagy a fájl nem írható): a zár alatt, a hiba jelzésével.
        lock.keepingLive { flushLive(key, url: URL(fileURLWithPath: key)) }
    }

    /// A függő élő lapok (`only`: egyetlen lap) teljes kiírása úgy, hogy a nehéz rész – a lap kódolása és a fájl megírása –
    /// a tároló zárja NÉLKÜL fut: a lap egy ideiglenes fájlba készül, a zár alatt már csak a helyére kerül (átnevezés),
    /// ha közben az élő lap és a lapfájl nem változott. Egyszerre egy ilyen kiírás fut (`flushGate`). Ami kimarad (közben
    /// új mentés érkezett, hiba), az függőben marad: a hívó vagy a következő alkalom a zár alatt írja ki.
    private func flushOutside(only: String? = nil) {
        guard lock.keepingLive({ only.map { liveSheets[$0] != nil } ?? !liveSheets.isEmpty }) else { return }
        flushGate.lock()
        defer { flushGate.unlock() }
        let pending = lock.keepingLive { liveSheets.filter { only == nil || $0.key == only }.map { (key: $0.key, value: $0.value.value, base: $0.value.base) } }
        guard !pending.isEmpty else { return }
        let writer = JSONEncoder()
        writer.outputFormatting = encoder.outputFormatting
        for item in pending {
            let url = URL(fileURLWithPath: item.key)
            let temp = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".write-" + UUID().uuidString)
            guard let data = try? writer.encode(item.value) + Data([10]), (try? data.write(to: temp)) != nil else {
                try? files.removeItem(at: temp)
                continue
            }
            // A gyorsítótárból kikerülő régi lap felszabadítása (nagy lapnál sok ezer objektum) a záron kívül történik.
            var retired: Any?
            let placed = lock.keepingLive { () -> Bool in
                guard let live = liveSheets[item.key], live.base == item.base, live.value.revision == item.value.revision,
                      stamp(url) == live.base else { return false }
                if scan != nil { scan = Scan() }
                retired = sheetCache[item.key]
                invalidate(url)
                guard rename(temp.path, url.path) == 0 else { return false }
                liveNote("write \(url.lastPathComponent) rev \(live.value.revision), \(live.lines) sor (záron kívül)")
                liveSheets.removeValue(forKey: item.key)
                try? files.removeItem(at: journalFile(url))
                // A kiírt érték marad a gyorsítótárban (nem kell a fájlt újra beolvasni és ellenőrizni).
                if let fresh = stamp(url) { sheetCache[item.key] = (fresh, live.value) }
                return true
            }
            if !placed { try? files.removeItem(at: temp) }
            // Itt, a záron kívül engedi el (olvasás: a fordító nem tekinti kihasználatlannak).
            withExtendedLifetime(retired) {}
        }
    }
    private let flushGate = NSLock()

    /// A szünetet figyelő időzítő: laponként egy él (nem mentésenként egy), a lejártakor nézi meg, eltelt-e a csend.
    private func watchIdle(_ key: String, due: Date) {
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + max(0, due.timeIntervalSinceNow) + 0.05) { [weak self] in
            self?.flushIdle(key, due: due)
        }
    }

    /// A szerkesztés hosszú szünetében (az utolsó mentés óta `liveIdle` telt el) a teljes lap kiíródik; ha közben volt
    /// mentés, az időzítő a hátralévő időre újraindul.
    private func flushIdle(_ key: String, due: Date) {
        var expired = false
        lock.keepingLive {
            // Régi (közben lecserélt) időzítő, vagy a lap már kiíródott.
            guard let live = liveSheets[key], live.watch == due else { return }
            let rest = liveIdle - Date().timeIntervalSince(live.touched)
            if rest > 0.01 {
                let next = Date().addingTimeInterval(rest)
                liveSheets[key]?.watch = next
                watchIdle(key, due: next)
            } else {
                // Sikertelen írásnál a következő mentés indít új időzítőt.
                liveSheets[key]?.watch = nil
                expired = true
            }
        }
        if expired {
            flushOutside(only: key)
            lock.keepingLive { flushLive(key, url: URL(fileURLWithPath: key)) }
        }
    }

    /// Egy élő lap teljes kiírása (a zár alatt). Hiba esetén az élő lap és a naplója megmarad (a jelzés az adminnak megy).
    private func flushLive(_ key: String, url: URL) {
        guard let live = liveSheets[key] else { return }
        liveNote("write \(url.lastPathComponent) rev \(live.value.revision), \(live.lines) sor")
        // Kívülről módosított vagy törölt fájl: a külső állapot nyer (a törölt lap nem éled fel).
        guard stamp(url) == live.base else { abandonLive(key, url: url); return }
        do {
            try write(live.value, to: url)
            // A kiírt érték marad a gyorsítótárban (nem kell a fájlt újra beolvasni és ellenőrizni).
            if scan != nil { scan = Scan() }
            if let fresh = stamp(url) { sheetCache[key] = (fresh, live.value) }
        } catch {
            // A `write` jelezte a hibát; a következő alkalom újra próbálja.
        }
    }

    /// A tároló más művelete előtt: minden függő élő lap kiíródik (a zár alatt, StoreLock.withLock hívja).
    private func flushPending(for function: String) {
        guard !liveSheets.isEmpty else { return }
        liveNote("flush before \(function) (\(liveSheets.count))")
        for key in Array(liveSheets.keys) { flushLive(key, url: URL(fileURLWithPath: key)) }
    }
    /// Hibakereséshez (`THINKNODES_LIVE_LOG=1`): az élő lapok eseményei a hibakimenetre – ebből látszik, melyik
    /// tárolóművelet váltott ki teljes írást.
    private static let liveLog = ProcessInfo.processInfo.environment["THINKNODES_LIVE_LOG"] != nil
    private func liveNote(_ text: @autoclosure () -> String) {
        if Self.liveLog { FileHandle.standardError.write(Data(("live: " + text() + "\n").utf8)) }
    }

    /// Minden függő élő lap teljes kiírása (szoba bezárása, leállás, tesztek).
    package func flushLive() {
        lock.withLock {}
    }

    /// Van-e a lapnak még ki nem írt (csak a naplóban lévő) módosítása.
    package func livePending(_ path: WorksheetPath) -> Bool {
        lock.keepingLive { (try? worksheetURL(path)).map { liveSheets[$0.standardizedFileURL.path] != nil } ?? false }
    }

    /// A lapfájl az élő lap alatt megváltozott (kézi szerkesztés, visszaállítás mentésből): a külső változat nyer, az
    /// élő lap elvész, a naplója félrekerül (`.journal.stale`), az admin jelzést kap.
    private func abandonLive(_ key: String, url: URL) {
        guard let lost = liveSheets.removeValue(forKey: key) else { return }
        liveNote("abandon \(url.lastPathComponent) rev \(lost.value.revision)")
        setAside(journalFile(url), reason: "A lapfájl a szerkesztés közben kívülről megváltozott; a ki nem írt módosítások a félretett naplóban vannak.", sheet: url)
    }

    private func setAside(_ journal: URL, reason: String, sheet: URL) {
        let stale = journal.appendingPathExtension("stale")
        try? files.removeItem(at: stale)
        try? files.moveItem(at: journal, to: stale)
        alerts.recordSaveFailure(sheet, Abort(.conflict, reason: reason))
    }

    /// Összeomlás utáni helyreállítás: ha a lap mellett napló maradt, és arra a fájlállapotra épül, ami a lemezen van, a
    /// különbségei a fájlra kerülnek (teljes írás), és a napló megszűnik. A csonka utolsó sor (megszakadt írás) kimarad.
    private func recoverJournal(_ url: URL) {
        let journal = journalFile(url)
        guard files.fileExists(atPath: journal.path) else { return }
        liveNote("recover \(url.lastPathComponent)")
        guard let data = try? Data(contentsOf: journal), let fileData = try? Data(contentsOf: url),
              var sheet = try? Worksheet.decodeFile(fileData) else { return }
        var lines = data.split(separator: 10, omittingEmptySubsequences: true)[...]
        if scan != nil { scan = Scan() }
        let now = stamp(url)
        guard let first = lines.popFirst(), let header = try? JSONDecoder().decode(JournalHeader.self, from: Data(first)),
              header.revision == sheet.revision, header.size == now?.size,
              header.modified == now?.modified?.timeIntervalSince1970 else {
            // Üres napló, vagy a teljes írás megtörtént, csak a napló törlése maradt el (a fájl már tartalmazza): törölhető.
            let last = lines.reversed().lazy.compactMap { try? JSONDecoder().decode(WorksheetPatch.self, from: Data($0)) }.first?.rev
            if last.map({ $0 <= sheet.revision }) ?? true { try? files.removeItem(at: journal); return }
            setAside(journal, reason: "A lap mellett maradt napló nem ehhez a fájlállapothoz tartozik; félretéve.", sheet: url)
            return
        }
        let start = sheet.revision
        for line in lines {
            guard let patch = try? JSONDecoder().decode(WorksheetPatch.self, from: Data(line)), patch.from == sheet.revision,
                  let revision = patch.rev else { break }
            sheet = patch.applied(to: sheet)
            sheet.revision = revision
        }
        guard sheet.revision != start else { try? files.removeItem(at: journal); return }
        do {
            try sheet.validate()
            try (encoder.encode(sheet) + Data([10])).write(to: url, options: .atomic)
            invalidate(url)
            if scan != nil { scan = Scan() }
            try? files.removeItem(at: journal)
        } catch {
            setAside(journal, reason: "A lap naplója nem játszható vissza (\(error.localizedDescription)); félretéve.", sheet: url)
        }
    }

    func rejectLink(_ url: URL) throws {
        let link: Bool
        if let known = scan?.links[url.path] { link = known }
        else {
            // A szülőmappa hivatkozásainak neve (a mappa idejéhez kötve megjegyezve): útszintenként egy lemezhívás volt,
            // kérésenként sok. A nevek kis- és nagybetűtől és Unicode-alaktól függetlenül vetődnek össze (a macOS
            // fájlrendszere így keres): kétes esetben inkább tilt, hivatkozást soha nem enged át.
            let parent = url.deletingLastPathComponent()
            let fold = { (name: String) in name.precomposedStringWithCanonicalMapping.lowercased() }
            if let names = try? listings.links.value(parent.path, make: { () throws -> Set<String> in
                let keys: Set<URLResourceKey> = [.isSymbolicLinkKey]
                return Set(try files.contentsOfDirectory(at: parent, includingPropertiesForKeys: Array(keys), options: []).compactMap { entry in
                    (try? entry.resourceValues(forKeys: keys).isSymbolicLink) == true ? fold(entry.lastPathComponent) : nil
                })
            }) {
                link = names.contains(fold(url.lastPathComponent))
            } else {
                link = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
            }
            scan?.links[url.path] = link
        }
        if link { throw Abort(.notFound) }
    }
}

extension WorksheetStore {
    struct WebAccess {
        let admin: Bool
        let projectMember: Bool
        let projectOwner: Bool
        package var readable: Bool
        var publicRead: Bool
        /// A projektet magát olvashatja-e (a .web publikus jelzése nélkül is): a `../` fájlokhoz kell.
        var projectReadable = false
        var projectHash: String?
        var hashes: [String] = []

        mutating func protect(_ hash: String?) {
            if let hash {
                publicRead = false
                if !admin && !projectOwner { hashes.append(hash) }
            }
        }

        func authorize(_ user: User?, unlocks: Set<String>) throws {
            guard readable else { throw Abort(user == nil ? .unauthorized : .forbidden) }
            guard hashes.allSatisfy(unlocks.contains) else { throw Abort(.locked) }
        }

        /// A .web mappán kívüli (projektbeli) fájlokra a projekt saját olvasási joga vonatkozik.
        func authorizeProject(_ user: User?, unlocks: Set<String>) throws {
            guard projectReadable else { throw Abort(user == nil ? .unauthorized : .forbidden) }
            if let projectHash, !admin, !projectOwner, !unlocks.contains(projectHash) { throw Abort(.locked) }
        }

        func canManage(unlocks: Set<String>) -> Bool {
            readable && (admin || projectMember) && hashes.allSatisfy(unlocks.contains)
        }
    }

    struct WebContext {
        let directory: URL
        let policy: DocumentPolicy
        package let access: WebAccess
        package let manageable: Bool
    }

    private func webPolicy(at directory: URL) throws -> DocumentPolicy? {
        let url = try settingsURL(directory)
        guard files.fileExists(atPath: url.path) else { return nil }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey])
        guard info.isRegularFile == true else { throw Abort(.notFound) }
        return try readPolicy(url)
    }

    private func webDirectory(_ name: String, in parent: URL) throws -> URL? {
        let url = parent.appendingPathComponent(name)
        try checkName(url)
        guard files.fileExists(atPath: url.path),
              try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { return nil }
        return url
    }

    /// .web jogok (egyszerűsített): a projekt adminja és szerkesztői kezelik (átnevezés, publikussá tétel, törlés);
    /// olvasni az tudja, aki a projektet; publikus projektnél vagy publikussá tett .web-nél bárki, bejelentkezés nélkül is.
    func webContext(project: String, reference: WebPresentationReference, user: User?, unlocks: Set<String>) throws -> WebContext? {
        let requiresLogin = try readSettings().requireLogin
        guard var directory = try webDirectory(project, in: root), let rootRule = try webPolicy(at: directory) else { return nil }
        for folder in reference.folders {
            guard let next = try webDirectory(folder, in: directory) else { return nil }
            directory = next
        }
        guard let presentation = try webDirectory(reference.name + ".web", in: directory) else { return nil }
        let policy = try webPolicy(at: presentation) ?? DocumentPolicy()
        let publicWeb = policy.guestReadable == true
        let member = user.map { user in
            user.role == .editor && (user.name == rootRule.owner || rootRule.editors?.contains(user.name) == true)
        } == true
        let admin = user?.role == .admin
        let publicProject = rootRule.guestReadable == true && !(requiresLogin && user == nil)
        var access = WebAccess(admin: admin, projectMember: member, projectOwner: member && user?.name == rootRule.owner,
            readable: admin || member || publicProject || publicWeb,
            publicRead: publicWeb || (!requiresLogin && rootRule.guestReadable == true && rootRule.passwordHash == nil))
        access.projectReadable = admin || member || publicProject
        access.projectHash = rootRule.passwordHash
        if !publicWeb { access.protect(rootRule.passwordHash) }
        guard access.readable else { throw Abort(user == nil ? .unauthorized : .forbidden) }
        // Kezelni (publikálni, lomtárba tenni) csak az tudja, aki a jelszavas projektet fel is oldotta (mint az olvasásnál).
        var protected = access
        protected.protect(rootRule.passwordHash)
        return WebContext(directory: presentation, policy: policy, access: access, manageable: protected.canManage(unlocks: unlocks))
    }

    /// Az előnézet (`_tn-preview`) keresési sorrendje: WebScreenshot.find.
    /// `scripts`: HTML oldalnál a .web mappa szkriptállapota (`WebScripts`); a CSP ehhez igazodik.
    package func webAsset(_ request: WebPresentationRequest, user: User?, unlocks: Set<String>) throws -> (asset: WebAsset?, directory: Bool, publicRead: Bool, scripts: WebScripts.Status?)? {
        var preview: (URL, Bool)?
        var presentation: URL?
        let found: (asset: WebAsset?, directory: Bool, publicRead: Bool)? = try lock.withLock {
            guard let context = try webContext(project: request.project, reference: request.reference, user: user, unlocks: unlocks) else { return nil }
            try context.access.authorize(user, unlocks: unlocks)
            if let outside = request.outside {
                // `../` hivatkozás: csak a projektmappán belül, csak közönséges (nem HTML) fájl, linket nem követ.
                try context.access.authorizeProject(user, unlocks: unlocks)
                let (asset, directory) = try WebAsset.open(in: root, folders: [request.project] + outside.dropLast(),
                                                           asset: [outside[outside.count - 1]], trailingSlash: false)
                guard !directory, !asset.isHTML else { throw Abort(.notFound) }
                webDependencies.record(webPath(request.project, request.reference), file: ([request.project] + outside).joined(separator: "/"))
                return (asset, false, context.access.publicRead)
            }
            let dirs = [request.project] + request.reference.folders + [request.reference.name + ".web"]
            if request.asset == ["_tn-preview"] {
                guard !request.trailingSlash else { throw Abort(.notFound) }
                preview = (context.directory, context.access.publicRead)
                return (nil, false, context.access.publicRead)
            }
            let (asset, directory) = try WebAsset.open(in: root, folders: dirs, asset: request.asset, trailingSlash: request.trailingSlash)
            presentation = context.directory
            return (asset, directory, context.access.publicRead)
        }
        // A képkeresés (mappabejárás) a záron kívül fut.
        if let (directory, publicRead) = preview {
            return (WebScreenshot.find(in: directory), false, publicRead, nil)
        }
        guard let found else { return nil }
        // A szkriptállapot (mappabejárás, hash) is a záron kívül; csak HTML oldalhoz kell, és mindig friss bejárással
        // (a fájlok hash-e gyorsítótárazott): a jóváhagyás utáni módosítás azonnal tilt.
        let scripts = found.asset?.isHTML == true
            ? presentation.map { webScripts.status(of: $0, path: webPath(request.project, request.reference), maxAge: 0) } : nil
        return (found.asset, found.directory, found.publicRead, scripts)
    }

    /// .web oldal, amely ténylegesen külső címről tölt be erőforrást (a projekt engedi): a szerveres kép (HeadlessChrome,
    /// csak a saját szerver felé kapcsolódhat) nem adná vissza hűen, ezért a képet a böngésző készíti. A hívó a jogot már
    /// ellenőrizte.
    package func webNeedsNetwork(project: String, reference: WebPresentationReference) -> Bool {
        let directory = root.appendingPathComponent(project).appendingPathComponent(reference.relativePath)
        return webScripts.status(of: directory, path: webPath(project, reference)).external
    }

    /// A .web mappa útvonala az adatkönyvtárhoz képest (`WebScripts` kulcsa).
    func webPath(_ project: String, _ reference: WebPresentationReference) -> String {
        ([project] + reference.folders + [reference.name + ".web"]).joined(separator: "/")
    }

    /// A .web oldal változata a kliensnek: ezzel jegyzi meg, mihez készített már saját
    /// előnézetet. nil: nincs ilyen .web.
    package func webPageVersion(_ request: WebPresentationRequest, user: User?, unlocks: Set<String>) throws -> String? {
        let directory: URL? = try lock.withLock {
            guard let context = try webContext(project: request.project, reference: request.reference, user: user, unlocks: unlocks) else { return nil }
            try context.access.authorize(user, unlocks: unlocks)
            return context.directory
        }
        guard let directory else { return nil }
        // A .web mappa teljes tartalma (gyorsítótárazott hash) és a megfigyelt `../` fájlok mérete / ideje
        // (docs/web-kepek-plan.md): a közös kép, a CSS vagy egy almappa fájljának változása is új változat.
        let page = webPath(request.project, request.reference)
        var digest = SHA256()
        digest.update(data: Data(webScripts.status(of: directory, path: page).fingerprint.utf8))
        for file in webDependencies.files(of: page) {
            var info = stat()
            let found = lstat(root.appendingPathComponent(file).path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG
            digest.update(data: Data("\n\(file)\u{0}\(found ? WebAsset.stamp(info) : "-")".utf8))
        }
        return digest.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    package func unlockWeb(_ requests: [WebPresentationRequest], password: String, user: User?, unlocks: Set<String>) throws -> (WebPresentationRequest, [String]) {
        let (request, required) = try lock.withLock { () throws -> (WebPresentationRequest, Set<String>) in
            for request in requests {
                guard let context = try webContext(project: request.project, reference: request.reference, user: user, unlocks: unlocks) else { continue }
                guard context.access.readable else { throw Abort(.forbidden) }
                return (request, Set(context.access.hashes).subtracting(unlocks))
            }
            throw Abort(.notFound)
        }
        // A bcrypt a záron kívül fut.
        let matches = try required.filter { try Bcrypt.verify(password, created: $0) }
        guard !matches.isEmpty else { throw Abort(.forbidden) }
        return (request, Array(matches))
    }

    package func webPresentations(in path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> [WebPresentationInfo] {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            let project = path.parts[0]
            var presentations: [WebPresentationInfo] = []
            func visit(_ dir: URL, folders: [String]) throws {
                let entries = try files.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])
                for entry in entries {
                    let info = try entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    guard info.isDirectory == true, info.isSymbolicLink != true else { continue }
                    let relative = folders + [entry.lastPathComponent]
                    if entry.pathExtension == "web" {
                        guard let reference = try? WebPresentationReference(relative.joined(separator: "/")),
                              let access = try? webContext(project: project, reference: reference, user: user, unlocks: unlocks),
                              access.access.readable || access.manageable else { continue }
                        let url = reference.url(in: project)
                        let unlocked = access.access.readable && access.access.hashes.allSatisfy(unlocks.contains)
                        let publicWeb = access.policy.guestReadable == true
                        presentations.append(WebPresentationInfo(reference: reference.relativePath, title: String(reference.name.prefix(120)), url: url,
                            preview: unlocked ? url + "_tn-preview" : nil, manageable: access.manageable,
                            publicWeb: publicWeb))
                    } else if relative.count < 11, (try? WorksheetPath([project] + relative)) != nil {
                        try visit(entry, folders: relative)
                    }
                }
            }
            try visit(ctx.project, folders: [])
            return presentations.sorted { $0.reference.localizedStandardCompare($1.reference) == .orderedAscending }
        }
    }

    /// Publikus jog ki/be (a .web mappa .settings.json-jában); csak a projekt adminja és szerkesztői állíthatják.
    package func setWebPresentation(_ settings: WebPresentationSettings, in path: WorksheetPath, user: User, unlocks: Set<String>) throws {
        try lock.withLock {
            let reference = try WebPresentationReference(settings.reference)
            guard let context = try webContext(project: path.parts[0], reference: reference, user: user, unlocks: unlocks),
                  context.manageable else { throw Abort(.forbidden) }
            var policy = DocumentPolicy()
            policy.guestReadable = settings.publicWeb ? true : nil
            try write(policy, to: settingsURL(context.directory))
        }
    }

    /// A .web mappa a projekt lomtárába kerül (a dobozát törölték a lapról).
    package func trashWeb(_ reference: String, in path: WorksheetPath, user: User?, unlocks: Set<String>, released: [ReleasedSheet] = []) throws {
        try lock.withLock {
            let ctx = try context(path)
            let web = try WebPresentationReference(reference)
            guard let context = try webContext(project: path.parts[0], reference: web, user: user, unlocks: unlocks),
                  context.manageable else { throw Abort(.forbidden) }
            let destination = try trashDestination(context.directory, in: ctx)
            try files.moveItem(at: context.directory, to: destination)
            writeReleasedNote(released, trashed: destination)
            let parent = context.directory.deletingLastPathComponent()
            for name in (try? files.contentsOfDirectory(atPath: parent.path)) ?? []
                where name.hasPrefix("." + context.directory.lastPathComponent + WebScreenshot.marker) {
                try? files.removeItem(at: parent.appendingPathComponent(name))
            }
        }
    }

}


// MARK: - Kérések közötti gyorsítótár (docs/szerver-gyorsitotar-plan.md)

/// Projektenkénti, kérések közötti gyorsítótár a főoldal és az oldaltérkép drága, csak olvasó adataihoz (a kártyák
/// lapszáma és utolsó szerkesztése, a „nincs lapon” jelölés). Egy bejegyzés addig érvényes, amíg a projekt egyik
/// mappájának (és az adatmappa gyökerének) módosítási ideje sem változott, legfeljebb `lifetime` másodpercig.
/// Egy mappa ideje minden benne létrehozott, átnevezett, lomtárba tett vagy atomi írással (lap, beállítás: ideiglenes
/// fájl + átnevezés) cserélt bejegyzésnél változik, így a tárolón át menő változás a következő kérésben látszik; a
/// helyben (nem atomi írással) módosított fájlra a lejárat a biztonsági háló. Az ellenőrzés mappánként egy `lstat`.
/// Mappánként megjegyzett, a mappa idejével (lstat) érvényesített érték (a mappa tartalma vagy ami belőle számolódik).
/// A mappa ideje minden bejegyzés hozzáadásakor, törlésekor és átnevezésekor változik. Linuxon a fájlidő durva
/// szemcséjű (időszeletenként léptetett): ugyanabban a szeletben történt második változás nem léptetné. Ezért a
/// `settle`-nél frissebb idejű mappa értéke nem tárolódik (a git „racy” szabálya): ami tárolva van, annak a mappájához
/// azóta nyúlt változás már biztosan más időt adott. A várakozás a fájlrendszer időfelbontásához igazodik: nanoszekundumos
/// időnél (APFS, ext4, xfs: az idő tört része nem nulla) az időszelet néhány ezredmásodperc, ott 50 ms elég; egész
/// másodperces időnél (régi fájlrendszerek) 1 mp. Így a gyakran változó mappa (a szerkesztett lapé: napló, előnézet,
/// lapírás) is hamar újra tárolható.
final class DirectoryListings<Value>: @unchecked Sendable {
    static func settle(_ time: Date) -> TimeInterval {
        time.timeIntervalSince1970.truncatingRemainder(dividingBy: 1) == 0 ? 1 : 0.05
    }
    private var entries: [String: (time: Date, value: Value)] = [:]
    private let lock = NSLock()

    func value(_ path: String, make: () throws -> Value) rethrows -> Value {
        // Az idő a listázás ELŐTT: ha közben változik, a tárolt idő régebbi, és a következő kérés újra listáz.
        let time = ProjectMemo.time(path)
        if let time {
            lock.lock()
            let hit = entries[path]
            lock.unlock()
            if let hit, hit.time == time { return hit.value }
        }
        let value = try make()
        if let time, Date().timeIntervalSince(time) > Self.settle(time) {
            lock.lock()
            if entries.count > 20_000 { entries.removeAll() }
            entries[path] = (time, value)
            lock.unlock()
        }
        return value
    }

    func clear() { lock.lock(); entries.removeAll(); lock.unlock() }
}

/// Folyamatban lévő munkák kulcs szerint: ugyanarra a kulcsra egyszerre egy fut, a többi megvárja.
final class InFlight: @unchecked Sendable {
    private let condition = NSCondition()
    private var busy: Set<String> = []

    /// true: a hívó végzi a munkát (utána `finish`); false: más végezte közben – a hívó nézze meg újra az eredményt.
    /// Legfeljebb `limit` másodpercig vár (utána maga végzi).
    func begin(_ key: String, limit: TimeInterval = 60) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        guard busy.contains(key) else { busy.insert(key); return true }
        let deadline = Date().addingTimeInterval(limit)
        while busy.contains(key) {
            if !condition.wait(until: deadline) { busy.insert(key); return true }
        }
        return false
    }

    func finish(_ key: String) {
        condition.lock()
        busy.remove(key)
        condition.broadcast()
        condition.unlock()
    }
}

/// Egy mappa saját lapjainak száma (a felhasználó által látottak) és hogy a mappa olvasható-e (lapszámlálás).
struct FolderTally { let count: Int; let readable: Bool; let found: Bool }

final class ProjectMemo: @unchecked Sendable {
    static let lifetime: TimeInterval = 30
    private struct Entry { let folders: [(path: String, time: Date?)]; let made: Date; let value: Any }
    private var entries: [String: Entry] = [:]
    private let lock = NSLock()

    /// A kulcs értéke a gyorsítótárból, ha a mappák változatlanok; különben `make` (a mappák idejét előtte rögzíti, így
    /// a számolás közbeni változás a következő kérésben érvénytelenít).
    func value<T>(_ key: String, folders: @autoclosure () -> [String], make: () throws -> T) rethrows -> T {
        lock.lock()
        let hit = entries[key]
        lock.unlock()
        if let hit, Date().timeIntervalSince(hit.made) < Self.lifetime, let value = hit.value as? T,
           hit.folders.allSatisfy({ Self.time($0.path) == $0.time }) { return value }
        let stamped = folders().map { (path: $0, time: Self.time($0)) }
        let made = Date()
        let value = try make()
        lock.lock()
        if entries.count > 4_000 { entries.removeAll() }
        entries[key] = Entry(folders: stamped, made: made, value: value)
        lock.unlock()
        return value
    }

    /// Az összes bejegyzés eldobása (pl. a mérésekhez és a tesztekhez).
    func clear() { lock.lock(); entries.removeAll(); lock.unlock() }

    static func time(_ path: String) -> Date? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        #if canImport(Darwin)
        let time = info.st_mtimespec
        #else
        let time = info.st_mtim
        #endif
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1e9)
    }
}

extension WorksheetStore {
    /// A projekt gyorsítótárának mappái: az adatmappa gyökere, a projekt és minden nem rejtett almappája (a .web
    /// mappák belseje nélkül; a .web átnevezése a szülő idejét változtatja).
    func memoFolders(_ project: String) -> [String] {
        // A gyökér helyett a gyökér beállításfájlja (fiókok, szerepek): a gyökérmappa ideje minden belépéskor változik.
        var result = [root.appendingPathComponent(".settings.json", isDirectory: false).path]
        guard let directory = try? WorksheetPath([project]).parts.first.map({ root.appendingPathComponent($0, isDirectory: true) }) else { return result }
        result.append(directory.path)
        // A bejárás a megjegyzett almappa-listákon megy (childDirectories): csak a megváltozott mappák listázódnak újra,
        // a fájlok nem (korábban a teljes fa minden fájlja, a főoldal fájlrendszer-hívásainak nagyobb része).
        guard (try? childDirectories(directory)) != nil else { return result }
        var queue = [directory]
        while let next = queue.popLast() {
            for child in (try? childDirectories(next)) ?? [] where child.pathExtension != "web" {
                result.append(child.path)
                queue.append(child)
            }
        }
        // A mappák beállításfájlja is (helyben, nem atomi írással módosítva a mappa ideje nem változna).
        return result + result.dropFirst().map { $0 + "/.settings.json" }
    }

    /// Egy mappa saját lapszámának gyorsítótár-bélyegei: a mappa maga (lap létrehozása, törlése, átnevezése) és a jogokat
    /// adó beállításfájlok – a gyökéré, majd a projekttől lefelé minden ősé és a mappáé. Az ősmappák ideje nem: az a
    /// bennük írt előnézettől, naplótól is változik (minden mappa érvénytelenné válna); a beállítás atomi írása a
    /// beállításfájl saját idejét is megváltoztatja, az ős átnevezése pedig más kulcsot ad.
    func memoChain(_ parts: [String]) -> [String] {
        var result = [root.appendingPathComponent(".settings.json", isDirectory: false).path]
        for depth in 1...max(1, parts.count) {
            result.append(memoDirectory(Array(parts.prefix(depth))) + "/.settings.json")
        }
        result.append(memoDirectory(parts))
        return result
    }

    /// A mappa útja ellenőrzés nélkül (a gyorsítótár mappaidejéhez; nem létező mappánál az ideje nil).
    func memoDirectory(_ parts: [String]) -> String {
        parts.reduce(root) { $0.appendingPathComponent($1, isDirectory: true) }.path
    }

    /// A gyökérszintű listák (főoldal) mappái: a gyökér (új / átnevezett projekt) és minden projektmappa (a főlap és a
    /// projekt beállításai).
    func memoRootFolders() -> [String] {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        let projects = entries.filter { !$0.hasPrefix(".") }.map { root.appendingPathComponent($0, isDirectory: true).path }
        return [root.path, root.appendingPathComponent(".settings.json", isDirectory: false).path] + projects + projects.map { $0 + "/.settings.json" }
    }

    /// A felhasználó a gyorsítótár kulcsában: név, szerep és a feloldott jelszavas mappák.
    func memoUser(_ user: User?, _ unlocks: Set<String>) -> String {
        (user.map { $0.name + "|" + $0.role.rawValue } ?? "-") + "|" + unlocks.sorted().joined(separator: ",")
    }
}

/// A tároló zárja: a `withLock` a művelet előtt lefuttatja az `entering` műveletet (a függő élő lapok teljes kiírása), a
/// `keepingLive` nem (a közös szerkesztés forró útjai: betöltés, jogosultság, mentés a naplóba).
final class StoreLock: @unchecked Sendable {
    private let inner = NSLock()
    var entering: ((String) -> Void)?
    /// A zár megszerzése ELŐTT fut (zár nélkül): a függő élő lapok kiírásának nehéz része itt történik, hogy a közös
    /// zárat ne tartsa (`WorksheetStore.flushOutside`). Ami utána mégis függőben marad, azt az `entering` írja ki.
    var preparing: (() -> Void)?

    /// Hibakereséshez és méréshez (`THINKNODES_LOCK_LOG=<ms>`, alap 50): ha valaki ennél tovább tartja a közös zárat
    /// (vagy ennél tovább vár rá), egy sor megy a szerver hibakimenetére a hívó nevével – ebből látszik, mi akasztja
    /// meg a többi kérést. Kapcsoló nélkül nincs mérés.
    private static let slow: Double? = ProcessInfo.processInfo.environment["THINKNODES_LOCK_LOG"].map { Double($0) ?? 50 }

    private func timed<T>(_ function: String, _ body: () throws -> T) rethrows -> T {
        guard let slow = Self.slow else {
            inner.lock()
            defer { inner.unlock() }
            return try body()
        }
        let asked = DispatchTime.now().uptimeNanoseconds
        inner.lock()
        let entered = DispatchTime.now().uptimeNanoseconds
        defer {
            let left = DispatchTime.now().uptimeNanoseconds
            inner.unlock()
            let waited = Double(entered - asked) / 1e6, held = Double(left - entered) / 1e6
            if held >= slow || waited >= slow {
                FileHandle.standardError.write(Data(String(format: "lock: %@ tartotta %.1f ms, várt rá %.1f ms\n", function, held, waited).utf8))
            }
        }
        return try body()
    }

    func withLock<T>(function: String = #function, _ body: () throws -> T) rethrows -> T {
        preparing?()
        return try timed(function) {
            entering?(function)
            return try body()
        }
    }

    func keepingLive<T>(function: String = #function, _ body: () throws -> T) rethrows -> T {
        try timed(function, body)
    }

    func run<T>(keepingLive: Bool, function: String = #function, _ body: () throws -> T) rethrows -> T {
        if !keepingLive { preparing?() }
        return try timed(function) {
            if !keepingLive { entering?(function) }
            return try body()
        }
    }
}
