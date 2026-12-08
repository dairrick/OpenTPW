import Foundation

/// How many levels to buy at once.
public enum BuyAmount: Hashable {
    case count(Int)
    case max

    public var label: String {
        switch self {
        case .count(let n): return "x\(n)"
        case .max: return "MAX"
        }
    }

    /// Options built from config (e.g. [1, 10, 25, 100]) plus "max affordable".
    public static func options(from counts: [Int]) -> [BuyAmount] {
        counts.filter { $0 > 0 }.map { BuyAmount.count($0) } + [.max]
    }
}

/// Emitted when a business completes one or more cycles during `advance`.
public struct CollectionEvent: Hashable {
    public var ref: BusinessRef
    public var amount: Double
}

public enum ActionResult: Equatable {
    case ok
    case notEnough
    case locked
    case unavailable(String)

    public var succeeded: Bool { self == .ok }
}

/// What a purchase button should show.
public struct PurchasePreview: Equatable {
    public var quantity: Int
    public var cost: Double
    public var affordable: Bool
}

/// All game rules. Stateless: every function takes the `GameState` it reads or
/// mutates, so the same rules drive live play, offline catch-up, time warps,
/// unit tests and balancing simulations.
public struct IdleSimulation {
    public let config: EconomyConfig
    /// Character content (characters.json). `.empty` disables every kennel rule.
    public let catalog: CharacterCatalog
    private let businessIndex: [String: (territory: Int, business: Int)]
    public static let maxValue: Double = 1e300

    public init(config: EconomyConfig, catalog: CharacterCatalog = .empty) {
        self.config = config
        self.catalog = catalog
        var index: [String: (territory: Int, business: Int)] = [:]
        for (ti, t) in config.territories.enumerated() {
            for (bi, b) in t.businesses.enumerated() { index[b.id] = (ti, bi) }
        }
        self.businessIndex = index
    }

    // MARK: - Lookup

    public func territoryConfig(_ id: String) -> TerritoryConfig? { config.territory(id) }

    public func businessConfig(_ ref: BusinessRef) -> BusinessConfig? {
        guard let i = businessIndex[ref.businessID] else { return nil }
        return config.territories[i.territory].businesses[i.business]
    }

    public func ref(forBusiness id: String) -> BusinessRef? {
        guard let i = businessIndex[id] else { return nil }
        return BusinessRef(territoryID: config.territories[i.territory].id, businessID: id)
    }

    public func businessState(_ ref: BusinessRef, _ s: GameState) -> BusinessState {
        s.territories[ref.territoryID]?.businesses[ref.businessID] ?? BusinessState()
    }

    public func level(_ ref: BusinessRef, _ s: GameState) -> Int { businessState(ref, s).level }

    public func coins(_ territoryID: String, _ s: GameState) -> Double { s.territories[territoryID]?.coins ?? 0 }

    // MARK: - New game / normalisation

    public func newGame(now: Date) -> GameState {
        var s = GameState()
        s.createdAt = now
        s.updatedAt = now
        s.lastActiveAt = now
        s.goldenBones = config.startingGoldenBones
        s.activeTerritoryID = config.territories.first?.id ?? ""
        for t in config.territories {
            s.territories[t.id] = freshTerritory(t, unlocked: t.unlock == nil)
        }
        for m in config.managers {
            var ms = ManagerState()
            ms.recruited = m.startsRecruited
            s.managers[m.id] = ms
        }
        return s
    }

    func freshTerritory(_ t: TerritoryConfig, unlocked: Bool) -> TerritoryState {
        var ts = TerritoryState()
        ts.unlocked = unlocked
        ts.coins = t.startingCoins
        for b in t.businesses { ts.businesses[b.id] = BusinessState(level: b.startingLevel) }
        return ts
    }

    /// Makes a loaded save consistent with the current config: adds content that
    /// was introduced after the save was made, removes invalid numbers and
    /// dangling references. Never removes progress for content that still exists.
    public func normalize(_ s: inout GameState) {
        for t in config.territories {
            var ts = s.territories[t.id] ?? freshTerritory(t, unlocked: t.unlock == nil)
            if t.unlock == nil { ts.unlocked = true }
            if !ts.coins.isFinite || ts.coins < 0 { ts.coins = 0 }
            if !ts.runEarnings.isFinite || ts.runEarnings < 0 { ts.runEarnings = 0 }
            for b in t.businesses {
                var bs = ts.businesses[b.id] ?? BusinessState(level: b.startingLevel)
                bs.level = max(0, bs.level)
                if !bs.progress.isFinite || bs.progress < 0 || bs.progress >= 1 { bs.progress = 0 }
                ts.businesses[b.id] = bs
            }
            s.territories[t.id] = ts
        }
        for m in config.managers {
            var ms = s.managers[m.id] ?? ManagerState()
            if m.startsRecruited { ms.recruited = true }
            ms.level = min(max(1, ms.level), m.maxLevel)
            s.managers[m.id] = ms
        }
        func clean(_ v: Double) -> Double { v.isFinite && v >= 0 ? v : 0 }
        s.goldenBones = clean(s.goldenBones)
        s.pedigree = clean(s.pedigree)
        s.lifetimeEarnings = clean(s.lifetimeEarnings)
        s.runEarnings = clean(s.runEarnings)
        if s.territories[s.activeTerritoryID]?.unlocked != true {
            s.activeTerritoryID = config.territories.first?.id ?? ""
        }
        if s.tutorialStep < 0 { s.tutorialStep = 0 }
        if let d = s.starterDog, config.breed(d.breedID) == nil {
            s.starterDog = StarterDog(breedID: config.starterBreeds[0].id, name: d.name)
        }
        normalizeKennel(&s, now: s.lastActiveAt)
    }

    // MARK: - Managers (dogs)

    public func managerStats(_ m: ManagerConfig, level: Int) -> ManagerStats {
        m.baseStats + m.perLevelStats * Double(max(0, level - 1))
    }

    public func manages(_ m: ManagerConfig, _ b: BusinessConfig) -> Bool {
        m.managesEverything || !Set(m.manages).isDisjoint(with: b.tags)
    }

    /// Every business (in config order) a dog manages.
    public func managedBusinesses(_ m: ManagerConfig) -> [BusinessRef] {
        config.territories.flatMap { t in
            t.businesses.filter { manages(m, $0) }.map { BusinessRef(territoryID: t.id, businessID: $0.id) }
        }
    }

    public func isRecruited(_ id: String, _ s: GameState) -> Bool { s.managers[id]?.recruited == true }

    /// Recruited dogs that manage a business.
    public func managers(of ref: BusinessRef, _ s: GameState) -> [ManagerConfig] {
        guard let b = businessConfig(ref) else { return [] }
        return config.managers.filter { isRecruited($0.id, s) && manages($0, b) }
    }

    /// Sum of the bonuses every recruited dog managing this business gives it.
    public func managedStats(_ ref: BusinessRef, _ s: GameState) -> ManagerStats {
        managers(of: ref, s).reduce(ManagerStats()) { sum, m in
            sum + managerStats(m, level: s.managers[m.id]?.level ?? 1)
        }
    }

    /// The player's first dog's name ("Your dog" until it is chosen).
    public func displayName(_ m: ManagerConfig, _ s: GameState) -> String {
        if let d = s.kennel.dog(forTemplate: m.id) { return d.name }
        guard m.kind == .starter else { return m.name }
        return s.starterDog?.name ?? "Your dog"
    }

    /// The breed shown for a dog (the chosen breed for the player's first dog).
    public func breedName(_ m: ManagerConfig, _ s: GameState) -> String? {
        guard m.kind == .starter else { return m.breed }
        return s.starterDog.flatMap { config.breed($0.breedID)?.name }
    }

    public func portrait(_ m: ManagerConfig, _ s: GameState) -> ManagerPortrait {
        if m.portrait.artAsset == nil, let d = s.kennel.dog(forTemplate: m.id), let look = catalog.resolve(d.appearance) {
            return look.portrait
        }
        guard m.kind == .starter, let d = s.starterDog, let b = config.breed(d.breedID) else { return m.portrait }
        return b.portrait
    }

    // MARK: - Multipliers

    public func milestones(for b: BusinessConfig) -> [MilestoneConfig] {
        (b.milestones ?? config.milestoneSchedule).sorted { $0.level < $1.level }
    }

    public func milestoneFactor(_ b: BusinessConfig, level: Int, kind: MilestoneConfig.Kind) -> Double {
        milestones(for: b).filter { $0.kind == kind && level >= $0.level }.reduce(1) { $0 * $1.factor }
    }

    public func nextMilestone(_ b: BusinessConfig, level: Int) -> MilestoneConfig? {
        milestones(for: b).first { $0.level > level }
    }

    public func previousMilestoneLevel(_ b: BusinessConfig, level: Int) -> Int {
        milestones(for: b).last { $0.level <= level }?.level ?? 0
    }

    public func lowestLevel(in territoryID: String, _ s: GameState) -> Int {
        guard let t = config.territory(territoryID) else { return 0 }
        return t.businesses.map { s.territories[t.id]?.businesses[$0.id]?.level ?? 0 }.min() ?? 0
    }

    public func globalMilestoneFactor(_ territoryID: String, _ s: GameState) -> Double {
        let minLevel = lowestLevel(in: territoryID, s)
        return config.globalMilestones.filter { minLevel >= $0.allBusinessesLevel }.reduce(1) { $0 * $1.profitFactor }
    }

    public func nextGlobalMilestone(_ territoryID: String, _ s: GameState) -> GlobalMilestoneConfig? {
        let minLevel = lowestLevel(in: territoryID, s)
        return config.globalMilestones.sorted { $0.allBusinessesLevel < $1.allBusinessesLevel }
            .first { $0.allBusinessesLevel > minLevel }
    }

    public func activeBoosts(_ s: GameState, now: Date) -> [ActiveBoost] {
        s.activeBoosts.filter { $0.expiresAt > now }
    }

    public func boostFactor(_ kind: BoostConfig.Kind, _ s: GameState, now: Date) -> Double {
        activeBoosts(s, now: now).filter { $0.kind == kind }.reduce(1) { $0 * $1.factor }
    }

    func abilityFactor(_ kind: AbilityConfig.Kind, _ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard let b = businessConfig(ref) else { return 1 }
        var f = 1.0
        for m in config.managers where m.ability.kind == kind {
            guard let ms = s.managers[m.id], ms.recruited, let until = ms.abilityActiveUntil, until > now else { continue }
            switch kind {
            case .profitManaged, .speedManaged, .discountManaged:
                if manages(m, b) { f *= m.ability.factor }
            case .profitAll, .speedAll:
                f *= m.ability.factor
            }
        }
        return f
    }

    public func prestigeMultiplier(_ s: GameState) -> Double {
        1 + s.pedigree * config.prestige.profitBonusPerPoint
    }

    public func profitMultiplier(_ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard let b = businessConfig(ref), let t = config.territory(ref.territoryID) else { return 1 }
        var m = milestoneFactor(b, level: level(ref, s), kind: .profit)
        m *= globalMilestoneFactor(t.id, s)
        m *= t.incomeMultiplier
        m *= prestigeMultiplier(s)
        m *= s.purchases.permanentProfitMultiplier
        m *= boostFactor(.profit, s, now: now)
        m *= abilityFactor(.profitManaged, ref, s, now: now)
        m *= abilityFactor(.profitAll, ref, s, now: now)
        m *= 1 + managedStats(ref, s).profit
        m *= jobFactor(ref, s)
        return m
    }

    public func speedMultiplier(_ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard let b = businessConfig(ref) else { return 1 }
        var m = milestoneFactor(b, level: level(ref, s), kind: .speed)
        m *= boostFactor(.speed, s, now: now)
        m *= abilityFactor(.speedManaged, ref, s, now: now)
        m *= abilityFactor(.speedAll, ref, s, now: now)
        m *= 1 + managedStats(ref, s).speed
        return m
    }

    /// Multiplier applied to upgrade prices (1 = full price).
    public func costMultiplier(_ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard businessConfig(ref) != nil else { return 1 }
        let clamped = min(max(0, managedStats(ref, s).discount), config.maxDiscount)
        return (1 - clamped) * abilityFactor(.discountManaged, ref, s, now: now)
    }

    public func cycleSeconds(_ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard let b = businessConfig(ref) else { return 1 }
        return b.cycleSeconds / max(1e-9, speedMultiplier(ref, s, now: now))
    }

    public func revenuePerCycle(_ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard let b = businessConfig(ref) else { return 0 }
        return min(Self.maxValue, b.baseRevenue * Double(level(ref, s)) * profitMultiplier(ref, s, now: now))
    }

    /// Steady-state income of a business (0 if not owned).
    public func incomePerSecond(_ ref: BusinessRef, _ s: GameState, now: Date) -> Double {
        guard level(ref, s) > 0 else { return 0 }
        return revenuePerCycle(ref, s, now: now) / cycleSeconds(ref, s, now: now)
    }

    public func territoryIncomePerSecond(_ territoryID: String, _ s: GameState, now: Date) -> Double {
        guard let t = config.territory(territoryID), s.territories[t.id]?.unlocked == true else { return 0 }
        return t.businesses.reduce(0) { sum, b in
            sum + incomePerSecond(BusinessRef(territoryID: t.id, businessID: b.id), s, now: now)
        }
    }

    // MARK: - Conditions

    public func currentValue(_ c: Condition, _ s: GameState) -> Double {
        let territoryID = c.target ?? s.activeTerritoryID
        switch c.kind {
        case .always: return 1
        case .never: return 0
        case .lifetimeEarnings: return s.lifetimeEarnings
        case .runEarnings: return s.runEarnings
        case .territoryEarnings: return s.territories[territoryID]?.runEarnings ?? 0
        case .businessLevel:
            guard let target = c.target, let r = ref(forBusiness: target) else { return 0 }
            return Double(level(r, s))
        case .businessesOwned:
            return Double(s.territories[territoryID]?.businesses.values.filter { $0.level > 0 }.count ?? 0)
        case .totalLevels:
            return Double(s.territories[territoryID]?.businesses.values.reduce(0) { $0 + $1.level } ?? 0)
        case .managersRecruited: return Double(config.managers.filter { isRecruited($0.id, s) }.count)
        case .prestigeCount: return Double(s.prestigeCount)
        case .territoryUnlocked: return s.territories[territoryID]?.unlocked == true ? 1 : 0
        case .dogsOwned: return Double(s.kennel.dogs.count)
        case .breedsCollected: return Double(s.kennel.discoveredBreeds.count)
        case .careerLevel: return Double(s.kennel.dogs.map(\.careerRung).max() ?? -1)
        case .itemsOwned: return Double(s.kennel.ownedItems.count)
        case .collectionsCompleted: return Double(s.kennel.completedCollections.count)
        }
    }

    public func evaluate(_ c: Condition, _ s: GameState) -> Bool {
        switch c.kind {
        case .always: return true
        case .never: return false
        case .territoryUnlocked: return currentValue(c, s) >= 1
        default: return currentValue(c, s) >= c.value
        }
    }

    // MARK: - Ticking

    /// Advances live play by `dt` seconds. Every owned business runs
    /// continuously. Returns completed collections.
    @discardableResult
    public func advance(_ s: inout GameState, by dt: Double, now: Date) -> [CollectionEvent] {
        guard dt > 0, dt.isFinite else { return [] }
        var events: [CollectionEvent] = []
        for t in config.territories where s.territories[t.id]?.unlocked == true {
            for b in t.businesses {
                let r = BusinessRef(territoryID: t.id, businessID: b.id)
                guard var bs = s.territories[t.id]?.businesses[b.id], bs.level > 0 else { continue }
                let cycle = cycleSeconds(r, s, now: now)
                bs.progress += dt / cycle
                var amount = 0.0
                if bs.progress >= 1 {
                    let cycles = floor(bs.progress)
                    bs.progress -= cycles
                    amount = cycles * revenuePerCycle(r, s, now: now)
                }
                s.territories[t.id]?.businesses[b.id] = bs
                if amount > 0 {
                    credit(amount, to: t.id, &s)
                    events.append(CollectionEvent(ref: r, amount: amount))
                }
            }
        }
        s.activeBoosts.removeAll { $0.expiresAt <= now }
        accrueCareerXP(&s, seconds: dt)
        return events
    }

    /// Adds earned coins and keeps every earnings counter in step.
    public func credit(_ amount: Double, to territoryID: String, _ s: inout GameState) {
        guard amount.isFinite, amount > 0, s.territories[territoryID] != nil else { return }
        s.territories[territoryID]!.coins = min(Self.maxValue, s.territories[territoryID]!.coins + amount)
        s.territories[territoryID]!.runEarnings = min(Self.maxValue, s.territories[territoryID]!.runEarnings + amount)
        s.runEarnings = min(Self.maxValue, s.runEarnings + amount)
        s.lifetimeEarnings = min(Self.maxValue, s.lifetimeEarnings + amount)
    }

    // MARK: - Player actions: businesses

    public func isBusinessUnlocked(_ ref: BusinessRef, _ s: GameState) -> Bool {
        guard let b = businessConfig(ref), s.territories[ref.territoryID]?.unlocked == true else { return false }
        guard let c = b.unlockCondition else { return true }
        return evaluate(c, s)
    }

    public func upgradeCost(_ ref: BusinessRef, quantity: Int, _ s: GameState, now: Date) -> Double {
        guard let b = businessConfig(ref) else { return .infinity }
        return EconomyMath.cost(base: b.baseCost, growth: b.costGrowth, owned: level(ref, s), quantity: quantity)
            * costMultiplier(ref, s, now: now)
    }

    public func preview(_ ref: BusinessRef, amount: BuyAmount, _ s: GameState, now: Date) -> PurchasePreview {
        guard let b = businessConfig(ref) else { return PurchasePreview(quantity: 0, cost: 0, affordable: false) }
        let money = coins(ref.territoryID, s)
        let unlocked = isBusinessUnlocked(ref, s)
        switch amount {
        case .count(let n):
            let cost = upgradeCost(ref, quantity: n, s, now: now)
            return PurchasePreview(quantity: n, cost: cost, affordable: unlocked && cost <= money)
        case .max:
            let mult = costMultiplier(ref, s, now: now)
            let n = EconomyMath.maxAffordable(base: b.baseCost, growth: b.costGrowth, owned: level(ref, s),
                                              money: money / max(1e-12, mult))
            if n == 0 {
                return PurchasePreview(quantity: 1, cost: upgradeCost(ref, quantity: 1, s, now: now), affordable: false)
            }
            let cost = upgradeCost(ref, quantity: n, s, now: now)
            return PurchasePreview(quantity: n, cost: cost, affordable: unlocked && cost <= money)
        }
    }

    /// Buys levels (buying from level 0 purchases the business). Returns levels bought.
    @discardableResult
    public func buy(_ ref: BusinessRef, amount: BuyAmount, _ s: inout GameState, now: Date) -> Int {
        let p = preview(ref, amount: amount, s, now: now)
        guard p.affordable, p.quantity > 0 else { return 0 }
        s.territories[ref.territoryID]!.coins = max(0, s.territories[ref.territoryID]!.coins - p.cost)
        s.territories[ref.territoryID]!.businesses[ref.businessID, default: BusinessState()].level += p.quantity
        s.stats.levelsBought += p.quantity
        return p.quantity
    }

    // MARK: - Player actions: managers

    public func isRevealed(_ m: ManagerConfig, _ s: GameState) -> Bool {
        if isRecruited(m.id, s) { return true }
        guard let c = m.revealCondition else { return true }
        return evaluate(c, s)
    }

    /// Picks and names the player's first dog. Can be called again later to
    /// rename or change breed (it is purely cosmetic).
    @discardableResult
    public func chooseStarter(breed breedID: String, name rawName: String, _ s: inout GameState) -> ActionResult {
        guard let breed = config.breed(breedID) else { return .unavailable("Unknown breed") }
        s.starterDog = StarterDog(breedID: breed.id, name: Self.cleanDogName(rawName, fallback: breed.suggestedName))
        s.managers[config.starterManager.id, default: ManagerState()].recruited = true
        syncStarterCharacter(&s, now: s.lastActiveAt, breedChanged: true)
        return .ok
    }

    public static let maxDogNameLength = 16

    public static func cleanDogName(_ raw: String, fallback: String) -> String {
        let trimmed = raw.components(separatedBy: .controlCharacters).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let name = String(trimmed.prefix(maxDogNameLength)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? fallback : name
    }

    /// Recruits a story dog (Bones) or premium dog (Golden Bones). Exclusive
    /// dogs only join through their store item.
    @discardableResult
    public func recruit(_ id: String, _ s: inout GameState) -> ActionResult {
        guard let m = config.manager(id) else { return .unavailable("Unknown dog") }
        guard !isRecruited(id, s) else { return .unavailable("Already in the pack") }
        guard m.kind != .exclusive else { return .unavailable("Available in the store") }
        guard isRevealed(m, s) else { return .locked }
        let territory = s.activeTerritoryID
        guard coins(territory, s) >= m.recruitCostCoins, s.goldenBones >= m.recruitCostGoldenBones else { return .notEnough }
        s.territories[territory]!.coins -= m.recruitCostCoins
        s.goldenBones -= m.recruitCostGoldenBones
        s.managers[id, default: ManagerState()].recruited = true
        syncTemplateCharacters(&s, now: s.lastActiveAt)
        return .ok
    }

    public func levelUpCost(_ m: ManagerConfig, currentLevel: Int) -> Double {
        m.levelCostBase * pow(m.levelCostGrowth, Double(max(0, currentLevel - 1)))
    }

    @discardableResult
    public func levelUp(_ id: String, _ s: inout GameState) -> ActionResult {
        guard let m = config.manager(id), let ms = s.managers[id], ms.recruited else { return .locked }
        guard ms.level < m.maxLevel else { return .unavailable("Max level") }
        let cost = levelUpCost(m, currentLevel: ms.level)
        let territory = s.activeTerritoryID
        guard coins(territory, s) >= cost else { return .notEnough }
        s.territories[territory]!.coins -= cost
        s.managers[id]!.level += 1
        return .ok
    }

    public func abilityReady(_ id: String, _ s: GameState, now: Date) -> Bool {
        guard let ms = s.managers[id], ms.recruited else { return false }
        return (ms.abilityReadyAt ?? .distantPast) <= now
    }

    @discardableResult
    public func activateAbility(_ id: String, _ s: inout GameState, now: Date) -> ActionResult {
        guard let m = config.manager(id) else { return .unavailable("Unknown dog") }
        guard isRecruited(id, s) else { return .locked }
        guard abilityReady(id, s, now: now) else { return .unavailable("Still recharging") }
        s.managers[id]!.abilityActiveUntil = now.addingTimeInterval(m.ability.durationSeconds)
        s.managers[id]!.abilityReadyAt = now.addingTimeInterval(m.ability.cooldownSeconds)
        return .ok
    }

    // MARK: - Boosts, limits and store

    public func claimsInLastDay(_ key: String, _ s: GameState, now: Date) -> Int {
        let cutoff = now.addingTimeInterval(-86_400)
        return (s.claimLog[key] ?? []).filter { $0 > cutoff }.count
    }

    func logClaim(_ key: String, _ s: inout GameState, now: Date) {
        let cutoff = now.addingTimeInterval(-86_400)
        var log = (s.claimLog[key] ?? []).filter { $0 > cutoff }
        log.append(now)
        s.claimLog[key] = log
    }

    public func remainingSeconds(ofBoost id: String, _ s: GameState, now: Date) -> Double {
        guard let b = s.activeBoosts.first(where: { $0.boostID == id }) else { return 0 }
        return max(0, b.expiresAt.timeIntervalSince(now))
    }

    /// Adds boost time, stacking up to the boost's maximum.
    public func applyBoost(_ id: String, seconds: Double? = nil, _ s: inout GameState, now: Date) {
        guard let cfg = config.boost(id) else { return }
        let add = seconds ?? cfg.durationSeconds
        if let i = s.activeBoosts.firstIndex(where: { $0.boostID == id && $0.expiresAt > now }) {
            let remaining = s.activeBoosts[i].expiresAt.timeIntervalSince(now)
            s.activeBoosts[i].expiresAt = now.addingTimeInterval(min(cfg.maxStackSeconds, remaining + add))
        } else {
            s.activeBoosts.removeAll { $0.boostID == id }
            s.activeBoosts.append(ActiveBoost(boostID: id, kind: cfg.kind, factor: cfg.factor,
                                              expiresAt: now.addingTimeInterval(min(cfg.maxStackSeconds, add))))
        }
    }

    public func canClaimBoost(_ id: String, _ s: GameState, now: Date) -> ActionResult {
        guard let cfg = config.boost(id) else { return .unavailable("Unknown boost") }
        if let limit = cfg.dailyLimit, claimsInLastDay(id, s, now: now) >= limit { return .unavailable("Daily limit reached") }
        if remainingSeconds(ofBoost: id, s, now: now) >= cfg.maxStackSeconds - 1 { return .unavailable("Fully stacked") }
        if let cost = cfg.costGoldenBones, s.goldenBones < cost { return .notEnough }
        return .ok
    }

    /// Claims a boost. For rewarded-ad boosts the caller must have shown the ad
    /// (or the player owns ad removal) before calling.
    @discardableResult
    public func claimBoost(_ id: String, _ s: inout GameState, now: Date) -> ActionResult {
        let check = canClaimBoost(id, s, now: now)
        guard check == .ok, let cfg = config.boost(id) else { return check }
        if let cost = cfg.costGoldenBones { s.goldenBones -= cost }
        logClaim(id, &s, now: now)
        applyBoost(id, &s, now: now)
        return .ok
    }

    public func canPurchase(_ itemID: String, _ s: GameState, now: Date) -> ActionResult {
        guard let item = config.storeItem(itemID) else { return .unavailable("Unknown item") }
        if item.oneTime && s.purchases.ownedItems.contains(item.id) { return .unavailable("Owned") }
        if let limit = item.dailyLimit, claimsInLastDay(item.id, s, now: now) >= limit { return .unavailable("Daily limit reached") }
        if item.source == .goldenBones, let cost = item.costGoldenBones, s.goldenBones < cost { return .notEnough }
        return .ok
    }

    /// Completes a store purchase. For IAP items the caller must have confirmed
    /// payment; for rewarded-ad items the ad must have been shown.
    @discardableResult
    public func completePurchase(_ itemID: String, _ s: inout GameState, now: Date) -> ActionResult {
        let check = canPurchase(itemID, s, now: now)
        guard check == .ok, let item = config.storeItem(itemID) else { return check }
        if item.source == .goldenBones, let cost = item.costGoldenBones { s.goldenBones -= cost }
        if item.oneTime { s.purchases.ownedItems.insert(item.id) }
        if item.dailyLimit != nil { logClaim(item.id, &s, now: now) }
        let g = item.grants
        if let gb = g.goldenBones { s.goldenBones += gb }
        if let id = g.boostID { applyBoost(id, seconds: g.boostSeconds, &s, now: now) }
        if g.removeAds == true { s.purchases.removeAds = true }
        if let m = g.permanentProfitMultiplier { s.purchases.permanentProfitMultiplier *= m }
        if let h = g.extraOfflineHours { s.purchases.extraOfflineHours += h }
        if let w = g.timeWarpSeconds { _ = timeWarp(seconds: w, &s, now: now) }
        for d in g.dogs ?? [] where config.manager(d) != nil { s.managers[d, default: ManagerState()].recruited = true }
        syncTemplateCharacters(&s, now: now)
        return .ok
    }

    /// Instantly earns `seconds` of automated income in every unlocked territory.
    @discardableResult
    public func timeWarp(seconds: Double, _ s: inout GameState, now: Date) -> [String: Double] {
        let earnings = projectedEarnings(s, start: now, seconds: seconds, efficiency: 1)
        for (tid, amount) in earnings { credit(amount, to: tid, &s) }
        return earnings
    }

    // MARK: - Achievements and tutorial

    /// Marks newly met achievements. Returns the ones just unlocked.
    @discardableResult
    public func updateAchievements(_ s: inout GameState) -> [AchievementConfig] {
        var fresh: [AchievementConfig] = []
        for a in config.achievements where !s.achievementsUnlocked.contains(a.id) && evaluate(a.condition, s) {
            s.achievementsUnlocked.insert(a.id)
            fresh.append(a)
        }
        return fresh
    }

    @discardableResult
    public func claimAchievement(_ id: String, _ s: inout GameState) -> ActionResult {
        guard let a = config.achievements.first(where: { $0.id == id }) else { return .unavailable("Unknown") }
        guard s.achievementsUnlocked.contains(id) else { return .locked }
        guard !s.achievementsClaimed.contains(id) else { return .unavailable("Claimed") }
        s.achievementsClaimed.insert(id)
        s.goldenBones += a.rewardGoldenBones
        return .ok
    }

    public func currentTutorialStep(_ s: GameState) -> TutorialStepConfig? {
        guard s.settings.showTutorial, s.tutorialStep < config.tutorial.count else { return nil }
        return config.tutorial[s.tutorialStep]
    }

    /// Moves past every tutorial step whose goal is already met.
    @discardableResult
    public func advanceTutorial(_ s: inout GameState) -> Bool {
        var moved = false
        while s.tutorialStep < config.tutorial.count, evaluate(config.tutorial[s.tutorialStep].completion, s) {
            s.tutorialStep += 1
            moved = true
        }
        return moved
    }

    public func dismissTutorialStep(_ s: inout GameState) {
        if s.tutorialStep < config.tutorial.count { s.tutorialStep += 1 }
    }

    // MARK: - Territories

    public func isRevealed(territory t: TerritoryConfig, _ s: GameState) -> Bool {
        if s.territories[t.id]?.unlocked == true { return true }
        guard let c = t.revealCondition else { return true }
        return evaluate(c, s)
    }

    public func canUnlock(territory id: String, _ s: GameState) -> ActionResult {
        guard let t = config.territory(id), let u = t.unlock else { return .unavailable("Unknown") }
        guard s.territories[id]?.unlocked != true else { return .unavailable("Already open") }
        if let c = u.condition, !evaluate(c, s) { return .locked }
        guard coins(u.payFromTerritory, s) >= u.costCoins else { return .notEnough }
        return .ok
    }

    @discardableResult
    public func unlock(territory id: String, _ s: inout GameState) -> ActionResult {
        let check = canUnlock(territory: id, s)
        guard check == .ok, let u = config.territory(id)?.unlock else { return check }
        s.territories[u.payFromTerritory]!.coins -= u.costCoins
        s.territories[id, default: TerritoryState()].unlocked = true
        s.activeTerritoryID = id
        return .ok
    }

    public func switchTerritory(_ id: String, _ s: inout GameState) {
        if s.territories[id]?.unlocked == true { s.activeTerritoryID = id }
    }

    // MARK: - Prestige ("Bury the Bones")

    public func totalPedigree(forLifetime lifetime: Double) -> Double {
        let p = config.prestige
        return EconomyMath.prestigeTotal(lifetime: lifetime, divisor: p.divisor, scale: p.scale, exponent: p.exponent)
    }

    public func claimablePedigree(_ s: GameState) -> Double {
        max(0, totalPedigree(forLifetime: s.lifetimeEarnings) - s.pedigree)
    }

    public func canPrestige(_ s: GameState) -> Bool {
        s.runEarnings >= config.prestige.minRunEarnings && claimablePedigree(s) >= 1
    }

    /// Lifetime earnings at which one more pedigree point becomes claimable.
    public func lifetimeForNextPedigree(_ s: GameState) -> Double {
        let p = config.prestige
        let next = max(totalPedigree(forLifetime: s.lifetimeEarnings), s.pedigree) + 1
        return EconomyMath.lifetimeNeeded(forPrestigeTotal: next, divisor: p.divisor, scale: p.scale, exponent: p.exponent)
    }

    /// Resets businesses and coins in every territory; keeps pedigree,
    /// dogs (recruitment, levels), golden bones, purchases,
    /// achievements, active boosts and (by config) territory unlocks.
    @discardableResult
    public func prestige(_ s: inout GameState) -> Double {
        guard canPrestige(s) else { return 0 }
        let gained = claimablePedigree(s)
        s.pedigree += gained
        s.prestigeCount += 1
        s.runEarnings = 0
        for t in config.territories {
            let keep = config.prestige.retainsTerritoryUnlocks && s.territories[t.id]?.unlocked == true
            s.territories[t.id] = freshTerritory(t, unlocked: keep || t.unlock == nil)
        }
        if s.territories[s.activeTerritoryID]?.unlocked != true {
            s.activeTerritoryID = config.territories.first?.id ?? ""
        }
        s.pendingOffline = nil
        return gained
    }

    // MARK: - Offline progress

    public func offlineCapSeconds(_ s: GameState) -> Double {
        var hours = config.offline.baseCapHours + s.purchases.extraOfflineHours
        for m in config.managers where s.managers[m.id]?.recruited == true {
            hours += managerStats(m, level: s.managers[m.id]?.level ?? 1).offlineHours
        }
        return min(hours, config.offline.maxCapHours) * 3600
    }

    public func offlineEfficiency(_ s: GameState) -> Double { config.offline.baseEfficiency }

    /// Automated earnings over [start, start + seconds], split at every boost and
    /// ability expiry so time-limited multipliers are only counted while active.
    public func projectedEarnings(_ s: GameState, start: Date, seconds: Double, efficiency: Double) -> [String: Double] {
        guard seconds > 0, seconds.isFinite else { return [:] }
        var points: Set<Double> = [0, seconds]
        for b in s.activeBoosts {
            let t = b.expiresAt.timeIntervalSince(start)
            if t > 0 && t < seconds { points.insert(t) }
        }
        for ms in s.managers.values {
            if let until = ms.abilityActiveUntil {
                let t = until.timeIntervalSince(start)
                if t > 0 && t < seconds { points.insert(t) }
            }
        }
        let sorted = points.sorted()
        var result: [String: Double] = [:]
        for i in 0..<(sorted.count - 1) {
            let a = sorted[i], b = sorted[i + 1]
            let mid = start.addingTimeInterval((a + b) / 2)
            for t in config.territories where s.territories[t.id]?.unlocked == true {
                let rate = territoryIncomePerSecond(t.id, s, now: mid)
                if rate > 0 { result[t.id, default: 0] += rate * (b - a) * efficiency }
            }
        }
        return result
    }

    /// Call on launch and on returning to the foreground. Credits time away
    /// exactly once:
    ///  - `lastActiveAt` always moves to `now`, so relaunching can't pay twice;
    ///  - a clock moved backwards pays nothing;
    ///  - time is capped; short absences are simply simulated;
    ///  - earnings wait in `pendingOffline` until claimed (survives being killed
    ///    before claiming, merges with a later absence instead of replacing it).
    @discardableResult
    public func resume(_ s: inout GameState, now: Date) -> OfflineReport? {
        let last = s.lastActiveAt
        let raw = now.timeIntervalSince(last)
        guard raw.isFinite else { s.lastActiveAt = now; return nil }
        if raw < -config.offline.clockRollbackToleranceSeconds {
            s.stats.clockAnomalies += 1
            s.lastActiveAt = now
            return nil
        }
        let away = max(0, raw)
        if away < config.offline.minSecondsForReport {
            advance(&s, by: away, now: now)
            s.lastActiveAt = now
            return nil
        }
        let cap = offlineCapSeconds(s)
        let credited = min(away, cap)
        let efficiency = offlineEfficiency(s)
        let earnings = projectedEarnings(s, start: last, seconds: credited, efficiency: efficiency)

        for t in config.territories where s.territories[t.id]?.unlocked == true {
            for b in t.businesses {
                let r = BusinessRef(territoryID: t.id, businessID: b.id)
                guard var bs = s.territories[t.id]?.businesses[b.id], bs.level > 0 else { continue }
                let cycle = cycleSeconds(r, s, now: last)
                bs.progress = (bs.progress + credited / cycle).truncatingRemainder(dividingBy: 1)
                s.territories[t.id]?.businesses[b.id] = bs
            }
        }

        accrueCareerXP(&s, seconds: credited * catalog.kennel.offlineXPEfficiency)
        s.lastActiveAt = now
        s.stats.offlineSessions += 1
        var report = OfflineReport(creditedSeconds: credited, awaySeconds: away, capSeconds: cap,
                                   efficiency: efficiency, earnings: earnings)
        if let pending = s.pendingOffline {
            report.creditedSeconds += pending.creditedSeconds
            report.awaySeconds += pending.awaySeconds
            for (k, v) in pending.earnings { report.earnings[k, default: 0] += v }
        }
        s.pendingOffline = report
        s.activeBoosts.removeAll { $0.expiresAt <= now }
        return report
    }

    /// Pays out the pending offline report (`multiplier` 2 after a rewarded ad).
    @discardableResult
    public func claimOffline(_ s: inout GameState, multiplier: Double = 1) -> Double {
        guard let report = s.pendingOffline else { return 0 }
        var total = 0.0
        for (tid, amount) in report.earnings {
            let paid = amount * max(1, multiplier)
            credit(paid, to: tid, &s)
            total += paid
        }
        s.pendingOffline = nil
        return total
    }
}
