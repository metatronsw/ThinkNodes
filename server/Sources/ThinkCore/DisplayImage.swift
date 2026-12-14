import Crypto
import Foundation

/// Megjelenítési képváltozat a szerkesztő vásznához: a progresszív JPEG veszteségmentesen alap (nem progresszív) JPEG-re
/// alakítva. Safari a vászon képeit minden újrafestésnél (nagyítás, a nézet rögzítése) újra kibontja, a progresszív JPEG-et
/// a leglassabban – a Dark lapon (67 kép) a kicsinyítés első lépése ~265 ms volt, alap JPEG-gel ~175 ms, a nézet rögzítése
/// ~167 → ~102 ms (PERF.md „Pásztázás és nagyítás emberi mozdulatokkal”, 2026-12-14). A képpontok bitre azonosak, a metaadat (EXIF-tájolás, színprofil) megmarad;
/// az eredeti fájl érintetlen, letöltéskor és exportnál az megy.
///
/// Külső eszköz: `jpegtran` (libjpeg-turbo; Fedora: libjpeg-turbo-utils, macOS: MacPorts / Homebrew jpeg-turbo). Ha nincs
/// meg, vagy az átalakítás nem sikerül, a hívó az eredeti fájlt adja. A változatok az adatmappa `.display-images` mappájában
/// vannak (mint a `.link-previews`), a fájl útvonalából, méretéből és módosítási idejéből képzett néven: a megváltozott
/// vagy törölt kép változata gazdátlanná válik, és 30 nap használat nélkül törlődik.
package enum DisplayImage {
    static let folderName = ".display-images"
    /// Ennél nagyobb képet nem alakít át (a `jpegtran` a teljes együtthatótömböt a memóriában tartja).
    static let maxPixels = 40_000_000
    static let keep: TimeInterval = 30 * 86_400
    static let pruneEvery: TimeInterval = 6 * 3_600

    static let jpegtran: String? = {
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        return folders.map { $0 + "/jpegtran" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    package static var available: Bool { jpegtran != nil }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var lastPrune = Date.distantPast

    /// A JPEG kódolása a fejlécből (az első SOF-szakaszig olvas): progresszív-e, és hány képpont. `nil`: nem JPEG, vagy
    /// a fejléc nem értelmezhető.
    package static func jpegInfo(_ url: URL) -> (progressive: Bool, pixels: Int)? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        func read(_ count: Int) -> [UInt8]? {
            guard let data = try? handle.read(upToCount: count), data.count == count else { return nil }
            return [UInt8](data)
        }
        guard let start = read(2), start == [0xFF, 0xD8] else { return nil }
        var offset: UInt64 = 2
        for _ in 0..<512 {
            guard let head = read(2), head[0] == 0xFF else { return nil }
            offset += 2
            var marker = head[1]
            // Kitöltő 0xFF bájtok a jelölő előtt.
            while marker == 0xFF { guard let next = read(1) else { return nil }; marker = next[0]; offset += 1 }
            // Önálló jelölők (hossz nélkül).
            if marker == 0x01 || (0xD0...0xD7).contains(marker) { continue }
            // A képadat kezdete vagy a fájl vége SOF nélkül.
            if marker == 0xDA || marker == 0xD9 { return nil }
            guard let size = read(2) else { return nil }
            let length = Int(size[0]) << 8 | Int(size[1])
            guard length >= 2 else { return nil }
            // SOF0–SOF15, kivéve a DHT (C4), JPG (C8) és DAC (CC) jelölőt; a progresszív: SOF2, 6, 10, 14.
            if (0xC0...0xCF).contains(marker), ![0xC4, 0xC8, 0xCC].contains(marker) {
                guard length >= 7, let frame = read(5) else { return nil }
                let height = Int(frame[1]) << 8 | Int(frame[2]), width = Int(frame[3]) << 8 | Int(frame[4])
                return ([0xC2, 0xC6, 0xCA, 0xCE].contains(marker), width * height)
            }
            offset += UInt64(length)
            guard (try? handle.seek(toOffset: offset)) != nil else { return nil }
        }
        return nil
    }

    /// A progresszív JPEG alap JPEG változata (elkészíti, ha még nincs meg). `nil`: a fájl nem progresszív JPEG, túl nagy,
    /// nincs `jpegtran`, vagy az átalakítás nem sikerült – ilyenkor az eredeti fájl megy.
    package static func baseline(of source: URL, root: URL) -> URL? {
        guard let tool = jpegtran else { return nil }
        let manager = FileManager.default
        guard let attributes = try? manager.attributesOfItem(atPath: source.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value, size > 0,
              let modified = attributes[.modificationDate] as? Date,
              let info = jpegInfo(source), info.progressive, info.pixels > 0, info.pixels <= maxPixels else { return nil }
        let identity = source.standardizedFileURL.path + "\n" + String(size) + "\n" + String(modified.timeIntervalSince1970)
        let key = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        let folder = root.appendingPathComponent(folderName, isDirectory: true)
        let target = folder.appendingPathComponent(key + ".jpg")
        if let made = (try? manager.attributesOfItem(atPath: target.path))?[.modificationDate] as? Date {
            // A használat jele: a naponta legfeljebb egyszer frissített módosítási idő (a takarítás ebből dolgozik).
            if Date().timeIntervalSince(made) > 86_400 { try? manager.setAttributes([.modificationDate: Date()], ofItemAtPath: target.path) }
            return target
        }
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let staged = folder.appendingPathComponent(key + "." + UUID().uuidString + ".tmp")
        defer { try? manager.removeItem(at: staged) }
        guard PreviewRaster.run(tool, ["-copy", "all", "-outfile", staged.path, source.path]),
              let result = jpegInfo(staged), !result.progressive, result.pixels == info.pixels else { return nil }
        // Párhuzamos kérésnél a másik már a helyére tehette: az is ugyanaz a tartalom.
        if (try? manager.moveItem(at: staged, to: target)) == nil, !manager.fileExists(atPath: target.path) { return nil }
        prune(folder)
        return target
    }

    /// A 30 napja nem használt változatok és a félbemaradt ideiglenes fájlok törlése; legfeljebb 6 óránként fut.
    static func prune(_ folder: URL, now: Date = Date(), force: Bool = false) {
        let due: Bool = lock.withLock {
            guard force || now.timeIntervalSince(lastPrune) >= pruneEvery else { return false }
            lastPrune = now
            return true
        }
        guard due else { return }
        let manager = FileManager.default
        guard let entries = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for entry in entries {
            guard let made = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { continue }
            let limit = entry.pathExtension == "tmp" ? 3_600 : keep
            if now.timeIntervalSince(made) > limit { try? manager.removeItem(at: entry) }
        }
    }
}

extension WorksheetStore {
    /// A melléklet megjelenítési változata a szerkesztő vásznához (`/api/attachment … &display=1`): progresszív JPEG-nél
    /// az alap JPEG másolat, egyébként `nil` (az eredeti megy).
    package func displayImage(for file: URL) -> URL? {
        guard ["jpg", "jpeg"].contains(file.pathExtension.lowercased()) else { return nil }
        return DisplayImage.baseline(of: file, root: root)
    }
}
