import Foundation

/// Identifies one business within one territory.
public struct BusinessRef: Codable, Hashable {
    public var territoryID: String
    public var businessID: String
    public init(territoryID: String, businessID: String) {
        self.territoryID = territoryID; self.businessID = businessID
    }
}

/// Every owned business runs on its own; only its level and cycle progress are saved.
public struct BusinessState: Codable, Hashable {
    public var level: Int = 0
    /// Fraction of the current cycle completed, 0..<1.
    public var progress: Double = 0

    public init(level: Int = 0) { self.level = level }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = try c.decodeIfPresent(Int.self, forKey: .level) ?? 0
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
    }
}

public struct TerritoryState: Codable, Hashable {
    public var unlocked: Bool = false
    public var coins: Double = 0
    public var runEarnings: Double = 0
    public var businesses: [String: BusinessState] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unlocked = try c.decodeIfPresent(Bool.self, forKey: .unlocked) ?? false
        coins = try c.decodeIfPresent(Double.self, forKey: .coins) ?? 0
        runEarnings = try c.decodeIfPresent(Double.self, forKey: .runEarnings) ?? 0
        businesses = try c.decodeIfPresent([String: BusinessState].self, forKey: .businesses) ?? [:]
    }
}

public struct ManagerState: Codable, Hashable {
    public var recruited: Bool = false
    public var level: Int = 1
    public var abilityActiveUntil: Date?
    public var abilityReadyAt: Date?

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recruited = try c.decodeIfPresent(Bool.self, forKey: .recruited) ?? false
        level = try c.decodeIfPresent(Int.self, forKey: .level) ?? 1
        abilityActiveUntil = try c.decodeIfPresent(Date.self, forKey: .abilityActiveUntil)
        abilityReadyAt = try c.decodeIfPresent(Date.self, forKey: .abilityReadyAt)
    }
}

/// The dog the player picked and named at the start.
public struct StarterDog: Codable, Hashable {
    public var breedID: String
    public var name: String
    public init(breedID: String, name: String) { self.breedID = breedID; self.name = name }
}

public struct ActiveBoost: Codable, Hashable {
    public var boostID: String
    public var kind: BoostConfig.Kind
    public var factor: Double
    public var expiresAt: Date
}

public struct OfflineReport: Codable, Hashable {
    /// Seconds actually credited (after the cap).
    public var creditedSeconds: Double
    /// Seconds the player was away (before the cap).
    public var awaySeconds: Double
    public var capSeconds: Double
    public var efficiency: Double
    /// Coins earned per territory id.
    public var earnings: [String: Double]
    public var total: Double { earnings.values.reduce(0, +) }
}

public struct Purchases: Codable, Hashable {
    public var removeAds: Bool = false
    public var permanentProfitMultiplier: Double = 1
    public var extraOfflineHours: Double = 0
    /// One-time store item ids already bought.
    public var ownedItems: Set<String> = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        removeAds = try c.decodeIfPresent(Bool.self, forKey: .removeAds) ?? false
        permanentProfitMultiplier = try c.decodeIfPresent(Double.self, forKey: .permanentProfitMultiplier) ?? 1
        extraOfflineHours = try c.decodeIfPresent(Double.self, forKey: .extraOfflineHours) ?? 0
        ownedItems = try c.decodeIfPresent(Set<String>.self, forKey: .ownedItems) ?? []
    }
}

public struct Stats: Codable, Hashable {
    public var levelsBought: Int = 0
    public var clockAnomalies: Int = 0
    public var offlineSessions: Int = 0

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        levelsBought = try c.decodeIfPresent(Int.self, forKey: .levelsBought) ?? 0
        clockAnomalies = try c.decodeIfPresent(Int.self, forKey: .clockAnomalies) ?? 0
        offlineSessions = try c.decodeIfPresent(Int.self, forKey: .offlineSessions) ?? 0
    }
}

public struct Settings: Codable, Hashable {
    public var haptics: Bool = true
    public var showTutorial: Bool = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? true
        showTutorial = try c.decodeIfPresent(Bool.self, forKey: .showTutorial) ?? true
    }
}

/// Everything that is saved. Codable with tolerant decoding so older saves load
/// after new fields are added. `schemaVersion`, `deviceID`, `updatedAt` and
/// `saveGeneration` exist so a future cloud sync can resolve conflicts.
public struct GameState: Codable, Hashable {
    /// 2: businesses run on their own, dogs manage by specialty, starter dog.
    /// 3: individually owned dogs (kennel): looks, wardrobe, outfits, careers.
    public static let currentSchemaVersion = 3

    public var schemaVersion: Int = GameState.currentSchemaVersion
    public var deviceID: String = UUID().uuidString
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var lastActiveAt: Date = Date()
    /// Increments on every save. A save store refuses to overwrite a save with a
    /// higher generation, which protects real progress from accidental resets.
    public var saveGeneration: Int = 0

    public var activeTerritoryID: String = ""
    public var territories: [String: TerritoryState] = [:]
    public var managers: [String: ManagerState] = [:]
    /// nil until the player has picked and named their first dog.
    public var starterDog: StarterDog?
    /// Individually owned dogs, wardrobe and collection progress.
    public var kennel = KennelState()

    public var goldenBones: Double = 0
    public var pedigree: Double = 0
    public var lifetimeEarnings: Double = 0
    public var runEarnings: Double = 0
    public var prestigeCount: Int = 0

    public var activeBoosts: [ActiveBoost] = []
    /// Timestamps of rewarded-ad / limited claims keyed by boost or store item id.
    public var claimLog: [String: [Date]] = [:]
    public var achievementsUnlocked: Set<String> = []
    public var achievementsClaimed: Set<String> = []
    public var tutorialStep: Int = 0
    public var pendingOffline: OfflineReport?
    public var purchases = Purchases()
    public var stats = Stats()
    public var settings = Settings()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        deviceID = try c.decodeIfPresent(String.self, forKey: .deviceID) ?? UUID().uuidString
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        lastActiveAt = try c.decodeIfPresent(Date.self, forKey: .lastActiveAt) ?? Date()
        saveGeneration = try c.decodeIfPresent(Int.self, forKey: .saveGeneration) ?? 0
        activeTerritoryID = try c.decodeIfPresent(String.self, forKey: .activeTerritoryID) ?? ""
        territories = try c.decodeIfPresent([String: TerritoryState].self, forKey: .territories) ?? [:]
        managers = try c.decodeIfPresent([String: ManagerState].self, forKey: .managers) ?? [:]
        starterDog = try c.decodeIfPresent(StarterDog.self, forKey: .starterDog)
        kennel = try c.decodeIfPresent(KennelState.self, forKey: .kennel) ?? KennelState()
        goldenBones = try c.decodeIfPresent(Double.self, forKey: .goldenBones) ?? 0
        pedigree = try c.decodeIfPresent(Double.self, forKey: .pedigree) ?? 0
        lifetimeEarnings = try c.decodeIfPresent(Double.self, forKey: .lifetimeEarnings) ?? 0
        runEarnings = try c.decodeIfPresent(Double.self, forKey: .runEarnings) ?? 0
        prestigeCount = try c.decodeIfPresent(Int.self, forKey: .prestigeCount) ?? 0
        activeBoosts = try c.decodeIfPresent([ActiveBoost].self, forKey: .activeBoosts) ?? []
        claimLog = try c.decodeIfPresent([String: [Date]].self, forKey: .claimLog) ?? [:]
        achievementsUnlocked = try c.decodeIfPresent(Set<String>.self, forKey: .achievementsUnlocked) ?? []
        achievementsClaimed = try c.decodeIfPresent(Set<String>.self, forKey: .achievementsClaimed) ?? []
        tutorialStep = try c.decodeIfPresent(Int.self, forKey: .tutorialStep) ?? 0
        pendingOffline = try c.decodeIfPresent(OfflineReport.self, forKey: .pendingOffline)
        purchases = try c.decodeIfPresent(Purchases.self, forKey: .purchases) ?? Purchases()
        stats = try c.decodeIfPresent(Stats.self, forKey: .stats) ?? Stats()
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
    }
}
