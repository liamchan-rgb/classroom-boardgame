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
    @State private var shieldQuizTargetScore: Int = 12
    @State private var postBattleQuizTargetScore: Int = 12
    @State private var quizQuestionSeconds: Int = 10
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
                Label("自走棋", systemImage: "shield.lefthalf.filled")
                    .font(.title2.bold())
                    .foregroundStyle(GameTheme.primary)
                Spacer()
                Picker("", selection: $tab) {
                    Text("新局").tag(Tab.newMatch)
                    Text("存档 (\(autoChess.savedSummaries.count))").tag(Tab.resumeSave)
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(GameTheme.muted)
                }
                .buttonStyle(.plain)
            }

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
                    "暂无存档",
                    systemImage: "tray"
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
                    Picker("地图", selection: $mapTheme) {
                        Text("🌿 林地").tag(MeadowMapTheme.meadow)
                        Text("☁️ 天空岛").tag(MeadowMapTheme.skyIsland)
                    }
                    .pickerStyle(.segmented)

                    Picker("赛制", selection: $teamModeCount) {
                        Text("单人").tag(1)
                        Text("2队").tag(2)
                        Text("3队").tag(3)
                    }
                    .pickerStyle(.segmented)

                    HStack(spacing: 8) {
                        ForEach(AutoChessLessonPreset.allCases, id: \.self) { p in
                            Button {
                                preset = p
                                targetScore = Double(p.defaultTargetScore)
                                perStudentGoal = Double(p.defaultPerStudentGoal)
                            } label: {
                                VStack(spacing: 2) {
                                    Text(p.title).font(.caption.bold())
                                    Text("🎯\(p.defaultTargetScore)").font(.caption2)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(preset == p ? GameTheme.primary : Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(preset == p ? .white : GameTheme.ink)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label("目标分", systemImage: "target")
                            Spacer()
                            Text("\(Int(targetScore))").bold().monospacedDigit()
                        }
                        Slider(value: $targetScore, in: 60...450, step: 10)
                            .tint(GameTheme.primary)
                    }

                    if teamModeCount == 1 {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Label("金冠线", systemImage: "crown.fill")
                                Spacer()
                                Text("\(Int(perStudentGoal))").bold().monospacedDigit()
                            }
                            Slider(value: $perStudentGoal, in: 15...90, step: 5)
                                .tint(.orange)
                        }
                    }

                    HStack(spacing: 12) {
                        Picker("难度", selection: $difficulty) {
                            ForEach(GameDifficulty.allCases, id: \.self) { d in
                                Text(d.title).tag(d)
                            }
                        }
                        .pickerStyle(.segmented)

                        Stepper("⚔️ \(totalStages)", value: $totalStages, in: 4...10)
                            .fixedSize()
                    }

                    // Customizable Shield-Break, Post-Battle Revive/Bonus & 10s Countdown Rules
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Label("破盾积分", systemImage: "bolt.shield.fill")
                                .font(.caption.bold())
                            Spacer()
                            ForEach(AutoChessConfig.shieldQuizPresets, id: \.self) { val in
                                Button("\(val)") { shieldQuizTargetScore = val }
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(shieldQuizTargetScore == val ? Color.purple : Color.white.opacity(0.65), in: Capsule())
                                    .foregroundStyle(shieldQuizTargetScore == val ? .white : GameTheme.ink)
                                    .buttonStyle(.plain)
                            }
                            Stepper("", value: $shieldQuizTargetScore, in: 2...60, step: 2).labelsHidden().fixedSize()
                            Text("\(shieldQuizTargetScore)").font(.caption.bold()).monospacedDigit().frame(width: 24)
                        }

                        HStack(spacing: 6) {
                            Label("战后复活/加奖", systemImage: "heart.circle.fill")
                                .font(.caption.bold())
                            Spacer()
                            ForEach(AutoChessConfig.postBattleQuizPresets, id: \.self) { val in
                                Button("\(val)") { postBattleQuizTargetScore = val }
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(postBattleQuizTargetScore == val ? Color.orange : Color.white.opacity(0.65), in: Capsule())
                                    .foregroundStyle(postBattleQuizTargetScore == val ? .white : GameTheme.ink)
                                    .buttonStyle(.plain)
                            }
                            Stepper("", value: $postBattleQuizTargetScore, in: 2...60, step: 2).labelsHidden().fixedSize()
                            Text("\(postBattleQuizTargetScore)").font(.caption.bold()).monospacedDigit().frame(width: 24)
                        }

                        HStack(spacing: 6) {
                            Label("抽题倒计时", systemImage: "timer")
                                .font(.caption.bold())
                            Spacer()
                            ForEach(AutoChessConfig.quizTimerPresets, id: \.self) { sec in
                                Button("\(sec)s") { quizQuestionSeconds = sec }
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(quizQuestionSeconds == sec ? GameTheme.primary : Color.white.opacity(0.65), in: Capsule())
                                    .foregroundStyle(quizQuestionSeconds == sec ? .white : GameTheme.ink)
                                    .buttonStyle(.plain)
                            }
                            Stepper("", value: $quizQuestionSeconds, in: 3...120, step: 1).labelsHidden().fixedSize()
                            Text("\(quizQuestionSeconds)s").font(.caption.bold()).monospacedDigit().frame(width: 28)
                        }
                        Text("手动点选题目时不启动计时器；随机抽题答对自动切下一题并重置。")
                            .font(.caption2)
                            .foregroundStyle(GameTheme.muted)
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))

                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(width: 380)
                .glassPanel(radius: 16, padding: 0)

                // Right column: Students & Saved Class Import
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("\(students.count)/6", systemImage: "person.3.fill")
                            .font(.headline)
                        Spacer()
                        if teamModeCount >= 2 && students.count >= 2 {
                            Button {
                                let shuffled = students.indices.shuffled()
                                for (rank, idx) in shuffled.enumerated() {
                                    students[idx].teamIndex = rank % teamModeCount
                                }
                            } label: {
                                Label("随机分队", systemImage: "shuffle")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: .orange))
                        }
                        if !rosters.isEmpty {
                            Menu {
                                ForEach(rosters) { roster in
                                    Button(roster.name) {
                                        importRoster(roster)
                                    }
                                }
                            } label: {
                                Label(className ?? "班级", systemImage: "person.2.badge.gearshape")
                            }
                            .buttonStyle(GlassIconButtonStyle(tint: GameTheme.primary))
                        }
                        Button {
                            addStudent()
                        } label: {
                            Image(systemName: "plus")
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
                    Label("开始", systemImage: "play.fill")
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
            mapTheme: mapTheme,
            shieldQuizTargetScore: shieldQuizTargetScore,
            postBattleQuizTargetScore: postBattleQuizTargetScore,
            quizQuestionSeconds: quizQuestionSeconds
        )
        do {
            try autoChess.startNew(config: config, students: students)
            onClose()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
