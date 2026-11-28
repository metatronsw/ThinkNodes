import Foundation

/// A változásnapló véglegesítése. A ticket mezői azonnal változnak, a naplóba viszont csak a végleges változás kerül:
/// egy felhasználó változásai addig függőben vannak (`Ticket.pending`), amíg ki nem lép a ticketből (`leave` művelet:
/// másik ticket, a lista, a lap bezárása). Ekkor mezőnként egy bejegyzéssé olvadnak (a kezdeti értékről a végsőre); ami
/// közben visszaállt, kimarad. Biztonsági háló: ha más módosítja a ticketet, előbb a többiek függő változásai
/// véglegesednek; `settleAfter` után pedig maguktól.
enum TrackHistory {
    static let settleAfter: TimeInterval = 600

    /// A megadott felhasználók (`settle(user, utolsó változás ideje)` igaz) függő változásai a naplóba kerülnek,
    /// összevonva. Igaz, ha a ticket változott.
    @discardableResult
    static func settle(_ ticket: inout Ticket, where settle: (String, Date) -> Bool) -> Bool {
        guard let pending = ticket.pending, !pending.isEmpty else { return false }
        var users: [String] = [], last: [String: Date] = [:]
        for event in pending {
            if last[event.user] == nil { users.append(event.user) }
            last[event.user] = max(last[event.user] ?? event.time, event.time)
        }
        let settled = Set(users.filter { settle($0, last[$0]!) })
        guard !settled.isEmpty else { return false }
        var final: [TicketEvent] = []
        for user in users where settled.contains(user) { final += collapse(pending.filter { $0.user == user }) }
        ticket.history += final.sorted { $0.time < $1.time }
        let remaining = pending.filter { !settled.contains($0.user) }
        ticket.pending = remaining.isEmpty ? nil : remaining
        return true
    }

    /// Egy felhasználó függő változásai (időrendben) összevonva: mezőnként az első kiinduló és az utolsó új érték; ami
    /// visszaállt, kimarad. Hozzászólásonként: írás + szerkesztés = írás, írás + törlés = semmi, szerkesztés + törlés = törlés.
    /// Lomtár: be + vissza = semmi.
    static func collapse(_ events: [TicketEvent]) -> [TicketEvent] {
        var order: [String] = [], merged: [String: TicketEvent] = [:]
        for event in events {
            let key: String
            switch event.field {
            case "comment", "commentEdited", "commentDeleted": key = "comment:" + (event.to ?? "")
            case "trashed", "restored": key = "trash"
            case "reaction": key = "reaction:" + (event.target ?? "")
            default: key = event.field
            }
            guard let previous = merged[key] else {
                order.append(key)
                merged[key] = event
                continue
            }
            if let combined = combine(previous, event) { merged[key] = combined }
            else { merged[key] = nil; order.removeAll { $0 == key } }
        }
        return order.compactMap { merged[$0] }.filter { event in
            ["text", "created", "trashed", "restored"].contains(event.field) || event.field.hasPrefix("comment") || event.from != event.to
        }
    }

    private static func combine(_ previous: TicketEvent, _ next: TicketEvent) -> TicketEvent? {
        switch (previous.field, next.field) {
        case ("comment", "commentEdited"):
            return TicketEvent(time: next.time, user: next.user, field: "comment", from: previous.from, to: previous.to)
        case ("comment", "commentDeleted"), ("trashed", "restored"), ("restored", "trashed"):
            return nil
        case (_, "commentDeleted"), (_, "commentEdited"):
            return next
        default:
            return TicketEvent(time: next.time, user: next.user, field: next.field, from: previous.from, to: next.to, target: next.target)
        }
    }
}
