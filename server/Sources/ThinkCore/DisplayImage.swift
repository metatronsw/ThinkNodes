import Crypto
import Foundation

/// Megjelenítési képváltozatok a vászonhoz (terv: docs/kepvaltozatok-plan.md, 2026-12-14). Safari a vászon képeit minden
/// újrafestésnél (nagyítás, a nézet rögzítése) újra kibontja, és ennek ideje a fájl képpontszámával arányos, nem a
/// képernyőn látható méretével (PERF.md „Pásztázás és nagyítás emberi mozdulatokkal”). Ezért minden raszterképhez
/// készül hét kisebb méretszint (64 … 4096 képpont a hosszabbik oldal, kétszeres lépéssel, csak az eredetinél kisebbek),
/// és a progresszív JPEG-hez a veszteségmentes alap JPEG változat (`full.jpg`). A szerkesztő a doboz képernyőn látható
/// mérete szerint kéri a szintet (`/api/attachment … &display=<képpont>`).
///
/// - Formátum: alap (nem progresszív) JPEG, minőség a méret szerint (64–256: 70, 512–1024: 80, 2048–4096: 85), metaadat
///   nélkül; átlátszó képnél PNG. Animált GIF és SVG: nincs változat.
/// - Eszköz: libvips (`vipsthumbnail`, `vipsheader`; Fedora: vips-tools), ha nincs, macOS-en a beépített `sips`; a
///   `full.jpg`-hez `jpegtran` (libjpeg-turbo). Eszköz nélkül nincs változat, az eredeti megy.
/// - A kérés soha nem vár: ha a kép még nincs előkészítve, az eredeti megy, és az előkészítés háttérsorba áll (egyszerre
///   egy kép).
/// - Tárolás: az adatmappa `.display-images/<a tartalom SHA-256-ja>/` mappája (`64.jpg` … `4096.jpg`, `full.jpg`,
///   `info.json`); az átnevezett, áthelyezett, másolt kép ugyanazt kapja. 30 nap használat nélkül a mappa törlődik.
/// - Az eredeti fájl érintetlen: letöltéskor, exportnál, az AI-nak és a vágólapra az megy.
package enum DisplayImage {
    static let folderName = ".display-images"
    package static let levels = [64, 128, 256, 512, 1024, 2048, 4096]
    /// A szintek JPEG-minősége: a kis képen a tömörítés hibája nem látszik (kicsinyítve jelenik meg).
    package static func quality(for level: Int) -> Int { level <= 256 ? 70 : level <= 1024 ? 80 : 85 }
    /// A változatot kapó kiterjesztések (az animált GIF és az SVG nem).
    package static let sourceTypes: Set<String> = ["jpg", "jpeg", "png", "webp", "heic", "heif", "tif", "tiff", "bmp"]
    /// A `jpegtran` a teljes együtthatótömböt a memóriában tartja: ennél nagyobb képből nem készül `full.jpg`.
    static let maxPixels = 40_000_000
    /// Ennél nagyobb képből nem készül szint (a kicsinyítő memóriája és ideje).
    static let maxScalePixels = 200_000_000
    static let keep: TimeInterval = 30 * 86_400
    static let pruneEvery: TimeInterval = 6 * 3_600

    private static func tool(_ name: String) -> String? {
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        return folders.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    static let jpegtran = tool("jpegtran")
    static let vipsThumbnail = tool("vipsthumbnail"), vipsHeader = tool("vipsheader")
    static let sips: String? = FileManager.default.isExecutableFile(atPath: "/usr/bin/sips") ? "/usr/bin/sips" : nil

    /// A kicsinyítő eszköz neve (`info.json` is ezt őrzi): "vips", "sips" vagy "none".
    package static var scaler: String { vipsThumbnail != nil && vipsHeader != nil ? "vips" : sips != nil ? "sips" : "none" }
    /// Van-e eszköz a `full.jpg`-hez (progresszív → alap JPEG).
    package static var available: Bool { jpegtran != nil }

    /// Egy kép előkészítésének eredménye (`info.json`).
    package struct Info: Codable, Equatable, Sendable {
        package var width: Int
        package var height: Int
        package var alpha: Bool
        /// A kész szintek (növekvő).
        package var levels: [Int]
        /// A szintek kiterjesztése: "jpg" vagy (átlátszó képnél) "png".
        package var ext: String
        /// Van-e `full.jpg` (a progresszív JPEG alap változata).
        package var full: Bool
        package var scaler: String
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var lastPrune = Date.distantPast
    nonisolated(unsafe) private static var keys: [String: String] = [:]
    nonisolated(unsafe) private static var pending = Set<String>()
    private static let worker = DispatchQueue(label: "thinknodes.display-images", qos: .utility)

    // MARK: - Fejlécek

    /// A JPEG kódolása a fejlécből (az első SOF-szakaszig olvas): progresszív-e, és hány képpont. `nil`: nem JPEG, vagy
    /// a fejléc nem értelmezhető.
    package static func jpegInfo(_ url: URL) -> (progressive: Bool, pixels: Int)? {
        jpegFrame(url).map { ($0.progressive, $0.width * $0.height) }
    }

    static func jpegFrame(_ url: URL) -> (progressive: Bool, width: Int, height: Int)? {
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
                return ([0xC2, 0xC6, 0xCA, 0xCE].contains(marker), width, height)
            }
            offset += UInt64(length)
            guard (try? handle.seek(toOffset: offset)) != nil else { return nil }
        }
        return nil
    }

    /// A PNG mérete és átlátszósága (IHDR színtípus 4 / 6, vagy tRNS-szakasz az IDAT előtt).
    static func pngHeader(_ url: URL) -> (width: Int, height: Int, alpha: Bool)? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 33), head.count == 33 else { return nil }
        let bytes = [UInt8](head)
        guard bytes.prefix(8).elementsEqual([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
              String(decoding: bytes[12..<16], as: UTF8.self) == "IHDR" else { return nil }
        let number = { (at: Int) in Int(bytes[at]) << 24 | Int(bytes[at + 1]) << 16 | Int(bytes[at + 2]) << 8 | Int(bytes[at + 3]) }
        let width = number(16), height = number(20), color = bytes[25]
        if color == 4 || color == 6 { return (width, height, true) }
        // A tRNS-szakasz (átlátszó szín vagy palettabejegyzés) az IDAT előtt áll.
        var offset: UInt64 = 33
        for _ in 0..<64 {
            guard (try? handle.seek(toOffset: offset)) != nil, let chunk = try? handle.read(upToCount: 8), chunk.count == 8 else { break }
            let c = [UInt8](chunk)
            let length = UInt64(c[0]) << 24 | UInt64(c[1]) << 16 | UInt64(c[2]) << 8 | UInt64(c[3])
            let type = String(decoding: c[4..<8], as: UTF8.self)
            if type == "tRNS" { return (width, height, true) }
            if type == "IDAT" || type == "IEND" { break }
            offset += 12 + length
        }
        return (width, height, false)
    }

    /// Egy külső program szöveges kimenete.
    static func capture(_ program: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// A kép mérete és átlátszósága: JPEG és PNG a fejlécből, minden más a kicsinyítő eszközzel.
    package static func header(_ url: URL) -> (width: Int, height: Int, alpha: Bool)? {
        let ext = url.pathExtension.lowercased()
        if ext == "jpg" || ext == "jpeg" { return jpegFrame(url).map { ($0.width, $0.height, false) } }
        if ext == "png", let png = pngHeader(url) { return png }
        if let vipsHeader {
            let value = { (field: String) in capture(vipsHeader, ["-f", field, url.path]).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } }
            guard let width = value("width"), let height = value("height"), let bands = value("bands") else { return nil }
            // Szürke + alfa (2) vagy RGB + alfa (4) sáv.
            return (width, height, bands == 2 || bands == 4)
        }
        if let sips, let text = capture(sips, ["-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", url.path]) {
            func field(_ name: String) -> String? {
                text.split(separator: "\n").first { $0.contains(name + ":") }
                    .map { $0.split(separator: ":", maxSplits: 1)[1].trimmingCharacters(in: .whitespaces) }
            }
            guard let width = field("pixelWidth").flatMap({ Int($0) }), let height = field("pixelHeight").flatMap({ Int($0) }) else { return nil }
            return (width, height, field("hasAlpha") == "yes")
        }
        return nil
    }

    // MARK: - Tárolás

    /// A tartalom SHA-256-ja (a fájl útja, mérete és módosítási ideje szerint a memóriában megjegyezve).
    static func contentKey(_ source: URL) -> String? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: source.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value, size > 0,
              let modified = attributes[.modificationDate] as? Date else { return nil }
        let identity = source.standardizedFileURL.path + "\n" + String(size) + "\n" + String(modified.timeIntervalSince1970)
        if let known = lock.withLock({ keys[identity] }) { return known }
        guard let handle = try? FileHandle(forReadingFrom: source) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        let key = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        lock.withLock { if keys.count > 50_000 { keys.removeAll() }; keys[identity] = key }
        return key
    }

    static func handles(_ source: URL) -> Bool { sourceTypes.contains(source.pathExtension.lowercased()) }

    /// A kép kész előkészítése (`nil`: még nincs, vagy az eszközök azóta bővültek – újra kell). A használat jele: az
    /// `info.json` naponta legfeljebb egyszer frissített módosítási ideje (a takarítás ebből dolgozik).
    package static func ready(_ source: URL, root: URL) -> (folder: URL, info: Info)? {
        guard handles(source), let key = contentKey(source) else { return nil }
        let folder = root.appendingPathComponent(folderName, isDirectory: true).appendingPathComponent(key, isDirectory: true)
        let record = folder.appendingPathComponent("info.json")
        guard let data = try? Data(contentsOf: record), let info = try? JSONDecoder().decode(Info.self, from: data) else { return nil }
        if info.scaler == "none", scaler != "none" { return nil }
        let manager = FileManager.default
        if let made = (try? manager.attributesOfItem(atPath: record.path))?[.modificationDate] as? Date, Date().timeIntervalSince(made) > 86_400 {
            try? manager.setAttributes([.modificationDate: Date()], ofItemAtPath: record.path)
        }
        return (folder, info)
    }

    /// A kért méretű változat: a legkisebb kész szint, amely legalább `wanted` képpont (a hosszabbik oldal); ha nincs
    /// ilyen, vagy `wanted == nil` (teljes méret), a `full.jpg`; `nil`: az eredeti megy.
    package static func pick(_ info: Info, folder: URL, wanted: Int?) -> URL? {
        if let wanted, let level = info.levels.sorted().first(where: { $0 >= wanted }) {
            return folder.appendingPathComponent("\(level).\(info.ext)")
        }
        return info.full ? folder.appendingPathComponent("full.jpg") : nil
    }

    /// A kép hosszabbik oldala képpontban, ha egy `width` × `height` képpontos dobozt tölt ki (a kilógó része levágva,
    /// mint a képdobozban): ekkora szint kell a dobozhoz. 0, ha a kép mérete nem ismert.
    static func wanted(_ info: Info, width: Double, height: Double) -> Int {
        guard info.width > 0, info.height > 0, width.isFinite, height.isFinite else { return 0 }
        let cover = max(width / Double(info.width), height / Double(info.height))
        return Int(min(1_000_000, max(0, Double(max(info.width, info.height)) * cover)).rounded(.up))
    }

    /// Egy kép előkészítése (szinkron; a kérések a háttérsoron át hívják): a szintek, a `full.jpg` és az `info.json`.
    @discardableResult
    package static func prepare(_ source: URL, root: URL) -> Info? {
        guard handles(source), let key = contentKey(source) else { return nil }
        if let done = ready(source, root: root) { return done.info }
        let manager = FileManager.default
        let base = root.appendingPathComponent(folderName, isDirectory: true)
        let folder = base.appendingPathComponent(key, isDirectory: true)
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let tool = scaler
        guard let size = header(source), size.width > 0, size.height > 0 else {
            // Értelmezhetetlen kép: üres előkészítés (nem próbálja újra, amíg az eszközök nem bővülnek).
            write(Info(width: 0, height: 0, alpha: false, levels: [], ext: "jpg", full: false, scaler: tool), to: folder)
            return nil
        }
        let ext = size.alpha ? "png" : "jpg"
        let longest = max(size.width, size.height)
        var made: [Int] = []
        if tool != "none", size.width * size.height <= maxScalePixels {
            for level in levels where level < longest {
                if scale(source, to: folder.appendingPathComponent("\(level).\(ext)"), level: level, png: size.alpha, tool: tool) { made.append(level) }
            }
        }
        var full = false
        let type = source.pathExtension.lowercased()
        if type == "jpg" || type == "jpeg", let jpegtran, let frame = jpegFrame(source), frame.progressive,
           frame.width * frame.height <= maxPixels {
            full = transcode(source, to: folder.appendingPathComponent("full.jpg"), tool: jpegtran, pixels: frame.width * frame.height)
        }
        let info = Info(width: size.width, height: size.height, alpha: size.alpha, levels: made, ext: ext, full: full, scaler: tool)
        write(info, to: folder)
        prune(base)
        return info
    }

    private static func write(_ info: Info, to folder: URL) {
        guard let data = try? JSONEncoder().encode(info) else { return }
        try? data.write(to: folder.appendingPathComponent("info.json"), options: .atomic)
    }

    /// Egy szint elkészítése ideiglenes fájlba, ellenőrzés (JPEG-nél alap kódolás), majd a helyére tétel.
    private static func scale(_ source: URL, to target: URL, level: Int, png: Bool, tool: String) -> Bool {
        let manager = FileManager.default
        if manager.fileExists(atPath: target.path) { return true }
        let staged = target.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + "." + target.pathExtension)
        defer { try? manager.removeItem(at: staged) }
        let quality = quality(for: level)
        var ok = false
        if tool == "vips", let vipsThumbnail {
            // A vipsthumbnail az EXIF-forgatást alkalmazza; `strip`: metaadat nélkül; alapból nem progresszív.
            let options = png ? "[strip]" : "[Q=\(quality),strip,optimize_coding]"
            ok = PreviewRaster.run(vipsThumbnail, [source.path, "--size", "\(level)x\(level)", "-o", staged.path + options])
        } else if tool == "sips", let sips {
            ok = PreviewRaster.run(sips, ["-Z", String(level), "-s", "format", png ? "png" : "jpeg"]
                + (png ? [] : ["-s", "formatOptions", String(quality)]) + [source.path, "--out", staged.path])
        }
        guard ok, let bytes = (try? manager.attributesOfItem(atPath: staged.path))?[.size] as? NSNumber, bytes.intValue > 0 else { return false }
        if !png {
            guard let frame = jpegFrame(staged) else { return false }
            // Progresszív kimenet (régi eszköz, beállítás): veszteségmentesen alap JPEG-re.
            if frame.progressive {
                guard let jpegtran else { return false }
                return transcode(staged, to: target, tool: jpegtran, pixels: frame.width * frame.height)
            }
        }
        return (try? manager.moveItem(at: staged, to: target)) != nil || manager.fileExists(atPath: target.path)
    }

    /// Progresszív JPEG → alap JPEG, veszteségmentesen (a képpontok bitre azonosak; a metaadat marad).
    private static func transcode(_ source: URL, to target: URL, tool: String, pixels: Int) -> Bool {
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".tmp")
        defer { try? manager.removeItem(at: staged) }
        guard PreviewRaster.run(tool, ["-copy", "all", "-outfile", staged.path, source.path]),
              let result = jpegInfo(staged), !result.progressive, result.pixels == pixels else { return false }
        return (try? manager.moveItem(at: staged, to: target)) != nil || manager.fileExists(atPath: target.path)
    }

    /// Háttérsorba teszi a kép előkészítését (egyszerre egy kép; ugyanaz a kép egyszerre csak egyszer).
    package static func enqueue(_ source: URL, root: URL) {
        guard handles(source) else { return }
        let id = source.standardizedFileURL.path
        guard lock.withLock({ pending.insert(id).inserted }) else { return }
        worker.async {
            prepare(source, root: root)
            _ = lock.withLock { pending.remove(id) }
        }
    }

    /// Várakozás a háttérsor kiürülésére (tesztekhez).
    package static func drain() { worker.sync {} }

    /// A 30 napja nem használt képek mappájának (és a régi, egyfájlos változatoknak, félbemaradt ideiglenes fájloknak)
    /// törlése; legfeljebb 6 óránként fut.
    static func prune(_ folder: URL, now: Date = Date(), force: Bool = false) {
        let due: Bool = lock.withLock {
            guard force || now.timeIntervalSince(lastPrune) >= pruneEvery else { return false }
            lastPrune = now
            return true
        }
        guard due else { return }
        let manager = FileManager.default
        guard let entries = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey]) else { return }
        for entry in entries {
            let values = try? entry.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            var made = values?.contentModificationDate
            if values?.isDirectory == true {
                made = (try? manager.attributesOfItem(atPath: entry.appendingPathComponent("info.json").path))?[.modificationDate] as? Date ?? made
            }
            guard let made else { continue }
            let limit = entry.pathExtension == "tmp" ? 3_600 : keep
            if now.timeIntervalSince(made) > limit { try? manager.removeItem(at: entry) }
        }
    }
}

extension WorksheetStore {
    /// A melléklet megjelenítési változata (`/api/attachment … &display=<képpont>` vagy `display=1`): a kész szint vagy a
    /// `full.jpg`; `nil`: az eredeti megy. Nem vár: ha a kép még nincs előkészítve, háttérsorba teszi.
    package func displayImage(for file: URL, wanted: Int?) -> URL? {
        guard DisplayImage.handles(file) else { return nil }
        if let done = DisplayImage.ready(file, root: root) { return DisplayImage.pick(done.info, folder: done.folder, wanted: wanted) }
        DisplayImage.enqueue(file, root: root)
        return nil
    }

    /// Feltöltés után: a kép előkészítése a háttérben (a szerkesztő első kérése már a kész szinteket kapja).
    package func prepareDisplayImages(for file: URL) {
        DisplayImage.enqueue(file, root: root)
    }
}

/// Mekkora képek kerüljenek a lap rajzába (`WorksheetStore.preview`): a kimenet mérete dönti el, melyik méretszint elég.
package enum PictureDetail: Sendable {
    /// A vászon egy területe (a vászon koordinátáiban).
    package struct Area: Sendable {
        let left: Double, top: Double, right: Double, bottom: Double
        package init(left: Double, top: Double, right: Double, bottom: Double) {
            self.left = left; self.top = top; self.right = right; self.bottom = bottom
        }
        func touches(_ node: Idea) -> Bool {
            abs(node.position.x - (left + right) / 2) <= (right - left + node.width) / 2
                && abs(node.position.y - (top + bottom) / 2) <= (bottom - top + node.height) / 2
        }
    }

    /// A tárolt rajz, a bélyegkép forrása (`PreviewRaster`).
    case stored
    /// A teljes rajz ebbe a képpontban adott keretbe illesztve (közösségi kép).
    case fitted(width: Int, height: Int)
    /// A vászon egysége ennyi képpont; `area`: csak ez a terület látszik (az AI-nak adott kép).
    case scaled(Double, area: Area?)

    /// Önállóan megnyitott, nagyítható rajz (`/api/preview`, az exportcsomag rajzai): kétszeres képpontsűrűséghez.
    package static let document = PictureDetail.scaled(2, area: nil)

    var isStored: Bool { if case .stored = self { true } else { false } }
    var area: Area? { if case .scaled(_, let area) = self { area } else { nil } }

    /// A kimenet képpontja a vászon egységére; a keretbe illesztett képnél a rajz gyökerének `viewBox` méretéből.
    func scale(drawing svg: String) -> Double {
        let frame: (width: Int, height: Int)
        switch self {
        case .scaled(let scale, _): return scale
        case .stored: frame = (PreviewRaster.width, PreviewRaster.height)
        case .fitted(let width, let height): frame = (width, height)
        }
        guard let start = svg.range(of: " viewBox=\"", range: svg.startIndex..<(svg.range(of: "<title>")?.lowerBound ?? svg.endIndex)),
              let end = svg[start.upperBound...].firstIndex(of: "\"") else { return 1 }
        let box = svg[start.upperBound..<end].split(separator: " ").compactMap { Double($0) }
        guard box.count == 4, box[2] > 0, box[3] > 0 else { return 1 }
        return min(Double(frame.width) / box[2], Double(frame.height) / box[3])
    }
}
