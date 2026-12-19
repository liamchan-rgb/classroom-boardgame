import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport
import MeadowBattleSupport

// MARK: - Shared Pixel Icon Bridge for SwiftUI

struct PixelItemIconView: UIViewRepresentable {
    let itemID: String
    let item: ItemDefinition?
    let size: CGFloat

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.layer.magnificationFilter = .nearest
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.image = MeadowItemIcon.image(itemID, item: item, side: max(32, size * 2))
    }
}

// MARK: - Top Status Capsule (Spec §5.1)

struct TrialTowerTopPill: View {
    @ObservedObject var model: MiniGameModel
    let unit: CGFloat
    var isMirror: Bool = false
    var staticOverride: UIImage? = nil

    var body: some View {
        if let t = model.tower {
            let mins = t.remainingSeconds / 60
            let secs = t.remainingSeconds % 60
            let timeStr = String(format: "%d:%02d", mins, secs)
            let urgentRed = t.remainingSeconds <= 15 && !t.finished
            let urgentAmber = t.remainingSeconds <= 60 && !urgentRed && !t.finished
            let shownFloor = max(1, model.towerDisplayFloor)
            let bestShown = max(model.towerBestFloor, t.highestFloorReached)

            HStack(spacing: 12 * unit) {
                HStack(spacing: 6 * unit) {
                    Image(systemName: MiniGameModel.Kind.tower.icon)
                        .font(.system(size: 20 * unit, weight: .heavy))
                        .foregroundStyle(MiniGamePalette.goldDeep)
                    Text(t.finished ? "到达第 \(t.highestFloorReached) 层" : "第 \(shownFloor) 层")
                        .font(.system(size: 23 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.ink)
                        .contentTransition(.numericText())
                        .animation(.easeInOut(duration: 0.3), value: shownFloor)
                }

                Divider().frame(height: 18 * unit)

                HStack(spacing: 5 * unit) {
                    Image(systemName: t.paused ? "pause.circle.fill" : "timer")
                        .font(.system(size: 17 * unit, weight: .bold))
                    Text(t.finished ? "已结束" : (t.paused ? "暂停 \(timeStr)" : timeStr))
                        .monospacedDigit()
                        .font(.system(size: 20 * unit, weight: .black, design: .rounded))
                }
                .foregroundStyle(urgentRed ? .white : urgentAmber ? Color(red: 0.72, green: 0.34, blue: 0.02) : MiniGamePalette.ink)
                .padding(.horizontal, urgentRed ? 10 * unit : 4 * unit)
                .padding(.vertical, 3 * unit)
                .background(
                    Capsule().fill(urgentRed ? Color(red: 0.84, green: 0.16, blue: 0.18) : Color.clear)
                )

                Text("最高 \(bestShown) 层")
                    .font(.system(size: 16 * unit, weight: .heavy, design: .rounded))
                    .foregroundStyle(MiniGamePalette.goldDeep)
            }
            .padding(.horizontal, 20 * unit)
            .padding(.vertical, 8 * unit)
            .background(Capsule().fill(Color.white.opacity(0.88)))
            .overlay(Capsule().stroke(.white, lineWidth: 1.8 * unit))
            .shadow(color: MiniGamePalette.gold.opacity(0.28), radius: 10 * unit)
            .shadow(color: .black.opacity(0.22), radius: 8 * unit, y: 3 * unit)
        }
    }
}

// MARK: - Teacher Bottom Bar Controls (Spec §5.2)

struct TrialTowerBarControls: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: MiniGameModel

    var body: some View {
        if let t = model.tower, !t.finished {
            HStack(spacing: 6) {
                Menu {
                    Section("试炼时长") {
                        ForEach(TrialTowerDuration.allCases, id: \.rawValue) { preset in
                            Button {
                                model.setTowerDuration(preset.rawValue)
                            } label: {
                                Label(preset.title, systemImage: model.towerDurationMinutes == preset.rawValue ? "checkmark.circle.fill" : "timer")
                            }
                        }
                    }
                    if model.hasHostHero {
                        Section("参战席位") {
                            Button {
                                model.toggleHostInTower()
                            } label: {
                                Label(
                                    model.includeHostInTower ? "已计入老师参战" : "仅学生参战",
                                    systemImage: model.includeHostInTower ? "checkmark.circle.fill" : "person"
                                )
                            }
                            .disabled(t.round > 0)
                        }
                    }
                } label: {
                    Label("\(model.towerDurationMinutes)分钟", systemImage: "clock.fill")
                }
                .buttonStyle(GlassIconButtonStyle())
                .menuStyle(.button)

                Button {
                    model.toggleTowerPause()
                } label: {
                    Label(t.paused ? "继续" : "暂停", systemImage: t.paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: t.paused ? .orange : GameTheme.primary))

                supplyMenu(tower: t)

                Button {
                    model.finishTowerNow(byTimeout: false)
                    game.abortQuiz()
                } label: {
                    Label("提前结算", systemImage: "flag.checkered")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .purple))
            }
        }
    }

    @ViewBuilder
    private func supplyMenu(tower t: TrialTower) -> some View {
        let usable = usableSupplyActions(in: t)
        Menu {
            if usable.isEmpty {
                Text("暂无可用药水或当前无需恢复")
            } else {
                ForEach(usable) { entry in
                    Button {
                        _ = model.useTowerSupply(holderID: entry.holderID, itemID: entry.itemID, targetID: entry.targetID)
                    } label: {
                        Label(entry.label, systemImage: entry.isRevive ? "sparkles" : "cross.vial.fill")
                    }
                }
            }
        } label: {
            Label("快捷喝药", systemImage: "cross.vial.fill")
        }
        .buttonStyle(GlassIconButtonStyle(tint: usable.isEmpty ? GameTheme.muted : .green))
        .menuStyle(.button)
    }

    private struct SupplyActionItem: Identifiable {
        let holderID: String
        let itemID: String
        let targetID: String
        let label: String
        let isRevive: Bool
        var id: String { "\(holderID)|\(itemID)|\(targetID)" }
    }

    private func usableSupplyActions(in t: TrialTower) -> [SupplyActionItem] {
        var result: [SupplyActionItem] = []
        for holder in t.heroes {
            let bag = t.supplies[holder.id] ?? [:]
            for itemID in bag.keys.sorted() {
                guard let count = bag[itemID], count > 0, let def = try? model.catalog.item(itemID) else { continue }
                if def.kind == .revivalStone {
                    for target in t.heroes where !target.isAlive {
                        result.append(SupplyActionItem(
                            holderID: holder.id, itemID: itemID, targetID: target.id,
                            label: "\(holder.name)用\(def.name)(剩\(count)) 复活 \(target.name)", isRevive: true
                        ))
                    }
                } else if def.kind == .consumable {
                    for target in t.heroes where target.isAlive {
                        let needsHeal = def.heal > 0 && target.hp < target.maxHP
                        let needsShield = def.shield > target.shield
                        guard needsHeal || needsShield else { continue }
                        let same = holder.id == target.id ? "自用" : "给\(target.name)"
                        result.append(SupplyActionItem(
                            holderID: holder.id, itemID: itemID, targetID: target.id,
                            label: "\(holder.name) · \(def.name)×\(count) → \(same)", isRevive: false
                        ))
                    }
                }
            }
        }
        return result
    }
}

// MARK: - Endless Trial Tower Stage (1280 × 720 HD-2D Canvas)

struct TrialTowerStage: View {
    private struct ShotCue: Identifiable {
        let id: String
        let from: CGPoint
        let to: CGPoint
        let clip: String
        let delay: Double
        let arc: CGFloat
    }
    private struct EffectCue: Identifiable {
        let id: String
        let clip: String
        let anchor: CGPoint
        let direction: CGFloat
        let delay: Double
        let scale: CGFloat
        let layer: HD2DPixelFXEffect.Layer
    }
    private struct FloatingTextCue: Identifiable {
        let id: String
        let position: CGPoint
        let text: String
        let tag: String?
        let color: Color
        let rank: Int
        let delay: Double
    }

    @ObservedObject var model: MiniGameModel
    let unit: CGFloat
    var isMirror: Bool = false
    var staticOverride: UIImage? = nil

    @State private var heroAttackAt: Date?
    @State private var heroHurtAt: Date?
    @State private var heroVictoryAt: Date?
    @State private var monsterHurtAt: Date?
    @State private var monsterAttackAt: Date?
    @State private var monsterCastAt: Date?
    @State private var fxAt: Date?
    @State private var deathFXAt: Date?
    @State private var entranceFXAt: Date?
    @State private var counterFXAt: Date?
    @State private var diceAt: Date?
    @State private var floatAt: Date?
    @State private var attackingIDs: Set<String> = []
    @State private var counterFlash = false
    @State private var shake = false
    @State private var rolledDice: [BattleDie] = []
    @State private var shots: [ShotCue] = []
    @State private var heroFX: [EffectCue] = []
    @State private var deathFX: [EffectCue] = []
    @State private var entranceFX: [EffectCue] = []
    @State private var counterFX: [EffectCue] = []
    @State private var floatingCues: [FloatingTextCue] = []

    // Staged floor & monster transition state so kills dissolve fully (40 frames) before backdrop crossfade & monster entry
    @State private var displayedFloor: Int = 1
    @State private var displayedMonsters: [TrialTowerMonster] = []
    @State private var monsterDeadAt: [String: Date] = [:]
    @State private var monsterEnteredAt: [String: Date] = [:]
    @State private var floorCallout: String?
    @State private var floorCalloutBoss = false
    @State private var animSeq = 0
    @State private var stageInitialized = false

    var body: some View {
        if let t = model.tower {
            if t.finished {
                TrialTowerSettlementWall(model: model, game: nil, unit: unit)
            } else {
                let participants = model.towerParticipants
                let spots = partyFormation(count: participants.count)
                let activeMonsters = stageInitialized ? displayedMonsters : t.monsters
                let monsterSpots = monsterFormation(monsters: activeMonsters)
                let biome = TrialTowerBiome.forFloor(model.towerDisplayFloor)

                TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                    let now = ctx.date
                    let snap = buildTowerSnapshot(
                        participants: participants, t: t, activeMonsters: activeMonsters,
                        spots: spots, monsterSpots: monsterSpots, biome: biome, now: now
                    )
                    ZStack(alignment: .topLeading) {
                        MiniGameVoxelBackdrop(controller: model.voxelController, snapshot: snap, isMirror: isMirror, staticOverride: staticOverride, unit: unit)

                        // Hero name & HP plaques (0px-aligned!)
                        ForEach(Array(participants.enumerated()), id: \.element.id) { idx, student in
                            if idx < spots.count {
                                let p = spots[idx]
                                let hero = t.heroes.first(where: { $0.id == student.id })
                                let downed = hero?.isAlive == false
                                let isAttacker = attackingIDs.contains(student.id)
                                let dash: CGFloat = isAttacker && !downed ? (student.style == .melee ? 66 * unit : 22 * unit) : 0
                                heroPlaque(student: student, hero: hero)
                                    .position(x: p.x + dash, y: p.y + 26 * unit)
                            }
                        }

                        // Monster Vitals Bars (0px-aligned!)
                        ForEach(Array(activeMonsters.enumerated()), id: \.element.id) { idx, m in
                            if idx < monsterSpots.count {
                                let mp = monsterSpots[idx]
                                let spec = MonsterVisualSpec.find(m.templateID) ?? MonsterVisualSpec(id: m.templateID)
                                let baseH = activeMonsters.count == 1 && m.boss
                                    ? min(440.0, max(270.0, 225.0 + max(0.0, spec.scale - 0.8) * 120.0))
                                    : min(315.0, max(145.0, 118.0 + spec.scale * 112.0))
                                let barY = max(106 * unit, mp.y - CGFloat(baseH) * 0.90 * unit)
                                let isDissolving = monsterDeadAt[m.id] != nil
                                BattleVitalsBar(
                                    name: m.name + (m.shield > 0 ? " · 🛡\(m.shield)" : ""),
                                    hp: m.hp, maxHP: m.maxHP,
                                    width: (activeMonsters.count == 1 ? 300 : 210) * unit, unit: unit
                                )
                                .opacity(isDissolving ? 0 : 1)
                                .animation(.easeOut(duration: 0.25), value: isDissolving)
                                .position(x: mp.x - 10 * unit, y: barY)
                                .zIndex(710)
                            }
                        }

                        HD2DDiceStrip(dice: rolledDice, startedAt: diceAt, unit: unit)
                            .position(x: 640 * unit, y: 126 * unit)
                            .zIndex(750)

                        if let callout = floorCallout {
                            HStack(spacing: 10 * unit) {
                                Image(systemName: floorCalloutBoss ? "flame.fill" : "sparkles")
                                    .font(.system(size: 24 * unit, weight: .black))
                                    .foregroundStyle(MiniGamePalette.goldBright)
                                Text(callout)
                                    .font(.system(size: 32 * unit, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                if floorCalloutBoss {
                                    Text("BOSS")
                                        .font(.system(size: 16 * unit, weight: .black, design: .rounded))
                                        .foregroundStyle(MiniGamePalette.battlePlate)
                                        .padding(.horizontal, 9 * unit).padding(.vertical, 3 * unit)
                                        .background(Capsule().fill(MiniGamePalette.goldBright))
                                }
                            }
                            .padding(.horizontal, 30 * unit).padding(.vertical, 12 * unit)
                            .background(
                                Capsule().fill(
                                    floorCalloutBoss
                                        ? LinearGradient(colors: [Color(red: 0.62, green: 0.12, blue: 0.14).opacity(0.94), Color(red: 0.34, green: 0.06, blue: 0.12).opacity(0.94)], startPoint: .leading, endPoint: .trailing)
                                        : LinearGradient(colors: [MiniGamePalette.battlePlate.opacity(0.94), Color(red: 0.14, green: 0.24, blue: 0.30).opacity(0.94)], startPoint: .leading, endPoint: .trailing)
                                )
                            )
                            .overlay(Capsule().stroke(MiniGamePalette.goldBright.opacity(0.9), lineWidth: 2.2 * unit))
                            .shadow(color: MiniGamePalette.gold.opacity(0.45), radius: 14 * unit)
                            .shadow(color: .black.opacity(0.42), radius: 12 * unit, y: 4 * unit)
                            .position(x: 640 * unit, y: 246 * unit)
                            .zIndex(770)
                        }

                        if let floatAt {
                            let age = now.timeIntervalSince(floatAt)
                            if age >= 0 && age < MeadowBattleNumber.life + 0.6 {
                                ZStack {
                                    ForEach(floatingCues) { cue in
                                        let localAge = age - cue.delay
                                        if localAge >= 0 && localAge < MeadowBattleNumber.life {
                                            let sc = MeadowBattleNumber.scale(age: localAge, kind: .damage, rank: cue.rank)
                                            let rise = MeadowBattleNumber.rise(age: localAge, kind: .damage) * unit
                                            let alpha = MeadowBattleNumber.alpha(age: localAge)
                                            VStack(spacing: 1 * unit) {
                                                if let tag = cue.tag {
                                                    Text(tag)
                                                        .font(.system(size: 15 * unit, weight: .black, design: .rounded))
                                                        .foregroundStyle(MiniGamePalette.goldBright)
                                                        .padding(.horizontal, 8 * unit).padding(.vertical, 2 * unit)
                                                        .background(Capsule().fill(Color(red: 0.56, green: 0.16, blue: 0.12).opacity(0.92)))
                                                }
                                                Text(cue.text)
                                                    .font(.system(size: (cue.rank >= 2 ? 40 : 30) * unit, weight: .black, design: .rounded))
                                                    .foregroundStyle(cue.color)
                                                    .shadow(color: .black.opacity(0.85), radius: 3 * unit, y: 2 * unit)
                                            }
                                            .scaleEffect(CGFloat(sc))
                                            .opacity(alpha)
                                            .position(x: cue.position.x, y: cue.position.y - CGFloat(rise))
                                        }
                                    }
                                }
                                .zIndex(780)
                            }
                        }

                        if counterFlash {
                            RadialGradient(colors: [.clear, Color.red.opacity(0.32)], center: .center, startRadius: 210 * unit, endRadius: 720 * unit)
                                .allowsHitTesting(false)
                                .zIndex(800)
                        }
                    }
                }
                .frame(width: 1280 * unit, height: 720 * unit)
                .onAppear {
                    syncInitialStage(t)
                }
                .onChange(of: t.round) { _, newRound in
                    if newRound == 0 {
                        syncInitialStage(t)
                    }
                }
                .onChange(of: model.beat) { _, _ in
                    animateRound()
                }
            }
        }
    }

    private func syncInitialStage(_ t: TrialTower) {
        animSeq += 1
        let seq = animSeq
        stageInitialized = true
        displayedFloor = t.floor
        model.towerDisplayFloor = t.floor
        displayedMonsters = t.monsters
        monsterDeadAt = [:]
        heroVictoryAt = nil
        triggerMonsterEntrance(t.monsters, floor: t.floor, calloutText: "第 \(t.floor) 层", seq: seq, showCallout: t.round == 0)
    }

    private func triggerMonsterEntrance(_ monsters: [TrialTowerMonster], floor: Int, calloutText: String, seq: Int, showCallout: Bool) {
        let now = Date()
        let spots = monsterFormation(monsters: monsters)
        let hasBoss = monsters.contains(where: \.boss)
        var enters: [String: Date] = [:]
        var cues: [EffectCue] = []
        for (idx, m) in monsters.enumerated() {
            let delay = Double(idx) * 0.11
            enters[m.id] = now.addingTimeInterval(delay)
            if idx < spots.count {
                let foot = spots[idx]
                let spec = MonsterVisualSpec.find(m.templateID) ?? MonsterVisualSpec(id: m.templateID)
                let fxScale = CGFloat(min(2.4, max(1.35, 1.35 * spec.fxScale))) * unit
                cues.append(EffectCue(id: "ent_back_\(seq)_\(m.id)", clip: "tribal_drum_chant", anchor: foot, direction: -1, delay: delay + 0.04, scale: fxScale, layer: .back))
                cues.append(EffectCue(id: "ent_land_\(seq)_\(m.id)", clip: "impacts_heavy_landing_34", anchor: CGPoint(x: foot.x, y: foot.y + 4 * unit), direction: -1, delay: delay + 0.24, scale: fxScale * 1.08, layer: .front))
                if m.boss {
                    cues.append(EffectCue(id: "ent_boss_\(seq)_\(m.id)", clip: "shadow_dark_explosion", anchor: CGPoint(x: foot.x, y: foot.y - 36 * unit), direction: -1, delay: delay + 0.12, scale: fxScale * 1.15, layer: .front))
                }
            }
        }
        monsterEnteredAt = enters
        entranceFX = cues
        entranceFXAt = now
        if showCallout {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                floorCalloutBoss = hasBoss
                floorCallout = calloutText
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
                guard animSeq == seq else { return }
                withAnimation(.easeOut(duration: 0.32)) {
                    floorCallout = nil
                }
            }
        }
        if hasBoss {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                guard animSeq == seq else { return }
                withAnimation(.default.repeatCount(3, autoreverses: true).speed(4.5)) { shake = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                    guard animSeq == seq else { return }
                    shake = false
                }
            }
        }
    }

    @ViewBuilder
    private func heroPlaque(student: MiniGameModel.Student, hero: TrialTowerHero?) -> some View {
        let downed = hero?.isAlive == false
        let hp = hero?.hp ?? 1
        let maxHP = max(1, hero?.maxHP ?? 1)
        let ratio = CGFloat(max(0, min(maxHP, hp))) / CGFloat(maxHP)
        VStack(spacing: 2 * unit) {
            HStack(spacing: 4 * unit) {
                Text(student.name)
                    .font(.system(size: 12.5 * unit, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let s = hero?.shield, s > 0 {
                    Text("🛡\(s)")
                        .font(.system(size: 11 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(Color(red: 0.65, green: 0.88, blue: 1.0))
                }
                if hero?.completeSetID != nil {
                    Text("套")
                        .font(.system(size: 9.5 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.goldBright)
                }
            }
            if downed {
                Text("倒地")
                    .font(.system(size: 10.5 * unit, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6 * unit).padding(.vertical, 1.5 * unit)
                    .background(Capsule().fill(Color(red: 0.80, green: 0.16, blue: 0.18)))
            } else {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3 * unit).fill(Color.black.opacity(0.65))
                    RoundedRectangle(cornerRadius: 3 * unit)
                        .fill(ratio > 0.5 ? Color.green : ratio > 0.25 ? Color.orange : Color.red)
                        .frame(width: 72 * unit * ratio)
                }
                .frame(width: 72 * unit, height: 6 * unit)
            }
        }
        .padding(.horizontal, 7 * unit).padding(.vertical, 3 * unit)
        .background(RoundedRectangle(cornerRadius: 6 * unit).fill(MiniGamePalette.battlePlate.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 6 * unit).stroke(model.studentTint(student.id).opacity(0.9), lineWidth: 1.4 * unit))
    }

    private func animateRound() {
        guard let t = model.tower, !t.lastEvents.isEmpty else { return }
        animSeq += 1
        let seq = animSeq
        let now = Date()
        stageInitialized = true
        heroVictoryAt = nil
        floorCallout = nil

        let floorCleared = t.lastFloorCleared && !t.lastClearedMonsters.isEmpty
        let retreated = t.lastFullWipeRetreated && !t.lastRetreatMonsters.isEmpty

        // Determine the exact pre-impact monster lineup that hero attacks / counterattacks target!
        let combatMonsters: [TrialTowerMonster]
        let postHitMonsters: [TrialTowerMonster]
        if floorCleared {
            let clearedIDs = t.lastClearedMonsters.map(\.id)
            if displayedMonsters.map(\.id) == clearedIDs {
                combatMonsters = displayedMonsters
            } else {
                combatMonsters = t.lastClearedMonsters.map { m in
                    var pre = m
                    pre.hp = max(1, min(m.maxHP, max(m.maxHP / 3, 1)))
                    return pre
                }
                displayedMonsters = combatMonsters
                displayedFloor = t.lastClearedFloor ?? max(1, t.floor - 1)
                model.towerDisplayFloor = displayedFloor
                monsterDeadAt = [:]
            }
            postHitMonsters = t.lastClearedMonsters
        } else if retreated {
            let retreatIDs = t.lastRetreatMonsters.map(\.id)
            if displayedMonsters.map(\.id) == retreatIDs {
                combatMonsters = displayedMonsters
            } else {
                combatMonsters = t.lastRetreatMonsters
                displayedMonsters = combatMonsters
                displayedFloor = t.lastRetreatFromFloor ?? t.floor
                model.towerDisplayFloor = displayedFloor
                monsterDeadAt = [:]
            }
            postHitMonsters = t.lastRetreatMonsters
        } else {
            // Normal round on current floor: if a previous transition was cut short, snap cleanly to current floor first
            if displayedFloor != t.floor || displayedMonsters.map(\.id) != t.monsters.map(\.id) {
                displayedFloor = t.floor
                model.towerDisplayFloor = t.floor
                displayedMonsters = t.monsters
                monsterDeadAt = [:]
                for m in t.monsters where !m.isAlive {
                    monsterDeadAt[m.id] = now.addingTimeInterval(-MonsterVisualSpec.deathDuration)
                }
            }
            combatMonsters = displayedMonsters
            postHitMonsters = t.monsters
        }

        let participants = model.towerParticipants
        let hSpots = partyFormation(count: participants.count)
        let mSpots = monsterFormation(monsters: combatMonsters)
        let defaultEnemyPt = mSpots.first.map { CGPoint(x: $0.x - 18 * unit, y: $0.y - 120 * unit) } ?? CGPoint(x: 920 * unit, y: 420 * unit)
        let defaultPartyCenter = CGPoint(x: 340 * unit, y: 480 * unit)

        var nextDice: [BattleDie] = []
        var nextShots: [ShotCue] = []
        var nextHeroFX: [EffectCue] = []
        var nextCounterFX: [EffectCue] = []
        var nextFloats: [FloatingTextCue] = []
        var attackers: Set<String> = []
        var hasEnemyCounter = false

        let colors = ["red", "yellow", "green", "blue"]
        for (i, ev) in t.lastEvents.enumerated() {
            let heroIdx = participants.firstIndex(where: { $0.id == ev.actorID })
            let heroPt = heroIdx.flatMap { $0 < hSpots.count ? hSpots[$0] : nil } ?? defaultPartyCenter
            let isHero = heroIdx != nil

            if isHero {
                attackers.insert(ev.actorID)
                if ev.dieSides > 0 {
                    for rv in ev.rolledValues {
                        nextDice.append(BattleDie(colors[nextDice.count % colors.count], sides: ev.dieSides, value: rv, label: "D\(ev.dieSides)"))
                    }
                }
                let style = heroIdx.map { participants[$0].style } ?? .melee
                let projClip: String = style == .bow ? "projectiles_arrow_42" : style == .magic ? "fire_fireball_47" : "holy_orb_proj"
                let targetPt = ev.targetIDs.first
                    .flatMap { tid in combatMonsters.firstIndex(where: { $0.id == tid }) }
                    .flatMap { $0 < mSpots.count ? CGPoint(x: mSpots[$0].x - 16 * unit, y: mSpots[$0].y - 110 * unit) : nil }
                    ?? defaultEnemyPt

                if ev.damage > 0 {
                    nextShots.append(ShotCue(id: ev.id, from: CGPoint(x: heroPt.x + 28 * unit, y: heroPt.y - 44 * unit), to: targetPt, clip: projClip, delay: Double(i % 4) * 0.05, arc: style == .bow ? 12 * unit : 20 * unit))
                    let fxClip = skillClip(ev.skillID, fallback: ev.naturalTwenty ? "skybreaker_lance" : "melee_heavy_cleave_51")
                    nextHeroFX.append(EffectCue(id: ev.id + "_fx", clip: fxClip, anchor: CGPoint(x: targetPt.x, y: targetPt.y + 80 * unit), direction: 1, delay: 0.22, scale: 1.85 * unit, layer: .front))
                    let tagParts = [ev.isRevengeCrit ? "雪耻暴击×2!" : nil, ev.kind == .extraStrike ? "迅捷连击!" : nil, ev.naturalTwenty ? "自然20!" : nil].compactMap { $0 }
                    nextFloats.append(FloatingTextCue(
                        id: ev.id + "_dmg",
                        position: CGPoint(x: targetPt.x + CGFloat((i % 3) - 1) * 56 * unit, y: targetPt.y - 36 * unit),
                        text: "-\(ev.damage)",
                        tag: tagParts.isEmpty ? nil : tagParts.joined(separator: " "),
                        color: ev.isRevengeCrit || ev.naturalTwenty ? MiniGamePalette.goldBright : .white,
                        rank: ev.isRevengeCrit || ev.naturalTwenty ? 2 : 1,
                        delay: 0.24 + Double(i % 4) * 0.05
                    ))
                } else if ev.kind == .revive {
                    nextHeroFX.append(EffectCue(id: ev.id + "_rev", clip: "holy_sunburst_39", anchor: heroPt, direction: 1, delay: 0.05, scale: 1.75 * unit, layer: .front))
                    nextFloats.append(FloatingTextCue(id: ev.id + "_revt", position: CGPoint(x: heroPt.x, y: heroPt.y - 96 * unit), text: "+\(ev.heal)", tag: "✨复活!", color: .green, rank: 2, delay: 0.1))
                } else if ev.heal > 0 || ev.shield > 0 {
                    let clip = skillClip(ev.skillID, fallback: "holy_blessing_17")
                    nextHeroFX.append(EffectCue(id: ev.id + "_sup", clip: clip, anchor: defaultPartyCenter, direction: 1, delay: 0.12, scale: 1.75 * unit, layer: .front))
                    let txt = [ev.heal > 0 ? "+\(ev.heal)HP" : nil, ev.shield > 0 ? "🛡+\(ev.shield)" : nil].compactMap { $0 }.joined(separator: " ")
                    nextFloats.append(FloatingTextCue(id: ev.id + "_supt", position: CGPoint(x: heroPt.x, y: heroPt.y - 84 * unit), text: txt, tag: ev.label, color: ev.heal > 0 ? Color(red: 0.45, green: 0.96, blue: 0.56) : Color(red: 0.52, green: 0.84, blue: 1.0), rank: 1, delay: 0.16))
                }
            } else if ev.kind == .enemyAttack || ev.kind == .enemySkill {
                hasEnemyCounter = true
                let delay = attackers.isEmpty ? 0.12 : 0.72
                let clip = skillClip(ev.skillID, fallback: "nature_quake_rift")
                nextCounterFX.append(EffectCue(id: ev.id + "_cfx", clip: clip, anchor: defaultPartyCenter, direction: -1, delay: delay, scale: 1.85 * unit, layer: .front))
                if ev.damage > 0 {
                    nextFloats.append(FloatingTextCue(
                        id: ev.id + "_cdmg",
                        position: CGPoint(x: defaultPartyCenter.x, y: defaultPartyCenter.y - 82 * unit),
                        text: "-\(ev.damage)",
                        tag: ev.label,
                        color: Color(red: 1.0, green: 0.36, blue: 0.34),
                        rank: 1,
                        delay: delay + 0.16
                    ))
                }
            }
        }

        rolledDice = nextDice
        shots = nextShots
        heroFX = nextHeroFX
        counterFX = nextCounterFX
        floatingCues = nextFloats
        if !nextDice.isEmpty { diceAt = now }
        fxAt = now
        floatAt = now

        let newlySlainIDs: Set<String> = {
            if floorCleared { return Set(postHitMonsters.map(\.id)) }
            var killed: Set<String> = []
            for m in postHitMonsters where !m.isAlive && monsterDeadAt[m.id] == nil {
                killed.insert(m.id)
            }
            return killed
        }()

        // Phase 1: Hero attack windup & projectile impact -> slam monster HP bars down
        if !attackers.isEmpty {
            heroAttackAt = now
            withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { attackingIDs = attackers }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                guard animSeq == seq else { return }
                displayedMonsters = postHitMonsters
                monsterHurtAt = Date()
                withAnimation(.default.repeatCount(4, autoreverses: true).speed(4)) { shake = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
                    guard animSeq == seq else { return }
                    shake = false
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.78) {
                guard animSeq == seq else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { attackingIDs = [] }
            }
        } else {
            displayedMonsters = postHitMonsters
        }

        // Phase 2: Explicit 40-frame (`0.80s`) death dissolution + burst PixelFX for every slain monster!
        if !newlySlainIDs.isEmpty {
            let deathDelay = attackers.isEmpty ? 0.08 : 0.44
            DispatchQueue.main.asyncAfter(deadline: .now() + deathDelay) {
                guard animSeq == seq else { return }
                let dNow = Date()
                var dCues: [EffectCue] = []
                for (idx, m) in postHitMonsters.enumerated() where newlySlainIDs.contains(m.id) {
                    monsterDeadAt[m.id] = dNow
                    if idx < mSpots.count {
                        let foot = mSpots[idx]
                        let spec = MonsterVisualSpec.find(m.templateID) ?? MonsterVisualSpec(id: m.templateID)
                        let chest = CGPoint(x: foot.x, y: foot.y - CGFloat(min(180, max(72, spec.scale * 92))) * unit)
                        let fxScale = CGFloat(min(2.5, max(1.55, 1.50 * spec.fxScale))) * unit
                        dCues.append(EffectCue(id: "die_sun_\(seq)_\(m.id)", clip: "holy_sunburst_39", anchor: chest, direction: 1, delay: 0.0, scale: fxScale, layer: .front))
                        dCues.append(EffectCue(id: "die_pop_\(seq)_\(m.id)", clip: m.boss ? "shadow_dark_explosion" : "bomb_star_smoke", anchor: foot, direction: 1, delay: 0.08, scale: fxScale * 0.96, layer: .front))
                    }
                }
                if floorCleared && !t.lastDropsByHero.isEmpty {
                    dCues.append(EffectCue(id: "lootDropSunburst_\(seq)", clip: "collectLegendary", anchor: defaultEnemyPt, direction: 1, delay: 0.16, scale: 2.15 * unit, layer: .front))
                }
                deathFX = dCues
                deathFXAt = dNow
                if floorCleared {
                    heroVictoryAt = dNow
                }
            }
        }

        // Phase 3 (Floor Cleared): After 0.80s dissolution completes -> crossfade floor biome -> leap in next floor's monsters!
        if floorCleared {
            let nextFloor = t.floor
            let nextMonsters = t.monsters
            let hasNextBoss = nextMonsters.contains(where: \.boss)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.32) {
                guard animSeq == seq else { return }
                displayedMonsters = []
                monsterDeadAt = [:]
                displayedFloor = nextFloor
                model.towerDisplayFloor = nextFloor
                withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                    floorCalloutBoss = hasNextBoss
                    floorCallout = "第 \(nextFloor) 层"
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.66) {
                guard animSeq == seq else { return }
                heroVictoryAt = nil
                displayedMonsters = nextMonsters
                triggerMonsterEntrance(nextMonsters, floor: nextFloor, calloutText: "第 \(nextFloor) 层", seq: seq, showCallout: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.48) {
                guard animSeq == seq else { return }
                withAnimation(.easeOut(duration: 0.32)) {
                    floorCallout = nil
                }
            }
            return
        }

        // Phase 3b (Enemy Counterattack)
        if hasEnemyCounter {
            let delay = attackers.isEmpty ? 0.05 : 0.70
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard animSeq == seq else { return }
                let cNow = Date()
                monsterAttackAt = cNow
                monsterCastAt = cNow
                counterFXAt = cNow
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                    guard animSeq == seq else { return }
                    heroHurtAt = Date()
                    withAnimation(.easeOut(duration: 0.15)) { counterFlash = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                        guard animSeq == seq else { return }
                        withAnimation(.easeOut(duration: 0.3)) {
                            counterFlash = false
                            heroHurtAt = nil
                        }
                    }
                }
            }
        }

        // Phase 3c (Full Wipe Retreat): Let counterattack land, then crossfade back 1 floor & enter respawned monsters cleanly
        if retreated {
            let nextFloor = t.floor
            let nextMonsters = t.monsters
            let retreatBase = attackers.isEmpty ? 0.95 : 1.48
            DispatchQueue.main.asyncAfter(deadline: .now() + retreatBase) {
                guard animSeq == seq else { return }
                displayedMonsters = []
                monsterDeadAt = [:]
                displayedFloor = nextFloor
                model.towerDisplayFloor = nextFloor
                withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                    floorCalloutBoss = nextMonsters.contains(where: \.boss)
                    floorCallout = "退守第 \(nextFloor) 层"
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + retreatBase + 0.36) {
                guard animSeq == seq else { return }
                displayedMonsters = nextMonsters
                triggerMonsterEntrance(nextMonsters, floor: nextFloor, calloutText: "退守第 \(nextFloor) 层", seq: seq, showCallout: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + retreatBase + 1.18) {
                guard animSeq == seq else { return }
                withAnimation(.easeOut(duration: 0.32)) {
                    floorCallout = nil
                }
            }
        }
    }

    private func skillClip(_ skillID: String?, fallback: String) -> String {
        switch skillID {
        case "dragonFlame", "monsterDragonFlame", "emberBreath": return "fire_fire_breath_5"
        case "elderBloom", "ancientRegen", "kingRegen": return "elder_tree_bloom"
        case "barkAegis", "heartwoodWall", "vineGuard", "oakBulwark": return "bark_aegis_shell"
        case "thornSnare": return "thorn_vine_erupt"
        case "rootSweep": return "thorn_root_sweep"
        case "meteorStarfall", "astralJudgement", "emberNova": return "fire_flame_pillar"
        case "blizzardBreath", "frostNova": return "ice_breath_cone"
        case "eclipseRay": return "astral_eclipse_beam"
        case "skybreaker", "judgmentStrike": return "skybreaker_lance"
        case "galeBarrage", "galeVolley", "piercingArrow": return "wind_thunder_bolt"
        case "astralDome", "seraphAegis", "ironBulwark", "valkyrieGuard": return "astral_dome_barrier"
        case "runeSlash": return "melee_heavy_cleave_36"
        case "boomBomb": return "bomb_firework_blast"
        case "capSlam": return "cap_spore_slam"
        default: return fallback
        }
    }

    private func buildTowerSnapshot(
        participants: [MiniGameModel.Student], t: TrialTower, activeMonsters: [TrialTowerMonster],
        spots: [CGPoint], monsterSpots: [CGPoint], biome: TrialTowerBiome, now: Date
    ) -> MiniGameVoxelSnapshot {
        let invU = 1.0 / max(0.01, unit)
        let atkAge = heroAttackAt.map { now.timeIntervalSince($0) }
        let hurtAge = heroHurtAt.map { now.timeIntervalSince($0) }
        let vicAge = heroVictoryAt.map { now.timeIntervalSince($0) }
        let mHurtAge = monsterHurtAt.map { now.timeIntervalSince($0) }
        let mAtkAge = monsterAttackAt.map { now.timeIntervalSince($0) }
        let fxAge = fxAt.map { now.timeIntervalSince($0) }
        let cFxAge = counterFXAt.map { now.timeIntervalSince($0) }

        var heroes: [MiniGameVoxelHero] = []
        var projectiles: [VoxelCombatProjectileActor] = []
        for (idx, stu) in participants.enumerated() where idx < spots.count {
            let p = CGPoint(x: spots[idx].x * invU, y: spots[idx].y * invU)
            let hero = t.heroes.first(where: { $0.id == stu.id })
            let downed = hero?.isAlive == false
            let isAtk = attackingIDs.contains(stu.id) && !downed
            let dashX: CGFloat = isAtk ? (stu.style == .melee ? 66 : 22) : 0
            let act: Float = {
                if downed { return 2.0 }
                if isAtk, let a = atkAge, a >= 0 && a < 0.72 { return Float(a / 0.72) }
                if let va = vicAge, va >= 0 && va < 1.2 { return 1.35 }
                if let ha = hurtAge, ha >= 0 && ha < 0.42 { return -Float(1 - ha / 0.42) * 0.78 }
                return 0
            }()
            var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
            UIColor(model.studentTint(stu.id)).getRed(&r, green: &g, blue: &b, alpha: &a)
            heroes.append(MiniGameVoxelHero(
                id: stu.id, style: stu.voxelHeroStyle,
                screenPos: CGPoint(x: p.x + dashX, y: p.y), facing: 1,
                scale: participants.count > 4 ? 0.22 : 0.25,
                alive: !downed, moveIntensity: isAtk && stu.style == .melee ? 1.0 : 0.0,
                actionProgress: act, animPhase: Float(idx) * 0.9,
                ringColor: SIMD4(Float(r), Float(g), Float(b), 0.76)
            ))
            if isAtk, let a = atkAge, a >= 0.05 && a < 0.38, let mp = monsterSpots.first {
                let col: SIMD3<Float> = stu.style == .bow ? SIMD3(1, 0.88, 0.36) : (stu.style == .magic ? SIMD3(0.50, 0.90, 1.0) : SIMD3(1, 0.72, 0.28))
                projectiles.append(VoxelCombatProjectileActor(
                    id: "tp-\(stu.id)",
                    from: CGPoint(x: p.x + dashX + 26, y: p.y - 24),
                    to: CGPoint(x: mp.x * invU - 24, y: mp.y * invU - 72),
                    progress: Float((a - 0.05) / 0.33), arcWorldZ: 2.6, tint: col, isOrb: stu.style != .bow, scale: 0.44
                ))
            }
        }

        var monsters: [MiniGameVoxelMonster] = []
        var effects: [MiniGameVoxelFX] = []
        for (idx, m) in activeMonsters.enumerated() where idx < monsterSpots.count {
            let mp = CGPoint(x: monsterSpots[idx].x * invU, y: monsterSpots[idx].y * invU)
            let dAge = monsterDeadAt[m.id].map { now.timeIntervalSince($0) }
            let eAge = monsterEnteredAt[m.id].map { now.timeIntervalSince($0) }
            let hop: Float = (eAge.map { $0 >= 0 && $0 < 0.48 ? Float(sin($0 / 0.48 * .pi)) * 4.2 : 0 }) ?? 0
            let act: Float = {
                if let da = dAge, da >= 0 { return 1.5 + Float(min(1.0, da / 0.8)) * 0.5 }
                if let ha = mHurtAge, ha >= 0 && ha < 0.35 { return -Float(1 - ha / 0.35) * 0.78 }
                if let ma = mAtkAge, ma >= 0 && ma < 0.65 { return Float(ma / 0.65) }
                return 0
            }()
            let mScale: Float = (activeMonsters.count == 1 && m.boss) ? 0.52 : (m.boss ? 0.42 : 0.34)
            monsters.append(MiniGameVoxelMonster(
                id: m.id, species: m.templateID, screenPos: mp, facing: -1,
                hopOffset: hop, scale: mScale,
                flashWhite: (mHurtAge.map { $0 >= 0 && $0 < 0.16 && dAge == nil ? Float(1 - $0 / 0.16) * 0.7 : 0 }) ?? 0,
                dead: (dAge ?? -1) >= 1.0, isBoss: m.boss,
                shieldActive: m.shield > 0 && dAge == nil,
                shieldTint: biome == .astralSanctum ? SIMD4(0.76, 0.42, 1.0, 0.85) : SIMD4(0.40, 0.90, 1.0, 0.85),
                shieldScale: mScale * 0.96, actionProgress: act, animPhase: Float(idx) * 1.1
            ))
            if let fa = fxAge, fa >= 0 && fa < 0.58 && dAge == nil {
                let k = Float(fa / 0.58)
                effects.append(MiniGameVoxelFX(id: "tfx-\(m.id)", style: .slashArc(dir: 1), screenPos: CGPoint(x: mp.x - 36, y: mp.y - 68), worldZ: 2.6, progress: k, tint: SIMD3(1, 0.88, 0.38), scale: m.boss ? 1.45 : 1.1))
                effects.append(MiniGameVoxelFX(id: "tsp-\(m.id)", style: .burstSparks, screenPos: CGPoint(x: mp.x - 20, y: mp.y - 64), worldZ: 2.6, progress: k, tint: SIMD3(1, 0.84, 0.36), scale: 1.15))
            }
            if let ea = eAge, ea >= 0 && ea < 0.52 {
                effects.append(MiniGameVoxelFX(id: "tent-\(m.id)", style: .shockRing, screenPos: mp, worldZ: 0.2, progress: Float(ea / 0.52), tint: SIMD3(0.88, 0.80, 0.55), scale: m.boss ? 1.5 : 1.0))
            }
        }

        if let cfa = cFxAge, cfa >= 0 && cfa < 0.68 {
            let pCenter = CGPoint(x: 340, y: 492)
            effects.append(MiniGameVoxelFX(id: "tctr", style: .shockRing, screenPos: pCenter, worldZ: 0.2, progress: Float(cfa / 0.68), tint: SIMD3(1, 0.38, 0.18), scale: 1.55))
        }

        return MiniGameVoxelSnapshot(
            preset: .trialTower(biome), heroes: heroes, monsters: monsters,
            projectiles: projectiles, effects: effects,
            cameraShake: shake ? CGPoint(x: CGFloat(sin(now.timeIntervalSinceReferenceDate * 62)) * 10, y: 0) : .zero
        )
    }

    private func brazierWithGlow(x: CGFloat, y: CGFloat, height: CGFloat, biome: TrialTowerBiome) -> some View {
        EmptyView()
    }

    private func partyFormation(count: Int) -> [CGPoint] {
        switch count {
        case 1: return [CGPoint(x: 345 * unit, y: 486 * unit)]
        case 2: return [CGPoint(x: 232 * unit, y: 448 * unit), CGPoint(x: 425 * unit, y: 514 * unit)]
        case 3: return [CGPoint(x: 184 * unit, y: 428 * unit), CGPoint(x: 442 * unit, y: 472 * unit), CGPoint(x: 296 * unit, y: 534 * unit)]
        case 4: return [CGPoint(x: 175 * unit, y: 424 * unit), CGPoint(x: 388 * unit, y: 438 * unit), CGPoint(x: 260 * unit, y: 534 * unit), CGPoint(x: 478 * unit, y: 538 * unit)]
        default:
            return (0..<count).map { i in
                let col = i % 2
                let row = i / 2
                let rows = max(1, (count + 1) / 2)
                let x = (col == 0 ? 175.0 : 395.0) + Double(row % 2) * 42.0
                let y = 398.0 + Double(row) * (154.0 / Double(max(1, rows - 1)))
                return CGPoint(x: x * unit, y: y * unit)
            }
        }
    }

    private func monsterFormation(monsters: [TrialTowerMonster]) -> [CGPoint] {
        switch monsters.count {
        case 1: return [CGPoint(x: 946 * unit, y: 576 * unit)]
        case 2: return [CGPoint(x: 842 * unit, y: 518 * unit), CGPoint(x: 1038 * unit, y: 586 * unit)]
        default: return [CGPoint(x: 816 * unit, y: 492 * unit), CGPoint(x: 974 * unit, y: 544 * unit), CGPoint(x: 1094 * unit, y: 598 * unit)]
        }
    }
}

// MARK: - Settlement scroll mirror (teacher scrolls, the public screen follows)

/// Scroll offsets of the settlement's reward list, in 1280×720 canvas points: `y` for the student list,
/// `x[heroID]` for each student's row of items. Only the scroll views below observe it, so scrolling does not redraw the stage.
final class TowerScrollMirror: ObservableObject {
    @Published var y: CGFloat = 0
    @Published var x: [String: CGFloat] = [:]
}

private struct TowerScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// The teacher's copy is a normal scroll view that writes its offset; the public copy draws the same content
/// at that offset (not scrollable), so a long reward list shows the same students and items on both screens.
struct TowerMirroredScroll<Content: View>: View {
    let mirror: TowerScrollMirror
    /// nil = the vertical student list; a hero id = that student's horizontal row.
    let key: String?
    let interactive: Bool
    let unit: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        if interactive {
            TowerScrollWriter(mirror: mirror, key: key, unit: unit, content: content)
        } else {
            TowerScrollReader(mirror: mirror, key: key, unit: unit, content: content)
        }
    }
}

private struct TowerScrollWriter<Content: View>: View {
    let mirror: TowerScrollMirror
    let key: String?
    let unit: CGFloat
    let content: () -> Content
    private var space: String { "towerScroll-" + (key ?? "list") }

    var body: some View {
        ScrollView(key == nil ? .vertical : .horizontal, showsIndicators: key == nil) {
            content()
                .background(GeometryReader { g in
                    let frame = g.frame(in: .named(space))
                    Color.clear.preference(key: TowerScrollOffsetKey.self, value: key == nil ? -frame.minY : -frame.minX)
                })
        }
        .coordinateSpace(name: space)
        .onPreferenceChange(TowerScrollOffsetKey.self) { offset in
            let value = offset / max(unit, 0.0001)
            if let key {
                if abs((mirror.x[key] ?? 0) - value) > 0.5 { mirror.x[key] = value }
            } else if abs(mirror.y - value) > 0.5 {
                mirror.y = value
            }
        }
    }
}

private struct TowerScrollReader<Content: View>: View {
    @ObservedObject var mirror: TowerScrollMirror
    let key: String?
    let unit: CGFloat
    let content: () -> Content

    var body: some View {
        let offset = (key.map { mirror.x[$0] ?? 0 } ?? mirror.y) * unit
        ScrollView(key == nil ? .vertical : .horizontal, showsIndicators: false) {
            content()
                .offset(x: key == nil ? 0 : -offset, y: key == nil ? -offset : 0)
        }
        .scrollDisabled(true)
    }
}

// MARK: - Trial Tower Settlement Pick-1 Wall (Shared TV Mirror + Interactive Teacher Screen, Spec §4.2)

struct TrialTowerSettlementWall: View {
    @ObservedObject var model: MiniGameModel
    var game: MeadowTeacherCoordinator?
    let unit: CGFloat

    var body: some View {
        if let t = model.tower {
            let interactive = game != nil
            let mvp = t.mvpSummary()
            let students = t.heroes.filter { !$0.isHost }
            let isNewRecord = model.towerNewRecord || t.highestFloorReached > model.towerBestFloor

            ZStack {
                Color.black.opacity(interactive ? 0.25 : 0.45)

                VStack(spacing: 12 * unit) {
                    // Header: Reached floor + New Record golden crown banner
                    HStack(spacing: 14 * unit) {
                        Image(systemName: isNewRecord ? "crown.fill" : "flame.circle.fill")
                            .font(.system(size: 38 * unit, weight: .black))
                            .foregroundStyle(MiniGamePalette.goldDeep)
                        VStack(alignment: .leading, spacing: 2 * unit) {
                            HStack(spacing: 10 * unit) {
                                Text("本局到达第 \(t.highestFloorReached) 层")
                                    .font(.system(size: 30 * unit, weight: .black, design: .rounded))
                                    .foregroundStyle(MiniGamePalette.ink)
                                if isNewRecord {
                                    Text("★ 刷新班级纪录！")
                                        .font(.system(size: 16 * unit, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 12 * unit).padding(.vertical, 4 * unit)
                                        .background(Capsule().fill(LinearGradient(colors: [Color(red: 0.96, green: 0.62, blue: 0.12), Color(red: 0.80, green: 0.40, blue: 0.04)], startPoint: .top, endPoint: .bottom)))
                                        .shadow(color: MiniGamePalette.gold.opacity(0.65), radius: 8 * unit)
                                }
                            }
                            Text("\(t.difficulty.title) · \(t.round) 题")
                                .font(.system(size: 14.5 * unit, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.24, green: 0.36, blue: 0.42))
                        }
                        Spacer()
                    }

                    // MVP Honors Bar
                    HStack(spacing: 10 * unit) {
                        mvpChip(title: "输出王", icon: "bolt.fill", heroID: mvp.topDamageHeroID, detail: mvp.topDamageAmount > 0 ? "\(mvp.topDamageAmount) 伤害" : "暂无", color: Color(red: 0.88, green: 0.28, blue: 0.22))
                        mvpChip(title: "答对王", icon: "checkmark.seal.fill", heroID: mvp.topCorrectHeroID, detail: mvp.topCorrectCount > 0 ? "\(mvp.topCorrectCount) 题" : "暂无", color: Color(red: 0.14, green: 0.56, blue: 0.84))
                        mvpChip(title: "雪耻翻身王", icon: "sparkles", heroID: mvp.topRevengeHeroID, detail: mvp.topRevengeCount > 0 ? "暴击 \(mvp.topRevengeCount) 次" : "暂无", color: Color(red: 0.78, green: 0.46, blue: 0.08))
                    }

                    // Personal Pick-1 Equipment Wall
                    VStack(alignment: .leading, spacing: 8 * unit) {
                        Text("试炼战利品")
                            .font(.system(size: 15.5 * unit, weight: .heavy, design: .rounded))
                            .foregroundStyle(MiniGamePalette.ink)

                        TowerMirroredScroll(mirror: model.towerScroll, key: nil, interactive: interactive, unit: unit) {
                            VStack(spacing: 8 * unit) {
                                ForEach(students) { hero in
                                    studentLootRow(hero: hero, interactive: interactive)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)

                    if let game {
                        HStack(spacing: 12 * unit) {
                            Spacer()
                            if !model.towerLocked {
                                Button {
                                    game.confirmLockTowerHeirlooms()
                                } label: {
                                    Label("确认锁定传承", systemImage: "lock.shield.fill")
                                        .font(.system(size: 18 * unit, weight: .black, design: .rounded))
                                        .padding(.horizontal, 18 * unit).padding(.vertical, 8 * unit)
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                            } else {
                                Label("传承已锁定", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 16 * unit, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Color(red: 0.12, green: 0.55, blue: 0.30))
                                Button {
                                    game.rewardMiniGameWinners()
                                } label: {
                                    Label("获胜者转盘", systemImage: "chart.pie.fill")
                                        .font(.system(size: 18 * unit, weight: .black, design: .rounded))
                                        .padding(.horizontal, 16 * unit).padding(.vertical, 8 * unit)
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                            }
                        }
                    }
                }
                .padding(22 * unit)
                .frame(width: 1120 * unit, height: 610 * unit)
                .background(RoundedRectangle(cornerRadius: 24 * unit, style: .continuous).fill(Color.white.opacity(0.93)))
                .overlay(RoundedRectangle(cornerRadius: 24 * unit, style: .continuous).stroke(.white, lineWidth: 2 * unit))
                .shadow(color: MiniGamePalette.gold.opacity(0.32), radius: 18 * unit)
                .shadow(color: .black.opacity(0.32), radius: 18 * unit, y: 8 * unit)
                .offset(y: 16 * unit)
            }
            .frame(width: 1280 * unit, height: 720 * unit)
        }
    }

    @ViewBuilder
    private func mvpChip(title: String, icon: String, heroID: String?, detail: String, color: Color) -> some View {
        HStack(spacing: 8 * unit) {
            Image(systemName: icon)
                .font(.system(size: 16 * unit, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28 * unit, height: 28 * unit)
                .background(Circle().fill(color))
            VStack(alignment: .leading, spacing: 1 * unit) {
                Text(title)
                    .font(.system(size: 12 * unit, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                Text((heroID.map(model.name) ?? "—") + " · " + detail)
                    .font(.system(size: 13.5 * unit, weight: .bold, design: .rounded))
                    .foregroundStyle(MiniGamePalette.ink)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10 * unit).padding(.vertical, 6 * unit)
        .background(RoundedRectangle(cornerRadius: 12 * unit, style: .continuous).fill(color.opacity(0.09)))
        .overlay(RoundedRectangle(cornerRadius: 12 * unit, style: .continuous).stroke(color.opacity(0.28), lineWidth: 1 * unit))
    }

    @ViewBuilder
    private func studentLootRow(hero: TrialTowerHero, interactive: Bool) -> some View {
        let picked = model.towerPicks[hero.id]
        HStack(spacing: 12 * unit) {
            HStack(spacing: 8 * unit) {
                MiniGameFace(student: model.towerStudent(hero.id), size: 38 * unit, tint: model.studentTint(hero.id))
                VStack(alignment: .leading, spacing: 2 * unit) {
                    Text(hero.name)
                        .font(.system(size: 15.5 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.ink)
                        .lineLimit(1)
                    Text("\(hero.className) · 伤\(hero.totalDamageDealt)")
                        .font(.system(size: 11.5 * unit, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.30, green: 0.42, blue: 0.48))
                }
            }
            .frame(width: 175 * unit, alignment: .leading)

            let existing = model.towerExisting[hero.id]
            let existingDef = existing.flatMap { try? model.catalog.item($0.itemID) }
            let editable = interactive && !model.towerLocked
            if hero.drops.isEmpty && existing == nil {
                Text("暂无战利品")
                    .font(.system(size: 13 * unit, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.gray)
                    .padding(.vertical, 10 * unit)
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 3 * unit) {
                    TowerMirroredScroll(mirror: model.towerScroll, key: hero.id, interactive: interactive, unit: unit) {
                        HStack(spacing: 8 * unit) {
                            ForEach(hero.drops) { drop in
                                let def = try? model.catalog.item(drop.itemID)
                                let selected = picked?.id == drop.id
                                let card = dropCard(drop: drop, def: def, selected: selected)
                                if editable {
                                    Button {
                                        model.towerPicks[hero.id] = drop
                                        model.beat += 1
                                    } label: { card }
                                    .buttonStyle(.plain)
                                } else {
                                    card
                                }
                            }
                            // No new item: keeps the heirloom from before, or takes nothing this time.
                            let keepCard = keepOldCard(existing: existing, def: existingDef, selected: picked == nil)
                            if editable && !hero.drops.isEmpty {
                                Button {
                                    model.towerPicks[hero.id] = nil
                                    model.beat += 1
                                } label: { keepCard }
                                .buttonStyle(.plain)
                            } else {
                                keepCard
                            }
                        }
                        .padding(.vertical, 2 * unit)
                    }
                    if let existing, picked != nil {
                        Text("将替换原传承：\(existingDef?.name ?? existing.itemID)")
                            .font(.system(size: 11 * unit, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.78, green: 0.38, blue: 0.06))
                    }
                }
            }
        }
        .padding(.horizontal, 12 * unit).padding(.vertical, 8 * unit)
        .background(RoundedRectangle(cornerRadius: 14 * unit, style: .continuous).fill(Color(red: 0.95, green: 0.97, blue: 0.98)))
        .overlay(RoundedRectangle(cornerRadius: 14 * unit, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 1 * unit))
    }

    @ViewBuilder
    private func keepOldCard(existing: HeirloomEntry?, def: ItemDefinition?, selected: Bool) -> some View {
        let r = existing.map { ItemRarity.of($0.itemID, item: def) }
        let border = selected ? Color(red: 0.94, green: 0.60, blue: 0.08) : Color.black.opacity(0.14)
        HStack(spacing: 8 * unit) {
            if let existing {
                PixelItemIconView(itemID: existing.itemID, item: def, size: 34 * unit)
                    .frame(width: 34 * unit, height: 34 * unit)
                    .opacity(0.85)
            } else {
                Image(systemName: "minus.circle")
                    .font(.system(size: 22 * unit, weight: .semibold))
                    .foregroundStyle(Color.gray)
                    .frame(width: 34 * unit, height: 34 * unit)
            }
            VStack(alignment: .leading, spacing: 2 * unit) {
                HStack(spacing: 4 * unit) {
                    Text(existing == nil ? "这次不带" : "保留原传承")
                        .font(.system(size: 13 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.ink)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13 * unit))
                            .foregroundStyle(Color(red: 0.90, green: 0.52, blue: 0.04))
                    }
                }
                Text(existing.map { (def?.name ?? $0.itemID) + (r.map { " · " + $0.title } ?? "") } ?? "不存传承")
                    .font(.system(size: 11 * unit, weight: .semibold, design: .rounded))
                    .foregroundStyle(r.map { Color(uiColor: $0.inkColor) } ?? Color(red: 0.25, green: 0.35, blue: 0.40))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 9 * unit).padding(.vertical, 6 * unit)
        .background(RoundedRectangle(cornerRadius: 11 * unit, style: .continuous).fill(Color.white.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 11 * unit, style: .continuous).strokeBorder(border, style: StrokeStyle(lineWidth: (selected ? 2.6 : 1.2) * unit, dash: selected ? [] : [5 * unit, 3 * unit])))
    }

    @ViewBuilder
    private func dropCard(drop: TrialTowerDrop, def: ItemDefinition?, selected: Bool) -> some View {
        let r = drop.rarity
        let bg = Color(uiColor: r.surfaceTint)
        let border = selected ? Color(red: 0.94, green: 0.60, blue: 0.08) : Color(uiColor: r.borderColor)
        let stat = def.map(ItemRarity.shortStat) ?? ""
        HStack(spacing: 8 * unit) {
            PixelItemIconView(itemID: drop.itemID, item: def, size: 38 * unit)
                .frame(width: 38 * unit, height: 38 * unit)
                .background(RoundedRectangle(cornerRadius: 8 * unit).fill(Color(uiColor: r.color).opacity(0.16)))
            VStack(alignment: .leading, spacing: 2 * unit) {
                HStack(spacing: 4 * unit) {
                    Text(r.title)
                        .font(.system(size: 10 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5 * unit).padding(.vertical, 1 * unit)
                        .background(Capsule().fill(Color(uiColor: r.badgeColor)))
                    Text(def?.name ?? drop.itemID)
                        .font(.system(size: 13.5 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(Color(uiColor: r.inkColor))
                        .lineLimit(1)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13 * unit))
                            .foregroundStyle(Color(red: 0.90, green: 0.52, blue: 0.04))
                    }
                }
                Text((stat.isEmpty ? "装备" : stat) + (drop.sourceFloor > 0 ? " · 第\(drop.sourceFloor)层" : " · 参与奖"))
                    .font(.system(size: 11 * unit, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.25, green: 0.35, blue: 0.40))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 9 * unit).padding(.vertical, 6 * unit)
        .background(RoundedRectangle(cornerRadius: 11 * unit, style: .continuous).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 11 * unit, style: .continuous).stroke(border, lineWidth: (selected ? 2.6 : 1.2) * unit))
        .shadow(color: selected ? MiniGamePalette.gold.opacity(0.45) : .clear, radius: 6 * unit)
    }
}

/// Interactive wrapper rendered on `TeacherGamePreview` when Trial Tower finishes (since `PublicSurface` sets `allowsHitTesting(false)`).
struct TrialTowerSettlementTeacherOverlay: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: MiniGameModel

    var body: some View {
        if model.kind == .tower, model.tower?.finished == true {
            GeometryReader { g in
                let unit = min(g.size.height / 720, g.size.width / 1280)
                let stageW = 1280 * unit, stageH = 720 * unit
                TrialTowerSettlementWall(model: model, game: game, unit: unit)
                    .frame(width: stageW, height: stageH)
                    .position(x: g.size.width / 2, y: g.size.height / 2)
            }
        }
    }
}
