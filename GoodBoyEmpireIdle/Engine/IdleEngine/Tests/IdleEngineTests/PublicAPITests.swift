import XCTest
import IdleEngine   // deliberately NOT @testable: this file only sees what the app sees

/// Compiles every engine API the app's kennel screens use, through the public
/// interface only, so a missing `public` fails here instead of in Xcode.
final class PublicAPITests: XCTestCase {
    func testKennelAPIIsPublic() throws {
        let economy = try EconomyConfig.load(from: Data(contentsOf: Fixture.configURL))
        let catalog = try CharacterCatalog.load(from: Data(contentsOf: Fixture.charactersURL), economy: economy)
        XCTAssertTrue(CharacterCatalog.empty.breeds.isEmpty)
        let sim = IdleSimulation(config: economy, catalog: catalog)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var s = sim.newGame(now: now)
        sim.normalize(&s)
        _ = sim.chooseStarter(breed: "golden", name: "Sunny", &s)
        let dog = try XCTUnwrap(s.kennel.dogs.first)

        // Catalog reads
        let look = try XCTUnwrap(catalog.resolve(dog.appearance))
        _ = (look.breed.name, look.archetype.name, look.archetype.tuck, look.sizeScale, look.coatRender, look.coatHex,
             look.shadeHex, look.markingRender, look.markingHex, look.eyeHex, look.ears, look.tail, look.portrait)
        let rig = BodyRig(look.archetype)
        _ = (rig.body.midX, rig.body.maxY, rig.head.w, rig.legWidth, rig.anchors["head"]?.y, BodyRig.groundY, BodyRig.anchorNames)
        _ = (catalog.starterLooks, catalog.slots.map { ($0.id, $0.name, $0.symbol, $0.layer) }, catalog.personalities.map(\.blurb))
        _ = (catalog.coatColors.map { ($0.fantasy, $0.unlock) }, catalog.rung(0).title, catalog.careerLadder.count)
        _ = (catalog.item("capBasic")?.colors, catalog.slot("head"), catalog.personality("loyal"), catalog.color("gold"),
             catalog.marking("solid"), catalog.eyeColor("brown"), catalog.rarity("common")?.colorHex, catalog.items(inCollection: "corporate"))
        for c in catalog.collections { _ = (c.name, c.description, c.rewardTitle, c.rewardItemID, c.released) }
        for i in catalog.items { _ = (i.fits("largeAthletic"), i.animated, i.layer, i.slot, i.style, i.rarity, i.description, i.seasonal) }
        let breed = try XCTUnwrap(catalog.breed("poodle"))
        _ = (breed.alternateNames, breed.akc.status, breed.akc.group, breed.ukc.notes, breed.otherRegistries, breed.origin,
             breed.historicalPurpose, breed.characteristics, breed.temperament, breed.sizeClass, breed.colors, breed.markings,
             breed.markingColors, breed.eyeColors, breed.earOptions, breed.ears, breed.availability, breed.availabilityNote,
             breed.verification.status, breed.verification.sources, breed.verification.notes, breed.assets.status,
             breed.sizeVarieties.map { ($0.id, $0.name, $0.notes) }, breed.coatVarieties.map { ($0.id, $0.name) })

        // Rules the screens call
        _ = (sim.adoptionSlotsOpen(s), sim.nextAdoptionSlot(s), sim.canAdopt(s), sim.canPromote(dog.id, s), sim.nextRung(dog),
             sim.skillLevel(100), sim.jobBonus(dog, at: BusinessRef(territoryID: "backyard", businessID: "tennisBall")),
             sim.employee(at: BusinessRef(territoryID: "backyard", businessID: "tennisBall"), s), sim.canRestyle(dog),
             sim.fantasyColorAllowed("galaxy", s), sim.appearanceProblem(dog.appearance, s), sim.defaultAppearance(for: breed),
             sim.outfitPresetLimit(s), sim.collectionProgress("corporate", s), sim.canEquip("capBasic", on: dog.id, s))
        if let item = catalog.item("topHat") {
            switch sim.itemAvailability(item, s, now: now) {
            case .owned, .claimable, .buy, .locked, .storeOnly, .outOfSeason: break
            }
        }
        var news = WardrobeNews()
        news = sim.refreshWardrobe(&s, now: now)
        _ = (news.items, news.collections, news.isEmpty)
        _ = sim.adopt(dog.appearance, name: "x", personalityID: "loyal", &s, now: now)
        _ = sim.renameDog(dog.id, to: "Sunny", &s)
        sim.setFavorite(dog.id, true, &s)
        sim.setPersonality(dog.id, "loyal", &s)
        _ = sim.setAppearance(dog.id, dog.appearance, &s)
        _ = sim.equip("capBasic", colorIndex: 0, on: dog.id, &s)
        sim.unequip(slot: "head", on: dog.id, &s)
        _ = sim.buyItem("topHat", &s, now: now)
        _ = sim.claimItem("winterScarf", &s, now: now)
        _ = sim.saveOutfit(dog.id, name: "a", &s)
        _ = sim.applyOutfit(dog.id, outfitID: "x", &s)
        sim.deleteOutfit(dog.id, outfitID: "x", &s)
        _ = sim.assignJob(dog.id, to: nil, replacing: true, &s, now: now)
        _ = sim.promote(dog.id, &s)
        sim.setActiveTitle(nil, &s)

        // State reads
        let k = s.kennel
        _ = (k.dog(dog.id), k.dog(forTemplate: "og"), k.adoptedCount, k.ownedItems, k.discoveredBreeds,
             k.completedCollections, k.titles, k.activeTitle)
        _ = (dog.name, dog.templateID, dog.personalityID, dog.equipped, dog.outfits.map { ($0.id, $0.name, $0.items) },
             dog.job, dog.careerRung, dog.xp, dog.skills, dog.acquiredAt, dog.favorite,
             dog.history.map { ($0.businessID, $0.startRung, $0.endRung, $0.endedAt, $0.xpEarned) })
        let e = EquippedItem(itemID: "capBasic")
        _ = (e.itemID, e.colorIndex)
    }
}
