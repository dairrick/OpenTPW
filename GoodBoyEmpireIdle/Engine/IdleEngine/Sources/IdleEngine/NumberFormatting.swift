import Foundation

/// Large-number and duration formatting shared by every idle game built on IdleEngine.
public enum NumberFormatting {
    /// Named suffixes for the first tiers. Tier n means 10^(3n).
    static let namedSuffixes = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]
    static let letters: [Character] = Array("abcdefghijklmnopqrstuvwxyz")

    /// Formats a currency-style value: 999, 1.23K, 45.6M, 7.89aa ...
    public static func short(_ value: Double) -> String {
        guard value.isFinite else { return "∞" }
        let sign = value < 0 ? "-" : ""
        let a = abs(value)
        if a < 1000 {
            if a < 10 && a.rounded(.down) != a {
                return sign + String(format: "%.1f", (a * 10).rounded(.down) / 10)
            }
            return sign + String(format: "%.0f", a.rounded(.down))
        }
        // Values are floored, never rounded up, so "999K" is shown until the
        // player really has 1M (they never see a price they can't yet afford).
        var tier = Int(log10(a) / 3)
        var scaled = a / pow(10, Double(tier * 3))
        if scaled < 1 { // floating point edge just below a power of 1000
            tier -= 1
            scaled = a / pow(10, Double(tier * 3))
        }
        let body: String
        if scaled < 10 { body = String(format: "%.2f", floorTo(scaled, 2)) }
        else if scaled < 100 { body = String(format: "%.1f", floorTo(scaled, 1)) }
        else { body = String(format: "%.0f", scaled.rounded(.down)) }
        return sign + body + suffix(forTier: tier)
    }

    /// Multiplier display: x2, x1.5, x12.3K
    public static func multiplier(_ value: Double) -> String {
        if value < 1000 {
            if value.rounded() == value { return "x" + String(format: "%.0f", value) }
            return "x" + String(format: "%.2f", value)
        }
        return "x" + short(value)
    }

    public static func suffix(forTier tier: Int) -> String {
        if tier < namedSuffixes.count { return namedSuffixes[max(0, tier)] }
        let i = tier - namedSuffixes.count
        let first = i / letters.count
        let second = i % letters.count
        if first < letters.count { return String(letters[first]) + String(letters[second]) }
        return "e\(tier * 3)"
    }

    /// Human duration: 0.45s, 12.3s, 4m 03s, 2h 05m, 3d 4h
    public static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "∞" }
        let s = max(0, seconds)
        if s < 1 { return String(format: "%.2fs", s) }
        if s < 60 { return String(format: "%.1fs", floorTo(s, 1)) }
        let total = Int(s)
        let d = total / 86_400, h = (total % 86_400) / 3600, m = (total % 3600) / 60, sec = total % 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        return String(format: "%dm %02ds", m, sec)
    }

    private static func floorTo(_ v: Double, _ places: Int) -> Double {
        let f = pow(10, Double(places))
        return (v * f).rounded(.down) / f
    }
}
