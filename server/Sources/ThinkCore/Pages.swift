import Foundation
import Vapor

// Oldalsablonok és HTTP-válaszok (a Vaporra épülnek; a rajzolás a ThinkRender modulban van).

package func htmlPage(title: String, body: String, scripts: Bool = false, updates: PageUpdates.Subscription? = nil) -> Response {
    let assets = scripts ? """
        <script defer src="/vendor/vue.js"></script>
        <script defer src="/lib/d3-zoom.js?v=1"></script>
                <script type="module" src="/editor.js?v=129"></script>
        """ : ""
    let live = updates.map { "<meta name=\"thinknodes-updates\" data-id=\"\($0.id)\" content=\"\($0.version)\">" } ?? ""
    return response("""
        <!doctype html>
        <html lang="hu">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>\(escaped(title)) · ThinkNodes</title>
          \(live)
          <link rel="stylesheet" href="/app.css?v=101">
          <script defer src="/site-mode.js"></script>
          \(assets)
        </head>
        <body>\(body)</body>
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
                         value: "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob:; media-src 'self'; connect-src 'self'; frame-src https://www.youtube-nocookie.com; form-action 'self'; base-uri 'none'; frame-ancestors 'none'")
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

package func siteHeader(path: String? = nil, project: String? = nil, user: User?, csrf: String?, actions: String = "", centerAction: String = "", canEdit: Bool = false, editing: Bool = false, showAdminLogout: Bool = false) -> String {
    let parts = path?.split(separator: "/").map(String.init) ?? []
    let base = editing ? "/edit/" : "/"
    // Útvonal: munkalaponként egy gomb a mappa (könyvtár) nevével; a gombok ugyanabban a módban
    // (szerkesztő vagy megtekintő) nyitják meg a munkalapot. Az aktuális munkalap nem link.
    let crumb = parts.indices.map { i in
        let name = parts[i].removingPercentEncoding ?? parts[i]
        let separator = "<span class=\"crumb-sep\" aria-hidden=\"true\">›</span>"
        // Szűk fejlécben (header-fit.js) a név helyett a sorszám látszik; a név a súgóban és az akadálymentes névben marad.
        let label = "<span class=\"crumb-name\">\(escaped(name))</span><span class=\"crumb-number\" aria-hidden=\"true\">\(i + 1)</span>"
        let named = "title=\"\(escaped(name))\" aria-label=\"\(escaped(name))\""
        if i == parts.count - 1 {
            return separator + "<span class=\"\(headerButtonClass) crumb\" aria-current=\"page\" \(named)>\(label)</span>"
        }
        return separator + "<a class=\"\(headerButtonClass) crumb\" \(named) href=\"\(escaped(base + parts[...i].joined(separator: "/")))\">\(label)</a>"
    }.joined()
    let parent = editing && parts.count > 1
        ? "<a class=\"\(headerButtonClass)\" aria-label=\"Szülő munkalap\" title=\"Szülő munkalap\" href=\"/edit/\(parts.dropLast().joined(separator: "/"))\">\(uiIcon("parent-up"))</a>"
        : ""
    let session: String
    if let user, let csrf {
        let logout = (user.role != .admin || showAdminLogout) ? "<button class=\"\(headerButtonClass)\" type=\"submit\" aria-label=\"Kijelentkezés\" title=\"Kijelentkezés\">\(uiIcon("logout"))</button>" : ""
        session = """
            <form method="post" action="/logout" class="account">
              \(csrfInput(csrf))
              \(isTesterName(user.name) ? buttonLink("/login", "Bejelentkezés", symbol: "login", classes: headerButtonClass) : "")
              \(user.role == .admin && user.name.lowercased() == "admin" ? "" : "<span>\(escaped(user.name))</span>")\(logout)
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
    // Projektnapló: minden munkalap fejlécében, a projekt naplójára mutat.
    // A `from` a napló „Vissza” gombjáé: oda tér vissza (szerkesztő vagy megtekintő, az aktuális munkalap).
    let from = path.map { "?from=" + encodeQuery(base + $0) } ?? ""
    // Az élő számláló (Public/log-badge.js) csak bejelentkezve: új bejegyzések · ebből neki szól.
    let live = user != nil && csrf != nil
    let log = parts.first.map { project in
        let name = project.removingPercentEncoding ?? project
        let badge = live ? "<span class=\"log-badge\" data-log-badge=\"\(escaped(name))\" hidden></span>" : ""
        return "<a class=\"\(headerButtonClass) log-link\" href=\"/\(escaped(project))/log\(from)\" title=\"A projekt Logja\" aria-label=\"Log\">\(uiIcon("list"))\(badge)</a>"
    } ?? (live ? "<span class=\"\(headerButtonClass) log-link log-total\" data-log-total hidden title=\"Új bejegyzések a projektek Logjában\">\(uiIcon("list"))<span class=\"log-badge\"></span></span>" : "")
    let logScript = live ? "<script type=\"module\" src=\"/log-badge.js?v=2\"></script>" : ""
    return """
        <\(tag) class="\(navigationClass)"><div class="header-left"><nav aria-label="Fő navigáció" class="breadcrumbs">
          <a class="\(headerButtonClass) brand" href="/"><span class="brand-icon" aria-hidden="true"><span></span><span></span><span></span></span>ThinkNodes</a>
          \(crumb)\(parent)
        </nav></div><div class="header-parent">\(centerAction)</div><div class="header-actions">\(log)\(actions)<div class="header-user">\(session)</div>\(editing ? "" : appearanceActions)</div>\(editing ? appearanceActions : "")</\(tag)><script defer src="/header-fit.js?v=3"></script>\(logScript)
        """
}

