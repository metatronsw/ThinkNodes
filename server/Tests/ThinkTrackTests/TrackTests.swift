import Foundation
import Testing
@testable import ThinkTrack

// ThinkTrack (Sources/ThinkTrack): jelölések, műveletek, jogok, olvasottság, számlálók, tárolás és újraépítés.
// Minden teszt saját ideiglenes projektmappát kap; a modul csak a Foundationt használja, a befogadó rendszer nélkül fut.

private func temporaryProject(_ key: String = "proj") throws -> TrackProject {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("thinktrack-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return TrackProject(key: key, directory: directory)
}

private let members = ["anna", "bela", "cili"]
private func writer(_ name: String, owner: Bool = false) -> TrackRights { TrackRights(user: name, read: true, write: true, owner: owner) }
private func reader(_ name: String?) -> TrackRights { TrackRights(user: name, read: true, write: false) }

@discardableResult
private func create(_ store: TrackStore, _ project: TrackProject, _ title: String, by user: String = "anna", text: String = "",
                    kind: TicketKind = .note, recipients: [String] = []) throws -> Ticket {
    try store.perform(project, TrackRequest(action: "create", title: title, text: text, kind: kind, recipients: recipients),
                      rights: writer(user), members: members).ticket!
}

// MARK: - Jelölések

@Test func trackParsesTagsMentionsAndReferences() {
    let parsed = TrackText.parse("Hiba a #Mentés-ben, lásd #12 és #ui_hiba-. @anna és @bela-, de nem a@b.hu vagy lap#x; ## cím")
    #expect(parsed.tags == ["mentés-ben", "ui_hiba"])
    #expect(parsed.refs == [12])
    #expect(parsed.mentions == ["anna", "bela"])
    #expect(TrackText.parse("@anna @zoli", known: ["anna"]).mentions == ["anna"])
    #expect(TrackText.parse("`#kód @anna` #be\n```\n#blokk @bela\n```\n#kint").tags == ["be", "kint"])
    #expect(TrackText.parse("#12abc #1").refs == [1])
    #expect(TrackText.normalizedTag("#Fő") == "fő")
    #expect(TrackText.normalizedTag("1abc") == nil && TrackText.normalizedTag("a b") == nil)
}

@Test func trackParsesWorksheetLinks() {
    let parsed = TrackText.parse("Nézd: @/lap/allap, @/lap#doboz-1. @/Új%20lap@120,-40.5,1.5 és @/ meg @/../titok @/a@1")
    #expect(parsed.links == [
        TrackLink(sheet: "lap/allap"),
        TrackLink(sheet: "lap", node: "doboz-1"),
        TrackLink(sheet: "Új lap", x: 120, y: -40.5, zoom: 1.5),
        TrackLink(sheet: ""),
        TrackLink(sheet: "a"),
    ])
    #expect(TrackText.format(TrackLink(sheet: "Új lap", x: 120, y: -40.5)) == "@/%C3%9Aj%20lap@120,-40.5")
    #expect(TrackText.format(TrackLink(sheet: "a/b", node: "x1")) == "@/a/b#x1")
    let round = TrackLink(sheet: "Új lap/b", x: 1, y: 2, zoom: 3)
    #expect(TrackText.parse(TrackText.format(round)).links == [round])
}

// MARK: - Műveletek és jogok

@Test func trackCreatesUpdatesAndRecordsHistory() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let first = try create(store, project, "Első", text: "#ui hiba @bela, @/lap#n1", kind: .bug)
    let second = try create(store, project, "Második")
    #expect(first.number == 1 && second.number == 2)
    #expect(first.author == "anna" && first.status == .open && first.history.map(\.field) == ["created"])

    let updated = try store.perform(project, TrackRequest(action: "update", id: first.id, status: .done, important: true, due: "2026-12-24",
                                                          assignee: "cili"), rights: writer("bela"), members: members).ticket!
    #expect(updated.status == .done && updated.important && updated.due == "2026-12-24" && updated.assignee == "cili")
    // A napló csak kilépéskor kap bejegyzést (addig függőben).
    #expect(updated.history.map(\.field) == ["created"] && updated.pending?.count == 4)
    let left = try store.perform(project, TrackRequest(action: "leave", id: first.id), rights: writer("bela"), members: members).ticket!
    #expect(left.history.map(\.field) == ["created", "status", "important", "due", "assignee"] && left.pending == nil)
    #expect(updated.lastActor == "bela")

    // A címet és a szöveget csak a szerző (vagy a tulajdonos, admin) módosíthatja.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "update", id: first.id, title: "Más"), rights: writer("bela"), members: members)
    }
    let retitled = try store.perform(project, TrackRequest(action: "update", id: first.id, title: "Új cím"),
                                     rights: writer("cili", owner: true), members: members).ticket!
    #expect(retitled.title == "Új cím")

    let snapshot = try store.snapshot(project, rights: reader("cili"))
    let summary = try #require(snapshot.tickets.first { $0.id == first.id })
    #expect(summary.tags == ["ui"] && summary.mentions == ["bela"] && summary.links == [TrackLink(sheet: "lap", node: "n1")])
    #expect(snapshot.tickets.map(\.number) == [2, 1])
}

@Test func trackRejectsInvalidInput() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    func fails(_ request: TrackRequest, rights: TrackRights = writer("anna")) -> Bool {
        (try? store.perform(project, request, rights: rights, members: members)) == nil
    }
    #expect(fails(TrackRequest(action: "create", title: "  ")))
    #expect(fails(TrackRequest(action: "create", title: String(repeating: "a", count: TrackLimits.title + 1))))
    #expect(fails(TrackRequest(action: "create", title: "x", due: "2026-02-30")))
    #expect(fails(TrackRequest(action: "create", title: "x", assignee: "zoli")))
    #expect(fails(TrackRequest(action: "create", title: "x", recipients: ["zoli"])))
    #expect(fails(TrackRequest(action: "create", title: "x"), rights: reader("anna")))
    #expect(fails(TrackRequest(action: "create", title: "x"), rights: TrackRights(user: nil, read: true, write: true)))
    #expect(fails(TrackRequest(action: "create", title: "x"), rights: TrackRights(user: "anna", read: false, write: true)))
    #expect(fails(TrackRequest(action: "nincs-ilyen")))
    #expect(fails(TrackRequest(action: "update", id: "../../etc", title: "x")))
    // A cím egy sor marad, a vezérlőkarakterek kiesnek.
    let ticket = try create(store, project, "Két\nsor\u{7}")
    #expect(ticket.title == "Két sor")
}

@Test func trackCommentsAndReactions() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Beszélgetés")
    var current = try store.perform(project, TrackRequest(action: "comment", id: ticket.id, comment: "Szerintem @cili tudja"),
                                    rights: writer("bela"), members: members).ticket!
    let comment = try #require(current.comments.first)
    #expect(comment.author == "bela")
    // Más hozzászólását nem lehet szerkeszteni; törölni csak a tulajdonos vagy az admin tudja.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "editComment", id: ticket.id, commentID: comment.id, comment: "x"),
                          rights: writer("anna"), members: members)
    }
    current = try store.perform(project, TrackRequest(action: "editComment", id: ticket.id, commentID: comment.id, comment: "Javítva"),
                                rights: writer("bela"), members: members).ticket!
    #expect(current.comments[0].text == "Javítva" && current.comments[0].edited != nil)

    // Saját ticketre és hozzászólásra nem lehet reagálni.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "react", id: ticket.id, reaction: "like"), rights: writer("anna"), members: members)
    }
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "react", id: ticket.id, commentID: comment.id, reaction: "like"), rights: writer("bela"), members: members)
    }
    current = try store.perform(project, TrackRequest(action: "react", id: ticket.id, reaction: "heart"), rights: writer("cili"), members: members).ticket!
    current = try store.perform(project, TrackRequest(action: "react", id: ticket.id, commentID: comment.id, reaction: "like"),
                                rights: writer("cili"), members: members).ticket!
    #expect(current.reactions == ["heart": ["cili"]] && current.comments[0].reactions == ["like": ["cili"]])
    // Felhasználónként egy reakció: az új felváltja a régit.
    current = try store.perform(project, TrackRequest(action: "react", id: ticket.id, reaction: "question"), rights: writer("cili"), members: members).ticket!
    #expect(current.reactions == ["question": ["cili"]])
    current = try store.perform(project, TrackRequest(action: "react", id: ticket.id, reaction: "heart"), rights: writer("cili"), members: members).ticket!
    #expect(current.reactions == ["heart": ["cili"]] && trackReactions.contains("dislike") && trackReactions.contains("exclaim"))
    current = try store.perform(project, TrackRequest(action: "react", id: ticket.id, reaction: "heart"), rights: writer("cili"), members: members).ticket!
    #expect(current.reactions == nil)
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "react", id: ticket.id, reaction: "nincs"), rights: writer("cili"), members: members)
    }
    // A naplóban összevonva: a ticketre adott és visszavont reakció kimarad, a hozzászólásra adott megmarad.
    current = try store.perform(project, TrackRequest(action: "leave", id: ticket.id), rights: writer("cili"), members: members).ticket!
    let reactionsLogged = current.history.filter { $0.field == "reaction" }
    #expect(reactionsLogged.map { "\($0.user):\($0.from ?? "-")>\($0.to ?? "-"):\($0.target == comment.id)" } == ["cili:->like:true"])
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "deleteComment", id: ticket.id, commentID: comment.id), rights: writer("anna"), members: members)
    }
    current = try store.perform(project, TrackRequest(action: "deleteComment", id: ticket.id, commentID: comment.id),
                                rights: writer("anna", owner: true), members: members).ticket!
    #expect(current.comments.isEmpty)
}

@Test func trackTrashRestoreAndPurge() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Törlendő")
    let base = project.directory.appendingPathComponent(".log")
    // Lomtárba csak a szerző és az admin teheti; más szerkesztő, a tulajdonos sem.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "trash", id: ticket.id), rights: writer("bela"), members: members)
    }
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "trash", id: ticket.id), rights: writer("cili", owner: true), members: members)
    }
    _ = try store.perform(project, TrackRequest(action: "trash", id: ticket.id), rights: writer("anna"), members: members)
    #expect(FileManager.default.fileExists(atPath: base.appendingPathComponent(".trash/\(ticket.id).json").path))
    #expect(!FileManager.default.fileExists(atPath: base.appendingPathComponent("tickets/\(ticket.id).json").path))
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "comment", id: ticket.id, comment: "x"), rights: writer("bela"), members: members)
    }
    // Végleges törlés: csak a tulajdonos / admin, és csak lomtárból.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "purge", id: ticket.id), rights: writer("bela"), members: members)
    }
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "restore", id: ticket.id), rights: writer("bela"), members: members)
    }
    _ = try store.perform(project, TrackRequest(action: "restore", id: ticket.id), rights: TrackRights(user: "root", read: true, write: true, admin: true),
                          members: members)
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "purge", id: ticket.id), rights: writer("anna", owner: true), members: members)
    }
    _ = try store.perform(project, TrackRequest(action: "trash", id: ticket.id), rights: writer("anna"), members: members)
    let before = try store.snapshot(project, rights: reader("cili")).rev
    _ = try store.perform(project, TrackRequest(action: "purge", id: ticket.id), rights: TrackRights(user: "root", read: true, write: true, admin: true),
                          members: members)
    let delta = try store.snapshot(project, rights: reader("cili"), since: before)
    #expect(!delta.full && delta.removed == [ticket.id] && delta.tickets.isEmpty)
    #expect(try store.snapshot(project, rights: reader("cili")).tickets.isEmpty)
}

// MARK: - Olvasottság, számlálók, csoportok

@Test func trackCountsUnseenAndDirect() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let a = try create(store, project, "Mindenkinek")
    let b = try create(store, project, "Belának", recipients: ["bela"])
    _ = try create(store, project, "Említés", text: "@bela nézd meg")
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 3, direct: 2))
    // A saját ticket nem új a szerzőnek.
    #expect(try store.counts(project, rights: reader("anna")) == TrackCounts())
    #expect(try store.counts(project, rights: reader(nil)) == TrackCounts())

    _ = try store.perform(project, TrackRequest(action: "seen", id: b.id), rights: reader("bela"), members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 2, direct: 1))
    _ = try store.perform(project, TrackRequest(action: "seen", id: a.id), rights: reader("bela"), members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 1, direct: 1))
    #expect(try !store.snapshot(project, rights: reader("bela")).unseen.contains(a.id))

    // Új hozzászólás: a látott ticket újra új (a gyorsítótárban lévő számláló különbséggel frissül).
    _ = try store.perform(project, TrackRequest(action: "comment", id: b.id, comment: "Kész?"), rights: writer("anna"), members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 2, direct: 2))
    // A reakció és a rögzítés nem tesz újjá.
    _ = try store.perform(project, TrackRequest(action: "seen", id: b.id), rights: reader("bela"), members: members)
    _ = try store.perform(project, TrackRequest(action: "react", id: b.id, reaction: "like"), rights: writer("cili"), members: members)
    _ = try store.perform(project, TrackRequest(action: "update", id: b.id, pinned: true), rights: writer("anna"), members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 1, direct: 1))

    _ = try store.perform(project, TrackRequest(action: "unread", id: b.id), rights: reader("bela"), members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 2, direct: 2))
    _ = try store.perform(project, TrackRequest(action: "readAll"), rights: reader("bela"), members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts())
    #expect(try store.snapshot(project, rights: reader("bela")).unseen.isEmpty)
}

@Test func trackGroupsAddressTheirMembers() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let owner = writer("anna", owner: true)
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "groupSave", group: TrackGroup(name: "dev", members: ["bela"])),
                          rights: writer("bela"), members: members)
    }
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "groupSave", group: TrackGroup(name: "bela", members: [])), rights: owner, members: members)
    }
    _ = try store.perform(project, TrackRequest(action: "groupSave", group: TrackGroup(name: "dev", members: ["bela", "zoli", "bela"])),
                          rights: owner, members: members)
    #expect(try store.snapshot(project, rights: reader("cili")).groups == [TrackGroup(name: "dev", members: ["bela"])])
    _ = try create(store, project, "Fejlesztőknek", recipients: ["dev"])
    _ = try create(store, project, "Szöveges", text: "@dev figyelem")
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 2, direct: 2))
    #expect(try store.counts(project, rights: reader("cili")) == TrackCounts(unseen: 2, direct: 0))
    // Tagság változása: minden számláló újraszámolódik.
    _ = try store.perform(project, TrackRequest(action: "groupSave", group: TrackGroup(name: "dev", members: ["cili"]), name: "dev"),
                          rights: owner, members: members)
    #expect(try store.counts(project, rights: reader("bela")) == TrackCounts(unseen: 2, direct: 0))
    #expect(try store.counts(project, rights: reader("cili")) == TrackCounts(unseen: 2, direct: 2))
    _ = try store.perform(project, TrackRequest(action: "groupDelete", name: "dev"), rights: owner, members: members)
    #expect(try store.snapshot(project, rights: reader("cili")).groups.isEmpty)
}

// MARK: - Változáslista, keresés, címkék

@Test func trackDeltaSearchAndTags() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let a = try create(store, project, "Mentési hiba", text: "#mentés nem megy")
    let rev = try store.snapshot(project, rights: reader("bela")).rev
    let b = try create(store, project, "Ötlet", text: "Színes #ui")
    _ = try store.perform(project, TrackRequest(action: "comment", id: a.id, comment: "Árvíztűrő tükörfúrógép"), rights: writer("bela"), members: members)
    let delta = try store.snapshot(project, rights: reader("cili"), since: rev)
    #expect(!delta.full && Set(delta.tickets.map(\.id)) == [a.id, b.id])
    #expect(try store.snapshot(project, rights: reader("cili"), since: rev + 1000).full)

    #expect(try store.search(project, query: "arviztuRO", rights: reader("cili")) == [a.id])
    #expect(try store.search(project, query: "#2", rights: reader("cili")) == [b.id])
    #expect(try store.search(project, query: "hiba megy", rights: reader("cili")) == [a.id])
    #expect(try store.search(project, query: "nincs ilyen", rights: reader("cili")).isEmpty)
    #expect(try store.tagged(project, tag: "#UI", rights: reader("cili")).map(\.id) == [b.id])
}

// MARK: - Tárolás

@Test func trackPersistsAndRebuildsTheIndex() throws {
    let project = try temporaryProject()
    let store = TrackStore(flushDelay: 60)
    let a = try create(store, project, "Megmarad", recipients: ["bela"])
    _ = try store.perform(project, TrackRequest(action: "seen", id: a.id), rights: reader("cili"), members: members)
    store.flush()
    let base = project.directory.appendingPathComponent(".log")
    #expect(FileManager.default.fileExists(atPath: base.appendingPathComponent("index.json").path))
    #expect(FileManager.default.fileExists(atPath: base.appendingPathComponent("reads/cili.json").path))

    // Új példány: az indexből és az olvasottságból tölt.
    let reopened = TrackStore(flushDelay: 60)
    #expect(try reopened.snapshot(project, rights: reader("cili")).unseen.isEmpty)
    #expect(try reopened.counts(project, rights: reader("bela")) == TrackCounts(unseen: 1, direct: 1))
    let b = try create(reopened, project, "Index nélkül")
    #expect(b.number == 2)

    // Index nélkül (pl. összeomlás az írás előtt): a ticketfájlokból épül újra, a sorszám folytatódik.
    try FileManager.default.removeItem(at: base.appendingPathComponent("index.json"))
    let rebuilt = TrackStore(flushDelay: 60)
    let snapshot = try rebuilt.snapshot(project, rights: reader("cili"))
    #expect(Set(snapshot.tickets.map(\.id)) == [a.id, b.id])
    #expect(try create(rebuilt, project, "Harmadik").number == 3)

    // Kívülről törölt ticketfájl: az egyeztetés kiveszi.
    rebuilt.flush()
    try FileManager.default.removeItem(at: base.appendingPathComponent("tickets/\(a.id).json"))
    #expect(try TrackStore(flushDelay: 60).snapshot(project, rights: reader("cili")).tickets.count == 2)
}

@Test func trackReloadsWhenTheFolderIsReplaced() throws {
    let project = try temporaryProject()
    let store = TrackStore(flushDelay: 60)
    _ = try create(store, project, "Régi")
    try FileManager.default.removeItem(at: project.directory.appendingPathComponent(".log"))
    #expect(try store.snapshot(project, rights: reader("cili")).tickets.isEmpty)
    #expect(try create(store, project, "Új").number == 1)
}

@Test func trackRejectsSymlinkedFolder() throws {
    let project = try temporaryProject()
    let elsewhere = try temporaryProject()
    try FileManager.default.createSymbolicLink(at: project.directory.appendingPathComponent(".log"), withDestinationURL: elsewhere.directory)
    #expect(throws: TrackError.self) { try TrackStore().snapshot(project, rights: reader("cili")) }
}

@Test func trackNotifiesChanges() throws {
    final class Box: @unchecked Sendable { var changes: [TrackChange] = [] }
    let box = Box()
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    store.onChange = { box.changes.append($0) }
    let ticket = try create(store, project, "Jelzés")
    _ = try store.perform(project, TrackRequest(action: "seen", id: ticket.id), rights: reader("bela"), members: members)
    // Változás nélküli művelet: nincs jelzés.
    _ = try store.perform(project, TrackRequest(action: "update", id: ticket.id, title: "Jelzés"), rights: writer("anna"), members: members)
    #expect(box.changes.map(\.personal) == [nil, "bela"])
    #expect(box.changes.first?.project.key == "proj")
}

// MARK: - Postafiók

@Test func trackInboxKeepsOnlyNonZeroCountsAndPersists() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("thinktrack-inbox-" + UUID().uuidString)
    final class Box: @unchecked Sendable { var changes: [String] = [] }
    let box = Box()
    let inbox = TrackInbox(directory: directory, flushDelay: 60)
    inbox.onChange = { user, project, counts in box.changes.append("\(user):\(project):\(counts.unseen)") }
    #expect(inbox.entries("anna") == nil)
    // Nem létező postafiókot a frissítés nem hoz létre (a teljes felépítés dolga).
    #expect(!inbox.update("anna", project: "a", counts: TrackCounts(unseen: 1, direct: 0)))
    inbox.replace("anna", ["a": TrackCounts(unseen: 2, direct: 1), "b": TrackCounts()])
    #expect(inbox.entries("anna") == ["a": TrackCounts(unseen: 2, direct: 1)])
    #expect(inbox.update("anna", project: "c", counts: TrackCounts(unseen: 1, direct: 1)))
    #expect(!inbox.update("anna", project: "c", counts: TrackCounts(unseen: 1, direct: 1)))
    #expect(inbox.update("anna", project: "a", counts: TrackCounts()))
    #expect(inbox.entries("anna") == ["c": TrackCounts(unseen: 1, direct: 1)])
    #expect(box.changes == ["anna:c:1", "anna:a:0"])
    // Érvénytelen név: nincs fájl, nincs útvonal-trükk.
    inbox.replace("../x", ["a": TrackCounts(unseen: 1, direct: 0)])
    #expect(inbox.entries("../x") == nil)
    inbox.flush()
    let reopened = TrackInbox(directory: directory, flushDelay: 60)
    #expect(reopened.entries("anna") == ["c": TrackCounts(unseen: 1, direct: 1)])
    reopened.remove("anna", project: "c")
    #expect(reopened.entries("anna") == [:])
}

@Test func trackCountsForManyUsers() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    _ = try create(store, project, "Belának", recipients: ["bela"])
    let counts = try store.counts(project, users: ["anna", "bela", "cili", "../x"])
    #expect(counts == ["anna": TrackCounts(), "bela": TrackCounts(unseen: 1, direct: 1), "cili": TrackCounts(unseen: 1, direct: 0)])
}

// MARK: - Jóváhagyás, címkorlát, változásnapló

@Test func trackApprovalNeedsDoneAndTheRightPerson() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Jóváhagyandó", kind: .idea)
    func status(_ value: TicketStatus, by rights: TrackRights) throws -> Ticket {
        try store.perform(project, TrackRequest(action: "update", id: ticket.id, status: value), rights: rights, members: members).ticket!
    }
    // Csak elvégzett ticket hagyható jóvá; minden típusra ugyanez.
    #expect(throws: TrackError.self) { try status(.approved, by: writer("anna")) }
    #expect(try status(.done, by: writer("bela")).status == .done)
    // Jóváhagyni a szerző, a tulajdonos vagy az admin tud; más szerkesztő nem.
    #expect(throws: TrackError.self) { try status(.approved, by: writer("bela")) }
    #expect(try status(.approved, by: writer("cili", owner: true)).status == .approved)
    // Újranyitni bárki írhat. Más felhasználó módosítása előtt az előző függő változásai véglegesednek.
    #expect(try status(.open, by: writer("bela")).status == .open)
    let reopened = try store.perform(project, TrackRequest(action: "leave", id: ticket.id), rights: writer("bela"), members: members).ticket!
    #expect(reopened.history.compactMap { $0.field == "status" ? "\($0.user):\($0.to ?? "")" : nil } == ["bela:done", "cili:approved", "bela:open"])
}

@Test func trackTitlesAreLimitedAndLongOnesCutOnLoad() throws {
    #expect(TrackLimits.title == 128)
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, String(repeating: "a", count: 128))
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "update", id: ticket.id, title: String(repeating: "b", count: 129)),
                          rights: writer("anna"), members: members)
    }
    // Régi, hosszabb cím a fájlban: betöltéskor levágódik.
    store.flush()
    let file = project.directory.appendingPathComponent(".log/tickets/\(ticket.id).json")
    let raw = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: String(repeating: "a", count: 128), with: String(repeating: "c", count: 300))
    try raw.write(to: file, atomically: true, encoding: .utf8)
    try FileManager.default.removeItem(at: project.directory.appendingPathComponent(".log/index.json"))
    let reloaded = TrackStore(flushDelay: 60)
    #expect(try reloaded.ticket(project, id: ticket.id, rights: reader("bela")).title == String(repeating: "c", count: 128))
    #expect(try reloaded.snapshot(project, rights: reader("bela")).tickets.first?.title.count == 128)
}

@Test func trackHistoryRecordsEveryChangeAndIsNeverTrimmed() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Napló")
    var current = try store.perform(project, TrackRequest(action: "comment", id: ticket.id, comment: "Első"), rights: writer("bela"), members: members).ticket!
    let comment = current.comments[0].id
    current = try store.perform(project, TrackRequest(action: "editComment", id: ticket.id, commentID: comment, comment: "Javítva"),
                                rights: writer("bela"), members: members).ticket!
    current = try store.perform(project, TrackRequest(action: "deleteComment", id: ticket.id, commentID: comment),
                                rights: writer("anna", owner: true), members: members).ticket!
    current = try store.perform(project, TrackRequest(action: "leave", id: ticket.id), rights: writer("anna"), members: members).ticket!
    // Béla írása és szerkesztése egy bejegyzés (Anna módosítása előtt véglegesedett), utána Anna törlése.
    #expect(current.history.map(\.field) == ["created", "comment", "commentDeleted"])
    #expect(current.history.last?.user == "anna" && current.history.last?.from == "bela")
    // Sok változás után sem rövidül (felváltva két felhasználó, így mindegyik végleges).
    // (150 lépés: a napló minden lépéssel nő; 510 lépéssel a teszt ~8 mp volt.)
    for index in 0..<150 {
        current = try store.perform(project, TrackRequest(action: "update", id: ticket.id, pinned: index % 2 == 0),
                                    rights: writer(index % 2 == 0 ? "anna" : "bela"), members: members).ticket!
    }
    current = try store.perform(project, TrackRequest(action: "leave", id: ticket.id), rights: writer("bela"), members: members).ticket!
    #expect(current.history.count == 153 && current.history.first?.field == "created")
}

@Test func trackOldReadStateWithHiddenStillLoads() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Régi elrejtett")
    let reads = project.directory.appendingPathComponent(".log/reads")
    try FileManager.default.createDirectory(at: reads, withIntermediateDirectories: true)
    try #"{"watermark":0,"seen":{},"unread":[],"hidden":["\#(ticket.id)"]}"#.write(to: reads.appendingPathComponent("bela.json"), atomically: true, encoding: .utf8)
    // Az elrejtés megszűnt: a korábban elrejtett ticket is számít és látszik.
    #expect(try TrackStore(flushDelay: 60).counts(project, rights: reader("bela")) == TrackCounts(unseen: 1, direct: 0))
}

@Test func trackHistoryCollapsesUntilTheUserLeaves() throws {
    final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1_800_000_000) }
    let clock = Clock()
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    store.now = { clock.now }
    let ticket = try create(store, project, "Összevonás")
    func act(_ request: TrackRequest, _ user: String = "bela") throws -> Ticket {
        try store.perform(project, request, rights: writer(user), members: members).ticket!
    }
    // Ugyanaz a mező többször: egy bejegyzés a kezdeti és a végső értékkel; ami visszaállt, kimarad.
    _ = try act(TrackRequest(action: "update", id: ticket.id, status: .done))
    _ = try act(TrackRequest(action: "update", id: ticket.id, status: .inactive, important: true))
    _ = try act(TrackRequest(action: "update", id: ticket.id, important: false))
    let written = try act(TrackRequest(action: "comment", id: ticket.id, comment: "Ideiglenes"))
    _ = try act(TrackRequest(action: "deleteComment", id: ticket.id, commentID: written.comments[0].id))
    // Amíg a felhasználó a ticketen van, más nem látja a naplóban.
    #expect(try store.ticket(project, id: ticket.id, rights: reader("cili")).history.count == 1)
    // Más módosítása (a szerző lomtárba teszi, majd visszaállítja) előtt Béla függő változásai véglegesednek.
    _ = try act(TrackRequest(action: "trash", id: ticket.id), "anna")
    _ = try act(TrackRequest(action: "restore", id: ticket.id), "anna")
    #expect(try store.ticket(project, id: ticket.id, rights: reader("cili")).history.count == 2)
    var left = try act(TrackRequest(action: "leave", id: ticket.id))
    #expect(left.history.dropFirst().map { "\($0.field):\($0.from ?? "-")>\($0.to ?? "-")" } == ["status:open>inactive"])
    // Üres kilépés: nincs változás.
    #expect(try store.perform(project, TrackRequest(action: "leave", id: ticket.id), rights: writer("bela"), members: members).ticket?.rev == left.rev)
    // Kilépés nélkül 10 perc után magától végleges (olvasáskor látszik, a következő íráskor a fájlba kerül).
    _ = try act(TrackRequest(action: "update", id: ticket.id, pinned: true))
    #expect(try store.ticket(project, id: ticket.id, rights: reader("cili")).history.count == 2)
    clock.now += TrackHistory.settleAfter + 1
    #expect(try store.ticket(project, id: ticket.id, rights: reader("cili")).history.last?.field == "pinned")
    left = try act(TrackRequest(action: "update", id: ticket.id, due: "2027-01-01"), "cili")
    #expect(left.history.last?.field == "pinned" && left.pending?.map(\.user) == ["cili"])
}

@Test func trackReopenedTicketsAreMarked() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Újranyitható")
    func summary() throws -> TicketSummary { try #require(store.snapshot(project, rights: reader("cili")).tickets.first { $0.id == ticket.id }) }
    #expect(try summary().reopened == nil)
    _ = try store.perform(project, TrackRequest(action: "update", id: ticket.id, status: .done), rights: writer("bela"), members: members)
    #expect(try summary().reopened == nil)
    _ = try store.perform(project, TrackRequest(action: "update", id: ticket.id, status: .open), rights: writer("bela"), members: members)
    #expect(try summary().reopened == true)
}

// MARK: - Biztonság

@Test func trackStripsInvisibleAndControlCharacters() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    // Irányváltó (U+202E), nulla szélességű (U+200B) és vezérlőkarakter: a címből és a szövegből kiesik; a sortörés marad.
    let ticket = try store.perform(project, TrackRequest(action: "create", title: "Számla\u{202E}fdp.exe\u{200B}", text: "első\u{0007}\nmásodik\u{202E}"),
                                   rights: writer("anna"), members: members).ticket!
    #expect(ticket.title == "Számlafdp.exe" && ticket.text == "első\nmásodik")
    // Üres címet a láthatatlan karakter sem pótol.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "create", title: "\u{200B}\u{202E} "), rights: writer("anna"), members: members)
    }
}

@Test func trackRejectsUnsafeNamesAndForeignFiles() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Valódi")
    // Érvénytelen felhasználónév nem lehet olvasottság-fájl neve.
    #expect(throws: TrackError.self) {
        try store.perform(project, TrackRequest(action: "seen", id: ticket.id), rights: TrackRights(user: "../../x", read: true, write: false), members: members)
    }
    #expect(throws: TrackError.self) { try store.ticket(project, id: "../tickets/\(ticket.id)", rights: reader("bela")) }
    // A tickets mappába tett hivatkozás (symlink) és nem JSON fájl nem töltődik be.
    store.flush()
    let tickets = project.directory.appendingPathComponent(".log/tickets")
    let outside = FileManager.default.temporaryDirectory.appendingPathComponent("thinktrack-kint-\(UUID()).json")
    try Data(contentsOf: tickets.appendingPathComponent("\(ticket.id).json")).write(to: outside)
    try FileManager.default.createSymbolicLink(at: tickets.appendingPathComponent("abcdef.json"), withDestinationURL: outside)
    try Data("{}".utf8).write(to: tickets.appendingPathComponent("readme.txt"))
    try FileManager.default.removeItem(at: project.directory.appendingPathComponent(".log/index.json"))
    #expect(try TrackStore(flushDelay: 60).snapshot(project, rights: reader("bela")).tickets.map(\.id) == [ticket.id])
}

// MARK: - Biztonsági javítások

@Test func trackRateLimiterAllowsBurstThenRate() {
    let limiter = TrackRateLimiter(perMinute: 30, burst: 10)
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    #expect((0..<10).allSatisfy { _ in limiter.allow("anna", now: start) })
    #expect(!limiter.allow("anna", now: start))
    // Más felhasználó vödre független.
    #expect(limiter.allow("bela", now: start))
    // 2 másodperc alatt egy új egység (30 / perc).
    #expect(limiter.allow("anna", now: start + 2))
    #expect(!limiter.allow("anna", now: start + 2.5))
}

@Test func trackTicketSizeIsLimited() throws {
    // Kis korláttal (a valódi 1 MB-ig tölteni ~9 mp volt): a szabály ugyanaz.
    let limit = 60_000
    let store = TrackStore(flushDelay: 60, ticketBytes: limit), project = try temporaryProject()
    let ticket = try create(store, project, "Nagy")
    let chunk = String(repeating: "a", count: TrackLimits.comment)
    var rejected = false
    for _ in 0..<(limit / TrackLimits.comment + 2) {
        do { _ = try store.perform(project, TrackRequest(action: "comment", id: ticket.id, comment: chunk), rights: writer("bela"), members: members) }
        catch TrackError.tooLarge { rejected = true; break }
    }
    #expect(rejected)
    // A korlát fölött is véglegesíthető a napló (kilépés).
    _ = try store.perform(project, TrackRequest(action: "leave", id: ticket.id), rights: writer("bela"), members: members)
}

@Test func trackRejectsSymlinkedSubfolders() throws {
    let project = try temporaryProject(), elsewhere = try temporaryProject()
    try FileManager.default.createDirectory(at: project.directory.appendingPathComponent(".log"), withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: project.directory.appendingPathComponent(".log/tickets"), withDestinationURL: elsewhere.directory)
    #expect(throws: TrackError.self) { try TrackStore().snapshot(project, rights: reader("cili")) }
    // A postafiók mappája sem lehet hivatkozás.
    let inboxLink = elsewhere.directory.appendingPathComponent("inbox-link")
    try FileManager.default.createSymbolicLink(at: inboxLink, withDestinationURL: project.directory)
    let inbox = TrackInbox(directory: inboxLink, flushDelay: 60)
    #expect(inbox.entries("anna") == nil)
}

@Test func trackMentionsCountOnlyKnownNames() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Említés", text: "@bela és @zoli figyelem")
    let summary = try #require(store.snapshot(project, rights: reader("cili")).tickets.first { $0.id == ticket.id })
    #expect(summary.mentions == ["bela"])
}

@Test func trackKeepsEmojiSequences() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let family = "👨\u{200D}👩\u{200D}👧", flag = "🏳️\u{200D}🌈"
    let ticket = try create(store, project, "Csapat " + family, text: "Zászló: " + flag)
    #expect(ticket.title == "Csapat " + family && ticket.text == "Zászló: " + flag)
}

@Test func trackSendsOnlyOwnPendingChanges() throws {
    let store = TrackStore(flushDelay: 60), project = try temporaryProject()
    let ticket = try create(store, project, "Függő")
    _ = try store.perform(project, TrackRequest(action: "update", id: ticket.id, pinned: true), rights: writer("bela"), members: members)
    #expect(try store.ticket(project, id: ticket.id, rights: reader("cili")).pending == nil)
    #expect(try store.ticket(project, id: ticket.id, rights: reader("bela")).pending?.map(\.field) == ["pinned"])
}

/// A lista kivonata markdown-jelek nélküli sima szöveg (TrackText.plainText): létrehozáskor és szerkesztéskor egyszer
/// készül, a lista rajzolásakor nem.
@Test func excerptIsPlainTextWithoutMarkdown() throws {
    let source = """
        # Cím ##

        | A | B |
        |---|--:|
        | 1 | ~~2~~ |

        - [x] kész
        - [ ] *nyitott* elem
        1. **félkövér** és `kód`
        > idézet [linkkel](https://example.com) és ![kép](k.png) <b>HTML</b>

        ```swift
        let a = 1
        ```
        ---
        [r]: https://example.com
        Lábjegyzet[^1], a 2. pont és a - b \\*védett\\*
        """
    #expect(TrackText.plainText(source) == "Cím A B 1 2 kész nyitott elem félkövér és kód idézet linkkel és kép HTML let a = 1 Lábjegyzet, a 2. pont és a - b *védett*")
    #expect(TrackText.plainText("") == "")
}

// MARK: - Hivatkozások átírása átnevezéskor (2026-12-07)

@Test func trackRenamesSheetLinks() throws {
    // Lap: csak a pontos útvonal; a doboz és a pont része marad, mondatvégi írásjel kívül marad; kódban nem.
    #expect(TrackText.renamingLink("lásd @/mappa/lap#doboz-1, @/mappa/lap. és @/mappa/lap@10,-5,2", from: "mappa/lap", to: "mappa/uj")
            == "lásd @/mappa/uj#doboz-1, @/mappa/uj. és @/mappa/uj@10,-5,2")
    #expect(TrackText.renamingLink("@/mappa/lapka @/mappa/lap/x a@/mappa/lap `@/mappa/lap`", from: "mappa/lap", to: "mappa/uj")
            == "@/mappa/lapka @/mappa/uj/x a@/mappa/lap `@/mappa/lap`")
    // Mappa: a mappa (főlapja) és a benne lévők; ékezetes név kódolva.
    #expect(TrackText.renamingLink("@/mappa @/mappa/al/lap#d @/mappak", from: "mappa", to: "új mappa")
            == "@/%C3%BAj%20mappa @/%C3%BAj%20mappa/al/lap#d @/mappak")
    #expect(TrackText.renamingLink("@/a%20b/lap", from: "a b", to: "c") == "@/c/lap")

    let store = TrackStore(flushDelay: 0), project = try temporaryProject()
    let first = try create(store, project, "Egy", text: "@/mappa/lap#x")
    let second = try create(store, project, "Kettő", text: "nincs hivatkozás")
    _ = try store.perform(project, TrackRequest(action: "comment", id: second.id, comment: "lásd @/mappa/lap"), rights: writer("bela"), members: members)
    let before = try store.snapshot(project, rights: writer("anna")).rev
    #expect(try store.renameLinks(project, from: "mappa/lap", to: "mappa/uj"))
    #expect(try store.ticket(project, id: first.id, rights: writer("anna")).text == "@/mappa/uj#x")
    #expect(try store.ticket(project, id: second.id, rights: writer("anna")).comments.last?.text == "lásd @/mappa/uj")
    // A nyitott naplók a változott ticketeket kapják (új revízió); olvasatlanná nem teszi őket.
    let delta = try store.snapshot(project, rights: writer("anna"), since: before)
    #expect(Set(delta.tickets.map(\.id)) == [first.id, second.id] && !delta.unseen.contains(first.id))
    #expect(try !store.renameLinks(project, from: "mappa/lap", to: "mappa/uj"))
}
