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

                // Subtle grounded front / mid / back tactical row lanes (standard & final boss)
                if let battle, battle.kind != .teamShowdown {
                    formationRowGuides(battle: battle)
                        .zIndex(180)
                }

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

    /// Bold HD-2D territory turf washes, zone ribbons, and substantial rune-stone dividing pillars flanked by dual team rims.
    @ViewBuilder
    private func teamTerritoryAndDividers(battle: AutoChessBattleState, theme: MeadowMapTheme, now: Date) -> some View {
        let t = now.timeIntervalSinceReferenceDate
        let pulse = 0.72 + 0.28 * abs(sin(t * 3.8))
        let laneCount = battle.lanes.count
        let pillarAsset = theme == .skyIsland ? "SkyMarblePillar" : "MapPropRuinedPillar"
        let accentAsset = theme == .skyIsland ? "SkyCrystalCluster" : "MiniGameBrazier"

        ZStack {
            // 1. Per-team territory atmospheric turf washes, upper horizon stripe & frost/giant tactical tints
            ForEach(battle.lanes) { lane in
                let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                let teamColor = AutoChessTeamTheme.color(for: teamIdx)
                let zoneRect: CGRect = {
                    if laneCount == 2 {
                        return lane.laneIndex == 0
                            ? CGRect(x: 0, y: 0, width: 640, height: 720)
                            : CGRect(x: 640, y: 0, width: 640, height: 720)
                    }
                    let w: CGFloat = 1280.0 / 3.0
                    return CGRect(x: CGFloat(lane.laneIndex) * w, y: 0, width: w, height: 720)
                }()
                let isChilled = lane.chillRemaining > 0
                let isGiant = lane.giantBoostRemaining > 0

                // Soft team ground tint (keeps HD-2D scenery lush while unmistakably marking ownership)
                LinearGradient(
                    colors: [
                        .clear,
                        teamColor.opacity(0.08),
                        teamColor.opacity(0.18),
                        teamColor.opacity(0.22)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: zoneRect.width, height: 420)
                .position(x: zoneRect.midX, y: 495)

                // Frost Freeze debuff icy territory wash
                if isChilled {
                    LinearGradient(
                        colors: [.clear, Color.cyan.opacity(0.22), Color(red: 0.45, green: 0.88, blue: 1.0).opacity(0.32)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(width: zoneRect.width - 12, height: 370)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.cyan.opacity(0.75 * pulse), style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                    )
                    .position(x: zoneRect.midX, y: 475)
                }

                // Giant Potion warm golden aura along bottom edge of turf
                if isGiant {
                    LinearGradient(
                        colors: [.clear, Color.yellow.opacity(0.14), Color.orange.opacity(0.24)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(width: zoneRect.width - 12, height: 340)
                    .position(x: zoneRect.midX, y: 485)
                }

                // Crisp horizontal colored territory border band just under the upper grass edge
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [teamColor.opacity(0.25), teamColor.opacity(0.88), teamColor.opacity(0.88), teamColor.opacity(0.25)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: zoneRect.width - (laneCount == 2 ? 48 : 34), height: 4)
                    .shadow(color: teamColor.opacity(0.65), radius: 5)
                    .position(x: zoneRect.midX, y: 294)

                // Team Zone Pennant Badge (immediately anchors Red / Blue / Yellow turf at classroom distance)
                let labelX: CGFloat = {
                    if laneCount == 2 {
                        return lane.laneIndex == 0 ? 116 : 1164
                    }
                    return zoneRect.minX + 68
                }()
                HStack(spacing: 4) {
                    Text(AutoChessTeamTheme.badge(for: teamIdx))
                        .font(.system(size: laneCount == 2 ? 11 : 10))
                    Text("\(AutoChessTeamTheme.name(for: teamIdx))阵地")
                        .font(.system(size: laneCount == 2 ? 12 : 10.5, weight: .black, design: .rounded))
                    if isChilled {
                        Text("❄\(Int(ceil(lane.chillRemaining)))s")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(.cyan)
                    } else if isGiant {
                        Text("🍄\(Int(ceil(lane.giantBoostRemaining)))s")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(.yellow)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, laneCount == 2 ? 10 : 7)
                .padding(.vertical, 3)
                .background(
                    LinearGradient(
                        colors: [teamColor.opacity(0.92), teamColor.opacity(0.68)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().stroke(Color.white.opacity(0.82), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.55), radius: 4, y: 2)
                .position(x: labelX, y: 274)
            }

            // 2. Substantial Physical Rune-Stone Dividing Barriers (widen + flare brightly when crossed!)
            let dividerCount = max(1, laneCount - 1)
            ForEach(0..<dividerCount, id: \.self) { divIdx in
                let baseX = AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: laneCount)
                let leftTeam = battle.lanes[divIdx].teamIndices.first ?? divIdx
                let rightTeam = battle.lanes[min(laneCount - 1, divIdx + 1)].teamIndices.first ?? (divIdx + 1)
                let leftColor = AutoChessTeamTheme.color(for: leftTeam)
                let rightColor = AutoChessTeamTheme.color(for: rightTeam)
                let flashFrac: CGFloat = {
                    guard let fAt = choreographer.barrierFlashAt[divIdx] else { return 0 }
                    let age = now.timeIntervalSince(fAt)
                    guard age >= 0 && age < 0.75 else { return 0 }
                    return CGFloat(1.0 - age / 0.75)
                }()
                let jitterX: CGFloat = flashFrac > 0 ? CGFloat(sin(t * 58)) * 3.2 * flashFrac : 0
                let dx = baseX + jitterX
                let wallW: CGFloat = laneCount == 2 ? 32 : 22
                let wallH: CGFloat = 392
                let wallMidY: CGFloat = 428

                ZStack {
                    // Wide drop shadow anchoring the dividing stone border firmly onto the terrain
                    Rectangle()
                        .fill(Color.black.opacity(0.52))
                        .frame(width: wallW + 14, height: wallH)
                        .blur(radius: 4)

                    // Beveled vertical rune-stone / obsidian border corridor
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.12, green: 0.11, blue: 0.15).opacity(0.92),
                                    Color(red: 0.27, green: 0.25, blue: 0.30).opacity(0.94),
                                    Color(red: 0.18, green: 0.16, blue: 0.21).opacity(0.94),
                                    Color(red: 0.10, green: 0.09, blue: 0.13).opacity(0.92)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: wallW, height: wallH)

                    // Repeating diagonal glowing chevron rune seals embedded in the barrier floor
                    VStack(spacing: 16) {
                        ForEach(0..<14, id: \.self) { _ in
                            Image(systemName: "diamond.fill")
                                .font(.system(size: laneCount == 2 ? 9 : 7))
                                .foregroundStyle(
                                    flashFrac > 0.05
                                        ? Color.white
                                        : MiniGamePalette.goldBright.opacity(0.55 + 0.35 * pulse)
                                )
                        }
                    }

                    // Dual adjacent team glowing edge rims framing left vs right territory clearly
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(leftColor)
                            .frame(width: laneCount == 2 ? 3.8 : 3.0, height: wallH)
                            .shadow(color: leftColor, radius: 6)
                        Spacer()
                        Rectangle()
                            .fill(rightColor)
                            .frame(width: laneCount == 2 ? 3.8 : 3.0, height: wallH)
                            .shadow(color: rightColor, radius: 6)
                    }
                    .frame(width: wallW)

                    // Vertical energy beam flare extending skyward when a monster or gadget smashes across!
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, Color.yellow.opacity(0.42 + 0.58 * flashFrac), Color.white.opacity(0.55 + 0.45 * flashFrac), Color.yellow.opacity(0.38 + 0.58 * flashFrac), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: (laneCount == 2 ? 4 : 2.5) + flashFrac * 12, height: wallH + 64)
                        .shadow(color: flashFrac > 0 ? .white : .orange, radius: 8 + flashFrac * 14)

                    if flashFrac > 0.08 {
                        Circle()
                            .stroke(Color.white.opacity(Double(flashFrac) * 0.92), lineWidth: 3.5)
                            .frame(width: 44 + (1.0 - flashFrac) * 96, height: 44 + (1.0 - flashFrac) * 96)
                            .offset(y: -44)
                    }
                }
                .mask(
                    LinearGradient(
                        colors: [.clear, .white, .white, .white, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .position(x: dx, y: wallMidY)

                // Top & bottom real HD-2D stone/marble pillars + flickering braziers/crystals anchoring the divider!
                let pillarH: CGFloat = laneCount == 2 ? 78 : 58
                let accentH: CGFloat = laneCount == 2 ? 48 : 36
                if let pImg = UIImage(named: pillarAsset) {
                    Image(uiImage: pImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: pillarH)
                        .shadow(color: .black.opacity(0.55), radius: 5, y: 3)
                        .position(x: dx, y: 298)
                    Image(uiImage: pImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: pillarH * 1.05)
                        .shadow(color: .black.opacity(0.6), radius: 6, y: 3)
                        .position(x: dx, y: 568)
                }
                if let aImg = UIImage(named: accentAsset) {
                    Image(uiImage: aImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: accentH)
                        .position(x: dx, y: 332)
                    Image(uiImage: aImg)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: accentH)
                        .position(x: dx, y: 544)
                }

                // Bold Duel Crest crowning each dividing barrier
                if laneCount == 2 {
                    ZStack {
                        Circle()
                            .fill(MiniGamePalette.goldBright.opacity(0.28 * pulse + 0.45 * flashFrac))
                            .frame(width: 74, height: 74)
                        Circle()
                            .fill(LinearGradient(colors: [leftColor, rightColor], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 56, height: 56)
                            .overlay(Circle().stroke(MiniGamePalette.goldBright, lineWidth: 3))
                            .shadow(color: .black.opacity(0.6), radius: 8, y: 3)
                        Text("VS")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .scaleEffect(1.0 + flashFrac * 0.22)
                    .position(x: dx, y: 208)
                } else {
                    HStack(spacing: 2) {
                        Text(AutoChessTeamTheme.badge(for: leftTeam))
                        Text("⚔")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(MiniGamePalette.goldBright)
                        Text(AutoChessTeamTheme.badge(for: rightTeam))
                    }
                    .font(.system(size: 10))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.black.opacity(0.80), in: Capsule())
                    .overlay(Capsule().stroke(flashFrac > 0.1 ? Color.white : MiniGamePalette.goldBright, lineWidth: 1.6))
                    .scaleEffect(1.0 + flashFrac * 0.20)
                    .position(x: dx, y: 244)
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
                    // Faint vertical depth tick along the walkable plane (kept cleanly inside sunlit grass)
                    Path { p in
                        p.move(to: CGPoint(x: rx, y: 318))
                        p.addLine(to: CGPoint(x: rx, y: 562))
                    }
                    .stroke(entry.tint.opacity(0.28), style: StrokeStyle(lineWidth: 1.4, dash: [5, 6]))

                    // Row pill sits above the upper unit edge so foreground rocks never obscure it.
                    Text(isSolo ? entry.full : (isTwo ? entry.mid : entry.mini))
                        .font(.system(size: isSolo ? 10.5 : 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.94))
                        .padding(.horizontal, isSolo ? 8 : 5.5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.56), in: Capsule())
                        .overlay(Capsule().stroke(entry.tint.opacity(0.75), lineWidth: 1.0))
                        .position(x: rx, y: isSolo ? 306 : 316)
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
                    Text("⚔️ 第 \(battle?.stage ?? state.currentStage)/\(state.config.totalStages) 关")
                        .font(.system(size: 17, weight: .black, design: .rounded))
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

                    Text("👑 \(crowns)/\(state.heroes.count) 达标")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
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
            Text(paused ? "答题暂停 \(secs)s" : "\(secs)s")
                .monospacedDigit()
            Text("\(eval.grade)级 +\(eval.bonus)分")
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

// MARK: - Post-Battle Victory & Remaining-Time Speed Bonus Settlement Card

private struct AutoChessBattleSummaryOverlay: View {
    let engine: AutoChessEngine
    let summary: AutoChessBattleSummary

    var body: some View {
        let gradeColor: Color = {
            switch summary.clearGrade {
            case "S": return Color(red: 0.95, green: 0.68, blue: 0.10)
            case "A": return Color(red: 0.24, green: 0.68, blue: 0.44)
            case "B": return Color(red: 0.24, green: 0.52, blue: 0.88)
            default: return Color(red: 0.52, green: 0.54, blue: 0.60)
            }
        }()
        let headline: String = {
            if summary.timedOut {
                return "⏱ 第 \(summary.stage) 关 时间到 · 本场结算"
            }
            if engine.state.config.mode.isTeamMode, let winTeam = summary.winningTeamIndex {
                return "🏆 \(AutoChessTeamTheme.badge(for: winTeam)) \(AutoChessTeamTheme.name(for: winTeam)) 率先击破第 \(summary.stage) 关！"
            }
            return "🏆 第 \(summary.stage) 关 战斗大捷！"
        }()
        let topBonus = summary.timeBonusPoints.values.max() ?? 0
        let ranked = engine.state.heroes.sorted { $0.personalScore > $1.personalScore }

        ZStack {
            Color.black.opacity(0.56)
            VStack(spacing: 14) {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [gradeColor, gradeColor.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 72, height: 72)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                            .shadow(color: gradeColor.opacity(0.5), radius: 10)
                        VStack(spacing: -2) {
                            Text(summary.clearGrade)
                                .font(.system(size: 36, weight: .black, design: .rounded))
                            Text("速通评级")
                                .font(.system(size: 9, weight: .heavy))
                        }
                        .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline)
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(GameTheme.ink)
                        HStack(spacing: 10) {
                            Label("剩余时间 \(summary.timeRemaining)s / \(summary.timeLimit)s", systemImage: "timer")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(GameTheme.primary)
                            if topBonus > 0 {
                                Text("⚡ 计时加分 +\(topBonus) 分")
                                    .font(.system(size: 15, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10).padding(.vertical, 3)
                                    .background(gradeColor, in: Capsule())
                            }
                        }
                    }
                    Spacer()
                }

                if !summary.interTeamEvents.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(summary.interTeamEvents.prefix(2).enumerated()), id: \.offset) { _, ev in
                            Text(ev)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.72, green: 0.30, blue: 0.06))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                }

                if engine.state.config.mode.isTeamMode {
                    HStack(spacing: 10) {
                        ForEach(engine.teamRankings(), id: \.teamIndex) { row in
                            let bonus = summary.timeBonusPoints[row.teamIndex] ?? 0
                            HStack(spacing: 8) {
                                Text("\(AutoChessTeamTheme.badge(for: row.teamIndex)) \(AutoChessTeamTheme.name(for: row.teamIndex))")
                                    .font(.system(size: 17, weight: .black, design: .rounded))
                                Spacer()
                                if bonus > 0 {
                                    Text("+\(bonus)时间分")
                                        .font(.system(size: 12, weight: .black))
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(Color.white.opacity(0.22), in: Capsule())
                                }
                                Text("\(row.score) 分")
                                    .font(.system(size: 20, weight: .black, design: .rounded))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(AutoChessTeamTheme.color(for: row.teamIndex), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }

                // Compact Hero Scoreboard Grid (2 columns)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(Array(ranked.enumerated()), id: \.element.id) { idx, hero in
                        let bestMinion = hero.minions.max(by: { $0.star < $1.star })
                        HStack(spacing: 8) {
                            Text(idx == 0 ? "👑" : "#\(idx + 1)")
                                .font(.system(size: 15, weight: .black))
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(hero.name)
                                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                                    .foregroundStyle(GameTheme.ink)
                                Text("\(hero.star)★" + (bestMinion.map { " · 最高跟班 \($0.star)★" } ?? ""))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(GameTheme.muted)
                            }
                            Spacer()
                            Text("\(hero.personalScore) 分")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(GameTheme.primary)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(idx == 0 ? Color.yellow.opacity(0.20) : Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                Text("请老师点击下方按钮确认收下战果并继续 →")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(GameTheme.muted)
            }
            .padding(24)
            .frame(width: 760)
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
                // Priority 1: Post-battle confirmation bar so every battle has a crystal-clear confirm action!
                if let summary = autoChess.pendingBattleSummary {
                    HStack(spacing: 10) {
                        Label("🏆 第 \(summary.stage) 关结算（\(summary.clearGrade)级 · 剩 \(summary.timeRemaining)s）", systemImage: "checkmark.seal.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.orange)
                        Spacer(minLength: 4)
                        if summary.isFinalStage {
                            Button {
                                autoChess.confirmBattleSummary(action: .worldMap)
                            } label: {
                                Label("🏆 确认并开启课终荣誉榜", systemImage: "trophy.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                        } else {
                            Button {
                                autoChess.confirmBattleSummary(action: .worldMap)
                            } label: {
                                Label("✅ 确认并返回大地图", systemImage: "map.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .green, prominent: true))

                            Button {
                                autoChess.confirmBattleSummary(action: .book, onGoBook: onGoBook)
                            } label: {
                                Label("📖 确认并回绘本", systemImage: "book.pages.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))

                            Button {
                                autoChess.confirmBattleSummary(action: .nextStage)
                            } label: {
                                Label("⚔️ 直接进第 \(state.currentStage) 关", systemImage: "flame.fill")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                        }
                    }
                } else {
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
                            Label("⚡ Boss 护盾锁定 · 计时已暂停", systemImage: "bolt.shield.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(.purple)
                        } else {
                            HStack(spacing: 6) {
                                Label("演武激战中", systemImage: "sparkles")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(GameTheme.primary)
                                Picker("倍速", selection: $autoChess.battleSpeed) {
                                    Text("1×").tag(1.0)
                                    Text("1.5×").tag(1.5)
                                    Text("2×").tag(2.0)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 130)

                                if activeBattle?.kind == .standardWave && (activeBattle?.lanes.count ?? 0) >= 2 {
                                    Menu {
                                        Button("💥 拍飞一只怪砸向对面") {
                                            autoChess.triggerManualFlingMob()
                                        }
                                        Button("🎁 立刻刷新界碑盲盒") {
                                            autoChess.triggerManualBorderCrate()
                                        }
                                        Divider()
                                        ForEach(AutoChessGadgetKind.allCases, id: \.self) { gadget in
                                            Button("\(gadget.icon) \(gadget.title)") {
                                                autoChess.triggerManualGadget(gadget)
                                            }
                                        }
                                    } label: {
                                        Label("奇趣互动", systemImage: "gift.fill")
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
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(radius: 18, padding: 0)
        }
    }

    /// Mini-Game-Grade Shield-Break Quiz Console (aligned with ClassQuizPanel):
    /// Auto-draws from QuizLibrary, shows Teacher Question + Green Answer inline, supports A–D per-student choice grid
    /// OR ✓/✗ flashcard grid, inline course picker, 1-click all right/wrong, and TV reveal + shatter!
    private func shieldQuizConsole(lane: AutoChessLaneBattle, state: AutoChessState) -> some View {
        let laneHeroes = state.heroes.filter { !state.config.mode.isTeamMode || lane.teamIndices.contains($0.teamIndex) }
        let teamTitle = state.config.mode.isTeamMode
            ? "\(AutoChessTeamTheme.badge(for: lane.teamIndices.first ?? lane.laneIndex)) \(AutoChessTeamTheme.name(for: lane.teamIndices.first ?? lane.laneIndex))"
            : "全班"
        let bank = autoChess.currentQuizBank()
        let q = autoChess.activeBankQuestion
        let options = q?.parts.first?.options ?? []
        let useChoiceGrid = (q?.type == .choice || q?.type == .fill) && options.count >= 2 && (q?.parts.count ?? 1) == 1
        let letters = ["A", "B", "C", "D", "E", "F"]
        let rightCount = autoChess.quizSelectedCorrect.count
        let answeredCount = autoChess.quizSelectedCorrect.count + autoChess.quizSelectedWrong.count
        let willBreak = rightCount > 0 && rightCount * 2 >= max(1, answeredCount)

        return VStack(alignment: .leading, spacing: 8) {
            // Row 1: Header + Quiz Bank Controls
            HStack(spacing: 8) {
                Text("⚡ \(teamTitle) · 破盾题")
                    .font(.callout.bold())
                    .foregroundStyle(.purple)

                Button {
                    autoChess.drawBankQuestionForQuiz()
                } label: {
                    Label(q == nil ? "抽一题" : "换一题", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .purple))

                if !bank.isEmpty {
                    Button {
                        autoChess.quizPickerOpen.toggle()
                    } label: {
                        Label(autoChess.quizPickerOpen ? "收起题单" : "题库选题(\(bank.count))", systemImage: "list.bullet.rectangle")
                    }
                    .buttonStyle(GlassIconButtonStyle())
                }

                if q != nil {
                    Button {
                        autoChess.clearBankQuestion()
                    } label: {
                        Label("口头出题", systemImage: "mic.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle())
                }

                Picker("星级", selection: $autoChess.quizStars) {
                    Text("★").tag(1)
                    Text("★★").tag(2)
                    Text("★★★").tag(3)
                }
                .pickerStyle(.segmented)
                .frame(width: 128)

                Spacer()

                Button {
                    autoChess.markAllQuizStudents(laneHeroes: laneHeroes, correct: true)
                } label: {
                    Text("全员 ✓")
                        .font(.caption.bold())
                }
                .buttonStyle(GlassIconButtonStyle(tint: .green))

                Button {
                    autoChess.markAllQuizStudents(laneHeroes: laneHeroes, correct: false)
                } label: {
                    Text("全员 ✗")
                        .font(.caption.bold())
                }
                .buttonStyle(GlassIconButtonStyle(tint: .red))
            }

            // Row 2: Teacher-only Question Prompt + Green Correct Answer (exact ClassQuizPanel convenience!)
            if let q {
                let answers = q.parts.compactMap { part in
                    part.options.indices.contains(part.answer) ? part.options[part.answer] : nil
                }
                HStack(spacing: 10) {
                    Text("[\(q.type.title)] \(q.prompt)")
                        .font(.callout.bold())
                        .foregroundStyle(GameTheme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 6)
                    if !answers.isEmpty {
                        Label(answers.joined(separator: " / "), systemImage: "checkmark.circle.fill")
                            .font(.callout.bold())
                            .foregroundStyle(.green)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.white.opacity(0.70), in: RoundedRectangle(cornerRadius: 10))
            }

            // Optional inline scrollable course question picker (just like ClassQuizPickPanel!)
            if autoChess.quizPickerOpen && !bank.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(bank.prefix(24).enumerated()), id: \.offset) { idx, item in
                            let selected = item.prompt == q?.prompt
                            Button {
                                autoChess.pickBankQuestion(item)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("#\(idx + 1) \(item.type.title) " + String(repeating: "★", count: min(3, max(1, item.level))))
                                        .font(.caption2.bold())
                                        .foregroundStyle(selected ? .white.opacity(0.9) : GameTheme.muted)
                                    Text(item.prompt)
                                        .font(.caption.bold())
                                        .lineLimit(1)
                                        .foregroundStyle(selected ? .white : GameTheme.ink)
                                }
                                .frame(width: 170, alignment: .leading)
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(selected ? Color.purple : Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Row 3: Per-Student Grading Grid (Choice A–D buttons OR Flashcard ✓/✗ buttons, matching ClassQuizPanel!)
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(laneHeroes) { hero in
                            let isRight = autoChess.quizSelectedCorrect.contains(hero.id)
                            let isWrong = autoChess.quizSelectedWrong.contains(hero.id)
                            let picked = autoChess.quizChoices[hero.id]
                            let rightIdx = q?.parts.first?.answer ?? 0

                            HStack(spacing: 4) {
                                Text(hero.name)
                                    .font(.caption.bold())
                                    .foregroundStyle(isRight ? .green : (isWrong ? .red : GameTheme.ink))
                                if useChoiceGrid {
                                    ForEach(0..<min(4, options.count), id: \.self) { optIdx in
                                        let on = picked == optIdx
                                        let chipColor: Color = on ? (optIdx == rightIdx ? .green : .red) : Color.white.opacity(0.8)
                                        Button {
                                            autoChess.setStudentChoice(hero.id, optionIndex: optIdx)
                                        } label: {
                                            Text(letters[optIdx])
                                                .font(.caption.bold())
                                                .frame(width: 24, height: 24)
                                                .background(chipColor, in: RoundedRectangle(cornerRadius: 6))
                                                .foregroundStyle(on ? .white : GameTheme.ink)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Button {
                                        autoChess.setStudentChoice(hero.id, optionIndex: -1)
                                    } label: {
                                        Text("不会")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 5).frame(height: 24)
                                            .background(picked == -1 ? Color.red : Color.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 6))
                                            .foregroundStyle(picked == -1 ? .white : .red)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        autoChess.toggleQuizStudent(hero.id, correct: true)
                                    } label: {
                                        Text("✓ 对")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 9).padding(.vertical, 5)
                                            .background(isRight ? Color.green : Color.white.opacity(0.8), in: Capsule())
                                            .foregroundStyle(isRight ? .white : .green)
                                    }
                                    .buttonStyle(.plain)
                                    Button {
                                        autoChess.toggleQuizStudent(hero.id, correct: false)
                                    } label: {
                                        Text("✗ 错")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 9).padding(.vertical, 5)
                                            .background(isWrong ? Color.red : Color.white.opacity(0.8), in: Capsule())
                                            .foregroundStyle(isWrong ? .white : .red)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(isRight ? Color.green : (isWrong ? Color.red : Color.white), lineWidth: (isRight || isWrong) ? 1.5 : 0.8)
                            )
                        }
                    }
                }

                Button {
                    autoChess.submitShieldQuizWithReveal(laneIndex: lane.laneIndex)
                } label: {
                    Label(
                        answeredCount == 0
                            ? "请先点选对错"
                            : (willBreak ? "⚡ 揭晓并破盾(\(rightCount)/\(answeredCount))" : "揭晓并结算(\(rightCount)/\(answeredCount))"),
                        systemImage: willBreak ? "bolt.fill" : "paperplane.fill"
                    )
                }
                .buttonStyle(GlassIconButtonStyle(tint: willBreak ? .green : .purple, prominent: true))
                .disabled(answeredCount == 0 || autoChess.quizRevealing)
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
