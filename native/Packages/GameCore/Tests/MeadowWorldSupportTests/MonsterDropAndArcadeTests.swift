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

    func testGMDropsAreForOneStudentOnlyAndCanBeUndone() throws {
        let s = try session()
        let monster = try firstMonster(s)
        try s.engine.apply(.startBattle(kind: .pve, monsters: [monster.id]))
        let catalogItems = try s.engine.catalog.monster(monster.templateID).drops.filter { $0.itemID != nil }
        XCTAssertEqual(s.monsterDrops(monster.id, student: "p1"), catalogItems)
        let own = [DropDefinition(itemID: "dragonFangSword", count: 1, percent: 100), DropDefinition(itemID: nil, coins: 77, percent: 100)]
        try s.setMonsterDrops(monster.id, student: "p1", drops: own)
        XCTAssertEqual(s.monsterDrops(monster.id, student: "p1"), own)
        XCTAssertEqual(s.monsterDrops(monster.id, student: "p2"), catalogItems, "the teammate keeps the catalog drops")
        XCTAssertEqual(s.engine.history.last?.command, .setMonsterDrops(unit: monster.id, student: "p1", drops: own))
        try s.engine.undo()
        XCTAssertEqual(s.monsterDrops(monster.id, student: "p1"), catalogItems)
        try s.setMonsterDrops(monster.id, student: "p1", drops: own)
        let p1 = s.engine.state.units["p1"]!, p2 = s.engine.state.units["p2"]!
        try s.engine.apply(.setHealth(unit: monster.id, value: 0, killer: "p1"))
        let a = s.engine.state.units["p1"]!, b = s.engine.state.units["p2"]!
        XCTAssertEqual((a.inventory["dragonFangSword"] ?? 0) - (p1.inventory["dragonFangSword"] ?? 0), 1)
        XCTAssertEqual((b.inventory["dragonFangSword"] ?? 0) - (p2.inventory["dragonFangSword"] ?? 0), 0, "the teammate gets no sword")
        XCTAssertGreaterThanOrEqual(a.coins - p1.coins, 77, "p1's own coins are theirs alone (plus a share of the catalog coins)")
        XCTAssertLessThan(b.coins - p2.coins, 77)
        let restored = try MeadowCampaignSession(save: s.snapshot)
        XCTAssertEqual(restored.engine.state, s.engine.state)
    }

    func testGMDropsRejectBadValuesAndFallenMonsters() throws {
        let s = try session()
        let monster = try firstMonster(s)
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, student: "p1", drops: [DropDefinition(itemID: "noSuchItem", percent: 50)]))
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, student: "p1", drops: [DropDefinition(itemID: "smallPotion", percent: 101)]))
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, student: "p1", drops: [DropDefinition(itemID: nil, coins: 0, percent: 50)]))
        XCTAssertThrowsError(try s.setMonsterDrops("p1", student: "p1", drops: []), "players have no drops")
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, student: monster.id, drops: []), "only for a student")
        try s.setMonsterDrops(monster.id, student: "p2", drops: [])
        XCTAssertEqual(s.monsterDrops(monster.id, student: "p2"), [])
        try s.setMonsterDrops(monster.id, student: "p2", drops: nil)
        XCTAssertNil(s.engine.state.units[monster.id]?.dropOverrides)
        try s.engine.apply(.startBattle(kind: .pve, monsters: [monster.id]))
        try s.engine.apply(.setHealth(unit: monster.id, value: 0, killer: "p1"))
        XCTAssertThrowsError(try s.setMonsterDrops(monster.id, student: "p1", drops: []), "already paid out")
    }

    func testEmptyPlacesAreShopsOrMiniGameSpotsAndShowInThePreviewSeed() throws {
        for (total, seed) in [(10, UInt64(31827)), (16, 5), (22, 99), (30, 1234), (30, 7)] {
            let layout = try MeadowMapGenerator.generate(.suggested(total: total, seed: seed))
            let s = try MeadowCampaignSession.new(layout: layout, studentClasses: ["spellblade"])
            for node in s.engine.state.map.nodes where node.kind == .empty {
                let kind = s.siteKind(node: node.id)
                XCTAssertTrue(kind == .shop || kind == .arcade, "\(total)/\(seed)")
                // The map preview reads the same seeded kind (no stored configuration needed).
                XCTAssertNil(node.siteConfiguration)
                XCTAssertEqual(CampaignSiteRules.kind(node: node, seed: layout.map.seed), kind)
            }
        }
    }

    func testNewMapMiniGameCountSetsExactlyThatManySpotsAndTheRestAreShops() throws {
        for (total, seed) in [(10, UInt64(31827)), (16, 5), (30, 1234), (30, 7)] {
            var config = MeadowMapConfiguration.suggested(total: total, seed: seed)
            for arcade in [0, 1, config.empty / 2, config.empty] {
                config.arcade = arcade
                let layout = try MeadowMapGenerator.generate(config)
                let empties = layout.map.nodes.filter { $0.kind == .empty }
                XCTAssertEqual(empties.filter { CampaignSiteRules.kind(node: $0, seed: seed) == .arcade }.count, arcade, "\(total)/\(seed)")
                XCTAssertEqual(empties.filter { CampaignSiteRules.kind(node: $0, seed: seed) == .shop }.count, config.empty - arcade)
                // Same map again → same places; the trip and its save keep exactly what the preview showed.
                XCTAssertEqual(try MeadowMapGenerator.generate(config), layout)
                let s = try MeadowCampaignSession.new(layout: layout, studentClasses: ["spellblade", "ranger"], persist: { _ in })
                for node in empties { XCTAssertEqual(s.siteKind(node: node.id), CampaignSiteRules.kind(node: node, seed: seed)) }
                let restored = try MeadowCampaignSession(save: s.snapshot)
                for node in empties { XCTAssertEqual(restored.siteKind(node: node.id), s.siteKind(node: node.id)) }
            }
            config.arcade = config.empty + 1
            XCTAssertThrowsError(try MeadowMapGenerator.generate(config))
        }
        XCTAssertEqual(MeadowMapConfiguration.defaultArcade(empty: 7), 5)
        XCTAssertEqual(MeadowMapConfiguration.defaultArcade(empty: 0), 0)
    }

    func testMiniGameCountIsItsOwnCategoryAndEmptyPlacesStayShops() throws {
        for (total, seed) in [(10, UInt64(31827)), (16, 5), (30, 1234), (30, 7)] {
            let base = MeadowMapConfiguration.suggested(total: total, seed: seed)
            let split = base.splittingMiniGames()
            XCTAssertEqual(split.empty + (split.miniGames ?? 0), base.empty)
            for games in [0, 1, 3] {
                // Changing the mini-game count leaves 空地 alone (takes from combat when there are no spare places).
                var config = try split.changingCount(field: 4, to: games)
                XCTAssertEqual(config.miniGames, games)
                XCTAssertEqual(config.empty, split.empty, "changing 小游戏 never changes 空地")
                config = try config.changingCount(field: 3, to: 2)
                XCTAssertEqual(config.empty, 2); XCTAssertEqual(config.miniGames, games)
                let layout = try MeadowMapGenerator.generate(config)
                let places = layout.map.nodes.filter { $0.kind == .empty }
                XCTAssertEqual(places.filter { CampaignSiteRules.kind(node: $0, seed: seed) == .arcade }.count, games, "\(total)/\(seed)")
                XCTAssertEqual(places.filter { CampaignSiteRules.kind(node: $0, seed: seed) == .shop }.count, 2)
                XCTAssertEqual(try MeadowMapGenerator.generate(config), layout)
                let s = try MeadowCampaignSession.new(layout: layout, studentClasses: ["spellblade", "ranger"], persist: { _ in })
                let restored = try MeadowCampaignSession(save: s.snapshot)
                for node in places { XCTAssertEqual(restored.siteKind(node: node.id), CampaignSiteRules.kind(node: node, seed: seed)) }
            }
            // A new total keeps the separate category; the old empty-share setting cannot be mixed with it.
            let bigger = try split.changingTotal(to: min(total + 4, 30))
            XCTAssertNotNil(bigger.miniGames)
            var mixed = split; mixed.arcade = 0
            XCTAssertThrowsError(try mixed.validate())
            var wrong = split; wrong.miniGames = (split.miniGames ?? 0) + 1
            XCTAssertThrowsError(try MeadowMapGenerator.generate(wrong))
        }
    }

    func testMiniGameSpotIsPlayedOnceAndCanBeConfigured() throws {
        let s = try session(total: 30, seed: 1234)
        let spot = try XCTUnwrap(s.engine.state.map.nodes.first { s.siteKind(node: $0.id) == .arcade })
        try s.configureSite(node: spot.id, configuration: .init(kind: .arcade, game: "brawl"))
        XCTAssertEqual(CampaignSiteRules.configuration(node: s.engine.state.map.nodes.first { $0.id == spot.id }!, seed: s.engine.state.map.seed)?.game, "brawl")
        try s.walkAll(to: spot.id)
        XCTAssertTrue(s.siteAvailable(actor: "p1"))
        let coins = s.engine.state.units["p1"]!.coins
        try s.resolveSite(actor: "p1", accept: true)
        XCTAssertEqual(s.engine.state.units["p1"]!.coins, coins)
        XCTAssertFalse(s.siteAvailable(actor: "p1"))
        let restored = try MeadowCampaignSession(save: s.snapshot)
        XCTAssertEqual(restored.siteKind(node: spot.id), .arcade)
    }

    func testSeedNeverPlacesSatchelOrSpring() {
        for id in 0..<200 {
            let kind = CampaignSiteRules.kind(node: MapNode(id: id, name: "", kind: .empty), seed: 31827)
            XCTAssertTrue(kind == .shop || kind == .arcade)
        }
    }

    /// Clears a fight spot by beating its monsters at once.
    private func clearFight(_ s: MeadowCampaignSession, node: Int) throws {
        for m in s.engine.state.units.values where m.kind == .monster && m.nodeID == node && m.isAlive {
            try s.engine.apply(.setHealth(unit: m.id, value: 0, killer: "p1"))
        }
    }

    func testFarClearedPlaceRefreshesAndCanBeUndone() throws {
        let s = try session(total: 30, seed: 1234)
        let fights = s.engine.state.map.nodes.filter { $0.kind == .combat }
        for f in fights { try clearFight(s, node: f.id) }
        XCTAssertNil(try s.refreshDistantClearedPlace(minSteps: 1000), "nothing that far")
        let distance = s.roadDistances(from: Set(s.engine.state.players.map(\.nodeID)))
        let farthest = try XCTUnwrap(s.clearedPlaces().max { (distance[$0.id] ?? 0, -$0.id) < (distance[$1.id] ?? 0, -$1.id) })
        let receipt = try XCTUnwrap(try s.refreshDistantClearedPlace(minSteps: 1))
        guard case .refreshNodes(let list, let reason) = receipt.command else { return XCTFail() }
        XCTAssertEqual(list.map(\.node), [farthest.id]); XCTAssertEqual(reason, "远离")
        if farthest.kind == .combat {
            XCTAssertTrue(s.engine.state.units.values.contains { $0.kind == .monster && $0.nodeID == farthest.id && $0.isAlive })
        }
        XCTAssertFalse(s.clearedPlaces().contains { $0.id == farthest.id })
        let restored = try MeadowCampaignSession(save: s.snapshot)
        XCTAssertEqual(restored.engine.state, s.engine.state)
        try s.engine.undo()
        XCTAssertTrue(s.clearedPlaces().contains { $0.id == farthest.id })
    }

    func testNewLessonRefreshesAFewClearedPlacesNeverCampsBossesOrOccupied() throws {
        let s = try session(total: 30, seed: 7)
        for f in s.engine.state.map.nodes where f.kind == .combat { try clearFight(s, node: f.id) }
        XCTAssertNil(try s.refreshForNewLesson(day: "2026-12-05"), "first lesson only records the day")
        XCTAssertEqual(s.snapshot.lessonDay, "2026-12-05")
        XCTAssertNil(try s.refreshForNewLesson(day: "2026-12-05"), "same day: nothing")
        let receipt = try XCTUnwrap(try s.refreshForNewLesson(day: "2026-12-08"))
        guard case .refreshNodes(let list, _) = receipt.command else { return XCTFail() }
        XCTAssertEqual(list.count, MeadowCampaignSession.lessonRefreshCount)
        let occupied = Set(s.engine.state.players.map(\.nodeID))
        for r in list {
            let node = s.engine.state.map.nodes.first { $0.id == r.node }!
            XCTAssertFalse(node.kind == .start || node.kind == .boss)
            XCTAssertFalse(occupied.contains(r.node))
            for t in r.monsters ?? [] { XCTAssertFalse(try s.engine.catalog.monster(t).boss) }
        }
        XCTAssertEqual(s.snapshot.lessonDay, "2026-12-08")
        // A place someone stands on is rejected outright.
        let here = s.engine.state.units["p1"]!.nodeID
        XCTAssertThrowsError(try s.engine.apply(.refreshNodes([NodeRefresh(node: here, site: .init(kind: .shop))], reason: "x")))
    }
}
