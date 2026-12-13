import Foundation
import ThinkTrack
import Vapor

/// A napló (ThinkTrack) és a munkalap-tároló kapcsolata: a projekt mappája, a kérő jogai és a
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
        // Csak beállításokat és jogokat olvas: az élő lapokat nem kell előtte kiírni.
        try lock.keepingLive {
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

    /// A projektek Log-csoportjainak neve (a zár alatt hívandó). Új fiók neve nem egyezhet velük, különben a címzés
    /// kétértelmű lenne.
    func trackGroupNamesLocked() -> Set<String> {
        var names = Set<String>()
        let entries = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        for project in entries {
            let file = project.appendingPathComponent(".log/groups.json")
            guard let data = try? Data(contentsOf: file), let groups = try? JSONDecoder().decode([TrackGroup].self, from: data) else { continue }
            names.formUnion(groups.map(\.name))
        }
        return names
    }

    /// A projekt olvasható lapjain a címkét viselő dobozok (lapok sorrendjében). A lapok címkéi gyorsítótárban vannak a
    /// fájl módosítási ideje szerint: csak a változott lap olvasódik be újra; a jog lapról lapra.
    package func taggedBoxes(_ project: String, tag: String, user: User?, unlocks: Set<String> = []) throws -> [TaggedBox] {
        guard let tag = TrackText.normalizedTag(tag) else { throw Abort(.badRequest) }
        let root = try WorksheetPath([project])
        return try lock.withLock {
            let ctx = try context(root)
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            var result: [TaggedBox] = []
            func collect(_ path: WorksheetPath) {
                guard let file = try? worksheetURL(path), let entry = tagIndex.entry(file, read: { try? read($0) }) else { return }
                for (node, name, tags) in entry.nodes where tags.contains(tag) && result.count < 500 {
                    result.append(TaggedBox(sheet: path.parts.dropFirst().joined(separator: "/"), url: path.url, title: entry.title, node: node, name: name))
                }
            }
            // A mappa minden lapja (nem csak a főlap), laponként a saját jogával: a rejtett lap címkéi nem kerülnek ki.
            func collectFolder(_ parts: [String]) {
                for name in sheetNamesLocked(parts) {
                    guard let path = try? namedSheetLocked(parts, name), let sheetContext = try? context(path),
                          accessLocked(sheetContext, user: user, unlocks: unlocks).listed else { continue }
                    collect(path)
                }
            }
            func visit(_ directory: URL, _ parts: [String]) throws {
                let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
                for child in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
                    .sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                    let info = try child.resourceValues(forKeys: keys)
                    guard info.isDirectory == true, info.isSymbolicLink != true,
                          let path = try? WorksheetPath(parts + [child.lastPathComponent]), let childContext = try? context(path) else { continue }
                    let rights = accessLocked(childContext, user: user, unlocks: unlocks)
                    guard rights.listed else { continue }
                    collectFolder(path.parts)
                    if rights.readable { try visit(child, path.parts) }
                }
            }
            collectFolder(root.parts)
            try visit(ctx.directory, root.parts)
            return result
        }
    }
}

/// A lapok címkéi a fájl módosítási ideje szerint (a címkenézet így nem olvassa be minden kérésnél a projekt összes lapját).
final class TagIndex: @unchecked Sendable {
    struct Entry {
        let modified: Date
        let title: String
        let nodes: [(String, String, [String])]
    }
    private let lock = NSLock()
    private var entries: [String: Entry] = [:]

    func entry(_ file: URL, read: (URL) -> Worksheet?) -> Entry? {
        guard let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return nil }
        if let cached = lock.withLock({ entries[file.path] }), cached.modified == modified { return cached }
        guard let sheet = read(file) else { return nil }
        let entry = Entry(modified: modified, title: sheet.title,
                          nodes: sheet.nodes.compactMap { node in node.tags.map { (node.id, node.name, $0) } })
        lock.withLock {
            if entries.count > 20_000 { entries.removeAll() }
            entries[file.path] = entry
        }
        return entry
    }
}

private let tagIndex = TagIndex()
