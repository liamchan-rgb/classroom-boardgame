import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport

/// Unified 1280×720 v2 HD-2D Auto-Chess stage shared identically by the TV window and teacher preview.
/// Uses real Meadow 4-layer parallax plates / Sky Island marble terrace, ground 2.5D depth sorting,
/// real 3D Boss pixel shields, multi-mob waves, projectile rain, spring damage numbers, and world map marches.
struct AutoChessStageView: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    var teacherPreview: Bool = false
    var externalConnected: Bool = false
    /// Optional pre-rendered Metal world image used by silent offscreen visual audit snapshots.
    var staticWorldBackdropOverride: UIImage? = nil
    /// Optional pre-rendered Metal 3D voxel combat image used by silent offscreen visual audit snapshots.
    var staticCombatBackdropOverride: UIImage? = nil
    /// Optional locked dynamic camera matching `staticCombatBackdropOverride` for 0px audit HUD alignment.
    var staticCombatCameraOverride: VoxelCombatCamera? = nil

    var body: some View {
        AutoChessStageObservedCanvas(
            autoChess: autoChess,
            choreographer: autoChess.choreographer,
            teacherPreview: teacherPreview,
            externalConnected: externalConnected,
            staticWorldBackdropOverride: staticWorldBackdropOverride,
            staticCombatBackdropOverride: staticCombatBackdropOverride,
            staticCombatCameraOverride: staticCombatCameraOverride
        )
    }

    /// Matches the battle's 3D combat stage to the squad's actual world-map location, biome & landmark!
    static func resolveCombatEnvironment(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> (env: VoxelCombatEnvironment, seed: Int) {
        let state = eng.state
        let theme = state.config.resolvedMapTheme
        if theme == .skyIsland {
            if battle.kind == .finalBoss || battle.kind == .teamShowdown || battle.stage % 2 == 0 {
                return (.skyBastionSanctum, battle.stage)
            }
            return (.skyCelestialDais, battle.stage)
        }
        if battle.kind == .finalBoss || battle.kind == .teamShowdown {
            return (.meadowObsidianSanctum, battle.stage)
        }
        // Inspect the active team's real node on the 3D elevation & biome map
        let teamIdx = battle.lanes.first?.teamIndices.first ?? 0
        if let board = state.mapBoard, let nodeID = board.teamProgress[teamIdx]?.currentNodeID {
            let topo = AutoChessWorldTopology.build(config: state.config, board: board)
            let elevMap = AutoChessVoxelElevationMap.cached(for: topo)
            if let nw = elevMap.nodeByID[nodeID] {
                let nearWater = elevMap.waterDepthAt(nw.pos.x, nw.pos.y, 10.0) > 0.14
                    || abs(nw.pos.y - elevMap.riverCenterY(nw.pos.x)) < 11.5
                let bNoise = sin(nw.pos.x * 0.068 + elevMap.phase) * cos(nw.pos.y * 0.072 - elevMap.phase * 0.7)
                    + 0.65 * sin((nw.pos.x * 0.042 - nw.pos.y * 0.050) + elevMap.phase * 1.3)
                if nw.node.role == .finalBoss || nw.node.role == .showdown {
                    return (.meadowObsidianSanctum, nodeID)
                }
                if nw.z >= 1.9 || nw.node.role == .elite {
                    return (.meadowHighlandTower, nodeID)
                }
                if nearWater && bNoise > -0.35 && bNoise < 0.45 {
                    return (.meadowRiverside, nodeID)
                }
                if bNoise >= 0.45 || nw.node.asset.contains("Outpost") {
                    return (.meadowAutumnOutpost, nodeID)
                }
                if bNoise <= -0.35 || nw.node.asset.contains("Shrine") || nw.node.asset.contains("Waystone") {
                    return (.meadowBlossomShrine, nodeID)
                }
            }
        }
        // Diverse stage-cycled fallback so consecutive battles never feel identical
        switch battle.stage % 4 {
        case 2: return (.meadowAutumnOutpost, battle.stage)
        case 3: return (.meadowBlossomShrine, battle.stage)
        case 0: return (.meadowHighlandTower, battle.stage)
        default: return (.meadowRiverside, battle.stage)
        }
    }

    private static func fxTint(for clipID: String) -> SIMD3<Float> {
        let l = clipID.lowercased()
        if l.contains("frost") || l.contains("ice") || l.contains("blizzard") { return SIMD3(0.42, 0.88, 1.0) }
        if l.contains("fire") || l.contains("flame") || l.contains("bomb") { return SIMD3(1.0, 0.48, 0.16) }
        if l.contains("holy") || l.contains("gold") || l.contains("sunburst") || l.contains("collect") { return SIMD3(1.0, 0.88, 0.34) }
        if l.contains("tree") || l.contains("elder") || l.contains("heal") || l.contains("nature") { return SIMD3(0.42, 0.96, 0.56) }
        if l.contains("shadow") || l.contains("dark") || l.contains("eclipse") { return SIMD3(0.76, 0.38, 1.0) }
        if l.contains("astral") || l.contains("barrier") || l.contains("dome") { return SIMD3(0.48, 0.92, 1.0) }
        if l.contains("wind") || l.contains("thunder") || l.contains("lance") { return SIMD3(0.62, 0.96, 1.0) }
        if l.contains("crit") { return SIMD3(1.0, 0.72, 0.22) }
        return SIMD3(1.0, 0.90, 0.68)
    }

    private static func gadgetKindKey(_ gadget: AutoChessGadgetKind) -> String {
        switch gadget {
        case .prankBomb: return "bomb"
        case .frostFreeze: return "frost"
        case .giantPotion: return "potion"
        case .tailwindDrum: return "drum"
        case .candySwapHeal: return "candy"
        }
    }

    /// Computes exact full-360° world-space yaw so every character, mob & Boss faces directly toward its locked target.
    private static func computeCombatYaw(
        from: CGPoint,
        toward: CGPoint?,
        defaultFacing: Float,
        isPosYFront: Bool = false,
        isBoss: Bool = false,
        allowCrossSide: Bool = false
    ) -> Float {
        let fallback: Float = isPosYFront
            ? (defaultFacing >= 0 ? -1.57 : 1.57)
            : (defaultFacing >= 0 ? 1.35 : -1.35)
        guard let toward else { return fallback }
        let wpFrom = AutoChessCombatProjection.screenToWorld(from, z: 0)
        let wpTo = AutoChessCombatProjection.screenToWorld(toward, z: 0)
        let dx = wpTo.x - wpFrom.x
        let dy = wpTo.y - wpFrom.y
        guard hypot(dx, dy) > 0.25 else { return fallback }
        return isPosYFront ? atan2(-dx, dy) : atan2(dx, -dy)
    }

    private static func smoothstep01(_ x: Double) -> Double {
        let t = max(0.0, min(1.0, x))
        return t * t * (3.0 - 2.0 * t)
    }

    /// Cinematic dynamic 3D combat camera: heroic framing, breathing diorama sway, event zoom punches & real 3D trauma shake!
    static func buildCombatCamera(
        engine eng: AutoChessEngine,
        battle: AutoChessBattleState,
        choreographer: AutoChessBattleChoreographer,
        now: Date
    ) -> VoxelCombatCamera {
        let t = now.timeIntervalSinceReferenceDate
        var target = AutoChessCombatProjection.target
        var distance = AutoChessCombatProjection.distance
        var pitch = AutoChessCombatProjection.pitch
        var yaw: Float = 0
        var roll: Float = 0

        if battle.kind == .finalBoss {
            target = SIMD3(0.8, 2.2, 0)
            distance = 64.5
            pitch = 0.50
        } else if battle.lanes.count == 1, let lane = battle.lanes.first {
            if lane.mobHP <= 0 && !lane.completed {
                let bAge = choreographer.bossEnteredAt[0].map { max(0.0, now.timeIntervalSince($0)) } ?? 2.0
                let blend = Float(smoothstep01(bAge / 1.2))
                let bPos = choreographer.bossPositions[0] ?? CGPoint(x: 960, y: 565)
                let aliveHeroes = choreographer.units.filter { $0.laneIndex == 0 && $0.isHero }
                let hAvgX = aliveHeroes.isEmpty ? 360.0 : Double(aliveHeroes.reduce(CGFloat(0)) { $0 + $1.x } / CGFloat(aliveHeroes.count))
                let clashLogical = CGPoint(x: (CGFloat(hAvgX) + bPos.x) * 0.5, y: 500)
                let clashWP = AutoChessCombatProjection.screenToWorld(clashLogical, z: 0)
                let duelTarget = SIMD3<Float>(max(-3.5, min(3.8, clashWP.x * 0.25)), 2.2, 0)
                target = target + (duelTarget - target) * blend
                distance = distance + (65.5 - distance) * blend
                pitch = pitch + (0.535 - pitch) * blend
            }
        } else {
            target = SIMD3(0, 2.0, 0)
            distance = 69.0
            pitch = 0.555
        }

        // Subtle continuous breathing diorama sway for living 3D depth parallax
        yaw += Float(sin(t * 0.55) * 0.032)
        pitch += Float(cos(t * 0.42) * 0.010)
        target.x += Float(sin(t * 0.38) * 0.45)

        // Boss entrance zoom-in boom
        for lane in battle.lanes where !lane.completed {
            if let ent = choreographer.bossEnteredAt[lane.laneIndex] {
                let age = now.timeIntervalSince(ent)
                if age >= 0 && age < 0.75 {
                    let punch = Float(sin((age / 0.75) * Double.pi) * exp(-age * 2.2))
                    distance -= 5.0 * punch
                    target.z -= 0.45 * punch
                }
            }
        }

        // Shield break dramatic punch & micro roll
        let sbAge = now.timeIntervalSince(choreographer.lastShieldBreakAt)
        if sbAge >= 0 && sbAge < 0.95 {
            let env = Float(exp(-sbAge * 3.5) * sin(sbAge * 12.0))
            distance -= 6.5 * Float(exp(-sbAge * 3.2)) * Float(min(1.0, sbAge / 0.08))
            roll += 0.025 * env
        }

        // Generic event camera punch (crit / slam / charge / boss skill)
        let pAge = now.timeIntervalSince(choreographer.lastCameraPunchAt)
        if pAge >= 0 && pAge < 0.40 && choreographer.lastCameraPunchStrength > 0.05 {
            let k = Float(exp(-pAge * 7.5) * sin(min(1.0, pAge / 0.06) * Double.pi * 0.5))
            distance -= 2.4 * choreographer.lastCameraPunchStrength * k
            roll += 0.012 * choreographer.lastCameraPunchStrength * Float(sin(pAge * 42.0)) * k
        }

        // Real 3D camera trauma shake (zero black borders!)
        let shAge = now.timeIntervalSince(choreographer.shakeStartedAt)
        if shAge >= 0 && shAge < 0.45 && choreographer.shakeAmplitude > 0.2 {
            let decay = Float(1.0 - shAge / 0.45)
            let power = Float(min(8.0, choreographer.shakeAmplitude)) * decay * decay
            target.x += Float(sin(shAge * 92.0)) * 0.16 * power
            target.y += Float(cos(shAge * 108.0)) * 0.12 * power
            target.z += Float(sin(shAge * 125.0)) * 0.10 * power
            roll += Float(sin(shAge * 76.0)) * 0.0028 * power
            pitch += Float(cos(shAge * 84.0)) * 0.0022 * power
        }

        return VoxelCombatCamera(
            target: target,
            distance: max(48.0, min(80.0, distance)),
            pitch: max(0.42, min(0.70, pitch)),
            yaw: yaw,
            roll: roll,
            fovY: AutoChessCombatProjection.fovY
        )
    }

    /// Translates live battle choreographer poses into exact 3D Metal Voxel combat actors.
    static func buildVoxelCombatSnapshot(
        engine eng: AutoChessEngine,
        battle: AutoChessBattleState,
        choreographer: AutoChessBattleChoreographer,
        now: Date,
        prepWaterfallActive: Bool = false
    ) -> VoxelCombatSceneSnapshot {
        let state = eng.state
        let isTeam = state.config.mode.isTeamMode
        let heroesByID = Dictionary(uniqueKeysWithValues: state.heroes.map { ($0.id, $0) })
        let heroIndexByID = Dictionary(uniqueKeysWithValues: state.heroes.enumerated().map { ($0.element.id, $0.offset) })
        let laneByIdx = Dictionary(uniqueKeysWithValues: battle.lanes.map { ($0.laneIndex, $0) })
        let t = now.timeIntervalSinceReferenceDate
        let camera = buildCombatCamera(engine: eng, battle: battle, choreographer: choreographer, now: now)

        var voxelHeroes: [VoxelCombatHeroActor] = []
        var voxelMonsters: [VoxelCombatMonsterActor] = []

        for pose in choreographer.units {
            let lane = laneByIdx[pose.laneIndex]
            let vital = lane?.heroVitals[pose.ownerID]
            let heroAlive = vital?.alive ?? true
            let lungeAge: Double? = pose.lungeAt.map { now.timeIntervalSince($0) }
            let actionAge: Double? = pose.actionAt.map { now.timeIntervalSince($0) }
            let isRangerClass = (pose.classID == "ranger" || pose.classID == "windstalker" || pose.classID == "scout") && pose.isHero
            let aimTarget = choreographer.unitTargetPos[pose.id] ?? lane.flatMap { l in
                l.mobHP <= 0 ? choreographer.bossPositions[l.laneIndex] : nil
            }
            let lungeDir: CGPoint = {
                if let aimTarget {
                    let dx = aimTarget.x - pose.x
                    let dy = aimTarget.y - pose.y
                    let d = hypot(dx, dy)
                    if d > 1.0 { return CGPoint(x: dx / d, y: (dy / d) * 0.68) }
                }
                return CGPoint(x: pose.facing, y: 0)
            }()
            let lungeMag: CGFloat = {
                guard let age = lungeAge, age >= 0 else { return 0 }
                if pose.isMelee {
                    guard age < 0.46 else { return 0 }
                    let p = age / 0.46
                    if p < 0.28 {
                        // Crisp windup pullback before dashing toward locked target!
                        return -CGFloat(sin((p / 0.28) * .pi * 0.5)) * 12.0 * pose.scale
                    } else if p < 0.55 {
                        let s = (p - 0.28) / 0.27
                        return CGFloat(-12.0 + s * 56.0) * pose.scale
                    } else {
                        let r = (p - 0.55) / 0.45
                        return CGFloat(44.0 * (1.0 - r * r)) * pose.scale
                    }
                } else {
                    guard age < 0.48 else { return 0 }
                    let env = CGFloat(sin((age / 0.48) * .pi))
                    return env * (isRangerClass ? -12.0 : 14.0) * pose.scale
                }
            }()
            // Subtle tactical combat footwork sway for ranged units so the backline never looks frozen
            let swayX: CGFloat = (!pose.isMelee && !pose.isMoving && heroAlive)
                ? CGFloat(sin(t * 1.9 + Double(pose.meleeSlotIndex) * 1.7 + Double(pose.homeY * 0.05))) * 3.5 * pose.scale
                : 0
            let hop: Float = pose.isMoving ? Float(abs(sin(pose.movePhase)) * (pose.isMelee ? 0.58 : 0.26) * Double(pose.scale)) : 0
            let tilt: Float = pose.isMoving ? Float(pose.facing * (pose.isMelee ? 0.16 : 0.07)) : 0
            let hurtFlash: Float = pose.lastHurtAt.map { let a = now.timeIntervalSince($0); return (a >= 0 && a < 0.22) ? Float(1.0 - a / 0.22) : 0 } ?? 0
            let phaseSeed = Float(abs(pose.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % 97) * 0.19
            let atkProg: Float = {
                let dur: Double = pose.isMelee ? 0.52 : 0.56
                if let age = lungeAge, age >= 0 && age < dur { return Float(age / dur) }
                if let age = actionAge, age >= 0 && age < dur, pose.action != .ready { return Float(age / dur) }
                return 0
            }()
            let moveW: Float = pose.isMoving ? 1.0 : 0.0
            let laneCleared = lane?.completed ?? false
            let actionState: Float = !heroAlive ? 2.0 : (laneCleared ? 1.35 : (hurtFlash > 0.05 ? -hurtFlash : atkProg))
            let drawPt = CGPoint(x: pose.x + lungeDir.x * lungeMag + swayX, y: pose.y + lungeDir.y * lungeMag)
            let allowCross = (battle.kind == .teamShowdown)

            if pose.isHero, let hero = heroesByID[pose.ownerID] {
                let hIdx = heroIndexByID[hero.id] ?? 0
                let style = VoxelHeroStyle.from(hero: hero, index: hIdx, isTeamMode: isTeam)
                let starScale: Float = 1.0 + Float(hero.star - 1) * 0.05
                let giantMult: Float = (heroAlive && pose.isMelee && (lane?.giantBoostRemaining ?? 0) > 0) ? 1.30 : 1.0
                let chilled = heroAlive && (lane?.chillRemaining ?? 0) > 0
                let tint: SIMD4<Float> = !heroAlive
                    ? SIMD4(0.45, 0.45, 0.48, 0.55)
                    : (chilled ? SIMD4(0.70, 0.92, 1.0, 1.0) : SIMD4(1, 1, 1, 1))
                let hYaw = computeCombatYaw(from: drawPt, toward: aimTarget, defaultFacing: Float(pose.facing), allowCrossSide: allowCross)
                voxelHeroes.append(VoxelCombatHeroActor(
                    id: pose.id,
                    style: style,
                    screenPos: drawPt,
                    facing: Float(pose.facing),
                    hopOffset: hop,
                    scale: 0.23 * Float(pose.scale) * starScale * giantMult,
                    flashWhite: hurtFlash,
                    tint: tint,
                    tiltAngle: tilt,
                    alive: heroAlive,
                    moveIntensity: heroAlive ? moveW : 0,
                    actionProgress: actionState,
                    animPhase: phaseSeed,
                    yawAngle: hYaw
                ))
            } else {
                let minionUUID = UUID(uuidString: pose.id)
                let curMHP = minionUUID.flatMap { lane?.minionHP[$0] } ?? 1
                let minionAlive = heroAlive && curMHP > 0
                let isPosY = VoxelSculptedLibrary.creatureProfile(for: pose.species, isBoss: false).frontIsPosY
                let mYaw = computeCombatYaw(from: drawPt, toward: aimTarget, defaultFacing: Float(pose.facing), isPosYFront: isPosY, allowCrossSide: allowCross)
                voxelMonsters.append(VoxelCombatMonsterActor(
                    id: pose.id,
                    species: pose.species,
                    screenPos: drawPt,
                    facing: Float(pose.facing),
                    hopOffset: hop,
                    scale: 0.27 * Float(pose.scale) * (pose.star >= 3 ? 1.15 : 1.0),
                    flashWhite: hurtFlash,
                    tint: minionAlive ? SIMD4(1, 1, 1, 1) : SIMD4(0.45, 0.45, 0.48, 0.45),
                    dead: !minionAlive,
                    isBoss: false,
                    shieldActive: false,
                    shieldTint: SIMD4(1, 1, 1, 1),
                    shieldFlash: 0,
                    shieldScale: 1,
                    moveIntensity: minionAlive ? moveW : 0,
                    actionProgress: hurtFlash > 0.05 ? -hurtFlash : atkProg,
                    animPhase: phaseSeed,
                    yawAngle: mYaw
                ))
            }
        }

        let mobLaneScale: Float = battle.lanes.count >= 3 ? 0.76 : (battle.lanes.count == 2 ? 0.88 : 0.96)
        for mob in choreographer.mobs where !mob.dead {
            let hurtFlash: Float = mob.hurtAt.map { let a = now.timeIntervalSince($0); return (a >= 0 && a < 0.20) ? Float(1.0 - a / 0.20) : 0 } ?? 0
            let mobAtk: Float = mob.attackAt.map { let a = now.timeIntervalSince($0); return (a >= 0 && a < 0.46) ? Float(a / 0.46) : 0 } ?? 0
            let mobMove: Float = abs(mob.x - mob.targetX) > 6 ? 1.0 : 0.30
            let mobPhase = Float(mob.depthJitter * 6.0)
            let isPosY = VoxelSculptedLibrary.creatureProfile(for: mob.species, isBoss: false).frontIsPosY
            let mobTarget = choreographer.mobTargetPos[mob.id] ?? choreographer.units
                .filter { $0.laneIndex == mob.laneIndex && (laneByIdx[mob.laneIndex]?.heroVitals[$0.ownerID]?.alive != false) }
                .min { hypot($0.x - mob.x, $0.y - mob.y) < hypot($1.x - mob.x, $1.y - mob.y) }
                .map { CGPoint(x: $0.x, y: $0.y) }
            let mobPt = CGPoint(x: mob.x, y: mob.y)
            let mobYaw = computeCombatYaw(from: mobPt, toward: mobTarget, defaultFacing: Float(mob.facing), isPosYFront: isPosY)
            voxelMonsters.append(VoxelCombatMonsterActor(
                id: mob.id.uuidString,
                species: mob.species,
                screenPos: mobPt,
                facing: Float(mob.facing),
                hopOffset: Float(abs(sin(t * 4.5 + Double(mob.depthJitter * 6))) * 0.14),
                scale: 0.24 * mobLaneScale,
                flashWhite: hurtFlash,
                tint: mob.isIntruder ? SIMD4(1.0, 0.82, 0.76, 1.0) : SIMD4(1, 1, 1, 1),
                dead: false,
                isBoss: false,
                shieldActive: false,
                shieldTint: SIMD4(1, 1, 1, 1),
                shieldFlash: 0,
                shieldScale: 1,
                moveIntensity: mobMove,
                actionProgress: hurtFlash > 0.05 ? -hurtFlash : mobAtk,
                animPhase: mobPhase,
                yawAngle: mobYaw
            ))
        }

        for lane in battle.lanes where lane.mobHP <= 0 || battle.kind == .teamShowdown {
            let baseBossPos = choreographer.bossPositions[lane.laneIndex] ?? CGPoint(x: 960, y: 565)
            let isRightMirror = battle.kind == .standardWave && battle.lanes.count == 2 && lane.laneIndex == 1
            let defaultFacing: Float = isRightMirror ? 1.0 : -1.0
            let bossScale: Float = {
                if battle.kind == .finalBoss { return 0.50 }
                if battle.kind == .teamShowdown { return 0.34 }
                if battle.lanes.count >= 3 { return 0.31 }
                if battle.lanes.count == 2 { return 0.39 }
                return 0.48
            }()
            // Dynamic target tracking for Boss facing!
            let fallbackHeroPt = choreographer.units
                .filter { $0.laneIndex == lane.laneIndex && $0.isHero }
                .min { lhs, rhs in
                    if lhs.isMelee != rhs.isMelee { return lhs.isMelee && !rhs.isMelee }
                    return hypot(lhs.x - baseBossPos.x, lhs.y - baseBossPos.y) < hypot(rhs.x - baseBossPos.x, rhs.y - baseBossPos.y)
                }
                .map { CGPoint(x: $0.x, y: $0.y) }
            let bossTarget = choreographer.bossFocusPos[lane.laneIndex] ?? fallbackHeroPt
            let bossFrontIsPosY = VoxelSculptedLibrary.creatureProfile(for: lane.bossSpecies, isBoss: true).frontIsPosY
            let bossYaw = computeCombatYaw(from: baseBossPos, toward: bossTarget, defaultFacing: defaultFacing, isPosYFront: bossFrontIsPosY, isBoss: true)

            let bHurtAge = choreographer.bossHurtAt[lane.laneIndex].map { now.timeIntervalSince($0) }
            let bHurt: Float = bHurtAge.map { ($0 >= 0 && $0 < 0.32) ? Float(1.0 - $0 / 0.32) : 0 } ?? 0
            let bCastAge = choreographer.bossCastAt[lane.laneIndex].map { now.timeIntervalSince($0) }
            let bCast: Float = bCastAge.map { ($0 >= 0 && $0 < 0.82) ? Float($0 / 0.82) : 0 } ?? 0

            // Boss 2D directional slam lunge & hurt recoil shudder toward locked target!
            let bDir: CGPoint = {
                if let bossTarget {
                    let dx = bossTarget.x - baseBossPos.x
                    let dy = bossTarget.y - baseBossPos.y
                    let d = hypot(dx, dy)
                    if d > 1.0 { return CGPoint(x: dx / d, y: (dy / d) * 0.68) }
                }
                return CGPoint(x: CGFloat(defaultFacing), y: 0)
            }()
            let bLungeMag: CGFloat = {
                let age = choreographer.bossLungeAt[lane.laneIndex].map { now.timeIntervalSince($0) } ?? -1
                if age >= 0 && age < 0.72 {
                    let p = age / 0.72
                    if p < 0.38 {
                        return -CGFloat(sin((p / 0.38) * .pi * 0.5)) * 14.0
                    } else if p < 0.62 {
                        let s = (p - 0.38) / 0.24
                        return CGFloat(-14.0 + s * 50.0)
                    } else {
                        let r = (p - 0.62) / 0.38
                        return CGFloat(36.0 * (1.0 - r * r))
                    }
                }
                return 0
            }()
            let bHurtMag: CGFloat = bHurt > 0.01 ? -CGFloat(sin(Double(bHurt) * Double.pi) * 16.0) : 0
            let bPos = CGPoint(x: baseBossPos.x + bDir.x * (bLungeMag + bHurtMag), y: baseBossPos.y + bDir.y * (bLungeMag + bHurtMag))
            let dropOffsetZ: Float = {
                guard let ent = choreographer.bossEnteredAt[lane.laneIndex] else { return 0 }
                let age = now.timeIntervalSince(ent)
                guard age >= 0 && age < 0.45 else { return 0 }
                let k = Float(age / 0.45)
                return (1.0 - k * k) * 11.0
            }()

            let sp = lane.bossSpecies.lowercased()
            let shieldTint: SIMD4<Float> = (sp.contains("frost") || sp.contains("ice") || sp.contains("sky"))
                ? SIMD4(0.62, 0.94, 1.0, 0.78)
                : (sp.contains("treant") || sp.contains("thorn")
                    ? SIMD4(0.56, 1.0, 0.72, 0.78)
                    : (sp.contains("dragon") || sp.contains("flame")
                        ? SIMD4(1.0, 0.74, 0.46, 0.78)
                        : SIMD4(0.58, 0.90, 1.0, 0.78)))
            voxelMonsters.append(VoxelCombatMonsterActor(
                id: "boss:\(lane.laneIndex)",
                species: lane.bossSpecies,
                screenPos: bPos,
                facing: defaultFacing,
                hopOffset: lane.completed ? 0 : Float(sin(t * 2.1 + Double(lane.laneIndex)) * 0.12),
                scale: bossScale,
                flashWhite: bHurt,
                tint: lane.completed ? SIMD4(0.5, 0.5, 0.55, 0.4) : SIMD4(1, 1, 1, 1),
                dead: lane.completed,
                isBoss: true,
                shieldActive: lane.shieldActive && !lane.completed,
                shieldTint: shieldTint,
                shieldFlash: bHurt,
                shieldScale: bossScale * 0.96,
                moveIntensity: 1.0,
                actionProgress: bCast > 0.01 ? bCast : (bHurt > 0.05 ? -bHurt : 0),
                animPhase: Float(lane.laneIndex) * 1.4,
                yawAngle: bossYaw,
                dropOffsetZ: dropOffsetZ
            ))
        }

        let crateActor: VoxelCombatCrateActor? = {
            guard isTeam, battle.kind == .standardWave, battle.lanes.count >= 2, let crate = battle.activeBorderCrate else { return nil }
            let bx = AutoChessBattleChoreographer.dividerX(index: crate.dividerIndex, laneCount: battle.lanes.count)
            return VoxelCombatCrateActor(
                screenPos: CGPoint(x: bx, y: 428),
                bobOffset: Float(abs(sin(t * 4.2)) * 0.25),
                wiggleAngle: Float(sin(t * 6.5) * 0.10),
                scale: battle.lanes.count == 2 ? 0.26 : 0.21
            )
        }()

        let showdownChest: CGPoint? = (battle.kind == .teamShowdown && state.config.mode.teamCount >= 3)
            ? CGPoint(x: 640, y: 405)
            : nil

        let (env, envSeed) = resolveCombatEnvironment(engine: eng, battle: battle)

        // 3D Flying Flung Monsters
        let voxelFlyingMobs: [VoxelCombatFlyingMobActor] = choreographer.flyingMobs.compactMap { fm in
            let rawT = now.timeIntervalSince(fm.startedAt) / max(0.1, fm.duration)
            guard rawT >= 0 && rawT <= 1.04 else { return nil }
            let p = Float(min(1.0, max(0.0, rawT)))
            return VoxelCombatFlyingMobActor(
                id: fm.id.uuidString,
                species: fm.species,
                from: fm.from,
                to: fm.to,
                progress: p,
                arcWorldZ: Float(fm.arcHeight) * 0.042,
                spinAngle: Float(rawT * fm.spins * Double.pi * 2.0),
                scale: 0.23
            )
        }

        // 3D Flying Prank Gadgets
        let voxelFlyingGadgets: [VoxelCombatFlyingGadgetActor] = choreographer.flyingGadgets.compactMap { fg in
            let rawT = now.timeIntervalSince(fg.startedAt) / max(0.1, fg.duration)
            guard rawT >= 0 && rawT <= 1.02 else { return nil }
            let p = Float(min(1.0, max(0.0, rawT)))
            return VoxelCombatFlyingGadgetActor(
                id: fg.id.uuidString,
                kind: gadgetKindKey(fg.gadget),
                from: fg.from,
                to: fg.to,
                progress: p,
                arcWorldZ: Float(fg.arcHeight) * 0.042,
                spinAngle: Float(rawT * 3.0 * Double.pi),
                scale: 0.21
            )
        }

        // 3D Impact Craters
        let voxelCraters: [VoxelCombatCraterActor] = choreographer.craters.compactMap { cr in
            let age = now.timeIntervalSince(cr.createdAt)
            guard age >= 0 && age < 5.2 else { return nil }
            let alpha = Float(age < 0.15 ? (age / 0.15) : max(0, 1.0 - max(0, age - 2.4) / 2.8))
            let isFrost = cr.tint == .cyan
            return VoxelCombatCraterActor(
                id: cr.id.uuidString,
                screenPos: CGPoint(x: cr.x, y: cr.y + 4),
                scale: Float(cr.scale),
                alpha: alpha,
                tint: isFrost ? SIMD3(0.35, 0.88, 1.0) : SIMD3(1.0, 0.52, 0.18)
            )
        }

        // 3D Open Chest Burst
        let crateBurstActor: VoxelCombatCrateBurstActor? = {
            guard isTeam, battle.kind == .standardWave, battle.lanes.count >= 2,
                  battle.activeBorderCrate == nil,
                  let burst = choreographer.crateBurstAt else { return nil }
            let age = now.timeIntervalSince(burst.at)
            guard age >= 0 && age < 0.85 else { return nil }
            let bx = AutoChessBattleChoreographer.dividerX(index: burst.dividerIndex, laneCount: battle.lanes.count)
            return VoxelCombatCrateBurstActor(
                screenPos: CGPoint(x: bx, y: 428),
                age: Float(age),
                scale: battle.lanes.count == 2 ? 0.28 : 0.22
            )
        }()

        // Battle-start giant 3D prep actors removed so combat opens immediately and cleanly.
        let voxelPrep: [VoxelCombatPrepActor] = []

        // 3D Parabolic Projectiles
        let voxelProjectiles: [VoxelCombatProjectileActor] = choreographer.projectiles.compactMap { pj in
            let elapsed = now.timeIntervalSince(pj.playedAt) - pj.delay
            guard elapsed >= 0 && elapsed <= pj.flight else { return nil }
            let p = Float(min(1.0, max(0.0, elapsed / max(0.05, pj.flight))))
            let low = pj.clipID.lowercased()
            let isOrb = low.contains("orb") || low.contains("fire") || low.contains("meteor") || low.contains("heal") || low.contains("bomb")
            return VoxelCombatProjectileActor(
                id: pj.id.uuidString,
                from: pj.from,
                to: pj.to,
                progress: p,
                arcWorldZ: Float(pj.arc) * 0.036,
                tint: fxTint(for: pj.clipID),
                isOrb: isOrb,
                scale: 0.24 * Float(max(0.75, min(1.5, pj.pixelScale)))
            )
        }

        // 3D Combat Effects (shockwave rings, slash arcs, cast circles, shield ripples, breath cones, dust puffs, pillars & sparks!)
        var voxelEffects: [VoxelCombatFXActor] = []
        for fx in choreographer.fxList {
            let low = fx.clipID.lowercased()
            let age = now.timeIntervalSince(fx.playedAt)
            if low.contains("barrier") || low.contains("dome") {
                guard age >= 0 && age < 6.0 else { continue }
                let anchor: CGPoint = fx.ownerUnitID.flatMap { uid in choreographer.units.first(where: { $0.id == uid }).map { CGPoint(x: $0.x, y: $0.y) } } ?? fx.anchor
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .barrierRing, screenPos: anchor, worldZ: 1.45,
                    progress: 0, tint: fxTint(for: fx.clipID), scale: Float(max(0.8, min(1.3, fx.pixelScale)))
                ))
            } else if low.contains("melee_slash_arc") {
                guard age >= 0 && age < 0.36 else { continue }
                let p = Float(age / 0.36)
                let wpFrom = AutoChessCombatProjection.screenToWorld(fx.anchor, z: 0)
                let yaw: Float
                if let tgt = fx.target {
                    let wpTo = AutoChessCombatProjection.screenToWorld(tgt, z: 0)
                    yaw = atan2(wpTo.y - wpFrom.y, wpTo.x - wpFrom.x)
                } else {
                    yaw = fx.direction >= 0 ? 0.0 : Float.pi
                }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .slashArc, screenPos: fx.anchor, worldZ: 0.9,
                    progress: p, tint: fxTint(for: fx.clipID), scale: Float(max(0.85, min(1.9, fx.pixelScale * 0.72))),
                    yaw: yaw, secondaryPos: fx.target
                ))
            } else if low.contains("mage_cast_circle") {
                guard age >= 0 && age < 0.56 else { continue }
                let anchor: CGPoint = fx.ownerUnitID.flatMap { uid in choreographer.units.first(where: { $0.id == uid }).map { CGPoint(x: $0.x, y: $0.y) } } ?? fx.anchor
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .castCircle, screenPos: anchor, worldZ: 0.1,
                    progress: Float(age / 0.56), tint: fxTint(for: fx.clipID), scale: Float(max(0.8, min(1.6, fx.pixelScale * 0.85)))
                ))
            } else if low.contains("ranger_muzzle_flash") {
                guard age >= 0 && age < 0.24 else { continue }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .burstSparks, screenPos: fx.anchor, worldZ: 1.5,
                    progress: Float(age / 0.24), tint: SIMD3(1.0, 0.92, 0.45), scale: Float(max(0.55, min(1.1, fx.pixelScale * 0.55)))
                ))
            } else if low.contains("boss_shield_hit") {
                guard age >= 0 && age < 0.42 else { continue }
                let wpFrom = AutoChessCombatProjection.screenToWorld(fx.anchor, z: 0)
                let yaw: Float
                if let bPos = fx.target {
                    let wpCenter = AutoChessCombatProjection.screenToWorld(bPos, z: 0)
                    yaw = atan2(wpFrom.y - wpCenter.y, wpFrom.x - wpCenter.x)
                } else {
                    yaw = fx.direction >= 0 ? Float.pi : 0
                }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .shieldRipple, screenPos: fx.anchor, worldZ: 1.0,
                    progress: Float(age / 0.42), tint: SIMD3(0.55, 0.95, 1.0), scale: Float(max(0.75, min(1.6, fx.pixelScale * 0.65))),
                    yaw: yaw, secondaryPos: fx.target
                ))
            } else if low.contains("boss_slam_wave") {
                guard age >= 0 && age < 0.58 else { continue }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .shockRing, screenPos: fx.anchor, worldZ: 0.2,
                    progress: Float(age / 0.58), tint: SIMD3(1.0, 0.56, 0.22), scale: Float(max(1.0, min(2.4, fx.pixelScale * 0.85)))
                ))
            } else if low.contains("breath") || low.contains("root_sweep") {
                guard age >= 0 && age < 0.65 else { continue }
                let wpFrom = AutoChessCombatProjection.screenToWorld(fx.anchor, z: 0)
                let yaw: Float
                if let tgt = fx.target {
                    let wpTo = AutoChessCombatProjection.screenToWorld(tgt, z: 0)
                    yaw = atan2(wpTo.y - wpFrom.y, wpTo.x - wpFrom.x)
                } else {
                    yaw = fx.direction >= 0 ? 0 : Float.pi
                }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .breathCone, screenPos: fx.anchor, worldZ: 0.6,
                    progress: Float(age / 0.65), tint: fxTint(for: fx.clipID), scale: Float(max(0.85, min(1.8, fx.pixelScale * 0.72))),
                    yaw: yaw, secondaryPos: fx.target
                ))
            } else if low.contains("wind_dash_step") {
                guard age >= 0 && age < 0.38 else { continue }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: .dustPuff, screenPos: fx.anchor, worldZ: 0.2,
                    progress: Float(age / 0.38), tint: SIMD3(0.86, 0.80, 0.68), scale: Float(max(0.65, min(1.4, fx.pixelScale))),
                    yaw: fx.direction >= 0 ? Float.pi : 0
                ))
            } else if low.contains("impacts_crit_hit_3") {
                guard age >= 0 && age < 0.44 else { continue }
                let p = Float(age / 0.44)
                let yaw: Float = fx.direction >= 0 ? 0.0 : Float.pi
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString + ":arc", style: .slashArc, screenPos: fx.anchor, worldZ: 1.0,
                    progress: p, tint: SIMD3(1.0, 0.78, 0.18), scale: Float(max(1.0, min(2.2, fx.pixelScale * 0.88))),
                    yaw: yaw
                ))
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString + ":ring", style: .shockRing, screenPos: fx.anchor, worldZ: 0.3,
                    progress: p, tint: SIMD3(1.0, 0.46, 0.16), scale: Float(max(0.95, min(2.0, fx.pixelScale * 0.75)))
                ))
            } else {
                let dur: Double = (low.contains("pillar") || low.contains("beam") || low.contains("bloom")) ? 0.65 : 0.48
                guard age >= 0 && age < dur else { continue }
                let p = Float(age / dur)
                let style: VoxelCombatFXActor.Style
                if low.contains("pillar") || low.contains("beam") || low.contains("bloom") || low.contains("blessing") {
                    style = .pillar
                } else if low.contains("ring") || low.contains("nova") || low.contains("landing") || low.contains("sunburst") || low.contains("storm") {
                    style = .shockRing
                } else {
                    style = .burstSparks
                }
                voxelEffects.append(VoxelCombatFXActor(
                    id: fx.id.uuidString, style: style, screenPos: fx.anchor, worldZ: 1.1,
                    progress: p, tint: fxTint(for: fx.clipID), scale: Float(max(0.75, min(1.9, fx.pixelScale * 0.72)))
                ))
            }
        }

        return VoxelCombatSceneSnapshot(
            theme: state.config.resolvedMapTheme,
            environment: env,
            variantSeed: envSeed,
            stage: battle.stage,
            kind: battle.kind,
            laneCount: battle.lanes.count,
            teamIndices: eng.activeTeamIndices,
            heroes: voxelHeroes,
            monsters: voxelMonsters,
            crate: crateActor,
            showdownChestPos: showdownChest,
            flyingMobs: voxelFlyingMobs,
            flyingGadgets: voxelFlyingGadgets,
            craters: voxelCraters,
            crateBurst: crateBurstActor,
            prepActors: voxelPrep,
            projectiles: voxelProjectiles,
            effects: voxelEffects,
            camera: camera
        )
    }
}

private struct AutoChessStageObservedCanvas: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    @ObservedObject var choreographer: AutoChessBattleChoreographer
    let teacherPreview: Bool
    let externalConnected: Bool
    let staticWorldBackdropOverride: UIImage?
    let staticCombatBackdropOverride: UIImage?
    let staticCombatCameraOverride: VoxelCombatCamera?
    @State private var slotFrames: [AutoChessSlotAnchorKey: CGRect] = [:]

    var body: some View {
        ZStack {
            if let eng = autoChess.engine {
                let state = eng.state
                let battle = state.activeBattle
                let showWorldSandbox = autoChess.marchActive || (battle == nil && !autoChess.showSettlement)

                if showWorldSandbox {
                    AutoChessWorldMapView(
                        autoChess: autoChess,
                        teacherPreview: teacherPreview,
                        externalConnected: externalConnected,
                        staticBackdropOverride: staticWorldBackdropOverride
                    )
                    .transition(.opacity)
                } else {
                    combatDioramaView(engine: eng, battle: battle)
                        .transition(.opacity)
                }

                // Always-on Top HUD (Stage + Score Progress / Team Comparison)
                VStack(spacing: 0) {
                    topHUD(engine: eng)
                        .padding(.top, 14)
                        .padding(.horizontal, 18)
                    Spacer()
                }
                .frame(width: 1280, height: 720)
                .allowsHitTesting(false)

                // Bank Quiz Card on TV — appears ONLY after the teacher picks/projects a question!
                if let q = autoChess.activeBankQuestion, autoChess.quizContext != nil {
                    let contextTitle: String = {
                        switch autoChess.quizContext {
                        case .bossShield(let laneIdx):
                            if state.config.mode.isTeamMode {
                                let tIdx = battle?.lanes.first(where: { $0.laneIndex == laneIdx })?.teamIndices.first ?? laneIdx
                                return "\(AutoChessTeamTheme.name(for: tIdx)) · 破盾验收题"
                            }
                            return "全班 · 破盾验收题"
                        case .miniGame(let kind):
                            return "\(kind.title) · 全班作答"
                        case .classroomBonus(let sid, let flash):
                            if let sid, let h = state.heroes.first(where: { $0.id == sid }) {
                                return "\(h.name) · \(flash ? "闪卡" : "指定答题")"
                            }
                            return flash ? "全班 · 闪卡练习" : "全班 · 课堂加星题"
                        case .mapSkill(let teamIdx, let skill):
                            let tName = state.config.mode.isTeamMode ? AutoChessTeamTheme.name(for: teamIdx) : "全班"
                            return "\(tName) · \(skill.title)"
                        case .postBattle(let mode):
                            return mode == .revive ? "全班 · 答题复活挑战" : "全班 · 战后高阶加奖"
                        case nil:
                            return "破盾验收题"
                        }
                    }()
                    AutoChessQuizTVCard(
                        question: q,
                        stars: autoChess.quizStars,
                        showAnswer: autoChess.quizShowAnswer,
                        headerTitle: contextTitle,
                        startedAt: autoChess.quizStartedAt,
                        timerDuration: autoChess.quizTimerEnabled ? autoChess.quizQuestionDuration : nil,
                        timerStartedAt: autoChess.quizTimerStartedAt,
                        progressBar: autoChess.activeQuizProgressSnapshot
                    )
                }

                // End-of-battle Victory & Speed-Bonus Settlement Card (blocks until teacher confirms!)
                if let summary = autoChess.pendingBattleSummary {
                    AutoChessBattleSummaryOverlay(engine: eng, summary: summary)
                        .transition(.scale(scale: 0.94).combined(with: .opacity))
                }

                // End-of-lesson Championship & MVP Settlement Podium
                if autoChess.showSettlement {
                    AutoChessSettlementOverlay(engine: eng)
                }

                // Prominent 3D rotating loot showcase & exact slot-flight overlay (replaces verbose text!)
                if !autoChess.activeLootFlies.isEmpty {
                    AutoChessLootFlyOverlay(
                        items: autoChess.activeLootFlies,
                        engine: eng,
                        catalog: autoChess.catalog,
                        slotFrames: slotFrames
                    )
                    .zIndex(900)
                    .allowsHitTesting(false)
                }

                // Floating micro toast removed from player/TV canvas to keep HUD zero-prose (teacher bar keeps statusMessage).
            } else {
                Color.black
            }
        }
        .frame(width: 1280, height: 720)
        .coordinateSpace(name: "autoChessStage")
        .onPreferenceChange(AutoChessSlotFramesKey.self) { slotFrames = $0 }
        .clipped()
    }

    // MARK: - 4-Layer HD-2D Combat Diorama

    private func combatDioramaView(engine eng: AutoChessEngine, battle: AutoChessBattleState?) -> some View {
        let state = eng.state
        let theme = state.config.resolvedMapTheme
        let kind = battle?.kind ?? .standardWave
        let isTeam = state.config.mode.isTeamMode
        let teamCount = state.config.mode.teamCount

        return TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            let now = ctx.date
            let flashOpacity = computeFlashOpacity(at: now)
            let voxelSnapshot = battle.map {
                AutoChessStageView.buildVoxelCombatSnapshot(
                    engine: eng,
                    battle: $0,
                    choreographer: choreographer,
                    now: now,
                    prepWaterfallActive: autoChess.prepWaterfallActive
                )
            }
            let combatCamera = staticCombatCameraOverride ?? voxelSnapshot?.camera ?? .defaultCamera

            ZStack {
                // Layer 1 & 2: REAL Pure-Metal 3D Voxel Combat Stage (replaces 2D plates, dividers, sprites & shields!)
                if let staticCombat = staticCombatBackdropOverride {
                    Image(uiImage: staticCombat)
                        .resizable()
                        .frame(width: 1280, height: 720)
                } else if teacherPreview && externalConnected {
                    AutoChessMetalCombatMirror(controller: autoChess.combatStageController)
                        .frame(width: 1280, height: 720)
                } else if let snap = voxelSnapshot {
                    AutoChessMetalCombatHost(controller: autoChess.combatStageController, snapshot: snap)
                        .frame(width: 1280, height: 720)
                } else {
                    stageBackdropLayers(
                        theme: theme,
                        stage: battle?.stage ?? state.currentStage,
                        kind: kind,
                        teamCount: teamCount
                    )
                }

                // Solo Synergy Rail (team race progress is now integrated directly into the compact single-bar topHUD!)
                if !isTeam {
                    HStack(alignment: .top, spacing: 10) {
                        synergyRail(synergies: eng.activeSynergies(forTeam: 0))
                        if let lane = battle?.lanes.first {
                            frontlineStatusPill(lane: lane, compact: false)
                                .padding(.top, 2)
                        }
                        Spacer()
                    }
                    .padding(.leading, 14)
                    .padding(.top, 72)
                    .zIndex(790)
                }

                // Live Cross-Team Interference Drama Banner (ultra-compact micro-chip)
                if let banner = choreographer.activeInterTeamBanner,
                   now.timeIntervalSince(banner.at) < 3.0 {
                    let cleanBanner = String(StorybookUI.stripLeadingEmoji(banner.text).prefix(10))
                    VStack {
                        HStack(spacing: 6) {
                            Image(systemName: banner.text.contains("全垒打") ? "flame.fill" : "bolt.fill")
                                .font(.system(size: 14, weight: .black))
                                .foregroundStyle(Color(red: 1.0, green: 0.90, blue: 0.42))
                            Text(cleanBanner)
                                .font(.system(size: 15, weight: .black, design: .rounded))
                                .foregroundStyle(StorybookUI.parchmentTop)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 22).padding(.vertical, 7)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.72, green: 0.24, blue: 0.14).opacity(0.96), Color(red: 0.42, green: 0.12, blue: 0.10).opacity(0.96)],
                                startPoint: .top, endPoint: .bottom
                            ),
                            in: Capsule()
                        )
                        .overlay(Capsule().stroke(StorybookUI.bronzeRim, lineWidth: 1.9))
                        .overlay(Capsule().inset(by: 2.2).stroke(StorybookUI.innerHighlight, lineWidth: 0.8))
                        .shadow(color: .black.opacity(0.55), radius: 10, y: 4)
                        .padding(.top, 86)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .zIndex(890)
                }

                // Showdown Central Gold Chest, 3D Impact Craters, 3D Crate Burst, 3D Projectiles & 3D FX all render directly in pure-Metal 3D Voxel!

                // Shared Border Mystery Crate overhead progress bar (3D crate renders inside Metal!)
                if let battle, isTeam, battle.kind == .standardWave, battle.lanes.count >= 2,
                   let crate = battle.activeBorderCrate {
                    borderMysteryCrateView(crate: crate, battle: battle, camera: combatCamera, now: now)
                        .zIndex(812)
                }

                // 2.5D Ground Unit Overhead Bars & Nameplates (projected through live 3D camera for 0.00px lock!)
                if let battle {
                    groundCombatEntities(engine: eng, battle: battle, camera: combatCamera, now: now)
                }

                // Flying Gold Stars (Mobs -> Contributing Hero Nameplates)
                ForEach(choreographer.goldStars) { star in
                    goldStarFlightView(star: star, camera: combatCamera, now: now)
                        .zIndex(850)
                }

                // Spring Damage & Heal Floating Numbers (<= 18)
                ForEach(choreographer.floatNumbers) { num in
                    floatingNumberView(num: num, camera: combatCamera, now: now)
                        .zIndex(860)
                }

                // Knocked-Flying Monsters vaulting right OVER the dividing border into rival territory!
                ForEach(choreographer.flyingMobs) { fm in
                    flyingMobArcView(fm: fm, camera: combatCamera, now: now)
                        .zIndex(875)
                }

                // Whimsical Pixel Gadgets arching from the shared border crate into lanes!
                ForEach(choreographer.flyingGadgets) { fg in
                    flyingGadgetArcView(fg: fg, camera: combatCamera, now: now)
                        .zIndex(880)
                }

                // 3D Voxel Metal engine renders arena atmosphere & tilt-shift directly (no 2D foreground leaves!)

                // Final Boss Live Multi-Color Damage Share Tug-of-War Bar with Sparks
                if let battle, battle.kind == .finalBoss, isTeam {
                    finalBossTugOfWarBar(engine: eng, now: now)
                        .zIndex(910)
                }

                // Impact Screen Flash
                if flashOpacity > 0.01 {
                    choreographer.flashColor
                        .opacity(flashOpacity)
                        .frame(width: 1280, height: 720)
                        .allowsHitTesting(false)
                        .zIndex(950)
                }
            }
        }
    }

    // MARK: - Stage Backdrop & Team Arena Dividers (Zero Confusing Top/Bottom Split!)

    @ViewBuilder
    private func stageBackdropLayers(theme: MeadowMapTheme, stage: Int, kind: AutoChessBattleKind, teamCount: Int) -> some View {
        let env: VoxelCombatEnvironment = {
            if kind == .finalBoss { return theme == .skyIsland ? .skyBastionSanctum : .meadowObsidianSanctum }
            if theme == .skyIsland { return teamCount >= 3 ? .skyBastionSanctum : .skyCelestialDais }
            if kind == .teamShowdown && teamCount >= 3 { return .meadowHighlandTower }
            return .meadowRiverside
        }()
        if let voxel = VoxelSpriteBaker.shared.backdropImage(environment: env, stage: stage) {
            Image(uiImage: voxel)
                .resizable()
                .scaledToFill()
                .frame(width: 1280, height: 720)
                .clipped()
        } else {
            Color(red: 0.12, green: 0.18, blue: 0.14)
        }
    }

    @ViewBuilder
    private func backdropAsset(_ name: String) -> some View {
        if let img = UIImage(named: name) {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: 1280, height: 720)
                .clipped()
        } else {
            Color(red: 0.12, green: 0.18, blue: 0.14)
        }
    }

    @ViewBuilder
    private func stageGradeTint(stage: Int, kind: AutoChessBattleKind) -> some View {
        let tint: Color = {
            if kind == .finalBoss { return Color(red: 0.25, green: 0.06, blue: 0.14).opacity(0.28) }
            switch stage % 4 {
            case 2: return Color(red: 0.96, green: 0.58, blue: 0.20).opacity(0.14) // Amber dusk
            case 3: return Color(red: 0.12, green: 0.18, blue: 0.44).opacity(0.22) // Moonlit
            case 0: return Color(red: 0.56, green: 0.18, blue: 0.08).opacity(0.16) // Ember
            default: return .clear
            }
        }()
        tint.allowsHitTesting(false)
    }

    private static func mutedTurfTint(for teamIndex: Int) -> Color {
        switch ((teamIndex % 3) + 3) % 3 {
        case 0: return Color(red: 0.72, green: 0.27, blue: 0.22) // Warm terracotta crimson
        case 1: return Color(red: 0.19, green: 0.42, blue: 0.68) // Soft slate cerulean
        default: return Color(red: 0.76, green: 0.56, blue: 0.18) // Sunlit ochre amber
        }
    }

    /// Grounded 2.5D one-point perspective dividing flagstone/marble path (narrow at the distant treeline,
    /// widening naturally toward the camera foreground) with foreshortened pixel pillars, muted ground-only
    /// lighting glaze, and refined parchment camp pennants — zero flat neon strips or floating horizon bars.
    @ViewBuilder
    private func teamTerritoryAndDividers(battle: AutoChessBattleState, theme: MeadowMapTheme, now: Date) -> some View {
        let t = now.timeIntervalSinceReferenceDate
        let pulse = 0.68 + 0.32 * sin(t * 2.8)
        let laneCount = battle.lanes.count
        let dividerCount = max(1, laneCount - 1)
        let isSky = theme == .skyIsland
        let pillarAsset = isSky ? "SkyMarblePillar" : "MapPropRuinedPillar"
        let accentAsset = isSky ? "SkyCrystalCluster" : "MiniGameBrazier"
        let yFar: CGFloat = isSky ? 446 : 334
        let yNear: CGFloat = 626
        let daisY: CGFloat = isSky ? 508 : 468
        let topHalfW: CGFloat = laneCount == 2 ? (isSky ? 12 : 7) : (isSky ? 8.5 : 5)
        let botHalfW: CGFloat = laneCount == 2 ? 27 : 19

        let flashes: [CGFloat] = (0..<dividerCount).map { divIdx in
            guard let fAt = choreographer.barrierFlashAt[divIdx] else { return 0 }
            let age = now.timeIntervalSince(fAt)
            guard age >= 0 && age < 0.75 else { return 0 }
            return CGFloat(1.0 - age / 0.75)
        }

        ZStack {
            // 1. Perspective-projected Canvas strictly resting on the walkable ground plane (`y = 334...626`)
            Canvas { ctx, size in
                func seamX(_ divIdx: Int, _ y: CGFloat) -> CGFloat {
                    AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: laneCount, atY: y)
                }
                func zoneTrapezoid(_ laneIdx: Int) -> Path {
                    let leftFar: CGFloat = laneIdx == 0 ? 0 : seamX(laneIdx - 1, yFar)
                    let rightFar: CGFloat = laneIdx == laneCount - 1 ? size.width : seamX(laneIdx, yFar)
                    let leftNear: CGFloat = laneIdx == 0 ? 0 : seamX(laneIdx - 1, yNear)
                    let rightNear: CGFloat = laneIdx == laneCount - 1 ? size.width : seamX(laneIdx, yNear)
                    var p = Path()
                    p.move(to: CGPoint(x: leftFar, y: yFar))
                    p.addLine(to: CGPoint(x: rightFar, y: yFar))
                    p.addLine(to: CGPoint(x: rightNear, y: yNear))
                    p.addLine(to: CGPoint(x: leftNear, y: yNear))
                    p.closeSubpath()
                    return p
                }

                // Delicate atmospheric tint glaze per trapezoidal turf (fades invisibly into the painted treeline)
                for lane in battle.lanes {
                    let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                    let tint = Self.mutedTurfTint(for: teamIdx)
                    let trap = zoneTrapezoid(lane.laneIndex)
                    ctx.fill(
                        trap,
                        with: .linearGradient(
                            Gradient(colors: [
                                tint.opacity(0.0),
                                tint.opacity(isSky ? 0.07 : 0.08),
                                tint.opacity(isSky ? 0.13 : 0.15)
                            ]),
                            startPoint: CGPoint(x: 0, y: yFar),
                            endPoint: CGPoint(x: 0, y: yNear)
                        )
                    )
                    if lane.chillRemaining > 0 {
                        ctx.fill(
                            trap,
                            with: .linearGradient(
                                Gradient(colors: [
                                    Color.cyan.opacity(0.0),
                                    Color(red: 0.42, green: 0.84, blue: 0.98).opacity(0.20),
                                    Color(red: 0.56, green: 0.90, blue: 1.0).opacity(0.30)
                                ]),
                                startPoint: CGPoint(x: 0, y: yFar),
                                endPoint: CGPoint(x: 0, y: yNear)
                            )
                        )
                    } else if lane.giantBoostRemaining > 0 {
                        ctx.fill(
                            trap,
                            with: .linearGradient(
                                Gradient(colors: [
                                    Color.orange.opacity(0.0),
                                    Color(red: 0.98, green: 0.78, blue: 0.32).opacity(0.16),
                                    Color(red: 0.94, green: 0.62, blue: 0.18).opacity(0.22)
                                ]),
                                startPoint: CGPoint(x: 0, y: yFar),
                                endPoint: CGPoint(x: 0, y: yNear)
                            )
                        )
                    }
                }

                // Carved perspective stone flagstone border path along each seam
                for divIdx in 0..<dividerCount {
                    let flash = flashes[divIdx]
                    let jitter: CGFloat = flash > 0 ? CGFloat(sin(t * 54)) * 2.4 * flash : 0
                    let farX = seamX(divIdx, yFar) + jitter * 0.45
                    let nearX = seamX(divIdx, yNear) + jitter

                    func interpX(_ u: CGFloat) -> CGFloat { farX + (nearX - farX) * u }
                    func interpHalfW(_ u: CGFloat) -> CGFloat { topHalfW + (botHalfW - topHalfW) * u }

                    let leftTint = Self.mutedTurfTint(for: battle.lanes[divIdx].teamIndices.first ?? divIdx)
                    let rightTint = Self.mutedTurfTint(for: battle.lanes[min(laneCount - 1, divIdx + 1)].teamIndices.first ?? (divIdx + 1))

                    // Soft warm/cool ambient haze kissing the dirt beside either side of the stones (no hard color strips!)
                    var leftGlow = Path()
                    leftGlow.move(to: CGPoint(x: farX - topHalfW - 14, y: yFar))
                    leftGlow.addLine(to: CGPoint(x: farX - topHalfW + 1, y: yFar))
                    leftGlow.addLine(to: CGPoint(x: nearX - botHalfW + 2, y: yNear))
                    leftGlow.addLine(to: CGPoint(x: nearX - botHalfW - 44, y: yNear))
                    leftGlow.closeSubpath()
                    ctx.fill(
                        leftGlow,
                        with: .linearGradient(
                            Gradient(colors: [leftTint.opacity(0.0), leftTint.opacity(0.20)]),
                            startPoint: CGPoint(x: nearX - botHalfW - 44, y: yNear),
                            endPoint: CGPoint(x: nearX - botHalfW, y: yNear)
                        )
                    )

                    var rightGlow = Path()
                    rightGlow.move(to: CGPoint(x: farX + topHalfW - 1, y: yFar))
                    rightGlow.addLine(to: CGPoint(x: farX + topHalfW + 14, y: yFar))
                    rightGlow.addLine(to: CGPoint(x: nearX + botHalfW + 44, y: yNear))
                    rightGlow.addLine(to: CGPoint(x: nearX + botHalfW - 2, y: yNear))
                    rightGlow.closeSubpath()
                    ctx.fill(
                        rightGlow,
                        with: .linearGradient(
                            Gradient(colors: [rightTint.opacity(0.20), rightTint.opacity(0.0)]),
                            startPoint: CGPoint(x: nearX + botHalfW, y: yNear),
                            endPoint: CGPoint(x: nearX + botHalfW + 44, y: yNear)
                        )
                    )

                    // Grounded sunken earth AO trench shadow under the trapezoidal flagstones
                    var aoPath = Path()
                    aoPath.move(to: CGPoint(x: farX - topHalfW - 4, y: yFar))
                    aoPath.addLine(to: CGPoint(x: farX + topHalfW + 4, y: yFar))
                    aoPath.addLine(to: CGPoint(x: nearX + botHalfW + 11, y: yNear))
                    aoPath.addLine(to: CGPoint(x: nearX - botHalfW - 11, y: yNear))
                    aoPath.closeSubpath()
                    ctx.fill(aoPath, with: .color(Color(red: 0.08, green: 0.07, blue: 0.05).opacity(isSky ? 0.24 : 0.44)))

                    // Recessed mortar bed
                    var bedPath = Path()
                    bedPath.move(to: CGPoint(x: farX - topHalfW, y: yFar))
                    bedPath.addLine(to: CGPoint(x: farX + topHalfW, y: yFar))
                    bedPath.addLine(to: CGPoint(x: nearX + botHalfW, y: yNear))
                    bedPath.addLine(to: CGPoint(x: nearX - botHalfW, y: yNear))
                    bedPath.closeSubpath()
                    let bedColor = isSky
                        ? Color(red: 0.42, green: 0.39, blue: 0.33).opacity(0.76)
                        : Color(red: 0.16, green: 0.14, blue: 0.11).opacity(0.84)
                    ctx.fill(bedPath, with: .color(bedColor))

                    // Foreshortened individual weathered flagstones (`u^1.45` compression near the horizon)
                    let slabCount = 12
                    for s in 0..<slabCount {
                        let u0 = pow(CGFloat(s) / CGFloat(slabCount), 1.42)
                        let u1 = pow(CGFloat(s + 1) / CGFloat(slabCount), 1.42)
                        let gap = (u1 - u0) * 0.14
                        let a0 = u0 + gap * 0.5
                        let a1 = u1 - gap * 0.5
                        let sy0 = yFar + (yNear - yFar) * a0
                        let sy1 = yFar + (yNear - yFar) * a1
                        let cx0 = interpX(a0)
                        let cx1 = interpX(a1)
                        let hw0 = interpHalfW(a0) * 0.86
                        let hw1 = interpHalfW(a1) * 0.86
                        let shadeVar: Double = (s % 3 == 0 ? 0.04 : (s % 2 == 0 ? -0.03 : 0.01))

                        var slab = Path()
                        slab.move(to: CGPoint(x: cx0 - hw0, y: sy0))
                        slab.addLine(to: CGPoint(x: cx0 + hw0, y: sy0))
                        slab.addLine(to: CGPoint(x: cx1 + hw1, y: sy1))
                        slab.addLine(to: CGPoint(x: cx1 - hw1, y: sy1))
                        slab.closeSubpath()

                        let topCol = isSky
                            ? Color(red: 0.88 + shadeVar, green: 0.85 + shadeVar, blue: 0.78 + shadeVar).opacity(0.92)
                            : Color(red: 0.56 + shadeVar, green: 0.52 + shadeVar, blue: 0.44 + shadeVar).opacity(0.88)
                        let botCol = isSky
                            ? Color(red: 0.73 + shadeVar, green: 0.69 + shadeVar, blue: 0.61 + shadeVar).opacity(0.92)
                            : Color(red: 0.39 + shadeVar, green: 0.36 + shadeVar, blue: 0.30 + shadeVar).opacity(0.90)
                        ctx.fill(
                            slab,
                            with: .linearGradient(
                                Gradient(colors: [topCol, botCol]),
                                startPoint: CGPoint(x: cx0, y: sy0),
                                endPoint: CGPoint(x: cx1, y: sy1)
                            )
                        )
                        // Subtle warm sunlit north-edge highlight on each stone slab
                        var bevel = Path()
                        bevel.move(to: CGPoint(x: cx0 - hw0 * 0.92, y: sy0 + 0.8))
                        bevel.addLine(to: CGPoint(x: cx0 + hw0 * 0.92, y: sy0 + 0.8))
                        ctx.stroke(bevel, with: .color(Color(red: 1.0, green: 0.97, blue: 0.88).opacity(isSky ? 0.65 : 0.36)), lineWidth: max(0.8, 1.8 * a0))

                        // Subtle mossy stone specks on Meadow outer joints
                        if !isSky && s >= 2 && s % 2 == 1 {
                            let side: CGFloat = s % 4 == 1 ? -1 : 1
                            let mx = cx1 + side * (hw1 + 1.5)
                            let mr = 2.0 + 3.2 * a1
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: mx - mr, y: sy1 - mr * 0.55, width: mr * 2, height: mr * 1.1)),
                                with: .color(Color(red: 0.28, green: 0.40, blue: 0.20).opacity(0.68))
                            )
                        }
                    }

                    // Recessed carved gilt rune seam pulsing softly down the stone centerline
                    var core = Path()
                    core.move(to: CGPoint(x: farX, y: yFar + 4))
                    core.addLine(to: CGPoint(x: nearX, y: yNear - 4))
                    let runeGlowColor = flash > 0.05
                        ? Color(red: 1.0, green: 0.96, blue: 0.78).opacity(Double(0.55 + 0.45 * flash))
                        : Color(red: 0.96, green: 0.80, blue: 0.40).opacity(0.28 + 0.20 * pulse)
                    ctx.stroke(core, with: .color(runeGlowColor), lineWidth: (laneCount == 2 ? 2.0 : 1.5) + flash * 6.0)

                    // Flat foreshortened circular medallion inlaid where the shared mystery crate hovers
                    let midU: CGFloat = (daisY - yFar) / (yNear - yFar)
                    let midX = interpX(midU)
                    let daisRx: CGFloat = (laneCount == 2 ? 26 : 19)
                    let daisRy: CGFloat = daisRx * 0.34
                    let daisRect = CGRect(x: midX - daisRx, y: daisY - daisRy, width: daisRx * 2, height: daisRy * 2)
                    ctx.fill(Path(ellipseIn: daisRect), with: .color(isSky ? Color(red: 0.86, green: 0.82, blue: 0.72).opacity(0.88) : Color(red: 0.44, green: 0.40, blue: 0.33).opacity(0.88)))
                    ctx.stroke(Path(ellipseIn: daisRect.insetBy(dx: 2, dy: 1)), with: .color(runeGlowColor), lineWidth: 1.4 + flash * 1.6)

                    // Soft warm golden ripple ellipse painted onto the ground when a mob/gadget vaults across!
                    if flash > 0.06 {
                        let expand = 1.0 - flash
                        let rx = daisRx + expand * 78
                        let ry = rx * 0.34
                        let rRect = CGRect(x: midX - rx, y: daisY - ry, width: rx * 2, height: ry * 2)
                        ctx.stroke(Path(ellipseIn: rRect), with: .color(Color(red: 1.0, green: 0.94, blue: 0.70).opacity(Double(flash) * 0.88)), lineWidth: 3.0 * flash)
                    }

                    // Soft ambient torch / crystal pools kissing the flagstones at the far and near boundary pillars
                    let poolColor = isSky ? Color(red: 0.62, green: 0.90, blue: 1.0) : Color(red: 1.0, green: 0.76, blue: 0.36)
                    let farPool = CGRect(x: farX - 24, y: yFar - 6, width: 48, height: 18)
                    ctx.fill(Path(ellipseIn: farPool), with: .color(poolColor.opacity(0.18 + 0.06 * pulse)))
                    let nearPool = CGRect(x: nearX - 54, y: 562, width: 108, height: 34)
                    ctx.fill(Path(ellipseIn: nearPool), with: .color(poolColor.opacity(0.24 + 0.08 * pulse)))
                }
            }
            .frame(width: 1280, height: 720)

            // 2. Refined parchment storybook camp pennant emblems (no neon horizontal tape cutting through trees!)
            ForEach(battle.lanes) { lane in
                let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                let sealColor = Self.mutedTurfTint(for: teamIdx)
                let labelX: CGFloat = {
                    if laneCount == 2 { return lane.laneIndex == 0 ? 114 : 1166 }
                    switch lane.laneIndex {
                    case 0: return 106
                    case 1: return 534
                    default: return 958
                    }
                }()
                HStack(spacing: 5) {
                    Circle()
                        .fill(sealColor)
                        .frame(width: laneCount == 2 ? 10 : 8.5, height: laneCount == 2 ? 10 : 8.5)
                        .overlay(Circle().stroke(Color(red: 0.95, green: 0.87, blue: 0.66), lineWidth: 1.1))
                    Text("\(AutoChessTeamTheme.name(for: teamIdx))阵地")
                        .font(.system(size: laneCount == 2 ? 12 : 10.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(red: 0.19, green: 0.16, blue: 0.12))
                    if lane.chillRemaining > 0 {
                        Text("❄\(Int(ceil(lane.chillRemaining)))s")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(Color(red: 0.08, green: 0.48, blue: 0.68))
                    } else if lane.giantBoostRemaining > 0 {
                        Text("🍄\(Int(ceil(lane.giantBoostRemaining)))s")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(Color(red: 0.76, green: 0.36, blue: 0.06))
                    }
                }
                .padding(.horizontal, laneCount == 2 ? 11 : 8)
                .padding(.vertical, 3.5)
                .background(Color(red: 0.96, green: 0.94, blue: 0.88).opacity(0.88), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(red: 0.62, green: 0.52, blue: 0.34).opacity(0.82), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.32), radius: 4, y: 2)
                .position(x: labelX, y: 286)
            }

            // 3. Foreshortened HD-2D boundary pillars & braziers/crystals (distant = ~0.5× scale, foreground = 1.0× scale!)
            ForEach(0..<dividerCount, id: \.self) { divIdx in
                let farX = AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: laneCount, atY: yFar)
                let nearX = AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: laneCount, atY: 576)
                let flash = flashes[divIdx]
                let farPillarH: CGFloat = laneCount == 2 ? 44 : 36
                let farAccentH: CGFloat = laneCount == 2 ? 27 : 22
                let nearPillarH: CGFloat = laneCount == 2 ? 86 : 68
                let nearAccentH: CGFloat = laneCount == 2 ? 50 : 40
                let leftSeal = Self.mutedTurfTint(for: battle.lanes[divIdx].teamIndices.first ?? divIdx)
                let rightSeal = Self.mutedTurfTint(for: battle.lanes[min(laneCount - 1, divIdx + 1)].teamIndices.first ?? (divIdx + 1))

                // Distant treeline pillar + brazier/crystal (smaller & softer for aerial depth)
                Ellipse()
                    .fill(Color.black.opacity(0.30))
                    .frame(width: farPillarH * 0.95, height: farPillarH * 0.28)
                    .position(x: farX, y: yFar + 2)
                if let pImg = VoxelSpriteBaker.shared.worldAssetImage(named: pillarAsset) {
                    Image(uiImage: pImg)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: farPillarH)
                        .opacity(0.92)
                        .position(x: farX, y: yFar - farPillarH * 0.38)
                }
                if let aImg = VoxelSpriteBaker.shared.worldAssetImage(named: accentAsset) {
                    Image(uiImage: aImg)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: farAccentH)
                        .position(x: farX, y: yFar - farAccentH * 0.14)
                }

                // Foreground rim pillar + brazier/crystal (larger, anchoring true oblique 2.5D depth)
                Ellipse()
                    .fill(Color.black.opacity(0.42))
                    .frame(width: nearPillarH * 0.92, height: nearPillarH * 0.28)
                    .position(x: nearX, y: 586)
                if let pImg = VoxelSpriteBaker.shared.worldAssetImage(named: pillarAsset) {
                    Image(uiImage: pImg)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: nearPillarH)
                        .shadow(color: .black.opacity(0.42), radius: 5, y: 3)
                        .position(x: nearX, y: 584 - nearPillarH * 0.42)
                }
                if let aImg = VoxelSpriteBaker.shared.worldAssetImage(named: accentAsset) {
                    Image(uiImage: aImg)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: nearAccentH)
                        .position(x: nearX, y: 580 - nearAccentH * 0.22)
                }

                // Refined brass-rimmed duel medallion hovering calmly above the far boundary pillar
                if laneCount == 2 {
                    ZStack {
                        if flash > 0.05 {
                            Circle()
                                .fill(Color(red: 1.0, green: 0.92, blue: 0.62).opacity(Double(flash) * 0.55))
                                .frame(width: 72, height: 72)
                        }
                        Circle()
                            .fill(LinearGradient(colors: [leftSeal, rightSeal], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 46, height: 46)
                            .overlay(Circle().stroke(Color(red: 0.95, green: 0.85, blue: 0.56), lineWidth: 2.5))
                            .shadow(color: .black.opacity(0.42), radius: 6, y: 3)
                        Text("VS")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .scaleEffect(1.0 + flash * 0.18)
                    .position(x: farX, y: 212)
                } else {
                    HStack(spacing: 3) {
                        Circle().fill(leftSeal).frame(width: 8, height: 8)
                        Text("⚔")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(Color(red: 0.48, green: 0.36, blue: 0.14))
                        Circle().fill(rightSeal).frame(width: 8, height: 8)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color(red: 0.96, green: 0.94, blue: 0.88).opacity(0.88), in: Capsule())
                    .overlay(Capsule().stroke(Color(red: 0.64, green: 0.52, blue: 0.32), lineWidth: 1.2))
                    .shadow(color: .black.opacity(0.30), radius: 3, y: 2)
                    .scaleEffect(1.0 + flash * 0.16)
                    .position(x: farX, y: yFar - (isSky ? 54 : 60))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Live Head-to-Head Progress Race Strip right under Top HUD.
    @ViewBuilder
    private func teamRaceHeaderStrip(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> some View {
        let sortedByLead = battle.lanes.sorted { $0.progressFraction > $1.progressFraction }
        let leadLaneIndex = (sortedByLead.first?.progressFraction ?? 0) > (sortedByLead.dropFirst().first?.progressFraction ?? 0) + 0.02
            ? sortedByLead.first?.laneIndex : nil

        VStack {
            HStack(spacing: 12) {
                ForEach(battle.lanes) { lane in
                    let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                    let teamColor = AutoChessTeamTheme.color(for: teamIdx)
                    let pct = Int((lane.progressFraction * 100).rounded())
                    let isLeading = leadLaneIndex == lane.laneIndex
                    let syn = eng.activeSynergies(forTeam: teamIdx).filter { $0.tier > .none }
                    HStack(spacing: 7) {
                        HStack(spacing: 4) {
                            Text(AutoChessTeamTheme.badge(for: teamIdx))
                            Text(AutoChessTeamTheme.name(for: teamIdx))
                                .font(.system(size: 14, weight: .black, design: .rounded))
                            if isLeading {
                                Text("👑领先")
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(.yellow)
                            }
                            if lane.moraleBoostRemaining > 0 {
                                Text("🔥狂暴")
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(.orange)
                            }
                            if lane.giantBoostRemaining > 0 {
                                Text("🍄巨")
                                    .font(.system(size: 10.5, weight: .black))
                                    .foregroundStyle(.yellow)
                            }
                            if lane.chillRemaining > 0 {
                                Text("🧊冻")
                                    .font(.system(size: 10.5, weight: .black))
                                    .foregroundStyle(.cyan)
                            }
                        }
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.18)).frame(width: battle.lanes.count == 2 ? 144 : 88, height: 10)
                            Capsule()
                                .fill(LinearGradient(colors: [teamColor, teamColor.opacity(0.75)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, (battle.lanes.count == 2 ? 144 : 88) * CGFloat(lane.progressFraction)), height: 10)
                        }
                        Text(lane.completed ? "已击破!" : "\(pct)%")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(lane.completed ? .yellow : .white)

                        if let topSyn = syn.first {
                            Text("\(topSyn.faction.icon)\(topSyn.totalCount)")
                                .font(.system(size: 11, weight: .black))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(synergyTierColor(topSyn.tier), in: Capsule())
                        }
                        frontlineStatusPill(lane: lane, compact: true)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11).padding(.vertical, 5)
                    .background(.black.opacity(0.74), in: Capsule())
                    .overlay(Capsule().stroke(isLeading ? MiniGamePalette.goldBright : teamColor.opacity(0.88), lineWidth: isLeading ? 2 : 1.2))
                }
            }
            .padding(.top, 70)
            Spacer()
        }
        .allowsHitTesting(false)
    }

    /// Interactive golden mystery chest perched directly astride the dividing pillar, showing a live damage race bar.
    @ViewBuilder
    private func borderMysteryCrateView(crate: AutoChessBorderCrate, battle: AutoChessBattleState, camera: VoxelCombatCamera, now: Date) -> some View {
        let t = now.timeIntervalSinceReferenceDate
        let isTwo = battle.lanes.count == 2
        let x = AutoChessBattleChoreographer.dividerX(index: crate.dividerIndex, laneCount: battle.lanes.count)
        let bob = CGFloat(sin(t * 5.2)) * 5.0
        let wiggle = sin(t * 8.4) * 5.5
        let size: CGFloat = isTwo ? 74 : 58
        let leftLane = crate.contenderLanes.first ?? crate.dividerIndex
        let rightLane = crate.contenderLanes.dropFirst().first ?? (crate.dividerIndex + 1)
        let leftTeam = battle.lanes.first(where: { $0.laneIndex == leftLane })?.teamIndices.first ?? leftLane
        let rightTeam = battle.lanes.first(where: { $0.laneIndex == rightLane })?.teamIndices.first ?? rightLane
        let leftFrac = CGFloat(crate.progressFraction(forLane: leftLane))
        let rightFrac = CGFloat(crate.progressFraction(forLane: rightLane))
        let halfW: CGFloat = isTwo ? 50 : 38

        VStack(spacing: 3) {
            Text("🎁 抢盲盒!")
                .font(.system(size: isTwo ? 11 : 9.5, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(
                    LinearGradient(colors: [Color.orange, Color(red: 0.92, green: 0.56, blue: 0.08)], startPoint: .leading, endPoint: .trailing),
                    in: Capsule()
                )
                .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.4))
                .shadow(color: .black.opacity(0.6), radius: 4, y: 2)

            ZStack {
                // Chest body rendered in 3D Metal; keep subtle glow ring & damage race bar!
                Circle()
                    .fill(RadialGradient(colors: [Color.yellow.opacity(0.42), Color.orange.opacity(0.14), .clear], center: .center, startRadius: 8, endRadius: size * 0.78))
                    .frame(width: size * 1.48, height: size * 1.48)
                    .scaleEffect(0.92 + 0.14 * CGFloat(abs(sin(t * 4.5))))
                Color.clear
                    .frame(width: size, height: size)
            }

            // Dual-sided race bar showing each neighbor lane filling toward the center lock!
            HStack(spacing: 2) {
                ZStack(alignment: .trailing) {
                    Capsule().fill(Color.black.opacity(0.78)).frame(width: halfW, height: 8)
                    Capsule()
                        .fill(AutoChessTeamTheme.color(for: leftTeam))
                        .frame(width: max(3, halfW * leftFrac), height: 8)
                }
                Circle()
                    .fill(MiniGamePalette.goldBright)
                    .frame(width: 7, height: 7)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.78)).frame(width: halfW, height: 8)
                    Capsule()
                        .fill(AutoChessTeamTheme.color(for: rightTeam))
                        .frame(width: max(3, halfW * rightFrac), height: 8)
                }
            }
            .padding(.horizontal, 4).padding(.vertical, 2.5)
            .background(Color.black.opacity(0.68), in: Capsule())
            .overlay(Capsule().stroke(MiniGamePalette.goldBright.opacity(0.85), lineWidth: 1.1))
        }
        .position(camera.projectLogical(CGPoint(x: x, y: 428)))
        .allowsHitTesting(false)
    }

    /// Lightweight overhead callout pinned 0px above the real 3D tumbling voxel monster rendered in Metal!
    @ViewBuilder
    private func flyingMobArcView(fm: AutoChessFlyingMob, camera: VoxelCombatCamera, now: Date) -> some View {
        let rawT = now.timeIntervalSince(fm.startedAt) / max(0.1, fm.duration)
        if rawT >= 0 && rawT <= 1.04 {
            let p = Float(min(1.0, max(0.0, rawT)))
            let wpFrom = AutoChessCombatProjection.screenToWorld(fm.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(fm.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * p
            let curZ = sin(p * Float.pi) * Float(fm.arcHeight) * 0.042 + 2.8
            let screenPt = camera.worldToScreen(SIMD3(curXY.x, curXY.y, curZ))
            Text("💫 拍飞啦!")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Color.red.opacity(0.92), in: Capsule())
                .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.2))
                .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                .position(x: screenPt.x, y: screenPt.y - 10)
                .allowsHitTesting(false)
        }
    }

    /// Lightweight overhead label pinned 0px above the real 3D tumbling voxel gadget rendered in Metal!
    @ViewBuilder
    private func flyingGadgetArcView(fg: AutoChessFlyingGadget, camera: VoxelCombatCamera, now: Date) -> some View {
        let rawT = now.timeIntervalSince(fg.startedAt) / max(0.1, fg.duration)
        if rawT >= 0 && rawT <= 1.02 {
            let p = Float(min(1.0, max(0.0, rawT)))
            let wpFrom = AutoChessCombatProjection.screenToWorld(fg.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(fg.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * p
            let curZ = sin(p * Float.pi) * Float(fg.arcHeight) * 0.042 + 2.6
            let screenPt = camera.worldToScreen(SIMD3(curXY.x, curXY.y, curZ))
            let tint: Color = fg.gadget.targetsRival ? .cyan : MiniGamePalette.goldBright
            Text(fg.label)
                .font(.system(size: 10.5, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Color.black.opacity(0.84), in: Capsule())
                .overlay(Capsule().stroke(tint, lineWidth: 1.3))
                .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                .position(x: screenPt.x, y: screenPt.y - 10)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func formationRowGuides(battle: AutoChessBattleState) -> some View {
        let laneCount = battle.lanes.count
        let isSolo = laneCount == 1
        let isTwo = laneCount == 2
        let rows: [(row: AutoChessFormationRow, tint: Color, full: String, mid: String, mini: String)] = [
            (.back, Color(red: 0.45, green: 0.78, blue: 1.0), "后排 · 远程", "后排", "后"),
            (.mid, Color(red: 0.98, green: 0.82, blue: 0.36), "中排 · 游击", "中排", "中"),
            (.front, Color(red: 1.0, green: 0.50, blue: 0.36), "前排 · 近战", "前排", "前")
        ]
        ZStack {
            ForEach(battle.lanes) { lane in
                ForEach(rows, id: \.row) { entry in
                    let rx = AutoChessBattleChoreographer.projectDepth(
                        entry.row.deployDepth,
                        laneIndex: lane.laneIndex,
                        laneCount: laneCount,
                        kind: battle.kind
                    )
                    // Delicate perspective depth tick resting on the walkable ground plane
                    let farOffset = (640 - rx) * 0.06
                    let nearOffset = (rx - 640) * 0.04
                    Path { p in
                        p.move(to: CGPoint(x: rx + farOffset, y: 338))
                        p.addLine(to: CGPoint(x: rx + nearOffset, y: 558))
                    }
                    .stroke(Color.white.opacity(0.20), style: StrokeStyle(lineWidth: 1.1, dash: [4, 7]))

                    Text(isSolo ? entry.full : (isTwo ? entry.mid : entry.mini))
                        .font(.system(size: isSolo ? 10 : 9, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.98, green: 0.96, blue: 0.90).opacity(0.92))
                        .padding(.horizontal, isSolo ? 7.5 : 5)
                        .padding(.vertical, 1.5)
                        .background(Color.black.opacity(0.42), in: Capsule())
                        .overlay(Capsule().stroke(Color(red: 0.96, green: 0.90, blue: 0.72).opacity(0.45), lineWidth: 0.8))
                        .position(x: rx + farOffset, y: isSolo ? 316 : 322)
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func frontlineStatusPill(lane: AutoChessLaneBattle, compact: Bool) -> some View {
        let hasExposed = lane.unitPositions.values.contains { $0.motion == .exposed }
        if lane.frontlineHolding {
            HStack(spacing: 3) {
                Image(systemName: "shield.fill")
                    .font(.system(size: compact ? 8.5 : 10.5, weight: .bold))
                Text("+12%")
                    .font(.system(size: compact ? 9.5 : 11.5, weight: .black, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(StorybookUI.parchmentTop)
            .padding(.horizontal, compact ? 5 : 8)
            .padding(.vertical, compact ? 1.5 : 3)
            .background(Color(red: 0.14, green: 0.48, blue: 0.36).opacity(0.90), in: Capsule())
            .overlay(Capsule().stroke(Color(red: 0.56, green: 0.88, blue: 0.72).opacity(0.80), lineWidth: 1))
        } else if hasExposed {
            HStack(spacing: 3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: compact ? 8.5 : 10.5, weight: .bold))
                Text("-25%")
                    .font(.system(size: compact ? 9.5 : 11.5, weight: .black, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 5 : 8)
            .padding(.vertical, compact ? 1.5 : 3)
            .background(Color(red: 0.76, green: 0.24, blue: 0.14).opacity(0.92), in: Capsule())
            .overlay(Capsule().stroke(StorybookUI.bronzeRim, lineWidth: 1.1))
        }
    }

    private func roleSymbol(for pose: AutoChessUnitPose) -> String {
        if pose.row == .front { return "shield.fill" }
        if pose.isMelee { return "flame.fill" }
        switch pose.classID {
        case "ranger", "windstalker", "scout" where pose.isHero:
            return "arrow.up.right"
        default:
            return pose.species == "goblinArcher" || pose.species == "stingWasp" || pose.species == "acornBandit" ? "arrow.up.right" : "sparkles"
        }
    }

    // MARK: - Ground Combat Entities (Strict footY zIndex Depth Ordering + Y-Axis Declutter)

    @ViewBuilder
    private func groundCombatEntities(engine eng: AutoChessEngine, battle: AutoChessBattleState, camera: VoxelCombatCamera, now: Date) -> some View {
        let mvpID = eng.mvpStudentID()
        let heroesByID = Dictionary(uniqueKeysWithValues: eng.state.heroes.map { ($0.id, $0) })
        let camScale = camera.screenScaleFactor()
        let t = now.timeIntervalSinceReferenceDate
        let isThreeTeam = battle.lanes.count >= 3

        // Pre-pass: compute foot positions & resolve vertical label overlaps cleanly
        let unitFootPos: [String: (drawX: CGFloat, drawY: CGFloat, screenFoot: CGPoint)] = {
            var map: [String: (CGFloat, CGFloat, CGPoint)] = [:]
            for pose in choreographer.units {
                let isRangerClass = (pose.classID == "ranger" || pose.classID == "windstalker" || pose.classID == "scout") && pose.isHero
                let lungeDx: CGFloat = {
                    guard let lAt = pose.lungeAt else { return 0 }
                    let age = now.timeIntervalSince(lAt)
                    guard age >= 0 else { return 0 }
                    if pose.isMelee {
                        guard age < 0.46 else { return 0 }
                        let p = age / 0.46
                        if p < 0.28 { return -pose.facing * CGFloat(sin((p / 0.28) * .pi * 0.5)) * 12.0 * pose.scale }
                        if p < 0.55 { let s = (p - 0.28) / 0.27; return pose.facing * CGFloat(-12.0 + s * 56.0) * pose.scale }
                        let r = (p - 0.55) / 0.45
                        return pose.facing * CGFloat(44.0 * (1.0 - r * r)) * pose.scale
                    } else {
                        guard age < 0.48 else { return 0 }
                        let env = CGFloat(sin((age / 0.48) * .pi))
                        return pose.facing * env * (isRangerClass ? -12.0 : 14.0) * pose.scale
                    }
                }()
                let lane = battle.lanes.first(where: { $0.laneIndex == pose.laneIndex })
                let heroAlive = lane?.heroVitals[pose.ownerID]?.alive ?? true
                let swayX: CGFloat = (!pose.isMelee && !pose.isMoving && heroAlive)
                    ? CGFloat(sin(t * 1.9 + Double(pose.meleeSlotIndex) * 1.7 + Double(pose.homeY * 0.05))) * 3.5 * pose.scale
                    : 0
                let dx = pose.x + lungeDx + swayX
                let dy = pose.y
                let sf = camera.projectLogical(CGPoint(x: dx, y: dy))
                map[pose.id] = (dx, dy, sf)
            }
            return map
        }()

        let adjustedLabelY: [String: CGFloat] = {
            var entries: [(id: String, x: CGFloat, y: CGFloat, isHero: Bool)] = choreographer.units.compactMap { pose in
                guard let info = unitFootPos[pose.id] else { return nil }
                let baseY = info.screenFoot.y + (pose.isHero ? 14 : 11) * pose.scale * camScale
                return (pose.id, info.screenFoot.x, baseY, pose.isHero)
            }
            entries.sort { $0.y < $1.y }
            var placed: [(x: CGFloat, y: CGFloat, isHero: Bool)] = []
            var result: [String: CGFloat] = [:]
            for e in entries {
                var py = e.y
                for p in placed {
                    let xThresh: CGFloat = (e.isHero || p.isHero) ? 88 : 56
                    if abs(e.x - p.x) < xThresh && abs(py - p.y) < 18 {
                        py = p.y + 18
                    }
                }
                py = min(700, py)
                placed.append((e.x, py, e.isHero))
                result[e.id] = py
            }
            return result
        }()

        // 1. Heroes & Grounded Minions
        ForEach(choreographer.units) { pose in
            let lane = battle.lanes.first(where: { $0.laneIndex == pose.laneIndex })
            let vital = lane?.heroVitals[pose.ownerID]
            let heroAlive = vital?.alive ?? true
            let footInfo = unitFootPos[pose.id] ?? (pose.x, pose.y, camera.projectLogical(CGPoint(x: pose.x, y: pose.y)))
            let drawX = footInfo.drawX
            let drawY = footInfo.drawY
            let screenFoot = footInfo.screenFoot
            let pillY = adjustedLabelY[pose.id] ?? (screenFoot.y + 14 * pose.scale * camScale)
            let sym = roleSymbol(for: pose)

            if pose.isHero, let hero = heroesByID[pose.ownerID],
               let heroIdx = eng.state.heroes.firstIndex(where: { $0.id == hero.id }) {
                let alive = heroAlive
                let giantMult: CGFloat = (alive && pose.isMelee && (lane?.giantBoostRemaining ?? 0) > 0) ? 1.30 : 1.0
                let hopZ: Float = pose.isMoving ? Float(abs(sin(pose.movePhase)) * (pose.isMelee ? 0.58 : 0.26) * Double(pose.scale)) : 0
                let heroHeadZ: Float = 20.5 * (0.23 * Float(pose.scale) * Float(1.0 + Float(hero.star - 1) * 0.05) * Float(giantMult)) + hopZ + 0.35
                let headPt = camera.projectLogical(CGPoint(x: drawX, y: drawY), worldZ: heroHeadZ)
                let teamColor = eng.state.config.mode.isTeamMode
                    ? AutoChessTeamTheme.color(for: hero.teamIndex)
                    : MiniGamePalette.side(heroIdx)
                let isMVP = hero.id == mvpID && hero.personalScore > 0
                let rage = vital?.rageMark ?? hero.rageMark
                let isGiantHero = alive && pose.isMelee && (lane?.giantBoostRemaining ?? 0) > 0

                // Unified OVERHEAD HP Bar + Cyan Shield + SF Symbol Status Badges right above hero head!
                VStack(spacing: 2 * pose.scale) {
                    HStack(spacing: 3) {
                        if hero.reachedPersonalGoal || isMVP {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 11 * pose.scale, weight: .bold))
                                .foregroundStyle(MiniGamePalette.goldBright)
                                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                        }
                        if alive && pose.motion == .exposed {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 9.5 * pose.scale, weight: .black))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(Color(red: 0.80, green: 0.28, blue: 0.12).opacity(0.95), in: Circle())
                        }
                        if isGiantHero {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 9.5 * pose.scale, weight: .black))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(Color(red: 0.85, green: 0.45, blue: 0.10), in: Circle())
                        }
                        if rage {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 9.5 * pose.scale, weight: .black))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(Color(red: 0.82, green: 0.18, blue: 0.18), in: Circle())
                        }
                    }
                    if let vital {
                        let barW = max(60, 86 * pose.scale)
                        let barH = 7.5 * pose.scale
                        let hpFrac = CGFloat(vital.hp) / CGFloat(max(1, vital.maxHP))
                        let shieldFrac = min(1.0, CGFloat(vital.shield) / CGFloat(max(1, vital.maxHP)))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(red: 0.12, green: 0.09, blue: 0.08).opacity(0.86)).frame(width: barW, height: barH)
                            Capsule()
                                .fill(alive ? (hpFrac <= 0.25 ? Color.orange : Color(red: 0.26, green: 0.78, blue: 0.40)) : Color.red)
                                .frame(width: max(0, barW * hpFrac), height: barH)
                            if vital.shield > 0 && alive {
                                Capsule()
                                    .fill(StorybookUI.auroraCyan.opacity(0.95))
                                    .frame(width: max(3, barW * shieldFrac), height: 2.8 * pose.scale)
                                    .offset(y: -2.2 * pose.scale)
                            }
                            Capsule().stroke(StorybookUI.bronzeRim.opacity(0.55), lineWidth: 0.8).frame(width: barW, height: barH)
                        }
                        .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
                    }
                }
                .position(x: headPt.x, y: max(112, headPt.y - 6 * camScale))
                .zIndex(Double(drawY) + 0.2)

                // Enlarged Storybook Walnut Foot Nameplate Pill (crisp 3–6m classroom legibility!)
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(teamColor)
                        .frame(width: 4, height: isThreeTeam ? 11 : 13)
                    Image(systemName: sym)
                        .font(.system(size: isThreeTeam ? 8.5 : 9.5, weight: .bold))
                        .foregroundStyle(StorybookUI.bronzeRim)
                    Text(hero.name)
                        .font(.system(size: isThreeTeam ? 11 : 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(StorybookUI.parchmentTop)
                        .lineLimit(1)
                    HStack(spacing: 1.5) {
                        Image(systemName: "star.fill")
                            .font(.system(size: isThreeTeam ? 8 : 9, weight: .bold))
                        Text("\(hero.personalScore)")
                            .font(.system(size: isThreeTeam ? 10 : 11, weight: .black, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(MiniGamePalette.goldBright)
                    if hero.batteries > 0 {
                        HStack(spacing: 1) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: isThreeTeam ? 7.5 : 8.5, weight: .bold))
                            Text("\(hero.batteries)")
                                .font(.system(size: isThreeTeam ? 9 : 10, weight: .black, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(StorybookUI.auroraCyan)
                    }
                }
                .padding(.horizontal, isThreeTeam ? 6 : 8)
                .padding(.vertical, isThreeTeam ? 2 : 2.5)
                .background(StorybookUI.woodSurface, in: Capsule())
                .overlay(Capsule().stroke(pose.motion == .exposed ? Color.orange : teamColor, lineWidth: 1.3))
                .shadow(color: .black.opacity(0.45), radius: 3, y: 1.5)
                .background(
                    GeometryReader { g in
                        Color.clear.preference(key: AutoChessSlotFramesKey.self, value: [.heroCard(hero.id): g.frame(in: .named("autoChessStage"))])
                    }
                )
                .position(x: screenFoot.x, y: pillY)
                .zIndex(Double(drawY))
            } else {
                // Grounded Minion Actor with slim overhead HP bar & minimal `[dot] ★★ ×N` micro-badge (zero text clutter!)
                let minionUUID = UUID(uuidString: pose.id)
                let curMHP = minionUUID.flatMap { lane?.minionHP[$0] } ?? 1
                let maxMHP = minionUUID.flatMap { lane?.minionMaxHP[$0] } ?? max(1, curMHP)
                let minionAlive = heroAlive && curMHP > 0
                let teamColor = eng.state.config.mode.isTeamMode
                    ? AutoChessTeamTheme.color(for: pose.teamIndex)
                    : MiniGamePalette.side(eng.state.heroes.firstIndex(where: { $0.id == pose.ownerID }) ?? 0)
                let tierRim: Color = pose.star >= 3 ? MiniGamePalette.goldBright : (pose.star == 2 ? StorybookUI.auroraCyan : teamColor)
                let starsText = String(repeating: "★", count: min(3, max(1, pose.star)))
                let mProfile = VoxelSculptedLibrary.creatureProfile(for: pose.species, isBoss: false)
                let hopZ: Float = pose.isMoving ? Float(abs(sin(pose.movePhase)) * (pose.isMelee ? 0.58 : 0.26) * Double(pose.scale)) : 0
                let mEffScale = 0.27 * Float(pose.scale) * (pose.star >= 3 ? 1.15 : 1.0) * mProfile.scaleMultiplier(forIsBoss: false)
                let mHeadZ = mProfile.heightVoxels * mEffScale + hopZ + 0.25
                let mHeadPt = camera.projectLogical(CGPoint(x: drawX, y: drawY), worldZ: mHeadZ)

                VStack(spacing: 1.5) {
                    if minionAlive && pose.motion == .exposed {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundStyle(.orange)
                    } else if pose.star >= 3 {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(MiniGamePalette.goldBright)
                    }
                    if minionAlive {
                        let mBarW: CGFloat = max(46, 62 * pose.scale)
                        let frac = CGFloat(curMHP) / CGFloat(max(1, maxMHP))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(red: 0.12, green: 0.09, blue: 0.08).opacity(0.84)).frame(width: mBarW, height: 5.5)
                            Capsule()
                                .fill(frac > 0.4 ? Color(red: 0.36, green: 0.86, blue: 0.66) : Color.orange)
                                .frame(width: max(0, mBarW * frac), height: 5.5)
                            Capsule().stroke(StorybookUI.bronzeRim.opacity(0.45), lineWidth: 0.6).frame(width: mBarW, height: 5.5)
                        }
                        .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                    }
                }
                .position(x: mHeadPt.x, y: max(112, mHeadPt.y - 5 * camScale))
                .zIndex(Double(drawY) + 0.2)

                // Ultra-clean micro-badge: `[team dot] ★★ ×N`
                HStack(spacing: 3) {
                    Circle()
                        .fill(teamColor)
                        .frame(width: 5.5, height: 5.5)
                    Text(starsText)
                        .font(.system(size: 8.5, weight: .black))
                        .foregroundStyle(pose.star >= 3 ? MiniGamePalette.goldBright : (pose.star == 2 ? StorybookUI.auroraCyan : .yellow))
                    Text("×\(pose.power)")
                        .font(.system(size: 8.5, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(StorybookUI.parchmentTop)
                }
                .padding(.horizontal, 5.5).padding(.vertical, 1.5)
                .background(StorybookUI.woodSurface, in: Capsule())
                .overlay(Capsule().stroke(tierRim, lineWidth: pose.star >= 3 ? 1.5 : 0.9))
                .opacity(minionAlive ? 1.0 : 0.45)
                .position(x: screenFoot.x, y: pillY)
                .zIndex(Double(drawY))
            }
        }

        // 2. Multi-Species Mob Wave Actors — Unified Overhead HP Bar projected at real 3D head height!
        ForEach(choreographer.mobs) { mob in
            let laneScale: CGFloat = battle.lanes.count >= 3 ? 0.74 : (battle.lanes.count == 2 ? 0.86 : 0.94)
            let mobFloatScale: Float = battle.lanes.count >= 3 ? 0.76 : (battle.lanes.count == 2 ? 0.88 : 0.96)
            let mobProfile = VoxelSculptedLibrary.creatureProfile(for: mob.species, isBoss: false)
            let mobEffScale = 0.24 * mobFloatScale * mobProfile.scaleMultiplier(forIsBoss: false)
            let mobHeadZ = mobProfile.heightVoxels * mobEffScale + 0.25
            let mobHeadPt = camera.projectLogical(CGPoint(x: mob.x, y: mob.y), worldZ: mobHeadZ)
            if !mob.dead {
                VStack(spacing: 1.5) {
                    if mob.isIntruder {
                        Text("💥空降!")
                            .font(.system(size: 8.5, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.red.opacity(0.92), in: Capsule())
                            .overlay(Capsule().stroke(Color.yellow, lineWidth: 1))
                    }
                    ZStack(alignment: .leading) {
                        let mW = 54 * laneScale
                        Capsule().fill(Color.black.opacity(0.74)).frame(width: mW, height: 5.5)
                        Capsule().fill(Color.orange)
                            .frame(width: max(0, mW * CGFloat(max(0, mob.hp)) / CGFloat(max(1, mob.maxHP))), height: 5.5)
                        Capsule().stroke(Color.white.opacity(0.38), lineWidth: 0.6).frame(width: mW, height: 5.5)
                    }
                    .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                }
                .position(x: mobHeadPt.x, y: max(112, mobHeadPt.y - 5 * camScale))
                .zIndex(Double(mob.y) + 0.2)
            }
        }

        // 3. Boss Actors — Unified Overhead HP Bar projected directly above Boss head / shield (tracks entrance drop!)
        ForEach(battle.lanes) { lane in
            if lane.mobHP <= 0 || battle.kind == .teamShowdown {
                let baseBossPos = choreographer.bossPositions[lane.laneIndex] ?? CGPoint(x: 960, y: 565)
                let isRightMirror = battle.kind == .standardWave && battle.lanes.count == 2 && lane.laneIndex == 1
                let bTarget = choreographer.bossFocusPos[lane.laneIndex]
                let bDirX: CGFloat = bTarget.map { ($0.x >= baseBossPos.x) ? 1 : -1 } ?? (isRightMirror ? 1 : -1)
                let bLungeDx: CGFloat = {
                    let age = choreographer.bossLungeAt[lane.laneIndex].map { now.timeIntervalSince($0) } ?? -1
                    guard age >= 0 && age < 0.72 else { return 0 }
                    let p = age / 0.72
                    if p < 0.38 {
                        return -bDirX * CGFloat(sin((p / 0.38) * .pi * 0.5)) * 14.0
                    } else if p < 0.62 {
                        let s = (p - 0.38) / 0.24
                        return bDirX * CGFloat(-14.0 + s * 50.0)
                    } else {
                        let r = (p - 0.62) / 0.38
                        return bDirX * CGFloat(36.0 * (1.0 - r * r))
                    }
                }()
                let bHurtAge = choreographer.bossHurtAt[lane.laneIndex].map { now.timeIntervalSince($0) }
                let bHurt: Float = bHurtAge.map { ($0 >= 0 && $0 < 0.32) ? Float(1.0 - $0 / 0.32) : 0 } ?? 0
                let bHurtDx: CGFloat = bHurt > 0.01 ? -bDirX * CGFloat(sin(Double(bHurt) * Double.pi) * 16.0) : 0
                let bPos = CGPoint(x: baseBossPos.x + bLungeDx + bHurtDx, y: baseBossPos.y)
                let bossScaleFloat: Float = {
                    if battle.kind == .finalBoss { return 0.50 }
                    if battle.kind == .teamShowdown { return 0.34 }
                    if battle.lanes.count >= 3 { return 0.31 }
                    if battle.lanes.count == 2 { return 0.39 }
                    return 0.48
                }()
                let dropOffsetZ: Float = {
                    guard let ent = choreographer.bossEnteredAt[lane.laneIndex] else { return 0 }
                    let age = now.timeIntervalSince(ent)
                    guard age >= 0 && age < 0.45 else { return 0 }
                    let k = Float(age / 0.45)
                    return (1.0 - k * k) * 11.0
                }()
                let bossProfile = VoxelSculptedLibrary.creatureProfile(for: lane.bossSpecies, isBoss: true)
                let bossEffScale = bossScaleFloat * bossProfile.scaleMultiplier(forIsBoss: true)
                let wingHeadroom: Float = (lane.bossSpecies == "ruinDragon" || lane.bossSpecies == "frostPhoenix") ? 6.5 : (bossProfile.isLargeMesh ? 3.5 : 0.0)
                let bossHeadVoxels = (lane.shieldActive ? max(bossProfile.heightVoxels, 29.5) : bossProfile.heightVoxels) + wingHeadroom
                let bossHeadZ = bossHeadVoxels * bossEffScale + dropOffsetZ + 0.8
                let bossHeadPt = camera.projectLogical(bPos, worldZ: bossHeadZ)
                let bossHeadShiftX: CGFloat = (lane.bossSpecies == "ruinDragon" || lane.bossSpecies == "frostPhoenix") ? -68 * camScale : 0

                Group {
                    if lane.completed {
                        Label("KO", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(MiniGamePalette.goldBright)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(StorybookUI.woodSurface, in: Capsule())
                            .overlay(Capsule().stroke(StorybookUI.bronzeRim, lineWidth: 1.5))
                    } else {
                        bossVitalsBadge(lane: lane, compact: battle.lanes.count >= 2)
                    }
                }
                .position(x: bossHeadPt.x + bossHeadShiftX, y: max(142, bossHeadPt.y - 18 * camScale))
                .zIndex(Double(bPos.y) + 0.4)
            }
        }
    }

    private func bossVitalsBadge(lane: AutoChessLaneBattle, compact: Bool) -> some View {
        let width: CGFloat = compact ? 196 : 288
        let shielded = lane.shieldActive && !lane.completed
        let hpFrac = CGFloat(lane.bossHP) / CGFloat(max(1, lane.bossMaxHP))
        return VStack(spacing: 0) {
            if shielded {
                let sCur = max(0, lane.shieldQuizScore)
                let sTarget = max(2, lane.shieldQuizTarget)
                let sFrac = CGFloat(min(1.0, Double(sCur) / Double(sTarget)))
                VStack(spacing: 2.5) {
                    HStack(spacing: 5) {
                        Image(systemName: "bolt.shield.fill")
                            .font(.system(size: compact ? 10.5 : 12.5, weight: .black))
                            .foregroundStyle(MiniGamePalette.goldBright)
                        Text("\(sCur)/\(sTarget)")
                            .font(.system(size: compact ? 11 : 13, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                    GeometryReader { sg in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.38))
                            Capsule()
                                .fill(LinearGradient(colors: [MiniGamePalette.goldBright, StorybookUI.auroraCyan], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(sCur > 0 ? 6 : 0, sg.size.width * sFrac))
                        }
                    }
                    .frame(height: compact ? 4 : 5)
                    .padding(.horizontal, 10)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, compact ? 3 : 4)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.28, green: 0.22, blue: 0.68), Color(red: 0.14, green: 0.56, blue: 0.72)],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
            }
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Text(lane.bossName)
                        .font(.system(size: compact ? 12 : 15, weight: .black, design: .rounded))
                        .foregroundStyle(StorybookUI.parchmentTop)
                        .lineLimit(1)
                    Spacer()
                    Text("\(lane.bossHP)/\(lane.bossMaxHP)")
                        .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(shielded ? StorybookUI.auroraCyan : MiniGamePalette.goldBright)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(red: 0.10, green: 0.08, blue: 0.08).opacity(0.92))
                        Capsule()
                            .fill(LinearGradient(colors: [Color(red: 0.84, green: 0.20, blue: 0.18), Color(red: 0.96, green: 0.52, blue: 0.16)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, geo.size.width * hpFrac))
                        if shielded {
                            Capsule()
                                .fill(LinearGradient(colors: [StorybookUI.auroraCyan.opacity(0.32), Color.white.opacity(0.18), StorybookUI.auroraCyan.opacity(0.32)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width)
                            Capsule()
                                .stroke(StorybookUI.auroraCyan.opacity(0.88), lineWidth: 1.2)
                        }
                        ForEach(Array(lane.shieldThresholds.enumerated()), id: \.offset) { _, th in
                            Rectangle()
                                .fill(MiniGamePalette.goldBright)
                                .frame(width: compact ? 5 : 6.5, height: compact ? 5 : 6.5)
                                .overlay(Rectangle().stroke(Color.white.opacity(0.85), lineWidth: 0.6))
                                .rotationEffect(.degrees(45))
                                .offset(x: geo.size.width * CGFloat(th) - (compact ? 2.5 : 3.25))
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: compact ? 10 : 13)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, compact ? 5 : 6.5)
        }
        .frame(width: width)
        .background(StorybookUI.woodSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(shielded ? StorybookUI.auroraCyan : StorybookUI.bronzeRim, lineWidth: shielded ? 2.0 : 1.6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                .inset(by: 1.8)
                .stroke(StorybookUI.innerHighlight, lineWidth: 0.7)
        )
        .shadow(color: shielded ? StorybookUI.auroraCyan.opacity(0.45) : .black.opacity(0.48), radius: shielded ? 10 : 6, y: 2)
    }

    // MARK: - Final Boss Multi-Team Tug-of-War Bar with Sparks

    private func finalBossTugOfWarBar(engine eng: AutoChessEngine, now: Date) -> some View {
        let shares = eng.damageShare(in: 0)
        let teams = eng.activeTeamIndices
        let t = now.timeIntervalSinceReferenceDate
        let firstRatio = CGFloat(shares[teams.first ?? 0] ?? 0.5)

        return VStack {
            Spacer()
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(MiniGamePalette.goldBright)
                    Spacer()
                    ForEach(teams, id: \.self) { team in
                        let pct = Int(((shares[team] ?? 0) * 100).rounded())
                        HStack(spacing: 4) {
                            StorybookTeamCrest(teamIndex: team, size: 15)
                            Text("\(pct)%")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(StorybookUI.parchmentTop)
                        }
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        HStack(spacing: 0) {
                            ForEach(teams, id: \.self) { team in
                                let r = max(0.04, shares[team] ?? (1.0 / Double(max(1, teams.count))))
                                Rectangle()
                                    .fill(AutoChessTeamTheme.color(for: team))
                                    .frame(width: max(10, geo.size.width * CGFloat(r)))
                            }
                        }
                        .clipShape(Capsule())

                        // Animated white-gold spark at boundary
                        Circle()
                            .fill(RadialGradient(colors: [.white, .yellow, .orange, .clear], center: .center, startRadius: 1, endRadius: 16))
                            .frame(width: 30, height: 30)
                            .scaleEffect(0.85 + 0.35 * abs(sin(t * 14)))
                            .offset(x: geo.size.width * firstRatio - 15)
                    }
                }
                .frame(height: 16)
                .overlay(Capsule().stroke(StorybookUI.bronzeSoft, lineWidth: 1))
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(width: 540)
            .background(StorybookUI.woodSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(StorybookUI.bronzeRim, lineWidth: 1.7))
            .overlay(RoundedRectangle(cornerRadius: 13.5, style: .continuous).inset(by: 2).stroke(StorybookUI.innerHighlight, lineWidth: 0.7))
            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            .padding(.bottom, 16)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Unified Compact Storybook Top Scoreboard & Synergy Rail

    private func topHUD(engine eng: AutoChessEngine) -> some View {
        let state = eng.state
        let battle = state.activeBattle
        let hasTeamProgress = state.config.mode.isTeamMode && battle?.kind == .standardWave && (battle?.lanes.count ?? 0) >= 2
        let isThreeTeam = (battle?.lanes.count ?? eng.activeTeamIndices.count) >= 3
        let leadLaneIndex: Int? = {
            guard hasTeamProgress, let b = battle else { return nil }
            let sorted = b.lanes.sorted { $0.progressFraction > $1.progressFraction }
            guard let top = sorted.first, top.progressFraction > (sorted.dropFirst().first?.progressFraction ?? 0) + 0.02 else { return nil }
            return top.laneIndex
        }()

        return HStack {
            Spacer()
            if state.config.mode.isTeamMode {
                HStack(spacing: isThreeTeam ? 8 : 12) {
                    // Stage plaque
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(MiniGamePalette.goldBright)
                        Text("\(battle?.stage ?? state.currentStage)/\(state.config.totalStages)")
                            .font(.system(size: 15.5, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(StorybookUI.parchmentTop)
                    }
                    .padding(.horizontal, 8)

                    Rectangle()
                        .fill(StorybookUI.bronzeSoft)
                        .frame(width: 1, height: hasTeamProgress ? 30 : 22)

                    ForEach(Array(eng.activeTeamIndices.enumerated()), id: \.element) { idx, team in
                        let teamColor = AutoChessTeamTheme.color(for: team)
                        let lane = battle?.lanes.first(where: { $0.teamIndices.first == team || $0.laneIndex == idx })
                        let isLeading = lane != nil && leadLaneIndex == lane?.laneIndex
                        let syn = eng.activeSynergies(forTeam: team).filter { $0.tier > .none }

                        if idx > 0 {
                            Text(eng.activeTeamIndices.count == 2 ? "VS" : "·")
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .foregroundStyle(StorybookUI.bronzeRim.opacity(0.85))
                        }

                        VStack(alignment: .leading, spacing: hasTeamProgress ? 3.5 : 0) {
                            HStack(spacing: isThreeTeam ? 4 : 6) {
                                StorybookTeamCrest(teamIndex: team, size: isThreeTeam ? 14 : 16)
                                Text(AutoChessTeamTheme.name(for: team))
                                    .font(.system(size: isThreeTeam ? 13 : 15, weight: .heavy, design: .rounded))
                                    .foregroundStyle(StorybookUI.parchmentTop)
                                    .lineLimit(1)
                                Text("\(eng.teamScore(for: team))")
                                    .font(.system(size: isThreeTeam ? 17 : 20, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(MiniGamePalette.goldBright)
                                if isLeading {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(MiniGamePalette.goldBright)
                                }
                                if let lane {
                                    if lane.moraleBoostRemaining > 0 {
                                        Image(systemName: "flame.fill")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(.orange)
                                    }
                                    if lane.giantBoostRemaining > 0 {
                                        Image(systemName: "arrow.up.circle.fill")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(.yellow)
                                    }
                                    if lane.chillRemaining > 0 {
                                        Image(systemName: "snowflake")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(StorybookUI.auroraCyan)
                                    }
                                }
                                if !isThreeTeam, let topSyn = syn.first {
                                    Text("\(topSyn.faction.title)\(topSyn.totalCount)")
                                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                                        .background(synergyTierColor(topSyn.tier), in: Capsule())
                                }
                            }

                            if hasTeamProgress, let lane {
                                let pct = Int((lane.progressFraction * 100).rounded())
                                let barW: CGFloat = isThreeTeam ? 78 : 138
                                HStack(spacing: 5) {
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.black.opacity(0.45)).frame(width: barW, height: 6)
                                        Capsule()
                                            .fill(LinearGradient(colors: [teamColor, teamColor.opacity(0.75)], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: max(6, barW * CGFloat(lane.progressFraction)), height: 6)
                                    }
                                    Text(lane.completed ? "已破!" : "\(pct)%")
                                        .font(.system(size: isThreeTeam ? 10 : 11, weight: .black, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(lane.completed ? MiniGamePalette.goldBright : StorybookUI.parchmentTop.opacity(0.92))
                                    frontlineStatusPill(lane: lane, compact: true)
                                }
                            }
                        }
                        .padding(.horizontal, isThreeTeam ? 9 : 12)
                        .padding(.vertical, hasTeamProgress ? 5 : 4.5)
                        .background(teamColor.opacity(hasTeamProgress ? 0.30 : 0.42), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isLeading ? MiniGamePalette.goldBright : teamColor.opacity(0.85), lineWidth: isLeading ? 1.8 : 1.1)
                        )
                    }

                    if let battle, !battle.finished {
                        battleTimerPill(battle: battle)
                    }
                }
                .padding(.horizontal, isThreeTeam ? 12 : 16)
                .padding(.vertical, hasTeamProgress ? 6 : 7)
                .background(StorybookUI.woodSurface, in: Capsule())
                .overlay(Capsule().stroke(StorybookUI.bronzeRim, lineWidth: 1.7))
                .overlay(Capsule().inset(by: 2).stroke(StorybookUI.innerHighlight, lineWidth: 0.7))
                .shadow(color: .black.opacity(0.44), radius: 10, y: 4)
            } else {
                let total = eng.totalClassScore
                let goal = state.config.targetScore
                let crowns = state.heroes.filter(\.reachedPersonalGoal).count
                HStack(spacing: 14) {
                    HStack(spacing: 5) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(MiniGamePalette.goldBright)
                        Text("\(battle?.stage ?? state.currentStage)/\(state.config.totalStages)")
                            .font(.system(size: 16.5, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(StorybookUI.parchmentTop)
                    }

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.45)).frame(width: 210, height: 15)
                        Capsule()
                            .fill(LinearGradient(colors: [MiniGamePalette.goldBright, Color(red: 0.90, green: 0.56, blue: 0.16)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(12, 210 * min(1.0, CGFloat(total) / CGFloat(max(1, goal)))), height: 15)
                        Capsule().stroke(StorybookUI.bronzeSoft, lineWidth: 0.8).frame(width: 210, height: 15)
                    }

                    Text("\(total) / \(goal)")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(StorybookUI.parchmentTop)

                    HStack(spacing: 4) {
                        StorybookVoxelGlyph(kind: .crown, size: 18, fallbackSymbol: "crown.fill")
                        Text("\(crowns)/\(state.heroes.count)")
                            .font(.system(size: 14.5, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MiniGamePalette.goldBright)
                    }

                    if let battle, !battle.finished {
                        battleTimerPill(battle: battle)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 7)
                .background(StorybookUI.woodSurface, in: Capsule())
                .overlay(Capsule().stroke(StorybookUI.bronzeRim, lineWidth: 1.7))
                .overlay(Capsule().inset(by: 2).stroke(StorybookUI.innerHighlight, lineWidth: 0.7))
                .shadow(color: .black.opacity(0.44), radius: 10, y: 4)
            }
            Spacer()
        }
        .frame(height: hasTeamProgress ? 62 : 50)
    }

    private func battleTimerPill(battle: AutoChessBattleState) -> some View {
        let paused = battle.lanes.contains { !$0.completed && !$0.failed && $0.shieldActive }
        let secs = max(0, Int(battle.timeRemaining.rounded(.up)))
        let eval = AutoChessEngine.timeGradeAndBonus(remaining: battle.timeRemaining, limit: battle.timeLimit)
        let urgent = !paused && secs <= 15
        let tint: Color = paused
            ? Color(red: 0.44, green: 0.28, blue: 0.68)
            : (urgent ? Color(red: 0.78, green: 0.20, blue: 0.18)
               : (eval.grade == "S" ? Color(red: 0.80, green: 0.56, blue: 0.14) : Color(red: 0.20, green: 0.58, blue: 0.42)))
        return HStack(spacing: 5) {
            Image(systemName: paused ? "pause.circle.fill" : "timer")
            Text("\(secs)s")
                .monospacedDigit()
            HStack(spacing: 2.5) {
                StorybookVoxelGlyph(kind: .star, size: 12.5, fallbackSymbol: "star.fill")
                Text("\(eval.grade) +\(eval.bonus)")
                    .font(.system(size: 11.5, weight: .black, design: .rounded))
            }
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .background(Color.black.opacity(0.32), in: Capsule())
        }
        .font(.system(size: 13.5, weight: .black, design: .rounded))
        .foregroundStyle(StorybookUI.parchmentTop)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(tint.opacity(0.94), in: Capsule())
        .overlay(Capsule().stroke(StorybookUI.bronzeRim.opacity(0.75), lineWidth: 1))
    }

    private func synergyRail(synergies: [AutoChessSynergySnapshot]) -> some View {
        let lit = synergies.filter { $0.tier > .none }
        let shown = lit.isEmpty ? Array(synergies.prefix(3)) : lit
        return VStack(spacing: 6) {
            ForEach(shown, id: \.faction) { syn in
                HStack(spacing: 3) {
                    Text(syn.faction.icon)
                        .font(.system(size: 12))
                    Text("\(syn.totalCount)")
                        .font(.system(size: 13.5, weight: .black, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(StorybookUI.parchmentTop)
                .frame(width: 52, height: 34)
                .background(
                    LinearGradient(colors: [synergyTierColor(syn.tier), StorybookUI.woodBottom.opacity(0.92)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(StorybookUI.bronzeRim.opacity(0.82), lineWidth: 1.3))
                .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous).inset(by: 1.5).stroke(StorybookUI.innerHighlight, lineWidth: 0.6))
            }
            Spacer()
        }
    }

    private func synergyTierColor(_ tier: AutoChessSynergyTier) -> Color {
        switch tier {
        case .none: return Color.black.opacity(0.5)
        case .bronze: return Color(red: 0.65, green: 0.40, blue: 0.20)
        case .silver: return Color(red: 0.42, green: 0.52, blue: 0.66)
        case .gold: return Color(red: 0.88, green: 0.60, blue: 0.08)
        case .prismatic: return Color(red: 0.64, green: 0.28, blue: 0.92)
        }
    }

    // MARK: - Particle & Spring Number Helpers

    @ViewBuilder
    private func goldStarFlightView(star: AutoChessGoldStarParticle, camera: VoxelCombatCamera, now: Date) -> some View {
        let age = now.timeIntervalSince(star.startedAt)
        if age >= 0 && age <= star.duration {
            let k = CGFloat(age / max(0.01, star.duration))
            let x = star.from.x + (star.to.x - star.from.x) * k
            let y = star.from.y + (star.to.y - star.from.y) * k - sin(k * .pi) * 90
            let pt = camera.projectLogical(CGPoint(x: x, y: y))
            Image(systemName: "star.fill")
                .font(.system(size: 16, weight: .black))
                .foregroundStyle(.yellow)
                .shadow(color: .orange, radius: 4)
                .position(pt)
        }
    }

    @ViewBuilder
    private func floatingNumberView(num: AutoChessFloatNumber, camera: VoxelCombatCamera, now: Date) -> some View {
        let age = now.timeIntervalSince(num.createdAt)
        if age >= 0 && age < MeadowBattleNumber.life {
            let sc = MeadowBattleNumber.scale(age: age, kind: num.kind, rank: num.rank)
            let rise = MeadowBattleNumber.rise(age: age, kind: num.kind) * 0.72
            let sway = MeadowBattleNumber.sway(age: age, seed: num.seed)
            let alpha = MeadowBattleNumber.alpha(age: age)
            let pt = camera.projectLogical(CGPoint(x: num.x + CGFloat(sway), y: num.y - CGFloat(rise)))
            let color: Color = {
                switch num.kind {
                case .crit: return Color(red: 1.0, green: 0.88, blue: 0.25)
                case .heal: return Color(red: 0.35, green: 0.96, blue: 0.52)
                case .block: return Color(white: 0.82)
                case .buff: return Color(red: 1.0, green: 0.45, blue: 0.20)
                case .shield: return .cyan
                case .damage: return .white
                }
            }()
            let fontSize: CGFloat = num.kind == .crit ? 28 : (num.kind == .block ? 15 : 19)
            Text(num.text)
                .font(.system(size: fontSize, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .shadow(color: .black.opacity(0.85), radius: 2, x: 1, y: 1)
                .scaleEffect(sc)
                .opacity(alpha)
                .position(pt)
        }
    }

    private func computeShakeOffset(at now: Date) -> CGSize {
        let age = now.timeIntervalSince(choreographer.shakeStartedAt)
        guard age >= 0 && age < 0.35, choreographer.shakeAmplitude > 0.2 else { return .zero }
        let decay = CGFloat(1.0 - age / 0.35)
        let amp = choreographer.shakeAmplitude * decay
        return CGSize(
            width: sin(CGFloat(age) * 95) * amp,
            height: cos(CGFloat(age) * 115) * amp * 0.7
        )
    }

    private func computeFlashOpacity(at now: Date) -> Double {
        let age = now.timeIntervalSince(choreographer.flashStartedAt)
        guard age >= 0 && age < 0.22 else { return 0 }
        return choreographer.flashAlpha * (1.0 - age / 0.22)
    }
}

// MARK: - Real 3D Perspective Boss Pixel Shield Renderer (`back` + `front`)

// MARK: - Bank Quiz Card Overlay on TV (Styled 1:1 with native `MeadowQuizCard`, supports Tab compact toggle!)

struct AutoChessQuizTVCard: View {
    let question: QuizQuestion
    let stars: Int
    let showAnswer: Bool
    var headerTitle: String = "破盾验收题"
    var startedAt: Date = Date()
    /// When non-nil, renders an active per-question countdown timer starting at `timerStartedAt`. When nil (manual pick), timer is NOT started.
    var timerDuration: Int? = nil
    var timerStartedAt: Date? = nil
    /// Optional cumulative progress bar for Boss shield-break, defeat revival, or post-battle bonus quiz challenges.
    var progressBar: AutoChessQuizProgressSnapshot? = nil
    @ObservedObject private var layout = QuizCardLayout.shared

    private static let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
    private static let circled = ["①", "②", "③", "④", "⑤", "⑥", "⑦", "⑧", "⑨", "⑩"]

    private var starsCount: Int { min(3, max(1, stars)) }

    var body: some View {
        let compact = layout.compact
        ZStack {
            if !compact {
                ZStack {
                    Color(red: 0.08, green: 0.06, blue: 0.05).opacity(0.56)
                    RadialGradient(
                        colors: [.clear, Color(red: 0.05, green: 0.03, blue: 0.02).opacity(0.45)],
                        center: .center, startRadius: 220, endRadius: 780
                    )
                }
                .allowsHitTesting(false)
            }
            cardBody(compact: compact)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: compact ? .topTrailing : .center)
                .padding(compact ? EdgeInsets(top: 112, leading: 20, bottom: 20, trailing: 24) : EdgeInsets(top: 28, leading: 40, bottom: 28, trailing: 40))
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: compact)
        .allowsHitTesting(false)
    }

    private func cardBody(compact: Bool) -> some View {
        let scoreGain = AutoChessAnswerKind.quiz(stars: stars).scoreValue
        let hasBattery = AutoChessAnswerKind.quiz(stars: stars).batteryGain > 0

        return VStack(alignment: .leading, spacing: compact ? 10 : 18) {
            // Storybook Walnut Header Ribbon with baked 3D Star/Battery glyphs
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: question.type == .flashcard ? "book.closed.fill" : "bolt.shield.fill")
                        .font(.system(size: compact ? 14 : 18, weight: .bold))
                        .foregroundStyle(MiniGamePalette.goldBright)
                    let shortQuizTitle: String = {
                        if headerTitle.contains("破盾") { return "破盾" }
                        if headerTitle.contains("复活") { return "复活" }
                        if headerTitle.contains("加奖") { return "加奖" }
                        if headerTitle.contains("闪卡") { return "闪卡" }
                        return "答题"
                    }()
                    Text(shortQuizTitle)
                        .foregroundStyle(StorybookUI.parchmentTop)
                    HStack(spacing: 1.5) {
                        ForEach(0..<3, id: \.self) { i in
                            Image(systemName: i < starsCount ? "star.fill" : "star")
                                .font(.system(size: compact ? 11 : 14, weight: .bold))
                                .foregroundStyle(i < starsCount ? MiniGamePalette.goldBright : Color.white.opacity(0.32))
                        }
                    }
                    if !compact {
                        HStack(spacing: 4) {
                            StorybookVoxelGlyph(kind: .star, size: 16, fallbackSymbol: "star.fill")
                            Text("+\(scoreGain)")
                                .foregroundStyle(MiniGamePalette.goldBright)
                            if hasBattery {
                                StorybookVoxelGlyph(kind: .battery, size: 15, fallbackSymbol: "bolt.fill", fallbackColor: StorybookUI.auroraCyan)
                                Text("+1")
                                    .foregroundStyle(StorybookUI.auroraCyan)
                            }
                        }
                        .padding(.horizontal, 8).padding(.vertical, 2.5)
                        .background(Color.black.opacity(0.30), in: Capsule())
                    }
                }
                .font(.system(size: compact ? 13.5 : 17, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.68)

                Spacer(minLength: 8)

                if showAnswer {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: compact ? 13 : 17, weight: .bold))
                        Text("已揭晓")
                    }
                    .font(.system(size: compact ? 14 : 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, compact ? 11 : 16)
                    .padding(.vertical, compact ? 4 : 6)
                    .background(StorybookUI.emerald, in: Capsule())
                    .overlay(Capsule().stroke(StorybookUI.bronzeRim.opacity(0.75), lineWidth: 1))
                } else if let dur = timerDuration, let tStart = timerStartedAt {
                    TimelineView(.periodic(from: tStart, by: 0.25)) { ctx in
                        let elapsed = max(0, ctx.date.timeIntervalSince(tStart))
                        let left = max(0, Int(ceil(Double(dur) - elapsed)))
                        let tint: Color = left == 0 ? Color(red: 0.72, green: 0.16, blue: 0.14) : (left <= 3 ? Color(red: 0.84, green: 0.22, blue: 0.16) : (left <= 5 ? Color(red: 0.88, green: 0.52, blue: 0.12) : Color(red: 0.18, green: 0.44, blue: 0.58)))
                        HStack(spacing: 5) {
                            Image(systemName: left == 0 ? "alarm.fill" : "timer")
                                .font(.system(size: compact ? 13 : 17, weight: .bold))
                            Text(left == 0 ? "时间到" : "\(left)s")
                                .monospacedDigit()
                        }
                        .font(.system(size: compact ? 14 : 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, compact ? 11 : 16)
                        .padding(.vertical, compact ? 4 : 6)
                        .background(tint, in: Capsule())
                        .overlay(Capsule().stroke(StorybookUI.bronzeRim.opacity(0.75), lineWidth: 1))
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: compact ? 12 : 14, weight: .bold))
                        Text("手选")
                    }
                    .font(.system(size: compact ? 12 : 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(StorybookUI.parchmentTop.opacity(0.92))
                    .padding(.horizontal, compact ? 9 : 13)
                    .padding(.vertical, compact ? 4 : 6)
                    .background(Color.black.opacity(0.32), in: Capsule())
                    .overlay(Capsule().stroke(StorybookUI.bronzeRim.opacity(0.55), lineWidth: 1))
                }
            }
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 8 : 11)
            .background(StorybookUI.woodSurface, in: RoundedRectangle(cornerRadius: compact ? 12 : 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: compact ? 12 : 15, style: .continuous).stroke(StorybookUI.bronzeRim.opacity(0.85), lineWidth: 1.2))

            // Smooth countdown progress rail (only visible in auto-timed mode!)
            if !showAnswer, let dur = timerDuration, let tStart = timerStartedAt {
                TimelineView(.periodic(from: tStart, by: 0.1)) { ctx in
                    let remainFrac = CGFloat(max(0.0, min(1.0, (Double(dur) - max(0, ctx.date.timeIntervalSince(tStart))) / Double(max(1, dur)))))
                    let barColor: Color = remainFrac <= 0.30 ? Color(red: 0.86, green: 0.22, blue: 0.18) : (remainFrac <= 0.55 ? Color(red: 0.92, green: 0.56, blue: 0.14) : StorybookUI.auroraCyan)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.14))
                            Capsule()
                                .fill(barColor)
                                .frame(width: max(0, geo.size.width * remainFrac))
                        }
                    }
                    .frame(height: compact ? 5 : 7)
                }
            }

            // Cumulative Shield-Break / Revive / Post-Battle Bonus Score Progress Bar
            if let bar = progressBar {
                let accentA: Color = bar.isRevive ? Color(red: 0.22, green: 0.72, blue: 0.44) : (bar.isShield ? Color(red: 0.34, green: 0.26, blue: 0.78) : Color(red: 0.90, green: 0.54, blue: 0.14))
                let accentB: Color = bar.isRevive ? Color(red: 0.48, green: 0.92, blue: 0.62) : (bar.isShield ? StorybookUI.auroraCyan : MiniGamePalette.goldBright)
                VStack(spacing: compact ? 3 : 5) {
                    HStack(spacing: 6) {
                        Image(systemName: bar.isRevive ? "heart.circle.fill" : (bar.isShield ? "bolt.shield.fill" : "gift.fill"))
                            .font(.system(size: compact ? 12 : 14, weight: .bold))
                            .foregroundStyle(accentA)
                        Text(bar.title)
                            .font(.system(size: compact ? 12 : 14.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(StorybookUI.ink)
                        Text("\(bar.currentScore) / \(bar.targetScore)")
                            .font(.system(size: compact ? 12.5 : 15, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(accentA)
                        Spacer()
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(red: 0.22, green: 0.16, blue: 0.12).opacity(0.14))
                            Capsule()
                                .fill(LinearGradient(colors: [accentA, accentB], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(bar.currentScore > 0 ? 10 : 0, geo.size.width * bar.fraction))
                                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: bar.currentScore)
                        }
                    }
                    .frame(height: compact ? 8 : 11)
                }
                .padding(.horizontal, compact ? 10 : 14)
                .padding(.vertical, compact ? 6 : 8)
                .background(StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(accentA.opacity(0.45), lineWidth: 1.2))
            }

            // Question body by exact `QuizQuestion.type` — NEVER leaks flashcard answers before reveal!
            switch question.type {
            case .flashcard:
                flashcardContent(compact: compact)
            case .choice:
                choiceContent(compact: compact)
            case .fill:
                fillContent(compact: compact)
            case .reading:
                readingContent(compact: compact)
            }
        }
        .padding(compact ? 16 : 24)
        .frame(width: compact ? 470 : (question.type == .reading ? 980 : 840))
        .background(StorybookUI.parchmentSurface, in: RoundedRectangle(cornerRadius: compact ? 18 : 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 18 : 24, style: .continuous).stroke(StorybookUI.parchmentRim, lineWidth: compact ? 2.2 : 2.8))
        .overlay(RoundedRectangle(cornerRadius: compact ? 13 : 18, style: .continuous).inset(by: 6).stroke(StorybookUI.bronzeSoft, lineWidth: 1.0))
        .shadow(color: Color.black.opacity(0.45), radius: compact ? 18 : 30, y: compact ? 8 : 14)
    }

    @ViewBuilder
    private func flashcardContent(compact: Bool) -> some View {
        let backText: String = {
            guard let part = question.parts.first, part.options.indices.contains(part.answer) else { return "" }
            return part.options[part.answer]
        }()
        let isSentence = question.prompt.count > 22
        VStack(spacing: compact ? 8 : 14) {
            if showAnswer {
                Text(question.prompt)
                    .font(.system(size: compact ? 19 : 30, weight: .bold, design: .rounded))
                    .foregroundStyle(StorybookUI.mutedInk)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                Text(backText.isEmpty ? "（口头核对）" : backText)
                    .font(.system(size: compact ? 38 : 66, weight: .heavy, design: .rounded))
                    .foregroundStyle(StorybookUI.emerald)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.4)
            } else {
                Text(question.prompt)
                    .font(.system(size: compact ? (isSentence ? 28 : 44) : (isSentence ? 46 : 74), weight: .heavy, design: .rounded))
                    .foregroundStyle(StorybookUI.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.35)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: compact ? 116 : 228)
        .padding(.horizontal, compact ? 16 : 30)
        .padding(.vertical, compact ? 14 : 26)
        .background(StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: compact ? 14 : 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 14 : 20, style: .continuous).stroke(StorybookUI.bronzeSoft, lineWidth: 1.5))
        .overlay {
            GeometryReader { geo in
                let pad: CGFloat = 12
                let d: CGFloat = 6
                let pts: [(CGFloat, CGFloat)] = [
                    (pad, pad), (geo.size.width - pad, pad),
                    (pad, geo.size.height - pad), (geo.size.width - pad, geo.size.height - pad)
                ]
                ForEach(0..<4, id: \.self) { i in
                    Rectangle()
                        .fill(StorybookUI.bronzeRim.opacity(0.65))
                        .frame(width: d, height: d)
                        .rotationEffect(.degrees(45))
                        .position(x: pts[i].0, y: pts[i].1)
                }
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func choiceContent(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            Text(question.prompt)
                .font(.system(size: compact ? 21 : 31, weight: .bold, design: .rounded))
                .foregroundStyle(StorybookUI.ink)
                .fixedSize(horizontal: false, vertical: true)

            if let part = question.parts.first, !part.options.isEmpty {
                let cols = part.options.count <= 4
                    ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                    : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                LazyVGrid(columns: cols, spacing: compact ? 8 : 12) {
                    ForEach(Array(part.options.enumerated()), id: \.offset) { idx, opt in
                        let isRight = showAnswer && part.answer == idx
                        let letter = idx < Self.letters.count ? Self.letters[idx] : "\(idx + 1)"
                        HStack(spacing: compact ? 8 : 12) {
                            Text(letter)
                                .font(.system(size: compact ? 15 : 22, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(width: compact ? 28 : 38, height: compact ? 28 : 38)
                                .background(
                                    isRight ? StorybookUI.emerald : Color(red: 0.24, green: 0.26, blue: 0.36),
                                    in: Circle()
                                )
                                .overlay(Circle().stroke(isRight ? MiniGamePalette.goldBright : StorybookUI.bronzeRim.opacity(0.65), lineWidth: 1.2))
                            Text(opt)
                                .font(.system(size: compact ? 17 : 24, weight: .semibold, design: .rounded))
                                .foregroundStyle(isRight ? StorybookUI.emerald : StorybookUI.ink)
                                .lineLimit(2)
                                .minimumScaleFactor(0.6)
                            Spacer(minLength: 4)
                            if isRight {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: compact ? 19 : 25))
                                    .foregroundStyle(StorybookUI.emerald)
                            }
                        }
                        .padding(.horizontal, compact ? 10 : 14)
                        .padding(.vertical, compact ? 9 : 13)
                        .background(
                            isRight ? Color(red: 0.84, green: 0.95, blue: 0.85) : StorybookUI.parchmentWell,
                            in: RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous)
                                .stroke(isRight ? StorybookUI.emerald : StorybookUI.bronzeSoft, lineWidth: isRight ? 2.4 : 1.2)
                        )
                        .shadow(color: isRight ? StorybookUI.emerald.opacity(0.22) : Color.black.opacity(0.06), radius: isRight ? 6 : 2, y: 2)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func fillContent(compact: Bool) -> some View {
        let formatted: String = {
            var s = question.prompt
            for (idx, part) in question.parts.enumerated() {
                let marker = "{{\(idx + 1)}}"
                let badge = idx < Self.circled.count ? Self.circled[idx] : "(\(idx + 1))"
                let right = part.options.indices.contains(part.answer) ? part.options[part.answer] : ""
                let replacement = showAnswer ? "【\(right)】" : " \(badge) ______ "
                s = s.replacingOccurrences(of: marker, with: replacement)
            }
            return s
        }()
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            Text(formatted)
                .font(.system(size: compact ? 20 : 30, weight: .bold, design: .rounded))
                .foregroundStyle(showAnswer ? StorybookUI.emerald : StorybookUI.ink)
                .fixedSize(horizontal: false, vertical: true)
            if question.parts.count == 1, let part = question.parts.first, part.options.count >= 2 {
                FlowRow(spacing: 10) {
                    ForEach(Array(part.options.enumerated()), id: \.offset) { idx, opt in
                        let isRight = showAnswer && idx == part.answer
                        let letter = idx < Self.letters.count ? Self.letters[idx] : "\(idx + 1)"
                        Text("\(letter). \(opt)")
                            .font(.system(size: compact ? 16 : 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(isRight ? .white : StorybookUI.ink)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(isRight ? StorybookUI.emerald : StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isRight ? MiniGamePalette.goldBright : StorybookUI.bronzeSoft, lineWidth: 1.1))
                    }
                }
            }
        }
        .padding(compact ? 12 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(StorybookUI.bronzeSoft, lineWidth: 1.2))
    }

    @ViewBuilder
    private func readingContent(compact: Bool) -> some View {
        let passageView = Text(question.passage ?? question.prompt)
            .font(.system(size: compact ? 14 : 20, weight: .medium))
            .foregroundStyle(StorybookUI.ink)
            .lineSpacing(compact ? 3 : 5)
            .padding(compact ? 10 : 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StorybookUI.bronzeSoft, lineWidth: 1.1))

        let qsView = VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(question.parts.enumerated()), id: \.offset) { idx, part in
                let right = part.options.indices.contains(part.answer) ? part.options[part.answer] : ""
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(idx + 1). \(part.prompt ?? "")")
                        .font(.system(size: compact ? 13 : 18, weight: .bold))
                        .foregroundStyle(StorybookUI.ink)
                    if showAnswer && !right.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                            Text(right)
                        }
                        .font(.system(size: compact ? 12.5 : 17, weight: .heavy))
                        .foregroundStyle(StorybookUI.emerald)
                    }
                }
            }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StorybookUI.bronzeSoft, lineWidth: 1.1))

        if compact {
            VStack(spacing: 8) { passageView; qsView }
        } else {
            HStack(alignment: .top, spacing: 14) { passageView; qsView }
        }
    }
}

// MARK: - Final Lesson Settlement Podium

private struct AutoChessSettlementOverlay: View {
    let engine: AutoChessEngine

    var body: some View {
        let rankedHeroes = engine.state.heroes.sorted {
            if $0.personalScore != $1.personalScore { return $0.personalScore > $1.personalScore }
            return $0.star > $1.star
        }
        let mvpID = engine.mvpStudentID()

        ZStack {
            Color.black.opacity(0.68)
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("荣誉榜")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundStyle(GameTheme.ink)
                        Text("⚔️ \(engine.state.clearedStages)/\(engine.state.config.totalStages)  ✓ \(engine.state.totalAnswersRecorded)")
                            .font(.system(size: 15, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(GameTheme.muted)
                    }
                    Spacer()
                }

                if engine.state.config.mode.isTeamMode {
                    HStack(spacing: 12) {
                        ForEach(Array(engine.teamRankings().enumerated()), id: \.element.teamIndex) { rank, row in
                            HStack(spacing: 8) {
                                Text("#\(rank + 1) \(AutoChessTeamTheme.badge(for: row.teamIndex)) \(AutoChessTeamTheme.name(for: row.teamIndex))")
                                    .font(.system(size: 18, weight: .black, design: .rounded))
                                Spacer()
                                Text("\(row.score) 分")
                                    .font(.system(size: 20, weight: .black, design: .rounded))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(AutoChessTeamTheme.color(for: row.teamIndex), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }

                VStack(spacing: 8) {
                    ForEach(Array(rankedHeroes.enumerated()), id: \.element.id) { idx, hero in
                        let isMVP = hero.id == mvpID
                        let forgeCount = hero.forgeLevels.values.reduce(0, +)
                        HStack(spacing: 12) {
                            Text(isMVP ? "👑 MVP" : "#\(idx + 1)")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(isMVP ? .orange : GameTheme.primary)
                                .frame(width: 68)
                            Text(hero.name)
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                            Text("\(hero.star)★" + (hero.resonance > 0 ? " +\(hero.resonance)共鸣" : ""))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.purple)
                            Text("🔨+\(forgeCount)  🐾\(hero.minions.count)")
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(GameTheme.muted)
                            Spacer()
                            Text("\(hero.personalScore) 分")
                                .font(.system(size: 22, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(GameTheme.primary)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(isMVP ? Color.yellow.opacity(0.22) : Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(26)
            .frame(width: 780)
            .background(Color(red: 0.96, green: 0.98, blue: 0.99).opacity(0.97), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.45), radius: 28, y: 12)
        }
    }
}

// MARK: - Post-Battle Victory & Remaining-Time Speed Bonus Settlement Card

private struct AutoChessBattleSummaryOverlay: View {
    let engine: AutoChessEngine
    let summary: AutoChessBattleSummary

    var body: some View {
        let gradeColor: Color = {
            if summary.defeated { return Color(red: 0.78, green: 0.22, blue: 0.20) }
            switch summary.clearGrade {
            case "S": return Color(red: 0.88, green: 0.60, blue: 0.10)
            case "A": return Color(red: 0.18, green: 0.58, blue: 0.38)
            case "B": return Color(red: 0.20, green: 0.46, blue: 0.78)
            default: return Color(red: 0.48, green: 0.44, blue: 0.40)
            }
        }()
        let topBonus = summary.timeBonusPoints.values.max() ?? 0

        ZStack {
            Color(red: 0.08, green: 0.05, blue: 0.04).opacity(0.64)
            VStack(spacing: 12) {
                // Storybook Awards Header Ribbon
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [gradeColor, gradeColor.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 66, height: 66)
                            .overlay(Circle().stroke(Color(red: 1.0, green: 0.94, blue: 0.76), lineWidth: 2.6))
                            .overlay(Circle().inset(by: 4).stroke(Color.white.opacity(0.55), lineWidth: 1))
                            .shadow(color: gradeColor.opacity(0.45), radius: 10)
                        if summary.defeated {
                            Image(systemName: "heart.slash.fill")
                                .font(.system(size: 30, weight: .black))
                                .foregroundStyle(.white)
                        } else {
                            Text(summary.clearGrade)
                                .font(.system(size: 36, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            if summary.defeated {
                                Image(systemName: "exclamationmark.shield.fill")
                                    .font(.system(size: 23, weight: .black))
                                    .foregroundStyle(gradeColor)
                                Text("第 \(summary.stage) 关")
                                    .font(.system(size: 24, weight: .black, design: .rounded))
                                    .foregroundStyle(gradeColor)
                            } else {
                                StorybookVoxelGlyph(kind: .crown, size: 28, fallbackSymbol: "crown.fill")
                                if engine.state.config.mode.isTeamMode, let winTeam = summary.winningTeamIndex {
                                    StorybookTeamCrest(teamIndex: winTeam, size: 22)
                                    Text("\(AutoChessTeamTheme.name(for: winTeam)) · 第 \(summary.stage) 关")
                                        .font(.system(size: 25, weight: .black, design: .rounded))
                                        .foregroundStyle(StorybookUI.ink)
                                } else {
                                    Text("第 \(summary.stage) 关")
                                        .font(.system(size: 25, weight: .black, design: .rounded))
                                        .foregroundStyle(StorybookUI.ink)
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            Label("\(summary.timeRemaining)s / \(summary.timeLimit)s", systemImage: "timer")
                                .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(StorybookUI.mutedInk)
                            if topBonus > 0 {
                                HStack(spacing: 4) {
                                    StorybookVoxelGlyph(kind: .star, size: 15, fallbackSymbol: "star.fill")
                                    Text("+\(topBonus)")
                                        .font(.system(size: 13.5, weight: .black, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 9).padding(.vertical, 2.5)
                                .background(gradeColor, in: Capsule())
                                .overlay(Capsule().stroke(Color(red: 1.0, green: 0.92, blue: 0.68), lineWidth: 1))
                            }
                        }
                    }
                    Spacer()
                }

                if engine.state.config.mode.isTeamMode {
                    HStack(spacing: 10) {
                        ForEach(engine.teamRankings(), id: \.teamIndex) { row in
                            let bonus = summary.timeBonusPoints[row.teamIndex] ?? 0
                            HStack(spacing: 8) {
                                StorybookTeamCrest(teamIndex: row.teamIndex, size: 18)
                                Text(AutoChessTeamTheme.name(for: row.teamIndex))
                                    .font(.system(size: 16, weight: .black, design: .rounded))
                                Spacer()
                                if bonus > 0 {
                                    HStack(spacing: 3) {
                                        Image(systemName: "timer")
                                        Text("+\(bonus)")
                                    }
                                    .font(.system(size: 12, weight: .black))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Color.black.opacity(0.22), in: Capsule())
                                }
                                HStack(spacing: 4) {
                                    StorybookVoxelGlyph(kind: .star, size: 17, fallbackSymbol: "star.fill")
                                    Text("\(row.score)")
                                        .font(.system(size: 19, weight: .black, design: .rounded))
                                        .monospacedDigit()
                                }
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(AutoChessTeamTheme.color(for: row.teamIndex), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(StorybookUI.bronzeRim.opacity(0.75), lineWidth: 1.2))
                        }
                    }
                }

                // Per-Student Combat Telemetry Awards List (3D hero avatars + golden MVP highlight!)
                let statsMap = summary.heroStats
                let rankedByDamage = engine.state.heroes.sorted { lhs, rhs in
                    let ld = statsMap[lhs.id]?.totalDamage ?? 0
                    let rd = statsMap[rhs.id]?.totalDamage ?? 0
                    if ld != rd { return ld > rd }
                    return lhs.personalScore > rhs.personalScore
                }
                let maxDmg = max(1, rankedByDamage.map { statsMap[$0.id]?.totalDamage ?? 0 }.max() ?? 1)
                let maxTaken = max(1, rankedByDamage.map { statsMap[$0.id]?.damageTaken ?? 0 }.max() ?? 1)
                let topDamageID = rankedByDamage.first(where: { (statsMap[$0.id]?.totalDamage ?? 0) > 0 })?.id
                let topTankID = rankedByDamage.max(by: { (statsMap[$0.id]?.damageTaken ?? 0) < (statsMap[$1.id]?.damageTaken ?? 0) })
                    .flatMap { (statsMap[$0.id]?.damageTaken ?? 0) > 0 ? $0.id : nil }
                let topBreakID = rankedByDamage.max(by: { (statsMap[$0.id]?.shieldBreakDamage ?? 0) < (statsMap[$1.id]?.shieldBreakDamage ?? 0) })
                    .flatMap { (statsMap[$0.id]?.shieldBreakDamage ?? 0) > 0 ? $0.id : nil }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Spacer()
                        HStack(spacing: 12) {
                            HStack(spacing: 3) {
                                Circle().frame(width: 7, height: 7)
                                Image(systemName: "flame.fill")
                            }.foregroundStyle(Color(red: 0.84, green: 0.28, blue: 0.24))
                            HStack(spacing: 3) {
                                Circle().frame(width: 7, height: 7)
                                Image(systemName: "pawprint.fill")
                            }.foregroundStyle(Color(red: 0.88, green: 0.58, blue: 0.14))
                            HStack(spacing: 3) {
                                Circle().frame(width: 7, height: 7)
                                Image(systemName: "bolt.fill")
                            }.foregroundStyle(Color(red: 0.52, green: 0.26, blue: 0.78))
                            HStack(spacing: 3) {
                                Circle().frame(width: 7, height: 7)
                                Image(systemName: "shield.fill")
                            }.foregroundStyle(Color(red: 0.16, green: 0.50, blue: 0.72))
                        }
                        .font(.system(size: 11, weight: .bold))
                    }

                    ForEach(Array(rankedByDamage.enumerated()), id: \.element.id) { idx, hero in
                        let st = statsMap[hero.id] ?? AutoChessHeroBattleStats(studentID: hero.id)
                        let tColor = engine.state.config.mode.isTeamMode
                            ? AutoChessTeamTheme.color(for: hero.teamIndex)
                            : MiniGamePalette.side(idx)
                        let heroStyle = VoxelHeroStyle.from(hero: hero, index: idx, isTeamMode: engine.state.config.mode.isTeamMode)
                        let dmgTotal = st.totalDamage
                        let heroFrac = CGFloat(st.heroDamage) / CGFloat(maxDmg)
                        let minFrac = CGFloat(st.minionDamage) / CGFloat(maxDmg)
                        let brkFrac = CGFloat(st.shieldBreakDamage) / CGFloat(maxDmg)
                        let tankFrac = CGFloat(st.damageTaken) / CGFloat(maxTaken)
                        let isTop = (idx == 0)

                        HStack(spacing: 10) {
                            HStack(spacing: 8) {
                                if isTop {
                                    StorybookVoxelGlyph(kind: .crown, size: 22, fallbackSymbol: "crown.fill")
                                        .frame(width: 24)
                                } else {
                                    Text("#\(idx + 1)")
                                        .font(.system(size: 13.5, weight: .black, design: .rounded))
                                        .foregroundStyle(StorybookUI.mutedInk)
                                        .frame(width: 24)
                                }
                                StorybookHeroAvatar(style: heroStyle, teamColor: tColor, size: 36)
                                VStack(alignment: .leading, spacing: 2.5) {
                                    HStack(spacing: 4) {
                                        Text(hero.name)
                                            .font(.system(size: 14.5, weight: .heavy, design: .rounded))
                                            .foregroundStyle(StorybookUI.ink)
                                            .lineLimit(1)
                                        Text("\(hero.star)★")
                                            .font(.system(size: 11, weight: .black))
                                            .foregroundStyle(Color(red: 0.72, green: 0.46, blue: 0.06))
                                        if hero.id == topDamageID {
                                            HStack(spacing: 2) {
                                                Image(systemName: "flame.fill")
                                                Text("MVP")
                                            }
                                            .font(.system(size: 9.2, weight: .black))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5.5).padding(.vertical, 1.5)
                                            .background(Color(red: 0.80, green: 0.24, blue: 0.20), in: Capsule())
                                        }
                                        if hero.id == topTankID {
                                            HStack(spacing: 2) {
                                                Image(systemName: "shield.fill")
                                                Text("铁壁")
                                            }
                                            .font(.system(size: 9.2, weight: .black))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5.5).padding(.vertical, 1.5)
                                            .background(Color(red: 0.16, green: 0.48, blue: 0.68), in: Capsule())
                                        }
                                        if hero.id == topBreakID && hero.id != topDamageID {
                                            HStack(spacing: 2) {
                                                Image(systemName: "bolt.fill")
                                                Text("破盾")
                                            }
                                            .font(.system(size: 9.2, weight: .black))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5.5).padding(.vertical, 1.5)
                                            .background(Color(red: 0.50, green: 0.26, blue: 0.78), in: Capsule())
                                        }
                                    }
                                    HStack(spacing: 7) {
                                        HStack(spacing: 2) {
                                            Image(systemName: "star.fill").font(.system(size: 8.5))
                                            Text("\(hero.personalScore)").font(.system(size: 10.5, weight: .bold)).monospacedDigit()
                                        }
                                        .foregroundStyle(Color(red: 0.72, green: 0.46, blue: 0.08))
                                        HStack(spacing: 2) {
                                            Image(systemName: "pawprint.fill").font(.system(size: 8.5))
                                            Text("\(hero.minions.count)/3").font(.system(size: 10, weight: .semibold)).monospacedDigit()
                                        }
                                        .foregroundStyle(StorybookUI.mutedInk)
                                        if st.healingDone > 0 {
                                            HStack(spacing: 2) {
                                                Image(systemName: "heart.fill").font(.system(size: 8.5))
                                                Text("+\(st.healingDone)").font(.system(size: 10, weight: .bold)).monospacedDigit()
                                            }
                                            .foregroundStyle(StorybookUI.emerald)
                                        }
                                        if st.quizAnswered > 0 {
                                            HStack(spacing: 1.5) {
                                                Image(systemName: "checkmark.circle.fill").font(.system(size: 8.5))
                                                Text("\(st.quizCorrect)/\(st.quizAnswered)").font(.system(size: 10, weight: .bold)).monospacedDigit()
                                            }
                                            .foregroundStyle(Color(red: 0.50, green: 0.26, blue: 0.78))
                                        }
                                    }
                                }
                            }
                            .frame(width: 268, alignment: .leading)

                            // Stacked Damage Bar (Hero + Minion + Shield Break)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    HStack(spacing: 3) {
                                        Image(systemName: "flame.fill").font(.system(size: 10))
                                        Text("\(dmgTotal)")
                                            .font(.system(size: 11.5, weight: .black, design: .rounded))
                                            .monospacedDigit()
                                    }
                                    .foregroundStyle(Color(red: 0.76, green: 0.22, blue: 0.18))
                                    Spacer()
                                    Text("\(st.heroDamage) · \(st.minionDamage)" + (st.shieldBreakDamage > 0 ? " · \(st.shieldBreakDamage)" : ""))
                                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(StorybookUI.mutedInk)
                                }
                                GeometryReader { g in
                                    HStack(spacing: 0) {
                                        Rectangle()
                                            .fill(Color(red: 0.84, green: 0.28, blue: 0.24))
                                            .frame(width: max(st.heroDamage > 0 ? 3 : 0, g.size.width * heroFrac))
                                        Rectangle()
                                            .fill(Color(red: 0.88, green: 0.58, blue: 0.14))
                                            .frame(width: max(st.minionDamage > 0 ? 3 : 0, g.size.width * minFrac))
                                        Rectangle()
                                            .fill(Color(red: 0.52, green: 0.26, blue: 0.78))
                                            .frame(width: max(st.shieldBreakDamage > 0 ? 3 : 0, g.size.width * brkFrac))
                                        Spacer(minLength: 0)
                                    }
                                    .background(Color(red: 0.24, green: 0.18, blue: 0.12).opacity(0.10))
                                    .clipShape(Capsule())
                                }
                                .frame(height: 8.5)
                            }
                            .frame(maxWidth: .infinity)

                            // Tanking / Shield Absorbed Bar
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    HStack(spacing: 3) {
                                        Image(systemName: "shield.fill").font(.system(size: 10))
                                        Text("\(st.damageTaken)")
                                            .font(.system(size: 11.5, weight: .black, design: .rounded))
                                            .monospacedDigit()
                                    }
                                    .foregroundStyle(Color(red: 0.14, green: 0.46, blue: 0.66))
                                    Spacer()
                                    if st.shieldAbsorbed > 0 {
                                        HStack(spacing: 2) {
                                            Image(systemName: "sparkles").font(.system(size: 8.5))
                                            Text("\(st.shieldAbsorbed)").font(.system(size: 9.5, weight: .bold)).monospacedDigit()
                                        }
                                        .foregroundStyle(Color(red: 0.14, green: 0.58, blue: 0.72))
                                    }
                                }
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color(red: 0.24, green: 0.18, blue: 0.12).opacity(0.10))
                                        Capsule()
                                            .fill(Color(red: 0.16, green: 0.50, blue: 0.72))
                                            .frame(width: max(st.damageTaken > 0 ? 4 : 0, g.size.width * tankFrac))
                                    }
                                }
                                .frame(height: 8.5)
                            }
                            .frame(width: 158)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(
                            isTop ? Color(red: 0.99, green: 0.91, blue: 0.68).opacity(0.55) : StorybookUI.parchmentWell,
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(isTop ? StorybookUI.bronzeRim : StorybookUI.bronzeSoft.opacity(0.7), lineWidth: isTop ? 1.5 : 1)
                        )
                    }
                }

                // Post-Battle Revive / Bonus-Reward Progress Bar
                if let ch = summary.postBattleChallenge {
                    let isRevive = ch.mode == .revive
                    let barA = isRevive ? Color(red: 0.18, green: 0.64, blue: 0.36) : Color(red: 0.88, green: 0.52, blue: 0.12)
                    let barB = isRevive ? Color(red: 0.46, green: 0.92, blue: 0.62) : MiniGamePalette.goldBright
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: ch.completed ? "checkmark.seal.fill" : (isRevive ? "heart.circle.fill" : "gift.fill"))
                                .font(.system(size: 18, weight: .black))
                                .foregroundStyle(barA)
                            Text(isRevive ? "复活" : "加奖")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(StorybookUI.ink)
                            Text("\(ch.accumulatedScore) / \(ch.targetScore)")
                                .font(.system(size: 17, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(barA)
                            Spacer()
                            if ch.completed {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(StorybookUI.emerald)
                            } else if isRevive {
                                Text("+35s")
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(barA)
                            }
                        }
                        GeometryReader { pg in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color(red: 0.22, green: 0.16, blue: 0.12).opacity(0.14))
                                Capsule()
                                    .fill(LinearGradient(colors: [barA, barB], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(ch.accumulatedScore > 0 ? 12 : 0, pg.size.width * CGFloat(ch.progressFraction)))
                            }
                        }
                        .frame(height: 14)
                        .overlay(Capsule().stroke(barA.opacity(0.5), lineWidth: 1))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(StorybookUI.parchmentWell, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(barA.opacity(0.65), lineWidth: 1.6))
                }
            }
            .padding(22)
            .frame(width: 880)
            .background(StorybookUI.parchmentSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(gradeColor, lineWidth: 3))
            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).inset(by: 6).stroke(StorybookUI.bronzeSoft, lineWidth: 1))
            .shadow(color: .black.opacity(0.48), radius: 28, y: 12)
        }
    }
}

// MARK: - Teacher Bottom Battle Control Bar

struct AutoChessTeacherBattleBar: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var autoChess: AutoChessCoordinator
    var onGoBook: () -> Void
    var onStartMiniGame: (MiniGameModel.Kind) -> Void

    var body: some View {
        if let eng = autoChess.engine {
            let state = eng.state
            let waitingLanes = state.activeBattle?.lanes.filter(\.shieldActive) ?? []
            let activeBattle = state.activeBattle

            VStack(alignment: .leading, spacing: 8) {
                // Priority 1: Post-battle Revive / Bonus-Reward Bar + Confirmation Bar!
                if let summary = autoChess.pendingBattleSummary {
                    VStack(alignment: .leading, spacing: 6) {
                        if let ch = summary.postBattleChallenge, !ch.completed {
                            let isRevive = ch.mode == .revive
                            let accent: Color = isRevive ? .green : .orange
                            HStack(spacing: 6) {
                                Image(systemName: isRevive ? "heart.circle.fill" : "gift.fill")
                                    .foregroundStyle(accent)
                                Text(isRevive ? "复活 \(ch.accumulatedScore)/\(ch.targetScore)" : "加奖 \(ch.accumulatedScore)/\(ch.targetScore)")
                                    .font(.caption.bold())
                                    .monospacedDigit()
                                    .foregroundStyle(accent)
                                ForEach(AutoChessConfig.postBattleQuizPresets, id: \.self) { val in
                                    Button("\(val)") { autoChess.setPostBattleQuizTarget(val) }
                                        .font(.system(size: 10.5, weight: .bold))
                                        .padding(.horizontal, 6).padding(.vertical, 2.5)
                                        .background(ch.targetScore == val ? accent : Color.white.opacity(0.65), in: Capsule())
                                        .foregroundStyle(ch.targetScore == val ? .white : GameTheme.ink)
                                        .buttonStyle(.plain)
                                }
                                Stepper("", value: Binding(get: { ch.targetScore }, set: { autoChess.setPostBattleQuizTarget($0) }), in: 2...60, step: 2)
                                    .labelsHidden().fixedSize()
                                Spacer(minLength: 4)
                                Button {
                                    game.openAutoChessQuizDock(context: .postBattle(mode: ch.mode), autoDraw: true)
                                } label: {
                                    Label(isRevive ? "答题复活" : "答题加奖", systemImage: "shuffle")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: accent, prominent: true))
                                .teacherHoverHint(isRevive ? "随机抽题复活" : "随机抽题加奖", "按每题倒计时累计积分，达标即刻触发")

                                Button {
                                    game.openAutoChessQuizDock(context: .postBattle(mode: ch.mode), autoDraw: false)
                                } label: {
                                    Label("手选", systemImage: "hand.tap.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: accent))
                                .teacherHoverHint("手动选题", "不启动倒计时，由老师亲自挑选题目")
                            }
                        }

                        HStack(spacing: 8) {
                            Label(
                                summary.defeated ? "未通关 · \(summary.timeRemaining)s" : "\(summary.clearGrade) · \(summary.timeRemaining)s",
                                systemImage: summary.defeated ? "exclamationmark.shield.fill" : "checkmark.seal.fill"
                            )
                            .font(.subheadline.bold())
                            .monospacedDigit()
                            .foregroundStyle(summary.defeated ? .red : .orange)
                            Spacer(minLength: 4)
                            if summary.isFinalStage && !summary.defeated {
                                Button {
                                    autoChess.confirmBattleSummary(action: .worldMap)
                                } label: {
                                    Label("荣誉榜", systemImage: "trophy.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                            } else {
                                Button {
                                    autoChess.confirmBattleSummary(action: .worldMap)
                                } label: {
                                    Label(summary.defeated ? "放弃复活·回地图" : "大地图", systemImage: "map.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: summary.defeated ? .red : .green, prominent: !summary.defeated))

                                Button {
                                    autoChess.confirmBattleSummary(action: .book, onGoBook: onGoBook)
                                } label: {
                                    Label("绘本", systemImage: "book.pages.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))

                                if !summary.defeated {
                                    Button {
                                        autoChess.confirmBattleSummary(action: .nextStage)
                                    } label: {
                                        Label("第\(state.currentStage)关", systemImage: "flame.fill")
                                    }
                                    .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                                }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 7) {
                        Button {
                            onGoBook()
                        } label: {
                            Label("绘本", systemImage: "book.pages.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))
                        .teacherHoverHint("切换绘本", "回到课件页阅读并边讲边发分")

                        if autoChess.marchActive {
                            Button {
                                autoChess.skipMarch()
                            } label: {
                                Label("跳过", systemImage: "forward.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                            .teacherHoverHint("跳过集结镜头", "立即进入 3D 演武战场开战")
                        } else if activeBattle == nil || activeBattle?.finished == true {
                            let nextStage = state.currentStage
                            let board = state.mapBoard
                            let forkProgress: AutoChessTeamMapProgress? = board?.teamProgress.values
                                .sorted { $0.teamIndex < $1.teamIndex }
                                .first { $0.pendingBranchChoices.count >= 2 }
                            let pendingSkill = board?.pendingSkill
                            let rollsNow = board?.rollsInCurrentCycle ?? 0
                            let rollsGoal = board?.rollsToTriggerBattle ?? eng.defaultRollsToTriggerBattle
                            let battleReady = board?.readyForBattle == true

                            if let fork = forkProgress, let board,
                               (autoChess.mapTurnSequence == nil || { if case .awaitingFork = autoChess.mapTurnSequence?.phase { return true }; return false }()) {
                                let nodeMap = Dictionary(uniqueKeysWithValues: board.nodes.map { ($0.id, $0) })
                                let badges = ["①", "②", "③"]
                                let tints: [Color] = [.teal, .indigo, .orange]
                                let remSteps = autoChess.mapTurnSequence?.remainingStepsAtFork ?? fork.remainingStepsAfterFork
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.triangle.branch")
                                        .foregroundStyle(.orange)
                                    if state.config.mode.isTeamMode {
                                        StorybookTeamCrest(teamIndex: fork.teamIndex, size: 15)
                                    }
                                    if remSteps > 0 {
                                        Text("剩\(remSteps)步")
                                            .font(.caption.bold())
                                            .monospacedDigit()
                                            .foregroundStyle(MiniGamePalette.goldBright)
                                    }
                                    ForEach(Array(fork.pendingBranchChoices.prefix(3).enumerated()), id: \.offset) { idx, nodeID in
                                        if let target = nodeMap[nodeID] {
                                            Button {
                                                autoChess.chooseExpeditionBranch(teamIndex: fork.teamIndex, targetNodeID: target.id)
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Text(badges[idx])
                                                    StorybookMapNodeIcon(kind: target.kind, size: 17)
                                                    Text(target.kind.microTitle)
                                                }
                                                .font(.caption.bold())
                                            }
                                            .buttonStyle(GlassIconButtonStyle(tint: tints[idx % tints.count], prominent: true))
                                            .teacherHoverHint("选择岔路 \(badges[idx])", "\(target.kind.shortTitle)：走完剩余步数")
                                        }
                                    }
                                }
                            } else if let pending = pendingSkill, !autoChess.isMapWalking {
                                HStack(spacing: 5) {
                                    Button {
                                        game.openAutoChessQuizDock(context: .mapSkill(teamIndex: pending.teamIndex, skill: pending.skill), autoDraw: false)
                                    } label: {
                                        Label(pending.skill.title, systemImage: "bolt.circle.fill")
                                    }
                                    .buttonStyle(GlassIconButtonStyle(tint: .purple, prominent: true))

                                    Button {
                                        autoChess.skipPendingMapSkill()
                                    } label: {
                                        Image(systemName: "forward.end.fill")
                                    }
                                    .buttonStyle(GlassIconButtonStyle())
                                }
                            } else {
                                // Per-team AP-backed Dice Roll buttons + compact +1 AP pill
                                HStack(spacing: 5) {
                                    ForEach(eng.activeTeamIndices, id: \.self) { tIdx in
                                        let ap = board?.teamProgress[tIdx]?.actionPoints ?? 0
                                        let isTeam = state.config.mode.isTeamMode
                                        let tTint = isTeam ? AutoChessTeamTheme.color(for: tIdx) : Color.teal
                                        HStack(spacing: 2.5) {
                                            Button {
                                                autoChess.rollExpeditionDice(forTeam: tIdx)
                                            } label: {
                                                HStack(spacing: 4) {
                                                    if isTeam {
                                                        Circle().fill(.white.opacity(0.9)).frame(width: 7, height: 7)
                                                    }
                                                    Image(systemName: "die.face.5.fill")
                                                    Text("×\(ap)")
                                                        .monospacedDigit()
                                                }
                                                .font(.caption.bold())
                                            }
                                            .buttonStyle(GlassIconButtonStyle(tint: tTint, prominent: ap > 0 && !battleReady))
                                            .disabled(ap <= 0 || autoChess.isMapWalking || battleReady)
                                            .teacherHoverHint("掷骰前进（余 \(ap) 次）", "掷出 1–4 步并触发落点奇遇与卡包奖励")

                                            Button {
                                                autoChess.grantTeamActionPoints(teamIndex: tIdx, amount: 1)
                                            } label: {
                                                Text("+1")
                                                    .font(.caption2.bold())
                                            }
                                            .buttonStyle(GlassIconButtonStyle(tint: tTint))
                                            .disabled(ap >= AutoChessTeamMapProgress.maxActionPoints)
                                            .teacherHoverHint("增加行动点", "为该队伍补充 1 次掷骰机会")
                                        }
                                    }

                                    Button {
                                        autoChess.enterBattle(stage: nextStage)
                                    } label: {
                                        Label("开战 \(rollsNow)/\(rollsGoal)", systemImage: "flame.fill")
                                            .monospacedDigit()
                                    }
                                    .buttonStyle(GlassIconButtonStyle(tint: .red, prominent: battleReady))
                                    .teacherHoverHint("进入第 \(nextStage) 关", "集齐 \(rollsGoal) 次掷骰自动开战，也可随时手动开打")

                                    Button {
                                        autoChess.rerollExpeditionMap()
                                    } label: {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                    }
                                    .buttonStyle(GlassIconButtonStyle())
                                    .disabled(autoChess.isMapWalking)
                                    .teacherHoverHint("重新生成地图", "换一张全新的随机地形与奇遇路线")
                                }
                            }
                        } else if !waitingLanes.isEmpty {
                            Image(systemName: "bolt.shield.fill")
                                .foregroundStyle(.purple)
                        } else {
                            HStack(spacing: 6) {
                                Picker("", selection: $autoChess.battleSpeed) {
                                    Text("1×").tag(1.0)
                                    Text("1.5×").tag(1.5)
                                    Text("2×").tag(2.0)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 120)
                                .teacherHoverHint("战斗倍速", "调整实时演武的推进速度")

                                if activeBattle?.kind == .standardWave && (activeBattle?.lanes.count ?? 0) >= 2 {
                                    Menu {
                                        Button("💥 拍飞怪") {
                                            autoChess.triggerManualFlingMob()
                                        }
                                        Button("🎁 盲盒") {
                                            autoChess.triggerManualBorderCrate()
                                        }
                                        Divider()
                                        ForEach(AutoChessGadgetKind.allCases, id: \.self) { gadget in
                                            Button("\(gadget.icon) \(gadget.title)") {
                                                autoChess.triggerManualGadget(gadget)
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "gift.fill")
                                    }
                                    .buttonStyle(GlassIconButtonStyle(tint: .orange))
                                    .teacherHoverHint("跨道整蛊道具", "手动投放拍飞怪、盲盒或奇趣整蛊效果")
                                }
                            }
                        }

                        Menu {
                            ForEach(MiniGameModel.Kind.allCases.filter { $0 != .tower }) { kind in
                                Button {
                                    onStartMiniGame(kind)
                                } label: {
                                    Label(kind.title, systemImage: kind.icon)
                                }
                            }
                        } label: {
                            Label("小游戏", systemImage: "gamecontroller.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle())
                        .teacherHoverHint("课堂小游戏", "开启互动小游戏并自动向自走棋发放奖励")

                        Button {
                            autoChess.openWheel()
                        } label: {
                            Label("转盘", systemImage: "chart.pie.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .orange))
                        .teacherHoverHint("课间幸运转盘", "为学生抽取装备、跟班或稀有祝福")

                        Button {
                            autoChess.showSettlement.toggle()
                        } label: {
                            Image(systemName: "trophy.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: autoChess.showSettlement ? .orange : GameTheme.primary, prominent: autoChess.showSettlement))
                        .teacherHoverHint("荣誉结算榜", "查看当前全班得分、星级与 MVP 排行")

                        Button {
                            let preset: VoxelDemoPreset = activeBattle != nil ? .battleArena : (state.config.resolvedMapTheme == .skyIsland ? .skyIsland : .meadow)
                            game.openVoxelLab(initialPreset: preset)
                        } label: {
                            Image(systemName: "cube.transparent.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .cyan))
                        .teacherHoverHint("3D 体素实验室", "单独预览地图、战斗舞台与光影预设")

                        Button {
                            game.openArtReviewBench(initialCategory: activeBattle != nil ? .stages : .monsters)
                        } label: {
                            Label("审核台", systemImage: "square.grid.2x2.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .mint))
                        .teacherHoverHint("美术审核台", "检视全部 3D 怪物、英雄、装备与特效资源")

                        Spacer(minLength: 0)

                        Button(role: .destructive) {
                            autoChess.exitMode()
                        } label: {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .red))
                        .teacherHoverHint("退出自走棋", "自动保存进度并返回主大厅")
                    }

                    if !waitingLanes.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(waitingLanes) { lane in
                                let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                                let label = state.config.mode.isTeamMode
                                    ? "\(AutoChessTeamTheme.badge(for: teamIdx)) 破盾"
                                    : "破盾 ⇧Q"
                                let isOpenHere: Bool = {
                                    if case .bossShield(let activeIdx) = autoChess.quizContext, activeIdx == lane.laneIndex {
                                        return game.dockContent != nil
                                    }
                                    return false
                                }()
                                Button {
                                    game.openAutoChessQuizDock(context: .bossShield(laneIndex: lane.laneIndex), autoDraw: false)
                                } label: {
                                    Label(label, systemImage: "bolt.shield.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: .purple, prominent: !isOpenHere))
                                .teacherHoverHint("手动破盾选题", "打开右侧题库手动挑题（不启动倒计时）")
                            }
                            if let firstLane = waitingLanes.first {
                                Button {
                                    game.openAutoChessQuizDock(context: .bossShield(laneIndex: firstLane.laneIndex), autoDraw: true)
                                } label: {
                                    Image(systemName: "shuffle")
                                }
                                .buttonStyle(GlassIconButtonStyle())
                                .teacherHoverHint("随机抽破盾题", "自动计时，答对一题即刻切下一题并重置")
                                Button {
                                    game.openAutoChessQuizDock(context: .bossShield(laneIndex: firstLane.laneIndex), oralMode: true)
                                } label: {
                                    Image(systemName: "mic.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle())
                                .teacherHoverHint("口头判题破盾", "无须投影题卡，直接勾选答对学生累计破盾分")
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(radius: 18, padding: 0)
        }
    }
}

// MARK: - Unified Native Right-Hand QuizDock View (Reuses `QuizPicker` / `ClassQuizPanel` Layout, `QuizPreview` & Shortcuts!)

struct AutoChessQuizDockView: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var autoChess: AutoChessCoordinator
    @ObservedObject private var library = QuizLibrary.shared
    @State private var previewPrompt: String? = nil

    private var context: AutoChessQuizContext {
        autoChess.quizContext ?? .classroomBonus(singleStudentID: nil, flashcardsOnly: false)
    }

    private var eligibleHeroes: [AutoChessHero] {
        game.autoChessEligibleQuizHeroes(for: context)
    }

    private var contextHeadline: String {
        switch context {
        case .bossShield(let laneIdx):
            if let st = autoChess.engine?.state, st.config.mode.isTeamMode {
                let tIdx = st.activeBattle?.lanes.first(where: { $0.laneIndex == laneIdx })?.teamIndices.first ?? laneIdx
                return "\(AutoChessTeamTheme.badge(for: tIdx)) \(AutoChessTeamTheme.name(for: tIdx)) · 破盾题"
            }
            return "全班 · 破盾题"
        case .miniGame(let kind):
            return "\(kind.title) · 全班题"
        case .classroomBonus(let sid, let flash):
            if let sid, let h = autoChess.engine?.state.heroes.first(where: { $0.id == sid }) {
                return "\(h.name) · \(flash ? "闪卡" : "指定答题")"
            }
            return flash ? "全班闪卡" : "全班题"
        case .mapSkill(let teamIdx, let skill):
            let tName = (autoChess.engine?.state.config.mode.isTeamMode == true) ? "\(AutoChessTeamTheme.badge(for: teamIdx)) \(AutoChessTeamTheme.name(for: teamIdx))" : "全班"
            return "\(tName) · \(skill.title)"
        case .postBattle(let mode):
            return mode == .revive ? "全班 · 答题复活" : "全班 · 战后加奖"
        }
    }

    @ViewBuilder
    private var dockProgressBarCard: some View {
        if let bar = autoChess.activeQuizProgressSnapshot {
            let tint: Color = bar.isRevive ? .green : (bar.isShield ? .purple : .orange)
            let presets = bar.isShield ? AutoChessConfig.shieldQuizPresets : AutoChessConfig.postBattleQuizPresets
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: bar.isRevive ? "heart.circle.fill" : (bar.isShield ? "bolt.shield.fill" : "gift.fill"))
                        .foregroundStyle(tint)
                    Text("\(bar.title) \(bar.currentScore)/\(bar.targetScore)")
                        .font(.caption.bold())
                        .monospacedDigit()
                        .foregroundStyle(tint)
                    Spacer()
                    Text(bar.rewardHint)
                        .font(.caption2.bold())
                        .foregroundStyle(GameTheme.muted)
                        .lineLimit(1)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.10))
                        Capsule().fill(tint).frame(width: max(bar.currentScore > 0 ? 6 : 0, g.size.width * bar.fraction))
                    }
                }
                .frame(height: 8)
                HStack(spacing: 5) {
                    Text("目标:").font(.caption2.bold()).foregroundStyle(GameTheme.muted)
                    ForEach(presets, id: \.self) { val in
                        Button("\(val)") {
                            if case .bossShield(let lane) = context {
                                autoChess.setShieldQuizTarget(val, laneIndex: lane)
                            } else {
                                autoChess.setPostBattleQuizTarget(val)
                            }
                        }
                        .font(.caption2.bold())
                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                        .background(bar.targetScore == val ? tint : Color.white.opacity(0.7), in: Capsule())
                        .foregroundStyle(bar.targetScore == val ? .white : GameTheme.ink)
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 2)
                    Button {
                        let next = max(2, bar.targetScore - 2)
                        if case .bossShield(let lane) = context { autoChess.setShieldQuizTarget(next, laneIndex: lane) }
                        else { autoChess.setPostBattleQuizTarget(next) }
                    } label: { Image(systemName: "minus.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(tint)
                    Button {
                        let next = min(60, bar.targetScore + 2)
                        if case .bossShield(let lane) = context { autoChess.setShieldQuizTarget(next, laneIndex: lane) }
                        else { autoChess.setPostBattleQuizTarget(next) }
                    } label: { Image(systemName: "plus.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(tint)
                }
            }
            .padding(9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.68)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.35), lineWidth: 1))
        }
    }

    var body: some View {
        let inGrading = autoChess.activeBankQuestion != nil || autoChess.quizOralMode
        Group {
            if inGrading {
                gradingBody
            } else {
                pickerBody
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(GameTheme.ink)
    }

    // MARK: 1. Native `QuizPicker`-style Vertical Question Picker

    private var pickerBody: some View {
        let pools: [(tab: Int, title: String, list: [QuizQuestion])] = [
            (0, "全部", autoChess.filteredQuizBank(tab: 0)),
            (1, "★", autoChess.filteredQuizBank(tab: 1)),
            (2, "★★", autoChess.filteredQuizBank(tab: 2)),
            (3, "★★★", autoChess.filteredQuizBank(tab: 3)),
            (4, "未考察", autoChess.filteredQuizBank(tab: 4)),
            (5, "有错", autoChess.filteredQuizBank(tab: 5)),
            (6, "闪卡", autoChess.filteredQuizBank(tab: 6))
        ]
        let activePool = pools.first(where: { $0.tab == autoChess.quizFilterTab })?.list ?? pools[0].list

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.shield.fill")
                    .font(.title3)
                    .foregroundStyle(GameTheme.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(contextHeadline)
                        .font(.headline)
                    Text("手动点题不启动计时；随机抽题默认 \(autoChess.quizQuestionDuration)s")
                        .font(.caption)
                        .foregroundStyle(GameTheme.muted)
                }
                Spacer(minLength: 4)
                Menu {
                    ForEach(library.courses, id: \.self) { course in
                        Button {
                            game.selectQuizCourse(course)
                            previewPrompt = nil
                        } label: {
                            Label("\(course)（\(library.questions(of: course).count) 题）", systemImage: library.active == course ? "checkmark" : "book.closed")
                        }
                    }
                } label: {
                    Label(library.active ?? "切课", systemImage: "text.book.closed")
                        .font(.caption.bold())
                        .lineLimit(1)
                }
                .buttonStyle(GlassIconButtonStyle())
            }

            dockProgressBarCard

            // Difficulty & status filter tabs matching native `QuizPicker`
            FlowRow(spacing: 6) {
                ForEach(pools, id: \.tab) { item in
                    let on = autoChess.quizFilterTab == item.tab
                    let tint: Color = item.tab == 5 ? .red : GameTheme.primary
                    Button {
                        autoChess.quizFilterTab = item.tab
                        previewPrompt = nil
                    } label: {
                        Text("\(item.title) \(item.list.count)")
                            .font(.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .foregroundStyle(on ? Color.white : (item.tab == 5 && !item.list.isEmpty ? Color.red : GameTheme.ink))
                            .background(Capsule().fill(on ? tint : Color.white.opacity(0.62)))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Optional lane switcher when 2+ Boss shields are waiting simultaneously
            if case .bossShield(let currentLane) = context,
               let lanes = autoChess.engine?.state.activeBattle?.lanes.filter({ !$0.completed && !$0.failed && $0.shieldActive }),
               lanes.count >= 2 {
                HStack(spacing: 6) {
                    Text("当前队伍：").font(.caption.bold()).foregroundStyle(GameTheme.muted)
                    ForEach(lanes) { lane in
                        let tIdx = lane.teamIndices.first ?? lane.laneIndex
                        let active = lane.laneIndex == currentLane
                        Button {
                            game.openAutoChessQuizDock(context: .bossShield(laneIndex: lane.laneIndex), autoDraw: false)
                        } label: {
                            Text("\(AutoChessTeamTheme.badge(for: tIdx)) \(AutoChessTeamTheme.name(for: tIdx))")
                                .font(.caption.bold())
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(active ? AutoChessTeamTheme.color(for: tIdx) : Color.white.opacity(0.6), in: Capsule())
                                .foregroundStyle(active ? .white : GameTheme.ink)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Text("点题目即出这一题，点 👁 先预览整题与答案；数字 0–6 切分类，空格随机出题")
                .font(.caption2)
                .foregroundStyle(GameTheme.muted)

            if activePool.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.largeTitle)
                        .foregroundStyle(GameTheme.muted)
                    Text(library.questions.isEmpty ? "题库为空，可先在顶部「题库」选课，或直接口头判题。" : "这一分类下暂时没有题目。")
                        .font(.callout)
                        .foregroundStyle(GameTheme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(Array(activePool.enumerated()), id: \.offset) { _, q in
                            pickerRow(question: q)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .id(autoChess.quizFilterTab)
                .layoutPriority(1)
            }

            HStack(spacing: 8) {
                Button {
                    autoChess.cancelQuizSession()
                } label: {
                    Label("收起 (Esc)", systemImage: "xmark")
                }
                .buttonStyle(GlassIconButtonStyle())

                Spacer(minLength: 4)

                Button {
                    autoChess.enterOralQuizMode()
                } label: {
                    Label("口头判题", systemImage: "mic.fill")
                }
                .buttonStyle(GlassIconButtonStyle())

                Button {
                    autoChess.drawBankQuestionForQuiz(fromTab: autoChess.quizFilterTab)
                } label: {
                    Label("随机抽一题 (空格)", systemImage: "shuffle")
                }
                .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary, prominent: true))
                .disabled(activePool.isEmpty)
            }
        }
    }

    private func pickerRow(question q: QuizQuestion) -> some View {
        let asked = autoChess.quizAskCounts[q.prompt, default: 0]
        let missed = autoChess.quizMistakenPrompts.contains(q.prompt)
        let isOpen = previewPrompt == q.prompt
        let starCount = max(1, min(3, q.difficulty ?? q.level))

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    KeyHostingController<EmptyView>.endEditing()
                    autoChess.pickBankQuestion(q, manual: true)
                } label: {
                    HStack(spacing: 8) {
                        Text(String(repeating: "★", count: starCount))
                            .font(.caption.bold())
                            .foregroundStyle(Color(red: 0.82, green: 0.56, blue: 0.12))
                            .frame(width: 34, alignment: .leading)
                        Text(q.type.title)
                            .font(.caption2.bold())
                            .foregroundStyle(GameTheme.primary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(GameTheme.primary.opacity(0.13)))
                        Text(q.type == .flashcard ? q.prompt : QuizReport.summary(q))
                            .font(.callout)
                            .foregroundStyle(GameTheme.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        if missed {
                            Text("有错")
                                .font(.caption2.bold())
                                .foregroundStyle(.red)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color.red.opacity(0.12)))
                        }
                        if asked > 0 {
                            Text("已出 \(asked)")
                                .font(.caption2.bold())
                                .foregroundStyle(GameTheme.muted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    previewPrompt = isOpen ? nil : q.prompt
                } label: {
                    Image(systemName: isOpen ? "eye.fill" : "eye")
                }
                .buttonStyle(GlassIconButtonStyle())
            }
            if isOpen {
                QuizPreview(question: q)
                    .padding(.leading, 42)
                    .padding(.top, 2)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(isOpen ? 0.84 : 0.54)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.85), lineWidth: 0.9))
    }

    // MARK: 2. Native `ClassQuizPanel`-style Grading Panel with Full Keyboard Shortcuts

    private var gradingBody: some View {
        let q = autoChess.activeBankQuestion
        let useChoiceGrid = autoChess.activeQuizUsesChoiceGrid
        let options = q?.parts.first?.options ?? []
        let rightIdx = q?.parts.first?.answer ?? 0
        let letters = MeadowQuizCard.letters
        let heroes = eligibleHeroes
        let answeredCount = heroes.filter { autoChess.quizSelectedCorrect.contains($0.id) || autoChess.quizSelectedWrong.contains($0.id) }.count
        let rightCount = heroes.filter { autoChess.quizSelectedCorrect.contains($0.id) }.count
        let willBreak = rightCount > 0 && rightCount * 2 >= max(1, answeredCount)
        let isShield: Bool = { if case .bossShield = context { return true }; return false }()
        let isPostBattle: Bool = { if case .postBattle = context { return true }; return false }()
        let isRevive: Bool = { if case .postBattle(.revive) = context { return true }; return false }()
        let curScore = autoChess.activeQuizProgressSnapshot?.currentScore ?? 0
        let targetScore = autoChess.activeQuizProgressSnapshot?.targetScore ?? 12
        let roundGain = max(0, rightCount * AutoChessAnswerKind.quiz(stars: autoChess.quizStars).scoreValue)
        let willFinishBar = (isShield || isPostBattle) && willBreak && (curScore + roundGain >= targetScore)

        return VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: isRevive ? "heart.circle.fill" : (isShield ? "bolt.shield.fill" : (isPostBattle ? "gift.fill" : "person.3.fill")))
                    .font(.title2)
                    .foregroundStyle(isRevive ? .green : (isShield ? .purple : (isPostBattle ? .orange : GameTheme.primary)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(contextHeadline)
                        .font(.title3.bold())
                    Text((q?.type.title ?? "口头出题") + " · 答对 +\(AutoChessAnswerKind.quiz(stars: autoChess.quizStars).scoreValue) 分" + (AutoChessAnswerKind.quiz(stars: autoChess.quizStars).batteryGain > 0 ? " +1⚡" : ""))
                        .font(.caption)
                        .foregroundStyle(GameTheme.muted)
                }
                Spacer(minLength: 4)
                Button {
                    autoChess.toggleSelectAllQuizFocus(eligibleHeroes: heroes)
                } label: {
                    Label(useChoiceGrid ? "全选 (⇧A)" : "全选 (A)", systemImage: "person.3.sequence.fill")
                }
                .buttonStyle(GlassIconButtonStyle())

                Button {
                    autoChess.returnToQuizPicker()
                } label: {
                    Label("重选 (空格)", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(GlassIconButtonStyle())
            }

            dockProgressBarCard

            // Customizable Per-Question Countdown Timer Strip (Manual picks stay paused!)
            HStack(spacing: 6) {
                if autoChess.quizTimerEnabled, let tStart = autoChess.quizTimerStartedAt {
                    TimelineView(.periodic(from: tStart, by: 0.25)) { ctx in
                        let left = max(0, Int(ceil(Double(autoChess.quizQuestionDuration) - max(0, ctx.date.timeIntervalSince(tStart)))))
                        HStack(spacing: 4) {
                            Image(systemName: left == 0 ? "alarm.fill" : "timer")
                            Text(left == 0 ? "时间到" : "\(left)s")
                                .monospacedDigit()
                        }
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3.5)
                        .background(left <= 3 ? Color.red : (left <= 5 ? Color.orange : GameTheme.primary), in: Capsule())
                    }
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "hand.tap.fill")
                        Text("手动 · 不计时")
                    }
                    .font(.caption.bold())
                    .foregroundStyle(GameTheme.muted)
                    .padding(.horizontal, 8).padding(.vertical, 3.5)
                    .background(Color.white.opacity(0.65), in: Capsule())

                    Button("启动计时") {
                        autoChess.startQuizTimerManually()
                    }
                    .font(.caption2.bold())
                    .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))
                }
                Spacer(minLength: 2)
                ForEach([5, 10, 15, 20], id: \.self) { sec in
                    Button("\(sec)s") { autoChess.setQuizQuestionDuration(sec) }
                        .font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2.5)
                        .background(autoChess.quizQuestionDuration == sec ? GameTheme.primary : Color.white.opacity(0.65), in: Capsule())
                        .foregroundStyle(autoChess.quizQuestionDuration == sec ? .white : GameTheme.ink)
                        .buttonStyle(.plain)
                }
                Button { autoChess.setQuizQuestionDuration(autoChess.quizQuestionDuration - 1) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.plain)
                Button { autoChess.setQuizQuestionDuration(autoChess.quizQuestionDuration + 1) } label: { Image(systemName: "plus.circle") }
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.54)))

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // Teacher-only question + green right answer box
                    if let q {
                        QuizPreview(question: q)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.76)))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white, lineWidth: 1))
                    } else {
                        HStack {
                            Label("口头出题模式（TV 不弹卡片）", systemImage: "mic.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(GameTheme.primary)
                            Spacer()
                            Picker("星级", selection: $autoChess.quizStars) {
                                Text("★").tag(1)
                                Text("★★").tag(2)
                                Text("★★★").tag(3)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 132)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.72)))
                    }

                    // Quick batch row
                    HStack(spacing: 6) {
                        Text(useChoiceGrid ? "每人的选项（1–6 选人再按 A–D / 0）" : "每人的对错（1–6 选人再按 D 对 / C 错）")
                            .font(.caption.bold())
                            .foregroundStyle(GameTheme.muted)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        miniChip("全员对", tint: .green) {
                            autoChess.markAllQuizStudents(laneHeroes: heroes, correct: true)
                        }
                        miniChip("全员错", tint: .red) {
                            autoChess.markAllQuizStudents(laneHeroes: heroes, correct: false)
                        }
                        if answeredCount > 0 {
                            miniChip("清空", tint: GameTheme.muted) {
                                autoChess.clearQuizMarks()
                            }
                        }
                    }

                    // Per-student vertical seat-numbered rows (matches native ClassFlashcardGrid / ClassChoiceGrid!)
                    VStack(spacing: 7) {
                        ForEach(heroes) { hero in
                            studentGradeRow(
                                hero: hero,
                                seat: game.seatNumber(hero.id),
                                useChoiceGrid: useChoiceGrid,
                                options: options,
                                rightIdx: rightIdx,
                                letters: letters
                            )
                        }
                    }

                    if q != nil {
                        HStack(spacing: 8) {
                            Text("本题奖励星级：")
                                .font(.caption.bold())
                                .foregroundStyle(GameTheme.muted)
                            Picker("星级", selection: $autoChess.quizStars) {
                                Text("★ (+2分)").tag(1)
                                Text("★★ (+3分⚡)").tag(2)
                                Text("★★★ (+5分⚡)").tag(3)
                            }
                            .pickerStyle(.segmented)
                        }
                        .padding(.top, 2)
                    }

                    Text("快捷键：1–6 选人 · \(useChoiceGrid ? "A–F 选答案 · 0 不会 · ⇧A 全选" : "D 对 · C/0 错 · A 全选") · ⌫ 撤销 · 空格 重选 · Tab 小窗 · ⏎ 提交 · Esc 揭晓/取消")
                        .font(.caption2)
                        .foregroundStyle(GameTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .layoutPriority(1)

            // Bottom reveal & submit action row
            HStack(spacing: 8) {
                Button {
                    if autoChess.activeBankQuestion != nil && !autoChess.quizShowAnswer {
                        autoChess.quizShowAnswer = true
                    } else {
                        autoChess.cancelQuizSession()
                    }
                } label: {
                    Label(autoChess.activeBankQuestion != nil && !autoChess.quizShowAnswer ? "只揭晓 (Esc)" : "取消 (Esc)", systemImage: "eye")
                }
                .buttonStyle(GlassIconButtonStyle())

                Spacer(minLength: 4)

                let firstLabel = autoChess.quizFirstCorrectStudentID.map { " · 首答：\(autoChess.heroName($0))" } ?? (rightCount > 0 ? " · 共答" : "")
                Text(
                    answeredCount == 0
                        ? (useChoiceGrid ? "先记每人的答案" : "先记每人的对错")
                        : (isShield
                            ? "\(rightCount)/\(answeredCount) 对\(firstLabel) · \(willBreak ? "将碎盾爆发" : "将护盾反震")"
                            : "\(answeredCount) 人作答 · \(rightCount) 人答对\(firstLabel)")
                )
                .font(.caption.bold())
                .foregroundStyle(rightCount > 0 ? Color(red: 0.11, green: 0.56, blue: 0.27) : GameTheme.muted)
                .lineLimit(1)

                Button {
                    autoChess.submitActiveQuiz(eligibleHeroes: heroes, miniGameModel: game.miniGame)
                } label: {
                    let submitTitle: String = {
                        if isShield {
                            return willFinishBar ? "揭晓并碎盾 (⏎)" : (willBreak ? "揭晓推进 +\(roundGain) (⏎)" : "揭晓结算 (⏎)")
                        }
                        if isPostBattle {
                            if willFinishBar { return isRevive ? "揭晓并复活 (⏎)" : "揭晓领大奖 (⏎)" }
                            return "揭晓推进 +\(roundGain) (⏎)"
                        }
                        return context == .miniGame(kind: game.miniGame?.kind ?? .race) ? "揭晓并推进 (⏎)" : "揭晓并发奖 (⏎)"
                    }()
                    Label(submitTitle, systemImage: isRevive ? "heart.fill" : (isShield ? "bolt.fill" : "paperplane.fill"))
                }
                .buttonStyle(GlassIconButtonStyle(tint: willFinishBar ? .green : GameTheme.primary, prominent: true))
                .disabled(answeredCount == 0 && !autoChess.quizRevealing)
            }
        }
    }

    private func studentGradeRow(
        hero: AutoChessHero,
        seat: Int,
        useChoiceGrid: Bool,
        options: [String],
        rightIdx: Int,
        letters: [String]
    ) -> some View {
        let focused = autoChess.quizFocusedStudents.contains(hero.id)
        let isRight = autoChess.quizSelectedCorrect.contains(hero.id)
        let isWrong = autoChess.quizSelectedWrong.contains(hero.id)
        let picked = autoChess.quizChoices[hero.id]
        let arenaTag: (String, Color)? = {
            guard case .miniGame(.arena) = context, let arena = game.miniGame?.arena else { return nil }
            if hero.id == arena.champion { return ("擂主", .orange) }
            if hero.id == arena.challenger { return ("挑战", .purple) }
            return nil
        }()

        return HStack(spacing: 8) {
            Button {
                autoChess.toggleQuizFocus(hero.id)
            } label: {
                HStack(spacing: 6) {
                    Text("\(seat)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(focused ? Color.white.opacity(0.28) : GameTheme.primary))
                    Text(hero.name)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if let speed = autoChess.quizResponseKind(for: hero.id) {
                        Text(speed.title)
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(speed == .first ? .white : (focused ? .white : Color(red: 0.08, green: 0.42, blue: 0.52)))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(speed == .first ? Color.orange : (focused ? Color.white.opacity(0.24) : Color(red: 0.08, green: 0.42, blue: 0.52).opacity(0.14))))
                    }
                    if let tag = arenaTag {
                        Text(tag.0)
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(tag.1))
                    }
                    Spacer(minLength: 2)
                }
                .frame(minWidth: 118, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 7)
                .foregroundStyle(focused ? Color.white : GameTheme.ink)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(focused ? GameTheme.primary : Color.white.opacity(0.68)))
            }
            .buttonStyle(.plain)

            if useChoiceGrid {
                HStack(spacing: 5) {
                    ForEach(0..<min(6, options.count), id: \.self) { optIdx in
                        let on = picked == optIdx
                        let isAns = optIdx == rightIdx
                        let bg: Color = on ? (isAns ? .green : .red) : (isAns ? Color.green.opacity(0.12) : Color.white.opacity(0.76))
                        Button {
                            autoChess.setStudentChoice(hero.id, optionIndex: optIdx)
                        } label: {
                            Text(optIdx < letters.count ? letters[optIdx] : "\(optIdx + 1)")
                                .font(.callout.bold())
                                .frame(width: 34, height: 34)
                                .foregroundStyle(on ? .white : (isAns ? Color(red: 0.11, green: 0.56, blue: 0.27) : GameTheme.ink))
                                .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(isAns && !on ? Color.green.opacity(0.45) : .clear, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        autoChess.setStudentChoice(hero.id, optionIndex: -1)
                    } label: {
                        Text("不会")
                            .font(.caption.bold())
                            .padding(.horizontal, 8).frame(height: 34)
                            .foregroundStyle(picked == -1 ? .white : GameTheme.muted)
                            .background(picked == -1 ? Color.gray : Color.white.opacity(0.60), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Spacer(minLength: 4)
                Button {
                    autoChess.toggleQuizStudent(hero.id, correct: true)
                } label: {
                    Label("对", systemImage: "checkmark.circle.fill")
                        .font(.callout.bold())
                        .frame(minWidth: 74, minHeight: 34)
                        .foregroundStyle(isRight ? .white : .green)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isRight ? Color.green : Color.green.opacity(0.14)))
                }
                .buttonStyle(.plain)
                Button {
                    autoChess.toggleQuizStudent(hero.id, correct: false)
                } label: {
                    Label("错", systemImage: "xmark.circle.fill")
                        .font(.callout.bold())
                        .frame(minWidth: 74, minHeight: 34)
                        .foregroundStyle(isWrong ? .white : .red)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isWrong ? Color.red : Color.red.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.38)))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isRight ? Color.green.opacity(0.65) : (isWrong ? Color.red.opacity(0.55) : Color.white.opacity(0.6)), lineWidth: (isRight || isWrong) ? 1.4 : 0.8)
        )
    }

    private func miniChip(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(tint)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(tint.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Slim live linkage ribbon overlaid above `MiniGameStage` while running any mini-game inside Auto-Chess mode
/// so students and teacher see every reward flowing straight into the Auto-Chess prep queue in real time.
// MARK: - Shared Storybook UI Design System & Baked 3D Widgets

enum StorybookUI {
    static let woodTop = Color(red: 0.17, green: 0.13, blue: 0.11)
    static let woodBottom = Color(red: 0.10, green: 0.08, blue: 0.09)
    static let woodSurface = LinearGradient(
        colors: [woodTop.opacity(0.93), woodBottom.opacity(0.94)],
        startPoint: .top, endPoint: .bottom
    )
    static let bronzeRim = Color(red: 0.85, green: 0.68, blue: 0.34)
    static let bronzeSoft = Color(red: 0.74, green: 0.58, blue: 0.30).opacity(0.55)
    static let innerHighlight = Color(red: 1.0, green: 0.94, blue: 0.78).opacity(0.22)

    static let parchmentTop = Color(red: 0.99, green: 0.96, blue: 0.90)
    static let parchmentBottom = Color(red: 0.94, green: 0.89, blue: 0.80)
    static let parchmentSurface = LinearGradient(
        colors: [parchmentTop, parchmentBottom],
        startPoint: .top, endPoint: .bottom
    )
    static let parchmentWell = Color(red: 1.0, green: 0.985, blue: 0.945)
    static let parchmentRim = Color(red: 0.72, green: 0.56, blue: 0.32)
    static let ink = Color(red: 0.17, green: 0.13, blue: 0.10)
    static let mutedInk = Color(red: 0.44, green: 0.36, blue: 0.28)
    static let emerald = Color(red: 0.12, green: 0.56, blue: 0.30)
    static let auroraCyan = Color(red: 0.44, green: 0.90, blue: 1.0)

    /// Strips leading raw emoji glyphs so banners render cleanly alongside SF Symbols / baked 3D icons.
    static func stripLeadingEmoji(_ text: String) -> String {
        var out = text.trimmingCharacters(in: .whitespaces)
        while let first = out.first,
              first.unicodeScalars.contains(where: { !$0.isASCII && ($0.properties.isEmojiPresentation || $0.properties.isEmoji) }) {
            out = String(out.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        return out
    }
}

struct StorybookVoxelGlyph: View {
    let kind: VoxelSpriteBaker.VoxelUIIconKind
    var size: CGFloat = 18
    var fallbackSymbol: String = "star.fill"
    var fallbackColor: Color = MiniGamePalette.goldBright

    var body: some View {
        if let img = VoxelSpriteBaker.shared.uiIconImage(kind: kind) {
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallbackSymbol)
                .font(.system(size: size * 0.78, weight: .bold))
                .foregroundStyle(fallbackColor)
                .frame(width: size, height: size)
        }
    }
}

struct StorybookTeamCrest: View {
    let teamIndex: Int
    var size: CGFloat = 18

    var body: some View {
        let tint = AutoChessTeamTheme.color(for: teamIndex)
        ZStack {
            Image(systemName: "shield.fill")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(StorybookUI.bronzeRim)
                .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
            Image(systemName: "shield.fill")
                .font(.system(size: size * 0.80, weight: .bold))
                .foregroundStyle(tint)
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: size * 0.78, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.24))
        }
        .frame(width: size, height: size)
    }
}

struct StorybookHeroAvatar: View {
    let style: VoxelHeroStyle
    let teamColor: Color
    var size: CGFloat = 42

    var body: some View {
        let corner = size * 0.28
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [teamColor.opacity(0.45), StorybookUI.woodBottom],
                        center: .center, startRadius: 2, endRadius: size * 0.72
                    )
                )
            if let img = VoxelSpriteBaker.shared.heroPortraitImage(style: style) {
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .scaleEffect(1.12)
                    .offset(y: size * 0.06)
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(StorybookUI.parchmentTop)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(teamColor.opacity(0.90), lineWidth: 1.6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: max(2, corner - 1.2), style: .continuous)
                .inset(by: 1.2)
                .stroke(StorybookUI.bronzeRim.opacity(0.55), lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(0.38), radius: 3, y: 1.5)
    }
}

// MARK: - 3D Rotating Loot Showcase & Exact Slot-Landing Overlay

// MARK: - Booster-Pack Rip -> Collectible TCG Card Showcase & Slot-Flight Overlay

private enum AutoChessCardRarity: Int, CaseIterable {
    case n = 1, r = 2, sr = 3, ssr = 4, ur = 5

    static func from(equipmentRank rank: Int) -> AutoChessCardRarity {
        switch rank {
        case ...1: return .n
        case 2: return .r
        case 3: return .sr
        case 4: return .ssr
        default: return .ur
        }
    }

    static func from(minionStar star: Int, isMerge: Bool) -> AutoChessCardRarity {
        if star >= 3 && isMerge { return .ur }
        if star >= 3 { return .ssr }
        if star == 2 { return .sr }
        return .r
    }

    var code: String {
        switch self {
        case .n: return "N"
        case .r: return "R"
        case .sr: return "SR"
        case .ssr: return "SSR"
        case .ur: return "UR"
        }
    }

    var primaryColor: Color {
        switch self {
        case .n: return Color(red: 0.72, green: 0.75, blue: 0.79)
        case .r: return Color(red: 0.28, green: 0.64, blue: 0.98)
        case .sr: return Color(red: 0.68, green: 0.36, blue: 0.96)
        case .ssr: return Color(red: 0.98, green: 0.72, blue: 0.18)
        case .ur: return Color(red: 0.28, green: 0.92, blue: 0.96)
        }
    }

    var secondaryColor: Color {
        switch self {
        case .n: return Color(red: 0.44, green: 0.48, blue: 0.54)
        case .r: return Color(red: 0.12, green: 0.32, blue: 0.72)
        case .sr: return Color(red: 0.34, green: 0.14, blue: 0.62)
        case .ssr: return Color(red: 0.78, green: 0.24, blue: 0.30)
        case .ur: return Color(red: 0.98, green: 0.48, blue: 0.78)
        }
    }

    var foilGradient: LinearGradient {
        if self == .ur {
            return LinearGradient(
                colors: [Color(red: 0.34, green: 0.96, blue: 1.0), Color(red: 1.0, green: 0.84, blue: 0.32), Color(red: 0.98, green: 0.46, blue: 0.82), Color(red: 0.42, green: 0.88, blue: 1.0)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
        return LinearGradient(colors: [primaryColor, Color.white.opacity(0.88), primaryColor, secondaryColor], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var packGradient: LinearGradient {
        switch self {
        case .n:
            return LinearGradient(colors: [Color(red: 0.48, green: 0.50, blue: 0.55), Color(red: 0.32, green: 0.34, blue: 0.39), Color(red: 0.44, green: 0.46, blue: 0.51)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .r:
            return LinearGradient(colors: [Color(red: 0.16, green: 0.42, blue: 0.76), Color(red: 0.10, green: 0.22, blue: 0.52), Color(red: 0.20, green: 0.52, blue: 0.84)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .sr:
            return LinearGradient(colors: [Color(red: 0.46, green: 0.20, blue: 0.68), Color(red: 0.24, green: 0.10, blue: 0.42), Color(red: 0.56, green: 0.26, blue: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .ssr, .ur:
            return LinearGradient(colors: [Color(red: 0.70, green: 0.20, blue: 0.34), Color(red: 0.44, green: 0.10, blue: 0.22), Color(red: 0.66, green: 0.24, blue: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    var isPrismatic: Bool { rawValue >= 5 }
}

private struct AutoChessCardStatMetric: Identifiable {
    let id = UUID()
    let symbol: String?
    let value: String
    let tint: Color
}

private struct AutoChessBoosterPackShape: Shape {
    var teethCount: Int = 18
    var crimpDepth: CGFloat = 5.5

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step = rect.width / CGFloat(max(1, teethCount))
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + crimpDepth))
        for i in 0..<teethCount {
            let xMid = rect.minX + (CGFloat(i) + 0.5) * step
            let xEnd = rect.minX + CGFloat(i + 1) * step
            p.addLine(to: CGPoint(x: xMid, y: rect.minY))
            p.addLine(to: CGPoint(x: xEnd, y: rect.minY + crimpDepth))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - crimpDepth))
        for i in stride(from: teethCount - 1, through: 0, by: -1) {
            let xMid = rect.minX + (CGFloat(i) + 0.5) * step
            let xStart = rect.minX + CGFloat(i) * step
            p.addLine(to: CGPoint(x: xMid, y: rect.maxY))
            p.addLine(to: CGPoint(x: xStart, y: rect.maxY - crimpDepth))
        }
        p.closeSubpath()
        return p
    }
}

private struct AutoChessBoosterPackView: View {
    enum PackLayer {
        case backInterior
        case frontSleeveAndRip
    }

    let rarity: AutoChessCardRarity
    let emblemSymbol: String
    let label: String
    let age: TimeInterval
    let layer: PackLayer

    static let ripStart: TimeInterval = 0.72
    static let ripEnd: TimeInterval = 1.28
    static let packDropStart: TimeInterval = 1.56
    static let packGone: TimeInterval = 2.18
    static let width: CGFloat = 166
    static let height: CGFloat = 238
    static let mouthDepth: CGFloat = 26

    var body: some View {
        let ripT: CGFloat = age <= Self.ripStart ? 0 : CGFloat(min(1.0, (age - Self.ripStart) / (Self.ripEnd - Self.ripStart)))
        let ripEase = ripT * ripT * (3.0 - 2.0 * ripT)
        let dropT: CGFloat = age <= Self.packDropStart ? 0 : CGFloat(min(1.0, (age - Self.packDropStart) / (Self.packGone - Self.packDropStart)))
        let dropEase = dropT * dropT * (3.0 - 2.0 * dropT)
        let w = Self.width
        let h = Self.height
        let sealColor: Color = rarity.rawValue >= 4 ? MiniGamePalette.goldBright : rarity.primaryColor
        let packDropY = dropEase * 122
        let packDropRot = Double(dropEase) * 9.0
        let packDropScale: CGFloat = 1.0 - dropEase * 0.06
        let packOpacity = Double(max(0, 1.0 - max(0, dropEase - 0.12) / 0.88))

        ZStack {
            if layer == .backInterior {
                // Luminous golden/rarity light fan radiating upward from the torn pouch mouth!
                if age >= Self.ripStart - 0.04 {
                    let auraIn = min(1.0, (age - (Self.ripStart - 0.04)) / 0.24)
                    let auraOut = max(0.0, 1.0 - Double(max(0, dropEase - 0.05)) * 1.15)
                    Ellipse()
                        .fill(RadialGradient(
                            colors: [Color.white.opacity(0.95), rarity.primaryColor.opacity(0.75), .clear],
                            center: .center, startRadius: 8, endRadius: 122
                        ))
                        .frame(width: 244, height: 196)
                        .offset(y: -48 + packDropY * 0.35)
                        .scaleEffect(0.78 + ripEase * 0.36)
                        .opacity(Double(auraIn) * auraOut)
                }

                // Dark metallic inner wall of the open foil pouch (sits BEHIND the rising card!)
                AutoChessBoosterPackShape(teethCount: 18, crimpDepth: 5.5)
                    .fill(LinearGradient(
                        colors: [Color(red: 0.09, green: 0.07, blue: 0.10), rarity.secondaryColor.opacity(0.55), Color(red: 0.07, green: 0.06, blue: 0.09)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .frame(width: w, height: h)
                    .mask(Rectangle().padding(.top, ripT > 0 ? Self.mouthDepth : 0))
                    .overlay {
                        if ripT > 0.05 {
                            Capsule()
                                .fill(LinearGradient(
                                    colors: [.clear, Color.white.opacity(0.85), rarity.primaryColor, Color.white.opacity(0.85), .clear],
                                    startPoint: .leading, endPoint: .trailing
                                ))
                                .frame(width: w - 12, height: 4.5)
                                .offset(y: -(h * 0.5 - Self.mouthDepth - 1))
                        }
                    }
                    .offset(y: packDropY)
                    .rotationEffect(.degrees(packDropRot))
                    .scaleEffect(packDropScale)
                    .opacity(packOpacity)
            } else {
                // Front metallic foil sleeve (sits IN FRONT of the card so the card visibly slides UP out of it!)
                ZStack {
                    AutoChessBoosterPackShape(teethCount: 18, crimpDepth: 5.5)
                        .fill(rarity.packGradient)
                    Canvas { ctx, size in
                        let step: CGFloat = 18
                        var y: CGFloat = 26
                        while y < size.height - 24 {
                            var x: CGFloat = 14
                            while x < size.width - 12 {
                                var cross = Path()
                                cross.move(to: CGPoint(x: x - 3.2, y: y))
                                cross.addLine(to: CGPoint(x: x + 3.2, y: y))
                                cross.move(to: CGPoint(x: x, y: y - 3.2))
                                cross.addLine(to: CGPoint(x: x, y: y + 3.2))
                                ctx.stroke(cross, with: .color(Color.white.opacity(0.16)), lineWidth: 1.0)
                                x += step
                            }
                            y += step
                        }
                        var ridgeX: CGFloat = 6
                        while ridgeX < size.width - 4 {
                            var topLine = Path()
                            topLine.move(to: CGPoint(x: ridgeX, y: 2))
                            topLine.addLine(to: CGPoint(x: ridgeX, y: 20))
                            ctx.stroke(topLine, with: .color(Color.white.opacity(0.22)), lineWidth: 1.4)
                            var botLine = Path()
                            botLine.move(to: CGPoint(x: ridgeX, y: size.height - 20))
                            botLine.addLine(to: CGPoint(x: ridgeX, y: size.height - 2))
                            ctx.stroke(botLine, with: .color(Color.white.opacity(0.20)), lineWidth: 1.4)
                            ridgeX += 9.2
                        }
                    }
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: Color.white.opacity(0.30), location: 0.45),
                            .init(color: Color.white.opacity(0.08), location: 0.56),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    .offset(x: CGFloat((age * 105).truncatingRemainder(dividingBy: 200)) - 100)
                    .mask(AutoChessBoosterPackShape(teethCount: 18, crimpDepth: 5.5))

                    Text("1张")
                        .font(.system(size: 10.5, weight: .black, design: .rounded))
                        .foregroundStyle(StorybookUI.ink)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.white.opacity(0.90), in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 26)
                        .padding(.trailing, 12)

                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(RadialGradient(colors: [Color.white.opacity(0.28), sealColor.opacity(0.25), .black.opacity(0.25)], center: .center, startRadius: 6, endRadius: 42))
                                .frame(width: 80, height: 80)
                            Circle().stroke(sealColor, lineWidth: 3.2).frame(width: 68, height: 68)
                            Circle().stroke(sealColor.opacity(0.75), lineWidth: 1.8).frame(width: 54, height: 54)
                            Image(systemName: emblemSymbol)
                                .font(.system(size: 28, weight: .black))
                                .foregroundStyle(.white)
                                .shadow(color: sealColor, radius: 8)
                        }
                        Text(label)
                            .font(.system(size: 13.5, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        HStack(spacing: 3.5) {
                            ForEach(AutoChessCardRarity.allCases, id: \.rawValue) { tier in
                                let active = tier == rarity
                                Text(tier.code)
                                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                                    .foregroundStyle(active ? .black : .white.opacity(0.78))
                                    .padding(.horizontal, active ? 5 : 3.5)
                                    .padding(.vertical, 2)
                                    .background(active ? tier.primaryColor : Color.black.opacity(0.38), in: RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(tier.primaryColor.opacity(active ? 1.0 : 0.4), lineWidth: active ? 1.2 : 0.6))
                            }
                        }
                    }
                    .padding(.top, 14)

                    // Crisp metallic torn front lip highlight where the card glides past
                    if ripT > 0.05 {
                        Rectangle()
                            .fill(LinearGradient(colors: [Color.white.opacity(0.88), rarity.primaryColor.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom))
                            .frame(width: w, height: 4)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .padding(.top, Self.mouthDepth)
                    }
                }
                .frame(width: w, height: h)
                .shadow(color: .black.opacity(0.48), radius: 14, y: 8)
                .mask(Rectangle().padding(.top, ripT > 0 ? Self.mouthDepth : 0))
                .offset(y: packDropY)
                .rotationEffect(.degrees(packDropRot))
                .scaleEffect(packDropScale)
                .opacity(packOpacity)

                // Top crimped foil strip curling up-right as the seam rips!
                if age < Self.ripEnd + 0.14 {
                    ZStack {
                        AutoChessBoosterPackShape(teethCount: 18, crimpDepth: 5.5)
                            .fill(rarity.packGradient)
                            .frame(width: w, height: h)
                    }
                    .frame(width: w, height: 28, alignment: .top)
                    .clipped()
                    .offset(x: ripEase * 52, y: -(h * 0.5 - 14) - ripEase * 68)
                    .rotationEffect(.degrees(Double(ripEase) * 26.0))
                    .opacity(Double(max(0, 1.0 - max(0, ripEase - 0.28) * 1.45)))
                }

                // Bright white-gold horizontal tear flash line slicing across the opening!
                if age >= Self.ripStart && age <= Self.ripEnd + 0.08 {
                    Capsule()
                        .fill(LinearGradient(colors: [.clear, .white, MiniGamePalette.goldBright, .white, .clear], startPoint: .leading, endPoint: .trailing))
                        .frame(width: w * (0.92 + ripEase * 0.58), height: 6 + (1.0 - ripEase) * 11)
                        .offset(y: -(h * 0.5 - Self.mouthDepth))
                        .shadow(color: MiniGamePalette.goldBright, radius: 12)
                        .opacity(Double(max(0, 1.0 - ripEase * 0.85)))
                }
            }
        }
        .frame(width: w, height: h)
    }
}

private struct AutoChessLootCardView: View {
    let item: AutoChessLootFlyItem
    let rarity: AutoChessCardRarity
    let catalog: GameCatalog
    let metrics: [AutoChessCardStatMetric]
    let age: TimeInterval

    var body: some View {
        let w: CGFloat = 178
        let h: CGFloat = 248
        let shortTitle: String = {
            switch item.kind {
            case .equipment(_, _, let name, _, _): return name
            case .minion(_, _, _, let name, _): return name
            case .compactBadge(_, let label, _): return label
            }
        }()
        let sweepOffset = CGFloat((age * 95).truncatingRemainder(dividingBy: 380)) - 190

        ZStack {
            // Soft outer rarity glow
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(rarity.primaryColor.opacity(0.32))
                .frame(width: w + 16, height: h + 16)
                .blur(radius: 10)

            // Main collectible card frame
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.16, green: 0.12, blue: 0.14), rarity.secondaryColor.opacity(0.68), Color(red: 0.12, green: 0.10, blue: 0.12)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )

                VStack(spacing: 7) {
                    // Top bar: bold rarity code + team crest + student name
                    HStack(spacing: 6) {
                        Text(rarity.code)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(rarity == .r || rarity == .sr ? .white : StorybookUI.ink)
                            .padding(.horizontal, 8).padding(.vertical, 2.5)
                            .background(rarity.foilGradient, in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.72), lineWidth: 0.9))
                        Spacer(minLength: 2)
                        StorybookTeamCrest(teamIndex: item.teamIndex, size: 13)
                        Text(item.heroName)
                            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(StorybookUI.parchmentTop)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 11)
                    .padding(.top, 10)

                    // Art window
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                RadialGradient(
                                    colors: [rarity.primaryColor.opacity(0.45), Color.black.opacity(0.42)],
                                    center: .center, startRadius: 8, endRadius: 86
                                )
                            )
                        switch item.kind {
                        case .equipment(let itemID, _, _, let forge, _):
                            let def = try? catalog.item(itemID)
                            Image(uiImage: MeadowItemIcon.image(itemID, item: def))
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .frame(width: 108, height: 108)
                                .shadow(color: rarity.primaryColor.opacity(0.75), radius: 10)
                            if forge > 0 {
                                Text("+\(forge)")
                                    .font(.system(size: 11, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.orange, in: Capsule())
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                    .padding(6)
                            }
                        case .minion(let species, let star, _, _, let isMerge):
                            if let img = VoxelSpriteBaker.shared.monsterImage(species: species, isBoss: false, pose: .ready, mirrored: false) {
                                Image(uiImage: img)
                                    .resizable()
                                    .interpolation(.high)
                                    .scaledToFit()
                                    .frame(width: 112, height: 112)
                                    .shadow(color: rarity.primaryColor.opacity(0.75), radius: 10)
                            }
                            HStack(spacing: 3) {
                                if isMerge {
                                    Text("合").font(.system(size: 9.5, weight: .black)).padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(Color.orange, in: Capsule()).foregroundStyle(.white)
                                }
                                Text(String(repeating: "★", count: min(3, max(1, star))))
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(MiniGamePalette.goldBright)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.black.opacity(0.55), in: Capsule())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(6)
                        case .compactBadge(let sym, _, _):
                            Image(systemName: sym).font(.system(size: 48, weight: .black)).foregroundStyle(rarity.primaryColor)
                        }
                    }
                    .frame(width: 150, height: 126)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(rarity.foilGradient, lineWidth: 1.4))

                    // Bold short name
                    Text(shortTitle)
                        .font(.system(size: 15.5, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 10)

                    // Core stat metrics chips
                    HStack(spacing: 5) {
                        ForEach(metrics.prefix(3)) { m in
                            HStack(spacing: 2.5) {
                                if let sym = m.symbol {
                                    Image(systemName: sym)
                                        .font(.system(size: 10.5, weight: .black))
                                        .foregroundStyle(m.tint)
                                }
                                Text(m.value)
                                    .font(.system(size: m.symbol == nil ? 12.5 : 12, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 7).padding(.vertical, 3.5)
                            .background(Color.black.opacity(0.48), in: Capsule())
                            .overlay(Capsule().stroke(m.tint.opacity(0.75), lineWidth: 0.9))
                        }
                    }
                    .padding(.bottom, 11)
                }

                // Moving diagonal holographic foil sweep across the card face!
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: (rarity.isPrismatic ? Color.cyan : Color.white).opacity(rarity.rawValue >= 4 ? 0.30 : 0.20), location: 0.48),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .offset(x: sweepOffset)
                .blendMode(.screen)
                .allowsHitTesting(false)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .frame(width: w, height: h)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(rarity.foilGradient, lineWidth: 3.0))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).inset(by: 4.5).stroke(Color.white.opacity(0.32), lineWidth: 0.9))
            .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
        }
    }
}

private struct AutoChessLootFlyOverlay: View {
    let items: [AutoChessLootFlyItem]
    let engine: AutoChessEngine
    let catalog: GameCatalog
    let slotFrames: [AutoChessSlotAnchorKey: CGRect]

    private func fallbackSlotPoint(for item: AutoChessLootFlyItem) -> CGPoint {
        let count = max(1, engine.state.heroes.count)
        let idx = engine.state.heroes.firstIndex(where: { $0.id == item.studentID }) ?? 0
        let stripW: CGFloat = 1232
        let cardW = stripW / CGFloat(count)
        let baseX = 24 + (CGFloat(idx) + 0.5) * cardW
        switch item.kind {
        case .equipment(_, let slot, _, _, _):
            let sOff: CGFloat = slot == .weapon ? -44 : (slot == .armor ? -18 : 8)
            return CGPoint(x: baseX + sOff, y: 682)
        case .minion(_, _, let slotIdx, _, _):
            let mOff: CGFloat = 34 + CGFloat(min(2, max(0, slotIdx))) * 26
            return CGPoint(x: min(1240, baseX + mOff), y: 682)
        case .compactBadge:
            return CGPoint(x: baseX, y: 656)
        }
    }

    private func targetPoint(for item: AutoChessLootFlyItem) -> CGPoint {
        if let rect = slotFrames[item.anchorKey], rect.width > 4, rect.height > 4 {
            return CGPoint(x: rect.midX, y: rect.midY)
        }
        if let card = slotFrames[.heroCard(item.studentID)], card.width > 4, card.height > 4 {
            return CGPoint(x: card.midX, y: card.midY)
        }
        return fallbackSlotPoint(for: item)
    }

    private func cardRarity(for item: AutoChessLootFlyItem) -> AutoChessCardRarity {
        switch item.kind {
        case .equipment(_, _, _, _, let rank):
            return AutoChessCardRarity.from(equipmentRank: rank)
        case .minion(_, let star, _, _, let isMerge):
            return AutoChessCardRarity.from(minionStar: star, isMerge: isMerge)
        case .compactBadge:
            return .r
        }
    }

    private func cardMetrics(for item: AutoChessLootFlyItem, rarity: AutoChessCardRarity) -> [AutoChessCardStatMetric] {
        var out: [AutoChessCardStatMetric] = []
        switch item.kind {
        case .equipment(let itemID, _, _, let forge, let rank):
            if let def = try? catalog.item(itemID) {
                let diceAvg = (def.attack?.dice.count ?? 0) * max(0, (def.attack?.dice.sides ?? 0) / 2)
                let atk = def.attributes.damage + (def.attack?.dice.flat ?? 0) + diceAvg + forge * 2
                let hp = def.attributes.maximumHealth + forge * 12
                let shd = def.shield
                let ap = def.attributes.baseAP
                let rng = max(def.range, def.attributes.range)
                if atk > 0 { out.append(AutoChessCardStatMetric(symbol: "flame.fill", value: "+\(atk)", tint: Color(red: 1.0, green: 0.48, blue: 0.28))) }
                if hp > 0 { out.append(AutoChessCardStatMetric(symbol: "heart.fill", value: "+\(hp)", tint: Color(red: 0.36, green: 0.92, blue: 0.56))) }
                if shd > 0 { out.append(AutoChessCardStatMetric(symbol: "shield.fill", value: "+\(shd)", tint: StorybookUI.auroraCyan)) }
                if ap > 0 && out.count < 3 { out.append(AutoChessCardStatMetric(symbol: "bolt.fill", value: "+\(ap)", tint: MiniGamePalette.goldBright)) }
                if rng > 0 && out.count < 3 { out.append(AutoChessCardStatMetric(symbol: "scope", value: "\(rng)", tint: Color(red: 0.48, green: 0.80, blue: 1.0))) }
                if forge > 0 && out.count < 3 { out.append(AutoChessCardStatMetric(symbol: "hammer.fill", value: "+\(forge)", tint: .orange)) }
            }
            if out.isEmpty {
                out.append(AutoChessCardStatMetric(symbol: "sparkles", value: "T\(rank)", tint: rarity.primaryColor))
            }
        case .minion(let species, let star, _, _, _):
            let mon = catalog.monsters.first { $0.id == species }
            let starMult = star >= 3 ? 3.2 : (star == 2 ? 1.85 : 1.0)
            let baseAtk = max(5, (mon?.attributes.damage ?? 8) + (mon?.attack.dice.flat ?? 0))
            let baseHP = max(24, mon?.attributes.maximumHealth ?? 36)
            let atk = max(4, Int(round(Double(baseAtk) * starMult)))
            let hp = max(24, Int(round(Double(baseHP) * starMult)))
            let fac = AutoChessEngine.faction(forMinion: species)
            out.append(AutoChessCardStatMetric(symbol: "flame.fill", value: "\(atk)", tint: Color(red: 1.0, green: 0.48, blue: 0.28)))
            out.append(AutoChessCardStatMetric(symbol: "heart.fill", value: "\(hp)", tint: Color(red: 0.36, green: 0.92, blue: 0.56)))
            out.append(AutoChessCardStatMetric(symbol: nil, value: fac.icon, tint: MiniGamePalette.goldBright))
        case .compactBadge(let sym, let label, _):
            out.append(AutoChessCardStatMetric(symbol: sym, value: label, tint: rarity.primaryColor))
        }
        return Array(out.prefix(3))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
            let now = ctx.date
            let showcaseItems = items.filter(\.isShowcase)
            ZStack {
                ForEach(items) { item in
                    let age = now.timeIntervalSince(item.createdAt) - item.delay
                    if age >= 0 && age <= item.duration {
                        if item.isShowcase {
                            let sIdx = showcaseItems.firstIndex(where: { $0.id == item.id }) ?? 0
                            let sTotal = max(1, showcaseItems.count)
                            let spreadX = (CGFloat(sIdx) - CGFloat(sTotal - 1) * 0.5) * 238
                            showcaseView(item: item, age: age, startPos: CGPoint(x: 640 + spreadX, y: 315), dest: targetPoint(for: item))
                        } else {
                            compactBadgeView(item: item, age: age, dest: targetPoint(for: item))
                        }
                    }
                }
            }
            .frame(width: 1280, height: 720)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func showcaseView(item: AutoChessLootFlyItem, age: TimeInterval, startPos: CGPoint, dest: CGPoint) -> some View {
        let dur = item.duration
        let packEntryEnd: TimeInterval = 0.42
        let drawStart: TimeInterval = 1.18
        let drawClear: TimeInterval = 1.82
        let settleEnd: TimeInterval = 2.16
        let flyStart: TimeInterval = 3.50
        let packGone = AutoChessBoosterPackView.packGone

        let rarity = cardRarity(for: item)
        let metrics = cardMetrics(for: item, rarity: rarity)
        let flyT: CGFloat = age <= flyStart ? 0 : CGFloat(min(1.0, (age - flyStart) / max(0.1, dur - flyStart)))
        let easeFly = flyT * flyT * (3.0 - 2.0 * flyT)

        let packPos: CGPoint = {
            if age < packEntryEnd, let origin = item.originPoint {
                let p = CGFloat(min(1.0, max(0.0, age / packEntryEnd)))
                let e = 1.0 - pow(1.0 - p, 3)
                return CGPoint(x: origin.x + (startPos.x - origin.x) * e, y: origin.y + (startPos.y - origin.y) * e)
            }
            return startPos
        }()
        let packScale: CGFloat = age < packEntryEnd ? (0.50 + 0.50 * CGFloat(min(1.0, max(0.0, age / packEntryEnd)))) : 1.0
        let packEmblem: String = {
            if case .minion = item.kind { return "pawprint.fill" }
            return "shield.lefthalf.filled"
        }()
        let packLabel: String = {
            if case .minion = item.kind { return "跟班卡包" }
            return "秘宝卡包"
        }()

        // Phase timings for the physical "card sliding up out of torn foil pouch" pull!
        let drawT: CGFloat = age <= drawStart ? 0 : CGFloat(min(1.0, (age - drawStart) / (drawClear - drawStart)))
        let drawEase = drawT * drawT * (3.0 - 2.0 * drawT)
        let settleT: CGFloat = age <= drawClear ? 0 : CGFloat(min(1.0, (age - drawClear) / (settleEnd - drawClear)))
        let settleEase = settleT * settleT * (3.0 - 2.0 * settleT)

        let cardOffsetY: CGFloat = {
            if age < drawClear { return 32.0 - 106.0 * drawEase } // +32 (tucked inside) -> -74 (pulled free!)
            if age < settleEnd { return -74.0 * (1.0 - settleEase) } // glides smoothly back to spotlight center
            return 0
        }()
        let cardScale: CGFloat = {
            if age < drawStart { return 0.84 }
            if age < drawClear { return 0.84 } // fits realistically inside 166pt-wide foil sleeve while sliding up!
            if age < settleEnd { return 0.84 + 0.22 * settleEase } // expands majestically to 1.06
            if age <= flyStart { return 1.06 }
            return 1.06 * (1.0 - easeFly) + 0.24 * easeFly
        }()
        let cardTurnDeg: Double = {
            if age < drawClear { return 0 }
            if age < settleEnd { return -14.0 * Double(1.0 - settleT) }
            return sin((age - settleEnd) * 1.9) * 8.5
        }()

        let ctrl = CGPoint(x: (startPos.x + dest.x) * 0.5, y: min(startPos.y, dest.y) - 105)
        let omt = 1.0 - easeFly
        let cardX = omt * omt * startPos.x + 2 * omt * easeFly * ctrl.x + easeFly * easeFly * dest.x
        let cardY = omt * omt * (startPos.y + cardOffsetY) + 2 * omt * easeFly * ctrl.y + easeFly * easeFly * dest.y
        // Clip card's very bottom edge while still deeply tucked so nothing pokes below the crimped pack seam.
        let bottomClipActive = age >= drawStart && drawT < 0.55

        ZStack {
            // Layer 1: Dark interior wall + upward light fan BEHIND the rising card
            if age < packGone {
                AutoChessBoosterPackView(rarity: rarity, emblemSymbol: packEmblem, label: packLabel, age: age, layer: .backInterior)
                    .scaleEffect(packScale)
                    .position(x: packPos.x, y: packPos.y)
            }
            // Layer 2: Card physically sliding UP out of the foil opening!
            if age >= drawStart {
                AutoChessLootCardView(item: item, rarity: rarity, catalog: catalog, metrics: metrics, age: age)
                    .rotation3DEffect(.degrees(cardTurnDeg), axis: (x: 0.08, y: 1.0, z: 0.0), perspective: 0.55)
                    .scaleEffect(cardScale)
                    .position(x: cardX, y: cardY)
                    .mask {
                        if bottomClipActive {
                            Rectangle()
                                .frame(width: 1280, height: max(0, startPos.y + AutoChessBoosterPackView.height * 0.5 - 6))
                                .frame(maxHeight: .infinity, alignment: .top)
                        } else {
                            Rectangle()
                        }
                    }
                    .opacity(flyT >= 0.94 ? Double(max(0, 1.0 - (flyT - 0.94) / 0.06)) : 1.0)
            }
            // Layer 3: Front metallic sleeve + ripping top strip + tear flash IN FRONT of the rising card!
            if age < packGone {
                AutoChessBoosterPackView(rarity: rarity, emblemSymbol: packEmblem, label: packLabel, age: age, layer: .frontSleeveAndRip)
                    .scaleEffect(packScale)
                    .position(x: packPos.x, y: packPos.y)
            }
        }
    }

    @ViewBuilder
    private func compactBadgeView(item: AutoChessLootFlyItem, age: TimeInterval, dest: CGPoint) -> some View {
        let p = CGFloat(min(1.0, max(0.0, age / item.duration)))
        let start = CGPoint(x: dest.x, y: min(610, dest.y - 54))
        let y = start.y - sin(p * .pi) * 32 + (dest.y - start.y) * p
        if case .compactBadge(let sym, let label, let hex) = item.kind {
            let tint = Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
            HStack(spacing: 4) {
                Image(systemName: sym).foregroundStyle(tint)
                Text(label).font(.system(size: 12.5, weight: .black, design: .rounded)).foregroundStyle(StorybookUI.parchmentTop)
            }
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(StorybookUI.woodSurface, in: Capsule())
            .overlay(Capsule().stroke(tint, lineWidth: 1.3))
            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
            .scaleEffect(0.85 + sin(p * .pi) * 0.25)
            .opacity(p > 0.78 ? Double(1.0 - (p - 0.78) / 0.22) : 1.0)
            .position(x: dest.x, y: y)
        }
    }
}

struct AutoChessMiniGameLinkRibbon: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        if let eng = autoChess.engine {
            let pending = eng.state.pendingPrepQueue.count
            VStack(spacing: 6) {
                if pending > 0 {
                    HStack {
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "link.circle.fill")
                                .foregroundStyle(.yellow)
                            Text("+\(pending)")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color.black.opacity(0.62), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow.opacity(0.65), lineWidth: 1))
                    }
                    .padding(.top, 12)
                    .padding(.trailing, 16)
                }
                Spacer()
            }
            .allowsHitTesting(false)
        }
    }
}
