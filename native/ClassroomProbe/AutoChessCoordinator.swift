import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport
import MeadowBattleSupport

/// Ephemeral toast displayed on the book top bar or stage when a milestone fires.
struct AutoChessToast: Equatable, Identifiable {
    let id: UUID
    let text: String
    let tint: Color

    init(id: UUID = UUID(), text: String, tint: Color = .orange) {
        self.id = id
        self.text = text
        self.tint = tint
    }
}

/// Ephemeral flying-star pulse for the book top bar when the teacher taps a student avatar.
struct AutoChessStarBurst: Equatable, Identifiable {
    let id: UUID
    let studentID: String
    let points: Int
    let createdAt: Date

    init(id: UUID = UUID(), studentID: String, points: Int, createdAt: Date = Date()) {
        self.id = id
        self.studentID = studentID
        self.points = points
        self.createdAt = createdAt
    }
}

/// Active pixel FX overlay positioned in 1280×720 stage coordinates.
struct AutoChessStageFX: Identifiable, Equatable {
    let id: UUID
    let clipID: String
    let playedAt: Date
    let anchor: CGPoint
    let pixelScale: CGFloat
    let direction: CGFloat

    init(
        id: UUID = UUID(),
        clipID: String,
        playedAt: Date = Date(),
        anchor: CGPoint,
        pixelScale: CGFloat = 2.0,
        direction: CGFloat = 1
    ) {
        self.id = id
        self.clipID = clipID
        self.playedAt = playedAt
        self.anchor = anchor
        self.pixelScale = pixelScale
        self.direction = direction
    }
}

/// Independent presentation coordinator for the Auto-Chess test mode.
/// Holds its own `AutoChessEngine` and `AutoChessSaveStore`, completely isolated from `MeadowCampaignSave`.
@MainActor
final class AutoChessCoordinator: ObservableObject {
    @Published var active = false
    @Published private(set) var engine: AutoChessEngine?
    @Published private(set) var savedSummaries: [AutoChessSaveSummary] = []
    @Published var statusMessage = "点击学生头像即可喂棋，或进入战场开始演武"

    // Book / PPT overlay state
    @Published var topBarCollapsed = false
    @Published var recentToast: AutoChessToast?
    @Published var recentStarBursts: [AutoChessStarBurst] = []

    // Pre-battle 5s waterfall state
    @Published var prepWaterfallActive = false
    @Published var prepWaterfallEvents: [AutoChessPrepEvent] = []
    @Published var prepWaterfallStep = 0

    // Live battle animation state
    @Published var battlePausedForBook = false
    @Published var heroActionPulse: [String: (action: HD2DBattleHero.Action, at: Date)] = [:]
    @Published var monsterHitPulse: [Int: Date] = [:]
    @Published var monsterCastPulse: [Int: Date] = [:]
    @Published var activeFX: [AutoChessStageFX] = []
    @Published var showSettlement = false

    // Shield-break quiz state
    @Published var activeQuizLane: Int?
    @Published var activeBankQuestion: QuizQuestion?
    @Published var quizShowAnswer = false
    @Published var quizStars: Int = 2
    @Published var quizSelectedCorrect: Set<String> = []
    @Published var quizSelectedWrong: Set<String> = []

    // Mini-game standalone quiz bar (when running mini-games without legacy campaign)
    @Published var miniGameQuestion: QuizQuestion?
    @Published var miniGameShowAnswer = false
    @Published var miniGamePickedCorrect: Set<String> = []
    @Published var miniGamePickedWrong: Set<String> = []

    // Intermission 4-tier prize wheel state
    @Published var wheelOpen = false
    @Published var wheelQueue: [String] = []
    @Published var wheelCursor = 0
    @Published var wheelTier: AutoChessWheelTier = .silver
    @Published var wheelPoolEntries: [AutoChessWheelPoolEntry] = []
    @Published var wheelSpinToken = 0
    @Published var wheelTargetSlot: Int?
    @Published var wheelSpinning = false
    @Published var wheelLastResult: AutoChessWheelResult?

    let store = AutoChessSaveStore()
    let catalog: GameCatalog = (try? GameCatalog.initial()) ?? (try! GameCatalog.initial())

    private var battleTimer: Timer?
    private var prepWorkItems: [DispatchWorkItem] = []
    private var lastStepTime = ProcessInfo.processInfo.systemUptime
    private var studentSpriteCache: [String: MiniGameModel.Student] = [:]
    private var wheelSeedState: UInt64 = 0xA170_C4E5_2026_1210

    init() {
        refreshSaves()
    }

    // MARK: - Persistence & Lifecycle

    func refreshSaves() {
        savedSummaries = (try? store.list()) ?? []
    }

    func startNew(config: AutoChessConfig, students: [AutoChessStudentSetup]) throws {
        stopTimersAndWaterfall()
        let created = try AutoChessEngine.newCampaign(config: config, students: students, catalog: catalog)
        engine = created
        active = true
        showSettlement = false
        wheelOpen = false
        activeQuizLane = nil
        activeBankQuestion = nil
        battlePausedForBook = false
        studentSpriteCache.removeAll()
        warmSprites()
        saveNow()
        statusMessage = "自走棋大闯关已开启（\(created.state.heroes.count) 人 · 目标 \(created.state.config.targetScore) 分）"
    }

    func resume(id: UUID) throws {
        stopTimersAndWaterfall()
        let loaded = try store.load(id: id)
        engine = AutoChessEngine(state: loaded)
        active = true
        showSettlement = false
        wheelOpen = false
        battlePausedForBook = false
        studentSpriteCache.removeAll()
        warmSprites()
        if let battle = loaded.activeBattle, !battle.finished {
            activeQuizLane = battle.lanes.first(where: \.shieldActive)?.laneIndex
            if activeQuizLane == nil {
                startBattleLoop()
            }
            statusMessage = "已恢复第 \(battle.stage) 关战场进度"
        } else {
            activeQuizLane = nil
            statusMessage = "已继续自走棋第 \(loaded.currentStage) 关"
        }
        refreshSaves()
    }

    func resumeLatest() throws {
        guard let latest = try store.latest() else {
            throw GameError("还没有保存的自走棋进度。")
        }
        try resume(id: latest.id)
    }

    func deleteSave(id: UUID) {
        try? store.delete(id: id)
        refreshSaves()
    }

    func saveNow() {
        guard let state = engine?.state else { return }
        try? store.save(state)
        refreshSaves()
    }

    func exitMode() {
        saveNow()
        stopTimersAndWaterfall()
        wheelOpen = false
        activeQuizLane = nil
        activeBankQuestion = nil
        miniGameQuestion = nil
        showSettlement = false
        active = false
        statusMessage = "已保存并退出自走棋测试模式"
    }

    // MARK: - Sprite & Mini-Game Bridge

    func heroStudent(for hero: AutoChessHero, index: Int) -> MiniGameModel.Student {
        if let cached = studentSpriteCache[hero.id] {
            let currentWeapon = hero.equipped[.weapon] ?? "trainingSword"
            let currentArmor = hero.equipped[.armor]
            let expectedArmor = hero.appearance?.armor(worn: currentArmor) ?? currentArmor
            if cached.look.weapon == currentWeapon && cached.look.armor == expectedArmor {
                return cached
            }
        }
        let bodies = PixelHeroLook.presetBodies
        let look: PixelHeroLook
        let weapon = hero.equipped[.weapon] ?? "trainingSword"
        let armor = hero.equipped[.armor]
        if let a = hero.appearance {
            look = PixelHeroLook(
                body: a.body,
                armor: a.armor(worn: armor),
                weapon: weapon,
                hair: a.hair,
                hairColor: a.hairColor,
                face: a.face
            )
        } else {
            look = PixelHeroLook(
                body: bodies[((index % bodies.count) + bodies.count) % bodies.count],
                armor: armor,
                weapon: weapon
            )
        }
        let row = AutoChessEngine.formationRow(forClass: hero.classID)
        let style: MiniGameModel.Student.AttackStyle = row == .front ? .melee : (hero.classID == "ranger" || hero.classID == "windstalker" || hero.classID == "scout" ? .bow : .magic)
        let seat = (engine?.state.heroes.firstIndex(where: { $0.id == hero.id }) ?? index) + 1
        let built = MiniGameModel.Student(id: hero.id, name: hero.name, look: look, seat: seat, style: style)
        studentSpriteCache[hero.id] = built
        return built
    }

    func warmSprites() {
        guard let state = engine?.state else { return }
        let looks = state.heroes.enumerated().map { idx, hero in
            heroStudent(for: hero, index: idx).look
        }
        PixelHeroAtlas.prepare(battle: looks)
        var species = Set(state.heroes.flatMap { $0.minions.map(\.species) })
        if let battle = state.activeBattle {
            species.formUnion(battle.lanes.map(\.bossSpecies))
        }
        species.formUnion(["slime", "wolf", "caveTroll", "ruinDragon", "eclipseBehemoth"])
        MeadowMonsterFrames.retain(species)
        MeadowPixelFX.prewarm()
    }

    /// Pure in-memory `GameState` bridge so the 5 existing mini-games & Monster Brawl run directly inside Auto-Chess.
    func makeMiniGameBridgeState() -> GameState? {
        guard let state = engine?.state else { return nil }
        let teamCount = state.config.mode.teamCount
        let teamNames = ["红队", "蓝队", "黄队"]
        let teams: [GameTeam] = (0..<teamCount).map { idx in
            GameTeam(id: idx == 0 ? "party" : "team-\(idx + 1)", name: teamNames[idx % teamNames.count])
        }
        var units: [String: GameUnit] = [:]
        for hero in state.heroes {
            let teamID = state.config.mode.isTeamMode
                ? teams[min(teams.count - 1, max(0, hero.teamIndex))].id
                : "party"
            if var unit = try? GameFactory.player(
                id: hero.id,
                name: hero.name,
                classID: hero.classID,
                teamID: teamID,
                nodeID: 1,
                catalog: catalog
            ) {
                unit.appearance = hero.appearance
                unit.score = hero.personalScore
                unit.equipment = Equipment(
                    weapon: hero.equipped[.weapon] ?? unit.equipment.weapon,
                    armor: hero.equipped[.armor],
                    accessory: hero.equipped[.accessory]
                )
                units[hero.id] = unit
            }
        }
        let map = GameMap(nodes: [MapNode(id: 1, name: "自走棋营地", kind: .start)], roads: [])
        return GameState(units: units, teams: teams, map: map)
    }

    // MARK: - Picture-Book Quick Feeding

    func praise(studentID: String) {
        guard var eng = engine else { return }
        let events = eng.recordAnswer(studentID: studentID, kind: .bookPraise, catalog: catalog)
        engine = eng
        emitStarBurst(studentID: studentID, points: 1)
        announceEvents(events, fallback: "\(heroName(studentID)) +1 积分")
        saveNow()
    }

    func highlight(studentID: String) {
        guard var eng = engine else { return }
        let events = eng.recordAnswer(studentID: studentID, kind: .bookHighlight, catalog: catalog)
        engine = eng
        emitStarBurst(studentID: studentID, points: 2)
        announceEvents(events, fallback: "\(heroName(studentID)) +2 积分 · +1⚡")
        saveNow()
    }

    func classRead() {
        guard var eng = engine else { return }
        let events = eng.recordClassRead(catalog: catalog)
        engine = eng
        for hero in eng.state.heroes {
            emitStarBurst(studentID: hero.id, points: 1)
        }
        announceEvents(events, fallback: "全班齐读：全员 +1 积分 · 羁绊充能！")
        saveNow()
    }

    func ingestMiniGame(_ rewards: [AutoChessMiniGameReward], summary: String? = nil) {
        guard var eng = engine else { return }
        do {
            let events = try eng.ingestMiniGameRewards(rewards, catalog: catalog)
            engine = eng
            warmSprites()
            announceEvents(events, fallback: summary ?? "小游戏战果已汇入自走棋军团！")
            saveNow()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Pre-Battle Prep Waterfall & Battle Loop

    func enterBattle(stage: Int? = nil, kind: AutoChessBattleKind? = nil) {
        guard var eng = engine else { return }
        stopTimersAndWaterfall()
        battlePausedForBook = false
        showSettlement = false

        let queued = eng.consumePrepQueue()
        engine = eng
        warmSprites()

        let alreadyInBattle = eng.state.activeBattle.map { !$0.finished } ?? false
        if !queued.isEmpty {
            playPrepWaterfall(events: queued) { [weak self] in
                guard let self else { return }
                if alreadyInBattle {
                    self.resumeExistingBattle()
                } else {
                    self.startFreshBattle(stage: stage, kind: kind)
                }
            }
        } else if alreadyInBattle {
            resumeExistingBattle()
        } else {
            startFreshBattle(stage: stage, kind: kind)
        }
    }

    func skipPrepWaterfall() {
        guard prepWaterfallActive else { return }
        cancelPrepItems()
        prepWaterfallActive = false
        prepWaterfallEvents = []
        if let b = engine?.state.activeBattle, !b.finished {
            resumeExistingBattle()
        } else {
            startFreshBattle(stage: nil, kind: nil)
        }
    }

    private func playPrepWaterfall(events: [AutoChessPrepEvent], completion: @escaping () -> Void) {
        cancelPrepItems()
        prepWaterfallEvents = events
        prepWaterfallStep = 0
        prepWaterfallActive = true
        statusMessage = "战前整备瀑布流（共 \(events.count) 项成长触发）…"

        let step1 = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                self?.prepWaterfallStep = 1
            }
        }
        let step2 = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                self?.prepWaterfallStep = 2
            }
        }
        let done = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self.prepWaterfallActive = false
                self.prepWaterfallEvents = []
            }
            completion()
        }
        prepWorkItems = [step1, step2, done]
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: step1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: step2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.8, execute: done)
    }

    private func startFreshBattle(stage: Int?, kind: AutoChessBattleKind?) {
        guard var eng = engine else { return }
        let battle = eng.beginBattle(stage: stage, kind: kind, catalog: catalog)
        engine = eng
        activeQuizLane = nil
        activeBankQuestion = nil
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        warmSprites()
        saveNow()
        startBattleLoop()
        statusMessage = "第 \(battle.stage) 关开战！"
    }

    private func resumeExistingBattle() {
        guard let battle = engine?.state.activeBattle else { return }
        if let waitingLane = battle.lanes.first(where: \.shieldActive) {
            activeQuizLane = waitingLane.laneIndex
            statusMessage = "已返回第 \(battle.stage) 关战场（护盾等待验收破盾）"
        } else {
            startBattleLoop()
            statusMessage = "已无缝续接第 \(battle.stage) 关战场"
        }
    }

    func pauseBattleForBook() {
        battlePausedForBook = true
        battleTimer?.invalidate()
        battleTimer = nil
        saveNow()
    }

    func returnFromBook() {
        battlePausedForBook = false
        guard active, let battle = engine?.state.activeBattle, !battle.finished else { return }
        if let waiting = battle.lanes.first(where: \.shieldActive) {
            activeQuizLane = waiting.laneIndex
        } else {
            startBattleLoop()
        }
    }

    private func startBattleLoop() {
        battleTimer?.invalidate()
        lastStepTime = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepBattleTick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        battleTimer = t
    }

    private func stepBattleTick() {
        guard active, !battlePausedForBook, !prepWaterfallActive, !wheelOpen,
              var eng = engine, let battle = eng.state.activeBattle, !battle.finished else {
            return
        }
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let dt = min(0.5, max(0.05, nowUptime - lastStepTime))
        lastStepTime = nowUptime

        // If any lane is awaiting a shield quiz, slow down and focus quiz prompt.
        let result = eng.stepBattle(dt: dt * 2.4, catalog: catalog)
        engine = eng

        let now = Date()
        for lane in eng.state.activeBattle?.lanes ?? [] where !lane.completed {
            if !lane.shieldActive {
                monsterHitPulse[lane.laneIndex] = now
            }
        }
        // Pulse hero attack animations periodically
        for hero in eng.state.heroes {
            let last = heroActionPulse[hero.id]?.at
            if last == nil || now.timeIntervalSince(last!) > 0.9 {
                heroActionPulse[hero.id] = (.attack, now)
            }
        }

        if let quizLane = result.waitingForQuizLanes.first, activeQuizLane == nil {
            activeQuizLane = quizLane
            quizSelectedCorrect.removeAll()
            quizSelectedWrong.removeAll()
            quizShowAnswer = false
            statusMessage = "Boss 触发锁血护盾！请出核心验收题破盾！"
            saveNow()
        }

        if result.battleFinished {
            battleTimer?.invalidate()
            battleTimer = nil
            onBattleCompleted()
        }
    }

    private func onBattleCompleted() {
        guard let eng = engine, let battle = eng.state.activeBattle else { return }
        let now = Date()
        for hero in eng.state.heroes {
            heroActionPulse[hero.id] = (.victory, now)
        }
        spawnStageFX(clipID: "collectLegendary", anchor: CGPoint(x: 640, y: 360), scale: 2.3)
        saveNow()
        if battle.stage >= eng.state.config.totalStages {
            statusMessage = "终极决战大捷！准备颁发冠亚季与全场 MVP！"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.showSettlement = true
            }
        } else {
            statusMessage = "第 \(battle.stage) 关捷报！可继续讲绘本或开启下一关"
        }
    }

    // MARK: - Shield Quiz Resolution

    func drawBankQuestionForQuiz() {
        let bank = QuizLibrary.shared.activeQuestions
        guard !bank.isEmpty else {
            statusMessage = "当前题库课程暂无题目，可直接口头判题（选择答对学生）"
            return
        }
        let picked = bank[Int.random(in: 0..<bank.count)]
        activeBankQuestion = picked
        quizStars = picked.level
        quizShowAnswer = false
    }

    func clearBankQuestion() {
        activeBankQuestion = nil
        quizShowAnswer = false
    }

    func toggleQuizStudent(_ studentID: String, correct: Bool) {
        if correct {
            if quizSelectedCorrect.contains(studentID) {
                quizSelectedCorrect.remove(studentID)
            } else {
                quizSelectedCorrect.insert(studentID)
                quizSelectedWrong.remove(studentID)
            }
        } else {
            if quizSelectedWrong.contains(studentID) {
                quizSelectedWrong.remove(studentID)
            } else {
                quizSelectedWrong.insert(studentID)
                quizSelectedCorrect.remove(studentID)
            }
        }
    }

    func submitShieldQuiz(
        laneIndex: Int,
        correctIDs: [String],
        wrongIDs: [String],
        stars: Int
    ) {
        guard var eng = engine else { return }
        var pairs: [(studentID: String, correct: Bool)] = []
        pairs.append(contentsOf: correctIDs.map { ($0, true) })
        pairs.append(contentsOf: wrongIDs.map { ($0, false) })
        guard !pairs.isEmpty else {
            statusMessage = "请至少选择 1 名作答学生"
            return
        }

        do {
            let outcome = try eng.resolveShieldQuiz(
                laneIndex: laneIndex,
                answers: pairs,
                stars: stars,
                catalog: catalog
            )
            engine = eng
            let now = Date()

            if outcome.shieldBroken {
                for id in correctIDs {
                    heroActionPulse[id] = (.victory, now)
                }
                monsterHitPulse[laneIndex] = now
                spawnStageFX(clipID: "skybreaker_lance", anchor: CGPoint(x: 920, y: 390), scale: 2.4)
                spawnStageFX(clipID: "holy_sunburst_39", anchor: CGPoint(x: 900, y: 360), scale: 2.2)
                if !outcome.revivedStudentIDs.isEmpty {
                    spawnStageFX(clipID: "holy_blessing_17", anchor: CGPoint(x: 340, y: 400), scale: 2.2)
                }
                let reviveText = outcome.revivedStudentIDs.isEmpty ? "" : " · 雪耻复活×200%暴击！"
                statusMessage = "破盾成功！引爆 \(outcome.batteriesConsumed)⚡ 造成 \(outcome.totalBurstDamage) 点真伤\(reviveText)"
                activeQuizLane = eng.state.activeBattle?.lanes.first(where: \.shieldActive)?.laneIndex
                activeBankQuestion = nil
                quizShowAnswer = false
                quizSelectedCorrect.removeAll()
                quizSelectedWrong.removeAll()
                if eng.state.activeBattle?.finished == true {
                    battleTimer?.invalidate()
                    battleTimer = nil
                    onBattleCompleted()
                } else {
                    startBattleLoop()
                }
            } else {
                monsterCastPulse[laneIndex] = now
                for id in outcome.stunnedStudentIDs {
                    heroActionPulse[id] = (.hurt, now)
                }
                spawnStageFX(clipID: "shadow_dark_explosion", anchor: CGPoint(x: 420, y: 390), scale: 2.2, direction: -1)
                statusMessage = "护盾反弹冲击波！Boss 回血并震倒前排，下题答对即可蓄怒满血复活！"
                quizShowAnswer = true
                quizSelectedCorrect.removeAll()
                quizSelectedWrong.removeAll()
            }
            saveNow()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Standalone Mini-Game Quiz Helper (when campaign == nil)

    func drawMiniGameQuestion() {
        let bank = QuizLibrary.shared.activeQuestions
        guard !bank.isEmpty else {
            statusMessage = "当前题库课程为空，请在顶部「题库」选课"
            return
        }
        miniGameQuestion = bank[Int.random(in: 0..<bank.count)]
        miniGameShowAnswer = false
        miniGamePickedCorrect.removeAll()
        miniGamePickedWrong.removeAll()
    }

    // MARK: - Intermission 4-Tier Automatic Prize Wheel

    func openWheel(preselected: [String]? = nil) {
        guard let state = engine?.state else { return }
        let ids = preselected?.filter { id in state.heroes.contains(where: { $0.id == id }) } ?? []
        wheelQueue = ids.isEmpty ? state.heroes.prefix(1).map(\.id) : ids
        wheelCursor = 0
        wheelLastResult = nil
        wheelSpinning = false
        rebuildWheelPool()
        wheelOpen = true
    }

    func toggleWheelStudent(_ studentID: String) {
        if let idx = wheelQueue.firstIndex(of: studentID) {
            wheelQueue.remove(at: idx)
        } else {
            wheelQueue.append(studentID)
        }
        wheelCursor = min(wheelCursor, max(0, wheelQueue.count - 1))
        wheelLastResult = nil
        rebuildWheelPool()
    }

    func setWheelTier(_ tier: AutoChessWheelTier) {
        guard !wheelSpinning else { return }
        wheelTier = tier
        wheelLastResult = nil
        rebuildWheelPool()
    }

    func rebuildWheelPool() {
        guard var eng = engine else { return }
        let studentID = currentWheelStudentID ?? eng.state.heroes.first?.id ?? ""
        wheelPoolEntries = eng.wheelPool(for: wheelTier, studentID: studentID, catalog: catalog)
        engine = eng
    }

    var currentWheelStudentID: String? {
        guard wheelQueue.indices.contains(wheelCursor) else { return wheelQueue.first }
        return wheelQueue[wheelCursor]
    }

    func startWheelSpin() {
        guard !wheelSpinning, let studentID = currentWheelStudentID, !wheelPoolEntries.isEmpty else { return }
        wheelLastResult = nil
        wheelSpinning = true

        let totalWeight = max(1, wheelPoolEntries.reduce(0) { $0 + max(0, $1.weight) })
        wheelSeedState &+= 0x9E37_79B9_7F4A_7C15
        var z = wheelSeedState
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        var roll = Int(z % UInt64(totalWeight))
        var slot = wheelPoolEntries.count - 1
        for (i, entry) in wheelPoolEntries.enumerated() {
            if roll < entry.weight { slot = i; break }
            roll -= entry.weight
        }

        wheelTargetSlot = slot
        wheelSpinToken += 1
        let chosen = wheelPoolEntries[slot]
        let tokenSnapshot = wheelSpinToken

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.25) { [weak self] in
            guard let self, self.wheelSpinToken == tokenSnapshot, var eng = self.engine else { return }
            do {
                let events = try eng.applyWheelReward(chosen.kind, to: studentID, catalog: self.catalog)
                self.engine = eng
                self.warmSprites()
                self.saveNow()
                let res = AutoChessWheelResult(
                    studentID: studentID,
                    tier: self.wheelTier,
                    title: chosen.title,
                    reward: chosen.kind,
                    prepEvents: events
                )
                self.wheelLastResult = res
                self.wheelSpinning = false
                self.statusMessage = "\(self.heroName(studentID)) 抽中「\(chosen.title)」，已自动入阵生效！"
                self.showToast("\(self.heroName(studentID))：\(chosen.title)", tint: .orange)
            } catch {
                self.wheelSpinning = false
                self.statusMessage = error.localizedDescription
            }
        }
    }

    func nextWheelStudent() {
        guard !wheelSpinning else { return }
        if wheelCursor + 1 < wheelQueue.count {
            wheelCursor += 1
            wheelLastResult = nil
            rebuildWheelPool()
        } else {
            wheelOpen = false
        }
    }

    func closeWheel() {
        guard !wheelSpinning else { return }
        wheelOpen = false
    }

    // MARK: - Helpers

    func heroName(_ id: String) -> String {
        engine?.state.heroes.first(where: { $0.id == id })?.name ?? id
    }

    private func emitStarBurst(studentID: String, points: Int) {
        let burst = AutoChessStarBurst(studentID: studentID, points: points)
        recentStarBursts.append(burst)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) { [weak self] in
            self?.recentStarBursts.removeAll { $0.id == burst.id }
        }
    }

    private func announceEvents(_ events: [AutoChessPrepEvent], fallback: String) {
        if let highlight = events.first(where: { $0.kind == .heroStarUp || $0.kind == .minionMerged || $0.kind == .synergyUpgraded || $0.kind == .personalGoalCrown }) {
            showToast(highlight.summary, tint: .orange)
            statusMessage = highlight.summary
        } else {
            showToast(fallback, tint: GameTheme.primary)
            statusMessage = fallback
        }
    }

    func showToast(_ text: String, tint: Color = .orange) {
        let toast = AutoChessToast(text: text, tint: tint)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            recentToast = toast
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
            if self?.recentToast?.id == toast.id {
                withAnimation(.easeOut(duration: 0.25)) {
                    self?.recentToast = nil
                }
            }
        }
    }

    private func spawnStageFX(clipID: String, anchor: CGPoint, scale: CGFloat, direction: CGFloat = 1) {
        let fx = AutoChessStageFX(clipID: clipID, anchor: anchor, pixelScale: scale, direction: direction)
        activeFX.append(fx)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) { [weak self] in
            self?.activeFX.removeAll { $0.id == fx.id }
        }
    }

    private func cancelPrepItems() {
        prepWorkItems.forEach { $0.cancel() }
        prepWorkItems.removeAll()
    }

    private func stopTimersAndWaterfall() {
        battleTimer?.invalidate()
        battleTimer = nil
        cancelPrepItems()
        prepWaterfallActive = false
        prepWaterfallEvents = []
    }
}
