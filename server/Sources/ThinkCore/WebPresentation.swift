import Foundation
import Vapor
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// A szerkesztő hídjának (Public/web-bridge.js) változata a beillesztett címben: a böngésző a régit nem használja
/// tovább (a fájl gyorsítótárazható). A híd minden változásakor léptetni kell.
public let webBridgeVersion = 15

/// A .web oldalba injektált `<base>` alatti címek: `{scope}_tn-assets/{lease vagy public}/{a projekten belüli útvonal}`.
/// Az útvonal a lemezt tükrözi (`mappa/név.web/...`), így a böngésző által feloldott `../` hivatkozás
/// a projektmappán belül a megfelelő fájlra mutat; a projekt fölé lépő cím a jelölőt rontja el, és 404 lesz.
package struct WebPresentationRequest: Sendable {
    let project: String
    package let reference: WebPresentationReference
    package let asset: [String]
    package let trailingSlash: Bool
    package let lease: UUID?
    /// `_tn-assets/public/...`: bérlet nélküli (publikus) tükrözött cím.
    package let shared: Bool
    /// A .web mappán kívüli, de a projekten belüli fájl útvonala a projekt gyökeréhez képest (`../` hivatkozás).
    package let outside: [String]?

    init(project: String, reference: WebPresentationReference, asset: [String], trailingSlash: Bool,
         lease: UUID? = nil, shared: Bool = false, outside: [String]? = nil) {
        self.project = project
        self.reference = reference
        self.asset = asset
        self.trailingSlash = trailingSlash
        self.lease = lease
        self.shared = shared
        self.outside = outside
    }

    package var scope: String { reference.url(in: project) }

    /// Tükrözött (bérletes vagy publikus) címről érkezett-e a kérés.
    package var mirrored: Bool { lease != nil || shared }

    /// A tükrözött címtér gyökere: a projekt gyökerének felel meg.
    package func assetScope(_ lease: UUID?) -> String { scope + "_tn-assets/" + (lease?.uuidString ?? "public") + "/" }

    /// A `<base>` értéke: a tükrözött címtérben a .web mappa (és azon belül a `folders` almappa).
    package func baseURL(_ lease: UUID?, folders: [String]) -> String {
        assetScope(lease) + (reference.folders + [reference.name + ".web"] + folders).map(Self.encodeAsset).joined(separator: "/") + "/"
    }

    package var url: String {
        let base = scope
        if asset.isEmpty { return trailingSlash ? base : String(base.dropLast()) }
        return base + asset.map(Self.encodeAsset).joined(separator: "/") + (trailingSlash ? "/" : "")
    }

    package static func matches(_ raw: String) -> Bool {
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count > 2, parts.first?.isEmpty == true,
              let project = parts[1].removingPercentEncoding, (try? WorksheetPath([project])) != nil else { return false }
        return parts.dropFirst(2).contains { Self.isWebSegment($0.removingPercentEncoding) }
    }

    package static func candidates(_ raw: String) throws -> [Self] {
        guard matches(raw), raw.utf8.count <= 4096 else { return [] }
        let trailingSlash = raw.hasSuffix("/")
        var pieces = raw.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        if trailingSlash { pieces.removeLast() }
        let decoded = try pieces.map { part -> String in
            guard let value = part.removingPercentEncoding, validAssetSegment(value) else { throw Abort(.notFound) }
            return value
        }
        guard decoded.count <= 64 else { throw Abort(.notFound) }
        // A .web mappa szegmense (`név.web`) előtt a projekt és a mappák, utána a prezentáció fájlja.
        return decoded.indices.dropFirst().compactMap { index in
            guard Self.isWebSegment(decoded[index]),
                  let path = try? WorksheetPath(Array(decoded[..<index])),
                  let project = path.parts.first,
                  let reference = try? WebPresentationReference((Array(path.parts.dropFirst()) + [decoded[index]]).joined(separator: "/"))
            else { return nil }
            let asset = Array(decoded.dropFirst(index + 1))
            guard asset.first == "_tn-assets" else {
                return Self(project: project, reference: reference, asset: asset, trailingSlash: trailingSlash)
            }
            guard asset.count >= 2 else { return nil }
            var lease: UUID?
            if asset[1] != "public" {
                guard let id = UUID(uuidString: asset[1]) else { return nil }
                lease = id
            }
            // A jelölő utáni rész a projekt gyökeréhez képesti útvonal (a lemezt tükrözi).
            let mirrored = Array(asset.dropFirst(2))
            let own = reference.folders + [reference.name + ".web"]
            if mirrored.starts(with: own) {
                return Self(project: project, reference: reference, asset: Array(mirrored.dropFirst(own.count)),
                            trailingSlash: trailingSlash, lease: lease, shared: lease == nil)
            }
            guard !mirrored.isEmpty, !trailingSlash else { return nil }
            return Self(project: project, reference: reference, asset: [], trailingSlash: false,
                        lease: lease, shared: lease == nil, outside: mirrored)
        }
    }

    package static func encodeAsset(_ value: String) -> String { encodeWebAsset(value) }

    /// A .web mappa címszegmense: `név.web` (a név legalább egy karakter).
    private static func isWebSegment(_ value: String?) -> Bool {
        guard let value, value.count > 4 else { return false }
        return value.lowercased().hasSuffix(".web")
    }

    private static func validAssetSegment(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 255 && !value.hasPrefix(".") &&
            !value.contains("/") && !value.contains("\\") && !value.contains(":") && !value.contains("%") &&
            !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) &&
            (value as NSString).pathExtension.lowercased() != "thnode"
    }
}

package struct WebPresentationInfo: Content {
    package let reference: String
    package let title: String
    package let url: String
    package let preview: String?
    package let manageable: Bool
    let publicWeb: Bool
}

package struct WebPresentationSettings: Content {
    package let reference: String
    let publicWeb: Bool
    package init(reference: String, publicWeb: Bool) { self.reference = reference; self.publicWeb = publicWeb }
}

package struct WebAsset: Sendable {
    let handle: FileHandle
    let size: Int
    package let name: String
    /// A fájl állapota (méret, módosítás ideje ns-ban, inode): az `ETag` alapja.
    var stamp: String = ""

    /// Méret, módosítási idő és inode egy szövegben (ETag, az oldal változata).
    package static func stamp(_ info: stat) -> String {
        #if canImport(Darwin)
        let seconds = Int64(info.st_mtimespec.tv_sec), nanos = Int64(info.st_mtimespec.tv_nsec)
        #else
        let seconds = Int64(info.st_mtim.tv_sec), nanos = Int64(info.st_mtim.tv_nsec)
        #endif
        return "\(info.st_size)-\(seconds * 1_000_000_000 + nanos)-\(info.st_ino)"
    }

    package static func open(in root: URL, folders: [String], asset: [String], trailingSlash: Bool) throws -> (WebAsset, directory: Bool) {
        var directory = root.path.withCString { systemOpen($0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
        guard directory >= 0 else { throw Abort(.notFound) }
        defer { close(directory) }

        for folder in folders + asset.dropLast() {
            let next = folder.withCString { openat(directory, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
            guard next >= 0 else { throw Abort(.notFound) }
            close(directory)
            directory = next
        }

        func openEntry(_ name: String) throws -> (Int32, stat) {
            let descriptor = name.withCString { openat(directory, $0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) }
            guard descriptor >= 0 else { throw Abort(.notFound) }
            var info = stat()
            guard fstat(descriptor, &info) == 0 else { close(descriptor); throw Abort(.notFound) }
            return (descriptor, info)
        }

        var name = asset.last ?? "index.html"
        var (descriptor, info) = asset.isEmpty ? (-1, stat()) : try openEntry(name)
        let isDirectory = asset.isEmpty || (info.st_mode & S_IFMT) == S_IFDIR
        if isDirectory {
            if !asset.isEmpty {
                close(directory)
                directory = descriptor
            }
            name = indexName(in: directory)
            (descriptor, info) = try openEntry(name)
        }
        guard (info.st_mode & S_IFMT) == S_IFREG, info.st_size >= 0,
              (!trailingSlash || isDirectory), let size = Int(exactly: info.st_size) else {
            close(descriptor)
            throw Abort(.notFound)
        }
        return (.init(handle: FileHandle(fileDescriptor: descriptor, closeOnDealloc: true), size: size, name: name, stamp: stamp(info)), isDirectory)
    }

    /// `index.html`, or the only HTML page of a folder exported under another name (e.g. `code.html`).
    private static func indexName(in directory: Int32) -> String {
        let copy = dup(directory)
        guard copy >= 0 else { return "index.html" }
        guard let stream = fdopendir(copy) else { close(copy); return "index.html" }
        defer { closedir(stream) }
        var pages: [String] = []
        while let entry = readdir(stream) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            if name == "index.html" { return name }
            let ext = (name as NSString).pathExtension.lowercased()
            if !name.hasPrefix("."), ext == "html" || ext == "htm" { pages.append(name) }
        }
        return pages.count == 1 ? pages[0] : "index.html"
    }

    var mime: String {
        let extensionTypes = [
            "html": "text/html; charset=utf-8", "htm": "text/html; charset=utf-8",
            "css": "text/css; charset=utf-8", "js": "text/javascript; charset=utf-8", "mjs": "text/javascript; charset=utf-8",
            "json": "application/json", "svg": "image/svg+xml", "png": "image/png",
            "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp",
            "ico": "image/x-icon", "woff": "font/woff", "woff2": "font/woff2", "ttf": "font/ttf", "otf": "font/otf", "txt": "text/plain; charset=utf-8",
            "mp4": "video/mp4", "webm": "video/webm", "pdf": "application/pdf"
        ]
        return extensionTypes[(name as NSString).pathExtension.lowercased()] ?? "application/octet-stream"
    }

    package var isHTML: Bool { mime.hasPrefix("text/html") }

    /// `allowed`: mit tehet az oldal (a projekt beállítása, `WebPermission`); `scripts`: a .web mappa tükrözött címe
    /// (`WebPresentationRequest.baseURL` `folders: []`-szal), innen futhat szkript. Engedély nélkül csak a szerkesztő hídja
    /// (`/web-bridge.js`) fut, beágyazott szkript, eseménykezelő attribútum, `eval` és külső forrás nem.
    /// `readable`: a .web mappa saját fájlja; az oldal szkriptje a tartalmát is olvashatja (CORS).
    package func response(to req: Request, baseURL: String? = nil, scripts: String? = nil, allowed: WebPermission.Set = [], readable: Bool = false) async throws -> Response {
        let range = try baseURL == nil ? byteRange(for: req.headers) : nil
        let prefix: Data
        let consumed: Int
        if let baseURL {
            let sample = try await req.application.threadPool.runIfActive { try handle.read(upToCount: min(size, 16 * 1024)) ?? Data() }
            let start = String(decoding: sample, as: UTF8.self)
            // Keep a leading BOM and doctype ahead of the injected base element.
            let initial = start.range(of: #"(?is)\A(?:\x{FEFF}|[ \t\r\n]|<!--.*?-->)*(?:<!doctype\s[^>]*>)?"#, options: .regularExpression)
            let offset = min(sample.count, initial.map { start[..<$0.upperBound].utf8.count } ?? 0)
            // A híd (Public/web-bridge.js) minden .web oldalba bekerül; csak a szerkesztő kézfogására indul el.
            prefix = sample.prefix(offset) + Data("<base href=\"\(escaped(baseURL))\"><script src=\"/web-bridge.js?v=\(webBridgeVersion)\"></script>".utf8) + sample.dropFirst(offset)
            consumed = sample.count
        } else {
            prefix = Data()
            consumed = 0
        }
        // A HTML (bérletenként más `<base>`) nem tárolható; a többi erőforrás privát gyorsítótárba kerülhet, de minden
        // használat előtt ellenőrizni kell (`no-cache` + ETag → 304): a közös kép nem töltődik le újra minden ébresztésnél
        // és képkészítésnél, a változása mégis azonnal látszik (docs/web-kepek-plan.md).
        let etag = stamp.isEmpty ? nil : "\"" + stamp + "\""
        var headers: HTTPHeaders = ["Content-Type": mime, "Cache-Control": baseURL == nil && etag != nil ? "private, no-cache" : "no-store",
                                    "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer"]
        if baseURL == nil {
            headers.replaceOrAdd(name: .acceptRanges, value: "bytes")
            if let etag { headers.replaceOrAdd(name: .eTag, value: etag) }
        }
        // A .web belső oldal: csak a saját szerver erőforrásait éri el (nincs `https:` forrás, nincs felugró ablak).
        // A homokozó átlátszatlan originjére a 'self' nem minden böngészőben illeszkedik, ezért a kiszolgáló originje
        // név szerint is szerepel. Beágyazni csak a saját szerver lapja tudja (élő weboldal a vásznon); az
        // `X-Frame-Options` ezért nincs, a `frame-ancestors` a mérvadó. Safari (18.6) a homokozós, átlátszatlan originű
        // iframe-ben a szabálysértést jelzi, de a kérést nem tiltja (fejléccel és `<meta>`-val sem; a `<meta>` a fejléc
        // mellett felső szinten is hatástalanná teszi): ott a .web oldal külső címet is elér (pl. Google-betűk).
        // Szkript: engedély nélkül csak a híd (pontos útvonallal), engedéllyel a .web mappa saját fájljai is (a `../`
        // hivatkozással elért projektfájlok nem). Az útvonalas forrás csak névvel megadott originnel működik, a homokozó
        // átlátszatlan originje miatt amúgy is az kell. Külső elérés fajtánként (`https:`; `http:` nem, vegyes tartalom).
        // A homokozó (átlátszatlan origin, nincs süti) mindig marad; az űrlap, a párbeszédablak, az új lap és a letöltés
        // engedélyenként nyílik. A szerkesztő iframe-jének attribútuma ezeket mind átengedi (Public/web-live.js,
        // frameAttributes): a szigorúbb, ez a fejléc dönt.
        let origin = Self.origin(of: req)
        let own = origin.map { "'self' " + $0 } ?? "'self'"
        let may = origin == nil ? [] : allowed
        func outside(_ permission: WebPermission, _ source: String = " https:") -> String { may.contains(permission) ? source : "" }
        let code = scripts != nil && may.contains(.scripts)
        let script = origin.map { origin in
            "\(origin)/web-bridge.js" + (code ? " \(origin)\(scripts!) 'unsafe-inline' 'unsafe-eval'" + outside(.libraries) : "")
        } ?? "'none'"
        let sandbox = "allow-scripts" + outside(.forms, " allow-forms") + outside(.modals, " allow-modals")
            + outside(.popups, " allow-popups allow-popups-to-escape-sandbox") + outside(.downloads, " allow-downloads")
        headers.replaceOrAdd(name: "Content-Security-Policy", value: """
            sandbox \(sandbox); default-src 'none'; \
            script-src \(script); style-src \(own) 'unsafe-inline'\(outside(.assets)); \
            img-src \(own) data: blob:\(outside(.assets)); font-src \(own) data:\(outside(.assets)); media-src \(own) blob:\(outside(.assets)); \
            connect-src \(own)\(outside(.data, " https: wss:")); \(outside(.frames, "frame-src https:; "))\(code ? "worker-src \(own) blob:; " : "")\
            object-src 'none'; base-uri \(baseURL == nil ? "'none'" : own); \
            form-action \(may.contains(.forms) ? own + outside(.data) : "'none'"); frame-ancestors \(origin ?? "'self'")
            """)
        // Az oldal átlátszatlan originű: a saját betűit, JS-moduljait és `fetch`-csel kért fájljait CORS-kéréssel (`Origin:
        // null`) tölti. A `*` süti nélküli választ enged olvasni, tehát csak azt, amit a kérő süti nélkül is megkapna. A `../`
        // hivatkozással elért projektfájl megjeleníthető (kép, stílus), de a tartalmát a szkript nem olvashatja ki.
        if baseURL == nil {
            headers.replaceOrAdd(name: .vary, value: "Origin")
            if readable, req.headers.first(name: .origin) == "null" { headers.replaceOrAdd(name: .accessControlAllowOrigin, value: "*") }
        }
        // Letöltés (`_tn-download`: a kért fájlnév, web-bridge.js): melléklet; engedély nélkül a homokozó megállítja.
        if baseURL == nil, let name = req.query[String.self, at: "_tn-download"] {
            let own = (req.url.path as NSString).lastPathComponent
            headers.replaceOrAdd(name: .contentDisposition, value: attachmentDisposition(name.isEmpty ? own.removingPercentEncoding ?? own : String(name.prefix(150))))
        }
        if baseURL == nil, let etag, let wanted = req.headers.first(name: .ifNoneMatch),
           wanted.split(separator: ",").contains(where: { $0.trimmingCharacters(in: .whitespaces) == etag || $0.trimmingCharacters(in: .whitespaces) == "*" }) {
            return Response(status: .notModified, headers: headers)
        }
        if let range { headers.replaceOrAdd(name: .contentRange, value: "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(size)") }
        let bytes = range ?? 0..<size
        let body = Response.Body(asyncStream: { stream in
            do {
                if !prefix.isEmpty { try await stream.writeBuffer(ByteBuffer(bytes: prefix)) }
                try await req.application.threadPool.runIfActive { try handle.seek(toOffset: UInt64(bytes.lowerBound + consumed)) }
                var remaining = bytes.count - consumed
                while remaining > 0 {
                    let length = min(64 * 1024, remaining)
                    let data = try await req.application.threadPool.runIfActive { try handle.read(upToCount: length) }
                    guard let data, !data.isEmpty else { throw Abort(.internalServerError) }
                    remaining -= data.count
                    try await stream.writeBuffer(ByteBuffer(bytes: data))
                }
                try await stream.write(.end)
            } catch {
                try? await stream.write(.error(error))
            }
        }, count: bytes.count - consumed + prefix.count, byteBufferAllocator: req.byteBufferAllocator)
        return Response(status: range == nil ? .ok : .partialContent, headers: headers, body: body)
    }

    /// Origin of the server as the browser addressed it, as a CSP host source.
    package static func origin(of req: Request) -> String? {
        guard let host = req.headers.first(name: .host), !host.isEmpty, host.utf8.count <= 255,
              host.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) || ".-:[]".unicodeScalars.contains($0) })
        else { return nil }
        let tls = req.application.http.server.configuration.tlsConfiguration != nil ||
            req.headers.first(name: "X-Forwarded-Proto")?.lowercased() == "https"
        return (tls ? "https://" : "http://") + host.lowercased()
    }

    private func byteRange(for headers: HTTPHeaders) throws -> Range<Int>? {
        guard headers.contains(name: .range) else { return nil }
        let invalid = Abort(.rangeNotSatisfiable, headers: ["Content-Range": "bytes */\(size)"])
        guard size > 0, let range = headers.range, range.unit == .bytes, range.ranges.count == 1,
              let value = range.ranges.first else { throw invalid }
        switch value {
        case .start(let start):
            guard (0..<size).contains(start) else { throw invalid }
            return start..<size
        case .tail(let length):
            guard length > 0 else { throw invalid }
            return (size - min(length, size))..<size
        case .within(let start, let end):
            guard (0..<size).contains(start), end >= start else { throw invalid }
            return start..<(min(end, size - 1) + 1)
        }
    }
}

private func systemOpen(_ path: UnsafePointer<CChar>, _ flags: Int32) -> Int32 {
    #if canImport(Darwin)
    Darwin.open(path, flags)
    #else
    Glibc.open(path, flags)
    #endif
}

package final class WebPresentationSessions: @unchecked Sendable {
    package static let cookieName = "thinknodes_web_asset"
    /// A bérlet ennyi tétlenség után jár le; minden használat meghosszabbítja (óránként legfeljebb egyszer íródik ki).
    package static let idleLifetime: TimeInterval = 12 * 3600
    /// A süti élettartama: a bérlet a használattal tovább él, a süti nem frissül a már betöltött oldalban.
    package static let cookieLifetime: TimeInterval = 30 * 24 * 3600
    private static let touchInterval: TimeInterval = 3600
    private struct Grant: Codable {
        let session: String
        let scope: String
        let secret: String
        var expires: Date
    }

    package let requireCookie: Bool
    /// A bérletek fájlja (`.web-leases.json`): újraindítás után a nyitott szerkesztők ablakai tovább működnek
    /// (docs/web-kepek-plan.md). nil: csak a memóriában (tesztek).
    private let file: URL?
    private let lock = NSLock()
    private var grants: [UUID: Grant] = [:]
    private var flushScheduled = false

    package init(requireCookie: Bool = true, file: URL? = nil) {
        self.requireCookie = requireCookie
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let stored = try? JSONDecoder().decode([UUID: Grant].self, from: data) {
            grants = stored.filter { $0.value.expires > .now }
        }
    }

    package func issue(session: SessionID, scope: String) -> (id: UUID, secret: String, expires: Date) {
        let (result, created) = lock.withLock { () -> ((id: UUID, secret: String, expires: Date), Bool) in
            let now = Date()
            grants = grants.filter { $0.value.expires > now }
            let cookieExpires = now.addingTimeInterval(Self.cookieLifetime)
            if let (id, existing) = grants.first(where: { $0.value.session == session.string && $0.value.scope == scope }) {
                touchLocked(id, existing, now: now)
                return ((id, existing.secret, cookieExpires), false)
            }
            let id = UUID(), secret = UUID().uuidString
            grants[id] = Grant(session: session.string, scope: scope, secret: secret, expires: now.addingTimeInterval(Self.idleLifetime))
            return ((id, secret, cookieExpires), true)
        }
        // Az új bérlet azonnal kiíródik (ritka: munkamenetenként és .web-enként egyszer): egy közvetlenül utána jövő
        // újraindítás se vigye el.
        if created { flush() }
        return result
    }

    /// Süti nélkül is kiszolgálható fájl a bérlet címén: betű és szkript. A böngésző ezeket átlátszatlan originből süti nélkül
    /// kéri (CORS), HTTPS-en ezért soha nem töltődnének be; a bérlet kitalálhatatlan címe elég hozzájuk. Adat (HTML, JSON,
    /// kép) nem.
    package static func cookieless(_ request: WebPresentationRequest) -> Bool {
        guard request.outside == nil, let name = request.asset.last else { return false }
        return ["woff", "woff2", "ttf", "otf", "js", "mjs"].contains((name as NSString).pathExtension.lowercased())
    }

    /// `cookieless`: a süti hiánya nem akadály (`cookieless(_:)` szerinti fájl, `Origin: null` kérés).
    package func session(lease: UUID, scope: String, cookie: String?, cookieless: Bool = false) -> SessionID? {
        lock.withLock {
            let now = Date()
            guard let grant = grants[lease], grant.expires > now, grant.scope == scope,
                  !requireCookie || grant.secret == cookie || (cookieless && cookie == nil) else { return nil }
            touchLocked(lease, grant, now: now)
            return SessionID(string: grant.session)
        }
    }

    private func touchLocked(_ id: UUID, _ grant: Grant, now: Date) {
        let renewed = now.addingTimeInterval(Self.idleLifetime)
        guard renewed.timeIntervalSince(grant.expires) > Self.touchInterval else { return }
        grants[id]?.expires = renewed
        scheduleFlushLocked()
    }

    private func scheduleFlushLocked() {
        guard file != nil, !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { [self] in flush() }
    }

    /// A bérletek kiírása (0600: a munkamenet-azonosítókat tartalmazza, mint a `.sessions.json`).
    package func flush() {
        guard let file else { return }
        let snapshot: [UUID: Grant] = lock.withLock {
            flushScheduled = false
            grants = grants.filter { $0.value.expires > .now }
            return grants
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        do {
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            // Írási hiba: a bérletek a memóriában élnek tovább; a következő változás újra megpróbálja.
        }
    }
}

/// Lejárt vagy ismeretlen bérlet (`_tn-assets/<bérlet>/…`): a kliens képkészítése ebből tudja, hogy a hiány átmeneti
/// (az oldal újratöltése új bérletet hoz), nem az oldal hibája.
package struct WebLeaseExpired: AbortError {
    package init() {}
    package var status: HTTPResponseStatus { .forbidden }
    package var reason: String { "A weboldal bérlete lejárt; töltsd újra az oldalt." }
    package var headers: HTTPHeaders { ["X-ThinkNodes-Lease": "expired", "Cache-Control": "no-store"] }
}

/// Feltöltött weboldal-csomag (.zip) ellenőrzése és kicsomagolása. A `unzip` parancsot használja.
package enum WebArchive {
    package static let maximumArchive = 100 * 1024 * 1024
    static let maximumExtracted: Int64 = 300 * 1024 * 1024
    static let maximumEntries = 5_000

    /// A .web mappa neve a ZIP fájlnévből: csak betű, szám, `_` és `-` marad. A név végi `.web` levágódik
    /// (`oldal.web.zip` → `oldal`): a weboldalt a tartalma azonosítja, a végződés nem kell, és nem kettőződik.
    static func folderName(_ filename: String) -> String {
        var stem = (filename as NSString).deletingPathExtension.precomposedStringWithCanonicalMapping
        while stem.count > 4 && stem.lowercased().hasSuffix(".web") { stem = String(stem.dropLast(4)) }
        var result = ""
        for scalar in stem.unicodeScalars {
            let allowed = CharacterSet.letters.union(.decimalDigits).union(.nonBaseCharacters).contains(scalar) || scalar == "_" || scalar == "-"
            result.unicodeScalars.append(allowed ? scalar : "_")
        }
        while result.contains("__") { result = result.replacingOccurrences(of: "__", with: "_") }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: "_-"))
        return String((result.isEmpty ? "weboldal" : result).prefix(80))
    }

    private static func unzip(_ arguments: [String]) throws -> String {
        let process = Process()
        let candidates = ["/usr/bin/unzip", "/bin/unzip", "/usr/local/bin/unzip", "/opt/homebrew/bin/unzip"]
        guard let tool = candidates.first(where: FileManager.default.isExecutableFile) else {
            throw Abort(.internalServerError, reason: "A szerveren nincs telepítve az unzip.")
        }
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus <= 1 else { throw Abort(.unprocessableEntity, reason: "A ZIP fájl sérült vagy nem olvasható.") }
        return String(decoding: data, as: UTF8.self)
    }

    /// Kicsomagolja a csomagot a `destination` (még nem létező) mappába, és visszaadja a weboldal gyökerét.
    static func extract(_ archive: URL, into destination: URL) throws -> URL {
        let files = FileManager.default
        try extractSafely(archive, into: destination, maximumEntries: maximumEntries, maximumExtracted: maximumExtracted,
                          sizeMessage: "A kicsomagolt weboldal legfeljebb 300 MiB lehet.")
        do {
            // 4. Ha minden egy közös gyökérmappában van (Finder-tömörítés), az a weboldal gyökere.
            var site = destination
            while true {
                let content = try files.contentsOfDirectory(at: site, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
                guard content.count == 1, try content[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true,
                      !hasPage(site) else { break }
                site = content[0]
            }
            guard hasPage(site) else {
                throw Abort(.unprocessableEntity, headers: ["X-ThinkNodes-Not-Website": "1"],
                            reason: "A ZIP-ben nincs index.html (vagy egyetlen .html oldal).")
            }
            // A feltöltő nem állíthat be hozzáférési szabályt a csomaggal.
            try? files.removeItem(at: site.appendingPathComponent(".settings.json"))
            return site
        } catch {
            try? files.removeItem(at: destination)
            throw error
        }
    }

    /// Biztonságos kicsomagolás a `destination` (még nem létező) mappába: nincs abszolút út, `..`, visszaper,
    /// vezérlőkarakter, szimbolikus link; korlátozott darabszám és kicsomagolt méret (zip-bomba ellen).
    static func extractSafely(_ archive: URL, into destination: URL, maximumEntries: Int, maximumExtracted: Int64, sizeMessage: String) throws {
        let files = FileManager.default
        // 1. Bejegyzések.
        let entries = try unzip(["-Z1", archive.path]).split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        guard !entries.isEmpty else { throw Abort(.unprocessableEntity, reason: "A ZIP fájl üres.") }
        guard entries.count <= maximumEntries else { throw Abort(.payloadTooLarge, reason: "A ZIP legfeljebb \(maximumEntries) fájlt tartalmazhat.") }
        for entry in entries {
            let parts = entry.split(separator: "/", omittingEmptySubsequences: false)
            guard !entry.hasPrefix("/"), !entry.contains("\\"), !parts.contains(".."),
                  !entry.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
                throw Abort(.unprocessableEntity, reason: "A ZIP érvénytelen útvonalat tartalmaz: \(entry)")
            }
        }
        // 2. Kicsomagolt méret és szimbolikus linkek a fejlécek alapján.
        let listing = try unzip(["-Zl", archive.path])
        var total: Int64 = 0
        for line in listing.split(separator: "\n") {
            let columns = line.split(separator: " ", omittingEmptySubsequences: true)
            guard columns.count >= 9, let mode = columns.first, mode.count == 10, let size = Int64(columns[3]) else { continue }
            if mode.hasPrefix("l") { throw Abort(.unprocessableEntity, reason: "A ZIP szimbolikus linket tartalmaz.") }
            total += size
        }
        guard total <= maximumExtracted else { throw Abort(.payloadTooLarge, reason: sizeMessage) }

        try files.createDirectory(at: destination, withIntermediateDirectories: false)
        do {
            _ = try unzip(["-qq", "-n", archive.path, "-x", "__MACOSX/*", "*.DS_Store", "-d", destination.path])
            // 3. Utólagos ellenőrzés: csak közönséges fájl és mappa maradhat.
            var size: Int64 = 0
            if let walker = files.enumerator(at: destination, includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .fileSizeKey]) {
                for case let url as URL in walker {
                    let info = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .fileSizeKey])
                    guard info.isSymbolicLink != true, info.isRegularFile == true || info.isDirectory == true else {
                        throw Abort(.unprocessableEntity, reason: "A ZIP nem támogatott fájltípust tartalmaz.")
                    }
                    size += Int64(info.fileSize ?? 0)
                    guard size <= maximumExtracted else { throw Abort(.payloadTooLarge, reason: sizeMessage) }
                }
            }
        } catch {
            try? files.removeItem(at: destination)
            throw error
        }
    }

    /// A ZIP bejegyzéseinek listája (útvonalak).
    static func entries(_ archive: URL) throws -> [String] {
        try unzip(["-Z1", archive.path]).split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    static func hasPage(_ directory: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        if names.contains("index.html") { return true }
        return names.filter { !$0.hasPrefix(".") && ["html", "htm"].contains(($0 as NSString).pathExtension.lowercased()) }.count == 1
    }
}

/// .web előnézet a szerver rajzaihoz (export, oldaltérkép, szkript nélküli lap) és a szerkesztő helyettesítő képéhez.
/// A szerver nem futtat böngészőt, és kliens készítette előnézetet nem tárol: a szerkesztőben minden kliens a saját
/// képét készíti (a böngészőjében marad), megosztott kép a doboz pillanatképe. Itt a .web mappa saját képe keresendő:
/// 1–2. preview / screen / screenshot / thumbnail / thumb / site / cover / og-image / social / poster nevű vagy így kezdődő
///    raszterkép (png, jpg, webp, avif, gif – svg nem): előbb a pontos név, aztán a névkezdet (`preview-desktop.png`,
///    `Screenshot 2024….png`); előbb a mappa gyökerében, aztán a szokásos képmappákban (`images/`, `img/`, `assets/`,
///    `screenshots/`, `static/`, `public/`, legfeljebb két szint mélyen);
/// 3. bármely kép a mappában (először a gyökérben), a 10 KB alattiak és a favicon / icon / logo / sprite nevűek nélkül;
/// 4. nil: a szerver helyettes „nincs elérhető előnézet” SVG-t ad.
package enum WebScreenshot {
    static let width = 1280
    static let marker = ".tn-preview"
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "svg", "avif"]
    static let previewNames = ["preview", "screen", "screenshot", "thumbnail", "thumb", "site", "cover", "og-image", "social", "poster"]
    /// A névvel keresett előnézet csak raszterkép lehet (az svg jellemzően logó vagy ikon).
    static let rasterExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "avif"]
    /// A szokásos képmappák (kisbetűvel), ahol a gyökér után a névvel keresett előnézet lehet.
    static let imageFolders = ["images", "image", "img", "imgs", "assets", "screenshots", "screens", "static", "public", "media"]
    /// A „bármely kép” tartalékból kimaradó képek: ennél kisebbek, illetve ilyen nevűek (ikon, logó).
    static let minimumFallbackBytes = 10 * 1024
    static let ignoredNames = ["favicon", "icon", "logo", "sprite", "apple-touch"]

    /// A meglévő kép (a fenti sorrendben), azonnal.
    static func find(in directory: URL) -> WebAsset? { imageFile(in: directory).flatMap(asset) }

    /// A meglévő előnézeti kép fájlja (a `find` sorrendjében): a lap rajzába ágyazáshoz is.
    static func imageFile(in directory: URL) -> URL? {
        namedImage(in: directory) ?? anyImage(in: directory)
    }

    private static func asset(_ url: URL) -> WebAsset? {
        guard let handle = try? FileHandle(forReadingFrom: url),
              let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int else { return nil }
        return WebAsset(handle: handle, size: size, name: url.lastPathComponent)
    }

    private static func regularFile(_ url: URL) -> Bool {
        let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        return info?.isRegularFile == true && info?.isSymbolicLink != true
    }

    private static func images(in directory: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles])) ?? [])
            .filter { imageExtensions.contains($0.pathExtension.lowercased()) && regularFile($0) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Névvel keresett előnézet: a gyökérben, majd a képmappákban (két szint mélyen); helyenként előbb a pontos név
    /// (a `previewNames` sorrendjében), aztán a névkezdet.
    static func namedImage(in directory: URL) -> URL? {
        for folder in [directory] + imageSubfolders(of: directory) {
            let candidates = images(in: folder).filter { rasterExtensions.contains($0.pathExtension.lowercased()) && !ignored($0) }
            let stems = candidates.map { $0.deletingPathExtension().lastPathComponent.lowercased() }
            for name in previewNames {
                if let index = stems.firstIndex(of: name) { return candidates[index] }
            }
            for name in previewNames {
                if let index = stems.firstIndex(where: { $0.hasPrefix(name) }) { return candidates[index] }
            }
        }
        return nil
    }

    /// A képmappák a gyökér alatt és egy szinttel lejjebb (pl. `assets/img`), ábécérendben.
    private static func imageSubfolders(of directory: URL) -> [URL] {
        func folders(in parent: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles])) ?? [])
                .filter { url in
                    let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    return info?.isDirectory == true && info?.isSymbolicLink != true && imageFolders.contains(url.lastPathComponent.lowercased())
                }
                .sorted { imageFolders.firstIndex(of: $0.lastPathComponent.lowercased())! < imageFolders.firstIndex(of: $1.lastPathComponent.lowercased())! }
        }
        let first = folders(in: directory)
        return first + first.flatMap(folders)
    }

    /// Ikon, logó, sprite (a név bármely részén): előnézetnek nem jó.
    private static func ignored(_ url: URL) -> Bool {
        let stem = url.deletingPathExtension().lastPathComponent.lowercased()
        return ignoredNames.contains { stem.contains($0) }
    }

    /// Tartalék: bármely kép, az ikonok, logók és a túl kicsi képek nélkül.
    static func anyImage(in directory: URL) -> URL? {
        func usable(_ url: URL) -> Bool {
            guard !ignored(url) else { return false }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return size >= minimumFallbackBytes
        }
        if let first = images(in: directory).first(where: usable) { return first }
        guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        var checked = 0
        for case let url as URL in walker {
            checked += 1
            if checked > 5_000 || walker.level > 4 { walker.skipDescendants() }
            if checked > 5_000 { return nil }
            if imageExtensions.contains(url.pathExtension.lowercased()) && regularFile(url) && usable(url) { return url }
        }
        return nil
    }

    private static func modified(_ url: URL) -> Date? { try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }

    /// A pillanatkép kísérője (a kép melletti `.json`): a kép készítésének mérete, oldalnagyítása és a horgonyok helye
    /// arányokban (választó → [x, y, szélesség, magasság] a nézetablakhoz mérve).
    package struct Companion: Codable, Equatable, Sendable {
        package var width: Int
        package var height: Int
        package var scale: Double?
        package var anchors: [String: [Double]]
        /// Passzív (teljes oldalas) kép: a szeletek magassága képpontban, felülről lefelé (egy szeletnél hiányzik);
        /// a `height` ilyenkor a szeletek összege.
        package var tiles: [Int]?
        /// Vízszintesen is szeletelt (a doboznál szélesebb) oldal: az oszlopok szélessége képpontban, balról jobbra
        /// (egy oszlopnál hiányzik); a `width` ilyenkor az oszlopok összege. A szeletek sorfolytonosan számozódnak.
        package var columns: [Int]?
        /// A teljes tartalomszélesség a doboz (nézetablak) szélességéhez mérve (≥ 1; a doboznál nem szélesebb oldalnál hiányzik).
        package var span: Double?
        /// A képet a szerveres renderelő készítette (ServerRaster); a böngészőben készült képnél hiányzik. A szerkesztő
        /// ebből tudja, hogy a gyengébb (böngészős) képet bekapcsolt szerveres raszterezésnél érdemes újrakészíteni.
        package var server: Bool?

        package init(width: Int, height: Int, scale: Double? = nil, anchors: [String: [Double]] = [:], tiles: [Int]? = nil, columns: [Int]? = nil, span: Double? = nil, server: Bool? = nil) {
            self.width = width; self.height = height; self.scale = scale; self.anchors = anchors; self.tiles = tiles; self.columns = columns; self.span = span; self.server = server
        }
        /// Csak érvényes horgonyok maradnak: legfeljebb 64, választó legfeljebb 256 karakter, négy véges szám.
        package static func cleaned(_ anchors: [String: [Double]], limit: Int = 64) -> [String: [Double]] {
            Dictionary(uniqueKeysWithValues: anchors.filter { ConnectionTarget.validAnchor($0.key) && $0.value.count == 4 && $0.value.allSatisfy { $0.isFinite && abs($0) <= 1000 } }
                .sorted { $0.key < $1.key }.prefix(limit).map { ($0.key, $0.value) })
        }
    }
    /// Képméret a fájl fejlécéből (PNG, WebP VP8 / VP8L / VP8X).
    package static func pixelSize(_ url: URL) -> (width: Int, height: Int)? {
        guard let handle = try? FileHandle(forReadingFrom: url), let data = try? handle.read(upToCount: 65_536), data.count >= 30 else { return nil }
        let b = [UInt8](data)
        if b.starts(with: [0x89, 0x50, 0x4e, 0x47]) {
            func be(_ o: Int) -> Int { b[o..<o+4].reduce(0) { $0 << 8 | Int($1) } }
            return (be(16), be(20))
        }
        if b[0] == 0xff, b[1] == 0xd8 {
            // JPEG: az első SOF szegmensben van a méret.
            var o = 2
            while o + 9 < b.count, b[o] == 0xff {
                let kind = b[o + 1], length = Int(b[o + 2]) << 8 | Int(b[o + 3])
                if (0xc0...0xcf).contains(kind) && ![0xc4, 0xc8, 0xcc].contains(kind) {
                    return (Int(b[o + 7]) << 8 | Int(b[o + 8]), Int(b[o + 5]) << 8 | Int(b[o + 6]))
                }
                o += 2 + length
            }
            return nil
        }
        guard b[0..<4].elementsEqual("RIFF".utf8), b[8..<12].elementsEqual("WEBP".utf8) else { return nil }
        switch String(decoding: b[12..<16], as: UTF8.self) {
        case "VP8 ": return (Int(b[26]) | Int(b[27] & 0x3f) << 8, Int(b[28]) | Int(b[29] & 0x3f) << 8)
        case "VP8L":
            let bits = UInt32(b[21]) | UInt32(b[22]) << 8 | UInt32(b[23]) << 16 | UInt32(b[24]) << 24
            return (Int(bits & 0x3fff) + 1, Int((bits >> 14) & 0x3fff) + 1)
        case "VP8X": return (1 + (Int(b[24]) | Int(b[25]) << 8 | Int(b[26]) << 16), 1 + (Int(b[27]) | Int(b[28]) << 8 | Int(b[29]) << 16))
        default: return nil
        }
    }

    private static func page(in directory: URL) -> URL? {
        let files = FileManager.default
        return ["index.html", "index.htm"].map { directory.appendingPathComponent($0) }.first { files.fileExists(atPath: $0.path) }
            ?? ((try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
                .first { ["html", "htm"].contains($0.pathExtension.lowercased()) }
    }
}

/// Közös könyvtár (Public/common): ikonok, képek, hangok minden projektnek; csak olvasható.
package enum CommonLibrary {
    package static func list(_ folders: [String], publicDirectory: String) throws -> BrowseListing {
        let root = URL(fileURLWithPath: publicDirectory).appendingPathComponent("common", isDirectory: true)
        var directory = root
        for folder in folders {
            guard validSegment(folder) else { throw Abort(.notFound) }
            directory.appendPathComponent(folder, isDirectory: true)
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let folder: URLResourceValues? = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard let folder, folder.isDirectory == true, folder.isSymbolicLink != true
        else { return BrowseListing(path: CanvasFile.common, parent: nil, manageable: false, entries: []) }
        var entries: [BrowseListing.Entry] = []
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
            let info = try url.resourceValues(forKeys: Set(keys))
            guard info.isSymbolicLink != true, validSegment(url.lastPathComponent) else { continue }
            if info.isDirectory == true { entries.append(.init(name: url.lastPathComponent, kind: "folder", publicAccess: true)) }
            else if info.isRegularFile == true { entries.append(.init(name: url.lastPathComponent, kind: "file", publicAccess: true)) }
        }
        entries.sort { ($0.kind == "folder" ? 0 : 1, $0.name.lowercased()) < ($1.kind == "folder" ? 0 : 1, $1.name.lowercased()) }
        let path = ([CanvasFile.common] + folders.map(WorksheetPath.encodeSegment)).joined(separator: "/")
        let parent = folders.isEmpty ? nil : ([CanvasFile.common] + folders.dropLast().map(WorksheetPath.encodeSegment)).joined(separator: "/")
        return BrowseListing(path: path, parent: parent, manageable: false, entries: entries)
    }

    /// A közös könyvtár egy fájlja a lemezen (`@common/mappa` forrás + fájlnév); nil, ha nincs ilyen vagy nem szabályos fájl.
    static func file(_ file: CanvasFile, publicDirectory: String) -> URL? {
        guard file.isCommon, let source = file.source, validSegment(file.asset) else { return nil }
        var url = URL(fileURLWithPath: publicDirectory).appendingPathComponent("common", isDirectory: true)
        for folder in source.split(separator: "/").dropFirst().map(String.init) {
            guard validSegment(folder), folder != ".." else { return nil }
            url.appendPathComponent(folder, isDirectory: true)
            guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { return nil }
        }
        url.appendPathComponent(file.asset)
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              info.isRegularFile == true, info.isSymbolicLink != true else { return nil }
        return url
    }

    private static func validSegment(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 200 && !value.hasPrefix(".") && !value.contains("/") && !value.contains("\\")
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}
