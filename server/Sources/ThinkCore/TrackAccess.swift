import Foundation
import ThinkTrack
import Vapor

/// A napló (ThinkTrack, docs/THINKTRACK.md) és a munkalap-tároló kapcsolata: a projekt mappája, a kérő jogai és a
/// projektben megszólítható felhasználók.
package struct TrackAccess: Sendable {
    package let project: TrackProject
    package let rights: TrackRights
    /// A projekt tagjai (tulajdonos, szerkesztők) és az adminok: címzettnek, felelősnek, csoporttagnak választhatók.
    package let members: [String]
}

/// Címkézett doboz a projektben (a naplóból a `#címke` erre is mutat).
package struct TaggedBox: Content, Sendable {
    /// A lap útvonala a projekten belül (`""` = a gyökérlap), dekódolva.
    package let sheet: String
    /// A lap címe (URL-útvonal, projekttel).
    package let url: String
    package let title: String
    package let node: String
    package let name: String
}

extension WorksheetStore {
    /// Olvasási jog nélkül hibát dob (mint a munkalapok: 401 / 403 / 423). Írhat: a projekt szerkesztője (vendég nem).
    package func trackAccess(_ project: String, user: User?, unlocks: Set<String> = []) throws -> TrackAccess {
        try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let path = try WorksheetPath([project])
            let ctx = try context(path)
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            try authorize(access, user: user)
            var members = Set(access.editorNames)
            members.formUnion(try readUsers().filter { $0.role == .admin }.map(\.name))
            if let user, user.role != .guest, access.editable { members.insert(user.name) }
            let writer = access.editable && user != nil && user?.role != .guest
            let rights = TrackRights(user: user?.name, read: true, write: writer,
                                     owner: user != nil && user?.name == access.projectRule.owner, admin: user?.role == .admin)
            return TrackAccess(project: TrackProject(key: path.parts[0], directory: ctx.project), rights: rights, members: members.sorted())
        }
    }

    /// A projekt naplójának címzettjei a postafiókhoz (TrackInbox): a tulajdonos, a szerkesztők és az adminok. Jogot nem
    /// kér: a szerver belső értesítéséhez való.
    package func trackAudience(_ project: String) throws -> (project: TrackProject, users: [String]) {
        try lock.withLock {
            let path = try WorksheetPath([project])
            let ctx = try context(path)
            let rule = ctx.rules[ctx.project]!
            var users = Set((rule.editors ?? []) + [rule.owner].compactMap { $0 })
            users.formUnion(try readUsers().filter { $0.role == .admin }.map(\.name))
            return (TrackProject(key: path.parts[0], directory: ctx.project), users.sorted())
        }
    }

    /// A projekt olvasható lapjain a címkét viselő dobozok (lapok sorrendjében).
    package func taggedBoxes(_ project: String, tag: String, user: User?, unlocks: Set<String> = []) throws -> [TaggedBox] {
        guard let tag = TrackText.normalizedTag(tag) else { throw Abort(.badRequest) }
        let root = try WorksheetPath([project])
        let rootSheet = try load(root, user: user, unlocks: unlocks)
        let sheets = [(path: root, worksheet: rootSheet)] + (try list(user: user, childrenOf: root, recursive: true, unlocks: unlocks))
        var result: [TaggedBox] = []
        for (path, sheet) in sheets {
            for node in sheet.nodes where node.tags?.contains(tag) == true {
                result.append(TaggedBox(sheet: path.parts.dropFirst().joined(separator: "/"), url: path.url, title: sheet.title,
                                        node: node.id, name: node.name))
                if result.count >= 500 { return result }
            }
        }
        return result
    }
}
