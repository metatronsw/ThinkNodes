import Foundation

/// A felhasználók utolsó belépése és bejelentkezett ideje (az admin Felhasználók szekciójához): az adatmappa
/// `.logins.json` fájljában, felhasználónként a belépés és az utolsó kérés ideje. Az utolsó kérés ideje memóriában
/// frissül minden kérésnél, a fájlba legfeljebb percenként kerül (és belépéskor, kilépéskor azonnal).
package final class LoginLog: @unchecked Sendable {
    package struct Entry: Codable, Sendable, Equatable {
        /// A belépés ideje (másodperc 1970 óta); nil: a belépés a napló előtti (csak az utolsó kérés ismert).
        package var login: Double?
        /// Az utolsó kérés ideje.
        package var seen: Double
        /// Kijelentkezett (a munkamenet lezárult): a bejelentkezett idő a belépéstől a kilépésig tart.
        package var out: Bool?

        /// A bejelentkezett idő: a belépéstől az utolsó kérésig (másodperc).
        package var duration: Double? { login.map { max(0, seen - $0) } }
    }

    /// Ennyi idő után kerül a fájlba az újabb kérés ideje.
    package static let saveInterval: TimeInterval = 60

    private let file: URL
    private let lock = NSLock()
    private var entries: [String: Entry]
    private var saved: [String: Double] = [:]

    package init(file: URL) {
        self.file = file
        entries = (try? JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: file))) ?? [:]
        saved = entries.mapValues(\.seen)
    }

    package func entry(_ name: String) -> Entry? { lock.withLock { entries[name] } }

    package func signedIn(_ name: String, now: Date = Date()) {
        let time = now.timeIntervalSince1970
        update { $0[name] = Entry(login: time, seen: time, out: nil) }
    }

    package func signedOut(_ name: String, now: Date = Date()) {
        update { entries in
            guard entries[name] != nil else { return }
            entries[name]?.seen = now.timeIntervalSince1970
            entries[name]?.out = true
        }
    }

    /// Egy bejelentkezett kérés: az utolsó kérés ideje (a fájlba percenként).
    package func seen(_ name: String, now: Date = Date()) {
        let time = now.timeIntervalSince1970
        let write = lock.withLock { () -> Bool in
            if entries[name] == nil { entries[name] = Entry(login: nil, seen: time) } else { entries[name]?.seen = time }
            return time - (saved[name] ?? 0) >= Self.saveInterval
        }
        if write { save() }
    }

    package func forget(_ name: String) { update { $0.removeValue(forKey: name) } }

    private func update(_ change: (inout [String: Entry]) -> Void) {
        lock.withLock { change(&entries) }
        save()
    }

    private func save() {
        lock.withLock {
            guard let data = try? JSONEncoder().encode(entries) else { return }
            try? data.write(to: file, options: .atomic)
            saved = entries.mapValues(\.seen)
        }
    }
}
