import Foundation
import Vapor

// Oldalsablonok és HTTP-válaszok (a Vaporra épülnek; a rajzolás a ThinkRender modulban van).

/// Közösségi előnézet (Open Graph, X-kártya) a lap fejébe: cím, leírás, abszolút oldal- és képcím.
package struct SocialMeta: Sendable {
    package var title: String
    package var description: String
    package var url: String
    package var image: String
    package var imageWidth = 1200, imageHeight = 630

    package init(title: String, description: String, url: String, image: String, imageWidth: Int = 1200, imageHeight: Int = 630) {
        self.title = title; self.description = description; self.url = url; self.image = image
        self.imageWidth = imageWidth; self.imageHeight = imageHeight
    }

    var tags: String {
        let text = String(description.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(200))
        return [("og:type", "website"), ("og:site_name", "ThinkNodes"), ("og:title", title), ("og:description", text), ("og:url", url),
                ("og:image", image), ("og:image:width", String(imageWidth)), ("og:image:height", String(imageHeight))]
            .map { "<meta property=\"\($0.0)\" content=\"\(escaped($0.1))\">" }.joined(separator: "\n  ")
            + "\n  <meta name=\"twitter:card\" content=\"summary_large_image\">"
            + "\n  <meta name=\"description\" content=\"\(escaped(text))\">"
    }
}

/// A futó szerver változatának jele (a lapok `thinknodes-updates` metájában, `data-build`): a verziószám, a bináris
/// módosítási ideje és a kiszolgált Public mappa tartalma együtt. Frissítés után (új bináris vagy új böngészős fájlok) más
/// lesz; a nyitott lap ebből tudja, hogy a betöltött JS már régi, és újratölt (page-updates.js). Indításkor áll be.
package enum BuildStamp {
    nonisolated(unsafe) package static var current = ""

    package static func compute(publicDirectory: String) -> String {
        var hasher = SHA256()
        hasher.update(data: Data(thinkNodesVersion.utf8))
        if let executable = Bundle.main.executableURL?.resolvingSymlinksInPath(),
           let date = (try? FileManager.default.attributesOfItem(atPath: executable.path))?[.modificationDate] as? Date {
            hasher.update(data: Data(String(date.timeIntervalSince1970).utf8))
        }
        let root = URL(fileURLWithPath: publicDirectory, isDirectory: true).standardizedFileURL
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])?
            .compactMap { $0 as? URL }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .map { $0.standardizedFileURL.path }
            .sorted() ?? []
        for path in files {
            hasher.update(data: Data(path.dropFirst(root.path.count).utf8))
            if let data = FileManager.default.contents(atPath: path) { hasher.update(data: data) }
        }
        return hasher.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}

/// `footer`: a lábléc a verziószámmal (`thinkNodesVersion`, Version.swift); a szerkesztőben nincs.
/// `noScript`: ha a böngészőben nincs JavaScript, az oldal azonnal erre a címre ugrik (`<noscript>` a fejben, meta refresh –
/// szkript nélkül is működik); a szerkesztő így a lap megtekintőjére küldi a JS nélküli látogatót.
package func htmlPage(title: String, body: String, scripts: Bool = false, updates: PageUpdates.Subscription? = nil, social: SocialMeta? = nil,
                      footer: Bool = true, noScript: String? = nil) -> Response {
    let assets = scripts ? """
        <script defer src="/vendor/vue.js"></script>
        <script defer src="/lib/d3-zoom.js?v=1"></script>
                <script type="module" src="/editor.js?v=453"></script>
        """ : ""
    let live = updates.map { "<meta name=\"thinknodes-updates\" data-id=\"\($0.id)\" content=\"\($0.version)\" data-build=\"\(BuildStamp.current)\">" } ?? ""
    return response("""
        <!doctype html>
        <html lang="hu">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>\(escaped(title)) · ThinkNodes</title>
          \(social?.tags ?? "")
          \(live)
          \(noScript.map { "<noscript><meta http-equiv=\"refresh\" content=\"0; url=\(escaped($0))\"></noscript>" } ?? "")
          <link rel="icon" href="/favicon.svg" type="image/svg+xml">
          <link rel="icon" href="/favicon-32.png" sizes="32x32" type="image/png">
          <link rel="apple-touch-icon" href="/apple-touch-icon.png">
          <script src="/site-mode.js?v=2"></script>
          <link rel="stylesheet" href="/app.css?v=289">
          \(assets)
        </head>
        <body>\(body)\(footer ? "<footer class=\"site-footer\">ThinkNodes \(thinkNodesVersion)</footer>" : "")</body>
        </html>
        """, type: "text/html; charset=utf-8")
}

/// `Content-Disposition` letöltéshez; nem ASCII névnél tartalék név + UTF-8 név.
package func attachmentDisposition(_ filename: String) -> String {
    let encoded = filename.utf8.map { byte in
        switch byte {
        case 48...57, 65...90, 97...122, 45, 46, 95: String(UnicodeScalar(byte))
        default: String(format: "%%%02X", byte)
        }
    }.joined()
    let fallback = encoded.contains("%") ? "munkalap." + (filename.split(separator: ".").last.map(String.init) ?? "txt") : encoded
    return "attachment; filename=\"\(fallback)\"; filename*=UTF-8''\(encoded)"
}

package func response(_ content: String, type: String, filename: String? = nil) -> Response {
    var headers: HTTPHeaders = ["Content-Type": type, "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"]
    headers.replaceOrAdd(name: "Content-Security-Policy",
                         value: "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; media-src 'self'; connect-src 'self'; frame-src 'self' https://www.youtube-nocookie.com; form-action 'self'; base-uri 'none'; frame-ancestors 'none'")
    if let filename {
        headers.replaceOrAdd(name: "Content-Disposition", value: attachmentDisposition(filename))
    }
    return Response(status: .ok, headers: headers, body: .init(string: content))
}

package func csrfInput(_ token: String) -> String {
    "<input type=\"hidden\" name=\"csrf\" value=\"\(escaped(token))\">"
}

package let headerButtonClass = "button header-button"

package func buttonLink(_ url: String, _ label: String, symbol: String, classes: String) -> String {
    "<a class=\"\(classes)\" href=\"\(escaped(url))\">\(uiIcon(symbol))\(escaped(label))</a>"
}

/// A közös fejléc minden oldalon: bal szélen a ThinkNodes, az útvonal és a navigáció (Vissza / Fel), jobb szélen a
/// műveletek, a fiók, majd legszélén az Admin és a megjelenés (világos / sötét). `back`: a Vissza gomb címe (pl. a Log
/// oldalán: ahonnan jött); a szerkesztőben a Vissza gombot a szerkesztő szkriptje kezeli.
/// A fejléc felhasználó-gombja: avatar és név, a Fiókom oldalra (avatar, szín, jelszó). A tesztmód „Tester” látogatójának
/// nincs fiókja: nála csak a név látszik.
private func accountLink(_ user: User) -> String {
    let name = "<span>\(escaped(user.name))</span>"
    if isTesterName(user.name) { return name }
    let avatar = avatarMarkup(user.avatar ?? 1, color: user.color ?? "currentColor", photo: UserPhotos.address(name: user.name, stamp: user.photo),
                              classes: "avatar-symbol account-avatar")
    // Piros jelvény: az olvasatlan Log-bejegyzések és csevegés-említések száma minden projektből (log-badge.js postafiók;
    // szkript nélkül nincs).
    let badge = "<b class=\"log-badge account-badge\" data-log-total hidden></b>"
    return "<a class=\"\(headerButtonClass) account-link\" href=\"/account\" title=\"Fiókom: olvasatlan üzenetek, avatar, szín, jelszó\" aria-label=\"Fiókom · \(escaped(user.name))\">\(avatar)\(name)\(badge)</a>"
}

package func siteHeader(path: String? = nil, project: String? = nil, user: User?, csrf: String?, actions: String = "", centerAction: String = "", canEdit: Bool = false, editing: Bool = false, showAdminLogout: Bool = false, back: String? = nil, up: String? = nil, labels: [String]? = nil, here: String? = nil, main: String? = nil, steps: String = "", next: String? = nil) -> String {
    let parts = path?.split(separator: "/").map(String.init) ?? []
    // Útvonal: mappánként egy gomb a mappa nevével; a gomb a mappa oldaltérképét nyitja (`/mappa/?map`, a szerkesztőben is).
    // Az aktuális mappa / lap az oldaltérképen nem link; más nézetben (szerkesztő, Log, régi
    // lapoldal) a `here` címre visz: a mappa oldaltérképére, mint a szerkesztő bezárás (X) gombja.
    // `main`: a mappa főlapjának címe a szerkesztőben – az útvonal utolsó eleme ⦿ jellel (mint az oldaltérképen); ilyenkor a
    // mappa gombja sima link.
    var crumb = parts.indices.map { i in
        // A gomb felirata a megjelenített név (`labels`: a mappák címe, a lap címe), hiányában a fizikai név.
        let name = labels.flatMap { i < $0.count ? $0[i] : nil } ?? parts[i].removingPercentEncoding ?? parts[i]
        let separator = "<span class=\"crumb-sep\" aria-hidden=\"true\">›</span>"
        // Szűk fejlécben (header-fit.js) a név helyett a sorszám látszik; a név a súgóban és az akadálymentes névben marad.
        let label = "<span class=\"crumb-name\">\(escaped(name))</span><span class=\"crumb-number\" aria-hidden=\"true\">\(i + 1)</span>"
        let named = "title=\"\(escaped(name))\" aria-label=\"\(escaped(name))\""
        if i == parts.count - 1, main == nil {
            if let here {
                return separator + "<a class=\"\(headerButtonClass) crumb\" aria-current=\"location\" \(named) href=\"\(escaped(here))\">\(label)</a>"
            }
            return separator + "<span class=\"\(headerButtonClass) crumb\" aria-current=\"page\" \(named)>\(label)</span>"
        }
        return separator + "<a class=\"\(headerButtonClass) crumb\" \(named) href=\"\(escaped("/" + parts[...i].joined(separator: "/") + "/?map"))\">\(label)</a>"
    }.joined()
    if let main, let here {
        let name = escaped(main)
        crumb += "<span class=\"crumb-sep\" aria-hidden=\"true\">›</span><a class=\"\(headerButtonClass) crumb\" aria-current=\"location\" title=\"Főlap: \(name)\" aria-label=\"Főlap: \(name)\" href=\"\(escaped(here))\"><span class=\"crumb-name\">⦿ \(name)</span><span class=\"crumb-number\" aria-hidden=\"true\">⦿</span></a>"
    }
    // „Vissza” csak a nem szerkesztő lapokon van (`back`); a szerkesztőben 2026-12-15-én megszűnt. „Fel” (`up`): a
    // szülőmappa főlapja a szerkesztőben.
    let backButton = back.map { "<a class=\"\(headerButtonClass) nav-back\" href=\"\(escaped($0))\" aria-label=\"Vissza\" title=\"Vissza\">\(uiIcon("left"))</a>" } ?? ""
    // Fel a szerkesztőben: a szülőmappa (főlapja) – csak almappában; a projekt (legfelső) mappájában nincs.
    let parent = backButton + (editing
        ? up.map { "<a class=\"\(headerButtonClass) nav-up\" data-nav-up aria-label=\"Fel\" title=\"Fel: a szülőmappa\" href=\"\(escaped($0))\">\(uiIcon("parent-up"))</a>" } ?? ""
        : up.map { "<a class=\"\(headerButtonClass) nav-up\" href=\"\(escaped($0))\" aria-label=\"Fel\" title=\"Fel: a szülőmappa\">\(uiIcon("parent-up"))</a>" } ?? "")
    // Jobbról balra: Kijelentkezés (tesztfelhasználónál a helyén a Bejelentkezés), a felhasználó gombja, Admin – kis rés –,
    // világos / sötét mód, majd a többi. A Kijelentkezés felirata keskeny (mobil) nézetben elmarad, csak az ikon látszik
    // (app.css `.account span`); két soros (mobil) módban az Admin az első sor jobb szélére kerül (app.css `.stacked`).
    let session: String
    if let user, let csrf {
        let tester = isTesterName(user.name)
        let logout = tester ? "" : "<button class=\"\(headerButtonClass) logout-button\" type=\"submit\" aria-label=\"Kijelentkezés\" title=\"Kijelentkezés\">\(uiIcon("logout"))<span>Kijelentkezés</span></button>"
        session = """
            <form method="post" action="/logout" class="account">
              \(csrfInput(csrf))
              \(accountLink(user))\(logout)
              \(tester ? buttonLink("/login", "Bejelentkezés", symbol: "login", classes: headerButtonClass) : "")
            </form>
            """
    } else {
        // Belépés után vissza ide: `next` (az oldal címe), hiányában a `path` mappájának oldaltérképe.
        let target = next ?? path.map { "/" + $0 + "/?map" }
        session = buttonLink("/login" + (target.map { "?next=" + encodeQuery($0) } ?? ""), "Bejelentkezés", symbol: "login", classes: headerButtonClass)
    }
    // Minden oldalon a főoldal kék fejléce (azonos méret és elrendezés), csak a szerkesztőé más (a vászon fölött lebegő sor).
    let tag = editing ? "div" : "header"
    // Admin gomb; jelvény mutatja, hány adminisztrátori jelzés (AdminMessage) vár, pl. új hozzáférés-kérelem.
    let waiting = user?.adminMessages ?? 0
    let badge = waiting > 0 ? "<span class=\"admin-badge\" title=\"\(waiting) elintézendő jelzés\"><span class=\"visually-hidden\">, </span>\(waiting > 99 ? "99+" : String(waiting))<span class=\"visually-hidden\"> elintézendő jelzés</span></span>" : ""
    let admin = user?.role == .admin
        ? "<a class=\"\(headerButtonClass) admin-link\" href=\"/admin\(waiting > 0 ? "#admin-messages" : "")\">\(uiIcon("settings"))Admin\(badge)</a>"
            // A jelvény a többi nyitott lapon is frissül, ha az Admin oldalt megnyitják (admin-link-sync.js).
            + "<script type=\"module\" src=\"/admin-link-sync.js?v=1\"></script>" : ""
    // Névtér-azonosító (Public/ui-names.js): csak bejelentkezett adminoknak.
    let names = user?.role == .admin ? """
        <button type="button" class="\(headerButtonClass) ui-names-toggle" data-ui-names aria-pressed="false" aria-label="Névtér-azonosító" title="Névtér-azonosító: az elemek neve és class-a">\(uiIcon("namespace"))</button><script defer src="/ui-names.js?v=2"></script>
        """ : ""
    let appearanceActions = """
        <div class="header-appearance">
          \(names)<button type="button" class="\(headerButtonClass)" data-site-mode-picker data-mode="auto" aria-label="Megjelenés: automatikus">\(uiIcon("display-auto"))</button>
        </div>
        """
    let navigationClass = editing ? "worksheet-nav" : "site-header"
    // A Log gombja nincs a fejlécben (a Log az oldaltérképről és a projektkártyák jelvényéről érhető el); az élő
    // számláló szkriptje (log-badge.js) marad, az frissíti a kártyák Log-jelvényét.
    let live = user != nil && csrf != nil
    let logScript = live ? "<script type=\"module\" src=\"/log-badge.js?v=4\"></script>" : ""
    // A szerkesztőben a vászonmenü (hamburger) gombjának helye már a szerver HTML-jében megvan (azonos ikonnal, inaktívan):
    // a szerkesztő betöltésekor így nem ugrik el a ThinkNodes gomb; amint a valódi gomb megjelenik, ez eltűnik (app.css).
    let menuPlaceholder = editing ? "<span class=\"\(headerButtonClass) sidebar-placeholder\" aria-hidden=\"true\">\(uiIcon("canvas-menu"))</span>" : ""
    return """
        <\(tag) class="\(navigationClass)">\(menuPlaceholder)<div class="header-left"><nav aria-label="Fő navigáció" class="breadcrumbs">
          <a class="\(headerButtonClass) brand" href="/"><span class="brand-icon" aria-hidden="true"><span></span><span></span><span></span></span>ThinkNodes</a>
          \(crumb)\(parent)
        </nav>\(steps)</div><div class="header-parent">\(centerAction)</div><div class="header-actions">\(actions)\(appearanceActions)<div class="header-user">\(admin)\(session)</div></div></\(tag)><script defer src="/header-fit.js?v=4"></script>\(logScript)
        """
}

