import XCTest
import ClassroomGameCore
@testable import MeadowWorldSupport

final class TrialTowerTests: XCTestCase {
    private func makeSession(
        classes: [String] = ["spellblade", "guardian", "windstalker", "druid"],
        names: [String]? = nil,
        difficulty: GameDifficulty = .normal,
        equipmentOverrides: [String: Equipment] = [:],
        className: String? = "三年级二班"
    ) throws -> MeadowCampaignSession {
        var cfg = MeadowMapConfiguration.suggested(total: 8, seed: 77)
        cfg.combat = 3; cfg.boss = 1; cfg.reward = 2; cfg.empty = 1
        let layout = try MeadowMapGenerator.generate(cfg)
        var loadouts: [String: GameUnit] = [:]
        let tempSession = try MeadowCampaignSession.new(layout: layout, studentClasses: classes, studentNames: names, difficulty: difficulty, className: className)
        var save = tempSession.snapshot
        for (pid, eq) in equipmentOverrides {
            if var u = save.archive.state.units[pid] {
                u.equipment = eq
                let stats = try GameRules.attributes(u, catalog: tempSession.engine.catalog)
                u.health = stats.maximumHealth
                u.ap = stats.baseAP
                save.archive.state.units[pid] = u
            }
        }
        return try MeadowCampaignSession(save: save)
    }

    func testTowerScalingFormulasMatchTwoStageCurvesAcrossDifficulties() throws {
        let catalog = try GameCatalog.initial()
        let goblinWarlord = try catalog.monster("goblinWarlord") // 54 HP, 6 shield
        let phoenix = try catalog.monster("frostPhoenix")        // 84 HP, 14 shield
        let dragon = try catalog.monster("ruinDragon")           // 72 HP, 10 shield

        // Scenario C benchmark from Spec §3.4: 6p Nightmare
        XCTAssertEqual(GameDifficulty.nightmare.towerMonsterAttributes(goblinWarlord.attributes, floor: 5, participants: 6, enemyCount: 1).maximumHealth, 249)
        XCTAssertEqual(GameDifficulty.nightmare.towerMonsterAttributes(dragon.attributes, floor: 8, participants: 6, enemyCount: 1).maximumHealth, 373)
        XCTAssertEqual(GameDifficulty.nightmare.towerMonsterAttributes(phoenix.attributes, floor: 9, participants: 6, enemyCount: 1).maximumHealth, 484)

        // Two-stage growth check: Floor 8 vs Floor 9 vs Floor 11
        XCTAssertEqual(PartyScaling.towerFloorHPPercent(floor: 8), 135)
        XCTAssertEqual(PartyScaling.towerFloorHPPercent(floor: 9), 150)
        XCTAssertEqual(PartyScaling.towerFloorHPPercent(floor: 11), 180)
        XCTAssertEqual(PartyScaling.towerFloorDamageBonus(floor: 8), 3)
        XCTAssertEqual(PartyScaling.towerFloorDamageBonus(floor: 9), 4)
        XCTAssertEqual(PartyScaling.towerFloorDamageBonus(floor: 11), 6)

        // Floor 11+ cycles colossal endgame bosses cleanly
        XCTAssertEqual(TrialTower.encounterPool(for: 11), [["thornTreant"]])
        XCTAssertEqual(TrialTower.encounterPool(for: 12), [["ruinDragon"]])
        XCTAssertEqual(TrialTower.encounterPool(for: 13), [["frostPhoenix"]])
        XCTAssertEqual(TrialTower.encounterPool(for: 14), [["eclipseBehemoth"]])
    }

    func testTowerReadsEquipmentDoubleStrikeRoleSkillsSetUltRevengeAndSupplyIsolation() throws {
        let s = try makeSession(
            classes: ["windstalker", "druid", "spellblade", "elementalist"],
            names: ["风行者", "自然守", "星辉剑", "大魔导"],
            equipmentOverrides: [
                "p1": Equipment(weapon: "astralGreatbow", armor: "titanFortressArmor", accessory: "actionRing"), // baseAP = 5 >= 4!
                "p3": Equipment(weapon: "starlightBlade", armor: "starlightArmor", accessory: "starlightCharm"), // 3-pc starlight set!
                "p4": Equipment(weapon: "emberStaff", armor: "emberArmor", accessory: "emberCharm") // 3-pc emberArcana set!
            ]
        )
        let catalog = s.engine.catalog
        let origBag = s.engine.state.units["p1"]!.inventory

        var dice = MiniGameDice(seed: 1234)
        var tower = try TrialTower(state: s.engine.state, catalog: catalog, durationMinutes: 10, dice: &dice)
        XCTAssertEqual(tower.heroes[0].baseAP, 5)
        XCTAssertEqual(tower.heroes[0].maxHP, 22 + 22) // windstalker 22 + titanFortressArmor 22
        XCTAssertEqual(tower.heroes[2].completeSetSkillID, "starlightPulse")
        XCTAssertEqual(tower.heroes[3].completeSetSkillID, "emberNova")

        // Use a consumable inside Trial Tower -> does NOT alter campaign bag!
        tower.heroes[0].hp = 10
        _ = try tower.useSupply(holderID: "p1", itemID: "smallPotion", targetID: "p1", catalog: catalog)
        XCTAssertEqual(tower.heroes[0].hp, 16)
        XCTAssertEqual(s.engine.state.units["p1"]!.inventory, origBag)

        // Round 1 (★): p1 has baseAP >= 4 -> triggers 2 strikes (weaponAttack + extraStrike)!
        let r1 = MiniGameRound(level: 1, answers: [
            MiniGameAnswer(player: "p1", right: true),
            MiniGameAnswer(player: "p2", right: false),
            MiniGameAnswer(player: "p3", right: false),
            MiniGameAnswer(player: "p4", right: false)
        ])
        try tower.resolve(r1, catalog: catalog, dice: &dice)
        let p1Events = tower.lastEvents.filter { $0.actorID == "p1" }
        XCTAssertTrue(p1Events.contains { $0.kind == .weaponAttack })
        // If monster survived hit 1, p1 triggers extraStrike
        if tower.round == 1 && !tower.lastFloorCleared {
            XCTAssertTrue(p1Events.contains { $0.kind == .extraStrike })
        }
        // Only 1/4 right -> counterattack triggered!
        if !tower.lastFloorCleared {
            XCTAssertTrue(tower.lastCounterTriggered)
        }

        // Round 2 (★★): DPS (p4) casts offensive skill; Support (p2) does weapon attack + support skill
        try tower.spawnFloor(5, catalog: catalog, dice: &dice) // single sturdy boss so both can act before clear
        tower.heroes[1].hp = 10 // injure so support heals/shields
        let r2 = MiniGameRound(level: 2, answers: [
            MiniGameAnswer(player: "p2", right: true),
            MiniGameAnswer(player: "p4", right: true),
            MiniGameAnswer(player: "p1", right: false),
            MiniGameAnswer(player: "p3", right: false)
        ])
        try tower.resolve(r2, catalog: catalog, dice: &dice)
        let p2Events = tower.lastEvents.filter { $0.actorID == "p2" }
        XCTAssertTrue(p2Events.contains { $0.kind == .weaponAttack })
        XCTAssertTrue(p2Events.contains { $0.kind == .skillCast && ($0.skillID == "elderBloom" || $0.skillID == "barkAegis") })
        let p4Events = tower.lastEvents.filter { $0.actorID == "p4" }
        XCTAssertTrue(p4Events.contains { $0.kind == .skillCast })

        // Round 3 (★★★): p3 uses 3-pc set ultimate (starlightPulse) + revenge crit ×2 + all-right team combo +25% & +3 shield!
        try tower.spawnFloor(8, catalog: catalog, dice: &dice)
        let r3 = MiniGameRound(level: 3, answers: tower.heroes.map { MiniGameAnswer(player: $0.id, right: true) })
        try tower.resolve(r3, revenges: ["p3"], catalog: catalog, dice: &dice)
        XCTAssertTrue(tower.lastTeamCombo)
        XCTAssertTrue(tower.lastEvents.contains { $0.actorID == "p3" && $0.kind == .skillCast && $0.skillID == "starlightPulse" && $0.isRevengeCrit })
        XCTAssertTrue(tower.heroes.allSatisfy { $0.shield >= 3 || !$0.isAlive })

        // Downed hero answers right -> revives at 50% HP and attacks; full wipe retreats floor - 1
        try tower.spawnFloor(4, catalog: catalog, dice: &dice)
        tower.heroes[0].hp = 0
        try tower.resolve(MiniGameRound(level: 1, answers: [MiniGameAnswer(player: "p1", right: true), MiniGameAnswer(player: "p2", right: true), MiniGameAnswer(player: "p3", right: true), MiniGameAnswer(player: "p4", right: true)]), catalog: catalog, dice: &dice)
        XCTAssertGreaterThanOrEqual(tower.heroes[0].hp, (tower.heroes[0].maxHP + 1) / 2)
    }

    func testMilestoneDropsArePureEquipmentUniqueAndFollowDifficultyTiering() throws {
        let s = try makeSession(classes: ["adventurer", "ranger", "spellblade"], difficulty: .nightmare)
        let catalog = s.engine.catalog
        var dice = MiniGameDice(seed: 99)
        var tower = try TrialTower(state: s.engine.state, catalog: catalog, dice: &dice)

        for floor in [1, 3, 5, 7, 9, 11] {
            try tower.spawnFloor(floor, catalog: catalog, dice: &dice)
            let beforeIDs = tower.monsters.map(\.id)
            for i in tower.monsters.indices { tower.monsters[i].hp = 1; tower.monsters[i].shield = 0 }
            let round = MiniGameRound(level: 3, answers: tower.heroes.map { MiniGameAnswer(player: $0.id, right: true) })
            try tower.resolve(round, catalog: catalog, dice: &dice)
            XCTAssertTrue(tower.lastFloorCleared)
            XCTAssertEqual(tower.lastClearedFloor, floor)
            XCTAssertEqual(tower.lastClearedMonsters.map(\.id), beforeIDs)
            XCTAssertTrue(tower.lastClearedMonsters.allSatisfy { !$0.isAlive })
            XCTAssertEqual(tower.floor, floor + 1)
        }

        for hero in tower.heroes where !hero.isHost {
            XCTAssertEqual(hero.drops.count, 6, "Cleared 6 milestone floors -> 6 unique drops")
            XCTAssertEqual(Set(hero.drops.map(\.itemID)).count, 6, "No duplicates within same student run")
            for drop in hero.drops {
                let def = try catalog.item(drop.itemID)
                XCTAssertEqual(def.kind, .equipment, "Strict iron rule #3: NEVER drop consumables or revival stones")
            }
            // Floor 5, 7, 9, 11 on Nightmare must drop legendary gear!
            let highFloorDrops = hero.drops.filter { $0.sourceFloor >= 5 }
            XCTAssertTrue(highFloorDrops.allSatisfy { $0.rarity == .legendary })
        }
    }

    func testTowerProgressStoreSingleUseRedemptionAbsentPreservationAndNoMixup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tower-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TowerProgressStore(url: root.appendingPathComponent("tower-heirlooms-v1.json"))
        let catalog = try MeadowCampaignSession.catalog()

        // Non-equipment must be rejected
        XCTAssertThrowsError(try store.recordSettlement(
            className: "三二班", reachedFloor: 4, difficulty: .normal,
            picks: [("小明", "smallPotion", 3)], catalog: catalog
        ))

        // Record Class A settlement with 2 students (小明 + 小红)
        let new1 = try store.recordSettlement(
            className: "三二班", reachedFloor: 7, difficulty: .hard,
            picks: [("小明", "sunbreakerBlade", 7), ("小红", "mithrilPlate", 5)], catalog: catalog
        )
        XCTAssertTrue(new1)
        let rec = try XCTUnwrap(store.bestRecord(className: "三二班"))
        XCTAssertEqual(rec.bestFloor, 7)
        XCTAssertEqual(rec.bestDifficulty, .hard)

        // Reaching lower floor doesn't overwrite bestFloor, but DOES overwrite student's pending pick
        let new2 = try store.recordSettlement(
            className: "三二班", reachedFloor: 5, difficulty: .normal,
            picks: [("小明", "flameAxe", 5)], catalog: catalog
        )
        XCTAssertFalse(new2)
        XCTAssertEqual(try store.bestRecord(className: "三二班")?.bestFloor, 7)
        XCTAssertEqual(try store.pendingHeirloom(className: "三二班", studentName: "小明", catalog: catalog)?.itemID, "flameAxe")
        XCTAssertEqual(try store.pendingHeirloom(className: "三二班", studentName: "小红", catalog: catalog)?.itemID, "mithrilPlate")

        // Open new map with ONLY 小明 present (小红 absent today!): redeem ONLY consumes 小明, preserves 小红!
        var cfg = MeadowMapConfiguration.suggested(total: 8, seed: 55)
        let layout = try MeadowMapGenerator.generate(cfg)
        let names = ["小明", "新同学"]
        let previewed = try store.previewHeirlooms(className: "三二班", studentNames: names, catalog: catalog)
        XCTAssertEqual(Set(previewed.keys), [0])

        let session1 = try MeadowCampaignSession.new(
            layout: layout, studentClasses: ["spellblade", "ranger"], studentNames: names,
            className: "三二班", heirloomItems: previewed.mapValues(\.itemID)
        )
        XCTAssertEqual(session1.engine.state.units["p1"]?.equipment.weapon, "flameAxe")
        let p1Stats = try GameRules.attributes(session1.engine.state.units["p1"]!, catalog: catalog)
        XCTAssertEqual(session1.engine.state.units["p1"]?.health, p1Stats.maximumHealth) // includes flameAxe +4 HP

        _ = try store.redeemHeirlooms(className: "三二班", studentNames: names, catalog: catalog)
        // 小明 is strictly consumed after single use; absent 小红 stays ready for her next class!
        XCTAssertNil(try store.pendingHeirloom(className: "三二班", studentName: "小明", catalog: catalog))
        XCTAssertEqual(try store.pendingHeirloom(className: "三二班", studentName: "小红", catalog: catalog)?.itemID, "mithrilPlate")

        // Third map with 小明 no longer carries flameAxe
        let secondPreview = try store.previewHeirlooms(className: "三二班", studentNames: ["小明", "小红"], catalog: catalog)
        XCTAssertNil(secondPreview[0])
        XCTAssertEqual(secondPreview[1]?.itemID, "mithrilPlate")
    }

    func testTowerQuestionDrawPrioritizesMistakesAndPreviousMistakersDetectsRevenge() throws {
        let s = try makeSession()
        let q1 = QuizBankParser.flashcard(front: "apple", back: "苹果", distractors: ["梨"])
        let q2 = QuizBankParser.flashcard(front: "banana", back: "香蕉", distractors: ["桃"])
        let q3 = QuizBankParser.flashcard(front: "cherry", back: "樱桃", distractors: ["李"])
        try s.appendQuizBank([q1, q2, q3])

        let t0 = Date(timeIntervalSince1970: 1000)
        // p1 missed q0 at t0; q1 answered right at t0; q2 unasked
        try s.recordQuiz(actor: "p1", question: 0, picks: [nil], seconds: 2, at: t0, free: true, shared: true, skipped: true)
        try s.recordQuiz(actor: "p1", question: 1, picks: [0], seconds: 2, at: t0, free: true, shared: true)

        var g = SystemRandomNumberGenerator()
        // drawTowerQuestion strictly prefers mistaken question (index 0) before unasked (index 2)!
        for _ in 0..<8 {
            XCTAssertEqual(s.drawTowerQuestion(.random, using: &g), 0)
        }
        // Now p1 answers q0 right at t1 > t0 -> previousMistakers(before: t1) STILL detects p1 as eligible for revenge ×2!
        let t1 = Date(timeIntervalSince1970: 1020)
        try s.recordQuiz(actor: "p1", question: 0, picks: [0], seconds: 2, at: t1 + 1, free: true, shared: true, askedAt: t1)
        XCTAssertTrue(s.previousMistakers(forQuestion: 0, before: t1).contains("p1"))
    }

    func testHeirloomsFromTripsWithoutClassReachTheClassPickedOnTheNewMap() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tower-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TowerProgressStore(url: root.appendingPathComponent("tower-heirlooms-v1.json"))
        let catalog = try MeadowCampaignSession.catalog()

        // Tower played in a trip that had no class name (older trips, or names typed by hand).
        try store.recordSettlement(className: nil, reachedFloor: 3, difficulty: .normal,
                                   picks: [("Lia", "flameAxe", 3), ("Amy", "mithrilPlate", 3)], catalog: catalog)
        // New map with the class picked from the menu still finds them.
        let preview = try store.previewHeirlooms(className: "周日下", studentNames: ["Lia", "Amy", "Ewan"], catalog: catalog)
        XCTAssertEqual(preview[0]?.itemID, "flameAxe")
        XCTAssertEqual(preview[1]?.itemID, "mithrilPlate")
        XCTAssertNil(preview[2])
        // Redeeming gives exactly what was shown, and only once.
        let redeemed = try store.redeemHeirlooms(className: "周日下", studentNames: ["Lia"], catalog: catalog)
        XCTAssertEqual(redeemed[0]?.itemID, "flameAxe")
        XCTAssertNil(try store.pendingHeirloom(className: "周日下", studentName: "Lia", catalog: catalog))
        XCTAssertNil(try store.pendingHeirloom(className: nil, studentName: "Lia", catalog: catalog))

        // A newer pick for the same class replaces an old unclassed one (it must not come back after redemption).
        try store.recordSettlement(className: "周日下", reachedFloor: 5, difficulty: .normal,
                                   picks: [("Amy", "sunbreakerBlade", 5)], catalog: catalog)
        XCTAssertEqual(try store.pendingHeirloom(className: "周日下", studentName: "Amy", catalog: catalog)?.itemID, "sunbreakerBlade")
        try store.redeemHeirlooms(className: "周日下", studentNames: ["Amy"], catalog: catalog)
        XCTAssertNil(try store.pendingHeirloom(className: "周日下", studentName: "Amy", catalog: catalog))

        // Another class's student with the same name is left alone; no class picked → still found.
        try store.recordSettlement(className: "周六上", reachedFloor: 2, difficulty: .normal,
                                   picks: [("Mia", "flameAxe", 1)], catalog: catalog)
        XCTAssertNil(try store.pendingHeirloom(className: "周日下", studentName: "Mia", catalog: catalog))
        XCTAssertEqual(try store.pendingHeirloom(className: nil, studentName: "Mia", catalog: catalog)?.itemID, "flameAxe")

        // The same name twice on the new map gets the item once.
        let dup = try store.previewHeirlooms(className: "周六上", studentNames: ["Mia", "Mia"], catalog: catalog)
        XCTAssertEqual(Array(dup.keys), [0])
    }

    func testTripClassInferenceAndHeirloomKeepsDisplacedGear() throws {
        let rosters = [
            ClassRoster(name: "周日下", students: ["Lia", "Amy", "Ewan", "Celina"].map { ClassRoster.Student(name: $0, classID: "ranger") }),
            ClassRoster(name: "周六下", students: ["MiaZ", "Tong"].map { ClassRoster.Student(name: $0, classID: "ranger") })
        ]
        XCTAssertEqual(TowerProgressStore.inferClassName(studentNames: ["Lia", "Amy", "Ewan"], rosters: rosters), "周日下")
        XCTAssertNil(TowerProgressStore.inferClassName(studentNames: ["Lia", "Tong"], rosters: rosters))
        XCTAssertNil(TowerProgressStore.inferClassName(studentNames: [""], rosters: rosters))

        let catalog = try MeadowCampaignSession.catalog()
        let layout = try MeadowMapGenerator.generate(MeadowMapConfiguration.suggested(total: 8, seed: 21))
        var worn = try GameFactory.player(id: "p1", name: "P1", classID: "spellblade", teamID: "party", nodeID: 0, catalog: catalog)
        let oldWeapon = try XCTUnwrap(catalog.items.first { $0.kind == .equipment && $0.slot == .weapon && $0.id != "flameAxe" }).id
        worn.equipment[.weapon] = oldWeapon
        worn.inventory = [:]
        let session = try MeadowCampaignSession.new(
            layout: layout, studentClasses: ["spellblade", "ranger"], studentNames: ["Lia", "Amy"],
            loadouts: ["p1": worn], heirloomItems: [0: "flameAxe"]
        )
        let p1 = try XCTUnwrap(session.engine.state.units["p1"])
        XCTAssertEqual(p1.equipment.weapon, "flameAxe")
        XCTAssertEqual(p1.inventory[oldWeapon], 1)
    }

    func testTowerProgressStoreManagementSetEditReassignAndDeleteHeirlooms() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tower-manage-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TowerProgressStore(url: root.appendingPathComponent("tower-heirlooms-v1.json"))
        let catalog = try MeadowCampaignSession.catalog()

        // Seed a class record so we can confirm item management preserves records
        try store.recordSettlement(
            className: "三二班", reachedFloor: 6, difficulty: .hard,
            picks: [("小明", "flameAxe", 6)], catalog: catalog
        )

        // Create unclassed heirloom manually (floor 0) & classed heirloom for another student
        let unclassed = try store.setHeirloom(
            className: nil, studentName: "  Lia  ", itemID: "mithrilPlate", sourceFloor: 0, catalog: catalog
        )
        XCTAssertNil(unclassed.className)
        XCTAssertEqual(unclassed.studentName, "Lia")
        XCTAssertEqual(try store.pendingHeirloom(className: nil, studentName: "Lia", catalog: catalog)?.itemID, "mithrilPlate")

        // Validation rejects non-equipment and empty names without corrupting existing data
        XCTAssertThrowsError(try store.setHeirloom(className: "三二班", studentName: "小红", itemID: "smallPotion", catalog: catalog))
        XCTAssertThrowsError(try store.setHeirloom(className: "三二班", studentName: "   ", itemID: "flameAxe", catalog: catalog))

        // Reassign unclassed Lia -> classed 三二班 with new equipment & floor via replacingOldEntry
        let moved = try store.setHeirloom(
            className: "三二班", studentName: "Lia", itemID: "sunbreakerBlade", sourceFloor: 8,
            catalog: catalog, replacingOldEntry: unclassed
        )
        XCTAssertEqual(moved.className, "三二班")
        XCTAssertEqual(try store.pendingHeirloom(className: "三二班", studentName: "Lia", catalog: catalog)?.itemID, "sunbreakerBlade")
        // Verify old unclassed entry is completely removed (only 2 entries total: 小明 + Lia)
        XCTAssertEqual(try store.load().pendingHeirlooms.count, 2)

        // Rename/reassign into existing student (小明) cleanly replaces collision without leaving duplicate
        _ = try store.setHeirloom(
            className: "三二班", studentName: "小明", itemID: "astralGreatbow", sourceFloor: 9,
            catalog: catalog, replacingOldEntry: moved
        )
        let afterMove = try store.load().pendingHeirlooms
        XCTAssertEqual(afterMove.count, 1)
        XCTAssertEqual(afterMove.first?.studentName, "小明")
        XCTAssertEqual(afterMove.first?.itemID, "astralGreatbow")
        XCTAssertEqual(try store.bestRecord(className: "三二班")?.bestFloor, 6)

        // Remove single heirloom leaves class record intact
        XCTAssertTrue(try store.removeHeirloom(className: "三二班", studentName: "小明"))
        XCTAssertFalse(try store.removeHeirloom(className: "三二班", studentName: "小明"))
        XCTAssertTrue(try store.load().pendingHeirlooms.isEmpty)
        XCTAssertEqual(try store.bestRecord(className: "三二班")?.bestFloor, 6)

        // Remove class record clears only the record
        XCTAssertTrue(try store.removeClassRecord(className: "三二班"))
        XCTAssertFalse(try store.removeClassRecord(className: "三二班"))
        XCTAssertNil(try store.bestRecord(className: "三二班"))
    }
}
