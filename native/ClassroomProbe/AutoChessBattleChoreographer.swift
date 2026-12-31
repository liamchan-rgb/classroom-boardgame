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
    var depthJitter: Double
    var facing: CGFloat // -1 facing left (standard), +1 facing right (2-team right half mirror)
    var hp: Int
    var maxHP: Int
    var enteredAt: Date
    var hurtAt: Date?
    var attackAt: Date?
    var deadAt: Date?
    var dead: Bool
    var isIntruder: Bool = false
    var lockedUnitID: String? = nil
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
    let row: AutoChessFormationRow
    let star: Int
    let power: Int
    var x: CGFloat
    var y: CGFloat
    var homeY: CGFloat
    var rowStaggerX: CGFloat
    var scale: CGFloat
    var facing: CGFloat // +1 right, -1 left
    var isMelee: Bool
    var moveSpeedNorm: Double
    var meleeSlotIndex: Int
    var motion: AutoChessUnitMotionState = .holding
    var isMoving: Bool = false
    var movePhase: Double = 0
    var lockedMobID: UUID? = nil
    var projectileClip: String
    var nextActAt: Date
    var lungeAt: Date?
    var chargeFlashAt: Date?
    var lastDustAt: Date = .distantPast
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

/// Knocked-out monster tumbling high OVER a team dividing barrier into a rival arena!
struct AutoChessFlyingMob: Identifiable, Equatable {
    let id: UUID
    let species: String
    let from: CGPoint
    let to: CGPoint
    let fromLane: Int
    let toLane: Int
    let dividerIndex: Int
    let bonusHP: Int
    let startedAt: Date
    let duration: Double
    let arcHeight: CGFloat
    let spins: Double
    var crossedBarrier: Bool = false
    var landed: Bool = false
}

/// Whimsical pixel gadget leaping from the shared border mystery crate into its target lane.
struct AutoChessFlyingGadget: Identifiable, Equatable {
    let id: UUID
    let gadget: AutoChessGadgetKind
    let spriteName: String
    let label: String
    let from: CGPoint
    let to: CGPoint
    let dividerIndex: Int
    let startedAt: Date
    let duration: Double
    let arcHeight: CGFloat
    var crossedBarrier: Bool = false
}

/// Scorch / impact crater left briefly where a flung monster or prank bomb slams into the ground.
struct AutoChessGroundCrater: Identifiable, Equatable {
    let id: UUID
    let x: CGFloat
    let y: CGFloat
    let scale: CGFloat
    let createdAt: Date
    let tint: Color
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
    static let maxProjectiles = 36
    static let maxFX = 44
    static let maxNumbers = 18

    @Published var units: [AutoChessUnitPose] = []
    @Published var mobs: [AutoChessMobActor] = []
    @Published var projectiles: [AutoChessProjectileFX] = []
    @Published var fxList: [AutoChessStageFX] = []
    @Published var floatNumbers: [AutoChessFloatNumber] = []
    @Published var goldStars: [AutoChessGoldStarParticle] = []
    @Published var shieldPhases: [Int: AutoChessShieldVisualPhase] = [:]
    @Published var bossPositions: [Int: CGPoint] = [:]
    @Published var bossFocusPos: [Int: CGPoint] = [:]
    @Published var bossLungeAt: [Int: Date] = [:]
    @Published var bossEnteredAt: [Int: Date] = [:]
    @Published var bossHurtAt: [Int: Date] = [:]
    @Published var bossCastAt: [Int: Date] = [:]
    @Published var bossCompletedAt: [Int: Date] = [:]
    @Published var unitTargetPos: [String: CGPoint] = [:]
    @Published var mobTargetPos: [UUID: CGPoint] = [:]
    @Published var lastCritAt: Date = .distantPast
    @Published var lastShieldBreakAt: Date = .distantPast
    @Published var lastCameraPunchAt: Date = .distantPast
    @Published var lastCameraPunchStrength: Float = 0
    @Published var showdownChestOpen = false
    @Published var activeInterTeamBanner: (text: String, at: Date)? = nil
    @Published var flyingMobs: [AutoChessFlyingMob] = []
    @Published var flyingGadgets: [AutoChessFlyingGadget] = []
    @Published var craters: [AutoChessGroundCrater] = []
    @Published var barrierFlashAt: [Int: Date] = [:]
    @Published var crateBurstAt: (dividerIndex: Int, at: Date)? = nil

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
    private var lastBossAutoActAt: [Int: Date] = [:]
    private var lastBossFocusSwitchAt: [Int: Date] = [:]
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
        bossFocusPos = [:]
        bossLungeAt = [:]
        bossEnteredAt = [:]
        bossHurtAt = [:]
        bossCastAt = [:]
        bossCompletedAt = [:]
        unitTargetPos = [:]
        mobTargetPos = [:]
        lastBossAutoActAt = [:]
        lastBossFocusSwitchAt = [:]
        lastCritAt = .distantPast
        lastShieldBreakAt = .distantPast
        lastCameraPunchAt = .distantPast
        lastCameraPunchStrength = 0
        groundPrep = nil
        showdownChestOpen = false
        activeInterTeamBanner = nil
        flyingMobs = []
        flyingGadgets = []
        craters = []
        barrierFlashAt = [:]
        crateBurstAt = nil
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
        bossFocusPos = [:]
        bossLungeAt = [:]
        bossEnteredAt = [:]
        bossHurtAt = [:]
        bossCastAt = [:]
        bossCompletedAt = [:]
        unitTargetPos = [:]
        mobTargetPos = [:]
        lastBossAutoActAt = [:]
        lastBossFocusSwitchAt = [:]
        showdownChestOpen = false
        flyingMobs = []
        flyingGadgets = []
        craters = []
        barrierFlashAt = [:]
        crateBurstAt = nil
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
                    appendFX(clipID: "astral_dome_barrier", anchor: CGPoint(x: u.x, y: u.y), scale: 1.02 * u.scale, delay: 0.1, ownerUnitID: u.id, now: now)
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
                        appendFX(clipID: "boss_slam_wave", anchor: bPos, scale: 2.3, direction: -1, now: now)
                        appendFX(clipID: "shadow_dark_explosion", anchor: bPos, scale: 2.2, direction: -1, now: now)
                        appendFX(clipID: "impacts_heavy_landing_34", anchor: bPos, scale: 2.0, direction: -1, now: now)
                        triggerShake(amplitude: 5.5, now: now)
                        triggerCameraPunch(0.95, now: now)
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
            tickCrossLaneFlight(now: now, engine: engine, battle: battle)
        }

        // Prune & enforce hard caps
        pruneExpired(now: now)
    }

    // MARK: - Normalized Lane Coordinate Projection (Shared with Stage Row Cues)

    /// One-point perspective divider X coordinate anchored on the walkable ground plane (`y = 332...616`).
    /// For 2-team mode, the seam runs straight down the camera centerline (`x = 640`) while widening toward the foreground.
    /// For 3-team mode, the left & right seams diverge gracefully outward toward the camera from the vanishing horizon `(640, 145)`.
    nonisolated static func dividerX(index: Int, laneCount: Int, atY y: CGFloat = 446) -> CGFloat {
        if laneCount <= 2 { return 640 }
        let t = min(1.1, max(-0.2, (y - 332.0) / (616.0 - 332.0)))
        if index == 0 {
            return 456.0 + (408.0 - 456.0) * t
        }
        return 824.0 + (872.0 - 824.0) * t
    }

    static func laneSpan(laneIndex: Int, laneCount: Int, kind: AutoChessBattleKind) -> (rearX: CGFloat, enemyEdgeX: CGFloat, facing: CGFloat) {
        if kind == .standardWave && laneCount == 2 {
            // Left-Right Symmetric Mirror flanking the perspective stone boundary seam at x = 640
            return laneIndex == 0 ? (66, 566, 1) : (1214, 714, -1)
        }
        if kind == .standardWave && laneCount >= 3 {
            // 3 Side-by-Side Columns respecting the subtly angled perspective seams (~436 / ~844 at mid-ground y = 446)
            switch laneIndex {
            case 0: return (40, 384, 1)
            case 1: return (474, 804, 1)
            default: return (896, 1236, 1)
            }
        }
        return (115, 1045, 1)
    }

    static func projectDepth(_ depthX: Double, laneIndex: Int, laneCount: Int, kind: AutoChessBattleKind) -> CGFloat {
        let span = laneSpan(laneIndex: laneIndex, laneCount: laneCount, kind: kind)
        let clamped = CGFloat(min(0.98, max(0.02, depthX)))
        return span.rearX + (span.enemyEdgeX - span.rearX) * clamped
    }

    func snapUnitsToEngineForAudit(engine: AutoChessEngine, now: Date = Date()) {
        guard let battle = engine.state.activeBattle else { return }
        for lane in battle.lanes {
            let span = Self.laneSpan(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let bounds = laneYBounds(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let bossBase = bossAnchor(lane: lane, battle: battle, teamCount: engine.state.config.mode.teamCount)
            if battle.kind != .teamShowdown {
                let bossDepth = max(0.56, lane.enemyFrontX)
                bossPositions[lane.laneIndex] = CGPoint(
                    x: Self.projectDepth(bossDepth, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind),
                    y: bossBase.y
                )
            }
            let bPos = bossPositions[lane.laneIndex] ?? bossBase
            for mIdx in mobs.indices where mobs[mIdx].laneIndex == lane.laneIndex && !mobs[mIdx].dead {
                let target = clampMobX(
                    Self.projectDepth(lane.enemyFrontX + mobs[mIdx].depthJitter, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind),
                    laneIndex: lane.laneIndex,
                    laneCount: battle.lanes.count,
                    kind: battle.kind
                )
                mobs[mIdx].x = target
                mobs[mIdx].targetX = target
            }
            let laneMelees = units.filter { $0.laneIndex == lane.laneIndex && $0.isMelee }
            let meleeCount = max(1, laneMelees.count)
            let isTwoTeam = battle.kind == .standardWave && battle.lanes.count == 2
            let isThreeTeam = battle.kind == .standardWave && battle.lanes.count >= 3
            let bossRadius: CGFloat = battle.kind == .finalBoss ? 146 : (isThreeTeam ? 66 : (isTwoTeam ? 90 : 126))

            for idx in units.indices where units[idx].laneIndex == lane.laneIndex {
                var u = units[idx]
                if let engPos = lane.unitPositions[u.id] {
                    u.motion = engPos.motion
                    let projX = Self.projectDepth(engPos.depthX, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
                    if u.isMelee {
                        if u.motion == .engaged && lane.mobHP <= 0 {
                            let arcT: CGFloat = meleeCount <= 1 ? 0 : (CGFloat(u.meleeSlotIndex) / CGFloat(meleeCount - 1)) * 2 - 1
                            let arcBack = (1.0 - sqrt(max(0.12, 1.0 - arcT * arcT * 0.78))) * (isThreeTeam ? 24 : 52)
                            u.x = bPos.x - span.facing * (bossRadius - arcBack)
                            let spreadY: CGFloat = battle.kind == .finalBoss ? 134 : (isThreeTeam ? 76 : (isTwoTeam ? 96 : 124))
                            u.y = min(bounds.maxY, max(bounds.minY, bPos.y - 44 + arcT * spreadY))
                            u.action = .attack
                            u.actionAt = now.addingTimeInterval(-0.22)
                            u.isMoving = false
                        } else if u.motion == .engaged, let mob = nearestAliveMob(for: u, in: lane.laneIndex) {
                            let contact = (isThreeTeam ? 48 : (isTwoTeam ? 60 : 72)) * max(0.80, min(1.12, u.scale)) + CGFloat((u.meleeSlotIndex % 2) * 18)
                            u.x = mob.x - span.facing * contact
                            u.y = min(bounds.maxY, max(bounds.minY, mob.y + CGFloat((u.meleeSlotIndex % 3) - 1) * 44))
                            u.action = .attack
                            u.actionAt = now.addingTimeInterval(-0.22)
                            u.isMoving = false
                        } else {
                            u.x = projX + u.rowStaggerX
                            u.y = u.homeY
                            u.isMoving = (u.motion == .advancing)
                            u.movePhase = Double(u.meleeSlotIndex) * 1.4 + 0.9
                        }
                    } else {
                        u.x = projX + u.rowStaggerX
                        u.y = u.homeY
                        u.isMoving = false
                    }
                }
                units[idx] = u
            }
            separateLaneUnits(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind, bounds: bounds, aliveOnlyIn: lane)

            // Populate true ground-plane target positions so offscreen audits reflect 360° target tracking!
            let aliveLaneUnits = units.filter { $0.laneIndex == lane.laneIndex && isPoseAlive($0, in: lane) }
            let aliveLaneMobs = mobs.filter { $0.laneIndex == lane.laneIndex && !$0.dead }
            if let bossTarget = aliveLaneUnits.min(by: { lhs, rhs in
                if lhs.isMelee != rhs.isMelee { return lhs.isMelee && !rhs.isMelee }
                return hypot(lhs.x - bPos.x, lhs.y - bPos.y) < hypot(rhs.x - bPos.x, rhs.y - bPos.y)
            }) {
                bossFocusPos[lane.laneIndex] = CGPoint(x: bossTarget.x, y: bossTarget.y)
            }
            for mIdx in mobs.indices where mobs[mIdx].laneIndex == lane.laneIndex && !mobs[mIdx].dead {
                let m = mobs[mIdx]
                if let tu = aliveLaneUnits.min(by: { hypot($0.x - m.x, $0.y - m.y) < hypot($1.x - m.x, $1.y - m.y) }) {
                    mobs[mIdx].lockedUnitID = tu.id
                    mobs[mIdx].facing = tu.x >= m.x ? 1 : -1
                    mobTargetPos[m.id] = CGPoint(x: tu.x, y: tu.y)
                }
            }
            for idx in units.indices where units[idx].laneIndex == lane.laneIndex {
                guard isPoseAlive(units[idx], in: lane) else { continue }
                let u = units[idx]
                if battle.kind == .teamShowdown {
                    if let rival = units.filter({ $0.teamIndex != u.teamIndex && isPoseAlive($0, in: lane) })
                        .min(by: { hypot($0.x - u.x, $0.y - u.y) < hypot($1.x - u.x, $1.y - u.y) }) {
                        units[idx].facing = rival.x >= u.x ? 1 : -1
                        unitTargetPos[u.id] = CGPoint(x: rival.x, y: rival.y)
                    }
                } else if lane.mobHP > 0, let mob = aliveLaneMobs.min(by: { hypot($0.x - u.x, $0.y - u.y) < hypot($1.x - u.x, $1.y - u.y) }) {
                    units[idx].lockedMobID = mob.id
                    units[idx].facing = mob.x >= u.x ? 1 : -1
                    unitTargetPos[u.id] = CGPoint(x: mob.x, y: mob.y)
                } else {
                    units[idx].facing = bPos.x >= u.x ? 1 : -1
                    unitTargetPos[u.id] = CGPoint(x: bPos.x, y: bPos.y)
                }
            }
        }
    }

    private func tickStandardLanes(dt: Double, now: Date, engine: AutoChessEngine, battle: AutoChessBattleState) {
        let isTwoTeamMirror = battle.kind == .standardWave && battle.lanes.count == 2
        let isThreeTeamCols = battle.kind == .standardWave && battle.lanes.count >= 3

        for lane in battle.lanes where !lane.completed && !lane.failed {
            let teamIdx = lane.teamIndices.first ?? 0
            let syn = engine.activeSynergies(forTeam: teamIdx)
            let beastTier = syn.first { $0.faction == .beast }?.tier ?? .none
            let forestTier = syn.first { $0.faction == .forest }?.tier ?? .none
            let flameTier = syn.first { $0.faction == .flame }?.tier ?? .none
            let span = Self.laneSpan(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let spanLen = abs(span.enemyEdgeX - span.rearX)
            let bounds = laneYBounds(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let baseFacing = span.facing

            // Smoothly anchor Boss to engine enemyFrontX so an unscreened backline visibly sees the Boss close in.
            let defaultBoss = bossAnchor(lane: lane, battle: battle, teamCount: engine.state.config.mode.teamCount)
            let bossDepth = max(0.46, lane.enemyFrontX)
            let desiredBossX = Self.projectDepth(bossDepth, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let curBoss = bossPositions[lane.laneIndex] ?? defaultBoss
            let bossDx = desiredBossX - curBoss.x
            let bossStep = CGFloat(130.0 * dt)
            let nextBossX = abs(bossDx) <= bossStep ? desiredBossX : curBoss.x + (bossDx > 0 ? bossStep : -bossStep)
            let bPos = CGPoint(x: nextBossX, y: defaultBoss.y)
            bossPositions[lane.laneIndex] = bPos

            // Dynamic Boss target tracking + rotating focus across surrounding heroes!
            if lane.mobHP <= 0 && !lane.completed {
                let aliveUnits = units.filter { $0.laneIndex == lane.laneIndex && isPoseAlive($0, in: lane) }
                let engagedAttackers = aliveUnits.filter { $0.isMelee && $0.motion == .engaged }
                let candidates = engagedAttackers.isEmpty ? aliveUnits.filter { $0.isHero } : engagedAttackers
                let switchElapsed = now.timeIntervalSince(lastBossFocusSwitchAt[lane.laneIndex] ?? .distantPast)
                let focusUnit: AutoChessUnitPose?
                if !candidates.isEmpty && (switchElapsed >= 2.2 || bossFocusPos[lane.laneIndex] == nil) {
                    let pickIdx = Int(nextRand() % UInt64(candidates.count))
                    focusUnit = candidates[pickIdx]
                    lastBossFocusSwitchAt[lane.laneIndex] = now
                } else {
                    focusUnit = (engagedAttackers.isEmpty ? aliveUnits : engagedAttackers).min { lhs, rhs in
                        if lhs.isMelee != rhs.isMelee { return lhs.isMelee && !rhs.isMelee }
                        return hypot(lhs.x - bPos.x, lhs.y - bPos.y) < hypot(rhs.x - bPos.x, rhs.y - bPos.y)
                    }
                }
                if let fu = focusUnit {
                    let targetPt = CGPoint(x: fu.x, y: fu.y)
                    let prev = bossFocusPos[lane.laneIndex] ?? targetPt
                    let lerp = CGFloat(min(1.0, dt * 8.5))
                    bossFocusPos[lane.laneIndex] = CGPoint(
                        x: prev.x + (targetPt.x - prev.x) * lerp,
                        y: prev.y + (targetPt.y - prev.y) * lerp
                    )
                }
                let lastAuto = lastBossAutoActAt[lane.laneIndex] ?? .distantPast
                let lastCast = bossCastAt[lane.laneIndex] ?? .distantPast
                let cadence = 2.1 + randUnit() * 0.7
                if now.timeIntervalSince(lastAuto) >= cadence && now.timeIntervalSince(lastCast) >= 1.6 {
                    lastBossAutoActAt[lane.laneIndex] = now
                    bossCastAt[lane.laneIndex] = now
                    bossLungeAt[lane.laneIndex] = now
                    let aimPt = bossFocusPos[lane.laneIndex] ?? CGPoint(x: bPos.x - baseFacing * 240, y: bPos.y - 30)
                    let dir: CGFloat = aimPt.x >= bPos.x ? 1 : -1
                    appendFX(clipID: "boss_slam_wave", anchor: bPos, scale: battle.lanes.count >= 3 ? 1.55 : 2.15, direction: dir, delay: 0.34, now: now)
                    if lane.shieldActive {
                        triggerCameraPunch(0.38, now: now)
                        triggerShake(amplitude: 2.6, now: now)
                    } else {
                        let sp = lane.bossSpecies
                        let skillClip: String = {
                            if sp == "ruinDragon" || sp == "emberLizard" { return "fire_fire_breath_5" }
                            if sp == "frostPhoenix" { return "ice_breath_cone" }
                            if sp == "thornTreant" || sp == "mushroomKing" { return "thorn_root_sweep" }
                            return "shadow_dark_explosion"
                        }()
                        let originPt = CGPoint(x: bPos.x + dir * 40, y: bPos.y - 72)
                        appendFX(clipID: skillClip, anchor: originPt, scale: battle.lanes.count >= 3 ? 1.25 : 1.7, direction: dir, delay: 0.32, target: aimPt, now: now)
                        triggerCameraPunch(0.55, now: now)
                        triggerShake(amplitude: 3.4, now: now)
                    }
                }
            }

            // Periodic Forest heal bloom every 3.0s
            if forestTier >= .bronze {
                let lastHeal = lastForestHealAt[lane.laneIndex] ?? .distantPast
                if now.timeIntervalSince(lastHeal) >= 3.0 {
                    lastForestHealAt[lane.laneIndex] = now
                    for u in units where u.laneIndex == lane.laneIndex && u.isHero && u.motion != .defeated {
                        appendFX(clipID: "elder_tree_bloom", anchor: CGPoint(x: u.x, y: u.y), scale: 1.35 * u.scale, ownerUnitID: u.id, now: now)
                        spawnNumber("+\(max(2, u.star * 2))", at: CGPoint(x: u.x, y: u.y - 68 * u.scale), kind: .heal, rank: 0, now: now)
                    }
                }
            }

            // Advance active mobs coherently synced to engine `lane.enemyFrontX` + dynamic target locking!
            let aliveLaneUnitsForMobs = units.filter { $0.laneIndex == lane.laneIndex && isPoseAlive($0, in: lane) }
            for idx in mobs.indices where mobs[idx].laneIndex == lane.laneIndex && !mobs[idx].dead {
                let rawTarget = Self.projectDepth(
                    lane.enemyFrontX + mobs[idx].depthJitter,
                    laneIndex: lane.laneIndex,
                    laneCount: battle.lanes.count,
                    kind: battle.kind
                )
                let clampedTarget = clampMobX(rawTarget, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
                mobs[idx].targetX = clampedTarget
                let dx = clampedTarget - mobs[idx].x
                if abs(dx) > 2.5 {
                    let step = CGFloat(max(85.0, Double(spanLen) * 0.28) * dt)
                    mobs[idx].x += dx > 0 ? min(step, dx) : max(-step, dx)
                } else if lane.frontlineHolding && randUnit() < 0.032 {
                    mobs[idx].attackAt = now
                }
                // Resolve mob's locked unit (prefer alive existing lock, else engaged opponent targeting this mob, else nearest alive unit)
                let m = mobs[idx]
                let targetUnit: AutoChessUnitPose? = {
                    if let lid = m.lockedUnitID, let keep = aliveLaneUnitsForMobs.first(where: { $0.id == lid }) {
                        return keep
                    }
                    if let duelist = aliveLaneUnitsForMobs.first(where: { $0.motion == .engaged && $0.lockedMobID == m.id }) {
                        return duelist
                    }
                    return aliveLaneUnitsForMobs.min { hypot($0.x - m.x, $0.y - m.y) < hypot($1.x - m.x, $1.y - m.y) }
                }()
                if let tu = targetUnit {
                    mobs[idx].lockedUnitID = tu.id
                    mobs[idx].facing = tu.x >= m.x ? 1 : -1
                    mobTargetPos[m.id] = CGPoint(x: tu.x, y: tu.y)
                } else {
                    mobTargetPos.removeValue(forKey: m.id)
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

            // Drive continuous movement + range-gated hero & minion attacks.
            let moraleFactor = lane.moraleBoostRemaining > 0 ? 0.72 : 1.0
            let giantFactor = lane.giantBoostRemaining > 0 ? 0.80 : 1.0
            let chillFactor = lane.chillRemaining > 0 ? 1.38 : 1.0
            let speedFactor = (beastTier >= .silver ? 0.72 : (beastTier >= .bronze ? 0.85 : 1.0)) * moraleFactor * giantFactor * chillFactor
            let laneUnitIndices = units.indices.filter { units[$0].laneIndex == lane.laneIndex }
            let aliveMeleeCount = max(1, laneUnitIndices.filter { idx in
                let unit = units[idx]
                return unit.isMelee && isPoseAlive(unit, in: lane)
            }.count)
            let bossRadius: CGFloat = battle.kind == .finalBoss ? 146 : (isThreeTeamCols ? 66 : (isTwoTeamMirror ? 90 : 126))
            var aliveMeleeRank = 0

            for idx in laneUnitIndices {
                var u = units[idx]
                guard isPoseAlive(u, in: lane) else {
                    u.motion = .defeated
                    u.isMoving = false
                    u.lockedMobID = nil
                    units[idx] = u
                    continue
                }

                let engPos = lane.unitPositions[u.id]
                let prevMotion = u.motion
                let syncedMotion = engPos?.motion ?? (u.isMelee ? .advancing : .holding)
                u.motion = syncedMotion
                if u.isMelee && syncedMotion == .engaged && prevMotion != .engaged {
                    u.nextActAt = min(u.nextActAt, now.addingTimeInterval(0.10))
                }
                let engX = Self.projectDepth(
                    engPos?.depthX ?? u.row.deployDepth,
                    laneIndex: lane.laneIndex,
                    laneCount: battle.lanes.count,
                    kind: battle.kind
                )
                let visualEngX = engX + u.rowStaggerX

                let destX: CGFloat
                let destY: CGFloat
                var meleeTarget: (mobID: UUID?, point: CGPoint)? = nil

                if u.isMelee {
                    let rank = aliveMeleeRank
                    aliveMeleeRank += 1
                    let arcT: CGFloat = aliveMeleeCount <= 1 ? 0 : (CGFloat(rank) / CGFloat(aliveMeleeCount - 1)) * 2 - 1

                    if lane.mobHP > 0, let mob = resolveLockedMob(for: &u, in: lane.laneIndex) {
                        let contactDist = (isThreeTeamCols ? 48 : (isTwoTeamMirror ? 60 : 72)) * max(0.80, min(1.12, u.scale)) + CGFloat((rank % 2) * 18)
                        let flankY = CGFloat((rank % 3) - 1) * 44
                        let mobContactX = mob.x - baseFacing * contactDist
                        let mobContactY = min(bounds.maxY, max(bounds.minY, mob.y + flankY))
                        if syncedMotion == .engaged {
                            destX = mobContactX
                        } else {
                            // Keep stagger offset while advancing so melee units never step backward on frame 1!
                            destX = baseFacing > 0 ? min(visualEngX, mobContactX) : max(visualEngX, mobContactX)
                        }
                        let blendY: CGFloat = syncedMotion == .engaged ? 1.0 : 0.72
                        destY = u.homeY + (mobContactY - u.homeY) * blendY
                        u.facing = (mob.x - u.x) >= 0 ? 1 : -1
                        meleeTarget = (mob.id, CGPoint(x: mob.x - u.facing * 12, y: mob.y - 34))
                    } else {
                        u.lockedMobID = nil
                        let arcBack = (1.0 - sqrt(max(0.12, 1.0 - arcT * arcT * 0.78))) * (isThreeTeamCols ? 24 : 52)
                        let bossContactX = bPos.x - baseFacing * (bossRadius - arcBack)
                        let bossSpreadY: CGFloat = battle.kind == .finalBoss ? 134 : (isThreeTeamCols ? 76 : (isTwoTeamMirror ? 96 : 124))
                        let bossContactY = min(bounds.maxY, max(bounds.minY, bPos.y - 44 + arcT * bossSpreadY))
                        if syncedMotion == .engaged {
                            destX = bossContactX
                        } else {
                            destX = baseFacing > 0 ? min(visualEngX, bossContactX) : max(visualEngX, bossContactX)
                        }
                        let blendY: CGFloat = syncedMotion == .engaged ? 1.0 : 0.65
                        destY = u.homeY + (bossContactY - u.homeY) * blendY
                        u.facing = (bPos.x - u.x) >= 0 ? 1 : -1
                        meleeTarget = (nil, CGPoint(x: bPos.x - u.facing * (bossRadius * 0.42), y: bossContactY - 38))
                    }
                } else {
                    destX = visualEngX
                    destY = u.homeY
                    if lane.mobHP > 0, let locked = resolveLockedMob(for: &u, in: lane.laneIndex) {
                        u.facing = (locked.x - u.x) >= 0 ? 1 : -1
                    } else {
                        u.lockedMobID = nil
                        u.facing = (bPos.x - u.x) >= 0 ? 1 : -1
                    }
                }

                // Update true ground-plane target pos EVERY tick (before range gate) so 360° yaw tracks smoothly during movement & idle!
                if lane.mobHP > 0, let locked = u.lockedMobID.flatMap({ id in mobs.first(where: { $0.id == id && !$0.dead }) }) {
                    unitTargetPos[u.id] = CGPoint(x: locked.x, y: locked.y)
                    u.facing = (locked.x - u.x) >= 0 ? 1 : -1
                } else {
                    unitTargetPos[u.id] = CGPoint(x: bPos.x, y: bPos.y)
                    u.facing = (bPos.x - u.x) >= 0 ? 1 : -1
                }

                let dx = destX - u.x
                let dy = destY - u.y
                let distToDest = hypot(dx, dy)
                let basePxSpeed = max(185.0, Double(spanLen) * u.moveSpeedNorm * (lane.moraleBoostRemaining > 0 ? 2.25 : 1.95))
                let moveStep = CGFloat(basePxSpeed * dt)
                if distToDest > 2.0 {
                    let ratio = min(1.0, moveStep / distToDest)
                    u.x += dx * ratio
                    u.y += dy * ratio
                } else {
                    u.x = destX
                    u.y = destY
                }

                let remainingDist = hypot(destX - u.x, destY - u.y)
                u.isMoving = u.isMelee ? (syncedMotion == .advancing || remainingDist > 8) : (remainingDist > 9)
                if u.isMoving {
                    u.movePhase += dt * (u.isMelee ? 15.5 : 10.5)
                    if u.isMelee && now.timeIntervalSince(u.lastDustAt) >= 0.28 {
                        u.lastDustAt = now
                        appendFX(
                            clipID: "wind_dash_step",
                            anchor: CGPoint(x: u.x - u.facing * 18 * u.scale, y: u.y - 4),
                            scale: 0.75 * u.scale,
                            direction: u.facing,
                            now: now
                        )
                    }
                }

                // STRICT range gating: melee units NEVER air-slash while running into contact!
                let canSwing: Bool
                if u.isMelee {
                    canSwing = (syncedMotion == .engaged) && remainingDist <= 28
                } else {
                    canSwing = (syncedMotion == .holding || syncedMotion == .exposed)
                }
                guard canSwing, now >= u.nextActAt else {
                    units[idx] = u
                    continue
                }

                let exposedSlow = syncedMotion == .exposed ? 1.32 : 1.0
                let interval = (u.isMelee ? 1.08 : 1.05) * speedFactor * exposedSlow + randUnit() * 0.40
                u.nextActAt = now.addingTimeInterval(interval)
                u.action = .attack
                u.actionAt = now
                if u.isMelee {
                    u.lungeAt = now
                }

                let targetInfo = meleeTarget ?? pickTarget(in: lane, near: u, battle: battle)
                if let mID = targetInfo.mobID, let lockedMob = mobs.first(where: { $0.id == mID }) {
                    unitTargetPos[u.id] = CGPoint(x: lockedMob.x, y: lockedMob.y)
                } else {
                    unitTargetPos[u.id] = CGPoint(x: bPos.x, y: bPos.y)
                }
                let shooterChest = CGPoint(x: u.x + u.facing * 26 * u.scale, y: u.y - 44 * u.scale)
                let isRangerClass = (u.classID == "ranger" || u.classID == "windstalker" || u.classID == "scout") && u.isHero

                if !u.isMelee {
                    // Slight cast-step / bow-recoil pulse on every ranged shot!
                    u.lungeAt = now
                    let count = (u.isHero && u.star >= 4) || (!u.isHero && u.star >= 3) ? 3 : 1
                    if isRangerClass || u.projectileClip.contains("arrow") {
                        appendFX(clipID: "ranger_muzzle_flash", anchor: shooterChest, scale: 1.0 * u.scale, direction: u.facing, delay: 0.04, now: now)
                    } else {
                        appendFX(clipID: "mage_cast_circle", anchor: CGPoint(x: u.x, y: u.y), scale: 1.25 * u.scale, direction: u.facing, delay: 0.0, ownerUnitID: u.id, now: now)
                    }
                    let flightDur = isRangerClass ? 0.32 : 0.36
                    for k in 0..<count {
                        let spreadY = count == 1 ? 0 : CGFloat(k - 1) * 26
                        let dst = CGPoint(x: targetInfo.point.x, y: targetInfo.point.y + spreadY)
                        appendProjectile(
                            clipID: u.projectileClip,
                            from: shooterChest,
                            to: dst,
                            scale: (isRangerClass ? 1.65 : 1.75) * u.scale,
                            delay: Double(k) * 0.06,
                            flight: flightDur,
                            arc: u.projectileClip == "bomb_lob_proj" ? 54 : (isRangerClass ? 18 : 24),
                            now: now
                        )
                    }
                    appendFX(clipID: "impacts_hit_spark_10", anchor: targetInfo.point, scale: 1.35 * u.scale, direction: u.facing, delay: flightDur - 0.04, now: now)
                } else {
                    let slashPt = CGPoint(x: (u.x + targetInfo.point.x) * 0.5, y: (u.y - 36 * u.scale + targetInfo.point.y) * 0.5)
                    appendFX(clipID: "melee_slash_arc", anchor: slashPt, scale: 1.55 * u.scale, direction: u.facing, delay: 0.14, target: targetInfo.point, now: now)
                    appendFX(clipID: "impacts_hit_spark_10", anchor: targetInfo.point, scale: 1.50 * u.scale, direction: u.facing, delay: 0.18, now: now)
                }

                if flameTier >= .bronze {
                    let count = (volleyCounter[lane.laneIndex] ?? 0) + 1
                    volleyCounter[lane.laneIndex] = count
                    if count % 6 == 0 {
                        appendFX(clipID: "fire_flame_pillar", anchor: CGPoint(x: targetInfo.point.x, y: targetInfo.point.y + 24), scale: 1.6, delay: 0.22, now: now)
                    }
                }

                applyVisualHit(
                    attacker: u,
                    target: targetInfo,
                    lane: lane,
                    now: now
                )
                units[idx] = u
            }
            separateLaneUnits(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind, bounds: bounds, aliveOnlyIn: lane)
        }
    }

    /// Soft 2-pass elliptical separation preventing heroes & minions from visually overlapping hats/bodies/nameplates.
    private func separateLaneUnits(
        laneIndex: Int,
        laneCount: Int,
        kind: AutoChessBattleKind,
        bounds: (minY: CGFloat, maxY: CGFloat),
        aliveOnlyIn lane: AutoChessLaneBattle
    ) {
        let isThree = kind == .standardWave && laneCount >= 3
        let isTwo = kind == .standardWave && laneCount == 2
        let minX: CGFloat = isThree ? 40 : (isTwo ? 52 : 74)
        let minY: CGFloat = isThree ? 40 : (isTwo ? 48 : 64)
        let span = Self.laneSpan(laneIndex: laneIndex, laneCount: laneCount, kind: kind)
        let xLo = min(span.rearX, span.enemyEdgeX) - (isThree ? 6 : 16)
        let xHi = max(span.rearX, span.enemyEdgeX) + (isThree ? 12 : 40)
        let activeIndices = units.indices.filter { units[$0].laneIndex == laneIndex && isPoseAlive(units[$0], in: lane) }
        guard activeIndices.count >= 2 else { return }

        for _ in 0..<2 {
            for aPos in 0..<(activeIndices.count - 1) {
                let ia = activeIndices[aPos]
                for bPos in (aPos + 1)..<activeIndices.count {
                    let ib = activeIndices[bPos]
                    let dx = units[ib].x - units[ia].x
                    let dy = units[ib].y - units[ia].y
                    let nx = dx / max(1, minX)
                    let ny = dy / max(1, minY)
                    let d = hypot(nx, ny)
                    if d < 1.0 {
                        let safeD = max(0.05, d)
                        let push = (1.0 - safeD) * 0.45
                        let dirX: CGFloat = d < 0.05 ? ((aPos % 2 == 0) ? -0.6 : 0.6) : (nx / safeD)
                        let dirY: CGFloat = d < 0.05 ? ((bPos % 2 == 0) ? 0.8 : -0.8) : (ny / safeD)
                        let shiftX = dirX * push * minX
                        let shiftY = dirY * push * minY
                        units[ia].x = min(xHi, max(xLo, units[ia].x - shiftX))
                        units[ia].y = min(bounds.maxY, max(bounds.minY, units[ia].y - shiftY))
                        units[ib].x = min(xHi, max(xLo, units[ib].x + shiftX))
                        units[ib].y = min(bounds.maxY, max(bounds.minY, units[ib].y + shiftY))
                    }
                }
            }
        }
    }

    private func isPoseAlive(_ pose: AutoChessUnitPose, in lane: AutoChessLaneBattle) -> Bool {
        guard lane.heroVitals[pose.ownerID]?.alive != false else { return false }
        if pose.isHero { return true }
        guard let uuid = UUID(uuidString: pose.id) else { return true }
        return (lane.minionHP[uuid] ?? 1) > 0
    }

    private func clampMobX(_ x: CGFloat, laneIndex: Int, laneCount: Int, kind: AutoChessBattleKind) -> CGFloat {
        if kind == .standardWave && laneCount == 2 {
            return laneIndex == 0 ? min(562, max(108, x)) : min(1172, max(718, x))
        }
        if kind == .standardWave && laneCount >= 3 {
            switch laneIndex {
            case 0: return min(374, max(72, x))
            case 1: return min(796, max(496, x))
            default: return min(1224, max(922, x))
            }
        }
        return min(1148, max(175, x))
    }

    private func nearestAliveMob(for unit: AutoChessUnitPose, in laneIndex: Int) -> AutoChessMobActor? {
        let alive = mobs.filter { $0.laneIndex == laneIndex && !$0.dead }
        return alive.min { lhs, rhs in
            let dl = abs(lhs.y - unit.homeY) * 1.15 + abs(lhs.x - unit.x) * 0.65
            let dr = abs(rhs.y - unit.homeY) * 1.15 + abs(rhs.x - unit.x) * 0.65
            return dl < dr
        }
    }

    private func resolveLockedMob(for unit: inout AutoChessUnitPose, in laneIndex: Int) -> AutoChessMobActor? {
        if let locked = unit.lockedMobID,
           let existing = mobs.first(where: { $0.id == locked && $0.laneIndex == laneIndex && !$0.dead }) {
            return existing
        }
        let picked = nearestAliveMob(for: unit, in: laneIndex)
        unit.lockedMobID = picked?.id
        return picked
    }

    private func tickShowdownBrawl(dt: Double, now: Date, engine: AutoChessEngine, battle: AutoChessBattleState) {
        guard let lane = battle.lanes.first else { return }
        let center = CGPoint(x: 640, y: 390)

        for idx in units.indices {
            var u = units[idx]
            guard isPoseAlive(u, in: lane) else {
                u.motion = .defeated
                u.isMoving = false
                units[idx] = u
                continue
            }

            let enemies = units.filter { $0.teamIndex != u.teamIndex && isPoseAlive($0, in: lane) }
            if let enemy = enemies.min(by: { hypot($0.x - u.x, $0.y - u.y) < hypot($1.x - u.x, $1.y - u.y) }) {
                let dx = enemy.x - u.x
                let dy = enemy.y - u.y
                let dist = max(1, hypot(dx, dy))
                let desiredDist: CGFloat = u.isMelee ? 68 : 255
                u.facing = dx >= 0 ? 1 : -1

                if dist > desiredDist {
                    let speed: CGFloat = u.isMelee ? CGFloat(max(118.0, u.moveSpeedNorm * 460.0)) : 62
                    u.x += (dx / dist) * speed * CGFloat(dt)
                    u.y += (dy / dist) * speed * CGFloat(dt)
                    u.isMoving = true
                    u.movePhase += dt * (u.isMelee ? 15.0 : 10.0)
                    u.motion = .advancing
                    if u.isMelee && now.timeIntervalSince(u.lastDustAt) >= 0.30 {
                        u.lastDustAt = now
                        appendFX(clipID: "wind_dash_step", anchor: CGPoint(x: u.x - u.facing * 16, y: u.y), scale: 0.72 * u.scale, direction: u.facing, now: now)
                    }
                } else if !u.isMelee && dist < 135 {
                    u.x -= (dx / dist) * 42 * CGFloat(dt)
                    u.isMoving = true
                    u.movePhase += dt * 10.0
                    u.motion = .exposed
                } else {
                    u.isMoving = false
                    u.motion = u.isMelee ? .engaged : .holding
                }
                u.x = min(1140, max(140, u.x))
                u.y = min(610, max(310, u.y))

                // Melee units in showdown MUST close distance before striking!
                unitTargetPos[u.id] = CGPoint(x: enemy.x, y: enemy.y)
                let inStrikeRange = u.isMelee ? (dist <= desiredDist + 18) : (dist <= 560)
                if inStrikeRange && now >= u.nextActAt {
                    u.nextActAt = now.addingTimeInterval(0.95 + randUnit() * 0.50)
                    u.action = .attack
                    u.actionAt = now
                    u.lungeAt = now
                    let enemyPt = CGPoint(x: enemy.x - u.facing * 12, y: enemy.y - 36 * enemy.scale)
                    if u.isMelee {
                        let midPt = CGPoint(x: (u.x + enemyPt.x) * 0.5, y: (u.y - 32 * u.scale + enemyPt.y) * 0.5)
                        appendFX(clipID: "melee_slash_arc", anchor: midPt, scale: 1.5 * u.scale, direction: u.facing, delay: 0.12, target: enemyPt, now: now)
                        appendFX(clipID: "impacts_hit_spark_10", anchor: enemyPt, scale: 1.45, delay: 0.16, now: now)
                    } else {
                        appendFX(clipID: u.projectileClip.contains("arrow") ? "ranger_muzzle_flash" : "mage_cast_circle", anchor: CGPoint(x: u.x, y: u.y), scale: 1.15 * u.scale, direction: u.facing, ownerUnitID: u.id, now: now)
                        appendProjectile(
                            clipID: u.projectileClip,
                            from: CGPoint(x: u.x + u.facing * 20, y: u.y - 40),
                            to: enemyPt,
                            scale: 1.65,
                            delay: 0,
                            flight: 0.30,
                            arc: 22,
                            now: now
                        )
                        appendFX(clipID: "impacts_hit_spark_10", anchor: enemyPt, scale: 1.3, delay: 0.28, now: now)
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
        separateLaneUnits(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind, bounds: (minY: 310, maxY: 610), aliveOnlyIn: lane)
    }

    private func pickTarget(in lane: AutoChessLaneBattle, near unit: AutoChessUnitPose, battle: AutoChessBattleState) -> (mobID: UUID?, point: CGPoint) {
        let aliveMobs = mobs.filter { $0.laneIndex == lane.laneIndex && !$0.dead }
        if !aliveMobs.isEmpty, lane.mobHP > 0 {
            if let lid = unit.lockedMobID, let locked = aliveMobs.first(where: { $0.id == lid }) {
                return (locked.id, CGPoint(x: locked.x, y: locked.y - 34))
            }
            let picked = nearestAliveMob(for: unit, in: lane.laneIndex) ?? aliveMobs[0]
            return (picked.id, CGPoint(x: picked.x, y: picked.y - 34))
        }
        let bPos = bossPositions[lane.laneIndex] ?? CGPoint(x: 915, y: 565)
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
            // Hitting Boss — swivel Boss focus toward attacker when struck by melee or ranged crits
            if let bPos = bossPositions[lane.laneIndex] {
                let isMeleeAttacker = attacker.isMelee && attacker.motion == .engaged
                let hasOtherMelee = units.contains(where: { $0.laneIndex == lane.laneIndex && $0.isHero && $0.isMelee && $0.motion == .engaged && isPoseAlive($0, in: lane) })
                if isMeleeAttacker || !hasOtherMelee {
                    bossFocusPos[lane.laneIndex] = CGPoint(x: attacker.x, y: attacker.y)
                    lastBossFocusSwitchAt[lane.laneIndex] = now
                }
                if lane.shieldActive {
                    shieldPhases[lane.laneIndex] = .hit(now)
                    bossHurtAt[lane.laneIndex] = now
                    let dx = attacker.x - bPos.x
                    let dy = (attacker.y - 30) - (bPos.y - 54)
                    let len = max(1, hypot(dx, dy))
                    let ripplePt = CGPoint(x: bPos.x + (dx / len) * 76, y: (bPos.y - 54) + (dy / len) * 52)
                    appendFX(clipID: "boss_shield_hit", anchor: ripplePt, scale: 1.55, direction: attacker.facing, target: bPos, now: now)
                    if randUnit() < 0.45 {
                        spawnNumber("抵抗", at: target.point, kind: .block, rank: 0, now: now)
                    }
                    return
                }
            }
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
                if isCrit {
                    lastCritAt = now
                    triggerCameraPunch(0.45, now: now)
                    triggerShake(amplitude: 2.8, now: now)
                    appendFX(clipID: "impacts_crit_hit_3", anchor: target.point, scale: 1.75, direction: attacker.facing, now: now)
                }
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
        lastShieldBreakAt = now
        hitstopUntil = now.addingTimeInterval(0.06)
        triggerShake(amplitude: 7.0, now: now)
        triggerCameraPunch(1.0, now: now)
        triggerFlash(color: Color(red: 1.0, green: 0.90, blue: 0.42), alpha: 0.36, now: now)

        let bPos = bossPositions[laneIndex] ?? CGPoint(x: 960, y: 470)
        let bossChest = CGPoint(x: bPos.x, y: bPos.y - 84)
        bossHurtAt[laneIndex] = now

        // Full-army signature FX barrage: engaged melee unleash point-blank bursts while ranged fire lances.
        let laneUnits = units.filter { $0.laneIndex == laneIndex && $0.motion != .defeated }
        for (i, u) in laneUnits.enumerated() where i < 8 {
            if u.isMelee {
                if let uIdx = units.firstIndex(where: { $0.id == u.id }) {
                    units[uIdx].action = .attack
                    units[uIdx].actionAt = now
                    units[uIdx].lungeAt = now
                }
                appendFX(
                    clipID: "impacts_crit_hit_3",
                    anchor: CGPoint(x: bossChest.x - u.facing * 24, y: bossChest.y + CGFloat((i % 3) - 1) * 18),
                    scale: 1.85,
                    delay: Double(i) * 0.04,
                    now: now
                )
            } else {
                let clip = u.isHero ? "skybreaker_lance" : u.projectileClip
                appendProjectile(
                    clipID: clip,
                    from: CGPoint(x: u.x + u.facing * 20, y: u.y - 44),
                    to: bossChest,
                    scale: 1.9,
                    delay: Double(i) * 0.04,
                    flight: 0.25,
                    arc: 12,
                    now: now
                )
            }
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

    func triggerQuizShieldCrack(laneIndex: Int, gainedScore: Int, bossSpecies: String) {
        let now = Date()
        let bPos = bossPositions[laneIndex] ?? CGPoint(x: 960, y: 500)
        triggerShake(amplitude: 4.0, now: now)
        triggerFlash(color: .cyan, alpha: 0.16, now: now)
        appendFX(clipID: "boss_shield_hit", anchor: CGPoint(x: bPos.x - 66, y: bPos.y - 68), scale: 1.9, direction: 1, target: bPos, now: now)
        spawnNumber("破盾 +\(gainedScore)", at: CGPoint(x: bPos.x, y: bPos.y - 122), kind: .shield, rank: 2, now: now)
    }

    func triggerSquadReviveBanner() {
        let now = Date()
        triggerShake(amplitude: 5.0, now: now)
        triggerFlash(color: .yellow, alpha: 0.25, now: now)
        for u in units where u.isHero {
            appendFX(clipID: "holy_blessing_17", anchor: CGPoint(x: u.x, y: u.y), scale: 2.1, now: now)
            spawnNumber("满血复活!", at: CGPoint(x: u.x, y: u.y - 88), kind: .heal, rank: 2, now: now)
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

        let targetHero = units
            .filter { $0.laneIndex == laneIndex && $0.isHero && $0.motion != .defeated }
            .min { lhs, rhs in
                if lhs.row.frontPriority != rhs.row.frontPriority { return lhs.row.frontPriority < rhs.row.frontPriority }
                return lhs.id < rhs.id
            }
        let targetPt = targetHero.map { CGPoint(x: $0.x, y: $0.y - 20) } ?? CGPoint(x: 420, y: 420)
        let dir: CGFloat = (targetHero?.facing ?? 1) * -1
        appendFX(clipID: counterClip, anchor: targetPt, scale: 2.2, direction: dir, now: now)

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

    func triggerChargeImpacts(_ impacts: [AutoChessChargeImpact]) {
        guard !impacts.isEmpty else { return }
        let now = Date()
        for impact in impacts.prefix(4) {
            guard let idx = units.firstIndex(where: { $0.id == impact.unitID }) else { continue }
            var u = units[idx]
            u.action = .attack
            u.actionAt = now
            u.lungeAt = now
            u.chargeFlashAt = now
            units[idx] = u
            let hitPt = CGPoint(x: u.x + u.facing * 40 * u.scale, y: u.y - 38 * u.scale)
            appendFX(clipID: "wind_dash_step", anchor: CGPoint(x: u.x - u.facing * 12, y: u.y - 6), scale: 1.35 * u.scale, direction: u.facing, now: now)
            appendFX(clipID: "impacts_crit_hit_3", anchor: hitPt, scale: 1.75 * u.scale, now: now)
            spawnNumber("冲锋 \(impact.damage)!", at: CGPoint(x: hitPt.x, y: hitPt.y - 26), kind: .crit, rank: 2, now: now)
        }
        triggerShake(amplitude: 3.4, now: now)
        triggerCameraPunch(0.60, now: now)
    }

    func triggerMinionDefeats(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        let now = Date()
        for id in ids {
            let key = id.uuidString
            if let idx = units.firstIndex(where: { $0.id == key }) {
                units[idx].motion = .defeated
                units[idx].isMoving = false
                let pt = CGPoint(x: units[idx].x, y: units[idx].y - 32)
                appendFX(clipID: "bomb_star_smoke", anchor: pt, scale: 1.5, now: now)
                spawnNumber("力竭!", at: CGPoint(x: pt.x, y: pt.y - 24), kind: .block, rank: 0, now: now)
            }
        }
    }

    func triggerEnemyRetaliation(lanes: [Int], engine: AutoChessEngine) {
        guard !lanes.isEmpty, let battle = engine.state.activeBattle else { return }
        let now = Date()
        for laneIdx in lanes {
            guard let lane = battle.lanes.first(where: { $0.laneIndex == laneIdx }) else { continue }
            if let frontIdx = units.indices
                .filter({ units[$0].laneIndex == laneIdx && isPoseAlive(units[$0], in: lane) })
                .min(by: { lhs, rhs in
                    let a = units[lhs], b = units[rhs]
                    if a.row.frontPriority != b.row.frontPriority { return a.row.frontPriority < b.row.frontPriority }
                    if a.isMelee != b.isMelee { return a.isMelee && !b.isMelee }
                    if a.isHero != b.isHero { return !a.isHero && b.isHero }
                    return a.id < b.id
                }) {
                units[frontIdx].lastHurtAt = now
                let u = units[frontIdx]
                let hasShield = u.isHero && (lane.heroVitals[u.ownerID]?.shield ?? 0) > 0
                if hasShield {
                    spawnNumber("格挡", at: CGPoint(x: u.x, y: u.y - 64 * u.scale), kind: .shield, rank: 0, now: now)
                }
            }
            if lane.mobHP <= 0 {
                if bossCastAt[laneIdx].map({ now.timeIntervalSince($0) >= 1.8 }) ?? true {
                    bossCastAt[laneIdx] = now
                    bossLungeAt[laneIdx] = now
                    if let bPos = bossPositions[laneIdx] {
                        appendFX(clipID: "boss_slam_wave", anchor: bPos, scale: battle.lanes.count >= 3 ? 1.5 : 2.0, direction: -1, now: now)
                    }
                    triggerCameraPunch(0.45, now: now)
                }
            } else if let mobIdx = mobs.firstIndex(where: { $0.laneIndex == laneIdx && !$0.dead }) {
                mobs[mobIdx].attackAt = now
            }
        }
    }

    // MARK: - Barrier-Breaking Cross-Lane FX (Flying Mobs, Mystery Crates & Whimsical Gadgets)

    func triggerBorderCrateDrop(crate: AutoChessBorderCrate?, laneCount: Int) {
        guard let crate else { return }
        let now = Date()
        let x = Self.dividerX(index: crate.dividerIndex, laneCount: laneCount)
        let pt = CGPoint(x: x, y: 428)
        barrierFlashAt[crate.dividerIndex] = now
        appendFX(clipID: "collectEpic", anchor: pt, scale: 2.0, now: now)
        spawnNumber("🎁 抢盲盒!", at: CGPoint(x: x, y: 372), kind: .buff, rank: 1, now: now)
    }

    func triggerCrossLaneEvents(_ events: [AutoChessCrossLaneEvent], engine: AutoChessEngine) {
        guard !events.isEmpty, let battle = engine.state.activeBattle else { return }
        let now = Date()
        let laneCount = battle.lanes.count

        for ev in events {
            let divX = Self.dividerX(index: ev.dividerIndex, laneCount: laneCount)
            let cratePt = CGPoint(x: divX, y: 428)
            if ev.fromCrate {
                crateBurstAt = (ev.dividerIndex, now)
                barrierFlashAt[ev.dividerIndex] = now
                appendFX(clipID: "holy_sunburst_39", anchor: cratePt, scale: 2.2, now: now)
                appendFX(clipID: "collectLegendary", anchor: cratePt, scale: 1.9, now: now)
            }

            let srcMobPt = laneClashPoint(laneIndex: ev.fromLane, battle: battle)
            let dstMobPt = laneLandingPoint(laneIndex: ev.toLane, battle: battle)
            let srcHeroPt = laneHeroCentroid(laneIndex: ev.fromLane, battle: battle)
            let dstHeroPt = laneHeroCentroid(laneIndex: ev.toLane, battle: battle)

            switch ev.kind {
            case .flungMob(let species, let bonusHP):
                let hops = max(1, abs(ev.toLane - ev.fromLane))
                let arc: CGFloat = laneCount >= 3 && hops > 1 ? 265 : 210
                if flyingMobs.count >= 6 { flyingMobs.removeFirst() }
                flyingMobs.append(AutoChessFlyingMob(
                    id: ev.id,
                    species: species,
                    from: srcMobPt,
                    to: dstMobPt,
                    fromLane: ev.fromLane,
                    toLane: ev.toLane,
                    dividerIndex: ev.dividerIndex,
                    bonusHP: bonusHP,
                    startedAt: now,
                    duration: 0.92,
                    arcHeight: arc,
                    spins: srcMobPt.x <= dstMobPt.x ? 2.6 : -2.6
                ))
                appendFX(clipID: "impacts_crit_hit_3", anchor: srcMobPt, scale: 1.95, now: now)
                appendFX(clipID: "wind_dash_step", anchor: srcMobPt, scale: 1.6, direction: dstMobPt.x >= srcMobPt.x ? 1 : -1, now: now)
                spawnNumber("💥 全垒打!", at: CGPoint(x: srcMobPt.x, y: srcMobPt.y - 54), kind: .crit, rank: 2, now: now)
                triggerShake(amplitude: 4.0, now: now)

            case .gadget(let gadget):
                let origin = ev.fromCrate ? cratePt : srcHeroPt
                let targetPt: CGPoint = gadget.targetsRival ? dstMobPt : srcHeroPt
                let flight = 0.62
                if flyingGadgets.count >= 6 { flyingGadgets.removeFirst() }
                flyingGadgets.append(AutoChessFlyingGadget(
                    id: ev.id,
                    gadget: gadget,
                    spriteName: gadget.spriteName,
                    label: "\(gadget.icon)\(gadget.title)",
                    from: origin,
                    to: targetPt,
                    dividerIndex: ev.dividerIndex,
                    startedAt: now,
                    duration: flight,
                    arcHeight: 155
                ))

                switch gadget {
                case .prankBomb:
                    appendFX(clipID: "bomb_firework_blast", anchor: targetPt, scale: 2.25, delay: flight, now: now)
                    appendFX(clipID: "impacts_heavy_landing_34", anchor: targetPt, scale: 1.9, delay: flight, now: now)
                    appendCrater(at: targetPt, scale: 1.15, tint: .orange, atTime: now.addingTimeInterval(flight))
                    spawnNumber("🧨 炸飞前排!", at: CGPoint(x: targetPt.x, y: targetPt.y - 62), kind: .crit, rank: 2, now: now.addingTimeInterval(flight))
                    triggerShake(amplitude: 5.2, now: now)

                case .frostFreeze:
                    appendFX(clipID: "frost_nova_ring", anchor: dstHeroPt, scale: 2.2, delay: flight, now: now)
                    appendFX(clipID: "frost_blizzard_storm", anchor: targetPt, scale: 2.0, delay: flight + 0.08, now: now)
                    spawnNumber("🧊 冰冻减速!", at: CGPoint(x: dstHeroPt.x, y: dstHeroPt.y - 68), kind: .shield, rank: 2, now: now.addingTimeInterval(flight))

                case .giantPotion:
                    appendFX(clipID: "holy_sunburst_39", anchor: srcHeroPt, scale: 2.2, delay: flight, now: now)
                    appendFX(clipID: "fire_ring_nova", anchor: srcHeroPt, scale: 1.9, delay: flight + 0.06, now: now)
                    spawnNumber("🍄 超级巨化!", at: CGPoint(x: srcHeroPt.x, y: srcHeroPt.y - 78), kind: .crit, rank: 2, now: now.addingTimeInterval(flight))

                case .tailwindDrum:
                    appendFX(clipID: "holy_blessing_17", anchor: srcHeroPt, scale: 2.0, delay: flight, now: now)
                    appendFX(clipID: "wind_dash_step", anchor: srcHeroPt, scale: 1.8, direction: Self.laneSpan(laneIndex: ev.fromLane, laneCount: laneCount, kind: battle.kind).facing, delay: flight, now: now)
                    spawnNumber("💨 疾风 +1分!", at: CGPoint(x: srcHeroPt.x, y: srcHeroPt.y - 72), kind: .buff, rank: 2, now: now.addingTimeInterval(flight))

                case .candySwapHeal:
                    appendFX(clipID: "elder_tree_bloom", anchor: srcHeroPt, scale: 2.1, delay: flight, now: now)
                    appendFX(clipID: "collectGold", anchor: srcHeroPt, scale: 1.75, delay: flight + 0.08, now: now)
                    spawnNumber("🍯 全军回血!", at: CGPoint(x: srcHeroPt.x, y: srcHeroPt.y - 72), kind: .heal, rank: 2, now: now.addingTimeInterval(flight))
                    // Toss a playful mini consolation candy across the fence to the rival lane!
                    flyingGadgets.append(AutoChessFlyingGadget(
                        id: UUID(),
                        gadget: .candySwapHeal,
                        spriteName: gadget.spriteName,
                        label: "🍬安慰糖",
                        from: origin,
                        to: dstHeroPt,
                        dividerIndex: ev.dividerIndex,
                        startedAt: now.addingTimeInterval(0.10),
                        duration: 0.72,
                        arcHeight: 165
                    ))
                    appendFX(clipID: "elder_tree_bloom", anchor: dstHeroPt, scale: 1.35, delay: 0.80, now: now)
                    spawnNumber("🍬 +10% 血", at: CGPoint(x: dstHeroPt.x, y: dstHeroPt.y - 60), kind: .heal, rank: 0, now: now.addingTimeInterval(0.80))
                }
            }

            if let first = events.first {
                let allowReplace = activeInterTeamBanner.map { now.timeIntervalSince($0.at) > 1.2 } ?? true
                if allowReplace {
                    activeInterTeamBanner = (first.banner, now)
                }
            }
        }
    }

    private func tickCrossLaneFlight(now: Date, engine: AutoChessEngine, battle: AutoChessBattleState) {
        let laneCount = battle.lanes.count
        for i in flyingMobs.indices {
            let fm = flyingMobs[i]
            let p = now.timeIntervalSince(fm.startedAt) / max(0.1, fm.duration)
            if p >= 0.46 && !fm.crossedBarrier {
                flyingMobs[i].crossedBarrier = true
                barrierFlashAt[fm.dividerIndex] = now
                let divX = Self.dividerX(index: fm.dividerIndex, laneCount: laneCount)
                let midY = (fm.from.y + fm.to.y) * 0.5 - fm.arcHeight
                appendFX(clipID: "impacts_crit_hit_3", anchor: CGPoint(x: divX, y: midY), scale: 1.85, now: now)
            }
            if p >= 1.0 && !fm.landed {
                flyingMobs[i].landed = true
                appendCrater(at: fm.to, scale: laneCount >= 3 ? 0.82 : 1.05, tint: .yellow, atTime: now)
                appendFX(clipID: "impacts_heavy_landing_34", anchor: fm.to, scale: 1.95, now: now)
                appendFX(clipID: "bomb_star_smoke", anchor: CGPoint(x: fm.to.x, y: fm.to.y - 18), scale: 1.5, now: now)
                spawnNumber("💥 飞来横怪!", at: CGPoint(x: fm.to.x, y: fm.to.y - 62), kind: .crit, rank: 2, now: now)
                triggerShake(amplitude: 4.5, now: now)

                if let dstLane = battle.lanes.first(where: { $0.laneIndex == fm.toLane }),
                   !dstLane.completed, dstLane.mobHP > 0 {
                    let cap = desiredMobCount(battle: battle, engine: engine) + 2
                    let aliveCount = mobs.filter { $0.laneIndex == fm.toLane && !$0.dead }.count
                    if aliveCount < cap {
                        let isRightMirror = battle.kind == .standardWave && laneCount == 2 && fm.toLane == 1
                        let hp = max(18, fm.bonusHP)
                        mobs.append(AutoChessMobActor(
                            id: UUID(),
                            laneIndex: fm.toLane,
                            species: fm.species,
                            x: fm.to.x,
                            y: fm.to.y,
                            targetX: fm.to.x,
                            depthJitter: -0.02,
                            facing: isRightMirror ? 1 : -1,
                            hp: hp,
                            maxHP: hp,
                            enteredAt: now.addingTimeInterval(-0.6),
                            hurtAt: now,
                            attackAt: nil,
                            deadAt: nil,
                            dead: false,
                            isIntruder: true
                        ))
                    }
                }
            }
        }

        for i in flyingGadgets.indices {
            let fg = flyingGadgets[i]
            let p = now.timeIntervalSince(fg.startedAt) / max(0.1, fg.duration)
            if p >= 0.48 && !fg.crossedBarrier {
                flyingGadgets[i].crossedBarrier = true
                barrierFlashAt[fg.dividerIndex] = now
            }
        }
    }

    private func appendCrater(at point: CGPoint, scale: CGFloat, tint: Color, atTime: Date) {
        if craters.count >= 6 { craters.removeFirst() }
        craters.append(AutoChessGroundCrater(id: UUID(), x: point.x, y: point.y, scale: scale, createdAt: atTime, tint: tint))
    }

    private func laneClashPoint(laneIndex: Int, battle: AutoChessBattleState) -> CGPoint {
        if let mob = mobs.first(where: { $0.laneIndex == laneIndex && !$0.dead }) {
            return CGPoint(x: mob.x, y: mob.y)
        }
        if let bPos = bossPositions[laneIndex] {
            return CGPoint(x: bPos.x, y: bPos.y - 38)
        }
        let x = Self.projectDepth(0.76, laneIndex: laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        return CGPoint(x: x, y: 472)
    }

    private func laneLandingPoint(laneIndex: Int, battle: AutoChessBattleState) -> CGPoint {
        let lane = battle.lanes.first(where: { $0.laneIndex == laneIndex })
        let depth = max(0.36, min(0.82, (lane?.enemyFrontX ?? 0.72) - 0.05))
        let rawX = Self.projectDepth(depth, laneIndex: laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        let x = clampMobX(rawX, laneIndex: laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        let bounds = laneYBounds(laneIndex: laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        let y = bounds.minY + (bounds.maxY - bounds.minY) * CGFloat(0.28 + 0.44 * randUnit())
        return CGPoint(x: x, y: y)
    }

    private func laneHeroCentroid(laneIndex: Int, battle: AutoChessBattleState) -> CGPoint {
        let alive = units.filter { $0.laneIndex == laneIndex && $0.isHero && $0.motion != .defeated }
        if !alive.isEmpty {
            let sx = alive.reduce(CGFloat(0)) { $0 + $1.x }
            let sy = alive.reduce(CGFloat(0)) { $0 + $1.y }
            return CGPoint(x: sx / CGFloat(alive.count), y: sy / CGFloat(alive.count))
        }
        let x = Self.projectDepth(0.34, laneIndex: laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        return CGPoint(x: x, y: 478)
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

        for i in 0..<max(0, count) {
            let species = pool[Int(nextRand() % UInt64(pool.count))]
            let slotFrac = (Double(i) + 0.5) / Double(max(1, count))
            let jitterY = (randUnit() - 0.5) * 0.10
            let fracY = CGFloat(min(0.90, max(0.10, 0.10 + slotFrac * 0.80 + jitterY)))
            let y = laneBounds.minY + (laneBounds.maxY - laneBounds.minY) * fracY
            let depthJitter = -0.04 + randUnit() * 0.18
            let rawTargetX = Self.projectDepth(
                lane.enemyFrontX + depthJitter,
                laneIndex: lane.laneIndex,
                laneCount: battle.lanes.count,
                kind: battle.kind
            )
            let targetX = clampMobX(rawTargetX, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let spawnOffset: CGFloat = (stagger ? 52 : 92) * (isRightMirror ? -1 : 1)
            let spawnX = clampMobX(targetX + spawnOffset, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
            let mobHP = max(18, (lane.mobMaxHP / max(3, desiredMobCount(battle: battle, engine: engine))))
            let delay = stagger ? Double(i) * 0.10 : Double(i) * 0.14
            mobs.append(AutoChessMobActor(
                id: UUID(),
                laneIndex: lane.laneIndex,
                species: species,
                x: spawnX,
                y: y,
                targetX: targetX,
                depthJitter: depthJitter,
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
        let span = Self.laneSpan(laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind)
        let facing = span.facing
        let scale: CGFloat = {
            if battle.kind == .teamShowdown || battle.kind == .finalBoss { return 0.86 }
            if isThreeTeamCols { return 0.78 }
            if isTwoTeamMirror { return 0.88 }
            return 0.96
        }()
        let catalog = (try? GameCatalog.initial()) ?? (try! GameCatalog.initial())

        struct PendingUnit {
            let id: String
            let teamIndex: Int
            let ownerID: String
            let ownerName: String
            let ownerOrder: Int
            let isHero: Bool
            let species: String
            let classID: String
            let row: AutoChessFormationRow
            let isMelee: Bool
            let moveSpeedNorm: Double
            let star: Int
            let power: Int
            let unitScale: CGFloat
            let projectileClip: String
        }

        var pending: [PendingUnit] = []
        for (hOrder, hero) in laneHeroes.enumerated() {
            let hStats = engine.heroCombatStats(for: hero, synergies: engine.activeSynergies(forTeam: hero.teamIndex), catalog: catalog)
            pending.append(PendingUnit(
                id: hero.id,
                teamIndex: hero.teamIndex,
                ownerID: hero.id,
                ownerName: hero.name,
                ownerOrder: hOrder,
                isHero: true,
                species: hero.classID,
                classID: hero.classID,
                row: hStats.row,
                isMelee: hStats.isMelee,
                moveSpeedNorm: hStats.moveSpeed,
                star: hero.star,
                power: hStats.attack + hStats.maxHP / 5,
                unitScale: scale,
                projectileClip: projectileForClass(hero.classID)
            ))
            for m in engine.visibleMinions(for: hero) {
                let mStats = engine.minionCombatStats(for: m, catalog: catalog)
                let starScale: CGFloat = m.star >= 3 ? 1.28 : (m.star == 2 ? 1.08 : 0.90)
                pending.append(PendingUnit(
                    id: m.id.uuidString,
                    teamIndex: hero.teamIndex,
                    ownerID: hero.id,
                    ownerName: hero.name,
                    ownerOrder: hOrder,
                    isHero: false,
                    species: m.species,
                    classID: hero.classID,
                    row: mStats.row,
                    isMelee: mStats.isMelee,
                    moveSpeedNorm: mStats.moveSpeed,
                    star: m.star,
                    power: mStats.attack + mStats.maxHP / 5,
                    unitScale: scale * starScale,
                    projectileClip: projectileForMinion(m.species)
                ))
            }
        }

        // Showdown deploys each team in authentic front -> mid -> back layers facing opponents!
        if battle.kind == .teamShowdown && state.config.mode.isTeamMode {
            let teams = engine.activeTeamIndices
            var meleeCounter = 0
            for (tPos, teamID) in teams.enumerated() {
                let teamUnits = pending.filter { $0.teamIndex == teamID }
                let unitFacing: CGFloat = (teams.count == 2 && tPos == 1) || (teams.count >= 3 && tPos == 1) ? -1 : 1
                for row in [AutoChessFormationRow.back, .mid, .front] {
                    let rowList = teamUnits.filter { $0.row == row }
                    let rowDepthOffset: CGFloat = row == .front ? 110 : (row == .mid ? 42 : -26)
                    for (i, item) in rowList.enumerated() {
                        let frac = CGFloat(i + 1) / CGFloat(rowList.count + 1)
                        let pt: CGPoint
                        if teams.count >= 3 {
                            let centers = [CGPoint(x: 210, y: 390), CGPoint(x: 1070, y: 390), CGPoint(x: 640, y: 555)]
                            let c = centers[tPos % 3]
                            let toCenterX = 640 - c.x
                            let toCenterY = 435 - c.y
                            let len = max(1, hypot(toCenterX, toCenterY))
                            let nx = toCenterX / len, ny = toCenterY / len
                            let px = -ny, py = nx
                            let spread = (frac - 0.5) * CGFloat(min(180, rowList.count * 56))
                            pt = CGPoint(x: c.x + nx * rowDepthOffset + px * spread, y: c.y + ny * rowDepthOffset + py * spread)
                        } else {
                            let baseX: CGFloat = tPos == 0 ? 185 : 1095
                            pt = CGPoint(x: baseX + unitFacing * rowDepthOffset, y: 365 + frac * 225)
                        }
                        let mSlot = item.isMelee ? meleeCounter : 0
                        if item.isMelee { meleeCounter += 1 }
                        result.append(AutoChessUnitPose(
                            id: item.id,
                            laneIndex: lane.laneIndex,
                            teamIndex: item.teamIndex,
                            ownerID: item.ownerID,
                            ownerName: item.ownerName,
                            isHero: item.isHero,
                            species: item.species,
                            classID: item.classID,
                            row: item.row,
                            star: item.star,
                            power: item.power,
                            x: pt.x,
                            y: pt.y,
                            homeY: pt.y,
                            rowStaggerX: 0,
                            scale: item.unitScale,
                            facing: unitFacing,
                            isMelee: item.isMelee,
                            moveSpeedNorm: item.moveSpeedNorm,
                            meleeSlotIndex: mSlot,
                            motion: item.isMelee ? .advancing : .holding,
                            projectileClip: item.projectileClip,
                            nextActAt: now.addingTimeInterval(0.30 + Double(result.count) * 0.12),
                            action: .ready
                        ))
                    }
                }
            }
            return result
        }

        // Standard Solo / 2-Team Mirror / 3-Team Columns / Final Boss:
        // Strictly group BOTH heroes and minions by their OWN tactical row (back -> mid -> front)!
        let orderedRows: [AutoChessFormationRow] = [.back, .mid, .front]
        for row in orderedRows {
            let rowItems = pending
                .filter { $0.row == row }
                .sorted { lhs, rhs in
                    if lhs.ownerOrder != rhs.ownerOrder { return lhs.ownerOrder < rhs.ownerOrder }
                    if lhs.isHero != rhs.isHero { return lhs.isHero && !rhs.isHero }
                    return lhs.id < rhs.id
                }
            let count = max(1, rowItems.count)
            let staggerAmp: CGFloat = isThreeTeamCols ? 20 : (isTwoTeamMirror ? 32 : 54)
            let bandScale: CGFloat = isThreeTeamCols ? 0.35 : (isTwoTeamMirror ? 0.60 : 1.0)
            let rowBandOffset: CGFloat = {
                switch row {
                case .back: return -18 * bandScale * facing
                case .mid: return 4 * bandScale * facing
                case .front: return 26 * bandScale * facing
                }
            }()
            for (i, item) in rowItems.enumerated() {
                let frac = Double(i + 1) / Double(count + 1)
                let yPad: CGFloat = row == .front ? 6 : 0
                let hy = (bounds.minY + yPad) + (bounds.maxY - bounds.minY - yPad * 2) * CGFloat(frac)
                // Clean alternating stagger + row band offset keeps tall voxel sprites & overhead bars crisp.
                let staggerX: CGFloat
                if count <= 1 {
                    staggerX = rowBandOffset
                } else if count >= 4 {
                    staggerX = rowBandOffset + ((i % 2 == 0) ? -staggerAmp : staggerAmp * 0.85) * facing
                } else {
                    staggerX = rowBandOffset + (CGFloat(i) / CGFloat(count - 1) - 0.5) * staggerAmp * 1.4 * facing
                }
                let engPos = lane.unitPositions[item.id]
                let depthX = engPos?.depthX ?? row.deployDepth
                let hx = Self.projectDepth(depthX, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: battle.kind) + staggerX
                let initialMotion = engPos?.motion ?? (item.isMelee ? .advancing : .holding)
                result.append(AutoChessUnitPose(
                    id: item.id,
                    laneIndex: lane.laneIndex,
                    teamIndex: item.teamIndex,
                    ownerID: item.ownerID,
                    ownerName: item.ownerName,
                    isHero: item.isHero,
                    species: item.species,
                    classID: item.classID,
                    row: item.row,
                    star: item.star,
                    power: item.power,
                    x: hx,
                    y: hy,
                    homeY: hy,
                    rowStaggerX: staggerX,
                    scale: item.unitScale,
                    facing: facing,
                    isMelee: item.isMelee,
                    moveSpeedNorm: item.moveSpeedNorm,
                    meleeSlotIndex: 0,
                    motion: initialMotion,
                    projectileClip: item.projectileClip,
                    nextActAt: now.addingTimeInterval(0.25 + Double(result.count) * 0.11),
                    action: .ready
                ))
            }
        }

        // Order melee flank slots strictly top-to-bottom by homeY so charging units never cross awkwardly.
        let meleeIndices = result.indices.filter { result[$0].isMelee }.sorted { result[$0].homeY < result[$1].homeY }
        for (slot, idx) in meleeIndices.enumerated() {
            result[idx].meleeSlotIndex = slot
        }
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
        // Generous vertical spread keeps every hero, minion, mob & overhead HP bar cleanly separated!
        if kind == .standardWave && laneCount >= 2 {
            return (354, 590)
        }
        return (344, 598)
    }

    private func bossAnchor(lane: AutoChessLaneBattle, battle: AutoChessBattleState, teamCount: Int) -> CGPoint {
        if battle.kind == .teamShowdown && teamCount >= 3 {
            return CGPoint(x: 640, y: 465)
        }
        if battle.kind == .teamShowdown {
            return CGPoint(x: 640, y: 500)
        }
        if battle.kind == .finalBoss {
            return CGPoint(x: Self.projectDepth(0.86, laneIndex: 0, laneCount: 1, kind: .finalBoss), y: 585)
        }
        if battle.lanes.count == 2 {
            // Left-Right Mirror Arena: Red's Boss at center-left, Blue's Boss at center-right!
            let bx = Self.projectDepth(0.86, laneIndex: lane.laneIndex, laneCount: 2, kind: .standardWave)
            return CGPoint(x: bx, y: 562)
        }
        if battle.lanes.count >= 3 {
            // 3-Column Arena: Left / Center / Right on one unified horizon!
            let bx = Self.projectDepth(0.86, laneIndex: lane.laneIndex, laneCount: battle.lanes.count, kind: .standardWave)
            return CGPoint(x: bx, y: 560)
        }
        return CGPoint(x: Self.projectDepth(0.86, laneIndex: 0, laneCount: 1, kind: .standardWave), y: 565)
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

    private func appendFX(clipID: String, anchor: CGPoint, scale: CGFloat, direction: CGFloat = 1, delay: Double = 0, ownerUnitID: String? = nil, target: CGPoint? = nil, now: Date) {
        if fxList.count >= Self.maxFX {
            fxList.removeFirst(fxList.count - Self.maxFX + 1)
        }
        fxList.append(AutoChessStageFX(
            clipID: clipID,
            playedAt: now.addingTimeInterval(delay),
            anchor: anchor,
            pixelScale: scale,
            direction: direction,
            ownerUnitID: ownerUnitID,
            target: target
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

    func triggerCameraPunch(_ strength: Float, now: Date) {
        let age = now.timeIntervalSince(lastCameraPunchAt)
        if age >= 0.36 || strength >= lastCameraPunchStrength * 0.85 {
            lastCameraPunchAt = now
            lastCameraPunchStrength = strength
        }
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
        flyingMobs.removeAll { $0.landed && now.timeIntervalSince($0.startedAt) > $0.duration + 0.05 }
        flyingGadgets.removeAll { now.timeIntervalSince($0.startedAt) > $0.duration + 0.08 }
        craters.removeAll { now.timeIntervalSince($0.createdAt) > 5.2 }
        barrierFlashAt = barrierFlashAt.filter { now.timeIntervalSince($0.value) <= 0.75 }
        if let burst = crateBurstAt, now.timeIntervalSince(burst.at) > 0.85 {
            crateBurstAt = nil
        }
        mobs.removeAll { $0.dead && ($0.deadAt.map { now.timeIntervalSince($0) > MonsterVisualSpec.deathDuration + 0.2 } ?? true) }
    }
}
