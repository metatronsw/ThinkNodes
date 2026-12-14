import Crypto
import Foundation
import Vapor

/// A Google-profilkép mint avatar (docs/google-avatar-plan.md).
///
/// A kép címét a Google-belépés adja (`User.googlePicture`). A szerver a képet egyszer letölti (128 px, négyzetes),
/// az adatmappa `.avatars/<név>.img` fájljába teszi (0600), és a saját címéről szolgálja ki (`/avatar/<név>?v=…`):
/// a nézők böngészője nem fordul a Google-höz, és a lapok CSP-je (`img-src 'self'`) is csak így engedi.
/// A Google-fiókhoz kötött felhasználó avatarja magától a fotó (2026-12-14 óta akkor is, ha korábban ikont választott):
/// Google-belépéskor, a Google-fiók összekötésekor és jelszavas belépéskor is (a tárolt képcímmel). Ha a fotó helyett
/// ikont választ, a fotó megszűnik, és a belépés sem teszi vissza (`UserPreferences.photoOff`), csak a Fiókom
/// „Google-profilkép” gombja. A frissítés csak belépéskor történik: új képcímnél, vagy ha a kép 30 napnál régebben volt
/// ellenőrizve (a fájl módosítási ideje az utolsó ellenőrzés ideje).
package enum UserPhotos {
    /// A letöltött kép legnagyobb mérete.
    package static let sizeLimit = 256 * 1024
    /// Ennyi idő után a változatlan címről is újra letöltődik a kép (belépéskor), hátha a Google-nél kicserélték.
    package static let refreshAge: Double = 30 * 24 * 3600

    /// A kép fajtája a tartalma alapján (JPEG, PNG, WebP); más tartalomra `nil`.
    package static func imageType(_ data: Data) -> String? {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return "image/png" }
        if bytes.count == 12, bytes[0..<4].elementsEqual(Array("RIFF".utf8)), bytes[8..<12].elementsEqual(Array("WEBP".utf8)) { return "image/webp" }
        return nil
    }

    /// A fotó címe a szerveren (a `stamp` a gyorsítótár-törő érték); `nil` időbélyegre nincs fotó.
    package static func address(name: String, stamp: Double?) -> String? {
        guard let stamp, validUserName(name) else { return nil }
        return "/avatar/" + name + "?v=" + String(Int64(stamp))
    }
}

/// Egy letöltendő profilkép: kié, melyik címről, és miért.
package struct PhotoDownload: Sendable, Equatable {
    package enum Reason: Sendable, Equatable {
        /// Belépés vagy összekötés: a fotó magától lesz az avatar, ha nem választott helyette ikont (`photoOff`).
        case automatic
        /// A felhasználó maga kérte (Fiókom „Google-profilkép” gombja): az ikon helyére lép.
        case requested
        /// A meglévő fotó frissítése (új képcím, vagy régen volt ellenőrizve).
        case refresh
    }
    package let name: String
    package let picture: String
    package let reason: Reason

    package init(name: String, picture: String, reason: Reason) {
        self.name = name
        self.picture = picture
        self.reason = reason
    }
}

extension WorksheetStore {
    var photosDirectory: URL { root.appendingPathComponent(".avatars") }

    func photoFile(_ name: String) -> URL { photosDirectory.appendingPathComponent(name + ".img") }

    /// A fotófájl törlése (a hívó tartja a tároló zárját vagy nem számít a sorrend).
    func removePhotoFile(_ name: String) {
        guard validUserName(name) else { return }
        try? files.removeItem(at: photoFile(name))
    }

    /// A fotó megszüntetése (beállítás és fájl); a tároló zárja alatt hívandó.
    func clearPhotoLocked(_ name: String) throws {
        var settings = try readSettings()
        if settings.preferences?[name]?.photo != nil {
            settings.preferences?[name]?.photo = nil
            try saveSiteSettings(settings)
        }
        removePhotoFile(name)
    }

    /// Google-belépés vagy -összekötés után: a képcím rögzítése, és ha kell, a letöltés feladata.
    /// `picture`: az ID token képcíme (`nil`, ha nem jött; ilyenkor a tárolt cím marad).
    package func recordGooglePicture(name: String, picture: String?, now: Date = Date()) throws -> PhotoDownload? {
        try lock.withLock {
            var users = try readUsers()
            guard let index = users.firstIndex(where: { $0.name == name }), users[index].google != nil else { return nil }
            let previous = users[index].googlePicture
            if let picture, picture != previous {
                users[index].googlePicture = picture
                try writeUsers(users)
            }
            guard let address = picture ?? previous else { return nil }
            let preferences = try readSettings().preferences?[name]
            if preferences?.photo != nil {
                let checked = (try? files.attributesOfItem(atPath: photoFile(name).path)[.modificationDate] as? Date) ?? nil
                let stale = checked.map { now.timeIntervalSince($0) > UserPhotos.refreshAge } ?? true
                return address != previous || stale ? PhotoDownload(name: name, picture: address, reason: .refresh) : nil
            }
            return preferences?.photoOff == true ? nil : PhotoDownload(name: name, picture: address, reason: .automatic)
        }
    }

    /// A Fiókom „Google-profilkép” gombja: a letöltés feladata, ha a fiókhoz ismert a Google-képcím.
    package func requestGooglePhoto(name: String) throws -> PhotoDownload? {
        try lock.keepingLive {
            guard let user = try readUsers().first(where: { $0.name == name }), user.google != nil, let picture = user.googlePicture else { return nil }
            return PhotoDownload(name: name, picture: picture, reason: .requested)
        }
    }

    /// A letöltött kép mentése. Igaz, ha a fotó megváltozott (új kép vagy most lett az avatar); változatlan tartalomnál
    /// csak az ellenőrzés ideje frissül. Ha közben megváltozott a helyzet (ikont választott, leválasztotta a Google-fiókot,
    /// új képcím jött), a kép nem mentődik.
    @discardableResult
    package func storePhoto(_ data: Data, for download: PhotoDownload, now: Date = Date()) throws -> Bool {
        guard data.count <= UserPhotos.sizeLimit, UserPhotos.imageType(data) != nil else {
            throw Abort(.unprocessableEntity, reason: "A Google-profilkép nem olvasható kép, vagy túl nagy.")
        }
        let name = download.name
        guard validUserName(name) else { throw Abort(.badRequest) }
        return try lock.withLock {
            var settings = try readSettings()
            guard let user = settings.users?.first(where: { $0.name == name }), user.google != nil,
                  user.googlePicture == download.picture else { return false }
            var preferences = settings.preferences ?? [:]
            let current = preferences[name]?.photo
            switch download.reason {
            case .automatic: if current == nil && preferences[name]?.photoOff == true { return false }
            case .refresh: if current == nil { return false }
            case .requested: break
            }
            try rejectLink(photosDirectory)
            let file = photoFile(name)
            if current != nil, let old = try? Data(contentsOf: file), SHA256.hash(data: old) == SHA256.hash(data: data) {
                try files.setAttributes([.modificationDate: now], ofItemAtPath: file.path)
                return false
            }
            try files.createDirectory(at: photosDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: file, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600, .modificationDate: now], ofItemAtPath: file.path)
            // Az új időbélyeg mindig nagyobb a réginél (a kép címe biztosan megváltozik).
            preferences[name, default: UserPreferences()].photo = max(now.timeIntervalSince1970.rounded(.down), (current ?? 0) + 1)
            // Kérésre (Fiókom gomb) a fotó újra magától jár (a belépés frissíti, ikon nélkül is).
            if download.reason == .requested { preferences[name]?.photoOff = nil }
            settings.preferences = preferences
            try saveSiteSettings(settings)
            return true
        }
    }

    /// Helyi próbához (parancssor: `thinknodes photo NAME IMAGE`): a kép Google nélkül a felhasználó avatarja lesz.
    package func setLocalPhoto(_ data: Data, for name: String, now: Date = Date()) throws {
        guard data.count <= UserPhotos.sizeLimit, UserPhotos.imageType(data) != nil else {
            throw Abort(.unprocessableEntity, reason: "Not a JPEG/PNG/WebP image, or larger than \(UserPhotos.sizeLimit / 1024) KiB.")
        }
        try lock.withLock {
            var settings = try readSettings()
            guard settings.users?.contains(where: { $0.name == name }) == true else { throw Abort(.notFound, reason: "No user named \(name).") }
            try rejectLink(photosDirectory)
            try files.createDirectory(at: photosDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let file = photoFile(name)
            try data.write(to: file, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600, .modificationDate: now], ofItemAtPath: file.path)
            var preferences = settings.preferences ?? [:]
            let current = preferences[name]?.photo
            preferences[name, default: UserPreferences()].photo = max(now.timeIntervalSince1970.rounded(.down), (current ?? 0) + 1)
            settings.preferences = preferences
            try saveSiteSettings(settings)
        }
    }

    /// A felhasználó fotója kiszolgáláshoz (bájtok és fajta); `nil`, ha nincs.
    package func photo(of name: String) throws -> (data: Data, type: String)? {
        guard validUserName(name) else { return nil }
        return try lock.keepingLive {
            guard try readSettings().preferences?[name]?.photo != nil else { return nil }
            try rejectLink(photosDirectory)
            guard let data = try? Data(contentsOf: photoFile(name)), let type = UserPhotos.imageType(data) else { return nil }
            return (data, type)
        }
    }

    /// A fotó megszüntetése kérésre (ikonra váltás nélkül; a tesztekhez és a karbantartáshoz).
    /// A tárolt kép legutóbbi ellenőrzése (a fájl módosítási ideje), ha van kép.
    package func photoChecked(of name: String) -> Date? {
        guard validUserName(name) else { return nil }
        return (try? FileManager.default.attributesOfItem(atPath: photoFile(name).path))?[.modificationDate] as? Date
    }

    package func removePhoto(of name: String) throws {
        try lock.withLock { try clearPhotoLocked(name) }
    }
}

extension SiteSettings {
    /// A felhasználó Google-profilképének címe (`/avatar/<név>?v=…`), ha van.
    package func photoAddress(of name: String) -> String? {
        UserPhotos.address(name: name, stamp: preferences?[name]?.photo)
    }
}
