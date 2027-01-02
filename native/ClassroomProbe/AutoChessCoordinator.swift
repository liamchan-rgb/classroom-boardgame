import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport
import MeadowBattleSupport

/// Transient teacher-only quick-control popover anchored above a clicked map hero or landmark.
enum AutoChessMapControlPopover: Equatable {
    case hero(studentID: String, teamIndex: Int)
    case teamNode(teamIndex: Int, nodeID: Int)
    case landmark(nodeID: Int)
}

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
    let ownerUnitID: String?
    let target: CGPoint?

    init(
        id: UUID = UUID(),
        clipID: String,
        playedAt: Date = Date(),
        anchor: CGPoint,
        pixelScale: CGFloat = 2.0,
        direction: CGFloat = 1,
        ownerUnitID: String? = nil,
        target: CGPoint? = nil
    ) {
        self.id = id
        self.clipID = clipID
        self.playedAt = playedAt
        self.anchor = anchor
        self.pixelScale = pixelScale
        self.direction = direction
        self.ownerUnitID = ownerUnitID
        self.target = target
    }
}

/// Target slot key used to anchor loot showcase & flight animations to exact roster cards and slots.
enum AutoChessSlotAnchorKey: Hashable {
    case heroCard(String)
    case equipment(String, ItemSlot)
    case minion(String, Int)
}

/// Animated loot showcase item: pops in, rotates 3D in spotlight, then arcs directly into the hero's exact slot.
struct AutoChessLootFlyItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case equipment(itemID: String, slot: ItemSlot, name: String, forgeLevel: Int, rarityRank: Int)
        case minion(species: String, star: Int, slotIndex: Int, name: String, isMerge: Bool)
        case compactBadge(symbol: String, label: String, tintHex: UInt32)
    }

    let id: UUID
    let studentID: String
    let heroName: String
    let teamIndex: Int
    let kind: Kind
    let createdAt: Date
    let delay: TimeInterval
    let originPoint: CGPoint?

    var anchorKey: AutoChessSlotAnchorKey {
        switch kind {
        case .equipment(_, let slot, _, _, _): return .equipment(studentID, slot)
        case .minion(_, _, let slotIndex, _, _): return .minion(studentID, slotIndex)
        case .compactBadge: return .heroCard(studentID)
        }
    }

    var isShowcase: Bool {
        if case .compactBadge = kind { return false }
        return true
    }

    var duration: TimeInterval {
        isShowcase ? 4.35 : 1.35
    }

    init(
        id: UUID = UUID(),
        studentID: String,
        heroName: String,
        teamIndex: Int,
        kind: Kind,
        createdAt: Date = Date(),
        delay: TimeInterval = 0,
        originPoint: CGPoint? = nil
    ) {
        self.id = id
        self.studentID = studentID
        self.heroName = heroName
        self.teamIndex = teamIndex
        self.kind = kind
        self.createdAt = createdAt
        self.delay = delay
        self.originPoint = originPoint
    }
}

/// 4-beat visual map turn choreography: tumbling die -> discrete parabolic tile hops -> optional fork choice -> landing reveal.
struct AutoChessMapTurnSequence: Equatable {
    enum Phase: Equatable {
        case rollingDice(startedAt: Date)
        case hopping(startedAt: Date)
        case awaitingFork(startedAt: Date)
        case landingReveal(startedAt: Date)
    }

    static let diceTumbleDuration: TimeInterval = 1.25
    static let hopDuration: TimeInterval = 1.18
    static let landingRevealDuration: TimeInterval = 3.40

    let id: UUID
    let teamIndex: Int
    let face: AutoChessDiceFace
    let totalSteps: Int
    let pathNodeIDs: [Int]
    let landedNodeID: Int
    let landedNodeKind: AutoChessMapNodeKind
    let landedNodeTitle: String
    let precisionDoubled: Bool
    let rewardBadges: [AutoChessMapRewardBadge]
    let milestoneClaimed: Bool
    let awaitingForkNodeIDs: [Int]
    let remainingStepsAtFork: Int
    let triggeredSkill: AutoChessPendingMapSkill?
    let battleTriggered: Bool
    let rollsInCycle: Int
    let rollsToTriggerBattle: Int
    var phase: Phase

    var totalHops: Int { max(0, pathNodeIDs.count - 1) }

    func hopProgress(at now: Date) -> (hopIndex: Int, hopLocalT: Double, remainingSteps: Int) {
        let hops = totalHops
        guard hops > 0, case .hopping(let start) = phase else {
            return (0, 0, remainingStepsAtFork > 0 ? remainingStepsAtFork : 0)
        }
        let elapsed = max(0, now.timeIntervalSince(start))
        let totalDur = Double(hops) * Self.hopDuration
        if elapsed >= totalDur {
            return (hops - 1, 1.0, remainingStepsAtFork)
        }
        let exact = elapsed / Self.hopDuration
        let idx = min(hops - 1, max(0, Int(floor(exact))))
        let localT = min(1.0, max(0.0, exact - Double(idx)))
        let rem = max(0, totalSteps - idx)
        return (idx, localT, rem)
    }

    func visibleNodeID(at now: Date) -> Int {
        switch phase {
        case .rollingDice:
            return pathNodeIDs.first ?? landedNodeID
        case .hopping:
            let prog = hopProgress(at: now)
            let clamped = min(max(0, pathNodeIDs.count - 1), prog.hopIndex + (prog.hopLocalT >= 0.84 ? 1 : 0))
            return pathNodeIDs.indices.contains(clamped) ? pathNodeIDs[clamped] : landedNodeID
        case .awaitingFork:
            return pathNodeIDs.last ?? landedNodeID
        case .landingReveal:
            return landedNodeID
        }
    }
}

/// Shared progress-bar snapshot for Boss shield-break, defeat revival, and post-battle bonus quizzes.
struct AutoChessQuizProgressSnapshot: Equatable {
    let title: String
    let currentScore: Int
    let targetScore: Int
    let isRevive: Bool
    let isShield: Bool
    let rewardHint: String

    var fraction: CGFloat {
        CGFloat(min(1.0, max(0.0, Double(currentScore) / Double(max(1, targetScore)))))
    }
}

/// Post-battle settlement card shown on BOTH TV and teacher preview until teacher confirms.
struct AutoChessBattleSummary: Equatable {
    let stage: Int
    let totalStages: Int
    let kind: AutoChessBattleKind
    let clearGrade: String
    let timeRemaining: Int
    let timeLimit: Int
    let timedOut: Bool
    let defeated: Bool
    let winningTeamIndex: Int?
    let timeBonusPoints: [Int: Int]
    let interTeamEvents: [String]
    let isFinalStage: Bool
    let heroStats: [String: AutoChessHeroBattleStats]
    let postBattleChallenge: AutoChessPostBattleChallenge?

    init(
        stage: Int,
        totalStages: Int,
        kind: AutoChessBattleKind,
        clearGrade: String,
        timeRemaining: Int,
        timeLimit: Int,
        timedOut: Bool,
        winningTeamIndex: Int?,
        timeBonusPoints: [Int: Int],
        interTeamEvents: [String],
        isFinalStage: Bool,
        heroStats: [String: AutoChessHeroBattleStats] = [:],
        defeated: Bool = false,
        postBattleChallenge: AutoChessPostBattleChallenge? = nil
    ) {
        self.stage = stage
        self.totalStages = totalStages
        self.kind = kind
        self.clearGrade = clearGrade
        self.timeRemaining = timeRemaining
        self.timeLimit = timeLimit
        self.timedOut = timedOut
        self.defeated = defeated
        self.winningTeamIndex = winningTeamIndex
        self.timeBonusPoints = timeBonusPoints
        self.interTeamEvents = interTeamEvents
        self.isFinalStage = isFinalStage
        self.heroStats = heroStats
        self.postBattleChallenge = postBattleChallenge
    }
}

/// Purpose driving the unified native right-hand `QuizDock` inside Auto-Chess mode.
enum AutoChessQuizContext: Equatable {
    case bossShield(laneIndex: Int)
    case miniGame(kind: MiniGameModel.Kind)
    case classroomBonus(singleStudentID: String?, flashcardsOnly: Bool)
    case mapSkill(teamIndex: Int, skill: AutoChessDiceSkillKind)
    case postBattle(mode: AutoChessPostBattleQuizMode)

    var title: String {
        switch self {
        case .bossShield: return "破盾验收题"
        case .miniGame(let kind): return "\(kind.title) · 本轮出题"
        case .classroomBonus(_, let flash): return flash ? "全班闪卡练习" : "课堂加星题"
        case .mapSkill(_, let skill): return "\(skill.title) · 技能答题"
        case .postBattle(let mode): return mode == .revive ? "答题复活挑战" : "战后加奖挑战"
        }
    }
}

/// Independent presentation coordinator for the Auto-Chess test mode (v2).
/// Owns `AutoChessEngine`, `AutoChessSaveStore`, and `AutoChessBattleChoreographer`.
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
    @Published var activeLootFlies: [AutoChessLootFlyItem] = []
    @Published var recentSlotLandings: [AutoChessSlotAnchorKey: Date] = [:]

    // V2 World Map auto-march & Branching Expedition Dice state
    @Published var marchActive = false
    @Published var marchFromStage = 0
    @Published var marchToStage = 1
    @Published var marchStartedAt = Date()
    @Published var mapDiceDisplayFace: AutoChessDiceFace?
    @Published var mapDiceTeamIndex: Int = 0
    @Published var mapDiceRollAt: Date?
    @Published var mapWalkTeamIndex: Int?
    @Published var mapWalkNodePath: [Int] = []
    @Published var mapWalkStartedAt = Date()
    @Published var mapTurnSequence: AutoChessMapTurnSequence? = nil
    private var mapSeqWork: [DispatchWorkItem] = []
    /// Transient 3D camera state (pan offset in world XY, continuous zoom distance & overview toggle; never persisted).
    @Published var mapCameraPanOffset: SIMD2<Float> = .zero
    @Published var mapCameraDistance: Float = AutoChessVoxelCamera.defaultCloseDistance
    @Published var mapCameraOverview: Bool = false
    /// Transient teacher selection & direct map control popover (bidirectionally synced with grant bar).
    @Published var selectedMapHeroID: String? = nil
    @Published var selectedMapTeamIndex: Int? = nil
    @Published var activeMapPopover: AutoChessMapControlPopover? = nil
    var lastRenderedMapCamera = AutoChessVoxelCamera()
    /// Host callback to pop the right-side `QuizDock` picker when a dice skill / waystone triggers.
    var onOpenMapSkillQuizDock: ((Int, AutoChessDiceSkillKind) -> Void)?

    // V2 Ground 4-second prep waterfall state
    @Published var prepWaterfallActive = false
    @Published var prepWaterfallEvents: [AutoChessPrepEvent] = []
    @Published var prepWaterfallStep = 0

    // Live battle state
    @Published var battlePausedForBook = false
    @Published var showSettlement = false
    @Published var battleSpeed: Double = 1.0
    @Published var pendingBattleSummary: AutoChessBattleSummary? = nil

    // Unified QuizDock state (Boss shield lock, Mini-games & Top-bar classroom quiz/flashcards)
    @Published var quizContext: AutoChessQuizContext? = nil
    @Published var activeQuizLane: Int?
    @Published var activeBankQuestion: QuizQuestion?
    @Published var quizOralMode = false
    @Published var quizStartedAt = Date()
    @Published var quizQuestionDuration: Int = 10
    @Published var quizTimerEnabled = false
    @Published var quizTimerStartedAt: Date? = nil
    @Published var quizIsManualPick = false
    @Published var quizShowAnswer = false
    @Published var quizStars: Int = 2
    @Published var quizSelectedCorrect: Set<String> = []
    @Published var quizSelectedWrong: Set<String> = []
    @Published var quizChoices: [String: Int] = [:] // studentID -> option index (0..N-1) or -1 for 不会
    @Published var quizFocusedStudents: Set<String> = []
    @Published var quizFilterTab: Int = 0 // 0 全部, 1 ★, 2 ★★, 3 ★★★, 4 未考察, 5 有错, 6 闪卡
    @Published var quizPickerOpen = false
    @Published var quizRevealing = false
    @Published private(set) var quizAskCounts: [String: Int] = [:]
    @Published private(set) var quizMistakenPrompts: Set<String> = []
    @Published private(set) var canUndo = false
    @Published private(set) var quizLastMarkedOrder: [String] = []
    @Published var quizBulkSelected: Set<String> = []
    private var quizFocusedOrder: [String] = []
    private var askedQuizPrompts: Set<String> = []
    private var undoStack: [AutoChessState] = []
    private var revealWork: DispatchWorkItem?
    private var pendingRevealFinish: (() -> Void)?
    /// Host callback to dismiss the trailing native `QuizDock` when a session finishes or exits.
    var onCloseHostQuizDock: (() -> Void)?
    /// Host callback to pop the trailing native `QuizDock` directly into PICKER mode when a Boss locks its shield
    /// (TV stays completely clear until the teacher clicks a question).
    var onOpenShieldQuizDock: ((Int) -> Void)?
    private var autoOpenedShieldSignature: String?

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
    @Published var wheelFlyingRewardAt: Date?

    let choreographer = AutoChessBattleChoreographer()
    let worldMapController = AutoChessWorldMapController()
    let combatStageController = AutoChessCombatStageController()
    let store: AutoChessSaveStore
    let catalog: GameCatalog = (try? GameCatalog.initial()) ?? (try! GameCatalog.initial())

    private var battleTimer: Timer?
    private var choreographerTimer: Timer?
    private var prepWorkItems: [DispatchWorkItem] = []
    private var marchWork: DispatchWorkItem?
    private var autoBattleWork: DispatchWorkItem?
    private var pendingBattleStage: Int?
    private var pendingBattleKind: AutoChessBattleKind?
    private var lastStepTime = ProcessInfo.processInfo.systemUptime
    private var studentSpriteCache: [String: MiniGameModel.Student] = [:]
    private var wheelSeedState: UInt64 = 0xA170_C4E5_2026_1210

    init(storeDirectory: URL? = nil) {
        self.store = storeDirectory.map { AutoChessSaveStore(directory: $0) } ?? AutoChessSaveStore()
        refreshSaves()
    }

    func replaceEngineForAudit(_ eng: AutoChessEngine) {
        engine = eng
    }

    // MARK: - Persistence & Lifecycle

    func refreshSaves() {
        savedSummaries = (try? store.list()) ?? []
    }

    func startNew(config: AutoChessConfig, students: [AutoChessStudentSetup]) throws {
        stopTimersAndTransitions()
        choreographer.reset()
        let created = try AutoChessEngine.newCampaign(config: config, students: students, catalog: catalog)
        engine = created
        quizQuestionDuration = created.state.config.resolvedQuizQuestionSeconds
        active = true
        showSettlement = false
        pendingBattleSummary = nil
        wheelOpen = false
        activeLootFlies.removeAll()
        recentSlotLandings.removeAll()
        clearQuizFields(closeHostDock: true)
        activeQuizLane = nil
        undoStack.removeAll()
        canUndo = false
        quizAskCounts.removeAll()
        quizMistakenPrompts.removeAll()
        askedQuizPrompts.removeAll()
        battlePausedForBook = false
        studentSpriteCache.removeAll()
        warmSprites()
        saveNow()
        statusMessage = "自走棋大闯关已开启（\(created.state.heroes.count) 人 · 目标 \(created.state.config.targetScore) 分）"
    }

    func resume(id: UUID) throws {
        stopTimersAndTransitions()
        choreographer.reset()
        let loaded = try store.load(id: id)
        var restored = AutoChessEngine(state: loaded)
        restored.ensureMapBoard()
        engine = restored
        quizQuestionDuration = restored.state.config.resolvedQuizQuestionSeconds
        active = true
        showSettlement = false
        pendingBattleSummary = nil
        wheelOpen = false
        activeLootFlies.removeAll()
        recentSlotLandings.removeAll()
        clearQuizFields(closeHostDock: true)
        undoStack.removeAll()
        canUndo = false
        battlePausedForBook = false
        studentSpriteCache.removeAll()
        warmSprites()
        if let battle = loaded.activeBattle, !battle.finished {
            choreographer.syncBattleSetup(engine: restored, catalog: catalog)
            if let qLane = battle.lanes.first(where: \.shieldActive)?.laneIndex {
                openShieldQuiz(forLane: qLane)
                startChoreographerLoop()
            } else {
                activeQuizLane = nil
                startBattleLoops()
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
        stopTimersAndTransitions()
        choreographer.reset()
        wheelOpen = false
        clearQuizFields(closeHostDock: true)
        activeQuizLane = nil
        miniGameQuestion = nil
        undoStack.removeAll()
        canUndo = false
        showSettlement = false
        active = false
        pendingBattleSummary = nil
        mapCameraPanOffset = .zero
        mapCameraDistance = AutoChessVoxelCamera.defaultCloseDistance
        mapCameraOverview = false
        selectedMapHeroID = nil
        selectedMapTeamIndex = nil
        activeMapPopover = nil
        worldMapController.reset()
        combatStageController.reset()
        statusMessage = "已保存并退出自走棋测试模式"
    }

    // MARK: - Sprite & Mini-Game Bridge

    private static func defaultDisplayWeapon(forClass classID: String) -> String {
        if AutoChessEngine.isMelee(classID: classID) { return "trainingSword" }
        switch classID {
        case "ranger", "windstalker", "scout": return "huntingBow"
        default: return "woodenStaff"
        }
    }

    func heroStudent(for hero: AutoChessHero, index: Int) -> MiniGameModel.Student {
        let defaultWeapon = Self.defaultDisplayWeapon(forClass: hero.classID)
        if let cached = studentSpriteCache[hero.id] {
            let currentWeapon = hero.equipped[.weapon] ?? defaultWeapon
            let currentArmor = hero.equipped[.armor]
            let expectedArmor = hero.appearance?.armor(worn: currentArmor) ?? currentArmor
            if cached.look.weapon == currentWeapon && cached.look.armor == expectedArmor {
                return cached
            }
        }
        let bodies = PixelHeroLook.presetBodies
        let look: PixelHeroLook
        let weapon = hero.equipped[.weapon] ?? defaultWeapon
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
        let isMelee = AutoChessEngine.isMelee(classID: hero.classID)
        let style: MiniGameModel.Student.AttackStyle = isMelee ? .melee : (hero.classID == "ranger" || hero.classID == "windstalker" || hero.classID == "scout" ? .bow : .magic)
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
        species.formUnion([
            "slime", "hopShroom", "acornBandit", "wolf", "goblinArcher", "brambleSprite",
            "stingWasp", "emberLizard", "goblinShaman", "shadowOwl", "stoneGuardian", "runeKnight",
            "caveTroll", "ruinDragon", "frostPhoenix", "eclipseBehemoth", "thornTreant", "mushroomKing"
        ])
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

    // MARK: - Undo Stack & Unified Manual Reward Grants (1–6 / G / M / Drag-and-Drop)

    private func pushUndoSnapshot() {
        guard let snapshot = engine?.state else { return }
        undoStack.append(snapshot)
        if undoStack.count > 20 { undoStack.removeFirst(undoStack.count - 20) }
        canUndo = true
    }

    func undoLastAction() {
        guard let previous = undoStack.popLast() else { return }
        canUndo = !undoStack.isEmpty
        cancelMapSequence()
        let restored = AutoChessEngine(state: previous)
        engine = restored
        if previous.activeBattle?.finished != true {
            pendingBattleSummary = nil
        }
        choreographer.syncBattleSetup(engine: restored, catalog: catalog)
        saveNow()
        statusMessage = "已撤销上一步自走棋奖励/操作"
        showToast("↩ 已撤销上一步", tint: .secondary)
    }

    /// Executes a GM mutation atomically with undo snapshot, sprite refresh, and disk save.
    @discardableResult
    func applyGM(_ summary: String, _ mutation: (inout AutoChessEngine) throws -> Void) -> String? {
        guard var eng = engine else { return "当前没有进行中的自走棋战局。" }
        pushUndoSnapshot()
        do {
            try mutation(&eng)
            engine = eng
            warmSprites()
            if eng.state.activeBattle != nil {
                choreographer.syncBattleSetup(engine: eng, catalog: catalog)
            }
            statusMessage = "GM：\(summary)"
            showToast("🛠️ \(summary)", tint: .purple)
            saveNow()
            return nil
        } catch {
            // Roll back snapshot on validation error
            if !undoStack.isEmpty { undoStack.removeLast() }
            canUndo = !undoStack.isEmpty
            return error.localizedDescription
        }
    }

    private func heroProgressHint(for studentID: String, in eng: AutoChessEngine) -> String {
        guard let hero = eng.state.heroes.first(where: { $0.id == studentID }) else { return "" }
        let thresholds = eng.starThresholds
        let starPart: String
        if hero.star < 5 {
            let need = max(0, thresholds[hero.star] - hero.xp)
            starPart = "\(hero.star)★·升\(hero.star + 1)★差\(need)"
        } else {
            let nextRes = (hero.resonance + 1) * eng.resonanceStep
            let overflow = max(0, hero.xp - thresholds[4])
            let need = max(0, nextRes - overflow)
            starPart = "5★+\(hero.resonance)共鸣·下阶差\(need)"
        }
        let eggCur = Int(hero.eggProgress.rounded(.down))
        return "\(starPart) · 孵蛋 \(eggCur)/\(eng.eggInterval)"
    }

    func grantManual(studentIDs: [String], score: Int, batteries: Int) {
        let clampedScore = min(50, max(0, score))
        let clampedBatteries = min(3, max(0, batteries))
        guard (clampedScore > 0 || clampedBatteries > 0), var eng = engine else { return }
        let validIDs = studentIDs.filter { id in eng.state.heroes.contains(where: { $0.id == id }) }
        guard !validIDs.isEmpty else {
            statusMessage = "请先勾选发放对象（按 1–7 或点选人数按钮）"
            return
        }
        pushUndoSnapshot()
        var allEvents: [AutoChessPrepEvent] = []
        var beforeBatteries: [String: Int] = [:]
        for id in validIDs {
            beforeBatteries[id] = eng.state.heroes.first(where: { $0.id == id })?.batteries ?? 0
            if clampedScore > 0 {
                for _ in 0..<clampedScore {
                    allEvents.append(contentsOf: eng.recordAnswer(studentID: id, kind: .bookPraise, catalog: catalog))
                }
            }
            if clampedBatteries > 0 {
                eng.gmSetHeroResources(studentID: id, batteries: (beforeBatteries[id] ?? 0) + clampedBatteries)
            }
            emitStarBurst(studentID: id, points: max(1, clampedScore))
        }
        engine = eng
        warmSprites()
        var badges: [(studentID: String, symbol: String, label: String, tintHex: UInt32)] = []
        if clampedScore > 0 {
            for id in validIDs { badges.append((id, "star.fill", "+\(clampedScore)", 0xFFD95A)) }
        }
        if clampedBatteries > 0 {
            for id in validIDs { badges.append((id, "bolt.fill", "+\(clampedBatteries)", 0x62E6FF)) }
        }
        emitLootFeedback(from: allEvents, compactBadges: badges)
        let names = validIDs.count == eng.state.heroes.count ? "全员" : validIDs.map(heroName).joined(separator: "、")
        statusMessage = "\(names) \(clampedScore > 0 ? "+\(clampedScore)分" : "")\(clampedBatteries > 0 ? " +\(clampedBatteries)⚡" : "")"
        saveNow()
    }

    // MARK: - Picture-Book Quick Feeding

    func praise(studentID: String) {
        guard var eng = engine else { return }
        pushUndoSnapshot()
        let events = eng.recordAnswer(studentID: studentID, kind: .bookPraise, catalog: catalog)
        engine = eng
        emitStarBurst(studentID: studentID, points: 1)
        emitLootFeedback(from: events, compactBadges: [(studentID, "star.fill", "+1", 0xFFD95A)])
        statusMessage = "\(heroName(studentID)) +1分"
        saveNow()
    }

    func highlight(studentID: String) {
        guard var eng = engine else { return }
        pushUndoSnapshot()
        let events = eng.recordAnswer(studentID: studentID, kind: .bookHighlight, catalog: catalog)
        engine = eng
        emitStarBurst(studentID: studentID, points: 2)
        emitLootFeedback(from: events, compactBadges: [(studentID, "bolt.fill", "+2分 +1⚡", 0x62E6FF)])
        statusMessage = "\(heroName(studentID)) +2分 +1⚡"
        saveNow()
    }

    func classRead() {
        guard var eng = engine else { return }
        pushUndoSnapshot()
        let events = eng.recordClassRead(catalog: catalog)
        engine = eng
        var badges: [(studentID: String, symbol: String, label: String, tintHex: UInt32)] = []
        for hero in eng.state.heroes {
            emitStarBurst(studentID: hero.id, points: 1)
            badges.append((hero.id, "star.fill", "+1", 0xFFD95A))
        }
        emitLootFeedback(from: events, compactBadges: badges)
        statusMessage = "全班齐读 +1"
        saveNow()
    }

    func ingestMiniGame(_ rewards: [AutoChessMiniGameReward], summary: String? = nil) {
        guard var eng = engine else { return }
        do {
            pushUndoSnapshot()
            let events = try eng.ingestMiniGameRewards(rewards, catalog: catalog)
            engine = eng
            warmSprites()
            emitLootFeedback(from: events)
            statusMessage = summary ?? "小游戏奖励已入栏"
            saveNow()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Random Expedition Map Dice, Team Action Points, Fork Choice & Combined Roll Auto-Battle

    var isMapWalking: Bool {
        if let seq = mapTurnSequence {
            switch seq.phase {
            case .rollingDice, .hopping: return true
            case .awaitingFork, .landingReveal: return false
            }
        }
        let hops = max(0, mapWalkNodePath.count - 1)
        guard hops > 0 else { return false }
        let duration = Double(hops) * AutoChessMapTurnSequence.hopDuration
        return Date().timeIntervalSince(mapWalkStartedAt) < duration
    }

    func cancelMapSequence() {
        mapSeqWork.forEach { $0.cancel() }
        mapSeqWork.removeAll()
        mapTurnSequence = nil
    }

    private func scheduleMapSeq(_ delay: TimeInterval, _ action: @escaping () -> Void) {
        let work = DispatchWorkItem { [weak self] in
            guard self != nil else { return }
            action()
        }
        mapSeqWork.append(work)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, delay), execute: work)
    }

    func grantTeamActionPoints(teamIndex: Int, amount: Int = 1) {
        guard var eng = engine else { return }
        pushUndoSnapshot()
        let updated = eng.grantActionPoints(toTeam: teamIndex, amount: amount)
        engine = eng
        let tName = eng.state.config.mode.isTeamMode ? AutoChessTeamTheme.name(for: teamIndex) : "全班"
        let msg = "🦶 \(tName) +\(amount) 行动点（当前 \(updated)/\(AutoChessTeamMapProgress.maxActionPoints) 点）"
        statusMessage = msg
        showToast(msg, tint: eng.state.config.mode.isTeamMode ? AutoChessTeamTheme.color(for: teamIndex) : .teal)
        saveNow()
    }

    func rerollExpeditionMap() {
        guard !isMapWalking, !marchActive, var eng = engine else { return }
        pushUndoSnapshot()
        cancelMapSequence()
        eng.rerollRandomMap()
        engine = eng
        mapWalkNodePath = []
        mapWalkTeamIndex = nil
        mapDiceDisplayFace = nil
        mapCameraPanOffset = .zero
        mapCameraDistance = AutoChessVoxelCamera.defaultCloseDistance
        mapCameraOverview = false
        activeMapPopover = nil
        statusMessage = "已换新图"
        saveNow()
    }

    func rollExpeditionDice(forTeam teamIndex: Int? = nil, preferredFirstNodeID: Int? = nil) {
        guard !isMapWalking, !marchActive, var eng = engine else { return }
        let targetTeam = teamIndex ?? (eng.state.mapBoard?.activeTurnTeamIndex ?? 0)
        if (eng.state.mapBoard?.teamProgress[targetTeam]?.actionPoints ?? 0) <= 0 {
            let tName = eng.state.config.mode.isTeamMode ? AutoChessTeamTheme.name(for: targetTeam) : "全班"
            statusMessage = "\(tName) 🎲 0"
            return
        }
        pushUndoSnapshot()
        cancelMapSequence()
        let beforePrepCount = eng.state.pendingPrepQueue.count
        let result = eng.rollMapDice(forTeam: teamIndex, preferredFirstNodeID: preferredFirstNodeID, catalog: catalog)
        engine = eng
        warmSprites()
        let newPrep = eng.state.pendingPrepQueue.count > beforePrepCount ? Array(eng.state.pendingPrepQueue.suffix(eng.state.pendingPrepQueue.count - beforePrepCount)) : []
        // Defer loot fly emission until beat 4 (landingReveal) so rewards burst directly out of the landed tile!
        startMapTurnSequence(result: result, in: eng, newPrep: newPrep, skipDiceTumble: false)
        saveNow()
    }

    func chooseExpeditionBranch(teamIndex: Int, targetNodeID: Int) {
        guard var eng = engine else { return }
        pushUndoSnapshot()
        cancelMapSequence()
        let beforePrepCount = eng.state.pendingPrepQueue.count
        let result = eng.chooseMapBranch(teamIndex: teamIndex, targetNodeID: targetNodeID, catalog: catalog)
        engine = eng
        warmSprites()
        let newPrep = eng.state.pendingPrepQueue.count > beforePrepCount ? Array(eng.state.pendingPrepQueue.suffix(eng.state.pendingPrepQueue.count - beforePrepCount)) : []
        startMapTurnSequence(result: result, in: eng, newPrep: newPrep, skipDiceTumble: true)
        saveNow()
    }

    func skipPendingMapSkill() {
        guard var eng = engine else { return }
        pushUndoSnapshot()
        eng.dismissPendingMapSkill()
        engine = eng
        statusMessage = "已跳过特技"
        saveNow()
        checkAutoBattleTriggerAfterMapAction()
    }

    private func startMapTurnSequence(
        result: AutoChessDiceRollResult,
        in eng: AutoChessEngine,
        newPrep: [AutoChessPrepEvent],
        skipDiceTumble: Bool
    ) {
        if result.insufficientActionPoints {
            let tName = eng.state.config.mode.isTeamMode ? AutoChessTeamTheme.name(for: result.teamIndex) : "全班"
            statusMessage = "\(tName) 🎲 0"
            return
        }
        let now = Date()
        let seqID = UUID()
        let tName = eng.state.config.mode.isTeamMode ? AutoChessTeamTheme.name(for: result.teamIndex) : "全班"
        activeMapPopover = nil
        mapCameraPanOffset = .zero
        mapCameraOverview = false
        mapDiceDisplayFace = result.face
        mapDiceTeamIndex = result.teamIndex
        mapDiceRollAt = now

        let seq = AutoChessMapTurnSequence(
            id: seqID,
            teamIndex: result.teamIndex,
            face: result.face,
            totalSteps: max(1, result.effectiveSteps),
            pathNodeIDs: result.pathNodeIDs,
            landedNodeID: result.landedNode.id,
            landedNodeKind: result.landedNode.kind,
            landedNodeTitle: result.landedNode.title,
            precisionDoubled: result.precisionDoubled,
            rewardBadges: result.rewardBadges,
            milestoneClaimed: result.milestoneClaimed,
            awaitingForkNodeIDs: result.awaitingBranchChoices.map(\.id),
            remainingStepsAtFork: eng.state.mapBoard?.teamProgress[result.teamIndex]?.remainingStepsAfterFork ?? 0,
            triggeredSkill: result.triggeredSkill,
            battleTriggered: result.battleTriggered,
            rollsInCycle: result.rollsInCycle,
            rollsToTriggerBattle: result.rollsToTriggerBattle,
            phase: skipDiceTumble ? .hopping(startedAt: now) : .rollingDice(startedAt: now)
        )
        mapTurnSequence = seq
        let hasFork = !result.awaitingBranchChoices.isEmpty
        let hops = max(0, result.pathNodeIDs.count - 1)
        let hopDur = Double(hops) * AutoChessMapTurnSequence.hopDuration

        func startHoppingOrFinish() {
            guard self.mapTurnSequence?.id == seqID else { return }
            if hops > 0 {
                let hopStart = Date()
                self.mapTurnSequence?.phase = .hopping(startedAt: hopStart)
                self.mapWalkTeamIndex = result.teamIndex
                self.mapWalkNodePath = result.pathNodeIDs
                self.mapWalkStartedAt = hopStart
                self.statusMessage = "\(tName) \(result.face.badge)"
                self.scheduleMapSeq(hopDur) { [weak self] in
                    guard let self, self.mapTurnSequence?.id == seqID else { return }
                    if hasFork {
                        self.mapTurnSequence?.phase = .awaitingFork(startedAt: Date())
                        self.statusMessage = "\(tName) · 剩 \(self.mapTurnSequence?.remainingStepsAtFork ?? 1) 步"
                    } else {
                        self.beginLandingReveal(seqID: seqID, result: result, newPrep: newPrep)
                    }
                }
            } else if hasFork {
                self.mapTurnSequence?.phase = .awaitingFork(startedAt: Date())
                self.statusMessage = "\(tName) · 剩 \(self.mapTurnSequence?.remainingStepsAtFork ?? 1) 步"
            } else {
                self.beginLandingReveal(seqID: seqID, result: result, newPrep: newPrep)
            }
        }

        if skipDiceTumble {
            startHoppingOrFinish()
        } else {
            statusMessage = "\(tName) \(result.face.badge)"
            scheduleMapSeq(AutoChessMapTurnSequence.diceTumbleDuration) { [weak self] in
                guard self?.mapTurnSequence?.id == seqID else { return }
                startHoppingOrFinish()
            }
        }
    }

    private func beginLandingReveal(seqID: UUID, result: AutoChessDiceRollResult, newPrep: [AutoChessPrepEvent]) {
        guard mapTurnSequence?.id == seqID, let eng = engine else { return }
        mapTurnSequence?.phase = .landingReveal(startedAt: Date())
        let tName = eng.state.config.mode.isTeamMode ? AutoChessTeamTheme.name(for: result.teamIndex) : "全班"
        statusMessage = "\(tName) → \(result.landedNode.kind.shortTitle)"

        // Project the landed 3D tile so loot visibly bursts directly out of the building!
        var originScreen: CGPoint? = nil
        if let board = eng.state.mapBoard {
            let topo = AutoChessWorldTopology.build(config: eng.state.config, board: board)
            let elevMap = AutoChessVoxelElevationMap.cached(for: topo)
            if let wp = elevMap.nodeWorldPoint(nodeID: result.landedNode.id) {
                originScreen = lastRenderedMapCamera.worldToScreen(wp + SIMD3<Float>(0, 0, 2.2))
            }
        }
        if !newPrep.isEmpty {
            emitLootFeedback(from: newPrep, originPoint: originScreen)
        }

        // Wait so students admire the landing burst & booster-pack card draw before quiz/battle cuts in!
        if let pending = result.triggeredSkill {
            scheduleMapSeq(newPrep.isEmpty ? 1.15 : 2.10) { [weak self] in
                guard let self, self.mapTurnSequence?.id == seqID else { return }
                self.onOpenMapSkillQuizDock?(pending.teamIndex, pending.skill)
            }
        } else if result.battleTriggered {
            scheduleAutoEnterBattle(after: newPrep.isEmpty ? 2.65 : 4.65, rolls: result.rollsInCycle, target: result.rollsToTriggerBattle)
        }

        scheduleMapSeq(AutoChessMapTurnSequence.landingRevealDuration) { [weak self] in
            guard let self, self.mapTurnSequence?.id == seqID,
                  case .landingReveal = self.mapTurnSequence?.phase else { return }
            self.mapTurnSequence = nil
        }
    }

    private func checkAutoBattleTriggerAfterMapAction() {
        guard active, !marchActive, let eng = engine, eng.state.activeBattle == nil,
              let board = eng.state.mapBoard, board.readyForBattle, board.pendingSkill == nil else {
            return
        }
        let hasFork = board.teamProgress.values.contains { $0.pendingBranchChoices.count >= 2 }
        guard !hasFork else { return }
        scheduleAutoEnterBattle(after: 0.9, rolls: board.rollsInCurrentCycle, target: board.rollsToTriggerBattle)
    }

    private func scheduleAutoEnterBattle(after delay: TimeInterval, rolls: Int, target: Int) {
        autoBattleWork?.cancel()
        statusMessage = "⚔️ 集结开战！"
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.active, !self.marchActive, self.engine?.state.activeBattle == nil else { return }
            self.autoBattleWork = nil
            self.enterBattle(stage: self.engine?.state.currentStage)
        }
        autoBattleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.35, delay), execute: work)
    }

    // MARK: - V2 World March -> Ground 4s Prep Show -> Live HD-2D Combat

    func enterBattle(stage: Int? = nil, kind: AutoChessBattleKind? = nil) {
        guard var eng = engine else { return }
        stopTimersAndTransitions()
        battlePausedForBook = false
        showSettlement = false
        pendingBattleSummary = nil

        let queued = eng.consumePrepQueue()
        engine = eng
        warmSprites()

        let alreadyInBattle = eng.state.activeBattle.map { !$0.finished } ?? false
        if alreadyInBattle {
            prepWaterfallActive = false
            prepWaterfallEvents = []
            activeLootFlies.removeAll()
            resumeExistingBattle()
            return
        }

        // Fresh stage: play calm 1.65s battle-rally zoom on the random map (zero cross-river flying!), then enter 3D combat!
        let targetStage = min(eng.state.config.totalStages, max(1, stage ?? eng.state.currentStage))
        pendingBattleStage = targetStage
        pendingBattleKind = kind
        marchFromStage = max(0, eng.state.clearedStages)
        marchToStage = targetStage
        marchStartedAt = Date()
        marchActive = true
        statusMessage = "⚔️ 全体集结！即将进入第 \(targetStage) 关演武战场…"

        let work = DispatchWorkItem { [weak self] in
            self?.finishMarchAndBeginBattle(queuedPrep: queued)
        }
        marchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.65, execute: work)
    }

    func skipMarch() {
        guard marchActive, let eng = engine else { return }
        marchWork?.cancel()
        marchWork = nil
        var mutable = eng
        let queued = prepWaterfallEvents.isEmpty ? mutable.consumePrepQueue() : prepWaterfallEvents
        engine = mutable
        finishMarchAndBeginBattle(queuedPrep: queued)
    }

    private func finishMarchAndBeginBattle(queuedPrep: [AutoChessPrepEvent]) {
        marchWork = nil
        withAnimation(.easeOut(duration: 0.35)) {
            marchActive = false
        }
        let stage = pendingBattleStage
        let kind = pendingBattleKind
        pendingBattleStage = nil
        pendingBattleKind = nil

        guard var eng = engine else { return }
        let battle = eng.beginBattle(stage: stage, kind: kind, catalog: catalog)
        engine = eng
        activeQuizLane = nil
        autoOpenedShieldSignature = nil
        activeBankQuestion = nil
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        warmSprites()
        prepWaterfallActive = false
        prepWaterfallEvents = []
        activeLootFlies.removeAll()
        choreographer.syncBattleSetup(engine: eng, catalog: catalog)
        saveNow()
        startBattleLoops()
        statusMessage = "第 \(battle.stage) 关开战！"
    }

    func skipPrepWaterfall() {
        guard prepWaterfallActive else { return }
        cancelPrepItems()
        prepWaterfallActive = false
        prepWaterfallEvents = []
        choreographer.finishGroundPrep()
        if let b = engine?.state.activeBattle, !b.finished {
            resumeExistingBattle()
        } else {
            startBattleLoops()
        }
    }

    private func playGroundPrep(events: [AutoChessPrepEvent], completion: @escaping () -> Void) {
        guard let eng = engine else { completion(); return }
        cancelPrepItems()
        prepWaterfallEvents = events
        prepWaterfallStep = 0
        prepWaterfallActive = true
        choreographer.startGroundPrep(events: events, engine: eng)
        startChoreographerLoop()
        statusMessage = "地面实景整备秀（\(events.count) 项强化触发）…"

        let step1 = DispatchWorkItem { [weak self] in self?.prepWaterfallStep = 1 }
        let step2 = DispatchWorkItem { [weak self] in self?.prepWaterfallStep = 2 }
        let step3 = DispatchWorkItem { [weak self] in self?.prepWaterfallStep = 3 }
        let done = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.prepWaterfallActive = false
            self.prepWaterfallEvents = []
            self.choreographer.finishGroundPrep()
            completion()
        }
        prepWorkItems = [step1, step2, step3, done]
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: step1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.3, execute: step2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: step3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: done)
    }

    private func resumeExistingBattle() {
        guard let eng = engine, let battle = eng.state.activeBattle else { return }
        choreographer.syncBattleSetup(engine: eng, catalog: catalog)
        if let waitingLane = battle.lanes.first(where: \.shieldActive) {
            activeQuizLane = waitingLane.laneIndex
            startChoreographerLoop()
            statusMessage = "已返回第 \(battle.stage) 关战场（护盾等待验收破盾）"
        } else {
            startBattleLoops()
            statusMessage = "已无缝续接第 \(battle.stage) 关战场"
        }
    }

    // MARK: - HD-2D Parity 3D Map Camera Pan / Zoom / Focus Controls

    func panMap(byCanvasDelta delta: CGPoint) {
        guard !marchActive, engine?.state.activeBattle == nil else { return }
        if mapCameraOverview {
            mapCameraOverview = false
        }
        let scale = lastRenderedMapCamera.worldSpanPerScreenPixel
        let dx = -Float(delta.x) * scale
        let dy = Float(delta.y) * scale * 1.15
        mapCameraPanOffset = SIMD2(
            max(-AutoChessVoxelCamera.maxPanX, min(AutoChessVoxelCamera.maxPanX, mapCameraPanOffset.x + dx)),
            max(AutoChessVoxelCamera.minPanY, min(AutoChessVoxelCamera.maxPanY, mapCameraPanOffset.y + dy))
        )
    }

    func zoomMap(byScale scaleFactor: CGFloat, anchor: CGPoint) {
        guard !marchActive, engine?.state.activeBattle == nil, scaleFactor.isFinite, scaleFactor > 0.05 else { return }
        let before = lastRenderedMapCamera.screenToWorld(anchor, z: 0)
        let nextDist = max(58.0, min(156.0, mapCameraDistance / Float(scaleFactor)))
        mapCameraDistance = nextDist
        mapCameraOverview = nextDist >= 140.0
        var preview = lastRenderedMapCamera
        preview.distance = nextDist
        let after = preview.screenToWorld(anchor, z: 0)
        let drift = before - after
        mapCameraPanOffset = SIMD2(
            max(-AutoChessVoxelCamera.maxPanX, min(AutoChessVoxelCamera.maxPanX, mapCameraPanOffset.x + drift.x)),
            max(AutoChessVoxelCamera.minPanY, min(AutoChessVoxelCamera.maxPanY, mapCameraPanOffset.y + drift.y))
        )
    }

    func resetMapCamera() {
        mapCameraPanOffset = .zero
        mapCameraDistance = AutoChessVoxelCamera.defaultCloseDistance
        mapCameraOverview = false
        activeMapPopover = nil
    }

    func toggleMapOverview() {
        mapCameraOverview.toggle()
        if mapCameraOverview {
            mapCameraDistance = AutoChessVoxelCamera.overviewDistance
        } else {
            mapCameraDistance = AutoChessVoxelCamera.defaultCloseDistance
            mapCameraPanOffset = .zero
        }
        activeMapPopover = nil
    }

    func focusMap(onWorldXY targetXY: SIMD2<Float>) {
        guard let eng = engine, let board = eng.state.mapBoard else { return }
        let topology = AutoChessWorldTopology.build(config: eng.state.config, board: board)
        let elevMap = AutoChessVoxelElevationMap.cached(for: topology)
        let activeLane = selectedMapTeamIndex ?? mapWalkTeamIndex ?? mapDiceTeamIndex
        let baseXY: SIMD2<Float> = {
            if let nid = board.teamProgress[activeLane]?.currentNodeID,
               let nw = elevMap.nodeByID[nid] {
                return nw.pos + SIMD2(0, 2.5)
            }
            return elevMap.mapCentroidXY()
        }()
        mapCameraOverview = false
        mapCameraDistance = min(mapCameraDistance, AutoChessVoxelCamera.defaultCloseDistance + 8.0)
        mapCameraPanOffset = SIMD2(
            max(-AutoChessVoxelCamera.maxPanX, min(AutoChessVoxelCamera.maxPanX, targetXY.x - baseXY.x)),
            max(AutoChessVoxelCamera.minPanY, min(AutoChessVoxelCamera.maxPanY, targetXY.y - baseXY.y))
        )
    }

    func dismissMapPopover() {
        activeMapPopover = nil
    }

    func pauseBattleForBook() {
        battlePausedForBook = true
        worldMapController.setPaused(true)
        combatStageController.setPaused(true)
        battleTimer?.invalidate()
        battleTimer = nil
        choreographerTimer?.invalidate()
        choreographerTimer = nil
        saveNow()
    }

    func returnFromBook() {
        battlePausedForBook = false
        guard active, let eng = engine else { return }
        guard let battle = eng.state.activeBattle, !battle.finished else {
            worldMapController.setPaused(false)
            combatStageController.setPaused(true)
            return
        }
        worldMapController.setPaused(true)
        combatStageController.setPaused(false)
        choreographer.syncBattleSetup(engine: eng, catalog: catalog)
        if let waiting = battle.lanes.first(where: \.shieldActive) {
            activeQuizLane = waiting.laneIndex
            startChoreographerLoop()
        } else {
            startBattleLoops()
        }
    }

    func setPausedForMiniGame(_ paused: Bool) {
        if paused {
            worldMapController.setPaused(true)
            combatStageController.setPaused(true)
        } else {
            guard active, !battlePausedForBook else { return }
            let inLiveBattle = engine?.state.activeBattle.map { !$0.finished } ?? false
            worldMapController.setPaused(inLiveBattle)
            combatStageController.setPaused(!inLiveBattle)
        }
    }

    private func startBattleLoops() {
        worldMapController.setPaused(true)
        combatStageController.setPaused(false)
        startChoreographerLoop()
        battleTimer?.invalidate()
        lastStepTime = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: 0.10, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepBattleTick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        battleTimer = t
        // Advance one small step on frame 0 so melee units engage with zero initial pause!
        stepBattleTick(forcedDt: 0.06)
    }

    private func startChoreographerLoop() {
        choreographerTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.active, !self.battlePausedForBook, !self.wheelOpen, let eng = self.engine else { return }
                self.choreographer.tick(now: Date(), engine: eng, catalog: self.catalog)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        choreographerTimer = t
    }

    private func stepBattleTick(forcedDt: Double? = nil) {
        guard active, !battlePausedForBook, !prepWaterfallActive, !wheelOpen, !marchActive, !quizRevealing,
              var eng = engine, let battle = eng.state.activeBattle, !battle.finished else {
            return
        }
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let dt = forcedDt ?? min(0.5, max(0.05, nowUptime - lastStepTime))
        lastStepTime = nowUptime

        let result = eng.stepBattle(dt: dt * battleSpeed, catalog: catalog)
        engine = eng

        if !result.chargeEvents.isEmpty {
            choreographer.triggerChargeImpacts(result.chargeEvents)
        }
        if !result.defeatedMinionIDs.isEmpty {
            choreographer.triggerMinionDefeats(result.defeatedMinionIDs)
        }
        if !result.enemyAttackLanes.isEmpty {
            choreographer.triggerEnemyRetaliation(lanes: result.enemyAttackLanes, engine: eng)
        }
        if result.borderCrateSpawned, let crate = eng.state.activeBattle?.activeBorderCrate {
            choreographer.triggerBorderCrateDrop(crate: crate, laneCount: eng.state.activeBattle?.lanes.count ?? 2)
            showToast("🎁 界碑奇趣盲盒空降中线！抢伤害开箱！", tint: .orange)
        }
        if !result.crossLaneEvents.isEmpty {
            choreographer.triggerCrossLaneEvents(result.crossLaneEvents, engine: eng)
        }

        if let banner = result.interTeamBanner, let fromLane = result.interferenceFromLane {
            choreographer.triggerCrossTeamInterference(
                fromLane: fromLane,
                toLane: result.interferenceToLane,
                banner: banner
            )
            showToast(banner, tint: .orange)
        }

        if let quizLane = result.waitingForQuizLanes.first, activeQuizLane == nil {
            openShieldQuiz(forLane: quizLane)
            saveNow()
        }

        if result.battleFinished {
            battleTimer?.invalidate()
            battleTimer = nil
            onBattleCompleted()
        }
    }

    private func openShieldQuiz(forLane laneIndex: Int) {
        activeQuizLane = laneIndex
        let lane = engine?.state.activeBattle?.lanes.first(where: { $0.laneIndex == laneIndex })
        let stageNum = engine?.state.activeBattle?.stage ?? (engine?.state.currentStage ?? 1)
        let sig = "\(stageNum)-\(laneIndex)-\(lane?.triggeredShields ?? 0)"
        let teamTitle: String = {
            guard let st = engine?.state, st.config.mode.isTeamMode, let lane else { return "Boss" }
            return "\(AutoChessTeamTheme.name(for: lane.teamIndices.first ?? laneIndex)) Boss"
        }()
        statusMessage = "⚡ \(teamTitle) 护盾已锁定（计时已暂停）！请在右侧挑题列表选题破盾"
        // Pop the teacher's right-side question PICKER immediately (TV stays clean until a question is chosen!).
        if autoOpenedShieldSignature != sig {
            autoOpenedShieldSignature = sig
            onOpenShieldQuizDock?(laneIndex)
        }
    }

    private func onBattleCompleted() {
        guard let eng = engine, let battle = eng.state.activeBattle else { return }
        choreographer.syncBattleSetup(engine: eng, catalog: catalog)
        activeQuizLane = nil
        autoOpenedShieldSignature = nil
        clearQuizFields(closeHostDock: true)
        saveNow()

        let isFinal = battle.stage >= eng.state.config.totalStages
        let grade = battle.clearGrade ?? (battle.defeated ? "F" : AutoChessEngine.timeGradeAndBonus(
            remaining: battle.timeRemaining,
            limit: battle.timeLimit,
            timedOut: battle.timedOut
        ).grade)
        pendingBattleSummary = AutoChessBattleSummary(
            stage: battle.stage,
            totalStages: eng.state.config.totalStages,
            kind: battle.kind,
            clearGrade: grade,
            timeRemaining: max(0, Int(battle.timeRemaining.rounded())),
            timeLimit: max(1, Int(battle.timeLimit.rounded())),
            timedOut: battle.timedOut,
            winningTeamIndex: battle.winningTeamIndex,
            timeBonusPoints: battle.timeBonusPoints,
            interTeamEvents: battle.interTeamEvents,
            isFinalStage: isFinal,
            heroStats: battle.heroStats,
            defeated: battle.defeated,
            postBattleChallenge: battle.postBattleChallenge
        )
        if battle.defeated {
            statusMessage = "第 \(battle.stage) 关未通关，可答题复活续战或返回大地图"
        } else {
            let bonusText = battle.timeBonusPoints.values.max().map { $0 > 0 ? " · +\($0)分" : "" } ?? ""
            statusMessage = isFinal
                ? "终极决战捷报（\(grade)\(bonusText)）· 可答题加奖或查看荣誉榜"
                : "第 \(battle.stage) 关胜利（\(grade)\(bonusText)）· 可答题加奖或继续"
        }
    }

    enum BattleSummaryNextAction {
        case worldMap
        case book
        case nextStage
    }

    func confirmBattleSummary(action: BattleSummaryNextAction, onGoBook: (() -> Void)? = nil) {
        let wasFinal = pendingBattleSummary?.isFinalStage ?? false
        let wasDefeated = pendingBattleSummary?.defeated ?? false
        pendingBattleSummary = nil
        clearQuizFields(closeHostDock: true)
        if var eng = engine {
            if wasDefeated {
                eng.abandonFailedBattle()
                engine = eng
                saveNow()
            } else if eng.state.activeBattle?.finished == true {
                var st = eng.state
                st.activeBattle = nil
                engine = AutoChessEngine(state: st)
                saveNow()
            }
        }
        if wasFinal && !wasDefeated {
            showSettlement = true
            statusMessage = "课终荣誉榜已展开"
            return
        }
        switch action {
        case .worldMap:
            worldMapController.setPaused(false)
            combatStageController.setPaused(true)
            statusMessage = wasDefeated ? "已放弃复活并返回大地图" : "已回到战役大地图"
        case .book:
            worldMapController.setPaused(true)
            combatStageController.setPaused(true)
            onGoBook?()
        case .nextStage:
            if let nextStage = engine?.state.currentStage {
                enterBattle(stage: nextStage)
            }
        }
    }

    // MARK: - Teacher Manual Barrier-Breaking Hype Triggers (2/3-Team Waves)

    func triggerManualFlingMob() {
        guard var eng = engine else { return }
        let events = eng.triggerCrossLaneEvent(kind: .flungMob(species: "", bonusHP: 0))
        guard !events.isEmpty else { return }
        engine = eng
        choreographer.triggerCrossLaneEvents(events, engine: eng)
        statusMessage = events[0].banner
    }

    func triggerManualBorderCrate() {
        guard var eng = engine, let crate = eng.spawnBorderCrateNow() else { return }
        engine = eng
        choreographer.triggerBorderCrateDrop(crate: crate, laneCount: eng.state.activeBattle?.lanes.count ?? 2)
        showToast("🎁 界碑奇趣盲盒空降中线！抢伤害开箱！", tint: .orange)
        statusMessage = "已在中线刷新界碑奇趣盲盒，双方抢伤害开箱！"
    }

    func triggerManualGadget(_ gadget: AutoChessGadgetKind) {
        guard var eng = engine else { return }
        let events = eng.triggerCrossLaneEvent(kind: .gadget(gadget))
        guard !events.isEmpty else { return }
        engine = eng
        choreographer.triggerCrossLaneEvents(events, engine: eng)
        statusMessage = events[0].banner
    }

    // MARK: - Unified Quiz Session & Native Keyboard Shortcuts (QuizDock Parity)

    var projectedQuizQuestion: QuizQuestion? {
        activeBankQuestion ?? miniGameQuestion
    }

    func clearQuizFields(closeHostDock: Bool) {
        revealWork?.cancel()
        revealWork = nil
        pendingRevealFinish = nil
        quizContext = nil
        activeBankQuestion = nil
        miniGameQuestion = nil
        quizOralMode = false
        quizShowAnswer = false
        quizPickerOpen = false
        quizRevealing = false
        quizTimerEnabled = false
        quizTimerStartedAt = nil
        quizIsManualPick = false
        quizChoices.removeAll()
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        quizFocusedStudents.removeAll()
        quizFocusedOrder.removeAll()
        quizBulkSelected.removeAll()
        quizLastMarkedOrder.removeAll()
        if closeHostDock {
            onCloseHostQuizDock?()
        }
    }

    func currentQuizBank() -> [QuizQuestion] {
        let active = QuizLibrary.shared.activeQuestions
        return active.isEmpty ? QuizLibrary.shared.questions : active
    }

    /// Filter tabs matching native `QuizPicker`: 0 全部, 1 ★, 2 ★★, 3 ★★★, 4 未考察, 5 有错, 6 闪卡.
    func filteredQuizBank(tab: Int) -> [QuizQuestion] {
        let all = currentQuizBank()
        switch tab {
        case 1, 2, 3:
            return all.filter { max(1, min(3, $0.difficulty ?? $0.level)) == tab }
        case 4:
            return all.filter { quizAskCounts[$0.prompt, default: 0] == 0 }
        case 5:
            return all.filter { quizMistakenPrompts.contains($0.prompt) }
        case 6:
            return all.filter { $0.type == .flashcard }
        default:
            return all
        }
    }

    func beginQuizSession(
        context: AutoChessQuizContext,
        initialQuestion: QuizQuestion? = nil,
        oralMode: Bool = false
    ) {
        revealWork?.cancel()
        revealWork = nil
        pendingRevealFinish = nil
        quizContext = context
        if case .bossShield(let laneIndex) = context {
            activeQuizLane = laneIndex
        }
        if case .classroomBonus(let singleID, let flashOnly) = context {
            if flashOnly { quizFilterTab = 6 }
            quizFocusedStudents = singleID.map { [$0] } ?? []
            quizFocusedOrder = singleID.map { [$0] } ?? []
        } else {
            quizFocusedStudents.removeAll()
            quizFocusedOrder.removeAll()
        }
        quizOralMode = oralMode
        quizShowAnswer = false
        quizRevealing = false
        quizChoices.removeAll()
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        quizBulkSelected.removeAll()
        quizLastMarkedOrder.removeAll()
        miniGameQuestion = nil
        if let q = initialQuestion {
            pickBankQuestion(q, manual: true)
        } else {
            activeBankQuestion = nil
            quizPickerOpen = !oralMode
            quizStartedAt = Date()
            quizTimerEnabled = false
            quizTimerStartedAt = nil
            quizIsManualPick = false
        }
    }

    func drawBankQuestionForQuiz(fromTab tab: Int? = nil, silentIfEmpty: Bool = false) {
        let base = tab.map { filteredQuizBank(tab: $0) } ?? currentQuizBank()
        let pool = base.isEmpty ? currentQuizBank() : base
        guard !pool.isEmpty else {
            if !silentIfEmpty {
                statusMessage = "当前题库课程暂无题目，可直接点「口头判题」或切换课程"
            }
            return
        }
        // Prefer unasked or previously mistaken questions first (matches native QuizPicker strategy).
        let priority = pool.filter { quizAskCounts[$0.prompt, default: 0] == 0 || quizMistakenPrompts.contains($0.prompt) }
        let unseen = priority.filter { !askedQuizPrompts.contains($0.prompt) }
        let candidates = !unseen.isEmpty ? unseen : (!priority.isEmpty ? priority : pool)
        let avoidCurrent = candidates.filter { $0.prompt != activeBankQuestion?.prompt }
        let finalPool = avoidCurrent.isEmpty ? candidates : avoidCurrent
        pickBankQuestion(finalPool[Int.random(in: 0..<finalPool.count)], manual: false)
    }

    /// Selects a question. Manual picks (`manual == true`) NEVER auto-start the countdown timer!
    func pickBankQuestion(_ question: QuizQuestion, manual: Bool = true) {
        revealWork?.cancel()
        revealWork = nil
        pendingRevealFinish = nil
        activeBankQuestion = question
        quizOralMode = false
        askedQuizPrompts.insert(question.prompt)
        quizStars = max(1, min(3, question.difficulty ?? question.level))
        let now = Date()
        quizStartedAt = now
        quizIsManualPick = manual
        if manual {
            quizTimerEnabled = false
            quizTimerStartedAt = nil
        } else {
            quizTimerEnabled = true
            quizTimerStartedAt = now
        }
        quizShowAnswer = false
        quizRevealing = false
        quizPickerOpen = false
        quizChoices.removeAll()
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        quizBulkSelected.removeAll()
        quizLastMarkedOrder.removeAll()
    }

    func startQuizTimerManually() {
        quizTimerEnabled = true
        quizTimerStartedAt = Date()
    }

    func setQuizQuestionDuration(_ seconds: Int) {
        let clamped = min(120, max(3, seconds))
        quizQuestionDuration = clamped
        if var eng = engine {
            eng.setQuizQuestionSeconds(clamped)
            engine = eng
            saveNow()
        }
        if quizTimerEnabled {
            quizTimerStartedAt = Date()
        }
    }

    func setShieldQuizTarget(_ target: Int, laneIndex: Int? = nil) {
        guard var eng = engine else { return }
        eng.setShieldQuizTarget(target, laneIndex: laneIndex)
        engine = eng
        saveNow()
    }

    func setPostBattleQuizTarget(_ target: Int) {
        guard var eng = engine else { return }
        eng.setPostBattleQuizTarget(target)
        engine = eng
        refreshPendingSummaryChallenge()
        saveNow()
    }

    var activeQuizProgressSnapshot: AutoChessQuizProgressSnapshot? {
        guard let eng = engine, let ctx = quizContext else { return nil }
        switch ctx {
        case .bossShield(let laneIndex):
            guard let lane = eng.state.activeBattle?.lanes.first(where: { $0.laneIndex == laneIndex }) else { return nil }
            let target = max(2, lane.shieldQuizTarget > 0 ? lane.shieldQuizTarget : eng.state.config.resolvedShieldQuizTargetScore)
            return AutoChessQuizProgressSnapshot(
                title: "破盾积分",
                currentScore: lane.shieldQuizScore,
                targetScore: target,
                isRevive: false,
                isShield: true,
                rewardHint: lane.shieldQuizScore >= target ? "即将碎盾爆发！" : "差 \(max(0, target - lane.shieldQuizScore)) 分碎盾"
            )
        case .postBattle:
            guard let ch = eng.state.activeBattle?.postBattleChallenge ?? pendingBattleSummary?.postBattleChallenge else { return nil }
            return AutoChessQuizProgressSnapshot(
                title: ch.mode == .revive ? "复活积分" : "加奖积分",
                currentScore: ch.accumulatedScore,
                targetScore: ch.targetScore,
                isRevive: ch.mode == .revive,
                isShield: false,
                rewardHint: ch.mode == .revive ? "满血复活 +35s 狂暴" : ch.rewardTier.rewardPreview
            )
        default:
            return nil
        }
    }

    private func refreshPendingSummaryChallenge() {
        guard let s = pendingBattleSummary, let ch = engine?.state.activeBattle?.postBattleChallenge else { return }
        pendingBattleSummary = AutoChessBattleSummary(
            stage: s.stage,
            totalStages: s.totalStages,
            kind: s.kind,
            clearGrade: s.clearGrade,
            timeRemaining: s.timeRemaining,
            timeLimit: s.timeLimit,
            timedOut: s.timedOut,
            winningTeamIndex: s.winningTeamIndex,
            timeBonusPoints: s.timeBonusPoints,
            interTeamEvents: s.interTeamEvents,
            isFinalStage: s.isFinalStage,
            heroStats: s.heroStats,
            defeated: s.defeated,
            postBattleChallenge: ch
        )
    }

    func enterOralQuizMode() {
        revealWork?.cancel()
        revealWork = nil
        pendingRevealFinish = nil
        activeBankQuestion = nil
        quizOralMode = true
        quizStartedAt = Date()
        quizTimerEnabled = false
        quizTimerStartedAt = nil
        quizIsManualPick = true
        quizShowAnswer = false
        quizRevealing = false
        quizPickerOpen = false
        quizChoices.removeAll()
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        quizBulkSelected.removeAll()
        quizLastMarkedOrder.removeAll()
    }

    func returnToQuizPicker() {
        revealWork?.cancel()
        revealWork = nil
        pendingRevealFinish = nil
        activeBankQuestion = nil
        quizOralMode = false
        quizShowAnswer = false
        quizRevealing = false
        quizTimerEnabled = false
        quizTimerStartedAt = nil
        quizIsManualPick = false
        quizPickerOpen = true
        quizChoices.removeAll()
        quizSelectedCorrect.removeAll()
        quizSelectedWrong.removeAll()
        quizBulkSelected.removeAll()
        quizLastMarkedOrder.removeAll()
    }

    func clearBankQuestion() {
        enterOralQuizMode()
    }

    func cancelQuizSession() {
        clearQuizFields(closeHostDock: true)
    }

    func toggleQuizFocus(_ studentID: String) {
        if quizFocusedStudents.contains(studentID) {
            quizFocusedStudents.remove(studentID)
            quizFocusedOrder.removeAll { $0 == studentID }
        } else {
            quizFocusedStudents.insert(studentID)
            quizFocusedOrder.removeAll { $0 == studentID }
            quizFocusedOrder.append(studentID)
            quizBulkSelected.remove(studentID)
        }
    }

    func toggleSelectAllQuizFocus(eligibleHeroes: [AutoChessHero]) {
        let all = Set(eligibleHeroes.map(\.id))
        if quizFocusedStudents == all {
            quizFocusedStudents.removeAll()
            quizFocusedOrder.removeAll()
            quizBulkSelected.removeAll()
        } else {
            quizFocusedStudents = all
            quizFocusedOrder.removeAll()
            quizBulkSelected = all
        }
    }

    func clearQuizMarks(for ids: Set<String>? = nil) {
        if let ids {
            for id in ids {
                quizChoices.removeValue(forKey: id)
                quizSelectedCorrect.remove(id)
                quizSelectedWrong.remove(id)
                quizBulkSelected.remove(id)
                quizLastMarkedOrder.removeAll { $0 == id }
            }
        } else {
            quizChoices.removeAll()
            quizSelectedCorrect.removeAll()
            quizSelectedWrong.removeAll()
            quizBulkSelected.removeAll()
            quizLastMarkedOrder.removeAll()
        }
    }

    /// True when the active question is graded with per-student A–F choice chips rather than ✓/✗.
    var activeQuizUsesChoiceGrid: Bool {
        guard let q = activeBankQuestion else { return false }
        let opts = q.parts.first?.options ?? []
        return (q.type == .choice || q.type == .fill) && opts.count >= 2 && q.parts.count == 1
    }

    private func recordMarkOrder(_ studentID: String, bulk: Bool = false) {
        if bulk {
            quizLastMarkedOrder.removeAll { $0 == studentID }
            quizBulkSelected.insert(studentID)
        } else {
            quizBulkSelected.remove(studentID)
            quizLastMarkedOrder.removeAll { $0 == studentID }
            quizLastMarkedOrder.append(studentID)
        }
    }

    /// Non-bulk students currently marked correct, in exact tap/input order.
    var quizOrderedCorrectIDs: [String] {
        quizLastMarkedOrder.filter { quizSelectedCorrect.contains($0) && !quizBulkSelected.contains($0) }
    }

    /// First individually marked correct student (nil on bulk all-select / 全员对).
    var quizFirstCorrectStudentID: String? {
        quizOrderedCorrectIDs.first
    }

    /// Live speed classification badge for a student currently marked correct (`首答` / `共答`).
    func quizResponseKind(for studentID: String) -> QuizResponseKind? {
        guard quizSelectedCorrect.contains(studentID) else { return nil }
        return studentID == quizFirstCorrectStudentID ? .first : .together
    }

    /// Per-student choice recording (mirrors ClassQuizModel.assign): tapping option A–F auto-marks right/wrong!
    func setStudentChoice(_ studentID: String, optionIndex: Int, bulk: Bool = false) {
        if !bulk && quizChoices[studentID] == optionIndex {
            clearQuizMarks(for: [studentID])
            return
        }
        quizChoices[studentID] = optionIndex
        let rightAns = activeBankQuestion?.parts.first?.answer ?? 0
        if optionIndex >= 0 && optionIndex == rightAns {
            quizSelectedCorrect.insert(studentID)
            quizSelectedWrong.remove(studentID)
        } else {
            quizSelectedWrong.insert(studentID)
            quizSelectedCorrect.remove(studentID)
        }
        recordMarkOrder(studentID, bulk: bulk)
    }

    func markAllQuizStudents(laneHeroes: [AutoChessHero], correct: Bool) {
        let rightAns = activeBankQuestion?.parts.first?.answer ?? 0
        clearQuizMarks()
        for hero in laneHeroes {
            if correct {
                quizSelectedCorrect.insert(hero.id)
                quizChoices[hero.id] = rightAns
            } else {
                quizSelectedWrong.insert(hero.id)
                quizChoices[hero.id] = -1
            }
            recordMarkOrder(hero.id, bulk: true)
        }
        quizFocusedStudents.removeAll()
        quizFocusedOrder.removeAll()
    }

    func toggleQuizStudent(_ studentID: String, correct: Bool) {
        let rightAns = activeBankQuestion?.parts.first?.answer ?? 0
        if correct {
            if quizSelectedCorrect.contains(studentID) {
                clearQuizMarks(for: [studentID])
            } else {
                quizSelectedCorrect.insert(studentID)
                quizSelectedWrong.remove(studentID)
                quizChoices[studentID] = rightAns
                recordMarkOrder(studentID, bulk: false)
            }
        } else {
            if quizSelectedWrong.contains(studentID) {
                clearQuizMarks(for: [studentID])
            } else {
                quizSelectedWrong.insert(studentID)
                quizSelectedCorrect.remove(studentID)
                quizChoices[studentID] = -1
                recordMarkOrder(studentID, bulk: false)
            }
        }
    }

    @discardableResult
    func skipAutoChessReveal() -> Bool {
        guard quizRevealing, let finish = pendingRevealFinish else { return false }
        revealWork?.cancel()
        revealWork = nil
        pendingRevealFinish = nil
        quizRevealing = false
        finish()
        return true
    }

    /// Unified reveal-then-commit submission for Boss shield break, mini-game rounds, and standalone classroom questions.
    func submitActiveQuiz(eligibleHeroes: [AutoChessHero], miniGameModel: MiniGameModel?) {
        guard let context = quizContext else { return }
        if quizRevealing {
            _ = skipAutoChessReveal()
            return
        }
        let eligibleIDSet = Set(eligibleHeroes.map(\.id))
        let orderedCorrect = quizOrderedCorrectIDs.filter { eligibleIDSet.contains($0) }
        let correctIDs = orderedCorrect + eligibleHeroes.map(\.id).filter { quizSelectedCorrect.contains($0) && !orderedCorrect.contains($0) }
        let wrongIDs = eligibleHeroes.map(\.id).filter { quizSelectedWrong.contains($0) }
        let firstCorrectID = orderedCorrect.first
        guard !correctIDs.isEmpty || !wrongIDs.isEmpty else {
            statusMessage = "请先为至少 1 名学生记下答案或对错（按 1–6 选人）"
            return
        }
        let stars = quizStars
        let askedPrompt = activeBankQuestion?.prompt
        let commit: () -> Void = { [weak self] in
            guard let self else { return }
            if let askedPrompt {
                self.quizAskCounts[askedPrompt, default: 0] += 1
                if !wrongIDs.isEmpty {
                    self.quizMistakenPrompts.insert(askedPrompt)
                } else if !correctIDs.isEmpty {
                    self.quizMistakenPrompts.remove(askedPrompt)
                }
            }
            switch context {
            case .bossShield(let laneIndex):
                self.submitShieldQuiz(laneIndex: laneIndex, correctIDs: correctIDs, wrongIDs: wrongIDs, stars: stars, firstCorrectID: firstCorrectID, prompt: askedPrompt)
            case .miniGame(let kind):
                if let model = miniGameModel, !model.finished {
                    var roundAnswers: [MiniGameAnswer] = []
                    for id in correctIDs { roundAnswers.append(MiniGameAnswer(player: id, right: true)) }
                    for id in wrongIDs { roundAnswers.append(MiniGameAnswer(player: id, right: false)) }
                    model.queue(MiniGameRound(level: stars, answers: roundAnswers), quiz: nil)
                    model.flushNow()
                }
                // `boss` mini-game only fires `.bossLoot` on final kill, so feed per-round hits directly too.
                if kind == .boss && !correctIDs.isEmpty {
                    let rewards = correctIDs.map { AutoChessMiniGameReward.bossOrCampAnswer(studentID: $0, stars: stars) }
                    if let firstCorrectID, var eng = self.engine {
                        _ = eng.awardFirstCorrectBonus(studentID: firstCorrectID, prompt: askedPrompt)
                        self.engine = eng
                    }
                    let firstTag = firstCorrectID.map { "（首答：\(self.heroName($0)) +1分+1⚡）" } ?? ""
                    self.ingestMiniGame(rewards, summary: "全班打Boss \(correctIDs.count) 人命中\(firstTag) → 已汇入自走棋军团！")
                }
                self.clearQuizFields(closeHostDock: true)
            case .classroomBonus:
                self.pushUndoSnapshot()
                if var eng = self.engine {
                    var events: [AutoChessPrepEvent] = []
                    for id in correctIDs {
                        events.append(contentsOf: eng.recordAnswer(studentID: id, kind: .quiz(stars: stars), catalog: self.catalog))
                        self.emitStarBurst(studentID: id, points: AutoChessAnswerKind.quiz(stars: stars).scoreValue)
                    }
                    if let firstCorrectID {
                        events.append(contentsOf: eng.awardFirstCorrectBonus(studentID: firstCorrectID, prompt: askedPrompt))
                        self.emitStarBurst(studentID: firstCorrectID, points: AutoChessFirstCorrectBonus.score)
                    }
                    self.engine = eng
                    self.warmSprites()
                    let firstNote = firstCorrectID.map { " · 首答：\(self.heroName($0)) +\(AutoChessFirstCorrectBonus.score)分+\(AutoChessFirstCorrectBonus.battery)⚡" } ?? (correctIDs.isEmpty ? "" : " · 共答")
                    let names = correctIDs.isEmpty ? "无人答对" : "\(correctIDs.map(self.heroName).joined(separator: "、")) 答对 (+\(AutoChessAnswerKind.quiz(stars: stars).scoreValue)分)\(firstNote)"
                    self.announceEvents(events, fallback: "课堂答题：\(correctIDs.count)人答对")
                    self.saveNow()
                }
                self.clearQuizFields(closeHostDock: true)
            case .postBattle:
                self.submitPostBattleQuiz(correctIDs: correctIDs, wrongIDs: wrongIDs, stars: stars, firstCorrectID: firstCorrectID, prompt: askedPrompt)
            case .mapSkill:
                self.pushUndoSnapshot()
                if var eng = self.engine {
                    let total = correctIDs.count + wrongIDs.count
                    let passed = !correctIDs.isEmpty && correctIDs.count * 2 >= max(1, total)
                    let msg = eng.resolveMapSkillQuiz(
                        passed: passed,
                        correctStudentIDs: correctIDs,
                        stars: stars,
                        catalog: self.catalog,
                        firstCorrectID: firstCorrectID,
                        prompt: askedPrompt
                    )
                    self.engine = eng
                    self.warmSprites()
                    for id in correctIDs {
                        self.emitStarBurst(studentID: id, points: AutoChessAnswerKind.quiz(stars: stars).scoreValue)
                    }
                    if let firstCorrectID {
                        self.emitStarBurst(studentID: firstCorrectID, points: AutoChessFirstCorrectBonus.score)
                    }
                    let firstTag = firstCorrectID.map { "（首答：\(self.heroName($0)) +1分+1⚡）" } ?? ""
                    self.statusMessage = msg + firstTag
                    self.showToast(msg + firstTag, tint: passed ? .purple : .teal)
                    self.saveNow()
                }
                self.clearQuizFields(closeHostDock: true)
                self.checkAutoBattleTriggerAfterMapAction()
            }
        }

        if activeBankQuestion != nil && !quizShowAnswer {
            quizShowAnswer = true
            quizRevealing = true
            pendingRevealFinish = commit
            let work = DispatchWorkItem { [weak self] in
                guard let self, let fn = self.pendingRevealFinish else { return }
                self.revealWork = nil
                self.pendingRevealFinish = nil
                self.quizRevealing = false
                fn()
            }
            revealWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
        } else {
            commit()
        }
    }

    /// Native `ClassQuizPanel`-parity keyboard routing (called globally through `DockContent.onKey`).
    func handleQuizKey(
        _ token: String,
        eligibleHeroes: [AutoChessHero],
        miniGameModel: MiniGameModel?,
        seatLookup: (Int) -> String?
    ) -> Bool {
        if token == "⇥" {
            QuizCardLayout.shared.toggleCompactFromKey()
            return true
        }
        if quizRevealing {
            if token == "⎋" || token == " " || token == "⏎" {
                return skipAutoChessReveal()
            }
            return true
        }
        let inGrading = activeBankQuestion != nil || quizOralMode
        if !inGrading {
            // Picker screen shortcuts
            switch token {
            case "⎋":
                cancelQuizSession()
                return true
            case " ":
                drawBankQuestionForQuiz(fromTab: quizFilterTab)
                return true
            case "0", "1", "2", "3", "4", "5", "6":
                if let t = Int(token) { quizFilterTab = t }
                return true
            default:
                return false
            }
        }

        let eligibleSet = Set(eligibleHeroes.map(\.id))
        let targetIDs: () -> [String] = {
            let ordered = self.quizFocusedOrder.filter { self.quizFocusedStudents.contains($0) && eligibleSet.contains($0) }
            let focused = ordered + eligibleHeroes.map(\.id).filter { self.quizFocusedStudents.contains($0) && !ordered.contains($0) }
            if !focused.isEmpty { return focused }
            if let firstOpen = eligibleHeroes.first(where: { !self.quizSelectedCorrect.contains($0.id) && !self.quizSelectedWrong.contains($0.id) }) {
                return [firstOpen.id]
            }
            return eligibleHeroes.first.map { [$0.id] } ?? []
        }

        switch token {
        case "⎋":
            if activeBankQuestion != nil && !quizShowAnswer {
                quizShowAnswer = true
            } else {
                cancelQuizSession()
            }
            return true
        case " ":
            returnToQuizPicker()
            return true
        case "⏎":
            submitActiveQuiz(eligibleHeroes: eligibleHeroes, miniGameModel: miniGameModel)
            return true
        case "⌫":
            if !quizFocusedStudents.isEmpty {
                clearQuizMarks(for: quizFocusedStudents)
            } else if let last = quizLastMarkedOrder.last {
                clearQuizMarks(for: [last])
            }
            return true
        default:
            if let n = Int(token), (1...7).contains(n), let id = seatLookup(n), eligibleSet.contains(id) {
                toggleQuizFocus(id)
                return true
            }
            if activeQuizUsesChoiceGrid {
                if token == "⇧a" {
                    toggleSelectAllQuizFocus(eligibleHeroes: eligibleHeroes)
                    return true
                }
                if token == "0" {
                    for id in targetIDs() { setStudentChoice(id, optionIndex: -1, bulk: quizBulkSelected.contains(id)) }
                    quizFocusedStudents.removeAll()
                    quizFocusedOrder.removeAll()
                    return true
                }
                let letters = ["a", "b", "c", "d", "e", "f", "g", "h"]
                let optCount = activeBankQuestion?.parts.first?.options.count ?? 0
                if let idx = letters.firstIndex(of: token), idx < optCount {
                    for id in targetIDs() { setStudentChoice(id, optionIndex: idx, bulk: quizBulkSelected.contains(id)) }
                    quizFocusedStudents.removeAll()
                    quizFocusedOrder.removeAll()
                    return true
                }
            } else {
                if token == "a" {
                    toggleSelectAllQuizFocus(eligibleHeroes: eligibleHeroes)
                    return true
                }
                if token == "d" {
                    let rightAns = activeBankQuestion?.parts.first?.answer ?? 0
                    for id in targetIDs() {
                        let isBulk = quizBulkSelected.contains(id)
                        quizSelectedCorrect.insert(id)
                        quizSelectedWrong.remove(id)
                        quizChoices[id] = rightAns
                        recordMarkOrder(id, bulk: isBulk)
                    }
                    quizFocusedStudents.removeAll()
                    quizFocusedOrder.removeAll()
                    return true
                }
                if token == "c" || token == "0" {
                    for id in targetIDs() {
                        let isBulk = quizBulkSelected.contains(id)
                        quizSelectedWrong.insert(id)
                        quizSelectedCorrect.remove(id)
                        quizChoices[id] = -1
                        recordMarkOrder(id, bulk: isBulk)
                    }
                    quizFocusedStudents.removeAll()
                    quizFocusedOrder.removeAll()
                    return true
                }
            }
            return false
        }
    }

    func submitShieldQuizWithReveal(laneIndex: Int) {
        let heroes = engine?.state.heroes.filter { hero in
            guard let st = engine?.state, st.config.mode.isTeamMode,
                  let lane = st.activeBattle?.lanes.first(where: { $0.laneIndex == laneIndex }) else { return true }
            return lane.teamIndices.contains(hero.teamIndex)
        } ?? []
        if quizContext == nil { quizContext = .bossShield(laneIndex: laneIndex) }
        submitActiveQuiz(eligibleHeroes: heroes, miniGameModel: nil)
    }

    func submitShieldQuiz(
        laneIndex: Int,
        correctIDs: [String],
        wrongIDs: [String],
        stars: Int,
        firstCorrectID: String? = nil,
        prompt: String? = nil
    ) {
        guard var eng = engine else { return }
        let bossSpecies = eng.state.activeBattle?.lanes.first(where: { $0.laneIndex == laneIndex })?.bossSpecies ?? "caveTroll"
        var pairs: [(studentID: String, correct: Bool)] = []
        pairs.append(contentsOf: correctIDs.map { ($0, true) })
        pairs.append(contentsOf: wrongIDs.map { ($0, false) })
        guard !pairs.isEmpty else {
            statusMessage = "请至少选择 1 名作答学生"
            return
        }
        let wasManual = quizIsManualPick
        let wasOral = quizOralMode

        do {
            pushUndoSnapshot()
            let outcome = try eng.resolveShieldQuiz(
                laneIndex: laneIndex,
                answers: pairs,
                stars: stars,
                catalog: catalog,
                firstCorrectID: firstCorrectID,
                prompt: prompt
            )
            engine = eng

            if outcome.shieldBroken {
                choreographer.triggerQuizShieldBreak(
                    laneIndex: laneIndex,
                    engine: eng,
                    revivedIDs: outcome.revivedStudentIDs,
                    burstDamage: outcome.totalBurstDamage
                )
                if let banner = outcome.interTeamBanner {
                    choreographer.triggerCrossTeamInterference(
                        fromLane: laneIndex,
                        toLane: outcome.interferenceToLane,
                        banner: banner
                    )
                    showToast(banner, tint: .orange)
                }
                statusMessage = "破盾碎裂 · \(outcome.totalBurstDamage) 真伤"
                clearQuizFields(closeHostDock: true)
                if let nextWaiting = eng.state.activeBattle?.lanes.first(where: \.shieldActive)?.laneIndex {
                    openShieldQuiz(forLane: nextWaiting)
                } else {
                    activeQuizLane = nil
                }
                if eng.state.activeBattle?.finished == true {
                    battleTimer?.invalidate()
                    battleTimer = nil
                    onBattleCompleted()
                } else {
                    startBattleLoops()
                }
            } else if outcome.questionPassed {
                choreographer.triggerQuizShieldCrack(laneIndex: laneIndex, gainedScore: outcome.gainedShieldScore, bossSpecies: bossSpecies)
                statusMessage = "破盾进度 \(outcome.shieldQuizScore)/\(outcome.shieldQuizTarget)"
                if !wasManual && !wasOral {
                    drawBankQuestionForQuiz(fromTab: quizFilterTab)
                } else if wasOral {
                    quizShowAnswer = false
                    clearQuizMarks()
                } else {
                    returnToQuizPicker()
                }
            } else {
                choreographer.triggerQuizShieldRebound(
                    laneIndex: laneIndex,
                    bossSpecies: bossSpecies,
                    stunnedIDs: outcome.stunnedStudentIDs
                )
                if eng.state.activeBattle?.finished == true {
                    battleTimer?.invalidate()
                    battleTimer = nil
                    clearQuizFields(closeHostDock: true)
                    onBattleCompleted()
                } else {
                    statusMessage = "护盾反击！进度保留 \(outcome.shieldQuizScore)/\(outcome.shieldQuizTarget)"
                    returnToQuizPicker()
                }
            }
            saveNow()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func submitPostBattleQuiz(
        correctIDs: [String],
        wrongIDs: [String],
        stars: Int,
        firstCorrectID: String? = nil,
        prompt: String? = nil
    ) {
        guard var eng = engine else { return }
        var pairs: [(studentID: String, correct: Bool)] = []
        pairs.append(contentsOf: correctIDs.map { ($0, true) })
        pairs.append(contentsOf: wrongIDs.map { ($0, false) })
        guard !pairs.isEmpty else {
            statusMessage = "请至少选择 1 名作答学生"
            return
        }
        let wasManual = quizIsManualPick
        let wasOral = quizOralMode
        do {
            pushUndoSnapshot()
            let outcome = try eng.resolvePostBattleQuiz(
                answers: pairs,
                stars: stars,
                catalog: catalog,
                firstCorrectID: firstCorrectID,
                prompt: prompt
            )
            engine = eng
            warmSprites()
            if outcome.thresholdReached {
                if outcome.revived {
                    pendingBattleSummary = nil
                    clearQuizFields(closeHostDock: true)
                    choreographer.syncBattleSetup(engine: eng, catalog: catalog)
                    choreographer.triggerSquadReviveBanner()
                    statusMessage = "全员满血复活！继续战斗！"
                    showToast("全员满血复活 · 狂暴续战", tint: .green)
                    startBattleLoops()
                } else {
                    refreshPendingSummaryChallenge()
                    clearQuizFields(closeHostDock: true)
                    emitLootFeedback(from: outcome.bonusEvents)
                    statusMessage = outcome.rewardSummary ?? "战后高阶加奖已解锁！"
                }
            } else {
                refreshPendingSummaryChallenge()
                if outcome.questionPassed {
                    let badges = correctIDs.map { ($0, "star.fill", "+\(AutoChessAnswerKind.quiz(stars: stars).scoreValue)", UInt32(0xFFD95A)) }
                    emitLootFeedback(from: [], compactBadges: badges)
                    statusMessage = "\(outcome.mode == .revive ? "复活" : "加奖")进度 \(outcome.accumulatedScore)/\(outcome.targetScore)"
                    if !wasManual && !wasOral {
                        drawBankQuestionForQuiz(fromTab: quizFilterTab)
                    } else if wasOral {
                        quizShowAnswer = false
                        clearQuizMarks()
                    } else {
                        returnToQuizPicker()
                    }
                } else {
                    statusMessage = "未答对，当前进度 \(outcome.accumulatedScore)/\(outcome.targetScore)"
                    returnToQuizPicker()
                }
            }
            saveNow()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Standalone Mini-Game Quiz Helper (when campaign == nil)

    func drawMiniGameQuestion() {
        let bank = QuizLibrary.shared.activeQuestions.isEmpty ? QuizLibrary.shared.questions : QuizLibrary.shared.activeQuestions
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
        wheelFlyingRewardAt = nil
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
        wheelFlyingRewardAt = nil
        rebuildWheelPool()
    }

    func setWheelTier(_ tier: AutoChessWheelTier) {
        guard !wheelSpinning else { return }
        wheelTier = tier
        wheelLastResult = nil
        wheelFlyingRewardAt = nil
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
        wheelFlyingRewardAt = nil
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
                self.pushUndoSnapshot()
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
                self.wheelFlyingRewardAt = Date()
                self.wheelSpinning = false
                self.statusMessage = "\(self.heroName(studentID)) · \(chosen.title)"
                self.emitLootFeedback(from: events)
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
            wheelFlyingRewardAt = nil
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

    /// Emits crisp animated loot showcase + slot-flight items instead of verbose explanatory text banners.
    func emitLootFeedback(
        from events: [AutoChessPrepEvent],
        compactBadges: [(studentID: String, symbol: String, label: String, tintHex: UInt32)] = [],
        originPoint: CGPoint? = nil
    ) {
        guard let eng = engine else { return }
        let heroesByID = Dictionary(uniqueKeysWithValues: eng.state.heroes.map { ($0.id, $0) })
        let now = Date()
        var queued: [AutoChessLootFlyItem] = []
        var showcaseCount = 0

        for ev in events {
            let h = heroesByID[ev.studentID]
            let hName = h?.name ?? ev.studentID
            let tIdx = h?.teamIndex ?? ev.teamIndex
            switch ev.kind {
            case .gearEquipped, .gearForged, .overflowForgeAndSynergy:
                guard let slot = ev.slot, let itemID = ev.itemID ?? h?.equipped[slot] else { continue }
                let itemName = (try? catalog.item(itemID).name) ?? ev.summary
                let rank = VoxelGearClassifier.rarityRank(for: itemID)
                let delay = Double(showcaseCount) * 0.55
                showcaseCount += 1
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID,
                    heroName: hName,
                    teamIndex: tIdx,
                    kind: .equipment(itemID: itemID, slot: slot, name: itemName, forgeLevel: ev.amount ?? 0, rarityRank: rank),
                    createdAt: now,
                    delay: delay,
                    originPoint: originPoint
                ))
            case .minionDropped, .minionMerged, .minionEnhanced:
                guard let species = ev.species else { continue }
                let slotIdx = min(2, max(0, ev.minionIndex ?? max(0, (h?.minions.count ?? 1) - 1)))
                let star = max(1, min(3, ev.star ?? 1))
                let mName = catalog.monsters.first(where: { $0.id == species })?.name ?? species
                let delay = Double(showcaseCount) * 0.55
                showcaseCount += 1
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID,
                    heroName: hName,
                    teamIndex: tIdx,
                    kind: .minion(species: species, star: star, slotIndex: slotIdx, name: mName, isMerge: ev.kind == .minionMerged),
                    createdAt: now,
                    delay: delay,
                    originPoint: originPoint
                ))
            case .heroStarUp:
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID, heroName: hName, teamIndex: tIdx,
                    kind: .compactBadge(symbol: "crown.fill", label: "升\(ev.star ?? h?.star ?? 2)★", tintHex: 0xFFD95A),
                    createdAt: now, delay: Double(showcaseCount) * 0.12
                ))
            case .heroResonanceUp:
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID, heroName: hName, teamIndex: tIdx,
                    kind: .compactBadge(symbol: "sparkles", label: "共鸣", tintHex: 0xC88CFF),
                    createdAt: now, delay: 0
                ))
            case .setActivated:
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID, heroName: hName, teamIndex: tIdx,
                    kind: .compactBadge(symbol: "seal.fill", label: "套装", tintHex: 0x62E6FF),
                    createdAt: now, delay: 0.1
                ))
            case .personalGoalCrown:
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID, heroName: hName, teamIndex: tIdx,
                    kind: .compactBadge(symbol: "crown.fill", label: "金冠", tintHex: 0xFFCC28),
                    createdAt: now, delay: 0
                ))
            case .synergyUpgraded, .wheelBlessing:
                queued.append(AutoChessLootFlyItem(
                    studentID: ev.studentID, heroName: hName, teamIndex: tIdx,
                    kind: .compactBadge(symbol: "shield.lefthalf.filled", label: "羁绊", tintHex: 0x9EF5B4),
                    createdAt: now, delay: 0
                ))
            }
        }

        for (bIdx, badge) in compactBadges.prefix(6).enumerated() {
            let h = heroesByID[badge.studentID]
            queued.append(AutoChessLootFlyItem(
                studentID: badge.studentID,
                heroName: h?.name ?? badge.studentID,
                teamIndex: h?.teamIndex ?? 0,
                kind: .compactBadge(symbol: badge.symbol, label: badge.label, tintHex: badge.tintHex),
                createdAt: now,
                delay: Double(bIdx) * 0.05
            ))
        }

        guard !queued.isEmpty else { return }
        activeLootFlies.append(contentsOf: queued)
        if activeLootFlies.count > 12 {
            activeLootFlies.removeFirst(activeLootFlies.count - 12)
        }
        for item in queued {
            let landTime = item.delay + item.duration - 0.10
            let removeTime = item.delay + item.duration + 0.55
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.1, landTime)) { [weak self] in
                self?.recentSlotLandings[item.anchorKey] = Date()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.4, removeTime)) { [weak self] in
                self?.activeLootFlies.removeAll { $0.id == item.id }
            }
        }
    }

    private func announceEvents(_ events: [AutoChessPrepEvent], fallback: String) {
        if !events.isEmpty {
            emitLootFeedback(from: events)
            statusMessage = events.first?.summary ?? fallback
        } else {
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

    private func cancelPrepItems() {
        prepWorkItems.forEach { $0.cancel() }
        prepWorkItems.removeAll()
    }

    private func stopTimersAndTransitions() {
        battleTimer?.invalidate()
        battleTimer = nil
        choreographerTimer?.invalidate()
        choreographerTimer = nil
        marchWork?.cancel()
        marchWork = nil
        autoBattleWork?.cancel()
        autoBattleWork = nil
        cancelMapSequence()
        marchActive = false
        cancelPrepItems()
        prepWaterfallActive = false
        prepWaterfallEvents = []
    }
}
