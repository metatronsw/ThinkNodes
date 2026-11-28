import Foundation
import ThinkTrack
import Vapor

/// Jelszópróbák korlátja (CODEX B8): a bejelentkezésen és a lapok / prezentációk / csomagok feloldásán. Csak a sikertelen
/// próba számít: címenként 10 / perc, célonként (felhasználónév, lap) 20 / perc, egyszerre legfeljebb ennyi. Elfogyott
/// keretnél a jelszót a szerver meg sem vizsgálja (a bcrypt sem fut), a válasz 429. A cím a kapcsolat távoli címe
/// (a szerver közvetlenül, TLS-sel fogadja a kéréseket; fordított proxy mögött a proxy címe lenne – ott a proxy korlátozzon).
final class PasswordAttempts: Sendable {
    static let message = "Túl sok sikertelen próbálkozás; várj egy percet, és próbáld újra."
    private let byAddress: TrackRateLimiter
    private let byTarget: TrackRateLimiter

    init(perAddress: Double = 10, perTarget: Double = 20) {
        byAddress = TrackRateLimiter(perMinute: perAddress, burst: perAddress)
        byTarget = TrackRateLimiter(perMinute: perTarget, burst: perTarget)
    }

    private static func address(_ req: Request) -> String { req.remoteAddress?.ipAddress ?? "?" }

    /// Próbálkozhat-e még (a keret levonása nélkül).
    func allowed(_ req: Request, target: String) -> Bool {
        byAddress.available(Self.address(req)) && byTarget.available(target)
    }

    /// 429, ha elfogyott a keret.
    func check(_ req: Request, target: String) throws {
        guard allowed(req, target: target) else { throw Abort(.tooManyRequests, reason: Self.message) }
    }

    /// Sikertelen próba: levon a cím és a cél keretéből.
    func failed(_ req: Request, target: String) {
        _ = byAddress.allow(Self.address(req))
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
