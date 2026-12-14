import Foundation
import Testing
import VaporTesting
@testable import ThinkCore
@testable import ThinkNodes

// Google-profilkép mint avatar (UserPhotos.swift, docs/google-avatar-plan.md).

private let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 7, count: 60)
private let otherJpeg = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 9, count: 60)
private let picture = "https://lh3.googleusercontent.com/a/ACg8ocK-anna=s96-c"

@Test func googlePictureAddressIsChecked() {
    #expect(GoogleSignIn.acceptedPicture(picture) == picture)
    #expect(GoogleSignIn.acceptedPicture("http://lh3.googleusercontent.com/a/x") == nil)
    #expect(GoogleSignIn.acceptedPicture("https://evil.example/a.png") == nil)
    #expect(GoogleSignIn.acceptedPicture("https://googleusercontent.com.evil.example/a.png") == nil)
    #expect(GoogleSignIn.acceptedPicture("https://user@lh3.googleusercontent.com/a") == nil)
    #expect(GoogleSignIn.acceptedPicture("https://lh3.googleusercontent.com/" + String(repeating: "a", count: 1000)) == nil)
    #expect(GoogleSignIn.photoAddress(picture) == "https://lh3.googleusercontent.com/a/ACg8ocK-anna=s128-c")
    #expect(GoogleSignIn.photoAddress("https://lh3.googleusercontent.com/a/xyz") == "https://lh3.googleusercontent.com/a/xyz=s128-c")
    #expect(UserPhotos.imageType(jpeg) == "image/jpeg")
    #expect(UserPhotos.imageType(Data("<svg/>".utf8)) == nil)
    #expect(UserPhotos.address(name: "anna", stamp: 12.0) == "/avatar/anna?v=12")
    #expect(UserPhotos.address(name: "anna", stamp: nil) == nil)
}

/// 2026-12-14: a korábban (fotó nélkül) választott ikon nem akadály – a Google-fiókhoz kötött felhasználó magától a
/// profilképét kapja; csak az marad ikonnal, aki a fotó helyett választott ikont (`photoOff`).
@Test func earlierIconDoesNotBlockGooglePhoto() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-photo-icon-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "bela", role: .editor, passwordHash: nil, google: "bela@example.com")
    try store.assignAvatar(7, to: "bela")
    let download = try #require(try store.recordGooglePicture(name: "bela", picture: picture))
    #expect(download.reason == .automatic)
    #expect(try store.storePhoto(jpeg, for: download))
    #expect(try store.user(named: "bela")?.photo != nil)
    // Jelszavas belépés (képcím nélkül, a tárolt címmel): friss fotónál nincs teendő.
    #expect(try store.recordGooglePicture(name: "bela", picture: nil) == nil)
    // A fotó helyett ikon: marad az ikon.
    try store.assignAvatar(3, to: "bela")
    #expect(try store.recordGooglePicture(name: "bela", picture: nil) == nil)
}

@Test func photoFollowsGoogleAndIconChoice() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-photo-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    try store.setUser(name: "anna", role: .editor, passwordHash: nil, google: "anna@example.com")
    // Google-fiók nélkül nincs kép.
    #expect(try store.recordGooglePicture(name: "admin", picture: picture) == nil)

    // Első belépés: a fotó magától lesz az avatar.
    let first = try #require(try store.recordGooglePicture(name: "anna", picture: picture))
    #expect(first.reason == .automatic)
    #expect(try store.user(named: "anna")?.googlePicture == picture)
    #expect(throws: Abort.self) { try store.storePhoto(Data("nem kép".utf8), for: first) }
    #expect(throws: Abort.self) { try store.storePhoto(jpeg + Data(count: UserPhotos.sizeLimit), for: first) }
    let now = Date()
    #expect(try store.storePhoto(jpeg, for: first, now: now))
    let stamp = try #require(try store.user(named: "anna")?.photo)
    #expect(try store.photo(of: "anna")?.type == "image/jpeg")
    #expect(try store.photo(of: "anna")?.data == jpeg)
    #expect(try store.photo(of: "../anna") == nil)

    // Ugyanaz a cím, friss kép: nincs letöltés; 30 nap után újra ellenőrzi, változatlan képnél nincs új időbélyeg.
    #expect(try store.recordGooglePicture(name: "anna", picture: picture, now: now) == nil)
    let later = now.addingTimeInterval(UserPhotos.refreshAge + 60)
    let check = try #require(try store.recordGooglePicture(name: "anna", picture: picture, now: later))
    #expect(check.reason == .refresh)
    #expect(try !store.storePhoto(jpeg, for: check, now: later))
    #expect(try store.user(named: "anna")?.photo == stamp)
    #expect(try store.recordGooglePicture(name: "anna", picture: picture, now: later) == nil)
    // Új képcím: új kép, nagyobb időbélyeg.
    let changed = picture.replacingOccurrences(of: "anna", with: "anna2")
    let refresh = try #require(try store.recordGooglePicture(name: "anna", picture: changed, now: later))
    #expect(refresh.reason == .refresh)
    // A régi címről érkező (elavult) letöltés nem mentődik.
    #expect(try !store.storePhoto(otherJpeg, for: check, now: later))
    #expect(try store.storePhoto(otherJpeg, for: refresh, now: later))
    #expect(try #require(try store.user(named: "anna")?.photo) > stamp)

    // Ikon választása: a fotó megszűnik, és a következő belépés sem kapcsolja vissza.
    try store.assignAvatar(5, to: "anna")
    #expect(try store.user(named: "anna")?.photo == nil)
    #expect(try store.photo(of: "anna") == nil)
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent(".avatars/anna.img").path))
    #expect(try store.recordGooglePicture(name: "anna", picture: changed) == nil)
    // Az elkésett automatikus letöltés sem írja felül az ikont.
    #expect(try !store.storePhoto(jpeg, for: PhotoDownload(name: "anna", picture: changed, reason: .automatic)))
    // Kérésre (Fiókom) visszajön.
    let requested = try #require(try store.requestGooglePhoto(name: "anna"))
    #expect(requested.reason == .requested)
    #expect(try store.storePhoto(jpeg, for: requested))
    #expect(try store.user(named: "anna")?.photo != nil)
    #expect(try store.user(named: "anna")?.avatar == 5)

    // Szerepkörváltás (változatlan Google-fiók): a kép marad; leválasztás: a kép és a cím is törlődik.
    try store.setUser(name: "anna", role: .guest, passwordHash: nil)
    #expect(try store.user(named: "anna")?.googlePicture == changed)
    #expect(try store.photo(of: "anna") != nil)
    try store.setUser(name: "anna", role: .guest, passwordHash: nil, google: .some(nil))
    #expect(try store.user(named: "anna")?.googlePicture == nil)
    #expect(try store.photo(of: "anna") == nil)
    #expect(try store.requestGooglePhoto(name: "anna") == nil)

    // Felhasználó törlése: a kép is törlődik.
    try store.setUser(name: "bela", role: .editor, passwordHash: nil, google: "bela@example.com")
    let bela = try #require(try store.recordGooglePicture(name: "bela", picture: picture))
    #expect(try store.storePhoto(jpeg, for: bela))
    try store.removeUser(named: "bela")
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent(".avatars/bela.img").path))
}

private func googleToken(_ claims: [String: Any]) throws -> String {
    let payload = try JSONSerialization.data(withJSONObject: claims)
    return "e30." + GoogleSignIn.base64URL(payload) + ".alairas"
}

private func queryValue(_ name: String, in url: String) -> String? {
    URLComponents(string: url)?.queryItems?.first { $0.name == name }?.value
}

@Test func googleSignInDownloadsThePhoto() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-photo-http-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setUser(name: "anna", role: .editor, passwordHash: nil, google: "anna@example.com")
    let fetched = PhotoFetchLog()
    var google = GoogleSignIn(clientID: "kliens", clientSecret: "titok") { _, form in form["code"] ?? "" }
    google.fetchPicture = { _, address in
        fetched.add(address)
        return jpeg
    }
    let host: HTTPHeaders = ["Host": "localhost:8080"]
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false, google: google) }) { app in
        let browser = try app.testing()
        let started = try await get(browser, "/login/google", headers: host)
        let location = try #require(started.headers.first(name: .location))
        #expect(queryValue("scope", in: location) == "openid email profile")
        let token = try googleToken(["iss": "https://accounts.google.com", "aud": "kliens", "exp": Date().timeIntervalSince1970 + 600,
                                     "nonce": try #require(queryValue("nonce", in: location)), "email": "anna@example.com",
                                     "email_verified": true, "picture": picture])
        var headers = host
        headers.add(name: "Cookie", value: try cookie(started))
        let done = try await get(browser, "/login/google/callback?state=\(try #require(queryValue("state", in: location)))&code=\(token)", headers: headers)
        #expect(done.status == .seeOther)
        let session = try cookie(done)
        // A letöltés a háttérben fut.
        var stamp: Double?
        for _ in 0..<100 {
            stamp = try store.user(named: "anna")?.photo
            if stamp != nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(stamp != nil)
        #expect(fetched.addresses == ["https://lh3.googleusercontent.com/a/ACg8ocK-anna=s128-c"])

        // A kép csak bejelentkezve kérhető le.
        let address = try #require(UserPhotos.address(name: "anna", stamp: stamp))
        #expect(try await get(browser, address).status == .notFound)
        let image = try await get(browser, address, headers: ["Cookie": session])
        #expect(image.status == .ok)
        #expect(image.headers.first(name: .contentType) == "image/jpeg")
        #expect(image.headers.first(name: .cacheControl)?.contains("immutable") == true)
        #expect(image.headers.first(name: "X-Content-Type-Options") == "nosniff")
        #expect(Data(image.body.readableBytesView) == jpeg)
        #expect(try await get(browser, "/avatar/admin", headers: ["Cookie": session]).status == .notFound)
    }
}

/// Hozzáférés-kérés Google-lal: a kérelem megőrzi a profilkép címét, jóváhagyáskor az új fiók avatarja lesz.
@Test func accessRequestCarriesThePicture() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-photo-request-\(UUID().uuidString)")
    let store = try WorksheetStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    try store.setUser(name: "admin", role: .admin, passwordHash: try Bcrypt.hash("titkos-jelszo", cost: 4))
    try store.setSettings(SiteSettings(googleAccess: GoogleAccess(requests: true, domains: [])))
    let fetched = PhotoFetchLog()
    var google = GoogleSignIn(clientID: "kliens", clientSecret: "titok") { _, form in form["code"] ?? "" }
    google.fetchPicture = { _, address in
        fetched.add(address)
        return jpeg
    }
    let host: HTTPHeaders = ["Host": "localhost:8080"]
    try await withApp(configure: { app in configure(app, store: store, secureCookies: false, google: google) }) { app in
        let browser = try app.testing()
        let started = try await get(browser, "/login/google", headers: host)
        let location = try #require(started.headers.first(name: .location))
        let token = try googleToken(["iss": "https://accounts.google.com", "aud": "kliens", "exp": Date().timeIntervalSince1970 + 600,
                                     "nonce": try #require(queryValue("nonce", in: location)), "email": "uj@example.com",
                                     "email_verified": true, "picture": picture])
        var headers = host
        headers.add(name: "Cookie", value: try cookie(started))
        let back = try await get(browser, "/login/google/callback?state=\(try #require(queryValue("state", in: location)))&code=\(token)", headers: headers)
        #expect(back.headers.first(name: .location) == "/login/request")
        let session = try cookie(back)
        let page = try await get(browser, "/login/request", headers: ["Cookie": session])
        let csrf = try #require(page.body.string.firstMatch(of: /name="csrf" value="([^"]+)"/)?.1)
        struct Request: Content { var name: String; var csrf: String }
        let sent = try await browser.sendRequest(.POST, "/login/request", headers: ["Cookie": session]) { request in
            try request.content.encode(Request(name: "uj", csrf: String(csrf)), as: .urlEncodedForm)
        }
        #expect(sent.status == .seeOther)
        #expect(try store.accessRequests().pending.first?.picture == picture)
        #expect(fetched.addresses.isEmpty)

        let adminUser = try #require(try store.user(named: "admin"))
        _ = try store.open(try WorksheetPath(["main"]), user: adminUser)
        let admin = try await login(browser, name: "admin", password: "titkos-jelszo", path: "main")
        struct Approve: Content { var email: String; var name: String; var role: Role; var action: String; var csrf: String }
        let approved = try await browser.sendRequest(.POST, "/admin/requests", headers: ["Cookie": admin.cookie]) { request in
            try request.content.encode(Approve(email: "uj@example.com", name: "uj", role: .editor, action: "approve", csrf: admin.csrf), as: .urlEncodedForm)
        }
        #expect(approved.status == .seeOther)
        var stamp: Double?
        for _ in 0..<100 {
            stamp = try store.user(named: "uj")?.photo
            if stamp != nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(stamp != nil)
        #expect(try store.user(named: "uj")?.googlePicture == picture)
    }
}

private final class PhotoFetchLog: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [String] = []
    func add(_ address: String) { lock.withLock { list.append(address) } }
    var addresses: [String] { lock.withLock { list } }
}
