import Foundation
import Vapor

package final class PageUpdates: @unchecked Sendable {
    package init() {}

    package enum Scope: Hashable {
        /// `chat(projekt)`: csak a projekt csevegése (az oldaltérkép csevegés-szekciója saját csatornán frissül, nem az egész oldal).
        /// `presence`: az admin „Jelenlévők” szakasza (ki melyik projektben, lapon van; belépés, kilépés).
        case index, admin, viewer(String), editor(String), chat(String), presence
    }

    package enum Change {
        /// `chat`: új / törölt csevegés-üzenet – csak a projekt csevegés-csatornáját (`Scope.chat`) ébreszti: sem az oldaltérkép
        /// egészét, sem a szerkesztőt (ott a csevegés a saját WebSocketjén jön), sem a főoldalt.
        case content, attachments, structure, chat
    }

    package struct Subscription {
        package let id: UUID
        package let version: UUID
    }

    private struct Feed {
        package let scope: Scope
        package var version = UUID()
        var waiters: [UUID: EventLoopPromise<Void>] = [:]
        /// Utolsó használat (feliratkozás vagy várakozás): a régóta senki által nem figyelt csatorna törlődik (`prune`).
        var used = ContinuousClock.now
    }

    /// Ennyi ideig használatlan, várakozó nélküli csatorna törlődik; a később érkező kérés 410-et kap, és a kliens
    /// (page-updates.js, sitemap.js) újratölti a részt az új csatornával.
    private static let idleLimit: Duration = .seconds(30 * 60)
    private var lastPrune = ContinuousClock.now

    private let lock = NSLock()
    private var ids: [Scope: UUID] = [:]
    private var feeds: [UUID: Feed] = [:]
    private var closing = false

    /// Leálláskor (a HTTP-szerver leállítása előtt) minden várakozó lekérdezés azonnal válaszol, és újabb nem vár: a
    /// szerver így a 10 mp-es türelmi időn belül lezárhatja a kapcsolatokat („Server stop took too long”).
    package func releaseAll() {
        let waiters = lock.withLock {
            closing = true
            let pending = feeds.values.flatMap { $0.waiters.values }
            for id in Array(feeds.keys) { feeds[id]?.waiters.removeAll() }
            return pending
        }
        for waiter in waiters { waiter.succeed(()) }
    }

    package func subscribe(_ scope: Scope) -> Subscription {
        lock.withLock {
            pruneLocked()
            let id = ids[scope] ?? UUID()
            if feeds[id] == nil {
                ids[scope] = id
                feeds[id] = Feed(scope: scope)
            }
            feeds[id]?.used = .now
            return Subscription(id: id, version: feeds[id]!.version)
        }
    }

    /// A régóta használatlan csatornák törlése (percenként legfeljebb egyszer): minden megnyitott cím (mappa, lap, keret)
    /// különben a szerver újraindításáig a memóriában maradna.
    private func pruneLocked() {
        guard lastPrune.duration(to: .now) > .seconds(60) else { return }
        lastPrune = .now
        for (id, feed) in feeds where feed.waiters.isEmpty && feed.used.duration(to: .now) > Self.idleLimit {
            feeds.removeValue(forKey: id)
            if ids[feed.scope] == id { ids.removeValue(forKey: feed.scope) }
        }
    }

    /// A feliratkozás (`subscribe`) óta történt változásra vár, legfeljebb `timeout` mp-ig (a megtekintő keret hosszú,
    /// visszatartott kérése).
    package func wait(_ subscription: Subscription, on loop: any EventLoop, timeout: Int64) async throws -> UUID {
        try await wait(subscription.id, since: subscription.version, on: loop, timeout: timeout)
    }

    package func wait(_ id: UUID, since: UUID, on loop: any EventLoop, timeout: Int64 = 20) async throws -> UUID {
        let version = try await lock.withLock {
            guard let feed = feeds[id] else { throw Abort(.gone) }
            feeds[id]?.used = .now
            guard feed.version == since, !closing else { return loop.makeSucceededFuture(feed.version) }
            let request = UUID()
            let promise = loop.makePromise(of: Void.self)
            feeds[id]?.waiters[request] = promise
            let expiry = loop.scheduleTask(in: .seconds(timeout)) { [weak self] in
                self?.finishWait(id, request: request)
            }
            return promise.futureResult.flatMapThrowing { [self] in
                expiry.cancel()
                return try lock.withLock {
                    guard let version = feeds[id]?.version else { throw Abort(.gone) }
                    return version
                }
            }
        }.get()
        return version
    }

    private func finishWait(_ id: UUID, request: UUID) {
        let waiter = lock.withLock { feeds[id]?.waiters.removeValue(forKey: request) }
        waiter?.succeed(())
    }

    /// A lap (`mappa/lapnév`) vagy a mappa (feloldatlan főlap) változása. A megtekintő akkor frissül, ha ugyanazt a lapot,
    /// egy testvérlapot (azonos mappa) vagy a szülőmappa egy lapját mutatja; a mappalista feliratkozási címe
    /// `mappa/~`, így a mappája szerint ugyanígy. A szerkesztő a saját lapja, illetve a mappája változására frissül.
    package func publish(_ change: Change, at path: WorksheetPath) {
        let folder = path.folderURL
        let parentFolder = path.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/")
        func folderOf(_ url: String) -> String { url.split(separator: "/").dropLast().joined(separator: "/") }
        wake { scope in
            switch scope {
            case .index: change != .chat && (change == .structure || path.parts.count == 1)
            case .admin: false
            case .viewer(let url):
                // Az oldaltérkép (`<mappa>/~`) a mappa bármely mélyebb szintjének változására is ébred (a kártyák rekurzív
                // lapszáma, utolsó szerkesztése, képe); a ritkítást a kliens végzi (sitemap.js: 3 mp csend, legfeljebb 10 mp).
                change != .chat && (url == path.url || folderOf(url) == folder || folderOf(url) == parentFolder
                    || (change == .structure && url.hasPrefix(folder + "/"))
                    || (url.hasSuffix("/~") && folder.hasPrefix(folderOf(url) + "/")))
            case .editor(let url):
                change != .content && change != .chat && (url == path.url || (path.sheet == nil && (folderOf(url) == folder
                    || (change == .structure && url.hasPrefix(folder + "/")))))
            case .chat(let project):
                change == .chat && project == path.parts[0]
            case .presence: false
            }
        }
    }

    /// A szerver jelenlévői változtak (projekt- vagy lapváltás, belépés, kilépés): csak az admin Jelenlévők szakasza ébred.
    package func publishPresence() {
        wake { $0 == .presence }
    }

    package func publishAccountChange() {
        wake { _ in true }
    }

    private func wake(_ matches: (Scope) -> Bool) {
        let waiters = lock.withLock {
            let version = UUID()
            return feeds.keys.filter { matches(feeds[$0]!.scope) }.flatMap { id -> [EventLoopPromise<Void>] in
                feeds[id]?.version = version
                let pending = feeds[id]?.waiters.values.map { $0 } ?? []
                feeds[id]?.waiters.removeAll()
                return pending
            }
        }
        for waiter in waiters { waiter.succeed(()) }
    }
}
