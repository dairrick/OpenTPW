import Foundation

// REUSED unchanged from the original Good Boy Empire project.

/// The ONE place numbers are turned into text.
///
/// Views never call String(format:) on game numbers themselves; they call these.
/// If the game later switches from Double to a custom big-number type, only this
/// file and GameEconomy need to learn about it.
///
///   999      → "999"
///   1250     → "1,250"
///   12_500   → "12.5K"
///   8.7e6    → "8.7M"
///   2.1e9    → "2.1B"
///   past the named suffixes → "1.23e48"
enum BigNumber {
    private static let suffixes = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]

    private static let grouped: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        f.usesGroupingSeparator = true
        return f
    }()

    /// Whole-ish amounts like balances and prices.
    static func format(_ value: Double) -> String {
        guard value.isFinite else { return "∞" }
        if value < 0 { return "-" + format(-value) }
        if value < 10_000 {
            // Small balances show no decimals; fractional bones round down so the
            // player never sees "10" and then fails to afford a 10-bone item.
            return grouped.string(from: NSNumber(value: floor(value))) ?? "\(Int(value))"
        }
        let exponent = Int(floor(log10(value)))
        let group = exponent / 3
        if group < suffixes.count {
            let scaled = value / pow(1000, Double(group))
            return trimmed(scaled, decimals: scaled < 100 ? 1 : 0) + suffixes[group]
        }
        return String(format: "%.2e", value)
    }

    /// Rates like "0.5" or "12.5K" per second — keeps one decimal for small values.
    static func rate(_ value: Double) -> String {
        guard value.isFinite else { return "∞" }
        if value < 100 { return trimmed(value, decimals: 1) }
        return format(value)
    }

    /// "2", "1.5", "1.25" for multipliers.
    static func multiplier(_ value: Double) -> String { trimmed(value, decimals: 2) }

    /// 0.05 → "5%".
    static func percent(_ fraction: Double) -> String { trimmed(fraction * 100, decimals: 1) + "%" }

    /// 3725 seconds → "1h 2m".
    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(max(0, seconds))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        if m > 0 { return "\(m)m" }
        return "\(sec)s"
    }

    private static func trimmed(_ value: Double, decimals: Int) -> String {
        // Round DOWN so "9.99K" never displays as "10.0K" before you actually have it.
        let factor = pow(10, Double(decimals))
        let floored = floor(value * factor + 1e-9) / factor
        var text = String(format: "%.\(decimals)f", floored)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }
}
