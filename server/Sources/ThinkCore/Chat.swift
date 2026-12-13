import Foundation
import Vapor

/// Csevegés projektenként. Az üzenetek a projekt mappájában, a `.chat.jsonl` fájlban vannak (soronként egy JSON), így a
/// projekttel együtt mozognak (átnevezés, lomtár). A lapok fájljaitól és verzióitól független, ezért nem ütközik a
/// mentésekkel. Csak bejelentkezett felhasználó olvashatja és írhatja, aki a projektet is láthatja. A projektet a
/// fizikai (mappa)neve azonosítja.
package struct ChatMessage: Content, Sendable, Equatable {
    package let id: String
    package let author: String
    package let time: Date
    package let text: String
    /// Az író színe és avatarja olvasáskor kerül bele (a beállításokból), nem tárolódik.
    package var color: String?
    package var avatar: Int?
    /// Az író Google-profilképének címe (olvasáskor, nem tárolódik; a csevegés csak bejelentkezve olvasható).
    package var photo: String?
    /// Az üzenetet a szerző nevében egy AI írta (MCP-n át); tárolt jelző.
    package var ai: Bool?

    private enum CodingKeys: String, CodingKey { case id, author, time, text, color, avatar, photo, ai }
}

/// Egy üzenet legfeljebb ennyi karakter; a lekérdezés a legutóbbi ennyi üzenetet adja.
package let chatMessageLimit = 2000
package let chatHistoryLimit = 200

extension WorksheetStore {
    private func chatURL(_ project: String) throws -> URL {
        let url = try folder(WorksheetPath([project])).appendingPathComponent(".chat.jsonl")
        try rejectLink(url)
        return url
    }

    /// A projekt olvasási joga (a gyökérmappa főlapján át, ahogy a projekt többi művelete).
    private func authorizeChat(_ project: String, user: User?, unlocks: Set<String>) throws {
        guard user != nil else { throw Abort(.unauthorized, reason: "A csevegéshez jelentkezz be.") }
        try authorize(accessLocked(context(WorksheetPath([project])), user: user, unlocks: unlocks), user: user)
    }

    private func decorated(_ message: ChatMessage, settings: SiteSettings) -> ChatMessage {
        var message = message
        message.color = settings.color(for: message.author)
        message.avatar = settings.preferences?[message.author]?.avatar ?? 1
        message.photo = settings.photoAddress(of: message.author)
        return message
    }

    private func readChat(_ url: URL) throws -> [ChatMessage] {
        guard files.fileExists(atPath: url.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").compactMap {
            try? decoder.decode(ChatMessage.self, from: Data($0.utf8))
        }
    }

    /// Az utolsó `limit` érvényes üzenet, a fájl végéről blokkonként olvasva (CODEX teljesítmény 5): hosszú előzménynél
    /// nem a teljes napló dekódolódik a tároló zárja alatt. Az érvénytelen (pl. félbeírt) sorok kimaradnak.
    func readChatTail(_ url: URL, limit: Int, block: Int = 64 * 1024) throws -> [ChatMessage] {
        guard limit > 0, files.fileExists(atPath: url.path) else { return [] }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var offset = try handle.seekToEnd()
        var carry = Data()          // a következő (korábbi) blokkal még összefűzendő, nem teljes sor eleje
        var found: [ChatMessage] = []  // fordított sorrendben
        while offset > 0 && found.count < limit {
            let size = UInt64(min(UInt64(block), offset))
            offset -= size
            try handle.seek(toOffset: offset)
            var chunk = try handle.read(upToCount: Int(size)) ?? Data()
            chunk.append(carry)
            var lines = chunk.split(separator: 0x0a, omittingEmptySubsequences: false)
            // Az első darab csak akkor teljes sor, ha a fájl elejéig értünk.
            carry = offset > 0 ? Data(lines.removeFirst()) : Data()
            for line in lines.reversed() where !line.isEmpty {
                if let message = try? decoder.decode(ChatMessage.self, from: Data(line)) { found.append(message) }
                if found.count == limit { break }
            }
        }
        return found.reversed()
    }

    /// A legutóbbi `chatHistoryLimit` üzenet, időrendben.
    package func chat(project: String, user: User?, unlocks: Set<String> = []) throws -> [ChatMessage] {
        try lock.withLock {
            try authorizeChat(project, user: user, unlocks: unlocks)
            let settings = try readSettings()
            return try readChatTail(chatURL(project), limit: chatHistoryLimit).map { decorated($0, settings: settings) }
        }
    }

    package func postChat(project: String, text raw: String, user: User?, unlocks: Set<String> = [], ai: Bool = false) throws -> ChatMessage {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Abort(.badRequest, reason: "Üres üzenet.") }
        guard text.count <= chatMessageLimit else { throw Abort(.payloadTooLarge, reason: "Az üzenet legfeljebb \(chatMessageLimit) karakter lehet.") }
        return try lock.withLock {
            try authorizeChat(project, user: user, unlocks: unlocks)
            var message = ChatMessage(id: UUID().uuidString.lowercased(), author: user!.name, time: Date(), text: text)
            if ai { message.ai = true }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            var line = try encoder.encode(message)
            line.append(0x0a)
            let url = try chatURL(project)
            if files.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
            } else {
                try line.write(to: url, options: .atomic)
            }
            try? recordMentions(message, project: project)
            return decorated(message, settings: try readSettings())
        }
    }

    // MARK: Említések gyűjteménye (Fiókom oldal)

    /// Egy olvasatlan említés a megemlített felhasználó gyűjteményében: `<adatmappa>/.mentions/<felhasználó>.json`. Az üzenet
    /// elküldésekor kerül bele (`postChat`), a projekt csevegésének olvasásakor (`markChatRead`) vagy az üzenet törlésekor
    /// kerül ki. A Fiókom oldal csak ezt a kis fájlt olvassa, a csevegéseket nem.
    struct StoredMention: Codable, Sendable {
        let id: String
        let project: String     // a projekt (mappa)neve
        let author: String
        let time: Date
        let text: String
    }

    /// Legfeljebb ennyi olvasatlan említés marad meg felhasználónként (a legrégebbiek esnek ki).
    static let mentionLimit = 500

    private func mentionsURL(_ user: String) -> URL {
        root.appendingPathComponent(".mentions").appendingPathComponent(user + ".json")
    }

    private func storedMentions(_ user: String) -> [StoredMention] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: mentionsURL(user)) else { return [] }
        return (try? decoder.decode([StoredMention].self, from: data)) ?? []
    }

    private func saveMentions(_ mentions: [StoredMention], for user: String) throws {
        let url = mentionsURL(user)
        // A jelvény frissítése a zár elengedése után (a figyelő a tárolót újra olvassa).
        defer {
            if let handler = mentionsChangedHandler.withLock({ $0 }) {
                DispatchQueue.global(qos: .utility).async { handler(user) }
            }
        }
        if mentions.isEmpty {
            if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
            return
        }
        try rejectLink(url.deletingLastPathComponent())
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(Array(mentions.suffix(Self.mentionLimit))).write(to: url, options: .atomic)
    }

    /// A szövegben `@név`-vel megszólított felhasználók (kis- és nagybetűtől függetlenül, a név után nem folytatódó szóval).
    private func mentionedUsers(_ text: String, users: [User]) -> [User] {
        let lower = text.lowercased()
        return users.filter { user in
            let needle = "@" + user.name.lowercased()
            var range = lower.startIndex..<lower.endIndex
            while let found = lower.range(of: needle, range: range) {
                let next = found.upperBound < lower.endIndex ? lower[found.upperBound] : " "
                if !(next.isLetter || next.isNumber || next == "-") { return true }
                range = found.upperBound..<lower.endIndex
            }
            return false
        }
    }

    /// Új üzenet: a megemlített (a projektet olvasni tudó, nem a szerző) felhasználók gyűjteményébe kerül.
    private func recordMentions(_ message: ChatMessage, project: String) throws {
        guard message.text.contains("@"), let ctx = try? context(WorksheetPath([project])) else { return }
        for user in mentionedUsers(message.text, users: try readUsers()) where user.name != message.author {
            guard accessLocked(ctx, user: user, unlocks: []).readable else { continue }
            var mentions = storedMentions(user.name)
            mentions.append(StoredMention(id: message.id, project: project, author: message.author, time: message.time, text: message.text))
            try saveMentions(mentions, for: user.name)
        }
    }

    /// A projekt átnevezése után (zár alatt hívva) a felhasználók említés-gyűjteményében a régi projektnév az újra cserélődik,
    /// így az olvasatlan említések az átnevezett projektnél is látszanak.
    func renameMentionedProject(from old: String, to new: String) {
        let directory = root.appendingPathComponent(".mentions")
        guard old != new, (try? rejectLink(directory)) != nil,
              let names = try? files.contentsOfDirectory(atPath: directory.path) else { return }
        for file in names where file.hasSuffix(".json") {
            let user = String(file.dropLast(5))
            let mentions = storedMentions(user)
            guard mentions.contains(where: { $0.project == old }) else { continue }
            let moved = mentions.map { $0.project == old ? StoredMention(id: $0.id, project: new, author: $0.author, time: $0.time, text: $0.text) : $0 }
            try? saveMentions(moved, for: user)
        }
    }

    /// A projekt csevegése olvasva eddig az időpontig: a felhasználó gyűjteményéből kikerülnek a projekt eddigi említései.
    package func markChatRead(project: String, time: Date, user: User?, unlocks: Set<String> = []) throws {
        try lock.withLock {
            try authorizeChat(project, user: user, unlocks: unlocks)
            guard let name = user?.name, validUserName(name) else { throw Abort(.badRequest) }
            let mentions = storedMentions(name)
            let kept = mentions.filter { !($0.project == project && $0.time <= time) }
            if kept.count != mentions.count { try saveMentions(kept, for: name) }
        }
    }

    /// A projekt csevegésében kapott olvasatlan említések a felhasználó gyűjteményéből (a Fiókom oldalhoz), a legutóbbi
    /// elöl; ha a felhasználó már nem olvashatja a projektet, üres.
    package func unreadMentions(project: String, user: User, unlocks: Set<String> = []) -> [ChatMessage] {
        lock.withLock {
            let mine = storedMentions(user.name).filter { $0.project == project }
            guard !mine.isEmpty, let ctx = try? context(WorksheetPath([project])),
                  accessLocked(ctx, user: user, unlocks: unlocks).readable else { return [] }
            return mine.sorted { $0.time > $1.time }.map { ChatMessage(id: $0.id, author: $0.author, time: $0.time, text: $0.text) }
        }
    }

    /// Az olvasatlan említések száma a felhasználó által ma is olvasható projektekből (a fejléc piros jelvényéhez).
    package func unreadMentionCount(user: User, unlocks: Set<String> = []) -> Int {
        lock.withLock {
            let byProject = Dictionary(grouping: storedMentions(user.name), by: \.project)
            return byProject.reduce(0) { total, entry in
                guard let ctx = try? context(WorksheetPath([entry.key])), accessLocked(ctx, user: user, unlocks: unlocks).readable else { return total }
                return total + entry.value.count
            }
        }
    }

    /// Az említés-gyűjtemény változásának figyelője (a felhasználó neve; háttérszálon hívódik).
    package var mentionsChanged: (@Sendable (String) -> Void)? {
        get { mentionsChangedHandler.withLock { $0 } }
        set { mentionsChangedHandler.withLock { $0 = newValue } }
    }

    /// Üzenet törlése: a szerzője vagy admin törölheti.
    package func deleteChat(project: String, id: String, user: User?, unlocks: Set<String> = []) throws {
        try lock.withLock {
            try authorizeChat(project, user: user, unlocks: unlocks)
            let url = try chatURL(project)
            var messages = try readChat(url)
            guard let index = messages.firstIndex(where: { $0.id == id }) else { throw Abort(.notFound) }
            guard messages[index].author == user?.name || user?.role == .admin else { throw Abort(.forbidden) }
            let removed = messages.remove(at: index)
            // A törölt üzenet említései kikerülnek a megemlítettek gyűjteményéből.
            for user in mentionedUsers(removed.text, users: try readUsers()) {
                let mentions = storedMentions(user.name)
                let kept = mentions.filter { $0.id != removed.id }
                if kept.count != mentions.count { try? saveMentions(kept, for: user.name) }
            }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let body = try messages.map { String(decoding: try encoder.encode($0), as: UTF8.self) + "\n" }.joined()
            try Data(body.utf8).write(to: url, options: .atomic)
        }
    }
}
