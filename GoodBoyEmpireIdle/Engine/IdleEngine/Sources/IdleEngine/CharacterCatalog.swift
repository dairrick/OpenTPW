import Foundation

// Character collection & customization content (see Docs/CHARACTER_SYSTEM.md).
//
// Everything a designer adds (breeds, varieties, colors, wardrobe items,
// collections, career titles) lives in `characters.json`. Adding content needs
// no code change unless it introduces a new *render style* (a new kind of
// shape the vector renderer has never drawn, or a new raster asset key).
//
// Vocabulary (kept deliberately distinct):
//  - Breed:      a registry breed or a non-registry type (BreedRecord).
//  - Variety:    a recognized size or coat form of a breed (SizeVariety / CoatVariety).
//  - Appearance: the natural look of one dog (DogAppearance, in GameState).
//  - Character:  one individually owned dog (DogCharacter, in GameState).
//  - Outfit:     a saved set of wardrobe items (Outfit, in GameState).

public struct CharacterCatalog: Codable {
    public var version: Int
    public var archetypes: [BodyArchetype]
    public var coatTypes: [CoatTypeDef]
    public var coatColors: [CoatColorDef]
    public var markings: [MarkingDef]
    public var eyeColors: [EyeColorDef]
    public var personalities: [PersonalityDef]
    public var breeds: [BreedRecord]
    /// Natural look of each named dog in economy.json `managers` (except the starter).
    public var templateLooks: [String: DogAppearance]
    /// Natural look for each economy.json `starterBreeds` choice.
    public var starterLooks: [String: DogAppearance]
    public var slots: [WardrobeSlotDef]
    public var items: [WardrobeItem]
    public var collections: [WardrobeCollection]
    public var rarities: [RarityTier]
    public var careerLadder: [CareerRung]
    public var kennel: KennelRules

    /// A catalog with no content. The engine treats every character rule as a
    /// no-op with it, so economy-only tools and tests keep working.
    public static let empty = CharacterCatalog(
        version: 0, archetypes: [], coatTypes: [], coatColors: [], markings: [], eyeColors: [],
        personalities: [], breeds: [], templateLooks: [:], starterLooks: [:], slots: [], items: [],
        collections: [], rarities: [], careerLadder: [CareerRung(title: "Employee", xpRequired: 0, profitBonus: 0)],
        kennel: KennelRules())

    public static func load(from data: Data, economy: EconomyConfig? = nil) throws -> CharacterCatalog {
        let catalog = try JSONDecoder().decode(CharacterCatalog.self, from: data)
        try catalog.validate(economy: economy)
        return catalog
    }

    // MARK: Lookup

    public func archetype(_ id: String) -> BodyArchetype? { archetypes.first { $0.id == id } }
    public func breed(_ id: String) -> BreedRecord? { breeds.first { $0.id == id } }
    public func color(_ id: String) -> CoatColorDef? { coatColors.first { $0.id == id } }
    public func marking(_ id: String) -> MarkingDef? { markings.first { $0.id == id } }
    public func eyeColor(_ id: String) -> EyeColorDef? { eyeColors.first { $0.id == id } }
    public func coatType(_ id: String) -> CoatTypeDef? { coatTypes.first { $0.id == id } }
    public func personality(_ id: String) -> PersonalityDef? { personalities.first { $0.id == id } }
    public func item(_ id: String) -> WardrobeItem? { items.first { $0.id == id } }
    public func slot(_ id: String) -> WardrobeSlotDef? { slots.first { $0.id == id } }
    public func collection(_ id: String) -> WardrobeCollection? { collections.first { $0.id == id } }
    public func rarity(_ id: String) -> RarityTier? { rarities.first { $0.id == id } }
    public func items(inCollection id: String) -> [WardrobeItem] { items.filter { $0.collection == id } }

    public func rung(_ level: Int) -> CareerRung {
        careerLadder[min(max(0, level), careerLadder.count - 1)]
    }

    // MARK: Validation

    /// Structural checks so content mistakes fail loudly at launch and in tests.
    public func validate(economy: EconomyConfig? = nil) throws {
        var p: [String] = []
        func dupes<T>(_ list: [T], _ key: (T) -> String, _ what: String) {
            var seen = Set<String>()
            for x in list where !seen.insert(key(x)).inserted { p.append("duplicate \(what) id \(key(x))") }
        }
        dupes(archetypes, \.id, "archetype"); dupes(coatTypes, \.id, "coat type")
        dupes(coatColors, \.id, "color"); dupes(markings, \.id, "marking")
        dupes(eyeColors, \.id, "eye color"); dupes(personalities, \.id, "personality")
        dupes(breeds, \.id, "breed"); dupes(slots, \.id, "slot"); dupes(items, \.id, "item")
        dupes(collections, \.id, "collection"); dupes(rarities, \.id, "rarity")

        let archetypeIDs = Set(archetypes.map(\.id)), coatIDs = Set(coatTypes.map(\.id))
        let colorIDs = Set(coatColors.map(\.id)), markingIDs = Set(markings.map(\.id))
        let eyeIDs = Set(eyeColors.map(\.id)), slotIDs = Set(slots.map(\.id))
        let collectionIDs = Set(collections.map(\.id)), rarityIDs = Set(rarities.map(\.id))

        for b in breeds {
            if !archetypeIDs.contains(b.archetype) { p.append("breed \(b.id): unknown archetype \(b.archetype)") }
            if b.sizeVarieties.isEmpty { p.append("breed \(b.id): needs at least one size variety") }
            if b.coatVarieties.isEmpty { p.append("breed \(b.id): needs at least one coat variety") }
            for v in b.sizeVarieties {
                if let a = v.archetype, !archetypeIDs.contains(a) { p.append("breed \(b.id) size \(v.id): unknown archetype \(a)") }
                if !(v.sizeScale > 0 && v.sizeScale <= 1) { p.append("breed \(b.id) size \(v.id): sizeScale must be in (0, 1]") }
            }
            for v in b.coatVarieties where !coatIDs.contains(v.coatType) { p.append("breed \(b.id) coat \(v.id): unknown coat type \(v.coatType)") }
            for c in b.colors + (b.markingColors ?? []) where !colorIDs.contains(c) { p.append("breed \(b.id): unknown color \(c)") }
            for m in b.markings where !markingIDs.contains(m) { p.append("breed \(b.id): unknown marking \(m)") }
            for e in b.eyeColors where !eyeIDs.contains(e) { p.append("breed \(b.id): unknown eye color \(e)") }
            if b.colors.isEmpty || b.markings.isEmpty || b.eyeColors.isEmpty { p.append("breed \(b.id): needs colors, markings and eye colors") }
            for c in b.colors where color(c)?.fantasy == true { p.append("breed \(b.id): fantasy color \(c) cannot be a natural breed color") }
        }
        for (key, look) in templateLooks.merging(starterLooks, uniquingKeysWith: { a, _ in a }) {
            if let problem = appearanceProblem(look, allowFantasy: false) { p.append("look \(key): \(problem)") }
        }
        for item in items {
            if !slotIDs.contains(item.slot) { p.append("item \(item.id): unknown slot \(item.slot)") }
            if let c = item.collection, !collectionIDs.contains(c) { p.append("item \(item.id): unknown collection \(c)") }
            if !rarityIDs.contains(item.rarity) { p.append("item \(item.id): unknown rarity \(item.rarity)") }
            if item.colors.isEmpty { p.append("item \(item.id): needs at least one color") }
            for a in item.compatibleArchetypes where a != "*" && !archetypeIDs.contains(a) { p.append("item \(item.id): unknown archetype \(a)") }
            switch item.acquisition.kind {
            case .goldenBones where (item.acquisition.price ?? 0) <= 0: p.append("item \(item.id): goldenBones items need a price")
            case .unlock where item.acquisition.condition == nil: p.append("item \(item.id): unlock items need a condition")
            default: break
            }
        }
        for c in collections {
            if items(inCollection: c.id).isEmpty && c.rewardItemID != nil { p.append("collection \(c.id): has a reward but no items") }
            if let r = c.rewardItemID {
                if item(r) == nil { p.append("collection \(c.id): unknown reward item \(r)") }
                else if item(r)?.collection == c.id { p.append("collection \(c.id): reward item must not be part of the collection") }
            }
        }
        if careerLadder.isEmpty { p.append("career ladder is empty") }
        for (i, r) in careerLadder.enumerated() where i > 0 && r.xpRequired <= careerLadder[i - 1].xpRequired {
            p.append("career rung \(r.title): xpRequired must increase")
        }
        if kennel.freeOutfitPresets < 1 || kennel.maxOutfitPresets < kennel.freeOutfitPresets { p.append("kennel outfit preset limits are invalid") }
        if let e = economy {
            for m in e.managers where m.kind != .starter && templateLooks[m.id] == nil { p.append("dog \(m.id) has no templateLooks entry") }
            for b in e.starterBreeds where starterLooks[b.id] == nil { p.append("starter breed \(b.id) has no starterLooks entry") }
        }
        if !p.isEmpty { throw ConfigError.invalid(p) }
    }

    /// nil when the look only uses options its breed allows.
    public func appearanceProblem(_ a: DogAppearance, allowFantasy: Bool) -> String? {
        guard let b = breed(a.breedID) else { return "unknown breed \(a.breedID)" }
        guard b.sizeVarieties.contains(where: { $0.id == a.sizeID }) else { return "\(b.name) has no size \(a.sizeID)" }
        guard b.coatVarieties.contains(where: { $0.id == a.coatID }) else { return "\(b.name) has no coat \(a.coatID)" }
        guard let c = color(a.colorID) else { return "unknown color \(a.colorID)" }
        if !b.colors.contains(a.colorID) && !(allowFantasy && c.fantasy) { return "\(c.name) is not a \(b.name) color" }
        guard b.markings.contains(a.markingID), let m = marking(a.markingID) else { return "\(b.name) has no marking \(a.markingID)" }
        if m.usesSecondColor {
            guard let s = a.markingColorID, (b.markingColors ?? b.colors).contains(s) else { return "\(m.name) needs a marking color allowed for \(b.name)" }
        }
        guard b.eyeColors.contains(a.eyeColorID) else { return "\(b.name) has no eye color \(a.eyeColorID)" }
        if let e = a.ears, !(b.earOptions ?? [b.ears]).contains(e) { return "\(b.name) can't have \(e) ears" }
        return nil
    }

    // MARK: Resolved look (renderer-agnostic)

    /// Everything a renderer needs, resolved from content: the vector
    /// placeholder renderer and a future layered sprite renderer read the same values.
    public func resolve(_ a: DogAppearance) -> ResolvedLook? {
        guard let b = breed(a.breedID),
              let size = b.sizeVarieties.first(where: { $0.id == a.sizeID }) ?? b.sizeVarieties.first,
              let coatVariety = b.coatVarieties.first(where: { $0.id == a.coatID }) ?? b.coatVarieties.first,
              let arch = archetype(size.archetype ?? b.archetype) else { return nil }
        let base = color(a.colorID) ?? CoatColorDef(id: "?", name: "?", hex: "#C08A50", shadeHex: "#9A6A38", fantasy: false)
        let mark = marking(a.markingID) ?? MarkingDef(id: "solid", name: "Solid", render: "none", usesSecondColor: false)
        let second = a.markingColorID.flatMap { color($0) }
        return ResolvedLook(breed: b, archetype: arch, sizeScale: size.sizeScale,
                            coatRender: coatType(coatVariety.coatType)?.render ?? "smooth",
                            coatHex: base.hex, shadeHex: base.shadeHex,
                            markingRender: mark.render, markingHex: second?.hex ?? base.shadeHex,
                            eyeHex: eyeColor(a.eyeColorID)?.hex ?? "#3A2A20",
                            ears: a.ears ?? b.ears, tail: a.tail ?? b.tail,
                            headShape: b.headShape, muzzle: b.muzzle)
    }
}

public struct ResolvedLook: Hashable {
    public var breed: BreedRecord
    public var archetype: BodyArchetype
    public var sizeScale: Double
    public var coatRender: String
    public var coatHex: String
    public var shadeHex: String
    public var markingRender: String
    public var markingHex: String
    public var eyeHex: String
    public var ears: String
    public var tail: String
    public var headShape: String
    public var muzzle: String

    /// The face-only portrait used by the existing drawn head (DrawnDogHead).
    public var portrait: ManagerPortrait {
        let earStyle: String
        switch ears {
        case "erect", "bat": earStyle = "upright"
        case "semiErect", "rose": earStyle = "semiDrop"
        case "button", "folded": earStyle = "folded"
        default: earStyle = "floppy"
        }
        let pattern: String
        switch markingRender {
        case "mask", "blaze", "patch", "spots": pattern = markingRender
        case "tuxedo", "tricolor": pattern = "blaze"
        case "piebald": pattern = "patch"
        case "merle", "speckled", "ticked", "brindle": pattern = "spots"
        default: pattern = "none"
        }
        let lightMuzzle = ["mask", "blaze", "tuxedo", "tricolor"].contains(markingRender)
        return ManagerPortrait(coatHex: coatHex,
                               accentHex: ["merle", "speckled", "ticked", "brindle", "patch", "piebald", "saddle"].contains(markingRender) ? markingHex : shadeHex,
                               earStyle: earStyle, pattern: pattern,
                               muzzleHex: lightMuzzle ? markingHex : nil,
                               curly: coatRender == "curly" || coatRender == "corded" || coatRender == "fluffy",
                               artAsset: nil, provisional: false)
    }
}

// MARK: - Bodies

/// A shared body template. Many breeds use one archetype; size varieties
/// can switch archetype (e.g. a Toy Poodle is small-delicate). Proportions
/// are fractions of a square, side-view canvas (dog faces right, see BodyRig).
public struct BodyArchetype: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var summary: String
    public var bodyLength: Double
    public var bodyHeight: Double
    public var legLength: Double
    public var legWidth: Double
    public var neck: Double
    public var headScale: Double
    /// 0 = straight underline, 1 = strong tuck-up (greyhound).
    public var tuck: Double
}

public struct RigPoint: Codable, Hashable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct RigRect: Codable, Hashable {
    public var x: Double, y: Double, w: Double, h: Double
    public var midX: Double { x + w / 2 }
    public var midY: Double { y + h / 2 }
    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
}

/// Attachment points every wardrobe slot hangs from. Derived from archetype
/// proportions by one function, so the renderer, the asset manifests and
/// tests all agree. Coordinates are 0...1 on a square canvas, y grows down,
/// the dog faces right and stands on `groundY`.
public struct BodyRig: Hashable {
    public static let groundY = 0.93
    public var body: RigRect
    public var head: RigRect
    public var legLength: Double
    public var legWidth: Double
    public var anchors: [String: RigPoint]

    public static let anchorNames = ["head", "eyes", "neck", "torso", "back", "frontLegs", "rearLegs", "paws", "tail", "mouth"]

    public init(_ a: BodyArchetype) {
        let legLength = a.legLength, bodyH = a.bodyHeight, bodyW = a.bodyLength
        let bodyX = 0.47 - bodyW / 2
        let bodyY = Self.groundY - legLength - bodyH * 0.85
        body = RigRect(x: bodyX, y: bodyY, w: bodyW, h: bodyH)
        let headSize = 0.34 * a.headScale
        let hx = body.maxX - headSize * 0.08
        let hy = bodyY - a.neck - headSize * 0.18
        head = RigRect(x: hx - headSize / 2, y: hy - headSize / 2, w: headSize, h: headSize)
        self.legLength = legLength
        legWidth = a.legWidth
        anchors = [
            // Matches the drawn face: skull top at -0.26, eyes at +0.02, mouth at +0.28 of head size.
            "head": RigPoint(x: hx, y: hy - headSize * 0.26),
            "eyes": RigPoint(x: hx, y: hy + headSize * 0.02),
            // Just under the chin, so collars are never hidden behind big heads.
            "neck": RigPoint(x: body.maxX - bodyW * 0.12, y: max(bodyY + bodyH * 0.08, hy + headSize * 0.36)),
            "torso": RigPoint(x: body.midX, y: body.midY),
            "back": RigPoint(x: body.midX, y: bodyY),
            "frontLegs": RigPoint(x: body.maxX - a.legWidth * 1.3, y: body.maxY - bodyH * 0.15),
            "rearLegs": RigPoint(x: bodyX + a.legWidth * 1.3, y: body.maxY - bodyH * 0.15),
            "paws": RigPoint(x: body.midX, y: Self.groundY),
            "tail": RigPoint(x: bodyX + bodyW * 0.03, y: bodyY + bodyH * 0.22),
            "mouth": RigPoint(x: hx, y: hy + headSize * 0.28),
        ]
    }
}

public struct CoatTypeDef: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    /// Vector renderer outline style: smooth, double, fluffy, long, feathered, wire, curly, corded, hairless.
    public var render: String
}

public struct CoatColorDef: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var hex: String
    public var shadeHex: String
    /// Fantasy colors are cosmetic unlocks, never natural breed colors.
    public var fantasy: Bool
    public var unlock: Condition?

    public init(id: String, name: String, hex: String, shadeHex: String, fantasy: Bool, unlock: Condition? = nil) {
        self.id = id; self.name = name; self.hex = hex; self.shadeHex = shadeHex; self.fantasy = fantasy; self.unlock = unlock
    }
}

public struct MarkingDef: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    /// Renderer key: none, mask, blaze, patch, spots, saddle, tanPoints, tuxedo, tricolor, brindle, merle, speckled, ticked, piebald, sable.
    public var render: String
    /// True when the marking is drawn in a second color the player chooses.
    public var usesSecondColor: Bool
}

public struct EyeColorDef: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var hex: String
}

public struct PersonalityDef: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var blurb: String
}

// MARK: - Breeds

public struct RegistryListing: Codable, Hashable {
    /// recognized | fss (Foundation Stock Service) | miscellaneous | notRecognized
    public var status: String
    public var group: String?
    public var notes: String?
}

public struct Verification: Codable, Hashable {
    /// unverified | verified. Only "verified" after checking the registry's own site.
    public var status: String
    public var checkedOn: String?
    public var sources: [String]
    public var notes: String?
}

public struct AssetStatus: Codable, Hashable {
    /// none | vectorPlaceholder | inProduction | approved
    public var status: String
    /// Raster sprite set prefix once approved art exists (e.g. "goldenRetriever_largeAthletic").
    public var spriteSet: String?
}

public struct SizeVariety: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    /// Relative on-screen size; 1 = the largest dogs in the game.
    public var sizeScale: Double
    /// Overrides the breed's archetype (e.g. Toy Poodle -> smallDelicate).
    public var archetype: String?
    /// e.g. "ABKC variety; not a UKC variety".
    public var notes: String?
}

public struct CoatVariety: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var coatType: String
}

public struct BreedRecord: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var alternateNames: [String]
    public var akc: RegistryListing
    public var ukc: RegistryListing
    public var otherRegistries: [String]?
    public var origin: String
    public var historicalPurpose: String
    public var characteristics: String
    public var temperament: [String]
    /// toy | small | medium | large | giant
    public var sizeClass: String
    public var archetype: String
    public var headShape: String
    public var muzzle: String
    public var ears: String
    /// Allowed ear overrides (mixed breeds); nil = only `ears`.
    public var earOptions: [String]?
    public var tail: String
    public var sizeVarieties: [SizeVariety]
    public var coatVarieties: [CoatVariety]
    public var colors: [String]
    public var markings: [String]
    /// Colors allowed for a marking's second color; nil = same as `colors`.
    public var markingColors: [String]?
    public var eyeColors: [String]
    /// shelter = the player can adopt one; template = only meet the named dog of this breed.
    public var availability: String
    public var availabilityNote: String?
    public var verification: Verification
    public var assets: AssetStatus
}

// MARK: - Wardrobe

public struct WardrobeSlotDef: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var symbol: String
    /// BodyRig anchor name the slot hangs from.
    public var anchor: String
    /// Draw order (higher draws on top).
    public var layer: Int
}

public struct Acquisition: Codable, Hashable {
    public enum Kind: String, Codable {
        case free             // every player owns it
        case unlock           // granted automatically when `condition` is met
        case goldenBones      // bought with Golden Bones (`price`); `condition` optionally gates it
        case collectionReward // granted for completing a collection
        case event            // free to claim while `seasonal` is open
        case store            // reserved for future real-money cosmetics; never obtainable in this build
    }
    public var kind: Kind
    public var price: Double?
    public var condition: Condition?
}

public struct SeasonWindow: Codable, Hashable {
    public var startMonth: Int, startDay: Int, endMonth: Int, endDay: Int

    public func contains(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Bool {
        let c = calendar.dateComponents([.month, .day], from: date)
        let v = (c.month ?? 1) * 100 + (c.day ?? 1)
        let start = startMonth * 100 + startDay, end = endMonth * 100 + endDay
        return start <= end ? (v >= start && v <= end) : (v >= start || v <= end)
    }
}

public struct WardrobeItem: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var slot: String
    /// shirt, sweater, jacket, suit, dress, uniform, costume, hat, helmet, crown, bandana, collar, necklace, glasses, bowTie, shoes, backpack, cape, wings, heldItem, effect
    public var category: String
    /// Vector renderer shape key; also the raster asset family name.
    public var style: String
    public var collection: String?
    public var rarity: String
    /// Archetype ids the item fits, or ["*"].
    public var compatibleArchetypes: [String]
    /// Color variants (hex). Equipped items remember the chosen index.
    public var colors: [String]
    public var acquisition: Acquisition
    public var seasonal: SeasonWindow?
    /// Pose ids the item has (or will have) art for.
    public var animations: [String]
    /// Raster asset prefix once layered art exists: "<assetKey>_<archetype>_<pose>".
    public var assetKey: String?
    public var animated: Bool?
    /// Overrides the slot's draw order (e.g. a cape draws behind the body).
    public var layer: Int?

    public func fits(_ archetypeID: String) -> Bool {
        compatibleArchetypes.contains("*") || compatibleArchetypes.contains(archetypeID)
    }
}

public struct WardrobeCollection: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var rewardTitle: String?
    public var rewardItemID: String?
    /// false = defined for planning, no items yet.
    public var released: Bool
}

public struct RarityTier: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var colorHex: String
    public var order: Int
}

public struct CareerRung: Codable, Hashable {
    public var title: String
    /// Total career XP (seconds worked) needed to be promoted to this rung.
    public var xpRequired: Double
    /// Extra profit at the business the dog works at (0.25 = +25%).
    public var profitBonus: Double
}

public struct KennelRules: Codable, Hashable {
    /// Each met condition opens one adoption space (named dogs never use one).
    public var adoptionSlots: [Condition] = []
    public var freeOutfitPresets: Int = 3
    public var maxOutfitPresets: Int = 10
    public var maxHistoryEntries: Int = 30
    /// Career XP per second of work (live and offline, offline at `offlineXPEfficiency`).
    public var offlineXPEfficiency: Double = 0.5
    /// XP in one skill (business tag) needed per skill level.
    public var skillXPPerLevel: Double = 3600
    public var skillMaxLevel: Int = 10
    /// Extra profit per skill level when working at a business with that tag.
    public var skillBonusPerLevel: Double = 0.03

    public init() {}
}
