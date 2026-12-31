import Foundation
import ClassroomGameCore

// MARK: - Mode & Configuration

/// Game mode for Auto-Chess mode: solo/class-wide fixed target score or 2–3 competing teams.
public enum AutoChessMode: Codable, Equatable {
    case soloTarget(goalScore: Int, perStudentGoal: Int)
    case teams(count: Int)

    public var isTeamMode: Bool {
        if case .teams = self { return true }
        return false
    }

    public var teamCount: Int {
        switch self {
        case .soloTarget: return 1
        case .teams(let count): return min(3, max(2, count))
        }
    }
}

/// Lesson length presets driving default target score `T` and per-student goal.
public enum AutoChessLessonPreset: String, Codable, CaseIterable, Equatable {
    case short1h
    case standard2h
    case long2_5h

    public var title: String {
        switch self {
        case .short1h: return "1 小时短课"
        case .standard2h: return "1.5–2 小时标准大课"
        case .long2_5h: return "2.5 小时超级大课"
        }
    }

    public var defaultTargetScore: Int {
        switch self {
        case .short1h: return 100
        case .standard2h: return 200
        case .long2_5h: return 300
        }
    }

    public var defaultPerStudentGoal: Int {
        switch self {
        case .short1h: return 20
        case .standard2h: return 35
        case .long2_5h: return 50
        }
    }
}

/// Immutable match configuration chosen at campaign creation.
public struct AutoChessConfig: Codable, Equatable {
    public var mode: AutoChessMode
    public var targetScore: Int
    public var difficulty: GameDifficulty
    public var totalStages: Int
    public var seed: UInt64
    public var className: String?
    /// World map visual theme (nil = legacy `.meadow` for full backward compatibility).
    public var mapTheme: MeadowMapTheme? = nil
    public var resolvedMapTheme: MeadowMapTheme { mapTheme ?? .meadow }
    /// Customizable cumulative quiz score required to shatter a Boss shield (`nil` -> 12).
    public var shieldQuizTargetScore: Int? = nil
    /// Customizable cumulative quiz score required to trigger post-battle revival or bonus rewards (`nil` -> 12).
    public var postBattleQuizTargetScore: Int? = nil
    /// Customizable per-question countdown seconds during auto-drawn quizzes (`nil` -> 10s).
    public var quizQuestionSeconds: Int? = nil

    public static let shieldQuizPresets = [6, 12, 18, 24]
    public static let postBattleQuizPresets = [6, 12, 18, 24]
    public static let quizTimerPresets = [5, 10, 15, 20, 30]

    public var resolvedShieldQuizTargetScore: Int {
        min(60, max(2, shieldQuizTargetScore ?? 12))
    }

    public var resolvedPostBattleQuizTargetScore: Int {
        min(60, max(2, postBattleQuizTargetScore ?? 12))
    }

    public var resolvedQuizQuestionSeconds: Int {
        min(120, max(3, quizQuestionSeconds ?? 10))
    }

    public init(
        mode: AutoChessMode = .soloTarget(goalScore: 200, perStudentGoal: 35),
        targetScore: Int = 200,
        difficulty: GameDifficulty = .normal,
        totalStages: Int = 8,
        seed: UInt64 = 1,
        className: String? = nil,
        mapTheme: MeadowMapTheme? = nil,
        shieldQuizTargetScore: Int? = nil,
        postBattleQuizTargetScore: Int? = nil,
        quizQuestionSeconds: Int? = nil
    ) {
        let clampedTarget = min(500, max(40, targetScore))
        switch mode {
        case .soloTarget(let goal, let perStudent):
            self.mode = .soloTarget(
                goalScore: min(500, max(40, goal)),
                perStudentGoal: max(10, perStudent)
            )
            self.targetScore = min(500, max(40, goal))
        case .teams(let count):
            self.mode = .teams(count: min(3, max(2, count)))
            self.targetScore = clampedTarget
        }
        self.difficulty = difficulty
        self.totalStages = min(12, max(4, totalStages))
        self.seed = seed == 0 ? 1 : seed
        let trimmed = className?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.className = (trimmed?.isEmpty ?? true) ? nil : trimmed
        self.mapTheme = mapTheme
        self.shieldQuizTargetScore = shieldQuizTargetScore.map { min(60, max(2, $0)) }
        self.postBattleQuizTargetScore = postBattleQuizTargetScore.map { min(60, max(2, $0)) }
        self.quizQuestionSeconds = quizQuestionSeconds.map { min(120, max(3, $0)) }
    }

    private enum CodingKeys: String, CodingKey {
        case mode, targetScore, difficulty, totalStages, seed, className, mapTheme
        case shieldQuizTargetScore, postBattleQuizTargetScore, quizQuestionSeconds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decode(AutoChessMode.self, forKey: .mode)
        targetScore = try c.decode(Int.self, forKey: .targetScore)
        difficulty = try c.decode(GameDifficulty.self, forKey: .difficulty)
        totalStages = try c.decode(Int.self, forKey: .totalStages)
        seed = try c.decode(UInt64.self, forKey: .seed)
        className = try c.decodeIfPresent(String.self, forKey: .className)
        mapTheme = try c.decodeIfPresent(MeadowMapTheme.self, forKey: .mapTheme)
        shieldQuizTargetScore = try c.decodeIfPresent(Int.self, forKey: .shieldQuizTargetScore).map { min(60, max(2, $0)) }
        postBattleQuizTargetScore = try c.decodeIfPresent(Int.self, forKey: .postBattleQuizTargetScore).map { min(60, max(2, $0)) }
        quizQuestionSeconds = try c.decodeIfPresent(Int.self, forKey: .quizQuestionSeconds).map { min(120, max(3, $0)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
        try c.encode(targetScore, forKey: .targetScore)
        try c.encode(difficulty, forKey: .difficulty)
        try c.encode(totalStages, forKey: .totalStages)
        try c.encode(seed, forKey: .seed)
        try c.encodeIfPresent(className, forKey: .className)
        try c.encodeIfPresent(mapTheme, forKey: .mapTheme)
        try c.encodeIfPresent(shieldQuizTargetScore, forKey: .shieldQuizTargetScore)
        try c.encodeIfPresent(postBattleQuizTargetScore, forKey: .postBattleQuizTargetScore)
        try c.encodeIfPresent(quizQuestionSeconds, forKey: .quizQuestionSeconds)
    }

    public static func preset(
        _ preset: AutoChessLessonPreset,
        teamCount: Int = 1,
        difficulty: GameDifficulty = .normal,
        totalStages: Int = 8,
        seed: UInt64 = 1,
        className: String? = nil,
        mapTheme: MeadowMapTheme? = nil,
        shieldQuizTargetScore: Int? = nil,
        postBattleQuizTargetScore: Int? = nil,
        quizQuestionSeconds: Int? = nil
    ) -> AutoChessConfig {
        let mode: AutoChessMode = teamCount >= 2
            ? .teams(count: min(3, teamCount))
            : .soloTarget(goalScore: preset.defaultTargetScore, perStudentGoal: preset.defaultPerStudentGoal)
        return AutoChessConfig(
            mode: mode,
            targetScore: preset.defaultTargetScore,
            difficulty: difficulty,
            totalStages: totalStages,
            seed: seed,
            className: className,
            mapTheme: mapTheme,
            shieldQuizTargetScore: shieldQuizTargetScore,
            postBattleQuizTargetScore: postBattleQuizTargetScore,
            quizQuestionSeconds: quizQuestionSeconds
        )
    }
}

/// Student roster entry used to start a new Auto-Chess campaign.
public struct AutoChessStudentSetup: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var classID: String
    public var appearance: PlayerAppearance?
    public var teamIndex: Int

    public init(
        id: String,
        name: String,
        classID: String,
        appearance: PlayerAppearance? = nil,
        teamIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.classID = classID
        self.appearance = appearance
        self.teamIndex = max(0, teamIndex)
    }
}

// MARK: - Factions, Synergies & Formation

/// Five Auto-Chess factions covering all 14 hero classes and 22 monster species.
public enum AutoChessFaction: String, Codable, CaseIterable, Equatable {
    case forest
    case beast
    case flame
    case bastion
    case astral

    public var title: String {
        switch self {
        case .forest: return "森林"
        case .beast: return "野兽"
        case .flame: return "烈焰"
        case .bastion: return "铁壁"
        case .astral: return "星穹"
        }
    }

    public var icon: String {
        switch self {
        case .forest: return "🌿"
        case .beast: return "🐺"
        case .flame: return "🔥"
        case .bastion: return "🛡️"
        case .astral: return "✨"
        }
    }

    public var heroClasses: [String] {
        switch self {
        case .forest: return ["druid", "ranger", "acolyte"]
        case .beast: return ["adventurer", "scout", "windstalker"]
        case .flame: return ["dragonKnight", "elementalist", "spellblade"]
        case .bastion: return ["guardian", "paladin", "valkyrie"]
        case .astral: return ["archmage", "bard"]
        }
    }

    public var minionTiers: (t1: [String], t2: [String], t3: [String]) {
        switch self {
        case .forest:
            return (["hopShroom", "brambleSprite"], ["stingWasp"], ["mushroomKing", "thornTreant"])
        case .beast:
            return (["slime", "acornBandit", "wolf"], ["bubbleCrab"], ["frostAlphaWolf", "caveTroll"])
        case .flame:
            return (["goblinArcher", "emberLizard"], ["goblinWarlord"], ["ruinDragon"])
        case .bastion:
            return (["stoneGuardian"], ["runeKnight"], ["crystalGolem"])
        case .astral:
            return (["goblinShaman", "shadowOwl"], ["frostPhoenix"], ["eclipseBehemoth"])
        }
    }

    public var allMinionSpecies: [String] {
        let t = minionTiers
        return t.t1 + t.t2 + t.t3
    }
}

/// Synergy tier unlocked by accumulating units + synergy charges of a faction (2 / 4 / 6 / 8).
public enum AutoChessSynergyTier: Int, Codable, Comparable, CaseIterable {
    case none = 0
    case bronze = 1
    case silver = 2
    case gold = 3
    case prismatic = 4

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var threshold: Int {
        switch self {
        case .none: return 0
        case .bronze: return 2
        case .silver: return 4
        case .gold: return 6
        case .prismatic: return 8
        }
    }

    public var title: String {
        switch self {
        case .none: return "未激活"
        case .bronze: return "铜阶"
        case .silver: return "银阶"
        case .gold: return "金阶"
        case .prismatic: return "棱彩"
        }
    }

    public static func forCount(_ count: Int) -> AutoChessSynergyTier {
        if count >= 8 { return .prismatic }
        if count >= 6 { return .gold }
        if count >= 4 { return .silver }
        if count >= 2 { return .bronze }
        return .none
    }
}

/// Snapshot of a team's active faction count and synergy tier.
public struct AutoChessSynergySnapshot: Codable, Equatable {
    public var faction: AutoChessFaction
    public var unitCount: Int
    public var virtualBonus: Int
    public var totalCount: Int
    public var tier: AutoChessSynergyTier
    public var summary: String

    public init(
        faction: AutoChessFaction,
        unitCount: Int,
        virtualBonus: Int,
        totalCount: Int,
        tier: AutoChessSynergyTier,
        summary: String
    ) {
        self.faction = faction
        self.unitCount = unitCount
        self.virtualBonus = virtualBonus
        self.totalCount = totalCount
        self.tier = tier
        self.summary = summary
    }
}

/// Automatic three-row battle formation (zero manual drag).
public enum AutoChessFormationRow: String, Codable, CaseIterable, Equatable {
    case front
    case mid
    case back

    /// Human-readable Chinese label for classroom stage overlays.
    public var title: String {
        switch self {
        case .front: return "前排"
        case .mid: return "中排"
        case .back: return "后排"
        }
    }

    /// Priority used when enemies select the frontmost target (`0` = targeted first).
    public var frontPriority: Int {
        switch self {
        case .front: return 0
        case .mid: return 1
        case .back: return 2
        }
    }

    /// Initial normalized depth (`0.0` = own rear line, `1.0` = enemy edge).
    public var deployDepth: Double {
        switch self {
        case .back: return 0.10
        case .mid: return 0.24
        case .front: return 0.38
        }
    }
}

/// Real-time spatial combat motion state of a hero or minion along a battle lane.
public enum AutoChessUnitMotionState: String, Codable, Equatable {
    case holding
    case advancing
    case engaged
    case exposed
    case defeated
}

/// Persistent deterministic position & engagement telemetry for one combatant inside a lane.
public struct AutoChessUnitCombatState: Codable, Equatable {
    public var unitID: String
    public var ownerID: String
    public var teamIndex: Int
    public var isHero: Bool
    public var row: AutoChessFormationRow
    public var isMelee: Bool
    /// Normalized progress across the lane (`0.0` = friendly rear edge, `1.0` = enemy edge).
    public var depthX: Double
    /// Movement speed in normalized lane distance per second (before attack/haste bonuses).
    public var moveSpeed: Double
    /// Effective attack reach in normalized lane distance.
    public var attackRange: Double
    /// True once a melee attacker has closed inside contact reach (or a ranged unit is within firing range).
    public var engaged: Bool
    /// Accumulated closing travel since last contact; >= 0.16 primes a first-hit Charge Strike for melee units.
    public var traveledSinceContact: Double
    /// Total charge impacts executed by this unit during the current battle.
    public var chargeHitsLanded: Int
    /// Current tactical state driving both DPS modifiers and renderer animations.
    public var motion: AutoChessUnitMotionState

    public init(
        unitID: String,
        ownerID: String,
        teamIndex: Int,
        isHero: Bool,
        row: AutoChessFormationRow,
        isMelee: Bool,
        depthX: Double,
        moveSpeed: Double,
        attackRange: Double,
        engaged: Bool = false,
        traveledSinceContact: Double = 0,
        chargeHitsLanded: Int = 0,
        motion: AutoChessUnitMotionState = .holding
    ) {
        self.unitID = unitID
        self.ownerID = ownerID
        self.teamIndex = teamIndex
        self.isHero = isHero
        self.row = row
        self.isMelee = isMelee
        self.depthX = min(0.95, max(0.04, depthX))
        self.moveSpeed = max(0.05, moveSpeed)
        self.attackRange = max(0.06, attackRange)
        self.engaged = engaged
        self.traveledSinceContact = max(0, traveledSinceContact)
        self.chargeHitsLanded = max(0, chargeHitsLanded)
        self.motion = motion
    }
}

/// Emitted when a melee combatant finishes closing distance and delivers a high-impact opening Charge Strike.
public struct AutoChessChargeImpact: Equatable {
    public var laneIndex: Int
    public var unitID: String
    public var ownerID: String
    public var damage: Int
    public var isBoss: Bool

    public init(laneIndex: Int, unitID: String, ownerID: String, damage: Int, isBoss: Bool) {
        self.laneIndex = laneIndex
        self.unitID = unitID
        self.ownerID = ownerID
        self.damage = damage
        self.isBoss = isBoss
    }
}

// MARK: - Heroes, Minions & Equipment

/// A pixel minion owned by a student, occupying one of their 3 minion slots.
public struct AutoChessMinion: Codable, Equatable, Identifiable {
    public var id: UUID
    public var ownerID: String
    public var species: String
    public var faction: AutoChessFaction
    public var tier: Int
    public var star: Int
    public var enhanceLevel: Int

    public init(
        id: UUID = UUID(),
        ownerID: String,
        species: String,
        faction: AutoChessFaction,
        tier: Int,
        star: Int = 1,
        enhanceLevel: Int = 0
    ) {
        self.id = id
        self.ownerID = ownerID
        self.species = species
        self.faction = faction
        self.tier = min(3, max(1, tier))
        self.star = min(3, max(1, star))
        self.enhanceLevel = max(0, enhanceLevel)
    }

    /// Relative strength score for choosing the top 2 visible minions in 3-team lanes.
    public var powerRank: Int {
        star * 100 + tier * 20 + enhanceLevel
    }
}

/// One student's persistent Auto-Chess hero and minion squad.
public struct AutoChessHero: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var classID: String
    public var appearance: PlayerAppearance?
    public var teamIndex: Int
    public var personalScore: Int
    public var xp: Int
    public var xpFraction: Double
    public var star: Int
    public var resonance: Int
    public var batteries: Int
    public var eggProgress: Double
    public var answerCount: Int
    public var equipped: [ItemSlot: String]
    public var forgeLevels: [ItemSlot: Int]
    public var minions: [AutoChessMinion]
    public var reachedPersonalGoal: Bool
    public var rageMark: Bool
    /// Number of classwide rounds where this student answered first correctly (首答). Optional for old save compatibility.
    public var firstCorrectCount: Int?
    /// Per-question prompt count for first-correct answers (首答). Optional for old save compatibility.
    public var firstCorrectPrompts: [String: Int]?

    public init(
        id: String,
        name: String,
        classID: String,
        appearance: PlayerAppearance? = nil,
        teamIndex: Int = 0,
        personalScore: Int = 0,
        xp: Int = 0,
        xpFraction: Double = 0,
        star: Int = 1,
        resonance: Int = 0,
        batteries: Int = 0,
        eggProgress: Double = 0,
        answerCount: Int = 0,
        equipped: [ItemSlot: String] = [:],
        forgeLevels: [ItemSlot: Int] = [:],
        minions: [AutoChessMinion] = [],
        reachedPersonalGoal: Bool = false,
        rageMark: Bool = false,
        firstCorrectCount: Int? = nil,
        firstCorrectPrompts: [String: Int]? = nil
    ) {
        self.id = id
        self.name = name
        self.classID = classID
        self.appearance = appearance
        self.teamIndex = max(0, teamIndex)
        self.personalScore = max(0, personalScore)
        self.xp = max(0, xp)
        self.xpFraction = max(0, xpFraction)
        self.star = min(5, max(1, star))
        self.resonance = max(0, resonance)
        self.batteries = min(3, max(0, batteries))
        self.eggProgress = max(0, eggProgress)
        self.answerCount = max(0, answerCount)
        self.equipped = equipped
        self.forgeLevels = forgeLevels
        self.minions = minions
        self.reachedPersonalGoal = reachedPersonalGoal
        self.rageMark = rageMark
        self.firstCorrectCount = firstCorrectCount
        self.firstCorrectPrompts = firstCorrectPrompts
    }

    /// Minions selected for visual rendering (`limit: 2` in 3-team mode, `limit: 3` otherwise).
    public func visibleMinions(limit: Int = 3) -> [AutoChessMinion] {
        guard limit > 0 else { return [] }
        if minions.count <= limit { return minions }
        return Array(minions.sorted {
            if $0.powerRank != $1.powerRank { return $0.powerRank > $1.powerRank }
            return $0.id.uuidString < $1.id.uuidString
        }.prefix(limit))
    }
}

/// Computed combat statistics for a student's hero in battle.
public struct AutoChessHeroCombatStats: Equatable {
    public var maxHP: Int
    public var attack: Int
    public var shieldBreakPower: Int
    public var startShield: Int
    public var activeSetIDs: [String]
    public var row: AutoChessFormationRow
    public var isMelee: Bool
    public var moveSpeed: Double
    public var attackRange: Double
    /// Fractional incoming damage reduction (e.g., 0.15 for frontline tanks, 0.06 for mid melee skirmishers).
    public var armorMitigation: Double
    /// Attack multiplier applied once a melee unit closes into real contact (compensates approach travel time).
    public var engagedAttackMultiplier: Double
    /// Bonus attack speed fraction from skirmisher/formation role.
    public var roleSpeedBonus: Double
}

/// Computed combat statistics for a pixel minion in battle.
public struct AutoChessMinionCombatStats: Equatable {
    public var maxHP: Int
    public var attack: Int
    public var shieldBreakPower: Int
    public var row: AutoChessFormationRow
    public var isMelee: Bool
    public var moveSpeed: Double
    public var attackRange: Double
    public var armorMitigation: Double
    public var engagedAttackMultiplier: Double
    public var roleSpeedBonus: Double
}

// MARK: - Blessings, Prize Wheel & Prep Queue

/// Team-wide blessings awarded by the silver/gold/astral intermission prize wheel.
public enum AutoChessTeamBlessing: String, Codable, Equatable, CaseIterable {
    case silverAttackSpeed
    case silverShield
    case goldLightningChain
    case goldAnswerSlime
    case goldCritSplash
    case prismaticDoubleUlt
    case prismaticAwakenNextBattle

    public var title: String {
        switch self {
        case .silverAttackSpeed: return "银色祝福 · 疾风攻速+15%"
        case .silverShield: return "银色祝福 · 圣盾护体+15%"
        case .goldLightningChain: return "金色祝福 · 攻击附带闪电链"
        case .goldAnswerSlime: return "金色祝福 · 答对召唤跟班加速"
        case .goldCritSplash: return "金色祝福 · 暴击溅射"
        case .prismaticDoubleUlt: return "棱彩祝福 · 全军双发大招"
        case .prismaticAwakenNextBattle: return "棱彩祝福 · 全体满星觉醒 1 场"
        }
    }
}

/// Four-tier intermission prize wheel matching the existing shop wheel tiers.
public enum AutoChessWheelTier: Int, Codable, CaseIterable, Equatable {
    case bronze = 0
    case silver = 1
    case gold = 2
    case astral = 3

    public var title: String {
        switch self {
        case .bronze: return "铜档"
        case .silver: return "银档"
        case .gold: return "金档"
        case .astral: return "星穹档"
        }
    }
}

/// Specific reward rolled from the four-tier Auto-Chess prize wheel.
public enum AutoChessWheelRewardKind: Codable, Equatable {
    case score(Int)
    case minion(species: String, star: Int)
    case weaponForge(Int)
    case batteries(Int)
    case equipment(itemID: String)
    case heroStarBoost
    case teamBlessing(AutoChessTeamBlessing)
}

/// Weighted entry in a wheel tier pool.
public struct AutoChessWheelPoolEntry: Equatable {
    public var title: String
    public var weight: Int
    public var kind: AutoChessWheelRewardKind

    public init(title: String, weight: Int, kind: AutoChessWheelRewardKind) {
        self.title = title
        self.weight = weight
        self.kind = kind
    }
}

/// Deterministic outcome after spinning the intermission wheel for a specific student.
public struct AutoChessWheelResult: Codable, Equatable {
    public var studentID: String
    public var tier: AutoChessWheelTier
    public var title: String
    public var reward: AutoChessWheelRewardKind
    public var prepEvents: [AutoChessPrepEvent]

    public init(
        studentID: String,
        tier: AutoChessWheelTier,
        title: String,
        reward: AutoChessWheelRewardKind,
        prepEvents: [AutoChessPrepEvent]
    ) {
        self.studentID = studentID
        self.tier = tier
        self.title = title
        self.reward = reward
        self.prepEvents = prepEvents
    }
}

/// Queued visual presentation events played during the 5-second pre-battle waterfall.
public struct AutoChessPrepEvent: Codable, Equatable, Identifiable, Sendable {
    public enum PrepPhase: Int, Codable, Comparable, Sendable {
        case drop = 0
        case evolve = 1
        case gearAndSynergy = 2

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public enum Kind: String, Codable, Equatable, Sendable {
        case minionDropped
        case minionMerged
        case minionEnhanced
        case overflowForgeAndSynergy
        case heroStarUp
        case heroResonanceUp
        case gearEquipped
        case gearForged
        case setActivated
        case synergyUpgraded
        case wheelBlessing
        case personalGoalCrown
    }

    public var id: UUID
    public var phase: PrepPhase
    public var studentID: String
    public var teamIndex: Int
    public var kind: Kind
    public var summary: String
    /// Structured loot metadata for animated showcase & exact slot landing (nil on legacy saves).
    public var itemID: String?
    public var slot: ItemSlot?
    public var species: String?
    public var star: Int?
    public var minionIndex: Int?
    public var amount: Int?

    public init(
        id: UUID = UUID(),
        phase: PrepPhase,
        studentID: String,
        teamIndex: Int,
        kind: Kind,
        summary: String,
        itemID: String? = nil,
        slot: ItemSlot? = nil,
        species: String? = nil,
        star: Int? = nil,
        minionIndex: Int? = nil,
        amount: Int? = nil
    ) {
        self.id = id
        self.phase = phase
        self.studentID = studentID
        self.teamIndex = teamIndex
        self.kind = kind
        self.summary = summary
        self.itemID = itemID
        self.slot = slot
        self.species = species
        self.star = star
        self.minionIndex = minionIndex
        self.amount = amount
    }
}

// MARK: - Answers & Mini-Game Reward Ingestion

/// Classroom answer source during picture-book lecture or battle quiz.
public enum AutoChessAnswerKind: Codable, Equatable {
    case bookPraise
    case bookHighlight
    case quiz(stars: Int)

    public var scoreValue: Int {
        switch self {
        case .bookPraise: return 1
        case .bookHighlight: return 2
        case .quiz(let stars):
            switch min(3, max(1, stars)) {
            case 1: return 2
            case 2: return 3
            default: return 5
            }
        }
    }

    public var xpValue: Int {
        switch self {
        case .bookPraise: return 1
        case .bookHighlight: return 2
        case .quiz(let stars): return min(3, max(1, stars))
        }
    }

    public var batteryGain: Int {
        switch self {
        case .bookPraise: return 0
        case .bookHighlight: return 1
        case .quiz(let stars): return stars >= 2 ? 1 : 0
        }
    }
}

/// Extra score and resources awarded to the first individually correct student in an Auto-Chess classwide round (首答).
public enum AutoChessFirstCorrectBonus {
    public static let score = 1
    public static let battery = 1
    public static let xp = 1
}

/// Unified reward events emitted by the 5 existing mini-games (and Monster Brawl).
public enum AutoChessMiniGameReward: Codable, Equatable {
    case memoryPair(studentID: String)
    case raceStep(studentID: String, hitGift: Bool, finished: Bool)
    case arenaWin(studentID: String, streak: Int)
    case bossOrCampAnswer(studentID: String, stars: Int)
    case bossOrCampClear(studentIDs: [String], winnerIDs: [String])
    case brawlPlacement(ranking: [String])
}

// MARK: - Battle State & Quiz Shield Resolution

/// Three battle layouts supported by Auto-Chess stages.
public enum AutoChessBattleKind: String, Codable, Equatable {
    case standardWave
    case teamShowdown
    case finalBoss
}

/// Per-hero live vitals inside an Auto-Chess battle lane.
public struct AutoChessHeroBattleVital: Codable, Equatable {
    public var hp: Int
    public var maxHP: Int
    public var shield: Int
    public var alive: Bool
    public var rageMark: Bool

    public init(hp: Int, maxHP: Int, shield: Int, alive: Bool = true, rageMark: Bool = false) {
        self.hp = max(0, hp)
        self.maxHP = max(1, maxHP)
        self.shield = max(0, shield)
        self.alive = alive && self.hp > 0
        self.rageMark = rageMark
    }
}

/// One battle lane (single lane in solo/showdown/finalBoss; 2–3 lanes in team wave stages).
public struct AutoChessLaneBattle: Codable, Equatable, Identifiable {
    public var id: Int { laneIndex }
    public var laneIndex: Int
    public var teamIndices: [Int]
    public var waveIndex: Int
    public var totalWaves: Int
    public var mobHP: Int
    public var mobMaxHP: Int
    public var bossSpecies: String
    public var bossName: String
    public var bossHP: Int
    public var bossMaxHP: Int
    public var shieldThresholds: [Double]
    public var triggeredShields: Int
    public var shieldActive: Bool
    public var shieldHP: Int
    public var shieldMaxHP: Int
    /// Cumulative quiz score earned toward shattering the active Boss shield.
    public var shieldQuizScore: Int
    /// Target cumulative quiz score required to shatter the active Boss shield.
    public var shieldQuizTarget: Int
    public var heroVitals: [String: AutoChessHeroBattleVital]
    public var minionHP: [UUID: Int]
    public var damageByTeam: [Int: Int]
    public var highlightScoreAwarded: Int
    public var completed: Bool
    public var failed: Bool
    public var moraleBoostRemaining: Double
    public var clearedMobs: Bool
    /// Normalized leading horizontal depth of the active mob wave or Boss (`0.0` = friendly rear, `1.0` = enemy edge).
    public var enemyFrontX: Double
    /// True while at least one alive melee combatant is physically engaged holding back the enemy line.
    public var frontlineHolding: Bool
    /// Per-unit spatial state keyed by hero `id` or minion `id.uuidString`.
    public var unitPositions: [String: AutoChessUnitCombatState]
    /// Maximum HP snapshot for minions deployed in this lane (used for damage bars & shield-break rallies).
    public var minionMaxHP: [UUID: Int]
    /// Internal elapsed accumulator for periodic Forest synergy combat regeneration.
    public var forestRegenAccumulator: Double
    /// Fractional friendly damage carry across sub-second battle ticks (never fires while DPS is 0).
    public var pendingLaneDamage: Double
    /// Fractional enemy retaliation damage carry across sub-second battle ticks.
    public var pendingRetaliationDamage: Double
    /// Remaining duration (seconds) of rival Frost Freeze gadget chill (`-28%` move & attack speed).
    public var chillRemaining: Double
    /// Remaining duration (seconds) of Giant Potion buff (`+35%` DPS & `1.36×` frontline visual scale).
    public var giantBoostRemaining: Double
    /// Progress (`0.0...1.0`) toward knocking a flying monster across the divider into a rival lane.
    public var knockoutMeter: Double
    /// Count of flung enemy monsters already received during this battle (soft-capped for crisp pacing).
    public var incomingFlungCount: Int

    /// Combined completion fraction (`0.0...1.0`) across mob waves (40%) and Boss HP (60%) for live team race bars.
    public var progressFraction: Double {
        if completed { return 1.0 }
        let mobPart: Double
        if clearedMobs || mobHP <= 0 {
            mobPart = 1.0
        } else {
            let waves = Double(max(1, totalWaves))
            let completedWaves = Double(max(0, waveIndex - 1))
            let curFrac = 1.0 - Double(max(0, mobHP)) / Double(max(1, mobMaxHP))
            mobPart = min(1.0, max(0.0, (completedWaves + curFrac) / waves))
        }
        let bossPart = 1.0 - Double(max(0, bossHP)) / Double(max(1, bossMaxHP))
        return min(1.0, max(0.0, mobPart * 0.40 + bossPart * 0.60))
    }

    public init(
        laneIndex: Int,
        teamIndices: [Int],
        waveIndex: Int,
        totalWaves: Int,
        mobHP: Int,
        mobMaxHP: Int,
        bossSpecies: String,
        bossName: String,
        bossHP: Int,
        bossMaxHP: Int,
        shieldThresholds: [Double],
        triggeredShields: Int = 0,
        shieldActive: Bool = false,
        shieldHP: Int = 0,
        shieldMaxHP: Int = 0,
        shieldQuizScore: Int = 0,
        shieldQuizTarget: Int = 12,
        heroVitals: [String: AutoChessHeroBattleVital],
        minionHP: [UUID: Int],
        damageByTeam: [Int: Int] = [:],
        highlightScoreAwarded: Int = 0,
        completed: Bool = false,
        failed: Bool = false,
        moraleBoostRemaining: Double = 0,
        clearedMobs: Bool = false,
        enemyFrontX: Double = 0.90,
        frontlineHolding: Bool = false,
        unitPositions: [String: AutoChessUnitCombatState] = [:],
        minionMaxHP: [UUID: Int] = [:],
        forestRegenAccumulator: Double = 0,
        pendingLaneDamage: Double = 0,
        pendingRetaliationDamage: Double = 0,
        chillRemaining: Double = 0,
        giantBoostRemaining: Double = 0,
        knockoutMeter: Double = 0,
        incomingFlungCount: Int = 0
    ) {
        self.laneIndex = laneIndex
        self.teamIndices = teamIndices
        self.waveIndex = waveIndex
        self.totalWaves = totalWaves
        self.mobHP = mobHP
        self.mobMaxHP = mobMaxHP
        self.bossSpecies = bossSpecies
        self.bossName = bossName
        self.bossHP = bossHP
        self.bossMaxHP = bossMaxHP
        self.shieldThresholds = shieldThresholds
        self.triggeredShields = triggeredShields
        self.shieldActive = shieldActive
        self.shieldHP = shieldHP
        self.shieldMaxHP = shieldMaxHP
        self.shieldQuizScore = max(0, shieldQuizScore)
        self.shieldQuizTarget = min(60, max(2, shieldQuizTarget))
        self.heroVitals = heroVitals
        self.minionHP = minionHP
        self.damageByTeam = damageByTeam
        self.highlightScoreAwarded = highlightScoreAwarded
        self.completed = completed
        self.failed = failed
        self.moraleBoostRemaining = moraleBoostRemaining
        self.clearedMobs = clearedMobs
        self.enemyFrontX = min(0.95, max(0.14, enemyFrontX))
        self.frontlineHolding = frontlineHolding
        self.unitPositions = unitPositions
        self.minionMaxHP = minionMaxHP
        self.forestRegenAccumulator = max(0, forestRegenAccumulator)
        self.pendingLaneDamage = max(0, pendingLaneDamage)
        self.pendingRetaliationDamage = max(0, pendingRetaliationDamage)
        self.chillRemaining = max(0, chillRemaining)
        self.giantBoostRemaining = max(0, giantBoostRemaining)
        self.knockoutMeter = max(0, knockoutMeter)
        self.incomingFlungCount = max(0, incomingFlungCount)
    }

    private enum CodingKeys: String, CodingKey {
        case laneIndex, teamIndices, waveIndex, totalWaves, mobHP, mobMaxHP
        case bossSpecies, bossName, bossHP, bossMaxHP, shieldThresholds
        case triggeredShields, shieldActive, shieldHP, shieldMaxHP
        case shieldQuizScore, shieldQuizTarget
        case heroVitals, minionHP, damageByTeam, highlightScoreAwarded
        case completed, failed, moraleBoostRemaining, clearedMobs
        case enemyFrontX, frontlineHolding, unitPositions, minionMaxHP, forestRegenAccumulator
        case pendingLaneDamage, pendingRetaliationDamage
        case chillRemaining, giantBoostRemaining, knockoutMeter, incomingFlungCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        laneIndex = try c.decode(Int.self, forKey: .laneIndex)
        teamIndices = try c.decode([Int].self, forKey: .teamIndices)
        waveIndex = try c.decode(Int.self, forKey: .waveIndex)
        totalWaves = try c.decode(Int.self, forKey: .totalWaves)
        mobHP = try c.decode(Int.self, forKey: .mobHP)
        mobMaxHP = try c.decode(Int.self, forKey: .mobMaxHP)
        bossSpecies = try c.decode(String.self, forKey: .bossSpecies)
        bossName = try c.decode(String.self, forKey: .bossName)
        bossHP = try c.decode(Int.self, forKey: .bossHP)
        bossMaxHP = try c.decode(Int.self, forKey: .bossMaxHP)
        shieldThresholds = try c.decode([Double].self, forKey: .shieldThresholds)
        triggeredShields = try c.decode(Int.self, forKey: .triggeredShields)
        shieldActive = try c.decode(Bool.self, forKey: .shieldActive)
        shieldHP = try c.decode(Int.self, forKey: .shieldHP)
        shieldMaxHP = try c.decode(Int.self, forKey: .shieldMaxHP)
        shieldQuizScore = try c.decodeIfPresent(Int.self, forKey: .shieldQuizScore) ?? 0
        shieldQuizTarget = min(60, max(2, try c.decodeIfPresent(Int.self, forKey: .shieldQuizTarget) ?? 12))
        heroVitals = try c.decode([String: AutoChessHeroBattleVital].self, forKey: .heroVitals)
        minionHP = try c.decode([UUID: Int].self, forKey: .minionHP)
        damageByTeam = try c.decode([Int: Int].self, forKey: .damageByTeam)
        highlightScoreAwarded = try c.decode(Int.self, forKey: .highlightScoreAwarded)
        completed = try c.decode(Bool.self, forKey: .completed)
        failed = try c.decode(Bool.self, forKey: .failed)
        moraleBoostRemaining = try c.decodeIfPresent(Double.self, forKey: .moraleBoostRemaining) ?? 0
        clearedMobs = try c.decodeIfPresent(Bool.self, forKey: .clearedMobs) ?? (mobHP <= 0)
        enemyFrontX = try c.decodeIfPresent(Double.self, forKey: .enemyFrontX) ?? (mobHP > 0 ? 0.90 : 0.86)
        frontlineHolding = try c.decodeIfPresent(Bool.self, forKey: .frontlineHolding) ?? false
        unitPositions = try c.decodeIfPresent([String: AutoChessUnitCombatState].self, forKey: .unitPositions) ?? [:]
        minionMaxHP = try c.decodeIfPresent([UUID: Int].self, forKey: .minionMaxHP) ?? minionHP
        forestRegenAccumulator = try c.decodeIfPresent(Double.self, forKey: .forestRegenAccumulator) ?? 0
        pendingLaneDamage = try c.decodeIfPresent(Double.self, forKey: .pendingLaneDamage) ?? 0
        pendingRetaliationDamage = try c.decodeIfPresent(Double.self, forKey: .pendingRetaliationDamage) ?? 0
        chillRemaining = try c.decodeIfPresent(Double.self, forKey: .chillRemaining) ?? 0
        giantBoostRemaining = try c.decodeIfPresent(Double.self, forKey: .giantBoostRemaining) ?? 0
        knockoutMeter = try c.decodeIfPresent(Double.self, forKey: .knockoutMeter) ?? 0
        incomingFlungCount = try c.decodeIfPresent(Int.self, forKey: .incomingFlungCount) ?? 0
    }
}

/// Whimsical cross-arena gadgets released from the shared dividing-border mystery crate (or teacher hype bar).
public enum AutoChessGadgetKind: String, Codable, CaseIterable, Equatable {
    case prankBomb
    case frostFreeze
    case giantPotion
    case tailwindDrum
    case candySwapHeal

    public var title: String {
        switch self {
        case .prankBomb: return "弹跳捣蛋炸弹"
        case .frostFreeze: return "寒冰冻冻弹"
        case .giantPotion: return "超级巨化糖"
        case .tailwindDrum: return "疾风顺风鼓"
        case .candySwapHeal: return "奇趣分享糖罐"
        }
    }

    public var icon: String {
        switch self {
        case .prankBomb: return "🧨"
        case .frostFreeze: return "🧊"
        case .giantPotion: return "🍄"
        case .tailwindDrum: return "💨"
        case .candySwapHeal: return "🍯"
        }
    }

    /// Matching bundled pixel item icon asset inside `Assets.xcassets`.
    public var spriteName: String {
        switch self {
        case .prankBomb: return "MiniGameBrawlItemBomb"
        case .frostFreeze: return "MiniGameBrawlItemShield"
        case .giantPotion: return "MiniGameBrawlItemGiant"
        case .tailwindDrum: return "MiniGameBrawlItemHaste"
        case .candySwapHeal: return "MiniGameBrawlItemHeal"
        }
    }

    /// True when the gadget launches across the divider to prank a rival lane.
    public var targetsRival: Bool {
        self == .prankBomb || self == .frostFreeze
    }
}

/// Concrete barrier-breaking interaction emitted between neighboring team lanes.
public enum AutoChessCrossLaneEventKind: Codable, Equatable {
    case flungMob(species: String, bonusHP: Int)
    case gadget(AutoChessGadgetKind)
}

/// Deterministic event record fired when a monster vaults across the team divider or a border gadget triggers.
public struct AutoChessCrossLaneEvent: Codable, Equatable, Identifiable {
    public var id: UUID
    public var kind: AutoChessCrossLaneEventKind
    public var fromLane: Int
    public var toLane: Int
    /// Visual divider index crossed (`0` = center midline in 2-team or red|blue in 3-team; `1` = blue|yellow in 3-team).
    public var dividerIndex: Int
    public var banner: String
    public var fromCrate: Bool

    public init(
        id: UUID = UUID(),
        kind: AutoChessCrossLaneEventKind,
        fromLane: Int,
        toLane: Int,
        dividerIndex: Int,
        banner: String,
        fromCrate: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.fromLane = fromLane
        self.toLane = toLane
        self.dividerIndex = dividerIndex
        self.banner = banner
        self.fromCrate = fromCrate
    }
}

/// Shared mystery crate perched directly on the team divider; adjacent teams race damage output to crack it open.
public struct AutoChessBorderCrate: Codable, Equatable, Identifiable {
    public var id: UUID
    public var dividerIndex: Int
    public var contenderLanes: [Int]
    public var damageProgress: [Int: Int]
    public var goalDamage: Int
    public var spawnedAtElapsed: Double

    public init(
        id: UUID = UUID(),
        dividerIndex: Int,
        contenderLanes: [Int],
        damageProgress: [Int: Int] = [:],
        goalDamage: Int,
        spawnedAtElapsed: Double
    ) {
        self.id = id
        self.dividerIndex = dividerIndex
        self.contenderLanes = contenderLanes
        self.damageProgress = damageProgress
        self.goalDamage = max(12, goalDamage)
        self.spawnedAtElapsed = spawnedAtElapsed
    }

    public func progressFraction(forLane laneIndex: Int) -> Double {
        min(1.0, max(0.0, Double(damageProgress[laneIndex, default: 0]) / Double(max(1, goalDamage))))
    }
}

/// Per-student combat statistics accumulated over a single stage battle for post-battle MVP summaries.
public struct AutoChessHeroBattleStats: Codable, Equatable, Identifiable {
    public var id: String { studentID }
    public var studentID: String
    public var heroDamage: Int
    public var minionDamage: Int
    public var shieldBreakDamage: Int
    public var damageTaken: Int
    public var shieldAbsorbed: Int
    public var healingDone: Int
    public var chargeHits: Int
    public var quizCorrect: Int
    public var quizAnswered: Int

    public var totalDamage: Int { heroDamage + minionDamage + shieldBreakDamage }

    public init(
        studentID: String,
        heroDamage: Int = 0,
        minionDamage: Int = 0,
        shieldBreakDamage: Int = 0,
        damageTaken: Int = 0,
        shieldAbsorbed: Int = 0,
        healingDone: Int = 0,
        chargeHits: Int = 0,
        quizCorrect: Int = 0,
        quizAnswered: Int = 0
    ) {
        self.studentID = studentID
        self.heroDamage = heroDamage
        self.minionDamage = minionDamage
        self.shieldBreakDamage = shieldBreakDamage
        self.damageTaken = damageTaken
        self.shieldAbsorbed = shieldAbsorbed
        self.healingDone = healingDone
        self.chargeHits = chargeHits
        self.quizCorrect = quizCorrect
        self.quizAnswered = quizAnswered
    }
}

/// Mode driving a post-battle quiz progress challenge (revive on defeat, bonus rewards on victory).
public enum AutoChessPostBattleQuizMode: String, Codable, Hashable, Sendable {
    case revive
    case bonusReward
}

/// Reward tier granted when finishing a post-battle victory bonus-reward quiz bar.
public enum AutoChessPostBattleRewardTier: Int, Codable, Hashable, Sendable {
    case light = 1
    case standard = 2
    case grand = 3
    case mythic = 4

    public var title: String {
        switch self {
        case .light: return "轻享加奖"
        case .standard: return "进阶宝箱"
        case .grand: return "传说礼遇"
        case .mythic: return "星穹大捷"
        }
    }

    public var rewardPreview: String {
        switch self {
        case .light: return "精良装备 + 全员锻造+1 +2分"
        case .standard: return "史诗装备 + 2★跟班 + 全员+3分"
        case .grand: return "2件传说装 + 2★战将 + 全员+4分"
        case .mythic: return "2件星穹神装 + 3★王牌 + 全员+5分"
        }
    }
}

/// Persistent state for post-battle revival or bonus-reward quiz progress bar.
public struct AutoChessPostBattleChallenge: Codable, Equatable, Sendable {
    public var mode: AutoChessPostBattleQuizMode
    public var accumulatedScore: Int
    public var targetScore: Int
    public var completed: Bool
    public var questionsAnswered: Int
    public var rewardSummary: String?

    public var progressFraction: Double {
        min(1.0, max(0.0, Double(accumulatedScore) / Double(max(1, targetScore))))
    }

    public var remainingScore: Int {
        max(0, targetScore - accumulatedScore)
    }

    public var rewardTier: AutoChessPostBattleRewardTier {
        if targetScore <= 8 { return .light }
        if targetScore <= 14 { return .standard }
        if targetScore <= 19 { return .grand }
        return .mythic
    }

    public init(
        mode: AutoChessPostBattleQuizMode,
        accumulatedScore: Int = 0,
        targetScore: Int = 12,
        completed: Bool = false,
        questionsAnswered: Int = 0,
        rewardSummary: String? = nil
    ) {
        self.mode = mode
        self.accumulatedScore = max(0, accumulatedScore)
        self.targetScore = min(60, max(2, targetScore))
        self.completed = completed
        self.questionsAnswered = max(0, questionsAnswered)
        self.rewardSummary = rewardSummary
    }
}

/// Outcome returned after resolving one round of post-battle revival or bonus-reward quiz.
public struct AutoChessPostBattleQuizOutcome: Equatable, Sendable {
    public var mode: AutoChessPostBattleQuizMode
    public var questionPassed: Bool
    public var gainedScore: Int
    public var accumulatedScore: Int
    public var targetScore: Int
    public var thresholdReached: Bool
    public var revived: Bool
    public var bonusEvents: [AutoChessPrepEvent]
    public var scoreAwards: [String: Int]
    public var rewardSummary: String?
    public var firstCorrectStudentID: String?

    public init(
        mode: AutoChessPostBattleQuizMode,
        questionPassed: Bool,
        gainedScore: Int,
        accumulatedScore: Int,
        targetScore: Int,
        thresholdReached: Bool,
        revived: Bool,
        bonusEvents: [AutoChessPrepEvent] = [],
        scoreAwards: [String: Int] = [:],
        rewardSummary: String? = nil,
        firstCorrectStudentID: String? = nil
    ) {
        self.mode = mode
        self.questionPassed = questionPassed
        self.gainedScore = gainedScore
        self.accumulatedScore = accumulatedScore
        self.targetScore = targetScore
        self.thresholdReached = thresholdReached
        self.revived = revived
        self.bonusEvents = bonusEvents
        self.scoreAwards = scoreAwards
        self.rewardSummary = rewardSummary
        self.firstCorrectStudentID = firstCorrectStudentID
    }
}

/// Complete active battle snapshot persisted across picture-book round-trips and saves.
public struct AutoChessBattleState: Codable, Equatable {
    public var stage: Int
    public var kind: AutoChessBattleKind
    public var elapsed: Double
    public var lanes: [AutoChessLaneBattle]
    public var finished: Bool
    public var winningTeamIndex: Int?
    public var timeLimit: Double
    public var timeRemaining: Double
    public var clearGrade: String?
    public var timeBonusPoints: [Int: Int]
    public var firstMobClearTeam: Int?
    public var firstShieldBreakTeam: Int?
    public var firstFinishTeam: Int?
    public var interTeamEvents: [String]
    public var timedOut: Bool
    /// True when battle ended in defeat (timeout or squad wipe) and awaits revive quiz or abandonment.
    public var defeated: Bool
    /// Optional post-battle quiz challenge bar (revive on defeat, bonus rewards on victory).
    public var postBattleChallenge: AutoChessPostBattleChallenge?
    /// Active mystery crate perched astride the team dividing border in 2/3-team standard waves.
    public var activeBorderCrate: AutoChessBorderCrate?
    /// Elapsed battle time (seconds) when the next border mystery crate drops onto a divider.
    public var nextBorderCrateAt: Double
    /// Rotates which divider receives the next crate in 3-team column mode (`0` or `1`).
    public var nextCrateDividerCursor: Int
    /// Cumulative barrier-breaking interactions fired during this stage.
    public var totalCrossLaneEvents: Int
    /// Per-student damage, tanking, healing & shield-break telemetry for post-battle summary.
    public var heroStats: [String: AutoChessHeroBattleStats]

    public init(
        stage: Int,
        kind: AutoChessBattleKind,
        elapsed: Double = 0,
        lanes: [AutoChessLaneBattle],
        finished: Bool = false,
        winningTeamIndex: Int? = nil,
        timeLimit: Double = 60,
        timeRemaining: Double? = nil,
        clearGrade: String? = nil,
        timeBonusPoints: [Int: Int] = [:],
        firstMobClearTeam: Int? = nil,
        firstShieldBreakTeam: Int? = nil,
        firstFinishTeam: Int? = nil,
        interTeamEvents: [String] = [],
        timedOut: Bool = false,
        defeated: Bool = false,
        postBattleChallenge: AutoChessPostBattleChallenge? = nil,
        activeBorderCrate: AutoChessBorderCrate? = nil,
        nextBorderCrateAt: Double = 3.5,
        nextCrateDividerCursor: Int = 0,
        totalCrossLaneEvents: Int = 0,
        heroStats: [String: AutoChessHeroBattleStats] = [:]
    ) {
        self.stage = stage
        self.kind = kind
        self.elapsed = elapsed
        self.lanes = lanes
        self.finished = finished
        self.winningTeamIndex = winningTeamIndex
        self.timeLimit = timeLimit
        self.timeRemaining = timeRemaining ?? timeLimit
        self.clearGrade = clearGrade
        self.timeBonusPoints = timeBonusPoints
        self.firstMobClearTeam = firstMobClearTeam
        self.firstShieldBreakTeam = firstShieldBreakTeam
        self.firstFinishTeam = firstFinishTeam
        self.interTeamEvents = interTeamEvents
        self.timedOut = timedOut
        self.defeated = defeated
        self.postBattleChallenge = postBattleChallenge
        self.activeBorderCrate = activeBorderCrate
        self.nextBorderCrateAt = nextBorderCrateAt
        self.nextCrateDividerCursor = nextCrateDividerCursor
        self.totalCrossLaneEvents = totalCrossLaneEvents
        self.heroStats = heroStats
    }

    private enum CodingKeys: String, CodingKey {
        case stage, kind, elapsed, lanes, finished, winningTeamIndex
        case timeLimit, timeRemaining, clearGrade, timeBonusPoints
        case firstMobClearTeam, firstShieldBreakTeam, firstFinishTeam
        case interTeamEvents, timedOut, defeated, postBattleChallenge
        case activeBorderCrate, nextBorderCrateAt, nextCrateDividerCursor, totalCrossLaneEvents
        case heroStats
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stage = try c.decode(Int.self, forKey: .stage)
        kind = try c.decode(AutoChessBattleKind.self, forKey: .kind)
        elapsed = try c.decode(Double.self, forKey: .elapsed)
        lanes = try c.decode([AutoChessLaneBattle].self, forKey: .lanes)
        finished = try c.decode(Bool.self, forKey: .finished)
        winningTeamIndex = try c.decodeIfPresent(Int.self, forKey: .winningTeamIndex)
        let lim = try c.decodeIfPresent(Double.self, forKey: .timeLimit) ?? 60
        timeLimit = lim
        timeRemaining = try c.decodeIfPresent(Double.self, forKey: .timeRemaining) ?? max(0, lim - elapsed)
        clearGrade = try c.decodeIfPresent(String.self, forKey: .clearGrade)
        timeBonusPoints = try c.decodeIfPresent([Int: Int].self, forKey: .timeBonusPoints) ?? [:]
        firstMobClearTeam = try c.decodeIfPresent(Int.self, forKey: .firstMobClearTeam)
        firstShieldBreakTeam = try c.decodeIfPresent(Int.self, forKey: .firstShieldBreakTeam)
        firstFinishTeam = try c.decodeIfPresent(Int.self, forKey: .firstFinishTeam)
        interTeamEvents = try c.decodeIfPresent([String].self, forKey: .interTeamEvents) ?? []
        timedOut = try c.decodeIfPresent(Bool.self, forKey: .timedOut) ?? false
        defeated = try c.decodeIfPresent(Bool.self, forKey: .defeated) ?? false
        postBattleChallenge = try c.decodeIfPresent(AutoChessPostBattleChallenge.self, forKey: .postBattleChallenge)
        activeBorderCrate = try c.decodeIfPresent(AutoChessBorderCrate.self, forKey: .activeBorderCrate)
        nextBorderCrateAt = try c.decodeIfPresent(Double.self, forKey: .nextBorderCrateAt) ?? 3.5
        nextCrateDividerCursor = try c.decodeIfPresent(Int.self, forKey: .nextCrateDividerCursor) ?? 0
        totalCrossLaneEvents = try c.decodeIfPresent(Int.self, forKey: .totalCrossLaneEvents) ?? 0
        heroStats = try c.decodeIfPresent([String: AutoChessHeroBattleStats].self, forKey: .heroStats) ?? [:]
    }
}

/// Summary returned after advancing a battle tick.
public struct AutoChessBattleStepResult: Equatable {
    public var waitingForQuizLanes: [Int]
    public var newlyCompletedLanes: [Int]
    public var battleFinished: Bool
    public var interTeamBanner: String?
    public var interferenceFromLane: Int?
    public var interferenceToLane: Int?
    public var chargeEvents: [AutoChessChargeImpact]
    public var defeatedMinionIDs: [UUID]
    public var enemyAttackLanes: [Int]
    public var crossLaneEvents: [AutoChessCrossLaneEvent]
    public var borderCrateSpawned: Bool

    public init(
        waitingForQuizLanes: [Int] = [],
        newlyCompletedLanes: [Int] = [],
        battleFinished: Bool = false,
        interTeamBanner: String? = nil,
        interferenceFromLane: Int? = nil,
        interferenceToLane: Int? = nil,
        chargeEvents: [AutoChessChargeImpact] = [],
        defeatedMinionIDs: [UUID] = [],
        enemyAttackLanes: [Int] = [],
        crossLaneEvents: [AutoChessCrossLaneEvent] = [],
        borderCrateSpawned: Bool = false
    ) {
        self.waitingForQuizLanes = waitingForQuizLanes
        self.newlyCompletedLanes = newlyCompletedLanes
        self.battleFinished = battleFinished
        self.interTeamBanner = interTeamBanner
        self.interferenceFromLane = interferenceFromLane
        self.interferenceToLane = interferenceToLane
        self.chargeEvents = chargeEvents
        self.defeatedMinionIDs = defeatedMinionIDs
        self.enemyAttackLanes = enemyAttackLanes
        self.crossLaneEvents = crossLaneEvents
        self.borderCrateSpawned = borderCrateSpawned
    }
}

/// Result of resolving an in-battle shield-break quiz question.
public struct AutoChessQuizOutcome: Equatable {
    public var shieldBroken: Bool
    public var rebound: Bool
    public var questionPassed: Bool
    public var shieldQuizScore: Int
    public var shieldQuizTarget: Int
    public var gainedShieldScore: Int
    public var laneFailed: Bool
    public var totalBurstDamage: Int
    public var batteriesConsumed: Int
    public var revivedStudentIDs: [String]
    public var stunnedStudentIDs: [String]
    public var scoreAwards: [String: Int]
    public var interTeamBanner: String?
    public var interferenceToLane: Int?
    public var firstCorrectStudentID: String?

    public init(
        shieldBroken: Bool,
        rebound: Bool,
        totalBurstDamage: Int,
        batteriesConsumed: Int,
        revivedStudentIDs: [String],
        stunnedStudentIDs: [String],
        scoreAwards: [String: Int],
        interTeamBanner: String? = nil,
        interferenceToLane: Int? = nil,
        firstCorrectStudentID: String? = nil,
        questionPassed: Bool? = nil,
        shieldQuizScore: Int = 0,
        shieldQuizTarget: Int = 12,
        gainedShieldScore: Int = 0,
        laneFailed: Bool = false
    ) {
        self.shieldBroken = shieldBroken
        self.rebound = rebound
        self.questionPassed = questionPassed ?? shieldBroken
        self.shieldQuizScore = max(0, shieldQuizScore)
        self.shieldQuizTarget = min(60, max(2, shieldQuizTarget))
        self.gainedShieldScore = max(0, gainedShieldScore)
        self.laneFailed = laneFailed
        self.totalBurstDamage = totalBurstDamage
        self.batteriesConsumed = batteriesConsumed
        self.revivedStudentIDs = revivedStudentIDs
        self.stunnedStudentIDs = stunnedStudentIDs
        self.scoreAwards = scoreAwards
        self.interTeamBanner = interTeamBanner
        self.interferenceToLane = interferenceToLane
        self.firstCorrectStudentID = firstCorrectStudentID
    }
}

// MARK: - Branching World Expedition Map, Dice & Quiz-Gated Map Skills

/// Diverse map node categories leveraging all Meadow & Sky Island landmark assets.
public enum AutoChessMapNodeKind: String, Codable, CaseIterable, Equatable {
    case camp
    case treasure       // 秘宝藏箱: 稀有装备/锻造 + 积分
    case forge          // 奇巧工坊: 全队锻造 +1 & 下战奇趣盲盒提前送
    case caravan        // 神秘商队: 全队智能引力空降跟班
    case shrine         // 祈愿神龛: 全队 +1⚡ 破盾充能 & 虚拟羁绊 +3
    case pavilion       // 观星奇亭: 随机团队祝福或全队 +3 积分
    case waystone       // 星界界石: 触发答题技能（捷径/扰敌）
    case battleGate     // 本幕同步集结战门
    case showdownGate   // 中场团队混战祭坛
    case finalBoss      // 终极古龙圣殿

    public var isBattleGate: Bool {
        switch self {
        case .battleGate, .showdownGate, .finalBoss: return true
        default: return false
        }
    }

    public var isWonder: Bool {
        switch self {
        case .treasure, .forge, .caravan, .shrine, .pavilion, .waystone: return true
        default: return false
        }
    }

    public var icon: String {
        switch self {
        case .camp: return "⛺"
        case .treasure: return "🎁"
        case .forge: return "⚒️"
        case .caravan: return "🚐"
        case .shrine: return "⛩️"
        case .pavilion: return "🔭"
        case .waystone: return "🗿"
        case .battleGate: return "⚔️"
        case .showdownGate: return "🏟️"
        case .finalBoss: return "👑"
        }
    }

    public var shortTitle: String {
        switch self {
        case .camp: return "出发大营"
        case .treasure: return "秘宝藏箱"
        case .forge: return "奇巧工坊"
        case .caravan: return "神秘商队"
        case .shrine: return "祈愿神龛"
        case .pavilion: return "观星奇亭"
        case .waystone: return "星界界石"
        case .battleGate: return "战备前哨"
        case .showdownGate: return "首领圣殿"
        case .finalBoss: return "终极圣殿"
        }
    }

    public var microTitle: String {
        switch self {
        case .camp: return "大营"
        case .treasure: return "藏箱"
        case .forge: return "工坊"
        case .caravan: return "商队"
        case .shrine: return "神龛"
        case .pavilion: return "奇亭"
        case .waystone: return "界石"
        case .battleGate: return "前哨"
        case .showdownGate: return "圣殿"
        case .finalBoss: return "终殿"
        }
    }

    public var rewardHint: String {
        switch self {
        case .camp: return "整军待发"
        case .treasure: return "开装备 +2⭐积分"
        case .forge: return "全队锻造 +1 · 盲盒加速"
        case .caravan: return "全员空降跟班"
        case .shrine: return "全队 +1⚡ · 羁绊充能 +3"
        case .pavilion: return "随机祝福或 +3⭐积分"
        case .waystone: return "答题发动捷径/扰敌技"
        case .battleGate: return "全队 +1⚡ · 下战开局狂暴 5s"
        case .showdownGate: return "全员 +2⭐ · 空降 2★ 跟班 + 特技"
        case .finalBoss: return "全员 +2⭐ · 空降 2★ 跟班 + 特技"
        }
    }

    public func landmarkAsset(theme: MeadowMapTheme, variant: Int = 0) -> (asset: String, width: Double) {
        switch (theme, self) {
        case (.meadow, .camp): return ("CampTent", 104)
        case (.meadow, .treasure): return ("NodeRewardCache", 74)
        case (.meadow, .forge): return ("NodeRewardCottage", 84)
        case (.meadow, .caravan): return ("NodeRewardWagon", 84)
        case (.meadow, .shrine): return ("NodeShrine", 76)
        case (.meadow, .pavilion): return ("NodePavilion", 82)
        case (.meadow, .waystone): return ("NodeWaystone", 62)
        case (.meadow, .battleGate):
            return variant % 2 == 0 ? ("NodeCombatOutpost", 92) : ("NodeCombatTower", 92)
        case (.meadow, .showdownGate): return ("NodeBossAltar", 104)
        case (.meadow, .finalBoss): return ("NodeBossSanctum", 108)

        case (.skyIsland, .camp): return ("SkyCampDock", 112)
        case (.skyIsland, .treasure): return ("SkyRewardCache", 78)
        case (.skyIsland, .forge): return ("SkyStonePlaza", 84)
        case (.skyIsland, .caravan): return ("SkyRewardGreenhouse", 88)
        case (.skyIsland, .shrine): return ("SkyEmptyGazebo", 82)
        case (.skyIsland, .pavilion): return ("SkyEmptyGazebo", 82)
        case (.skyIsland, .waystone): return ("SkyEmptyWaystone", 66)
        case (.skyIsland, .battleGate):
            return variant % 2 == 0 ? ("SkyCombatBastion", 100) : ("SkyCombatTower", 64)
        case (.skyIsland, .showdownGate): return ("SkyBossAltar", 112)
        case (.skyIsland, .finalBoss): return ("SkyBossSanctum", 120)
        }
    }
}

public struct AutoChessMapNode: Codable, Equatable, Identifiable {
    public var id: Int
    public var lane: Int
    public var stage: Int
    /// 0 = start camp, 1 = first branch node, 2 = second branch node, 3 = rally battle gate.
    public var depth: Int
    /// 0 = main/upper branch, 1 = lower branch.
    public var branch: Int
    public var kind: AutoChessMapNodeKind
    public var title: String
    public var x: Double
    public var y: Double
    public var nextIDs: [Int]

    public init(
        id: Int,
        lane: Int,
        stage: Int,
        depth: Int,
        branch: Int,
        kind: AutoChessMapNodeKind,
        title: String,
        x: Double,
        y: Double,
        nextIDs: [Int]
    ) {
        self.id = id
        self.lane = lane
        self.stage = stage
        self.depth = depth
        self.branch = branch
        self.kind = kind
        self.title = title
        self.x = x
        self.y = y
        self.nextIDs = nextIDs
    }
}

public struct AutoChessMapEdge: Codable, Equatable, Identifiable {
    public var id: String { "\(fromID)->\(toID)" }
    public var fromID: Int
    public var toID: Int
    public var lane: Int

    public init(fromID: Int, toID: Int, lane: Int) {
        self.fromID = fromID
        self.toID = toID
        self.lane = lane
    }
}

/// Six-face expedition die creating automatic fast-distance vs slow-detail trade-off with zero analysis paralysis.
public enum AutoChessDiceFace: String, Codable, CaseIterable, Equatable {
    case precision1    // 1 步 + 奇遇双倍精搜
    case steady2       // 2 步 稳进
    case stride3       // 3 步 疾行冲里程碑
    case tailwind4     // 4 步 顺风大步冲里程碑
    case buffSkill     // 2 步 + 答题触发自强技
    case disruptSkill  // 2 步 + 答题触发扰敌技（不分组转为自强技）

    public var baseSteps: Int {
        switch self {
        case .precision1, .buffSkill, .disruptSkill: return 1
        case .steady2: return 2
        case .stride3: return 3
        case .tailwind4: return 4
        }
    }

    /// Distance credit counted toward the 4-step Expedition Milestone bar (100% WYSIWYG: roll N, walk N!).
    public var milestoneSteps: Int {
        baseSteps
    }

    public var dieNumber: Int {
        baseSteps
    }

    public var specialTag: String? {
        switch self {
        case .precision1: return "×2"
        case .buffSkill: return "⚡"
        case .disruptSkill: return "🧨"
        case .steady2, .stride3, .tailwind4: return nil
        }
    }

    public var badge: String {
        switch self {
        case .precision1: return "🎲 1·精搜"
        case .steady2: return "🎲 2·稳进"
        case .stride3: return "🎲 3·疾行"
        case .tailwind4: return "🎲 4·顺风"
        case .buffSkill: return "✨ 1·自强技"
        case .disruptSkill: return "🧨 1·扰敌技"
        }
    }

    public var subtitle: String {
        switch self {
        case .precision1: return "走 1 格 · 落点奇遇双倍！"
        case .steady2: return "走 2 格 · 稳步前进"
        case .stride3: return "走 3 格 · 疾行冲里程碑"
        case .tailwind4: return "走 4 格 · 顺风大步冲刺"
        case .buffSkill: return "走 1 格 · 答题发动自强技"
        case .disruptSkill: return "走 1 格 · 答题发动扰敌技"
        }
    }
}

/// Quiz-gated special skills triggered by special dice faces or Waystone nodes.
public enum AutoChessDiceSkillKind: String, Codable, CaseIterable, Equatable {
    case rushHorn       // 自强：额外 +2 里程步 & 下战开局狂暴 5s
    case doubleHarvest  // 自强：全队 +1⚡ 破盾充能 & 随机空降 2 只跟班
    case aegisBlessing  // 自强：全队武器/防具锻造 +1 & 获银色圣盾祝福
    case frostSnare     // 扰敌：领先对手下次骰点 -1 & 下战开局冰冻 5.5s
    case ambushDrop     // 扰敌：下战开局往领先对手阵地空降捣蛋小怪（+10%杂兵血量）
    case synergySiphon  // 扰敌：吸取对手 2 点羁绊充能给自己 & 全队 +1⭐ 积分

    public var isDisruption: Bool {
        switch self {
        case .frostSnare, .ambushDrop, .synergySiphon: return true
        default: return false
        }
    }

    public var title: String {
        switch self {
        case .rushHorn: return "🌟 顺风冲锋号"
        case .doubleHarvest: return "🔮 秘境双倍收获"
        case .aegisBlessing: return "🛡️ 圣光护体阵"
        case .frostSnare: return "🧊 霜冻路障"
        case .ambushDrop: return "🌀 怪潮伏击空投"
        case .synergySiphon: return "🧲 奇趣顺手牵羊"
        }
    }

    public var effectSummary: String {
        switch self {
        case .rushHorn: return "额外前进 +2 里程步，且下战开局全军狂暴 5 秒"
        case .doubleHarvest: return "全队 +1⚡ 破盾充能，并立即空降 2 只跟班"
        case .aegisBlessing: return "全队武器锻造 +1，并激活银色圣盾护体祝福"
        case .frostSnare: return "领先对手下次掷骰 -1 步，且下战开局冰冻 5.5 秒"
        case .ambushDrop: return "下战开局直接向对手阵地空降捣蛋怪群 (+10%HP)"
        case .synergySiphon: return "从领先对手偷取 2 点羁绊充能，且己方全员 +1⭐"
        }
    }

    public static let selfBuffs: [AutoChessDiceSkillKind] = [.rushHorn, .doubleHarvest, .aegisBlessing]
    public static let disruptions: [AutoChessDiceSkillKind] = [.frostSnare, .ambushDrop, .synergySiphon]
}

public struct AutoChessPendingMapSkill: Codable, Equatable, Identifiable {
    public var id: UUID
    public var teamIndex: Int
    public var skill: AutoChessDiceSkillKind
    public var sourceTitle: String

    public init(id: UUID = UUID(), teamIndex: Int, skill: AutoChessDiceSkillKind, sourceTitle: String) {
        self.id = id
        self.teamIndex = teamIndex
        self.skill = skill
        self.sourceTitle = sourceTitle
    }
}

public struct AutoChessTeamMapProgress: Codable, Equatable {
    public static let maxActionPoints = 6

    public var teamIndex: Int
    public var currentNodeID: Int
    public var previousNodeID: Int?
    public var visitedNodeIDs: [Int]
    public var actionPoints: Int
    public var actionPointProgress: Int
    public var totalSteps: Int
    public var nextMilestoneSteps: Int
    public var milestonesClaimed: Int
    public var waitingAtGateStage: Int?
    public var pendingBranchChoices: [Int]
    public var remainingStepsAfterFork: Int
    public var pendingPrecisionDouble: Bool
    public var pendingSkillOnArrival: AutoChessDiceSkillKind?
    public var pendingDiceSlow: Bool
    public var pendingOpeningFreeze: Bool
    public var pendingOpeningMorale: Bool
    public var pendingOpeningBonusMob: Bool
    public var pendingFreeGadget: Bool

    public init(
        teamIndex: Int,
        currentNodeID: Int,
        previousNodeID: Int? = nil,
        visitedNodeIDs: [Int] = [],
        actionPoints: Int = 2,
        actionPointProgress: Int = 0,
        totalSteps: Int = 0,
        nextMilestoneSteps: Int = 4,
        milestonesClaimed: Int = 0,
        waitingAtGateStage: Int? = nil,
        pendingBranchChoices: [Int] = [],
        remainingStepsAfterFork: Int = 0,
        pendingPrecisionDouble: Bool = false,
        pendingSkillOnArrival: AutoChessDiceSkillKind? = nil,
        pendingDiceSlow: Bool = false,
        pendingOpeningFreeze: Bool = false,
        pendingOpeningMorale: Bool = false,
        pendingOpeningBonusMob: Bool = false,
        pendingFreeGadget: Bool = false
    ) {
        self.teamIndex = teamIndex
        self.currentNodeID = currentNodeID
        self.previousNodeID = previousNodeID
        self.visitedNodeIDs = visitedNodeIDs
        self.actionPoints = min(Self.maxActionPoints, max(0, actionPoints))
        self.actionPointProgress = max(0, actionPointProgress)
        self.totalSteps = totalSteps
        self.nextMilestoneSteps = nextMilestoneSteps
        self.milestonesClaimed = milestonesClaimed
        self.waitingAtGateStage = waitingAtGateStage
        self.pendingBranchChoices = pendingBranchChoices
        self.remainingStepsAfterFork = remainingStepsAfterFork
        self.pendingPrecisionDouble = pendingPrecisionDouble
        self.pendingSkillOnArrival = pendingSkillOnArrival
        self.pendingDiceSlow = pendingDiceSlow
        self.pendingOpeningFreeze = pendingOpeningFreeze
        self.pendingOpeningMorale = pendingOpeningMorale
        self.pendingOpeningBonusMob = pendingOpeningBonusMob
        self.pendingFreeGadget = pendingFreeGadget
    }

    private enum CodingKeys: String, CodingKey {
        case teamIndex, currentNodeID, previousNodeID, visitedNodeIDs
        case actionPoints, actionPointProgress
        case totalSteps, nextMilestoneSteps, milestonesClaimed
        case waitingAtGateStage, pendingBranchChoices, remainingStepsAfterFork
        case pendingPrecisionDouble, pendingSkillOnArrival
        case pendingDiceSlow, pendingOpeningFreeze, pendingOpeningMorale
        case pendingOpeningBonusMob, pendingFreeGadget
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamIndex = try c.decode(Int.self, forKey: .teamIndex)
        currentNodeID = try c.decode(Int.self, forKey: .currentNodeID)
        previousNodeID = try c.decodeIfPresent(Int.self, forKey: .previousNodeID)
        visitedNodeIDs = try c.decodeIfPresent([Int].self, forKey: .visitedNodeIDs) ?? []
        actionPoints = min(Self.maxActionPoints, max(0, try c.decodeIfPresent(Int.self, forKey: .actionPoints) ?? 2))
        actionPointProgress = max(0, try c.decodeIfPresent(Int.self, forKey: .actionPointProgress) ?? 0)
        totalSteps = try c.decodeIfPresent(Int.self, forKey: .totalSteps) ?? 0
        nextMilestoneSteps = try c.decodeIfPresent(Int.self, forKey: .nextMilestoneSteps) ?? 4
        milestonesClaimed = try c.decodeIfPresent(Int.self, forKey: .milestonesClaimed) ?? 0
        waitingAtGateStage = try c.decodeIfPresent(Int.self, forKey: .waitingAtGateStage)
        pendingBranchChoices = try c.decodeIfPresent([Int].self, forKey: .pendingBranchChoices) ?? []
        remainingStepsAfterFork = try c.decodeIfPresent(Int.self, forKey: .remainingStepsAfterFork) ?? 0
        pendingPrecisionDouble = try c.decodeIfPresent(Bool.self, forKey: .pendingPrecisionDouble) ?? false
        pendingSkillOnArrival = try c.decodeIfPresent(AutoChessDiceSkillKind.self, forKey: .pendingSkillOnArrival)
        pendingDiceSlow = try c.decodeIfPresent(Bool.self, forKey: .pendingDiceSlow) ?? false
        pendingOpeningFreeze = try c.decodeIfPresent(Bool.self, forKey: .pendingOpeningFreeze) ?? false
        pendingOpeningMorale = try c.decodeIfPresent(Bool.self, forKey: .pendingOpeningMorale) ?? false
        pendingOpeningBonusMob = try c.decodeIfPresent(Bool.self, forKey: .pendingOpeningBonusMob) ?? false
        pendingFreeGadget = try c.decodeIfPresent(Bool.self, forKey: .pendingFreeGadget) ?? false
    }
}

public struct AutoChessMapBoard: Codable, Equatable {
    public var stage: Int
    public var seed: UInt64
    public var nodes: [AutoChessMapNode]
    public var edges: [AutoChessMapEdge]
    public var teamProgress: [Int: AutoChessTeamMapProgress]
    public var activeTurnTeamIndex: Int
    public var firstArrivalGateAwardedStage: Int
    public var lastDiceFace: AutoChessDiceFace?
    public var lastRollTeamIndex: Int?
    public var lastRollSummary: String?
    public var pendingSkill: AutoChessPendingMapSkill?
    /// Genuine original Meadow random map (`RandomMap.swift`) powering terrain, curved roads & 100+ procedural props.
    public var generatedMap: GeneratedMeadowMap?
    /// Combined dice rolls taken by all teams since the last battle (triggers all-team battle at `rollsToTriggerBattle`).
    public var rollsInCurrentCycle: Int
    public var rollsToTriggerBattle: Int
    public var teamRollCounts: [Int: Int]
    public var readyForBattle: Bool

    public init(
        stage: Int,
        seed: UInt64,
        nodes: [AutoChessMapNode],
        edges: [AutoChessMapEdge],
        teamProgress: [Int: AutoChessTeamMapProgress],
        activeTurnTeamIndex: Int = 0,
        firstArrivalGateAwardedStage: Int = 0,
        lastDiceFace: AutoChessDiceFace? = nil,
        lastRollTeamIndex: Int? = nil,
        lastRollSummary: String? = nil,
        pendingSkill: AutoChessPendingMapSkill? = nil,
        generatedMap: GeneratedMeadowMap? = nil,
        rollsInCurrentCycle: Int = 0,
        rollsToTriggerBattle: Int = 4,
        teamRollCounts: [Int: Int] = [:],
        readyForBattle: Bool = false
    ) {
        self.stage = stage
        self.seed = seed
        self.nodes = nodes
        self.edges = edges
        self.teamProgress = teamProgress
        self.activeTurnTeamIndex = activeTurnTeamIndex
        self.firstArrivalGateAwardedStage = firstArrivalGateAwardedStage
        self.lastDiceFace = lastDiceFace
        self.lastRollTeamIndex = lastRollTeamIndex
        self.lastRollSummary = lastRollSummary
        self.pendingSkill = pendingSkill
        self.generatedMap = generatedMap
        self.rollsInCurrentCycle = max(0, rollsInCurrentCycle)
        self.rollsToTriggerBattle = max(1, rollsToTriggerBattle)
        self.teamRollCounts = teamRollCounts
        self.readyForBattle = readyForBattle
    }

    private enum CodingKeys: String, CodingKey {
        case stage, seed, nodes, edges, teamProgress
        case activeTurnTeamIndex, firstArrivalGateAwardedStage
        case lastDiceFace, lastRollTeamIndex, lastRollSummary, pendingSkill
        case generatedMap, rollsInCurrentCycle, rollsToTriggerBattle, teamRollCounts, readyForBattle
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stage = try c.decode(Int.self, forKey: .stage)
        seed = try c.decode(UInt64.self, forKey: .seed)
        nodes = try c.decode([AutoChessMapNode].self, forKey: .nodes)
        edges = try c.decode([AutoChessMapEdge].self, forKey: .edges)
        teamProgress = try c.decode([Int: AutoChessTeamMapProgress].self, forKey: .teamProgress)
        activeTurnTeamIndex = try c.decodeIfPresent(Int.self, forKey: .activeTurnTeamIndex) ?? 0
        firstArrivalGateAwardedStage = try c.decodeIfPresent(Int.self, forKey: .firstArrivalGateAwardedStage) ?? 0
        lastDiceFace = try c.decodeIfPresent(AutoChessDiceFace.self, forKey: .lastDiceFace)
        lastRollTeamIndex = try c.decodeIfPresent(Int.self, forKey: .lastRollTeamIndex)
        lastRollSummary = try c.decodeIfPresent(String.self, forKey: .lastRollSummary)
        pendingSkill = try c.decodeIfPresent(AutoChessPendingMapSkill.self, forKey: .pendingSkill)
        generatedMap = try c.decodeIfPresent(GeneratedMeadowMap.self, forKey: .generatedMap)
        rollsInCurrentCycle = max(0, try c.decodeIfPresent(Int.self, forKey: .rollsInCurrentCycle) ?? 0)
        rollsToTriggerBattle = max(1, try c.decodeIfPresent(Int.self, forKey: .rollsToTriggerBattle) ?? 4)
        teamRollCounts = try c.decodeIfPresent([Int: Int].self, forKey: .teamRollCounts) ?? [:]
        readyForBattle = try c.decodeIfPresent(Bool.self, forKey: .readyForBattle) ?? false
    }
}

public struct AutoChessMapRewardBadge: Equatable, Sendable {
    public let symbol: String
    public let label: String
    public let tintHex: UInt32

    public init(symbol: String, label: String, tintHex: UInt32) {
        self.symbol = symbol
        self.label = label
        self.tintHex = tintHex
    }
}

public struct AutoChessDiceRollResult: Equatable {
    public var teamIndex: Int
    public var face: AutoChessDiceFace
    public var effectiveSteps: Int
    public var pathNodeIDs: [Int]
    public var landedNode: AutoChessMapNode
    public var awaitingBranchChoices: [AutoChessMapNode]
    public var wonderHighlights: [String]
    public var rewardBadges: [AutoChessMapRewardBadge]
    public var precisionDoubled: Bool
    public var milestoneClaimed: Bool
    public var pioneerBonusAwarded: Bool
    public var triggeredSkill: AutoChessPendingMapSkill?
    public var allTeamsAtGate: Bool
    public var rollsInCycle: Int
    public var rollsToTriggerBattle: Int
    public var battleTriggered: Bool
    public var remainingActionPoints: Int
    public var insufficientActionPoints: Bool

    public init(
        teamIndex: Int,
        face: AutoChessDiceFace,
        effectiveSteps: Int,
        pathNodeIDs: [Int],
        landedNode: AutoChessMapNode,
        awaitingBranchChoices: [AutoChessMapNode] = [],
        wonderHighlights: [String] = [],
        rewardBadges: [AutoChessMapRewardBadge] = [],
        precisionDoubled: Bool = false,
        milestoneClaimed: Bool = false,
        pioneerBonusAwarded: Bool = false,
        triggeredSkill: AutoChessPendingMapSkill? = nil,
        allTeamsAtGate: Bool = false,
        rollsInCycle: Int = 0,
        rollsToTriggerBattle: Int = 4,
        battleTriggered: Bool = false,
        remainingActionPoints: Int = 0,
        insufficientActionPoints: Bool = false
    ) {
        self.teamIndex = teamIndex
        self.face = face
        self.effectiveSteps = effectiveSteps
        self.pathNodeIDs = pathNodeIDs
        self.landedNode = landedNode
        self.awaitingBranchChoices = awaitingBranchChoices
        self.wonderHighlights = wonderHighlights
        self.rewardBadges = rewardBadges
        self.precisionDoubled = precisionDoubled
        self.milestoneClaimed = milestoneClaimed
        self.pioneerBonusAwarded = pioneerBonusAwarded
        self.triggeredSkill = triggeredSkill
        self.allTeamsAtGate = allTeamsAtGate
        self.rollsInCycle = rollsInCycle
        self.rollsToTriggerBattle = rollsToTriggerBattle
        self.battleTriggered = battleTriggered
        self.remainingActionPoints = remainingActionPoints
        self.insufficientActionPoints = insufficientActionPoints
    }
}

// MARK: - Top-Level Persistent State

/// Root Auto-Chess state, stored completely separate from `MeadowCampaignSave`.
public struct AutoChessState: Codable, Equatable, Identifiable {
    public static let currentFormatVersion = 1

    public var formatVersion: Int
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var config: AutoChessConfig
    public var currentStage: Int
    public var clearedStages: Int
    public var heroes: [AutoChessHero]
    public var teamBonusScores: [Int: Int]
    public var teamScoreFractions: [Int: Double]
    public var teamSynergyCharges: [Int: Int]
    public var teamBlessings: [Int: [AutoChessTeamBlessing]]
    public var teamSynergyHighWater: [Int: [AutoChessFaction: AutoChessSynergyTier]]
    public var pendingPrepQueue: [AutoChessPrepEvent]
    public var activeBattle: AutoChessBattleState?
    public var totalAnswersRecorded: Int
    public var rngState: UInt64
    /// Optional branching expedition map board (nil in legacy saves -> auto-bootstrapped cleanly).
    public var mapBoard: AutoChessMapBoard?

    public init(
        formatVersion: Int = AutoChessState.currentFormatVersion,
        id: UUID = UUID(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        config: AutoChessConfig,
        currentStage: Int = 1,
        clearedStages: Int = 0,
        heroes: [AutoChessHero],
        teamBonusScores: [Int: Int] = [:],
        teamScoreFractions: [Int: Double] = [:],
        teamSynergyCharges: [Int: Int] = [:],
        teamBlessings: [Int: [AutoChessTeamBlessing]] = [:],
        teamSynergyHighWater: [Int: [AutoChessFaction: AutoChessSynergyTier]] = [:],
        pendingPrepQueue: [AutoChessPrepEvent] = [],
        activeBattle: AutoChessBattleState? = nil,
        totalAnswersRecorded: Int = 0,
        rngState: UInt64 = 1,
        mapBoard: AutoChessMapBoard? = nil
    ) {
        self.formatVersion = formatVersion
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.config = config
        self.currentStage = currentStage
        self.clearedStages = clearedStages
        self.heroes = heroes
        self.teamBonusScores = teamBonusScores
        self.teamScoreFractions = teamScoreFractions
        self.teamSynergyCharges = teamSynergyCharges
        self.teamBlessings = teamBlessings
        self.teamSynergyHighWater = teamSynergyHighWater
        self.pendingPrepQueue = pendingPrepQueue
        self.activeBattle = activeBattle
        self.totalAnswersRecorded = totalAnswersRecorded
        self.rngState = rngState == 0 ? 1 : rngState
        self.mapBoard = mapBoard
    }
}
