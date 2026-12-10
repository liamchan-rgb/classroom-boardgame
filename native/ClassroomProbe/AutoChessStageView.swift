import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport

/// Unified 1280×720 HD-2D Auto-Chess battle stage shared identically by the TV window and teacher preview.
struct AutoChessStageView: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        ZStack {
            if let eng = autoChess.engine {
                let state = eng.state
                let battle = state.activeBattle
                stageBackground(stage: state.currentStage, kind: battle?.kind ?? .standardWave, teamCount: state.config.mode.teamCount)

                VStack(spacing: 0) {
                    topHUD(engine: eng)
                        .padding(.top, 14)
                        .padding(.horizontal, 18)

                    if let battle, !battle.finished || battle.lanes.contains(where: \.completed) {
                        battleCanvas(engine: eng, battle: battle)
                    } else {
                        idleCampCanvas(engine: eng)
                    }
                }
                .frame(width: 1280, height: 720)

                // Pixel FX layer
                ForEach(autoChess.activeFX) { fx in
                    HD2DPixelFXEffect(
                        clipID: fx.clipID,
                        playedAt: fx.playedAt,
                        anchor: fx.anchor,
                        pixelScale: fx.pixelScale,
                        direction: fx.direction
                    )
                }

                // 5s Pre-Battle Auto-Prep Waterfall
                if autoChess.prepWaterfallActive {
                    AutoChessWaterfallOverlay(autoChess: autoChess)
                }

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

    // MARK: - Scene Backdrop

    @ViewBuilder
    private func stageBackground(stage: Int, kind: AutoChessBattleKind, teamCount: Int) -> some View {
        let assetName: String = {
            if kind == .teamShowdown && teamCount >= 3 { return "MiniGameSceneBrawl" }
            if kind == .finalBoss { return "SkyBattleStageWide" }
            if kind == .teamShowdown { return "MiniGameSceneArena" }
            switch stage % 4 {
            case 1: return "MiniGameSceneRace"
            case 2: return "MiniGameSceneCamp"
            case 3: return "MiniGameSceneArena"
            default: return "MiniGameSceneBoss"
            }
        }()
        ZStack {
            if let img = UIImage(named: assetName) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 1280, height: 720)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [Color(red: 0.08, green: 0.14, blue: 0.20), Color(red: 0.12, green: 0.22, blue: 0.18)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            LinearGradient(
                colors: [.black.opacity(0.32), .clear, .black.opacity(0.28)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // MARK: - Top Score & Stage HUD (y=14..64)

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
                        .background(AutoChessTeamTheme.color(for: team).opacity(0.82), in: Capsule())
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

    // MARK: - Idle Camp View (before entering battle)

    private func idleCampCanvas(engine eng: AutoChessEngine) -> some View {
        let state = eng.state
        let mvpID = eng.mvpStudentID()
        return ZStack {
            HStack(spacing: 0) {
                if !state.config.mode.isTeamMode {
                    synergyRail(synergies: eng.activeSynergies(forTeam: 0))
                        .padding(.leading, 14)
                }
                Spacer()
            }

            HStack(spacing: 28) {
                ForEach(Array(state.heroes.enumerated()), id: \.element.id) { idx, hero in
                    let isMVP = hero.id == mvpID && hero.personalScore > 0
                    heroActorCard(
                        engine: eng,
                        hero: hero,
                        index: idx,
                        vital: nil,
                        isMVP: isMVP,
                        scale: 1.0,
                        minionLimit: state.config.mode.teamCount >= 3 ? 2 : 3
                    )
                }
            }
            .padding(.horizontal, 90)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Battle Canvas Router (Solo / Parallel Lanes / Showdown / Final Boss)

    @ViewBuilder
    private func battleCanvas(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> some View {
        if battle.kind == .teamShowdown && eng.state.config.mode.isTeamMode {
            showdownView(engine: eng, battle: battle)
        } else if battle.kind == .finalBoss && eng.state.config.mode.isTeamMode {
            finalBossMultiTeamView(engine: eng, battle: battle)
        } else if eng.state.config.mode.isTeamMode && battle.lanes.count >= 2 {
            parallelLanesView(engine: eng, battle: battle)
        } else if let lane = battle.lanes.first {
            soloWideBattleView(engine: eng, lane: lane)
        }
    }

    // MARK: 1) Solo Wide Battlefield

    private func soloWideBattleView(engine eng: AutoChessEngine, lane: AutoChessLaneBattle) -> some View {
        let state = eng.state
        let mvpID = eng.mvpStudentID()
        let synergies = eng.activeSynergies(forTeam: 0)

        let backHeroes = state.heroes.enumerated().filter { AutoChessEngine.formationRow(forClass: $0.element.classID) == .back }
        let midHeroes = state.heroes.enumerated().filter { AutoChessEngine.formationRow(forClass: $0.element.classID) == .mid }
        let frontHeroes = state.heroes.enumerated().filter { AutoChessEngine.formationRow(forClass: $0.element.classID) == .front }

        return ZStack {
            HStack(spacing: 14) {
                synergyRail(synergies: synergies)
                    .padding(.leading, 14)

                // Left Half: 3-Row Formation (Back -> Mid -> Front)
                HStack(spacing: 16) {
                    formationColumn(title: "后排", heroes: backHeroes, engine: eng, lane: lane, mvpID: mvpID)
                    formationColumn(title: "中排", heroes: midHeroes, engine: eng, lane: lane, mvpID: mvpID)
                    formationColumn(title: "前排", heroes: frontHeroes, engine: eng, lane: lane, mvpID: mvpID)
                }
                .frame(width: 580, height: 590)

                Spacer(minLength: 10)

                // Right Half: Elastic Mob Waves & Giant Boss
                bossAndMobSide(engine: eng, lane: lane, compact: false)
                    .frame(width: 490, height: 560)
                    .padding(.trailing, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formationColumn(
        title: String,
        heroes: [(offset: Int, element: AutoChessHero)],
        engine eng: AutoChessEngine,
        lane: AutoChessLaneBattle,
        mvpID: String?
    ) -> some View {
        VStack(spacing: 12) {
            if !heroes.isEmpty {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(.black.opacity(0.35), in: Capsule())
            }
            ForEach(heroes, id: \.element.id) { pair in
                let hero = pair.element
                let isMVP = hero.id == mvpID && hero.personalScore > 0
                heroActorCard(
                    engine: eng,
                    hero: hero,
                    index: pair.offset,
                    vital: lane.heroVitals[hero.id],
                    isMVP: isMVP,
                    scale: 0.92,
                    minionLimit: 3
                )
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 2) 2-Team / 3-Team Parallel Lanes

    private func parallelLanesView(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> some View {
        let isThree = battle.lanes.count >= 3
        let laneH: CGFloat = isThree ? 196 : 298
        let mvpID = eng.mvpStudentID()

        return VStack(spacing: 10) {
            ForEach(battle.lanes) { lane in
                let teamIdx = lane.teamIndices.first ?? lane.laneIndex
                let teamColor = AutoChessTeamTheme.color(for: teamIdx)
                let teamHeroes = eng.state.heroes.enumerated().filter { $0.element.teamIndex == teamIdx }
                let syn = eng.activeSynergies(forTeam: teamIdx).filter { $0.tier > .none }

                HStack(spacing: 12) {
                    // Left Team Badge & Synergies
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(AutoChessTeamTheme.badge(for: teamIdx)) \(AutoChessTeamTheme.name(for: teamIdx))")
                            .font(.system(size: isThree ? 15 : 18, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        ForEach(Array(syn.prefix(3).enumerated()), id: \.offset) { _, s in
                            Text("\(s.faction.icon)\(s.totalCount) \(s.tier.title)")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(synergyTierColor(s.tier), in: Capsule())
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: 115, alignment: .leading)

                    // Team Heroes + Top 2 Visible Minions
                    HStack(spacing: isThree ? 14 : 22) {
                        ForEach(teamHeroes, id: \.element.id) { pair in
                            heroActorCard(
                                engine: eng,
                                hero: pair.element,
                                index: pair.offset,
                                vital: lane.heroVitals[pair.element.id],
                                isMVP: pair.element.id == mvpID && pair.element.personalScore > 0,
                                scale: isThree ? 0.66 : 0.84,
                                minionLimit: isThree ? 2 : 3
                            )
                        }
                    }

                    Spacer(minLength: 12)

                    // Right Enemy / Boss Target
                    bossAndMobSide(engine: eng, lane: lane, compact: true)
                        .frame(width: isThree ? 340 : 400)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(width: 1244, height: laneH)
                .background(.black.opacity(0.46), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(teamColor.opacity(lane.shieldActive ? 0.95 : 0.65), lineWidth: lane.shieldActive ? 3 : 1.5)
                )
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: 3) Mid-Lesson Showdown (2-Team Face-off / 3-Team Floating Brawl Arena)

    private func showdownView(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> some View {
        let lane = battle.lanes[0]
        let mvpID = eng.mvpStudentID()
        let teams = eng.activeTeamIndices

        return ZStack {
            if teams.count >= 3 {
                // 3-Team Triangle Arena around Central Boss / Chest
                ZStack {
                    // Center Boss & Quiz Banner
                    bossAndMobSide(engine: eng, lane: lane, compact: true)
                        .frame(width: 340, height: 260)
                        .position(x: 640, y: 265)

                    // Triangle corners: Team 0 Top-Left, Team 1 Top-Right, Team 2 Bottom-Center
                    ForEach(Array(teams.prefix(3).enumerated()), id: \.element) { idx, t in
                        let teamHeroes = eng.state.heroes.enumerated().filter { $0.element.teamIndex == t }
                        let pos: CGPoint = idx == 0
                            ? CGPoint(x: 245, y: 245)
                            : (idx == 1 ? CGPoint(x: 1035, y: 245) : CGPoint(x: 640, y: 505))
                        VStack(spacing: 4) {
                            Text("\(AutoChessTeamTheme.badge(for: t)) \(AutoChessTeamTheme.name(for: t)) · \(eng.teamScore(for: t))分")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 3)
                                .background(AutoChessTeamTheme.color(for: t), in: Capsule())
                            HStack(spacing: 12) {
                                ForEach(teamHeroes, id: \.element.id) { pair in
                                    heroActorCard(
                                        engine: eng,
                                        hero: pair.element,
                                        index: pair.offset,
                                        vital: lane.heroVitals[pair.element.id],
                                        isMVP: pair.element.id == mvpID && pair.element.personalScore > 0,
                                        scale: 0.72,
                                        minionLimit: 2
                                    )
                                }
                            }
                        }
                        .position(pos)
                    }
                }
            } else {
                // 2-Team Face-to-Face Showdown
                HStack(spacing: 16) {
                    let leftHeroes = eng.state.heroes.enumerated().filter { $0.element.teamIndex == 0 }
                    let rightHeroes = eng.state.heroes.enumerated().filter { $0.element.teamIndex == 1 }

                    VStack(spacing: 10) {
                        Text("🔴 红队军团")
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .background(AutoChessTeamTheme.color(for: 0), in: Capsule())
                        HStack(spacing: 12) {
                            ForEach(leftHeroes, id: \.element.id) { pair in
                                heroActorCard(engine: eng, hero: pair.element, index: pair.offset, vital: lane.heroVitals[pair.element.id], isMVP: pair.element.id == mvpID, scale: 0.85, minionLimit: 2)
                            }
                        }
                    }
                    .frame(width: 390)

                    bossAndMobSide(engine: eng, lane: lane, compact: true)
                        .frame(width: 360)

                    VStack(spacing: 10) {
                        Text("🔵 蓝队军团")
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .background(AutoChessTeamTheme.color(for: 1), in: Capsule())
                        HStack(spacing: 12) {
                            ForEach(rightHeroes, id: \.element.id) { pair in
                                heroActorCard(engine: eng, hero: pair.element, index: pair.offset, vital: lane.heroVitals[pair.element.id], isMVP: pair.element.id == mvpID, scale: 0.85, minionLimit: 2, mirroredHero: true)
                            }
                        }
                    }
                    .frame(width: 390)
                }
                .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 4) Final Boss Co-op Siege + Live Multi-Color Damage Tug-of-War Bar

    private func finalBossMultiTeamView(engine eng: AutoChessEngine, battle: AutoChessBattleState) -> some View {
        let lane = battle.lanes[0]
        let mvpID = eng.mvpStudentID()
        let shares = eng.damageShare(in: 0)

        return HStack(spacing: 20) {
            VStack(spacing: 10) {
                ForEach(eng.activeTeamIndices, id: \.self) { t in
                    let teamHeroes = eng.state.heroes.enumerated().filter { $0.element.teamIndex == t }
                    HStack(spacing: 12) {
                        Text("\(AutoChessTeamTheme.badge(for: t)) \(AutoChessTeamTheme.name(for: t))")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 72)
                            .padding(.vertical, 6)
                            .background(AutoChessTeamTheme.color(for: t), in: RoundedRectangle(cornerRadius: 10))
                        ForEach(teamHeroes, id: \.element.id) { pair in
                            heroActorCard(
                                engine: eng,
                                hero: pair.element,
                                index: pair.offset,
                                vital: lane.heroVitals[pair.element.id],
                                isMVP: pair.element.id == mvpID && pair.element.personalScore > 0,
                                scale: 0.72,
                                minionLimit: 2
                            )
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.38), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .frame(width: 680)
            .padding(.leading, 22)

            VStack(spacing: 14) {
                bossAndMobSide(engine: eng, lane: lane, compact: false)

                // Real-time 2/3-color Damage Share Tug-of-War Bar
                VStack(spacing: 6) {
                    HStack {
                        Text("终极伤害占比拔河")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(MiniGamePalette.goldBright)
                        Spacer()
                        ForEach(eng.activeTeamIndices, id: \.self) { t in
                            let pct = Int(((shares[t] ?? 0) * 100).rounded())
                            Text("\(AutoChessTeamTheme.badge(for: t)) \(pct)%")
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    }
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            ForEach(eng.activeTeamIndices, id: \.self) { t in
                                let ratio = max(0.05, shares[t] ?? (1.0 / Double(max(1, eng.activeTeamIndices.count))))
                                Rectangle()
                                    .fill(AutoChessTeamTheme.color(for: t))
                                    .frame(width: max(8, (geo.size.width - 4) * CGFloat(ratio)))
                            }
                        }
                        .clipShape(Capsule())
                    }
                    .frame(height: 16)
                }
                .padding(12)
                .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(MiniGamePalette.gold.opacity(0.6), lineWidth: 1.2))
            }
            .frame(width: 520)
            .padding(.trailing, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Reusable Actor & Boss Components

    private func heroActorCard(
        engine eng: AutoChessEngine,
        hero: AutoChessHero,
        index: Int,
        vital: AutoChessHeroBattleVital?,
        isMVP: Bool,
        scale: CGFloat,
        minionLimit: Int,
        mirroredHero: Bool = false
    ) -> some View {
        let student = autoChess.heroStudent(for: hero, index: index)
        let starScale: CGFloat = 1.0 + CGFloat(hero.star - 1) * 0.07
        let teamColor = eng.state.config.mode.isTeamMode
            ? AutoChessTeamTheme.color(for: hero.teamIndex)
            : MiniGamePalette.side(index)
        let pulse = autoChess.heroActionPulse[hero.id]
        let alive = vital?.alive ?? true
        let rage = vital?.rageMark ?? hero.rageMark
        let minions = hero.visibleMinions(limit: minionLimit)
        let forgeTotal = hero.forgeLevels.values.reduce(0, +)

        return VStack(spacing: 4 * scale) {
            ZStack(alignment: .top) {
                // Crown / Rage / Star Halo
                HStack(spacing: 3) {
                    if hero.reachedPersonalGoal || isMVP {
                        Text("👑").font(.system(size: 16 * scale))
                    }
                    if rage {
                        Text("🔥蓄怒")
                            .font(.system(size: 11 * scale, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6 * scale).padding(.vertical, 2)
                            .background(Color.red, in: Capsule())
                    }
                    if hero.batteries > 0 {
                        Text("⚡×\(hero.batteries)")
                            .font(.system(size: 11 * scale, weight: .black))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 5 * scale).padding(.vertical, 1)
                            .background(Color.yellow, in: Capsule())
                    }
                }
                .offset(y: -10 * scale)

                HD2DBattleHero(
                    student: student,
                    height: 124 * scale * starScale,
                    mirrored: mirroredHero,
                    action: alive ? (pulse?.action ?? .ready) : .hurt,
                    actionAt: pulse?.at,
                    ringColor: hero.star >= 5 ? .yellow : teamColor
                )
                .opacity(alive ? 1.0 : 0.45)
                .grayscale(alive ? 0 : 0.7)
            }

            // Hero HP + Shield + Nameplate
            VStack(spacing: 2 * scale) {
                if let vital {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.65)).frame(width: 96 * scale, height: 7 * scale)
                        Capsule()
                            .fill(alive ? Color.green : Color.red)
                            .frame(width: max(0, 96 * scale * CGFloat(vital.hp) / CGFloat(max(1, vital.maxHP))), height: 7 * scale)
                    }
                }
                HStack(spacing: 4) {
                    Text(hero.name)
                        .font(.system(size: 12 * scale, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text("★\(hero.personalScore)")
                        .font(.system(size: 11 * scale, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldBright)
                    if forgeTotal > 0 {
                        Text("+\(forgeTotal)")
                            .font(.system(size: 10 * scale, weight: .black))
                            .foregroundStyle(.cyan)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8 * scale).padding(.vertical, 3 * scale)
                .background(.black.opacity(0.72), in: Capsule())
                .overlay(Capsule().stroke(teamColor, lineWidth: 1.4))
            }

            // Minion Squad Badges
            if !minions.isEmpty {
                HStack(spacing: 6 * scale) {
                    ForEach(minions) { m in
                        let mScale: CGFloat = m.star == 3 ? 1.15 : (m.star == 2 ? 0.92 : 0.72)
                        VStack(spacing: 1) {
                            HD2DMonster(id: m.species, height: 52 * scale * mScale, mirrored: !mirroredHero)
                            Text("\(m.star)★" + (m.enhanceLevel > 0 ? "+\(m.enhanceLevel)" : ""))
                                .font(.system(size: 9 * scale, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(teamColor.opacity(0.9), in: Capsule())
                        }
                    }
                }
            }
        }
    }

    private func bossAndMobSide(engine eng: AutoChessEngine, lane: AutoChessLaneBattle, compact: Bool) -> some View {
        let showingMob = lane.mobHP > 0
        let title = showingMob ? "杂兵潮 第 \(lane.waveIndex)/\(lane.totalWaves) 波" : lane.bossName
        let curHP = showingMob ? lane.mobHP : lane.bossHP
        let maxHP = showingMob ? lane.mobMaxHP : lane.bossMaxHP
        let spriteID = showingMob ? "slime" : lane.bossSpecies
        let hurtAt = autoChess.monsterHitPulse[lane.laneIndex]
        let castAt = autoChess.monsterCastPulse[lane.laneIndex]

        return VStack(spacing: compact ? 6 : 12) {
            if lane.completed {
                Label("本线已击穿！", systemImage: "checkmark.seal.fill")
                    .font(.system(size: compact ? 18 : 26, weight: .black, design: .rounded))
                    .foregroundStyle(.yellow)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.black.opacity(0.72), in: Capsule())
            } else {
                // Boss HP & Shield Bar
                VStack(spacing: 5) {
                    HStack {
                        Text(title)
                            .font(.system(size: compact ? 14 : 18, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(curHP) / \(maxHP)")
                            .font(.system(size: compact ? 13 : 16, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MiniGamePalette.goldBright)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.72))
                            Capsule()
                                .fill(showingMob ? Color.orange : Color.red)
                                .frame(width: max(0, geo.size.width * CGFloat(curHP) / CGFloat(max(1, maxHP))))

                            // Lock-threshold ticks
                            if !showingMob {
                                ForEach(Array(lane.shieldThresholds.enumerated()), id: \.offset) { _, th in
                                    Rectangle()
                                        .fill(Color.yellow)
                                        .frame(width: 2, height: geo.size.height)
                                        .offset(x: geo.size.width * CGFloat(th))
                                }
                            }
                        }
                        .clipShape(Capsule())
                    }
                    .frame(height: compact ? 12 : 16)

                    if lane.shieldActive {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.shield.fill")
                            Text("⚡ 答题破盾！（锁血护盾 \(lane.shieldHP)/\(lane.shieldMaxHP)）")
                        }
                        .font(.system(size: compact ? 13 : 16, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.purple.opacity(0.92), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow, lineWidth: 1.5))
                    }
                }
                .padding(compact ? 8 : 12)
                .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))

                ZStack {
                    HD2DMonster(
                        id: spriteID,
                        height: compact ? 110 : 210,
                        mirrored: false,
                        hurtAt: hurtAt,
                        castAt: castAt,
                        dead: lane.completed
                    )
                    if lane.shieldActive {
                        Circle()
                            .stroke(LinearGradient(colors: [.cyan, .purple, .yellow], startPoint: .top, endPoint: .bottom), lineWidth: 4)
                            .fill(Color.purple.opacity(0.16))
                            .frame(width: compact ? 105 : 195, height: compact ? 105 : 195)
                    }
                }
            }
        }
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
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.45), lineWidth: 1))
            }
            Spacer()
        }
        .padding(.top, 12)
    }

    private func synergyTierColor(_ tier: AutoChessSynergyTier) -> Color {
        switch tier {
        case .none: return Color.black.opacity(0.45)
        case .bronze: return Color(red: 0.65, green: 0.40, blue: 0.20)
        case .silver: return Color(red: 0.42, green: 0.52, blue: 0.66)
        case .gold: return Color(red: 0.88, green: 0.60, blue: 0.08)
        case .prismatic: return Color(red: 0.64, green: 0.28, blue: 0.92)
        }
    }
}

// MARK: - Pre-Battle 5s Prep Waterfall Overlay

private struct AutoChessWaterfallOverlay: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        let phaseTitle = ["01 · 跟班空降入列", "02 · 自动三合一 & 升星进化", "03 · 自动穿戴锻造 & 羁绊点亮"][min(2, max(0, autoChess.prepWaterfallStep))]
        let visibleEvents = autoChess.prepWaterfallEvents.filter { $0.phase.rawValue <= autoChess.prepWaterfallStep }

        ZStack {
            Color.black.opacity(0.58)
            VStack(spacing: 16) {
                Text("⚡ 战前全自动整备瀑布流")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(MiniGamePalette.goldBright)
                Text(phaseTitle)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(GameTheme.primary, in: Capsule())

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(visibleEvents.suffix(7)) { ev in
                        HStack(spacing: 10) {
                            Image(systemName: ev.phase == .drop ? "arrow.down.circle.fill" : (ev.phase == .evolve ? "sparkles" : "shield.lefthalf.filled"))
                                .foregroundStyle(.yellow)
                            Text(ev.summary)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(width: 660)
            }
            .padding(28)
        }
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
                // Row 1: Primary stage & mode controls
                HStack(spacing: 8) {
                    Button {
                        onGoBook()
                    } label: {
                        Label("📖 回到绘本", systemImage: "book.pages.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))

                    if autoChess.prepWaterfallActive {
                        Button {
                            autoChess.skipPrepWaterfall()
                        } label: {
                            Label("跳过整备", systemImage: "forward.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                    } else if activeBattle == nil || activeBattle?.finished == true {
                        let nextStage = activeBattle?.finished == true ? state.currentStage : state.currentStage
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
                        Label("自动演武中…", systemImage: "sparkles")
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

                // Row 2: Shield-break Quiz Console (when any lane is locked on Boss shield)
                if let lane = waitingLanes.first {
                    shieldQuizConsole(lane: lane, state: state)
                } else {
                    // Quick feed strip outside shield lock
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

                // Per-student quick right/wrong toggles + confirm button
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
