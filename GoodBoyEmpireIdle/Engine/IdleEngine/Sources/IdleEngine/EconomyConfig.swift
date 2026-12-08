import Foundation

// MARK: - Root

/// The complete, data-driven definition of a game economy. Loaded from JSON
/// (see `economy.json` in the app bundle). Nothing about individual businesses,
/// dogs, boosts or store items is hardcoded in the engine.
public struct EconomyConfig: Codable {
    public var version: Int
    public var currency: CurrencyNames
    public var buyAmounts: [Int]
    public var territories: [TerritoryConfig]
    public var managers: [ManagerConfig]
    /// Breeds offered when the player picks (and names) their first dog.
    public var starterBreeds: [BreedConfig]
    public var milestoneSchedule: [MilestoneConfig]
    public var globalMilestones: [GlobalMilestoneConfig]
    public var maxDiscount: Double
    public var prestige: PrestigeConfig
    public var offline: OfflineConfig
    public var boosts: [BoostConfig]
    public var storeItems: [StoreItemConfig]
    public var achievements: [AchievementConfig]
    public var tutorial: [TutorialStepConfig]
    public var startingGoldenBones: Double

    public static func load(from data: Data) throws -> EconomyConfig {
        let config = try JSONDecoder().decode(EconomyConfig.self, from: data)
        try config.validate()
        return config
    }

    /// Structural validation so balancing mistakes fail loudly at launch / in tests.
    public func validate() throws {
        var problems: [String] = []
        if territories.isEmpty { problems.append("no territories") }
        var businessIDs = Set<String>()
        for t in territories {
            if t.businesses.isEmpty { problems.append("territory \(t.id) has no businesses") }
            for b in t.businesses {
                if !businessIDs.insert(b.id).inserted { problems.append("duplicate business id \(b.id)") }
                if b.baseCost <= 0 || b.baseRevenue <= 0 || b.cycleSeconds <= 0 { problems.append("business \(b.id) has non-positive numbers") }
                if b.costGrowth < 1 { problems.append("business \(b.id) costGrowth < 1") }
            }
        }
        var managerIDs = Set<String>()
        for m in managers where !managerIDs.insert(m.id).inserted { problems.append("duplicate manager id \(m.id)") }
        if managers.filter({ $0.kind == .starter }).count != 1 { problems.append("exactly one manager must have kind \"starter\"") }
        if starterBreeds.isEmpty { problems.append("no starter breeds") }
        var breedIDs = Set<String>()
        for b in starterBreeds where !breedIDs.insert(b.id).inserted { problems.append("duplicate breed id \(b.id)") }
        let storeIDs = Set(storeItems.map(\.id))
        for m in managers where m.kind == .exclusive {
            guard let item = m.storeItemID, storeIDs.contains(item) else {
                problems.append("exclusive dog \(m.id) needs a storeItemID"); continue
            }
            if storeItems.first(where: { $0.id == item })?.grants.dogs?.contains(m.id) != true {
                problems.append("store item \(item) must grant dog \(m.id)")
            }
        }
        var boostIDs = Set<String>()
        for b in boosts where !boostIDs.insert(b.id).inserted { problems.append("duplicate boost id \(b.id)") }
        for item in storeItems {
            if let bid = item.grants.boostID, !boostIDs.contains(bid) { problems.append("store item \(item.id) grants unknown boost \(bid)") }
            for d in item.grants.dogs ?? [] where !managerIDs.contains(d) { problems.append("store item \(item.id) grants unknown dog \(d)") }
        }
        if !problems.isEmpty { throw ConfigError.invalid(problems) }
    }

    public func territory(_ id: String) -> TerritoryConfig? { territories.first { $0.id == id } }
    public func manager(_ id: String) -> ManagerConfig? { managers.first { $0.id == id } }
    public func breed(_ id: String) -> BreedConfig? { starterBreeds.first { $0.id == id } }
    /// The player's own first dog (the single manager with kind `starter`).
    public var starterManager: ManagerConfig { managers.first { $0.kind == .starter } ?? managers[0] }
    public func boost(_ id: String) -> BoostConfig? { boosts.first { $0.id == id } }
    public func storeItem(_ id: String) -> StoreItemConfig? { storeItems.first { $0.id == id } }
}

public enum ConfigError: Error, CustomStringConvertible {
    case invalid([String])
    public var description: String {
        switch self { case .invalid(let p): return "Invalid economy config: " + p.joined(separator: "; ") }
    }
}

public struct CurrencyNames: Codable {
    public var primary: String          // spendable, per territory ("Coins")
    public var premium: String          // premium ("Golden Bones")
    public var prestige: String         // permanent ("Pedigree")
    public var prestigeAction: String   // name of the reset ("Pass the Leash")
}

// MARK: - Conditions (shared by unlocks, achievements, tutorial)

public struct Condition: Codable, Hashable {
    public enum Kind: String, Codable {
        case always, never
        case lifetimeEarnings      // all runs, all territories
        case runEarnings           // since last prestige
        case territoryEarnings     // target = territory id (default active)
        case businessLevel         // target = business id
        case businessesOwned       // target = territory id (default active)
        case totalLevels           // target = territory id (default active)
        case managersRecruited     // includes the player's first dog
        case prestigeCount
        case territoryUnlocked     // target = territory id
        case dogsOwned             // every dog in the kennel (named + adopted)
        case breedsCollected       // breeds ever owned (Breed Book)
        case careerLevel           // highest career rung index of any dog (0 = first rung)
        case itemsOwned            // wardrobe items owned
        case collectionsCompleted  // wardrobe collections completed
    }
    public var kind: Kind
    public var value: Double
    public var target: String?

    public init(kind: Kind, value: Double = 0, target: String? = nil) {
        self.kind = kind; self.value = value; self.target = target
    }
}

// MARK: - Territories and businesses

public struct TerritoryConfig: Codable, Identifiable {
    public var id: String
    public var name: String
    public var subtitle: String
    public var startingCoins: Double
    public var incomeMultiplier: Double
    /// Shown on the map once this condition is met (nil = always visible).
    public var revealCondition: Condition?
    /// Requirement and price to unlock. nil = unlocked from the start.
    public var unlock: TerritoryUnlock?
    public var themeColorHex: String
    public var businesses: [BusinessConfig]
}

public struct TerritoryUnlock: Codable {
    public var condition: Condition?
    /// Coins paid from `payFromTerritory`'s balance.
    public var costCoins: Double
    public var payFromTerritory: String
}

public struct BusinessConfig: Codable, Identifiable {
    public var id: String
    public var name: String
    public var tagline: String
    public var symbol: String           // SF Symbol name (placeholder art)
    public var artAsset: String?        // optional asset-catalog image; used when present
    public var colorHex: String
    public var tags: [String]           // dogs manage businesses by tag
    public var baseCost: Double         // cost of level 1 == purchase price
    public var costGrowth: Double
    public var baseRevenue: Double      // per level, per cycle
    public var cycleSeconds: Double
    public var startingLevel: Int       // levels owned on a fresh run (usually 0, starter 1)
    public var unlockCondition: Condition?   // extra requirement beyond affording it
    public var milestones: [MilestoneConfig]? // overrides the default schedule
}

public struct MilestoneConfig: Codable, Hashable {
    public enum Kind: String, Codable { case profit, speed }
    public var level: Int
    public var kind: Kind
    public var factor: Double
}

public struct GlobalMilestoneConfig: Codable, Hashable {
    /// Every business in the territory at or above this level.
    public var allBusinessesLevel: Int
    public var profitFactor: Double
}

// MARK: - Managers (dogs)

/// Bonuses a dog gives every business it manages (offline hours are global).
public struct ManagerStats: Codable, Hashable {
    public var profit: Double      // +x% profit on managed businesses (0.5 = +50%)
    public var speed: Double       // +x% speed on managed businesses
    public var discount: Double    // -x% upgrade cost on managed businesses
    public var offlineHours: Double // added to the global offline cap while recruited

    public init(profit: Double = 0, speed: Double = 0, discount: Double = 0, offlineHours: Double = 0) {
        self.profit = profit; self.speed = speed; self.discount = discount; self.offlineHours = offlineHours
    }
    public static func + (a: ManagerStats, b: ManagerStats) -> ManagerStats {
        ManagerStats(profit: a.profit + b.profit, speed: a.speed + b.speed, discount: a.discount + b.discount, offlineHours: a.offlineHours + b.offlineHours)
    }
    public static func * (a: ManagerStats, k: Double) -> ManagerStats {
        ManagerStats(profit: a.profit * k, speed: a.speed * k, discount: a.discount * k, offlineHours: a.offlineHours * k)
    }
}

public struct AbilityConfig: Codable, Hashable {
    public enum Kind: String, Codable {
        case profitManaged      // multiply profit of every business the dog manages
        case speedManaged       // multiply speed of every business the dog manages
        case discountManaged    // multiply upgrade cost of managed businesses (factor < 1)
        case profitAll          // multiply profit of every business everywhere
        case speedAll           // multiply speed of every business everywhere
    }
    public var name: String
    public var description: String
    public var kind: Kind
    public var factor: Double
    public var durationSeconds: Double
    public var cooldownSeconds: Double
}

/// How a dog is drawn. Dogs with approved art use `artAsset` sprites; every
/// other dog is drawn in code from these colors and shapes (placeholder art).
public struct ManagerPortrait: Codable, Hashable {
    public var coatHex: String
    public var accentHex: String         // ears / patches
    public var earStyle: String          // "semiDrop" | "upright" | "floppy" | "folded"
    public var pattern: String?          // "none" | "mask" | "patch" | "spots" | "saddle" | "blaze"
    public var muzzleHex: String?
    public var curly: Bool?              // poodle-ish fluffy outline
    public var artAsset: String?         // e.g. "diesel_idle" when approved art exists
    public var provisional: Bool         // true when appearance is not yet reference-verified
}

public struct ManagerConfig: Codable, Identifiable {
    public enum Kind: String, Codable {
        case starter    // the player's own first dog: they pick the breed and the name
        case story      // Good Boy Empire characters, unlocked by playing (Bones)
        case premium    // bought with Golden Bones
        case exclusive  // only from a real-money store item (`storeItemID`)
    }
    public var id: String
    public var kind: Kind
    public var name: String
    public var breed: String?
    public var title: String             // in-game job title
    public var description: String       // appearance baseline (from character records)
    public var personality: String
    public var rarity: String
    /// Business tags this dog manages; "*" = every business.
    public var manages: [String]
    public var startsRecruited: Bool
    public var revealCondition: Condition?
    public var recruitCostCoins: Double
    public var recruitCostGoldenBones: Double
    public var storeItemID: String?
    public var baseStats: ManagerStats
    public var perLevelStats: ManagerStats
    public var maxLevel: Int
    public var levelCostBase: Double
    public var levelCostGrowth: Double
    public var ability: AbilityConfig
    public var portrait: ManagerPortrait

    public var managesEverything: Bool { manages.contains("*") }
}

/// One choice on the "pick your first dog" screen. Cosmetic: every breed plays the same.
public struct BreedConfig: Codable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var blurb: String
    public var suggestedName: String
    public var portrait: ManagerPortrait
}

// MARK: - Prestige / offline / boosts / store / achievements / tutorial

public struct PrestigeConfig: Codable {
    public var divisor: Double
    public var scale: Double
    public var exponent: Double
    public var minRunEarnings: Double
    public var profitBonusPerPoint: Double
    public var retainsTerritoryUnlocks: Bool
}

public struct OfflineConfig: Codable {
    public var baseCapHours: Double
    public var maxCapHours: Double
    public var baseEfficiency: Double
    public var adMultiplier: Double
    public var minSecondsForReport: Double
    public var clockRollbackToleranceSeconds: Double
}

public struct BoostConfig: Codable, Identifiable {
    public enum Kind: String, Codable { case profit, speed }
    public enum Source: String, Codable { case rewardedAd, goldenBones, purchase }
    public var id: String
    public var name: String
    public var description: String
    public var kind: Kind
    public var factor: Double
    public var durationSeconds: Double
    public var maxStackSeconds: Double
    public var source: Source
    public var costGoldenBones: Double?
    public var dailyLimit: Int?
}

public struct StoreGrants: Codable {
    public var goldenBones: Double?
    public var boostID: String?
    public var boostSeconds: Double?
    public var timeWarpSeconds: Double?
    public var removeAds: Bool?
    public var permanentProfitMultiplier: Double?
    public var extraOfflineHours: Double?
    public var dogs: [String]?           // manager ids that join the pack
}

public struct StoreItemConfig: Codable, Identifiable {
    public enum Source: String, Codable { case iap, goldenBones, rewardedAd }
    public var id: String
    public var name: String
    public var description: String
    public var symbol: String
    public var section: String           // "Boosts", "Time Warps", "Golden Bones", "Specials"
    public var source: Source
    public var productID: String?        // App Store product id for IAP items
    public var displayPrice: String?     // placeholder price label for mocks
    public var costGoldenBones: Double?
    public var oneTime: Bool
    public var dailyLimit: Int?
    public var grants: StoreGrants
}

public struct AchievementConfig: Codable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var condition: Condition
    public var rewardGoldenBones: Double
}

public struct TutorialStepConfig: Codable, Identifiable {
    public var id: String
    public var speaker: String           // manager id
    public var text: String
    public var focusBusiness: String?
    public var focusTab: String?
    public var completion: Condition     // `never` = player taps "Got it"
}
