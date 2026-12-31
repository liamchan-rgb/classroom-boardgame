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

                // Floating micro toast (shifts cleanly below team race strip & yields to interference banner!)
                if let toast = autoChess.recentToast, choreographer.activeInterTeamBanner == nil {
                    let hasTeamRaceBar = state.config.mode.isTeamMode && battle?.kind == .standardWave && (battle?.lanes.count ?? 0) >= 2
                    VStack {
                        Text(toast.text)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 6)
                            .background(toast.tint.opacity(0.92), in: Capsule())
                            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                            .padding(.top, hasTeamRaceBar ? 114 : 74)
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
                // Layer 1 & 2: Full Uncropped 4-Layer Meadow Plates or Sky Island Terrace (ZERO top/bottom split!)
                stageBackdropLayers(
                    theme: theme,
                    stage: battle?.stage ?? state.currentStage,
                    kind: kind,
                    teamCount: teamCount
                )

                // Vertical Team Arena Turf Tints, Physical Rune-Stone Dividers & Live Race Headers
                if let battle, isTeam, battle.kind == .standardWave, battle.lanes.count >= 2 {
                    teamTerritoryAndDividers(battle: battle, theme: theme, now: now)
                        .zIndex(165)
                    teamRaceHeaderStrip(engine: eng, battle: battle)
                        .zIndex(790)
                } else if !isTeam {
                    HStack(alignment: .top, spacing: 10) {
                        synergyRail(synergies: eng.activeSynergies(forTeam: 0))
                        if let lane = battle?.lanes.first {
                            frontlineStatusPill(lane: lane, compact: false)
                                .padding(.top, 2)
                        }
                        Spacer()
                    }
                    .padding(.leading, 14)
                    .padding(.top, 74)
                    .zIndex(790)
                }

                // Live Cross-Team Interference Drama Banner
                if let banner = choreographer.activeInterTeamBanner,
                   now.timeIntervalSince(banner.at) < 4.0 {
                    VStack {
                        Text(banner.text)
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22).padding(.vertical, 8)
                            .background(
                                LinearGradient(colors: [Color.orange.opacity(0.94), Color.red.opacity(0.92)], startPoint: .leading, endPoint: .trailing),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(Color.yellow, lineWidth: 2))
                            .shadow(color: .black.opacity(0.55), radius: 10, y: 4)
                            .padding(.top, 114)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .zIndex(890)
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

                // Ground impact craters stamped where flung monsters or prank bombs smash down
                ForEach(choreographer.craters) { crater in
                    let age = now.timeIntervalSince(crater.createdAt)
                    if age >= 0 && age < 5.2 {
                        let alpha = age < 0.15 ? (age / 0.15) : max(0, 1.0 - max(0, age - 2.4) / 2.8)
                        ZStack {
                            Ellipse()
                                .fill(crater.tint.opacity(0.28 * max(0, 1.0 - age / 1.2)))
                                .frame(width: 112 * crater.scale, height: 52 * crater.scale)
                            if let img = UIImage(named: "MiniGameBrawlCrater") {
                                Image(uiImage: img)
                                    .resizable()
                                    .interpolation(.none)
                                    .scaledToFit()
                                    .frame(width: 98 * crater.scale, height: 52 * crater.scale)
                            }
                        }
                        .opacity(alpha * 0.90)
                        .position(x: crater.x, y: crater.y + 4)
                        .allowsHitTesting(false)
                        .zIndex(188)
                    }
                }

                // Shared Border Mystery Crate perched astride the dividing pillar (teams race damage to crack it!)
                if let battle, isTeam, battle.kind == .standardWave, battle.lanes.count >= 2 {
                    if let crate = battle.activeBorderCrate {
                        borderMysteryCrateView(crate: crate, battle: battle, now: now)
                            .zIndex(812)
                    } else if let burst = choreographer.crateBurstAt, now.timeIntervalSince(burst.at) < 0.85 {
                        let bx = AutoChessBattleChoreographer.dividerX(index: burst.dividerIndex, laneCount: battle.lanes.count)
                        let age = now.timeIntervalSince(burst.at)
                        if let openImg = UIImage(named: "MiniGameChestOpen") {
                            Image(uiImage: openImg)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: battle.lanes.count == 2 ? 84 : 66, height: battle.lanes.count == 2 ? 84 : 66)
                                .scaleEffect(1.0 + CGFloat(age) * 0.38)
                                .opacity(max(0, 1.0 - age / 0.85))
                                .position(x: bx, y: 432 - CGFloat(age) * 28)
                                .allowsHitTesting(false)
                                .zIndex(812)
                        }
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

                // Impact / Spell PixelFX (<= 12; unit-bound buffs follow moving heroes seamlessly!)
                ForEach(choreographer.fxList) { fx in
                    let resolvedAnchor: CGPoint = {
                        if let uid = fx.ownerUnitID,
                           let u = choreographer.units.first(where: { $0.id == uid }) {
                            return CGPoint(x: u.x, y: u.y)
                        }
                        return fx.anchor
                    }()
                    HD2DPixelFXEffect(
                        clipID: fx.clipID,
                        playedAt: fx.playedAt,
                        anchor: resolvedAnchor,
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

                // Knocked-Flying Monsters vaulting right OVER the dividing border into rival territory!
                ForEach(choreographer.flyingMobs) { fm in
                    flyingMobArcView(fm: fm, now: now)
                        .zIndex(875)
                }

                // Whimsical Pixel Gadgets arching from the shared border crate into lanes!
                ForEach(choreographer.flyingGadgets) { fg in
                    flyingGadgetArcView(fg: fg, now: now)
                        .zIndex(880)
                }

                // Foreground Parallax Leaves (Meadow single-horizon scenes — sits cleanly below our y <= 588 units!)
                if theme == .meadow && kind != .teamShowdown {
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

    // MARK: - Stage Backdrop & Team Arena Dividers (Zero Confusing Top/Bottom Split!)

    @ViewBuilder
    private func stageBackdropLayers(theme: MeadowMapTheme, stage: Int, kind: AutoChessBattleKind, teamCount: Int) -> some View {
        if kind == .teamShowdown && teamCount >= 3 {
            backdropAsset("MiniGameSceneBrawl")
        } else if kind == .teamShowdown && theme == .meadow {
            backdropAsset("MiniGameSceneArena")
        } else if theme == .skyIsland {
            ZStack {
                backdropAsset("SkyBattleStageWide")
                stageGradeTint(stage: stage, kind: kind)
            }
            .frame(width: 1280, height: 720)
            .clipped()
        } else {
            // Exact MeadowPartyStageView 4-layer order: FarForest -> Ground -> Midground (CleanForeground at zIndex 820)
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
                stageGradeTint(stage: stage, kind: kind)
            }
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
                if let pImg = UIImage(named: pillarAsset) {
                    Image(uiImage: pImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: farPillarH)
                        .opacity(0.92)
                        .position(x: farX, y: yFar - farPillarH * 0.38)
                }
                if let aImg = UIImage(named: accentAsset) {
                    Image(uiImage: aImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: farAccentH)
                        .position(x: farX, y: yFar - farAccentH * 0.14)
                }

                // Foreground rim pillar + brazier/crystal (larger, anchoring true oblique 2.5D depth)
                Ellipse()
                    .fill(Color.black.opacity(0.42))
                    .frame(width: nearPillarH * 0.92, height: nearPillarH * 0.28)
                    .position(x: nearX, y: 586)
                if let pImg = UIImage(named: pillarAsset) {
                    Image(uiImage: pImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: nearPillarH)
                        .shadow(color: .black.opacity(0.42), radius: 5, y: 3)
                        .position(x: nearX, y: 584 - nearPillarH * 0.42)
                }
                if let aImg = UIImage(named: accentAsset) {
                    Image(uiImage: aImg)
                        .resizable()
                        .interpolation(.none)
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
    private func borderMysteryCrateView(crate: AutoChessBorderCrate, battle: AutoChessBattleState, now: Date) -> some View {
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
                Circle()
                    .fill(RadialGradient(colors: [Color.yellow.opacity(0.62), Color.orange.opacity(0.24), .clear], center: .center, startRadius: 6, endRadius: size * 0.78))
                    .frame(width: size * 1.48, height: size * 1.48)
                    .scaleEffect(0.92 + 0.14 * CGFloat(abs(sin(t * 4.5))))
                Ellipse()
                    .fill(Color.black.opacity(0.48))
                    .frame(width: size * 0.76, height: size * 0.24)
                    .offset(y: size * 0.36)
                if let img = UIImage(named: "MiniGameChestClosed") {
                    Image(uiImage: img)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: size, height: size)
                        .rotationEffect(.degrees(wiggle))
                        .offset(y: bob)
                        .shadow(color: .yellow.opacity(0.65), radius: 8)
                }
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
        .position(x: x, y: 428)
        .allowsHitTesting(false)
    }

    /// Parabolic tumbling monster hurtling RIGHT OVER the stone divider with ground shadow & starry motion trail.
    @ViewBuilder
    private func flyingMobArcView(fm: AutoChessFlyingMob, now: Date) -> some View {
        let rawT = now.timeIntervalSince(fm.startedAt) / max(0.1, fm.duration)
        if rawT >= 0 && rawT <= 1.02 {
            let t = CGFloat(min(1.0, max(0.0, rawT)))
            let lift = sin(t * .pi)
            let gx = fm.from.x + (fm.to.x - fm.from.x) * t
            let gy = fm.from.y + (fm.to.y - fm.from.y) * t
            let ay = gy - lift * fm.arcHeight
            let scale = 0.96 + lift * 0.30
            let angle = Double(t) * fm.spins * 360.0

            ZStack {
                // Dotted glowing parabolic trajectory trail tracing the knockover across the barrier
                ForEach(1...5, id: \.self) { step in
                    let st = max(0, t - CGFloat(step) * 0.055)
                    let sl = sin(st * .pi)
                    let sx = fm.from.x + (fm.to.x - fm.from.x) * st
                    let sy = fm.from.y + (fm.to.y - fm.from.y) * st - sl * fm.arcHeight
                    Circle()
                        .fill(step % 2 == 0 ? Color.yellow : Color.orange)
                        .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.2))
                        .frame(width: CGFloat(14 - step * 2), height: CGFloat(14 - step * 2))
                        .opacity(Double(1.0 - CGFloat(step) * 0.14) * 0.94)
                        .shadow(color: .black.opacity(0.45), radius: 3)
                        .position(x: sx, y: sy)
                }

                // Shrinking oval ground shadow sliding right across the dividing barrier
                Ellipse()
                    .fill(Color.black.opacity(Double(0.44 - lift * 0.22)))
                    .frame(width: 68 * (1.0 - lift * 0.38), height: 20 * (1.0 - lift * 0.38))
                    .position(x: gx, y: gy)

                // Wildly tumbling pixel monster sprite + dizzy comet stars
                VStack(spacing: 0) {
                    Text("💫 拍飞啦!")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.red.opacity(0.90), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.2))
                        .offset(y: -4)
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [Color.yellow.opacity(0.48), Color.orange.opacity(0.18), .clear], center: .center, startRadius: 6, endRadius: 48))
                            .frame(width: 96, height: 96)
                        HD2DMonster(
                            id: fm.species,
                            height: 86,
                            mirrored: fm.to.x > fm.from.x,
                            hurtAt: fm.startedAt
                        )
                        .rotationEffect(.degrees(angle))
                    }
                    .scaleEffect(scale)
                }
                .position(x: gx, y: ay)
            }
            .allowsHitTesting(false)
        }
    }

    /// Parabolic flying pixel gadget leaping from the shared border mystery crate into its target lane.
    @ViewBuilder
    private func flyingGadgetArcView(fg: AutoChessFlyingGadget, now: Date) -> some View {
        let rawT = now.timeIntervalSince(fg.startedAt) / max(0.1, fg.duration)
        if rawT >= 0 && rawT <= 1.02 {
            let t = CGFloat(min(1.0, max(0.0, rawT)))
            let lift = sin(t * .pi)
            let gx = fg.from.x + (fg.to.x - fg.from.x) * t
            let gy = fg.from.y + (fg.to.y - fg.from.y) * t
            let ay = gy - lift * fg.arcHeight
            let tint: Color = fg.gadget.targetsRival ? .cyan : MiniGamePalette.goldBright

            ZStack {
                ForEach(1...4, id: \.self) { step in
                    let st = max(0, t - CGFloat(step) * 0.06)
                    let sl = sin(st * .pi)
                    let sx = fg.from.x + (fg.to.x - fg.from.x) * st
                    let sy = fg.from.y + (fg.to.y - fg.from.y) * st - sl * fg.arcHeight
                    Circle()
                        .fill(tint)
                        .frame(width: CGFloat(11 - step * 2), height: CGFloat(11 - step * 2))
                        .opacity(Double(1.0 - CGFloat(step) * 0.20) * 0.88)
                        .position(x: sx, y: sy)
                }
                VStack(spacing: 2) {
                    Text(fg.label)
                        .font(.system(size: 10.5, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.black.opacity(0.80), in: Capsule())
                        .overlay(Capsule().stroke(tint, lineWidth: 1.3))
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [.white.opacity(0.75), tint.opacity(0.42), .clear], center: .center, startRadius: 4, endRadius: 34))
                            .frame(width: 68, height: 68)
                        if let img = UIImage(named: fg.spriteName) {
                            Image(uiImage: img)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: 48, height: 48)
                                .rotationEffect(.degrees(Double(t) * 520))
                        }
                    }
                    .scaleEffect(0.95 + lift * 0.34)
                }
                .position(x: gx, y: ay)
            }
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
        let hasAdvancingMelee = lane.unitPositions.values.contains { $0.isMelee && $0.motion == .advancing }
        if lane.frontlineHolding {
            Text(compact ? "🛡稳" : "🛡 前排稳固 · 后排+12%")
                .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 6 : 10)
                .padding(.vertical, compact ? 2 : 4)
                .background(Color(red: 0.12, green: 0.56, blue: 0.44).opacity(0.88), in: Capsule())
                .overlay(Capsule().stroke(Color.mint.opacity(0.85), lineWidth: 1))
        } else if hasExposed {
            Text(compact ? "⚠露" : "⚠ 后排受压 · 输出-25%")
                .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 6 : 10)
                .padding(.vertical, compact ? 2 : 4)
                .background(Color(red: 0.80, green: 0.28, blue: 0.14).opacity(0.92), in: Capsule())
                .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.2))
        } else if hasAdvancingMelee && !compact {
            Text("⚔ 前排冲锋接敌中…")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color(red: 0.72, green: 0.46, blue: 0.12).opacity(0.88), in: Capsule())
                .overlay(Capsule().stroke(Color.orange.opacity(0.85), lineWidth: 1))
        }
    }

    private func roleGlyph(for pose: AutoChessUnitPose) -> String {
        if pose.row == .front { return "🛡" }
        if pose.isMelee { return "⚔" }
        switch pose.classID {
        case "ranger", "windstalker", "scout" where pose.isHero:
            return "🏹"
        default:
            return pose.species == "goblinArcher" || pose.species == "stingWasp" || pose.species == "acornBandit" ? "🏹" : "✦"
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
            let heroAlive = vital?.alive ?? true
            // Crisp point-blank strike lunge when melee lands contact (no exaggerated air-slash leaps across the screen!)
            let lungeDx: CGFloat = {
                guard let lAt = pose.lungeAt else { return 0 }
                let age = now.timeIntervalSince(lAt)
                guard age >= 0 && age < 0.28 else { return 0 }
                return pose.facing * CGFloat(sin((age / 0.28) * .pi)) * 24 * pose.scale
            }()
            let runHopY: CGFloat = pose.isMoving
                ? -CGFloat(abs(sin(pose.movePhase))) * (pose.isMelee ? 10.5 : 5.0) * pose.scale
                : 0
            let runTilt: Double = pose.isMoving
                ? Double(pose.facing) * (pose.isMelee ? 8.5 : 3.5)
                : 0
            let shadowScaleX: CGFloat = pose.isMoving ? 0.84 : 1.0
            let hurtFlash = pose.lastHurtAt.map { let a = now.timeIntervalSince($0); return a >= 0 && a < 0.16 } ?? false
            let chargeGlow = pose.chargeFlashAt.map { let a = now.timeIntervalSince($0); return a >= 0 && a < 0.45 } ?? false
            let drawX = pose.x + lungeDx
            let drawY = pose.y
            let badgeGlyph = roleGlyph(for: pose)

            if pose.isHero, let hero = heroesByID[pose.ownerID],
               let heroIdx = eng.state.heroes.firstIndex(where: { $0.id == hero.id }) {
                let alive = heroAlive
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
                            if alive && pose.motion == .exposed {
                                Text("⚠受压")
                                    .font(.system(size: 9 * pose.scale, weight: .black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.orange.opacity(0.95), in: Capsule())
                            }
                            let isGiantHero = alive && pose.isMelee && (lane?.giantBoostRemaining ?? 0) > 0
                            if isGiantHero {
                                Text("🍄巨化")
                                    .font(.system(size: 9 * pose.scale, weight: .black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.orange, in: Capsule())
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

                        let giantMult: CGFloat = (alive && pose.isMelee && (lane?.giantBoostRemaining ?? 0) > 0) ? 1.34 : 1.0
                        let chilled = alive && (lane?.chillRemaining ?? 0) > 0
                        ZStack(alignment: .bottom) {
                            Ellipse()
                                .fill(Color.black.opacity(0.36))
                                .frame(width: 72 * pose.scale * shadowScaleX * giantMult, height: 18 * pose.scale * giantMult)
                                .offset(y: -2)
                            HD2DBattleHero(
                                student: student,
                                height: 118 * pose.scale * starScale * giantMult,
                                mirrored: pose.facing < 0,
                                action: alive ? pose.action : .hurt,
                                actionAt: pose.actionAt,
                                ringColor: chilled ? .cyan : (giantMult > 1.0 || chargeGlow ? .orange : (hero.star >= 5 ? .yellow : teamColor))
                            )
                            .rotationEffect(.degrees(runTilt), anchor: .bottom)
                            .offset(y: runHopY)
                            .brightness(hurtFlash ? 0.30 : (chargeGlow ? 0.14 : 0))
                        }
                        .opacity(alive ? 1.0 : 0.45)
                        .grayscale(alive ? 0 : 0.7)
                    }

                    // Compact Ground Nameplate with HP + Cyan Shield Segment + Row Role Icon
                    VStack(spacing: 1) {
                        if let vital {
                            let barW = 86 * pose.scale
                            let hpFrac = CGFloat(vital.hp) / CGFloat(max(1, vital.maxHP))
                            let shieldFrac = min(1.0, CGFloat(vital.shield) / CGFloat(max(1, vital.maxHP)))
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.68)).frame(width: barW, height: 6 * pose.scale)
                                Capsule()
                                    .fill(alive ? (hpFrac <= 0.25 ? Color.orange : Color.green) : Color.red)
                                    .frame(width: max(0, barW * hpFrac), height: 6 * pose.scale)
                                if vital.shield > 0 && alive {
                                    Capsule()
                                        .fill(Color.cyan.opacity(0.90))
                                        .frame(width: max(3, barW * shieldFrac), height: 2.6 * pose.scale)
                                        .offset(y: -1.8 * pose.scale)
                                }
                            }
                        }
                        HStack(spacing: 3) {
                            Text(badgeGlyph)
                                .font(.system(size: 9 * pose.scale))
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
                        .background(.black.opacity(0.74), in: Capsule())
                        .overlay(Capsule().stroke(pose.motion == .exposed ? Color.orange : teamColor, lineWidth: 1.2))
                    }
                }
                .position(x: drawX, y: drawY - ((alive && pose.isMelee && (lane?.giantBoostRemaining ?? 0) > 0) ? 62 : 46) * pose.scale)
                .zIndex(Double(drawY))
            } else {
                // Enlarged Grounded Minion Actor with Row Role, Live Tank HP Bar, Charge Motion & Owner Identity
                let minionUUID = UUID(uuidString: pose.id)
                let curMHP = minionUUID.flatMap { lane?.minionHP[$0] } ?? 1
                let maxMHP = minionUUID.flatMap { lane?.minionMaxHP[$0] } ?? max(1, curMHP)
                let minionAlive = heroAlive && curMHP > 0
                let teamColor = eng.state.config.mode.isTeamMode
                    ? AutoChessTeamTheme.color(for: pose.teamIndex)
                    : MiniGamePalette.side(eng.state.heroes.firstIndex(where: { $0.id == pose.ownerID }) ?? 0)
                let h = 104 * pose.scale
                let tierRim: Color = pose.star >= 3 ? MiniGamePalette.goldBright : (pose.star == 2 ? Color.cyan : teamColor)
                let starsText = String(repeating: "★", count: min(3, max(1, pose.star)))

                VStack(spacing: 2) {
                    if minionAlive && pose.motion == .exposed {
                        Text("⚠受压")
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(Color.orange.opacity(0.92), in: Capsule())
                    } else if pose.star >= 3 {
                        Text("👑")
                            .font(.system(size: 15))
                            .offset(y: 4)
                    }
                    ZStack(alignment: .bottom) {
                        Ellipse()
                            .fill(Color.black.opacity(minionAlive ? 0.38 : 0.16))
                            .frame(width: h * 0.72 * shadowScaleX, height: h * 0.20)
                            .offset(y: -2)
                        if minionAlive {
                            Ellipse()
                                .fill(teamColor.opacity(pose.star >= 3 ? 0.34 : 0.22))
                                .overlay(Ellipse().stroke(chargeGlow ? Color.orange : tierRim, lineWidth: pose.star >= 3 ? 2.6 : (pose.star == 2 ? 2.0 : 1.4)))
                                .frame(width: h * 0.80, height: h * 0.25)
                                .offset(y: -3)
                            if pose.star >= 3 {
                                Ellipse()
                                    .stroke(Color.yellow.opacity(0.75), lineWidth: 1.5)
                                    .frame(width: h * 0.94, height: h * 0.30)
                                    .offset(y: -2)
                            }
                        }
                        HD2DMonster(
                            id: pose.species,
                            height: h,
                            mirrored: pose.facing > 0,
                            hurtAt: pose.lastHurtAt,
                            attackAt: minionAlive ? pose.actionAt : nil
                        )
                        .rotationEffect(.degrees(minionAlive ? runTilt : 0), anchor: .bottom)
                        .offset(y: minionAlive ? runHopY : 0)
                        .brightness(chargeGlow ? 0.16 : 0)
                    }
                    .opacity(minionAlive ? 1.0 : 0.30)
                    .grayscale(minionAlive ? 0 : 0.85)

                    if minionAlive && curMHP < maxMHP {
                        let mBarW: CGFloat = max(48, 66 * pose.scale)
                        let frac = CGFloat(curMHP) / CGFloat(max(1, maxMHP))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.68)).frame(width: mBarW, height: 4.5)
                            Capsule()
                                .fill(frac > 0.4 ? Color.mint : Color.orange)
                                .frame(width: max(0, mBarW * frac), height: 4.5)
                        }
                    }

                    // Role + Ownership + Star Tier + Combat Power Pill
                    HStack(spacing: 3) {
                        Circle()
                            .fill(teamColor)
                            .frame(width: 6, height: 6)
                        Text(badgeGlyph)
                            .font(.system(size: 8.5))
                        Text(pose.ownerName)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Text(starsText)
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(pose.star >= 3 ? MiniGamePalette.goldBright : (pose.star == 2 ? .cyan : .yellow))
                        Text("⚔\(pose.power)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color.black.opacity(0.78), in: Capsule())
                    .overlay(Capsule().stroke(tierRim, lineWidth: pose.star >= 3 ? 1.8 : 1.1))
                    .opacity(minionAlive ? 1.0 : 0.45)
                }
                .position(x: drawX, y: drawY - h * 0.42)
                .zIndex(Double(drawY))
            }
        }

        // 2. Multi-Species Mob Wave Actors
        ForEach(choreographer.mobs) { mob in
            let laneScale: CGFloat = battle.lanes.count >= 3 ? 0.74 : (battle.lanes.count == 2 ? 0.86 : 0.94)
            let h = 84 * laneScale
            VStack(spacing: 2) {
                if !mob.dead {
                    if mob.isIntruder {
                        Text("💥空降!")
                            .font(.system(size: 8.5, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.red.opacity(0.92), in: Capsule())
                            .overlay(Capsule().stroke(Color.yellow, lineWidth: 1))
                    }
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
                        mirrored: mob.facing > 0,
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
                let bPos = choreographer.bossPositions[lane.laneIndex] ?? CGPoint(x: 960, y: 565)
                let isRightMirror = battle.kind == .standardWave && battle.lanes.count == 2 && lane.laneIndex == 1
                let bossH: CGFloat = {
                    if battle.kind == .finalBoss { return 360 }
                    if battle.kind == .teamShowdown { return 185 }
                    if battle.lanes.count >= 3 { return 175 }
                    if battle.lanes.count == 2 { return 225 }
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
                            mirrored: isRightMirror,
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
            if lane.shieldActive || lane.shieldQuizScore > 0 {
                let target = max(2, lane.shieldQuizTarget)
                let frac = min(1.0, max(0.0, CGFloat(lane.shieldQuizScore) / CGFloat(target)))
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.shield.fill")
                            .font(.system(size: compact ? 9 : 11))
                            .foregroundStyle(.cyan)
                        Text("破盾 \(lane.shieldQuizScore)/\(target)")
                            .font(.system(size: compact ? 9.5 : 11.5, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                        Spacer()
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.65))
                            Capsule()
                                .fill(LinearGradient(colors: [.purple, .cyan], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(lane.shieldQuizScore > 0 ? 4 : 0, geo.size.width * frac))
                        }
                    }
                    .frame(height: compact ? 5 : 7)
                }
            }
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
                    Text("⚔️ \(battle?.stage ?? state.currentStage)/\(state.config.totalStages)")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .monospacedDigit()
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

                    if let battle, !battle.finished {
                        battleTimerPill(battle: battle)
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
                    Text("⚔️ \(battle?.stage ?? state.currentStage)/\(state.config.totalStages)")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(MiniGamePalette.goldBright)

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2)).frame(width: 210, height: 18)
                        Capsule()
                            .fill(LinearGradient(colors: [MiniGamePalette.goldBright, .orange], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(12, 210 * min(1.0, CGFloat(total) / CGFloat(max(1, goal)))), height: 18)
                    }

                    Text("\(total) / \(goal)")
                        .font(.system(size: 21, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Text("👑 \(crowns)/\(state.heroes.count)")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 1.0, green: 0.90, blue: 0.45))

                    if let battle, !battle.finished {
                        battleTimerPill(battle: battle)
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 7)
                .background(.black.opacity(0.68), in: Capsule())
                .overlay(Capsule().stroke(MiniGamePalette.gold.opacity(0.8), lineWidth: 1.5))
            }
            Spacer()
        }
        .frame(height: 50)
    }

    private func battleTimerPill(battle: AutoChessBattleState) -> some View {
        let paused = battle.lanes.contains { !$0.completed && !$0.failed && $0.shieldActive }
        let secs = max(0, Int(battle.timeRemaining.rounded(.up)))
        let eval = AutoChessEngine.timeGradeAndBonus(remaining: battle.timeRemaining, limit: battle.timeLimit)
        let urgent = !paused && secs <= 15
        let tint: Color = paused ? .purple : (urgent ? .red : (eval.grade == "S" ? Color(red: 0.96, green: 0.72, blue: 0.14) : Color(red: 0.24, green: 0.72, blue: 0.50)))
        return HStack(spacing: 5) {
            Image(systemName: paused ? "pause.circle.fill" : "timer")
            Text("\(secs)s")
                .monospacedDigit()
            Text("\(eval.grade) +\(eval.bonus)")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .padding(.horizontal, 6).padding(.vertical, 1.5)
                .background(Color.black.opacity(0.32), in: Capsule())
        }
        .font(.system(size: 14, weight: .black, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(tint.opacity(0.92), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.55), lineWidth: 1))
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

// MARK: - Bank Quiz Card Overlay on TV (Styled 1:1 with native `MeadowQuizCard`, supports Tab compact toggle!)

struct AutoChessQuizTVCard: View {
    let question: QuizQuestion
    let stars: Int
    let showAnswer: Bool
    var headerTitle: String = "破盾验收题"
    var startedAt: Date = Date()
    var timerDuration: Int? = nil
    var timerStartedAt: Date? = nil
    var progressBar: AutoChessQuizProgressSnapshot? = nil
    @ObservedObject private var layout = QuizCardLayout.shared

    private static let panelBG = Color(red: 0.95, green: 0.98, blue: 0.98)
    private static let ink = Color(red: 0.09, green: 0.25, blue: 0.31)
    private static let muted = Color(red: 0.30, green: 0.41, blue: 0.46)
    private static let gold = Color(red: 0.74, green: 0.52, blue: 0.12)
    private static let primary = Color(red: 0.09, green: 0.42, blue: 0.53)
    private static let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
    private static let circled = ["①", "②", "③", "④", "⑤", "⑥", "⑦", "⑧", "⑨", "⑩"]

    private var starsText: String {
        let clamped = min(3, max(1, stars))
        return String(repeating: "★", count: clamped) + String(repeating: "☆", count: 3 - clamped)
    }

    var body: some View {
        let compact = layout.compact
        ZStack {
            if !compact {
                Color(red: 0.05, green: 0.15, blue: 0.18).opacity(0.32)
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
        let rewardHint = hasBattery ? "答对 +\(scoreGain) 分 +1⚡" : "答对 +\(scoreGain) 分"

        return VStack(alignment: .leading, spacing: compact ? 10 : 18) {
            // Header row matching `MeadowQuizCard`
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: question.type == .flashcard ? "rectangle.on.rectangle.angled" : "person.3.fill")
                        .foregroundStyle(Self.gold)
                    Text("\(headerTitle) · \(question.type.title) \(starsText)")
                        .foregroundStyle(Self.ink)
                    if !compact {
                        Text("· \(rewardHint)")
                            .foregroundStyle(Self.gold)
                    }
                }
                .font(.system(size: compact ? 14 : 18, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.68)

                Spacer(minLength: 8)

                if showAnswer {
                    Text("已揭晓")
                        .font(.system(size: compact ? 15 : 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, compact ? 12 : 16)
                        .padding(.vertical, compact ? 4 : 6)
                        .background(Color.green, in: Capsule())
                } else if let dur = timerDuration, let tStart = timerStartedAt {
                    TimelineView(.periodic(from: tStart, by: 0.25)) { ctx in
                        let left = max(0, Int(ceil(Double(dur) - max(0, ctx.date.timeIntervalSince(tStart)))))
                        let label = left == 0 ? "时间到" : "\(left)s"
                        HStack(spacing: 4) {
                            Image(systemName: left == 0 ? "alarm.fill" : "timer")
                            Text(label).monospacedDigit()
                        }
                        .font(.system(size: compact ? 15 : 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, compact ? 12 : 16)
                        .padding(.vertical, compact ? 4 : 6)
                        .background(left <= 3 ? Color.red : (left <= 5 ? Color.orange : Self.primary), in: Capsule())
                    }
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "hand.tap.fill")
                        Text("手动选题 · 不计时")
                    }
                    .font(.system(size: compact ? 12.5 : 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Self.muted)
                    .padding(.horizontal, compact ? 10 : 14)
                    .padding(.vertical, compact ? 4 : 6)
                    .background(Color.white.opacity(0.75), in: Capsule())
                    .overlay(Capsule().stroke(Self.muted.opacity(0.30), lineWidth: 1))
                }
            }

            if !showAnswer, let dur = timerDuration, let tStart = timerStartedAt {
                TimelineView(.animation(minimumInterval: 0.08)) { ctx in
                    let elapsed = max(0, ctx.date.timeIntervalSince(tStart))
                    let frac = CGFloat(max(0.0, min(1.0, 1.0 - elapsed / Double(max(1, dur)))))
                    let barColor: Color = frac <= 0.30 ? .red : (frac <= 0.55 ? .orange : Color.cyan)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.10))
                            Capsule().fill(barColor).frame(width: geo.size.width * frac)
                        }
                    }
                    .frame(height: compact ? 5 : 7)
                }
            }

            if let bar = progressBar {
                let tint: Color = bar.isRevive ? .green : (bar.isShield ? .purple : .orange)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: bar.isRevive ? "heart.circle.fill" : (bar.isShield ? "bolt.shield.fill" : "gift.fill"))
                            .foregroundStyle(tint)
                        Text("\(bar.title) \(bar.currentScore)/\(bar.targetScore)")
                            .font(.system(size: compact ? 12.5 : 15, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(tint)
                        Spacer()
                        Text(bar.rewardHint)
                            .font(.system(size: compact ? 11.5 : 13.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Self.muted)
                            .lineLimit(1)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.10))
                            Capsule()
                                .fill(tint)
                                .frame(width: max(bar.currentScore > 0 ? 6 : 0, geo.size.width * bar.fraction))
                        }
                    }
                    .frame(height: compact ? 7 : 9)
                }
                .padding(.horizontal, compact ? 10 : 14)
                .padding(.vertical, compact ? 7 : 9)
                .background(Color.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.32), lineWidth: 1))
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
        .padding(compact ? 18 : 28)
        .frame(width: compact ? 470 : (question.type == .reading ? 980 : 820))
        .background(Self.panelBG.opacity(compact ? 0.95 : 0.97), in: RoundedRectangle(cornerRadius: compact ? 18 : 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 18 : 22, style: .continuous).stroke(Color.white, lineWidth: compact ? 1.8 : 2.2))
        .shadow(color: Color(red: 0.05, green: 0.14, blue: 0.18).opacity(0.28), radius: compact ? 16 : 24, y: compact ? 8 : 10)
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
                    .foregroundStyle(Self.muted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                Text(backText.isEmpty ? "（口头核对）" : backText)
                    .font(.system(size: compact ? 38 : 66, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(red: 0.11, green: 0.58, blue: 0.28))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.4)
            } else {
                Text(question.prompt)
                    .font(.system(size: compact ? (isSentence ? 28 : 44) : (isSentence ? 46 : 72), weight: .heavy, design: .rounded))
                    .foregroundStyle(Self.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.35)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: compact ? 112 : 220)
        .padding(.horizontal, compact ? 16 : 28)
        .padding(.vertical, compact ? 14 : 24)
        .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: compact ? 16 : 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: compact ? 16 : 24, style: .continuous).stroke(Color.white, lineWidth: 2))
    }

    @ViewBuilder
    private func choiceContent(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            Text(question.prompt)
                .font(.system(size: compact ? 21 : 31, weight: .bold, design: .rounded))
                .foregroundStyle(Self.ink)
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
                                .background(isRight ? Color(red: 0.13, green: 0.62, blue: 0.30) : Self.primary, in: Circle())
                            Text(opt)
                                .font(.system(size: compact ? 17 : 24, weight: .semibold, design: .rounded))
                                .foregroundStyle(Self.ink)
                                .lineLimit(2)
                                .minimumScaleFactor(0.6)
                            Spacer(minLength: 4)
                            if isRight {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: compact ? 18 : 24))
                                    .foregroundStyle(Color(red: 0.13, green: 0.62, blue: 0.30))
                            }
                        }
                        .padding(.horizontal, compact ? 10 : 14)
                        .padding(.vertical, compact ? 9 : 13)
                        .background(
                            (isRight ? Color.green.opacity(0.18) : Color.white.opacity(0.72)),
                            in: RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: compact ? 11 : 15, style: .continuous)
                                .stroke(isRight ? Color(red: 0.13, green: 0.62, blue: 0.30) : Color.white.opacity(0.95), lineWidth: isRight ? 2.2 : 1.2)
                        )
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
                .foregroundStyle(showAnswer ? Color(red: 0.10, green: 0.45, blue: 0.25) : Self.ink)
                .fixedSize(horizontal: false, vertical: true)
            if question.parts.count == 1, let part = question.parts.first, part.options.count >= 2 {
                FlowRow(spacing: 10) {
                    ForEach(Array(part.options.enumerated()), id: \.offset) { idx, opt in
                        let isRight = showAnswer && idx == part.answer
                        let letter = idx < Self.letters.count ? Self.letters[idx] : "\(idx + 1)"
                        Text("\(letter). \(opt)")
                            .font(.system(size: compact ? 16 : 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(isRight ? .white : Self.ink)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(isRight ? Color(red: 0.13, green: 0.62, blue: 0.30) : Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(compact ? 12 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private func readingContent(compact: Bool) -> some View {
        let passageView = Text(question.passage ?? question.prompt)
            .font(.system(size: compact ? 14 : 20, weight: .medium))
            .foregroundStyle(Self.ink)
            .lineSpacing(compact ? 3 : 5)
            .padding(compact ? 10 : 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.60), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

        let qsView = VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(question.parts.enumerated()), id: \.offset) { idx, part in
                let right = part.options.indices.contains(part.answer) ? part.options[part.answer] : ""
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(idx + 1). \(part.prompt ?? "")")
                        .font(.system(size: compact ? 13 : 18, weight: .bold))
                        .foregroundStyle(Self.ink)
                    if showAnswer && !right.isEmpty {
                        Text("✓ \(right)")
                            .font(.system(size: compact ? 12.5 : 17, weight: .heavy))
                            .foregroundStyle(Color(red: 0.13, green: 0.62, blue: 0.30))
                    }
                }
            }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.60), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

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

// MARK: - Post-Battle Victory & Remaining-Time Speed Bonus Settlement Card

private struct AutoChessBattleSummaryOverlay: View {
    let engine: AutoChessEngine
    let summary: AutoChessBattleSummary

    var body: some View {
        let gradeColor: Color = {
            if summary.defeated { return Color(red: 0.78, green: 0.24, blue: 0.24) }
            switch summary.clearGrade {
            case "S": return Color(red: 0.95, green: 0.68, blue: 0.10)
            case "A": return Color(red: 0.24, green: 0.68, blue: 0.44)
            case "B": return Color(red: 0.24, green: 0.52, blue: 0.88)
            default: return Color(red: 0.52, green: 0.54, blue: 0.60)
            }
        }()
        let headline: String = {
            if summary.defeated {
                return "⚔️ 第 \(summary.stage) 关 · 未通关"
            }
            if summary.timedOut {
                return "⏱ 第 \(summary.stage) 关"
            }
            if engine.state.config.mode.isTeamMode, let winTeam = summary.winningTeamIndex {
                return "🏆 \(AutoChessTeamTheme.badge(for: winTeam)) \(AutoChessTeamTheme.name(for: winTeam)) · 第 \(summary.stage) 关"
            }
            return "🏆 第 \(summary.stage) 关"
        }()
        let topBonus = summary.timeBonusPoints.values.max() ?? 0

        ZStack {
            Color.black.opacity(0.56)
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [gradeColor, gradeColor.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 64, height: 64)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                            .shadow(color: gradeColor.opacity(0.5), radius: 10)
                        Text(summary.clearGrade)
                            .font(.system(size: 36, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline)
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(GameTheme.ink)
                        HStack(spacing: 10) {
                            Label("\(summary.timeRemaining)s / \(summary.timeLimit)s", systemImage: "timer")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(GameTheme.primary)
                            if topBonus > 0 {
                                Text("⭐ +\(topBonus)")
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9).padding(.vertical, 2.5)
                                    .background(gradeColor, in: Capsule())
                            }
                        }
                    }
                    Spacer()
                }

                if let ch = summary.postBattleChallenge {
                    let isRevive = ch.mode == .revive
                    let accent: Color = isRevive ? Color(red: 0.14, green: 0.64, blue: 0.34) : Color(red: 0.88, green: 0.52, blue: 0.12)
                    let frac = CGFloat(ch.progressFraction)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Image(systemName: isRevive ? "heart.circle.fill" : "gift.fill")
                                .foregroundStyle(accent)
                            Text("\(isRevive ? "答题复活进度" : "战后加奖进度") \(ch.accumulatedScore)/\(ch.targetScore)")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(accent)
                            Spacer()
                            Text(ch.completed ? (ch.rewardSummary ?? "已完成！") : (isRevive ? "满血复活 +35s 狂暴" : ch.rewardTier.rewardPreview))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(ch.completed ? accent : GameTheme.muted)
                                .lineLimit(1)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.10))
                                Capsule()
                                    .fill(LinearGradient(colors: isRevive ? [.green, .mint] : [.orange, .yellow], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(ch.accumulatedScore > 0 ? 8 : 0, geo.size.width * frac))
                            }
                        }
                        .frame(height: 10)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(accent.opacity(0.45), lineWidth: 1.5))
                }

                if engine.state.config.mode.isTeamMode {
                    HStack(spacing: 10) {
                        ForEach(engine.teamRankings(), id: \.teamIndex) { row in
                            let bonus = summary.timeBonusPoints[row.teamIndex] ?? 0
                            HStack(spacing: 8) {
                                Text("\(AutoChessTeamTheme.badge(for: row.teamIndex)) \(AutoChessTeamTheme.name(for: row.teamIndex))")
                                    .font(.system(size: 16, weight: .black, design: .rounded))
                                Spacer()
                                if bonus > 0 {
                                    Text("⏱ +\(bonus)")
                                        .font(.system(size: 12, weight: .black))
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(Color.white.opacity(0.22), in: Capsule())
                                }
                                Text("⭐ \(row.score)")
                                    .font(.system(size: 19, weight: .black, design: .rounded))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(AutoChessTeamTheme.color(for: row.teamIndex), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }

                // Per-Student Combat Telemetry Report (Damage / Tanking / Healing / Shield Break + MVP Badges!)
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
                        HStack(spacing: 10) {
                            Label("英雄", systemImage: "circle.fill").foregroundStyle(Color(red: 0.88, green: 0.34, blue: 0.28))
                            Label("跟班", systemImage: "circle.fill").foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.14))
                            Label("破盾", systemImage: "circle.fill").foregroundStyle(Color.purple)
                            Label("承伤", systemImage: "circle.fill").foregroundStyle(Color(red: 0.14, green: 0.56, blue: 0.76))
                        }
                        .font(.system(size: 10.5, weight: .bold))
                    }

                    ForEach(Array(rankedByDamage.enumerated()), id: \.element.id) { idx, hero in
                        let st = statsMap[hero.id] ?? AutoChessHeroBattleStats(studentID: hero.id)
                        let tColor = engine.state.config.mode.isTeamMode
                            ? AutoChessTeamTheme.color(for: hero.teamIndex)
                            : MiniGamePalette.side(idx)
                        let dmgTotal = st.totalDamage
                        let heroFrac = CGFloat(st.heroDamage) / CGFloat(maxDmg)
                        let minFrac = CGFloat(st.minionDamage) / CGFloat(maxDmg)
                        let brkFrac = CGFloat(st.shieldBreakDamage) / CGFloat(maxDmg)
                        let tankFrac = CGFloat(st.damageTaken) / CGFloat(maxTaken)

                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Text(idx == 0 ? "👑" : "#\(idx + 1)")
                                    .font(.system(size: 14, weight: .black))
                                    .frame(width: 24)
                                Circle().fill(tColor).frame(width: 9, height: 9)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        Text(hero.name)
                                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                                            .foregroundStyle(GameTheme.ink)
                                            .lineLimit(1)
                                        Text("\(hero.star)★")
                                            .font(.system(size: 11, weight: .black))
                                            .foregroundStyle(Color(red: 0.78, green: 0.52, blue: 0.08))
                                        if hero.id == topDamageID {
                                            Text("⚔️MVP")
                                                .font(.system(size: 9.5, weight: .black))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                                .background(Color(red: 0.86, green: 0.28, blue: 0.24), in: Capsule())
                                        }
                                        if hero.id == topTankID {
                                            Text("🛡️铁壁")
                                                .font(.system(size: 9.5, weight: .black))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                                .background(Color(red: 0.14, green: 0.54, blue: 0.72), in: Capsule())
                                        }
                                        if hero.id == topBreakID && hero.id != topDamageID {
                                            Text("⚡破盾")
                                                .font(.system(size: 9.5, weight: .black))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                                .background(Color.purple, in: Capsule())
                                        }
                                    }
                                    HStack(spacing: 7) {
                                        Text("⭐\(hero.personalScore)")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(GameTheme.primary)
                                        HStack(spacing: 2) {
                                            Image(systemName: "pawprint.fill").font(.system(size: 8.5))
                                            Text("\(hero.minions.count)/3").font(.system(size: 10, weight: .semibold))
                                        }
                                        .foregroundStyle(GameTheme.muted)
                                        if st.healingDone > 0 {
                                            Text("💚+\(st.healingDone)")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.green)
                                        }
                                        if st.quizAnswered > 0 {
                                            Text("✓\(st.quizCorrect)/\(st.quizAnswered)")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.purple)
                                        }
                                    }
                                }
                            }
                            .frame(width: 236, alignment: .leading)

                            // Stacked Damage Bar (Hero + Minion + Shield Break)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("⚔️ \(dmgTotal)")
                                        .font(.system(size: 11.5, weight: .black, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(Color(red: 0.78, green: 0.24, blue: 0.20))
                                    Spacer()
                                    Text("\(st.heroDamage) · \(st.minionDamage)" + (st.shieldBreakDamage > 0 ? " · \(st.shieldBreakDamage)" : ""))
                                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(GameTheme.muted)
                                }
                                GeometryReader { g in
                                    HStack(spacing: 0) {
                                        Rectangle()
                                            .fill(Color(red: 0.88, green: 0.34, blue: 0.28))
                                            .frame(width: max(st.heroDamage > 0 ? 3 : 0, g.size.width * heroFrac))
                                        Rectangle()
                                            .fill(Color(red: 0.92, green: 0.62, blue: 0.14))
                                            .frame(width: max(st.minionDamage > 0 ? 3 : 0, g.size.width * minFrac))
                                        Rectangle()
                                            .fill(Color.purple)
                                            .frame(width: max(st.shieldBreakDamage > 0 ? 3 : 0, g.size.width * brkFrac))
                                        Spacer(minLength: 0)
                                    }
                                    .background(Color.black.opacity(0.08))
                                    .clipShape(Capsule())
                                }
                                .frame(height: 8)
                            }
                            .frame(maxWidth: .infinity)

                            // Tanking / Shield Absorbed Bar
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("🛡️ \(st.damageTaken)")
                                        .font(.system(size: 11.5, weight: .black, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(Color(red: 0.10, green: 0.48, blue: 0.68))
                                    Spacer()
                                    if st.shieldAbsorbed > 0 {
                                        Text("💠\(st.shieldAbsorbed)")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(.cyan)
                                    }
                                }
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.black.opacity(0.08))
                                        Capsule()
                                            .fill(Color(red: 0.14, green: 0.56, blue: 0.76))
                                            .frame(width: max(st.damageTaken > 0 ? 4 : 0, g.size.width * tankFrac))
                                    }
                                }
                                .frame(height: 8)
                            }
                            .frame(width: 165)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(idx == 0 ? Color.yellow.opacity(0.16) : Color.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(idx == 0 ? Color.orange.opacity(0.45) : Color.black.opacity(0.06), lineWidth: 1)
                        )
                    }
                }
            }
            .padding(20)
            .frame(width: 860)
            .background(Color(red: 0.97, green: 0.99, blue: 0.99).opacity(0.97), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(gradeColor, lineWidth: 3))
            .shadow(color: .black.opacity(0.45), radius: 26, y: 12)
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

                                Button {
                                    game.openAutoChessQuizDock(context: .postBattle(mode: ch.mode), autoDraw: false)
                                } label: {
                                    Label("手选", systemImage: "hand.tap.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: accent))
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

                        if autoChess.marchActive {
                            Button {
                                autoChess.skipMarch()
                            } label: {
                                Label("跳过", systemImage: "forward.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                        } else if autoChess.prepWaterfallActive {
                            Button {
                                autoChess.skipPrepWaterfall()
                            } label: {
                                Label("跳过", systemImage: "forward.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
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

                            if let fork = forkProgress, let board {
                                let nodeMap = Dictionary(uniqueKeysWithValues: board.nodes.map { ($0.id, $0) })
                                let badges = ["①", "②", "③"]
                                let tints: [Color] = [.teal, .indigo, .orange]
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.triangle.branch")
                                        .foregroundStyle(.orange)
                                    ForEach(Array(fork.pendingBranchChoices.prefix(3).enumerated()), id: \.offset) { idx, nodeID in
                                        if let target = nodeMap[nodeID] {
                                            Button {
                                                autoChess.chooseExpeditionBranch(teamIndex: fork.teamIndex, targetNodeID: target.id)
                                            } label: {
                                                Text("\(badges[idx]) \(target.kind.icon)")
                                                    .font(.subheadline.bold())
                                            }
                                            .buttonStyle(GlassIconButtonStyle(tint: tints[idx % tints.count], prominent: true))
                                        }
                                    }
                                }
                            } else if let pending = pendingSkill {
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
                                                    Text("🦶\(ap)")
                                                        .monospacedDigit()
                                                }
                                                .font(.caption.bold())
                                            }
                                            .buttonStyle(GlassIconButtonStyle(tint: tTint, prominent: ap > 0 && !battleReady))
                                            .disabled(ap <= 0 || autoChess.isMapWalking || battleReady)

                                            Button {
                                                autoChess.grantTeamActionPoints(teamIndex: tIdx, amount: 1)
                                            } label: {
                                                Text("+1")
                                                    .font(.caption2.bold())
                                            }
                                            .buttonStyle(GlassIconButtonStyle(tint: tTint))
                                            .disabled(ap >= AutoChessTeamMapProgress.maxActionPoints)
                                        }
                                    }

                                    Button {
                                        autoChess.enterBattle(stage: nextStage)
                                    } label: {
                                        Label("\(rollsNow)/\(rollsGoal)", systemImage: "flame.fill")
                                            .monospacedDigit()
                                    }
                                    .buttonStyle(GlassIconButtonStyle(tint: .red, prominent: battleReady))

                                    Button {
                                        autoChess.rerollExpeditionMap()
                                    } label: {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                    }
                                    .buttonStyle(GlassIconButtonStyle())
                                    .disabled(autoChess.isMapWalking)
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

                        Button {
                            autoChess.openWheel()
                        } label: {
                            Label("转盘", systemImage: "chart.pie.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .orange))

                        Button {
                            autoChess.showSettlement.toggle()
                        } label: {
                            Image(systemName: "trophy.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: autoChess.showSettlement ? .orange : GameTheme.primary, prominent: autoChess.showSettlement))

                        Spacer(minLength: 0)

                        Button(role: .destructive) {
                            autoChess.exitMode()
                        } label: {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .red))
                    }

                    if !waitingLanes.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(waitingLanes) { lane in
                                let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                                let progressSuffix = lane.shieldQuizTarget > 0 ? " \(lane.shieldQuizScore)/\(lane.shieldQuizTarget)" : ""
                                let label = state.config.mode.isTeamMode
                                    ? "\(AutoChessTeamTheme.badge(for: teamIdx)) 破盾\(progressSuffix)"
                                    : "破盾\(progressSuffix) ⇧Q"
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
                            }
                            if let firstLane = waitingLanes.first {
                                Button {
                                    game.openAutoChessQuizDock(context: .bossShield(laneIndex: firstLane.laneIndex), autoDraw: true)
                                } label: {
                                    Image(systemName: "shuffle")
                                }
                                .buttonStyle(GlassIconButtonStyle())
                                Button {
                                    game.openAutoChessQuizDock(context: .bossShield(laneIndex: firstLane.laneIndex), oralMode: true)
                                } label: {
                                    Image(systemName: "mic.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle())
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
                    Text("由老师亲自挑题，点中题目后才会投屏到 TV")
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
                            ? "\(rightCount)/\(answeredCount) 对\(firstLabel) · \(willBreak ? (willFinishBar ? "将碎盾爆发" : "推进破盾 +\(roundGain)") : "将护盾反震")"
                            : (isPostBattle
                                ? "\(rightCount)/\(answeredCount) 对\(firstLabel) · \(willBreak ? (willFinishBar ? (isRevive ? "将满血复活" : "将领高阶加奖") : "进度 +\(roundGain)") : "暂未达标")"
                                : "\(answeredCount) 人作答 · \(rightCount) 人答对\(firstLabel)"))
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
                            return willBreak ? "揭晓推进 +\(roundGain) (⏎)" : "揭晓结算 (⏎)"
                        }
                        if case .miniGame = context {
                            return "揭晓并推进 (⏎)"
                        }
                        return "揭晓并发奖 (⏎)"
                    }()
                    Label(submitTitle, systemImage: isShield ? "bolt.fill" : (isRevive ? "heart.fill" : "paperplane.fill"))
                }
                .buttonStyle(GlassIconButtonStyle(tint: ((isShield || isPostBattle) && willFinishBar) ? .green : GameTheme.primary, prominent: true))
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
struct AutoChessMiniGameLinkRibbon: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        if let eng = autoChess.engine {
            let pending = eng.state.pendingPrepQueue.count
            VStack(spacing: 6) {
                HStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "link.circle.fill")
                            .foregroundStyle(.yellow)
                        Text("自走棋联动中")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                        if pending > 0 {
                            Text("待整备 +\(pending)")
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Color.orange, in: Capsule())
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Color.black.opacity(0.62), in: Capsule())
                    .overlay(Capsule().stroke(Color.yellow.opacity(0.65), lineWidth: 1))
                }
                .padding(.top, 12)
                .padding(.trailing, 16)

                if let toast = autoChess.recentToast {
                    Text(toast.text)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 6)
                        .background(toast.tint.opacity(0.94), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1.2))
                        .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .allowsHitTesting(false)
        }
    }
}
