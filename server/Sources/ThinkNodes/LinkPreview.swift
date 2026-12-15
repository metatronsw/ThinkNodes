import Foundation
import ThinkCore
import Vapor
import AsyncHTTPClient
import ThinkTrack
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Külső webcím előnézete: az oldal saját megosztási képe (og:image / twitter:image), ennek hiányában
/// címből és webcímből összeállított kártya (SVG). A képek a data könyvtár `.link-previews` mappájában
/// tárolódnak (URL hash szerint), és legfeljebb hetente frissülnek.
///
/// Belső hálózat védelme (SSRF): csak http(s), csak 80/443-as port, a gépnév minden címe nyilvános kell
/// legyen (nem helyi, privát, link-local stb.), az átirányításokat egyenként, ugyanígy ellenőrizzük. A kapcsolat az
/// ellenőrzéskor kapott címhez megy (`dnsOverride`), nem egy második névfeloldáséhoz: így egy közben más (belső) címet
/// adó névszerver (DNS-rebinding) sem viheti a kérést belső gépre. A tanúsítványt a kliens a gépnévre ellenőrzi.
actor LinkPreviews {
    struct Meta: Codable {
        var title: String
        var host: String
        var image: String?      // a tárolt kép fájlneve, ha van
        var fetched: Date
    }

    static let maxAge: TimeInterval = 7 * 24 * 3600
    /// Tárhelykorlát (CODEX B9): legfeljebb ennyi tárolt előnézet; a 30 napja nem frissített és a fölösleges (legrégebbi)
    /// bejegyzések minden `pruneInterval`-edik új bejegyzésnél törlődnek. Elérhetetlen oldalnál nincs lemezbejegyzés:
    /// a kártya csak a memóriában marad (`failureLifetime` ideig, legfeljebb `maxFailures` cím).
    static let maxEntries = 5_000
    static let pruneAge: TimeInterval = 30 * 24 * 3600
    static let pruneInterval = 100
    static let failureLifetime: TimeInterval = 10 * 60
    static let maxFailures = 1_000
    private let directory: URL
    private let eventLoopGroup: EventLoopGroup
    private let maxEntries: Int
    private var running: [String: Task<(meta: Meta, reached: Bool), Error>] = [:]
    private var failures: [String: Meta] = [:]
    private var writesSincePrune = 0
    /// Új (nem tárolt) cím letöltése kérőnként (felhasználó vagy cím) percenként legfeljebb 30 (CODEX B9).
    private let fetches = TrackRateLimiter(perMinute: 30, burst: 30)

    init(root: URL, eventLoopGroup: EventLoopGroup, maxEntries: Int = LinkPreviews.maxEntries) {
        directory = root.appendingPathComponent(".link-previews", isDirectory: true)
        self.eventLoopGroup = eventLoopGroup
        self.maxEntries = maxEntries
    }

    /// Kérésenként saját kliens fut (a cím rögzítése a kliens beállítása), és a kérés végén leáll; itt nincs mit leállítani.
    func shutdown() async {}

    /// A kliens beállítása egy kéréshez: átirányítás nélkül (azt a `get` lépésenként ellenőrzi), a gépnév az ellenőrzött
    /// címre rögzítve.
    static func pinnedConfiguration(host: String, address: String) -> HTTPClient.Configuration {
        var configuration = HTTPClient.Configuration(redirectConfiguration: .disallow,
            timeout: .init(connect: .seconds(5), read: .seconds(8)))
        configuration.decompression = .enabled(limit: .ratio(20))
        // Kis- és nagybetűs alakban is (a két kulcs egyezhet: szótár-literál helyett egyenként).
        configuration.dnsOverride[host] = address
        configuration.dnsOverride[host.lowercased()] = address
        return configuration
    }

    /// Előnézet a címhez: kép (fájl) vagy kártya. `refresh`: hetente frissítheti a tárolt adatot. `requester`: a kérő
    /// (felhasználónév vagy cím) a letöltések korlátjához.
    func preview(for raw: String, refresh: Bool, requester: String = "") async throws -> (file: URL?, meta: Meta) {
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty, raw.utf8.count <= 2048 else { throw Abort(.badRequest) }
        let key = SHA256.hash(data: Data(raw.utf8)).hex
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let metaURL = directory.appendingPathComponent(key + ".json")
        let stored = (try? Data(contentsOf: metaURL)).flatMap { try? JSONDecoder().decode(Meta.self, from: $0) }
        if let meta = stored, !refresh || Date().timeIntervalSince(meta.fetched) < Self.maxAge {
            return (meta.image.map { directory.appendingPathComponent($0) }, meta)
        }
        if let failed = failures[key], Date().timeIntervalSince(failed.fetched) < Self.failureLifetime {
            return stored.map { ($0.image.map { directory.appendingPathComponent($0) }, $0) } ?? (nil, failed)
        }
        if running[key] == nil, !fetches.allow(requester) {
            throw Abort(.tooManyRequests, reason: "Túl sok új link-előnézet rövid idő alatt.")
        }
        let task = running[key] ?? Task { try await self.fetch(url, key: key) }
        running[key] = task
        defer { running[key] = nil }
        let (meta, reached) = try await task.value
        guard reached else {
            // Frissítéskor elérhetetlen oldal: a korábbi tárolt előnézet marad.
            if let meta = stored { return (meta.image.map { directory.appendingPathComponent($0) }, meta) }
            // Elérhetetlen oldal: csak memóriában, rövid ideig (a lemezre nem kerül bejegyzés).
            if failures.count >= Self.maxFailures { failures = failures.filter { Date().timeIntervalSince($0.value.fetched) < Self.failureLifetime } }
            if failures.count >= Self.maxFailures { failures.removeAll() }
            failures[key] = meta
            return (nil, meta)
        }
        failures[key] = nil
        try JSONEncoder().encode(meta).write(to: metaURL, options: .atomic)
        writesSincePrune += 1
        if writesSincePrune >= Self.pruneInterval { writesSincePrune = 0; prune() }
        return (meta.image.map { directory.appendingPathComponent($0) }, meta)
    }

    /// A tárolt előnézetek takarítása: a 30 napnál régebben frissítettek, majd a `maxEntries` fölötti legrégebbiek
    /// törlődnek (a bejegyzés és a képe).
    func prune(now: Date = Date()) {
        let manager = FileManager.default
        let decoder = JSONDecoder()
        var entries: [(key: String, meta: Meta?, fetched: Date)] = []
        for name in (try? manager.contentsOfDirectory(atPath: directory.path)) ?? [] where name.hasSuffix(".json") {
            let url = directory.appendingPathComponent(name)
            let meta = (try? Data(contentsOf: url)).flatMap { try? decoder.decode(Meta.self, from: $0) }
            entries.append((String(name.dropLast(5)), meta, meta?.fetched ?? .distantPast))
        }
        entries.sort { $0.fetched > $1.fetched }
        for (index, entry) in entries.enumerated() where index >= maxEntries || now.timeIntervalSince(entry.fetched) > Self.pruneAge {
            try? manager.removeItem(at: directory.appendingPathComponent(entry.key + ".json"))
            if let image = entry.meta?.image { try? manager.removeItem(at: directory.appendingPathComponent(image)) }
        }
    }

    /// A tárolt előnézetek száma (teszteléshez).
    func storedCount() -> Int {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).filter { $0.hasSuffix(".json") }.count
    }

    /// `reached`: az oldal elérhető volt (csak ekkor tárolódik az eredmény).
    private func fetch(_ url: URL, key: String) async throws -> (meta: Meta, reached: Bool) {
        let host = url.host ?? ""
        var meta = Meta(title: host, host: host, image: nil, fetched: Date())
        guard let (page, final) = try? await get(url, limit: 512 * 1024, accept: "text/html") else { return (meta, false) }
        // Az oldal elemzése a szereplőn (actor) kívül fut: közben a többi előnézet nem vár.
        let html = await Task.detached { Self.head(String(decoding: page, as: UTF8.self)) }.value
        if let title = Self.metaContent(html, ["og:title", "twitter:title"]) ?? html.title {
            meta.title = String(Self.decodeEntities(title).trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        }
        guard let source = Self.metaContent(html, ["og:image", "og:image:url", "og:image:secure_url", "twitter:image"]),
              let imageURL = URL(string: Self.decodeEntities(source), relativeTo: final)?.absoluteURL,
              let (bytes, _) = try? await get(imageURL, limit: 5 * 1024 * 1024, accept: "image/*"),
              let ext = Self.imageExtension(bytes) else { return (meta, true) }
        let name = key + "." + ext
        try bytes.write(to: directory.appendingPathComponent(name), options: .atomic)
        meta.image = name
        return (meta, true)
    }

    /// Külső fájl letöltése (a .web betűinek tükrözése, ThinkCore WebFonts): csak nyilvános címről, legfeljebb `limit`
    /// bájt; nil, ha nem sikerült.
    func asset(_ url: URL, accept: String, limit: Int) async -> Data? {
        try? await get(url, limit: limit + 1, accept: accept).0
    }

    /// YouTube-bélyegkép (YouTube.swift): az első elérhető kép a méret forrásai közül (JPEG, legfeljebb 2 MB); nil, ha
    /// egyik sem érhető el. Egy videóhoz és mérethez egyszerre csak egy letöltés fut.
    func youtubeThumbnail(id: String, size: String) async -> Data? {
        let key = "youtube\u{0}" + id + "\u{0}" + size
        if let task = thumbnails[key] { return await task.value }
        let task = Task<Data?, Never> {
            for source in YouTube.sources(id: id, size: size) {
                guard let url = URL(string: source), let (data, _) = try? await get(url, limit: 2_000_000, accept: "image/jpeg,image/*"),
                      Self.imageExtension(data) == "jpg" else { continue }
                return data
            }
            return nil
        }
        thumbnails[key] = task
        defer { thumbnails[key] = nil }
        return await task.value
    }
    private var thumbnails: [String: Task<Data?, Never>] = [:]

    /// GET legfeljebb 3 átirányítással; minden lépésben ellenőrzi a célt, és az ellenőrzött címhez kapcsolódik.
    private func get(_ start: URL, limit: Int, accept: String) async throws -> (Data, URL) {
        var url = start
        for _ in 0..<4 {
            let address = try Self.checkPublic(url)
            let client = HTTPClient(eventLoopGroupProvider: .shared(eventLoopGroup),
                                    configuration: Self.pinnedConfiguration(host: url.host ?? "", address: address))
            let step: (data: Data?, next: URL?)
            do {
                step = try await fetchStep(client, url, limit: limit, accept: accept)
                try? await client.shutdown()
            } catch {
                try? await client.shutdown()
                throw error
            }
            if let data = step.data { return (data, url) }
            if let next = step.next { url = next }
        }
        throw Abort(.badGateway)
    }

    /// Egy kérés: a törzs (legfeljebb `limit` bájt), vagy átirányításnál a következő cím.
    private func fetchStep(_ client: HTTPClient, _ url: URL, limit: Int, accept: String) async throws -> (data: Data?, next: URL?) {
        var request = HTTPClientRequest(url: url.absoluteString)
        request.headers.add(name: "User-Agent", value: "ThinkNodes-LinkPreview/1.0")
        request.headers.add(name: "Accept", value: accept)
        let response = try await client.execute(request, timeout: .seconds(10))
        if (300..<400).contains(Int(response.status.code)) {
            guard let location = response.headers.first(name: "Location"),
                  let next = URL(string: location, relativeTo: url)?.absoluteURL else { throw Abort(.badGateway) }
            return (nil, next)
        }
        guard response.status == .ok else { throw Abort(.badGateway) }
        var data = Data()
        for try await chunk in response.body {
            data.append(contentsOf: chunk.readableBytesView)
            if data.count > limit { break }
        }
        return (data.prefix(limit), nil)
    }

    /// Csak nyilvános cél: http(s), 80/443, a gépnév minden feloldott címe nyilvános. Az első cím (szám alakban) a
    /// visszatérési érték: ehhez kapcsolódik a letöltés.
    @discardableResult
    static func checkPublic(_ url: URL) throws -> String {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty,
              [nil, 80, 443].contains(url.port) else { throw Abort(.forbidden) }
        // Mezőnként: az addrinfo mezősorrendje macOS-en és Linuxon (glibc) eltér, a tagonkénti inicializáló nem hordozható.
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = Self.streamSocket
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &result) == 0, let first = result else { throw Abort(.forbidden) }
        defer { freeaddrinfo(first) }
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        var chosen: String?
        while let info = cursor {
            if let address = info.pointee.ai_addr {
                var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN) + 1)
                if info.pointee.ai_family == AF_INET {
                    var raw = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                    if !publicIPv4(UInt32(bigEndian: raw.s_addr)) { throw Abort(.forbidden) }
                    guard inet_ntop(AF_INET, &raw, &text, socklen_t(text.count)) != nil else { throw Abort(.forbidden) }
                } else if info.pointee.ai_family == AF_INET6 {
                    var raw = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                    if !publicIPv6(withUnsafeBytes(of: raw) { Array($0) }) { throw Abort(.forbidden) }
                    guard inet_ntop(AF_INET6, &raw, &text, socklen_t(text.count)) != nil else { throw Abort(.forbidden) }
                } else { throw Abort(.forbidden) }
                // A lezáró nulláig (a `String(cString:)` Swift 6.3-tól elavult).
                if chosen == nil { chosen = String(decoding: text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) }
            }
            cursor = info.pointee.ai_next
        }
        guard let chosen else { throw Abort(.forbidden) }
        return chosen
    }

    static func publicIPv4(_ a: UInt32) -> Bool {
        let blocked: [(UInt32, UInt32)] = [
            (0x0000_0000, 8), (0x0A00_0000, 8), (0x6440_0000, 10), (0x7F00_0000, 8), (0xA9FE_0000, 16),
            (0xAC10_0000, 12), (0xC000_0000, 24), (0xC0A8_0000, 16), (0xC612_0000, 15), (0xE000_0000, 3),
        ]
        return !blocked.contains { network, bits in a >> (32 - bits) == network >> (32 - bits) }
    }

    static func publicIPv6(_ b: [UInt8]) -> Bool {
        guard b.count == 16 else { return false }
        if b.allSatisfy({ $0 == 0 }) || (b[0..<15].allSatisfy({ $0 == 0 }) && b[15] == 1) { return false }   // ::, ::1
        if b[0] & 0xFE == 0xFC || (b[0] == 0xFE && b[1] & 0xC0 == 0x80) || b[0] == 0xFF { return false }  // fc00::/7, fe80::/10, ff00::/8
        if b[0..<10].allSatisfy({ $0 == 0 }) && b[10] == 0xFF && b[11] == 0xFF {                            // ::ffff:IPv4
            return publicIPv4(UInt32(b[12]) << 24 | UInt32(b[13]) << 16 | UInt32(b[14]) << 8 | UInt32(b[15]))
        }
        return true
    }

    static func imageExtension(_ bytes: Data) -> String? {
        let b = [UInt8](bytes.prefix(12))
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if b.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if b.starts(with: [0x47, 0x49, 0x46, 0x38]) { return "gif" }
        if b.count >= 12, b[0..<4].elementsEqual("RIFF".utf8), b[8..<12].elementsEqual("WEBP".utf8) { return "webp" }
        return nil   // SVG és más formátum nem (az SVG a saját originünkön szkriptet futtathatna)
    }

    /// A `<meta>` címkék neve (`property` vagy `name`, kisbetűsen) és tartalma, valamint az első `<title>` szövege az oldal
    /// első 400 000 bájtjából. Egyszer megy végig a szövegen, visszalépés nélkül: az idegen oldal tartalma nem lassíthatja
    /// (SECURITY.md H4). Több azonos nevű címkéből az első számít.
    struct Head: Sendable { var meta: [String: String] = [:], title: String? }
    static func head(_ html: String) -> Head {
        let bytes = Array(html.utf8.prefix(400_000))
        var result = Head(), index = 0
        func space(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
        func lower(_ byte: UInt8) -> UInt8 { (65...90).contains(byte) ? byte | 0x20 : byte }
        func text(_ range: Range<Int>) -> String { String(decoding: bytes[range], as: UTF8.self) }
        /// A `<` utáni név kis- és nagybetűtől függetlenül, utána nem névkarakter áll.
        func opens(_ name: StaticString) -> Bool {
            let count = name.utf8CodeUnitCount
            guard index + count + 1 < bytes.count else { return false }
            for offset in 0..<count where lower(bytes[index + 1 + offset]) != name.utf8Start[offset] { return false }
            let next = bytes[index + 1 + count]
            return space(next) || next == UInt8(ascii: ">") || next == UInt8(ascii: "/")
        }
        while index < bytes.count {
            guard bytes[index] == UInt8(ascii: "<") else { index += 1; continue }
            if opens("title"), result.title == nil {
                while index < bytes.count, bytes[index] != UInt8(ascii: ">") { index += 1 }
                let start = min(index + 1, bytes.count)
                index = start
                while index < bytes.count, bytes[index] != UInt8(ascii: "<") { index += 1 }
                if index > start { result.title = String(text(start..<index).prefix(300)) }
            } else if opens("meta") {
                index += 5
                var name: String?, content: String?
                while index < bytes.count, bytes[index] != UInt8(ascii: ">") {
                    if space(bytes[index]) || bytes[index] == UInt8(ascii: "/") || bytes[index] == UInt8(ascii: "=") { index += 1; continue }
                    let start = index
                    while index < bytes.count, !space(bytes[index]), bytes[index] != UInt8(ascii: "="), bytes[index] != UInt8(ascii: ">"),
                          bytes[index] != UInt8(ascii: "/") { index += 1 }
                    let attribute = start..<index
                    while index < bytes.count, space(bytes[index]) { index += 1 }
                    guard index < bytes.count, bytes[index] == UInt8(ascii: "=") else { continue }
                    index += 1
                    while index < bytes.count, space(bytes[index]) { index += 1 }
                    guard index < bytes.count else { break }
                    let quote = bytes[index], value: Range<Int>
                    if quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'") {
                        index += 1
                        let from = index
                        while index < bytes.count, bytes[index] != quote { index += 1 }
                        value = from..<index
                        index = min(index + 1, bytes.count)
                    } else {
                        let from = index
                        while index < bytes.count, !space(bytes[index]), bytes[index] != UInt8(ascii: ">") { index += 1 }
                        value = from..<index
                    }
                    guard attribute.count <= 8 else { continue }
                    switch text(attribute).lowercased() {
                    case "property", "name": if name == nil, value.count <= 100 { name = text(value).lowercased() }
                    case "content": if content == nil { content = text(value) }
                    default: break
                    }
                }
                if let name, let content, !content.isEmpty, result.meta[name] == nil { result.meta[name] = content }
            } else { index += 1 }
        }
        return result
    }

    /// A felsorolt nevek közül az első, amelyhez van tartalom (a sorrend a fontosság).
    static func metaContent(_ head: Head, _ names: [String]) -> String? { names.lazy.compactMap { head.meta[$0] }.first }

    static func decodeEntities(_ text: String) -> String {
        [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Kártya, ha nincs kép: cím és gépnév.
    static func card(_ meta: Meta) -> String {
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
        let title = meta.title.count > 60 ? String(meta.title.prefix(57)) + "…" : meta.title
        return """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 200">
              <rect width="320" height="200" fill="#1f2b38"/>
              <g fill="none" stroke="#8aa0b6" stroke-width="3"><circle cx="160" cy="70" r="26"/><path d="M134 70h52M160 44c-13 13-13 39 0 52 13-13 13-39 0-52Z"/></g>
              <text x="160" y="134" fill="#e3ebf3" text-anchor="middle" font-family="sans-serif" font-size="15">\(escape(title))</text>
              <text x="160" y="158" fill="#8aa0b6" text-anchor="middle" font-family="sans-serif" font-size="12">\(escape(meta.host))</text>
            </svg>
            """
    }
}

extension LinkPreviews {
    #if canImport(Darwin)
    static let streamSocket = SOCK_STREAM
    #else
    static let streamSocket = Int32(SOCK_STREAM.rawValue)
    #endif
}

private extension SHA256.Digest {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
