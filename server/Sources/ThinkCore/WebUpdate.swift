import Foundation
import Vapor
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Meglévő .web oldal frissítése (docs/web-frissites-plan.md 1.): teljes csere ZIP-ből (a régi változat a lomtárba
/// kerül), illetve fájlok összefésülése (azonos nevű fájl cseréje, új fájl felvétele). Jog: a .web kezelője (mint az
/// átnevezésnél és a lomtárba tételnél). A doboz linkje, a .web neve és publikus joga (`.settings.json`) marad.
package struct WebUpdateResult: Content, Sendable {
    /// A .web címe (`/projekt/…/név.web/`): a szerkesztők ezzel ismerik fel a rá mutató dobozokat.
    package let url: String
    /// A .web hivatkozása a projekten belül.
    package let reference: String
    /// JavaScript-állapot a frissítés után: "approved", "pending" vagy nil (nincs szkript).
    package let scripts: String?
    /// Összefésülésnél az írt fájl útvonala a .web-en belül.
    package let file: String?
}

extension WorksheetStore {
    /// Egy fájl legfeljebb ekkora lehet az összefésülésnél (mint a ZIP).
    package static let webFileLimit = WebArchive.maximumArchive

    private func managedWeb(project: String, reference: WebPresentationReference, user: User?, unlocks: Set<String>) throws -> WebContext {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        guard let web = try webContext(project: project, reference: reference, user: user, unlocks: unlocks) else { throw Abort(.notFound) }
        guard web.manageable else { throw Abort(.forbidden, reason: "A weboldalt csak a projekt adminisztrátora és szerkesztői frissíthetik.") }
        return web
    }

    private func finishWebUpdate(_ directory: URL, project: String, reference: WebPresentationReference, user: User?, file: String? = nil) -> WebUpdateResult {
        let page = webPath(project, reference)
        // Adminisztrátor frissítése jóváhagyott marad (a szkriptjei futnak); másé a tartalomhoz kötött szabály szerint vár.
        if let user, user.role == .admin {
            _ = try? webScripts.approve(directory, path: page, by: user.name)
        }
        let state = webScripts.status(of: directory, path: page, maxAge: 0).state?.rawValue
        return WebUpdateResult(url: reference.url(in: project), reference: reference.relativePath, scripts: state, file: file)
    }

    /// Kezelési jog a .web-en (a feltöltés beolvasása előtt ellenőrizve).
    package func requireWebManageable(project: String, reference: String, user: User?, unlocks: Set<String>) throws {
        let reference = try WebPresentationReference(reference)
        _ = try lock.withLock { try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks) }
    }

    /// Teljes csere: a ZIP-ből kicsomagolt weboldal a régi helyére áll, a régi a projekt lomtárába kerül.
    package func replaceWeb(_ bytes: Data, project: String, reference rawReference: String, user: User?, unlocks: Set<String>) throws -> WebUpdateResult {
        guard bytes.count <= WebArchive.maximumArchive else { throw Abort(.payloadTooLarge, reason: "A ZIP legfeljebb 100 MiB lehet.") }
        guard bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]) else { throw Abort(.unsupportedMediaType, reason: "A fájl nem ZIP.") }
        let reference = try WebPresentationReference(rawReference)
        let directory: URL = try lock.withLock { try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks).directory }
        // A kicsomagolás lassú lehet: záron kívül, a .web melletti rejtett ideiglenes mappában (ugyanazon a köteten: a
        // csere átnevezés).
        let parent = directory.deletingLastPathComponent()
        let token = ".tn-upload-" + UUID().uuidString
        let archive = parent.appendingPathComponent(token + ".zip"), staging = parent.appendingPathComponent(token)
        defer { try? files.removeItem(at: archive); try? files.removeItem(at: staging) }
        try bytes.write(to: archive, options: .withoutOverwriting)
        let site = try WebArchive.extract(archive, into: staging)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            try rejectLink(web.directory)
            // A publikus jog (és a .web többi beállítása) marad.
            let settings = web.directory.appendingPathComponent(".settings.json")
            if files.fileExists(atPath: settings.path) {
                try rejectLink(settings)
                try files.copyItem(at: settings, to: site.appendingPathComponent(".settings.json"))
            }
            let ctx = try context(WorksheetPath([project]))
            let trashed = try trashDestination(web.directory, in: ctx)
            try files.moveItem(at: web.directory, to: trashed)
            do {
                try files.moveItem(at: site, to: web.directory)
            } catch {
                try? files.moveItem(at: trashed, to: web.directory)
                throw error
            }
            // A régi változatból készült szerveroldali képek elavultak.
            for name in (try? files.contentsOfDirectory(atPath: parent.path)) ?? []
                where name.hasPrefix("." + web.directory.lastPathComponent + WebScreenshot.marker) {
                try? files.removeItem(at: parent.appendingPathComponent(name))
            }
            return finishWebUpdate(web.directory, project: project, reference: reference, user: user)
        }
    }

    /// Összefésülés: a `name` nevű fájl a .web-be kerül. Ha a gyökérben van ilyen nevű, azt cseréli; ha nincs, de egy
    /// almappában pontosan egy van, azt; különben új fájl a gyökérben. Több azonos nevű (gyökér nélkül): hiba.
    package func writeWebFile(_ bytes: Data, named name: String, project: String, reference rawReference: String,
                              user: User?, unlocks: Set<String>) throws -> WebUpdateResult {
        guard bytes.count <= Self.webFileLimit else { throw Abort(.payloadTooLarge, reason: "Egy fájl legfeljebb 100 MiB lehet.") }
        guard Self.validWebFileName(name) else { throw Abort(.badRequest, reason: "Érvénytelen fájlnév: \(name)") }
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            try rejectLink(web.directory)
            let matches = Self.webFiles(named: name, in: web.directory)
            let relative: [String]
            if matches.contains([name]) { relative = [name] }
            else if matches.count == 1 { relative = matches[0] }
            else if matches.isEmpty { relative = [name] }
            else {
                throw Abort(.conflict, reason: "A weboldalban több „\(name)” nevű fájl van (" +
                    matches.prefix(5).map { $0.joined(separator: "/") }.joined(separator: ", ") + "); nem egyértelmű, melyiket kell cserélni.")
            }
            var target = web.directory
            for folder in relative.dropLast() {
                target.appendPathComponent(folder)
                try rejectLink(target)
            }
            let destination = target.appendingPathComponent(relative[relative.count - 1])
            try rejectLink(destination)
            // Atomi csere: ideiglenes rejtett fájl, majd átnevezés (a kérés közben nem lát félkész fájlt).
            let temporary = target.appendingPathComponent(".tn-upload-" + UUID().uuidString)
            try bytes.write(to: temporary, options: .withoutOverwriting)
            // A POSIX `rename` a meglévő fájlt egy lépésben cseréli (a FileManager-es csere Linuxon nem mindig atomi).
            guard rename(temporary.path, destination.path) == 0 else {
                try? files.removeItem(at: temporary)
                throw Abort(.internalServerError, reason: "A fájl nem írható: \(relative.joined(separator: "/"))")
            }
            return finishWebUpdate(web.directory, project: project, reference: reference, user: user, file: relative.joined(separator: "/"))
        }
    }

    /// A .web-be írható fájlnév: nem rejtett, nincs benne útvonal, nem lap és nem beállításfájl.
    static func validWebFileName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 255 && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\\") &&
            !name.contains(":") && name != ".." &&
            !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) &&
            (name as NSString).pathExtension.lowercased() != "thnode"
    }

    /// Az azonos nevű fájlok a .web-ben (útvonal-szegmensekként), rejtett elemek és linkek nélkül; legfeljebb 8 mélységig.
    static func webFiles(named name: String, in directory: URL) -> [[String]] {
        var found: [[String]] = []
        var visited = 0
        func visit(_ url: URL, _ relative: [String]) {
            guard relative.count < 8, visited < 20_000, found.count < 20 else { return }
            for entry in ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted() where !entry.hasPrefix(".") {
                visited += 1
                let child = url.appendingPathComponent(entry)
                var info = stat()
                guard lstat(child.path, &info) == 0 else { continue }
                switch info.st_mode & S_IFMT {
                case S_IFDIR: visit(child, relative + [entry])
                case S_IFREG: if entry == name { found.append(relative + [entry]) }
                default: continue
                }
            }
        }
        visit(directory, [])
        return found
    }
}
