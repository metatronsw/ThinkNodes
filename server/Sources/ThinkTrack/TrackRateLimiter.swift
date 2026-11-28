import Foundation

/// Kérés-korlátozás felhasználónként (token-vödör, docs/AUDIT.md K2): `perMinute` ütem, legfeljebb `burst` egyszerre.
/// A vödör kulcsonként (pl. felhasználónév) a memóriában van; a teli vödrök időnként kikerülnek.
public final class TrackRateLimiter: @unchecked Sendable {
    private let rate: Double
    private let burst: Double
    private let lock = NSLock()
    private var buckets: [String: (tokens: Double, time: Date)] = [:]

    public init(perMinute: Double, burst: Double) {
        rate = perMinute / 60
        self.burst = burst
    }

    /// Van-e még egység a kulcson (levonás nélkül): a csak a sikertelen próbákat számoló korlátokhoz (jelszavak).
    public func available(_ key: String, now: Date = Date()) -> Bool {
        lock.withLock {
            guard let bucket = buckets[key] else { return true }
            return min(burst, bucket.tokens + max(0, now.timeIntervalSince(bucket.time)) * rate) >= 1
        }
    }

    /// Igaz, ha a kérés belefér (és levon egy egységet); hamis, ha túl sűrű.
    public func allow(_ key: String, now: Date = Date()) -> Bool {
        lock.withLock {
            var bucket = buckets[key] ?? (burst, now)
            bucket.tokens = min(burst, bucket.tokens + max(0, now.timeIntervalSince(bucket.time)) * rate)
            bucket.time = now
            guard bucket.tokens >= 1 else { buckets[key] = bucket; return false }
            bucket.tokens -= 1
            buckets[key] = bucket
            if buckets.count > 10_000 {
                buckets = buckets.filter { min(burst, $0.value.tokens + now.timeIntervalSince($0.value.time) * rate) < burst }
            }
            return true
        }
    }
}
