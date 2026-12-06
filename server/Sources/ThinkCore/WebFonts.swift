import Foundation

/// Külső webbetűk tükrözése a .web mappába (döntés: 2026-12-06): importkor (ZIP, mappa, teljes csere) a weboldal által
/// használt betűkészlet-szolgáltatók stíluslapjai (Google Fonts, Bunny Fonts, Fontshare) és a CSS-ben abszolút címmel
/// hivatkozott betűfájlok a .web `_betuk/` mappájába kerülnek, a hivatkozások pedig ezekre a helyi másolatokra mutatnak.
/// Így a betűk CORS-korlát nélkül, hálózat nélkül is betöltődnek, és az oldal nem jelez vissza külső szervernek.
///
/// A letöltést a hívó adja (`fetch`: a szerver ellenőrzött, csak nyilvános címre kapcsolódó letöltője, LinkPreview).
/// Ami nem tölthető le, az marad a külső címén. Korlátok: legfeljebb 200 fájl, betűfájlonként 8 MiB, stíluslaponként
/// 1 MiB, összesen 40 MiB; a .web legfeljebb 2000 HTML / CSS fájlját nézi.
package enum WebFonts {
    package static let folder = "_betuk"
    static let cssHosts: Set<String> = ["fonts.googleapis.com", "fonts.bunny.net", "api.fontshare.com"]
    static let fontExtensions: Set<String> = ["woff2", "woff", "ttf", "otf", "eot"]
    static let maxFiles = 200, maxFont = 8 * 1024 * 1024, maxCSS = 1024 * 1024, maxTotal = 40 * 1024 * 1024, maxPages = 2000

    /// A letöltő: a cím, az `Accept` fejléc és a legnagyobb méret; nil, ha nem sikerült.
    package typealias Fetch = @Sendable (URL, String, Int) async -> Data?

    /// A tükrözött fájlok száma (0: nem volt külső betű, vagy egyik sem tölthető le).
    @discardableResult
    package static func mirror(in directory: URL, fetch: @escaping Fetch) async -> Int {
        var state = State(directory: directory, fetch: fetch)
        for (url, depth) in pages(in: directory) {
            guard let data = try? Data(contentsOf: url), data.count <= 4 * 1024 * 1024,
                  let text = String(data: data, encoding: .utf8) else { continue }
            let prefix = String(repeating: "../", count: depth) + folder + "/"
            let rewritten = await state.rewrite(text, css: ["css"].contains(url.pathExtension.lowercased()), prefix: prefix)
            if rewritten != text { try? Data(rewritten.utf8).write(to: url, options: .atomic) }
        }
        return state.saved.count
    }

    /// A .web HTML és CSS fájljai a mélységükkel (a gyökérhez képest; a `_betuk` és a rejtett mappák nélkül).
    static func pages(in directory: URL) -> [(URL, Int)] {
        var result: [(URL, Int)] = []
        func visit(_ url: URL, _ depth: Int) {
            guard result.count < maxPages, let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return }
            for name in names.sorted() where !name.hasPrefix(".") && name != folder && name != "_kepek" {
                let child = url.appendingPathComponent(name)
                let info = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if info?.isSymbolicLink == true { continue }
                if info?.isDirectory == true { visit(child, depth + 1); continue }
                if ["html", "htm", "css"].contains(child.pathExtension.lowercased()) { result.append((child, depth)) }
            }
        }
        visit(directory, 0)
        return result
    }

    /// Rövid, állandó fájlnév a címből (FNV-1a, 64 bit): ugyanaz a cím mindig ugyanabba a fájlba kerül.
    static func name(for address: String, ext: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in address.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return String(hash, radix: 16) + "." + ext
    }

    /// Abszolút cím a szövegben talált hivatkozásból (`//` eleje: https; a HTML `&amp;` jele visszaalakítva).
    static func absolute(_ raw: String) -> URL? {
        var value = raw.replacingOccurrences(of: "&amp;", with: "&")
        if value.hasPrefix("//") { value = "https:" + value }
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return url
    }

    static func fontExtension(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        return fontExtensions.contains(ext) ? ext : nil
    }

    // A betűkészlet-stíluslap címe (HTML `href`, CSS `@import`), illetve a CSS `url(...)` hivatkozása.
    static let stylesheetPattern = try! NSRegularExpression(pattern: #"(?:https?:)?//(?:fonts\.googleapis\.com|fonts\.bunny\.net|api\.fontshare\.com)/[^"'\s()<>]+"#)
    static let urlPattern = try! NSRegularExpression(pattern: #"url\(\s*(['"]?)((?:https?:)?//[^'"()\s]+)\1\s*\)"#)

    struct State {
        let directory: URL
        let fetch: Fetch
        var saved: [String: String] = [:]      // külső cím → helyi fájlnév
        var failed: Set<String> = []
        var total = 0

        /// A szöveg hivatkozásai a helyi másolatokra (`prefix`: a `_betuk/` mappa a fájlhoz képest). `css`: CSS-fájl (a
        /// HTML-ben is van CSS: `<style>`, `style=""`, ezért a `url(...)` mindkettőben számít).
        mutating func rewrite(_ text: String, css: Bool, prefix: String) async -> String {
            var replacements: [(String, String)] = []
            for raw in matches(WebFonts.stylesheetPattern, in: text, group: 0) {
                if let local = await stylesheet(raw) { replacements.append((raw, prefix + local)) }
            }
            for raw in matches(WebFonts.urlPattern, in: text, group: 2) where !replacements.contains(where: { $0.0 == raw }) {
                guard let url = WebFonts.absolute(raw), let ext = WebFonts.fontExtension(url) else { continue }
                if let local = await font(url, ext: ext) { replacements.append((raw, prefix + local)) }
            }
            var result = text
            for (from, to) in replacements.sorted(by: { $0.0.count > $1.0.count }) { result = result.replacingOccurrences(of: from, with: to) }
            return result
        }

        func matches(_ pattern: NSRegularExpression, in text: String, group: Int) -> [String] {
            let range = NSRange(text.startIndex..., in: text)
            var seen: [String] = []
            for match in pattern.matches(in: text, range: range) {
                guard let found = Range(match.range(at: group), in: text) else { continue }
                let value = String(text[found])
                if !seen.contains(value) { seen.append(value) }
            }
            return seen
        }

        /// Betűkészlet-stíluslap: letöltve, a benne lévő betűfájlok is, a hivatkozásaik a mellette lévő fájlokra.
        mutating func stylesheet(_ raw: String) async -> String? {
            guard let url = WebFonts.absolute(raw), let host = url.host?.lowercased(), WebFonts.cssHosts.contains(host) else { return nil }
            let key = url.absoluteString
            if let local = saved[key] { return local }
            guard !failed.contains(key), room(for: 1), let data = await fetch(url, "text/css,*/*;q=0.1", WebFonts.maxCSS),
                  let css = String(data: data, encoding: .utf8), css.contains("@font-face") else { failed.insert(key); return nil }
            var rewritten = css
            for inner in matches(WebFonts.urlPattern, in: css, group: 2) {
                guard let fontURL = URL(string: inner, relativeTo: url)?.absoluteURL, let ext = WebFonts.fontExtension(fontURL) else { continue }
                if let local = await font(fontURL, ext: ext) { rewritten = rewritten.replacingOccurrences(of: inner, with: local) }
            }
            return store(Data(rewritten.utf8), key: key, name: WebFonts.name(for: key, ext: "css"))
        }

        /// Betűfájl letöltése (egyszer címenként).
        mutating func font(_ url: URL, ext: String) async -> String? {
            let key = url.absoluteString
            if let local = saved[key] { return local }
            guard !failed.contains(key), room(for: 1), let data = await fetch(url, "font/*,application/font-woff,*/*;q=0.1", WebFonts.maxFont),
                  data.count < WebFonts.maxFont, looksLikeFont(data) else { failed.insert(key); return nil }
            return store(data, key: key, name: WebFonts.name(for: key, ext: ext))
        }

        func room(for files: Int) -> Bool { saved.count + files <= WebFonts.maxFiles && total < WebFonts.maxTotal }

        /// A fájl eleje betűfájl (WOFF2, WOFF, TrueType / OpenType, EOT): HTML hibaoldal nem kerül be betűként.
        func looksLikeFont(_ data: Data) -> Bool {
            let head = Array(data.prefix(4))
            guard head.count == 4 else { return false }
            let signatures: [[UInt8]] = [Array("wOF2".utf8), Array("wOFF".utf8), [0, 1, 0, 0], Array("OTTO".utf8), Array("true".utf8)]
            return signatures.contains(head) || (data.count > 36 && data[data.startIndex + 34] == 0x4c && data[data.startIndex + 35] == 0x50)
        }

        mutating func store(_ data: Data, key: String, name: String) -> String? {
            guard total + data.count <= WebFonts.maxTotal else { failed.insert(key); return nil }
            let target = directory.appendingPathComponent(WebFonts.folder, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                try data.write(to: target.appendingPathComponent(name), options: .atomic)
            } catch { failed.insert(key); return nil }
            total += data.count
            saved[key] = name
            return name
        }
    }
}
