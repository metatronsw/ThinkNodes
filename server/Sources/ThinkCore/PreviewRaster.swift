import Foundation

/// A főoldali projektkártyák háttérképe: a munkalap előnézete (SVG vagy a beállított előnézeti kép) fix méretű, már
/// elmosott `.webp` képként. A kártya csak méretezi (CSS szűrő nélkül): a böngészőnek nem kell a nagy SVG-t (sok
/// beágyazott HTML-lel) feldolgoznia és minden kártyán elmosást festenie.
///
/// Külső eszközök: `rsvg-convert` (librsvg; Fedora: librsvg2-tools, macOS: MacPorts / Homebrew librsvg) és `cwebp`
/// (libwebp; Fedora: libwebp-tools). Ha valamelyik hiányzik vagy a konvertálás nem sikerül, a hívó az SVG-előnézetet
/// adja (`render` nil-t ad). A librsvg a dobozokba ágyazott HTML-t (foreignObject: táblázat, szövegfájl tartalma) nem
/// rajzolja ki – elmosott, halvány háttérként ez nem zavaró; a dobozok, vonalak, címkék és a háttér látszanak.
package enum PreviewRaster {
    /// A kép mérete képpontban (16:9, mint a kártya). A kártya (~363 × 204 CSS-képpont) felnagyítja: elmosott háttérként
    /// a kisebb felbontás nem látszik, a fájl viszont kicsi (néhány KB).
    package static let width = 320, height = 180
    /// Az elmosás (a korábbi CSS `blur(1px)` a kártya méretén; a kártya a képet ~1,2-szeresére nagyítja).
    static let blur = 1.0
    /// Túlnyúlás: a kép ennyivel nagyobb vásznon készül és mosódik el, a WebP ebből vágja ki a közepét. Így az elmosás
    /// pereme (a vászon szélén a librsvg átlátszóval mos el) a levágott sávba esik, a kép teljesen fedett.
    static let margin = 8
    static let quality = 70

    /// A két eszköz útvonala, ha mindkettő megvan.
    static let tools: (rsvg: String, cwebp: String)? = {
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        func find(_ name: String) -> String? {
            folders.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
        }
        guard let rsvg = find("rsvg-convert"), let cwebp = find("cwebp") else { return nil }
        return (rsvg, cwebp)
    }()

    package static var available: Bool { tools != nil }

    /// `source`: SVG-előnézet vagy előnézeti kép (PNG, JPEG, SVG …); `target`: az elkészült `.webp` helye.
    @discardableResult
    package static func render(source: URL, to target: URL) -> Bool {
        guard let tools, let content = try? Data(contentsOf: source) else { return false }
        let manager = FileManager.default
        // A forrás data URI-ként a burkoló SVG-ben: nincs ideiglenes mappa, és a librsvg semmilyen más fájlt nem olvas.
        let types = ["svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif"]
        guard let type = types[source.pathExtension.lowercased()] else { return false }
        let href = "data:" + type + ";base64," + content.base64EncodedString()
        // A forrás kitölti a túlnyúlással megnövelt vásznat (levágva, középre igazítva), elmosva; a WebP a közepét vágja ki.
        let (canvasWidth, canvasHeight) = (width + 2 * margin, height + 2 * margin)
        let wrapper = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(canvasWidth)" height="\(canvasHeight)" viewBox="0 0 \(canvasWidth) \(canvasHeight)">
              <defs><filter id="blur" x="-5%" y="-5%" width="110%" height="110%" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="\(blur)"/></filter></defs>
              <g filter="url(#blur)"><image width="\(canvasWidth)" height="\(canvasHeight)" preserveAspectRatio="xMidYMid slice" href="\(href)" xlink:href="\(href)"/></g>
            </svg>
            """
        // rsvg-convert (SVG → PNG a szabványos kimenetre) | cwebp (PNG a bemenetről → a közép kivágva → WebP, egy statikus
        // képkocka; a teljesen fedett képhez nem tesz átlátszósági réteget).
        // A WebP először egy ideiglenes névre készül a cél mellett, onnan atomi cserével kerül a helyére.
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".webp")
        defer { try? manager.removeItem(at: staged) }
        guard pipeline(tools, svg: Data(wrapper.utf8), output: staged), manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }

    /// Háttérben (a kérés nem vár rá): ugyanarra a célra egyszerre csak egy konvertálás fut.
    package static func refresh(source: URL, to target: URL) {
        guard running.withLock({ $0.insert(target.path).inserted }) else { return }
        DispatchQueue.global(qos: .utility).async {
            render(source: source, to: target)
            running.withLock { _ = $0.remove(target.path) }
        }
    }
    static let running = Locked<Set<String>>([])

    // MARK: Laplink bélyegképe

    /// A laplinkes előnézet-doboz képe az előnézeti és a letöltött SVG-ben: a céllap előnézete (rajz vagy beállított kép)
    /// elmosás nélkül, **a doboz arányára vágva** (középről, mint a szerkesztőben a `slice`), a hosszabbik oldalán
    /// 512 képpont, WebP 75%-os minőséggel (`.<lap>.preview[-dark].thumb-<sz>x<m>.webp`).
    package static let thumbnailSide = 512, thumbnailQuality = 75

    /// A bélyegkép mérete a doboz arányából. Az arány sávokra kerekítve (log2 skálán 1/8-os lépés, kb. 9%; 1:8 és 8:1
    /// között), így egy céllapnak csak néhány változata készül, és a doboz kis átméretezése nem kér újat.
    package static func thumbnailSize(width: Double, height: Double) -> (width: Int, height: Int) {
        let ratio = width > 0 && height > 0 ? width / height : 1
        let band = pow(2, min(3, max(-3, (log2(ratio) * 8).rounded() / 8)))
        let side = Double(thumbnailSide)
        return band >= 1 ? (thumbnailSide, max(1, Int((side / band).rounded()))) : (max(1, Int((side * band).rounded())), thumbnailSide)
    }

    /// `source`: SVG-előnézet vagy kép (PNG, JPEG, GIF, SVG); `target`: a kész `.webp` (atomi cserével); `size`: a kép
    /// mérete (a forrás középről vágva tölti ki).
    @discardableResult
    package static func thumbnail(source: URL, to target: URL, size: (width: Int, height: Int)) -> Bool {
        guard let tools, let content = try? Data(contentsOf: source) else { return false }
        let types = ["svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif"]
        guard let type = types[source.pathExtension.lowercased()] else { return false }
        let href = "data:" + type + ";base64," + content.base64EncodedString()
        let wrapper = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(size.width)" height="\(size.height)" viewBox="0 0 \(size.width) \(size.height)">
              <image width="\(size.width)" height="\(size.height)" preserveAspectRatio="xMidYMid slice" href="\(href)" xlink:href="\(href)"/>
            </svg>
            """
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".webp")
        defer { try? manager.removeItem(at: staged) }
        guard pipeline(tools, svg: Data(wrapper.utf8), output: staged, size: (size.width, size.height), crop: nil, quality: thumbnailQuality),
              manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }

    /// A rajzban a laplinkes előnézet-dobozok képcímeinek cseréje dobozonként: `images` kulcsa a cím és a bélyegkép mérete
    /// (`linkThumbKey`), értéke a data URI. A doboz mérete a képelem `width` / `height` attribútumából (Rendering.swift
    /// `nodeSVG`: a kép a dobozt tölti ki), így két, ugyanarra a lapra mutató, más arányú doboz más képet kap.
    package static func replaceLinkThumbs(_ svg: String, images: [String: String]) -> String {
        guard !images.isEmpty else { return svg }
        let pattern = try! NSRegularExpression(pattern: #"href="(/api/preview/[^"]*\?fill=1)" x="[^"]*" y="[^"]*" width="([0-9.]+)" height="([0-9.]+)""#)
        let source = svg as NSString
        var output = "", position = 0
        for match in pattern.matches(in: svg, range: NSRange(location: 0, length: source.length)) {
            let href = source.substring(with: match.range(at: 1))
            guard let width = Double(source.substring(with: match.range(at: 2))), let height = Double(source.substring(with: match.range(at: 3))),
                  let data = images[linkThumbKey(href, thumbnailSize(width: width, height: height))] else { continue }
            let hrefRange = NSRange(location: match.range(at: 1).location - 6, length: match.range(at: 1).length + 7)
            output += source.substring(with: NSRange(location: position, length: hrefRange.location - position))
            output += "href=\"" + data + "\""
            position = hrefRange.location + hrefRange.length
        }
        guard position > 0 else { return svg }
        return output + source.substring(from: position)
    }

    package static func linkThumbKey(_ href: String, _ size: (width: Int, height: Int)) -> String {
        href + "|" + String(size.width) + "x" + String(size.height)
    }

    /// A két program csővel összekötve, legfeljebb 20 mp-ig; siker: mindkettő 0-s kilépési kóddal. `size`: a rajz mérete;
    /// `crop`: a WebP-be kerülő rész (nil: az egész).
    private static func pipeline(_ tools: (rsvg: String, cwebp: String), svg: Data, output: URL,
                                 size: (Int, Int) = (width + 2 * margin, height + 2 * margin),
                                 crop: (x: Int, y: Int, width: Int, height: Int)? = (margin, margin, width, height),
                                 quality: Int = quality) -> Bool {
        let render = Process(), encode = Process()
        render.executableURL = URL(fileURLWithPath: tools.rsvg)
        // `--unlimited`: a burkoló SVG a forrást data URI-ként viszi; 10 MB fölött (beágyazott képekkel teli előnézet) a
        // librsvg XML-korlátja miatt a konvertálás különben meghiúsul.
        render.arguments = ["--unlimited", "-w", String(size.0), "-h", String(size.1), "-f", "png"]
        encode.executableURL = URL(fileURLWithPath: tools.cwebp)
        encode.arguments = ["-quiet", "-q", String(quality), "-m", "4"]
            + (crop.map { ["-crop", String($0.x), String($0.y), String($0.width), String($0.height)] } ?? [])
            + ["-o", output.path, "--", "-"]
        let input = Pipe(), between = Pipe()
        render.standardInput = input
        render.standardOutput = between
        render.standardError = FileHandle.nullDevice
        encode.standardInput = between
        encode.standardOutput = FileHandle.nullDevice
        encode.standardError = FileHandle.nullDevice
        let finished = DispatchGroup()
        for process in [render, encode] {
            finished.enter()
            process.terminationHandler = { _ in finished.leave() }
        }
        do { try render.run() } catch { return false }
        do { try encode.run() } catch { render.terminate(); return false }
        // A szülő példányai a cső végeiből: a cwebp csak akkor kap fájlvéget, ha az írási végen senki más nincs.
        try? between.fileHandleForWriting.close()
        try? between.fileHandleForReading.close()
        try? input.fileHandleForReading.close()
        let writer = input.fileHandleForWriting
        DispatchQueue.global(qos: .utility).async {
            try? writer.write(contentsOf: svg)
            try? writer.close()
        }
        if finished.wait(timeout: .now() + 20) == .timedOut {
            render.terminate()
            encode.terminate()
            return false
        }
        return [render, encode].allSatisfy { $0.terminationReason == .exit && $0.terminationStatus == 0 }
    }
}

/// Közösségi előnézet (Facebook, LinkedIn, X stb.: Open Graph `og:image`): a lap rajza 1200 × 630-as PNG-ként, a laphoz
/// illesztve (egészében, középre, a lap háttérszínén). Csak `rsvg-convert` kell hozzá; ha nincs, a hívó nem ad képet.
package enum SocialImage {
    package static let width = 1200, height = 630

    static let rsvg: String? = {
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let folders = path + ["/opt/local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        return folders.map { $0 + "/rsvg-convert" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    package static var available: Bool { rsvg != nil }

    /// `source`: az SVG-előnézet; `background`: a lap háttérszíne; `target`: a kész PNG helye (atomi cserével).
    @discardableResult
    package static func render(source: URL, background: String, to target: URL) -> Bool {
        guard let rsvg, let content = try? Data(contentsOf: source) else { return false }
        let href = "data:image/svg+xml;base64," + content.base64EncodedString()
        let color = background.range(of: #"^#[0-9a-fA-F]{3,8}$"#, options: .regularExpression) != nil ? background : "#ffffff"
        let wrapper = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
              <rect width="100%" height="100%" fill="\(color)"/>
              <image x="30" y="30" width="\(width - 60)" height="\(height - 60)" preserveAspectRatio="xMidYMid meet" href="\(href)" xlink:href="\(href)"/>
            </svg>
            """
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".png")
        defer { try? manager.removeItem(at: staged) }
        let process = Process(), input = Pipe()
        process.executableURL = URL(fileURLWithPath: rsvg)
        process.arguments = ["--unlimited", "-w", String(width), "-h", String(height), "-f", "png", "-o", staged.path]
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let finished = DispatchGroup()
        finished.enter()
        process.terminationHandler = { _ in finished.leave() }
        do { try process.run() } catch { return false }
        try? input.fileHandleForReading.close()
        let writer = input.fileHandleForWriting
        DispatchQueue.global(qos: .utility).async {
            try? writer.write(contentsOf: Data(wrapper.utf8))
            try? writer.close()
        }
        if finished.wait(timeout: .now() + 20) == .timedOut { process.terminate(); return false }
        guard process.terminationReason == .exit, process.terminationStatus == 0, manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }
}

/// Egyszerű zárolt érték (a háttérben futó konvertálások nyilvántartásához).
final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    func withLock<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}
