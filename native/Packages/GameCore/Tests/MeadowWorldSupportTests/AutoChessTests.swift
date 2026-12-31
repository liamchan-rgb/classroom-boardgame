import CryptoKit
import Foundation
import XCTest
import ClassroomGameCore
@testable import MeadowWorldSupport

final class AutoChessTests: XCTestCase {
    private func makeCatalog() throws -> GameCatalog {
        try GameCatalog.initial()
    }

    private func makeStudents(count: Int = 6, teamCount: Int = 1) -> [AutoChessStudentSetup] {
        let classes = ["guardian", "ranger", "elementalist", "windstalker", "archmage", "paladin"]
        return (0..<count).map { idx in
            AutoChessStudentSetup(
                id: "s\(idx + 1)",
                name: "学生\(idx + 1)",
                classID: classes[idx % classes.count],
                teamIndex: teamCount <= 1 ? 0 : (idx % teamCount)
            )
        }
    }

    // 1. All 14 classes & 22 monsters mapped cleanly with zero omissions.
    func testAll14ClassesAnd22MonstersMappedToFactionsAndFormation() throws {
        let catalog = try makeCatalog()
        let mappedClasses = Set(AutoChessFaction.allCases.flatMap(\.heroClasses))
        let catalogClasses = Set(catalog.classes.map(\.id))
        XCTAssertEqual(mappedClasses.count, 14)
        XCTAssertEqual(mappedClasses, catalogClasses)

        let mappedMonsters = Set(AutoChessFaction.allCases.flatMap(\.allMinionSpecies))
        let catalogMonsters = Set(catalog.monsters.map(\.id))
        XCTAssertEqual(mappedMonsters.count, 22)
        XCTAssertEqual(mappedMonsters, catalogMonsters)

        for cls in catalogClasses {
            _ = AutoChessEngine.faction(forClass: cls)
            _ = AutoChessEngine.formationRow(forClass: cls)
        }
        for species in catalogMonsters {
            _ = AutoChessEngine.faction(forMinion: species)
            _ = AutoChessEngine.formationRow(forMinion: species)
            XCTAssertTrue((1...3).contains(AutoChessEngine.minionTier(for: species)))
        }
    }

    // 2. 260-answer stress test (T=200 & T=300): pacing, merges, synergies, unit cap, zero cap-out.
    func test260AnswerStressTestPacingMergesSynergiesAndNeverCapsOut() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 6, teamCount: 1)

        for preset in [AutoChessLessonPreset.standard2h, AutoChessLessonPreset.long2_5h] {
            let config = AutoChessConfig.preset(preset, teamCount: 1, difficulty: .normal, seed: 2026)
            var engine = try AutoChessEngine.newCampaign(config: config, students: students, catalog: catalog)

            for i in 0..<260 {
                let studentID = students[i % students.count].id
                if i % 15 == 14 {
                    try engine.ingestMiniGameRewards([.memoryPair(studentID: studentID)], catalog: catalog)
                } else if i % 7 == 0 {
                    engine.recordAnswer(studentID: studentID, kind: .quiz(stars: 2), catalog: catalog)
                } else if i % 3 == 0 {
                    engine.recordAnswer(studentID: studentID, kind: .bookHighlight, catalog: catalog)
                } else {
                    engine.recordAnswer(studentID: studentID, kind: .bookPraise, catalog: catalog)
                }
                if i == 80 || i == 160 {
                    engine.beginBattle(catalog: catalog)
                    for _ in 0..<60 {
                        let res = engine.stepBattle(dt: 1.0, catalog: catalog)
                        if !res.waitingForQuizLanes.isEmpty {
                            let quizAnswers = students.map { ($0.id, true) }
                            _ = try engine.resolveShieldQuiz(laneIndex: 0, answers: quizAnswers, stars: 2, catalog: catalog)
                        }
                        if engine.state.activeBattle?.finished == true { break }
                    }
                }
            }

            let heroes = engine.state.heroes
            XCTAssertEqual(heroes.count, 6)
            for hero in heroes {
                XCTAssertGreaterThanOrEqual(hero.star, 4, "Preset \(preset) should push heroes to 4★–5★")
                XCTAssertLessThanOrEqual(hero.minions.count, 3, "Logical minion slot cap must never exceed 3")
                XCTAssertLessThanOrEqual(engine.visibleMinions(for: hero).count, 3)
            }

            let totalResonance = heroes.reduce(0) { $0 + $1.resonance }
            if preset == .standard2h {
                XCTAssertGreaterThan(totalResonance, 0, "5★ overflow must convert into resonance")
            }

            let highStarMinions = heroes.flatMap(\.minions).filter { $0.star >= 2 }
            XCTAssertGreaterThanOrEqual(highStarMinions.count, 4, "Should reliably merge multiple 2★/3★ minions")

            let highSynergies = engine.activeSynergies(forTeam: 0).filter { $0.tier >= .silver }
            XCTAssertGreaterThanOrEqual(highSynergies.count, 2, "Should light up at least 2 silver+ synergies")

            // Verify answer #261 still produces concrete score/growth/forge progress.
            let targetID = students[0].id
            let beforeScore = engine.state.heroes[0].personalScore
            let beforeXP = engine.state.heroes[0].xp
            let beforeForge = engine.state.heroes[0].forgeLevels.values.reduce(0, +)
            engine.recordAnswer(studentID: targetID, kind: .bookHighlight, catalog: catalog)
            let afterHero = engine.state.heroes[0]
            XCTAssertGreaterThan(afterHero.personalScore, beforeScore)
            XCTAssertTrue(afterHero.xp > beforeXP || afterHero.forgeLevels.values.reduce(0, +) >= beforeForge)
        }

        // Also check 3-team visual cap <= 2 minions per hero.
        let teamStudents = makeStudents(count: 6, teamCount: 3)
        var teamEngine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 3, seed: 99),
            students: teamStudents,
            catalog: catalog
        )
        for _ in 0..<4 {
            teamEngine.grantMinion(to: "s1", species: "slime", star: 1)
            teamEngine.grantMinion(to: "s1", species: "wolf", star: 1)
            teamEngine.grantMinion(to: "s1", species: "goblinArcher", star: 1)
        }
        XCTAssertLessThanOrEqual(teamEngine.visibleMinions(for: teamEngine.state.heroes[0]).count, 2)
    }

    // 3. Cascading 3-to-1 merge & full-slot overflow conversion.
    func testAutoThreeToOneCascadeMergeAndOverflowConversion() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 2)
        var engine = try AutoChessEngine.newCampaign(config: AutoChessConfig(), students: students, catalog: catalog)

        // Build 2x 2★ wolves + 2x 1★ wolves -> adding 1 more 1★ wolf cascades 1★->2★->3★!
        engine.grantMinion(to: "s1", species: "wolf", star: 2)
        engine.grantMinion(to: "s1", species: "wolf", star: 2)
        engine.grantMinion(to: "s1", species: "wolf", star: 1)
        // Slot now has [2★ wolf, 2★ wolf, 1★ wolf] -> wait: 4th minion needs a merge!
        // First, let's test explicit 3x 1★ -> 2★, then 3x 2★ -> 3★ cascade cleanly inside 3 slots:
        var cascadeEngine = try AutoChessEngine.newCampaign(config: AutoChessConfig(), students: students, catalog: catalog)
        cascadeEngine.grantMinion(to: "s1", species: "wolf", star: 1)
        cascadeEngine.grantMinion(to: "s1", species: "wolf", star: 1)
        cascadeEngine.grantMinion(to: "s1", species: "wolf", star: 1)
        XCTAssertEqual(cascadeEngine.state.heroes[0].minions.count, 1)
        XCTAssertEqual(cascadeEngine.state.heroes[0].minions[0].star, 2)

        // Add two more 2★ wolves -> wait: first add 2x 1★ wolves alongside 2x 2★ wolves?
        // Actually put [2★ wolf, 2★ wolf], then 2x 1★ wolf? Wait: 2★+2★+1★ occupies 3 slots, then 2x 1★ merges when 3rd 1★ arrives!
        cascadeEngine.grantMinion(to: "s1", species: "wolf", star: 2) // [2★, 2★]
        XCTAssertEqual(cascadeEngine.state.heroes[0].minions.count, 2)
        // Now put 1x 1★ wolf -> 3 slots full: [2★, 2★, 1★]
        cascadeEngine.grantMinion(to: "s1", species: "wolf", star: 1)
        XCTAssertEqual(cascadeEngine.state.heroes[0].minions.count, 3)
        // Drop a 2★ wolf directly? No, wait: grant another 1★ wolf won't merge 2x 1★ yet; let's test direct 2★ merge:
        var cascade2 = try AutoChessEngine.newCampaign(config: AutoChessConfig(), students: students, catalog: catalog)
        cascade2.grantMinion(to: "s1", species: "wolf", star: 2)
        cascade2.grantMinion(to: "s1", species: "wolf", star: 2)
        cascade2.grantMinion(to: "s1", species: "wolf", star: 1)
        cascade2.grantMinion(to: "s1", species: "wolf", star: 2) // 3rd 2★ merges even with 3 slots full!
        XCTAssertEqual(cascade2.state.heroes[0].minions.count, 2) // [1★ wolf, 3★ wolf]
        XCTAssertTrue(cascade2.state.heroes[0].minions.contains { $0.species == "wolf" && $0.star == 3 })

        // Overflow same-faction enhance vs different-faction weapon forge + synergy charge.
        var fullEngine = try AutoChessEngine.newCampaign(config: AutoChessConfig(), students: students, catalog: catalog)
        fullEngine.grantMinion(to: "s1", species: "slime", star: 1)          // beast
        fullEngine.grantMinion(to: "s1", species: "wolf", star: 1)           // beast
        fullEngine.grantMinion(to: "s1", species: "stoneGuardian", star: 1)  // bastion
        // Drop a different beast (acornBandit) -> enhances lowest beast minion!
        fullEngine.grantMinion(to: "s1", species: "acornBandit", star: 1)
        XCTAssertEqual(fullEngine.state.heroes[0].minions.count, 3)
        XCTAssertEqual(fullEngine.state.heroes[0].minions.map(\.enhanceLevel).reduce(0, +), 1)

        // Drop flame minion (emberLizard, no flame slot) -> overflow weapon forge +1 & synergy charge +1!
        fullEngine.grantMinion(to: "s1", species: "emberLizard", star: 1)
        XCTAssertEqual(fullEngine.state.heroes[0].minions.count, 3)
        XCTAssertEqual(fullEngine.state.heroes[0].forgeLevels[.weapon], 1)
        XCTAssertEqual(fullEngine.state.teamSynergyCharges[0], 1)
    }

    // 4. Smart gravity draft favors existing pairs and top factions significantly over random.
    func testSmartGravityDraftFavorsPairsAndTopFactions() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 2)
        var pairHits = 0
        let trials = 200

        for seed in 1...trials {
            var engine = try AutoChessEngine.newCampaign(
                config: AutoChessConfig(seed: UInt64(seed)),
                students: students,
                catalog: catalog
            )
            // Seed 2x 1★ wolves so "wolf" is waiting to merge!
            engine.grantMinion(to: "s1", species: "wolf", star: 1)
            engine.grantMinion(to: "s1", species: "wolf", star: 1)
            let picked = engine.draftMinionSpecies(for: "s1")
            if picked == "wolf" { pairHits += 1 }
        }
        // Pure random among 22 species would be ~9/200 (~4.5%). Gravity should easily yield >80/200 (>40%).
        XCTAssertGreaterThan(pairHits, 80, "Smart pair gravity hits: \(pairHits)/\(trials)")
    }

    // 5. Auto-equip, infinite forging, astral priority, and 2/3-piece set activation.
    func testAutoEquipInfiniteForgingAndSetActivation() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 1)
        var engine = try AutoChessEngine.newCampaign(config: AutoChessConfig(), students: students, catalog: catalog)

        try engine.equipOrForge(studentID: "s1", itemID: "trainingSword", catalog: catalog)
        XCTAssertEqual(engine.state.heroes[0].equipped[.weapon], "trainingSword")
        XCTAssertEqual(engine.state.heroes[0].forgeLevels[.weapon, default: 0], 0)

        // Upgrade to epic starlightBlade -> replaces trainingSword and melts old weapon into +1!
        try engine.equipOrForge(studentID: "s1", itemID: "starlightBlade", catalog: catalog)
        XCTAssertEqual(engine.state.heroes[0].equipped[.weapon], "starlightBlade")
        XCTAssertEqual(engine.state.heroes[0].forgeLevels[.weapon], 1)

        // Lower common weapon arrives -> melts directly into +2!
        try engine.equipOrForge(studentID: "s1", itemID: "oakSlingshot", catalog: catalog)
        XCTAssertEqual(engine.state.heroes[0].equipped[.weapon], "starlightBlade")
        XCTAssertEqual(engine.state.heroes[0].forgeLevels[.weapon], 2)

        // Complete 2-piece and 3-piece Starlight set.
        try engine.equipOrForge(studentID: "s1", itemID: "starlightArmor", catalog: catalog)
        try engine.equipOrForge(studentID: "s1", itemID: "starlightCharm", catalog: catalog)
        let sets = AutoChessEngine.activeSets(for: engine.state.heroes[0], catalog: catalog)
        XCTAssertEqual(sets.first?.set.id, "starlight")
        XCTAssertEqual(sets.first?.count, 3)

        // Astral tier-5 gear beats legendary/epic gear.
        try engine.equipOrForge(studentID: "s1", itemID: "astralCodex", catalog: catalog)
        XCTAssertEqual(engine.state.heroes[0].equipped[.weapon], "astralCodex")
        XCTAssertEqual(engine.state.heroes[0].forgeLevels[.weapon], 3)
    }

    // 6. Team modes (2 teams 3+2 & 3 teams 2+2+1) and small-team compensation ratio.
    func testTeamModesAndSmallTeamCompensationRatio() throws {
        let catalog = try makeCatalog()
        let asymmetric3Teams: [AutoChessStudentSetup] = [
            AutoChessStudentSetup(id: "a1", name: "A1", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "a2", name: "A2", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "b1", name: "B1", classID: "paladin", teamIndex: 1),
            AutoChessStudentSetup(id: "b2", name: "B2", classID: "bard", teamIndex: 1),
            AutoChessStudentSetup(id: "c1", name: "C1", classID: "archmage", teamIndex: 2)
        ]
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 3, seed: 7),
            students: asymmetric3Teams,
            catalog: catalog
        )
        XCTAssertEqual(engine.teamCompensationRatio(for: 0), 1.0, accuracy: 1e-6)
        XCTAssertEqual(engine.teamCompensationRatio(for: 1), 1.0, accuracy: 1e-6)
        XCTAssertEqual(engine.teamCompensationRatio(for: 2), 2.0, accuracy: 1e-6)

        // One answer each for a1 (team 0, size 2) and c1 (team 2, size 1).
        engine.recordAnswer(studentID: "a1", kind: .bookHighlight, catalog: catalog)
        engine.recordAnswer(studentID: "c1", kind: .bookHighlight, catalog: catalog)

        let heroA1 = engine.state.heroes.first { $0.id == "a1" }!
        let heroC1 = engine.state.heroes.first { $0.id == "c1" }!
        // Personal scores are identical (fair personal MVP), while XP & team score get 2x compensation!
        XCTAssertEqual(heroA1.personalScore, 2)
        XCTAssertEqual(heroC1.personalScore, 2)
        XCTAssertEqual(heroA1.xp, 2)
        XCTAssertEqual(heroC1.xp, 4)
        XCTAssertEqual(engine.teamScore(for: 0), 2)
        XCTAssertEqual(engine.teamScore(for: 2), 4)
    }

    // 7. Boss shield cannot be idled; quiz failure rebounds & sets rageMark; right answer triggers 200% revenge revive.
    func testBossShieldCannotBeIdledAndQuizDeterminesOutcomeWithRevengeRevive() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 6)
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 1, seed: 11, shieldQuizTargetScore: 6),
            students: students,
            catalog: catalog
        )

        // Super-charge every student to 5★ + Astral gear + 3 batteries!
        for s in students {
            for _ in 0..<20 {
                engine.recordAnswer(studentID: s.id, kind: .quiz(stars: 3), catalog: catalog)
            }
            try engine.equipOrForge(studentID: s.id, itemID: "astralCodex", catalog: catalog)
            try engine.equipOrForge(studentID: s.id, itemID: "astralArmor", catalog: catalog)
            try engine.equipOrForge(studentID: s.id, itemID: "astralCharm", catalog: catalog)
        }

        engine.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)

        // Idle step for 40 simulated seconds -> mobs cleared, hits 70% Boss shield lock, CANNOT break without quiz!
        var lastStep = AutoChessBattleStepResult()
        for _ in 0..<40 {
            lastStep = engine.stepBattle(dt: 1.0, catalog: catalog)
        }
        let laneBeforeQuiz = engine.state.activeBattle!.lanes[0]
        XCTAssertTrue(laneBeforeQuiz.shieldActive, "Even maxed 5★ heroes cannot bypass Boss shield lock by idling")
        XCTAssertFalse(laneBeforeQuiz.completed)
        XCTAssertEqual(lastStep.waitingForQuizLanes, [0])

        let bossHPAtLock = laneBeforeQuiz.bossHP

        // Fail the shield quiz -> Boss rebounds, heals 8%, knocks down a hero with rageMark!
        let failOutcome = try engine.resolveShieldQuiz(
            laneIndex: 0,
            answers: [("s1", false), ("s2", false)],
            stars: 2,
            catalog: catalog
        )
        XCTAssertTrue(failOutcome.rebound)
        XCTAssertFalse(failOutcome.shieldBroken)
        XCTAssertEqual(failOutcome.stunnedStudentIDs, ["s1"])
        let laneAfterFail = engine.state.activeBattle!.lanes[0]
        XCTAssertTrue(laneAfterFail.shieldActive)
        XCTAssertGreaterThan(laneAfterFail.bossHP, bossHPAtLock)
        XCTAssertEqual(laneAfterFail.heroVitals["s1"]?.alive, false)
        XCTAssertEqual(laneAfterFail.heroVitals["s1"]?.rageMark, true)

        // Next quiz: knocked-down s1 answers right -> full-HP revenge revive + 200% burst + batteries consumed!
        let passOutcome = try engine.resolveShieldQuiz(
            laneIndex: 0,
            answers: [("s1", true), ("s2", true)],
            stars: 3,
            catalog: catalog
        )
        XCTAssertTrue(passOutcome.shieldBroken)
        XCTAssertEqual(passOutcome.revivedStudentIDs, ["s1", "s2"])
        XCTAssertGreaterThan(passOutcome.batteriesConsumed, 0)
        XCTAssertGreaterThan(passOutcome.totalBurstDamage, 0)
        let laneAfterPass = engine.state.activeBattle!.lanes[0]
        XCTAssertFalse(laneAfterPass.shieldActive)
        XCTAssertEqual(laneAfterPass.heroVitals["s1"]?.alive, true)
        XCTAssertEqual(laneAfterPass.heroVitals["s1"]?.hp, laneAfterPass.heroVitals["s1"]?.maxHP)
        XCTAssertEqual(laneAfterPass.heroVitals["s1"]?.rageMark, false)
    }

    // 8. All 5 mini-games + brawl ingest cleanly and prep queue sorts drop -> evolve -> gearAndSynergy.
    func testMiniGameRewardsAndPrepQueueOrdering() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 4)
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 1, seed: 55),
            students: students,
            catalog: catalog
        )

        try engine.ingestMiniGameRewards([
            .memoryPair(studentID: "s1"),
            .raceStep(studentID: "s2", hitGift: true, finished: true),
            .arenaWin(studentID: "s3", streak: 3),
            .bossOrCampAnswer(studentID: "s4", stars: 3),
            .bossOrCampClear(studentIDs: ["s1", "s2", "s3", "s4"], winnerIDs: ["s1"]),
            .brawlPlacement(ranking: ["s1", "s2", "s3", "s4"])
        ], catalog: catalog)

        for hero in engine.state.heroes {
            XCTAssertGreaterThan(hero.personalScore, 0)
        }
        XCTAssertFalse(engine.state.heroes[0].equipped.isEmpty)
        XCTAssertGreaterThanOrEqual(engine.state.heroes[1].minions.first?.star ?? 0, 2)

        let queue = engine.consumePrepQueue()
        XCTAssertFalse(queue.isEmpty)
        for i in 1..<queue.count {
            XCTAssertLessThanOrEqual(queue[i - 1].phase, queue[i].phase)
        }
        XCTAssertTrue(engine.consumePrepQueue().isEmpty)
    }

    // 9. Four-tier wheel auto-applies all reward kinds deterministically.
    func testFourTierWheelAutoAppliesAllRewards() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 2)

        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        let fixedID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        var a = try AutoChessEngine.newCampaign(config: AutoChessConfig(seed: 123), students: students, catalog: catalog, now: fixedNow)
        var b = try AutoChessEngine.newCampaign(config: AutoChessConfig(seed: 123), students: students, catalog: catalog, now: fixedNow)
        a = AutoChessEngine(state: { var s = a.state; s.id = fixedID; return s }())
        b = AutoChessEngine(state: { var s = b.state; s.id = fixedID; return s }())

        for tier in AutoChessWheelTier.allCases {
            for _ in 0..<5 {
                let r1 = try a.spinWheel(for: "s1", tier: tier, catalog: catalog, now: fixedNow)
                let r2 = try b.spinWheel(for: "s1", tier: tier, catalog: catalog, now: fixedNow)
                XCTAssertEqual(r1, r2)
            }
        }
        XCTAssertEqual(a, b)

        // Explicitly apply every reward variant.
        try a.applyWheelReward(.score(10), to: "s2", catalog: catalog)
        try a.applyWheelReward(.minion(species: "ruinDragon", star: 3), to: "s2", catalog: catalog)
        try a.applyWheelReward(.weaponForge(2), to: "s2", catalog: catalog)
        try a.applyWheelReward(.batteries(2), to: "s2", catalog: catalog)
        try a.applyWheelReward(.equipment(itemID: "astralArmor"), to: "s2", catalog: catalog)
        try a.applyWheelReward(.heroStarBoost, to: "s2", catalog: catalog)
        try a.applyWheelReward(.teamBlessing(.prismaticAwakenNextBattle), to: "s2", catalog: catalog)

        let s2 = a.state.heroes.first { $0.id == "s2" }!
        XCTAssertGreaterThanOrEqual(s2.personalScore, 10)
        XCTAssertTrue(s2.minions.contains { $0.species == "ruinDragon" && $0.star == 3 })
        XCTAssertEqual(s2.forgeLevels[.weapon], 2)
        XCTAssertEqual(s2.batteries, 2)
        XCTAssertEqual(s2.equipped[.armor], "astralArmor")
        XCTAssertGreaterThanOrEqual(s2.star, 2)
        XCTAssertTrue(a.state.teamBlessings[0, default: []].contains(.prismaticAwakenNextBattle))
    }

    // 10. Mid-battle state persistence (book round-trip) & legacy save SHA-256 isolation.
    func testBattleStateMidFightPersistenceAndSaveIsolationSHA256() throws {
        let catalog = try makeCatalog()
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("autochess-isolation-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

        // Simulate an existing MeadowCampaignSave file in the parent directory.
        let legacyFile = tempRoot.appendingPathComponent("campaign-slot-1.json")
        let legacyBytes = Data("{\"version\":1,\"legacy\":\"meadow-save-untouched\"}".utf8)
        try legacyBytes.write(to: legacyFile)
        let beforeHash = SHA256.hash(data: try Data(contentsOf: legacyFile))

        let store = AutoChessSaveStore(directory: tempRoot.appendingPathComponent("auto-chess", isDirectory: true))
        let students = makeStudents(count: 5, teamCount: 2)
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 2, totalStages: 6, seed: 88, className: "周五绘本A班"),
            students: students,
            catalog: catalog
        )
        for s in students {
            engine.recordAnswer(studentID: s.id, kind: .bookHighlight, catalog: catalog)
        }
        engine.beginBattle(stage: 6, kind: .finalBoss, catalog: catalog)
        for _ in 0..<45 {
            let step = engine.stepBattle(dt: 1.0, catalog: catalog)
            if !step.waitingForQuizLanes.isEmpty { break }
        }
        // Fail once so rageMark is active, then save mid-battle (simulating switching back to picture book).
        _ = try engine.resolveShieldQuiz(laneIndex: 0, answers: [("s1", false)], stars: 2, catalog: catalog)

        try store.save(engine.state)
        let loaded = try store.load(id: engine.state.id)
        XCTAssertEqual(loaded, engine.state)
        XCTAssertNotNil(loaded.activeBattle)
        XCTAssertEqual(loaded.activeBattle?.kind, .finalBoss)
        XCTAssertEqual(loaded.activeBattle?.lanes[0].shieldActive, true)
        XCTAssertEqual(loaded.activeBattle?.lanes[0].heroVitals["s1"]?.rageMark, true)

        let summaries = try store.list()
        XCTAssertEqual(summaries.count, 1)
        XCTAssertEqual(summaries[0].className, "周五绘本A班")
        XCTAssertEqual(try store.latest()?.id, engine.state.id)

        // Also check damageShare sums to 1.0 in multi-team final boss.
        let share = engine.damageShare(in: 0)
        XCTAssertEqual(share.values.reduce(0, +), 1.0, accuracy: 1e-6)

        // Verify legacy file SHA-256 is 100% unchanged!
        let afterHash = SHA256.hash(data: try Data(contentsOf: legacyFile))
        XCTAssertEqual(beforeHash, afterHash)
    }

    // 11. mapTheme backward-compatible default (.meadow) and .skyIsland round-trip.
    func testMapThemeDefaultsToMeadowAndRoundTripsSkyIsland() throws {
        let catalog = try makeCatalog()
        let students = makeStudents(count: 2)

        // Legacy config without mapTheme resolves to .meadow
        let legacyConfig = AutoChessConfig.preset(.standard2h)
        XCTAssertNil(legacyConfig.mapTheme)
        XCTAssertEqual(legacyConfig.resolvedMapTheme, .meadow)

        // Simulate JSON missing `mapTheme` key
        let jsonData = try JSONEncoder().encode(legacyConfig)
        var rawDict = try XCTUnwrap(JSONSerialization.jsonObject(with: jsonData) as? [String: Any])
        rawDict.removeValue(forKey: "mapTheme")
        let strippedData = try JSONSerialization.data(withJSONObject: rawDict)
        let decodedLegacy = try JSONDecoder().decode(AutoChessConfig.self, from: strippedData)
        XCTAssertNil(decodedLegacy.mapTheme)
        XCTAssertEqual(decodedLegacy.resolvedMapTheme, .meadow)

        // Sky Island round-trip through AutoChessSaveStore
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("autochess-theme-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let store = AutoChessSaveStore(directory: tempRoot)

        let skyConfig = AutoChessConfig.preset(.standard2h, teamCount: 2, mapTheme: .skyIsland)
        let engine = try AutoChessEngine.newCampaign(config: skyConfig, students: students, catalog: catalog)
        try store.save(engine.state)
        let loaded = try store.load(id: engine.state.id)
        XCTAssertEqual(loaded.config.mapTheme, .skyIsland)
        XCTAssertEqual(loaded.config.resolvedMapTheme, .skyIsland)
    }

    // 12. Battle countdown timer pauses on shield lock, grants speed-clear time bonus, and triggers cross-team interference.
    func testBattleTimerBonusPausesOnQuizAndTriggersCrossTeamInterference() throws {
        let catalog = try makeCatalog()
        let students: [AutoChessStudentSetup] = [
            AutoChessStudentSetup(id: "r1", name: "红一", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "r2", name: "红二", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "b1", name: "蓝一", classID: "paladin", teamIndex: 1),
            AutoChessStudentSetup(id: "b2", name: "蓝二", classID: "archmage", teamIndex: 1)
        ]
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 2, seed: 42),
            students: students,
            catalog: catalog
        )
        // Boost Red team significantly more than Blue so Red clears mobs first and triggers cross-team interference!
        for _ in 0..<12 {
            engine.recordAnswer(studentID: "r1", kind: .bookHighlight, catalog: catalog)
            engine.recordAnswer(studentID: "r2", kind: .bookHighlight, catalog: catalog)
        }
        for _ in 0..<2 {
            engine.recordAnswer(studentID: "b1", kind: .bookPraise, catalog: catalog)
        }

        let startBattle = engine.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)
        XCTAssertEqual(startBattle.timeLimit, 60)
        XCTAssertEqual(startBattle.timeRemaining, 60)

        var sawInterference = false
        for _ in 0..<40 {
            let step = engine.stepBattle(dt: 1.0, catalog: catalog)
            if step.interTeamBanner != nil { sawInterference = true }
            if !step.waitingForQuizLanes.isEmpty { break }
        }
        XCTAssertTrue(sawInterference, "Leading team should trigger first-mob-clear cross-team interference")
        XCTAssertEqual(engine.state.activeBattle?.firstMobClearTeam, 0)

        // While Red's shield is active, stepping should freeze timeRemaining!
        let remainingBeforeLock = engine.state.activeBattle!.timeRemaining
        _ = engine.stepBattle(dt: 5.0, catalog: catalog)
        XCTAssertEqual(engine.state.activeBattle!.timeRemaining, remainingBeforeLock, accuracy: 0.001)

        // Resolve shields and finish battle -> verify speed grade & remaining-time bonus points awarded!
        let scoreBefore = engine.teamScore(for: 0)
        for _ in 0..<90 {
            guard let b = engine.state.activeBattle, !b.finished else { break }
            if let qLane = b.lanes.first(where: \.shieldActive) {
                let ids = qLane.laneIndex == 0 ? ["r1", "r2"] : ["b1", "b2"]
                _ = try engine.resolveShieldQuiz(
                    laneIndex: qLane.laneIndex,
                    answers: ids.map { ($0, true) },
                    stars: 2,
                    catalog: catalog
                )
            } else {
                _ = engine.stepBattle(dt: 1.0, catalog: catalog)
            }
        }
        let finishedBattle = try XCTUnwrap(engine.state.activeBattle)
        XCTAssertTrue(finishedBattle.finished)
        XCTAssertNotNil(finishedBattle.clearGrade)
        XCTAssertEqual(finishedBattle.firstShieldBreakTeam, 0)
        XCTAssertGreaterThan(finishedBattle.timeBonusPoints[0] ?? 0, 0)
        XCTAssertGreaterThan(engine.teamScore(for: 0), scoreBefore)
    }

    // 13. Catalog-aligned melee classification & role-based combat stat profiles across all 14 classes and 22 monsters.
    func testMeleeClassificationMatchesCatalogAndRoleStatsDifferentiateRows() throws {
        let catalog = try makeCatalog()
        for monster in catalog.monsters {
            let expectedMelee = monster.attack.range == 0
            XCTAssertEqual(
                AutoChessEngine.isMelee(minionSpecies: monster.id),
                expectedMelee,
                "Monster \(monster.id) (range=\(monster.attack.range)) melee flag mismatch"
            )
            let row = AutoChessEngine.formationRow(forMinion: monster.id)
            if row == .front {
                XCTAssertTrue(expectedMelee, "Frontline minion \(monster.id) must be melee")
            }
            if row == .back {
                XCTAssertFalse(expectedMelee, "Backline minion \(monster.id) must be ranged")
            }
        }
        // Spellblade starts in mid row as a fast melee skirmisher; thornTreant & mushroomKing are frontline melee.
        XCTAssertEqual(AutoChessEngine.formationRow(forClass: "spellblade"), .mid)
        XCTAssertTrue(AutoChessEngine.isMelee(classID: "spellblade"))
        XCTAssertEqual(AutoChessEngine.formationRow(forMinion: "thornTreant"), .front)
        XCTAssertEqual(AutoChessEngine.formationRow(forMinion: "mushroomKing"), .front)

        let engine = try AutoChessEngine.newCampaign(
            config: AutoChessConfig(seed: 77),
            students: [
                AutoChessStudentSetup(id: "tank", name: "卫士", classID: "guardian"),
                AutoChessStudentSetup(id: "blade", name: "魔剑", classID: "spellblade"),
                AutoChessStudentSetup(id: "mage", name: "法师", classID: "archmage")
            ],
            catalog: catalog
        )
        let tankStats = engine.heroCombatStats(for: engine.state.heroes[0], catalog: catalog)
        let bladeStats = engine.heroCombatStats(for: engine.state.heroes[1], catalog: catalog)
        let mageStats = engine.heroCombatStats(for: engine.state.heroes[2], catalog: catalog)

        XCTAssertLessThan(tankStats.attackRange, 0.15)
        XCTAssertGreaterThan(mageStats.attackRange, 0.70)
        XCTAssertGreaterThan(tankStats.armorMitigation, mageStats.armorMitigation)
        XCTAssertGreaterThan(tankStats.engagedAttackMultiplier, 1.15)
        XCTAssertGreaterThan(bladeStats.moveSpeed, tankStats.moveSpeed)
        XCTAssertGreaterThan(tankStats.shieldBreakPower, mageStats.shieldBreakPower)
    }

    // 14. Melee attackers deal 0 damage while traveling out of range, visibly advance, trigger Charge Strike on contact, and re-advance on Boss entry.
    func testMeleeMustAdvanceBeforeDealingDamageAndTriggersChargeStrike() throws {
        let catalog = try makeCatalog()
        var engine = try AutoChessEngine.newCampaign(
            config: AutoChessConfig(seed: 19),
            students: [AutoChessStudentSetup(id: "m1", name: "近战一", classID: "guardian")],
            catalog: catalog
        )
        let initial = engine.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)
        let startHP = initial.lanes[0].mobHP
        let startPos = try XCTUnwrap(initial.lanes[0].unitPositions["m1"])
        XCTAssertEqual(startPos.motion, .advancing)
        XCTAssertFalse(startPos.engaged)
        XCTAssertEqual(startPos.depthX, AutoChessFormationRow.front.deployDepth, accuracy: 0.001)

        // Small step: melee is still sprinting across the field and MUST deal zero phantom damage!
        let earlyStep = engine.stepBattle(dt: 0.30, catalog: catalog)
        let earlyLane = engine.state.activeBattle!.lanes[0]
        let earlyPos = try XCTUnwrap(earlyLane.unitPositions["m1"])
        XCTAssertEqual(earlyPos.motion, .advancing)
        XCTAssertFalse(earlyPos.engaged)
        XCTAssertGreaterThan(earlyPos.depthX, startPos.depthX)
        XCTAssertEqual(earlyLane.mobHP, startHP, "Melee unit must not deal damage before closing into reach")
        XCTAssertTrue(earlyStep.chargeEvents.isEmpty)

        // Continue stepping until melee closes into contact and lands its opening Charge Strike!
        var totalCharges = 0
        for _ in 0..<25 {
            let res = engine.stepBattle(dt: 0.20, catalog: catalog)
            totalCharges += res.chargeEvents.count
            if engine.state.activeBattle!.lanes[0].unitPositions["m1"]?.engaged == true { break }
        }
        let contactLane = engine.state.activeBattle!.lanes[0]
        let contactPos = try XCTUnwrap(contactLane.unitPositions["m1"])
        XCTAssertTrue(contactPos.engaged)
        XCTAssertEqual(contactPos.motion, .engaged)
        XCTAssertTrue(contactLane.frontlineHolding)
        XCTAssertGreaterThanOrEqual(totalCharges, 1, "Closing melee run-up should trigger a first-hit Charge Strike")
        XCTAssertLessThan(contactLane.mobHP, startHP)
        XCTAssertLessThanOrEqual(contactLane.enemyFrontX - contactPos.depthX, contactPos.attackRange + 0.03)
    }

    // 15. Frontline pins enemy advance & shields backline (+12% vs exposed -25% penalty) and takes aggro/rebound first.
    func testFrontlinePinsEnemiesProtectsBacklineAndAbsorbsAggroAndRebound() throws {
        let catalog = try makeCatalog()
        // Balanced squad: backline has alphabetically earlier ID ("a_mage") than frontline ("z_tank").
        var balanced = try AutoChessEngine.newCampaign(
            config: AutoChessConfig(seed: 31),
            students: [
                AutoChessStudentSetup(id: "a_mage", name: "后排法", classID: "archmage"),
                AutoChessStudentSetup(id: "z_tank", name: "前排盾", classID: "guardian")
            ],
            catalog: catalog
        )
        balanced.grantMinion(to: "a_mage", species: "stoneGuardian", star: 2)
        balanced.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)

        // Unscreened squad: pure backline with zero melee blockers.
        var exposed = try AutoChessEngine.newCampaign(
            config: AutoChessConfig(seed: 31),
            students: [
                AutoChessStudentSetup(id: "a_mage", name: "后排法", classID: "archmage"),
                AutoChessStudentSetup(id: "b_ranger", name: "后排弓", classID: "ranger")
            ],
            catalog: catalog
        )
        exposed.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)

        // Even though a_mage owns stoneGuardian, the tank minion MUST deploy into the front row.
        let tankMinionID = try XCTUnwrap(balanced.state.heroes[0].minions.first?.id)
        let tankMinionStart = try XCTUnwrap(balanced.state.activeBattle?.lanes[0].unitPositions[tankMinionID.uuidString])
        XCTAssertEqual(tankMinionStart.row, .front)
        XCTAssertTrue(tankMinionStart.isMelee)

        for _ in 0..<22 {
            _ = balanced.stepBattle(dt: 0.25, catalog: catalog)
            _ = exposed.stepBattle(dt: 0.25, catalog: catalog)
        }
        let balLane = balanced.state.activeBattle!.lanes[0]
        let expLane = exposed.state.activeBattle!.lanes[0]

        XCTAssertTrue(balLane.frontlineHolding)
        XCTAssertEqual(balLane.unitPositions["a_mage"]?.motion, .holding)
        XCTAssertEqual(balLane.heroVitals["a_mage"]?.hp, balLane.heroVitals["a_mage"]?.maxHP, "Protected backline should take zero hits while frontline holds")

        XCTAssertFalse(expLane.frontlineHolding)
        XCTAssertEqual(expLane.unitPositions["a_mage"]?.motion, .exposed)
        XCTAssertLessThan(expLane.enemyFrontX, balLane.enemyFrontX, "Unblocked enemies should push much deeper toward an exposed backline")

        // Force a Boss shield rebound on the balanced squad -> frontline z_tank absorbs knockdown before alphabetical a_mage!
        var st = balanced.state
        st.activeBattle?.lanes[0].mobHP = 0
        st.activeBattle?.lanes[0].shieldActive = true
        st.activeBattle?.lanes[0].shieldHP = 40
        st.activeBattle?.lanes[0].shieldMaxHP = 40
        balanced = AutoChessEngine(state: st)
        let rebound = try balanced.resolveShieldQuiz(laneIndex: 0, answers: [("a_mage", false)], stars: 2, catalog: catalog)
        XCTAssertTrue(rebound.rebound)
        XCTAssertEqual(rebound.stunnedStudentIDs, ["z_tank"])

        // Backward-compatible decoding of legacy lane JSON missing spatial combat keys.
        let encoded = try JSONEncoder().encode(balLane)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["enemyFrontX", "frontlineHolding", "unitPositions", "minionMaxHP", "forestRegenAccumulator", "pendingLaneDamage", "pendingRetaliationDamage"] {
            json.removeValue(forKey: key)
        }
        let stripped = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(AutoChessLaneBattle.self, from: stripped)
        XCTAssertTrue(decoded.unitPositions.isEmpty)
        XCTAssertFalse(decoded.frontlineHolding)
    }

    // 16. Protected backline out-damages exposed backline (+12% vs -25%), and Boss arrival forces melee to re-advance.
    func testProtectedVsExposedDPSAndMeleeReAdvancesOnBossEntry() throws {
        let catalog = try makeCatalog()
        // Same hero ("archmage") at identical HP/gear, comparing damage dealt in 3s while holding vs exposed.
        var prot = try AutoChessEngine.newCampaign(
            config: AutoChessConfig(seed: 51),
            students: [AutoChessStudentSetup(id: "m", name: "法师", classID: "archmage")],
            catalog: catalog
        )
        var unprot = prot
        prot.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)
        unprot.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)

        // Pin prot's enemy line with frontlineHolding simulated via an engaged dummy guardian minion on team 1? Better: compare DPS with a real engaged tank on team 1 in same lane, or give prot a stationary team-1 blocker vs none:
        var pState = prot.state
        var uState = unprot.state
        pState.activeBattle?.lanes[0].mobHP = 500
        pState.activeBattle?.lanes[0].mobMaxHP = 500
        uState.activeBattle?.lanes[0].mobHP = 500
        uState.activeBattle?.lanes[0].mobMaxHP = 500
        // Position enemy right next to archmage (gap = 0.16 <= 0.30).
        pState.activeBattle?.lanes[0].enemyFrontX = 0.26
        uState.activeBattle?.lanes[0].enemyFrontX = 0.26
        // In `prot`, mark an engaged frontline ally holding the enemy at 0.26 (doesn't belong to state.heroes so archmage is sole DPS source).
        pState.activeBattle?.lanes[0].heroVitals["dummy_tank"] = AutoChessHeroBattleVital(hp: 100, maxHP: 100, shield: 0, alive: true)
        pState.activeBattle?.lanes[0].unitPositions["dummy_tank"] = AutoChessUnitCombatState(
            unitID: "dummy_tank",
            ownerID: "dummy_tank",
            teamIndex: 1,
            isHero: true,
            row: .front,
            isMelee: true,
            depthX: 0.18,
            moveSpeed: 0.24,
            attackRange: 0.11,
            engaged: true,
            motion: .engaged
        )
        pState.activeBattle?.lanes[0].frontlineHolding = true
        prot = AutoChessEngine(state: pState)
        unprot = AutoChessEngine(state: uState)

        for _ in 0..<15 {
            _ = prot.stepBattle(dt: 0.20, catalog: catalog)
            _ = unprot.stepBattle(dt: 0.20, catalog: catalog)
        }
        let protDamage = prot.state.activeBattle!.lanes[0].damageByTeam[0, default: 0]
        let unprotDamage = unprot.state.activeBattle!.lanes[0].damageByTeam[0, default: 0]
        XCTAssertEqual(prot.state.activeBattle?.lanes[0].unitPositions["m"]?.motion, .holding)
        XCTAssertEqual(unprot.state.activeBattle?.lanes[0].unitPositions["m"]?.motion, .exposed)
        XCTAssertGreaterThan(protDamage, unprotDamage, "Protected backline (+12%) must deal more DPS than exposed backline (-25%)")

        // Verify clearing the final mob wave forces an engaged melee unit back into `.advancing` for the Boss.
        var rush = try AutoChessEngine.newCampaign(
            config: AutoChessConfig(seed: 52),
            students: [AutoChessStudentSetup(id: "k", name: "骑士", classID: "dragonKnight")],
            catalog: catalog
        )
        rush.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)
        var rState = rush.state
        let finalWave = rState.activeBattle?.lanes[0].totalWaves ?? 2
        rState.activeBattle?.lanes[0].waveIndex = finalWave
        rState.activeBattle?.lanes[0].mobHP = 1
        rState.activeBattle?.lanes[0].enemyFrontX = 0.72
        rState.activeBattle?.lanes[0].unitPositions["k"]?.depthX = 0.64
        rState.activeBattle?.lanes[0].unitPositions["k"]?.engaged = true
        rState.activeBattle?.lanes[0].unitPositions["k"]?.motion = .engaged
        rush = AutoChessEngine(state: rState)

        _ = rush.stepBattle(dt: 0.20, catalog: catalog)
        let bossLane = rush.state.activeBattle!.lanes[0]
        XCTAssertTrue(bossLane.clearedMobs)
        XCTAssertEqual(bossLane.unitPositions["k"]?.engaged, false)
        XCTAssertEqual(bossLane.unitPositions["k"]?.motion, .advancing)
    }

    // 17. Shared border mystery crate spawns, rotates across dividers, resolves by damage race, and applies all 5 whimsical gadgets (never in solo mode).
    func testMultiLaneBorderCrateSpawnsRacesAndFiresAllFiveGadgets() throws {
        let catalog = try makeCatalog()
        // Solo 1-lane battle must never spawn border crates or fling mobs.
        var solo = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 1, seed: 101),
            students: makeStudents(count: 2, teamCount: 1),
            catalog: catalog
        )
        solo.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)
        for _ in 0..<12 {
            let res = solo.stepBattle(dt: 0.5, catalog: catalog)
            XCTAssertFalse(res.borderCrateSpawned)
            XCTAssertTrue(res.crossLaneEvents.isEmpty)
        }
        XCTAssertNil(solo.state.activeBattle?.activeBorderCrate)

        // 2-team standard wave spawns a border crate and cracks it open via damage race.
        let students: [AutoChessStudentSetup] = [
            AutoChessStudentSetup(id: "r1", name: "红一", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "r2", name: "红二", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "b1", name: "蓝一", classID: "paladin", teamIndex: 1),
            AutoChessStudentSetup(id: "b2", name: "蓝二", classID: "archmage", teamIndex: 1)
        ]
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 2, seed: 202),
            students: students,
            catalog: catalog
        )
        engine.grantMinion(to: "r1", species: "wolf", star: 1)
        engine.beginBattle(stage: 2, kind: .standardWave, catalog: catalog)

        var sawSpawn = false
        var sawCrateEvent = false
        for _ in 0..<40 {
            let res = engine.stepBattle(dt: 0.4, catalog: catalog)
            if res.borderCrateSpawned { sawSpawn = true }
            if res.crossLaneEvents.contains(where: \.fromCrate) { sawCrateEvent = true; break }
            if !res.waitingForQuizLanes.isEmpty { break }
        }
        XCTAssertTrue(sawSpawn, "2-team standard wave should drop a shared mystery crate on the midline")
        XCTAssertTrue(sawCrateEvent, "Racing lane damage should crack open the border crate")

        // Explicitly exercise all 5 gadgets on a fresh 2-team battle.
        var gEng = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 2, seed: 303),
            students: students,
            catalog: catalog
        )
        gEng.grantMinion(to: "r1", species: "stoneGuardian", star: 1)
        let fallenID = try XCTUnwrap(gEng.state.heroes[0].minions.first?.id)
        gEng.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)

        // 1) prankBomb knocks Blue's engaged melee back into advancing.
        var st = gEng.state
        st.activeBattle?.lanes[1].unitPositions["b1"]?.depthX = 0.74
        st.activeBattle?.lanes[1].unitPositions["b1"]?.engaged = true
        st.activeBattle?.lanes[1].unitPositions["b1"]?.motion = .engaged
        gEng = AutoChessEngine(state: st)
        _ = gEng.triggerCrossLaneEvent(kind: .gadget(.prankBomb), fromLane: 0, toLane: 1)
        XCTAssertEqual(gEng.state.activeBattle?.lanes[1].unitPositions["b1"]?.motion, .advancing)
        XCTAssertLessThanOrEqual(gEng.state.activeBattle?.lanes[1].unitPositions["b1"]?.depthX ?? 1, 0.43)

        // 2) frostFreeze chills Blue lane for >= 5s.
        _ = gEng.triggerCrossLaneEvent(kind: .gadget(.frostFreeze), fromLane: 0, toLane: 1)
        XCTAssertGreaterThanOrEqual(gEng.state.activeBattle?.lanes[1].chillRemaining ?? 0, 5.0)

        // 3) giantPotion empowers Red AND bats a bonus monster into Blue!
        let flungBefore = gEng.state.activeBattle?.lanes[1].incomingFlungCount ?? 0
        let giantEvents = gEng.triggerCrossLaneEvent(kind: .gadget(.giantPotion), fromLane: 0, toLane: 1)
        XCTAssertGreaterThanOrEqual(gEng.state.activeBattle?.lanes[0].giantBoostRemaining ?? 0, 6.0)
        XCTAssertEqual(giantEvents.count, 2)
        XCTAssertEqual(gEng.state.activeBattle?.lanes[1].incomingFlungCount, flungBefore + 1)

        // 4) tailwindDrum grants morale surge and +1 team bonus score.
        let bonusBefore = gEng.state.teamBonusScores[0, default: 0]
        _ = gEng.triggerCrossLaneEvent(kind: .gadget(.tailwindDrum), fromLane: 0, toLane: 1)
        XCTAssertGreaterThanOrEqual(gEng.state.activeBattle?.lanes[0].moraleBoostRemaining ?? 0, 6.0)
        XCTAssertEqual(gEng.state.teamBonusScores[0, default: 0], bonusBefore + 1)

        // 5) candySwapHeal revives fallen minion, heals own hero, AND tosses a consolation heal across to rival!
        st = gEng.state
        st.activeBattle?.lanes[0].heroVitals["r1"]?.hp = 5
        st.activeBattle?.lanes[0].minionHP[fallenID] = 0
        st.activeBattle?.lanes[1].heroVitals["b1"]?.hp = 5
        gEng = AutoChessEngine(state: st)
        _ = gEng.triggerCrossLaneEvent(kind: .gadget(.candySwapHeal), fromLane: 0, toLane: 1)
        XCTAssertGreaterThan(gEng.state.activeBattle?.lanes[0].heroVitals["r1"]?.hp ?? 0, 5)
        XCTAssertGreaterThan(gEng.state.activeBattle?.lanes[0].minionHP[fallenID] ?? 0, 0)
        XCTAssertGreaterThan(gEng.state.activeBattle?.lanes[1].heroVitals["b1"]?.hp ?? 0, 5)

        // 3-team mode alternates border crates across divider 0 (Red|Blue) and divider 1 (Blue|Yellow).
        var three = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 3, seed: 404),
            students: makeStudents(count: 6, teamCount: 3),
            catalog: catalog
        )
        three.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)
        let c0 = try XCTUnwrap(three.spawnBorderCrateNow())
        let c1 = try XCTUnwrap(three.spawnBorderCrateNow())
        XCTAssertEqual(c0.dividerIndex, 0)
        XCTAssertEqual(c0.contenderLanes, [0, 1])
        XCTAssertEqual(c1.dividerIndex, 1)
        XCTAssertEqual(c1.contenderLanes, [1, 2])
    }

    // 18. Heavy team combat flings a monster into the rival lane (respecting cap) and legacy battle JSON decodes cleanly.
    func testFlungMobKnockoverAffectsRivalAndLegacyBattleStateDecodes() throws {
        let catalog = try makeCatalog()
        let students: [AutoChessStudentSetup] = [
            AutoChessStudentSetup(id: "r1", name: "红一", classID: "dragonKnight", teamIndex: 0),
            AutoChessStudentSetup(id: "b1", name: "蓝一", classID: "guardian", teamIndex: 1)
        ]
        var engine = try AutoChessEngine.newCampaign(
            config: .preset(.standard2h, teamCount: 2, seed: 505),
            students: students,
            catalog: catalog
        )
        engine.beginBattle(stage: 1, kind: .standardWave, catalog: catalog)

        var flungCount = 0
        for _ in 0..<35 {
            let res = engine.stepBattle(dt: 0.4, catalog: catalog)
            for ev in res.crossLaneEvents {
                if case .flungMob = ev.kind { flungCount += 1 }
            }
            if flungCount > 0 { break }
        }
        XCTAssertGreaterThanOrEqual(flungCount, 1, "Active team wave combat should knock a monster across the divider")

        // Strip all new cross-lane keys from encoded AutoChessBattleState & confirm backward-compatible decoding.
        let battle = try XCTUnwrap(engine.state.activeBattle)
        let data = try JSONEncoder().encode(battle)
        var dict = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["activeBorderCrate", "nextBorderCrateAt", "nextCrateDividerCursor", "totalCrossLaneEvents"] {
            dict.removeValue(forKey: key)
        }
        if var lanes = dict["lanes"] as? [[String: Any]] {
            for i in lanes.indices {
                for lk in ["chillRemaining", "giantBoostRemaining", "knockoutMeter", "incomingFlungCount"] {
                    lanes[i].removeValue(forKey: lk)
                }
            }
            dict["lanes"] = lanes
        }
        let stripped = try JSONSerialization.data(withJSONObject: dict)
        let decoded = try JSONDecoder().decode(AutoChessBattleState.self, from: stripped)
        XCTAssertNil(decoded.activeBorderCrate)
        XCTAssertEqual(decoded.totalCrossLaneEvents, 0)
        XCTAssertEqual(decoded.lanes[0].chillRemaining, 0)
        XCTAssertEqual(decoded.lanes[0].giantBoostRemaining, 0)
    }

    // 19. GM Console Edits Preserve Resource, Star, Minion, Equipment & Team Invariants
    func testGMEditsPreserveInvariantsAndSynergies() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 8, seed: 19)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 4, teamCount: 2),
            catalog: catalog
        )

        try engine.gmSetHeroProfile(studentID: "s1", name: "小明", classID: "paladin", teamIndex: 0, catalog: catalog)
        engine.gmSetHeroResources(studentID: "s1", personalScore: 25, star: 4, batteries: 5, rageMark: true)
        let h1 = try XCTUnwrap(engine.state.heroes.first(where: { $0.id == "s1" }))
        XCTAssertEqual(h1.name, "小明")
        XCTAssertEqual(h1.classID, "paladin")
        XCTAssertEqual(h1.personalScore, 25)
        XCTAssertEqual(h1.star, 4)
        XCTAssertGreaterThanOrEqual(h1.xp, engine.starThresholds[3])
        XCTAssertEqual(h1.batteries, 3, "Batteries must clamp cleanly at 3.")
        XCTAssertTrue(h1.rageMark)
        XCTAssertEqual(engine.teamScore(for: 0), 25, "GM personalScore delta syncs into teamScore.")

        _ = engine.gmAddMinion(studentID: "s1", species: "crystalGolem", star: 2)
        let added = try XCTUnwrap(engine.state.heroes.first(where: { $0.id == "s1" })?.minions.first)
        XCTAssertEqual(added.star, 2)
        engine.gmAdjustMinion(studentID: "s1", minionID: added.id, star: 3, enhanceLevel: 4)
        XCTAssertEqual(engine.state.heroes.first(where: { $0.id == "s1" })?.minions.first?.star, 3)
        XCTAssertEqual(engine.state.heroes.first(where: { $0.id == "s1" })?.minions.first?.enhanceLevel, 4)

        try engine.gmSetEquipment(studentID: "s1", slot: .weapon, itemID: "starlightBlade", forgeLevel: 5, catalog: catalog)
        XCTAssertEqual(engine.state.heroes.first(where: { $0.id == "s1" })?.equipped[.weapon], "starlightBlade")
        XCTAssertEqual(engine.state.heroes.first(where: { $0.id == "s1" })?.forgeLevels[.weapon], 5)

        engine.gmSetTeamState(teamIndex: 0, bonusScore: 12, synergyCharges: 6, blessings: [.goldLightningChain, .prismaticDoubleUlt])
        XCTAssertEqual(engine.teamScore(for: 0), 37)
        XCTAssertEqual(engine.state.teamBlessings[0]?.count, 2)

        engine.gmSetMatchSettings(currentStage: 5, targetScore: 300, difficulty: .hard, mapTheme: .skyIsland)
        XCTAssertEqual(engine.state.currentStage, 5)
        XCTAssertEqual(engine.state.config.targetScore, 300)
        XCTAssertEqual(engine.state.config.difficulty, .hard)
        XCTAssertEqual(engine.state.config.resolvedMapTheme, .skyIsland)

        engine.gmAdjustMinion(studentID: "s1", minionID: added.id, remove: true)
        XCTAssertTrue(engine.state.heroes.first(where: { $0.id == "s1" })?.minions.isEmpty == true)
    }

    // 20. Original Random Map, Team Action Points, Combined Roll Counter -> Battle Trigger & Persistent Map
    func testBranchingExpeditionMapDiceForkMilestonesAndBattleSync() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 6, seed: 2026)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 4, teamCount: 2),
            catalog: catalog
        )

        let board = try XCTUnwrap(engine.state.mapBoard)
        XCTAssertEqual(board.stage, 1)
        XCTAssertNotNil(board.generatedMap, "Map must reuse genuine original MeadowMapGenerator random map.")
        XCTAssertEqual(board.nodes.count, 10, "2-team original random map generates 10 organic landmarks.")
        XCTAssertEqual(board.rollsToTriggerBattle, 4)
        XCTAssertEqual(board.rollsInCurrentCycle, 0)
        XCTAssertEqual(board.teamProgress[0]?.actionPoints, 2)
        XCTAssertEqual(board.teamProgress[1]?.actionPoints, 2)

        // Helper to resolve any fork choices deterministically.
        func rollAndResolve(team: Int, face: AutoChessDiceFace) -> AutoChessDiceRollResult {
            var res = engine.rollMapDice(forTeam: team, forcedFace: face, catalog: catalog)
            while !res.awaitingBranchChoices.isEmpty {
                res = engine.chooseMapBranch(teamIndex: team, targetNodeID: res.awaitingBranchChoices[0].id, catalog: catalog)
            }
            return res
        }

        // Red rolls twice (spending both starting AP -> 0 AP remaining) and reaches Milestone #1 (1 + 4 >= 4)!
        let r1 = rollAndResolve(team: 0, face: .precision1)
        XCTAssertFalse(r1.insufficientActionPoints)
        XCTAssertEqual(r1.remainingActionPoints, 1)
        XCTAssertEqual(r1.rollsInCycle, 1)
        XCTAssertFalse(r1.battleTriggered)

        let r2 = rollAndResolve(team: 0, face: .tailwind4)
        XCTAssertEqual(r2.remainingActionPoints, 0)
        XCTAssertEqual(r2.rollsInCycle, 2)
        XCTAssertTrue(r2.milestoneClaimed, "Crossing 4 cumulative steps claims Distance Milestone #1.")

        // Rolling again with 0 AP must be blocked cleanly without incrementing roll counter!
        let blocked = engine.rollMapDice(forTeam: 0, forcedFace: .steady2, catalog: catalog)
        XCTAssertTrue(blocked.insufficientActionPoints)
        XCTAssertEqual(engine.state.mapBoard?.rollsInCurrentCycle, 2)

        // Classroom scoring automatically refills +1 AP per 2 points earned!
        _ = engine.recordAnswer(studentID: "s1", kind: .bookHighlight, catalog: catalog)
        XCTAssertEqual(engine.state.mapBoard?.teamProgress[0]?.actionPoints, 1)

        // Blue rolls twice -> combined rolls hit 4/4 -> all-team battle triggers!
        let b1 = rollAndResolve(team: 1, face: .steady2)
        XCTAssertEqual(b1.rollsInCycle, 3)
        XCTAssertFalse(b1.battleTriggered)

        let b2 = rollAndResolve(team: 1, face: .stride3)
        XCTAssertEqual(b2.rollsInCycle, 4)
        XCTAssertTrue(engine.state.mapBoard?.readyForBattle == true)
        if b2.triggeredSkill == nil {
            XCTAssertTrue(b2.battleTriggered)
        }

        // After battle resets cycle counter, replenishes +2 AP per team, and preserves persistent random map seed!
        let seedBefore = engine.state.mapBoard?.seed
        engine.prepareMapAfterBattle()
        XCTAssertEqual(engine.state.mapBoard?.rollsInCurrentCycle, 0)
        XCTAssertFalse(engine.state.mapBoard?.readyForBattle == true)
        XCTAssertEqual(engine.state.mapBoard?.seed, seedBefore)
        XCTAssertGreaterThanOrEqual(engine.state.mapBoard?.teamProgress[1]?.actionPoints ?? 0, 2)
    }

    // 21. Quiz-Gated Dice Skills (Self Buff + Rival Disruption) & Legacy Save Without mapBoard
    func testDiceSkillQuizActivationAndLegacyStateCompatibility() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 6, seed: 77)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 4, teamCount: 2),
            catalog: catalog
        )

        // Red rolls disruptSkill -> resolves any junction -> queues a pending map disruption skill!
        var res = engine.rollMapDice(forTeam: 0, forcedFace: .disruptSkill, catalog: catalog)
        while !res.awaitingBranchChoices.isEmpty {
            res = engine.chooseMapBranch(teamIndex: 0, targetNodeID: res.awaitingBranchChoices[0].id, catalog: catalog)
        }
        let pending = try XCTUnwrap(res.triggeredSkill)
        XCTAssertTrue(pending.skill.isDisruption)

        // Resolve quiz as PASSED -> fires disruption against Blue and records quiz points for Red!
        let beforeRed = engine.state.heroes.first(where: { $0.id == "s1" })?.personalScore ?? 0
        let msg = engine.resolveMapSkillQuiz(passed: true, correctStudentIDs: ["s1"], stars: 2, catalog: catalog)
        XCTAssertFalse(msg.isEmpty)
        XCTAssertNil(engine.state.mapBoard?.pendingSkill)
        XCTAssertGreaterThan(engine.state.heroes.first(where: { $0.id == "s1" })?.personalScore ?? 0, beforeRed)

        // Legacy AutoChessState JSON without `mapBoard` decodes cleanly and auto-bootstraps via ensureMapBoard().
        let data = try JSONEncoder().encode(engine.state)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj.removeValue(forKey: "mapBoard")
        let legacyData = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONDecoder().decode(AutoChessState.self, from: legacyData)
        XCTAssertNil(decoded.mapBoard)
        var restored = AutoChessEngine(state: decoded)
        restored.ensureMapBoard()
        XCTAssertNotNil(restored.state.mapBoard)
    }

    // 22. Per-Hero Battle Telemetry (Damage, Minion Damage, Tanking, Shield Break & Quiz Counts) + Legacy Decode
    func testPerHeroBattleStatsAccumulateDamageTankHealAndQuizBreak() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 6, seed: 88, shieldQuizTargetScore: 9)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 4, teamCount: 1),
            catalog: catalog
        )
        _ = engine.grantMinion(to: "s1", species: "wolf", star: 2)
        _ = engine.grantMinion(to: "s2", species: "goblinArcher", star: 2)
        engine.gmSetHeroResources(studentID: "s1", batteries: 2)

        _ = engine.beginBattle(stage: 1, catalog: catalog)
        var hitShield = false
        for _ in 0..<180 {
            let step = engine.stepBattle(dt: 0.4, catalog: catalog)
            if !step.waitingForQuizLanes.isEmpty {
                hitShield = true
                _ = try engine.resolveShieldQuiz(
                    laneIndex: 0,
                    answers: [("s1", true), ("s2", true), ("s3", false), ("s4", true)],
                    stars: 2,
                    catalog: catalog
                )
            }
            if step.battleFinished { break }
        }
        XCTAssertTrue(hitShield, "Battle should trigger Boss shield.")

        let stats = try XCTUnwrap(engine.state.activeBattle?.heroStats)
        XCTAssertEqual(stats.count, 4)
        let s1 = try XCTUnwrap(stats["s1"])
        XCTAssertGreaterThan(s1.heroDamage, 0)
        XCTAssertGreaterThan(s1.minionDamage, 0)
        XCTAssertGreaterThan(s1.shieldBreakDamage, 0)
        XCTAssertGreaterThan(s1.damageTaken, 0, "Frontline tank/minion owner should absorb damage.")
        XCTAssertEqual(s1.quizAnswered, 1)
        XCTAssertEqual(s1.quizCorrect, 1)
        XCTAssertEqual(stats["s3"]?.quizCorrect, 0)

        // Legacy battle JSON without `heroStats` must decode with empty dictionary.
        let data = try JSONEncoder().encode(try XCTUnwrap(engine.state.activeBattle))
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj.removeValue(forKey: "heroStats")
        let legacyData = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONDecoder().decode(AutoChessBattleState.self, from: legacyData)
        XCTAssertTrue(decoded.heroStats.isEmpty)
    }

    func testFirstCorrectBonusAwardsOnlyToRankedFirstAndDecodesLegacyHero() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 6, seed: 99)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 2, teamCount: 1),
            catalog: catalog
        )
        engine.gmSetHeroResources(studentID: "s1", batteries: 0)
        engine.gmSetHeroResources(studentID: "s2", batteries: 0)
        _ = engine.beginBattle(stage: 1, catalog: catalog)

        // Trigger Boss shield
        var triggered = false
        for _ in 0..<180 {
            let step = engine.stepBattle(dt: 0.4, catalog: catalog)
            if !step.waitingForQuizLanes.isEmpty { triggered = true; break }
        }
        XCTAssertTrue(triggered)

        // Bulk all-right (firstCorrectID == nil) must NOT give Seat #1 any first-correct bonus.
        let bulkOutcome = try engine.resolveShieldQuiz(
            laneIndex: 0,
            answers: [("s1", true), ("s2", true)],
            stars: 1,
            catalog: catalog,
            firstCorrectID: nil,
            prompt: "apple"
        )
        XCTAssertNil(bulkOutcome.firstCorrectStudentID)
        XCTAssertEqual(engine.state.heroes[0].personalScore, engine.state.heroes[1].personalScore)
        XCTAssertNil(engine.state.heroes[0].firstCorrectCount)

        // Re-trigger shield or call awardFirstCorrectBonus directly for s2 (second seat, first to answer).
        let beforeS1 = engine.state.heroes[0]
        let beforeS2 = engine.state.heroes[1]
        _ = engine.awardFirstCorrectBonus(studentID: "s2", prompt: "banana")
        _ = engine.awardFirstCorrectBonus(studentID: "s2", prompt: "banana")
        XCTAssertEqual(engine.state.heroes[0].personalScore, beforeS1.personalScore)
        XCTAssertEqual(engine.state.heroes[1].personalScore, beforeS2.personalScore + 2 * AutoChessFirstCorrectBonus.score)
        XCTAssertEqual(engine.state.heroes[1].batteries, min(3, beforeS2.batteries + 2 * AutoChessFirstCorrectBonus.battery))
        XCTAssertEqual(engine.state.heroes[1].firstCorrectCount, 2)
        XCTAssertEqual(engine.state.heroes[1].firstCorrectPrompts?["banana"], 2)

        // Legacy hero JSON without firstCorrectCount/firstCorrectPrompts must decode cleanly.
        let heroData = try JSONEncoder().encode(engine.state.heroes[1])
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: heroData) as? [String: Any])
        obj.removeValue(forKey: "firstCorrectCount")
        obj.removeValue(forKey: "firstCorrectPrompts")
        let decodedHero = try JSONDecoder().decode(AutoChessHero.self, from: try JSONSerialization.data(withJSONObject: obj))
        XCTAssertNil(decodedHero.firstCorrectCount)
        XCTAssertNil(decodedHero.firstCorrectPrompts)
    }

    // 23. Cumulative Boss Shield-Break Quiz Density (multiple questions required to fill target bar).
    func testShieldBreakRequiresCumulativeTargetScoreAcrossMultipleQuestions() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 6, seed: 101, shieldQuizTargetScore: 12)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 2, teamCount: 1),
            catalog: catalog
        )
        _ = engine.beginBattle(stage: 1, catalog: catalog)
        for _ in 0..<180 {
            let step = engine.stepBattle(dt: 0.4, catalog: catalog)
            if !step.waitingForQuizLanes.isEmpty { break }
        }
        let lane0 = try XCTUnwrap(engine.state.activeBattle?.lanes[0])
        XCTAssertTrue(lane0.shieldActive)
        XCTAssertEqual(lane0.shieldQuizScore, 0)
        XCTAssertEqual(lane0.shieldQuizTarget, 12)

        // First round: 2 students x ★★ (+3 each) = +6 / 12 -> passes question, cracks shield, does NOT shatter or rebound!
        let r1 = try engine.resolveShieldQuiz(
            laneIndex: 0,
            answers: [("s1", true), ("s2", true)],
            stars: 2,
            catalog: catalog
        )
        XCTAssertTrue(r1.questionPassed)
        XCTAssertFalse(r1.shieldBroken)
        XCTAssertFalse(r1.rebound)
        XCTAssertEqual(r1.gainedShieldScore, 6)
        XCTAssertEqual(r1.shieldQuizScore, 6)
        XCTAssertTrue(engine.state.activeBattle!.lanes[0].shieldActive)
        XCTAssertLessThan(engine.state.activeBattle!.lanes[0].shieldHP, lane0.shieldMaxHP)

        // Wrong round keeps cumulative progress intact!
        let rWrong = try engine.resolveShieldQuiz(
            laneIndex: 0,
            answers: [("s1", false), ("s2", false)],
            stars: 2,
            catalog: catalog
        )
        XCTAssertTrue(rWrong.rebound)
        XCTAssertEqual(engine.state.activeBattle!.lanes[0].shieldQuizScore, 6)

        // Second correct round: +6 -> 12 / 12 -> shatters Boss shield!
        let r2 = try engine.resolveShieldQuiz(
            laneIndex: 0,
            answers: [("s1", true), ("s2", true)],
            stars: 2,
            catalog: catalog
        )
        XCTAssertTrue(r2.questionPassed)
        XCTAssertTrue(r2.shieldBroken)
        XCTAssertGreaterThan(r2.totalBurstDamage, 0)
        XCTAssertFalse(engine.state.activeBattle!.lanes[0].shieldActive)
        XCTAssertEqual(r2.shieldQuizScore, 12)

        // Live target customization updates config and active lanes cleanly.
        engine.setShieldQuizTarget(18)
        XCTAssertEqual(engine.state.config.resolvedShieldQuizTargetScore, 18)
    }

    // 24. Post-battle Victory Bonus-Reward Quiz Bar & Tiered Structured Prep Events.
    func testPostBattleVictoryBonusQuizProgressAndTieredRewards() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 6, seed: 102, shieldQuizTargetScore: 6, postBattleQuizTargetScore: 12)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 2, teamCount: 1),
            catalog: catalog
        )
        for s in engine.state.heroes {
            for _ in 0..<6 { engine.recordAnswer(studentID: s.id, kind: .bookHighlight, catalog: catalog) }
        }
        _ = engine.beginBattle(stage: 1, catalog: catalog)
        for _ in 0..<180 {
            guard let b = engine.state.activeBattle, !b.finished else { break }
            if b.lanes[0].shieldActive {
                _ = try engine.resolveShieldQuiz(laneIndex: 0, answers: [("s1", true), ("s2", true)], stars: 2, catalog: catalog)
            } else {
                _ = engine.stepBattle(dt: 0.5, catalog: catalog)
            }
        }
        let finished = try XCTUnwrap(engine.state.activeBattle)
        XCTAssertTrue(finished.finished)
        XCTAssertFalse(finished.defeated)
        XCTAssertEqual(finished.postBattleChallenge?.mode, .bonusReward)
        XCTAssertEqual(finished.postBattleChallenge?.targetScore, 12)

        let p1 = try engine.resolvePostBattleQuiz(answers: [("s1", true), ("s2", true)], stars: 2, catalog: catalog)
        XCTAssertFalse(p1.thresholdReached)
        XCTAssertEqual(p1.accumulatedScore, 6)

        let p2 = try engine.resolvePostBattleQuiz(answers: [("s1", true), ("s2", true)], stars: 2, catalog: catalog)
        XCTAssertTrue(p2.thresholdReached)
        XCTAssertFalse(p2.revived)
        XCTAssertEqual(engine.state.activeBattle?.postBattleChallenge?.completed, true)
        XCTAssertTrue(p2.bonusEvents.contains { $0.itemID != nil && $0.slot != nil })
        XCTAssertTrue(p2.bonusEvents.contains { $0.species != nil && $0.minionIndex != nil })
    }

    // 25. Post-battle Defeat Revival Quiz Bar (timeout & squad wipe restore battle without advancing stage prematurely).
    func testPostBattleDefeatReviveQuizRestoresBattleAndHeroes() throws {
        let catalog = try GameCatalog.initial()
        let config = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 6, seed: 103, postBattleQuizTargetScore: 10)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 2, teamCount: 1),
            catalog: catalog
        )
        _ = engine.beginBattle(stage: 2, catalog: catalog)
        // Force timeout defeat cleanly via stepBattle
        for _ in 0..<260 {
            guard let b = engine.state.activeBattle, !b.finished else { break }
            if b.lanes[0].shieldActive {
                // Wipe squad by failing shield quiz repeatedly until lane fails
                _ = try engine.resolveShieldQuiz(laneIndex: 0, answers: [("s1", false), ("s2", false)], stars: 2, catalog: catalog)
            } else {
                _ = engine.stepBattle(dt: 0.5, catalog: catalog)
            }
        }
        let defeatedBattle = try XCTUnwrap(engine.state.activeBattle)
        XCTAssertTrue(defeatedBattle.finished)
        XCTAssertTrue(defeatedBattle.defeated)
        XCTAssertEqual(defeatedBattle.clearGrade, "F")
        XCTAssertEqual(defeatedBattle.postBattleChallenge?.mode, .revive)
        XCTAssertEqual(engine.state.clearedStages, 0, "Defeat must not advance cleared stages before revival or retry")

        // Customize threshold down to 6 and answer ★★ for both students (+6) -> triggers full squad revival!
        engine.setPostBattleQuizTarget(6)
        let revivedOut = try engine.resolvePostBattleQuiz(answers: [("s1", true), ("s2", true)], stars: 2, catalog: catalog)
        XCTAssertTrue(revivedOut.thresholdReached)
        XCTAssertTrue(revivedOut.revived)
        let activeAgain = try XCTUnwrap(engine.state.activeBattle)
        XCTAssertFalse(activeAgain.finished)
        XCTAssertFalse(activeAgain.defeated)
        XCTAssertGreaterThanOrEqual(activeAgain.timeRemaining, 35.0)
        for (_, v) in activeAgain.lanes[0].heroVitals {
            XCTAssertTrue(v.alive)
            XCTAssertEqual(v.hp, v.maxHP)
            XCTAssertFalse(v.rageMark)
        }
    }

    // 26. Legacy JSON decoding compatibility for all newly added quiz/prep/challenge fields.
    func testLegacyAutoChessSaveDecodesNewQuizAndPrepFieldsWithDefaults() throws {
        let cfg = AutoChessConfig(mode: .soloTarget(goalScore: 200, perStudentGoal: 35), totalStages: 6)
        var cfgObj = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(cfg)) as? [String: Any])
        cfgObj.removeValue(forKey: "shieldQuizTargetScore")
        cfgObj.removeValue(forKey: "postBattleQuizTargetScore")
        cfgObj.removeValue(forKey: "quizQuestionSeconds")
        let decodedCfg = try JSONDecoder().decode(AutoChessConfig.self, from: JSONSerialization.data(withJSONObject: cfgObj))
        XCTAssertEqual(decodedCfg.resolvedShieldQuizTargetScore, 12)
        XCTAssertEqual(decodedCfg.resolvedPostBattleQuizTargetScore, 12)
        XCTAssertEqual(decodedCfg.resolvedQuizQuestionSeconds, 10)

        let ev = AutoChessPrepEvent(phase: .drop, studentID: "s1", teamIndex: 0, kind: .minionDropped, summary: "legacy")
        var evObj = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ev)) as? [String: Any])
        for k in ["itemID", "slot", "species", "star", "minionIndex", "amount"] { evObj.removeValue(forKey: k) }
        let decodedEv = try JSONDecoder().decode(AutoChessPrepEvent.self, from: JSONSerialization.data(withJSONObject: evObj))
        XCTAssertNil(decodedEv.itemID)
        XCTAssertNil(decodedEv.species)
    }

    // 27. WYSIWYG Dice Steps, Max-1-Fork-Per-Roll, Direct Preferred Neighbor & Reward Badges
    func testExpeditionDiceWYSIWYGStepsSingleForkAndRewardBadges() throws {
        let catalog = try GameCatalog.initial()
        XCTAssertEqual(AutoChessDiceFace.precision1.baseSteps, 1)
        XCTAssertEqual(AutoChessDiceFace.precision1.milestoneSteps, 1)
        XCTAssertEqual(AutoChessDiceFace.precision1.dieNumber, 1)
        XCTAssertEqual(AutoChessDiceFace.steady2.baseSteps, 2)
        XCTAssertEqual(AutoChessDiceFace.steady2.milestoneSteps, 2)
        XCTAssertEqual(AutoChessDiceFace.stride3.baseSteps, 3)
        XCTAssertEqual(AutoChessDiceFace.stride3.milestoneSteps, 3)
        XCTAssertEqual(AutoChessDiceFace.tailwind4.baseSteps, 4)
        XCTAssertEqual(AutoChessDiceFace.tailwind4.milestoneSteps, 4)
        XCTAssertEqual(AutoChessDiceFace.buffSkill.baseSteps, 1)
        XCTAssertEqual(AutoChessDiceFace.disruptSkill.baseSteps, 1)

        let config = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 6, seed: 2026)
        var engine = try AutoChessEngine.newCampaign(
            config: config,
            students: makeStudents(count: 4, teamCount: 2),
            catalog: catalog
        )
        let firstRoll = engine.rollMapDice(forTeam: 0, forcedFace: .tailwind4, catalog: catalog)
        if !firstRoll.awaitingBranchChoices.isEmpty {
            let pick = firstRoll.awaitingBranchChoices[0].id
            let resolved = engine.chooseMapBranch(teamIndex: 0, targetNodeID: pick, catalog: catalog)
            XCTAssertTrue(resolved.awaitingBranchChoices.isEmpty, "A single dice roll must pause at a fork at most once.")
            let totalHops = (firstRoll.pathNodeIDs.count - 1) + (resolved.pathNodeIDs.count - 1)
            XCTAssertEqual(totalHops, 4, "Total steps walked across fork pause must equal rolled die value 4.")
            XCTAssertFalse(resolved.rewardBadges.isEmpty, "Landing on a fresh wonder/gate must emit structured reward badges.")
        } else {
            XCTAssertEqual(firstRoll.pathNodeIDs.count, 5, "Rolling 4 walks 4 tiles (5 nodes total).")
            XCTAssertFalse(firstRoll.rewardBadges.isEmpty)
        }

        // Direct neighbor click skips fork pause and enters preferredFirstNodeID on step 1.
        let board = try XCTUnwrap(engine.state.mapBoard)
        let bStartID = try XCTUnwrap(board.teamProgress[1]?.currentNodeID)
        let bStart = try XCTUnwrap(board.nodes.first(where: { $0.id == bStartID }))
        let targetNeighbor = try XCTUnwrap(bStart.nextIDs.first)
        let direct = engine.rollMapDice(forTeam: 1, forcedFace: .steady2, preferredFirstNodeID: targetNeighbor, catalog: catalog)
        XCTAssertTrue(direct.awaitingBranchChoices.isEmpty)
        XCTAssertGreaterThanOrEqual(direct.pathNodeIDs.count, 2)
        XCTAssertEqual(direct.pathNodeIDs[1], targetNeighbor)
    }
}
