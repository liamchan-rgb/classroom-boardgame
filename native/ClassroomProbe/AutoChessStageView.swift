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

    var body: some View {
        AutoChessStageObservedCanvas(
            autoChess: autoChess,
            choreographer: autoChess.choreographer,
            teacherPreview: teacherPreview,
            externalConnected: externalConnected,
            staticWorldBackdropOverride: staticWorldBackdropOverride
        )
    }
}

private struct AutoChessStageObservedCanvas: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    @ObservedObject var choreographer: AutoChessBattleChoreographer
    let teacherPreview: Bool
    let externalConnected: Bool
    let staticWorldBackdropOverride: UIImage?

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

                // Bank Quiz Card on TV when teacher draws a shield-break question
                if let q = autoChess.activeBankQuestion, autoChess.activeQuizLane != nil {
                    AutoChessQuizTVCard(
                        question: q,
                        stars: autoChess.quizStars,
                        showAnswer: autoChess.quizShowAnswer
                    )
                }

                // End-of-lesson Championship & MVP Settlement Podium
                if autoChess.showSettlement {
                    AutoChessSettlementOverlay(engine: eng)
                }

                // Floating micro toast
                if let toast = autoChess.recentToast {
                    VStack {
                        Text(toast.text)
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20).padding(.vertical, 8)
                            .background(toast.tint.opacity(0.92), in: Capsule())
                            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                            .padding(.top, 74)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }
            } else {
                Color.black
            }
        }
        .frame(width: 1280, height: 720)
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
            let shakeOffset = computeShakeOffset(at: now)
            let flashOpacity = computeFlashOpacity(at: now)

            ZStack {
                // Layer 1 & 2: 4-Layer Parallax Meadow Plates or Sky Island Terrace / Arena
                stageBackdropLayers(
                    theme: theme,
                    stage: battle?.stage ?? state.currentStage,
                    kind: kind,
                    teamCount: teamCount,
                    parallelLanes: (isTeam && kind == .standardWave) ? (battle?.lanes.count ?? 1) : 1
                )

                // Natural lane dividers for 2-team / 3-team parallel tracks (zero black rounded boxes!)
                if let battle, isTeam, battle.kind == .standardWave, battle.lanes.count >= 2 {
                    naturalLaneDividers(theme: theme, laneCount: battle.lanes.count)
                }

                // Left Synergy Rail (Solo mode) or per-lane synergy badges (Team parallel)
                if !isTeam {
                    HStack {
                        synergyRail(synergies: eng.activeSynergies(forTeam: 0))
                            .padding(.leading, 14)
                        Spacer()
                    }
                    .padding(.top, 74)
                } else if let battle, battle.kind == .standardWave {
                    teamParallelLaneSidebars(engine: eng, battle: battle)
                }

                // Showdown Central Gold Chest (3-team floating island)
                if let battle, battle.kind == .teamShowdown, teamCount >= 3 {
                    let chestName = choreographer.showdownChestOpen ? "MiniGameChestOpen" : "MiniGameChestClosed"
                    if let img = UIImage(named: chestName) {
                        Image(uiImage: img)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(width: 86, height: 86)
                            .position(x: 640, y: 405)
                            .zIndex(405)
                    }
                }

                // 2.5D Ground Units (Heroes + Minions + Multi-Mobs + Bosses + 3D Shields, sorted by footY!)
                if let battle {
                    groundCombatEntities(engine: eng, battle: battle, now: now)
                }

                // Flying PixelFX Projectiles (<= 14)
                ForEach(choreographer.projectiles) { proj in
                    HD2DPixelFXProjectile(
                        clipID: proj.clipID,
                        playedAt: proj.playedAt,
                        from: proj.from,
                        to: proj.to,
                        pixelScale: proj.pixelScale,
                        delay: proj.delay,
                        flight: proj.flight,
                        arc: proj.arc
                    )
                    .zIndex(830)
                }

                // Impact / Spell PixelFX (<= 12)
                ForEach(choreographer.fxList) { fx in
                    HD2DPixelFXEffect(
                        clipID: fx.clipID,
                        playedAt: fx.playedAt,
                        anchor: fx.anchor,
                        pixelScale: fx.pixelScale,
                        direction: fx.direction
                    )
                    .zIndex(840)
                }

                // Flying Gold Stars (Mobs -> Contributing Hero Nameplates)
                ForEach(choreographer.goldStars) { star in
                    goldStarFlightView(star: star, now: now)
                        .zIndex(850)
                }

                // Spring Damage & Heal Floating Numbers (<= 18)
                ForEach(choreographer.floatNumbers) { num in
                    floatingNumberView(num: num, now: now)
                        .zIndex(860)
                }

                // Foreground Parallax Leaves (Meadow single-arena only — omit in 2/3-lane parallel tracks so bottom lanes stay 100% unobstructed!)
                let isParallelTrack = isTeam && kind == .standardWave && (battle?.lanes.count ?? 1) >= 2
                if theme == .meadow && kind != .teamShowdown && !isParallelTrack {
                    if let fg = MeadowBattlePlateProcessor.image(named: "MeadowCampWideCleanForeground", role: .foreground) {
                        Image(uiImage: fg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 1280, height: 720)
                            .allowsHitTesting(false)
                            .zIndex(820)
                    }
                }

                // Ground 4-Second Prep Waterfall Show (NO dark modal box!)
                if autoChess.prepWaterfallActive, let prep = choreographer.groundPrep {
                    AutoChessGroundPrepOverlay(prep: prep, catalog: autoChess.catalog, now: now)
                        .zIndex(900)
                }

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
            .offset(x: shakeOffset.width, y: shakeOffset.height)
        }
    }

    // MARK: - Stage Backdrop & Props

    @ViewBuilder
    private func stageBackdropLayers(theme: MeadowMapTheme, stage: Int, kind: AutoChessBattleKind, teamCount: Int, parallelLanes: Int) -> some View {
        // For 2-lane / 3-lane parallel tracks, zoom smoothly anchored at `.bottom` (ZERO offset!) so
        // the sunlit clearing / marble terrace expands upward with ZERO black bottom gap!
        let groundScale: CGFloat = parallelLanes >= 3 ? 1.78 : (parallelLanes == 2 ? 1.38 : 1.0)

        if kind == .teamShowdown && teamCount >= 3 {
            backdropAsset("MiniGameSceneBrawl")
        } else if kind == .teamShowdown && theme == .meadow {
            backdropAsset("MiniGameSceneArena")
        } else if theme == .skyIsland {
            ZStack {
                backdropAsset("SkyBattleStageWide")
                    .scaleEffect(groundScale, anchor: .bottom)
                stageGradeTint(stage: stage, kind: kind)
            }
            .frame(width: 1280, height: 720)
            .clipped()
        } else {
            // Exact MeadowPartyStageView 4-layer order: FarForest -> Ground -> Midground (CleanForeground is above units at zIndex 820!)
            ZStack {
                if let far = MeadowBattlePlateProcessor.image(named: "MeadowCampWideFarForest", role: .farForest) {
                    Image(uiImage: far).resizable().scaledToFill().frame(width: 1280, height: 720).clipped()
                }
                if let ground = MeadowBattlePlateProcessor.image(named: "MeadowCampWideGround", role: .ground) {
                    Image(uiImage: ground).resizable().scaledToFill().frame(width: 1280, height: 720).clipped()
                }
                if let mid = MeadowBattlePlateProcessor.image(named: "MeadowCampWideMidground", role: .midground) {
                    Image(uiImage: mid).resizable().scaledToFill().frame(width: 1280, height: 720).clipped()
                }
                // Stage color mood wash (noon / amber dusk / moonlit / molten)
                stageGradeTint(stage: stage, kind: kind)
            }
            .scaleEffect(groundScale, anchor: .bottom)
            .frame(width: 1280, height: 720)
            .clipped()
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

    // MARK: - Natural Ground Lane Dividers (Zero Black Boxes)

    private func naturalLaneDividers(theme: MeadowMapTheme, laneCount: Int) -> some View {
        let dividerYs: [CGFloat] = laneCount == 2 ? [486] : [344, 512]
        return ZStack {
            ForEach(Array(dividerYs.enumerated()), id: \.offset) { _, dy in
                HStack(spacing: 14) {
                    ForEach(0..<11, id: \.self) { _ in
                        if theme == .skyIsland, let bridge = UIImage(named: "SkyBridgeHoriz") {
                            Image(uiImage: bridge)
                                .resizable()
                                .interpolation(.none)
                                .frame(width: 96, height: 22)
                                .opacity(0.82)
                        } else if let fence = UIImage(named: "MapTrailFence") {
                            Image(uiImage: fence)
                                .resizable()
                                .interpolation(.none)
                                .frame(width: 96, height: 24)
                                .opacity(0.86)
                        } else {
                            Capsule()
                                .fill(Color.white.opacity(0.28))
                                .frame(width: 96, height: 4)
                        }
                    }
                }
                .position(x: 640, y: dy)
                .zIndex(Double(dy))
            }
        }
        .allowsHitTesting(false)
    }

    private func teamParallelLaneSidebars(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> some View {
        ZStack {
            ForEach(battle.lanes) { lane in
                let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                let teamColor = AutoChessTeamTheme.color(for: teamIdx)
                let syn = eng.activeSynergies(forTeam: teamIdx).filter { $0.tier > .none }
                let yPos: CGFloat = battle.lanes.count == 2
                    ? (lane.laneIndex == 0 ? 385 : 590)
                    : [265, 428, 598][min(2, lane.laneIndex)]

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(AutoChessTeamTheme.badge(for: teamIdx))
                        Text(AutoChessTeamTheme.name(for: teamIdx))
                    }
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(teamColor.opacity(0.9), in: Capsule())
                    .shadow(color: .black.opacity(0.4), radius: 3)

                    ForEach(Array(syn.prefix(2).enumerated()), id: \.offset) { _, s in
                        Text("\(s.faction.icon)\(s.totalCount) \(s.tier.title)")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(synergyTierColor(s.tier), in: Capsule())
                    }
                }
                .position(x: 68, y: yPos)
                .zIndex(780)
            }
        }
    }

    // MARK: - Ground Combat Entities (Strict footY zIndex Depth Ordering)

    @ViewBuilder
    private func groundCombatEntities(engine eng: AutoChessEngine, battle: AutoChessBattleState, now: Date) -> some View {
        let mvpID = eng.mvpStudentID()
        let heroesByID = Dictionary(uniqueKeysWithValues: eng.state.heroes.map { ($0.id, $0) })

        // 1. Heroes & Grounded Minions
        ForEach(choreographer.units) { pose in
            let lane = battle.lanes.first(where: { $0.laneIndex == pose.laneIndex })
            let vital = lane?.heroVitals[pose.ownerID]
            let alive = vital?.alive ?? true
            let lungeDx: CGFloat = {
                guard let lAt = pose.lungeAt else { return 0 }
                let age = now.timeIntervalSince(lAt)
                guard age >= 0 && age < 0.45 else { return 0 }
                return pose.facing * CGFloat(sin((age / 0.45) * .pi)) * 68 * pose.scale
            }()
            let drawX = pose.x + lungeDx
            let drawY = pose.y

            if pose.isHero, let hero = heroesByID[pose.ownerID],
               let heroIdx = eng.state.heroes.firstIndex(where: { $0.id == hero.id }) {
                let student = autoChess.heroStudent(for: hero, index: heroIdx)
                let starScale: CGFloat = 1.0 + CGFloat(hero.star - 1) * 0.06
                let teamColor = eng.state.config.mode.isTeamMode
                    ? AutoChessTeamTheme.color(for: hero.teamIndex)
                    : MiniGamePalette.side(heroIdx)
                let isMVP = hero.id == mvpID && hero.personalScore > 0
                let rage = vital?.rageMark ?? hero.rageMark
                let forgeTotal = hero.forgeLevels.values.reduce(0, +)

                VStack(spacing: 2 * pose.scale) {
                    ZStack(alignment: .top) {
                        HStack(spacing: 3) {
                            if hero.reachedPersonalGoal || isMVP {
                                Text("👑").font(.system(size: 14 * pose.scale))
                            }
                            if rage {
                                Text("🔥蓄怒")
                                    .font(.system(size: 9 * pose.scale, weight: .black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.red, in: Capsule())
                            }
                        }
                        .offset(y: -4 * pose.scale)

                        ZStack(alignment: .bottom) {
                            Ellipse()
                                .fill(Color.black.opacity(0.36))
                                .frame(width: 72 * pose.scale, height: 18 * pose.scale)
                                .offset(y: -2)
                            HD2DBattleHero(
                                student: student,
                                height: 118 * pose.scale * starScale,
                                mirrored: pose.facing < 0,
                                action: alive ? pose.action : .hurt,
                                actionAt: pose.actionAt,
                                ringColor: hero.star >= 5 ? .yellow : teamColor
                            )
                        }
                        .opacity(alive ? 1.0 : 0.45)
                        .grayscale(alive ? 0 : 0.7)
                    }

                    // Compact Ground Nameplate
                    VStack(spacing: 1) {
                        if let vital {
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.65)).frame(width: 86 * pose.scale, height: 6 * pose.scale)
                                Capsule()
                                    .fill(alive ? Color.green : Color.red)
                                    .frame(width: max(0, 86 * pose.scale * CGFloat(vital.hp) / CGFloat(max(1, vital.maxHP))), height: 6 * pose.scale)
                            }
                        }
                        HStack(spacing: 3) {
                            Text(hero.name)
                                .font(.system(size: 11 * pose.scale, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                            Text("★\(hero.personalScore)")
                                .font(.system(size: 10 * pose.scale, weight: .black, design: .rounded))
                                .foregroundStyle(MiniGamePalette.goldBright)
                            if hero.batteries > 0 {
                                Text("⚡\(hero.batteries)")
                                    .font(.system(size: 9 * pose.scale, weight: .black))
                                    .foregroundStyle(.yellow)
                            }
                            if forgeTotal > 0 {
                                Text("+\(forgeTotal)")
                                    .font(.system(size: 9 * pose.scale, weight: .black))
                                    .foregroundStyle(.cyan)
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7 * pose.scale).padding(.vertical, 2 * pose.scale)
                        .background(.black.opacity(0.72), in: Capsule())
                        .overlay(Capsule().stroke(teamColor, lineWidth: 1.2))
                    }
                }
                .position(x: drawX, y: drawY - 46 * pose.scale)
                .zIndex(Double(drawY))
            } else {
                // Grounded Minion Actor (independent unit on the meadow!)
                let teamColor = eng.state.config.mode.isTeamMode
                    ? AutoChessTeamTheme.color(for: pose.teamIndex)
                    : MiniGamePalette.side(eng.state.heroes.firstIndex(where: { $0.id == pose.ownerID }) ?? 0)
                let h = 86 * pose.scale
                VStack(spacing: 1) {
                    ZStack(alignment: .bottom) {
                        Ellipse()
                            .fill(teamColor.opacity(0.24))
                            .overlay(Ellipse().stroke(teamColor.opacity(0.85), lineWidth: 1.5))
                            .frame(width: h * 0.72, height: h * 0.22)
                            .offset(y: -4)
                        HD2DMonster(
                            id: pose.species,
                            height: h,
                            mirrored: pose.facing > 0,
                            attackAt: pose.actionAt
                        )
                    }
                    Text("\(pose.star)★")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(teamColor.opacity(0.9), in: Capsule())
                }
                .position(x: drawX, y: drawY - h * 0.38)
                .zIndex(Double(drawY))
            }
        }

        // 2. Multi-Species Mob Wave Actors
        ForEach(choreographer.mobs) { mob in
            let laneScale: CGFloat = battle.lanes.count >= 3 ? 0.68 : (battle.lanes.count == 2 ? 0.80 : 0.92)
            let h = 82 * laneScale
            VStack(spacing: 2) {
                if !mob.dead {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.65)).frame(width: 56 * laneScale, height: 5)
                        Capsule().fill(Color.orange)
                            .frame(width: max(0, 56 * laneScale * CGFloat(max(0, mob.hp)) / CGFloat(max(1, mob.maxHP))), height: 5)
                    }
                }
                ZStack(alignment: .bottom) {
                    if !mob.dead {
                        Ellipse()
                            .fill(Color.black.opacity(0.32))
                            .frame(width: h * 0.72, height: h * 0.20)
                            .offset(y: -2)
                    }
                    HD2DMonster(
                        id: mob.species,
                        height: h,
                        mirrored: false,
                        hurtAt: mob.hurtAt,
                        attackAt: mob.attackAt,
                        deadAt: mob.deadAt,
                        enteredAt: mob.enteredAt,
                        dead: mob.dead
                    )
                }
            }
            .position(x: mob.x, y: mob.y - h * 0.38)
            .zIndex(Double(mob.y))
        }

        // 3. Boss Actors + Real 4-Preset 3D Perspective Pixel Shields (`back` behind Boss, `front` in front!)
        ForEach(battle.lanes) { lane in
            if lane.mobHP <= 0 || battle.kind == .teamShowdown {
                let bPos = choreographer.bossPositions[lane.laneIndex] ?? CGPoint(x: 970, y: 515)
                let bossH: CGFloat = {
                    if battle.kind == .finalBoss { return 360 }
                    if battle.kind == .teamShowdown { return 185 }
                    if battle.lanes.count >= 3 { return 145 }
                    if battle.lanes.count == 2 { return 185 }
                    return 275
                }()
                let shieldTheme = AutoChessBossShieldTheme.forSpecies(lane.bossSpecies)
                let shieldPhase = choreographer.shieldPhases[lane.laneIndex] ?? (lane.shieldActive ? .idle(now) : .none)
                let shieldScale = bossH / 160.0

                // Back half of 3D shield
                if let clipID = shieldTheme.clipID(phase: shieldPhase) {
                    AutoChessBossShield3DView(
                        clipID: clipID,
                        phase: shieldPhase,
                        anchor: bPos,
                        pixelScale: shieldScale,
                        layer: .back
                    )
                    .zIndex(Double(bPos.y - 2))
                }

                // Boss body & overhead bar (shield prompt cleanly stacked ABOVE HP bar — zero overlap!)
                VStack(spacing: 5) {
                    if lane.shieldActive && !lane.completed {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.shield.fill")
                            Text("⚡ 答题破盾")
                        }
                        .font(.system(size: battle.lanes.count >= 3 ? 12 : 16, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(Color.purple.opacity(0.92), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.8))
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                    }
                    if lane.completed {
                        Label("已击穿！", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .foregroundStyle(.yellow)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(.black.opacity(0.75), in: Capsule())
                    } else {
                        bossVitalsBadge(lane: lane, compact: battle.lanes.count >= 2)
                    }
                    ZStack(alignment: .bottom) {
                        if !lane.completed {
                            Ellipse()
                                .fill(Color.black.opacity(0.42))
                                .frame(width: bossH * 0.78, height: bossH * 0.16)
                                .offset(y: -6)
                        }
                        HD2DMonster(
                            id: lane.bossSpecies,
                            height: bossH,
                            mirrored: false,
                            hurtAt: choreographer.bossHurtAt[lane.laneIndex],
                            castAt: choreographer.bossCastAt[lane.laneIndex],
                            deadAt: choreographer.bossCompletedAt[lane.laneIndex],
                            enteredAt: choreographer.bossEnteredAt[lane.laneIndex],
                            dead: lane.completed
                        )
                    }
                }
                .position(x: bPos.x, y: bPos.y - bossH * 0.48)
                .zIndex(Double(bPos.y))

                // Front half of 3D shield
                if let clipID = shieldTheme.clipID(phase: shieldPhase) {
                    AutoChessBossShield3DView(
                        clipID: clipID,
                        phase: shieldPhase,
                        anchor: bPos,
                        pixelScale: shieldScale,
                        layer: .front
                    )
                    .zIndex(Double(bPos.y + 2))
                }
            }
        }
    }

    private func bossVitalsBadge(lane: AutoChessLaneBattle, compact: Bool) -> some View {
        let width: CGFloat = compact ? 190 : 280
        return VStack(spacing: 3) {
            HStack {
                Text(lane.bossName)
                    .font(.system(size: compact ? 12 : 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(lane.bossHP)/\(lane.bossMaxHP)")
                    .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(MiniGamePalette.goldBright)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.75))
                    Capsule()
                        .fill(LinearGradient(colors: [.red, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * CGFloat(lane.bossHP) / CGFloat(max(1, lane.bossMaxHP))))
                    ForEach(Array(lane.shieldThresholds.enumerated()), id: \.offset) { _, th in
                        Rectangle()
                            .fill(Color.yellow)
                            .frame(width: 2, height: geo.size.height)
                            .offset(x: geo.size.width * CGFloat(th))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: compact ? 9 : 13)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(width: width)
        .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 10))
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
                HStack {
                    Text("⚡ 终极伤害占比拔河")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldBright)
                    Spacer()
                    ForEach(teams, id: \.self) { team in
                        let pct = Int(((shares[team] ?? 0) * 100).rounded())
                        Text("\(AutoChessTeamTheme.badge(for: team)) \(pct)%")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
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
                .frame(height: 18)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(width: 540)
            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(MiniGamePalette.gold.opacity(0.75), lineWidth: 1.5))
            .padding(.bottom, 18)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Top HUD & Synergy Rail

    private func topHUD(engine eng: AutoChessEngine) -> some View {
        let state = eng.state
        let battle = state.activeBattle
        return HStack {
            Spacer()
            if state.config.mode.isTeamMode {
                HStack(spacing: 16) {
                    Text("⚔️ 第 \(battle?.stage ?? state.currentStage)/\(state.config.totalStages) 关")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldBright)

                    Divider().frame(height: 22).background(Color.white.opacity(0.4))

                    ForEach(Array(eng.activeTeamIndices.enumerated()), id: \.element) { idx, team in
                        if idx > 0 {
                            Text(eng.activeTeamIndices.count == 2 ? "VS" : "|")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        HStack(spacing: 6) {
                            Text(AutoChessTeamTheme.badge(for: team))
                            Text(AutoChessTeamTheme.name(for: team))
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                            Text("\(eng.teamScore(for: team))")
                                .font(.system(size: 22, weight: .black, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(AutoChessTeamTheme.color(for: team).opacity(0.84), in: Capsule())
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 7)
                .background(.black.opacity(0.68), in: Capsule())
                .overlay(Capsule().stroke(MiniGamePalette.gold.opacity(0.8), lineWidth: 1.5))
            } else {
                let total = eng.totalClassScore
                let goal = state.config.targetScore
                let crowns = state.heroes.filter(\.reachedPersonalGoal).count
                HStack(spacing: 14) {
                    Text("⚔️ 第 \(battle?.stage ?? state.currentStage)/\(state.config.totalStages) 关")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldBright)

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2)).frame(width: 240, height: 18)
                        Capsule()
                            .fill(LinearGradient(colors: [MiniGamePalette.goldBright, .orange], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(12, 240 * min(1.0, CGFloat(total) / CGFloat(max(1, goal)))), height: 18)
                    }

                    Text("\(total) / \(goal)")
                        .font(.system(size: 21, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Text("👑 \(crowns)/\(state.heroes.count) 达标")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(red: 1.0, green: 0.90, blue: 0.45))
                }
                .padding(.horizontal, 22).padding(.vertical, 7)
                .background(.black.opacity(0.68), in: Capsule())
                .overlay(Capsule().stroke(MiniGamePalette.gold.opacity(0.8), lineWidth: 1.5))
            }
            Spacer()
        }
        .frame(height: 50)
    }

    private func synergyRail(synergies: [AutoChessSynergySnapshot]) -> some View {
        let lit = synergies.filter { $0.tier > .none }
        let shown = lit.isEmpty ? Array(synergies.prefix(3)) : lit
        return VStack(spacing: 8) {
            ForEach(shown, id: \.faction) { syn in
                VStack(spacing: 2) {
                    Text("\(syn.faction.icon)\(syn.totalCount)")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                    Text(syn.tier > .none ? syn.tier.title : syn.faction.title)
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(width: 56, height: 48)
                .background(synergyTierColor(syn.tier), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.5), lineWidth: 1))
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
    private func goldStarFlightView(star: AutoChessGoldStarParticle, now: Date) -> some View {
        let age = now.timeIntervalSince(star.startedAt)
        if age >= 0 && age <= star.duration {
            let k = CGFloat(age / max(0.01, star.duration))
            let x = star.from.x + (star.to.x - star.from.x) * k
            let y = star.from.y + (star.to.y - star.from.y) * k - sin(k * .pi) * 90
            Image(systemName: "star.fill")
                .font(.system(size: 16, weight: .black))
                .foregroundStyle(.yellow)
                .shadow(color: .orange, radius: 4)
                .position(x: x, y: y)
        }
    }

    @ViewBuilder
    private func floatingNumberView(num: AutoChessFloatNumber, now: Date) -> some View {
        let age = now.timeIntervalSince(num.createdAt)
        if age >= 0 && age < MeadowBattleNumber.life {
            let sc = MeadowBattleNumber.scale(age: age, kind: num.kind, rank: num.rank)
            let rise = MeadowBattleNumber.rise(age: age, kind: num.kind) * 0.72
            let sway = MeadowBattleNumber.sway(age: age, seed: num.seed)
            let alpha = MeadowBattleNumber.alpha(age: age)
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
                .position(x: num.x + CGFloat(sway), y: num.y - CGFloat(rise))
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

struct AutoChessBossShield3DView: View {
    enum Layer { case back, front }

    let clipID: String
    let phase: AutoChessShieldVisualPhase
    let anchor: CGPoint
    let pixelScale: CGFloat
    let layer: Layer

    var body: some View {
        if let clip = MeadowPixelFX.clips[clipID] {
            let all = MeadowPixelFX.images(clip)
            if !all.isEmpty {
                let w = CGFloat(clip.w) * pixelScale
                let h = CGFloat(clip.h) * pixelScale
                let ox = anchor.x - CGFloat(clip.ox) * pixelScale
                let oy = anchor.y - CGFloat(clip.oy) * pixelScale
                let startedAt: Date = {
                    switch phase {
                    case .forming(let d), .idle(let d), .hit(let d), .breaking(let d): return d
                    case .none: return Date()
                    }
                }()
                let loops: Bool = {
                    if case .idle = phase { return true }
                    return false
                }()
                let fps: Double = 18

                TimelineView(.animation(minimumInterval: 1.0 / 24)) { ctx in
                    let age = max(0, ctx.date.timeIntervalSince(startedAt))
                    let rawF = Int(age * fps)
                    let f = loops ? (rawF % max(1, clip.n)) : min(clip.n - 1, rawF)
                    let visible = loops || rawF < clip.n
                    let idx = layer == .back ? f : ((clip.back ? clip.n : 0) + f)

                    if visible && idx < all.count {
                        Image(uiImage: UIImage(cgImage: all[idx]))
                            .resizable()
                            .interpolation(.none)
                            .frame(width: w, height: h)
                            .position(x: ox + w / 2, y: oy + h / 2)
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Ground 4-Second Prep Waterfall Show (Zero Black Modal Boxes)

private struct AutoChessGroundPrepOverlay: View {
    let prep: AutoChessGroundPrepState
    let catalog: GameCatalog
    let now: Date

    var body: some View {
        let age = max(0, now.timeIntervalSince(prep.startedAt))
        let phase = prep.phase(at: now)
        let titles = [
            "01 · 跟班空降实景入阵",
            "02 · 三合一金光合体",
            "03 · 英雄升星 & 装备飞身",
            "04 · 羁绊点亮 · 全军冲锋！"
        ]

        ZStack {
            // Unobtrusive top phase pill (zero dimming or black boxes over the battlefield)
            VStack {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill").foregroundStyle(.yellow)
                    Text(titles[min(3, phase)])
                        .font(.system(size: 16, weight: .black, design: .rounded))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18).padding(.vertical, 6)
                .background(.black.opacity(0.68), in: Capsule())
                .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 1.5))
                .padding(.top, 74)
                Spacer()
            }

            ForEach(prep.items) { item in
                switch item.kind {
                case .dropMinion(let species, let star, let ownerName, let target):
                    if age >= 0 && age < 1.3 {
                        let k = CGFloat(min(1.0, age / 0.55))
                        let dropY = (target.y - 240) + 240 * k * k
                        VStack(spacing: 2) {
                            HD2DMonster(id: species, height: 74, mirrored: true)
                            Text("\(ownerName) +\(star)★")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.orange, in: Capsule())
                        }
                        .position(x: target.x, y: dropY)
                    }

                case .mergeMinion(let species, let star, let ownerName, let pos):
                    if age >= 1.1 && age < 2.5 {
                        let local = age - 1.1
                        if local < 0.35 {
                            // 3 golden arcs converging toward center
                            let k = CGFloat(local / 0.35)
                            ForEach(0..<3, id: \.self) { i in
                                let angle = CGFloat(i) * (.pi * 2 / 3)
                                let dist = (1 - k) * 90
                                Circle()
                                    .fill(Color.yellow)
                                    .frame(width: 18, height: 18)
                                    .position(x: pos.x + cos(angle) * dist, y: pos.y + sin(angle) * dist)
                            }
                        } else {
                            let bigScale: CGFloat = star >= 3 ? 1.28 : 1.08
                            VStack(spacing: 3) {
                                HD2DMonster(id: species, height: 96 * bigScale, mirrored: true)
                                Text("✨ \(ownerName) \(star)★ 合体!")
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundStyle(.yellow)
                                    .padding(.horizontal, 10).padding(.vertical, 3)
                                    .background(.black.opacity(0.75), in: Capsule())
                            }
                            .position(pos)
                        }
                    }

                case .starUpHero(_, let summary, let pos):
                    if age >= 2.2 && age < 3.4 {
                        Text("🌟 \(summary)")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.yellow)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(.black.opacity(0.78), in: Capsule())
                            .position(x: pos.x, y: pos.y - 108)
                    }

                case .flyGear(let itemID, let summary, let from, let to):
                    if age >= 2.2 && age < 3.4 {
                        let k = CGFloat(min(1.0, (age - 2.2) / 0.45))
                        let x = from.x + (to.x - from.x) * k
                        let y = from.y + (to.y - from.y) * k - sin(k * .pi) * 60
                        VStack(spacing: 2) {
                            PixelItemIconView(itemID: itemID, item: try? catalog.item(itemID), size: 38)
                            if k >= 0.95 {
                                Text(summary)
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(.cyan)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.black.opacity(0.72), in: Capsule())
                            }
                        }
                        .position(x: x, y: y)
                    }

                case .synergyFlash(let summary):
                    if age >= 3.1 {
                        Text("🔥 \(summary)")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Color.purple.opacity(0.88), in: Capsule())
                            .position(x: 640, y: 150)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Bank Quiz Card Overlay on TV

struct AutoChessQuizTVCard: View {
    let question: QuizQuestion
    let stars: Int
    let showAnswer: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("⚡ 破盾验收题 " + String(repeating: "★", count: min(3, max(1, stars))))
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Color.purple, in: Capsule())
                Spacer()
                Text(question.type.title)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            Text(question.prompt)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(GameTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            let part = question.parts.first
            if let options = part?.options, !options.isEmpty {
                let letters = ["A", "B", "C", "D"]
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                        let isRight = showAnswer && part?.answer == idx
                        HStack(spacing: 8) {
                            Text(idx < letters.count ? letters[idx] : "\(idx + 1)")
                                .font(.system(size: 15, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(isRight ? Color.green : GameTheme.primary, in: Circle())
                            Text(opt)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(GameTheme.ink)
                            Spacer()
                        }
                        .padding(10)
                        .background(isRight ? Color.green.opacity(0.22) : Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isRight ? Color.green : .white, lineWidth: isRight ? 2 : 1))
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 680)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white, lineWidth: 2))
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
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
                        Text("⚔️ 自走棋大闯关 · 课终荣誉榜")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundStyle(GameTheme.ink)
                        Text("共记录 \(engine.state.totalAnswersRecorded) 次课堂作答 · 完成 \(engine.state.clearedStages)/\(engine.state.config.totalStages) 关")
                            .font(.system(size: 15, weight: .semibold))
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
                            Text("锻造 +\(forgeCount) · 跟班 \(hero.minions.count)只")
                                .font(.system(size: 13, weight: .semibold))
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
                HStack(spacing: 8) {
                    Button {
                        onGoBook()
                    } label: {
                        Label("📖 回到绘本", systemImage: "book.pages.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))

                    if autoChess.marchActive {
                        Button {
                            autoChess.skipMarch()
                        } label: {
                            Label("跳过行军", systemImage: "forward.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                    } else if autoChess.prepWaterfallActive {
                        Button {
                            autoChess.skipPrepWaterfall()
                        } label: {
                            Label("跳过整备", systemImage: "forward.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                    } else if activeBattle == nil || activeBattle?.finished == true {
                        let nextStage = state.currentStage
                        Button {
                            autoChess.enterBattle(stage: nextStage)
                        } label: {
                            Label(
                                activeBattle?.finished == true ? "⚔️ 下一关（第\(nextStage)关）" : "⚔️ 一键开战（第\(nextStage)关）",
                                systemImage: "flame.fill"
                            )
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .red, prominent: true))
                    } else if !waitingLanes.isEmpty {
                        Label("护盾锁定中 · 请完成下方破盾验收", systemImage: "bolt.shield.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.purple)
                    } else {
                        Label("2.5D 演武激战中…", systemImage: "sparkles")
                            .font(.subheadline.bold())
                            .foregroundStyle(GameTheme.primary)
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
                        Label("🎮 小游戏", systemImage: "gamecontroller.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle())

                    Button {
                        autoChess.openWheel()
                    } label: {
                        Label("🎡 课间转盘", systemImage: "chart.pie.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: .orange))

                    Button {
                        autoChess.showSettlement.toggle()
                    } label: {
                        Label(autoChess.showSettlement ? "关闭壁报" : "🏆 荣誉榜", systemImage: "trophy.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle())

                    Spacer(minLength: 0)

                    Button(role: .destructive) {
                        autoChess.exitMode()
                    } label: {
                        Label("退出测试版", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: .red))
                }

                if let lane = waitingLanes.first {
                    shieldQuizConsole(lane: lane, state: state)
                } else {
                    HStack(spacing: 6) {
                        Text("随手加星：")
                            .font(.caption.bold())
                            .foregroundStyle(GameTheme.muted)
                        ForEach(state.heroes) { hero in
                            Button {
                                autoChess.praise(studentID: hero.id)
                            } label: {
                                Text("\(hero.name) +1")
                                    .font(.caption.bold())
                            }
                            .buttonStyle(GlassIconButtonStyle())
                        }
                        Button {
                            autoChess.classRead()
                        } label: {
                            Text("全班 +1")
                                .font(.caption.bold())
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(radius: 18, padding: 0)
        }
    }

    private func shieldQuizConsole(lane: AutoChessLaneBattle, state: AutoChessState) -> some View {
        let laneHeroes = state.heroes.filter { !state.config.mode.isTeamMode || lane.teamIndices.contains($0.teamIndex) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("⚡ 跑道 \(lane.laneIndex + 1) Boss 破盾验收")
                    .font(.caption.bold())
                    .foregroundStyle(.purple)

                Button {
                    autoChess.drawBankQuestionForQuiz()
                } label: {
                    Label(autoChess.activeBankQuestion == nil ? "从题库投屏一题" : "换一题", systemImage: "text.bubble.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .purple))

                if autoChess.activeBankQuestion != nil {
                    Button {
                        autoChess.quizShowAnswer.toggle()
                    } label: {
                        Label(autoChess.quizShowAnswer ? "隐藏答案" : "揭晓答案", systemImage: "eye.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle())
                }

                Picker("星级", selection: $autoChess.quizStars) {
                    Text("★").tag(1)
                    Text("★★").tag(2)
                    Text("★★★").tag(3)
                }
                .pickerStyle(.segmented)
                .frame(width: 140)

                Spacer()

                Button {
                    autoChess.submitShieldQuiz(
                        laneIndex: lane.laneIndex,
                        correctIDs: laneHeroes.map(\.id),
                        wrongIDs: [],
                        stars: autoChess.quizStars
                    )
                } label: {
                    Label("全员答对破盾", systemImage: "bolt.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .green, prominent: true))

                Button {
                    autoChess.submitShieldQuiz(
                        laneIndex: lane.laneIndex,
                        correctIDs: [],
                        wrongIDs: laneHeroes.map(\.id),
                        stars: autoChess.quizStars
                    )
                } label: {
                    Label("全错反弹", systemImage: "exclamationmark.triangle.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .red))
            }

            HStack(spacing: 6) {
                Text("点名判题：")
                    .font(.caption.bold())
                    .foregroundStyle(GameTheme.muted)
                ForEach(laneHeroes) { hero in
                    let isRight = autoChess.quizSelectedCorrect.contains(hero.id)
                    let isWrong = autoChess.quizSelectedWrong.contains(hero.id)
                    HStack(spacing: 2) {
                        Button {
                            autoChess.toggleQuizStudent(hero.id, correct: true)
                        } label: {
                            Text("\(hero.name) ✓")
                                .font(.caption.bold())
                                .padding(.horizontal, 7).padding(.vertical, 4)
                                .background(isRight ? Color.green : Color.white.opacity(0.6), in: Capsule())
                                .foregroundStyle(isRight ? .white : GameTheme.ink)
                        }
                        .buttonStyle(.plain)
                        Button {
                            autoChess.toggleQuizStudent(hero.id, correct: false)
                        } label: {
                            Text("✗")
                                .font(.caption.bold())
                                .padding(.horizontal, 6).padding(.vertical, 4)
                                .background(isWrong ? Color.red : Color.white.opacity(0.6), in: Capsule())
                                .foregroundStyle(isWrong ? .white : .red)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
                Button {
                    autoChess.submitShieldQuiz(
                        laneIndex: lane.laneIndex,
                        correctIDs: Array(autoChess.quizSelectedCorrect),
                        wrongIDs: Array(autoChess.quizSelectedWrong),
                        stars: autoChess.quizStars
                    )
                } label: {
                    Label("提交破盾", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .purple, prominent: true))
                .disabled(autoChess.quizSelectedCorrect.isEmpty && autoChess.quizSelectedWrong.isEmpty)
            }
        }
    }
}

/// Standalone quiz grading strip when running any mini-game in Auto-Chess test mode.
struct AutoChessMiniGameQuizRow: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    @ObservedObject var model: MiniGameModel
    let question: QuizQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("题：\(question.prompt)")
                    .font(.caption.bold())
                    .lineLimit(1)
                    .foregroundStyle(GameTheme.ink)
                Spacer()
                Button {
                    autoChess.miniGameShowAnswer.toggle()
                } label: {
                    Label(autoChess.miniGameShowAnswer ? "隐藏答案" : "揭晓答案", systemImage: "eye")
                }
                .buttonStyle(GlassIconButtonStyle())

                Button {
                    let all = model.students.map { MiniGameAnswer(player: $0.id, right: true) }
                    model.queue(MiniGameRound(level: question.level, answers: all), quiz: nil)
                    model.flushNow()
                    autoChess.miniGameQuestion = nil
                } label: {
                    Label("全员答对", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .green, prominent: true))
            }
            HStack(spacing: 6) {
                ForEach(model.students) { s in
                    let isRight = autoChess.miniGamePickedCorrect.contains(s.id)
                    let isWrong = autoChess.miniGamePickedWrong.contains(s.id)
                    HStack(spacing: 2) {
                        Button {
                            if isRight { autoChess.miniGamePickedCorrect.remove(s.id) }
                            else { autoChess.miniGamePickedCorrect.insert(s.id); autoChess.miniGamePickedWrong.remove(s.id) }
                        } label: {
                            Text("\(s.name) ✓")
                                .font(.caption.bold())
                                .padding(.horizontal, 7).padding(.vertical, 4)
                                .background(isRight ? Color.green : Color.white.opacity(0.6), in: Capsule())
                                .foregroundStyle(isRight ? .white : GameTheme.ink)
                        }
                        .buttonStyle(.plain)
                        Button {
                            if isWrong { autoChess.miniGamePickedWrong.remove(s.id) }
                            else { autoChess.miniGamePickedWrong.insert(s.id); autoChess.miniGamePickedCorrect.remove(s.id) }
                        } label: {
                            Text("✗")
                                .font(.caption.bold())
                                .padding(.horizontal, 6).padding(.vertical, 4)
                                .background(isWrong ? Color.red : Color.white.opacity(0.6), in: Capsule())
                                .foregroundStyle(isWrong ? .white : .red)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
                Button {
                    var answers: [MiniGameAnswer] = []
                    for s in model.students {
                        if autoChess.miniGamePickedCorrect.contains(s.id) {
                            answers.append(MiniGameAnswer(player: s.id, right: true))
                        } else if autoChess.miniGamePickedWrong.contains(s.id) {
                            answers.append(MiniGameAnswer(player: s.id, right: false))
                        }
                    }
                    model.queue(MiniGameRound(level: question.level, answers: answers), quiz: nil)
                    model.flushNow()
                    autoChess.miniGameQuestion = nil
                } label: {
                    Label("提交本轮", systemImage: "paperplane.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                .disabled(autoChess.miniGamePickedCorrect.isEmpty && autoChess.miniGamePickedWrong.isEmpty)
            }
        }
        .padding(.top, 2)
    }
}
