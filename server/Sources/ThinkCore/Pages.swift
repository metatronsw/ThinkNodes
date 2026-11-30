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

/// `footer`: a lábléc a verziószámmal (`thinkNodesVersion`, Version.swift); a szerkesztőben nincs.
package func htmlPage(title: String, body: String, scripts: Bool = false, updates: PageUpdates.Subscription? = nil, social: SocialMeta? = nil,
                      footer: Bool = true) -> Response {
    let assets = scripts ? """
        <script defer src="/vendor/vue.js"></script>
        <script defer src="/lib/d3-zoom.js?v=1"></script>
                <script type="module" src="/editor.js?v=137"></script>
        """ : ""
    let live = updates.map { "<meta name=\"thinknodes-updates\" data-id=\"\($0.id)\" content=\"\($0.version)\">" } ?? ""
    return response("""
        <!doctype html>
        <html lang="hu">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>\(escaped(title)) · ThinkNodes</title>
          \(social?.tags ?? "")
          \(live)
          <link rel="icon" href="/favicon.svg" type="image/svg+xml">
          <link rel="icon" href="/favicon-32.png" sizes="32x32" type="image/png">
          <link rel="apple-touch-icon" href="/apple-touch-icon.png">
          <link rel="stylesheet" href="/app.css?v=118">
          <script defer src="/site-mode.js"></script>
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
                         value: "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob:; media-src 'self'; connect-src 'self'; frame-src 'self' https://www.youtube-nocookie.com; form-action 'self'; base-uri 'none'; frame-ancestors 'none'")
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
/// nincs fiókja: nála csak a név látszik. Az „admin” nevű adminnál a név nem látszik (az Admin gomb mellette van).
private func accountLink(_ user: User) -> String {
    let name = user.role == .admin && user.name.lowercased() == "admin" ? "" : "<span>\(escaped(user.name))</span>"
    if isTesterName(user.name) { return name }
    let avatar = avatarSymbol(user.avatar ?? 1, color: user.color ?? "currentColor", classes: "avatar-symbol account-avatar")
    return "<a class=\"account-link\" href=\"/account\" title=\"Fiókom: avatar, szín, jelszó\" aria-label=\"Fiókom · \(escaped(user.name))\">\(avatar)\(name)</a>"
}

package func siteHeader(path: String? = nil, project: String? = nil, user: User?, csrf: String?, actions: String = "", centerAction: String = "", canEdit: Bool = false, editing: Bool = false, showAdminLogout: Bool = false, back: String? = nil, up: String? = nil, labels: [String]? = nil, here: String? = nil) -> String {
    let parts = path?.split(separator: "/").map(String.init) ?? []
    let base = editing ? "/edit/" : "/"
    // Útvonal: mappánként egy gomb a mappa nevével; a gomb a mappa oldaltérképét nyitja (a szerkesztőben is:
    // docs/sitemap-plan.md). Az aktuális mappa / lap az oldaltérképen nem link; más nézetben (szerkesztő, Log, régi
    // lapoldal) a `here` címre visz: a mappa oldaltérképére, mint a szerkesztő bezárás (X) gombja.
    let crumb = parts.indices.map { i in
        // A gomb felirata a megjelenített név (`labels`: a mappák címe, a lap címe), hiányában a fizikai név.
        let name = labels.flatMap { i < $0.count ? $0[i] : nil } ?? parts[i].removingPercentEncoding ?? parts[i]
        let separator = "<span class=\"crumb-sep\" aria-hidden=\"true\">›</span>"
        // Szűk fejlécben (header-fit.js) a név helyett a sorszám látszik; a név a súgóban és az akadálymentes névben marad.
        let label = "<span class=\"crumb-name\">\(escaped(name))</span><span class=\"crumb-number\" aria-hidden=\"true\">\(i + 1)</span>"
        let named = "title=\"\(escaped(name))\" aria-label=\"\(escaped(name))\""
        if i == parts.count - 1 {
            if let here {
                return separator + "<a class=\"\(headerButtonClass) crumb\" aria-current=\"location\" \(named) href=\"\(escaped(here))\">\(label)</a>"
            }
            return separator + "<span class=\"\(headerButtonClass) crumb\" aria-current=\"page\" \(named)>\(label)</span>"
        }
        return separator + "<a class=\"\(headerButtonClass) crumb\" \(named) href=\"\(escaped("/" + parts[...i].joined(separator: "/")))\">\(label)</a>"
    }.joined()
    // Szerkesztő: „Vissza” (az előző oldal a böngésző előzményeiből; a szerkesztő szkriptje kezeli, mentés után) és „Fel”
    // (a szülő munkalap a szerkesztőben: a mappa főlapja, főlapnál a szülőmappa főlapja; a projekt főlapjánál nincs gomb).
    let backButton = editing
        ? "<button type=\"button\" class=\"\(headerButtonClass) nav-back\" data-nav-back aria-label=\"Vissza\" title=\"Vissza az előző oldalra\">\(uiIcon("left"))</button>"
        : back.map { "<a class=\"\(headerButtonClass) nav-back\" href=\"\(escaped($0))\" aria-label=\"Vissza\" title=\"Vissza\">\(uiIcon("left"))</a>" } ?? ""
    let parent = backButton + (editing
        ? (parts.count > 1
            ? "<a class=\"\(headerButtonClass) nav-up\" data-nav-up aria-label=\"Fel\" title=\"Fel: a szülő munkalap\" href=\"/edit/\(parts.dropLast().joined(separator: "/"))\">\(uiIcon("parent-up"))</a>"
            : "")
        : up.map { "<a class=\"\(headerButtonClass) nav-up\" href=\"\(escaped($0))\" aria-label=\"Fel\" title=\"Fel: a szülőmappa\">\(uiIcon("parent-up"))</a>" } ?? "")
    let session: String
    if let user, let csrf {
        let logout = (user.role != .admin || showAdminLogout) ? "<button class=\"\(headerButtonClass)\" type=\"submit\" aria-label=\"Kijelentkezés\" title=\"Kijelentkezés\">\(uiIcon("logout"))</button>" : ""
        session = """
            <form method="post" action="/logout" class="account">
              \(csrfInput(csrf))
              \(isTesterName(user.name) ? buttonLink("/login", "Bejelentkezés", symbol: "login", classes: headerButtonClass) : "")
              \(accountLink(user))\(logout)
            </form>
            """
    } else {
        session = buttonLink("/login" + (path.map { "?next=/\($0)" } ?? ""), "Bejelentkezés", symbol: "login", classes: headerButtonClass)
    }
    let tag = path == nil ? "header" : "div"
    // Admin gomb; jelvény mutatja, hány adminisztrátori jelzés (AdminMessage) vár, pl. új hozzáférés-kérelem.
    let waiting = user?.adminMessages ?? 0
    let badge = waiting > 0 ? "<span class=\"admin-badge\" title=\"\(waiting) elintézendő jelzés\"><span class=\"visually-hidden\">, </span>\(waiting > 99 ? "99+" : String(waiting))<span class=\"visually-hidden\"> elintézendő jelzés</span></span>" : ""
    let admin = user?.role == .admin
        ? "<a class=\"\(headerButtonClass) admin-link\" href=\"/admin\(waiting > 0 ? "#admin-messages" : "")\">\(uiIcon("settings"))Admin\(badge)</a>" : ""
    // Névtér-azonosító (Public/ui-names.js): csak bejelentkezett adminoknak.
    let names = user?.role == .admin ? """
        <button type="button" class="\(headerButtonClass) ui-names-toggle" data-ui-names aria-pressed="false" aria-label="Névtér-azonosító" title="Névtér-azonosító: az elemek neve és class-a">\(uiIcon("namespace"))</button><script defer src="/ui-names.js?v=2"></script>
        """ : ""
    let appearanceActions = """
        <div class="header-appearance">
          <button type="button" class="\(headerButtonClass)" data-site-mode-picker data-mode="auto" aria-label="Megjelenés: automatikus">\(uiIcon("display-auto"))</button>
          \(names)\(admin)
        </div>
        """
    let navigationClass = path == nil ? "site-header" : "worksheet-nav"
    // A Log gombja nincs a fejlécben (a Log az oldaltérképről és a projektkártyák jelvényéről érhető el); az élő
    // számláló szkriptje (log-badge.js) marad, az frissíti a kártyák Log-jelvényét.
    let live = user != nil && csrf != nil
    let logScript = live ? "<script type=\"module\" src=\"/log-badge.js?v=2\"></script>" : ""
    return """
        <\(tag) class="\(navigationClass)"><div class="header-left"><nav aria-label="Fő navigáció" class="breadcrumbs">
          <a class="\(headerButtonClass) brand" href="/"><span class="brand-icon" aria-hidden="true"><span></span><span></span><span></span></span>ThinkNodes</a>
          \(crumb)\(parent)
        </nav></div><div class="header-parent">\(centerAction)</div><div class="header-actions">\(actions)<div class="header-user">\(session)</div>\(editing ? "" : appearanceActions)</div>\(editing ? appearanceActions : "")</\(tag)><script defer src="/header-fit.js?v=4"></script>\(logScript)
        """
}

