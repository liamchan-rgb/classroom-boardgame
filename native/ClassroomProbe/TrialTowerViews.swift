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

    var body: some View {
        if let t = model.tower {
            let mins = t.remainingSeconds / 60
            let secs = t.remainingSeconds % 60
            let timeStr = String(format: "%d:%02d", mins, secs)
            let urgentRed = t.remainingSeconds <= 15 && !t.finished
            let urgentAmber = t.remainingSeconds <= 60 && !urgentRed && !t.finished
            let bestShown = max(model.towerBestFloor, t.highestFloorReached)
            let dmg = t.currentMonsterDamageBonus
            let dmgStr = (dmg >= 0 ? "+" : "") + "\(dmg)"

            HStack(spacing: 12 * unit) {
                HStack(spacing: 6 * unit) {
                    Image(systemName: MiniGameModel.Kind.tower.icon)
                        .font(.system(size: 20 * unit, weight: .heavy))
                        .foregroundStyle(MiniGamePalette.goldDeep)
                    Text(t.finished ? "试炼塔结算 · 到达第 \(t.highestFloorReached) 层" : "第 \(t.floor) 层")
                        .font(.system(size: 23 * unit, weight: .black, design: .rounded))
                        .foregroundStyle(MiniGamePalette.ink)
                }

                Divider().frame(height: 18 * unit)

                HStack(spacing: 5 * unit) {
                    Image(systemName: t.paused ? "pause.circle.fill" : "timer")
                        .font(.system(size: 17 * unit, weight: .bold))
                    Text(t.finished ? "已结束" : (t.paused ? "暂停 \(timeStr)" : "剩余 \(timeStr)"))
                        .monospacedDigit()
                        .font(.system(size: 20 * unit, weight: .black, design: .rounded))
                }
                .foregroundStyle(urgentRed ? .white : urgentAmber ? Color(red: 0.72, green: 0.34, blue: 0.02) : MiniGamePalette.ink)
                .padding(.horizontal, urgentRed ? 10 * unit : 4 * unit)
                .padding(.vertical, 3 * unit)
                .background(
                    Capsule().fill(urgentRed ? Color(red: 0.84, green: 0.16, blue: 0.18) : Color.clear)
                )

                if !t.finished {
                    Text("怪血 \(t.currentMonsterHPPercent)% / 攻 \(dmgStr)")
                        .font(.system(size: 16 * unit, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.25, green: 0.36, blue: 0.42))
                        .padding(.horizontal, 10 * unit).padding(.vertical, 3 * unit)
                        .background(Capsule().fill(Color.black.opacity(0.06)))
                }

                Text("历史最高 \(bestShown) 层")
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

    @State private var heroAttackAt: Date?
    @State private var heroHurtAt: Date?
    @State private var monsterHurtAt: Date?
    @State private var monsterAttackAt: Date?
    @State private var monsterCastAt: Date?
    @State private var fxAt: Date?
    @State private var counterFXAt: Date?
    @State private var diceAt: Date?
    @State private var floatAt: Date?
    @State private var attackingIDs: Set<String> = []
    @State private var counterFlash = false
    @State private var shake = false
    @State private var rolledDice: [BattleDie] = []
    @State private var shots: [ShotCue] = []
    @State private var heroFX: [EffectCue] = []
    @State private var counterFX: [EffectCue] = []
    @State private var floatingCues: [FloatingTextCue] = []

    var body: some View {
        if let t = model.tower {
            if t.finished {
                TrialTowerSettlementWall(model: model, game: nil, unit: unit)
            } else {
                let participants = model.towerParticipants
                let spots = partyFormation(count: participants.count)
                let monsterSpots = monsterFormation(monsters: t.monsters)

                ZStack(alignment: .topLeading) {
                    brazierWithGlow(x: 688 * unit, y: 484 * unit, height: 112 * unit)
                    brazierWithGlow(x: 1180 * unit, y: 500 * unit, height: 116 * unit)

                    // Left Heroes (1...7 real equipment pixel heroes)
                    ForEach(Array(participants.enumerated()), id: \.element.id) { idx, student in
                        if idx < spots.count {
                            let p = spots[idx]
                            let hero = t.heroes.first(where: { $0.id == student.id })
                            let downed = hero?.isAlive == false
                            let isAttacker = attackingIDs.contains(student.id)
                            let heroH: CGFloat = (participants.count > 4 ? 156 : 178) * unit
                            let dash: CGFloat = isAttacker && !downed ? (student.style == .melee ? 66 * unit : 22 * unit) : 0
                            let action: HD2DBattleHero.Action = {
                                if downed { return .hurt }
                                if isAttacker { return .attack }
                                if heroHurtAt != nil { return .hurt }
                                return .ready
                            }()
                            let triggerDate: Date? = isAttacker ? heroAttackAt : heroHurtAt

                            HD2DBattleHero(
                                student: student,
                                height: heroH,
                                mirrored: false,
                                action: action,
                                actionAt: triggerDate,
                                ringColor: model.studentTint(student.id)
                            )
                            .opacity(downed ? 0.45 : 1.0)
                            .overlay(alignment: .bottom) {
                                heroPlaque(student: student, hero: hero)
                                    .offset(y: 12 * unit)
                            }
                            .position(x: p.x + dash, y: p.y)
                            .zIndex(Double(p.y))
                        }
                    }

                    // Right Floor Monsters / Colossal Break-Frame Bosses
                    ForEach(Array(t.monsters.enumerated()), id: \.element.id) { idx, m in
                        if idx < monsterSpots.count {
                            let mp = monsterSpots[idx]
                            let spec = MonsterVisualSpec.find(m.templateID) ?? MonsterVisualSpec(id: m.templateID)
                            let baseH = t.monsters.count == 1 && m.boss
                                ? min(440.0, max(270.0, 225.0 + max(0.0, spec.scale - 0.8) * 120.0))
                                : min(315.0, max(145.0, 118.0 + spec.scale * 112.0))
                            let mHeight = CGFloat(baseH) * unit
                            let mCenterY = mp.y - mHeight * 0.44
                            let barY = max(106 * unit, mp.y - mHeight * 0.94)

                            HD2DMonster(
                                id: m.templateID,
                                height: mHeight,
                                mirrored: false,
                                hurtAt: m.isAlive ? monsterHurtAt : nil,
                                attackAt: m.isAlive ? monsterAttackAt : nil,
                                castAt: m.isAlive ? monsterCastAt : nil,
                                dead: !m.isAlive
                            )
                            .offset(x: shake && m.isAlive ? 12 * unit : 0)
                            .position(x: mp.x, y: mCenterY)
                            .zIndex(Double(mp.y))

                            BattleVitalsBar(
                                name: m.name + (m.shield > 0 ? " · 🛡\(m.shield)" : ""),
                                hp: m.hp,
                                maxHP: m.maxHP,
                                width: (t.monsters.count == 1 ? 300 : 210) * unit,
                                unit: unit
                            )
                            .position(x: mp.x - 10 * unit, y: barY)
                            .zIndex(710)
                        }
                    }

                    // Hero FX + Projectiles
                    ForEach(heroFX.filter { $0.layer == .back || $0.layer == .both }) { cue in
                        HD2DPixelFXEffect(clipID: cue.clip, playedAt: fxAt, anchor: cue.anchor, pixelScale: cue.scale, direction: cue.direction, delay: cue.delay, layer: cue.layer)
                            .zIndex(460)
                    }
                    ForEach(shots) { shot in
                        HD2DPixelFXProjectile(clipID: shot.clip, playedAt: fxAt, from: shot.from, to: shot.to, pixelScale: 1.85 * unit, delay: shot.delay, flight: 0.22, arc: shot.arc)
                            .zIndex(520)
                    }
                    ForEach(heroFX.filter { $0.layer == .front }) { cue in
                        HD2DPixelFXEffect(clipID: cue.clip, playedAt: fxAt, anchor: cue.anchor, pixelScale: cue.scale, direction: cue.direction, delay: cue.delay, layer: .front)
                            .zIndex(540)
                    }

                    // Monster Counterattack FX
                    ForEach(counterFX) { cue in
                        HD2DPixelFXEffect(clipID: cue.clip, playedAt: counterFXAt, anchor: cue.anchor, pixelScale: cue.scale, direction: cue.direction, delay: cue.delay, layer: cue.layer)
                            .zIndex(560)
                    }

                    // Dice Strip
                    HD2DDiceStrip(dice: rolledDice, startedAt: diceAt, unit: unit)
                        .position(x: 640 * unit, y: 126 * unit)
                        .zIndex(750)

                    // Floating Battle Numbers
                    if let floatAt {
                        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                            let age = ctx.date.timeIntervalSince(floatAt)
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
                            }
                        }
                        .zIndex(780)
                    }

                    if counterFlash {
                        RadialGradient(colors: [.clear, Color.red.opacity(0.32)], center: .center, startRadius: 210 * unit, endRadius: 720 * unit)
                            .zIndex(800)
                    }
                }
                .frame(width: 1280 * unit, height: 720 * unit)
                .onChange(of: model.beat) { _, _ in
                    animateRound()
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
                Text("倒地 · 答对自救")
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
        let now = Date()
        let participants = model.towerParticipants
        let hSpots = partyFormation(count: participants.count)
        let mSpots = monsterFormation(monsters: t.monsters)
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
                let targetPt = ev.targetIDs.first.flatMap { tid in t.monsters.firstIndex(where: { $0.id == tid }) }.flatMap { $0 < mSpots.count ? CGPoint(x: mSpots[$0].x - 16 * unit, y: mSpots[$0].y - 110 * unit) : nil } ?? defaultEnemyPt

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

        if !t.lastDropsByHero.isEmpty {
            nextHeroFX.append(EffectCue(id: "lootDropSunburst", clip: "collectLegendary", anchor: defaultEnemyPt, direction: 1, delay: 0.36, scale: 2.0 * unit, layer: .front))
        }

        rolledDice = nextDice
        shots = nextShots
        heroFX = nextHeroFX
        counterFX = nextCounterFX
        floatingCues = nextFloats
        if !nextDice.isEmpty { diceAt = now }
        fxAt = now
        floatAt = now
        if !attackers.isEmpty {
            heroAttackAt = now
            withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { attackingIDs = attackers }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                monsterHurtAt = Date()
                withAnimation(.default.repeatCount(4, autoreverses: true).speed(4)) { shake = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { shake = false }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { attackingIDs = [] }
            }
        }
        if hasEnemyCounter {
            let delay = attackers.isEmpty ? 0.05 : 0.70
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                let cNow = Date()
                monsterAttackAt = cNow
                monsterCastAt = cNow
                counterFXAt = cNow
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                    heroHurtAt = Date()
                    withAnimation(.easeOut(duration: 0.15)) { counterFlash = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                        withAnimation(.easeOut(duration: 0.3)) {
                            counterFlash = false
                            heroHurtAt = nil
                        }
                    }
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

    private func brazierWithGlow(x: CGFloat, y: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(red: 1.0, green: 0.68, blue: 0.22).opacity(0.45), Color.orange.opacity(0.14), .clear], center: .center, startRadius: 6 * unit, endRadius: 90 * unit))
                .frame(width: 180 * unit, height: 180 * unit)
                .offset(y: -34 * unit)
            HD2DProp(name: "MiniGameBrazier", height: height, depthBlur: 0, shadow: true)
        }
        .position(x: x, y: y)
        .zIndex(Double(y))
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
                            Text("难度：\(t.difficulty.title) · 共答 \(t.round) 题 · 每位同学选 1 件纯装备带去下一局")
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
                        Text("试炼战利品 · 每人挑 1 件带去下局（只能用一局 · 绝无消耗品）")
                            .font(.system(size: 15.5 * unit, weight: .heavy, design: .rounded))
                            .foregroundStyle(MiniGamePalette.ink)

                        ScrollView(.vertical, showsIndicators: true) {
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
                                Label("传承已锁定 · 开新地图时自动穿戴", systemImage: "checkmark.circle.fill")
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

            if hero.drops.isEmpty {
                Text("本局未获得战利品（需通关第 1 层或答对 ≥ 1 题）")
                    .font(.system(size: 13 * unit, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.gray)
                    .padding(.vertical, 10 * unit)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8 * unit) {
                        ForEach(hero.drops) { drop in
                            let def = try? model.catalog.item(drop.itemID)
                            let selected = picked?.id == drop.id
                            let card = dropCard(drop: drop, def: def, selected: selected)
                            if interactive && !model.towerLocked {
                                Button {
                                    model.towerPicks[hero.id] = drop
                                    model.beat += 1
                                } label: { card }
                                .buttonStyle(.plain)
                            } else {
                                card
                            }
                        }
                    }
                    .padding(.vertical, 2 * unit)
                }
            }
        }
        .padding(.horizontal, 12 * unit).padding(.vertical, 8 * unit)
        .background(RoundedRectangle(cornerRadius: 14 * unit, style: .continuous).fill(Color(red: 0.95, green: 0.97, blue: 0.98)))
        .overlay(RoundedRectangle(cornerRadius: 14 * unit, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 1 * unit))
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
