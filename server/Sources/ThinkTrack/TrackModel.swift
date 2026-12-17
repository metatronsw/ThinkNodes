import Foundation

// ThinkTrack: projektenkénti hibakövető és üzenőfal. Csak Foundation-függő, így más rendszerbe is
// átvihető: a felhasználót, a jogokat és a projekt mappáját a befogadó rendszer adja (`TrackRights`, `TrackProject`).

/// A ticket típusa. A „fontos” nem típus, hanem jelző (`Ticket.important`).
public enum TicketKind: String, Codable, Sendable, CaseIterable {
    case bug, warning, idea, question, note, task
}

/// Állapot: nyitott → elvégezve → jóváhagyva (csak elvégzettből, a szerző, a tulajdonos vagy az admin); inaktív; bármelyikből
/// újranyitható. Minden típusra ugyanez. A lomtár külön jelző (`Ticket.trashed`), mert a lomtárból visszaállítva az előző
/// állapot marad.
public enum TicketStatus: String, Codable, Sendable, CaseIterable {
    /// `progress`: folyamatban – valaki (ember vagy AI) felvette, de még nincs kész; a nyitottakhoz hasonlóan élő tétel.
    case open, progress, done, approved, inactive
    /// Élő (még elintézendő) tétel: nyitott vagy folyamatban.
    public var isActive: Bool { self == .open || self == .progress }
}

/// A választható reakciók kulcsai (a felület rendel hozzájuk jelet).
/// Felhasználónként egy reakció adható egy ticketre (és egy hozzászólásra): az új felváltja a régit.
public let trackReactions: [String] = ["like", "dislike", "heart", "laugh", "wow", "sad", "party", "question", "exclaim"]

/// Hivatkozás munkalapra, és azon belül egy dobozra vagy egy pontra: `@/lap/allap`, `@/lap#doboz`, `@/lap@120,-40,1.5`.
/// A `sheet` a projekten belüli útvonal (`""` = a projekt gyökérlapja), a részek dekódolva, `/`-rel elválasztva.
public struct TrackLink: Codable, Sendable, Hashable {
    public var sheet: String
    public var node: String?
    public var x: Double?
    public var y: Double?
    public var zoom: Double?

    public init(sheet: String, node: String? = nil, x: Double? = nil, y: Double? = nil, zoom: Double? = nil) {
        self.sheet = sheet; self.node = node; self.x = x; self.y = y; self.zoom = zoom
    }
}

public struct TicketComment: Codable, Sendable, Equatable {
    public let id: String
    public let author: String
    public let created: Date
    public var text: String
    public var edited: Date?
    /// Reakció kulcsa → a reagálók neve.
    public var reactions: [String: [String]]?
    /// A hozzászólást a szerző nevében egy AI írta (MCP-n át).
    public var ai: Bool? = nil
}

/// Egy bejegyzés a ticket változásnaplójában: automatikus, nem törölhető és nem rövidül (csak a ticket végleges
/// törlésével szűnik meg).
public struct TicketEvent: Codable, Sendable, Equatable {
    public let time: Date
    public let user: String
    /// created, title, text, kind, status, important, pinned, due, assignee, recipients, trashed, restored,
    /// comment, commentEdited, commentDeleted (a hozzászólásnál `to` a hozzászólás azonosítója),
    /// reaction (`from` / `to`: a régi és az új reakció kulcsa, nil = nincs; `target`: a hozzászólás, ha arra szól)
    public let field: String
    public var from: String?
    public var to: String?
    public var target: String? = nil
}

public struct Ticket: Codable, Sendable, Equatable {
    public let id: String
    /// Projekten belüli sorszám (`#12` hivatkozik rá).
    public let number: Int
    public var kind: TicketKind
    public var title: String
    public var text: String
    public let author: String
    public let created: Date
    public var updated: Date
    /// A projekt verziószáma az utolsó változáskor (olvasottság és változáslekérés ehhez mér).
    public var rev: Int
    /// Az utolsó érdemi változás verziója (tartalom, hozzászólás, állapot, címzettek; a reakció és a rögzítés nem
    /// az): ehhez mér az olvasottság.
    public var activity: Int
    /// Aki az utolsó érdemi változást végezte: neki a saját változása nem „új”.
    public var lastActor: String
    public var status: TicketStatus
    public var important: Bool
    public var pinned: Bool
    /// Határidő `ÉÉÉÉ-HH-NN` alakban.
    public var due: String?
    /// Felelős (feladatnál).
    public var assignee: String?
    /// Címzettek: felhasználó- vagy csoportnevek.
    public var recipients: [String]
    public var reactions: [String: [String]]?
    public var comments: [TicketComment]
    public var history: [TicketEvent]
    public var trashed: Date?
    public var trashedBy: String?
    /// Még nem végleges változások (felhasználónként, időrendben); kilépéskor kerülnek összevonva a naplóba (TrackHistory).
    public var pending: [TicketEvent]? = nil
    /// A bejegyzést a szerző nevében egy AI írta (MCP-n át).
    public var ai: Bool? = nil
}

/// Ticket röviden: a lista és az index egy sora.
public struct TicketSummary: Codable, Sendable, Equatable {
    public var id: String
    public var number: Int
    public var kind: TicketKind
    public var title: String
    public var excerpt: String
    public var author: String
    public var created: Date
    public var updated: Date
    public var rev: Int
    public var activity: Int
    public var lastActor: String
    public var status: TicketStatus
    public var important: Bool
    public var pinned: Bool
    public var due: String?
    public var assignee: String?
    public var recipients: [String]
    /// A szövegben és a hozzászólásokban említett felhasználók és csoportok.
    public var mentions: [String]
    /// A ticket címkéi (cím és szöveg), kisbetűvel.
    public var tags: [String]
    /// Munkalap-hivatkozások (szöveg és hozzászólások).
    public var links: [TrackLink]
    public var comments: Int
    public var lastCommenter: String?
    public var reactions: [String: Int]?
    public var trashed: Date?
    /// Volt-e már újranyitva (a felület nyitott állapotban rétegzett kártyaként jelzi).
    public var reopened: Bool? = nil
    /// A bejegyzést AI írta a szerző nevében.
    public var ai: Bool? = nil
}

public struct TrackGroup: Codable, Sendable, Equatable {
    public var name: String
    public var members: [String]

    public init(name: String, members: [String]) {
        self.name = name
        self.members = members
    }
}

/// Felhasználónkénti állapot: eddig a verzióig mindent látott (`watermark`), utána ticketenként; kézzel olvasatlanná
/// tett ticketek. (A korábbi `hidden` mező olvasáskor kimarad.)
public struct TrackReadState: Codable, Sendable, Equatable {
    public var watermark = 0
    public var seen: [String: Int] = [:]
    public var unread: Set<String> = []

    public init() {}
}

public struct TrackCounts: Codable, Sendable, Equatable {
    /// Nem látott (és nem lomtárban lévő) ticketek.
    public var unseen = 0
    /// Ezek közül a neki szólók (címzett, felelős, említett, vagy ilyen csoport tagja).
    public var direct = 0

    public init(unseen: Int = 0, direct: Int = 0) {
        self.unseen = unseen
        self.direct = direct
    }
}

public struct TrackStatus: Codable, Sendable, Equatable {
    public var rev: Int
    public var counts: TrackCounts
}

/// A kérő jogai a projektben; a befogadó rendszer állapítja meg.
public struct TrackRights: Sendable, Equatable {
    public var user: String?
    public var read: Bool
    public var write: Bool
    /// A projekt tulajdonosa (létrehozója).
    public var owner: Bool
    public var admin: Bool

    public init(user: String?, read: Bool, write: Bool, owner: Bool = false, admin: Bool = false) {
        self.user = user; self.read = read; self.write = write; self.owner = owner; self.admin = admin
    }

    var manager: Bool { owner || admin }
}

/// Egy projekt naplója: a kulcs a projekt neve (értesítésekhez), a mappa a projekt gyökere; az adatok a `.log/` alatt.
public struct TrackProject: Sendable, Hashable {
    public var key: String
    public var directory: URL

    public init(key: String, directory: URL) {
        self.key = key
        self.directory = directory.standardizedFileURL
    }
}

public enum TrackError: Error, Equatable {
    case notFound
    case unauthorized
    case forbidden(String)
    case invalid(String)
    case tooLarge(String)
}

/// Változásjelzés a befogadó rendszernek (pl. WebSocket-értesítéshez). `personal`: csak ennek a felhasználónak a saját
/// állapota változott (olvasottság, elrejtés), a többieknek nem kell szólni.
public struct TrackChange: Sendable {
    public var project: TrackProject
    public var rev: Int
    public var personal: String?

    public init(project: TrackProject, rev: Int, personal: String? = nil) {
        self.project = project
        self.rev = rev
        self.personal = personal
    }
}

/// A lista lekérése: teljes, vagy egy verzió óta változott ticketek.
public struct TrackSnapshot: Codable, Sendable {
    public var rev: Int
    public var full: Bool
    public var tickets: [TicketSummary]
    /// Véglegesen törölt ticketek azonosítói (változáslekérésnél).
    public var removed: [String]
    /// A kérő által nem látott ticketek (mindig a teljes lista).
    public var unseen: [String]
    public var counts: TrackCounts
    public var groups: [TrackGroup]
    public var me: String?
    public var writable: Bool
    public var manager: Bool
    /// Admin (a lomtárba tétel a ticket szerzőjén kívül csak neki engedett).
    public var admin: Bool
}

/// Művelet a naplón. Az `action` dönti el, mely mezők kellenek (TrackStore.perform).
public struct TrackRequest: Codable, Sendable {
    public var action: String
    public var id: String?
    /// Hozzászólás azonosítója (szerkesztés, törlés, reakció hozzászólásra).
    public var commentID: String?
    /// Új vagy módosított hozzászólás szövege.
    public var comment: String?
    public var title: String?
    public var text: String?
    public var kind: TicketKind?
    public var status: TicketStatus?
    public var important: Bool?
    public var pinned: Bool?
    /// Üres szöveg = határidő törlése.
    public var due: String?
    /// Üres szöveg = felelős törlése.
    public var assignee: String?
    public var recipients: [String]?
    public var reaction: String?
    public var value: Bool?
    public var group: TrackGroup?
    /// Csoport átnevezésénél / törlésénél a régi név.
    public var name: String?
    /// Új bejegyzés / hozzászólás AI-tól (csak a szerver állítja, az MCP; a webes kérésből törlődik).
    public var ai: Bool? = nil

    public init(action: String, id: String? = nil, commentID: String? = nil, comment: String? = nil, title: String? = nil, text: String? = nil,
                kind: TicketKind? = nil, status: TicketStatus? = nil, important: Bool? = nil, pinned: Bool? = nil,
                due: String? = nil, assignee: String? = nil, recipients: [String]? = nil, reaction: String? = nil,
                value: Bool? = nil, group: TrackGroup? = nil, name: String? = nil, ai: Bool? = nil) {
        self.action = action; self.id = id; self.commentID = commentID; self.comment = comment; self.title = title; self.text = text
        self.kind = kind; self.status = status; self.important = important; self.pinned = pinned; self.due = due
        self.assignee = assignee; self.recipients = recipients; self.reaction = reaction; self.value = value
        self.group = group; self.name = name; self.ai = ai
    }
}

public struct TrackResult: Codable, Sendable {
    public var rev: Int
    public var ticket: Ticket?
    public var counts: TrackCounts
}

/// Korlátok (karakterben, illetve darabban).
public enum TrackLimits {
    /// A hosszabb régi címek betöltéskor levágódnak.
    public static let title = 128
    public static let text = 20_000
    public static let comment = 10_000
    public static let comments = 2_000
    public static let recipients = 100
    public static let tickets = 100_000
    public static let groups = 200
    public static let groupMembers = 500
    public static let excerpt = 240
    /// A kivonat szabályának változata: 3 = a szöveg egy sorban, változatlan jelekkel (TrackText.plainText, 2026-12-17).
    public static let excerptRule = 3
    public static let deletions = 2_000
    /// Egy ticket fájljának legnagyobb mérete (szöveg, hozzászólások, napló). Fölötte új hozzászólás és
    /// szöveg nem fér bele (a napló véglegesítése és a reakció igen).
    public static let ticketBytes = 1_000_000
}
