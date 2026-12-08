import Foundation

// Saved state for individually owned dogs (see Docs/CHARACTER_SYSTEM.md).
// All decoding is tolerant so older saves load after fields are added.

/// The natural look of one dog. Ids refer to characters.json.
public struct DogAppearance: Codable, Hashable {
    public var breedID: String
    public var sizeID: String
    public var coatID: String
    public var colorID: String
    public var markingID: String
    /// Second color for markings that use one (blaze, tan points, ...).
    public var markingColorID: String?
    public var eyeColorID: String
    /// Optional overrides, only where the breed allows them (mixed breeds).
    public var ears: String?
    public var tail: String?

    public init(breedID: String, sizeID: String, coatID: String, colorID: String, markingID: String,
                markingColorID: String? = nil, eyeColorID: String, ears: String? = nil, tail: String? = nil) {
        self.breedID = breedID; self.sizeID = sizeID; self.coatID = coatID; self.colorID = colorID
        self.markingID = markingID; self.markingColorID = markingColorID; self.eyeColorID = eyeColorID
        self.ears = ears; self.tail = tail
    }
}

/// One worn item and its chosen color variant.
public struct EquippedItem: Codable, Hashable {
    public var itemID: String
    public var colorIndex: Int
    public init(itemID: String, colorIndex: Int = 0) { self.itemID = itemID; self.colorIndex = colorIndex }
}

/// A saved set of items, keyed by slot id.
public struct Outfit: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var items: [String: EquippedItem]
}

/// One job a dog held.
public struct CareerEntry: Codable, Hashable {
    public var businessID: String
    public var territoryID: String
    public var startedAt: Date
    public var endedAt: Date?
    public var startRung: Int
    public var endRung: Int?
    public var xpEarned: Double
}

/// One individually owned dog. Named dogs from economy.json (`templateID`)
/// keep their manager boosts; every dog can be dressed and have a career.
public struct DogCharacter: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String
    /// economy.json manager id for named dogs (the starter, Diesel, ...); nil for adopted dogs.
    public var templateID: String?
    public var appearance: DogAppearance
    public var personalityID: String
    public var equipped: [String: EquippedItem] = [:]
    public var outfits: [Outfit] = []
    public var job: BusinessRef?
    public var careerRung: Int = 0
    /// Total seconds worked (career XP). Never reset, not even by burying bones.
    public var xp: Double = 0
    /// XP per business tag ("food", "play", ...).
    public var skills: [String: Double] = [:]
    public var history: [CareerEntry] = []
    public var acquiredAt: Date
    public var favorite: Bool = false

    public init(id: String, name: String, templateID: String?, appearance: DogAppearance,
                personalityID: String, acquiredAt: Date) {
        self.id = id; self.name = name; self.templateID = templateID; self.appearance = appearance
        self.personalityID = personalityID; self.acquiredAt = acquiredAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        templateID = try c.decodeIfPresent(String.self, forKey: .templateID)
        appearance = try c.decode(DogAppearance.self, forKey: .appearance)
        personalityID = try c.decodeIfPresent(String.self, forKey: .personalityID) ?? ""
        equipped = try c.decodeIfPresent([String: EquippedItem].self, forKey: .equipped) ?? [:]
        outfits = try c.decodeIfPresent([Outfit].self, forKey: .outfits) ?? []
        job = try c.decodeIfPresent(BusinessRef.self, forKey: .job)
        careerRung = try c.decodeIfPresent(Int.self, forKey: .careerRung) ?? 0
        xp = try c.decodeIfPresent(Double.self, forKey: .xp) ?? 0
        skills = try c.decodeIfPresent([String: Double].self, forKey: .skills) ?? [:]
        history = try c.decodeIfPresent([CareerEntry].self, forKey: .history) ?? []
        acquiredAt = try c.decodeIfPresent(Date.self, forKey: .acquiredAt) ?? Date()
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
    }
}

public struct KennelState: Codable, Hashable {
    public var dogs: [DogCharacter] = []
    public var nextSerial: Int = 1
    public var ownedItems: Set<String> = []
    /// Breeds the player has owned at least once (Breed Book).
    public var discoveredBreeds: Set<String> = []
    public var completedCollections: Set<String> = []
    public var titles: Set<String> = []
    public var activeTitle: String?
    /// Outfit preset slots beyond the free ones (future store item; 0 in this build).
    public var extraOutfitPresets: Int = 0

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dogs = try c.decodeIfPresent([DogCharacter].self, forKey: .dogs) ?? []
        nextSerial = try c.decodeIfPresent(Int.self, forKey: .nextSerial) ?? 1
        ownedItems = try c.decodeIfPresent(Set<String>.self, forKey: .ownedItems) ?? []
        discoveredBreeds = try c.decodeIfPresent(Set<String>.self, forKey: .discoveredBreeds) ?? []
        completedCollections = try c.decodeIfPresent(Set<String>.self, forKey: .completedCollections) ?? []
        titles = try c.decodeIfPresent(Set<String>.self, forKey: .titles) ?? []
        activeTitle = try c.decodeIfPresent(String.self, forKey: .activeTitle)
        extraOutfitPresets = try c.decodeIfPresent(Int.self, forKey: .extraOutfitPresets) ?? 0
    }

    public func dog(_ id: String) -> DogCharacter? { dogs.first { $0.id == id } }
    public func index(of id: String) -> Int? { dogs.firstIndex { $0.id == id } }
    public func dog(forTemplate templateID: String) -> DogCharacter? { dogs.first { $0.templateID == templateID } }
    public var adoptedCount: Int { dogs.filter { $0.templateID == nil }.count }
}
