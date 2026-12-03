import Foundation

/// A .web oldalak megfigyelt külső függőségei: a `../` hivatkozással (a .web mappán kívülről, a projektmappából) kiszolgált
/// fájlok, .web mappánként (docs/web-kepek-plan.md). Az oldal változata (`WorksheetStore.webPageVersion`) ezek méretét és
/// idejét is tartalmazza: a közös kép változásakor a kliens saját előnézete újra készül. A lista a kiszolgáláskor bővül,
/// és megmarad újraindítás után is (`.web-dependencies.json` az adatkönyvtárban).
package final class WebDependencies: @unchecked Sendable {
    static let perPage = 256
    static let pageLimit = 5_000

    package let file: URL
    private let lock = NSLock()
    private var pages: [String: Set<String>] = [:]
    private var flushScheduled = false

    package init(root: URL) {
        file = root.appendingPathComponent(".web-dependencies.json")
        if let data = try? Data(contentsOf: file), let stored = try? JSONDecoder().decode([String: [String]].self, from: data) {
            pages = stored.mapValues { Set($0.prefix(Self.perPage)) }
        }
    }

    /// `page`: a .web mappa útvonala az adatkönyvtárhoz képest; `path`: a kiszolgált fájlé (`projekt/…`).
    package func record(_ page: String, file path: String) {
        lock.withLock {
            guard pages[page]?.contains(path) != true else { return }
            guard (pages[page]?.count ?? 0) < Self.perPage, pages[page] != nil || pages.count < Self.pageLimit else { return }
            pages[page, default: []].insert(path)
            scheduleFlush()
        }
    }

    /// A .web mappa ismert külső fájljai (rendezve).
    package func files(of page: String) -> [String] {
        lock.withLock { pages[page].map { $0.sorted() } ?? [] }
    }

    private func scheduleFlush() {
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { [self] in flush() }
    }

    package func flush() {
        let snapshot: [String: [String]] = lock.withLock {
            flushScheduled = false
            return pages.mapValues { $0.sorted() }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try? encoder.encode(snapshot).write(to: file, options: .atomic)
    }
}
