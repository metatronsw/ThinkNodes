import Foundation

/// Rendszerjelzések az adminnak (AdminMessage): kevés szabad lemezterület és sikertelen mentés. Saját zárral (a tároló
/// zárja alatt is hívható: a mentés a tároló zárján belül fut). A mentési hibák a memóriában maradnak (újraindításig vagy
/// az admin nyugtázásáig); a lemezterületet legfeljebb percenként egyszer méri, mert a jelvény minden admin-kérésnél számol.
package final class SystemAlerts: @unchecked Sendable {
    package struct SaveFailure: Sendable, Equatable {
        package var path: String
        package var reason: String
        package var date: Date
        /// Nem mentési hiba, hanem egyéb rendszerjelzés (pl. szinkroneltérés): a jelvény szövege ettől függ.
        package var notice = false
    }
    package struct Disk: Sendable, Equatable {
        package var free: Int64
        package var total: Int64
    }

    /// Ennél kevesebb szabad hely (bájt), vagy a lemez ennél kisebb hányada már jelzés.
    package static let lowDiskBytes: Int64 = 2 * 1024 * 1024 * 1024
    package static let lowDiskFraction = 0.05
    /// Legfeljebb ennyi mentési hiba marad meg (a legutóbbiak).
    static let failureLimit = 20

    private let lock = NSLock()
    private var failures: [SaveFailure] = []
    private var measured: (date: Date, disk: Disk?)?
    private let root: URL

    init(root: URL) { self.root = root }

    package func recordSaveFailure(_ url: URL, _ error: any Error) {
        let relative = url.path.hasPrefix(root.path) ? String(url.path.dropFirst(root.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")) : url.lastPathComponent
        let failure = SaveFailure(path: relative, reason: (error as NSError).localizedDescription, date: Date())
        lock.withLock {
            failures.append(failure)
            if failures.count > Self.failureLimit { failures.removeFirst(failures.count - Self.failureLimit) }
        }
    }

    /// Egyéb rendszerjelzés ugyanebbe a listába (pl. szinkroneltérés): `path` a lap címe.
    package func recordNotice(path: String, reason: String) {
        let failure = SaveFailure(path: path, reason: reason, date: Date(), notice: true)
        lock.withLock {
            failures.append(failure)
            if failures.count > Self.failureLimit { failures.removeFirst(failures.count - Self.failureLimit) }
        }
    }

    package var saveFailures: [SaveFailure] { lock.withLock { failures } }

    package func clearSaveFailures() { lock.withLock { failures.removeAll() } }

    /// Az adatmappa lemeze (percenként frissítve); nil, ha nem mérhető.
    package func disk(now: Date = Date()) -> Disk? {
        if let measured = lock.withLock({ measured }), now.timeIntervalSince(measured.date) < 60 { return measured.disk }
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: root.path)
        let free = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value, total = (attributes?[.systemSize] as? NSNumber)?.int64Value
        let disk = free.flatMap { free in total.map { Disk(free: free, total: $0) } }
        lock.withLock { measured = (now, disk) }
        return disk
    }

    /// Kevés-e a hely: 2 GB alatt, vagy a lemez 5%-a alatt.
    package static func isLow(_ disk: Disk) -> Bool {
        disk.free < lowDiskBytes || (disk.total > 0 && Double(disk.free) / Double(disk.total) < lowDiskFraction)
    }

    package static func describe(_ disk: Disk) -> String {
        let gb = Double(disk.free) / 1_073_741_824
        let percent = disk.total > 0 ? Int((Double(disk.free) / Double(disk.total) * 100).rounded()) : 0
        return String(format: "%.1f GB", gb) + " (\(percent)%)"
    }
}

/// Hibakereséshez és méréshez (`THINKNODES_SAVE_LOG=1`): egy mentés szakaszainak ideje a szerver hibakimenetére
/// (`save: <lap> összesen 12.3 ms | betöltés 0.4 | …`). Kikapcsolva nem mér és nem ír semmit.
package struct SaveTrace {
    package static let enabled = ProcessInfo.processInfo.environment["THINKNODES_SAVE_LOG"] != nil
    private let start = ContinuousClock.now
    private var last = ContinuousClock.now
    private var parts: [String] = []

    package init() {}

    private static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    /// Az előző jel óta eltelt idő a megadott néven.
    package mutating func mark(_ name: String) {
        guard Self.enabled else { return }
        let now = ContinuousClock.now
        parts.append(name + " " + String(format: "%.2f", Self.milliseconds(last.duration(to: now))))
        last = now
    }

    package func report(_ title: String) {
        guard Self.enabled else { return }
        let total = String(format: "%.2f", Self.milliseconds(start.duration(to: .now)))
        FileHandle.standardError.write(Data(("save: " + title + " összesen " + total + " ms | " + parts.joined(separator: " | ") + "\n").utf8))
    }
}
