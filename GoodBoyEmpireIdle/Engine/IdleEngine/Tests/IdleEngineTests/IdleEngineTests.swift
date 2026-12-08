import XCTest
@testable import IdleEngine

/// Loads the real game config shipped in the app bundle folder, so the tests
/// also guard the JSON against balancing mistakes.
enum Fixture {
    static let configURL: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // IdleEngineTests
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // IdleEngine
        .deletingLastPathComponent()   // Engine
        .deletingLastPathComponent()   // GoodBoyEmpireIdle (project root)
        .appendingPathComponent("GoodBoyEmpireIdle/Config/economy.json")

    static func config() throws -> EconomyConfig {
        try EconomyConfig.load(from: Data(contentsOf: configURL))
    }
}

final class EconomyMathTests: XCTestCase {
    func testBulkCostEqualsSumOfSingles() {
        var total = 0.0
        for i in 0..<25 { total += EconomyMath.cost(base: 4, growth: 1.08, owned: 10 + i, quantity: 1) }
        XCTAssertEqual(EconomyMath.cost(base: 4, growth: 1.08, owned: 10, quantity: 25), total, accuracy: total * 1e-9)
    }

    func testMaxAffordableIsExact() {
        for money in [0.0, 3.9, 4, 100, 12_345, 9.87e9] {
            let n = EconomyMath.maxAffordable(base: 4, growth: 1.08, owned: 7, money: money)
            XCTAssertLessThanOrEqual(EconomyMath.cost(base: 4, growth: 1.08, owned: 7, quantity: n), money)
            XCTAssertGreaterThan(EconomyMath.cost(base: 4, growth: 1.08, owned: 7, quantity: n + 1), money)
        }
    }

    func testPrestigeInverse() {
        let lifetime = EconomyMath.lifetimeNeeded(forPrestigeTotal: 20, divisor: 4e6, scale: 4, exponent: 0.5)
        XCTAssertEqual(EconomyMath.prestigeTotal(lifetime: lifetime * 1.0000001, divisor: 4e6, scale: 4, exponent: 0.5), 20)
    }

    func testFormatting() {
        XCTAssertEqual(NumberFormatting.short(999), "999")
        XCTAssertEqual(NumberFormatting.short(1_234), "1.23K")
        XCTAssertEqual(NumberFormatting.short(45_600_000), "45.6M")
        XCTAssertEqual(NumberFormatting.short(999_999), "999K")
        XCTAssertEqual(NumberFormatting.suffix(forTier: 12), "aa")
        XCTAssertEqual(NumberFormatting.suffix(forTier: 13), "ab")
        XCTAssertEqual(NumberFormatting.duration(125), "2m 05s")
    }
}

final class SimulationTests: XCTestCase {
    var sim: IdleSimulation!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let stand = BusinessRef(territoryID: "backyard", businessID: "tennisBall")
    let dig = BusinessRef(territoryID: "backyard", businessID: "digSpot")

    override func setUpWithError() throws {
        sim = IdleSimulation(config: try Fixture.config())
    }

    func testNewGameStartsWithStarterBusinessAndDiesel() {
        let s = sim.newGame(now: t0)
        XCTAssertEqual(sim.level(stand, s), 1)
        XCTAssertEqual(s.managers["diesel"]?.recruited, true)
        XCTAssertEqual(s.managers["yeti"]?.recruited, false)
        XCTAssertEqual(s.territories["mapleStreet"]?.unlocked, false)
    }

    func testManualCyclePaysOnceThenStops() {
        var s = sim.newGame(now: t0)
        XCTAssertTrue(sim.tap(stand, &s))
        XCTAssertFalse(sim.tap(stand, &s), "can't double-start a running cycle")
        let events = sim.advance(&s, by: 5, now: t0)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(sim.coins("backyard", s), 1, accuracy: 1e-9)
        sim.advance(&s, by: 5, now: t0)
        XCTAssertEqual(sim.coins("backyard", s), 1, accuracy: 1e-9, "idle manual business earns nothing")
    }

    func testAssigningManagerAutomatesAndAppliesSpecialtyBonus() {
        var s = sim.newGame(now: t0)
        XCTAssertEqual(sim.assign("diesel", to: stand, &s), .ok)
        XCTAssertTrue(sim.isAutomated(stand, s))
        // Diesel: +50% profit, doubled for the "play" specialty -> x2.
        XCTAssertEqual(sim.profitMultiplier(stand, s, now: t0), 2, accuracy: 1e-9)
        sim.advance(&s, by: 10, now: t0)
        XCTAssertEqual(sim.coins("backyard", s), 20, accuracy: 1e-6)
    }

    func testBuyingDeductsExactCostAndMilestoneDoublesProfit() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.coins = 1_000
        let p = sim.preview(stand, amount: .count(9), s, now: t0)
        XCTAssertEqual(sim.buy(stand, amount: .count(9), &s, now: t0), 9)
        XCTAssertEqual(sim.coins("backyard", s), 1_000 - p.cost, accuracy: 1e-6)
        XCTAssertEqual(sim.level(stand, s), 10)
        XCTAssertEqual(sim.milestoneFactor(sim.businessConfig(stand)!, level: 10, kind: .profit), 2)
    }

    func testMaxBuyNeverOverspends() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.coins = 123_456
        let bought = sim.buy(stand, amount: .max, &s, now: t0)
        XCTAssertGreaterThan(bought, 0)
        XCTAssertGreaterThanOrEqual(sim.coins("backyard", s), 0)
        XCTAssertFalse(sim.preview(stand, amount: .count(1), s, now: t0).affordable)
    }

    func testCannotBuyBusinessInLockedTerritory() {
        var s = sim.newGame(now: t0)
        let ade = BusinessRef(territoryID: "mapleStreet", businessID: "walkies")
        s.territories["mapleStreet"]!.coins = 1e9
        XCTAssertEqual(sim.buy(ade, amount: .count(1), &s, now: t0), 0)
    }

    func testTickSizeDoesNotChangeAutomatedEarnings() {
        var a = sim.newGame(now: t0)
        a.territories["backyard"]!.businesses["tennisBall"]!.crewHired = true
        var b = a
        for _ in 0..<1000 { sim.advance(&a, by: 0.1, now: t0) }
        sim.advance(&b, by: 100, now: t0)
        XCTAssertEqual(sim.coins("backyard", a), sim.coins("backyard", b), accuracy: 1.0)
    }

    func testOfflineIsCappedAndPaidOnce() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.businesses["tennisBall"]!.crewHired = true
        s.lastActiveAt = t0
        let later = t0.addingTimeInterval(100 * 3600)
        let report = sim.resume(&s, now: later)
        XCTAssertNotNil(report)
        XCTAssertEqual(report!.creditedSeconds, sim.offlineCapSeconds(s), accuracy: 1e-6)
        let expected = sim.offlineCapSeconds(s) * 1 * sim.config.offline.baseEfficiency
        XCTAssertEqual(report!.total, expected, accuracy: expected * 1e-9)

        // Relaunching at the same moment adds nothing.
        XCTAssertNil(sim.resume(&s, now: later))
        XCTAssertEqual(s.pendingOffline!.total, expected, accuracy: expected * 1e-9)

        let paid = sim.claimOffline(&s, multiplier: 2)
        XCTAssertEqual(paid, expected * 2, accuracy: expected * 1e-9)
        XCTAssertNil(s.pendingOffline)
        XCTAssertEqual(sim.claimOffline(&s), 0, "can't claim twice")
    }

    func testUnclaimedOfflineMergesInsteadOfDuplicating() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.businesses["tennisBall"]!.crewHired = true
        s.lastActiveAt = t0
        let r1 = sim.resume(&s, now: t0.addingTimeInterval(600))!.total
        // App killed before claiming; relaunch 10 minutes later.
        let r2 = sim.resume(&s, now: t0.addingTimeInterval(1200))!.total
        XCTAssertEqual(r2, r1 * 2, accuracy: 1e-6)
    }

    func testClockRollbackPaysNothing() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.businesses["tennisBall"]!.crewHired = true
        s.lastActiveAt = t0
        XCTAssertNil(sim.resume(&s, now: t0.addingTimeInterval(-3600)))
        XCTAssertEqual(sim.coins("backyard", s), 0)
        XCTAssertEqual(s.stats.clockAnomalies, 1)
    }

    func testOfflineBoostOnlyCountsWhileActive() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.businesses["tennisBall"]!.crewHired = true
        s.lastActiveAt = t0
        sim.applyBoost("treatFrenzy", seconds: 600, &s, now: t0)  // x2 for the first 10 minutes
        let report = sim.resume(&s, now: t0.addingTimeInterval(1200))!
        let eff = sim.config.offline.baseEfficiency
        XCTAssertEqual(report.total, (600 * 2 + 600) * eff, accuracy: 1e-6)
    }

    func testBoostsStackToMaximum() {
        var s = sim.newGame(now: t0)
        for _ in 0..<40 { sim.applyBoost("treatFrenzy", &s, now: t0) }
        XCTAssertEqual(sim.remainingSeconds(ofBoost: "treatFrenzy", s, now: t0), 14_400, accuracy: 1e-6)
        XCTAssertNotEqual(sim.claimBoost("treatFrenzy", &s, now: t0), .ok)
    }

    func testPrestigeResetsRunButKeepsPermanentProgress() {
        var s = sim.newGame(now: t0)
        XCTAssertFalse(sim.canPrestige(s))
        XCTAssertEqual(sim.recruit("yeti", &s), .locked, "Yeti appears once two Backyard businesses are owned")
        sim.credit(1e9, to: "backyard", &s)
        XCTAssertEqual(sim.buy(dig, amount: .count(1), &s, now: t0), 1)
        XCTAssertEqual(sim.recruit("yeti", &s), .ok)
        sim.assign("diesel", to: stand, &s)
        s.goldenBones = 77
        s.territories["mapleStreet"]!.unlocked = true
        XCTAssertTrue(sim.canPrestige(s))
        let claimable = sim.claimablePedigree(s)
        let gained = sim.prestige(&s)
        XCTAssertEqual(gained, claimable)
        XCTAssertEqual(s.pedigree, claimable)
        XCTAssertEqual(sim.coins("backyard", s), 0)
        XCTAssertEqual(sim.level(stand, s), 1)
        XCTAssertEqual(s.goldenBones, 77)
        XCTAssertEqual(s.managers["yeti"]?.recruited, true)
        XCTAssertEqual(s.managers["diesel"]?.assignment, stand, "assignments survive")
        XCTAssertEqual(s.territories["mapleStreet"]?.unlocked, true)
        XCTAssertEqual(sim.prestigeMultiplier(s), 1 + claimable * 0.02, accuracy: 1e-9)
        XCTAssertFalse(sim.canPrestige(s), "nothing new to claim straight after")
    }

    func testTerritoryUnlockRequiresConditionAndCost() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.coins = 1e12
        XCTAssertEqual(sim.canUnlock(territory: "mapleStreet", s), .locked)
        s.territories["backyard"]!.businesses["kiddiePool"]!.level = 1
        XCTAssertEqual(sim.unlock(territory: "mapleStreet", &s), .ok)
        XCTAssertEqual(s.activeTerritoryID, "mapleStreet")
    }

    func testAbilityRunsAndCoolsDown() {
        var s = sim.newGame(now: t0)
        XCTAssertNotEqual(sim.activateAbility("diesel", &s, now: t0), .ok, "needs an assignment")
        sim.assign("diesel", to: stand, &s)
        let before = sim.speedMultiplier(stand, s, now: t0)
        XCTAssertEqual(sim.activateAbility("diesel", &s, now: t0), .ok)
        XCTAssertEqual(sim.speedMultiplier(stand, s, now: t0.addingTimeInterval(1)), before * 5, accuracy: 1e-9)
        XCTAssertEqual(sim.speedMultiplier(stand, s, now: t0.addingTimeInterval(31)), before, accuracy: 1e-9)
        XCTAssertNotEqual(sim.activateAbility("diesel", &s, now: t0.addingTimeInterval(60)), .ok)
    }

    func testTutorialAdvancesThroughFirstSession() {
        var s = sim.newGame(now: t0)
        XCTAssertEqual(sim.currentTutorialStep(s)?.id, "tap")
        sim.tap(stand, &s)
        sim.advanceTutorial(&s)
        XCTAssertEqual(sim.currentTutorialStep(s)?.id, "upgrade")
    }

    func testStoreOneTimeItemsAndGoldenBoneCosts() {
        var s = sim.newGame(now: t0)
        XCTAssertEqual(sim.completePurchase("starterPack", &s, now: t0), .ok)
        XCTAssertEqual(s.purchases.permanentProfitMultiplier, 2)
        XCTAssertNotEqual(sim.completePurchase("starterPack", &s, now: t0), .ok)
        s.goldenBones = 10
        XCTAssertEqual(sim.completePurchase("warp1h", &s, now: t0), .notEnough)
    }

    func testNormalizeRepairsBadNumbersAndMissingContent() {
        var s = sim.newGame(now: t0)
        s.territories["backyard"]!.coins = .nan
        s.territories["downtown"] = nil
        s.managers["astro"] = nil
        sim.normalize(&s)
        XCTAssertEqual(sim.coins("backyard", s), 0)
        XCTAssertNotNil(s.territories["downtown"])
        XCTAssertNotNil(s.managers["astro"])
    }
}

final class SaveStoreTests: XCTestCase {
    func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("idle-\(UUID().uuidString)")
    }

    func testRoundTrip() throws {
        let sim = IdleSimulation(config: try Fixture.config())
        let store = FileSaveStore(directory: tempDir())
        var s = sim.newGame(now: Date())
        s.goldenBones = 42
        s.saveGeneration = 1
        try store.save(s)
        let loaded = store.load()
        XCTAssertEqual(loaded.outcome, .loaded)
        XCTAssertEqual(loaded.state?.goldenBones, 42)
    }

    func testStaleStateCannotOverwriteNewerSave() throws {
        let sim = IdleSimulation(config: try Fixture.config())
        let store = FileSaveStore(directory: tempDir())
        var s = sim.newGame(now: Date())
        s.saveGeneration = 50
        try store.save(s)
        var fresh = sim.newGame(now: Date())
        fresh.saveGeneration = 1
        XCTAssertThrowsError(try store.save(fresh))
        store.deleteAll()
        XCTAssertNoThrow(try store.save(fresh), "explicit reset clears the guard")
    }

    func testCorruptSaveRecoversFromBackup() throws {
        let sim = IdleSimulation(config: try Fixture.config())
        let dir = tempDir()
        let store = FileSaveStore(directory: dir)
        var s = sim.newGame(now: Date())
        s.goldenBones = 9
        s.saveGeneration = 3
        try store.save(s)
        _ = store.load()                      // creates the backup
        try Data("{not json".utf8).write(to: store.saveURL)
        let again = FileSaveStore(directory: dir).load()
        XCTAssertEqual(again.outcome, .recoveredFromBackup)
        XCTAssertEqual(again.state?.goldenBones, 9)
    }
}
