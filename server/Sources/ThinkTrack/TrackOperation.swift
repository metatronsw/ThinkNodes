import Foundation

/// Egy művelet végrehajtása a projekt zárja alatt (TrackStore.perform). Jogok:
/// - írás (új ticket, hozzászólás, reakció, állapot, jelzők, címzettek): a projekt írói;
/// - lomtárba tétel és visszaállítás: a ticket szerzője és az admin;
/// - a cím és a szöveg módosítása, a jóváhagyás (csak elvégzett ticketé): a szerző, a projekt tulajdonosa és az admin;
/// - hozzászólás szerkesztése: a szerzője; törlése: a szerzője, a tulajdonos és az admin;
/// - végleges törlés (csak lomtárból) és a csoportok kezelése: a tulajdonos és az admin;
/// - saját állapot (látta, olvasatlan): minden bejelentkezett olvasó.
/// Minden változás automatikusan a ticket változásnaplójába kerül (`history`, nem törölhető), de csak véglegesen: amíg a
/// felhasználó a ticketen van, a változásai függőben vannak, és kilépéskor (`leave`) összevonva kerülnek be (TrackHistory).
struct Operation {
    let store: TrackStore
    let state: ProjectState
    let request: TrackRequest
    let rights: TrackRights
    let user: String
    let members: Set<String>
    let now: Date

    /// (a ticket a művelet után, saját állapot változott, közös állapot változott)
    func run() throws -> (Ticket?, Bool, Bool) {
        // Az említés csak ismert névre (tag, csoport) számít.
        state.known = members.union(state.groups.map(\.name))
        switch request.action {
        case "create": return try create()
        case "update": return try update()
        case "comment", "editComment", "deleteComment": return try comment()
        case "react": return try react()
        case "trash", "restore": return try trash(request.action == "trash")
        case "purge": return try purge()
        case "leave": return try leave()
        case "seen", "unread", "readAll": return try personal()
        case "groupSave", "groupDelete": return try group()
        default: throw TrackError.invalid("Ismeretlen művelet.")
        }
    }

    // MARK: Ticketek

    private func create() throws -> (Ticket?, Bool, Bool) {
        try requireWrite()
        guard state.summaries.count < TrackLimits.tickets else { throw TrackError.tooLarge("A napló megtelt.") }
        let title = try cleanTitle(request.title)
        let text = try cleanText(request.text ?? "", limit: TrackLimits.text, field: "A szöveg", allowEmpty: true)
        let due = try cleanDue(request.due)
        let assignee = try cleanAssignee(request.assignee)
        let recipients = try cleanRecipients(request.recipients ?? [])
        state.rev += 1
        let ticket = Ticket(id: UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: ""), number: state.nextNumber,
                            kind: request.kind ?? .note, title: title, text: text, author: user, created: now, updated: now,
                            rev: state.rev, activity: state.rev, lastActor: user, status: .open, important: request.important ?? false,
                            pinned: request.pinned ?? false, due: due, assignee: assignee, recipients: recipients, reactions: nil,
                            comments: [], history: [TicketEvent(time: now, user: user, field: "created")], trashed: nil, trashedBy: nil,
                            ai: request.ai == true ? true : nil)
        state.nextNumber += 1
        try state.writeTicket(ticket)
        try markSeen(ticket.id)
        return (ticket, false, true)
    }

    private func update() throws -> (Ticket?, Bool, Bool) {
        try requireWrite()
        var ticket = try load()
        guard ticket.trashed == nil else { throw TrackError.invalid("A lomtárban lévő ticket nem módosítható.") }
        let content = ticket.author == user || rights.manager
        var events: [TicketEvent] = [], notable = false
        func record(_ field: String, _ from: String?, _ to: String?, notable important: Bool = true) {
            events.append(TicketEvent(time: now, user: user, field: field, from: from, to: to))
            if important { notable = true }
        }
        if let raw = request.title {
            let title = try cleanTitle(raw)
            if title != ticket.title {
                guard content else { throw TrackError.forbidden("A címet csak a szerző, a projekt tulajdonosa vagy az admin módosíthatja.") }
                record("title", ticket.title, title)
                ticket.title = title
            }
        }
        if let raw = request.text {
            let text = try cleanText(raw, limit: TrackLimits.text, field: "A szöveg", allowEmpty: true)
            if text != ticket.text {
                guard content else { throw TrackError.forbidden("A szöveget csak a szerző, a projekt tulajdonosa vagy az admin módosíthatja.") }
                record("text", nil, nil)
                ticket.text = text
            }
        }
        if let kind = request.kind, kind != ticket.kind { record("kind", ticket.kind.rawValue, kind.rawValue); ticket.kind = kind }
        if let status = request.status, status != ticket.status {
            if status == .approved {
                guard content else { throw TrackError.forbidden("Jóváhagyni a szerző, a projekt tulajdonosa vagy az admin tud.") }
                guard ticket.status == .done else { throw TrackError.invalid("Csak elvégzett ticket hagyható jóvá.") }
            }
            record("status", ticket.status.rawValue, status.rawValue)
            ticket.status = status
        }
        if let important = request.important, important != ticket.important {
            record("important", String(ticket.important), String(important))
            ticket.important = important
        }
        if let pinned = request.pinned, pinned != ticket.pinned {
            record("pinned", String(ticket.pinned), String(pinned), notable: false)
            ticket.pinned = pinned
        }
        if request.due != nil {
            let due = try cleanDue(request.due)
            if due != ticket.due { record("due", ticket.due, due); ticket.due = due }
        }
        if request.assignee != nil {
            let assignee = try cleanAssignee(request.assignee)
            if assignee != ticket.assignee { record("assignee", ticket.assignee, assignee); ticket.assignee = assignee }
        }
        if let raw = request.recipients {
            let recipients = try cleanRecipients(raw)
            if recipients != ticket.recipients {
                record("recipients", ticket.recipients.joined(separator: ", "), recipients.joined(separator: ", "))
                ticket.recipients = recipients
            }
        }
        guard !events.isEmpty else { return (ticket, false, false) }
        if request.text != nil { try checkSize(ticket) }
        pend(&ticket, events)
        try commit(&ticket, notable: notable)
        return (ticket, false, true)
    }

    private func comment() throws -> (Ticket?, Bool, Bool) {
        try requireWrite()
        var ticket = try load()
        guard ticket.trashed == nil else { throw TrackError.invalid("A lomtárban lévő tickethez nem lehet hozzászólni.") }
        switch request.action {
        case "comment":
            guard ticket.comments.count < TrackLimits.comments else { throw TrackError.tooLarge("A tickethez nem fér több hozzászólás.") }
            let text = try cleanText(request.comment ?? "", limit: TrackLimits.comment, field: "A hozzászólás", allowEmpty: false)
            let id = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
            ticket.comments.append(TicketComment(id: id, author: user, created: now, text: text, ai: request.ai == true ? true : nil))
            try checkSize(ticket)
            pend(&ticket, [TicketEvent(time: now, user: user, field: "comment", to: id)])
            try commit(&ticket, notable: true)
        case "editComment":
            let index = try commentIndex(ticket)
            guard ticket.comments[index].author == user else { throw TrackError.forbidden("Csak a saját hozzászólásod szerkesztheted.") }
            let text = try cleanText(request.comment ?? "", limit: TrackLimits.comment, field: "A hozzászólás", allowEmpty: false)
            guard text != ticket.comments[index].text else { return (ticket, false, false) }
            ticket.comments[index].text = text
            ticket.comments[index].edited = now
            try checkSize(ticket)
            pend(&ticket, [TicketEvent(time: now, user: user, field: "commentEdited", to: ticket.comments[index].id)])
            try commit(&ticket, notable: true)
        default:
            let index = try commentIndex(ticket)
            guard ticket.comments[index].author == user || rights.manager else {
                throw TrackError.forbidden("Csak a saját hozzászólásod törölheted.")
            }
            let removed = ticket.comments.remove(at: index)
            pend(&ticket, [TicketEvent(time: now, user: user, field: "commentDeleted", from: removed.author, to: removed.id)])
            try commit(&ticket, notable: false)
        }
        return (ticket, false, true)
    }

    private func react() throws -> (Ticket?, Bool, Bool) {
        try requireWrite()
        var ticket = try load()
        guard ticket.trashed == nil else { throw TrackError.invalid("A lomtárban lévő ticketre nem lehet reagálni.") }
        guard let reaction = request.reaction, trackReactions.contains(reaction) else { throw TrackError.invalid("Ismeretlen reakció.") }
        let own = TrackError.forbidden("A saját bejegyzésedre nem reagálhatsz.")
        /// A változás a naplóba: a felhasználó korábbi és új reakciója (nil = nincs).
        var previous: String?
        func toggle(_ reactions: inout [String: [String]]?) -> Bool {
            var all = reactions ?? [:]
            previous = all.first { $0.value.contains(user) }?.key
            var names = all[reaction] ?? []
            let on = request.value ?? !names.contains(user)
            guard on != names.contains(user) else { return false }
            if on {
                // Felhasználónként egy reakció: a korábbi (más) reakciója kikerül.
                for key in all.keys where key != reaction {
                    all[key]?.removeAll { $0 == user }
                    if all[key]?.isEmpty == true { all[key] = nil }
                }
                names.append(user)
            } else { names.removeAll { $0 == user } }
            all[reaction] = names.isEmpty ? nil : names
            reactions = all.isEmpty ? nil : all
            return true
        }
        let changed: Bool
        if request.commentID != nil {
            let index = try commentIndex(ticket)
            guard ticket.comments[index].author != user else { throw own }
            changed = toggle(&ticket.comments[index].reactions)
        } else {
            guard ticket.author != user else { throw own }
            changed = toggle(&ticket.reactions)
        }
        guard changed else { return (ticket, false, false) }
        let now = previous == reaction ? nil : reaction
        pend(&ticket, [TicketEvent(time: self.now, user: user, field: "reaction", from: previous, to: now, target: request.commentID)])
        try commit(&ticket, notable: false)
        return (ticket, false, true)
    }

    private func trash(_ into: Bool) throws -> (Ticket?, Bool, Bool) {
        try requireWrite()
        var ticket = try load()
        guard ticket.author == user || rights.admin else {
            throw TrackError.forbidden("Lomtárba csak a ticket szerzője és az admin teheti (és ők állíthatják vissza).")
        }
        guard (ticket.trashed != nil) != into else { return (ticket, false, false) }
        ticket.trashed = into ? now : nil
        ticket.trashedBy = into ? user : nil
        pend(&ticket, [TicketEvent(time: now, user: user, field: into ? "trashed" : "restored")])
        try commit(&ticket, notable: false)
        return (ticket, false, true)
    }

    private func purge() throws -> (Ticket?, Bool, Bool) {
        guard rights.manager else { throw TrackError.forbidden("Véglegesen csak a projekt tulajdonosa vagy az admin törölhet.") }
        let ticket = try load()
        guard ticket.trashed != nil else { throw TrackError.invalid("Véglegesen csak a lomtárból lehet törölni.") }
        state.rev += 1
        try state.removeTicket(ticket.id)
        return (nil, false, true)
    }

    /// Kilépés a ticketből: a felhasználó függő változásai véglegesen a naplóba kerülnek.
    private func leave() throws -> (Ticket?, Bool, Bool) {
        guard let id = request.id else { throw TrackError.invalid("Hiányzik a ticket azonosítója.") }
        var ticket = try state.readTicket(id)
        let now = self.now
        guard TrackHistory.settle(&ticket, where: { name, last in name == user || now.timeIntervalSince(last) > TrackHistory.settleAfter })
        else { return (ticket, false, false) }
        state.rev += 1
        ticket.rev = state.rev
        try state.writeTicket(ticket)
        return (ticket, false, true)
    }

    // MARK: Saját állapot

    private func personal() throws -> (Ticket?, Bool, Bool) {
        let rev = state.rev
        switch request.action {
        case "readAll":
            try state.changeRead(user) { read in read.watermark = rev; read.seen = [:]; read.unread = [] }
            return (nil, true, false)
        default:
            guard let id = request.id, state.summaries[id] != nil else { throw TrackError.notFound }
            if request.action == "seen" { try markSeen(id) }
            else { try state.changeRead(user) { $0.unread.insert(id) } }
            return (nil, true, false)
        }
    }

    /// Látta: a ticket aktuális verziója; ha így már semmi nem új neki, az egész napló olvasottá válik (a tárolt
    /// ticketenkénti lista kiürül, így az olvasottság fájlja kicsi marad).
    private func markSeen(_ id: String) throws {
        let rev = state.rev
        try state.changeRead(user) { $0.seen[id] = rev; $0.unread.remove(id) }
        let read = try state.readState(user)
        guard read.unread.isEmpty, !read.seen.isEmpty else { return }
        let pending = state.summaries.values.contains { $0.trashed == nil && state.isUnseen($0, user: user, read: read) }
        if !pending { try state.changeRead(user) { $0.watermark = rev; $0.seen = [:] } }
    }

    // MARK: Csoportok

    private func group() throws -> (Ticket?, Bool, Bool) {
        guard rights.manager else { throw TrackError.forbidden("Csoportot a projekt tulajdonosa vagy az admin kezelhet.") }
        let previous = request.name ?? request.group?.name
        if request.action == "groupDelete" {
            guard let previous, state.groups.contains(where: { $0.name == previous }) else { throw TrackError.notFound }
            state.groups.removeAll { $0.name == previous }
        } else {
            guard let group = request.group, TrackText.isValidName(group.name) else {
                throw TrackError.invalid("A csoport neve betűket, számokat és kötőjelet tartalmazhat.")
            }
            guard !members.contains(group.name) else { throw TrackError.invalid("Ilyen nevű felhasználó van; válassz más nevet.") }
            var names: [String] = []
            for name in group.members where members.contains(name) && !names.contains(name) { names.append(name) }
            guard names.count <= TrackLimits.groupMembers else { throw TrackError.tooLarge("Túl sok csoporttag.") }
            let index = state.groups.firstIndex { $0.name == previous }
            if group.name != previous || index == nil, state.groups.contains(where: { $0.name == group.name }) {
                throw TrackError.invalid("Ilyen nevű csoport már van.")
            }
            if let index {
                state.groups[index] = TrackGroup(name: group.name, members: names)
                if let previous, previous != group.name { try renameGroupInTickets(from: previous, to: group.name) }
            }
            else {
                guard state.groups.count < TrackLimits.groups else { throw TrackError.tooLarge("Túl sok csoport.") }
                state.groups.append(TrackGroup(name: group.name, members: names))
            }
            state.groups.sort { $0.name < $1.name }
        }
        state.rev += 1
        try state.writeGroups()
        state.indexDirty = true
        return (nil, false, true)
    }

    /// Csoport átnevezése a ticketekben is (döntés: 2026-12-06): a címzettek, a felelős és a szöveg / hozzászólások
    /// `@régi` említései az új nevet kapják. A ticket változásnaplója és ideje nem változik (nem a ticket módosítása).
    private func renameGroupInTickets(from previous: String, to name: String) throws {
        state.known = members.union(state.groups.map(\.name))
        for id in Array(state.summaries.keys) {
            var ticket = try state.readTicket(id)
            let before = ticket
            ticket.recipients = ticket.recipients.map { $0 == previous ? name : $0 }
            if ticket.assignee == previous { ticket.assignee = name }
            ticket.text = TrackText.renamingMention(ticket.text, from: previous, to: name)
            for index in ticket.comments.indices {
                ticket.comments[index].text = TrackText.renamingMention(ticket.comments[index].text, from: previous, to: name)
            }
            if ticket != before { try state.writeTicket(ticket) }
        }
    }

    // MARK: Segédek

    private func requireWrite() throws {
        guard rights.write else { throw TrackError.forbidden("A naplóba csak a projekt szerkesztői írhatnak.") }
    }

    /// A ticket a módosításhoz: előbb a többiek (és a lejárt) függő változásai véglegesednek, hogy a napló sorrendje és
    /// a szerzők helyesek maradjanak.
    private func load() throws -> Ticket {
        guard let id = request.id else { throw TrackError.invalid("Hiányzik a ticket azonosítója.") }
        var ticket = try state.readTicket(id)
        let now = self.now, user = self.user
        TrackHistory.settle(&ticket) { name, last in name != user || now.timeIntervalSince(last) > TrackHistory.settleAfter }
        return ticket
    }

    /// A ticket fájlja nem nőhet `TrackLimits.ticketBytes` fölé tartalommal (szöveg, hozzászólás).
    private func checkSize(_ ticket: Ticket) throws {
        guard let size = try? ProjectState.encoder.encode(ticket).count, size > TrackLimits.ticketBytes else { return }
        throw TrackError.tooLarge("A ticket elérte a legnagyobb méretet (1 MB); folytasd egy új ticketben.")
    }

    private func pend(_ ticket: inout Ticket, _ events: [TicketEvent]) {
        ticket.pending = (ticket.pending ?? []) + events
    }

    private func commentIndex(_ ticket: Ticket) throws -> Int {
        guard let id = request.commentID, let index = ticket.comments.firstIndex(where: { $0.id == id }) else { throw TrackError.notFound }
        return index
    }

    private func commit(_ ticket: inout Ticket, notable: Bool) throws {
        state.rev += 1
        ticket.rev = state.rev
        ticket.updated = now
        if notable {
            ticket.activity = state.rev
            ticket.lastActor = user
        }
        try state.writeTicket(ticket)
        if notable { try markSeen(ticket.id) }
    }

    /// A szöveg a vezérlőkarakterek (sortörés és tabulátor csak szövegben marad), az irányváltók (Trojan-Source jellegű
    /// megtévesztés) és a láthatatlan szóközök nélkül. Az emojikhoz kellő formázók (U+200C/D, címkekarakterek) maradnak
    ///.
    static func visible(_ raw: String, newlines: Bool) -> String {
        let removed: [ClosedRange<UInt32>] = [0x061C...0x061C, 0x180E...0x180E, 0x200B...0x200B, 0x200E...0x200F, 0x202A...0x202E,
                                              0x2060...0x2064, 0x2066...0x206F, 0xFEFF...0xFEFF, 0xFFF9...0xFFFB]
        return raw.unicodeScalars.filter { scalar in
            if scalar == "\n" || scalar == "\t" { return newlines }
            if scalar.properties.generalCategory == .control { return false }
            return !removed.contains { $0.contains(scalar.value) }
        }.reduce(into: "") { $0.unicodeScalars.append($1) }
    }

    private func cleanTitle(_ raw: String?) throws -> String {
        let title = Self.visible((raw ?? "").components(separatedBy: .newlines).joined(separator: " "), newlines: false)
            .trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { throw TrackError.invalid("A cím nem lehet üres.") }
        guard title.count <= TrackLimits.title else { throw TrackError.tooLarge("A cím legfeljebb \(TrackLimits.title) karakter lehet.") }
        return title
    }

    private func cleanText(_ raw: String, limit: Int, field: String, allowEmpty: Bool) throws -> String {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let text = Self.visible(normalized, newlines: true).trimmingCharacters(in: .whitespacesAndNewlines)
        guard allowEmpty || !text.isEmpty else { throw TrackError.invalid("\(field) nem lehet üres.") }
        guard text.count <= limit else { throw TrackError.tooLarge("\(field) legfeljebb \(limit) karakter lehet.") }
        return text
    }

    private func cleanDue(_ raw: String?) throws -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let parts = raw.split(separator: "-")
        guard raw.count == 10, parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (2000...2999).contains(year) else { throw TrackError.invalid("Érvénytelen határidő.") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components), calendar.dateComponents([.year, .month, .day], from: date) == components else {
            throw TrackError.invalid("Érvénytelen határidő.")
        }
        return raw
    }

    private func cleanAssignee(_ raw: String?) throws -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard members.contains(raw) else { throw TrackError.invalid("A felelős nem tagja a projektnek: \(raw)") }
        return raw
    }

    private func cleanRecipients(_ raw: [String]) throws -> [String] {
        let groups = Set(state.groups.map(\.name))
        var result: [String] = []
        for name in raw where !result.contains(name) {
            guard members.contains(name) || groups.contains(name) else { throw TrackError.invalid("Ismeretlen címzett: \(name)") }
            result.append(name)
        }
        guard result.count <= TrackLimits.recipients else { throw TrackError.tooLarge("Túl sok címzett.") }
        return result
    }
}
