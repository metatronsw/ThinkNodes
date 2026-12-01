import Foundation

/// Átnevezési napló: a projekt, a mappa és a lap régi címe → az új címe (fizikai nevek, `/`-rel elválasztva), az
/// adatmappa `.renames.json` fájljában. Ha egy cím nem létezik, a szerver ebben keresi (a leghosszabb illeszkedő elejét),
/// és az új címre irányít – így a régi könyvjelzők, a Log `@/lap#doboz` hivatkozásai és a külső linkek átnevezés után is
/// működnek. A láncok (A → B, majd B → C) rögzítéskor összevonódnak (A → C), a visszanevezés (B → A) törli a fölösleges
/// bejegyzést. Csak akkor irányít át, ha a régi cím üres (nem jött létre azóta ugyanilyen nevű új elem), és az új létezik.
extension WorksheetStore {
    /// Legfeljebb ennyi bejegyzés marad (a legrégebbiek esnek ki).
    static let renameLimit = 2000

    private struct RenameEntry: Codable { let from: String; var to: String }

    private var renamesURL: URL { root.appendingPathComponent(".renames.json") }

    private func readRenamesLocked() -> [RenameEntry] {
        guard let data = try? Data(contentsOf: renamesURL) else { return [] }
        return (try? JSONDecoder().decode([RenameEntry].self, from: data)) ?? []
    }

    /// Átnevezés rögzítése (zár alatt hívandó): `from` → `to` (a projekttel kezdődő teljes útvonal).
    func recordRenameLocked(from old: [String], to new: [String]) {
        let from = old.joined(separator: "/"), to = new.joined(separator: "/")
        guard !old.isEmpty, !new.isEmpty, from != to else { return }
        var entries = readRenamesLocked()
        // A régi címre mutató (vagy alatta lévő) korábbi bejegyzések az új címre (lánc összevonása).
        for index in entries.indices where entries[index].to == from || entries[index].to.hasPrefix(from + "/") {
            entries[index].to = to + entries[index].to.dropFirst(from.count)
        }
        // Az új cím nem lehet már átirányított régi cím (visszanevezés), és az önmagára mutató bejegyzés kiesik.
        entries.removeAll { $0.from == to || $0.from == from || $0.from == $0.to }
        entries.append(RenameEntry(from: from, to: to))
        if entries.count > Self.renameLimit { entries.removeFirst(entries.count - Self.renameLimit) }
        try? rejectLink(renamesURL)
        try? JSONEncoder().encode(entries).write(to: renamesURL, options: .atomic)
    }

    /// Nem létező cím új helye az átnevezési napló szerint (a leghosszabb illeszkedő régi cím alapján), ha ott van valami.
    package func renamedAddress(_ raw: [String]) -> [String]? {
        let parts = raw.map(\.precomposedStringWithCanonicalMapping)
        let entries = lock.withLock { readRenamesLocked() }
        guard !entries.isEmpty, !parts.isEmpty else { return nil }
        var best: (length: Int, target: [String])?
        for entry in entries {
            let from = entry.from.split(separator: "/").map(String.init)
            guard from.count <= parts.count, Array(parts.prefix(from.count)) == from, from.count > (best?.length ?? 0) else { continue }
            best = (from.count, entry.to.split(separator: "/").map(String.init) + parts.dropFirst(from.count))
        }
        guard let target = best?.target, target != parts, locate(target) != nil else { return nil }
        return target
    }
}
