import XCTest
import ClassroomGameCore
@testable import MeadowWorldSupport

final class MonsterDropAndArcadeTests: XCTestCase {
    private func session(total: Int = 10, seed: UInt64 = 31827) throws -> MeadowCampaignSession {
        try .new(layout: MeadowMapGenerator.generate(.suggested(total: total, seed: seed)), studentClasses: ["spellblade", "ranger"])
    }
    private func firstMonster(_ s: MeadowCampaignSession) throws -> GameUnit {
        try XCTUnwrap(s.engine.state.units.values.filter { $0.kind == .monster }.sorted { $0.id < $1.id }.first)
    }

    func testGMDropOverrideReplacesCatalogDropsInBattleAndCanBeUndone() throws {
        let s = try session()
        let monster = try firstMonster(s)
        try s.engine.apply(.startBattle(kind: .pve, monsters: [monster.id]))
        let catalogDrops = try s.engine.catalog.monster(monster.templateID).drops
        XCTAssertEqual(s.monsterDrops(monster.id), catalogDrops)
        let override = [DropDefinition(itemID: "dragonFangSword", count: 1, percent: 100), DropDefinition(itemID: nil, coins: 77, percent: 100)]
        try s.setMonsterDrops(monster.id, drops: override)
        XCTAssertEqual(s.monsterDrops(monster.id), override)
        XCTAssertEqual(s.engine.history.last?.command, .setMonsterDrops(unit: monster.id, drops: override))
        // Undo puts the catalog drops back.
        try s.engine.undo()
        XCTAssertEqual(s.monsterDrops(monster.id), catalogDrops)
        try s.setMonsterDrops(monster.id, drops: override)
        let before = s.engine.state.players.map { ($0.id, $0.coins, $0.inventory["dragonFangSword"] ?? 0) }
        try s.engine.apply(.setHealth(unit: monster.id, value: 0, killer: "p1"))
        var coins = 0
        for (id, c, swords) in before {
            let u = s.engine.state.units[id]!
            XCTAssertEqual((u.inventory["dragonFangSword"] ?? 0) - swords, 1, "\(id) rolls the sword at 100%")
            coins += u.coins - c
        }
        XCTAssertEqual(coins, 77, "the coins are shared out")
        // Saves and reloads with the override.
        let restored = try MeadowCampaignSession(save: s.snapshot)
        XCTAssertEqual(restored.engine.state, s.engine.state)
    }

    func testGMDropOverrideRejectsBadValuesAndFallenMonsters() throws {
        let s = try session()
        let monster = try firstMonster(s)
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, drops: [DropDefinition(itemID: "noSuchItem", percent: 50)]))
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, drops: [DropDefinition(itemID: "smallPotion", percent: 101)]))
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, drops: [DropDefinition(itemID: nil, coins: 0, percent: 50)]))
        XCTAssertThrowsError(try s.setMonsterDrops("p1", drops: []), "players have no drops")
        // An empty list means: drops nothing.
        try s.setMonsterDrops(monster.id, drops: [])
        XCTAssertEqual(s.monsterDrops(monster.id), [])
        try s.setMonsterDrops(monster.id, drops: nil)
        XCTAssertEqual(s.monsterDrops(monster.id), try s.engine.catalog.monster(monster.templateID).drops)
        try s.engine.apply(.startBattle(kind: .pve, monsters: [monster.id]))
        try s.engine.apply(.setHealth(unit: monster.id, value: 0, killer: "p1"))
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, drops: []), "already paid out")
    }

    func testNewTripsGetMiniGameSpotsAndKeepEveryOtherService() throws {
        for (total, seed) in [(10, UInt64(31827)), (16, 5), (22, 99), (30, 1234), (30, 7)] {
            let s = try session(total: total, seed: seed)
            let empties = s.engine.state.map.nodes.filter { $0.kind == .empty }
            let arcades = empties.filter { s.siteKind(node: $0.id) == .arcade }
            if empties.count >= 2 {
                XCTAssertEqual(arcades.count, max(1, empties.count / 3), "\(total)/\(seed)")
            } else {
                XCTAssertTrue(arcades.isEmpty)
            }
            // The kinds the seed gave keep at least one place each when there were several of them.
            let seeded = Set(empties.compactMap { CampaignSiteRules.kind(node: MapNode(id: $0.id, name: "", kind: .empty), seed: s.engine.state.map.seed) })
            let left = Set(empties.compactMap { s.siteKind(node: $0.id) }).subtracting([.arcade])
            if empties.count - arcades.count >= seeded.count { XCTAssertEqual(left, seeded, "\(total)/\(seed)") }
        }
    }

    func testMiniGameSpotIsPlayedOnceAndCanBeConfigured() throws {
        let s = try session(total: 30, seed: 1234)
        let spot = try XCTUnwrap(s.engine.state.map.nodes.first { s.siteKind(node: $0.id) == .arcade })
        XCTAssertNil(CampaignSiteRules.configuration(node: spot, seed: s.engine.state.map.seed)?.game)
        // The teacher can name the game, or turn an empty place into a mini-game spot.
        try s.configureSite(node: spot.id, configuration: .init(kind: .arcade, game: "brawl"))
        XCTAssertEqual(CampaignSiteRules.configuration(node: s.engine.state.map.nodes.first { $0.id == spot.id }!, seed: s.engine.state.map.seed)?.game, "brawl")
        let other = try XCTUnwrap(s.engine.state.map.nodes.first { $0.kind == .empty && s.siteKind(node: $0.id) != .arcade })
        try s.configureSite(node: other.id, configuration: .init(kind: .arcade))
        XCTAssertEqual(s.siteKind(node: other.id), .arcade)
        // Standing there: it is available until played, then done (no coins, no healing).
        try s.walkAll(to: spot.id)
        XCTAssertTrue(s.siteAvailable(actor: "p1"))
        let coins = s.engine.state.units["p1"]!.coins
        try s.resolveSite(actor: "p1", accept: true)
        XCTAssertEqual(s.engine.state.units["p1"]!.coins, coins)
        XCTAssertFalse(s.siteAvailable(actor: "p1"))
        XCTAssertThrowsError(try s.resolveSite(actor: "p1", accept: true))
        let restored = try MeadowCampaignSession(save: s.snapshot)
        XCTAssertEqual(restored.siteKind(node: spot.id), .arcade)
    }

    func testOlderTripsKeepTheirSeededSites() {
        // Empty places without a stored configuration still come from the seed, never as mini-game spots.
        for id in 0..<60 {
            let kind = CampaignSiteRules.kind(node: MapNode(id: id, name: "", kind: .empty), seed: 31827)
            XCTAssertNotEqual(kind, .arcade)
        }
    }
}
