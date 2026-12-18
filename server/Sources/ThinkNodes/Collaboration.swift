import Foundation
import ThinkCore
import ThinkMcp
import Vapor

/// A projekt egy bejelentkezett jelenlévője (oldaltérkép, Felhasználók szekció) és a helyei (lapfülenként egy).
struct ProjectPerson: Sendable {
    let name: String, color: String, avatar: Int
    /// A Google-profilkép címe (UserPhotos.address), ha az az avatar.
    var photo: String? = nil
    /// Megjeleníthető név (Fiókom); nil: a felhasználónév látszik.
    var display: String? = nil
    var places: [ProjectPlace] = []
    /// Minden helyén háttérben van (másik ablak vagy fül van előtérben): a gombja szürke.
    var away: Bool { !places.isEmpty && places.allSatisfy(\.away) }
}

/// A projekt egy bejelentkezett jelenlévője a szerkesztőnek (`LiveState.projectPeople`, WebSocketen `projectPeople`): aki
/// nem ezen a lapon van (oldaltérképen, másik lapon, a Chat oldalon), az is látszik a jelenlévők között, szürkén.
struct ProjectPersonView: Content {
    let name: String, color: String, avatar: Int
    var photo: String? = nil
    let display: String?
    /// A felugró ablak sorai (ProjectPlace.label).
    let places: [String]
    let away: Bool
}

extension ProjectPerson {
    var view: ProjectPersonView { ProjectPersonView(name: name, color: color, avatar: avatar, photo: photo, display: display, places: places.map(\.label), away: away) }
}

/// Egy jelenlévő egy helye: egy lap (`sheet`: a projekt utáni útvonal), az oldaltérkép (`folder`: a nézett mappa) vagy a
/// projekt Chat oldala (`chat`).
struct ProjectPlace: Sendable {
    let sheet: String?, folder: String?, chat: Bool, editing: Bool, away: Bool
    var order: String { (sheet.map { "2" + $0 } ?? (chat ? "1" : "0" + (folder ?? ""))) + (editing ? "+e" : "") + (away ? "+a" : "") }
    /// A felugró ablak sora (peer-popup.js).
    var label: String {
        let place = sheet.map { "Lap: " + ($0.isEmpty ? "(főlap)" : $0) + (editing ? " – szerkeszti" : " – nézi") }
            ?? (chat ? "Chat oldal" : "Oldaltérkép" + ((folder ?? "").isEmpty ? "" : ": " + folder!))
        return place + (away ? " (háttérben)" : "")
    }
}

struct Participant: Content {
    /// A résztvevő nyilvános azonosítója (a kurzorüzenetek `cursor` mezője is ez): a pingelő neve ez alapján villan fel.
    let id: String
    let name: String
    let color: String
    let node: String?
    let edge: String?
    var avatar: Int?
    /// A Google-profilkép címe, ha az az avatar (vendég kérőnek nem megy: ő az ikont látja).
    var photo: String? = nil
    /// Vendég sorszáma a lapon (1, 2, …): a kurzora és a jelenlévők között „Vendég 2”.
    var guest: Int? = nil
    /// Megjeleníthető név (Fiókom), ha van; a `name` a felhasználónév.
    var display: String? = nil
    let mine: Bool
    let viewing: Bool
    /// Szerkesztőként van a lapon (nem csak olvassa): a jelenlévő felugró adataihoz.
    var editing: Bool = false
    /// Nem nézi a lapot (másik ablak vagy fül van előtérben): a jelenlévők között szürkén látszik, a kurzora nem.
    let away: Bool
    /// Tétlen foglalás: legalább `idleHold` ideje fogja a dobozt, és azóta nem csinált semmit (egér, billentyű, görgetés,
    /// mentés); a dobozt más átveheti (kijelöléskor).
    var idle: Bool = false
    /// Csak a saját sorban, egyszer: a dobozt más vette át tőled (tétlenség miatt, vagy a saját AI ügynököd MCP-n át).
    var lost: LostHold? = nil
    /// Csak a saját sorban, egyszer: egy másik felhasználó AI ügynöke (MCP) módosította volna a kijelölt dobozodat; nem
    /// kapta meg, a doboz nálad maradt.
    var wanted: LostHold? = nil
    /// Csak a saját sorban, amíg válaszra vár: egy AI ügynök (MCP `request_selection`) elkéri a kijelölésedet; a szerkesztő
    /// „Átadom” / „Nem” kérdést mutat (`handover` művelet).
    var handover: HandoverRequest? = nil
    /// Csoportzár: a résztvevő által éppen húzott többes kijelölés dobozai (más nem jelölheti ki, nem módosíthatja).
    var grab: [String]? = nil
    /// A húzott csoport szabad végű vonalai (csak tájékoztató, nem foglal): a többieknél a csoport eltolásával mozognak.
    var wires: [String]? = nil
    /// Többes kijelölés (keretezés, Shift-kattintás): a dobozai és a vonalai. Foglal, mint az egy kijelölt doboz / vonal.
    var group: [String]? = nil
    var groupEdges: [String]? = nil
}

/// Kijelölés elkérése: az azonosító (a válaszhoz), a kérő felhasználó (az ő AI ügynöke kéri) és az érintett dobozok száma.
struct HandoverRequest: Content, Equatable {
    let id: String
    let by: String
    var display: String? = nil
    let boxes: Int
}

/// Az átvett (vagy átvenni akart) doboz és az átvevő felhasználóneve. `agent`: az átvevő felhasználó AI ügynöke vette át
/// MCP-kapcsolattal (nem ő maga, a szerkesztőben); `own`: a saját AI ügynököd volt (a saját kijelölésedet bármikor átveheti).
struct LostHold: Content {
    let node: String
    let by: String
    var agent: Bool? = nil
    var own: Bool? = nil
}

/// Folyamatban lévő előadás (prezentáció mód) a szobában: ki adja elő, milyen módban („invite”: a követők leválhatnak;
/// „forced”: kötelező követés) és a legutóbbi keret (munkalap-koordinátában: x, y, szélesség, magasság).
struct PresentationState: Content {
    let presenter: String
    let name: String
    let color: String
    let avatar: Int?
    var photo: String? = nil
    let mode: String
    let rect: [Double]?
}

struct LiveState: Content {
    let version: String
    let revision: Int
    let checkpointRevision: Int?
    let checkpointChanged: Bool
    var participants: [Participant]
    /// Szűkített válasz (a kijelölés `slim` kérésére): a `participants` csak a kérő saját sorát hozza, a többiek
    /// foglalásait a kliens a foglalás-keretekből (`hold`) ismeri.
    var partial: Bool? = nil
    /// A projekt többi bejelentkezett jelenlévője is (bejelentkezett kérőnek): a szerkesztő a lapon kívülieket szürkén mutatja.
    var projectPeople: [ProjectPersonView]? = nil
    var presentation: PresentationState? = nil
    /// A futó szerverfolyamat azonosítója (indításonként új): a kliens ebből látja, hogy frissítés után már az új szerver válaszol.
    var server: String = ""
    /// A szerver leállni készül (frissítés): a szerkesztő azonnal ment, jelzi (`ready`), és az újraindulásig nem szerkeszt.
    var restarting: Bool? = nil
    /// A foglalások sorszáma (3b fázis): a kijelölés változása kis keretként megy a WebSocketen (`hold`, ugyanezzel a
    /// sorszámmal); a kliens a nála régebbi állapot foglalásait nem veszi át (az úton lévő válasz ne írja felül az újabb keretet).
    var holds: Int = 0
    /// Szinkronellenőrzés (8. fázis): `synced` – a legutóbbi sorszám és kód, amelynél a kliens lapja egyezett a szerverével;
    /// `drift` – ennél a sorszámnál a kód eltért: a kliens csendben újratölti a lapot.
    var synced: SyncCheck? = nil
    var drift: Int? = nil
    /// A kérőnek szóló, még élő meghívók (meghívás a munkalapra): a WebSocket is hozza őket, ez a lekérdezéses út és
    /// az újracsatlakozás tartaléka.
    var invites: [SheetInvite]? = nil
    /// A tétlen foglalás ideje másodpercben (`Collaboration.idleHold`): ennyi tétlenség után vehető át más kijelölése.
    var idleHold: Int? = nil
}

/// Meghívás a munkalapra (docs/google-avatar-plan.md, 9. pont): a küldő arra a lapra hívja a címzettet, ahol ő van.
/// Csak memóriában él (`Collaboration.inviteLifetime`), a szerver újraindulásával elvész.
struct SheetInvite: Content, Equatable {
    let id: String
    /// A küldő felhasználóneve, megjeleníthető neve, színe, avatarja és fotója (a címzett sávjához).
    let from: String
    let display: String?
    let color: String
    let avatar: Int
    let photo: String?
    /// MCP-eszközzel (AI ügynökön keresztül) küldték.
    let agent: Bool
    /// A lap szerkesztőjének címe (`/projekt/mappa/?page=lap`, főlapnál `/projekt/mappa/`), a lap kanonikus útja
    /// (`projekt/mappa/lap`: a szerkesztő `data-path` értéke, az „ugyanez a lap-e” döntéshez) és olvasható neve.
    let sheet: String
    let path: String
    let title: String
    /// A küldő nézete (munkalap-koordinátában: x, y, szélesség, magasság): „Odamegyek” után a címzett ezt látja.
    let view: [Double]?
    /// Lejárat (ezredmásodperc 1970 óta).
    let expires: Double
}

/// A kliens nyugtázott lapjának sorszáma és tartalomkódja (SheetFingerprint).
struct SyncCheck: Content, Equatable {
    let revision: Int
    let code: UInt32
}

/// Az eltérés utáni újratöltés eredménye: `drift` – a kliens lapja valóban eltért (az érintett objektumokkal);
/// `codec` – a letöltött lap kódja a kliensen ugyanaz, mint az eltérőnek jelzetté: a két kódoló nem egyezik (a kliens
/// a munkamenetre kikapcsolja az ellenőrzést); `moved` – a lap közben továbblépett, az eltérés helye nem állapítható meg.
struct SyncHealed: Content {
    let revision: Int
    let kind: String
    let nodes: [String]?
    let edges: [String]?
    let sheet: Bool?
    let order: Bool?
}

/// Selection, revision checks and writes share one critical section.
final class Collaboration: @unchecked Sendable {
    private struct Cursor: Codable {
        let cursor: String
        let color: String
        /// A kurzor mellé írt név, illetve rajzolt avatar (a néző választja ki, melyik látszódjon).
        let name: String
        /// Vendégnél nincs: ő a fix vendégikont kapja (`guest-avatar.svg`), amelyet regisztrált felhasználó nem választhat.
        let avatar: Int?
        /// A kurzor mellett csak a fotó vagy az ikon látszik (a név nem); vendégnél a vendégikon és a sorszáma.
        var photo: String? = nil
        var guest: Int? = nil
        var point: Point?
        /// Húzás közben a mutató a húzott objektumhoz kötött (mouse.js `anchor`): "box" (doboz, csoport: a pont a lenyomás
        /// helye, a doboz eltolásával mozog), "source" / "target" (a húzott vonal vége), "corner" (az átméretezett doboz
        /// sarka, `corner` irányában: -1 / 1 párok). `grip`: a mutató és a vég / sarok különbsége.
        var follow: String? = nil
        var grip: [Double]? = nil
        var corner: [Int]? = nil
        /// Kijelölő téglalap húzása közben (horgony nélkül): a téglalap kezdőpontja [x, y], a másik sarka maga a mutató;
        /// harmadik elemként 1, ha érintő módban jelöl (szaggatott keret). A téglalap a mutatóval együtt megy, külön keret nélkül.
        var marquee: [Double]? = nil
        enum CodingKeys: String, CodingKey {
            case cursor = "c", color = "k", name = "nm", avatar = "a", photo = "ph", guest = "gu", point = "p", follow = "f", grip = "gp", corner = "cr"
            case marquee = "mq"
        }

        var message: String {
            String(decoding: try! JSONEncoder().encode(self), as: UTF8.self)
        }
        /// Tömör alak a mozgás közbeni keretekhez: a küldő azonosítója, a pont és a horgony; a megjelenítés adatai (szín,
        /// avatar, fotó, vendégszám) csak a mutató megjelenésekor és az újracsatlakozó pótlásában mennek (`message`), a
        /// fogadó megjegyzi őket (mouse.js).
        var compact: String {
            struct Compact: Encodable { let c: String; let p: Point?; let f: String?; let gp: [Double]?; let cr: [Int]?; let mq: [Double]? }
            return String(decoding: try! JSONEncoder().encode(Compact(c: cursor, p: point, f: follow, gp: grip, cr: corner, mq: marquee)), as: UTF8.self)
        }
        /// Ugyanaz a résztvevő, ugyanazzal a megjelenéssel (a tömör keret elég).
        func sameLook(_ other: Cursor?) -> Bool {
            guard let other else { return false }
            return other.cursor == cursor && other.color == color && other.name == name && other.avatar == avatar && other.photo == photo && other.guest == guest
        }
    }

    /// Egy résztvevő cellakijelölése a fogott táblázat- vagy CSV-dobozban (csak a kijelölés és az, hogy szerkeszt-e;
    /// a gépelt szöveg nem megy át). Rövid életű, a munkalapba nem kerül.
    private struct CellMark: Codable {
        struct Range: Codable {
            let r0: Int, c0: Int, r1: Int, c1: Int, r: Int, c: Int
            let editing: Bool
            /// Munkafüzetnél a munkalap azonosítója (a jelölés csak azon a munkalapon látszik; editor.js shareCells).
            let sheet: String?
            var isValid: Bool {
                [r0, r1, r].allSatisfy { (0..<1000).contains($0) } && [c0, c1, c].allSatisfy { (0..<100).contains($0) }
                    && (sheet.map { (1...64).contains($0.count) } ?? true)
            }
        }
        let cells: String
        let node: String
        let color: String
        var range: Range?
        enum CodingKeys: String, CodingKey { case cells = "ce", node = "n", color = "k", range = "rg" }

        var message: String {
            String(decoding: try! JSONEncoder().encode(self), as: UTF8.self)
        }
    }

    private struct Peer {
        /// A résztvevő nyilvános azonosítója (foglalás-, mutató-, mozgáskeretek, jelenlét): rövid, mert minden kerettel megy
        /// (a 36 karakteres UUID helyett 6 karakter; egy szobában az ütközés esélye elhanyagolható, és nem titok).
        let cursorID = Peer.shortID()
        static func shortID() -> String {
            let letters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
            return String((0..<6).map { _ in letters.randomElement()! })
        }
        var cursor: Cursor?
        var cells: CellMark?

        let name: String?
        let role: Role?
        var color: String
        var avatar: Int?
        /// A Google-profilkép címe (UserPhotos.address), ha az az avatar.
        var photo: String?
        /// Vendég sorszáma a lapon (`Room.guestNumber`).
        var guest: Int?
        var display: String?
        var away = false
        var editing = false
        var viewing = false
        var socket: WebSocket?
        var node: String? { didSet { if let oldValue, oldValue != node { left = (oldValue, .now) } } }
        /// Az imént elengedett doboz: az élő weboldalon gépelt mező utolsó értéke még átmehet (`webAct`).
        var left: (node: String, at: ContinuousClock.Instant)?
        var edge: String?
        let joined = ContinuousClock.now
        var seen = ContinuousClock.now
        var waiter: EventLoopPromise<Void>?
        /// Utolsó tevékenység (egér, billentyű, görgetés, kijelölés, mentés; a hosszú lekérdezés nem az).
        var active = ContinuousClock.now
        /// Mióta fogja a mostani dobozt.
        var heldSince = ContinuousClock.now
        /// A WebSocket bezárult (és még nem csatlakozott újra): ennyi idő után a résztvevő kiesik (`disconnectGrace`).
        var disconnected: ContinuousClock.Instant?
        /// A tétlenség jelzése (a változáskor a szoba verziója nő, a többiek azonnal látják).
        var idle = false
        /// A legutóbbi sorszám, amelynél a résztvevő lapkódja egyezett (szinkronellenőrzés).
        var synced: SyncCheck?
        /// Az utolsó sorszám, amelynél eltérést jeleztünk: ugyanarról egyszer megy jelzés az admin listájába.
        var drifted: Int?
        var lost: LostHold?
        var wanted: LostHold?
        /// Többes kijelölés (keretezés, Shift-kattintás) dobozai és vonalai: foglalnak, mint az egy kijelölt doboz / vonal
        /// (más nem jelölheti ki és nem módosíthatja őket; tétlenség után átvehetők). Az MCP `selections` is ezt látja.
        var group: [String] = []
        var groupEdges: [String] = []
        /// Csoportzár (5. fázis): a többes kijelölés húzásának idejére lefoglalt dobozok. Más nem jelölheti ki és nem
        /// módosíthatja őket; elengedéskor, kapcsolatbontáskor és `Room.grabHold` tétlenség után felszabadul.
        var grab: Set<String> = [] { didSet { if grab.isEmpty { wires = [] } } }
        /// Húzott csoportja van: dobozok és / vagy (csak vonalakból álló kijelölésnél) szabad végű vonalak.
        var dragging: Bool { !grab.isEmpty || !wires.isEmpty }
        /// A húzott csoport szabad végű vonalai (tájékoztató; a csoportzárral együtt szűnik meg).
        var wires: [String] = []
        /// Válaszra váró kijelölés-elkérés (MCP `request_selection`).
        var handover: HandoverRequest?
        /// Rajzeszköz-üzenetek kerete (CODEX F1): a kliens 100 ms-onként küld, a keret ennek kétszerese (másodpercenként
        /// 20, egyszerre legfeljebb 40); a fölötte érkezőket a szerver nem továbbítja.
        var laser = MessageBudget(perSecond: 20, burst: 40)
        /// Élő weboldalon végzett műveletek kerete (`webAct`): a kliens mezőnként legfeljebb 10-et küld másodpercenként.
        var web = MessageBudget(perSecond: 30, burst: 120)
        /// A résztvevő mostani filcrajza (továbbított üzenetek, sorrendben): a később csatlakozó ezt kapja meg (`attach`).
        /// Új rajz (`clear`) vagy Esc törli; a pontkorlát (Public/laser.js `tools.marker.pointLimit`) fölött a legrégebbi
        /// üzenetek esnek ki. A résztvevővel együtt szűnik meg, lemezre nem kerül.
        var marker: [(message: String, points: Int)] = []
        /// A résztvevő munkamenete (a süti azonosítója): kijelentkezéskor ennek a résztvevőnek a kapcsolata bomlik (CODEX B10).
        var session: String?

        func isIdle(_ hold: Duration) -> Bool {
            (node != nil || edge != nil || !group.isEmpty || !groupEdges.isEmpty) && !viewing && heldSince.duration(to: .now) >= hold && active.duration(to: .now) >= hold
        }

        /// Elkéréskor kérdés nélkül átadható: tétlen foglalás, vagy csak többes kijelölés, és `hold` ideje nem csinált semmit.
        func handsOver(_ hold: Duration) -> Bool {
            isIdle(hold) || (node == nil && active.duration(to: .now) >= hold)
        }
    }

    private struct Presentation {
        let client: String
        let mode: String
        var rect: [Double]?

        func message(from peer: Peer) -> String? {
            guard let rect else { return nil }
            struct Frame: Encodable { let pr: String; let rc: [Double] }
            return (try? JSONEncoder().encode(Frame(pr: peer.cursorID, rc: rect))).map { String(decoding: $0, as: UTF8.self) }
        }
    }

    private struct Room {
        /// A lap (az MCP `selections` ebből adja vissza a szoba lapját).
        var path: WorksheetPath?
        var presentation: Presentation?
        /// Az élő weboldalak mostani állapota dobozonként (WebLog): a később érkező ebből áll be. Csak a memóriában.
        var webLogs: [String: WebLog] = [:]
        var checkpoint: Worksheet?
        var revision = 0
        var version = UUID().uuidString
        var peers: [String: Peer] = [:]
        /// Szobanapló (docs/szinkron-modositasok-plan.md, 2. fázis): az utolsó mentések különbségei, hézag nélküli
        /// `from` → `rev` láncban. A lemaradt kliens ebből pótol (`changes`); ha a lánc megszakad (visszaállítás, a
        /// szobát megkerülő írás), a napló kiürül, és a kliens a teljes lapot tölti le.
        var log: [WorksheetPatch] = []
        static let logLimit = 500
        /// A naplóban tartott dobozok és vonalak felső korlátja (egy nagy csoportos mozgatás sok objektumot visz).
        static let logWeight = 20_000

        /// Ismétlésvédelem (3. fázis): az utoljára feldolgozott feltöltött különbségek azonosítói. Ha a válasz elveszett,
        /// és a kliens ugyanazt küldi újra, a szerver nem alkalmazza még egyszer, csak a választ adja meg újra.
        var applied: [(id: String, client: String, rejected: PatchRejection)] = []
        static let appliedLimit = 128

        /// Szinkronellenőrzés (8. fázis): a lap ujjlenyomata (az első ellenőrzéskor készül, utána mentésenként a
        /// különbségből frissül) és az utolsó sorszámok lapkódjai – a kliens a saját sorszámának kódjával mérődik.
        var prints: SheetFingerprint?
        var codes: [(revision: Int, code: UInt32)] = []
        static let codesLimit = 256

        /// A foglalások sorszáma (`LiveState.holds`).
        var holds = 0
        /// A lap eltér-e a visszaállítási ponttól: a teljes lap összevetése drága, ezért a két sorszámhoz egyszer készül.
        var checkpointDiff: (revision: Int, checkpoint: Int, changed: Bool)?

        /// A résztvevő foglalása megváltozott (3b fázis): a többiek kis keretet kapnak a WebSocketen, a hosszú lekérdezés
        /// csak annál tér vissza, akinek nincs élő WebSocketje. A szoba változata marad.
        mutating func announceHold(_ client: String) {
            holds += 1
            guard let peer = peers[client], let message = Room.holdFrame(peer, seq: holds) else { changed(); return }
            for (id, other) in peers where id != client { other.socket?.send(message) }
            wake { $0.socket == nil }
        }

        /// Élő weboldal kerete a naplóba; legfeljebb 64 doboz állapota marad meg.
        mutating func record(_ frame: WebLiveFrame) {
            guard webLogs[frame.node] != nil || webLogs.count < 64 else { return }
            webLogs[frame.node, default: WebLog()].record(frame)
        }

        static func holdFrame(_ peer: Peer, seq: Int) -> String? {
            struct Frame: Encodable {
                let hold: String; let seq: Int; let node: String?; let edge: String?; let viewing: Bool; let grab: [String]?; let wires: [String]?
                let group: [String]?; let groupEdges: [String]?
                enum CodingKeys: String, CodingKey {
                    case hold = "h", seq = "q", node = "n", edge = "e", viewing = "v", grab = "g", wires = "w", group = "gn", groupEdges = "ge"
                }
            }
            let frame = Frame(hold: peer.cursorID, seq: seq, node: peer.node, edge: peer.edge, viewing: peer.viewing,
                              grab: peer.grab.isEmpty ? nil : peer.grab.sorted(), wires: peer.wires.isEmpty ? nil : peer.wires,
                              group: peer.group.isEmpty ? nil : peer.group, groupEdges: peer.groupEdges.isEmpty ? nil : peer.groupEdges)
            return (try? JSONEncoder().encode(frame)).map { String(decoding: $0, as: UTF8.self) }
        }

        mutating func remember(_ id: String, client: String, rejected: PatchRejection) {
            applied.append((id, client, rejected))
            if applied.count > Room.appliedLimit { applied.removeFirst(applied.count - Room.appliedLimit) }
        }

        mutating func record(_ patch: WorksheetPatch) {
            if let last = log.last, last.rev != patch.from { log.removeAll() }
            log.append(patch)
            var weight = log.reduce(0) { $0 + $1.nodes.count + $1.edges.count }
            while log.count > 1 && (log.count > Room.logLimit || weight > Room.logWeight) {
                weight -= log[0].nodes.count + log[0].edges.count
                log.removeFirst()
            }
        }

        mutating func changed() {
            version = UUID().uuidString
            for id in Array(peers.keys) {
                peers[id]?.waiter?.succeed(())
                peers[id]?.waiter = nil
            }
        }

        /// Kilépés (a résztvevő távozott): a szoba változata azonnal új – az ezután érkező lekérdezés rögtön visszatér –, a
        /// várakozó hosszú lekérdezések ébresztése viszont összevonva megy (`Collaboration.departureWake` múlva, egyszer).
        /// Sokan egyszerre kilépve (a futás vége, a böngészők bezárása) korábban minden kilépés mindenkit felébresztett,
        /// és mindegyik ébredés lapbetöltés és útvonal-feloldás volt a tároló zárja alatt (N kilépőnél kb. N²/2).
        /// `true`: most kell ütemezni az ébresztést.
        mutating func departed() -> Bool {
            version = UUID().uuidString
            guard !wakeQueued else { return false }
            wakeQueued = true
            return true
        }
        var wakeQueued = false

        /// Csak a megadott résztvevők hosszú lekérdezése tér vissza; a szoba változata marad (a jelenlét nem változott).
        mutating func wake(_ matching: (Peer) -> Bool) {
            for (id, peer) in peers where matching(peer) {
                peer.waiter?.succeed(())
                peers[id]?.waiter = nil
            }
        }

        func hideCursor(_ peer: Peer?) {
            guard var cursor = peer?.cursor else { return }
            cursor.point = nil
            let message = cursor.message
            for recipient in peers.values { recipient.socket?.send(message) }
        }

        /// `hold`: a tétlen foglalás ideje; `grace`: a szakadt kapcsolat türelmi ideje.
        mutating func expire(hold: Duration = .seconds(60), grace: Duration = .seconds(10)) {
            // Kiesik: 45 mp-e nem jelentkezett, vagy a WebSocketje bezárult, `grace` ideje nem csatlakozott újra, és
            // azóta lekérdezés sem jött tőle (hirtelen bezárt böngésző, megszakadt hálózat).
            let expired = peers.filter { _, peer in
                peer.seen.duration(to: .now) > .seconds(45)
                    || (peer.socket == nil && peer.disconnected.map { $0.duration(to: .now) >= grace } == true && peer.seen.duration(to: .now) >= grace)
            }
            for (id, peer) in expired {
                hideCursor(peer)
                peer.socket?.close(promise: nil)
                peer.waiter?.succeed(())
                peers.removeValue(forKey: id)
            }
            if !peers.values.contains(where: \.editing) { checkpoint = nil }
            if let presenter = presentation?.client, peers[presenter] == nil { presentation = nil }
            var idleChanged = false
            for (id, peer) in peers where peer.isIdle(hold) != peer.idle {
                peers[id]?.idle = peer.isIdle(hold)
                idleChanged = true
            }
            if !expired.isEmpty || idleChanged { changed() }
            // Beragadt csoportzár (a húzás mozgáskeretei frissítik a tevékenységet): tétlenség után felszabadul.
            for (id, peer) in peers where peer.dragging && peer.active.duration(to: .now) >= Room.grabHold {
                peers[id]?.grab = []
                announceHold(id)
            }
        }
        static let grabHold: Duration = .seconds(20)
        /// A más (nem `client`) résztvevők által a húzás idejére lefoglalt dobozok.
        func grabbed(except client: String?) -> Set<String> {
            peers.reduce(into: Set<String>()) { result, entry in if entry.key != client { result.formUnion(entry.value.grab) } }
        }

        /// Fiók nélküli résztvevő színe: a palettának a szobában még nem használt színe (a fiókok színe a beállításokból jön).
        func guestColor() -> String {
            let used = Set(peers.values.map(\.color))
            return userPalette.first(where: { !used.contains($0) }) ?? userPalette[peers.count % userPalette.count]
        }

        /// Új vendég sorszáma: ugyanannak a munkamenetnek (több lapfül) ugyanaz, különben a legkisebb szabad szám.
        func guestNumber(session: String?) -> Int {
            if let session, let same = peers.values.first(where: { $0.name == nil && $0.session == session })?.guest { return same }
            let used = Set(peers.values.compactMap(\.guest))
            return (1...).first { !used.contains($0) }!
        }
    }

    let pages = PageUpdates()
    /// Az utolsó belépés és a bejelentkezett idő felhasználónként (admin Felhasználók szekció; `.logins.json`).
    let logins: LoginLog
    /// Ennyi ideje fogott és ennyi ideje tétlen résztvevő dobozát más átveheti (a tesztek rövidebbre állítják).
    var idleHold: Duration = .seconds(60)
    /// A bezárult WebSocket után ennyi idővel esik ki a résztvevő, ha nem csatlakozott újra és nem kérdezett le.
    var disconnectGrace: Duration = .seconds(10)
    private let store: WorksheetStore
    // Zárak (docs/szinkron-modositasok-plan.md, 5. szakasz): **munkalaponként (szobánként) külön zár** védi a szoba
    // állapotát (`RoomBox.lock`), így egy lap mentése vagy lassú tárolóművelete nem akasztja meg a többi lap mozgását,
    // kurzorát, jelenlétét. A `lock` a **jegyzékzár**: rövid, levél-zár (alatta nincs tároló- és szobaművelet) – a
    // szobák jegyzékét, a jelenlévők kivonatát (`roster`), az oldaltérkép-nézőket, az elkéréseket és a leállás jelzőit
    // védi. Sorrend: szobazár → tárolózár, szobazár → jegyzékzár; két szoba zárja egyszerre soha (`withRoom` nem
    // ágyazható egymásba).
    private let lock = NSLock()
    private final class RoomBox {
        let lock = NSLock()
        var room: Room?
        /// A szoba megszűnt és kikerült a jegyzékből: aki még erre a dobozra várt, újra a jegyzékből keres.
        var dead = false
    }
    private var boxes: [String: RoomBox] = [:]
    /// A szobák jelenlévőinek kivonata a jegyzékzár alatt: a projekt jelenlévői (`peopleLocked`) és a „bent van-e valaki”
    /// (`occupied`) ebből számol, más szoba zárja nélkül. A szoba művelete végén frissül (`settle`).
    private struct RosterEntry: Equatable {
        let id: String; let name: String?; let display: String?; let color: String; let avatar: Int?
        var photo: String? = nil
        let session: String?; let editing: Bool; let away: Bool
    }
    private var roster: [String: [RosterEntry]] = [:]

    /// Egy szoba művelete a szoba saját zárja alatt. `room`: a szoba, vagy nil, ha nincs; a törzs létrehozhatja (csak
    /// `create` mellett) és megszüntetheti (nil). A résztvevő nélküli szoba a művelet végén megszűnik (`roomClosed`).
    /// `people`: a művelet változtathat a jelenlévőkön (belépés, kilépés, lejárat) – a kivonat frissül, és ha a projekt
    /// jelenlévői változtak, a zár elengedése után megy az értesítés. Nem ágyazható egymásba.
    private func withRoom<T>(_ key: String, create: Bool = false, people: Bool = false, _ body: (inout Room?) throws -> T) rethrows -> T {
        var found: RoomBox?
        while true {
            found = lock.withLock {
                if let box = boxes[key] { return box }
                guard create else { return nil }
                let box = RoomBox()
                boxes[key] = box
                return box
            }
            guard let candidate = found else { break }
            candidate.lock.lock()
            if !candidate.dead { break }
            candidate.lock.unlock()
        }
        guard let box = found else {
            var none: Room?
            return try body(&none)
        }
        let existed = box.room != nil
        roomHook?(key)
        defer {
            let after = settle(key, box, existed: existed, people: people)
            box.lock.unlock()
            if after.closed { roomClosed(key) }
            if let project = after.project { announcePeople(project) }
        }
        return try body(&box.room)
    }

    /// Tesztekhez: a szoba zárja alatt hívódik, a szoba kulcsával (a zárak függetlenségének próbájához; a tesztek a
    /// párhuzamos hívások előtt állítják be).
    var roomHook: (@Sendable (String) -> Void)?

    /// A művelet vége (a szoba zárja alatt): az üres szoba megszűnik, a jelenlévők kivonata frissül.
    private func settle(_ key: String, _ box: RoomBox, existed: Bool, people: Bool) -> (closed: Bool, project: String?) {
        if box.room?.peers.isEmpty == true { box.room = nil }
        let gone = box.room == nil
        guard gone || people else { return (false, nil) }
        let entries = (box.room?.peers ?? [:]).map {
            RosterEntry(id: $0.key, name: $0.value.name, display: $0.value.display, color: $0.value.color, avatar: $0.value.avatar,
                        photo: $0.value.photo, session: $0.value.session, editing: $0.value.editing, away: $0.value.away)
        }.sorted { $0.id < $1.id }
        let project = String(key.split(separator: "/").first ?? "")
        let changed = lock.withLock { () -> Bool in
            if gone {
                box.dead = true
                if boxes[key] === box { boxes.removeValue(forKey: key) }
            }
            guard (roster[key] ?? []) != entries else { return false }
            let before = peopleKeyLocked(project)
            roster[key] = entries.isEmpty ? nil : entries
            return peopleKeyLocked(project) != before
        }
        return (gone && existed, changed ? project : nil)
    }

    /// A jegyzék szobáinak kulcsai (pillanatkép): a több szobát érintő műveletek ezeken mennek végig, szobánként zárva.
    private func roomKeys(_ matching: (String) -> Bool = { _ in true }) -> [String] {
        lock.withLock { boxes.keys.filter(matching) }
    }

    /// A projekt jelenlévői megváltoztak (szobazár nélkül hívandó): az oldaltérképek és a projekt szerkesztői frissülnek.
    private func announcePeople(_ key: String) {
        if let root = try? WorksheetPath([key.removingPercentEncoding ?? key]) { pages.publish(.chat, at: root) }
        broadcastPeople(key)
        pages.publishPresence()
    }
    /// Kijelölés-elkérések (MCP `request_selection`): a várakozó hívás jelzője és a válasz (true: átadta).
    private var handoverSignals: [String: DispatchSemaphore] = [:]
    private var handoverAnswers: [String: Bool] = [:]

    /// Az oldaltérképet nézők (nem szobatagok): projektenként (kódolt projektnév) a lapfülek azonosítója szerint. A
    /// sitemap.js 20 mp-enként jelentkezik; 45 mp jelentkezés nélkül kiesik.
    private struct Visitor { let name: String?; var display: String? = nil; let color: String; let avatar: Int; var photo: String? = nil; let away: Bool; let folder: String; let view: String
        /// A munkamenet (süti): a vendég, aki a szerkesztőben is bent van, egyszer számít.
        var session: String? = nil
        var seen = ContinuousClock.now }
    private var visitors: [String: [String: Visitor]] = [:]

    /// Oldaltérkép-látogató jelentkezése (`leaving`: a lap bezárult). A projekt jelenlévőinek változásakor az
    /// oldaltérképek Felhasználók szekciója frissül (a csevegés csatornáján).
    func visit(project: String, client: String, user: User?, color: String, avatar: Int, leaving: Bool, away: Bool = false, folder: String = "", view: String = "map",
               session: String? = nil) {
        let key = WorksheetPath.encodeSegment(project)
        let changed = lock.withLock { () -> Bool in
            let before = peopleKeyLocked(key)
            expireVisitorsLocked()
            // A szkriptes jelentkezés kiváltja ugyanannak a munkamenetnek a lapletöltéskor felvett (szkript nélküli) helyét.
            if let session, client != Self.pageClient(session) { visitors[key]?.removeValue(forKey: Self.pageClient(session)) }
            if leaving { visitors[key]?.removeValue(forKey: client) }
            // Projektenként legfeljebb 200 lapfül (a vendég jelentkezése belépés nélküli: ne lehessen végtelen sokat felvenni).
            else if visitors[key]?[client] != nil || (visitors[key]?.count ?? 0) < 200 {
                visitors[key, default: [:]][client] = Visitor(name: user?.name, display: user?.displayName, color: color, avatar: avatar,
                                                              photo: user.flatMap { UserPhotos.address(name: $0.name, stamp: $0.photo) },
                                                              away: away, folder: folder, view: view, session: session)
            }
            if visitors[key]?.isEmpty == true { visitors.removeValue(forKey: key) }
            return peopleKeyLocked(key) != before
        }
        if changed { announcePeople(key) }
    }

    /// A lapletöltéskor (szkript nélkül is) felvett oldaltérkép-néző azonosítója a munkamenetéből.
    static func pageClient(_ session: String) -> String { "page-" + session }

    private func expireVisitorsLocked() {
        for key in Array(visitors.keys) {
            visitors[key] = visitors[key]?.filter { $0.value.seen.duration(to: .now) <= .seconds(45) }
            if visitors[key]?.isEmpty == true { visitors.removeValue(forKey: key) }
        }
    }

    private var lastSweep = ContinuousClock.now

    /// Minden szoba lejárt résztvevőinek kiejtése, legfeljebb 45 mp-enként (szobazár nélkül hívandó).
    private func expireInactiveRooms() {
        let due = lock.withLock { () -> Bool in
            guard lastSweep.duration(to: .now) > .seconds(45) else { return false }
            lastSweep = .now
            return true
        }
        guard due else { return }
        for key in roomKeys() {
            withRoom(key, people: true) { $0?.expire(hold: idleHold, grace: disconnectGrace) }
        }
    }

    /// A projekt jelenlévői (a projekt minden szobájából, az oldaltérkép Felhasználók szekciójához): a bejelentkezettek
    /// nevenként egyszer (színnel, avatarral, a helyeikkel), név szerint rendezve, és a vendégek (fiók nélküliek) száma.
    func projectPeople(_ project: String) -> (users: [ProjectPerson], guests: Int) {
        lock.withLock { peopleLocked(WorksheetPath.encodeSegment(project)) }
    }

    private func peopleLocked(_ key: String) -> (users: [ProjectPerson], guests: Int) {
        // A vendégek munkamenetenként egyszer (szerkesztőben és oldaltérképen, több lapfülön is ugyanaz az ember);
        // munkamenet nélkül lapfülenként.
        var users: [String: ProjectPerson] = [:], guestKeys = Set<String>()
        // A szoba kulcsa a lap kódolt útvonala (`projekt/mappa/lap`): a helyhez a projekt utáni rész, olvashatóan.
        let readable = { (parts: [Substring]) in parts.map { String($0).removingPercentEncoding ?? String($0) }.joined(separator: "/") }
        for (roomKey, entries) in roster where roomKey.split(separator: "/").first.map(String.init) == key {
            let sheet = readable(Array(roomKey.split(separator: "/").dropFirst()))
            for peer in entries {
                guard let name = peer.name else { guestKeys.insert(peer.session.map { "s:" + $0 } ?? "p:" + peer.id); continue }
                users[name, default: ProjectPerson(name: name, color: peer.color, avatar: peer.avatar ?? 1, photo: peer.photo, display: peer.display)].places
                    .append(ProjectPlace(sheet: sheet, folder: nil, chat: false, editing: peer.editing, away: peer.away))
            }
        }
        // Az oldaltérképet nézők is (a lejártak nélkül).
        for (client, visitor) in visitors[key] ?? [:] where visitor.seen.duration(to: .now) <= .seconds(45) {
            guard let name = visitor.name else { guestKeys.insert(visitor.session.map { "s:" + $0 } ?? "v:" + client); continue }
            users[name, default: ProjectPerson(name: name, color: visitor.color, avatar: visitor.avatar, photo: visitor.photo, display: visitor.display)].places
                .append(ProjectPlace(sheet: nil, folder: visitor.folder, chat: visitor.view == "chat", editing: false, away: visitor.away))
        }
        for name in users.keys { users[name]?.places.sort { $0.order < $1.order } }
        return (users.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, guestKeys.count)
    }

    /// A projekt jelenlévőinek változásakor a projekt minden szobájának bejelentkezett résztvevője megkapja a teljes
    /// listát (WebSocketen; szobazár nélkül hívandó): a szerkesztő a lapon kívülieket is mutatja.
    private func broadcastPeople(_ key: String) {
        struct Frame: Encodable { let projectPeople: [ProjectPersonView] }
        let people = lock.withLock { peopleLocked(key).users.map(\.view) }
        guard let data = try? JSONEncoder().encode(Frame(projectPeople: people)) else { return }
        let message = String(decoding: data, as: UTF8.self), prefix = key + "/"
        for roomKey in roomKeys({ $0.hasPrefix(prefix) || $0 == key }) {
            withRoom(roomKey) { room in
                for peer in (room?.peers ?? [:]).values where peer.name != nil { peer.socket?.send(message) }
            }
        }
    }

    /// A Felhasználók szekció változásának jele: a nevek mellett a helyek és a fókusz is (a felugró adatok és a szürke gomb).
    private func peopleKeyLocked(_ key: String) -> String {
        let people = peopleLocked(key)
        return people.users.map { $0.name + ":" + $0.places.map(\.order).joined(separator: ",") }.joined(separator: "\n") + "|" + String(people.guests)
    }

    /// Egy szoba kiürült: az utolsó résztvevő is elhagyta a lapot – a lap várakozó bélyegképe most
    /// készül el (WorksheetStore.flushThumbnail; amíg bent volt valaki, a kártyákon a régi kép maradt).
    private func roomClosed(_ key: String) {
        let store = self.store
        // A szoba bezárásakor az élő lap teljes kiírása, utána a bélyegkép. A fájlhasználati index (UsageIndex.swift): a lap
        // elhagyásakor a lemezre kerül; ha a projektben már senki sincs, teljes felülvizsgálat.
        let project = String(key.split(separator: "/").first ?? "")
        let empty = roomKeys { $0.split(separator: "/").first.map(String.init) == project }.isEmpty
        DispatchQueue.global(qos: .utility).async {
            store.flushLive(); store.flushThumbnail(key)
            store.usageSheetLeft(key)
            if empty { store.usageProjectReview(project.removingPercentEncoding ?? project) }
        }
    }

    /// Bent van-e valaki a lapon (a lap címe a kulcs): a bélyegkép addig nem készül újra (WorksheetStore.sheetOccupied).
    func occupied(_ key: String) -> Bool {
        lock.withLock { roster[key]?.isEmpty == false }
    }

    init(store: WorksheetStore) {
        self.store = store
        logins = LoginLog(file: URL(fileURLWithPath: store.dataDirectoryPath).appendingPathComponent(".logins.json"))
    }

    func presence(_ path: WorksheetPath, user: User?, client: String, action: String, node: String?, edge: String? = nil,
                  since: String?, loop: any EventLoop, editing: Bool = false,
                  revision: Int? = nil, checkpointRevision: Int? = nil, unlocks: Set<String> = [], point: Point? = nil,
                  away: Bool? = nil, mode: String? = nil, session: String? = nil, target: String? = nil,
                  nodes: [String]? = nil, edges: [String]? = nil, handover: String? = nil, answer: Bool? = nil,
                  check: SyncCheck? = nil, healed: SyncHealed? = nil, slim: Bool = false) throws -> (LiveState, EventLoopFuture<Void>?) {
        expireInactiveRooms()
        let project = String(path.url.split(separator: "/").first ?? "")
        let (closing, restarting) = lock.withLock { (self.closing, self.restarting) }
        // A szoba zárja alatt (a lap betöltése is: a lap áthelyezése / törlése így nem hagyhat maga után árva szobát).
        // A projekt jelenlévőinek változásakor (belépés, kilépés) az oldaltérképek és a szerkesztők frissülnek (`settle`).
        var result = try withRoom(path.url, create: true, people: true) { (slot: inout Room?) -> (LiveState, EventLoopFuture<Void>?) in
            var board = try store.load(path, user: user, unlocks: unlocks)
            let access = try store.access(path, sheet: board, user: user, unlocks: unlocks)
            var room = slot ?? Room()
            room.path = path
            room.expire(hold: idleHold, grace: disconnectGrace)
            room.revision = board.revision
            if let existing = room.peers[client], existing.name != user?.name { throw Abort(.forbidden) }
            if action == "snapshot" && room.peers[client] == nil { throw Abort(.gone) }
            if action == "leave" {
                let leaving = room.peers.removeValue(forKey: client)
                room.hideCursor(leaving)
                leaving?.socket?.close(promise: nil)
                leaving?.waiter?.succeed(())
                if !room.peers.values.contains(where: \.editing) { room.checkpoint = nil }
                if room.presentation?.client == client { room.presentation = nil }
                if room.departed() { scheduleDepartureWake(path.url, on: loop) }
            } else {
                if action == "checkpoint" || action == "resign" {
                    guard access.editable, room.peers[client]?.editing == true,
                          var checkpoint = room.checkpoint else { throw Abort(.forbidden) }
                    guard revision == board.revision, checkpointRevision == checkpoint.revision else {
                        throw Abort(.preconditionFailed, reason: "A munkalap vagy a visszaállítási pont megváltozott. Ellenőrizd, majd próbáld újra.")
                    }
                    if action == "resign" {
                        checkpoint.revision = board.revision
                        board = try store.update(path, worksheet: checkpoint, user: user, restoring: true, unlocks: unlocks)
                        room.revision = board.revision
                        room.log.removeAll()
                        pages.publish(.content, at: path)
                        store.scheduleThumbnail(path)
                        for id in Array(room.peers.keys) {
                            room.peers[id]?.node = nil
                            room.peers[id]?.edge = nil
                        }
                    }
                    room.checkpoint = board
                    room.changed()
                }
                if room.peers[client] == nil {
                    var peer = Peer(name: user?.name, role: user?.role, color: user == nil && !access.editable ? "" : user?.color ?? room.guestColor())
                    if user == nil { peer.guest = room.guestNumber(session: session) }
                    room.peers[client] = peer
                    room.changed()
                }
                if let color = user?.color, room.peers[client]?.color != color {
                    room.peers[client]?.color = color
                    room.changed()
                }
                // A „status” kérés és minden hosszú lekérdezés hozza, hogy a résztvevő nézi-e a lapot.
                if let away {
                    if room.peers[client]?.away != away {
                        room.peers[client]?.away = away
                        if away {
                            room.hideCursor(room.peers[client])
                            room.peers[client]?.cursor = nil
                        }
                        room.changed()
                    }
                }
                if let session { room.peers[client]?.session = session }
                let photo = user.flatMap { UserPhotos.address(name: $0.name, stamp: $0.photo) }
                if room.peers[client]?.avatar != user?.avatar || room.peers[client]?.display != user?.displayName || room.peers[client]?.photo != photo {
                    room.peers[client]?.avatar = user?.avatar
                    room.peers[client]?.display = user?.displayName
                    room.peers[client]?.photo = photo
                    room.changed()
                }
                if editing && action == "poll" {
                    guard access.editable else { throw Abort(.forbidden) }
                    room.peers[client]?.editing = true
                    if room.checkpoint == nil { room.checkpoint = board; room.changed() }
                }
                room.peers[client]?.seen = .now
                if ["select", "ping", "present", "unpresent", "checkpoint", "resign", "group", "grab", "handover"].contains(action) { room.peers[client]?.active = .now }
                // Csoportzár a húzás idejére (5. fázis): a kért dobozok lefoglalása; üres lista: elengedés. Ha bármelyiket
                // más fogja (kijelölte és nem tétlen, vagy a saját csoportjával húzza), a kérés elutasítva (423) – az nyer,
                // aki előbb fogta meg.
                if action == "grab" {
                    guard access.editable else { throw Abort(.forbidden) }
                    let present = Set(board.nodes.map(\.id))
                    let wanted = Set((nodes ?? []).prefix(2_000).filter { present.contains($0) })
                    if !wanted.isEmpty {
                        let others = room.peers.filter { $0.key != client && !$0.value.viewing }
                        if let owner = others.values.first(where: { peer in
                            !peer.grab.isDisjoint(with: wanted) || (!peer.isIdle(idleHold)
                                && (peer.node.map(wanted.contains) == true || peer.group.contains(where: wanted.contains)))
                        }) {
                            throw Abort(.locked, reason: "\(owner.name ?? "Vendég") már fogja a kijelölés egy részét.")
                        }
                        // Tétlen kijelölésből (egy doboz vagy többes) a húzott dobozok átkerülnek.
                        for (key, peer) in others {
                            let lost = peer.node.flatMap { wanted.contains($0) ? $0 : nil }
                            guard lost != nil || peer.group.contains(where: wanted.contains) else { continue }
                            room.peers[key]?.group = peer.group.filter { !wanted.contains($0) }
                            if let lost {
                                room.peers[key]?.node = nil
                                room.peers[key]?.edge = nil
                                room.peers[key]?.idle = false
                                room.peers[key]?.lost = LostHold(node: lost, by: user?.name ?? "Vendég")
                                room.changed()
                            }
                            room.announceHold(key)
                        }
                    }
                    // A csoporttal húzott szabad végű vonalak (legfeljebb 500, a lapon lévők): a látványhoz. Csak vonalakból
                    // álló kijelölésnél ezek adják a húzott csoportot (dobozok nélkül). Ami más húzott csoportjában vagy
                    // (nem tétlen) kijelölésében van, kimarad.
                    let lines = Set(board.edges.map(\.id))
                    var held = Set<String>()
                    for (key, peer) in room.peers where key != client && !peer.viewing {
                        held.formUnion(peer.wires)
                        if !peer.isIdle(idleHold) { held.formUnion(peer.groupEdges); if let edge = peer.edge { held.insert(edge) } }
                    }
                    var seen = Set<String>()
                    let wires = (edges ?? []).prefix(500).filter { lines.contains($0) && !held.contains($0) && seen.insert($0).inserted }
                    if room.peers[client]?.grab != wanted || room.peers[client]?.wires != wires {
                        room.peers[client]?.grab = wanted
                        room.peers[client]?.wires = wires
                        room.announceHold(client)
                    }
                }
                // Többes kijelölés: a lapon lévő dobozok és vonalak, fajtánként legfeljebb 2000. Foglal: ami más (nem tétlen)
                // kijelölésében vagy húzott csoportjában van, kimarad (az nyer, aki előbb jelölte ki; a válaszban a saját sor
                // mutatja, mi maradt), a tétlen kijelölésből átkerül. A többiek a jelenlét-keretben látják.
                if action == "group" {
                    guard access.editable else { throw Abort(.forbidden) }
                    let others = room.peers.filter { $0.key != client && !$0.value.viewing }
                    var heldNodes = Set<String>(), heldEdges = Set<String>()
                    for peer in others.values {
                        heldNodes.formUnion(peer.grab)
                        heldEdges.formUnion(peer.wires)
                        guard !peer.isIdle(idleHold) else { continue }
                        if let node = peer.node { heldNodes.insert(node) }
                        if let edge = peer.edge { heldEdges.insert(edge) }
                        heldNodes.formUnion(peer.group)
                        heldEdges.formUnion(peer.groupEdges)
                    }
                    let present = Set(board.nodes.map(\.id)), lines = Set(board.edges.map(\.id))
                    var seenNodes = Set<String>(), seenEdges = Set<String>()
                    let group = Array((nodes ?? []).filter { present.contains($0) && !heldNodes.contains($0) && seenNodes.insert($0).inserted }.prefix(2_000))
                    let groupEdges = Array((edges ?? []).filter { lines.contains($0) && !heldEdges.contains($0) && seenEdges.insert($0).inserted }.prefix(2_000))
                    let takenNodes = Set(group), takenEdges = Set(groupEdges)
                    for (key, peer) in others where peer.isIdle(idleHold) {
                        let lostNode = peer.node.map(takenNodes.contains) == true, lostEdge = peer.edge.map(takenEdges.contains) == true
                        let keptNodes = peer.group.filter { !takenNodes.contains($0) }, keptEdges = peer.groupEdges.filter { !takenEdges.contains($0) }
                        guard lostNode || lostEdge || keptNodes.count != peer.group.count || keptEdges.count != peer.groupEdges.count else { continue }
                        room.peers[key]?.group = keptNodes
                        room.peers[key]?.groupEdges = keptEdges
                        if lostEdge { room.peers[key]?.edge = nil }
                        if lostNode, let node = peer.node {
                            room.peers[key]?.node = nil
                            room.peers[key]?.edge = nil
                            room.peers[key]?.idle = false
                            room.peers[key]?.lost = LostHold(node: node, by: user?.name ?? "Vendég")
                            room.changed()
                        }
                        room.announceHold(key)
                    }
                    if room.peers[client]?.group != group || room.peers[client]?.groupEdges != groupEdges {
                        room.peers[client]?.group = group
                        room.peers[client]?.groupEdges = groupEdges
                        room.peers[client]?.heldSince = .now
                        room.peers[client]?.idle = false
                        room.announceHold(client)
                    }
                }
                // Válasz a kijelölés elkérésére (MCP `request_selection`): átadáskor a felhasználó minden ablakának foglalása
                // és többes kijelölése megszűnik; a kérés minden ablakából eltűnik.
                if action == "handover" {
                    guard let handover, let answer, let peer = room.peers[client], peer.handover?.id == handover else {
                        throw Abort(.conflict, reason: "A kijelölés elkérése már lejárt.")
                    }
                    for (id, other) in room.peers where other.name == peer.name && other.handover?.id == handover {
                        room.peers[id]?.handover = nil
                        if answer {
                            room.peers[id]?.node = nil
                            room.peers[id]?.edge = nil
                            room.peers[id]?.group = []
                            room.peers[id]?.groupEdges = []
                            room.peers[id]?.grab = []
                            room.peers[id]?.idle = false
                        }
                    }
                    lock.withLock {
                        if handoverSignals[handover] != nil, handoverAnswers[handover] == nil {
                            handoverAnswers[handover] = answer
                            handoverSignals[handover]?.signal()
                        }
                    }
                    room.changed()
                }
                if action == "ping" {
                    guard user != nil || access.editable, let peer = room.peers[client], peer.seen.duration(to: .now) < .seconds(45),
                          node.map({ id in board.nodes.contains { $0.id == id } }) ?? (point?.isValid == true) else { throw Abort(.forbidden) }
                    struct Ping: Encodable {
                        let ping = true
                        let revision: Int
                        let node: String?
                        let point: Point?
                        /// A pinget küldő színe, neve és avatarja (a ping és a képernyőn kívüli ping nyila ezzel rajzolódik).
                        let color: String
                        let name: String
                        let avatar: Int?
                        let photo: String?
                        let guest: Int?
                        /// A küldő azonosítója (`Participant.id`).
                        let peer: String
                    }
                    let data = try JSONEncoder().encode(Ping(revision: board.revision, node: node, point: point, color: peer.color,
                                                             name: peer.name ?? "Vendég", avatar: peer.avatar ?? (peer.name == nil ? nil : 1),
                                                             photo: peer.photo, guest: peer.name == nil ? peer.guest : nil,
                                                             peer: peer.cursorID))
                    for (id, receiver) in room.peers where id != client {
                        receiver.socket?.send(String(decoding: data, as: UTF8.self))
                    }
                }
                // Előadás indítása / befejezése. Egyszerre egy előadó lehet; a futó előadást csak admin veheti át.
                if action == "present" {
                    guard let user, let mode, ["invite", "forced"].contains(mode) else { throw Abort(.forbidden) }
                    if let current = room.presentation, current.client != client, let presenter = room.peers[current.client],
                       user.role != .admin {
                        throw Abort(.locked, reason: "\(presenter.name ?? "Vendég") már előad.")
                    }
                    room.presentation = Presentation(client: client, mode: mode, rect: room.presentation?.client == client ? room.presentation?.rect : nil)
                    room.changed()
                }
                // Előadás közben lapváltás (az előadó laplinkre kattintott vagy a fejlécben léptetett): a cím a többiek
                // WebSocketjén megy, a csatlakozott követők a lapra lépnek (editor.js `receivePresentFrame`). Csak az
                // előadótól, csak a szerver saját címe (perjellel kezdődő út, séma és gépnév nélkül); nem tárolódik.
                if action == "present-goto" {
                    guard let target, target.utf8.count <= 2000, target.hasPrefix("/"), !target.hasPrefix("//"), !target.contains("\\"),
                          !target.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { throw Abort(.badRequest) }
                    guard room.presentation?.client == client, let sender = room.peers[client] else { throw Abort(.forbidden) }
                    struct Relay: Encodable { let pr: String; let go: String }
                    let data = try JSONEncoder().encode(Relay(pr: sender.cursorID, go: target))
                    for (id, receiver) in room.peers where id != client { receiver.socket?.send(String(decoding: data, as: UTF8.self)) }
                }
                if action == "unpresent" {
                    if let current = room.presentation, current.client == client || user?.role == .admin {
                        room.presentation = nil
                        room.changed()
                    }
                }
                if action == "select" || action == "view-select" {
                    let viewing = action == "view-select"
                    guard viewing ? user != nil : access.editable else { throw Abort(.forbidden) }
                    if let node {
                        guard board.nodes.contains(where: { $0.id == node }) else { throw Abort(.notFound) }
                        if !viewing, let holder = room.peers.first(where: { $0.key != client && $0.value.grab.contains(node) }) {
                            throw Abort(.locked, reason: "\(holder.value.name ?? "Vendég") éppen mozgatja ezt a dobozt.")
                        }
                        if !viewing, let owner = room.peers.first(where: { $0.key != client && !$0.value.viewing && $0.value.node == node }) {
                            // Tétlen foglalás (legalább `idleHold` ideje fogja, és azóta nem csinált semmit): átvehető;
                            // a régi gazdája a következő lekérdezésben értesül (`lost`).
                            guard owner.value.isIdle(idleHold) else {
                                throw Abort(.locked, reason: "\(owner.value.name ?? "Vendég") már kijelölte ezt a dobozt.")
                            }
                            room.peers[owner.key]?.node = nil
                            room.peers[owner.key]?.edge = nil
                            room.peers[owner.key]?.idle = false
                            room.peers[owner.key]?.lost = LostHold(node: node, by: user?.name ?? "Vendég")
                            room.changed()
                        }
                    }
                    // Más többes kijelölésének doboza: foglalt; tétlen kijelölésből átvehető (kikerül a csoportjából).
                    if let node, !viewing, let owner = room.peers.first(where: { $0.key != client && !$0.value.viewing && $0.value.group.contains(node) }) {
                        guard owner.value.isIdle(idleHold) else {
                            throw Abort(.locked, reason: "\(owner.value.name ?? "Vendég") már kijelölte ezt a dobozt.")
                        }
                        room.peers[owner.key]?.group.removeAll { $0 == node }
                        room.announceHold(owner.key)
                    }
                    if let edge {
                        guard node == nil, board.edges.contains(where: { $0.id == edge }) else { throw Abort(.notFound) }
                        // A vonal is foglal: más (nem tétlen) kijelölt vonala, többes kijelölésének vagy húzott csoportjának
                        // vonala nem jelölhető ki; a tétlen kijelölésből átvehető.
                        if !viewing, let owner = room.peers.first(where: { $0.key != client && !$0.value.viewing
                            && ($0.value.edge == edge || $0.value.groupEdges.contains(edge) || $0.value.wires.contains(edge)) }) {
                            guard !owner.value.wires.contains(edge), owner.value.isIdle(idleHold) else {
                                throw Abort(.locked, reason: "\(owner.value.name ?? "Vendég") már kijelölte ezt a vonalat.")
                            }
                            if room.peers[owner.key]?.edge == edge { room.peers[owner.key]?.edge = nil }
                            room.peers[owner.key]?.groupEdges.removeAll { $0 == edge }
                            room.peers[owner.key]?.idle = false
                            room.announceHold(owner.key)
                        }
                    }
                    if room.peers[client]?.node != node || room.peers[client]?.edge != edge || room.peers[client]?.viewing != viewing {
                        if room.peers[client]?.node != node || room.peers[client]?.edge != edge { room.peers[client]?.heldSince = .now }
                        room.peers[client]?.viewing = viewing
                        room.peers[client]?.edge = edge
                        room.peers[client]?.node = node
                        room.peers[client]?.idle = false
                        room.announceHold(client)
                    }
                }
            }
            if action == "ready", restarting { lock.withLock { _ = restartReady.insert(path.url + "\n" + client) } }
            // Szinkronellenőrzés (8. fázis): a kliens lapkódja az azonos sorszámú lap kódjával mérődik. Eltérésnél a
            // válasz azonnal megy (nincs várakozás), a kliens csendben újratölt, és a következő kérésben jelenti, mit talált.
            var drift: Int?
            if room.peers[client] != nil {
                if let healed { noteHealed(healed, path: path, user: user) }
                if let check {
                    if room.prints?.revision != board.revision {
                        // Az első ellenőrzés, vagy a lap a szobát megkerülve változott: a kód a mostani lapból készül.
                        let prints = SheetFingerprint(board)
                        room.prints = prints
                        room.codes = [(board.revision, prints.code)]
                    }
                    if let known = room.codes.last(where: { $0.revision == check.revision }) {
                        if known.code == check.code { room.peers[client]?.synced = check }
                        else {
                            drift = check.revision
                            room.peers[client]?.synced = nil
                            let repeated = room.peers[client]?.drifted == check.revision
                            room.peers[client]?.drifted = check.revision
                            if !repeated { store.alerts.recordNotice(path: path.url, reason: "Szinkroneltérés: \(user?.name ?? "vendég") lapja a \(check.revision). sorszámnál eltért a szerverétől (kód: \(check.code), a szerveren \(known.code)); a szerkesztő újratölti a lapot.") }
                        }
                    }
                }
            }
            var wait: EventLoopFuture<Void>?
            if action == "poll", since == room.version, drift == nil, !closing, !restarting {
                let promise = loop.makePromise(of: Void.self)
                room.peers[client]?.waiter?.succeed(())
                room.peers[client]?.waiter = promise
                let timeout = loop.scheduleTask(in: .seconds(12)) { promise.succeed(()) }
                promise.futureResult.whenComplete { _ in timeout.cancel() }
                wait = promise.futureResult
            }
            // A lap és a visszaállítási pont összevetése a teljes lapot járja be: sorszámpáronként egyszer (nem kérésenként).
            var changed = false
            if let checkpoint = room.checkpoint {
                if let known = room.checkpointDiff, known.revision == board.revision, known.checkpoint == checkpoint.revision {
                    changed = known.changed
                } else {
                    var comparable = board
                    comparable.revision = checkpoint.revision
                    comparable.resetRevision = checkpoint.resetRevision
                    comparable.schemaVersion = checkpoint.schemaVersion
                    changed = checkpoint != comparable
                    room.checkpointDiff = (board.revision, checkpoint.revision, changed)
                }
            }
            var state = LiveState(version: room.version, revision: board.revision, checkpointRevision: room.checkpoint?.revision, checkpointChanged: changed, participants: room.peers.sorted { a, b in
                let adminA = a.value.role == .admin
                let adminB = b.value.role == .admin
                if adminA != adminB { return adminA }
                return a.value.joined == b.value.joined ? a.key < b.key : a.value.joined < b.value.joined
            }.map {
                Participant(id: $0.value.cursorID, name: $0.value.name ?? "Vendég", color: $0.value.color, node: $0.value.node, edge: $0.value.edge, avatar: $0.value.avatar ?? ($0.value.name == nil ? nil : 1),
                            photo: user == nil ? nil : $0.value.photo, guest: $0.value.guest, display: $0.value.display, mine: $0.key == client, viewing: $0.value.viewing, editing: $0.value.editing, away: $0.value.away,
                            idle: $0.value.idle, lost: $0.key == client ? $0.value.lost : nil,
                            wanted: $0.key == client ? $0.value.wanted : nil, handover: $0.key == client ? $0.value.handover : nil,
                            grab: $0.value.grab.isEmpty ? nil : $0.value.grab.sorted(),
                            wires: $0.value.wires.isEmpty ? nil : $0.value.wires,
                            // A saját sor mindig hozza (üresen is): a kliens ebből tudja, mi maradt a többes kijelöléséből.
                            group: $0.value.group.isEmpty && $0.key != client ? nil : $0.value.group,
                            groupEdges: $0.value.groupEdges.isEmpty && $0.key != client ? nil : $0.value.groupEdges)
            })
            // Az átvételről (és az átvételi kísérletről) szóló értesítés egyszer megy ki.
            if room.peers[client]?.lost != nil { room.peers[client]?.lost = nil }
            if room.peers[client]?.wanted != nil { room.peers[client]?.wanted = nil }
            if let presentation = room.presentation, let presenter = room.peers[presentation.client] {
                state.presentation = PresentationState(presenter: presenter.cursorID, name: presenter.name ?? "Vendég", color: presenter.color,
                                                       avatar: presenter.avatar ?? (presenter.name == nil ? nil : 1),
                                                       photo: user == nil ? nil : presenter.photo, mode: presentation.mode,
                                                       rect: presentation.rect)
            }
            state.server = instance
            state.holds = room.holds
            state.idleHold = Int(idleHold.components.seconds)
            state.synced = room.peers[client]?.synced
            state.drift = drift
            if restarting { state.restarting = true }
            // A kijelölés szűkített válasza: csak a saját sor (a jelenlét teljes állapota résztvevőnként ~300 bájt).
            if slim, action == "select" {
                state.participants = state.participants.filter(\.mine)
                state.partial = true
            }
            slot = room.peers.isEmpty ? nil : room
            return (state, wait)
        }
        // A projekt jelenlévői a szoba művelete után: a kivonat már ezt a belépést / kilépést is mutatja.
        if user != nil, result.0.partial != true { result.0.projectPeople = lock.withLock { peopleLocked(project).users.map(\.view) } }
        if let name = user?.name, result.0.partial != true {
            let pending = invites(for: name, project: project)
            result.0.invites = pending.isEmpty ? nil : pending
        }
        return result
    }

    /// A kliens jelentése az eltérés utáni újratöltésről: az Admin „Rendszer” listájába kerül.
    private func noteHealed(_ healed: SyncHealed, path: WorksheetPath, user: User?) {
        let who = user?.name ?? "vendég"
        let list = { (ids: [String]?, name: String) -> String? in
            guard let ids, !ids.isEmpty else { return nil }
            return "\(ids.count) \(name) (\(ids.prefix(5).map { String($0.prefix(40)) }.joined(separator: ", "))\(ids.count > 5 ? ", …" : ""))"
        }
        let reason: String
        switch healed.kind {
        case "drift":
            let parts = [list(healed.nodes, "doboz"), list(healed.edges, "vonal"), healed.sheet == true ? "a lap mezői" : nil,
                         healed.order == true ? "a rajzolási sorrend" : nil].compactMap { $0 }
            reason = "Szinkroneltérés javítva (\(who), \(healed.revision). sorszám): eltért " + (parts.isEmpty ? "a lap" : parts.joined(separator: ", ")) + "."
        case "repeat":
            reason = "Szinkronellenőrzés kikapcsolva (\(who), \(healed.revision). sorszám): a lap három egymás utáni újratöltés után is eltért."
        case "codec":
            reason = "Szinkronellenőrzés kikapcsolva (\(who), \(healed.revision). sorszám): az újratöltött lap kódja a szerkesztőben változatlan, a két kódoló nem egyezik ezen a lapon."
        default:
            reason = "Szinkroneltérés után a lap újratöltve (\(who), \(healed.revision). sorszám); a lap közben változott, az eltérés helye nem állapítható meg."
        }
        store.alerts.recordNotice(path: path.url, reason: reason)
    }

    /// Egy .web tartalma megváltozott (Weboldal frissítése): a projekt minden nyitott szerkesztője jelzést kap a
    /// WebSocketen (`{"webUpdated": "/projekt/…/név.web/", "scripts": …}`), és újratölti a rá mutató élő ablakokat.
    func webUpdated(project: String, url: String, scripts: String?) {
        struct Frame: Encodable { let webUpdated: String; let scripts: String? }
        guard let data = try? JSONEncoder().encode(Frame(webUpdated: url, scripts: scripts)) else { return }
        let message = String(decoding: data, as: UTF8.self)
        for key in roomKeys({ $0.split(separator: "/").first.map(String.init) == project }) {
            withRoom(key) { room in
                // Az új tartalomra a régi oldalon végzett műveletek nem érvényesek.
                for (node, log) in room?.webLogs ?? [:] where log.page.hasPrefix(url) { room?.webLogs[node] = nil }
                for peer in (room?.peers ?? [:]).values { peer.socket?.send(message) }
            }
        }
    }

    /// A lap .web pillanatképei (doboz → változat).
    static func webSnapshots(_ sheet: Worksheet) -> [String: String] {
        Dictionary(sheet.nodes.compactMap { node in node.webSnapshot == nil && node.webManual == nil && node.webPlain == nil ? nil : (node.id, (node.webSnapshot ?? "") + "|" + (node.webManual ?? "") + "|" + (node.webPlain ?? "") + "|" + (node.webView ?? "")) },
                   uniquingKeysWith: { first, _ in first })
    }

    /// `ownSelections`: a mentő felhasználó saját (másik ablakban lévő) kijelölése nem zárja a dobozt – a külön ablakos
    /// szövegszerkesztő így akkor is menthet, ha a lap szerkesztőjében ugyanő éppen kijelölve tartja a dobozt.
    /// `agent`: a mentés a felhasználó AI ügynökétől jön (MCP). A kijelölt doboz módosításakor átveszi a kijelölést a
    /// felhasználó saját kijelöléseinél (mindig) és a tétlen foglalásoknál (`idleHold`); a gazda értesül (`lost`). Más
    /// felhasználó tevékeny kijelölésénél hibát kap, a gazda erről is értesül (`wanted`), és semmi nem mentődik.
    /// A szerkesztőből érkező mentés is átveszi a tétlen foglalású dobozt, amelyet módosít (pl. a húzott konténer belső
    /// dobozát): a szerkesztő a tétlen foglalást szabadnak veszi.
    func update(_ path: WorksheetPath, sheet: Worksheet, user: User?, client: String?, unlocks: Set<String> = [], restoring: Bool = false,
                ownSelections: Bool = false, agent: Bool = false) throws -> Worksheet {
        // `create`: a szoba nélküli mentés (MCP, fájlművelet) is a lap zárja alatt fut, így nem keresztezi egy éppen
        // belépő résztvevő lapbetöltését (a szoba ettől nem jön létre).
        try withRoom(path.url, create: true, people: true) { slot in
            try updateLocked(path, in: &slot, sheet: sheet, user: user, client: client, unlocks: unlocks, restoring: restoring,
                             ownSelections: ownSelections, agent: agent)
        }
    }

    /// A mentés a lap szobájának zárja alatt (`update` és `patch` hívja); `slot`: a szoba, ha van.
    /// `touched`: a beküldött lap a mostanihoz képest legfeljebb ezekben az objektumokban változott (különbségként
    /// feltöltött mentés): a foglalások ellenőrzése, a lap ellenőrzése és az összevetés ezekre szűkül.
    private func updateLocked(_ path: WorksheetPath, in slot: inout Room?, sheet: Worksheet, user: User?, client: String?, unlocks: Set<String> = [],
                              restoring: Bool = false, ownSelections: Bool = false, agent: Bool = false,
                              touched: ChangedObjects? = nil) throws -> Worksheet {
        do {
            slot?.expire(hold: idleHold, grace: disconnectGrace)
            var snapshotsBefore: [String: String] = [:]
            // Az AI ügynök által, illetve tétlenség miatt átvett kijelölések (résztvevő → doboz); csak sikeres mentés után szűnnek meg.
            var taken: [(peer: String, node: String)] = []
            var before: Worksheet?
            // Nyitott szobában a lap nem íródik ki mentésenként: az élő lap a memóriában érvényes, a különbség a naplóba
            // kerül (WorksheetStore „Élő lap és napló”, 4. fázis).
            let journaled = !restoring && slot != nil
            // A mentett lap különbsége: nyitott szobánál a tároló adja (a szűkített összevetésből), különben itt készül.
            var change: WorksheetPatch?
            let saved = try store.update(path, worksheet: sheet, user: user, restoring: restoring, unlocks: unlocks, deferred: journaled,
                                         touched: journaled ? touched : nil, diff: { change = $0 }) { current in
                before = current
                snapshotsBefore = Self.webSnapshots(current)
                // Visszaállításkor a más által kijelölt dobozok nem akadályoznak; a kijelölések alább megszűnnek.
                if restoring { return }
                if let client {
                    guard let peer = slot?.peers[client], peer.name == user?.name else {
                        throw Abort(.conflict, reason: "Kapcsolódj újra a munkalaphoz.")
                    }
                    slot?.peers[client]?.active = .now
                }
                guard let room = slot else { return }
                let holders = room.peers.filter { $0.key != client && !$0.value.viewing && $0.value.node != nil
                    && !(ownSelections && $0.value.name == user?.name) }
                let grabbed = room.grabbed(except: client)
                // Más (nem tétlen) többes kijelölésének dobozai, és a mások által fogott vonalak (egy kijelölt vonal, a többes
                // kijelölés vonalai, a húzott csoport vonalai): senki nem módosíthatja őket, az AI ügynök sem.
                var grouped = Set<String>(), heldLines = Set<String>()
                for (id, peer) in room.peers where id != client && !peer.viewing && !(ownSelections && peer.name == user?.name) {
                    heldLines.formUnion(peer.wires)
                    guard !peer.isIdle(idleHold) else { continue }
                    grouped.formUnion(peer.group)
                    heldLines.formUnion(peer.groupEdges)
                    if let edge = peer.edge { heldLines.insert(edge) }
                }
                guard !holders.isEmpty || !grabbed.isEmpty || !grouped.isEmpty || !heldLines.isEmpty else { return }
                if !heldLines.isEmpty {
                    let lineCandidates = touched?.edges
                    let sentLines = Dictionary(sheet.edges.filter { lineCandidates?.contains($0.id) ?? true }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                    let changedLines = current.edges.filter { (lineCandidates?.contains($0.id) ?? true) && sentLines[$0.id] != $0 }.map(\.id)
                    guard heldLines.isDisjoint(with: changedLines) else { throw Abort(.locked, reason: "A vonalat egy másik felhasználó jelölte ki.") }
                }
                // Különbségként feltöltött mentésnél csak az érintett dobozokat kell összevetni (a többi változatlan).
                let candidates = touched?.nodes
                let submitted = Dictionary(sheet.nodes.filter { candidates?.contains($0.id) ?? true }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                // Removing the last cable also removes its orphaned connection point.
                let changed = Set(current.nodes.filter { (candidates?.contains($0.id) ?? true) && submitted[$0.id] != $0 && !($0.isJunction && submitted[$0.id] == nil) }.map(\.id))
                // Más éppen húzott csoportja (csoportzár): senki nem módosíthatja, az AI ügynök sem veheti át.
                guard changed.isDisjoint(with: grabbed) else { throw Abort(.locked, reason: "A dobozt egy másik felhasználó éppen mozgatja.") }
                guard changed.isDisjoint(with: grouped) else { throw Abort(.locked, reason: "A dobozt egy másik felhasználó jelölte ki.") }
                let touched = holders.filter { changed.contains($0.value.node!) }
                guard !touched.isEmpty else { return }
                // Tétlen foglalás átvehető; az AI ügynök a saját felhasználója kijelölését mindig átveheti.
                let blocked = touched.filter { !(agent && user != nil && $0.value.name == user?.name) && !$0.value.isIdle(idleHold) }
                if !blocked.isEmpty {
                    if agent, let user {
                        for (id, peer) in blocked {
                            slot?.peers[id]?.wanted = LostHold(node: peer.node!, by: user.name, agent: true)
                        }
                        slot?.changed()
                    }
                    throw Abort(.locked, reason: "A dobozt egy másik felhasználó jelölte ki.")
                }
                taken = touched.map { ($0.key, $0.value.node!) }
            }
            if var room = slot {
                room.revision = saved.revision
                let ids = Set(saved.nodes.map(\.id))
                let edges = Set(saved.edges.map(\.id))
                // Változott-e a jelenlét (foglalás, átvétel): csak ekkor kell mindenkinek új állapot a hosszú lekérdezésen.
                var presenceChanged = false
                for (id, peer) in room.peers {
                    if let node = peer.node, restoring || !ids.contains(node) { room.peers[id]?.node = nil; presenceChanged = true }
                    if let edge = peer.edge, restoring || !edges.contains(edge) { room.peers[id]?.edge = nil; presenceChanged = true }
                    if !peer.grab.isEmpty, restoring || !peer.grab.isSubset(of: ids) {
                        room.peers[id]?.grab = restoring ? [] : peer.grab.intersection(ids)
                        presenceChanged = true
                    }
                    if !peer.wires.isEmpty, restoring || peer.wires.contains(where: { !edges.contains($0) }) {
                        room.peers[id]?.wires = restoring ? [] : peer.wires.filter(edges.contains)
                        presenceChanged = true
                    }
                    if !peer.group.isEmpty, restoring || peer.group.contains(where: { !ids.contains($0) }) {
                        room.peers[id]?.group = restoring ? [] : peer.group.filter(ids.contains)
                        presenceChanged = true
                    }
                    if !peer.groupEdges.isEmpty, restoring || peer.groupEdges.contains(where: { !edges.contains($0) }) {
                        room.peers[id]?.groupEdges = restoring ? [] : peer.groupEdges.filter(edges.contains)
                        presenceChanged = true
                    }
                }
                for item in taken where room.peers[item.peer]?.node == item.node {
                    let own = agent && room.peers[item.peer]?.name == user?.name
                    room.peers[item.peer]?.node = nil
                    room.peers[item.peer]?.edge = nil
                    room.peers[item.peer]?.idle = false
                    room.peers[item.peer]?.lost = LostHold(node: item.node, by: user?.name ?? "Vendég", agent: agent ? true : nil, own: own ? true : nil)
                    presenceChanged = true
                }
                if room.checkpoint != nil, !room.peers.values.contains(where: \.editing) { room.checkpoint = nil; presenceChanged = true }
                // A mentés különbsége a többieknek a WebSocketen megy (a mentő a választ kapja); a hosszú lekérdezés csak
                // annál tér vissza, akinek nincs élő WebSocketje (ő a naplóból pótol: `changes`). Visszaállításnál és túl
                // nagy különbségnél nincs keret: a napló megszakad, mindenki a teljes lapot tölti le (mint eddig).
                var frame: String?
                if !restoring, let before, before.revision + 1 == saved.revision {
                    var patch = change ?? WorksheetPatch.between(before, saved)
                    patch.from = before.revision
                    patch.rev = saved.revision
                    frame = Self.patchFrame(patch)
                    if frame != nil {
                        room.record(patch)
                        if journaled { store.appendJournal(path, patch: patch) }
                        // Szinkronellenőrzés: az ujjlenyomat a különbségből frissül (csak a megváltozott objektumok).
                        if room.prints?.revision == before.revision {
                            room.prints?.apply(patch, result: saved)
                            room.codes.append((saved.revision, room.prints?.code ?? 0))
                            if room.codes.count > Room.codesLimit { room.codes.removeFirst(room.codes.count - Room.codesLimit) }
                        } else if room.prints != nil { room.prints = nil; room.codes.removeAll() }
                    }
                }
                if frame == nil { room.prints = nil; room.codes.removeAll() }
                if frame == nil, journaled { store.flushLive() }
                if let frame {
                    for (id, peer) in room.peers where id != client { peer.socket?.send(frame) }
                    if presenceChanged { room.changed() } else { room.wake { $0.socket == nil } }
                } else {
                    room.log.removeAll()
                    room.changed()
                }
                // Saját állapotra állított (vagy törölt) .web doboz műveletei nem maradnak meg.
                if !room.webLogs.isEmpty {
                    for node in saved.nodes where node.webShared == false { room.webLogs[node.id]?.forgetActs() }
                    let present = Set(saved.nodes.map(\.id))
                    room.webLogs = room.webLogs.filter { present.contains($0.key) }
                }
                slot = room
            }
            pages.publish(.content, at: path)
            // A bélyegkép a szerkesztés szünetében készül (nem mentésenként); új vagy törölt .web pillanatkép után azonnal,
            // akkor is, ha valaki bent van a lapon (az oldaltérkép .web dobozán a pillanatkép látszik).
            store.scheduleThumbnail(path, urgent: Self.webSnapshots(saved) != snapshotsBefore)
            return saved
        }
    }

    /// Feltöltés különbségként (docs/szinkron-modositasok-plan.md, 3. fázis): a kliens a nyugtázott lapjához (`base`)
    /// képesti módosításait küldi. A szerver a mostani lapra alkalmazza, **objektumonként az első nyer**: amit a `base`
    /// óta más már módosított (a szobanapló szerint), vagy amit más éppen fog, az kimarad (`rejected`), a többi mentődik.
    /// A válasz a `base` óta történt különbségek lánca (a sajátjával a végén), így a kliens letöltés nélkül a szerver
    /// lapjára áll; ha a lánc nem adható (túl nagy különbség), a teljes lap megy.
    /// 412: a `base` régebbi, mint a szobanapló (vagy a közben történt változásokkal együtt a lap érvénytelen lenne): a
    /// kliens pótol, a saját összefésülésével újraépíti a módosítását, és újra küldi.
    func patch(_ path: WorksheetPath, patch: WorksheetPatch, user: User?, client: String, unlocks: Set<String> = []) throws -> PatchOutcome {
        guard let id = patch.id, !id.isEmpty, id.utf8.count <= 64, let base = patch.base else { throw Abort(.badRequest) }
        var trace = SaveTrace()
        defer { trace.report("különbség " + path.url) }
        return try withRoom(path.url, people: true) { slot in
            trace.mark("várakozás a lap zárjára")
            slot?.expire(hold: idleHold, grace: disconnectGrace)
            guard let room = slot, let peer = room.peers[client], peer.name == user?.name else {
                throw Abort(.conflict, reason: "Kapcsolódj újra a munkalaphoz.")
            }
            let current = try store.load(path, user: user, unlocks: unlocks)
            trace.mark("betöltés")
            // A válasz: a `base` óta történt különbségek a naplóból, vagy ha az nem ér vissza addig, a teljes lap.
            func reply(_ sheet: Worksheet, _ rejected: PatchRejection) -> PatchOutcome {
                if base == sheet.revision { return PatchOutcome(revision: sheet.revision, patches: [], sheet: nil, rejected: rejected) }
                let log = slot?.log ?? []
                if log.last?.rev == sheet.revision, let first = log.firstIndex(where: { $0.from == base }) {
                    return PatchOutcome(revision: sheet.revision, patches: Array(log[first...]), sheet: nil, rejected: rejected)
                }
                return PatchOutcome(revision: sheet.revision, patches: nil, sheet: sheet, rejected: rejected)
            }
            // Ismételt küldés (az előző válasz elveszett): nem alkalmazzuk újra.
            if let done = room.applied.last(where: { $0.id == id && $0.client == client }) { return reply(current, done.rejected) }
            // Ami a `base` óta történt: csak hézagtalan naplóból tudható, mit módosított más.
            var later: ArraySlice<WorksheetPatch> = []
            if base != current.revision {
                guard base < current.revision, room.log.last?.rev == current.revision,
                      let first = room.log.firstIndex(where: { $0.from == base }) else {
                    throw Abort(.preconditionFailed, reason: "A munkalapot közben más módosította. A helyi változtatásaid megmaradtak.")
                }
                later = room.log[first...]
            }
            var nodesTouched = Set<String>(), edgesTouched = Set<String>()
            var sheetChanged = false, nodeOrderChanged = false, edgeOrderChanged = false
            for entry in later {
                nodesTouched.formUnion(entry.touchedNodes)
                edgesTouched.formUnion(entry.touchedEdges)
                if entry.sheet != nil { sheetChanged = true }
                if entry.nodeOrder != nil { nodeOrderChanged = true }
                if entry.edgeOrder != nil { edgeOrderChanged = true }
            }
            // Más által fogott doboz (mint a teljes mentésnél, de csak az az egy doboz marad ki); a tétlen foglalás átvehető.
            var held = Set(room.peers.filter { $0.key != client && !$0.value.viewing && !$0.value.isIdle(idleHold) }.values.compactMap(\.node))
                .union(room.grabbed(except: client))
            // Más (nem tétlen) többes kijelölése és fogott vonalai (egy kijelölt vonal, többes kijelölés, húzott csoport) is.
            var heldEdges = Set<String>()
            for (key, peer) in room.peers where key != client && !peer.viewing {
                heldEdges.formUnion(peer.wires)
                guard !peer.isIdle(idleHold) else { continue }
                held.formUnion(peer.group)
                heldEdges.formUnion(peer.groupEdges)
                if let edge = peer.edge { heldEdges.insert(edge) }
            }
            let nodes = Dictionary(current.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let edges = Dictionary(current.edges.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var accepted = patch
            var rejected = PatchRejection()
            // Ugyanarra az eredményre jutó változtatás (más már megtette) nem elutasítás, csak nincs mit tenni.
            accepted.nodes = patch.nodes.filter { node in
                guard nodesTouched.contains(node.id) || held.contains(node.id) else { return true }
                if nodes[node.id] != node { rejected.nodes.append(node.id) }
                return false
            }
            accepted.removedNodes = patch.removedNodes.filter { id in
                guard let existing = nodes[id] else { return false }
                // Az utolsó vonalával együtt megszűnő csatlakozási pont törlése nem ütközik a foglalással.
                guard nodesTouched.contains(id) || (held.contains(id) && !existing.isJunction) else { return true }
                rejected.nodes.append(id)
                return false
            }
            accepted.edges = patch.edges.filter { edge in
                guard edgesTouched.contains(edge.id) || heldEdges.contains(edge.id) else { return true }
                if edges[edge.id] != edge { rejected.edges.append(edge.id) }
                return false
            }
            accepted.removedEdges = patch.removedEdges.filter { id in
                guard edges[id] != nil else { return false }
                guard edgesTouched.contains(id) || heldEdges.contains(id) else { return true }
                rejected.edges.append(id)
                return false
            }
            if let header = patch.sheet, sheetChanged {
                accepted.sheet = nil
                if header != SheetHeader(current) { rejected.sheet = true }
            }
            if patch.nodeOrder != nil, nodeOrderChanged { accepted.nodeOrder = nil; rejected.nodeOrder = true }
            if patch.edgeOrder != nil, edgeOrderChanged { accepted.edgeOrder = nil; rejected.edgeOrder = true }
            guard !accepted.isEmpty else {
                slot?.peers[client]?.active = .now
                slot?.remember(id, client: client, rejected: rejected)
                return reply(current, rejected)
            }
            trace.mark("szűrés (első nyer)")
            var merged = accepted.applied(to: current)
            merged.revision = current.revision
            trace.mark("alkalmazás")
            let saved: Worksheet
            defer { trace.mark("mentés és szétküldés") }
            do {
                saved = try updateLocked(path, in: &slot, sheet: merged, user: user, client: client, unlocks: unlocks, touched: accepted.touched)
            } catch let error as any AbortError where base != current.revision && error.status == .unprocessableEntity {
                // A közben történt változásokkal együtt a lap érvénytelen lenne (pl. kétszer ugyanaz a vonal): a kliens
                // összefésülése rendezi (rebaseWorksheet), és újra küldi.
                throw Abort(.preconditionFailed, reason: "A munkalapot közben más módosította. A helyi változtatásaid megmaradtak.")
            }
            slot?.remember(id, client: client, rejected: rejected)
            var outcome = reply(saved, rejected)
            outcome.saved = true
            return outcome
        }
    }

    /// A szétküldött keret: `{"patch": {"from": 41, "rev": 42, …}}` (a kliens: collaboration.js `onPatch`). 1 MiB fölött
    /// nincs keret (a teljes lap letöltése olcsóbb, mint egy ekkora különbség feldolgozása minden kliensen).
    static func patchFrame(_ patch: WorksheetPatch) -> String? {
        struct Frame: Encodable { let patch: WorksheetPatch }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? encoder.encode(Frame(patch: patch)), data.count <= 1 << 20 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// A `since` sorszám óta történt mentések különbségei a szobanaplóból (a lemaradt vagy WebSocket nélküli kliens
    /// pótlása). 410, ha a napló már nem ér vissza addig (vagy megszakadt): a kliens a teljes lapot tölti le.
    func changes(_ path: WorksheetPath, since: Int, user: User?, unlocks: Set<String> = []) throws -> (revision: Int, patches: [WorksheetPatch]) {
        // Jogosultság: mint a lap letöltésénél.
        let board = try store.load(path, user: user, unlocks: unlocks)
        return try withRoom(path.url) { room in
            let log = room?.log ?? []
            if let last = log.last, let revision = last.rev {
                if since == revision { return (revision, []) }
                if let first = log.firstIndex(where: { $0.from == since }) { return (revision, Array(log[first...])) }
            } else if since == board.revision { return (board.revision, []) }
            throw Abort(.gone)
        }
    }

    // The first socket frame carries the private capability established by the
    // authenticated presence request. Preview frames never enter the worksheet store.
    func attach(_ socket: WebSocket, path: WorksheetPath, client: String) {
        let attached = withRoom(path.url) { slot -> Bool in
            guard let peer = slot?.peers[client], peer.seen.duration(to: .now) < .seconds(45) else { return false }
            peer.socket?.close(promise: nil)
            slot?.peers[client]?.socket = socket
            slot?.peers[client]?.disconnected = nil
            let holds = slot?.holds ?? 0
            for (id, other) in slot?.peers ?? [:] where id != client {
                // A többiek mostani foglalása (az újracsatlakozó a kapcsolat szünetében kimaradt változásokat így pótolja).
                if let hold = Room.holdFrame(other, seq: holds) { socket.send(hold) }
                if let cursor = other.cursor { socket.send(cursor.message) }
                if let cells = other.cells, other.node == cells.node { socket.send(cells.message) }
                for item in other.marker { socket.send(item.message) }
            }
            if let room = slot, let presentation = room.presentation, presentation.client != client,
               let presenter = room.peers[presentation.client], let message = presentation.message(from: presenter) {
                socket.send(message)
            }
            for (node, log) in slot?.webLogs ?? [:] { if let message = log.message(node: node) { socket.send(message) } }
            return true
        }
        guard attached else { socket.close(promise: nil); return }
        socket.onText { [weak self] socket, text in
            // Gépelt szöveg élőben: a szerkesztett doboz / vonal egy szövegmezőjének eltérése a mentett szövegtől. Nem
            // mentés: a szerver csak a fogót ellenőrzi és továbbítja (nem tárolja, a lap és a sorszáma nem változik); a
            // lapba a szövegszerkesztés végén érkező mentés viszi. Egyedül ez a keret lehet 512 bájtnál nagyobb.
            if text.hasPrefix(TypingFrame.prefix) {
                guard text.utf8.count < TypingFrame.limit, let frame = try? JSONDecoder().decode(TypingFrame.self, from: Data(text.utf8)),
                      frame.isValid, let message = frame.message else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket, !sender.viewing,
                          sender.seen.duration(to: .now) < .seconds(45),
                          frame.node.map({ sender.node == $0 || sender.grab.contains($0) }) ?? (sender.edge == frame.edge) else { return }
                    slot?.peers[client]?.active = .now
                    for (id, peer) in room.peers where id != client && peer.seen.duration(to: .now) < .seconds(45) { peer.socket?.send(message) }
                }
                return
            }
            // Élő weboldal (docs/web-elo-ablak-plan.md): előadás közben a vezető aloldala / görgetése és művelete (az előadótól);
            // előadás nélkül ugyanez attól, aki a dobozt fogja (docs/web-kovetes-prezentacio-nelkul-plan.md). Átmeneti keret:
            // ellenőrizve, csak a szoba memóriájában marad meg (WebLog), hogy a később érkező is ugyanazt lássa.
            if text.contains("\"webNav\"") || text.contains("\"webAct\"") {
                guard let frame = WebLiveFrame(text) else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          sender.seen.duration(to: .now) < .seconds(45),
                          frame.allowed(presenter: room.presentation?.client == client, viewing: sender.viewing, holds: sender.node == frame.node,
                                        left: sender.left.flatMap { $0.node == frame.node ? $0.at.duration(to: .now) : nil },
                                        taken: room.peers.values.contains { $0.node == frame.node }),
                          frame.navigation || slot?.peers[client]?.web.take() == true else { return }
                    slot?.peers[client]?.active = .now
                    slot?.record(frame)
                    for (id, other) in room.peers where id != client { other.socket?.send(frame.message) }
                }
                return
            }
            guard text.utf8.count < 512 else { return }
            // Tevékenység (egér, billentyű, görgetés a lapon; a kliens legfeljebb 10 mp-enként küldi): a tétlen foglalás
            // ebből számol.
            struct Active: Decodable { let active: Bool }
            if let frame = try? JSONDecoder().decode(Active.self, from: Data(text.utf8)), frame.active {
                self?.noteActivity(path, client: client, socket: socket)
                return
            }
            struct Pointer: Decodable {
                let mouse: Bool; let point: Point?; let follow: String?; let grip: [Double]?; let corner: [Int]?; let marquee: [Double]?
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    mouse = try c.need("m"); point = try c.field("p"); follow = try c.field("f")
                    grip = try c.field("gp"); corner = try c.field("cr"); marquee = try c.field("mq")
                }
            }
            if let pointer = try? JSONDecoder().decode(Pointer.self, from: Data(text.utf8)) {
                guard pointer.mouse, pointer.point?.isValid != false else { return }
                let follow = pointer.point != nil && ["box", "source", "target", "corner"].contains(pointer.follow ?? "") ? pointer.follow : nil
                let grip = follow == nil ? nil : pointer.grip.flatMap { $0.count == 2 && $0.allSatisfy({ $0.isFinite && abs($0) <= 1_000_000 }) ? $0.map(tenth) : nil }
                let corner = follow == "corner" ? pointer.corner.flatMap { $0.count == 2 && $0.allSatisfy({ $0 == 1 || $0 == -1 }) ? $0 : nil } : nil
                let marquee = follow == nil && pointer.point != nil ? pointer.marquee.flatMap { values -> [Double]? in
                    guard values.count == 2 || (values.count == 3 && values[2] == 1),
                          values.prefix(2).allSatisfy({ $0.isFinite && abs($0) <= 1_000_000 }) else { return nil }
                    return values.prefix(2).map(tenth) + values.dropFirst(2)
                } : nil
                self?.withRoom(path.url) { slot in
                    // Vendég kurzora csak akkor megy, ha szerkesztheti a lapot (van színe): a vendégikonnal és a sorszámával.
                    guard let room = slot, let peer = room.peers[client], peer.name != nil || (peer.guest != nil && !peer.color.isEmpty),
                          peer.socket === socket, peer.seen.duration(to: .now) < .seconds(45),
                          !peer.away || pointer.point == nil else { return }
                    let cursor = Cursor(cursor: peer.cursorID, color: peer.color, name: peer.name ?? "Vendég", avatar: peer.name == nil ? nil : peer.avatar ?? 1,
                                        photo: peer.photo, guest: peer.name == nil ? peer.guest : nil, point: pointer.point.map(tenth),
                                        follow: follow, grip: grip, corner: corner, marquee: marquee)
                    let message = pointer.point != nil && cursor.sameLook(peer.cursor) ? cursor.compact : cursor.message
                    slot?.peers[client]?.cursor = pointer.point == nil ? nil : cursor
                    if pointer.point != nil { slot?.peers[client]?.active = .now }
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            // Rajzeszközök (lézer pointer, filctoll, Public/laser.js): a vonás pontjai (x, y párok, munkalap-koordinátában) a
            // küldő színével mennek a többieknek. `kind`: "marker" (filc) vagy hiányzik (lézer); `clear`: a filcvonás új rajzot
            // kezd, a küldő előző filcrajza törlődik. A lézer nem tárolódik; a filcrajz a résztvevő mellett, a memóriában
            // (`Peer.marker`: a később belépő is látja). A nem aktív (más ablakot néző) résztvevőé nem megy tovább.
            struct Laser: Decodable {
                let laser: Bool; let stroke: Int; let points: [Double]; let end: Bool?; let kind: String?; let clear: Bool?
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    laser = try c.need("l"); stroke = try c.need("st"); points = try c.need("ps")
                    end = try c.field("x"); kind = try c.field("kd"); clear = try c.field("cl")
                }
            }
            if let frame = try? JSONDecoder().decode(Laser.self, from: Data(text.utf8)) {
                guard frame.laser, frame.points.count <= 64, frame.points.count % 2 == 0, frame.kind == nil || frame.kind == "marker",
                      frame.points.allSatisfy({ $0.isFinite && abs($0) <= 100_000 }) else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.name != nil,
                          sender.socket === socket, !sender.away, sender.seen.duration(to: .now) < .seconds(45),
                          slot?.peers[client]?.laser.take() == true else { return }
                    struct Relay: Encodable { let laser: String; let color: String; let stroke: Int; let points: [Double]; let end: Bool?
                                              let kind: String?; let clear: Bool?
                        enum CodingKeys: String, CodingKey { case laser = "l", color = "k", stroke = "st", points = "ps", end = "x", kind = "kd", clear = "cl" }
                    }
                    guard let data = try? JSONEncoder().encode(Relay(laser: sender.cursorID, color: sender.color, stroke: frame.stroke,
                                                                     points: frame.points, end: frame.end, kind: frame.kind,
                                                                     clear: frame.clear)) else { return }
                    let message = String(decoding: data, as: UTF8.self)
                    slot?.peers[client]?.active = .now
                    if frame.kind == "marker" {
                        // Az Esc törlése (üres, egyben záró `clear`) csak üríti a rajzot.
                        var marker = frame.clear == true ? [] : sender.marker
                        if !(frame.clear == true && frame.points.isEmpty && frame.end == true) {
                            marker.append((message, frame.points.count / 2))
                        }
                        // A rajz pontkorlátja (laser.js 1500) fölött a legrégebbi üzenetek esnek ki; üzenetszám-korlát is.
                        var points = marker.reduce(0) { $0 + $1.points }
                        while points > 1500 || marker.count > 400, !marker.isEmpty { points -= marker.removeFirst().points }
                        slot?.peers[client]?.marker = marker
                    }
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            // Éppen húzott vonal (új vonal vagy áthelyezett vonalvég): a két vég a küldő színével megy a többieknek, akik
            // ideiglenesen kirajzolják. `wire: false`: a húzás véget ért. Csak szerkesztőtől; átmeneti, nem tárolódik.
            if let frame = try? JSONDecoder().decode(WireFrame.self, from: Data(text.utf8)) {
                guard frame.isValid, let message = frame.relay() else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          !sender.viewing, sender.seen.duration(to: .now) < .seconds(45) else { return }
                    let relayed = message(sender.cursorID, sender.color)
                    if frame.wire { slot?.peers[client]?.active = .now }
                    for (id, other) in room.peers where id != client { other.socket?.send(relayed) }
                }
                return
            }
            // Előadás kerete: csak az előadótól; eltárolódik (a később belépők is megkapják) és megy a többieknek.
            struct Present: Decodable {
                let present: Bool; let rect: [Double]
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    present = try c.need("pr"); rect = try c.need("rc")
                }
            }
            if let frame = try? JSONDecoder().decode(Present.self, from: Data(text.utf8)) {
                guard frame.present, frame.rect.count == 4, frame.rect.allSatisfy({ $0.isFinite && abs($0) <= 1_000_000 }),
                      frame.rect[2] > 0, frame.rect[3] > 0 else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          room.presentation?.client == client, sender.seen.duration(to: .now) < .seconds(45) else { return }
                    slot?.presentation?.rect = frame.rect
                    guard let message = slot?.presentation?.message(from: sender) else { return }
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            struct Cells: Decodable {
                let cells: Bool; let node: String; let range: CellMark.Range?
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    cells = try c.need("ce"); node = try c.need("n"); range = try c.field("rg")
                }
            }
            if let frame = try? JSONDecoder().decode(Cells.self, from: Data(text.utf8)) {
                guard frame.cells, frame.range?.isValid != false else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          !sender.viewing, frame.range == nil || sender.node == frame.node,
                          sender.seen.duration(to: .now) < .seconds(45) else { return }
                    let mark = CellMark(cells: sender.cursorID, node: frame.node, color: sender.color, range: frame.range)
                    slot?.peers[client]?.cells = frame.range == nil ? nil : mark
                    slot?.peers[client]?.active = .now
                    let message = mark.message
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            // .web doboz képkészítése (élőből passzívba váltás): a többiek is elhalványítják az élő ablakot, „Rendering…”
            // felirattal (`on`), amíg a kép el nem készül. Bármelyik szerkesztőtől; átmeneti, nem tárolódik.
            struct Rendering: Codable { let webRendering: String; let on: Bool }
            if let frame = try? JSONDecoder().decode(Rendering.self, from: Data(text.utf8)) {
                guard validSlug(frame.webRendering), let data = try? JSONEncoder().encode(frame) else { return }
                let message = String(decoding: data, as: UTF8.self)
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          !sender.viewing, sender.seen.duration(to: .now) < .seconds(45) else { return }
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            // YouTube közös lejátszása: egy szerkesztő indítása / megállítása / tekerése / bezárása a többieknél is (editor.js
            // receiveVideo). `state`: play, pause, close; `time`: a lejátszás helye másodpercben. Átmeneti, nem tárolódik.
            struct Video: Codable { let video: String; let state: String; let time: Double }
            if let frame = try? JSONDecoder().decode(Video.self, from: Data(text.utf8)) {
                guard validSlug(frame.video), ["play", "pause", "close"].contains(frame.state), frame.time.isFinite,
                      (0...1_000_000).contains(frame.time), let data = try? JSONEncoder().encode(frame) else { return }
                let message = String(decoding: data, as: UTF8.self)
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          !sender.viewing, sender.seen.duration(to: .now) < .seconds(45) else { return }
                    slot?.peers[client]?.active = .now
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            // Görgetés élő követése: aki a dobozt fogja, annak a görgetési helyzete megy a többieknek (a mentés külön, a
            // munkalappal történik). Nem tárolódik.
            struct Scroll: Decodable {
                let scroll: Bool; let node: String; let x: Double; let y: Double
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    scroll = try c.need("sc"); node = try c.need("n"); x = try c.need("x"); y = try c.need("y")
                }
            }
            struct ScrollRelay: Encodable { let sc: Bool; let n: String; let x: Double; let y: Double }
            if let frame = try? JSONDecoder().decode(Scroll.self, from: Data(text.utf8)) {
                guard frame.scroll, frame.x.isFinite, frame.y.isFinite, (0...100_000).contains(frame.x), (0...100_000).contains(frame.y) else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          !sender.viewing, sender.node == frame.node, sender.seen.duration(to: .now) < .seconds(45),
                          let data = try? JSONEncoder().encode(ScrollRelay(sc: true, n: frame.node, x: tenth(frame.x), y: tenth(frame.y))) else { return }
                    slot?.peers[client]?.active = .now
                    let message = String(decoding: data, as: UTF8.self)
                    for (id, other) in room.peers where id != client { other.socket?.send(message) }
                }
                return
            }
            struct Motion: Decodable {
                let node: String
                let revision: Int
                let delta: Point?
                /// Élő átméretezés (6. fázis): a fogott doboz közepe és mérete (x, y, szélesség, magasság).
                let rect: [Double]?
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    node = try c.need("n"); revision = try c.need("r")
                    delta = try c.field("d"); rect = try c.field("rc")
                }
                /// A továbbított alak: rövid kulcsok, tizedre kerekített koordináták.
                struct Relay: Encodable { let n: String; let r: Int; let d: Point?; let rc: [Double]? }
                var relay: Relay { Relay(n: node, r: revision, d: delta.map(tenth), rc: rect?.map(tenth)) }
            }
            // A húzott csoport (csoportzár) közös eltolása: egyetlen `delta`, nem dobozonkénti adat. A fogadók a küldő
            // csoportját a foglalás-keretből (`hold` … `grab`) ismerik. `delta` nélkül: a mozgás vége.
            // Rövid kulcsok: `g` (csoport), `r` (lapsorszám), `d` (eltolás).
            struct GroupMotion: Decodable {
                let grab: Bool; let revision: Int; let delta: Point?
                init(from decoder: any Decoder) throws {
                    let c = try decoder.container(keyedBy: FrameKey.self)
                    grab = try c.need("g"); revision = try c.need("r"); delta = try c.field("d")
                }
            }
            if let frame = try? JSONDecoder().decode(GroupMotion.self, from: Data(text.utf8)) {
                guard frame.grab, frame.delta.map({ abs($0.x) <= 200_000 && abs($0.y) <= 200_000 }) ?? true else { return }
                self?.withRoom(path.url) { slot in
                    guard let room = slot, let sender = room.peers[client], sender.socket === socket,
                          !sender.viewing, sender.dragging || frame.delta == nil,
                          sender.seen.duration(to: .now) < .seconds(45) else { return }
                    struct Relay: Encodable { let g: String; let r: Int; let d: Point? }
                    guard let data = try? JSONEncoder().encode(Relay(g: sender.cursorID, r: frame.revision, d: frame.delta.map(tenth))) else { return }
                    let message = String(decoding: data, as: UTF8.self)
                    slot?.peers[client]?.active = .now
                    for (id, peer) in room.peers where id != client && peer.seen.duration(to: .now) < .seconds(45) { peer.socket?.send(message) }
                }
                return
            }
            guard text.utf8.count < 512, let frame = try? JSONDecoder().decode(Motion.self, from: Data(text.utf8)),
                  frame.delta.map({ abs($0.x) <= 200_000 && abs($0.y) <= 200_000 }) ?? true,
                  frame.rect.map({ $0.count == 4 && $0.allSatisfy(\.isFinite) && abs($0[0]) <= 200_000 && abs($0[1]) <= 200_000
                      && $0[2] > 0 && $0[3] > 0 && $0[2] <= 20_000 && $0[3] <= 20_000 }) ?? true else { return }
            self?.withRoom(path.url) { slot in
                // A keret nem a lapsorszámhoz kötött (5. fázis): a fogott dobozt csak a fogója mozgathatja, más közbeni
                // mentése (új sorszám) nem akasztja meg a mozgás továbbítását.
                guard let room = slot,
                      let sender = room.peers[client], sender.socket === socket, !sender.viewing, sender.node == frame.node,
                      sender.seen.duration(to: .now) < .seconds(45) else { return }
                guard let data = try? JSONEncoder().encode(frame.relay) else { return }
                slot?.peers[client]?.active = .now
                let message = String(decoding: data, as: UTF8.self)
                for (id, peer) in room.peers where id != client && peer.seen.duration(to: .now) < .seconds(45) {
                    peer.socket?.send(message)
                }
            }
        }
        let loop = socket.eventLoop
        socket.onClose.whenComplete { [weak self, weak socket] _ in
            // A lap bezárása / elhagyása (a böngésző „going away”, 1001-es kóddal zár): azonnal távozik, nem kell kivárni
            // a türelmi időt (a projekt elhagyásakor a bélyegkép így rögtön készül). Hálózati szakadásnál (1006) marad
            // a türelmi idő, mert újracsatlakozhat.
            let goingAway = socket?.closeCode == .goingAway
            self?.withRoom(path.url, people: true) { slot in
                if slot?.peers[client]?.socket === socket {
                    slot?.hideCursor(slot?.peers[client])
                    slot?.peers[client]?.cursor = nil
                    if var cells = slot?.peers[client]?.cells {
                        cells.range = nil
                        let message = cells.message
                        for peer in (slot?.peers ?? [:]).values { peer.socket?.send(message) }
                        slot?.peers[client]?.cells = nil
                    }
                    slot?.peers[client]?.socket = nil
                    slot?.peers[client]?.disconnected = .now
                    if slot?.peers[client]?.dragging == true {
                        slot?.peers[client]?.grab = []
                        slot?.announceHold(client)
                    }
                    if let room = slot, let node = room.peers[client]?.node {
                        let clear = "{\"node\":\"\(node)\",\"revision\":\(room.revision)}"
                        for peer in room.peers.values { peer.socket?.send(clear) }
                    }
                    if goingAway, Self.leave(&slot, client: client) { self?.scheduleDepartureWake(path.url, on: loop) }
                }
            }
            // Ha nem csatlakozik újra és nem is kérdez le, a türelmi idő után kiesik, és a foglalása felszabadul
            // (a többiek hosszú lekérdezése ezzel azonnal visszatér).
            guard let self else { return }
            self.scheduleSweep(path, on: loop, after: self.disconnectGrace)
        }
    }

    /// A szoba lejárt résztvevőinek eltávolítása `after` idő múlva, majd `disconnectGrace`-enként, amíg van szakadt kapcsolatú
    /// résztvevő (a lekérdezés a türelmi időn belül is jöhetett, ilyenkor később esik ki).
    private func scheduleSweep(_ path: WorksheetPath, on loop: any EventLoop, after delay: Duration) {
        let nanoseconds = Int64(delay.components.seconds) * 1_000_000_000 + Int64(delay.components.attoseconds / 1_000_000_000)
        loop.scheduleTask(in: .nanoseconds(max(1, nanoseconds))) { [weak self] in
            guard let self else { return }
            let pending = self.withRoom(path.url, people: true) { slot -> Bool in
                slot?.expire(hold: self.idleHold, grace: self.disconnectGrace)
                return slot?.peers.values.contains { $0.socket == nil && $0.disconnected != nil } == true
            }
            if pending { self.scheduleSweep(path, on: loop, after: self.disconnectGrace) }
        }
    }

    /// Tevékenység a WebSocketen (és a tesztekben közvetlenül): a résztvevő nem tétlen.
    func noteActivity(_ path: WorksheetPath, client: String, socket: WebSocket? = nil) {
        withRoom(path.url) { slot in
            guard let peer = slot?.peers[client], socket == nil || peer.socket === socket else { return }
            slot?.peers[client]?.active = .now
            if peer.idle {
                slot?.peers[client]?.idle = false
                slot?.changed()
            }
        }
    }

    /// A résztvevő távozása (a szoba zárja alatt): mint a `leave` kérés. Az üres szoba bezárul, a projekt jelenlévői
    /// frissülnek (a `withRoom` vége intézi, `people` mellett).
    /// `true`: a többiek ébresztését ütemezni kell (`scheduleDepartureWake`).
    @discardableResult
    private static func leave(_ slot: inout Room?, client: String) -> Bool {
        guard var room = slot, let leaving = room.peers.removeValue(forKey: client) else { return false }
        room.hideCursor(leaving)
        leaving.waiter?.succeed(())
        if !room.peers.values.contains(where: \.editing) { room.checkpoint = nil }
        if room.presentation?.client == client { room.presentation = nil }
        let wake = room.departed()
        slot = room.peers.isEmpty ? nil : room
        return wake && slot != nil
    }

    /// A kilépések összevont ébresztése (`Room.departed`).
    static let departureWakeMilliseconds: Int64 = 150
    private func scheduleDepartureWake(_ key: String, on loop: any EventLoop) {
        loop.scheduleTask(in: .milliseconds(Self.departureWakeMilliseconds)) { [weak self] in
            self?.withRoom(key) { slot in
                guard slot?.wakeQueued == true else { return }
                slot?.wakeQueued = false
                slot?.wake { _ in true }
            }
        }
    }

    /// A lap bezárása (1001-es WebSocket-zárás) a tesztekben.
    func markGoingAway(_ path: WorksheetPath, client: String) {
        withRoom(path.url, people: true) { slot in
            slot?.peers[client]?.socket = nil
            if Self.leave(&slot, client: client) { scheduleDepartureWake(path.url, on: MultiThreadedEventLoopGroup.singleton.next()) }
        }
    }

    /// A WebSocket bezárulásának jelzése (a tesztekben közvetlenül; élesben az onClose).
    func markDisconnected(_ path: WorksheetPath, client: String) {
        withRoom(path.url) { slot in
            slot?.peers[client]?.socket = nil
            slot?.peers[client]?.disconnected = .now
        }
    }

    /// Csevegés: az új vagy törölt üzenet azonnal megy a projekt minden szobájának bejelentkezett résztvevőinek (a vendég
    /// nem kapja). A szoba kulcsa a lap címe, ennek első szegmense a projekt.
    func broadcastChat(project: String, message: String) {
        let prefix = WorksheetPath.encodeSegment(project) + "/"
        for key in roomKeys({ $0.hasPrefix(prefix) || $0 + "/" == prefix }) {
            withRoom(key) { room in for peer in (room?.peers ?? [:]).values where peer.name != nil { peer.socket?.send(message) } }
        }
    }

    private var closing = false

    /// A szerverfolyamat azonosítója (`LiveState.server`).
    let instance = UUID().uuidString
    /// Leállás előtti szakasz (`announceRestart`): a hosszú lekérdezések azonnal válaszolnak `restarting`-gal, újabb nem vár.
    private var restarting = false
    /// A mentésüket befejező szerkesztők (`ready` kérés): szoba + "\n" + kliens.
    private var restartReady: Set<String> = []

    /// Frissítés előtt (a leállás legelején, amíg a HTTP-szerver még fogad kéréseket): minden résztvevő azonnal megtudja,
    /// hogy a szerver újraindul; a szerkesztők elküldik a még mentetlen változásaikat, és `ready`-vel jelzik, hogy végeztek.
    /// Igaz, ha van kire várni (szerkesztő résztvevő).
    func announceRestart() -> Bool {
        lock.withLock { restarting = true }
        var waiters: [EventLoopPromise<Void>] = []
        var editors = false
        for key in roomKeys() {
            withRoom(key) { room in
                for id in Array((room?.peers ?? [:]).keys) {
                    guard let peer = room?.peers[id] else { continue }
                    if peer.editing { editors = true }
                    if let waiter = peer.waiter { waiters.append(waiter) }
                    room?.peers[id]?.waiter = nil
                }
            }
        }
        for waiter in waiters { waiter.succeed(()) }
        return editors
    }

    /// Minden még élő szerkesztő jelezte, hogy a mentését befejezte (`announceRestart` után).
    func restartSettled() -> Bool {
        let ready = lock.withLock { restartReady }
        return roomKeys().allSatisfy { key in
            withRoom(key) { room in
                (room?.peers ?? [:]).allSatisfy { id, peer in
                    !peer.editing || peer.seen.duration(to: .now) > .seconds(45) || ready.contains(key + "\n" + id)
                }
            }
        }
    }

    /// Leálláskor (a HTTP-szerver leállítása előtt): a várakozó hosszú lekérdezések azonnal válaszolnak, újabb nem vár,
    /// a WebSocketek bezárulnak, és az oldalfrissítés-figyelők is elengednek – a szerver így időben leáll.
    func shutdown() {
        lock.withLock { closing = true }
        var waiters: [EventLoopPromise<Void>] = []
        for key in roomKeys() {
            withRoom(key) { room in
                for id in Array((room?.peers ?? [:]).keys) {
                    if let waiter = room?.peers[id]?.waiter { waiters.append(waiter) }
                    room?.peers[id]?.waiter = nil
                    room?.peers[id]?.socket?.close(promise: nil)
                }
            }
        }
        for waiter in waiters { waiter.succeed(()) }
        pages.releaseAll()
        store.flushLive()
    }

    /// Kijelentkezés (CODEX B10): a munkamenet résztvevői minden szobából kiesnek, a WebSocketjük bezárul, így a csevegés
    /// és a többi élő üzenet sem jut el hozzájuk többé.
    func endSession(_ session: String?) {
        guard let session else { return }
        for key in roomKeys() {
            withRoom(key, people: true) { slot in
                guard var room = slot else { return }
                let leaving = room.peers.filter { $0.value.session == session }
                guard !leaving.isEmpty else { return }
                for (id, peer) in leaving {
                    room.hideCursor(peer)
                    peer.socket?.close(promise: nil)
                    peer.waiter?.succeed(())
                    room.peers.removeValue(forKey: id)
                    if room.presentation?.client == id { room.presentation = nil }
                }
                if !room.peers.values.contains(where: \.editing) { room.checkpoint = nil }
                room.changed()
                slot = room
            }
        }
    }

    /// Jog- vagy fiókváltozás jelzése (pl. a Log élő kapcsolatainak bontására, TrackLive.dropConnections).
    var onAccessChange: (@Sendable () -> Void)?
    /// Egy projekt jogainak változása (lapkezelés, tagok): a Log-postafiókok frissítéséhez (TrackLive.projectAccessChanged).
    var onProjectAccess: (@Sendable (String) -> Void)?

    // MARK: Admin: a szerver jelenlévői (docs/google-avatar-plan.md, 10. pont)

    /// Egy bejelentkezett felhasználó a szerveren: minden projektbeli helye (a projekt kódolt nevével).
    struct ServerPerson: Sendable {
        let name: String, color: String, avatar: Int
        var photo: String?
        var display: String?
        var places: [(project: String, place: ProjectPlace)] = []
        var away: Bool { !places.isEmpty && places.allSatisfy(\.place.away) }
    }

    /// A szerver minden projektjének jelenlévői felhasználónként egyesítve (név szerint), és a vendégek száma
    /// projektenként (kódolt projektnév → szám).
    func serverPeople() -> (users: [ServerPerson], guests: [String: Int]) {
        lock.withLock {
            expireVisitorsLocked()
            let keys = Set(roster.keys.compactMap { $0.split(separator: "/").first.map(String.init) }).union(visitors.keys)
            var users: [String: ServerPerson] = [:], guests: [String: Int] = [:]
            for key in keys.sorted() {
                let people = peopleLocked(key)
                if people.guests > 0 { guests[key] = people.guests }
                for person in people.users {
                    var entry = users[person.name] ?? ServerPerson(name: person.name, color: person.color, avatar: person.avatar,
                                                                     photo: person.photo, display: person.display)
                    entry.places += person.places.map { (key, $0) }
                    users[person.name] = entry
                }
            }
            return (users.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, guests)
        }
    }

    /// A bejelentkezett kérések ideje felhasználónként (csak memóriában): az admin „Projekten kívül” sorához.
    private let activityLock = NSLock()
    private var activity: [String: Date] = [:]
    /// Ennyi csend után a felhasználó kikerül a „Projekten kívül” listából.
    static let activityWindow: TimeInterval = 15 * 60

    /// Egy bejelentkezett kérés: ha a felhasználó eddig nem volt az aktívak között, az admin Jelenlévők azonnal frissül.
    func noteActivity(_ name: String, now: Date = Date()) {
        let fresh = activityLock.withLock { () -> Bool in
            let previous = activity.updateValue(now, forKey: name)
            return previous.map { now.timeIntervalSince($0) >= Self.activityWindow } ?? true
        }
        logins.seen(name, now: now)
        if fresh { pages.publishPresence() }
    }

    /// Belépés (jelszóval, Google-lal, az első admin létrehozásával): a napló és az admin Jelenlévők.
    func signedIn(_ name: String, now: Date = Date()) {
        activityLock.withLock { activity[name] = now }
        logins.signedIn(name, now: now)
        pages.publishPresence()
    }

    /// Kilépés: a felhasználó kikerül a „Projekten kívül” sorból, a napló lezárja a bejelentkezett időt.
    func signedOut(_ name: String, now: Date = Date()) {
        activityLock.withLock { _ = activity.removeValue(forKey: name) }
        logins.signedOut(name, now: now)
        pages.publishPresence()
    }

    /// Az utóbbi `activityWindow` időben aktív felhasználók és a legutóbbi kérésük ideje.
    func recentActivity(now: Date = Date()) -> [String: Date] {
        activityLock.withLock {
            activity = activity.filter { now.timeIntervalSince($0.value) < Self.activityWindow }
            return activity
        }
    }

    // MARK: Meghívás a munkalapra (docs/google-avatar-plan.md, 9. pont)

    /// Ennyi ideig él egy meghívó, és ugyanaz a küldő ugyanannak a címzettnek legfeljebb ennyi időnként küldhet.
    static let inviteLifetime: TimeInterval = 120
    static let inviteInterval: TimeInterval = 30
    private struct PendingInvite {
        let invite: SheetInvite
        /// A projekt kódolt neve (a szobák kulcsának első tagja) és a címzett felhasználóneve.
        let project: String
        let to: String
        var answered = false
    }
    private var pendingInvites: [String: PendingInvite] = [:]
    private var lastInvites: [String: Date] = [:]

    private func expireInvitesLocked(_ now: Date) {
        let limit = now.timeIntervalSince1970 * 1000
        pendingInvites = pendingInvites.filter { $0.value.invite.expires > limit }
        lastInvites = lastInvites.filter { now.timeIntervalSince($0.value) < Self.inviteInterval }
    }

    /// Meghívó küldése: `user` a `path` lapra hívja a projektben éppen jelen lévő `recipient` felhasználót. `view`: a küldő
    /// nézete (x, y, szélesség, magasság). `agent`: MCP-eszközzel küldték (a címzett sávja ezt jelzi). A címzett minden
    /// lapfülén megjelenik (WebSocket azonnal, az oldaltérképen a következő jelentkezéskor).
    @discardableResult
    func invite(_ path: WorksheetPath, to recipient: String, from user: User, unlocks: Set<String>, view: [Double]?, agent: Bool,
                now: Date = Date()) throws -> SheetInvite {
        guard let first = path.parts.first else { throw Abort(.badRequest) }
        let key = WorksheetPath.encodeSegment(first)
        guard recipient != user.name else { throw Abort(.unprocessableEntity, reason: "Magadat nem hívhatod meg.") }
        _ = try store.load(path, user: user, unlocks: unlocks)
        guard let target = try store.user(named: recipient) else { throw Abort(.notFound, reason: "Nincs ilyen felhasználó: \(recipient).") }
        let who = target.displayName ?? target.name
        guard store.sheetReadable(path, user: target) else { throw Abort(.forbidden, reason: "\(who) nem láthatja ezt a lapot.") }
        let settings = try store.settings()
        let view = view.flatMap { $0.count == 4 && $0.allSatisfy(\.isFinite) && $0[2] > 0 && $0[3] > 0 ? $0 : nil }
        let invite = try lock.withLock { () throws -> SheetInvite in
            expireInvitesLocked(now)
            guard peopleLocked(key).users.contains(where: { $0.name == recipient }) else {
                throw Abort(.conflict, reason: "\(who) most nincs a projektben.")
            }
            let pair = user.name + "\n" + recipient
            if lastInvites[pair] != nil { throw Abort(.tooManyRequests, reason: "\(who) az imént kapott tőled meghívót; várj egy kicsit.") }
            lastInvites[pair] = now
            let invite = SheetInvite(id: UUID().uuidString, from: user.name, display: user.displayName, color: settings.color(for: user.name),
                                     avatar: settings.preferences?[user.name]?.avatar ?? 1,
                                     photo: UserPhotos.address(name: user.name, stamp: settings.preferences?[user.name]?.photo),
                                     agent: agent, sheet: path.address, path: path.url,
                                     title: (path.parts + (path.isMain ? [] : [path.name])).joined(separator: " / "), view: view,
                                     expires: ((now.timeIntervalSince1970 + Self.inviteLifetime) * 1000).rounded())
            pendingInvites[invite.id] = PendingInvite(invite: invite, project: key, to: recipient)
            return invite
        }
        struct Frame: Encodable { let invite: SheetInvite }
        if let data = try? JSONEncoder().encode(Frame(invite: invite)) { send(String(decoding: data, as: UTF8.self), to: recipient, project: key) }
        return invite
    }

    /// A címzett válasza (`accept`: „Odamegyek”, különben „Most nem”): a küldő jelzést kap, a címzett többi lapfülén a
    /// sáv eltűnik. Lejárt, megválaszolt vagy másnak szóló meghívóra 410.
    func answerInvite(id: String, user: User, accept: Bool, now: Date = Date()) throws {
        let pending = try lock.withLock { () throws -> PendingInvite in
            expireInvitesLocked(now)
            guard var pending = pendingInvites[id], pending.to == user.name, !pending.answered else {
                throw Abort(.gone, reason: "A meghívó már nem él.")
            }
            pending.answered = true
            pendingInvites[id] = pending
            return pending
        }
        struct Answer: Encodable { let id: String; let to: String; let display: String?; let accept: Bool }
        struct AnswerFrame: Encodable { let inviteAnswer: Answer }
        struct Closed: Encodable { let inviteClosed: String }
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(AnswerFrame(inviteAnswer: Answer(id: id, to: user.name, display: user.displayName, accept: accept))) {
            send(String(decoding: data, as: UTF8.self), to: pending.invite.from, project: pending.project)
        }
        if let data = try? encoder.encode(Closed(inviteClosed: id)) { send(String(decoding: data, as: UTF8.self), to: user.name, project: pending.project) }
    }

    /// A felhasználónak szóló, még élő, megválaszolatlan meghívók a projektben (kódolt projektnév).
    func invites(for name: String, project key: String, now: Date = Date()) -> [SheetInvite] {
        lock.withLock {
            expireInvitesLocked(now)
            return pendingInvites.values.filter { $0.to == name && $0.project == key && !$0.answered }.map(\.invite)
                .sorted { $0.expires < $1.expires }
        }
    }

    /// Üzenet egy felhasználó minden szerkesztőablakának a projektben (WebSocketen; szobazár nélkül hívandó).
    private func send(_ message: String, to name: String, project key: String) {
        for roomKey in roomKeys({ $0 == key || $0.hasPrefix(key + "/") }) {
            withRoom(roomKey) { room in
                for peer in (room?.peers ?? [:]).values where peer.name == name { peer.socket?.send(message) }
            }
        }
    }

    func accountChanged() {
        for key in roomKeys() { withRoom(key) { $0?.changed() } }
        pages.publishAccountChange()
        onAccessChange?()
    }

    func manage(_ path: WorksheetPath, operation: DocumentAction, user: User, unlocks: Set<String>) throws -> WorksheetPath? {
        // A jelszó hash-e a zárakon kívül készül, különben a bcrypt idejére minden kérés megállna.
        let passwordHash = try WorksheetStore.passwordHash(for: operation)
        // Szobazár nélkül: a tároló a saját zárja alatt dolgozik (előtte kiírja az élő lapokat); az érintett szobák utána
        // szűnnek meg. A közben érkező mentés a tároló zárján vár, és az áthelyezett lapon már hibát kap (a szerkesztő az
        // új címre vált).
        let moved = try store.manage(path, operation: operation, user: user, unlocks: unlocks, passwordHash: passwordHash)
        // A másolás az eredeti lapot nem érinti: a nyitott szerkesztői maradnak. Áthelyezésnél (átnevezés, mozgatás) a
        // nyitott szerkesztők a kapcsolat bontása előtt megkapják az új címet (`moved`), és átváltanak rá.
        if operation.action != "copy" {
            let movedTo = moved.flatMap { $0.url != path.url && ["move", "rename"].contains(operation.action) ? $0.address : nil }
            invalidate(path, movedTo: movedTo)
        }
        pages.publish(.structure, at: path)
        if let moved, moved.url != path.url { pages.publish(.structure, at: moved) }
        onAccessChange?()
        if operation.action == "grant", let project = path.parts.first { onProjectAccess?(project) }
        return moved
    }

    private func invalidate(_ path: WorksheetPath, movedTo: String? = nil) {
        struct Moved: Encodable { let moved: String }
        // Csak magának a lapnak a szobája kapja az új címet (a mappa alatti lapoké más címre költözik: azok újratöltenek).
        let notice = movedTo.flatMap { try? JSONEncoder().encode(Moved(moved: $0)) }.map { String(decoding: $0, as: UTF8.self) }
        for key in roomKeys({ $0 == path.url || $0.hasPrefix(path.url + "/") }) {
            withRoom(key, people: true) { slot in
                slot?.peers.values.forEach {
                    if key == path.url, let notice { $0.socket?.send(notice) }
                    $0.socket?.close(promise: nil)
                    $0.waiter?.succeed(())
                }
                slot = nil
            }
        }
    }

    func archive(_ path: WorksheetPath, expected: Int) throws {
        try store.archive(path, expected: expected)
        invalidate(path)
        pages.publish(.structure, at: path)
    }
}

/// Üzenetkeret (token-vödör): másodpercenként `perSecond` egység töltődik vissza, legfeljebb `burst`.
struct MessageBudget {
    let perSecond: Double
    let burst: Double
    private var tokens: Double
    private var checked: ContinuousClock.Instant

    init(perSecond: Double, burst: Double, now: ContinuousClock.Instant = .now) {
        self.perSecond = perSecond
        self.burst = burst
        tokens = burst
        checked = now
    }

    /// Igaz, ha az üzenet belefér a keretbe (és levon egy egységet).
    mutating func take(now: ContinuousClock.Instant = .now) -> Bool {
        let elapsed = checked.duration(to: now)
        checked = now
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        tokens = min(burst, tokens + max(0, seconds) * perSecond)
        guard tokens >= 1 else { return false }
        tokens -= 1
        return true
    }
}

/// Éppen húzott vonal a közös szerkesztésben: `{"wire": true, "from": vég, "to": vég}` vagy `{"wire": false}`. Egy vég:
/// doboz (`node`; a dobozon belüli elem választója `anchor`; a hely az elem / doboz téglalapján belül `at`) vagy szabad
/// pont (`point`: [x, y]). `edge`: meglévő vonal végének áthelyezésekor a vonal azonosítója (a fogadónál maga a vonal
/// mozog). A vég üzenete (`wire: false`) `commit: true`-val: a húzásból vonal lett. A továbbított üzenet a küldő kurzorazonosítóját és színét kapja.
struct WireFrame: Decodable, Equatable {
    struct End: Codable, Equatable {
        let node: String?; let anchor: String?; let at: [Double]?; let point: [Double]?
        init(node: String?, anchor: String?, at: [Double]?, point: [Double]?) { self.node = node; self.anchor = anchor; self.at = at; self.point = point }
        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: FrameKey.self)
            node = try c.field("n"); anchor = try c.field("an"); at = try c.field("at"); point = try c.field("p")
        }
        enum CodingKeys: String, CodingKey { case node = "n", anchor = "an", at, point = "p" }
    }
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FrameKey.self)
        wire = try c.need("wi"); from = try c.field("fr"); to = try c.field("to")
        edge = try c.field("e"); commit = try c.field("cm"); split = try c.field("sp")
    }
    let wire: Bool
    let from: End?
    let to: End?
    let edge: String?
    /// A húzás vége: a vonal elkészült / áthelyeződött (a fogadó a mentett változás megérkezéséig mutatja), vagy elmaradt.
    let commit: Bool?
    /// Vonal kettéválasztása (Ctrl + húzás a vonalon): a húzott csomópont helye; `edge` a kettéválasztott vonal.
    let split: [Double]?

    var isValid: Bool {
        guard wire else { return true }
        guard let from, let to, edge.map(validSlug) != false,
              split.map({ $0.count == 2 && $0.allSatisfy { $0.isFinite && abs($0) <= 100_000 } && edge != nil }) != false else { return false }
        return [from, to].allSatisfy { end in
            if let node = end.node {
                return validSlug(node) && end.point == nil
                    && end.anchor.map({ !$0.isEmpty && $0.utf8.count <= 256 && !$0.unicodeScalars.contains { $0.value < 32 || $0.value == 127 } }) != false
                    && end.at.map({ $0.count == 2 && $0.allSatisfy { $0.isFinite && (0...1).contains($0) } }) != false
            }
            return end.anchor == nil && end.at == nil
                && end.point.map({ $0.count == 2 && $0.allSatisfy { $0.isFinite && abs($0) <= 100_000 } }) == true
        }
    }

    /// A továbbítandó üzenet a küldő azonosítójával és színével (a szerver újrakódolja: ismeretlen mező nem megy tovább).
    func relay() -> ((String, String) -> String)? {
        struct Relay: Encodable {
            let wire: String; let color: String; let from: End?; let to: End?; let edge: String?; let split: [Double]?; let end: Bool?; let commit: Bool?
            enum CodingKeys: String, CodingKey { case wire = "wi", color = "k", from = "fr", to, edge = "e", split = "sp", end = "x", commit = "cm" }
        }
        // A szabad vég pontja és a kettéválasztás helye tizedre kerekítve (rövidebb keret; a végső hely a mentésből jön).
        func rounded(_ end: End?) -> End? { end.map { End(node: $0.node, anchor: $0.anchor, at: $0.at, point: $0.point?.map(tenth)) } }
        return { id, color in
            let relay = wire ? Relay(wire: id, color: color, from: rounded(from), to: rounded(to), edge: edge, split: split?.map(tenth), end: nil, commit: nil)
                             : Relay(wire: id, color: color, from: nil, to: nil, edge: nil, split: nil, end: true, commit: commit == true ? true : nil)
            return (try? JSONEncoder().encode(relay)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }
}

/// A WebSocket-keretek kulcsai rövidek (Public/frame-keys.js: ugyanezek a nevek, a jelentésükkel). `FrameKey`: tetszőleges
/// kulcs a kézzel írt dekódolókhoz (`need`: kötelező, `field`: elhagyható).
struct FrameKey: CodingKey {
    let stringValue: String
    init(_ name: String) { stringValue = name }
    init?(stringValue: String) { self.stringValue = stringValue }
    var intValue: Int? { nil }
    init?(intValue: Int) { nil }
}
extension KeyedDecodingContainer where K == FrameKey {
    func field<T: Decodable>(_ key: String) throws -> T? { try decodeIfPresent(T.self, forKey: FrameKey(key)) }
    func need<T: Decodable>(_ key: String) throws -> T { try decode(T.self, forKey: FrameKey(key)) }
}

/// A mozgáskeretek koordinátái tizedre kerekítve: a legnagyobb nagyításnál (8×) is legfeljebb 0,4 képpont eltérés, és
/// a végleges hely úgyis a mentésből jön; a keret így rövidebb (nem 15–17 jegyű számok).
func tenth(_ value: Double) -> Double { (value * 10).rounded() / 10 }
func tenth(_ point: Point) -> Point { Point(x: tenth(point.x), y: tenth(point.y)) }

/// Az élő weboldalak átmeneti kerete a közös szerkesztésben (docs/web-elo-ablak-plan.md 5.9).
/// `{"webNav": "<doboz>", "path": "<útvonal a .web-en belül>", "scroll": [x, y]}`: az előadó élő ablakának aloldala és
/// görgetése – csak az előadótól fogadható el.
struct WebLiveFrame: Equatable {
    /// A továbbított szöveg: a szerver újrakódolja (ismeretlen mező nem megy tovább).
    let message: String
    /// A doboz, amelyre vonatkozik.
    let node: String
    /// Aloldal / görgetés (és nem művelet); `resync`: az előadó újraszinkronizálása.
    let navigation: Bool
    let resync: Bool
    /// `fresh`: az oldal a vezetőnél elölről indult (újratöltés) – a korábbi műveletek nem érvényesek.
    let fresh: Bool
    /// Az oldal útvonala, görgetése; `field`: mező értéke, illetve belső elem görgetése esetén az azonosítója (az egymás
    /// utániak közül az utolsó számít: `WebLog`).
    let path: String?
    let scroll: [Double]
    let field: String?

    /// Ki küldhet: az előadó, illetve a dobozt fogó szerkesztő (csak néző soha). Elengedés után 1 mp-ig (`left`) a gépelt
    /// mező (és a belső görgetés) utolsó értéke még átmegy, ha a dobozt közben más nem fogta meg (`taken`).
    func allowed(presenter: Bool, viewing: Bool, holds: Bool, left: Duration? = nil, taken: Bool = false) -> Bool {
        if presenter { return true }
        if viewing { return false }
        return holds || (field != nil && !taken && left.map { $0 < .seconds(1) } == true)
    }

    static func page(_ path: String) -> Bool {
        path.hasPrefix("/") && !path.hasPrefix("//") && !path.contains("..") && !path.contains("\\") && path.utf8.count <= 2048 && path.lowercased().contains(".web/")
    }

    init?(_ text: String) {
        guard text.utf8.count <= 8192, let data = text.data(using: .utf8) else { return nil }
        struct Anchor: Codable { let selector: String; let offset: Double }
        struct Navigation: Codable { let webNav: String; let path: String?; let scroll: [Double]; let at: Anchor?; let resync: Bool?; let fresh: Bool? }
        /// Az előadó művelete az oldalon (kattintás, mező értéke, billentyű): a követőknél lejátszva (web-bridge.js replay).
        struct Action: Codable {
            let webAct: String; let path: String?; let kind: String; let selector: String?
            let point: [Double]?; let value: String?; let checked: Bool?; let key: String?; let code: String?; let mods: [Bool]?; let to: [Double]?
        }
        func encoded<T: Encodable>(_ value: T) -> String? { (try? JSONEncoder().encode(value)).map { String(decoding: $0, as: UTF8.self) } }
        /// A választó alakja, mint a kliensen (web-live.js validSelector).
        func selector(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= 256 && !value.unicodeScalars.contains { $0.value < 32 || $0.value == 127 } }
        if let frame = try? JSONDecoder().decode(Navigation.self, from: data) {
            // Az útvonal csak a szerveren belüli, a .web-en belüli cím lehet (a kliens a doboz .web címéhez is méri).
            guard validSlug(frame.webNav), frame.scroll.count == 2, frame.scroll.allSatisfy({ $0.isFinite && (0...100_000).contains($0) }),
                  frame.path.map(Self.page) != false,
                  frame.at.map({ selector($0.selector) && $0.offset.isFinite && abs($0.offset) <= 100_000 }) != false,
                  let message = encoded(frame) else { return nil }
            self.message = message
            node = frame.webNav; navigation = true; resync = frame.resync == true; fresh = frame.fresh == true
            path = frame.path; scroll = frame.scroll; field = nil
            return
        }
        if let frame = try? JSONDecoder().decode(Action.self, from: data) {
            guard validSlug(frame.webAct), frame.selector.map(selector) != false, frame.path.map(Self.page) != false else { return nil }
            let valid: Bool
            switch frame.kind {
            case "click": valid = frame.selector != nil && frame.point?.count == 2 && frame.point?.allSatisfy({ $0.isFinite && (0...1).contains($0) }) == true
            case "input": valid = frame.selector != nil && (frame.value?.utf8.count ?? .max) <= 3000 && frame.checked != nil
            case "scroll": valid = frame.selector != nil && frame.to?.count == 2 && frame.to?.allSatisfy({ $0.isFinite && (0...100_000).contains($0) }) == true
            case "key": valid = (1...32).contains(frame.key?.utf8.count ?? 0) && (frame.code?.utf8.count ?? .max) <= 32 && frame.mods?.count == 4
            default: valid = false
            }
            guard valid, let message = encoded(frame) else { return nil }
            self.message = message
            node = frame.webAct; navigation = false; resync = false; fresh = false
            path = frame.path; scroll = []; field = ["input", "scroll"].contains(frame.kind) ? frame.selector.map { frame.kind + " " + $0 } : nil
            return
        }
        return nil
    }
}

/// Egy élő weboldal-doboz állapota a szoba memóriájában: melyik oldalon áll, és ott milyen műveletek történtek. A később
/// érkező szerkesztő (és az újratöltött ablak) ezeket sorban lejátszva jut ugyanoda. Oldalváltáskor, újratöltéskor és a
/// weboldal frissítésekor üres; a korlát fölött nem gyűlik tovább (`partial`: az érkező csak az oldalt és a görgetést kapja).
struct WebLog {
    static let limit = 200, byteLimit = 64 << 10
    private(set) var page = ""
    private(set) var scroll: [Double] = [0, 0]
    private(set) var acts: [(message: String, field: String?)] = []
    private(set) var bytes = 0
    private(set) var partial = false

    mutating func record(_ frame: WebLiveFrame) {
        if let path = frame.path, path != page || frame.fresh { self = WebLog(); page = path }
        if frame.navigation { scroll = frame.scroll; return }
        guard !partial, !page.isEmpty else { return }
        // Ugyanannak a mezőnek az egymás utáni értékei közül az utolsó számít.
        if let field = frame.field, let last = acts.last, last.field == field { bytes -= last.message.utf8.count; acts.removeLast() }
        acts.append((frame.message, frame.field))
        bytes += frame.message.utf8.count
        if acts.count > Self.limit || bytes > Self.byteLimit { acts = []; bytes = 0; partial = true }
    }

    /// A műveletek törlése (a doboz Saját állapotra váltott); az oldal és a görgetés marad.
    mutating func forgetActs() { acts = []; bytes = 0; partial = false }

    /// `{"webLog": "<doboz>", "path": …, "scroll": [x, y], "acts": [<webAct keret>, …]}`.
    func message(node: String) -> String? {
        guard !page.isEmpty else { return nil }
        struct Head: Encodable { let webLog: String; let path: String; let scroll: [Double]; let partial: Bool? }
        guard let data = try? JSONEncoder().encode(Head(webLog: node, path: page, scroll: scroll, partial: partial ? true : nil)) else { return nil }
        return String(String(decoding: data, as: UTF8.self).dropLast()) + ",\"acts\":[" + acts.map(\.message).joined(separator: ",") + "]}"
    }
}

// Az MCP-modul (ThinkMcp) ezen a felületen át ír a közös szerkesztésbe.
extension Collaboration: McpLive {
    func presentPeople(project: String) -> [McpPresence] {
        projectPeople(project).users.map { McpPresence(user: $0.name, display: $0.display, places: $0.places.map(\.label), away: $0.away) }
    }

    func invite(_ path: WorksheetPath, to recipient: String, from user: User, agent: Bool) throws {
        try invite(path, to: recipient, from: user, unlocks: [], view: nil, agent: agent)
    }

    func save(_ path: WorksheetPath, sheet: Worksheet, user: User?, client: String?, unlocks: Set<String>, ownSelections: Bool) throws -> Worksheet {
        try update(path, sheet: sheet, user: user, client: client, unlocks: unlocks, ownSelections: ownSelections, agent: client == nil)
    }
    func manageDocument(_ path: WorksheetPath, operation: DocumentAction, user: User, unlocks: Set<String>) throws -> WorksheetPath? {
        try manage(path, operation: operation, user: user, unlocks: unlocks)
    }

    func selections(project: String, sheet: WorksheetPath?) -> [McpSelection] {
        var result: [McpSelection] = []
        for key in sheet.map({ [$0.url] }) ?? roomKeys() {
            withRoom(key, people: true) { slot in
                slot?.expire(hold: idleHold, grace: disconnectGrace)
                guard let room = slot, let path = room.path, path.parts.first == project else { return }
                for peer in room.peers.values.sorted(by: { $0.joined < $1.joined }) {
                    guard let name = peer.name else { continue }
                    var selection = McpSelection(path: path, user: name, display: peer.display, box: peer.node, line: peer.edge,
                                                 boxes: peer.group, idle: peer.idle, away: peer.away, viewing: peer.viewing)
                    selection.lines = peer.groupEdges
                    result.append(selection)
                }
            }
        }
        return result
    }

    func requestSelection(_ path: WorksheetPath, from: String, by: User, wait: TimeInterval) -> McpHandover {
        let id = UUID().uuidString
        let signal = DispatchSemaphore(value: 0)
        let asked: (result: McpHandover?, boxes: [String]) = withRoom(path.url, people: true) { slot in
            slot?.expire(hold: idleHold, grace: disconnectGrace)
            guard var room = slot else { return (.nothing, []) }
            let targets = room.peers.filter { $0.value.name == from && !$0.value.viewing
                && ($0.value.node != nil || $0.value.edge != nil || !$0.value.group.isEmpty || !$0.value.groupEdges.isEmpty) }
            guard !targets.isEmpty else { return (.nothing, []) }
            var seen = Set<String>()
            let boxes = targets.values.sorted { $0.joined < $1.joined }.flatMap { ($0.node.map { [$0] } ?? []) + $0.group }.filter { seen.insert($0).inserted }
            let own = from == by.name
            // A saját kijelölés (a saját AI ügynök bármikor átveheti) és a tétlen kijelölés kérdés nélkül átjön.
            if own || targets.values.allSatisfy({ $0.handsOver(idleHold) }) {
                for (key, peer) in targets {
                    if let node = peer.node { room.peers[key]?.lost = LostHold(node: node, by: by.name, agent: true, own: own ? true : nil) }
                    room.peers[key]?.node = nil
                    room.peers[key]?.edge = nil
                    room.peers[key]?.group = []
                    room.peers[key]?.groupEdges = []
                    room.peers[key]?.grab = []
                    room.peers[key]?.idle = false
                }
                room.changed()
                slot = room
                return (.granted(boxes: boxes, how: own ? "own" : "idle"), boxes)
            }
            let request = HandoverRequest(id: id, by: by.name, display: by.displayName, boxes: boxes.count)
            for key in targets.keys { room.peers[key]?.handover = request }
            lock.withLock { handoverSignals[id] = signal }
            room.changed()
            slot = room
            return (nil, boxes)
        }
        if let result = asked.result { return result }
        _ = signal.wait(timeout: .now() + max(1, wait))
        let answer = lock.withLock { () -> Bool? in
            handoverSignals.removeValue(forKey: id)
            return handoverAnswers.removeValue(forKey: id)
        }
        if answer == nil {
            // Lejárt: a kérdés eltűnik a gazda szerkesztőjéből.
            withRoom(path.url) { slot in
                guard var room = slot else { return }
                for (key, peer) in room.peers where peer.handover?.id == id { room.peers[key]?.handover = nil }
                room.changed()
                slot = room
            }
        }
        switch answer {
        case true?: return .granted(boxes: asked.boxes, how: "given")
        case false?: return .declined
        case nil: return .timeout
        }
    }
}

/// A feltöltött különbségből kimaradt részek (objektumonként az első nyer; más által fogott doboz).
struct PatchRejection: Codable, Equatable, Sendable {
    var nodes: [String] = []
    var edges: [String] = []
    var sheet = false
    var nodeOrder = false
    var edgeOrder = false

    var isEmpty: Bool { nodes.isEmpty && edges.isEmpty && !sheet && !nodeOrder && !edgeOrder }
}

/// A feltöltött különbség eredménye: az új lapsorszám, a kliens `base` sorszámától idáig vezető különbségek (vagy a
/// teljes lap), és ami kimaradt.
struct PatchOutcome: Encodable, Sendable {
    let revision: Int
    /// Ez a kérés új lapsorszámot hozott létre: a lánc utolsó különbsége a kérésé (a kliens azt a saját mentéseként veszi át).
    var saved = false
    let patches: [WorksheetPatch]?
    let sheet: Worksheet?
    let rejected: PatchRejection

    private enum CodingKeys: String, CodingKey { case revision, saved, patches, sheet, rejected }

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(revision, forKey: .revision)
        if saved { try fields.encode(true, forKey: .saved) }
        try fields.encodeIfPresent(patches, forKey: .patches)
        try fields.encodeIfPresent(sheet, forKey: .sheet)
        if !rejected.isEmpty { try fields.encode(rejected, forKey: .rejected) }
    }
}

/// Gépelt szöveg élő kerete a WebSocketen (`{"ty":true,…}`; a rövid kulcsok jelentése: Public/frame-keys.js): a fogott doboz (`node`) vagy a kijelölt vonal (`edge`)
/// egy szövegmezőjének (`key`) eltérése a MENTETT szövegtől – az `at` helytől `cut` hosszú rész helyére az `add` kerül
/// (UTF-16 egységekben, ahogy a böngésző számol). `size` és `sum`: a mentett szöveg hossza és kódja; a fogadó csak
/// akkor alkalmazza, ha nála is ez a mentett szöveg. A szerver a tartalmat nem értelmezi és nem tárolja.
struct TypingFrame: Codable, Equatable {
    static let prefix = "{\"ty\":true,"
    /// A keret (és ezzel a motion-WebSocket kereteinek) legnagyobb mérete bájtban.
    static let limit = 8192
    /// A szerkesztő mezőnevei (a doboz neve ott `name`).
    static let nodeKeys: Set<String> = ["text", "comment", "name", "nameNote", "hint"]
    static let edgeKeys: Set<String> = ["label"]

    let typing: Bool
    var node: String?
    var edge: String?
    let key: String
    let at: Int
    let cut: Int
    let add: String
    let size: Int
    let sum: UInt32

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FrameKey.self)
        typing = try c.need("ty"); node = try c.field("n"); edge = try c.field("e")
        key = try c.need("ky"); at = try c.need("at"); cut = try c.need("ct"); add = try c.need("ad")
        size = try c.need("sz"); sum = try c.need("su")
    }

    var isValid: Bool {
        guard typing, (node == nil) != (edge == nil), validSlug(node ?? edge ?? ""),
              node != nil ? Self.nodeKeys.contains(key) : Self.edgeKeys.contains(key),
              at >= 0, cut >= 0, size >= 0, size <= 100_000, at <= size, cut <= size - at,
              size - cut + add.utf16.count <= 100_000 else { return false }
        return true
    }

    /// A továbbított üzenet (ugyanaz az alak, a `typing` kulccsal elöl).
    var message: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(Relay(frame: self)) else { return nil }
        return Self.prefix + String(String(decoding: data, as: UTF8.self).dropFirst())
    }

    private struct Relay: Encodable {
        let frame: TypingFrame
        private enum Keys: String, CodingKey { case node = "n", edge = "e", key = "ky", at, cut = "ct", add = "ad", size = "sz", sum = "su" }
        func encode(to encoder: any Encoder) throws {
            var fields = encoder.container(keyedBy: Keys.self)
            try fields.encodeIfPresent(frame.node, forKey: .node)
            try fields.encodeIfPresent(frame.edge, forKey: .edge)
            try fields.encode(frame.key, forKey: .key)
            try fields.encode(frame.at, forKey: .at)
            try fields.encode(frame.cut, forKey: .cut)
            try fields.encode(frame.add, forKey: .add)
            try fields.encode(frame.size, forKey: .size)
            try fields.encode(frame.sum, forKey: .sum)
        }
    }
}
