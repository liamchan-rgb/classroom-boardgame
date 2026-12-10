import SwiftUI
import ClassroomGameCore
import MeadowWorldSupport
import MeadowBattleSupport

// MARK: - 3D Boss Shield Mapping (4 Presets × 4 Phases)

enum AutoChessBossShieldTheme: String, CaseIterable {
    case nature
    case dragon
    case astral
    case iron

    static func forSpecies(_ species: String) -> AutoChessBossShieldTheme {
        switch species {
        case "thornTreant", "mushroomKing", "brambleSprite":
            return .nature
        case "ruinDragon", "frostPhoenix", "emberLizard":
            return .dragon
        case "eclipseBehemoth", "crystalGolem", "shadowOwl", "goblinShaman":
            return .astral
        default:
            return .iron
        }
    }

    func clipID(phase: AutoChessShieldVisualPhase) -> String? {
        let prefix: String
        switch self {
        case .nature: prefix = "bossShieldNature"
        case .dragon: prefix = "bossShieldDragon"
        case .astral: prefix = "bossShieldAstral"
        case .iron: prefix = "bossShieldIron"
        }
        switch phase {
        case .none: return nil
        case .forming: return prefix + "Form"
        case .idle: return prefix + "Idle"
        case .hit: return prefix + "Hit"
        case .breaking: return prefix + "Break"
        }
    }
}

enum AutoChessShieldVisualPhase: Equatable {
    case none
    case forming(Date)
    case idle(Date)
    case hit(Date)
    case breaking(Date)
}

// MARK: - Choreographer Entities (Hard-Capped for 60fps Stability)

struct AutoChessMobActor: Identifiable, Equatable {
    let id: UUID
    let laneIndex: Int
    let species: String
    var x: CGFloat
    var y: CGFloat
    var targetX: CGFloat
    var facing: CGFloat // -1 facing left (standard), +1 facing right (2-team right half mirror)
    var hp: Int
    var maxHP: Int
    var enteredAt: Date
    var hurtAt: Date?
    var attackAt: Date?
    var deadAt: Date?
    var dead: Bool
}

struct AutoChessUnitPose: Identifiable, Equatable {
    let id: String
    let laneIndex: Int
    let teamIndex: Int
    let ownerID: String
    let ownerName: String
    let isHero: Bool
    let species: String
    let classID: String
    let star: Int
    let power: Int
    var x: CGFloat
    var y: CGFloat
    var scale: CGFloat
    var facing: CGFloat // +1 right, -1 left
    var isMelee: Bool
    var projectileClip: String
    var nextActAt: Date
    var lungeAt: Date?
    var action: HD2DBattleHero.Action
    var actionAt: Date?
    var lastHurtAt: Date?
    var vx: CGFloat = 0
    var vy: CGFloat = 0
}

struct AutoChessProjectileFX: Identifiable, Equatable {
    let id: UUID
    let clipID: String
    let playedAt: Date
    let from: CGPoint
    let to: CGPoint
    let pixelScale: CGFloat
    let delay: Double
    let flight: Double
    let arc: CGFloat
}

struct AutoChessFloatNumber: Identifiable, Equatable {
    let id: UUID
    let text: String
    let x: CGFloat
    let y: CGFloat
    let kind: MeadowBattleNumber.Kind
    let rank: Int
    let createdAt: Date
    let seed: Int
}

struct AutoChessGoldStarParticle: Identifiable, Equatable {
    let id: UUID
    let from: CGPoint
    let to: CGPoint
    let startedAt: Date
    let duration: Double
    let studentID: String
}

// MARK: - Ground 4-Second Prep Show Entities

struct AutoChessGroundPrepItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case dropMinion(species: String, star: Int, ownerName: String, target: CGPoint)
        case mergeMinion(species: String, star: Int, ownerName: String, pos: CGPoint)
        case starUpHero(studentID: String, summary: String, pos: CGPoint)
        case flyGear(itemID: String, summary: String, from: CGPoint, to: CGPoint)
        case synergyFlash(summary: String)
    }

    let id: UUID
    let phase: Int // 0=drop, 1=merge, 2=hero/gear, 3=synergy
    let kind: Kind
}

struct AutoChessGroundPrepState: Equatable {
    let startedAt: Date
    let duration: Double
    let items: [AutoChessGroundPrepItem]

    func phase(at date: Date) -> Int {
        let age = max(0, date.timeIntervalSince(startedAt))
        if age < 1.1 { return 0 }
        if age < 2.3 { return 1 }
        if age < 3.2 { return 2 }
        return 3
    }
}

// MARK: - 2.5D Battle Choreographer

@MainActor
final class AutoChessBattleChoreographer: ObservableObject {
    static let maxProjectiles = 14
    static let maxFX = 12
    static let maxNumbers = 18

    @Published var units: [AutoChessUnitPose] = []
    @Published var mobs: [AutoChessMobActor] = []
    @Published var projectiles: [AutoChessProjectileFX] = []
    @Published var fxList: [AutoChessStageFX] = []
    @Published var floatNumbers: [AutoChessFloatNumber] = []
    @Published var goldStars: [AutoChessGoldStarParticle] = []
    @Published var shieldPhases: [Int: AutoChessShieldVisualPhase] = [:]
    @Published var bossPositions: [Int: CGPoint] = [:]
    @Published var bossEnteredAt: [Int: Date] = [:]
    @Published var bossHurtAt: [Int: Date] = [:]
    @Published var bossCastAt: [Int: Date] = [:]
    @Published var bossCompletedAt: [Int: Date] = [:]
    @Published var showdownChestOpen = false
    @Published var activeInterTeamBanner: (text: String, at: Date)? = nil

    // Ground 4-second waterfall show
    @Published var groundPrep: AutoChessGroundPrepState?

    // Hitstop, micro screen shake & flash
    @Published var hitstopUntil: Date = .distantPast
    @Published var shakeAmplitude: CGFloat = 0
    @Published var shakeStartedAt: Date = .distantPast
    @Published var flashColor: Color = .yellow
    @Published var flashAlpha: Double = 0
    @Published var flashStartedAt: Date = .distantPast

    private var lastSyncedBattleKey = ""
    private var lastTickDate = Date()
    private var lastForestHealAt: [Int: Date] = [:]
    private var volleyCounter: [Int: Int] = [:]
    private var rngSeed: UInt64 = 0x5EED_2026_C4E5

    private static let forestMobPool = ["slime", "hopShroom", "acornBandit", "wolf", "goblinArcher", "brambleSprite"]
    private static let eliteMobPool = ["stingWasp", "emberLizard", "goblinShaman", "shadowOwl", "stoneGuardian", "runeKnight"]

    private func nextRand() -> UInt64 {
        rngSeed &+= 0x9E37_79B9_7F4A_7C15
        var z = rngSeed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    private func randUnit() -> Double {
        Double(nextRand() % 10_000) / 10_000.0
    }

    func reset() {
        units = []
        mobs = []
        projectiles = []
        fxList = []
        floatNumbers = []
        goldStars = []
        shieldPhases = [:]
        bossPositions = [:]
        bossEnteredAt = [:]
        bossHurtAt = [:]
        bossCastAt = [:]
        bossCompletedAt = [:]
        groundPrep = nil
        showdownChestOpen = false
        activeInterTeamBanner = nil
        lastSyncedBattleKey = ""
    }

    // MARK: - Ground 4-Second Prep Waterfall

    func startGroundPrep(events: [AutoChessPrepEvent], engine: AutoChessEngine) {
        let now = Date()
        let basePositions = computeHeroPositions(engine: engine)
        var built: [AutoChessGroundPrepItem] = []

        for (idx, ev) in events.enumerated() {
            let heroPos = basePositions[ev.studentID] ?? CGPoint(x: 340 + CGFloat(idx % 4) * 90, y: 460)
            switch ev.kind {
            case .minionDropped:
                let hero = engine.state.heroes.first { $0.id == ev.studentID }
                let m = hero?.minions.last
                let offset = CGPoint(x: heroPos.x + 56 + CGFloat((idx % 3) * 26), y: heroPos.y + CGFloat((idx % 2 == 0 ? 18 : -16)))
                built.append(AutoChessGroundPrepItem(
                    id: ev.id,
                    phase: 0,
                    kind: .dropMinion(species: m?.species ?? "wolf", star: m?.star ?? 1, ownerName: hero?.name ?? "", target: offset)
                ))
            case .minionMerged, .minionEnhanced:
                let hero = engine.state.heroes.first { $0.id == ev.studentID }
                let m = hero?.minions.max(by: { $0.star < $1.star })
                built.append(AutoChessGroundPrepItem(
                    id: ev.id,
                    phase: 1,
                    kind: .mergeMinion(species: m?.species ?? "wolf", star: m?.star ?? 2, ownerName: hero?.name ?? "", pos: CGPoint(x: heroPos.x + 68, y: heroPos.y))
                ))
            case .heroStarUp, .heroResonanceUp, .personalGoalCrown:
                built.append(AutoChessGroundPrepItem(
                    id: ev.id,
                    phase: 2,
                    kind: .starUpHero(studentID: ev.studentID, summary: ev.summary, pos: heroPos)
                ))
            case .gearEquipped, .gearForged, .setActivated, .overflowForgeAndSynergy:
                let hero = engine.state.heroes.first { $0.id == ev.studentID }
                let itemID = hero?.equipped.values.first ?? "greatSword"
                built.append(AutoChessGroundPrepItem(
                    id: ev.id,
                    phase: 2,
                    kind: .flyGear(
                        itemID: itemID,
                        summary: ev.summary,
                        from: CGPoint(x: heroPos.x - 40, y: 76),
                        to: CGPoint(x: heroPos.x, y: heroPos.y - 68)
                    )
                ))
            case .synergyUpgraded, .wheelBlessing:
                built.append(AutoChessGroundPrepItem(
                    id: ev.id,
                    phase: 3,
                    kind: .synergyFlash(summary: ev.summary)
                ))
            }
        }

        groundPrep = AutoChessGroundPrepState(startedAt: now, duration: 4.0, items: built)

        // Schedule ground landing & sunburst FX along the 4-second beats.
        for item in built {
            switch item.kind {
            case .dropMinion(_, _, _, let pt):
                appendFX(clipID: "impacts_heavy_landing_34", anchor: pt, scale: 1.7, delay: 0.48, now: now)
            case .mergeMinion(_, _, _, let pt):
                appendFX(clipID: "holy_sunburst_39", anchor: pt, scale: 2.1, delay: 1.25, now: now)
                appendFX(clipID: "collectLegendary", anchor: pt, scale: 1.9, delay: 1.4, now: now)
            case .starUpHero(_, _, let pt):
                appendFX(clipID: "holy_blessing_17", anchor: pt, scale: 2.0, delay: 2.35, now: now)
            case .flyGear(_, _, _, let to):
                appendFX(clipID: "impacts_crit_hit_3", anchor: CGPoint(x: to.x, y: to.y + 30), scale: 1.6, delay: 2.65, now: now)
            case .synergyFlash:
                break
            }
        }
    }

    func finishGroundPrep() {
        groundPrep = nil
    }

    // MARK: - Sync & Layout Positions

    func syncBattleSetup(engine: AutoChessEngine, catalog: GameCatalog) {
        guard let battle = engine.state.activeBattle else { return }
        let key = "\(engine.state.id.uuidString):\(battle.stage):\(battle.kind.rawValue):\(battle.lanes.count)"
        guard key != lastSyncedBattleKey else {
            syncDynamicState(engine: engine)
            return
        }
        lastSyncedBattleKey = key
        let now = Date()
        units = []
        mobs = []
        projectiles = []
        floatNumbers = []
        goldStars = []
        shieldPhases = [:]
        bossPositions = [:]
        bossEnteredAt = [:]
        bossHurtAt = [:]
        bossCastAt = [:]
        bossCompletedAt = [:]
        showdownChestOpen = false

        for lane in battle.lanes {
            let laneUnits = buildLaneUnits(lane: lane, battle: battle, engine: engine, now: now)
            units.append(contentsOf: laneUnits)
            bossPositions[lane.laneIndex] = bossAnchor(lane: lane, battle: battle, teamCount: engine.state.config.mode.teamCount)
            if lane.mobHP > 0 && battle.kind != .teamShowdown {
                spawnMobWave(lane: lane, battle: battle, engine: engine, count: desiredMobCount(battle: battle, engine: engine), now: now, stagger: true)
            } else {
                bossEnteredAt[lane.laneIndex] = now
            }
            if lane.shieldActive {
                shieldPhases[lane.laneIndex] = .forming(now)
            }
            let syn = engine.activeSynergies(forTeam: lane.teamIndices.first ?? 0)
            if (syn.first { $0.faction == .bastion }?.tier ?? .none) >= .bronze {
                for u in laneUnits where u.isHero {
                    appendFX(clipID: "astral_dome_barrier", anchor: CGPoint(x: u.x, y: u.y), scale: 1.6 * u.scale, delay: 0.1, now: now)
                }
            }
        }
    }

    private func syncDynamicState(engine: AutoChessEngine) {
        guard let battle = engine.state.activeBattle else { return }
        let now = Date()
        for lane in battle.lanes {
            // Transition shield forming -> idle after 0.75s
            if lane.shieldActive {
                switch shieldPhases[lane.laneIndex] {
                case .none, .breaking, nil:
                    shieldPhases[lane.laneIndex] = .forming(now)
                case .forming(let t) where now.timeIntervalSince(t) >= 0.72:
                    shieldPhases[lane.laneIndex] = .idle(now)
                case .hit(let t) where now.timeIntervalSince(t) >= 0.65:
                    shieldPhases[lane.laneIndex] = .idle(now)
                default:
                    break
                }
            } else if case .idle = shieldPhases[lane.laneIndex] {
                shieldPhases[lane.laneIndex] = .none
            }

            // Dissolve remaining mobs when boss phase starts
            if lane.mobHP <= 0 {
                let aliveMobs = mobs.indices.filter { mobs[$0].laneIndex == lane.laneIndex && !mobs[$0].dead }
                if !aliveMobs.isEmpty {
                    for idx in aliveMobs {
                        mobs[idx].dead = true
                        mobs[idx].deadAt = now
                        appendFX(clipID: "bomb_star_smoke", anchor: CGPoint(x: mobs[idx].x, y: mobs[idx].y), scale: 1.5, now: now)
                    }
                }
                if bossEnteredAt[lane.laneIndex] == nil {
                    bossEnteredAt[lane.laneIndex] = now
                    if let bPos = bossPositions[lane.laneIndex] {
                        appendFX(clipID: "shadow_dark_explosion", anchor: bPos, scale: 2.2, direction: -1, now: now)
                        appendFX(clipID: "impacts_heavy_landing_34", anchor: bPos, scale: 2.0, direction: -1, now: now)
                        triggerShake(amplitude: 5.0, now: now)
                    }
                }
            }

            if lane.completed && bossCompletedAt[lane.laneIndex] == nil {
                bossCompletedAt[lane.laneIndex] = now
                if battle.kind == .teamShowdown { showdownChestOpen = true }
            }
        }
    }

    // MARK: - Frame Tick (30fps)

    func tick(now: Date, engine: AutoChessEngine, catalog: GameCatalog) {
        let dt = min(0.08, max(0.008, now.timeIntervalSince(lastTickDate)))
        lastTickDate = now

        syncBattleSetup(engine: engine, catalog: catalog)

        // Hitstop freezes motion updates briefly for impact punch.
        if now < hitstopUntil { return }

        guard let battle = engine.state.activeBattle, !battle.finished else {
            pruneExpired(now: now)
            return
        }

        // Open 2D physics brawl choreography for mid-lesson showdown!
        if battle.kind == .teamShowdown && engine.state.config.mode.isTeamMode {
            tickShowdownBrawl(dt: dt, now: now, engine: engine, battle: battle)
        } else {
            tickStandardLanes(dt: dt, now: now, engine: engine, battle: battle)
        }

        // Prune & enforce hard caps
        pruneExpired(now: now)
    }

    private func tickStandardLanes(dt: Double, now: Date, engine: AutoChessEngine, battle: AutoChessBattleState) {
        for lane in battle.lanes where !lane.completed && !lane.failed {
            let teamIdx = lane.teamIndices.first ?? 0
            let syn = engine.activeSynergies(forTeam: teamIdx)
            let beastTier = syn.first { $0.faction == .beast }?.tier ?? .none
            let forestTier = syn.first { $0.faction == .forest }?.tier ?? .none
            let flameTier = syn.first { $0.faction == .flame }?.tier ?? .none

            // Periodic Forest heal bloom every 3.0s
            if forestTier >= .bronze {
                let lastHeal = lastForestHealAt[lane.laneIndex] ?? .distantPast
                if now.timeIntervalSince(lastHeal) >= 3.0 {
                    lastForestHealAt[lane.laneIndex] = now
                    for u in units where u.laneIndex == lane.laneIndex && u.isHero {
                        appendFX(clipID: "elder_tree_bloom", anchor: CGPoint(x: u.x, y: u.y), scale: 1.5 * u.scale, now: now)
                        spawnNumber("+\(max(2, u.star * 2))", at: CGPoint(x: u.x, y: u.y - 68 * u.scale), kind: .heal, rank: 0, now: now)
                    }
                }
            }

            // Advance active mobs toward frontline (supports left-moving and right-moving mirrored mobs!)
            for idx in mobs.indices where mobs[idx].laneIndex == lane.laneIndex {
                if mobs[idx].dead { continue }
                let dx = mobs[idx].targetX - mobs[idx].x
                if abs(dx) > 2 {
                    let step = CGFloat(46.0 * dt)
                    mobs[idx].x += dx > 0 ? min(step, dx) : max(-step, dx)
                } else if randUnit() < 0.025 {
                    mobs[idx].attackAt = now
                }
            }

            // Maintain mob wave density while mobHP > 0
            if lane.mobHP > 0 {
                let desired = desiredMobCount(battle: battle, engine: engine)
                let aliveCount = mobs.filter { $0.laneIndex == lane.laneIndex && !$0.dead }.count
                if aliveCount < desired {
                    spawnMobWave(lane: lane, battle: battle, engine: engine, count: desired - aliveCount, now: now, stagger: false)
                }
            }

            // Drive hero & minion attacks / projectiles (accelerated when Morale Surge is active!)
            let moraleFactor = lane.moraleBoostRemaining > 0 ? 0.72 : 1.0
            let speedFactor = (beastTier >= .silver ? 0.72 : (beastTier >= .bronze ? 0.85 : 1.0)) * moraleFactor
            let laneUnitIndices = units.indices.filter { units[$0].laneIndex == lane.laneIndex }
            for idx in laneUnitIndices {
                var u = units[idx]
                let vital = lane.heroVitals[u.ownerID]
                if vital?.alive == false { continue }
                guard now >= u.nextActAt else { continue }

                let interval = (u.isMelee ? 1.15 : 1.05) * speedFactor + randUnit() * 0.45
                u.nextActAt = now.addingTimeInterval(interval)
                u.action = .attack
                u.actionAt = now
                if u.isMelee {
                    u.lungeAt = now
                    if beastTier >= .bronze {
                        appendFX(clipID: "wind_dash_step", anchor: CGPoint(x: u.x + u.facing * 22, y: u.y), scale: 1.2 * u.scale, direction: u.facing, now: now)
                    }
                }

                // Choose target point (nearest alive mob or Boss)
                let targetInfo = pickTarget(in: lane, battle: battle)
                let shooterChest = CGPoint(x: u.x + u.facing * 26 * u.scale, y: u.y - 44 * u.scale)

                if !u.isMelee {
                    // Spread fan volley for 3★/5★ heroes
                    let count = (u.isHero && u.star >= 4) || (!u.isHero && u.star >= 3) ? 3 : 1
                    for k in 0..<count {
                        let spreadY = count == 1 ? 0 : CGFloat(k - 1) * 26
                        let dst = CGPoint(x: targetInfo.point.x, y: targetInfo.point.y + spreadY)
                        appendProjectile(
                            clipID: u.projectileClip,
                            from: shooterChest,
                            to: dst,
                            scale: 1.55 * u.scale,
                            delay: Double(k) * 0.06,
                            flight: 0.28,
                            arc: u.projectileClip == "bomb_lob_proj" ? 54 : 18,
                            now: now
                        )
                    }
                } else {
                    appendFX(clipID: "impacts_hit_spark_10", anchor: targetInfo.point, scale: 1.45 * u.scale, delay: 0.14, now: now)
                }

                // Flame synergy meteor every 3rd volley
                if flameTier >= .bronze {
                    let count = (volleyCounter[lane.laneIndex] ?? 0) + 1
                    volleyCounter[lane.laneIndex] = count
                    if count % 6 == 0 {
                        appendFX(clipID: "fire_flame_pillar", anchor: CGPoint(x: targetInfo.point.x, y: targetInfo.point.y + 24), scale: 1.6, delay: 0.22, now: now)
                    }
                }

                // Apply visual hit to mob or shielded/unshielded Boss
                applyVisualHit(
                    attacker: u,
                    target: targetInfo,
                    lane: lane,
                    now: now
                )
                units[idx] = u
            }
        }
    }

    private func tickShowdownBrawl(dt: Double, now: Date, engine: AutoChessEngine, battle: AutoChessBattleState) {
        guard let lane = battle.lanes.first else { return }
        let center = CGPoint(x: 640, y: 390)

        for idx in units.indices {
            var u = units[idx]
            if lane.heroVitals[u.ownerID]?.alive == false { continue }

            // Find nearest enemy unit from another team
            let enemies = units.filter { $0.teamIndex != u.teamIndex && (lane.heroVitals[$0.ownerID]?.alive ?? true) }
            if let enemy = enemies.min(by: { hypot($0.x - u.x, $0.y - u.y) < hypot($1.x - u.x, $1.y - u.y) }) {
                let dx = enemy.x - u.x
                let dy = enemy.y - u.y
                let dist = max(1, hypot(dx, dy))
                let desiredDist: CGFloat = u.isMelee ? 72 : 240
                u.facing = dx >= 0 ? 1 : -1

                if dist > desiredDist {
                    let speed: CGFloat = u.isMelee ? 92 : 55
                    u.x += (dx / dist) * speed * CGFloat(dt)
                    u.y += (dy / dist) * speed * CGFloat(dt)
                } else if !u.isMelee && dist < 130 {
                    // Kite slightly back toward arena center
                    u.x -= (dx / dist) * 32 * CGFloat(dt)
                }
                // Keep inside arena bounds
                u.x = min(1140, max(140, u.x))
                u.y = min(650, max(210, u.y))

                if now >= u.nextActAt {
                    u.nextActAt = now.addingTimeInterval(0.95 + randUnit() * 0.55)
                    u.action = .attack
                    u.actionAt = now
                    if u.isMelee { u.lungeAt = now }
                    let enemyPt = CGPoint(x: enemy.x, y: enemy.y - 36 * enemy.scale)
                    if u.isMelee {
                        appendFX(clipID: "impacts_hit_spark_10", anchor: enemyPt, scale: 1.4, delay: 0.12, now: now)
                    } else {
                        appendProjectile(
                            clipID: u.projectileClip,
                            from: CGPoint(x: u.x + u.facing * 20, y: u.y - 40),
                            to: enemyPt,
                            scale: 1.45,
                            delay: 0,
                            flight: 0.25,
                            arc: 20,
                            now: now
                        )
                    }
                    if lane.shieldActive {
                        bossHurtAt[lane.laneIndex] = now
                        shieldPhases[lane.laneIndex] = .hit(now)
                        spawnNumber("抵抗", at: CGPoint(x: center.x, y: center.y - 60), kind: .block, rank: 0, now: now)
                    } else {
                        let dmg = max(3, u.star * 4 + Int(randUnit() * 5))
                        spawnNumber("\(dmg)", at: enemyPt, kind: .damage, rank: u.star >= 4 ? 1 : 0, now: now)
                    }
                }
            }
            units[idx] = u
        }
    }

    private func pickTarget(in lane: AutoChessLaneBattle, battle: AutoChessBattleState) -> (mobID: UUID?, point: CGPoint) {
        let aliveMobs = mobs.filter { $0.laneIndex == lane.laneIndex && !$0.dead }
        if !aliveMobs.isEmpty, lane.mobHP > 0 {
            let picked = aliveMobs[Int(nextRand() % UInt64(aliveMobs.count))]
            return (picked.id, CGPoint(x: picked.x, y: picked.y - 34))
        }
        let bPos = bossPositions[lane.laneIndex] ?? CGPoint(x: 960, y: 470)
        return (nil, CGPoint(x: bPos.x, y: bPos.y - 72))
    }

    private func applyVisualHit(attacker: AutoChessUnitPose, target: (mobID: UUID?, point: CGPoint), lane: AutoChessLaneBattle, now: Date) {
        if let mobID = target.mobID, let mIdx = mobs.firstIndex(where: { $0.id == mobID }) {
            let dmg = max(4, attacker.star * 5 + Int(randUnit() * 6))
            mobs[mIdx].hurtAt = now
            mobs[mIdx].hp -= dmg
            let isCrit = attacker.star >= 4 && randUnit() < 0.28
            spawnNumber(
                isCrit ? "暴击 \(dmg * 2)" : "\(dmg)",
                at: target.point,
                kind: isCrit ? .crit : .damage,
                rank: isCrit ? 2 : (attacker.star >= 3 ? 1 : 0),
                now: now
            )

            if mobs[mIdx].hp <= 0 {
                mobs[mIdx].dead = true
                mobs[mIdx].deadAt = now
                let deathPt = CGPoint(x: mobs[mIdx].x, y: mobs[mIdx].y - 24)
                appendFX(clipID: "bomb_star_smoke", anchor: deathPt, scale: 1.45, delay: 0.12, now: now)
                // Burst 2-3 gold stars toward contributor hero!
                let starDst = units.first(where: { $0.ownerID == attacker.ownerID && $0.isHero }).map { CGPoint(x: $0.x, y: $0.y - 70) } ?? CGPoint(x: 240, y: 400)
                for k in 0..<2 {
                    let offsetFrom = CGPoint(x: deathPt.x + CGFloat(k * 14 - 7), y: deathPt.y - CGFloat(k * 10))
                    goldStars.append(AutoChessGoldStarParticle(
                        id: UUID(),
                        from: offsetFrom,
                        to: starDst,
                        startedAt: now.addingTimeInterval(Double(k) * 0.08),
                        duration: 0.65,
                        studentID: attacker.ownerID
                    ))
                }
            }
        } else {
            // Hitting Boss
            if lane.shieldActive {
                shieldPhases[lane.laneIndex] = .hit(now)
                bossHurtAt[lane.laneIndex] = now
                if randUnit() < 0.45 {
                    spawnNumber("抵抗", at: target.point, kind: .block, rank: 0, now: now)
                }
            } else {
                bossHurtAt[lane.laneIndex] = now
                let dmg = max(5, attacker.star * 6 + Int(randUnit() * 8))
                let isCrit = attacker.star >= 4 && randUnit() < 0.25
                spawnNumber(
                    isCrit ? "暴击 \(dmg * 2)" : "\(dmg)",
                    at: target.point,
                    kind: isCrit ? .crit : .damage,
                    rank: isCrit ? 2 : 1,
                    now: now
                )
            }
        }
    }

    // MARK: - Shield Quiz High-Impact Resolution

    func triggerQuizShieldBreak(
        laneIndex: Int,
        engine: AutoChessEngine,
        revivedIDs: [String],
        burstDamage: Int
    ) {
        let now = Date()
        shieldPhases[laneIndex] = .breaking(now)
        hitstopUntil = now.addingTimeInterval(0.06)
        triggerShake(amplitude: 7.0, now: now)
        triggerFlash(color: Color(red: 1.0, green: 0.90, blue: 0.42), alpha: 0.36, now: now)

        let bPos = bossPositions[laneIndex] ?? CGPoint(x: 960, y: 470)
        let bossChest = CGPoint(x: bPos.x, y: bPos.y - 84)
        bossHurtAt[laneIndex] = now

        // Full-army signature FX barrage + Astral double beam
        let laneUnits = units.filter { $0.laneIndex == laneIndex }
        for (i, u) in laneUnits.enumerated() where i < 8 {
            let clip = u.isHero ? "skybreaker_lance" : u.projectileClip
            appendProjectile(
                clipID: clip,
                from: CGPoint(x: u.x + 20, y: u.y - 44),
                to: bossChest,
                scale: 1.9,
                delay: Double(i) * 0.04,
                flight: 0.25,
                arc: 12,
                now: now
            )
        }
        appendFX(clipID: "holy_sunburst_39", anchor: bossChest, scale: 2.5, delay: 0.12, now: now)
        appendFX(clipID: "astral_meteor_rain", anchor: bPos, scale: 2.2, delay: 0.18, now: now)

        let syn = engine.activeSynergies(forTeam: engine.state.activeBattle?.lanes.first(where: { $0.laneIndex == laneIndex })?.teamIndices.first ?? 0)
        if (syn.first { $0.faction == .astral }?.tier ?? .none) >= .bronze {
            appendFX(clipID: "astral_eclipse_beam", anchor: bossChest, scale: 2.3, delay: 0.36, now: now)
        }

        let label = revivedIDs.isEmpty ? "破盾 \(burstDamage)!" : "雪耻×2 \(burstDamage)!"
        spawnNumber(label, at: CGPoint(x: bPos.x, y: bPos.y - 130), kind: .crit, rank: 2, now: now)

        for rid in revivedIDs {
            if let pos = units.first(where: { $0.ownerID == rid && $0.isHero }) {
                appendFX(clipID: "holy_blessing_17", anchor: CGPoint(x: pos.x, y: pos.y), scale: 2.1, now: now)
                spawnNumber("满血复活!", at: CGPoint(x: pos.x, y: pos.y - 88), kind: .heal, rank: 2, now: now)
            }
        }
    }

    func triggerQuizShieldRebound(laneIndex: Int, bossSpecies: String, stunnedIDs: [String]) {
        let now = Date()
        bossCastAt[laneIndex] = now
        triggerShake(amplitude: 6.5, now: now)
        triggerFlash(color: .red, alpha: 0.30, now: now)

        let counterClip: String = {
            switch bossSpecies {
            case "ruinDragon", "emberLizard": return "fire_fire_breath_5"
            case "frostPhoenix": return "ice_breath_cone"
            case "eclipseBehemoth", "crystalGolem": return "astral_eclipse_beam"
            case "thornTreant", "mushroomKing": return "thorn_root_sweep"
            default: return "shadow_dark_explosion"
            }
        }()

        let targetPt = units.first(where: { $0.laneIndex == laneIndex && $0.isHero }).map { CGPoint(x: $0.x, y: $0.y - 20) } ?? CGPoint(x: 420, y: 420)
        appendFX(clipID: counterClip, anchor: targetPt, scale: 2.2, direction: -1, now: now)

        for sid in stunnedIDs {
            if let u = units.first(where: { $0.ownerID == sid && $0.isHero }) {
                spawnNumber("蓄怒!", at: CGPoint(x: u.x, y: u.y - 82), kind: .buff, rank: 1, now: now)
            }
        }
    }

    func triggerCrossTeamInterference(fromLane: Int, toLane: Int?, banner: String) {
        let now = Date()
        activeInterTeamBanner = (banner, now)
        triggerShake(amplitude: 5.5, now: now)
        triggerFlash(color: Color.orange, alpha: 0.24, now: now)

        let src = units.first(where: { $0.laneIndex == fromLane && $0.isHero }).map { CGPoint(x: $0.x, y: $0.y - 52) }
            ?? CGPoint(x: fromLane == 0 ? 240 : 1040, y: 470)
        if let toLane, let dstBoss = bossPositions[toLane] {
            let dst = CGPoint(x: dstBoss.x, y: dstBoss.y - 70)
            for k in 0..<3 {
                appendProjectile(
                    clipID: k == 1 ? "skybreaker_lance" : "wind_thunder_bolt",
                    from: src,
                    to: dst,
                    scale: 2.0,
                    delay: Double(k) * 0.08,
                    flight: 0.36,
                    arc: 46,
                    now: now
                )
            }
            appendFX(clipID: "holy_sunburst_39", anchor: dst, scale: 2.1, delay: 0.32, now: now)
            spawnNumber("护盾强化!", at: CGPoint(x: dst.x, y: dst.y - 48), kind: .shield, rank: 1, now: now)
        }
        // Highlight leading lane with morale aura!
        for u in units where u.laneIndex == fromLane && u.isHero {
            appendFX(clipID: "holy_blessing_17", anchor: CGPoint(x: u.x, y: u.y), scale: 1.7, now: now)
            spawnNumber("狂暴+30%!", at: CGPoint(x: u.x, y: u.y - 82), kind: .buff, rank: 1, now: now)
        }
    }

    // MARK: - Helpers & Spawners

    private func desiredMobCount(battle: AutoChessBattleState, engine: AutoChessEngine) -> Int {
        if !engine.state.config.mode.isTeamMode { return 5 }
        return battle.lanes.count >= 3 ? 3 : 4
    }

    private func spawnMobWave(
        lane: AutoChessLaneBattle,
        battle: AutoChessBattleState,
        engine: AutoChessEngine,
        count: Int,
        now: Date,
        stagger: Bool
    ) {
        let pool = battle.stage >= 4 ? Self.eliteMobPool : Self.forestMobPool
        let laneBounds = laneYBounds(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        let isRightMirror = battle.kind == .standardWave && battle.lanes.count == 2 && lane.laneIndex == 1
        let mobFacing: CGFloat = isRightMirror ? 1 : -1

        let xRange: (CGFloat, CGFloat) = {
            if battle.kind == .standardWave && battle.lanes.count == 2 {
                return lane.laneIndex == 0 ? (435, 585) : (695, 845)
            }
            if battle.kind == .standardWave && battle.lanes.count >= 3 {
                switch lane.laneIndex {
                case 0: return (290, 395)
                case 1: return (705, 810)
                default: return (1120, 1225)
                }
            }
            return (780, 1120)
        }()

        for i in 0..<max(0, count) {
            let species = pool[Int(nextRand() % UInt64(pool.count))]
            let fracY = CGFloat(0.18 + 0.68 * randUnit())
            let y = laneBounds.minY + (laneBounds.maxY - laneBounds.minY) * fracY
            let targetX = xRange.0 + CGFloat(randUnit()) * (xRange.1 - xRange.0)
            let spawnOffset: CGFloat = (stagger ? 65 : 105) * (isRightMirror ? -1 : 1)
            let spawnX = min(1240, max(40, targetX + spawnOffset))
            let mobHP = max(18, (lane.mobMaxHP / max(3, desiredMobCount(battle: battle, engine: engine))))
            let delay = stagger ? Double(i) * 0.10 : Double(i) * 0.14
            mobs.append(AutoChessMobActor(
                id: UUID(),
                laneIndex: lane.laneIndex,
                species: species,
                x: spawnX,
                y: y,
                targetX: targetX,
                facing: mobFacing,
                hp: mobHP,
                maxHP: mobHP,
                enteredAt: now.addingTimeInterval(delay),
                hurtAt: nil,
                attackAt: nil,
                deadAt: nil,
                dead: false
            ))
        }
    }

    private func buildLaneUnits(
        lane: AutoChessLaneBattle,
        battle: AutoChessBattleState,
        engine: AutoChessEngine,
        now: Date
    ) -> [AutoChessUnitPose] {
        var result: [AutoChessUnitPose] = []
        let state = engine.state
        let laneHeroes = state.heroes.filter { !state.config.mode.isTeamMode || lane.teamIndices.contains($0.teamIndex) }
        let bounds = laneYBounds(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        let isTwoTeamMirror = battle.kind == .standardWave && battle.lanes.count == 2
        let isThreeTeamCols = battle.kind == .standardWave && battle.lanes.count >= 3
        let isRightMirror = isTwoTeamMirror && lane.laneIndex == 1
        let facing: CGFloat = isRightMirror ? -1 : 1
        let scale: CGFloat = {
            if battle.kind == .teamShowdown || battle.kind == .finalBoss { return 0.86 }
            if isThreeTeamCols { return 0.78 }
            if isTwoTeamMirror { return 0.90 }
            return 0.96
        }()
        let catalog = (try? GameCatalog.initial()) ?? (try! GameCatalog.initial())

        // Showdown positions teams at left/right or triangle corners!
        if battle.kind == .teamShowdown && state.config.mode.isTeamMode {
            let teams = engine.activeTeamIndices
            for (hIdx, hero) in laneHeroes.enumerated() {
                let teamPosIndex = teams.firstIndex(of: hero.teamIndex) ?? 0
                let basePt: CGPoint
                let unitFacing: CGFloat
                if teams.count >= 3 {
                    let centers = [CGPoint(x: 240, y: 360), CGPoint(x: 1020, y: 360), CGPoint(x: 640, y: 560)]
                    let c = centers[teamPosIndex % 3]
                    basePt = CGPoint(x: c.x + CGFloat((hIdx % 2) * 70 - 35), y: c.y + CGFloat((hIdx / 2) * 55))
                    unitFacing = teamPosIndex == 1 ? -1 : 1
                } else {
                    let isLeft = teamPosIndex == 0
                    basePt = CGPoint(x: isLeft ? 210 + CGFloat((hIdx % 2) * 80) : 1070 - CGFloat((hIdx % 2) * 80), y: 400 + CGFloat(hIdx % 3) * 65)
                    unitFacing = isLeft ? 1 : -1
                }
                let row = AutoChessEngine.formationRow(forClass: hero.classID)
                let hStats = engine.heroCombatStats(for: hero, synergies: engine.activeSynergies(forTeam: hero.teamIndex), catalog: catalog)
                result.append(AutoChessUnitPose(
                    id: hero.id,
                    laneIndex: lane.laneIndex,
                    teamIndex: hero.teamIndex,
                    ownerID: hero.id,
                    ownerName: hero.name,
                    isHero: true,
                    species: hero.classID,
                    classID: hero.classID,
                    star: hero.star,
                    power: hStats.attack + hStats.maxHP / 5,
                    x: basePt.x,
                    y: basePt.y,
                    scale: scale,
                    facing: unitFacing,
                    isMelee: row == .front,
                    projectileClip: projectileForClass(hero.classID),
                    nextActAt: now.addingTimeInterval(0.3 + Double(hIdx) * 0.16),
                    action: .ready
                ))
                for (mIdx, m) in engine.visibleMinions(for: hero).enumerated() {
                    let mRow = AutoChessEngine.formationRow(forMinion: m.species)
                    let mStats = engine.minionCombatStats(for: m, catalog: catalog)
                    result.append(AutoChessUnitPose(
                        id: m.id.uuidString,
                        laneIndex: lane.laneIndex,
                        teamIndex: hero.teamIndex,
                        ownerID: hero.id,
                        ownerName: hero.name,
                        isHero: false,
                        species: m.species,
                        classID: hero.classID,
                        star: m.star,
                        power: mStats.attack + mStats.maxHP / 5,
                        x: basePt.x + unitFacing * CGFloat(74 + mIdx * 36),
                        y: basePt.y + CGFloat((mIdx % 2 == 0) ? 28 : -24),
                        scale: scale * (m.star >= 3 ? 1.24 : (m.star == 2 ? 1.06 : 0.88)),
                        facing: unitFacing,
                        isMelee: mRow == .front,
                        projectileClip: projectileForMinion(m.species),
                        nextActAt: now.addingTimeInterval(0.45 + Double(mIdx) * 0.2),
                        action: .ready
                    ))
                }
            }
            return result
        }

        // Standard Solo / 2-Team Left-Right Mirror / 3-Team Side-by-Side Columns / FinalBoss
        let backHeroes = laneHeroes.filter { AutoChessEngine.formationRow(forClass: $0.classID) == .back }
        let midHeroes = laneHeroes.filter { AutoChessEngine.formationRow(forClass: $0.classID) == .mid }
        let frontHeroes = laneHeroes.filter { AutoChessEngine.formationRow(forClass: $0.classID) == .front }

        let rowXs: (back: CGFloat, mid: CGFloat, front: CGFloat) = {
            if isTwoTeamMirror {
                return isRightMirror ? (1165, 1085, 1015) : (115, 195, 265)
            }
            if isThreeTeamCols {
                switch lane.laneIndex {
                case 0: return (84, 128, 170)
                case 1: return (502, 546, 588)
                default: return (922, 966, 1008)
                }
            }
            return (175, 300, 425)
        }()

        func placeRow(_ rowHeroes: [AutoChessHero], xBase: CGFloat) {
            let count = max(1, rowHeroes.count)
            for (i, hero) in rowHeroes.enumerated() {
                let frac = Double(i + 1) / Double(count + 1)
                let hy = bounds.minY + (bounds.maxY - bounds.minY) * CGFloat(frac)
                let stepX: CGFloat = isThreeTeamCols ? 18 : (isTwoTeamMirror ? 26 : 38)
                let staggerX: CGFloat = (count <= 1 ? 0 : CGFloat(i) * stepX - CGFloat(count - 1) * stepX * 0.5) * facing
                let hx = xBase + staggerX
                let isMelee = AutoChessEngine.formationRow(forClass: hero.classID) == .front
                let hStats = engine.heroCombatStats(for: hero, synergies: engine.activeSynergies(forTeam: hero.teamIndex), catalog: catalog)
                result.append(AutoChessUnitPose(
                    id: hero.id,
                    laneIndex: lane.laneIndex,
                    teamIndex: hero.teamIndex,
                    ownerID: hero.id,
                    ownerName: hero.name,
                    isHero: true,
                    species: hero.classID,
                    classID: hero.classID,
                    star: hero.star,
                    power: hStats.attack + hStats.maxHP / 5,
                    x: hx,
                    y: hy,
                    scale: scale,
                    facing: facing,
                    isMelee: isMelee,
                    projectileClip: projectileForClass(hero.classID),
                    nextActAt: now.addingTimeInterval(0.25 + Double(result.count) * 0.14),
                    action: .ready
                ))

                let minions = engine.visibleMinions(for: hero)
                for (mIdx, m) in minions.enumerated() {
                    let mRow = AutoChessEngine.formationRow(forMinion: m.species)
                    let mStats = engine.minionCombatStats(for: m, catalog: catalog)
                    let advance: CGFloat = isThreeTeamCols
                        ? (mRow == .front ? 86 : 62)
                        : (isTwoTeamMirror ? (mRow == .front ? 128 : 96) : (mRow == .front ? 148 : 108))
                    let mX = hx + facing * (advance + CGFloat(mIdx) * (isThreeTeamCols ? 24 : 34))
                    let mSpreadY: CGFloat = minions.count == 1 ? 16 : CGFloat((mIdx - (minions.count - 1) / 2) * 42)
                    let mY = min(bounds.maxY + 8, max(bounds.minY - 8, hy + mSpreadY))
                    result.append(AutoChessUnitPose(
                        id: m.id.uuidString,
                        laneIndex: lane.laneIndex,
                        teamIndex: hero.teamIndex,
                        ownerID: hero.id,
                        ownerName: hero.name,
                        isHero: false,
                        species: m.species,
                        classID: hero.classID,
                        star: m.star,
                        power: mStats.attack + mStats.maxHP / 5,
                        x: mX,
                        y: mY,
                        // Dramatically larger star scaling: 1★ clear, 2★ hero-sized, 3★ towering beast!
                        scale: scale * (m.star >= 3 ? 1.32 : (m.star == 2 ? 1.10 : 0.92)),
                        facing: facing,
                        isMelee: mRow == .front,
                        projectileClip: projectileForMinion(m.species),
                        nextActAt: now.addingTimeInterval(0.35 + Double(mIdx) * 0.22),
                        action: .ready
                    ))
                }
            }
        }

        placeRow(backHeroes, xBase: rowXs.back)
        placeRow(midHeroes, xBase: rowXs.mid)
        placeRow(frontHeroes, xBase: rowXs.front)
        return result
    }

    private func computeHeroPositions(engine: AutoChessEngine) -> [String: CGPoint] {
        var map: [String: CGPoint] = [:]
        let heroes = engine.state.heroes
        let count = max(1, heroes.count)
        for (i, hero) in heroes.enumerated() {
            let row = AutoChessEngine.formationRow(forClass: hero.classID)
            let x: CGFloat = row == .front ? 430 : (row == .mid ? 305 : 180)
            let y: CGFloat = 415 + CGFloat(i + 1) * (175 / CGFloat(count + 1))
            map[hero.id] = CGPoint(x: x, y: y)
        }
        return map
    }

    private func laneYBounds(laneIndex: Int, laneCount: Int, kind: AutoChessBattleKind) -> (minY: CGFloat, maxY: CGFloat) {
        // ALL modes (Solo, 2-Team Left-Right Mirror, 3-Team Side-by-Side, FinalBoss) stand on ONE natural ground plane!
        if kind == .standardWave && laneCount >= 2 {
            return (410, 588)
        }
        return (392, 576)
    }

    private func bossAnchor(lane: AutoChessLaneBattle, battle: AutoChessBattleState, teamCount: Int) -> CGPoint {
        if battle.kind == .teamShowdown && teamCount >= 3 {
            return CGPoint(x: 640, y: 465)
        }
        if battle.kind == .teamShowdown {
            return CGPoint(x: 640, y: 500)
        }
        if battle.kind == .finalBoss {
            return CGPoint(x: 955, y: 585)
        }
        if battle.lanes.count == 2 {
            // Left-Right Mirror Arena: Red's Boss at center-left, Blue's Boss at center-right!
            return lane.laneIndex == 0 ? CGPoint(x: 515, y: 562) : CGPoint(x: 765, y: 562)
        }
        if battle.lanes.count >= 3 {
            // 3-Column Arena: Left / Center / Right on one unified horizon!
            let xs: [CGFloat] = [342, 758, 1176]
            return CGPoint(x: xs[min(2, lane.laneIndex)], y: 560)
        }
        return CGPoint(x: 960, y: 565)
    }

    private func projectileForClass(_ classID: String) -> String {
        switch classID {
        case "ranger", "windstalker", "scout": return "projectiles_arrow_42"
        case "elementalist", "dragonKnight", "spellblade": return "fire_fireball_47"
        case "archmage": return "wind_thunder_bolt"
        default: return "holy_orb_proj"
        }
    }

    private func projectileForMinion(_ species: String) -> String {
        switch species {
        case "goblinArcher", "stingWasp": return "projectiles_arrow_42"
        case "goblinWarlord": return "bomb_lob_proj"
        case "emberLizard", "ruinDragon": return "fire_fireball_47"
        case "goblinShaman", "eclipseBehemoth", "frostPhoenix": return "holy_orb_proj"
        default: return "projectiles_arrow_42"
        }
    }

    private func appendProjectile(clipID: String, from: CGPoint, to: CGPoint, scale: CGFloat, delay: Double, flight: Double, arc: CGFloat, now: Date) {
        if projectiles.count >= Self.maxProjectiles {
            projectiles.removeFirst(projectiles.count - Self.maxProjectiles + 1)
        }
        projectiles.append(AutoChessProjectileFX(
            id: UUID(),
            clipID: clipID,
            playedAt: now,
            from: from,
            to: to,
            pixelScale: scale,
            delay: delay,
            flight: flight,
            arc: arc
        ))
    }

    private func appendFX(clipID: String, anchor: CGPoint, scale: CGFloat, direction: CGFloat = 1, delay: Double = 0, now: Date) {
        if fxList.count >= Self.maxFX {
            fxList.removeFirst(fxList.count - Self.maxFX + 1)
        }
        fxList.append(AutoChessStageFX(
            clipID: clipID,
            playedAt: now.addingTimeInterval(delay),
            anchor: anchor,
            pixelScale: scale,
            direction: direction
        ))
    }

    private func spawnNumber(_ text: String, at point: CGPoint, kind: MeadowBattleNumber.Kind, rank: Int, now: Date) {
        if floatNumbers.count >= Self.maxNumbers {
            floatNumbers.removeFirst(floatNumbers.count - Self.maxNumbers + 1)
        }
        floatNumbers.append(AutoChessFloatNumber(
            id: UUID(),
            text: text,
            x: point.x,
            y: point.y,
            kind: kind,
            rank: rank,
            createdAt: now,
            seed: Int(nextRand() % 100)
        ))
    }

    private func triggerShake(amplitude: CGFloat, now: Date) {
        shakeAmplitude = amplitude
        shakeStartedAt = now
    }

    private func triggerFlash(color: Color, alpha: Double, now: Date) {
        flashColor = color
        flashAlpha = alpha
        flashStartedAt = now
    }

    private func pruneExpired(now: Date) {
        projectiles.removeAll { now.timeIntervalSince($0.playedAt) > $0.delay + $0.flight + 0.1 }
        fxList.removeAll { now.timeIntervalSince($0.playedAt) > 1.3 }
        floatNumbers.removeAll { now.timeIntervalSince($0.createdAt) > MeadowBattleNumber.life }
        goldStars.removeAll { now.timeIntervalSince($0.startedAt) > $0.duration + 0.1 }
        if let banner = activeInterTeamBanner, now.timeIntervalSince(banner.at) > 4.2 {
            activeInterTeamBanner = nil
        }
        mobs.removeAll { $0.dead && ($0.deadAt.map { now.timeIntervalSince($0) > MonsterVisualSpec.deathDuration + 0.2 } ?? true) }
    }
}
