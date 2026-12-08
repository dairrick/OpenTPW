import XCTest
@testable import IdleEngine

extension Fixture {
    static let charactersURL: URL = configURL.deletingLastPathComponent().appendingPathComponent("characters.json")

    static func catalog(_ economy: EconomyConfig) throws -> CharacterCatalog {
        try CharacterCatalog.load(from: Data(contentsOf: charactersURL), economy: economy)
    }
}

final class KennelTests: XCTestCase {
    var sim: IdleSimulation!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)   // 15 Jan 2027
    let stand = BusinessRef(territoryID: "backyard", businessID: "tennisBall")
    let dig = BusinessRef(territoryID: "backyard", businessID: "digSpot")
    let toyBin = BusinessRef(territoryID: "backyard", businessID: "toyBin")

    override func setUpWithError() throws {
        let economy = try Fixture.config()
        sim = IdleSimulation(config: economy, catalog: try Fixture.catalog(economy))
    }

    func started() -> GameState {
        var s = sim.newGame(now: t0)
        sim.normalize(&s)
        sim.chooseStarter(breed: "golden", name: "Sunny", &s)
        return s
    }

    var starterDogID: String { "dog1" }

    func richGame() -> GameState {
        var s = started()
        s.territories["backyard"]!.coins = 1e7
        for r in [dig, toyBin] { s.territories["backyard"]!.businesses[r.businessID]!.level = 5 }
        sim.credit(5e6, to: "backyard", &s)
        return s
    }

    // MARK: Content

    func testCatalogCoversEveryNamedDogAndStarterBreed() throws {
        XCTAssertGreaterThanOrEqual(sim.catalog.breeds.count, 20)
        for id in ["americanBully", "goldenRetriever", "chihuahua", "dachshund", "germanShepherd",
                   "pomeranian", "australianCattleDog", "greyhound"] {
            XCTAssertNotNil(sim.catalog.breed(id), id)
        }
        for b in sim.catalog.breeds { XCTAssertNotNil(sim.catalog.resolve(sim.defaultAppearance(for: b)), b.id) }
        XCTAssertEqual(sim.catalog.breed("poodle")?.sizeVarieties.map(\.id), ["toy", "miniature", "standard"])
        XCTAssertEqual(sim.catalog.breed("americanBully")?.sizeVarieties.map(\.id), ["pocket", "standard", "classic", "xl"])
        XCTAssertEqual(sim.catalog.breed("dachshund")?.coatVarieties.count, 3)
    }

    func testBreedsCarryNoGameplayStats() throws {
        // Breed is visual only: two dogs of different breeds with the same career give the same bonus.
        var s = richGame()
        let a = DogAppearance(breedID: "chihuahua", sizeID: "standard", coatID: "smooth", colorID: "fawn", markingID: "solid", eyeColorID: "brown")
        XCTAssertEqual(sim.adopt(a, name: "Tiny", personalityID: "brave", &s, now: t0), .ok)
        let tiny = s.kennel.dogs.last!
        XCTAssertEqual(sim.jobBonus(tiny, at: stand), sim.jobBonus(s.kennel.dog(starterDogID)!, at: stand))
    }

    func testRigAnchorsStayOnCanvas() {
        for a in sim.catalog.archetypes {
            let rig = BodyRig(a)
            for name in BodyRig.anchorNames {
                let p = try! XCTUnwrap(rig.anchors[name], "\(a.id) \(name)")
                XCTAssert((0...1).contains(p.x) && (0...1).contains(p.y), "\(a.id) \(name) off canvas")
            }
            XCTAssertGreaterThan(rig.head.y, 0, a.id)
        }
    }

    // MARK: Starter, migration

    func testChoosingTheStarterCreatesItsCharacter() {
        var s = started()
        XCTAssertEqual(s.kennel.dogs.count, 1)
        let d = s.kennel.dogs[0]
        XCTAssertEqual(d.templateID, "og")
        XCTAssertEqual(d.name, "Sunny")
        XCTAssertEqual(d.appearance.breedID, "goldenRetriever")
        // Renaming from the kennel keeps the starter record in step, and vice versa.
        sim.renameDog(d.id, to: "Captain", &s)
        XCTAssertEqual(s.starterDog?.name, "Captain")
        sim.chooseStarter(breed: "husky", name: "Luna", &s)
        XCTAssertEqual(s.kennel.dogs.count, 1)
        XCTAssertEqual(s.kennel.dogs[0].name, "Luna")
        XCTAssertEqual(s.kennel.dogs[0].appearance.breedID, "siberianHusky")
        XCTAssertEqual(sim.displayName(sim.config.starterManager, s), "Luna")
    }

    func testRecruitingAndBuyingNamedDogsAddsThemToTheKennel() {
        var s = richGame()
        XCTAssertEqual(sim.recruit("diesel", &s), .ok)
        XCTAssertEqual(s.kennel.dog(forTemplate: "diesel")?.appearance.breedID, "mixedBreed")
        XCTAssertEqual(sim.completePurchase("dogWaffles", &s, now: t0), .ok)
        XCTAssertEqual(s.kennel.dog(forTemplate: "waffles")?.appearance.breedID, "frenchBulldog")
        XCTAssertEqual(s.kennel.adoptedCount, 0, "named dogs never use adoption space")
    }

    func testVersion2SaveGetsAKennelOnLoad() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let v2: [String: Any] = [
            "schemaVersion": 2, "gameVersion": "0.2", "savedAt": t0.timeIntervalSince1970,
            "state": ["schemaVersion": 2, "activeTerritoryID": "backyard", "lastActiveAt": t0.timeIntervalSince1970,
                      "starterDog": ["breedID": "corgi", "name": "Nugget"],
                      "managers": ["og": ["recruited": true, "level": 3], "diesel": ["recruited": true, "level": 2]]]
        ]
        try JSONSerialization.data(withJSONObject: v2).write(to: dir.appendingPathComponent("save.json"))
        let result = FileSaveStore(directory: dir).load()
        XCTAssertEqual(result.outcome, .migrated(from: 2))
        var s = try XCTUnwrap(result.state)
        XCTAssertEqual(s.schemaVersion, 3)
        sim.normalize(&s)
        XCTAssertEqual(Set(s.kennel.dogs.compactMap(\.templateID)), ["og", "diesel"])
        XCTAssertEqual(s.kennel.dog(forTemplate: "og")?.name, "Nugget")
        XCTAssertEqual(s.kennel.dog(forTemplate: "og")?.appearance.breedID, "pembrokeWelshCorgi")
        XCTAssertTrue(s.kennel.ownedItems.contains("collarClassic"), "free items are granted")
        // Normalizing twice changes nothing.
        let once = s
        sim.normalize(&s)
        XCTAssertEqual(once.kennel, s.kennel)
    }

    // MARK: Adoption and looks

    func testAdoptionNeedsKennelSpaceThatGrowsWithProgress() {
        var s = started()
        let look = sim.defaultAppearance(for: sim.catalog.breed("greyhound")!)
        XCTAssertEqual(sim.adopt(look, name: "Zoom", personalityID: "chill", &s, now: t0), .locked)
        s.territories["backyard"]!.businesses["digSpot"]!.level = 1
        s.territories["backyard"]!.businesses["toyBin"]!.level = 1
        XCTAssertEqual(sim.adoptionSlotsOpen(s), 1)
        XCTAssertEqual(sim.adopt(look, name: "Zoom", personalityID: "chill", &s, now: t0), .ok)
        XCTAssertEqual(sim.adopt(look, name: "Zoom 2", personalityID: "chill", &s, now: t0), .locked)
        XCTAssertEqual(s.kennel.dogs.last?.name, "Zoom")
        XCTAssertTrue(s.kennel.discoveredBreeds.contains("greyhound"))
    }

    func testTwoDogsOfOneBreedCanLookDifferent() {
        var s = richGame()
        let poodle = sim.catalog.breed("poodle")!
        var toy = sim.defaultAppearance(for: poodle); toy.sizeID = "toy"; toy.colorID = "apricot"
        var std = sim.defaultAppearance(for: poodle); std.sizeID = "standard"; std.colorID = "black"; std.coatID = "corded"
        XCTAssertEqual(sim.adopt(toy, name: "Pip", personalityID: "diva", &s, now: t0), .ok)
        XCTAssertEqual(sim.adopt(std, name: "Maxwell", personalityID: "bossy", &s, now: t0), .ok)
        let looks = s.kennel.dogs.suffix(2).compactMap { sim.catalog.resolve($0.appearance) }
        XCTAssertEqual(looks.map(\.archetype.id), ["smallDelicate", "mediumAthletic"])
        XCTAssertLessThan(looks[0].sizeScale, looks[1].sizeScale)
        XCTAssertEqual(looks[1].coatRender, "corded")
    }

    func testLooksMustUseOptionsTheBreedAllows() {
        var s = richGame()
        var lab = sim.defaultAppearance(for: sim.catalog.breed("labradorRetriever")!)
        lab.colorID = "blue"
        XCTAssertNotEqual(sim.adopt(lab, name: "Nope", personalityID: "loyal", &s, now: t0), .ok)
        lab.colorID = "galaxy"   // fantasy color, locked until a collection is completed
        XCTAssertNotEqual(sim.adopt(lab, name: "Nope", personalityID: "loyal", &s, now: t0), .ok)
        let pug = sim.defaultAppearance(for: sim.catalog.breed("pug")!)
        XCTAssertEqual(sim.adopt(pug, name: "Nope", personalityID: "loyal", &s, now: t0),
                       .unavailable("Pugs join your pack with Pickles (Pug Pack in the store)."))
    }

    func testStoryDogsKeepTheirLookButTheStarterCanBeRestyled() {
        var s = richGame()
        sim.recruit("diesel", &s)
        let diesel = s.kennel.dog(forTemplate: "diesel")!
        var look = diesel.appearance; look.colorID = "black"
        XCTAssertNotEqual(sim.setAppearance(diesel.id, look, &s), .ok)
        var mine = s.kennel.dog(starterDogID)!.appearance; mine.colorID = "darkGold"
        XCTAssertEqual(sim.setAppearance(starterDogID, mine, &s), .ok)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.appearance.colorID, "darkGold")
    }

    // MARK: Wardrobe and outfits

    func testEquippingNeedsOwnershipAndAFittingBody() {
        var s = richGame()
        XCTAssertEqual(sim.equip("collarClassic", colorIndex: 2, on: starterDogID, &s), .ok)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.equipped["neck"], EquippedItem(itemID: "collarClassic", colorIndex: 2))
        XCTAssertEqual(sim.equip("topHat", on: starterDogID, &s), .locked)
        s.goldenBones = 100
        XCTAssertEqual(sim.buyItem("topHat", &s, now: t0), .ok)
        XCTAssertEqual(s.goldenBones, 40)
        XCTAssertEqual(sim.equip("topHat", on: starterDogID, &s), .ok)
        // The jetpack doesn't fit the smallest builds.
        s.kennel.ownedItems.insert("jetpack")
        let chi = DogAppearance(breedID: "chihuahua", sizeID: "standard", coatID: "smooth", colorID: "fawn", markingID: "solid", eyeColorID: "brown")
        sim.adopt(chi, name: "Taco", personalityID: "brave", &s, now: t0)
        let taco = s.kennel.dogs.last!.id
        XCTAssertNotEqual(sim.equip("jetpack", on: taco, &s), .ok)
        XCTAssertEqual(sim.equip("jetpack", on: starterDogID, &s), .ok)
    }

    func testOutfitsSaveAndReapplyWithinThePresetLimit() {
        var s = richGame()
        XCTAssertEqual(sim.saveOutfit(starterDogID, name: "Empty", &s), .unavailable("Put something on first"))
        sim.equip("capBasic", on: starterDogID, &s)
        sim.equip("teeBasic", colorIndex: 1, on: starterDogID, &s)
        for i in 0..<3 { XCTAssertEqual(sim.saveOutfit(starterDogID, name: "Look \(i)", &s), .ok) }
        XCTAssertEqual(sim.saveOutfit(starterDogID, name: "One too many", &s), .unavailable("All outfit slots are full"))
        let saved = s.kennel.dog(starterDogID)!.outfits[0]
        sim.unequip(slot: "head", on: starterDogID, &s)
        sim.unequip(slot: "body", on: starterDogID, &s)
        XCTAssertEqual(sim.applyOutfit(starterDogID, outfitID: saved.id, &s), .ok)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.equipped, saved.items)
    }

    func testSeasonalItemsAreOnlyClaimableInSeason() {
        var s = started()
        let midDecember = Date(timeIntervalSince1970: 1_797_336_000)   // 15 Dec 2026, noon UTC
        let july = Date(timeIntervalSince1970: 1_783_166_400)          // 4 Jul 2026, noon UTC
        XCTAssertEqual(sim.claimItem("winterScarf", &s, now: july), .locked)
        XCTAssertEqual(sim.claimItem("winterScarf", &s, now: midDecember), .ok)
        XCTAssertTrue(s.kennel.ownedItems.contains("winterScarf"))
    }

    func testCompletingACollectionGrantsItsTitleAndReward() {
        var s = started()
        for item in sim.catalog.items(inCollection: "corporate") { s.kennel.ownedItems.insert(item.id) }
        let news = sim.refreshWardrobe(&s, now: t0)
        XCTAssertEqual(news.collections.map(\.id), ["corporate"])
        XCTAssertTrue(s.kennel.titles.contains("Top Dog"))
        XCTAssertTrue(s.kennel.ownedItems.contains("goldenBriefcase"))
        XCTAssertTrue(sim.fantasyColorAllowed("galaxy", s))
        XCTAssertTrue(sim.refreshWardrobe(&s, now: t0).collections.isEmpty, "rewards are granted once")
    }

    // MARK: Careers

    func testJobsBoostOneBusinessAndOneDogPerBusiness() {
        var s = richGame()
        let base = sim.incomePerSecond(stand, s, now: t0)
        XCTAssertEqual(sim.assignJob(starterDogID, to: stand, &s, now: t0), .ok)
        XCTAssertEqual(sim.incomePerSecond(stand, s, now: t0), base * 1.05, accuracy: base * 1e-9)
        sim.recruit("diesel", &s)
        let diesel = s.kennel.dog(forTemplate: "diesel")!.id
        XCTAssertEqual(sim.assignJob(diesel, to: stand, &s, now: t0), .unavailable("Sunny works here"))
        XCTAssertEqual(sim.assignJob(diesel, to: stand, replacing: true, &s, now: t0), .ok)
        XCTAssertNil(s.kennel.dog(starterDogID)?.job)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.history.last?.endedAt, t0)
        let closed = BusinessRef(territoryID: "backyard", businessID: "treatFountain")
        XCTAssertEqual(sim.assignJob(starterDogID, to: closed, &s, now: t0), .unavailable("Open this business first"))
    }

    func testWorkEarnsXPPromotionsAndSkills() {
        var s = richGame()
        sim.assignJob(starterDogID, to: dig, &s, now: t0)
        XCTAssertFalse(sim.canPromote(starterDogID, s))
        sim.advance(&s, by: 600, now: t0)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.xp ?? 0, 600, accuracy: 1e-9)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.skills["digging"] ?? 0, 600, accuracy: 1e-9)
        XCTAssertTrue(sim.canPromote(starterDogID, s))
        XCTAssertEqual(sim.promote(starterDogID, &s), .ok)
        XCTAssertEqual(sim.catalog.rung(s.kennel.dog(starterDogID)!.careerRung).title, "Associate")
        XCTAssertEqual(sim.promote(starterDogID, &s), .locked)
        sim.updateAchievements(&s)
        XCTAssertTrue(s.achievementsUnlocked.contains("promoted"))
        // Associate badge unlocks with the promotion.
        XCTAssertTrue(sim.refreshWardrobe(&s, now: t0).items.contains { $0.id == "nameBadge" })
        // Skill levels add a small bonus at businesses sharing the tag.
        s.kennel.dogs[0].skills["digging"] = 3600 * 2
        XCTAssertEqual(sim.jobBonus(s.kennel.dogs[0], at: dig), 0.10 + 0.04, accuracy: 1e-9)
    }

    func testCareersSurviveBuryingTheBones() {
        var s = richGame()
        sim.assignJob(starterDogID, to: dig, &s, now: t0)
        sim.advance(&s, by: 3000, now: t0)
        sim.promote(starterDogID, &s)
        sim.credit(1e12, to: "backyard", &s)
        XCTAssertGreaterThan(sim.prestige(&s), 0)
        let d = s.kennel.dog(starterDogID)!
        XCTAssertEqual(d.careerRung, 1)
        XCTAssertEqual(d.job, dig, "the job waits for the business to reopen")
        let xp = d.xp
        sim.advance(&s, by: 100, now: t0)
        XCTAssertEqual(s.kennel.dog(starterDogID)?.xp, xp, "no XP while the business is closed")
    }

    func testOfflineTimeEarnsCareerXPAtReducedRate() {
        var s = richGame()
        sim.assignJob(starterDogID, to: stand, &s, now: t0)
        s.lastActiveAt = t0
        _ = sim.resume(&s, now: t0.addingTimeInterval(3600))
        XCTAssertEqual(s.kennel.dog(starterDogID)?.xp ?? 0, 1800, accuracy: 1e-6)
    }

    func testEconomyOnlySimulationIgnoresTheKennel() throws {
        let plain = IdleSimulation(config: try Fixture.config())
        var s = plain.newGame(now: t0)
        plain.normalize(&s)
        plain.chooseStarter(breed: "golden", name: "Sunny", &s)
        XCTAssertTrue(s.kennel.dogs.isEmpty)
        XCTAssertEqual(plain.jobFactor(stand, s), 1)
    }
}
