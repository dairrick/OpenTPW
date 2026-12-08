import SwiftUI
import IdleEngine

/// Floating "+12.5K" shown on a business row when it pays out.
struct CoinPop: Identifiable, Equatable {
    let id = UUID()
    let amount: Double
}

/// A dog speech bubble in the header (lines come from the reused DogReactions table).
struct Bark: Identifiable, Equatable {
    let id = UUID()
    let dog: DogID
    let pose: DogPose
    let text: String?
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

/// The running game. Same responsibilities as the original GameStore (owns the
/// loop, real elapsed time, autosave, offline progress, lifecycle, events), but
/// every rule is delegated to the data-driven IdleEngine.
@MainActor
final class GameStore: ObservableObject {
    let config: EconomyConfig
    /// Breeds, looks, wardrobe and careers (characters.json).
    let catalog: CharacterCatalog
    let sim: IdleSimulation
    let ads: RewardedAdProvider
    let purchases: PurchaseProvider

    @Published private(set) var state: GameState
    @Published var buyAmount: BuyAmount = .count(1)
    @Published private(set) var pops: [String: CoinPop] = [:]
    @Published private(set) var bark: Bark?
    @Published var toast: Toast?
    @Published private(set) var adInProgress = false
    @Published private(set) var purchaseInProgress = false
    @Published var notice: String?
    /// Development only: multiplies elapsed time (1 = normal).
    @Published var timeScale: Double = 1

    private let saveStore: SaveStore
    private var loop: Task<Void, Never>?
    private var lastTick = Date()
    private var lastSlowTick = Date()
    private var lastSave = Date()
    private var pendingPops: [String: Double] = [:]
    private var lastPopAt: [String: Date] = [:]
    private var barkClear: Task<Void, Never>?
    private var toastClear: Task<Void, Never>?

    static let tickSeconds: Double = 0.1
    static let autosaveSeconds: Double = 10

    init(saveStore: SaveStore? = nil,
         ads: RewardedAdProvider = MonetizationFactory.makeAds(),
         purchases: PurchaseProvider = MonetizationFactory.makePurchases()) {
        guard let url = Bundle.main.url(forResource: "economy", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("economy.json is missing from the app bundle")
        }
        do {
            config = try EconomyConfig.load(from: data)
        } catch {
            fatalError("economy.json failed to load: \(error)")
        }
        var catalogProblem: String?
        if let url = Bundle.main.url(forResource: "characters", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            do {
                catalog = try CharacterCatalog.load(from: data, economy: config)
            } catch {
                catalog = .empty
                catalogProblem = "characters.json failed to load, so the kennel is off: \(error)"
            }
        } else {
            catalog = .empty
            catalogProblem = "characters.json is missing, so the kennel is off."
        }
        sim = IdleSimulation(config: config, catalog: catalog)
        self.ads = ads
        self.purchases = purchases
        let store = saveStore ?? FileSaveStore(directory: Self.saveDirectory, gameVersion: Self.gameVersion)
        self.saveStore = store

        let result = store.load()
        var s = result.state ?? sim.newGame(now: Date())
        sim.normalize(&s)
        state = s
        switch result.outcome {
        case .recoveredFromBackup: notice = "Your save was damaged, so the backup copy was loaded."
        case .startedFreshAfterCorruption: notice = "Your save couldn't be read, so a new empire was started. The damaged file was kept."
        default: break
        }
        if let catalogProblem { notice = catalogProblem }
    }

    static var saveDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        // Separate folder from the original game, so both apps can be compared side by side.
        return base.appendingPathComponent("GoodBoyEmpireIdle", isDirectory: true)
    }

    static var gameVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
    }

    // MARK: - Convenience reads for views

    var now: Date { Date() }
    var activeTerritory: TerritoryConfig { config.territory(state.activeTerritoryID) ?? config.territories[0] }
    var coins: Double { sim.coins(state.activeTerritoryID, state) }
    var incomePerSecond: Double { sim.territoryIncomePerSecond(state.activeTerritoryID, state, now: now) }
    var buyOptions: [BuyAmount] { BuyAmount.options(from: config.buyAmounts) }
    var adsAvailable: Bool { ads.isAvailable || state.purchases.removeAds }

    func ref(_ business: BusinessConfig) -> BusinessRef {
        BusinessRef(territoryID: sim.ref(forBusiness: business.id)?.territoryID ?? state.activeTerritoryID,
                    businessID: business.id)
    }

    var unclaimedAchievements: Int { state.achievementsUnlocked.subtracting(state.achievementsClaimed).count }

    /// True until the player has picked and named their first dog.
    var needsStarterChoice: Bool { state.starterDog == nil }

    var starterID: String { config.starterManager.id }

    func dogName(_ id: String) -> String {
        guard let m = config.manager(id) else { return id }
        return sim.displayName(m, state)
    }

    /// Accent color for a dog's cards and bubbles.
    func tint(for id: String) -> Color {
        switch id {
        case "diesel": return Theme.diesel
        case "yeti": return Theme.yeti
        default:
            guard let m = config.manager(id), m.kind != .starter else { return Theme.diesel }
            return Theme.color(forRarity: m.rarity)
        }
    }

    /// Guide text with the player's dog name filled in.
    func tutorialText(_ step: TutorialStepConfig) -> String {
        step.text.replacingOccurrences(of: "{og}", with: dogName(starterID))
    }

    // MARK: - Lifecycle

    func activate() {
        guard loop == nil else { return }
        let now = Date()
        var s = state
        let report = sim.resume(&s, now: now)
        state = s
        lastTick = now
        lastSlowTick = now
        save()
        if report != nil { react(.welcomeBack) }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: UInt64(Self.tickSeconds * 1_000_000_000))
            }
        }
    }

    func suspend() {
        tick()
        loop?.cancel()
        loop = nil
        var s = state
        s.lastActiveAt = Date()
        state = s
        save()
    }

    private func tick() {
        let now = Date()
        let realDT = min(max(0, now.timeIntervalSince(lastTick)), 2)
        lastTick = now
        var s = state
        let events = sim.advance(&s, by: realDT * timeScale, now: now)
        s.lastActiveAt = now
        var fresh: [AchievementConfig] = []
        var wardrobeNews = WardrobeNews()
        if now.timeIntervalSince(lastSlowTick) >= 1 {
            lastSlowTick = now
            fresh = sim.updateAchievements(&s)
            sim.advanceTutorial(&s)
            wardrobeNews = sim.refreshWardrobe(&s, now: now)
        }
        state = s
        for e in events { pendingPops[e.ref.businessID, default: 0] += e.amount }
        flushPops(now: now)
        for a in fresh {
            showToast(icon: "trophy.fill", title: "Achievement: \(a.name)", detail: "+\(BigNumber.format(a.rewardGoldenBones)) \(config.currency.premium) to claim")
            react(.milestone)
        }
        for c in wardrobeNews.collections {
            showToast(icon: "rosette", title: "Collection complete: \(c.name)",
                      detail: c.rewardTitle.map { "New title: \($0)" } ?? "Nice look!")
            HapticsService.celebrate()
        }
        if wardrobeNews.collections.isEmpty, let item = wardrobeNews.items.first {
            showToast(icon: "tshirt.fill", title: "New in the wardrobe",
                      detail: wardrobeNews.items.count == 1 ? item.name : "\(item.name) and \(wardrobeNews.items.count - 1) more")
        }
        if now.timeIntervalSince(lastSave) >= Self.autosaveSeconds { save() }
    }

    private func flushPops(now: Date) {
        for (id, amount) in pendingPops {
            if now.timeIntervalSince(lastPopAt[id] ?? .distantPast) >= 0.45 {
                pops[id] = CoinPop(amount: amount)
                lastPopAt[id] = now
                pendingPops[id] = nil
            }
        }
    }

    // MARK: - Saving

    func save() {
        var s = state
        s.saveGeneration += 1
        s.updatedAt = Date()
        do {
            try saveStore.save(s)
            state = s
            lastSave = Date()
        } catch {
            notice = "Couldn't save: \(error)"
        }
    }

    private func mutate(save shouldSave: Bool = false, _ body: (inout GameState) -> Void) {
        var s = state
        body(&s)
        state = s
        if shouldSave { save() }
    }

    // MARK: - Businesses

    func buy(_ ref: BusinessRef) {
        guard let b = sim.businessConfig(ref) else { return }
        let before = sim.level(ref, state)
        var bought = 0
        mutate(save: true) { bought = sim.buy(ref, amount: buyAmount, &$0, now: now) }
        guard bought > 0 else { HapticsService.denied(); return }
        HapticsService.purchase()
        let after = before + bought
        if before == 0 {
            showToast(icon: b.symbol, title: "New business!", detail: "\(b.name) is open.")
            react(.bigPurchase)
        } else if let crossed = sim.milestones(for: b).last(where: { $0.level > before && $0.level <= after }) {
            let what = crossed.kind == .profit ? "Profit" : "Speed"
            showToast(icon: "star.fill", title: "\(b.name) Lv \(crossed.level)!", detail: "\(what) \(NumberFormatting.multiplier(crossed.factor))")
            HapticsService.celebrate()
            react(.milestone)
        } else {
            react(.purchase)
        }
    }

    // MARK: - Dogs

    func chooseStarter(breedID: String, name: String) {
        let first = state.starterDog == nil
        mutate(save: true) { _ = sim.chooseStarter(breed: breedID, name: name, &$0) }
        HapticsService.celebrate()
        if first {
            barkFor(DogID(rawValue: starterID), pose: .happy, text: "Let's build an empire!")
        }
    }

    func recruit(_ id: String) {
        guard let m = config.manager(id) else { return }
        if m.kind == .exclusive {
            if let item = m.storeItemID { Task { await buyStoreItem(item) } }
            return
        }
        var result = ActionResult.locked
        mutate(save: true) { result = sim.recruit(id, &$0) }
        if result == .ok {
            welcome(m)
        } else { HapticsService.denied() }
    }

    private func welcome(_ m: ManagerConfig) {
        HapticsService.celebrate()
        showToast(icon: "pawprint.fill", title: "\(m.name) joined the pack!",
                  detail: "Now boosting \(sim.managedBusinesses(m).count) businesses.")
        barkFor(DogID(rawValue: m.id), pose: .excited, text: PackLines.joined.randomElement()!)
    }

    func levelUp(_ id: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.levelUp(id, &$0) }
        if result == .ok { HapticsService.purchase(); react(.upgrade) } else { HapticsService.denied() }
    }

    func activateAbility(_ id: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.activateAbility(id, &$0, now: now) }
        if result == .ok, let m = config.manager(id) {
            HapticsService.celebrate()
            barkFor(DogID(rawValue: id), pose: .excited, text: m.ability.name)
        } else { HapticsService.denied() }
    }

    // MARK: - Kennel (individual dogs, wardrobe, careers)

    var kennelEnabled: Bool { !catalog.breeds.isEmpty }

    func dog(_ id: String) -> DogCharacter? { state.kennel.dog(id) }

    func look(_ dog: DogCharacter) -> ResolvedLook? { catalog.resolve(dog.appearance) }

    func worn(_ dog: DogCharacter) -> [WornItem] { catalog.worn(dog.equipped) }

    /// "Manager at Dig Spot Excavation" / "Off duty".
    func jobLine(_ d: DogCharacter) -> String {
        let title = catalog.rung(d.careerRung).title
        guard let job = d.job, let b = sim.businessConfig(job) else { return "\(title) · Off duty" }
        return "\(title) at \(b.name)"
    }

    /// Kennel order: your first dog, favorites, then by arrival.
    var kennelDogs: [DogCharacter] {
        let starter = starterID
        return state.kennel.dogs.enumerated().sorted { a, b in
            func rank(_ d: DogCharacter) -> Int { d.templateID == starter ? 0 : (d.favorite ? 1 : 2) }
            return (rank(a.element), a.offset) < (rank(b.element), b.offset)
        }.map(\.element)
    }

    @discardableResult
    func adopt(_ look: DogAppearance, name: String, personalityID: String) -> Bool {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.adopt(look, name: name, personalityID: personalityID, &$0, now: now) }
        guard result == .ok, let d = state.kennel.dogs.last else { report(result); return false }
        HapticsService.celebrate()
        showToast(icon: "house.fill", title: "Welcome home, \(d.name)!",
                  detail: "Give them a job to start their career.")
        return true
    }

    func renameDog(_ id: String, to name: String) { mutate(save: true) { _ = sim.renameDog(id, to: name, &$0) } }

    func setFavorite(_ id: String, _ on: Bool) { mutate(save: true) { sim.setFavorite(id, on, &$0) } }

    func setPersonality(_ id: String, _ personalityID: String) { mutate(save: true) { sim.setPersonality(id, personalityID, &$0) } }

    func setAppearance(_ id: String, _ look: DogAppearance) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.setAppearance(id, look, &$0) }
        if result != .ok { report(result) }
    }

    func equip(_ itemID: String, colorIndex: Int, on dogID: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.equip(itemID, colorIndex: colorIndex, on: dogID, &$0) }
        if result == .ok { HapticsService.purchase() } else { report(result) }
    }

    func unequip(slot: String, on dogID: String) { mutate(save: true) { sim.unequip(slot: slot, on: dogID, &$0) } }

    func getItem(_ itemID: String) {
        guard let item = catalog.item(itemID) else { return }
        var result = ActionResult.locked
        mutate(save: true) {
            switch sim.itemAvailability(item, $0, now: now) {
            case .buy: result = sim.buyItem(itemID, &$0, now: now)
            case .claimable: result = sim.claimItem(itemID, &$0, now: now)
            default: result = .locked
            }
        }
        if result == .ok {
            HapticsService.celebrate()
            showToast(icon: "tshirt.fill", title: "\(item.name) added", detail: "Find it in every dog's wardrobe.")
        } else { report(result) }
    }

    func saveOutfit(_ dogID: String, name: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.saveOutfit(dogID, name: name, &$0) }
        if result == .ok { HapticsService.purchase() } else { report(result) }
    }

    func applyOutfit(_ dogID: String, outfitID: String) {
        mutate(save: true) { _ = sim.applyOutfit(dogID, outfitID: outfitID, &$0) }
        HapticsService.purchase()
    }

    func deleteOutfit(_ dogID: String, outfitID: String) { mutate(save: true) { sim.deleteOutfit(dogID, outfitID: outfitID, &$0) } }

    func assignJob(_ dogID: String, to ref: BusinessRef?, replacing: Bool = false) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.assignJob(dogID, to: ref, replacing: replacing, &$0, now: now) }
        guard result == .ok else { report(result); return }
        HapticsService.purchase()
        if let ref, let d = dog(dogID), let b = sim.businessConfig(ref) {
            showToast(icon: "briefcase.fill", title: "\(d.name) started at \(b.name)",
                      detail: "+\(Int((sim.jobBonus(d, at: ref) * 100).rounded()))% profit there.")
        }
    }

    func promote(_ dogID: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.promote(dogID, &$0) }
        guard result == .ok, let d = dog(dogID) else { HapticsService.denied(); return }
        HapticsService.celebrate()
        showToast(icon: "star.circle.fill", title: "\(d.name) is now \(catalog.rung(d.careerRung).title)!",
                  detail: "Career bonus +\(Int((catalog.rung(d.careerRung).profitBonus * 100).rounded()))% profit.")
        if let t = d.templateID { barkFor(DogID(rawValue: t), pose: .excited, text: "Promoted!") }
    }

    func setActiveTitle(_ title: String?) { mutate(save: true) { sim.setActiveTitle(title, &$0) } }

    private func report(_ result: ActionResult) {
        HapticsService.denied()
        if case .unavailable(let message) = result { showToast(icon: "exclamationmark.circle.fill", title: "Not yet", detail: message) }
    }

    // MARK: - Boosts, store, offline (async because ads / payments are)

    func claimBoost(_ id: String) async {
        guard let cfg = config.boost(id), sim.canClaimBoost(id, state, now: now) == .ok else { HapticsService.denied(); return }
        if cfg.source == .rewardedAd && !state.purchases.removeAds {
            guard await watchAd(placement: "boost_\(id)") else { return }
        }
        mutate(save: true) { _ = sim.claimBoost(id, &$0, now: now) }
        HapticsService.celebrate()
        showToast(icon: "bolt.fill", title: cfg.name, detail: cfg.description)
    }

    func buyStoreItem(_ id: String) async {
        guard let item = config.storeItem(id), sim.canPurchase(id, state, now: now) == .ok else { HapticsService.denied(); return }
        switch item.source {
        case .rewardedAd:
            if !state.purchases.removeAds {
                guard await watchAd(placement: "store_\(id)") else { return }
            }
        case .iap:
            guard let productID = item.productID else { return }
            purchaseInProgress = true
            let outcome = await purchases.purchase(productID: productID)
            purchaseInProgress = false
            guard outcome == .purchased else {
                if case .failed(let message) = outcome { notice = "Purchase failed: \(message)" }
                return
            }
        case .goldenBones:
            break
        }
        let coinsBefore = coins
        mutate(save: true) { _ = sim.completePurchase(id, &$0, now: now) }
        if let dogID = item.grants.dogs?.first, let m = config.manager(dogID) {
            welcome(m)
            return
        }
        HapticsService.celebrate()
        let gained = coins - coinsBefore
        let detail = item.grants.timeWarpSeconds != nil ? "+\(BigNumber.format(gained)) \(config.currency.primary)" : item.description
        showToast(icon: item.symbol, title: item.name, detail: detail)
        react(.bigPurchase)
    }

    func restorePurchases() async {
        let owned = await purchases.restore()
        let ids = config.storeItems.filter { $0.oneTime && owned.contains($0.productID ?? "") }.map(\.id)
        mutate(save: true) { s in
            for id in ids where !s.purchases.ownedItems.contains(id) { _ = sim.completePurchase(id, &s, now: now) }
        }
        showToast(icon: "arrow.clockwise", title: "Restore complete",
                  detail: ids.isEmpty ? "No purchases to restore." : "\(ids.count) item(s) restored.")
    }

    func claimOffline(doubled: Bool) async {
        guard state.pendingOffline != nil else { return }
        var multiplier = 1.0
        if doubled {
            if state.purchases.removeAds {
                multiplier = config.offline.adMultiplier
            } else if await watchAd(placement: "offline_double") {
                multiplier = config.offline.adMultiplier
            } else {
                return
            }
        } else if state.purchases.removeAds {
            multiplier = config.offline.adMultiplier
        }
        mutate(save: true) { _ = sim.claimOffline(&$0, multiplier: multiplier) }
        HapticsService.celebrate()
        react(.welcomeBack)
    }

    private func watchAd(placement: String) async -> Bool {
        guard ads.isAvailable, !adInProgress else { return false }
        adInProgress = true
        let rewarded = await ads.showRewardedAd(placement: placement)
        adInProgress = false
        return rewarded
    }

    // MARK: - Territories, prestige, achievements, tutorial

    func unlockTerritory(_ id: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.unlock(territory: id, &$0) }
        if result == .ok, let t = config.territory(id) {
            HapticsService.celebrate()
            showToast(icon: "map.fill", title: "Welcome to \(t.name)!", detail: t.subtitle)
            react(.yardBuilt)
        } else { HapticsService.denied() }
    }

    func switchTerritory(_ id: String) { mutate { sim.switchTerritory(id, &$0) } }

    func prestige() {
        var gained = 0.0
        mutate(save: true) { gained = sim.prestige(&$0) }
        guard gained > 0 else { return }
        HapticsService.celebrate()
        showToast(icon: "map.fill", title: "Bones buried!", detail: "+\(BigNumber.format(gained)) \(config.currency.prestige). Every business now earns more.")
        react(.treasureFound)
    }

    func claimAchievement(_ id: String) {
        var result = ActionResult.locked
        mutate(save: true) { result = sim.claimAchievement(id, &$0) }
        if result == .ok { HapticsService.celebrate() }
    }

    func dismissTutorialStep() { mutate(save: true) { sim.dismissTutorialStep(&$0) } }

    func setHaptics(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: HapticsService.settingKey)
        mutate(save: true) { $0.settings.haptics = on }
    }

    func setTutorial(_ on: Bool) {
        mutate(save: true) {
            $0.settings.showTutorial = on
            if on { $0.tutorialStep = 0 }
        }
    }

    // MARK: - Dog reactions (reused DogReactions table)

    /// Picks one dog from the pack to react. Diesel and Yeti use the original
    /// game's lines; every other dog (including the player's own) uses
    /// `PackLines`. The player's dog reacts most often.
    func react(_ trigger: ReactionTrigger) {
        var options: [DogReaction] = (DogReactions.table[trigger] ?? []).filter { sim.isRecruited($0.dog.rawValue, state) }
        if let lines = PackLines.table[trigger] {
            let others = config.managers.filter { sim.isRecruited($0.id, state) && $0.id != "diesel" && $0.id != "yeti" }
            for m in others {
                let weight = m.kind == .starter ? 3 : 1
                for _ in 0..<weight {
                    options.append(DogReaction(dog: DogID(rawValue: m.id), pose: lines.pose, lines: lines.lines, bubbleChance: lines.bubbleChance))
                }
            }
        }
        guard let r = options.randomElement() else { return }
        let text = Double.random(in: 0...1) <= r.bubbleChance ? r.lines.randomElement() : nil
        if text == nil && bark != nil { return }
        showBark(Bark(dog: r.dog, pose: r.pose, text: text))
    }

    private func barkFor(_ dog: DogID, pose: DogPose, text: String) {
        showBark(Bark(dog: dog, pose: pose, text: text))
    }

    private func showBark(_ b: Bark) {
        bark = b
        barkClear?.cancel()
        barkClear = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            self?.bark = nil
        }
    }

    func showToast(icon: String, title: String, detail: String) {
        toast = Toast(icon: icon, title: title, detail: detail)
        toastClear?.cancel()
        toastClear = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: - Development tools (UI only exists in DEBUG builds)

    #if DEBUG
    func debugGrantCoins(multiplier: Double) {
        mutate(save: true) { s in
            let current = sim.coins(s.activeTerritoryID, s)
            sim.credit(max(1_000, current * multiplier), to: s.activeTerritoryID, &s)
        }
    }

    func debugGrantGoldenBones(_ n: Double) { mutate(save: true) { $0.goldenBones += n } }

    func debugUnlockAllBusinesses() {
        mutate(save: true) { s in
            let tid = s.activeTerritoryID
            for b in activeTerritory.businesses where (s.territories[tid]?.businesses[b.id]?.level ?? 0) == 0 {
                s.territories[tid]?.businesses[b.id]?.level = 1
            }
        }
    }

    func debugRecruitAll() {
        mutate(save: true) { s in for m in config.managers { s.managers[m.id]?.recruited = true } }
    }

    func debugUnlockWardrobe() {
        mutate(save: true) { s in for item in catalog.items { s.kennel.ownedItems.insert(item.id) } }
    }

    func debugCareerXP(hours: Double) {
        mutate(save: true) { s in for i in s.kennel.dogs.indices { s.kennel.dogs[i].xp += hours * 3600 } }
    }

    func debugUnlockAllTerritories() {
        mutate(save: true) { s in for t in config.territories { s.territories[t.id]?.unlocked = true } }
    }

    /// Pretends the app was closed for `hours`, then runs the normal resume path.
    func debugSimulateOffline(hours: Double) {
        mutate(save: true) { s in
            s.lastActiveAt = Date().addingTimeInterval(-hours * 3600)
            _ = sim.resume(&s, now: Date())
        }
    }

    func debugMakePrestigeEligible() {
        mutate(save: true) { s in
            let needed = max(config.prestige.minRunEarnings - s.runEarnings, sim.lifetimeForNextPedigree(s) - s.lifetimeEarnings)
            if needed > 0 { sim.credit(needed * 1.01, to: s.activeTerritoryID, &s) }
        }
    }

    func debugResetAbilityCooldowns() {
        mutate(save: true) { s in for id in s.managers.keys { s.managers[id]?.abilityReadyAt = nil } }
    }

    func debugReset() {
        saveStore.deleteAll()
        var fresh = sim.newGame(now: Date())
        sim.normalize(&fresh)
        state = fresh
        pops = [:]
        save()
    }

    var debugSaveJSON: String { FileSaveStore.prettyJSON(state) }
    #endif
}
