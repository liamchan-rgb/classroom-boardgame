import SwiftUI
import ClassroomGameCore
import MeadowWorldSupport

/// Launch & configuration sheet for the isolated Auto-Chess test mode.
struct AutoChessSetupSheet: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    var onClose: () -> Void

    enum Tab: Int, CaseIterable {
        case newMatch = 0
        case resumeSave = 1
    }

    @State private var tab: Tab = .newMatch
    @State private var teamModeCount: Int = 1 // 1 = soloTarget, 2 = 2 teams, 3 = 3 teams
    @State private var mapTheme: MeadowMapTheme = .meadow
    @State private var preset: AutoChessLessonPreset = .standard2h
    @State private var targetScore: Double = 200
    @State private var perStudentGoal: Double = 35
    @State private var difficulty: GameDifficulty = .normal
    @State private var totalStages: Int = 8
    @State private var className: String? = nil
    @State private var students: [AutoChessStudentSetup] = AutoChessSetupSheet.defaultStudents()
    @State private var rosters: [ClassRoster] = []
    @State private var errorMessage: String?

    private static let defaultClassPool = ["guardian", "ranger", "elementalist", "windstalker", "archmage", "paladin"]

    private static func defaultStudents() -> [AutoChessStudentSetup] {
        (0..<4).map { idx in
            AutoChessStudentSetup(
                id: "s\(idx + 1)",
                name: "学生\(idx + 1)",
                classID: defaultClassPool[idx % defaultClassPool.count],
                teamIndex: idx % 2
            )
        }
    }

    private var previewBaseB: Int {
        max(12, Int((targetScore / Double(max(1, students.count))).rounded()))
    }

    private var previewThresholds: [Int] {
        let b = Double(previewBaseB)
        let t2 = max(1, Int((b * 0.14).rounded()))
        let t3 = max(t2 + 1, Int((b * 0.35).rounded()))
        let t4 = max(t3 + 1, Int((b * 0.62).rounded()))
        let t5 = max(t4 + 1, Int((b * 0.95).rounded()))
        return [t2, t3, t4, t5]
    }

    private var previewEggInterval: Int {
        max(3, Int((Double(previewBaseB) / 10.0).rounded()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Label("⚔️ 自走棋大闯关（测试版）", systemImage: "shield.lefthalf.filled")
                    .font(.title2.bold())
                    .foregroundStyle(GameTheme.primary)
                Spacer()
                Picker("", selection: $tab) {
                    Text("开始新局").tag(Tab.newMatch)
                    Text("继续存档 (\(autoChess.savedSummaries.count))").tag(Tab.resumeSave)
                }
                .pickerStyle(.segmented)
                .frame(width: 280)
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(GameTheme.muted)
                }
                .buttonStyle(.plain)
            }

            Text("独立测试通道：单独存储于 auto-chess/，100% 不触碰现有青草林地/天空岛大地图存档与课堂进度。")
                .font(.caption)
                .foregroundStyle(GameTheme.muted)

            if tab == .resumeSave {
                resumeView
            } else {
                newMatchView
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption.bold())
                    .foregroundStyle(.red)
            }
        }
        .padding(20)
        .frame(width: 960, height: 670)
        .background(GlassBackdrop())
        .foregroundStyle(GameTheme.ink)
        .onAppear {
            autoChess.refreshSaves()
            rosters = (try? MeadowMapSettingsViewController.rosterStore.all()) ?? []
        }
    }

    // MARK: - Resume Saved Runs

    private var resumeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            if autoChess.savedSummaries.isEmpty {
                ContentUnavailableView(
                    "暂无自走棋存档",
                    systemImage: "tray",
                    description: Text("切换回「开始新局」配置学生和目标分值即可启动测试。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(autoChess.savedSummaries) { item in
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text(item.className ?? "未命名班级")
                                            .font(.headline)
                                        Text(item.mode.isTeamMode ? "\(item.mode.teamCount) 组对抗" : "不分组达标")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 8).padding(.vertical, 3)
                                            .background(GameTheme.primary.opacity(0.14), in: Capsule())
                                        Text("第 \(item.currentStage)/\(item.totalStages) 关")
                                            .font(.caption.bold())
                                            .foregroundStyle(.orange)
                                    }
                                    Text("成员：\(item.studentNames.joined(separator: "、")) · 累计分 \(item.totalScore)/\(item.targetScore)")
                                        .font(.subheadline)
                                        .foregroundStyle(GameTheme.muted)
                                    Text("保存于 \(item.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption2)
                                        .foregroundStyle(GameTheme.muted)
                                }
                                Spacer()
                                Button {
                                    do {
                                        try autoChess.resume(id: item.id)
                                        onClose()
                                    } catch {
                                        errorMessage = error.localizedDescription
                                    }
                                } label: {
                                    Label("继续闯关", systemImage: "play.fill")
                                }
                                .buttonStyle(GlassIconButtonStyle(prominent: true))

                                Button(role: .destructive) {
                                    autoChess.deleteSave(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(GlassIconButtonStyle(tint: .red))
                            }
                            .padding(14)
                            .glassPanel(radius: 14, padding: 0)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    // MARK: - New Match Config

    private var newMatchView: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                // Left column: Mode, Pacing & Difficulty
                VStack(alignment: .leading, spacing: 12) {
                    Text("赛制与课长节奏")
                        .font(.headline)

                    Picker("战役地图主题", selection: $mapTheme) {
                        Text("🌿 青草林地").tag(MeadowMapTheme.meadow)
                        Text("☁️ 天空岛").tag(MeadowMapTheme.skyIsland)
                    }
                    .pickerStyle(.segmented)

                    Picker("赛制", selection: $teamModeCount) {
                        Text("不分组 · 固定达标").tag(1)
                        Text("2 组红蓝对抗").tag(2)
                        Text("3 组红蓝黄").tag(3)
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("课堂时长预设（自动反推升星与掉蛋频率）")
                            .font(.caption.bold())
                            .foregroundStyle(GameTheme.muted)
                        HStack(spacing: 8) {
                            ForEach(AutoChessLessonPreset.allCases, id: \.self) { p in
                                Button {
                                    preset = p
                                    targetScore = Double(p.defaultTargetScore)
                                    perStudentGoal = Double(p.defaultPerStudentGoal)
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(p.title).font(.caption.bold())
                                        Text("T=\(p.defaultTargetScore)").font(.caption2)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(preset == p ? GameTheme.primary : Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                                    .foregroundStyle(preset == p ? .white : GameTheme.ink)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("全班目标分值 T")
                            Spacer()
                            Text("\(Int(targetScore)) 分").bold().monospacedDigit()
                        }
                        Slider(value: $targetScore, in: 60...450, step: 10)
                            .tint(GameTheme.primary)
                    }

                    if teamModeCount == 1 {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("单人达标金冠线")
                                Spacer()
                                Text("\(Int(perStudentGoal)) 分").bold().monospacedDigit()
                            }
                            Slider(value: $perStudentGoal, in: 15...90, step: 5)
                                .tint(.orange)
                        }
                    }

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("怪物难度").font(.caption.bold()).foregroundStyle(GameTheme.muted)
                            Picker("难度", selection: $difficulty) {
                                ForEach(GameDifficulty.allCases, id: \.self) { d in
                                    Text(d.title).tag(d)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("关卡波数").font(.caption.bold()).foregroundStyle(GameTheme.muted)
                            Stepper("\(totalStages) 关", value: $totalStages, in: 4...10)
                        }
                    }

                    // Live Adaptive Rhythm Card
                    VStack(alignment: .leading, spacing: 5) {
                        Text("实时自适应节奏预览（\(students.count) 人）")
                            .font(.caption.bold())
                            .foregroundStyle(GameTheme.primary)
                        Text("• 人均预期作答 B = \(previewBaseB) 次 · 每 \(previewEggInterval) 次作答空降 1 只跟班")
                            .font(.caption2)
                        Text("• 升星门槛：2★(\(previewThresholds[0])) → 3★(\(previewThresholds[1])) → 4★(\(previewThresholds[2])) → 5★(\(previewThresholds[3]))，之后无限神化共鸣")
                            .font(.caption2)
                        if teamModeCount >= 2 {
                            Text("• 若分组人数不等（如 2+1），少人组自动按 M/k 倍率补正成长与团队分")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))

                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(width: 410)
                .glassPanel(radius: 16, padding: 0)

                // Right column: Students & Saved Class Import
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("参战学生（\(students.count)/6）")
                            .font(.headline)
                        Spacer()
                        if !rosters.isEmpty {
                            Menu {
                                ForEach(rosters) { roster in
                                    Button(roster.name) {
                                        importRoster(roster)
                                    }
                                }
                            } label: {
                                Label(className ?? "导入班级", systemImage: "person.2.badge.gearshape")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))
                        }
                        Button {
                            addStudent()
                        } label: {
                            Label("加人", systemImage: "plus")
                        }
                        .buttonStyle(GlassIconButtonStyle())
                        .disabled(students.count >= 6)
                    }

                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach($students) { $student in
                                studentRow(student: $student)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassPanel(radius: 16, padding: 0)
            }

            HStack {
                Button("取消") { onClose() }
                    .buttonStyle(GlassIconButtonStyle())
                Spacer()
                Button {
                    launchMatch()
                } label: {
                    Label("⚔️ 启动自走棋大闯关", systemImage: "play.fill")
                        .font(.headline)
                        .padding(.horizontal, 14)
                }
                .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary, prominent: true))
            }
        }
    }

    private func studentRow(student: Binding<AutoChessStudentSetup>) -> some View {
        let faction = AutoChessEngine.faction(forClass: student.wrappedValue.classID)
        let classDef = try? autoChess.catalog.playerClass(student.wrappedValue.classID)
        return HStack(spacing: 8) {
            Text(faction.icon)
                .font(.title3)
                .frame(width: 28)

            ClassroomTextField(
                placeholder: "学生姓名",
                text: student.name,
                limit: 18
            )
            .frame(width: 110, height: 34)
            .padding(.horizontal, 8)
            .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))

            Menu {
                ForEach(autoChess.catalog.classes) { cls in
                    let f = AutoChessEngine.faction(forClass: cls.id)
                    Button {
                        student.wrappedValue.classID = cls.id
                    } label: {
                        Text("\(f.icon) \(cls.name)（\(f.title)）")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(classDef?.name ?? student.wrappedValue.classID)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .padding(.horizontal, 8)
                .frame(height: 34)
                .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            if teamModeCount >= 2 {
                Picker("", selection: student.teamIndex) {
                    Text("红").tag(0)
                    Text("蓝").tag(1)
                    if teamModeCount >= 3 {
                        Text("黄").tag(2)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: teamModeCount >= 3 ? 116 : 80)
            }

            Spacer(minLength: 0)

            Button {
                students.removeAll { $0.id == student.wrappedValue.id }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red.opacity(0.75))
            }
            .buttonStyle(.plain)
            .disabled(students.count <= 1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private func importRoster(_ roster: ClassRoster) {
        className = roster.name
        students = roster.students.prefix(6).enumerated().map { idx, s in
            AutoChessStudentSetup(
                id: "s\(idx + 1)",
                name: s.name,
                classID: s.classID,
                appearance: s.appearance,
                teamIndex: s.team
            )
        }
        if roster.teamCount >= 2 {
            teamModeCount = min(3, roster.teamCount)
        }
    }

    private func addStudent() {
        guard students.count < 6 else { return }
        let idx = students.count
        let usedIDs = Set(students.map(\.id))
        var nextNum = idx + 1
        while usedIDs.contains("s\(nextNum)") { nextNum += 1 }
        students.append(AutoChessStudentSetup(
            id: "s\(nextNum)",
            name: "学生\(nextNum)",
            classID: Self.defaultClassPool[idx % Self.defaultClassPool.count],
            teamIndex: teamModeCount >= 2 ? (idx % teamModeCount) : 0
        ))
    }

    private func launchMatch() {
        let mode: AutoChessMode = teamModeCount >= 2
            ? .teams(count: teamModeCount)
            : .soloTarget(goalScore: Int(targetScore), perStudentGoal: Int(perStudentGoal))
        let config = AutoChessConfig(
            mode: mode,
            targetScore: Int(targetScore),
            difficulty: difficulty,
            totalStages: totalStages,
            seed: UInt64(Date().timeIntervalSince1970 * 1000) & 0xFFFF_FFFF,
            className: className,
            mapTheme: mapTheme
        )
        do {
            try autoChess.startNew(config: config, students: students)
            onClose()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
