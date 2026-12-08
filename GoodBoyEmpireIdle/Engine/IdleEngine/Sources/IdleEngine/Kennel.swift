import Foundation

/// Where a wardrobe item stands for the player right now.
public enum ItemAvailability: Equatable {
    case owned
    /// Can be claimed for free right now (seasonal event item in season).
    case claimable
    /// Can be bought for this many Golden Bones.
    case buy(Double)
    /// Not available until the condition is met (nil: a collection reward).
    case locked(Condition?)
    /// Reserved for future real-money cosmetics. Not obtainable in this build.
    case storeOnly
    case outOfSeason
}

/// Wardrobe changes found by `refreshWardrobe` (for toasts).
public struct WardrobeNews: Equatable {
    public var items: [WardrobeItem] = []
    public var collections: [WardrobeCollection] = []
    public var isEmpty: Bool { items.isEmpty && collections.isEmpty }
    public init() {}
}

// Character rules: adoption, looks, wardrobe, outfits and careers.
// Breed never changes gameplay. A dog's only gameplay effect beyond its
// manager boost (named dogs) is its career bonus at the one business it works at.
extension IdleSimulation {

    var kennelEnabled: Bool { !catalog.breeds.isEmpty }

    // MARK: - Keeping the kennel consistent

    /// Repairs a loaded kennel against the current content. Never deletes a dog.
    func normalizeKennel(_ s: inout GameState, now: Date) {
        guard kennelEnabled else { return }
        var seenTemplates = Set<String>()
        var takenJobs = Set<BusinessRef>()
        for i in s.kennel.dogs.indices {
            var d = s.kennel.dogs[i]
            if let t = d.templateID, config.manager(t) == nil || !seenTemplates.insert(t).inserted { d.templateID = nil }
            d.appearance = repairedAppearance(d.appearance, templateID: d.templateID, s)
            if catalog.personality(d.personalityID) == nil { d.personalityID = defaultPersonality(for: d.templateID ?? d.id) }
            let archetype = catalog.resolve(d.appearance)?.archetype.id ?? ""
            d.equipped = d.equipped.filter { slot, e in
                guard let item = catalog.item(e.itemID), item.slot == slot else { return false }
                return item.fits(archetype)
            }
            for (slot, e) in d.equipped {
                let count = catalog.item(e.itemID)?.colors.count ?? 1
                if e.colorIndex < 0 || e.colorIndex >= count { d.equipped[slot]?.colorIndex = 0 }
            }
            if let job = d.job {
                if businessConfig(job) == nil || ref(forBusiness: job.businessID) != job || !takenJobs.insert(job).inserted {
                    d.job = nil
                    if let last = d.history.indices.last, d.history[last].endedAt == nil { d.history[last].endedAt = now; d.history[last].endRung = d.careerRung }
                }
            }
            d.careerRung = min(max(0, d.careerRung), catalog.careerLadder.count - 1)
            if !d.xp.isFinite || d.xp < 0 { d.xp = 0 }
            d.skills = d.skills.filter { $0.value.isFinite && $0.value >= 0 }
            s.kennel.dogs[i] = d
        }
        s.kennel.nextSerial = max(s.kennel.nextSerial, s.kennel.dogs.count + 1)
        s.kennel.ownedItems = s.kennel.ownedItems.filter { catalog.item($0) != nil }
        if let title = s.kennel.activeTitle, !s.kennel.titles.contains(title) { s.kennel.activeTitle = nil }
        syncTemplateCharacters(&s, now: now)
        _ = refreshWardrobe(&s, now: now)
    }

    /// Creates the character for every recruited named dog that doesn't have one.
    func syncTemplateCharacters(_ s: inout GameState, now: Date) {
        guard kennelEnabled else { return }
        for m in config.managers where isRecruited(m.id, s) && s.kennel.dog(forTemplate: m.id) == nil {
            let name: String
            let look: DogAppearance?
            if m.kind == .starter {
                guard let starter = s.starterDog else { continue }
                name = starter.name
                look = catalog.starterLooks[starter.breedID]
            } else {
                name = m.name
                look = catalog.templateLooks[m.id]
            }
            guard let look else { continue }
            let id = "dog\(s.kennel.nextSerial)"
            s.kennel.nextSerial += 1
            s.kennel.dogs.append(DogCharacter(id: id, name: name, templateID: m.id, appearance: look,
                                              personalityID: defaultPersonality(for: m.id), acquiredAt: now))
        }
        for d in s.kennel.dogs { s.kennel.discoveredBreeds.insert(d.appearance.breedID) }
    }

    /// Keeps the starter's character in step with the starter picker.
    func syncStarterCharacter(_ s: inout GameState, now: Date, breedChanged: Bool) {
        guard kennelEnabled, let starter = s.starterDog else { return }
        guard let i = s.kennel.dogs.firstIndex(where: { $0.templateID == config.starterManager.id }) else {
            syncTemplateCharacters(&s, now: now); return
        }
        s.kennel.dogs[i].name = starter.name
        if breedChanged, let look = catalog.starterLooks[starter.breedID], look.breedID != s.kennel.dogs[i].appearance.breedID {
            s.kennel.dogs[i].appearance = look
            dropItemsThatDontFit(dogAt: i, &s)
        }
        s.kennel.discoveredBreeds.insert(s.kennel.dogs[i].appearance.breedID)
    }

    func defaultPersonality(for key: String) -> String {
        guard !catalog.personalities.isEmpty else { return "" }
        let hash = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        return catalog.personalities[hash % catalog.personalities.count].id
    }

    /// The first option the breed allows for every field that is no longer valid.
    func repairedAppearance(_ a: DogAppearance, templateID: String?, _ s: GameState) -> DogAppearance {
        if appearanceProblem(a, s) == nil { return a }
        if let t = templateID, let m = config.manager(t) {
            if m.kind == .starter, let b = s.starterDog?.breedID, let look = catalog.starterLooks[b] { return look }
            if let look = catalog.templateLooks[t] { return look }
        }
        guard let breed = catalog.breed(a.breedID) ?? catalog.breeds.first(where: { $0.availability == "shelter" }) ?? catalog.breeds.first else { return a }
        var r = a
        if r.breedID != breed.id { r = defaultAppearance(for: breed) }
        if !breed.sizeVarieties.contains(where: { $0.id == r.sizeID }) { r.sizeID = breed.sizeVarieties[0].id }
        if !breed.coatVarieties.contains(where: { $0.id == r.coatID }) { r.coatID = breed.coatVarieties[0].id }
        if !breed.colors.contains(r.colorID) && !fantasyColorAllowed(r.colorID, s) { r.colorID = breed.colors[0] }
        if !breed.markings.contains(r.markingID) { r.markingID = breed.markings[0] }
        if catalog.marking(r.markingID)?.usesSecondColor == true {
            let allowed = breed.markingColors ?? breed.colors
            if !allowed.contains(r.markingColorID ?? "") { r.markingColorID = allowed.first }
        }
        if !breed.eyeColors.contains(r.eyeColorID) { r.eyeColorID = breed.eyeColors[0] }
        if let e = r.ears, !(breed.earOptions ?? [breed.ears]).contains(e) { r.ears = nil }
        return r
    }

    // MARK: - Looks

    public func defaultAppearance(for breed: BreedRecord) -> DogAppearance {
        let marking = breed.markings[0]
        let usesSecond = catalog.marking(marking)?.usesSecondColor == true
        return DogAppearance(breedID: breed.id, sizeID: breed.sizeVarieties[0].id, coatID: breed.coatVarieties[0].id,
                             colorID: breed.colors[0], markingID: marking,
                             markingColorID: usesSecond ? (breed.markingColors ?? breed.colors).first : nil,
                             eyeColorID: breed.eyeColors[0])
    }

    /// Fantasy colors work on any breed once their unlock condition is met.
    public func fantasyColorAllowed(_ colorID: String, _ s: GameState) -> Bool {
        guard let c = catalog.color(colorID), c.fantasy else { return false }
        return c.unlock.map { evaluate($0, s) } ?? true
    }

    public func appearanceProblem(_ a: DogAppearance, _ s: GameState) -> String? {
        if let p = catalog.appearanceProblem(a, allowFantasy: true) { return p }
        if catalog.color(a.colorID)?.fantasy == true && !fantasyColorAllowed(a.colorID, s) { return "That color isn't unlocked yet" }
        return nil
    }

    public func resolvedLook(_ dogID: String, _ s: GameState) -> ResolvedLook? {
        s.kennel.dog(dogID).flatMap { catalog.resolve($0.appearance) }
    }

    /// Named story dogs keep their real-life look (identity lock); the
    /// player's own dog and adopted dogs can be restyled.
    public func canRestyle(_ d: DogCharacter) -> Bool {
        guard let t = d.templateID else { return true }
        return config.manager(t)?.kind == .starter
    }

    @discardableResult
    public func setAppearance(_ dogID: String, _ a: DogAppearance, _ s: inout GameState) -> ActionResult {
        guard let i = s.kennel.index(of: dogID) else { return .unavailable("Unknown dog") }
        guard canRestyle(s.kennel.dogs[i]) else { return .unavailable("\(s.kennel.dogs[i].name)'s look is fixed") }
        if s.kennel.dogs[i].templateID != nil && a.breedID != s.kennel.dogs[i].appearance.breedID {
            return .unavailable("Change your first dog's breed from the starter picker")
        }
        if let p = appearanceProblem(a, s) { return .unavailable(p) }
        s.kennel.dogs[i].appearance = a
        dropItemsThatDontFit(dogAt: i, &s)
        s.kennel.discoveredBreeds.insert(a.breedID)
        return .ok
    }

    func dropItemsThatDontFit(dogAt i: Int, _ s: inout GameState) {
        let archetype = catalog.resolve(s.kennel.dogs[i].appearance)?.archetype.id ?? ""
        s.kennel.dogs[i].equipped = s.kennel.dogs[i].equipped.filter { catalog.item($0.value.itemID)?.fits(archetype) == true }
    }

    // MARK: - Adoption and naming

    public func adoptionSlotsOpen(_ s: GameState) -> Int {
        catalog.kennel.adoptionSlots.filter { evaluate($0, s) }.count
    }

    /// The requirement for the next adoption space (nil when all are open).
    public func nextAdoptionSlot(_ s: GameState) -> Condition? {
        catalog.kennel.adoptionSlots.first { !evaluate($0, s) }
    }

    public func canAdopt(_ s: GameState) -> ActionResult {
        guard kennelEnabled else { return .unavailable("No breeds available") }
        return s.kennel.adoptedCount < adoptionSlotsOpen(s) ? .ok : .locked
    }

    /// Adopts a new dog. Free; limited by kennel space, which grows with progress.
    @discardableResult
    public func adopt(_ a: DogAppearance, name rawName: String, personalityID: String,
                      _ s: inout GameState, now: Date) -> ActionResult {
        let check = canAdopt(s)
        guard check == .ok else { return check }
        guard let breed = catalog.breed(a.breedID) else { return .unavailable("Unknown breed") }
        guard breed.availability == "shelter" else { return .unavailable(breed.availabilityNote ?? "Not available for adoption") }
        if let p = appearanceProblem(a, s) { return .unavailable(p) }
        let personality = catalog.personality(personalityID)?.id ?? defaultPersonality(for: rawName)
        let id = "dog\(s.kennel.nextSerial)"
        s.kennel.nextSerial += 1
        let dog = DogCharacter(id: id, name: Self.cleanDogName(rawName, fallback: breed.name), templateID: nil,
                               appearance: a, personalityID: personality, acquiredAt: now)
        s.kennel.dogs.append(dog)
        s.kennel.discoveredBreeds.insert(breed.id)
        return .ok
    }

    @discardableResult
    public func renameDog(_ dogID: String, to rawName: String, _ s: inout GameState) -> ActionResult {
        guard let i = s.kennel.index(of: dogID) else { return .unavailable("Unknown dog") }
        let name = Self.cleanDogName(rawName, fallback: s.kennel.dogs[i].name)
        s.kennel.dogs[i].name = name
        if s.kennel.dogs[i].templateID == config.starterManager.id, s.starterDog != nil { s.starterDog?.name = name }
        return .ok
    }

    public func setFavorite(_ dogID: String, _ on: Bool, _ s: inout GameState) {
        guard let i = s.kennel.index(of: dogID) else { return }
        s.kennel.dogs[i].favorite = on
    }

    public func setPersonality(_ dogID: String, _ personalityID: String, _ s: inout GameState) {
        guard let i = s.kennel.index(of: dogID), catalog.personality(personalityID) != nil else { return }
        s.kennel.dogs[i].personalityID = personalityID
    }

    // MARK: - Wardrobe

    public func itemAvailability(_ item: WardrobeItem, _ s: GameState, now: Date) -> ItemAvailability {
        if s.kennel.ownedItems.contains(item.id) { return .owned }
        let a = item.acquisition
        switch a.kind {
        case .free: return .claimable
        case .unlock: return .locked(a.condition)
        case .collectionReward: return .locked(nil)
        case .store: return .storeOnly
        case .event:
            if let w = item.seasonal, !w.contains(now) { return .outOfSeason }
            if let c = a.condition, !evaluate(c, s) { return .locked(c) }
            return .claimable
        case .goldenBones:
            if let w = item.seasonal, !w.contains(now) { return .outOfSeason }
            if let c = a.condition, !evaluate(c, s) { return .locked(c) }
            return .buy(a.price ?? 0)
        }
    }

    @discardableResult
    public func claimItem(_ itemID: String, _ s: inout GameState, now: Date) -> ActionResult {
        guard let item = catalog.item(itemID) else { return .unavailable("Unknown item") }
        guard itemAvailability(item, s, now: now) == .claimable else { return .locked }
        s.kennel.ownedItems.insert(item.id)
        return .ok
    }

    @discardableResult
    public func buyItem(_ itemID: String, _ s: inout GameState, now: Date) -> ActionResult {
        guard let item = catalog.item(itemID) else { return .unavailable("Unknown item") }
        guard case .buy(let price) = itemAvailability(item, s, now: now) else { return .locked }
        guard s.goldenBones >= price else { return .notEnough }
        s.goldenBones -= price
        s.kennel.ownedItems.insert(item.id)
        return .ok
    }

    public func canEquip(_ itemID: String, on dogID: String, _ s: GameState) -> ActionResult {
        guard let item = catalog.item(itemID) else { return .unavailable("Unknown item") }
        guard let d = s.kennel.dog(dogID), let look = catalog.resolve(d.appearance) else { return .unavailable("Unknown dog") }
        guard s.kennel.ownedItems.contains(itemID) else { return .locked }
        guard item.fits(look.archetype.id) else { return .unavailable("Doesn't fit a \(look.archetype.name.lowercased()) build") }
        return .ok
    }

    @discardableResult
    public func equip(_ itemID: String, colorIndex: Int = 0, on dogID: String, _ s: inout GameState) -> ActionResult {
        let check = canEquip(itemID, on: dogID, s)
        guard check == .ok, let item = catalog.item(itemID), let i = s.kennel.index(of: dogID) else { return check }
        let color = min(max(0, colorIndex), item.colors.count - 1)
        s.kennel.dogs[i].equipped[item.slot] = EquippedItem(itemID: itemID, colorIndex: color)
        return .ok
    }

    public func unequip(slot: String, on dogID: String, _ s: inout GameState) {
        guard let i = s.kennel.index(of: dogID) else { return }
        s.kennel.dogs[i].equipped[slot] = nil
    }

    /// Grants free items and met unlocks, completes collections and records
    /// discovered breeds. Call regularly (the app does once a second).
    @discardableResult
    public func refreshWardrobe(_ s: inout GameState, now: Date) -> WardrobeNews {
        guard kennelEnabled else { return WardrobeNews() }
        var news = WardrobeNews()
        for item in catalog.items where !s.kennel.ownedItems.contains(item.id) {
            switch item.acquisition.kind {
            case .free:
                s.kennel.ownedItems.insert(item.id)
            case .unlock:
                if let c = item.acquisition.condition, evaluate(c, s) {
                    s.kennel.ownedItems.insert(item.id)
                    news.items.append(item)
                }
            default: break
            }
        }
        for c in catalog.collections where c.released && !s.kennel.completedCollections.contains(c.id) {
            let members = catalog.items(inCollection: c.id)
            guard !members.isEmpty, members.allSatisfy({ s.kennel.ownedItems.contains($0.id) }) else { continue }
            s.kennel.completedCollections.insert(c.id)
            if let t = c.rewardTitle { s.kennel.titles.insert(t) }
            if let r = c.rewardItemID, let item = catalog.item(r), !s.kennel.ownedItems.contains(r) {
                s.kennel.ownedItems.insert(r)
                news.items.append(item)
            }
            news.collections.append(c)
        }
        for d in s.kennel.dogs { s.kennel.discoveredBreeds.insert(d.appearance.breedID) }
        return news
    }

    public func collectionProgress(_ id: String, _ s: GameState) -> (owned: Int, total: Int) {
        let members = catalog.items(inCollection: id)
        return (members.filter { s.kennel.ownedItems.contains($0.id) }.count, members.count)
    }

    public func setActiveTitle(_ title: String?, _ s: inout GameState) {
        if let t = title, !s.kennel.titles.contains(t) { return }
        s.kennel.activeTitle = title
    }

    // MARK: - Outfits

    public func outfitPresetLimit(_ s: GameState) -> Int {
        min(catalog.kennel.maxOutfitPresets, catalog.kennel.freeOutfitPresets + max(0, s.kennel.extraOutfitPresets))
    }

    @discardableResult
    public func saveOutfit(_ dogID: String, name rawName: String, _ s: inout GameState) -> ActionResult {
        guard let i = s.kennel.index(of: dogID) else { return .unavailable("Unknown dog") }
        guard !s.kennel.dogs[i].equipped.isEmpty else { return .unavailable("Put something on first") }
        guard s.kennel.dogs[i].outfits.count < outfitPresetLimit(s) else { return .unavailable("All outfit slots are full") }
        let n = s.kennel.dogs[i].outfits.count + 1
        let id = "outfit\(s.kennel.nextSerial)"
        s.kennel.nextSerial += 1
        s.kennel.dogs[i].outfits.append(Outfit(id: id, name: Self.cleanDogName(rawName, fallback: "Look \(n)"),
                                               items: s.kennel.dogs[i].equipped))
        return .ok
    }

    /// Wears a saved outfit. Items that no longer fit are skipped.
    @discardableResult
    public func applyOutfit(_ dogID: String, outfitID: String, _ s: inout GameState) -> ActionResult {
        guard let i = s.kennel.index(of: dogID),
              let outfit = s.kennel.dogs[i].outfits.first(where: { $0.id == outfitID }) else { return .unavailable("Unknown outfit") }
        s.kennel.dogs[i].equipped = [:]
        for (_, e) in outfit.items { _ = equip(e.itemID, colorIndex: e.colorIndex, on: dogID, &s) }
        return .ok
    }

    public func deleteOutfit(_ dogID: String, outfitID: String, _ s: inout GameState) {
        guard let i = s.kennel.index(of: dogID) else { return }
        s.kennel.dogs[i].outfits.removeAll { $0.id == outfitID }
    }

    // MARK: - Careers

    public func employee(at ref: BusinessRef, _ s: GameState) -> DogCharacter? {
        s.kennel.dogs.first { $0.job == ref }
    }

    /// Gives a dog a job at a business (nil = off duty). One dog per business;
    /// pass `replacing: true` to send the current employee off duty.
    @discardableResult
    public func assignJob(_ dogID: String, to target: BusinessRef?, replacing: Bool = false,
                          _ s: inout GameState, now: Date) -> ActionResult {
        guard let i = s.kennel.index(of: dogID) else { return .unavailable("Unknown dog") }
        if let target {
            guard businessConfig(target) != nil, ref(forBusiness: target.businessID) == target else { return .unavailable("Unknown business") }
            guard level(target, s) > 0 else { return .unavailable("Open this business first") }
            if s.kennel.dogs[i].job == target { return .ok }
            if let other = employee(at: target, s), other.id != dogID {
                guard replacing else { return .unavailable("\(other.name) works here") }
                if let j = s.kennel.index(of: other.id) { endJob(dogAt: j, &s, now: now) }
            }
        }
        endJob(dogAt: i, &s, now: now)
        guard let target else { return .ok }
        s.kennel.dogs[i].job = target
        s.kennel.dogs[i].history.append(CareerEntry(businessID: target.businessID, territoryID: target.territoryID,
                                                    startedAt: now, endedAt: nil, startRung: s.kennel.dogs[i].careerRung,
                                                    endRung: nil, xpEarned: 0))
        let cap = max(1, catalog.kennel.maxHistoryEntries)
        if s.kennel.dogs[i].history.count > cap { s.kennel.dogs[i].history.removeFirst(s.kennel.dogs[i].history.count - cap) }
        return .ok
    }

    func endJob(dogAt i: Int, _ s: inout GameState, now: Date) {
        guard s.kennel.dogs[i].job != nil else { return }
        s.kennel.dogs[i].job = nil
        if let last = s.kennel.dogs[i].history.indices.last, s.kennel.dogs[i].history[last].endedAt == nil {
            s.kennel.dogs[i].history[last].endedAt = now
            s.kennel.dogs[i].history[last].endRung = s.kennel.dogs[i].careerRung
        }
    }

    public func skillLevel(_ xp: Double) -> Int {
        let per = max(1, catalog.kennel.skillXPPerLevel)
        return min(catalog.kennel.skillMaxLevel, Int(max(0, xp) / per))
    }

    /// Best skill level the dog has among the business's tags.
    public func skillLevel(_ d: DogCharacter, at ref: BusinessRef) -> Int {
        guard let b = businessConfig(ref) else { return 0 }
        return b.tags.map { skillLevel(d.skills[$0] ?? 0) }.max() ?? 0
    }

    /// Bonus a dog would give working at a business (0.35 = +35% profit).
    public func jobBonus(_ d: DogCharacter, at ref: BusinessRef) -> Double {
        catalog.rung(d.careerRung).profitBonus + Double(skillLevel(d, at: ref)) * catalog.kennel.skillBonusPerLevel
    }

    /// Profit multiplier from the dog working at a business (1 when nobody does).
    public func jobFactor(_ ref: BusinessRef, _ s: GameState) -> Double {
        guard !s.kennel.dogs.isEmpty, let d = employee(at: ref, s) else { return 1 }
        return 1 + jobBonus(d, at: ref)
    }

    public func nextRung(_ d: DogCharacter) -> CareerRung? {
        d.careerRung + 1 < catalog.careerLadder.count ? catalog.careerLadder[d.careerRung + 1] : nil
    }

    public func canPromote(_ dogID: String, _ s: GameState) -> Bool {
        guard let d = s.kennel.dog(dogID), let next = nextRung(d) else { return false }
        return d.xp >= next.xpRequired
    }

    @discardableResult
    public func promote(_ dogID: String, _ s: inout GameState) -> ActionResult {
        guard canPromote(dogID, s), let i = s.kennel.index(of: dogID) else { return .locked }
        s.kennel.dogs[i].careerRung += 1
        return .ok
    }

    /// Working dogs earn career XP (and skill XP in the business's tags)
    /// while their business is open.
    func accrueCareerXP(_ s: inout GameState, seconds: Double) {
        guard seconds > 0, seconds.isFinite, !s.kennel.dogs.isEmpty else { return }
        for i in s.kennel.dogs.indices {
            guard let job = s.kennel.dogs[i].job, level(job, s) > 0, let b = businessConfig(job) else { continue }
            s.kennel.dogs[i].xp += seconds
            for tag in b.tags { s.kennel.dogs[i].skills[tag, default: 0] += seconds }
            if let last = s.kennel.dogs[i].history.indices.last { s.kennel.dogs[i].history[last].xpEarned += seconds }
        }
    }
}
