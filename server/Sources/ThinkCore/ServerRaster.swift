import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

// A .web dobozok képének szerveres raszterezése fej nélküli Chrome-mal (docs/szerver-raszter-plan.md).
// Ez az egyetlen hely, ahol a szerver JavaScriptet futtat (a felhasználó döntése, 2026-12-09): csak bekapcsolva, Admin
// jóváhagyással, projektenként engedélyezve. A Chrome-ot cső vezérli (`--remote-debugging-pipe`: nincs nyitott port),
// projektenként külön folyamatban, egyszerre legfeljebb `processLimit` folyamat él; projekten belül egyszerre egy kép
// készül (sor). Minden hiba okkal jön vissza (`RasterFailure`), a szerkesztő ilyenkor a kliens oldali módszerre vált.

/// A szerveres kép elmaradásának oka: `code` a gépi jel, `reason` a szerkesztőben és az Admin panelen látszó szöveg.
package struct RasterFailure: Error, Sendable, Codable {
    package let code: String
    package let reason: String
    package init(_ code: String, _ reason: String) { self.code = code; self.reason = reason }

    package static let missing = RasterFailure("missing", "a szerveren nincs telepítve a renderelő (HeadlessChrome)")
    static let busy = RasterFailure("busy", "a szerver renderelője most foglalt – túl sok kép vár")
    static let stopping = RasterFailure("stopping", "a szerver leáll vagy újraindul")
    static func launch(_ detail: String) -> RasterFailure { RasterFailure("launch", "a renderelő nem indult el" + (detail.isEmpty ? "" : " (" + detail + ")")) }
    static func load(_ seconds: Int) -> RasterFailure { RasterFailure("load", "az oldal \(seconds) mp alatt nem töltődött be") }
    static func crashed(_ detail: String) -> RasterFailure { RasterFailure("crashed", "a renderelő hibával leállt" + (detail.isEmpty ? "" : " (" + detail + ")")) }
    static let size = RasterFailure("size", "az oldal túl nagy a szerveres képhez")
    package static let network = RasterFailure("network", "a weboldal külső forrásokat használ (CDN, betű, kép), ezeket a szerver renderelője nem éri el")
    static func page(_ detail: String) -> RasterFailure { RasterFailure("page", "az oldal nem nyílt meg a renderelőben" + (detail.isEmpty ? "" : " (" + detail + ")")) }
}

package enum RasterKind: String, Sendable, Codable { case shot, plain }

/// Egy kép kérése. `width` × `height`: a nézetablak CSS-képpontban (a doboz mérete osztva az oldalnagyítással),
/// `boxWidth` × `boxHeight`: a doboz mérete (a kép sűrűségéhez). `scroll`: csak a pillanatképnél (`shot`).
package struct RasterJob: Sendable {
    package var project: String
    package var url: String
    package var kind: RasterKind
    package var width: Double, height: Double
    package var boxWidth: Double, boxHeight: Double
    package var scroll: [Double] = [0, 0]
    package var anchors: [String] = []
    package var token = ""

    package init(project: String, url: String, kind: RasterKind, width: Double, height: Double, boxWidth: Double, boxHeight: Double,
                 scroll: [Double] = [0, 0], anchors: [String] = []) {
        self.project = project; self.url = url; self.kind = kind; self.width = width; self.height = height
        self.boxWidth = boxWidth; self.boxHeight = boxHeight; self.scroll = scroll; self.anchors = anchors
    }
}

/// Az elkészült kép: `parts[0]` a fő kép (pillanatképnél az egyetlen), a passzív képnél a többi szelet sorfolytonosan
/// (`rows` × `columns`, képpontban). `anchors`: választó → [x, y, sz, m] arányokban (pillanatkép: a nézetablakhoz,
/// passzív kép: a teljes képhez), mint a kliens `captureFrame`-je.
package struct RasterImage: Sendable {
    package var parts: [Data]
    package var rows: [Int]
    package var columns: [Int]
    package var span: Double
    package var anchors: [String: [Double]]
    package var width: Int { columns.reduce(0, +) }
    package var height: Int { rows.reduce(0, +) }
}

/// Az Admin panel állapotsora.
package struct RasterStatus: Sendable, Codable {
    package struct Process: Sendable, Codable { package let project: String; package let busy: Bool; package let queued: Int; package let idleSeconds: Int }
    package struct Problem: Sendable, Codable { package let at: Date; package let project: String; package let code: String; package let reason: String }
    package var binary: String?
    package var version: String?
    package var processes: [Process]
    package var waiting: Int
    package var made: Int
    package var averageMs: Int
    package var problems: [Problem]
}

package final class ServerRaster: @unchecked Sendable {
    /// Egyszerre legfeljebb ennyi Chrome-folyamat él (projektenként egy).
    /// Alapérték; az Admin panelen állítható (`setLimits`, 1…`processCeiling`).
    package static let processLimit = 3, processCeiling = 8
    /// Projektenként legfeljebb ennyi kép várhat. Alapérték; az Admin panelen állítható (1…`queueCeiling`).
    package static let queueLimit = 10, queueCeiling = 50
    private var processes = ServerRaster.processLimit, queued = ServerRaster.queueLimit
    /// A beállított korlátok: összesen ennyi Chrome-folyamat, projektenként ennyi várakozó kép.
    package var limits: (processes: Int, queue: Int) { lock.withLock { (processes, queued) } }
    package func setLimits(processes: Int?, queue: Int?) {
        lock.withLock {
            self.processes = min(Self.processCeiling, max(1, processes ?? Self.processLimit))
            self.queued = min(Self.queueCeiling, max(1, queue ?? Self.queueLimit))
        }
    }
    /// Ennyi tétlenség után a folyamat leáll.
    package static let idleLimit: TimeInterval = 300
    /// Időkorlátok: az oldal betöltése, a nyugalmi állapot, egy kép teljes ideje (a sorban várással együtt).
    static let loadTimeout: TimeInterval = 15, settleTimeout: TimeInterval = 8, jobTimeout: TimeInterval = 45

    package init() {}
    /// A szerver egyetlen renderelője (a .web kiszolgálás is ezen ellenőrzi a renderelő jelét).
    package static let shared = ServerRaster()

    /// A Chrome bináris: `THINKNODES_CHROMIUM`, különben a szokásos helyek (Fedora `chromium-headless`, Chrome for
    /// Testing headless shell a fejlesztői gépen).
    package static let binary: String? = {
        if let configured = ProcessInfo.processInfo.environment["THINKNODES_CHROMIUM"], !configured.isEmpty {
            return FileManager.default.isExecutableFile(atPath: configured) ? configured : nil
        }
        let home = NSHomeDirectory()
        let candidates = ["/usr/lib64/chromium-browser/headless_shell", "/usr/bin/chromium-headless-shell", "/usr/bin/chromium-browser", "/usr/bin/chromium",
                          "/usr/bin/google-chrome", "/opt/google/chrome/chrome",
                          home + "/X-Code/RunTime/Chromium/chrome-headless-shell-mac-arm64/chrome-headless-shell",
                          home + "/X-Code/RunTime/Chromium/chrome-headless-shell-mac-x64/chrome-headless-shell",
                          "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/Applications/Chromium.app/Contents/MacOS/Chromium"]
        return candidates.first(where: FileManager.default.isExecutableFile)
    }()
    package var available: Bool { Self.binary != nil }

    /// A saját szerver címe, ahonnan a Chrome az oldalt betölti (indításkor: Server.swift). A Chrome csak ezt érheti el.
    package var origin: (scheme: String, host: String, port: Int)? {
        get { lock.withLock { configuredOrigin } }
        set { lock.withLock { configuredOrigin = newValue } }
    }
    private var configuredOrigin: (scheme: String, host: String, port: Int)?

    // MARK: Renderelő-jelek

    /// A Chrome kérései ezzel a fejléccel jönnek (`Network.setExtraHTTPHeaders`): a szerver a .web oldalt és a fájljait
    /// a jelhez tartozó jogon szolgálja ki (csak a jel projektjén belül, a kép idejére).
    package static let tokenHeader = "X-ThinkNodes-Render"
    package struct Grant: Sendable { package let project: String; package let user: User?; package let unlocks: Set<String>; let expires: Date }
    private var grants: [String: Grant] = [:]

    func issue(project: String, user: User?, unlocks: Set<String>) -> String {
        let token = UUID().uuidString + UUID().uuidString
        lock.withLock {
            grants = grants.filter { $0.value.expires > Date() }
            grants[token] = Grant(project: project, user: user, unlocks: unlocks, expires: Date().addingTimeInterval(Self.jobTimeout + 30))
        }
        return token
    }
    func revoke(_ token: String) { _ = lock.withLock { grants.removeValue(forKey: token) } }
    /// A jel jogosultsága, ha érvényes, és a kért cím a projektjén belül van (`scope`: a .web címe, `/projekt/…`).
    package func grant(_ token: String?, scope: String) -> Grant? {
        guard let token, !token.isEmpty else { return nil }
        return lock.withLock {
            guard let grant = grants[token], grant.expires > Date(),
                  scope.hasPrefix("/" + WorksheetPath.encodeSegment(grant.project) + "/") else { return nil }
            return grant
        }
    }

    // MARK: Sor és folyamatok

    private let lock = NSLock()
    private final class Slot: @unchecked Sendable {
        let project: String
        var chrome: ChromePipe?
        var queue: [(job: RasterJob, deadline: Date, done: (Result<RasterImage, RasterFailure>) -> Void)] = []
        var busy = false
        var lastUsed = Date()
        init(project: String) { self.project = project }
    }
    private var slots: [String: Slot] = [:]
    private var stopping = false
    private var made = 0, totalMs = 0, version: String?
    private var problems: [RasterStatus.Problem] = []
    private var sweeper: DispatchSourceTimer?

    /// Egy kép elkészítése (a hívót nem a szerver munkaszálán tartja: saját szálon fut).
    package func render(_ job: RasterJob, user: User?, unlocks: Set<String>) async throws -> RasterImage {
        guard available else { throw RasterFailure.missing }
        var job = job
        job.token = issue(project: job.project, user: user, unlocks: unlocks)
        defer { revoke(job.token) }
        let started = Date()
        let result: Result<RasterImage, RasterFailure> = await withCheckedContinuation { continuation in
            submit(job) { continuation.resume(returning: $0) }
        }
        switch result {
        case .success(let image):
            lock.withLock { made += 1; totalMs += Int(Date().timeIntervalSince(started) * 1000) }
            return image
        case .failure(let failure):
            note(failure, project: job.project)
            throw failure
        }
    }

    private func note(_ failure: RasterFailure, project: String) {
        lock.withLock {
            problems.insert(.init(at: Date(), project: project, code: failure.code, reason: failure.reason), at: 0)
            if problems.count > 20 { problems.removeLast(problems.count - 20) }
        }
    }

    private func submit(_ job: RasterJob, done: @escaping (Result<RasterImage, RasterFailure>) -> Void) {
        let refused: RasterFailure? = lock.withLock {
            if stopping { return .stopping }
            let slot = slots[job.project] ?? Slot(project: job.project)
            slots[job.project] = slot
            guard slot.queue.count < queued else { return .busy }
            slot.queue.append((job, Date().addingTimeInterval(Self.jobTimeout), done))
            startSweeper()
            return nil
        }
        if let refused { done(.failure(refused)); return }
        pump()
    }

    /// Munkát indít, ahol van várakozó kép és szabad (vagy felszabadítható) folyamathely.
    private func pump() {
        var start: [Slot] = [], stale: [ChromePipe] = []
        lock.withLock {
            for slot in slots.values.sorted(by: { ($0.queue.first?.deadline ?? .distantFuture) < ($1.queue.first?.deadline ?? .distantFuture) })
            where !slot.busy && !slot.queue.isEmpty {
                let live = slots.values.filter { $0.chrome != nil || $0.busy }
                if slot.chrome == nil && live.count >= processes {
                    // A legrégebben tétlen, várakozó nélküli folyamat leáll; ha nincs ilyen, a kép vár.
                    guard let idle = live.filter({ !$0.busy && $0.queue.isEmpty && $0.chrome != nil }).min(by: { $0.lastUsed < $1.lastUsed }),
                          let chrome = idle.chrome else { continue }
                    idle.chrome = nil
                    stale.append(chrome)
                }
                slot.busy = true
                start.append(slot)
            }
        }
        for chrome in stale { chrome.close() }
        for slot in start {
            let thread = Thread { [weak self] in self?.work(slot) }
            thread.name = "ThinkNodes.raster." + slot.project
            thread.start()
        }
    }

    private func work(_ slot: Slot) {
        while true {
            let next: (job: RasterJob, deadline: Date, done: (Result<RasterImage, RasterFailure>) -> Void)? = lock.withLock {
                guard !slot.queue.isEmpty else { return nil }
                return slot.queue.removeFirst()
            }
            guard let next else { break }
            if Date() > next.deadline { next.done(.failure(.busy)); continue }
            var result: Result<RasterImage, RasterFailure>
            do {
                let chrome = try lock.withLock({ slot.chrome }) ?? launch(slot)
                result = .success(try RasterSession(chrome: chrome, job: next.job, origin: lock.withLock { configuredOrigin }).run())
            } catch let failure as RasterFailure {
                result = .failure(failure)
            } catch {
                result = .failure(.crashed(String(describing: error)))
            }
            // Összeomlott / elakadt folyamat: leáll, a következő kép újat indít.
            if case .failure(let failure) = result, ["crashed", "launch", "load"].contains(failure.code) || !(lock.withLock { slot.chrome?.alive } ?? false) {
                let dead = lock.withLock { () -> ChromePipe? in defer { slot.chrome = nil }; return slot.chrome }
                dead?.close()
            }
            lock.withLock { slot.lastUsed = Date() }
            next.done(result)
        }
        lock.withLock { slot.busy = false; slot.lastUsed = Date() }
        pump()
    }

    private func launch(_ slot: Slot) throws -> ChromePipe {
        guard let binary = Self.binary else { throw RasterFailure.missing }
        guard let origin = lock.withLock({ configuredOrigin }) else { throw RasterFailure.launch("a szerver címe ismeretlen") }
        let chrome = try ChromePipe(binary: binary, allow: origin)
        if let product = (try? chrome.send("Browser.getVersion", [:], timeout: 10))?["product"] as? String {
            lock.withLock { version = product }
        }
        lock.withLock { slot.chrome = chrome }
        return chrome
    }

    /// Percenként: a régóta tétlen folyamatok leállnak.
    private func startSweeper() {
        guard sweeper == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now() + 60, repeating: 60)
        timer.setEventHandler { [weak self] in self?.sweep() }
        timer.resume()
        sweeper = timer
    }
    private func sweep() {
        let idle: [ChromePipe] = lock.withLock {
            slots.values.compactMap { slot -> ChromePipe? in
                guard !slot.busy, slot.queue.isEmpty, Date().timeIntervalSince(slot.lastUsed) > Self.idleLimit, let chrome = slot.chrome else { return nil }
                slot.chrome = nil
                return chrome
            }
        }
        for chrome in idle { chrome.close() }
    }

    /// Leálláskor: a várakozók hibát kapnak, a folyamatok leállnak.
    package func shutdown() {
        let (waiting, chromes): ([(Result<RasterImage, RasterFailure>) -> Void], [ChromePipe]) = lock.withLock {
            stopping = true
            let waiting = slots.values.flatMap { $0.queue.map(\.done) }
            for slot in slots.values { slot.queue.removeAll() }
            let chromes = slots.values.compactMap(\.chrome)
            for slot in slots.values { slot.chrome = nil }
            return (waiting, chromes)
        }
        for done in waiting { done(.failure(.stopping)) }
        for chrome in chromes { chrome.close() }
    }

    /// Egy projekt sora a szerkesztő „Rendering…” feliratához: fut-e most kép a projektnek, és hány vár még.
    /// `waitingForSlot`: van várakozó kép, de a projektnek nincs futó folyamata (a folyamathelyek foglaltak).
    package func queue(project: String) -> (running: Bool, queued: Int, waitingForSlot: Bool) {
        lock.withLock {
            guard let slot = slots[project] else { return (false, 0, false) }
            return (slot.busy, slot.queue.count, !slot.busy && slot.chrome == nil && !slot.queue.isEmpty)
        }
    }

    package func status() -> RasterStatus {
        lock.withLock {
            RasterStatus(binary: Self.binary, version: version,
                         processes: slots.values.filter { $0.chrome != nil || $0.busy || !$0.queue.isEmpty }.sorted { $0.project < $1.project }
                            .map { .init(project: $0.project, busy: $0.busy, queued: $0.queue.count, idleSeconds: $0.busy ? 0 : Int(Date().timeIntervalSince($0.lastUsed))) },
                         waiting: slots.values.reduce(0) { $0 + $1.queue.count }, made: made, averageMs: made > 0 ? totalMs / made : 0, problems: problems)
        }
    }
}

// MARK: - Egy kép elkészítése (CDP)

private struct RasterSession {
    let chrome: ChromePipe
    let job: RasterJob
    let origin: (scheme: String, host: String, port: Int)?

    func run() throws -> RasterImage {
        guard job.width >= 32, job.height >= 32, job.width <= 16_000, job.height <= 16_000 else { throw RasterFailure.size }
        let target = try chrome.send("Target.createTarget", ["url": "about:blank"])
        guard let targetId = target["targetId"] as? String else { throw RasterFailure.crashed("nincs lap") }
        defer { _ = try? chrome.send("Target.closeTarget", ["targetId": targetId], timeout: 5) }
        let attached = try chrome.send("Target.attachToTarget", ["targetId": targetId, "flatten": true])
        guard let session = attached["sessionId"] as? String else { throw RasterFailure.crashed("nincs kapcsolat a laphoz") }
        func call(_ method: String, _ params: [String: Any] = [:], timeout: TimeInterval = 20) throws -> [String: Any] {
            try chrome.send(method, params, session: session, timeout: timeout)
        }
        _ = try call("Page.enable")
        _ = try call("Network.enable")
        _ = try call("Network.setExtraHTTPHeaders", ["headers": [ServerRaster.tokenHeader: job.token]])
        // A híd (web-bridge.js) ebből tudja, hogy a renderelőben fut: ekkor adja a segédfüggvényeit (`__tnRender`).
        _ = try call("Page.addScriptToEvaluateOnNewDocument", ["source": "window.__tnRenderer = true;"])
        _ = try call("Emulation.setScrollbarsHidden", ["hidden": true])
        // Pillanatkép: a kliens `rasterize`-ával egyező sűrűség (2×, a képkorláton belül: hosszabb oldal, terület);
        // teljes kép: előbb a doboznyi nézetben 1×, a sűrűség a teljes méret ismeretében (`tileScale`).
        let density = job.kind == .shot ? min(2, Idea.webSide / max(job.width, job.height), (Idea.webArea / max(1, job.width * job.height)).squareRoot()) : 1
        _ = try call("Emulation.setDeviceMetricsOverride", ["width": Int(job.width.rounded()), "height": Int(job.height.rounded()),
                                                            "deviceScaleFactor": density, "mobile": false])
        let mark = chrome.eventMark()
        let navigated = try call("Page.navigate", ["url": job.url], timeout: ServerRaster.loadTimeout)
        if let error = navigated["errorText"] as? String, !error.isEmpty { throw RasterFailure.page(error) }
        guard chrome.waitEvent("Page.loadEventFired", session: session, after: mark, timeout: ServerRaster.loadTimeout) else {
            throw RasterFailure.load(Int(ServerRaster.loadTimeout))
        }
        let anchors = String(decoding: (try? JSONSerialization.data(withJSONObject: job.anchors)) ?? Data("[]".utf8), as: UTF8.self)
        switch job.kind {
        case .shot:
            let prepared = try evaluate(call, "window.__tnRender ? __tnRender.prepare({anchors: \(anchors), scroll: [\(job.scroll[0]), \(job.scroll[1])]}) : null")
            guard let prepared else { throw RasterFailure.page("a híd nem töltődött be") }
            let shot = try call("Page.captureScreenshot", ["format": "webp", "quality": 90], timeout: 30)
            guard let encoded = shot["data"] as? String, let data = Data(base64Encoded: encoded), let size = pixelSize(data) else {
                throw RasterFailure.crashed("a kép nem készült el")
            }
            return RasterImage(parts: [data], rows: [size.height], columns: [size.width], span: 1, anchors: ratios(prepared["anchors"]))
        case .plain:
            let prepared = try evaluate(call, "window.__tnRender ? __tnRender.prepare({full: true}) : null")
            guard let prepared, let startWidth = jsonNumber(prepared["width"]), let startHeight = jsonNumber(prepared["height"]),
                  let view = jsonNumber(prepared["view"]), startWidth > 0, startHeight > 0 else { throw RasterFailure.page("a híd nem töltődött be") }
            // A szeletek sűrűsége: 2×, de legfeljebb `webTileLimit` darab 4096-os szelet (mint a kliens `tileScale`-je).
            let tile = Double(WorksheetStore.webTileSide), limit = Double(WorksheetStore.webTileLimit)
            func tileScale(_ width: Double, _ height: Double) -> Double {
                var scale = 2.0
                for _ in 0..<40 where (width * scale / tile).rounded(.up) * (height * scale / tile).rounded(.up) > limit { scale *= 0.9 }
                return scale
            }
            // A teljes oldal egy magas nézetablakban; a nézetablaktól függő magasságok visszaállnak a doboznyi nézet
            // szerintire (`pin`), utána a végső magassághoz igazodik a nézetablak.
            var scale = tileScale(startWidth, startHeight)
            _ = try call("Emulation.setDeviceMetricsOverride", ["width": Int(job.width.rounded()), "height": Int(startHeight.rounded(.up)),
                                                                "deviceScaleFactor": scale, "mobile": false])
            guard let pinned = try evaluate(call, "__tnRender.pin(\(anchors))"), let finalWidth = jsonNumber(pinned["width"]),
                  let finalHeight = jsonNumber(pinned["height"]), finalWidth > 0, finalHeight > 0 else { throw RasterFailure.page("a híd nem válaszolt") }
            if abs(finalHeight - startHeight) > 1 {
                scale = tileScale(finalWidth, finalHeight)
                _ = try call("Emulation.setDeviceMetricsOverride", ["width": Int(job.width.rounded()), "height": Int(finalHeight.rounded(.up)),
                                                                    "deviceScaleFactor": scale, "mobile": false])
                _ = try evaluate(call, "new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve(null))))")
            }
            let width = finalWidth, height = finalHeight
            let across = max(1, Int((width * scale).rounded(.down))), whole = max(1, Int((height * scale).rounded(.down)))
            var parts: [Data] = [], rows: [Int] = [], columns: [Int] = []
            var top = 0, row = 0
            while top < whole {
                let tall = min(Int(tile), whole - top)
                var left = 0, column = 0
                while left < across {
                    let wide = min(Int(tile), across - left)
                    let clip: [String: Any] = ["x": Double(left) / scale, "y": Double(top) / scale, "width": Double(wide) / scale, "height": Double(tall) / scale, "scale": 1]
                    let shot = try call("Page.captureScreenshot", ["format": "webp", "quality": 90, "clip": clip, "captureBeyondViewport": width > view + 4], timeout: 60)
                    guard let encoded = shot["data"] as? String, let data = Data(base64Encoded: encoded), let size = pixelSize(data),
                          size.width <= WorksheetStore.webTileSide, size.height <= WorksheetStore.webTileSide else { throw RasterFailure.crashed("a képszelet nem készült el") }
                    parts.append(data)
                    if row == 0 { columns.append(size.width) }
                    if column == 0 { rows.append(size.height) }
                    left += wide; column += 1
                }
                top += tall; row += 1
            }
            return RasterImage(parts: parts, rows: rows, columns: columns, span: max(1, width / view), anchors: ratios(pinned["targets"]))
        }
    }

    /// Kifejezés kiértékelése az oldalban (Promise-t is megvár); az eredmény objektum vagy nil.
    private func evaluate(_ call: (String, [String: Any], TimeInterval) throws -> [String: Any], _ expression: String) throws -> [String: Any]? {
        let result = try call("Runtime.evaluate", ["expression": expression, "awaitPromise": true, "returnByValue": true], ServerRaster.settleTimeout + 5)
        if let exception = result["exceptionDetails"] as? [String: Any] {
            let text = ((exception["exception"] as? [String: Any])?["description"] as? String) ?? (exception["text"] as? String) ?? "hiba"
            throw RasterFailure.page(String(text.prefix(160)))
        }
        return (result["result"] as? [String: Any])?["value"] as? [String: Any]
    }

    private func ratios(_ value: Any?) -> [String: [Double]] {
        guard let raw = value as? [String: Any] else { return [:] }
        var out: [String: [Double]] = [:]
        for (selector, rect) in raw {
            let numbers = (rect as? [Any])?.compactMap(jsonNumber) ?? []
            if numbers.count == 4 { out[selector] = numbers }
        }
        return out
    }

    private func pixelSize(_ data: Data) -> (width: Int, height: Int)? {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tn-raster-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? data.prefix(65_536).write(to: file)) != nil else { return nil }
        return WebScreenshot.pixelSize(file)
    }
}

// MARK: - Chrome-folyamat csővel (CDP)

/// Egy fej nélküli Chrome-folyamat: a 3-as leírón kapja a parancsokat, a 4-esen válaszol (NUL-lal elválasztott JSON).
final class ChromePipe: @unchecked Sendable {
    private let pid: pid_t
    private let input: Int32, output: Int32
    private let profile: URL
    private let condition = NSCondition()
    private var nextID = 0
    private var replies: [Int: [String: Any]] = [:]
    private var events: [(serial: Int, method: String, session: String?)] = []
    private var serial = 0
    private var ended = false
    private var stderrFile: URL

    init(binary: String, allow origin: (scheme: String, host: String, port: Int)) throws {
        let files = FileManager.default
        profile = files.temporaryDirectory.appendingPathComponent("thinknodes-raster-" + UUID().uuidString, isDirectory: true)
        try? files.createDirectory(at: profile, withIntermediateDirectories: true)
        stderrFile = profile.appendingPathComponent("stderr.log")
        let headlessShell = binary.contains("headless_shell") || binary.contains("headless-shell")
        // Hálózat: minden kérés egy nem létező proxyhoz menne – kivéve a saját szerver címét; névfeloldás nincs, WebRTC
        // sem kerülheti meg (a régi Chromium-előnézet bevált kapcsolói, 0ed14ee előtt).
        var arguments = [binary, headlessShell ? "--headless" : "--headless=new", "--remote-debugging-pipe", "--user-data-dir=" + profile.path,
                         "--no-first-run", "--no-default-browser-check", "--disable-gpu", "--hide-scrollbars", "--mute-audio",
                         "--disable-extensions", "--disable-background-networking", "--disable-sync", "--disable-default-apps",
                         "--disable-dev-shm-usage", "--disable-features=Translate,MediaRouter,OptimizationHints",
                         "--proxy-server=socks5://127.0.0.1:9", "--proxy-bypass-list=<-loopback>;" + origin.host + ":" + String(origin.port),
                         "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE " + origin.host.trimmingCharacters(in: CharacterSet(charactersIn: "[]")), "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
                         "--ignore-certificate-errors", "--font-render-hinting=none"]
        if ProcessInfo.processInfo.environment["THINKNODES_CHROMIUM_NO_SANDBOX"] == "1" { arguments.append("--no-sandbox") }
        if let extra = ProcessInfo.processInfo.environment["THINKNODES_CHROMIUM_ARGS"], !extra.isEmpty {
            arguments += extra.split(separator: " ").map(String.init)
        }
        arguments.append("about:blank")

        var toChild: [Int32] = [0, 0], fromChild: [Int32] = [0, 0]
        guard pipe(&toChild) == 0, pipe(&fromChild) == 0 else { throw RasterFailure.launch("nincs cső") }
        // A csövek leírói 10 fölé kerülnek: frissen indult szerverben a `pipe` a 3-as / 4-es leírót is kioszthatja, és a
        // gyereknek szánt `dup2(…, 3)` / `dup2(…, 4)` ilyenkor a másik csövet írta felül, vagy (azonos számnál) a
        // close-on-exec jel miatt a leíró az indításkor bezárult – a renderelő azonnal kilépett (2026-12-09).
        func lifted(_ fd: Int32) -> Int32 { let high = fcntl(fd, F_DUPFD_CLOEXEC, 10); if high >= 0 { Foundation.close(fd); return high }; _ = fcntl(fd, F_SETFD, FD_CLOEXEC); return fd }
        toChild = toChild.map(lifted); fromChild = fromChild.map(lifted)
        #if os(Linux)
        var actions = posix_spawn_file_actions_t()
        #else
        var actions: posix_spawn_file_actions_t? = nil
        #endif
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 2, stderrFile.path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        posix_spawn_file_actions_adddup2(&actions, toChild[0], 3)
        posix_spawn_file_actions_adddup2(&actions, fromChild[1], 4)
        let argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer { for pointer in argv { free(pointer) } }
        var child: pid_t = 0
        let environment: [UnsafeMutablePointer<CChar>?] = ProcessInfo.processInfo.environment.map { strdup($0.key + "=" + $0.value) } + [nil]
        defer { for pointer in environment { free(pointer) } }
        let spawned = posix_spawn(&child, binary, &actions, nil, argv, environment)
        closeDescriptor(toChild[0]); closeDescriptor(fromChild[1])
        guard spawned == 0 else {
            closeDescriptor(toChild[1]); closeDescriptor(fromChild[0])
            try? files.removeItem(at: profile)
            throw RasterFailure.launch(String(cString: strerror(spawned)))
        }
        pid = child
        input = toChild[1]
        output = fromChild[0]
        let reader = Thread { [weak self] in self?.readLoop() }
        reader.name = "ThinkNodes.raster.pipe"
        reader.start()
        // Az első válaszig (indulás): ha a folyamat kilép, a hibakimenet eleje az ok.
        // 30 mp: hideg indulásnál (a szerver újraindítása után, terhelt gépen) a 15 mp kevés volt (2026-12-09).
        do { _ = try send("Target.setDiscoverTargets", ["discover": false], timeout: 30) }
        catch {
            let detail = (try? String(contentsOf: stderrFile, encoding: .utf8))?.split(separator: "\n").last { !$0.isEmpty }.map { String($0.prefix(160)) } ?? ""
            close()
            throw RasterFailure.launch(detail)
        }
    }

    var alive: Bool {
        condition.lock(); defer { condition.unlock() }
        return !ended && kill(pid, 0) == 0
    }

    private func readLoop() {
        var buffer: [UInt8] = []
        var chunk = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = read(output, &chunk, chunk.count)
            if count <= 0 { break }
            buffer.append(contentsOf: chunk[0..<count])
            while let end = buffer.firstIndex(of: 0) {
                let message = Data(buffer[0..<end])
                buffer.removeSubrange(0...end)
                guard let object = (try? JSONSerialization.jsonObject(with: message)) as? [String: Any] else { continue }
                condition.lock()
                if let id = jsonNumber(object["id"]).map(Int.init) { replies[id] = object }
                else if let method = object["method"] as? String {
                    serial += 1
                    events.append((serial, method, object["sessionId"] as? String))
                    if events.count > 400 { events.removeFirst(events.count - 400) }
                }
                condition.broadcast()
                condition.unlock()
            }
        }
        condition.lock()
        ended = true
        condition.broadcast()
        condition.unlock()
    }

    /// Parancs küldése, és a válasz megvárása; hiba vagy időtúllépés: `RasterFailure`.
    func send(_ method: String, _ params: [String: Any], session: String? = nil, timeout: TimeInterval = 20) throws -> [String: Any] {
        condition.lock()
        guard !ended else { condition.unlock(); throw RasterFailure.crashed("a folyamat kilépett") }
        nextID += 1
        let id = nextID
        condition.unlock()
        var message: [String: Any] = ["id": id, "method": method, "params": params]
        if let session { message["sessionId"] = session }
        var data = try JSONSerialization.data(withJSONObject: message)
        data.append(0)
        let written = data.withUnsafeBytes { raw -> Bool in
            var offset = 0
            while offset < raw.count {
                let count = write(input, raw.baseAddress! + offset, raw.count - offset)
                if count <= 0 { return false }
                offset += count
            }
            return true
        }
        guard written else { throw RasterFailure.crashed("a cső megszakadt") }
        let deadline = Date().addingTimeInterval(timeout)
        condition.lock()
        defer { condition.unlock() }
        while replies[id] == nil && !ended {
            if !condition.wait(until: deadline) { break }
        }
        guard let reply = replies.removeValue(forKey: id) else {
            if ended { throw RasterFailure.crashed("a folyamat kilépett") }
            throw method == "Page.navigate" ? RasterFailure.load(Int(timeout)) : RasterFailure.crashed(method + " nem válaszolt")
        }
        if let error = reply["error"] as? [String: Any] {
            throw RasterFailure.page(String(((error["message"] as? String) ?? "hiba").prefix(160)))
        }
        return reply["result"] as? [String: Any] ?? [:]
    }

    func eventMark() -> Int { condition.lock(); defer { condition.unlock() }; return serial }

    func waitEvent(_ method: String, session: String, after mark: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        condition.lock()
        defer { condition.unlock() }
        while true {
            if events.contains(where: { $0.serial > mark && $0.method == method && $0.session == session }) { return true }
            if ended || !condition.wait(until: deadline) { return false }
        }
    }

    /// Leállítás: előbb szabályosan (`Browser.close`), 3 mp után kényszerítve; a profil törlődik.
    func close() {
        if alive { _ = try? send("Browser.close", [:], timeout: 3) }
        var status: Int32 = 0
        let deadline = Date().addingTimeInterval(3)
        while waitpid(pid, &status, WNOHANG) == 0 {
            if Date() > deadline { kill(pid, SIGKILL); _ = waitpid(pid, &status, 0); break }
            usleep(50_000)
        }
        closeDescriptor(input)
        closeDescriptor(output)
        try? FileManager.default.removeItem(at: profile)
    }
}

private func closeDescriptor(_ fd: Int32) { _ = close(fd) }

/// Szám a JSON-ból (Linuxon NSNumber).
func jsonNumber(_ value: Any?) -> Double? {
    if let number = value as? NSNumber { return number.doubleValue }
    return value as? Double
}
