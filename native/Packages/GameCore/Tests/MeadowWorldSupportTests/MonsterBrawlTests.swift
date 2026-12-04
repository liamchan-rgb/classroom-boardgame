import XCTest
import ClassroomGameCore
@testable import MeadowWorldSupport

final class MonsterBrawlTests: XCTestCase {
    private func entries(_ powers: [Int], seed: UInt64 = 1) -> [BrawlEntry] {
        var dice = MiniGameDice(seed: seed)
        var taken = Set<String>()
        return powers.enumerated().map { i, p in
            let s = MonsterBrawl.match(power: p, avoiding: taken, dice: &dice)
            taken.insert(s)
            return BrawlEntry(id: "p\(i + 1)", name: "S\(i + 1)", power: p, species: s)
        }
    }

    func testPowerPicksTheTierAndASpeciesOfIt() {
        XCTAssertEqual([0, 59, 60, 159, 160, 269, 270, 389, 390, 500, 900, -5].map(MonsterBrawl.tier(power:)), [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 4, 0])
        var dice = MiniGameDice(seed: 3)
        for p in stride(from: 0, through: 500, by: 25) {
            let s = MonsterBrawl.match(power: p, avoiding: [], dice: &dice)
            XCTAssertTrue(MonsterBrawl.species[MonsterBrawl.tier(power: p)].contains(s))
            XCTAssertNotNil(MonsterVisualSpecID.known(s), s)
        }
        // Different species while the tier has some left.
        let four = entries([10, 20, 30, 40])
        XCTAssertEqual(Set(four.map(\.species)).count, 4)
        XCTAssertEqual(BrawlEntry(id: "x", name: "x", power: 812, species: "slime").power, 500)
    }

    func testFightIsSeededEndsAndRanksEveryone() {
        let e = entries([0, 120, 250, 330, 420, 500])
        let a = MonsterBrawl(entries: e, seed: 42), b = MonsterBrawl(entries: e, seed: 42)
        XCTAssertEqual(a, b)
        XCTAssertEqual(Set(a.ranking), Set(0..<6))
        XCTAssertLessThanOrEqual(a.duration, MonsterBrawl.maxDuration + 2)
        XCTAssertLessThanOrEqual(a.outAt.filter { $0 == nil }.count, 1, "one left standing (or none by the cap)")
        // The winner is the one still standing; everyone else fell, later falls place higher.
        let fallen = a.ranking.dropFirst()
        let times = fallen.compactMap { a.outAt[$0] }
        XCTAssertEqual(times, times.sorted(by: >))
        XCTAssertTrue(a.events.contains { if case .hit = $0.kind { true } else { false } })
        XCTAssertEqual(a.frames.first?.count, 6)
        XCTAssertGreaterThan(a.frames.count, 10)
    }

    func testStrengthHelpsButUpsetsHappen() {
        let e = entries([0, 250, 500])
        var wins = [0, 0, 0], ringOuts = 0, pickups = 0
        for seed in UInt64(1)...200 {
            let fight = MonsterBrawl(entries: e, seed: seed)
            wins[fight.ranking[0]] += 1
            ringOuts += fight.outReason.filter { $0 == .ringOut }.count
            pickups += fight.events.filter { if case .itemPicked = $0.kind { true } else { false } }.count
        }
        XCTAssertGreaterThan(wins[2], wins[0], "the strongest wins more often: \(wins)")
        XCTAssertGreaterThan(wins[0], 0, "the weakest can still win: \(wins)")
        XCTAssertGreaterThan(wins[2], 40)
        XCTAssertLessThan(wins[2], 190, "not a foregone conclusion: \(wins)")
        XCTAssertGreaterThan(ringOuts, 20, "knocked off the edge happens")
        XCTAssertGreaterThan(pickups, 50)
    }

    func testRingShrinks() {
        XCTAssertEqual(MonsterBrawl.ring(at: 0), 1)
        XCTAssertEqual(MonsterBrawl.ring(at: MonsterBrawl.shrinkStart), 1)
        XCTAssertEqual(MonsterBrawl.ring(at: 200), MonsterBrawl.finalRing, accuracy: 1e-9)
        XCTAssertLessThan(MonsterBrawl.ring(at: 40), 1)
    }

    func testPrizesFollowPlacing() {
        let catalog = try! GameCatalog.initial()
        XCTAssertEqual(MonsterBrawl.prizeOdds(rank: 1, count: 6).values.reduce(0, +), 100)
        for r in 1...6 { XCTAssertEqual(MonsterBrawl.prizeOdds(rank: r, count: 6).values.reduce(0, +), 100) }
        XCTAssertEqual(MonsterBrawl.prizeCoins(rank: 1), 60)
        XCTAssertEqual(MonsterBrawl.prizeCoins(rank: 6), 15)
        var dice = MiniGameDice(seed: 9)
        var firstBest = 0
        for _ in 0..<100 {
            let ids = ["a", "b", "c", "d", "e"]
            let prizes = MonsterBrawl.rollPrizes(ranking: ids, catalog: catalog, dice: &dice)
            XCTAssertEqual(Set(prizes.keys), Set(ids))
            XCTAssertEqual(Set(prizes.values).count, 5, "different pieces")
            let rarity = { (id: String) in ItemRarity.of(prizes[id]!, item: try! catalog.item(prizes[id]!)) }
            XCTAssertGreaterThanOrEqual(rarity("a"), .epic)
            XCTAssertLessThanOrEqual(rarity("e"), .rare)
            XCTAssertTrue(prizes.values.allSatisfy { (try? catalog.item($0).kind) == .equipment })
            if rarity("a") == .legendary { firstBest += 1 }
        }
        XCTAssertGreaterThan(firstBest, 30)
    }
}

/// The species names the app has artwork for.
private enum MonsterVisualSpecID {
    static func known(_ id: String) -> String? {
        ["slime", "wolf", "goblinArcher", "stoneGuardian", "caveTroll", "ruinDragon", "acornBandit", "hopShroom", "bubbleCrab",
         "stingWasp", "brambleSprite", "emberLizard", "shadowOwl", "goblinShaman", "runeKnight", "frostAlphaWolf", "crystalGolem",
         "mushroomKing", "goblinWarlord", "thornTreant", "frostPhoenix", "eclipseBehemoth"].contains(id) ? id : nil
    }
}
