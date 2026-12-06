import Foundation
import ThinkTrack
import Vapor

/// Jelszópróbák korlátja (CODEX B8): a bejelentkezésen és a lapok / prezentációk / csomagok feloldásán. Csak a sikertelen
/// próba számít: címenként 10 / perc, célonként (felhasználónév, lap) 20 / perc, egyszerre legfeljebb ennyi. Elfogyott
/// keretnél a jelszót a szerver meg sem vizsgálja (a bcrypt sem fut), a válasz 429. A cím a kapcsolat távoli címe
/// (a szerver közvetlenül, TLS-sel fogadja a kéréseket); fordított proxy mögött (`--trust-proxy`, `trustProxy`) a
/// helyi / magánhálózati címről jövő kérésnél az `X-Forwarded-For` utolsó tagja (clientAddress).
final class PasswordAttempts: Sendable {
    static let message = "Túl sok sikertelen próbálkozás; várj egy percet, és próbáld újra."
    private let byAddress: TrackRateLimiter
    private let byTarget: TrackRateLimiter
    private let trustProxy: Bool

    init(perAddress: Double = 10, perTarget: Double = 20, trustProxy: Bool = false) {
        byAddress = TrackRateLimiter(perMinute: perAddress, burst: perAddress)
        byTarget = TrackRateLimiter(perMinute: perTarget, burst: perTarget)
        self.trustProxy = trustProxy
    }

    private func address(_ req: Request) -> String { Self.clientAddress(req, trustProxy: trustProxy) }

    /// A kliens címe: a kapcsolaté; `trustProxy` esetén, ha a kapcsolat helyi gépről vagy magánhálózatról jön (a proxy),
    /// az `X-Forwarded-For` utolsó, nem üres tagja (a proxy ezt fűzi hozzá; a korábbiakat a kliens is írhatta volna).
    static func clientAddress(_ req: Request, trustProxy: Bool) -> String {
        clientAddress(remote: req.remoteAddress?.ipAddress, forwarded: req.headers["X-Forwarded-For"], trustProxy: trustProxy)
    }
    static func clientAddress(remote: String?, forwarded: [String], trustProxy: Bool) -> String {
        let remote = remote ?? "?"
        guard trustProxy, isLocalOrPrivate(remote),
              let last = forwarded.last?.split(separator: ",").last?.trimmingCharacters(in: .whitespaces),
              !last.isEmpty, last.count <= 64 else { return remote }
        return last
    }

    /// Helyi gép (127.0.0.0/8, ::1), magánhálózat (10/8, 172.16/12, 192.168/16, fc00::/7) vagy IPv4-et hordozó IPv6 alakjuk.
    static func isLocalOrPrivate(_ address: String) -> Bool {
        var value = address.lowercased()
        if value.hasPrefix("::ffff:") { value.removeFirst(7) }
        if value == "::1" || value.hasPrefix("fc") || value.hasPrefix("fd") { return true }
        let parts = value.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 127 || parts[0] == 10 || (parts[0] == 172 && (16...31).contains(parts[1])) || (parts[0] == 192 && parts[1] == 168)
    }

    /// Próbálkozhat-e még (a keret levonása nélkül).
    func allowed(_ req: Request, target: String) -> Bool {
        byAddress.available(address(req)) && byTarget.available(target)
    }

    /// 429, ha elfogyott a keret.
    func check(_ req: Request, target: String) throws {
        guard allowed(req, target: target) else { throw Abort(.tooManyRequests, reason: Self.message) }
    }

    /// Sikertelen próba: levon a cím és a cél keretéből.
    func failed(_ req: Request, target: String) {
        _ = byAddress.allow(address(req))
        _ = byTarget.allow(target)
    }

    /// A művelet futtatása a kerettel: a 403-mal (rossz jelszó) végződő próba levon a keretből.
    func attempt<T>(_ req: Request, target: String, _ body: () async throws -> T) async throws -> T {
        try check(req, target: target)
        do {
            return try await body()
        } catch let error as AbortError where error.status == .forbidden {
            failed(req, target: target)
            throw error
        }
    }
}
