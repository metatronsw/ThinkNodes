import Foundation

/// A lap bélyegképe: minden laphoz egy, fix méretű (16 : 10) `.webp` (`.<lap>.preview[-dark].thumb.webp`), elmosás
/// nélkül. Ezt mutatja minden kártya (főoldal, oldaltérkép, Fiókom, mappalista) és a laplinkes előnézet-doboz (a
/// szerkesztőben és az előnézeti / letöltött SVG-be ágyazva). Forrása a lap 16 : 10-es előnézeti rajza (pontosan
/// kitölti), vagy a lapnak beállított előnézeti kép (középről vágva). A böngészőnek nem kell a nagy SVG-t (sok
/// beágyazott HTML-lel) feldolgoznia.
///
/// Külső eszközök: `rsvg-convert` (librsvg; Fedora: librsvg2-tools, macOS: MacPorts / Homebrew librsvg) és `cwebp`
/// (libwebp; Fedora: libwebp-tools). Ha valamelyik hiányzik vagy a konvertálás nem sikerül, a hívó az SVG-előnézetet
/// adja. A librsvg a dobozokba ágyazott HTML-t (foreignObject: táblázat, szövegfájl tartalma) nem rajzolja ki; a
/// dobozok, vonalak, címkék és a háttér látszanak.
package enum PreviewRaster {
    /// A kép mérete képpontban (16 : 10). Kicsi fájl; a nagyobb kártyák (főoldal) kicsit felnagyítják.
    package static let width = 400, height = 250
    /// Az előnézeti rajz aránya (Rendering.swift `boardSVG` `aspect`): a bélyegkép és az oldaltérkép keret aránya.
    package static let aspect = Double(width) / Double(height)
    static let quality = 75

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

    /// `source`: SVG-előnézet vagy kép (PNG, JPEG, GIF, SVG); `target`: a kész `.webp` (atomi cserével). A forrás
    /// középről vágva tölti ki a képet.
    @discardableResult
    package static func thumbnail(source: URL, to target: URL) -> Bool {
        guard let tools, let content = try? Data(contentsOf: source) else { return false }
        // A forrás data URI-ként a burkoló SVG-ben: nincs ideiglenes mappa, és a librsvg semmilyen más fájlt nem olvas.
        let types = ["svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif"]
        guard let type = types[source.pathExtension.lowercased()] else { return false }
        let href = "data:" + type + ";base64," + content.base64EncodedString()
        let wrapper = """
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
              <image width="\(width)" height="\(height)" preserveAspectRatio="xMidYMid slice" href="\(href)" xlink:href="\(href)"/>
            </svg>
            """
        // A WebP először egy ideiglenes névre készül a cél mellett, onnan atomi cserével kerül a helyére.
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".webp")
        defer { try? manager.removeItem(at: staged) }
        guard pipeline(tools, svg: Data(wrapper.utf8), output: staged), manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }

    /// Raszterkép (PNG, JPEG, WebP) kicsinyített WebP-másolata legfeljebb `width` képpont szélesre (kisebbet nem nagyít):
    /// a lap rajzába ágyazott .web-képekhez (Model.swift `makeWebEmbed`). Csak `cwebp` kell hozzá.
    package static func shrink(source: URL, to target: URL, width: Int) -> Bool {
        guard let tools else { return false }
        let manager = FileManager.default
        let staged = target.deletingLastPathComponent().appendingPathComponent(".tmp-" + UUID().uuidString + ".webp")
        defer { try? manager.removeItem(at: staged) }
        let wide = WebScreenshot.pixelSize(source).map { $0.width > width } ?? true
        slots.wait()
        defer { slots.signal() }
        guard run(tools.cwebp, ["-quiet", "-q", String(quality), "-m", "4"] + (wide ? ["-resize", String(width), "0"] : []) + ["-o", staged.path, "--", source.path]),
              manager.fileExists(atPath: staged.path) else { return false }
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
            thumbnail(source: source, to: target)
            running.withLock { _ = $0.remove(target.path) }
        }
    }
    static let running = Locked<Set<String>>([])

    /// A rajzban a laplinkes előnézet-dobozok képcímeinek (`/api/thumbnail/…`) cseréje: `images` kulcsa a cím, értéke a
    /// data URI. A kép a dobozt tölti ki (Rendering.swift `nodeSVG`: `preserveAspectRatio` slice).
    package static func replaceLinkThumbs(_ svg: String, images: [String: String]) -> String {
        guard !images.isEmpty else { return svg }
        let pattern = try! NSRegularExpression(pattern: #"href="(/api/thumbnail/[^"]*)""#)
        let source = svg as NSString
        var output = "", position = 0
        for match in pattern.matches(in: svg, range: NSRange(location: 0, length: source.length)) {
            guard let data = images[source.substring(with: match.range(at: 1))] else { continue }
            output += source.substring(with: NSRange(location: position, length: match.range.location - position))
            output += "href=\"" + data + "\""
            position = match.range.location + match.range.length
        }
        guard position > 0 else { return svg }
        return output + source.substring(from: position)
    }

    /// Egyszerre legfeljebb ennyi konvertálás fut (a többi kivárja a sorát): egy oldalnyi hiányzó kép sem terheli túl a
    /// szervert.
    static let slots = DispatchSemaphore(value: 2)

    /// A két program egymás után, ideiglenes fájlokon át (SVG → PNG → WebP), programonként legfeljebb 20 mp-ig; siker:
    /// mindkettő 0-s kilépési kóddal. Cső (pipe) nincs: egy közben indított másik folyamat örökölhetné a cső végét, és
    /// akkor a program sosem kapna fájlvéget (a konvertálás az időkorlátig elakadt).
    private static func pipeline(_ tools: (rsvg: String, cwebp: String), svg: Data, output: URL) -> Bool {
        slots.wait()
        defer { slots.signal() }
        let manager = FileManager.default
        let work = manager.temporaryDirectory.appendingPathComponent("thinknodes-raster-" + UUID().uuidString)
        let input = work.appendingPathExtension("svg"), png = work.appendingPathExtension("png")
        defer {
            try? manager.removeItem(at: input)
            try? manager.removeItem(at: png)
        }
        guard (try? svg.write(to: input)) != nil else { return false }
        // `--unlimited`: a burkoló SVG a forrást data URI-ként viszi; 10 MB fölött (beágyazott képekkel teli előnézet) a
        // librsvg XML-korlátja miatt a konvertálás különben meghiúsul.
        return run(tools.rsvg, ["--unlimited", "-w", String(width), "-h", String(height), "-f", "png", "-o", png.path, input.path])
            && run(tools.cwebp, ["-quiet", "-q", String(quality), "-m", "4", "-o", output.path, "--", png.path])
    }

    /// Egy program futtatása bemenet és kimenet nélkül, legfeljebb 20 mp-ig.
    static func run(_ program: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { return false }
        if finished.wait(timeout: .now() + 20) == .timedOut { process.terminate(); return false }
        return process.terminationReason == .exit && process.terminationStatus == 0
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

    /// Egy SVG rajz PNG-ként, `width` képpont szélesen (az arány marad); nil, ha nincs `rsvg-convert`, vagy nem sikerült.
    /// Az MCP `view_sheet` eszköze ezzel mutatja meg a lapot a külső AI-nak. JavaScript nem fut; a dobozokba ágyazott
    /// HTML-t (táblázat, szövegfájl tartalma) a librsvg nem rajzolja ki. `height`: a kép ebbe a keretbe fér bele.
    package static func png(svg: String, width: Int, height: Int? = nil) -> Data? {
        guard let rsvg else { return nil }
        let manager = FileManager.default
        let work = manager.temporaryDirectory.appendingPathComponent("thinknodes-view-" + UUID().uuidString)
        let input = work.appendingPathExtension("svg"), output = work.appendingPathExtension("png")
        defer {
            try? manager.removeItem(at: input)
            try? manager.removeItem(at: output)
        }
        guard (try? Data(svg.utf8).write(to: input)) != nil else { return nil }
        PreviewRaster.slots.wait()
        defer { PreviewRaster.slots.signal() }
        guard PreviewRaster.run(rsvg, ["--unlimited", "-w", String(width)] + (height.map { ["-h", String($0)] } ?? []) + ["-a", "-f", "png", "-o", output.path, input.path]) else { return nil }
        return try? Data(contentsOf: output)
    }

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
        // A burkoló SVG ideiglenes fájlban (cső nélkül, lásd PreviewRaster `pipeline`).
        let input = manager.temporaryDirectory.appendingPathComponent("thinknodes-social-" + UUID().uuidString + ".svg")
        defer { try? manager.removeItem(at: input) }
        guard (try? Data(wrapper.utf8).write(to: input)) != nil,
              PreviewRaster.run(rsvg, ["--unlimited", "-w", String(width), "-h", String(height), "-f", "png", "-o", staged.path, input.path]),
              manager.fileExists(atPath: staged.path) else { return false }
        do {
            if manager.fileExists(atPath: target.path) { _ = try manager.replaceItemAt(target, withItemAt: staged) }
            else { try manager.moveItem(at: staged, to: target) }
        } catch { return false }
        return true
    }
}

/// Egyszerű zárolt érték (a háttérben futó konvertálások nyilvántartásához).
package final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    package init(_ value: Value) { self.value = value }
    package func withLock<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}
