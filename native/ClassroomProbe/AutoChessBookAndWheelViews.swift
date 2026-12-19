import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Shared Team Colors

enum AutoChessTeamTheme {
    static let colors: [Color] = [
        Color(red: 0.90, green: 0.30, blue: 0.30), // 红队
        Color(red: 0.24, green: 0.54, blue: 0.94), // 蓝队
        Color(red: 0.94, green: 0.68, blue: 0.14)  // 黄队
    ]

    static let names = ["红队", "蓝队", "黄队"]
    static let badges = ["🔴", "🔵", "🟡"]

    static func color(for teamIndex: Int) -> Color {
        colors[((teamIndex % colors.count) + colors.count) % colors.count]
    }

    static func name(for teamIndex: Int) -> String {
        names[((teamIndex % names.count) + names.count) % names.count]
    }

    static func badge(for teamIndex: Int) -> String {
        badges[((teamIndex % badges.count) + badges.count) % badges.count]
    }
}

// MARK: - 1. Picture-Book Top Status Strip (≤ 38pt, collapsible)

struct AutoChessBookTopBar: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    @ObservedObject private var dropTargets = BookDropTargets.shared
    var interactive = false

    var body: some View {
        if let eng = autoChess.engine {
            let state = eng.state
            VStack(alignment: .leading, spacing: 6) {
                if autoChess.topBarCollapsed {
                    HStack {
                        if interactive {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) { autoChess.topBarCollapsed = false }
                            } label: {
                                Label("⚔️ \(state.currentStage)/\(state.config.totalStages) · 展开", systemImage: "chevron.down.circle.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(.black.opacity(0.65), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                } else {
                    HStack(spacing: 8) {
                        // Stage & Score Progress Pill
                        HStack(spacing: 6) {
                            Text("⚔️ 第\(state.currentStage)关")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(red: 1.0, green: 0.86, blue: 0.38))
                            if state.config.mode.isTeamMode {
                                ForEach(eng.activeTeamIndices, id: \.self) { t in
                                    Text("\(AutoChessTeamTheme.badge(for: t)) \(eng.teamScore(for: t))")
                                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                                        .monospacedDigit()
                                }
                            } else {
                                let total = eng.totalClassScore
                                Text("\(total) / \(state.config.targetScore)")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Color.white.opacity(0.14), in: Capsule())

                        Spacer(minLength: 4)

                        // 1-6 Student Status Chips
                        HStack(spacing: 6) {
                            ForEach(state.heroes) { hero in
                                let burst = autoChess.recentStarBursts.last { $0.studentID == hero.id }
                                let teamColor = state.config.mode.isTeamMode
                                    ? AutoChessTeamTheme.color(for: hero.teamIndex)
                                    : MiniGamePalette.side(state.heroes.firstIndex(where: { $0.id == hero.id }) ?? 0)
                                let xpFrac: CGFloat = {
                                    let th = eng.starThresholds
                                    if hero.star < 5 {
                                        let lo = th[max(0, hero.star - 1)]
                                        let hi = max(lo + 1, th[min(4, hero.star)])
                                        return CGFloat(max(0, min(1, Double(hero.xp - lo) / Double(hi - lo))))
                                    }
                                    let overflow = max(0, hero.xp - th[4])
                                    return CGFloat(Double(overflow % max(1, eng.resonanceStep)) / Double(max(1, eng.resonanceStep)))
                                }()
                                VStack(spacing: 2) {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(teamColor)
                                            .frame(width: 7.5, height: 7.5)
                                        Text(hero.name)
                                            .font(.system(size: 11, weight: .bold))
                                            .lineLimit(1)
                                        Text("⭐\(hero.personalScore)")
                                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(Color(red: 1.0, green: 0.88, blue: 0.42))
                                        Text("\(hero.star)★")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.cyan)
                                        HStack(spacing: 2) {
                                            Image(systemName: "pawprint.fill")
                                                .font(.system(size: 8, weight: .bold))
                                            Text("\(hero.minions.count)/3")
                                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                        }
                                        .foregroundStyle(Color(red: 0.68, green: 0.96, blue: 0.78))
                                        if hero.batteries > 0 {
                                            Text("⚡\(hero.batteries)")
                                                .font(.system(size: 10, weight: .heavy))
                                                .foregroundStyle(.yellow)
                                        }
                                        if burst != nil {
                                            Text("★+\(burst!.points)")
                                                .font(.system(size: 10, weight: .black))
                                                .foregroundStyle(.yellow)
                                                .transition(.scale.combined(with: .opacity))
                                        }
                                    }
                                    // Live golden Star-Up progress bar right inside each student pill!
                                    GeometryReader { bg in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.18))
                                            Capsule()
                                                .fill(hero.star >= 5 ? Color.purple : Color(red: 1.0, green: 0.84, blue: 0.30))
                                                .frame(width: max(4, bg.size.width * xpFrac))
                                        }
                                    }
                                    .frame(height: 3.5)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .frame(height: 30)
                                .background(
                                    Color.white.opacity((interactive && dropTargets.hover == hero.id) ? 0.42 : (burst != nil ? 0.28 : 0.14)),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().stroke(
                                        (interactive && dropTargets.hover == hero.id) ? Color.yellow : (burst != nil ? Color.yellow : teamColor.opacity(0.65)),
                                        lineWidth: (interactive && dropTargets.hover == hero.id) ? 2.4 : (burst != nil ? 1.5 : 0.8)
                                    )
                                )
                                .scaleEffect((interactive && dropTargets.hover == hero.id) ? 1.12 : 1.0)
                                .background {
                                    if interactive {
                                        GeometryReader { g in
                                            Color.clear
                                                .onAppear { dropTargets.setFrame(g.frame(in: .global), for: hero.id, source: .book) }
                                                .onChange(of: g.frame(in: .global)) { _, rect in
                                                    dropTargets.setFrame(rect, for: hero.id, source: .book)
                                                }
                                                .onDisappear { dropTargets.setFrame(nil, for: hero.id, source: .book) }
                                        }
                                    }
                                }
                                .onTapGesture {
                                    if interactive { autoChess.praise(studentID: hero.id) }
                                }
                                .onLongPressGesture(minimumDuration: 0.35) {
                                    if interactive { autoChess.highlight(studentID: hero.id) }
                                }
                                .animation(.spring(response: 0.28, dampingFraction: 0.65), value: burst?.id)
                                .animation(.spring(response: 0.18, dampingFraction: 0.72), value: dropTargets.hover == hero.id)
                            }
                        }

                        if interactive {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) { autoChess.topBarCollapsed = true }
                            } label: {
                                Image(systemName: "chevron.up.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .frame(maxWidth: .infinity)
                    .background(.black.opacity(0.66))
                    .foregroundStyle(.white)
                }

                if let toast = autoChess.recentToast {
                    HStack {
                        Spacer()
                        Text(toast.text)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5)
                            .background(toast.tint.opacity(0.92), in: Capsule())
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    }
                    .padding(.trailing, 12)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
    }
}

// MARK: - 2. Teacher Picture-Book Quick Feed Bar

struct AutoChessBookTeacherBar: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    var onEnterBattle: () -> Void
    var onOpenWheel: () -> Void

    var body: some View {
        if let eng = autoChess.engine {
            let state = eng.state
            HStack(spacing: 8) {
                // Quick-feed student pills (instant tap = +1, long-press or ⚡ = +2 & +1⚡)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(state.heroes.enumerated()), id: \.element.id) { idx, hero in
                            let tint = state.config.mode.isTeamMode
                                ? AutoChessTeamTheme.color(for: hero.teamIndex)
                                : MiniGamePalette.side(idx)
                            HStack(spacing: 4) {
                                Button {
                                    autoChess.praise(studentID: hero.id)
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(tint)
                                            .frame(width: 10, height: 10)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(hero.name)
                                                .font(.system(size: 12, weight: .bold))
                                                .lineLimit(1)
                                            Text("\(hero.personalScore)分 · \(hero.star)★ · ⚡\(hero.batteries)")
                                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                                .foregroundStyle(GameTheme.muted)
                                                .monospacedDigit()
                                        }
                                    }
                                    .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)
                                .simultaneousGesture(
                                    LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                                        autoChess.highlight(studentID: hero.id)
                                    }
                                )

                                Button {
                                    autoChess.highlight(studentID: hero.id)
                                } label: {
                                    Text("+2⚡")
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 5)
                                        .background(Color.orange, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .help("精彩句型/表演：+2积分 +1⚡")
                            }
                            .padding(.trailing, 4)
                            .background(Color.white.opacity(0.78), in: Capsule())
                            .overlay(Capsule().stroke(tint.opacity(0.55), lineWidth: 1))
                        }
                    }
                }

                Button {
                    autoChess.classRead()
                } label: {
                    Label("齐读+1", systemImage: "megaphone.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))

                Button {
                    onOpenWheel()
                } label: {
                    Label("转盘", systemImage: "chart.pie.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .orange))

                Button {
                    onEnterBattle()
                } label: {
                    let pending = state.pendingPrepQueue.count
                    Label(
                        pending > 0 ? "⚔️ 进战场 (\(pending))" : "⚔️ 进战场",
                        systemImage: "flame.fill"
                    )
                }
                .buttonStyle(GlassIconButtonStyle(tint: .red, prominent: true))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassPanel(radius: 20, padding: 0)
        }
    }
}

// MARK: - 3. Intermission Four-Tier Automatic Prize Wheel

struct AutoChessPrizeWheelView: UIViewRepresentable {
    let entries: [AutoChessWheelPoolEntry]
    let tier: AutoChessWheelTier
    let catalog: GameCatalog
    let spinToken: Int
    let targetSlot: Int?

    final class Coordinator {
        var lastSpinToken = 0
        var lastSignature = ""
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MeadowPrizeWheelView {
        let view = MeadowPrizeWheelView()
        view.slices = makeSlices()
        context.coordinator.lastSignature = signature()
        return view
    }

    func updateUIView(_ view: MeadowPrizeWheelView, context: Context) {
        let sig = signature()
        if sig != context.coordinator.lastSignature && !view.spinning {
            view.slices = makeSlices()
            context.coordinator.lastSignature = sig
        }
        if spinToken != context.coordinator.lastSpinToken, let slot = targetSlot, entries.indices.contains(slot) {
            context.coordinator.lastSpinToken = spinToken
            view.spin(to: slot, duration: 3.1) {
                view.celebrate(slot)
            }
        }
    }

    private func signature() -> String {
        "\(tier.rawValue)|" + entries.map { "\($0.title):\($0.weight)" }.joined(separator: ",")
    }

    private func makeSlices() -> [WheelSlice] {
        let fallbackRarity: MeadowItemRarity = {
            switch tier {
            case .bronze: return .common
            case .silver: return .rare
            case .gold: return .epic
            case .astral: return .legendary
            }
        }()

        return entries.map { entry in
            switch entry.kind {
            case .score(let amount):
                return WheelSlice(
                    title: entry.title,
                    icon: VoxelSpriteBaker.shared.uiIconImage(kind: .star) ?? UIImage(systemName: "star.fill")?.withTintColor(.systemOrange, renderingMode: .alwaysOriginal),
                    badge: "+\(amount)",
                    rarity: fallbackRarity,
                    coins: true,
                    weight: Double(entry.weight)
                )
            case .equipment(let itemID):
                let item = try? catalog.item(itemID)
                let r = MeadowItemRarity.of(itemID, item: item)
                return WheelSlice(
                    title: item?.name ?? entry.title,
                    icon: MeadowItemIcon.image(itemID, item: item),
                    badge: r.stars,
                    rarity: r,
                    weight: Double(entry.weight)
                )
            case .minion(let species, let star):
                return WheelSlice(
                    title: entry.title,
                    icon: VoxelSpriteBaker.shared.monsterImage(species: species, isBoss: false, pose: .ready, mirrored: false),
                    badge: "\(star)★",
                    rarity: star >= 3 ? .legendary : (star == 2 ? .epic : .rare),
                    weight: Double(entry.weight)
                )
            case .weaponForge(let levels):
                return WheelSlice(
                    title: entry.title,
                    icon: VoxelSpriteBaker.shared.uiIconImage(kind: .hammer) ?? UIImage(systemName: "hammer.fill")?.withTintColor(.systemOrange, renderingMode: .alwaysOriginal),
                    badge: "+\(levels)",
                    rarity: .rare,
                    weight: Double(entry.weight)
                )
            case .batteries(let count):
                return WheelSlice(
                    title: entry.title,
                    icon: VoxelSpriteBaker.shared.uiIconImage(kind: .battery) ?? UIImage(systemName: "bolt.fill")?.withTintColor(.systemYellow, renderingMode: .alwaysOriginal),
                    badge: "+\(count)⚡",
                    rarity: .rare,
                    weight: Double(entry.weight)
                )
            case .heroStarBoost:
                return WheelSlice(
                    title: entry.title,
                    icon: VoxelSpriteBaker.shared.uiIconImage(kind: .crown) ?? UIImage(systemName: "crown.fill")?.withTintColor(.systemYellow, renderingMode: .alwaysOriginal),
                    badge: "升星",
                    rarity: .epic,
                    weight: Double(entry.weight)
                )
            case .teamBlessing:
                return WheelSlice(
                    title: entry.title,
                    icon: VoxelSpriteBaker.shared.uiIconImage(kind: .blessing) ?? UIImage(systemName: "sparkles")?.withTintColor(.systemPurple, renderingMode: .alwaysOriginal),
                    badge: "祝福",
                    rarity: tier == .astral ? .legendary : .epic,
                    weight: Double(entry.weight)
                )
            }
        }
    }
}

/// Public TV & preview overlay for the Auto-Chess four-tier intermission wheel.
struct AutoChessWheelPublicOverlay: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        if autoChess.wheelOpen, let studentID = autoChess.currentWheelStudentID,
           let hero = autoChess.engine?.state.heroes.first(where: { $0.id == studentID }) {
            ZStack {
                Color.black.opacity(0.62).ignoresSafeArea()

                HStack(spacing: 32) {
                    AutoChessPrizeWheelView(
                        entries: autoChess.wheelPoolEntries,
                        tier: autoChess.wheelTier,
                        catalog: autoChess.catalog,
                        spinToken: autoChess.wheelSpinToken,
                        targetSlot: autoChess.wheelTargetSlot
                    )
                    .frame(width: 440, height: 440)

                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Text(autoChess.wheelTier.title)
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .background(tierColor(autoChess.wheelTier), in: Capsule())
                            Text("课间幸运转盘")
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                        }

                        Text(hero.name)
                            .font(.system(size: 32, weight: .black, design: .rounded))
                            .foregroundStyle(Color(red: 1.0, green: 0.90, blue: 0.45))

                        HStack(spacing: 12) {
                            Text("⭐ \(hero.personalScore)")
                            Text("\(hero.star)★")
                            HStack(spacing: 3) {
                                Image(systemName: "pawprint.fill")
                                Text("\(hero.minions.count)/3")
                            }
                        }
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.88))

                        if let result = autoChess.wheelLastResult, result.studentID == hero.id {
                            Label(result.title, systemImage: "gift.fill")
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(red: 1.0, green: 0.92, blue: 0.48))
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.yellow.opacity(0.8), lineWidth: 1.5))
                                .transition(.scale.combined(with: .opacity))
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(autoChess.wheelPoolEntries.enumerated()), id: \.offset) { _, e in
                                    Text("• \(e.title)")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.92))
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .frame(width: 400, alignment: .leading)
                }
                .padding(32)

                if let flyAt = autoChess.wheelFlyingRewardAt {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                        let age = ctx.date.timeIntervalSince(flyAt)
                        if age >= 0 && age < 1.15 {
                            let k = CGFloat(min(1.0, age / 0.85))
                            let ease = 1 - pow(1 - k, 3)
                            let x = 360 + ease * 360
                            let y = 360 - sin(k * .pi) * 130 - ease * 110
                            ZStack {
                                Circle()
                                    .fill(RadialGradient(colors: [.white, .yellow, .orange.opacity(0.4), .clear], center: .center, startRadius: 2, endRadius: 34))
                                    .frame(width: 68, height: 68)
                                Image(systemName: "sparkles")
                                    .font(.system(size: 28, weight: .black))
                                    .foregroundStyle(.white)
                            }
                            .opacity(age > 0.85 ? max(0, 1 - (age - 0.85) / 0.3) : 1)
                            .position(x: x, y: y)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .transition(.opacity)
        }
    }

    private func tierColor(_ tier: AutoChessWheelTier) -> Color {
        switch tier {
        case .bronze: return Color(red: 0.72, green: 0.44, blue: 0.22)
        case .silver: return Color(red: 0.44, green: 0.54, blue: 0.68)
        case .gold: return Color(red: 0.88, green: 0.60, blue: 0.08)
        case .astral: return Color(red: 0.58, green: 0.30, blue: 0.88)
        }
    }
}

/// Teacher-only controls shown when the intermission wheel is open.
struct AutoChessWheelTeacherPanel: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        if autoChess.wheelOpen, let state = autoChess.engine?.state {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Label("🎡 课间点选转盘", systemImage: "chart.pie.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)

                    Picker("档次", selection: Binding(
                        get: { autoChess.wheelTier },
                        set: { autoChess.setWheelTier($0) }
                    )) {
                        ForEach(AutoChessWheelTier.allCases, id: \.self) { t in
                            Text(t.title).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 280)
                    .disabled(autoChess.wheelSpinning)

                    Spacer()

                    Button {
                        autoChess.startWheelSpin()
                    } label: {
                        Label(autoChess.wheelSpinning ? "旋转中…" : "开始抽取", systemImage: "play.circle.fill")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: true))
                    .disabled(autoChess.wheelSpinning || autoChess.currentWheelStudentID == nil)

                    if autoChess.wheelCursor + 1 < autoChess.wheelQueue.count {
                        Button {
                            autoChess.nextWheelStudent()
                        } label: {
                            Label("下一位", systemImage: "forward.fill")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))
                        .disabled(autoChess.wheelSpinning)
                    }

                    Button {
                        autoChess.closeWheel()
                    } label: {
                        Label("关闭转盘", systemImage: "xmark.circle")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: .red))
                    .disabled(autoChess.wheelSpinning)
                }

                // Multi-select specific students for this wheel round
                HStack(spacing: 6) {
                    Text("勾选学生：")
                        .font(.caption.bold())
                        .foregroundStyle(GameTheme.muted)
                    ForEach(state.heroes) { hero in
                        let selected = autoChess.wheelQueue.contains(hero.id)
                        let activeNow = autoChess.currentWheelStudentID == hero.id
                        Button {
                            autoChess.toggleWheelStudent(hero.id)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                Text(hero.name)
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(activeNow ? Color.orange : (selected ? GameTheme.primary.opacity(0.18) : Color.white.opacity(0.6)), in: Capsule())
                            .foregroundStyle(activeNow ? .white : GameTheme.ink)
                        }
                        .buttonStyle(.plain)
                        .disabled(autoChess.wheelSpinning)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(radius: 18, padding: 0)
        }
    }
}
