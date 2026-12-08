import Foundation

/// Pure economic formulas. No state, no configuration lookups.
public enum EconomyMath {
    /// Cost of buying `quantity` levels when `owned` levels are already owned,
    /// with geometric growth: base * growth^owned * (growth^quantity - 1) / (growth - 1).
    public static func cost(base: Double, growth: Double, owned: Int, quantity: Int) -> Double {
        guard quantity > 0 else { return 0 }
        if abs(growth - 1) < 1e-12 { return base * Double(quantity) }
        return base * pow(growth, Double(owned)) * (pow(growth, Double(quantity)) - 1) / (growth - 1)
    }

    /// Largest quantity whose total cost is <= money.
    public static func maxAffordable(base: Double, growth: Double, owned: Int, money: Double) -> Int {
        guard money > 0, base > 0 else { return 0 }
        if abs(growth - 1) < 1e-12 { return Int(min(money / base, 1_000_000)) }
        let first = base * pow(growth, Double(owned))
        guard first.isFinite, first > 0 else { return 0 }
        let n = floor(log(money * (growth - 1) / first + 1) / log(growth))
        var k = n.isFinite ? max(0, Int(min(n, 1_000_000))) : 0
        // Correct for floating point error in the closed form.
        var guardCount = 0
        while k > 0 && cost(base: base, growth: growth, owned: owned, quantity: k) > money && guardCount < 4 {
            k -= 1; guardCount += 1
        }
        guardCount = 0
        while cost(base: base, growth: growth, owned: owned, quantity: k + 1) <= money && guardCount < 4 {
            k += 1; guardCount += 1
        }
        return k
    }

    /// Pedigree (prestige currency) earned in total for a lifetime earnings value.
    /// total = floor(scale * (lifetime / divisor)^exponent)
    public static func prestigeTotal(lifetime: Double, divisor: Double, scale: Double, exponent: Double) -> Double {
        guard lifetime > 0, divisor > 0 else { return 0 }
        return floor(scale * pow(lifetime / divisor, exponent))
    }

    /// Lifetime earnings needed to reach `target` total pedigree (inverse of prestigeTotal).
    public static func lifetimeNeeded(forPrestigeTotal target: Double, divisor: Double, scale: Double, exponent: Double) -> Double {
        guard target > 0, scale > 0, exponent > 0 else { return 0 }
        return divisor * pow(target / scale, 1 / exponent)
    }
}
