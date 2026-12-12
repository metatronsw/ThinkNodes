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
}

extension McpLive {
    func save(_ path: WorksheetPath, sheet: Worksheet, user: User?, client: String?, unlocks: Set<String>) throws -> Worksheet {
        try save(path, sheet: sheet, user: user, client: client, unlocks: unlocks, ownSelections: false)
    }
}
