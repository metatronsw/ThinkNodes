import Foundation
import ThinkCore
import ThinkRender

/// A közös szerkesztés (a szerverréteg `Collaboration` osztálya) annyi része, amennyi az MCP-nek kell: mentés a nyitott
/// szerkesztők felé, lapművelet, frissítési jelzések. A ThinkNodes modul teljesíti; így a ThinkMcp nem függ tőle, és
/// az egyik módosítása nem fordítja újra a másikat.
package protocol McpLive: AnyObject, Sendable {
    var pages: PageUpdates { get }
    /// Mentés a közös szerkesztésen át (a nyitott szerkesztők megkapják); a mentett lapot adja. `ownSelections`: a
    /// mentő saját kijelölései sem tartják vissza (fájlfrissítés). `client` nélkül a mentés a felhasználó AI ügynökéé:
    /// a felhasználó saját és a tétlen kijelöléseket átveszi (a gazda értesül), más tevékeny kijelölésénél hibát kap
    /// (a gazda erről is értesül).
    func save(_ path: WorksheetPath, sheet: Worksheet, user: User?, client: String?, unlocks: Set<String>, ownSelections: Bool) throws -> Worksheet
    /// Lapművelet (áthelyezés, másolás, átnevezés, törlés …) a nyitott szerkesztők lezárásával.
    func manageDocument(_ path: WorksheetPath, operation: DocumentAction, user: User, unlocks: Set<String>) throws -> WorksheetPath?
    func broadcastChat(project: String, message: String)
    func webUpdated(project: String, url: String, scripts: String?)
    /// A projekt nyitott szerkesztőinek kijelölései (`sheet` nélkül a projekt minden lapjáé): ki melyik dobozt fogja,
    /// és mit jelölt ki többes kijelöléssel. A jogot a hívó ellenőrzi (laponként).
    func selections(project: String, sheet: WorksheetPath?) -> [McpSelection]
    /// A `from` felhasználó kijelölésének elkérése a lapon `by` AI ügynöke számára. A saját és a tétlen kijelölés
    /// azonnal átjön; másnál a gazda szerkesztője „Átadom” / „Nem” kérdést mutat, és a hívás legfeljebb `wait`
    /// másodpercig vár a válaszra (a munkaszálon).
    func requestSelection(_ path: WorksheetPath, from: String, by: User, wait: TimeInterval) -> McpHandover
    /// A projekt éppen jelen lévő bejelentkezett felhasználói (szerkesztőben, oldaltérképen, a Chat oldalon) a helyeikkel.
    func presentPeople(project: String) -> [McpPresence]
    /// Meghívás a munkalapra (`agent`: MCP-eszközzel): a címzett szerkesztője vagy oldaltérképe „Odamegyek” / „Most nem”
    /// sávot mutat. Hibánál (nincs jelen, nem láthatja a lapot, túl sűrű) `Abort` a magyar okkal.
    func invite(_ path: WorksheetPath, to: String, from: User, agent: Bool) throws
}

/// A projekt egy jelenlévője (`McpLive.presentPeople`): a helyei olvasható alakban (pl. „Lap: Terv – szerkeszti”).
package struct McpPresence: Sendable {
    package let user: String
    package let display: String?
    package let places: [String]
    package let away: Bool
    package init(user: String, display: String?, places: [String], away: Bool) {
        self.user = user; self.display = display; self.places = places; self.away = away
    }
}

/// Egy szerkesztőablak kijelölése (`McpLive.selections`).
package struct McpSelection: Sendable {
    package let path: WorksheetPath
    package let user: String
    package let display: String?
    /// A fogott (szerkesztésre kijelölt) doboz, illetve vonal.
    package let box: String?
    package let line: String?
    /// Többes kijelölés (keretezés, Shift-kattintás): a dobozok és a vonalak; foglalnak, mint a fogott doboz / vonal.
    package let boxes: [String]
    package var lines: [String] = []
    package let idle: Bool
    package let away: Bool
    /// Csak olvasóként nézi a lapot (a kijelölése nem foglal).
    package let viewing: Bool
    package init(path: WorksheetPath, user: String, display: String?, box: String?, line: String?, boxes: [String], idle: Bool, away: Bool, viewing: Bool) {
        self.path = path; self.user = user; self.display = display; self.box = box; self.line = line; self.boxes = boxes
        self.idle = idle; self.away = away; self.viewing = viewing
    }
}

/// A kijelölés elkérésének eredménye. `boxes`: az átadott dobozok (a fogott és a többes kijelölés).
package enum McpHandover: Sendable, Equatable {
    /// Átadta (vagy a saját / tétlen kijelölés lévén azonnal átjött).
    case granted(boxes: [String], how: String)
    case declined
    case timeout
    /// A felhasználó nincs a lapon szerkesztőként, vagy nem jelölt ki semmit.
    case nothing
}

extension McpLive {
    func save(_ path: WorksheetPath, sheet: Worksheet, user: User?, client: String?, unlocks: Set<String>) throws -> Worksheet {
        try save(path, sheet: sheet, user: user, client: client, unlocks: unlocks, ownSelections: false)
    }
}
