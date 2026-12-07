import Foundation
import Vapor

/// Előre tömörített statikus fájlok (Public/): a szöveges fájlok (js, css, json, svg, html …) brotli- és gzip-alakja
/// a memóriában, a fájl ideje és mérete szerint. A menet közbeni tömörítés (`responseCompression`) nagy fájlnál
/// kérésenként 7–10 ms volt (PERF.md „Betöltés és szerver”); így egyszer készül, és jobb fokozattal.
///
/// A tömörítés a rendszer `brotli` / `gzip` parancsával megy (nem kell hozzá C-könyvtár a csomagba); ha a `brotli`
/// nincs telepítve, csak gzip készül, ha egyik sem, marad a menet közbeni tömörítés. Indításkor a háttérben előre
/// elkészül (`warm`), a változott fájl a következő kéréskor újra.
final class StaticCompression: @unchecked Sendable {
    enum Encoding: String, CaseIterable { case br, gzip }

    static let compressible: Set<String> = ["js", "mjs", "css", "json", "svg", "html", "txt", "xml", "map", "md", "wasm"]
    static let minimumSize = 1_024

    private struct Entry { let time: Date; let size: Int; var data: [Encoding: Data] }
    private var entries: [String: Entry] = [:]
    private var pending = Set<String>()
    private let lock = NSLock()
    private let tools: [Encoding: String]

    init(tools: [Encoding: String]? = nil) {
        self.tools = tools ?? Self.findTools()
    }

    static func findTools() -> [Encoding: String] {
        let places = ["/usr/bin/", "/bin/", "/usr/local/bin/", "/opt/homebrew/bin/", "/opt/local/bin/"]
        var result: [Encoding: String] = [:]
        for encoding in Encoding.allCases {
            if let found = places.map({ $0 + (encoding == .br ? "brotli" : "gzip") }).first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
                result[encoding] = found
            }
        }
        return result
    }

    /// A kliens által elfogadott legjobb kódolás (`Accept-Encoding`, `q=0` kizár), amihez van eszköz.
    func preferred(_ accept: String) -> Encoding? {
        var offered = Set<String>()
        for part in accept.lowercased().split(separator: ",") {
            let fields = part.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let name = fields.first, !name.isEmpty else { continue }
            let quality = fields.dropFirst().first { $0.hasPrefix("q=") }.flatMap { Double($0.dropFirst(2)) } ?? 1
            if quality > 0 { offered.insert(name) }
        }
        return Encoding.allCases.first { offered.contains($0.rawValue) && tools[$0] != nil }
    }

    /// A fájl kész tömörített alakja. Ha még nincs (vagy a fájl azóta változott), `nil`, és a háttérben elkészül: a kérés
    /// nem vár rá (addig a menet közbeni tömörítés megy).
    func data(_ path: String, encoding: Encoding) -> Data? {
        guard let (time, size) = Self.stamp(path), tools[encoding] != nil else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let entry = entries[path], entry.time == time, entry.size == size, let hit = entry.data[encoding] { return hit }
        if pending.insert(path + "|" + encoding.rawValue).inserted {
            DispatchQueue.global(qos: .utility).async { _ = self.make(path, encoding: encoding) }
        }
        return nil
    }

    /// Elkészíti (és megjegyzi) a fájl tömörített alakját; `nil`: nem érdemes, nincs eszköz vagy hiba.
    @discardableResult
    func make(_ path: String, encoding: Encoding) -> Data? {
        defer { lock.lock(); pending.remove(path + "|" + encoding.rawValue); lock.unlock() }
        guard let (time, size) = Self.stamp(path), let tool = tools[encoding] else { return nil }
        lock.lock()
        if let entry = entries[path], entry.time == time, entry.size == size, let hit = entry.data[encoding] { lock.unlock(); return hit }
        lock.unlock()
        guard let made = Self.compress(path, tool: tool, encoding: encoding), made.count < size else { return nil }
        lock.lock()
        var entry = entries[path].flatMap { $0.time == time && $0.size == size ? $0 : nil } ?? Entry(time: time, size: size, data: [:])
        entry.data[encoding] = made
        entries[path] = entry
        lock.unlock()
        return made
    }

    /// Tömöríthető-e a fájl (kiterjesztés, legalább 1 KB), és ha igen, az ideje és mérete.
    private static func stamp(_ path: String) -> (Date, Int)? {
        guard compressible.contains((path as NSString).pathExtension.lowercased()),
              let info = try? FileManager.default.attributesOfItem(atPath: path),
              let time = info[.modificationDate] as? Date, let size = (info[.size] as? NSNumber)?.intValue,
              size >= minimumSize else { return nil }
        return (time, size)
    }

    /// Minden tömöríthető fájl előre (indításkor, háttérben).
    func warm(_ directory: String) {
        guard let walker = FileManager.default.enumerator(atPath: directory) else { return }
        for case let relative as String in walker where Self.compressible.contains((relative as NSString).pathExtension.lowercased()) {
            for encoding in Encoding.allCases { make(directory + relative, encoding: encoding) }
        }
    }

    private static func compress(_ path: String, tool: String, encoding: Encoding) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = encoding == .br ? ["-c", "-q", "11", "--", path] : ["-c", "-9", "-n", "--", path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 && !data.isEmpty ? data : nil
    }
}
